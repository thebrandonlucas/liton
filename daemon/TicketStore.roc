import cap.Tickets

## The tickets the daemon keeps in its own tables, as `tickets.v1` shows
## them, provider `tickets`: projects, each a source whose tickets are
## named by its prefix and a number, as `LIT-12`, and move between one set
## of statuses.
TicketStore := [].{

	## The provider the daemon's tickets are named by.
	provider : Str
	provider = "tickets"

	## A project as its row keeps it, `repo` the workspaces.v1 project its
	## tickets are worked in, "" for none.
	Project : { id : Str, name : Str, prefix : Str, repo : Str }

	## A ticket as its row keeps it: `seq` names it across projects,
	## `number` within its own; `assignees` are people's ids.
	Kept : { seq : I64, project : Project, number : I64, title : Str, body : Str, status : Str, labels : List(Str), assignees : List(Str), updated : Str }

	## The statuses every project's tickets move between, a new one Todo.
	statuses : List(Tickets.Status)
	statuses = [
		{ id: "backlog", name: "Backlog", kind: Open },
		{ id: "todo", name: "Todo", kind: Open },
		{ id: "in_progress", name: "In progress", kind: Started },
		{ id: "in_review", name: "In review", kind: Started },
		{ id: "done", name: "Done", kind: Done },
		{ id: "canceled", name: "Canceled", kind: Canceled },
	]

	## The status a new ticket starts in.
	new_status : Str
	new_status = "todo"

	## The source a project is.
	source_id : Project -> Str
	source_id = |project| "${TicketStore.provider}/${project.id}"

	## The project id a source names, if it is one of the daemon's.
	project_of : Str -> Try(Str, [NotOurs])
	project_of = |source| if (source.starts_with("${TicketStore.provider}/")) Ok(source.drop_prefix("${TicketStore.provider}/")) else Err(NotOurs)

	## Where the daemon serves the images its tickets show, each by its id.
	image_route : Str
	image_route = "/liton/v1/tickets/images/"

	## The most an image attached to a ticket holds: 10 MB, as a chat
	## message's attachments together.
	image_limit : U64
	image_limit = 10 * 1024 * 1024

	## The kinds of image a ticket keeps: those a browser shows and can't
	## run, so no SVG.
	image_types : List(Str)
	image_types = ["image/png", "image/jpeg", "image/gif", "image/webp", "image/avif"]

	## The bytes of an image an AttachImage sends as `mime_type` and base64
	## `data`, or why the daemon won't keep it.
	image_bytes : Str, Str -> Try(List(U8), Str)
	image_bytes = |mime_type, data|
		if !TicketStore.image_types.contains(mime_type) {
			Err("a ticket keeps PNG, JPEG, GIF, WebP and AVIF images, not ${mime_type}")
		} else {
			match TicketStore.from_base64(data) {
				Err(Invalid) => Err("the image isn't in base64")
				Ok(bytes) if bytes.len() > TicketStore.image_limit => Err("an image attaches up to 10 MB")
				Ok(bytes) => Ok(bytes)
			}
		}

	## The bytes base64 `text` holds, its padding optional.
	from_base64 : Str -> Try(List(U8), [Invalid])
	from_base64 = |text| {
		padded = text.to_utf8()
		symbols = padded.take_first(padded.len() - (if (padded.ends_with(['=', '='])) 2 else if (padded.ends_with(['='])) 1 else 0))
		sextet = |symbol| (if (symbol >= 'A' and symbol <= 'Z') symbol - 'A' else if (symbol >= 'a' and symbol <= 'z') symbol - 'a' + 26 else if (symbol >= '0' and symbol <= '9') symbol - '0' + 52 else if (symbol == '+') 62 else if (symbol == '/') 63 else 64).to_u32()
		var $bytes = []
		var $start = 0
		var $valid = symbols.len() % 4 != 1
		while $valid and $start < symbols.len() {
			start = $start
			at = |index| if (start + index < symbols.len()) sextet(symbols.get(start + index) ?? 0) else 0
			count = symbols.len() - start
			$valid = at(0) < 64 and at(1) < 64 and at(2) < 64 and at(3) < 64
			value = at(0) * 262144 + at(1) * 4096 + at(2) * 64 + at(3)
			$bytes = $bytes.append((value // 65536).to_u8_wrap())
			$bytes = if (count > 2) $bytes.append((value // 256 % 256).to_u8_wrap()) else $bytes
			$bytes = if (count > 3) $bytes.append((value % 256).to_u8_wrap()) else $bytes
			$start = start + 4
		}
		if ($valid) Ok($bytes) else Err(Invalid)
	}

	## The id of the ticket `seq`.
	id_of : I64 -> Str
	id_of = |seq| "${TicketStore.provider}/${seq.to_str()}"

	## The `seq` a ticket id names, if it is one of the daemon's.
	seq_of : Str -> Try(I64, [NotOurs])
	seq_of = |ticket_id| if (ticket_id.starts_with("${TicketStore.provider}/")) I64.from_str(ticket_id.drop_prefix("${TicketStore.provider}/")).map_err(|_| NotOurs) else Err(NotOurs)

	## The key of the ticket numbered `number` of `project`, as `LIT-12`.
	key : Project, I64 -> Str
	key = |project, number| "${project.prefix}-${number.to_str()}"

	## The prefix a project named `name` gets unless it names one: the first
	## three letters of a one-word name, else its words' initials, up to
	## four, as `LIT` for liton and `KB` for Kai box.
	prefix_of : Str -> Str
	prefix_of = |name| {
		spaced = name.to_utf8().map(|byte| if (byte >= 'a' and byte <= 'z') byte - 32 else if ((byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9')) byte else ' ')
		words = Str.from_utf8_lossy(spaced).split_on(" ").drop_if(Str.is_empty).drop_if(|word| !TicketStore.starts_with_letter(word))
		match words {
			[word] => Str.from_utf8_lossy(word.to_utf8().take_first(3))
			_ => Str.from_utf8_lossy(words.fold([], |initials, word| initials.concat(word.to_utf8().take_first(1))).take_first(4))
		}
	}

	## Whether `text` starts with a capital letter.
	starts_with_letter : Str -> Bool
	starts_with_letter = |text|
		match text.to_utf8().first() {
			Ok(byte) => byte >= 'A' and byte <= 'Z'
			Err(_) => Bool.False
		}

	## The prefix a CreateProject asks for: the one it names, in capitals, or
	## else the one its name makes.
	prefix_asked : { name : Str, prefix : Str } -> Str
	prefix_asked = |{ name, prefix }| if (prefix.trim() == "") TicketStore.prefix_of(name) else Str.from_utf8_lossy(prefix.trim().to_utf8().map(|byte| if (byte >= 'a' and byte <= 'z') byte - 32 else byte))

	## Why a CreateTicket, CreateProject, LinkRepo or AttachImage can't be made among
	## `projects`, if it can't. A prefix is 1 to 6 capitals and digits, a capital first, and
	## one project's alone.
	refusal : List(Project), Tickets.Request -> Try({}, Str)
	refusal = |projects, request|
		match request {
			CreateTicket({ title, .. }) if title.trim() == "" => Err(Tickets.refusal(EmptyTitle))
			CreateTicket({ source, .. }) =>
				match TicketStore.project_of(source) {
					Ok(project_id) if projects.any(|project| project.id == project_id) => Ok({})
					_ => Err("there is no project ${source}")
				}
			LinkRepo({ source, .. }) | AttachImage({ source, .. }) =>
				match TicketStore.project_of(source) {
					Ok(project_id) if projects.any(|project| project.id == project_id) => Ok({})
					_ => Err("there is no project ${source}")
				}
			CreateProject({ name, .. }) if name.trim() == "" => Err("a project needs a name")
			CreateProject(asked) => {
				prefix = TicketStore.prefix_asked(asked)
				bytes = prefix.to_utf8()
				if bytes.is_empty() or bytes.len() > 6 or !TicketStore.starts_with_letter(prefix) or !bytes.all(|byte| (byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9')) {
					Err("a prefix is 1 to 6 letters and digits, a letter first, as LIT")
				} else {
					match projects.find_first(|project| project.prefix == prefix) {
						Ok(taken) => Err("the prefix ${prefix} is ${taken.name}'s")
						Err(_) => Ok({})
					}
				}
			}
			_ => Ok({})
		}

	## A project as a source, of the `people` its tickets can be assigned to,
	## and `me`, the person asking.
	as_source : Project, List(Tickets.Person), Try(Tickets.Person, [Missing]) -> Tickets.Source
	as_source = |project, people, me| { id: TicketStore.source_id(project), provider: TicketStore.provider, name: project.name, url: "", me, people, statuses: TicketStore.statuses, repo: if (project.repo == "") Err(Missing) else Ok(project.repo) }

	## The sources and tickets a role limited to the projects named
	## `projects` sees: the daemon's own projects of those names, all for
	## none.
	scoped : List(Str), { sources : List(Tickets.Source), tickets : List(Tickets.Ticket) } -> { sources : List(Tickets.Source), tickets : List(Tickets.Ticket) }
	scoped = |projects, all|
		if projects.is_empty() {
			all
		} else {
			sources = all.sources.keep_if(|source| source.provider == TicketStore.provider and projects.contains(source.name))
			{ sources, tickets: all.tickets.keep_if(|shown| sources.any(|source| source.id == shown.summary.source)) }
		}

	## Why a role limited to the projects named `projects`, seeing `listing`
	## (`scoped`), may not make a request, and what it names: a ticket or
	## project it doesn't see, a new project, a repo or a session's link.
	scope_refusal : List(Str), Tickets.Listing, Tickets.Request -> Try({}, { subject : Str, why : Str })
	scope_refusal = |projects, listing, request| {
		seen = |source| if (listing.sources.any(|known| known.id == source)) Ok({}) else Err({ subject: source, why: "this device's role can't use the project ${source}" })
		if projects.is_empty() {
			Ok({})
		} else {
			match request {
				ListTickets(_) => Ok({})
				CreateTicket({ source, .. }) | AttachImage({ source, .. }) => seen(source)
				CreateProject({ name, .. }) => Err({ subject: name, why: "this device's role can't create projects" })
				LinkRepo({ source, .. }) => Err({ subject: source, why: "this device's role can't link a project to a repo" })
				Link({ session_id, .. }) | Unlink({ session_id }) => Err({ subject: session_id, why: "this device's role can't link sessions" })
				_ => {
					ticket_id = Tickets.ticket_of(request)
					if (listing.tickets.any(|listed| listed.id == ticket_id)) Ok({}) else Err({ subject: ticket_id, why: "this device's role can't use the ticket ${ticket_id}" })
				}
			}
		}
	}

	## What a host's ticket triaged into one of the daemon's own is told next
	## of its work, and the status it moves to there, from what it was told
	## last (`told`, "" for nothing yet): which of the daemon's tickets,
	## `linked_key`, tracks it, at once, its status left as it is (`status`
	## ""); being worked on once that ticket is started; fixed in its commit once Done with one, then
	## Done, available now, once the host runs a liton that has that commit
	## (`host_has_fix`); Done without a commit, or Canceled, as the daemon's.
	progress : { told : Str, linked_key : Str, status : Str, fixed_in : Str, host_has_fix : Bool } -> Try({ told : Str, status : Str, comment : Str }, [Stays])
	progress = |{ told, linked_key, status, fixed_in, host_has_fix }| {
		kind = TicketStore.statuses.find_first(|known| known.id == status).map_ok(|known| known.kind) ?? Open
		next =
			match kind {
				Canceled => { told: "canceled", status: "canceled", comment: "Not to be done: ${linked_key} was canceled." }
				Done if fixed_in == "" => { told: "done", status: "done", comment: "Done, as ${linked_key}." }
				Done if host_has_fix => { told: "available", status: "done", comment: "Available now: this box runs a liton with the fix (${fixed_in})." }
				Done => { told: "fixed:${fixed_in}", status: "in_review", comment: "Fixed in ${fixed_in}, as ${linked_key}. It is done once this box runs a liton with that commit." }
				Started if told == "" or told == "tracked" => { told: "started", status: "in_progress", comment: "Being worked on, as ${linked_key}." }
				Open if told == "" => { told: "tracked", status: "", comment: "Tracked as ${linked_key}. What becomes of it shows here." }
				_ => { told, status: "", comment: "" }
			}
		if (next.told == told) Err(Stays) else Ok(next)
	}

	## Whether `commit` names a git commit: 7 to 40 hex digits.
	is_commit : Str -> Bool
	is_commit = |commit| {
		bytes = commit.to_utf8()
		bytes.len() >= 7 and bytes.len() <= 40 and bytes.all(|byte| (byte >= '0' and byte <= '9') or (byte >= 'a' and byte <= 'f'))
	}

	## A kept ticket, its assignees named from `people`, with its `comments`.
	ticket : Kept, List(Tickets.Person), List(Tickets.Comment) -> Tickets.Ticket
	ticket = |kept, people, comments| {
		status = TicketStore.statuses.find_first(|known| known.id == kept.status) ?? { id: kept.status, name: kept.status, kind: Open }
		assignees = kept.assignees.map(|id| people.find_first(|person| person.id == id) ?? { id, name: id })
		summary = { id: TicketStore.id_of(kept.seq), provider: TicketStore.provider, source: TicketStore.source_id(kept.project), key: TicketStore.key(kept.project, kept.number), title: kept.title, url: "", status, assignees, labels: kept.labels, waiting_on: [], branch: Err(Missing), updated: kept.updated }
		{ summary, body: kept.body, comments }
	}
}

expect TicketStore.prefix_of("liton") == "LIT" and TicketStore.prefix_of("Kai box") == "KB" and TicketStore.prefix_of("my-cool web app") == "MCWA" and TicketStore.prefix_of("42") == ""
expect {
	projects = [{ id: "p1", name: "liton", prefix: "LIT", repo: "" }]
	(TicketStore.refusal(projects, CreateProject({ name: "Lit", prefix: "" })), TicketStore.refusal(projects, CreateProject({ name: "kai", prefix: "" })), TicketStore.refusal(projects, CreateProject({ name: "x", prefix: "9X" })).is_err(), TicketStore.refusal(projects, CreateTicket({ source: "tickets/p1", title: " ", body: "", labels: [] })).is_err(), TicketStore.refusal(projects, CreateTicket({ source: "tickets/p2", title: "Go", body: "", labels: [] })).is_err())
		== (Err("the prefix LIT is liton's"), Ok({}), Bool.True, Bool.True, Bool.True)
}
expect TicketStore.from_base64("aGk=") == Ok(['h', 'i']) and TicketStore.from_base64("aGk") == Ok(['h', 'i']) and TicketStore.from_base64("+/8=") == Ok([0xfb, 0xff]) and TicketStore.from_base64("YWJj") == Ok(['a', 'b', 'c']) and TicketStore.from_base64("a-b_") == Err(Invalid) and TicketStore.from_base64("A") == Err(Invalid)
expect TicketStore.image_bytes("image/png", "aGk=") == Ok(['h', 'i']) and TicketStore.image_bytes("image/svg+xml", "aGk=").is_err()

# A role limited to a project sees it alone, and is refused anything else.
expect {
	feedback = { id: "p1", name: "Feedback", prefix: "FB", repo: "" }
	office = { id: "p2", name: "Office", prefix: "OFF", repo: "" }
	made = |project, seq| TicketStore.ticket({ seq, project, number: 1, title: "Hi", body: "", status: "todo", labels: [], assignees: [], updated: "" }, [], [])
	all = { sources: [feedback, office].map(|project| TicketStore.as_source(project, [], Err(Missing))).append({ ..TicketStore.as_source(feedback, [], Err(Missing)), id: "LIT", provider: "mock" }), tickets: [made(feedback, 1), made(office, 2)] }
	seen = TicketStore.scoped(["Feedback"], all)
	listing = { sources: seen.sources, tickets: seen.tickets.map(|shown| shown.summary) }
	refused = |request| TicketStore.scope_refusal(["Feedback"], listing, request).map_err(|problem| problem.subject)
	seen.sources.map(|source| source.id) == ["tickets/p1"] and seen.tickets.map(|shown| shown.summary.id) == ["tickets/1"] and TicketStore.scoped([], all) == all
		and refused(Comment({ ticket_id: "tickets/1", body: "Hi" })) == Ok({}) and refused(SetStatus({ ticket_id: "tickets/2", status_id: "done" })) == Err("tickets/2")
		and refused(AttachImage({ source: "tickets/p2", name: "a.png", mime_type: "image/png", data: "" })) == Err("tickets/p2")
		and refused(CreateTicket({ source: "tickets/p1", title: "Go", body: "", labels: [] })) == Ok({}) and refused(CreateTicket({ source: "tickets/p2", title: "Go", body: "", labels: [] })) == Err("tickets/p2")
		and refused(CreateProject({ name: "Mine", prefix: "" })) == Err("Mine") and refused(Unlink({ session_id: "s1" })) == Err("s1")
		and TicketStore.scope_refusal([], listing, CreateProject({ name: "Mine", prefix: "" })) == Ok({})
}

# A host's ticket hears which ticket tracks it, then of the work once at
# each step, Done only once its liton has the fix.
expect {
	told = |was, status, fixed_in, host_has_fix| TicketStore.progress({ told: was, linked_key: "LIT-30", status, fixed_in, host_has_fix }).map_ok(|next| (next.told, next.status))
	told("", "todo", "", Bool.False) == Ok(("tracked", "")) and told("tracked", "todo", "", Bool.False) == Err(Stays) and told("tracked", "in_progress", "", Bool.False) == Ok(("started", "in_progress"))
		and told("tracked", "done", "", Bool.False) == Ok(("done", "done")) and told("", "in_progress", "", Bool.False) == Ok(("started", "in_progress")) and told("started", "in_review", "", Bool.False) == Err(Stays)
		and told("started", "done", "4250da7", Bool.False) == Ok(("fixed:4250da7", "in_review")) and told("fixed:4250da7", "done", "4250da7", Bool.False) == Err(Stays)
		and told("fixed:4250da7", "done", "4250da7", Bool.True) == Ok(("available", "done")) and told("available", "done", "4250da7", Bool.True) == Err(Stays)
		and told("started", "done", "", Bool.False) == Ok(("done", "done")) and told("", "canceled", "", Bool.False) == Ok(("canceled", "canceled"))
		and TicketStore.is_commit("4250da7") and !TicketStore.is_commit("HEAD") and !TicketStore.is_commit("4250DA7")
}
