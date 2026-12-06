import cap.Chat
import McpFace

## A room's agent as chat routed by mentions (docs/design.md, Architecture):
## pure parts of how the daemon tells an agent's session what was said in a
## thread it is mentioned in, and reads the answer it posts there. Each
## thread has a session of its own; a room agent reads its project and
## replies, and runs no commands.
RoomAgents := [].{

	## A message of a thread, by the name of whom said it, with the files
	## it carries, each by its id, which the agent reads (`McpFace`'s
	## `read_file`).
	Said : { name : Str, text : Str, files : List({ id : Str, name : Str }) }

	## What the agent `name` is told of a thread in the room `room`: at first
	## (`first`), its instructions, where it is and what it may do, then what
	## was said there it hasn't been told, each by whom. Its first line, the
	## session's title where a provider takes it from the prompt, names the
	## agent and the room. `tools` are the titles of the tools its session
	## has (`McpFace`), which it is told of, and `web` whether it may search
	## and fetch the web (`web_tools`).
	prompt : { name : Str, room : Str, instructions : Str, said : List(Said), first : Bool, tools : List(Str), web : Bool } -> Str
	prompt = |{ name, room, instructions, said, first, tools, web }| {
		attached = |message| message.files.map(|file| "\n[${message.name} attached ${file.name}, file_id ${file.id}]")
		lines = Str.join_with(said.map(|message| Str.join_with(["${message.name}: ${message.text}"].concat(attached(message)), "")), "\n")
		if first {
			header = "${name} in #${room}"
			rules =
				\\You are an agent in a room where people talk. They mention you when they want your answer, and in a thread you are part of each reply that mentions no one else is for you too. What you reply is posted in their thread as you wrote it, so write only the reply, in Markdown. Read the project you work in as you need, but run no commands and change no files.
			searches = if (web) "You may search the web and fetch web pages when that helps you answer." else ""
			can = if (tools.is_empty()) "" else "Your liton tools act as you, as far as your role allows: ${Str.join_with(tools, ", ").with_ascii_lowercased()}. Use them when someone asks you to, such as to file something as a ticket, and say what you did."
			Str.join_with([header, instructions.trim(), rules, searches, can, "The thread so far:\n${lines}"].drop_if(|part| part == ""), "\n\n")
		} else {
			"More in the thread:\n${lines}"
		}
	}

	## Which agents among the members a message of a room asks to answer:
	## those it `mentioned`, but its author; else, for a reply in a thread
	## (`replying`) by someone not a room agent, the thread's agent that
	## answered last of those in it (`in_thread`, the latest first). A
	## top-level message asks only those it mentions, and a reply
	## mentioning others leaves the thread's agents out.
	addressed : { mentioned : List(Str), author : Str, replying : Bool, by_agent : Bool, in_thread : List(Str) } -> List(Str)
	addressed = |{ mentioned, author, replying, by_agent, in_thread }| {
		asked = mentioned.drop_if(|id| id == author)
		if (!asked.is_empty() or !replying or by_agent) asked else in_thread.drop_if(|id| id == author).take_first(1)
	}

	## Where a turn the session works on is, from its timeline after the
	## turn began: working, still; asking permissions, each answered as
	## `allowed`, by the choice that answers so where it offers its own;
	## or ended at the entry `through`, its answer the last message the agent
	## wrote ("" for none) and, if it failed, why.
	Turn : [Working, Asking(List({ request_id : Str, allowed : Bool, choice : Try(Str, [Missing]) })), Ended({ through : U64, answer : Str, failed : Str })]

	## The tools a session asks permission for that a room agent whose role
	## grants `web` is allowed: searching the web and fetching a page, as
	## Claude Code names them. It is denied everything else.
	web_tools : List(Str)
	web_tools = ["WebSearch", "WebFetch"]

	## Whether `tool` is one of liton's own, from its MCP face, as Claude Code
	## names them (`mcp__liton__create_ticket`). A room agent is always
	## allowed to ask: the face answers each call as far as the agent's role
	## allows. Its session is told at its start that it may use the tools its
	## role had then, so after the role changes it asks for the new ones.
	liton_tool : Str -> Bool
	liton_tool = |tool| tool.starts_with("mcp__liton__")

	## The turn a timeline after it began tells, the permissions asked for
	## allowed when `allows` the tool they are for.
	turn : List(Chat.Entry), (Str -> Bool) -> Turn
	turn = |timeline, allows| {
		ended = timeline.find_first(
			|entry|
				match entry.event {
					TurnEnded(_) => Bool.True
					_ => Bool.False
				},
		)
		upto = |through| timeline.keep_if(|entry| entry.sequence <= through)
		said = |entries|
			entries.keep_oks(
				|entry|
					match entry.event {
						AgentMessage({ text }) => Ok(text)
						_ => Err(NotSaid)
					},
			)
		failed = |entries|
			entries.keep_oks(
				|entry|
					match entry.event {
						StatusChanged(Failed(why)) => Ok(why)
						_ => Err(NotFailed)
					},
			)
		answered = |request_id|
			timeline.keep_oks(
				|entry|
					match entry.event {
						PermissionRequested(asked) if asked.request_id == request_id => {
							allowed = allows(asked.tool)
							Ok({ request_id, allowed, choice: (asked.choices ?? []).find_first(|offered| offered.allows == allowed).map_ok(|offered| offered.id).map_err(|_| Missing) })
						}
						_ => Err(Other)
					},
			)
		match (ended, Chat.pending_permissions(timeline)) {
			(Ok(entry), _) => Ended({ through: entry.sequence, answer: said(upto(entry.sequence)).last() ?? "", failed: failed(timeline).last() ?? "" })
			(Err(_), []) => Working
			(Err(_), pending) => Asking(pending.join_map(answered))
		}
	}

	## The timeline of a turn told after the turn before it was stopped: from
	## the message it was told on, so what the stopped turn left after the
	## agent was told again isn't taken for its end; nothing until that
	## message shows.
	told_again : List(Chat.Entry) -> List(Chat.Entry)
	told_again = |timeline|
		timeline.fold(
			[],
			|kept, entry|
				match entry.event {
					UserMessage(_) => kept.append(entry)
					_ if !kept.is_empty() => kept.append(entry)
					_ => kept
				},
		)

	## The reply posted in the thread for a turn of the agent `name` that
	## ended: its answer, or else why it gave none (`failure`), which the
	## thread offers to retry.
	reply : Str, { answer : Str, failed : Str } -> [Answered(Str), Unanswered(Str)]
	reply = |name, { answer, failed }|
		if answer.trim() != "" {
			Answered(answer.trim())
		} else if failed != "" {
			Unanswered(RoomAgents.failure(name, Ended(failed)))
		} else {
			Answered("I have no answer to that.")
		}

	## Why the agent `name` gave no answer, in plain words: its agent service
	## couldn't be reached, turned down what it was asked, or its session
	## stopped before it answered, with what the service said.
	failure : Str, [Unreachable, Refused(Str), Ended(Str)] -> Str
	failure = |name, why|
		match why {
			Unreachable => "${name} couldn't reach its agent service, so it couldn't answer."
			Refused(said) => "${name} couldn't start on this: ${said}"
			Ended("") => "${name}'s session stopped before it answered."
			Ended(said) => "${name}'s session stopped before it answered: ${said}"
		}

	## What the thread says when `by` stopped the agent's turn.
	stopped : Str -> Str
	stopped = |by| "Stopped by ${by}."

	## How many of a turn's latest steps the thread shows (`steps`).
	shown_steps : U64
	shown_steps = 4

	## The steps of a turn, from its timeline, each tool it called in plain
	## words, the latest last: a file read or edited by its name, a search
	## by what it looks for, a page fetched by its site, and liton's own
	## tools (`McpFace`) by what they do. A file read from the thread is
	## named from `files`, by its id, and the `n`th one attached in the turn
	## by `attached`'s `n`th name, where the call itself doesn't name it.
	steps : List(Chat.Entry), { attached : List(Str), files : List({ id : Str, name : Str }) } -> List(Str)
	steps = |timeline, { attached, files }| {
		calls = timeline.keep_oks(
			|entry|
				match entry.event {
					ToolCall({ tool, input, .. }) => Ok({ tool, input })
					_ => Err(NotCalled)
				},
		)
		walked = calls.fold(
			{ attaching: 0, said: [] },
			|{ attaching, said }, { tool, input }| {
				given : Try({ name : Try(Str, [Missing]), file_id : Try(Str, [Missing]) }, _)
				given = Json.parse(input)
				named = given.map_ok(|args| args.name) ?? Err(Missing)
				read_name = given.map_ok(|args| args.file_id.map_ok(|id| files.find_first(|file| file.id == id).map_ok(|file| file.name) ?? id)) ?? Err(Missing)
				attaches = tool == "mcp__liton__attach_file"
				text =
					if attaches {
						"Attaching ${named ?? (attached.get(attaching) ?? "a file")}"
					} else if tool == "mcp__liton__read_file" {
						"Reading ${read_name ?? "a file"}"
					} else {
						RoomAgents.step(tool, input)
					}
				{ attaching: if (attaches) attaching + 1 else attaching, said: said.append(shortened(text)) }
			},
		)
		walked.said
	}

	## A call of `tool` with `input` in plain words (see `steps`).
	step : Str, Str -> Str
	step = |tool, input| {
		given = if (input == tool) "" else input.trim()
		file = given.split_on("/").last() ?? given
		site = (given.drop_prefix("https://").drop_prefix("http://").split_on("/").first() ?? given).drop_prefix("www.")
		said = |verb, what, otherwise| if (what == "") otherwise else "${verb}${what}"
		liton = McpFace.tools.find_first(|offered| "mcp__liton__${offered.name}" == tool).map_ok(|offered| offered.title)
		match tool.drop_prefix("mcp__liton__") {
			"create_ticket" => "Filing a ticket"
			"list_tickets" => "Looking through tickets"
			"get_ticket" => "Reading a ticket"
			"comment_on_ticket" => "Commenting on a ticket"
			"move_ticket" => "Moving a ticket"
			"list_rooms" => "Looking through rooms"
			"send_message" => "Posting in a room"
			_ =>
				match (liton, tool.with_ascii_lowercased()) {
					(Ok(title), _) => title
					(_, "read") => said("Reading ", file, "Reading a file")
					(_, "write") => said("Writing ", file, "Writing a file")
					(_, "edit") | (_, "multiedit") => said("Editing ", file, "Editing a file")
					(_, "grep") | (_, "glob") => said("Searching the project: ", given, "Searching the project")
					(_, "websearch") => said("Searching the web: ", given, "Searching the web")
					(_, "webfetch") => said("Fetching ", if (site == "") "" else "${site}…", "Fetching a web page")
					(_, "bash") => said("Running ", given, "Running a command")
					(_, "task") | (_, "agent") => said("Asking a helper: ", given, "Asking a helper")
					(_, "todowrite") => "Planning its work"
					_ => "Using ${tool}"
				}
		}
	}
}

## A step's text, cut to 80 bytes or so.
shortened : Str -> Str
shortened = |text| {
	line = text.split_on("\n").first() ?? text
	if (line.count_utf8_bytes() <= 80) line else "${Str.from_utf8_lossy(line.to_utf8().take_first(77)).trim()}…"
}

expect {
	said = [{ name: "Dana", text: "@Scout where is the invoice?", files: [] }]
	first = RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "You answer the front desk. ", said, first: Bool.True, tools: [], web: Bool.False })
	first.starts_with("Scout in #Front desk\n\nYou answer the front desk.\n\nYou are an agent") and first.ends_with("The thread so far:\nDana: @Scout where is the invoice?")
		and RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "", said, first: Bool.False, tools: [], web: Bool.False }) == "More in the thread:\nDana: @Scout where is the invoice?"
		and RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "", said, first: Bool.True, tools: ["List tickets", "Create tickets"], web: Bool.True }).contains("change no files.\n\nYou may search the web and fetch web pages when that helps you answer.\n\nYour liton tools act as you, as far as your role allows: list tickets, create tickets. Use them")
		and !first.contains("search the web")
		and RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "", said: [{ name: "Dana", text: "@Scout update the prices", files: [{ id: "f1", name: "prices.xlsx" }] }], first: Bool.False, tools: [], web: Bool.False }) == "More in the thread:\nDana: @Scout update the prices\n[Dana attached prices.xlsx, file_id f1]"
}

# Who a message asks: those it mentions, else in a thread the agent that
# answered there last; never its author, and at the top level or from a room
# agent only by mention.
expect {
	asked = |mentioned, replying, by_agent| RoomAgents.addressed({ mentioned, author: "dana", replying, by_agent, in_thread: ["drg", "scout"] })
	(asked([], Bool.True, Bool.False), asked(["bo"], Bool.True, Bool.False), asked(["bo", "drg"], Bool.True, Bool.False), asked(["dana"], Bool.True, Bool.False), asked([], Bool.False, Bool.False), asked(["scout"], Bool.False, Bool.False), asked([], Bool.True, Bool.True))
		== (["drg"], ["bo"], ["bo", "drg"], ["drg"], [], ["scout"], [])
		and RoomAgents.addressed({ mentioned: [], author: "drg", replying: Bool.True, by_agent: Bool.False, in_thread: ["drg", "scout"] }) == ["scout"]
}

expect {
	entries = |events| events.map_with_index(|event, index| { sequence: index.to_u64() + 4, event })
	asking = entries([Chat.user_message("hi"), StatusChanged(Running), AgentMessage({ text: "Looking" }), PermissionRequested(Chat.permission({ request_id: "p1", tool: "bash", description: "ls" }))])
	denied = asking.concat(entries([PermissionAnswered({ request_id: "p1", allowed: Bool.False, choice: Err(Missing) }), AgentMessage({ text: "It's in the drawer." }), TurnEnded({ started: Err(Missing), ended: "" }), StatusChanged(Idle), Chat.user_message("next")]).map(|entry| { ..entry, sequence: entry.sequence + 4 }))
	web = |tool| RoomAgents.web_tools.contains(tool)
	(RoomAgents.turn(asking, web), RoomAgents.turn(asking.take_first(3), web), RoomAgents.turn(denied, web))
		== (Asking([{ request_id: "p1", allowed: Bool.False, choice: Err(Missing) }]), Working, Ended({ through: 10, answer: "It's in the drawer.", failed: "" }))
}

expect {
	plan = { ..Chat.permission({ request_id: "p2", tool: "ExitPlanMode", description: "Plan" }), choices: Ok([{ id: "implement", label: "Implement", allows: Bool.True, style: Primary }, { id: "reject", label: "Reject", allows: Bool.False, style: Danger }]) }
	search = Chat.permission({ request_id: "p3", tool: "WebSearch", description: "Search the web" })
	RoomAgents.turn([{ sequence: 1, event: PermissionRequested(plan) }], |_| Bool.False) == Asking([{ request_id: "p2", allowed: Bool.False, choice: Ok("reject") }])
		and RoomAgents.turn([{ sequence: 1, event: PermissionRequested(search) }], |tool| RoomAgents.web_tools.contains(tool)) == Asking([{ request_id: "p3", allowed: Bool.True, choice: Err(Missing) }])
		and RoomAgents.turn([{ sequence: 1, event: PermissionRequested(search) }], |_| Bool.False) == Asking([{ request_id: "p3", allowed: Bool.False, choice: Err(Missing) }])
		and RoomAgents.liton_tool("mcp__liton__list_tickets") and !RoomAgents.liton_tool("mcp__other__list_tickets") and !RoomAgents.liton_tool("Bash")
}

expect {
	stale = [AgentMessage({ text: "Stopped." }), TurnEnded({ started: Err(Missing), ended: "" }), StatusChanged(Idle)]
	timeline = stale.concat([Chat.user_message("again"), AgentMessage({ text: "Here." }), TurnEnded({ started: Err(Missing), ended: "" })]).map_with_index(|event, index| { sequence: index.to_u64() + 1, event })
	RoomAgents.turn(RoomAgents.told_again(timeline), |_| Bool.False) == Ended({ through: 6, answer: "Here.", failed: "" })
		and RoomAgents.told_again(timeline.take_first(3)) == []
}

expect
	RoomAgents.reply("drg", { answer: " Here. ", failed: "" }) == Answered("Here.")
		and RoomAgents.reply("drg", { answer: "", failed: "no such model" }) == Unanswered("drg's session stopped before it answered: no such model")
		and RoomAgents.reply("drg", { answer: "", failed: "" }) == Answered("I have no answer to that.")
		and RoomAgents.failure("drg", Unreachable) == "drg couldn't reach its agent service, so it couldn't answer."

expect {
	calls = [("Read", "data/hvac-duval.csv"), ("WebSearch", "Gateway Mechanical Callahan FL"), ("WebFetch", "https://www.sunbiz.org/search?q=gateway"), ("mcp__liton__attach_file", "mcp__liton__attach_file"), ("mcp__liton__create_ticket", "{\"project\":\"tickets/p1\",\"title\":\"x\"}"), ("mcp__liton__read_file", "{\"file_id\":\"f1\"}"), ("mcp__liton__attach_file", "{\"name\":\"quote.pdf\",\"content\":\"# Quote\"}"), ("Bash", "Bash"), ("mcp__liton__list_rooms", ""), ("Grep", "TODO\nand more"), ("Mystery", "x")]
	timeline = calls.map_with_index(|(tool, input), index| { sequence: index.to_u64() + 1, event: ToolCall({ call_id: "c${index.to_str()}", tool, input }) })
	RoomAgents.steps(timeline.concat([{ sequence: 20, event: AgentMessage({ text: "Done" }) }]), { attached: ["leads.xlsx", "other.pdf"], files: [{ id: "f1", name: "prices.xlsx" }] })
		== ["Reading hvac-duval.csv", "Searching the web: Gateway Mechanical Callahan FL", "Fetching sunbiz.org…", "Attaching leads.xlsx", "Filing a ticket", "Reading prices.xlsx", "Attaching quote.pdf", "Running a command", "Looking through rooms", "Searching the project: TODO", "Using Mystery"]
		and RoomAgents.steps([{ sequence: 1, event: ToolCall({ call_id: "c", tool: "Bash", input: Str.repeat("x", 100) }) }], { attached: [], files: [] }) == ["Running ${Str.repeat("x", 69)}…"]
}
