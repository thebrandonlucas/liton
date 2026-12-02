import cap.Chat

## A room's agent as chat routed by mentions (docs/design.md, Architecture):
## pure parts of how the daemon tells an agent's session what was said in a
## thread it is mentioned in, and reads the answer it posts there. Each
## thread has a session of its own; a room agent reads its project and
## replies, and runs no commands.
RoomAgents := [].{

	## A message of a thread, by the name of whom said it.
	Said : { name : Str, text : Str }

	## What the agent `name` is told of a thread in the room `room`: at first
	## (`first`), its instructions, where it is and what it may do, then what
	## was said there it hasn't been told, each by whom. Its first line, the
	## session's title where a provider takes it from the prompt, names the
	## agent and the room. `tools` are the titles of the tools its session
	## has (`McpFace`), which it is told of.
	prompt : { name : Str, room : Str, instructions : Str, said : List(Said), first : Bool, tools : List(Str) } -> Str
	prompt = |{ name, room, instructions, said, first, tools }| {
		lines = Str.join_with(said.map(|message| "${message.name}: ${message.text}"), "\n")
		if first {
			header = "${name} in #${room}"
			rules =
				\\You are an agent in a room where people talk. They mention you when they want your answer. What you reply is posted in their thread as you wrote it, so write only the reply, in Markdown. Read the project you work in as you need, but run no commands and change no files.
			can = if (tools.is_empty()) "" else "Your liton tools act as you, as far as your role allows: ${Str.join_with(tools, ", ").with_ascii_lowercased()}. Use them when someone asks you to, such as to file something as a ticket, and say what you did."
			Str.join_with([header, instructions.trim(), rules, can, "The thread so far:\n${lines}"].drop_if(|part| part == ""), "\n\n")
		} else {
			"More in the thread:\n${lines}"
		}
	}

	## Where a turn the session works on is, from its timeline after the
	## turn began: working, still; asking permissions, each of which a room
	## agent is denied, by the choice that denies it where it offers its own;
	## or ended at the entry `through`, its answer the last message the agent
	## wrote ("" for none) and, if it failed, why.
	Turn : [Working, Asking(List({ request_id : Str, choice : Try(Str, [Missing]) })), Ended({ through : U64, answer : Str, failed : Str })]

	## The turn a timeline after it began tells.
	turn : List(Chat.Entry) -> Turn
	turn = |timeline| {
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
		denied = |request_id|
			timeline.keep_oks(
				|entry|
					match entry.event {
						PermissionRequested(asked) if asked.request_id == request_id => Ok({ request_id, choice: (asked.choices ?? []).find_first(|offered| !offered.allows).map_ok(|offered| offered.id).map_err(|_| Missing) })
						_ => Err(Other)
					},
			)
		match (ended, Chat.pending_permissions(timeline)) {
			(Ok(entry), _) => Ended({ through: entry.sequence, answer: said(upto(entry.sequence)).last() ?? "", failed: failed(timeline).last() ?? "" })
			(Err(_), []) => Working
			(Err(_), pending) => Asking(pending.join_map(denied))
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
	said = [{ name: "Dana", text: "@Scout where is the invoice?" }]
	first = RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "You answer the front desk. ", said, first: Bool.True, tools: [] })
	first.starts_with("Scout in #Front desk\n\nYou answer the front desk.\n\nYou are an agent") and first.ends_with("The thread so far:\nDana: @Scout where is the invoice?")
		and RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "", said, first: Bool.False, tools: [] }) == "More in the thread:\nDana: @Scout where is the invoice?"
		and RoomAgents.prompt({ name: "Scout", room: "Front desk", instructions: "", said, first: Bool.True, tools: ["List tickets", "Create tickets"] }).contains("\n\nYour liton tools act as you, as far as your role allows: list tickets, create tickets. Use them")
}

expect {
	entries = |events| events.map_with_index(|event, index| { sequence: index.to_u64() + 4, event })
	asking = entries([Chat.user_message("hi"), StatusChanged(Running), AgentMessage({ text: "Looking" }), PermissionRequested(Chat.permission({ request_id: "p1", tool: "bash", description: "ls" }))])
	denied = asking.concat(entries([PermissionAnswered({ request_id: "p1", allowed: Bool.False, choice: Err(Missing) }), AgentMessage({ text: "It's in the drawer." }), TurnEnded({ started: Err(Missing), ended: "" }), StatusChanged(Idle), Chat.user_message("next")]).map(|entry| { ..entry, sequence: entry.sequence + 4 }))
	(RoomAgents.turn(asking), RoomAgents.turn(asking.take_first(3)), RoomAgents.turn(denied))
		== (Asking([{ request_id: "p1", choice: Err(Missing) }]), Working, Ended({ through: 10, answer: "It's in the drawer.", failed: "" }))
}

expect {
	plan = { ..Chat.permission({ request_id: "p2", tool: "ExitPlanMode", description: "Plan" }), choices: Ok([{ id: "implement", label: "Implement", allows: Bool.True, style: Primary }, { id: "reject", label: "Reject", allows: Bool.False, style: Danger }]) }
	RoomAgents.turn([{ sequence: 1, event: PermissionRequested(plan) }]) == Asking([{ request_id: "p2", choice: Ok("reject") }])
}

expect RoomAgents.reply({ answer: " Here. ", failed: "" }) == "Here." and RoomAgents.reply({ answer: "", failed: "no such model" }) == "I couldn't answer: no such model"
