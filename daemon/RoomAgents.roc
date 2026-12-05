import cap.Chat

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
				\\You are an agent in a room where people talk. They mention you when they want your answer. What you reply is posted in their thread as you wrote it, so write only the reply, in Markdown. Read the project you work in as you need, but run no commands and change no files.
			searches = if (web) "You may search the web and fetch web pages when that helps you answer." else ""
			can = if (tools.is_empty()) "" else "Your liton tools act as you, as far as your role allows: ${Str.join_with(tools, ", ").with_ascii_lowercased()}. Use them when someone asks you to, such as to file something as a ticket, and say what you did."
			Str.join_with([header, instructions.trim(), rules, searches, can, "The thread so far:\n${lines}"].drop_if(|part| part == ""), "\n\n")
		} else {
			"More in the thread:\n${lines}"
		}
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

	## The reply posted in the thread for a turn that ended: its answer, or
	## else why it gave none.
	reply : { answer : Str, failed : Str } -> Str
	reply = |{ answer, failed }|
		if answer.trim() != "" {
			answer.trim()
		} else if failed != "" {
			"I couldn't answer: ${failed}"
		} else {
			"I have no answer to that."
		}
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

expect RoomAgents.reply({ answer: " Here. ", failed: "" }) == "Here." and RoomAgents.reply({ answer: "", failed: "no such model" }) == "I couldn't answer: no such model"
