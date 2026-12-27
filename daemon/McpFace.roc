import cap.Protocol
import cap.Rooms
import cap.Tickets
import Base64
import Documents
import Office

## The daemon's MCP face (docs/protocol.md, Agents): capabilities' calls as
## tools an agent's session uses over MCP's Streamable HTTP, JSON-RPC
## answered as JSON. Each tool makes one call of a capability, which the
## daemon checks as any client's, as the person the session's token is of.
McpFace := [].{

	## A tool: its name, what Settings and the session call it, the
	## capability its call is of, what it does, and its arguments' JSON
	## Schema; `posts` if it says something in a room, which an agent whose
	## replies are approved first doesn't get.
	Tool : { name : Str, title : Str, capability : Str, description : Str, schema : Str, posts : Bool }

	## Every tool the face has.
	tools : List(Tool)
	tools = {
		text = |description| { type: "string", description }
		ticket_id = text("The ticket's id, as `tickets/12`, which list_tickets gives")
		[
			{ name: "list_tickets", title: "List tickets", capability: "tickets.v1", posts: Bool.False, description: "Lists the open and started tickets, or every one with `closed`, whose key or title holds `text`, and the projects (sources) there are, each with its statuses.", schema: Json.to_str({ type: "object", properties: { text: text("Words the key or title holds, \"\" for any"), closed: { type: "boolean", description: "Also list done and canceled tickets" } } }) },
			{ name: "get_ticket", title: "Read a ticket", capability: "tickets.v1", posts: Bool.False, description: "Reads a ticket with its body and comments.", schema: Json.to_str({ type: "object", properties: { ticket_id }, required: ["ticket_id"] }) },
			{ name: "create_ticket", title: "Create tickets", capability: "tickets.v1", posts: Bool.False, description: "Creates a ticket in a project, its body in Markdown, and answers its id and key.", schema: Json.to_str({ type: "object", properties: { project: text("The project's source id, as `tickets/4f2a…`, which list_tickets gives"), title: text("A short title"), body: text("What it is about, in Markdown"), labels: { type: "array", items: { type: "string" } } }, required: ["project", "title"] }) },
			{ name: "comment_on_ticket", title: "Comment on tickets", capability: "tickets.v1", posts: Bool.False, description: "Adds a comment, in Markdown, to a ticket.", schema: Json.to_str({ type: "object", properties: { ticket_id, body: text("The comment, in Markdown") }, required: ["ticket_id", "body"] }) },
			{ name: "move_ticket", title: "Move tickets", capability: "tickets.v1", posts: Bool.False, description: "Moves a ticket to another of its project's statuses, as `in_progress` or `done`.", schema: Json.to_str({ type: "object", properties: { ticket_id, status_id: text("The status's id, of the project's statuses list_tickets gives") }, required: ["ticket_id", "status_id"] }) },
			{ name: "list_rooms", title: "List rooms", capability: "rooms.v1", posts: Bool.False, description: "Lists the rooms there are, with their ids.", schema: Json.to_str({ type: "object", properties: {} }) },
			{ name: "read_file", title: "Read files in rooms", capability: "rooms.v1", posts: Bool.False, description: "Reads a file someone attached to a message in a room, by the file id the thread names: a text file's text, a Word document's (.docx) or a presentation's (.pptx) text in Markdown, a spreadsheet's (.xlsx) sheets as CSV with the formulas its cells hold, a ZIP archive's (.zip) files listed with the text of each of these it holds, and a PDF or an image as itself.", schema: Json.to_str({ type: "object", properties: { file_id: text("The file's id, as the thread names it") }, required: ["file_id"] }) },
			{ name: "attach_file", title: "Attach files to replies", capability: "rooms.v1", posts: Bool.False, description: "Makes a file and attaches it to your reply in this thread, for people to download: Markdown (.md), text (.txt) or CSV (.csv) as you write it in `content`; a Word document (.docx) or a PDF (.pdf) from Markdown in `content`, its headings, paragraphs, **bold**, *italic*, lists and tables; or a spreadsheet (.xlsx) from `sheets`, each a name and rows of cells, a cell that is a number kept as one and one starting with = a formula, the first row bold. Up to 10 MB. Say in your reply what you attached.", schema: Json.to_str({ type: "object", properties: { name: text("The file's name with its extension, as quote.pdf or estimate.xlsx"), content: text("The file's text, in Markdown for .md, .docx and .pdf"), sheets: { type: "array", description: "A spreadsheet's sheets, for .xlsx, or one sheet's rows for .csv", items: { type: "object", properties: { name: text("The sheet's name"), rows: { type: "array", items: { type: "array", items: { type: "string" } } } }, required: ["rows"] } } }, required: ["name"] }) },
			{ name: "read_notes", title: "Read room notes", capability: "rooms.v1", posts: Bool.False, description: "Lists the notes of this thread's room: the decisions, parameters and standing instructions saved in its threads, each with its id, who saved it, when and in which thread.", schema: Json.to_str({ type: "object", properties: {} }) },
			{ name: "save_note", title: "Save room notes", capability: "rooms.v1", posts: Bool.False, description: "Saves a note of this thread's room, which you are given in each of its threads: a decision, a parameter or a standing instruction, as it was agreed. With `note_id` it rewrites that note, and deletes it when `text` is \"\". Answers the note's id.", schema: Json.to_str({ type: "object", properties: { text: text("What was decided, on its own, as \"Quotes are in euros, VAT excluded\""), note_id: text("The id of a note to rewrite, which read_notes gives") }, required: ["text"] }) },
			{ name: "search_messages", title: "Search rooms", capability: "rooms.v1", posts: Bool.False, description: "Searches the messages of this thread's room, or of another room you can see, for words they or the names of the files they carry hold, the latest first.", schema: Json.to_str({ type: "object", properties: { query: text("The words to look for"), room_id: text("Another room's id, which list_rooms gives") }, required: ["query"] }) },
			{ name: "send_message", title: "Post in rooms", capability: "rooms.v1", posts: Bool.True, description: "Posts a message, in Markdown, at the top of a room you are a member of.", schema: Json.to_str({ type: "object", properties: { room_id: text("The room's id, which list_rooms gives"), text: text("The message, in Markdown") }, required: ["room_id", "text"] }) },
		]
	}

	## The tools of a person whose role allows the capabilities `allowed`
	## does, without those that post when their replies are `held` for
	## approval.
	offered : (Str -> Bool), Bool -> List(Tool)
	offered = |allowed, held| McpFace.tools.keep_if(|tool| allowed(tool.capability) and !(held and tool.posts))

	## A JSON-RPC request's id, written back as it came.
	Id : [Number(I64), Text(Str)]

	## A JSON-RPC message the face is sent: a request, its method and id,
	## or a notification, which answers nothing.
	Message : [Request({ id : Id, method : Str }), Notification]

	## The message `body` is, or why it isn't one.
	message : Str -> Try(Message, Str)
	message = |body| {
		numbered : Try({ id : I64, method : Str }, _)
		numbered = Json.parse(body)
		named : Try({ id : Str, method : Str }, _)
		named = Json.parse(body)
		notified : Try({ method : Str }, _)
		notified = Json.parse(body)
		match (numbered, named, notified) {
			(Ok({ id, method }), _, _) => Ok(Request({ id: Number(id), method }))
			(_, Ok({ id, method }), _) => Ok(Request({ id: Text(id), method }))
			(_, _, Ok(_)) => Ok(Notification)
			_ => Err("expected one JSON-RPC message, such as {\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/list\"}")
		}
	}

	## The answer to the request `id` with the JSON `result`.
	result : Id, Str -> Str
	result = |id, json| "{\"jsonrpc\":\"2.0\",\"id\":${McpFace.id_json(id)},\"result\":${json}}"

	## The answer to the request `id` that it failed, with JSON-RPC's `code`.
	error : Id, I64, Str -> Str
	error = |id, code, why| "{\"jsonrpc\":\"2.0\",\"id\":${McpFace.id_json(id)},\"error\":${Json.to_str({ code, message: why })}}"

	## The answer to a message that isn't JSON-RPC, which has no id.
	malformed : Str -> Str
	malformed = |why| "{\"jsonrpc\":\"2.0\",\"id\":null,\"error\":${Json.to_str({ code: -32700.I64, message: why })}}"

	id_json : Id -> Str
	id_json = |id|
		match id {
			Number(number) => number.to_str()
			Text(named) => Json.to_str(named)
		}

	## What `initialize` answers: the protocol version the client asked for,
	## that the face has tools, and who it acts as.
	initialized : Str, Str -> Str
	initialized = |body, name| {
		asked : Try({ params : { protocolVersion : Str } }, _)
		asked = Json.parse(body)
		version = asked.map_ok(|given| given.params.protocolVersion) ?? "2025-06-18"
		Json.to_str({ protocolVersion: version, capabilities: { tools: { listChanged: Bool.False } }, serverInfo: { name: "liton", version: "1" }, instructions: "liton's tools act as ${name}, and do what ${name}'s role allows." })
	}

	## What `tools/list` answers: the tools offered.
	listed : List(Tool) -> Str
	listed = |shown| {
		described = shown.map(|tool| "{\"name\":${Json.to_str(tool.name)},\"title\":${Json.to_str(tool.title)},\"description\":${Json.to_str(tool.description)},\"inputSchema\":${tool.schema}}")
		"{\"tools\":[${Str.join_with(described, ",")}]}"
	}

	## The tool a `tools/call` names.
	tool_named : Str -> Str
	tool_named = |body| {
		asked : Try({ params : { name : Str } }, _)
		asked = Json.parse(body)
		asked.map_ok(|given| given.params.name) ?? ""
	}

	## The /liton/v1/call a `tools/call` of `tool` makes, from its
	## arguments in `body`, or why its arguments don't make one.
	call : Tool, Str -> Try(Str, Str)
	call = |tool, body| {
		wrong = Err("${tool.name} takes ${tool.schema}")
		tickets = |asked| {
			made : Protocol.Call(Tickets.Request)
			made = { capability: "tickets.v1", provider: Err(Missing), request: asked }
			Ok(Json.to_str(made))
		}
		rooms = |asked| {
			made : Protocol.Call(Rooms.Request)
			made = { capability: "rooms.v1", provider: Err(Missing), request: asked }
			Ok(Json.to_str(made))
		}
		match tool.name {
			"list_tickets" => {
				given : Try({ params : { arguments : { text : Try(Str, [Missing]), closed : Try(Bool, [Missing]) } } }, _)
				given = Json.parse(body)
				{ text, closed } = given.map_ok(|asked| asked.params.arguments) ?? { text: Err(Missing), closed: Err(Missing) }
				tickets(ListTickets({ ..Tickets.open, kinds: if (closed == Ok(Bool.True)) [] else Tickets.open.kinds, text: text ?? "" }))
			}
			"get_ticket" => {
				given : Try({ params : { arguments : { ticket_id : Str } } }, _)
				given = Json.parse(body)
				match given {
					Ok({ params: { arguments } }) => tickets(GetTicket(arguments))
					Err(_) => wrong
				}
			}
			"create_ticket" => {
				given : Try({ params : { arguments : { project : Str, title : Str, body : Try(Str, [Missing]), labels : Try(List(Str), [Missing]) } } }, _)
				given = Json.parse(body)
				match given {
					Ok({ params: { arguments } }) => tickets(CreateTicket({ source: arguments.project, title: arguments.title, body: arguments.body ?? "", labels: arguments.labels ?? [] }))
					Err(_) => wrong
				}
			}
			"comment_on_ticket" => {
				given : Try({ params : { arguments : { ticket_id : Str, body : Str } } }, _)
				given = Json.parse(body)
				match given {
					Ok({ params: { arguments } }) => tickets(Comment(arguments))
					Err(_) => wrong
				}
			}
			"move_ticket" => {
				given : Try({ params : { arguments : { ticket_id : Str, status_id : Str } } }, _)
				given = Json.parse(body)
				match given {
					Ok({ params: { arguments } }) => tickets(SetStatus(arguments))
					Err(_) => wrong
				}
			}
			"list_rooms" => rooms(ListRooms)
			"send_message" => {
				given : Try({ params : { arguments : { room_id : Str, text : Str } } }, _)
				given = Json.parse(body)
				match given {
					Ok({ params: { arguments } }) => rooms(Send({ room_id: arguments.room_id, text: arguments.text, place: TopLevel, mentions: [], files: Err(Missing) }))
					Err(_) => wrong
				}
			}
			_ => Err("there is no tool ${tool.name}")
		}
	}

	## The file a `read_file` call asks for, by its id, or why its
	## arguments name none.
	file_asked : Str -> Try(Str, Str)
	file_asked = |body| {
		given : Try({ params : { arguments : { file_id : Str } } }, _)
		given = Json.parse(body)
		given.map_ok(|asked| asked.params.arguments.file_id).map_err(|_| "read_file takes {\"file_id\"}")
	}

	## The file an `attach_file` call asks to make, or why its arguments
	## don't ask for one.
	file_made : Str -> Try(Office.Asked, Str)
	file_made = |body| {
		given : Try({ params : { arguments : { name : Str, content : Try(Str, [Missing]), sheets : Try(List({ name : Try(Str, [Missing]), rows : List(List(Str)) }), [Missing]) } } }, _)
		given = Json.parse(body)
		match given {
			Ok({ params: { arguments } }) => Ok({ name: arguments.name, content: arguments.content ?? "", sheets: (arguments.sheets ?? []).map(|sheet| { name: sheet.name ?? "", rows: sheet.rows }) })
			Err(_) => Err("attach_file takes {\"name\", \"content\"?, \"sheets\"?: [{\"name\", \"rows\": [[\"cell\", …], …]}]}, each cell a string")
		}
	}

	## The note a `save_note` call asks to save, or why its arguments
	## don't ask for one.
	note_asked : Str -> Try({ text : Str, note_id : Str }, Str)
	note_asked = |body| {
		given : Try({ params : { arguments : { text : Str, note_id : Try(Str, [Missing]) } } }, _)
		given = Json.parse(body)
		given.map_ok(|asked| { text: asked.params.arguments.text, note_id: asked.params.arguments.note_id ?? "" }).map_err(|_| "save_note takes {\"text\", \"note_id\"?}")
	}

	## What a `search_messages` call looks for, and in which room, if not
	## the thread's; or why its arguments don't say.
	search_asked : Str -> Try({ query : Str, room_id : Str }, Str)
	search_asked = |body| {
		given : Try({ params : { arguments : { query : Str, room_id : Try(Str, [Missing]) } } }, _)
		given = Json.parse(body)
		match given {
			Ok({ params: { arguments } }) if arguments.query.trim() != "" => Ok({ query: arguments.query.trim(), room_id: arguments.room_id ?? "" })
			_ => Err("search_messages takes {\"query\", \"room_id\"?}, the words to look for")
		}
	}

	## What a `search_messages` call answers: each message found in the room
	## `room`, the latest first, where it is, by whom and when, with the
	## files it carries.
	found : Str, List({ id : Str, root : Str, by : Str, time : Str, text : Str, files : List(Str) }) -> Str
	found = |room, messages|
		if messages.is_empty() {
			"Nothing in #${room} says that."
		} else {
			shown = messages.map(
				|said| {
					place = if (said.root == "") "at the top level" else "in the thread of ${said.root}"
					carries = if (said.files.is_empty()) "" else " [files: ${Str.join_with(said.files, ", ")}]"
					"- ${said.id}, ${place}, ${said.by} at ${said.time}: ${said.text}${carries}"
				},
			)
			"In #${room}, the latest first:\n${Str.join_with(shown, "\n")}"
		}

	## What a `read_file` call of the file `name` answers: its text, or an
	## image or a PDF as itself, for the model to read, beside its name; an
	## error if it can't be read.
	file_read : { name : Str, mime_type : Str, bytes : List(U8) } -> Str
	file_read = |file| {
		named = { type: "text", text: "${file.name}, ${file.bytes.len().to_str()} bytes:" }
		match Documents.read(file) {
			Text(text) => Json.to_str({ content: [{ type: "text", text: "${named.text}\n\n${text}" }], isError: Bool.False })
			Image => "{\"content\":[${Json.to_str(named)},${Json.to_str({ type: "image", mimeType: file.mime_type, data: Base64.encoded(file.bytes) })}],\"isError\":false}"
			Pdf => "{\"content\":[${Json.to_str(named)},${Json.to_str({ type: "resource", resource: { uri: "liton:///room-files/${file.name}", mimeType: "application/pdf", blob: Base64.encoded(file.bytes) } })}],\"isError\":false}"
			Unreadable(why) => McpFace.called_failed(why)
		}
	}

	## What a `tools/call` answers that failed, saying why.
	called_failed : Str -> Str
	called_failed = |why| Json.to_str({ content: [{ type: "text", text: why }], isError: Bool.True })

	## What a `tools/call` answers: the call's answer as text, an error if
	## the call failed or was rejected.
	called : Str -> Str
	called = |answer| Json.to_str({ content: [{ type: "text", text: answer }], isError: McpFace.failed(answer) })

	## Whether a call's answer says it failed or was rejected.
	failed : Str -> Bool
	failed = |answer| answer.starts_with("{\"Err\"") or answer.starts_with("{\"Ok\":{\"Rejected\"")

	## A `tools/call` of `tool` with the JSON `arguments`, as an MCP client
	## sends it.
	request : I64, Str, Str -> Str
	request = |id, tool, arguments| "{\"jsonrpc\":\"2.0\",\"id\":${id.to_str()},\"method\":\"tools/call\",\"params\":{\"name\":${Json.to_str(tool)},\"arguments\":${arguments}}}"

	## What an answer to a `tools/call` says, and whether it failed: its
	## text, or a JSON-RPC error's message.
	outcome : Str -> { text : Str, failed : Bool }
	outcome = |answer| {
		resulted : Try({ result : { content : List({ text : Str }), isError : Bool } }, _)
		resulted = Json.parse(answer)
		erred : Try({ error : { message : Str } }, _)
		erred = Json.parse(answer)
		match (resulted, erred) {
			(Ok({ result: given }), _) => { text: Str.join_with(given.content.map(|part| part.text), "\n"), failed: given.isError }
			(_, Ok({ error: given })) => { text: given.message, failed: Bool.True }
			_ => { text: answer, failed: Bool.True }
		}
	}
}

expect {
	rooms_only = McpFace.offered(|capability| capability == "rooms.v1", Bool.False).map(|tool| tool.name)
	held = McpFace.offered(|_| Bool.True, Bool.True).map(|tool| tool.name)
	rooms_only == ["list_rooms", "read_file", "attach_file", "read_notes", "save_note", "search_messages", "send_message"] and !held.contains("send_message") and held.contains("create_ticket") and McpFace.offered(|_| Bool.False, Bool.False) == []
}

expect McpFace.message("{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/list\"}") == Ok(Request({ id: Number(3), method: "tools/list" }))
expect McpFace.message("{\"jsonrpc\":\"2.0\",\"id\":\"a\",\"method\":\"ping\"}") == Ok(Request({ id: Text("a"), method: "ping" }))
expect McpFace.message("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}") == Ok(Notification)
expect McpFace.message("[]").is_err()

expect McpFace.result(Text("a"), "{}") == "{\"jsonrpc\":\"2.0\",\"id\":\"a\",\"result\":{}}" and McpFace.error(Number(2), -32602, "no") == "{\"jsonrpc\":\"2.0\",\"id\":2,\"error\":{\"code\":-32602,\"message\":\"no\"}}"

expect McpFace.initialized("{\"params\":{\"protocolVersion\":\"2025-03-26\"}}", "Scout").starts_with("{\"capabilities\":{\"tools\":{\"listChanged\":false}},\"instructions\":\"liton's tools act as Scout") and McpFace.initialized("{\"params\":{\"protocolVersion\":\"2025-03-26\"}}", "Scout").ends_with("\"protocolVersion\":\"2025-03-26\",\"serverInfo\":{\"name\":\"liton\",\"version\":\"1\"}}")

expect {
	tool = McpFace.tools.find_first(|offered| offered.name == "list_rooms") ?? { name: "", title: "", capability: "", description: "", schema: "", posts: Bool.False }
	McpFace.listed([tool]) == "{\"tools\":[{\"name\":\"list_rooms\",\"title\":\"List rooms\",\"description\":\"Lists the rooms there are, with their ids.\",\"inputSchema\":{\"properties\":{},\"type\":\"object\"}}]}"
}

# The calls a tool's arguments make, as a client of /liton/v1/call sends them.
expect {
	made : Str, Str -> Try(Str, Str)
	made = |name, arguments|
		match McpFace.tools.find_first(|tool| tool.name == name) {
			Ok(tool) => McpFace.call(tool, McpFace.request(1, name, arguments))
			Err(_) => Err("no tool")
		}
	made("create_ticket", "{\"project\":\"tickets/p1\",\"title\":\"Printer jams\"}") == Ok("{\"capability\":\"tickets.v1\",\"request\":{\"CreateTicket\":{\"body\":\"\",\"labels\":[],\"source\":\"tickets/p1\",\"title\":\"Printer jams\"}}}")
		and made("move_ticket", "{\"ticket_id\":\"tickets/3\",\"status_id\":\"done\"}") == Ok("{\"capability\":\"tickets.v1\",\"request\":{\"SetStatus\":{\"status_id\":\"done\",\"ticket_id\":\"tickets/3\"}}}")
		and made("list_tickets", "{}") == Ok("{\"capability\":\"tickets.v1\",\"request\":{\"ListTickets\":{\"assignee\":\"Anyone\",\"kinds\":[\"Open\",\"Started\"],\"label\":\"\",\"sources\":[],\"text\":\"\"}}}")
		and made("send_message", "{\"room_id\":\"front-desk\",\"text\":\"Hi\"}") == Ok("{\"capability\":\"rooms.v1\",\"request\":{\"Send\":{\"mentions\":[],\"place\":\"TopLevel\",\"room_id\":\"front-desk\",\"text\":\"Hi\"}}}")
		and made("get_ticket", "{}").is_err()
}

expect {
	answered = McpFace.result(Number(1), McpFace.called("{\"Err\":{\"code\":\"Refused\",\"message\":\"no\"}}"))
	McpFace.outcome(answered) == { text: "{\"Err\":{\"code\":\"Refused\",\"message\":\"no\"}}", failed: Bool.True }
		and McpFace.outcome(McpFace.error(Number(1), -32602, "no tool")) == { text: "no tool", failed: Bool.True }
		and McpFace.outcome(McpFace.result(Number(1), McpFace.called("{\"Ok\":{\"Created\":{\"id\":\"tickets/1\",\"key\":\"LIT-1\"}}}"))).failed == Bool.False
}

expect McpFace.file_asked(McpFace.request(1, "read_file", "{\"file_id\":\"f1\"}")) == Ok("f1") and McpFace.file_asked(McpFace.request(1, "read_file", "{}")).is_err()

expect {
	read = |name, mime_type, bytes| McpFace.outcome(McpFace.result(Number(1), McpFace.file_read({ name, mime_type, bytes })))
	read("rows.csv", "text/csv", "a,b".to_utf8()) == { text: "rows.csv, 3 bytes:\n\na,b", failed: Bool.False }
		and read("x.bin", "", [0xff]).failed
		and McpFace.file_read({ name: "shot.png", mime_type: "image/png", bytes: "hi".to_utf8() }).contains("{\"data\":\"aGk=\",\"mimeType\":\"image/png\",\"type\":\"image\"}")
		and McpFace.file_read({ name: "quote.pdf", mime_type: "application/pdf", bytes: "hi".to_utf8() }).contains("\"resource\":{\"blob\":\"aGk=\",\"mimeType\":\"application/pdf\"")
}

expect McpFace.file_made(McpFace.request(1, "attach_file", "{\"name\":\"e.xlsx\",\"sheets\":[{\"rows\":[[\"Item\",\"Price\"]]}]}")) == Ok({ name: "e.xlsx", content: "", sheets: [{ name: "", rows: [["Item", "Price"]] }] })
	and McpFace.file_made(McpFace.request(1, "attach_file", "{\"name\":\"e.xlsx\",\"sheets\":[{\"rows\":[[1]]}]}")).is_err()

expect McpFace.note_asked(McpFace.request(1, "save_note", "{\"text\":\"In euros\"}")) == Ok({ text: "In euros", note_id: "" }) and McpFace.note_asked(McpFace.request(1, "save_note", "{\"note_id\":\"n1\"}")).is_err()

expect {
	asked = |arguments| McpFace.search_asked(McpFace.request(1, "search_messages", arguments))
	asked("{\"query\":\" bolts \"}") == Ok({ query: "bolts", room_id: "" }) and asked("{\"query\":\"x\",\"room_id\":\"news\"}") == Ok({ query: "x", room_id: "news" }) and asked("{\"query\":\" \"}").is_err()
		and McpFace.found("Front desk", []) == "Nothing in #Front desk says that."
		and McpFace.found("Front desk", [{ id: "m2", root: "m1", by: "Dana", time: "2026-12-06T09:00:00.000Z", text: "Bolts are 0.25", files: ["prices.xlsx"] }]) == "In #Front desk, the latest first:\n- m2, in the thread of m1, Dana at 2026-12-06T09:00:00.000Z: Bolts are 0.25 [files: prices.xlsx]"
}
