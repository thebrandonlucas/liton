## What Tickets panes show of tickets.v1 (docs/protocol.md, Tickets): the
## `list` topic's sources and tickets, the tickets opened with their
## comments, and each session's link, as polls last answered them, with the
## requests on their way applied, so a change shows at once.
import cap.Tickets

TicketDesk := [].{

	## A request sent as `serial`, shown until the daemon refuses it, or
	## until the poll numbered `accepted` answers, the first sent after the
	## daemon accepted it (0 while it waits).
	Asked : { serial : U64, request : Tickets.Request, accepted : U64 }

	## A Tickets pane's filter.
	View : { pane : Str, filter : Tickets.Filter }

	## Which tickets Board panes show, as a Scopes pane picked: every one,
	## the user's, those assigned to nobody, a source's, every liton host's
	## project of a name, or those a view
	## saved passes.
	Scope : [All, Mine, Unassigned, Source(Str), Hosts(Str), Saved(Str)]

	## A filter saved by name, which this browser keeps.
	SavedView : { name : Str, filter : Tickets.Filter }

	## A Board pane's own filter, over its scope's, whether it shows the
	## ticket under the cursor `opened` in place of the list, and the
	## tickets selected.
	Board : { pane : Str, filter : Tickets.Filter, opened : Bool, selected : List(Str) }

	## A group of a Board's list, or a column of its board, by `key`: a kind
	## of status (`kind:Started`), or a status of one source (`status:<id>`).
	Group : { key : Str, title : Str, kind : Tickets.Kind, tickets : List(Tickets.Summary) }

	## `waiting` are requests to send once those before them are, as only
	## one goes at a time; they show at once too.
	## `dragged` is the ticket whose card is held on a Board, whether it has
	## moved since, and the group under the pointer, by its key, "" for none.
	## `composing` are the Board panes writing a new ticket, each with the
	## project it goes in ("" while naming a new one), and `editing` the
	## panes editing a ticket, each with the ticket.
	State : { listing : Tickets.Listing, opened : List(Tickets.Ticket), links : List(Tickets.Link), triage : Tickets.Triage, asked : List(Asked), waiting : List(Tickets.Request), views : List(View), scope : Scope, boards : List(Board), saved : List(SavedView), dragged : { ticket : Str, moved : Bool, over : Str }, composing : List({ pane : Str, source : Str }), editing : List({ pane : Str, ticket : Str }) }

	## No tickets, links, views or boards yet, scoped to All.
	initial : State
	initial = { listing: { sources: [], tickets: [] }, opened: [], links: [], triage: { links: [], fixed: [] }, asked: [], waiting: [], views: [], scope: All, boards: [], saved: [], dragged: { ticket: "", moved: Bool.False, over: "" }, composing: [], editing: [] }

	## A pane's view: its open and started tickets, until it changes them.
	view : State, Str -> View
	view = |desk, pane| desk.views.find_first(|shown| shown.pane == pane) ?? { pane, filter: Tickets.open }

	## `desk` with `change` made to pane `pane`'s view.
	with_view : State, Str, (View -> View) -> State
	with_view = |desk, pane, change| { ..desk, views: desk.views.drop_if(|shown| shown.pane == pane).append(change(TicketDesk.view(desk, pane))) }

	## Every ticket, whatever its status.
	everything : Tickets.Filter
	everything = { ..Tickets.open, kinds: [] }

	## A Board pane's board: every ticket, as a list, until it changes it.
	board : State, Str -> Board
	board = |desk, pane| desk.boards.find_first(|shown| shown.pane == pane) ?? { pane, filter: TicketDesk.everything, opened: Bool.False, selected: [] }

	## `desk` with `change` made to pane `pane`'s board.
	with_board : State, Str, (Board -> Board) -> State
	with_board = |desk, pane, change| { ..desk, boards: desk.boards.drop_if(|shown| shown.pane == pane).append(change(TicketDesk.board(desk, pane))) }

	## The filter of a scope: a saved view's, the user's or nobody's tickets,
	## a source's, or all of them.
	scope_filter : State, Scope -> Tickets.Filter
	scope_filter = |desk, scope|
		match scope {
			Saved(name) => desk.saved.find_first(|kept| kept.name == name).map_ok(|kept| kept.filter) ?? TicketDesk.everything
			All => TicketDesk.everything
			Mine => { ..TicketDesk.everything, assignee: Me }
			Unassigned => { ..TicketDesk.everything, assignee: Nobody }
			Source(source_id) => { ..TicketDesk.everything, sources: [source_id] }
			Hosts(name) => { ..TicketDesk.everything, sources: TicketDesk.hosts_sources(desk, name) }
		}

	## A Board pane's scope from its `scope` option: "" for the one a Scopes
	## pane picked, "All", every host's project of a name, as `*/Feedback`, or a
	## project by its name (`project_name`).
	pane_scope : State, Str -> Scope
	pane_scope = |desk, named|
		match named {
			"" => desk.scope
			"All" => All
			_ if named.starts_with("*/") => Hosts(named.drop_prefix("*/"))
			_ => Source(desk.listing.sources.find_first(|source| TicketDesk.project_name(source) == named).map_ok(|source| source.id) ?? named)
		}

	## The sources of every liton host's project named `name`, as
	## `box/Feedback`; one that is none, if no host has it, as no sources
	## would be every one.
	hosts_sources : State, Str -> List(Str)
	hosts_sources = |desk, name|
		match desk.listing.sources.keep_if(|source| source.provider.ends_with("/tickets") and source.name == name).map(|source| source.id) {
			[] => ["none"]
			ids => ids
		}

	## Whether a scope is every host's project of a name.
	across_hosts : Scope -> Bool
	across_hosts = |scope|
		match scope {
			Hosts(_) => Bool.True
			_ => Bool.False
		}

	## The host a ticket of a liton host is under, by its provider, as `box`.
	host_of : Tickets.Summary -> Str
	host_of = |ticket| ticket.provider.split_first("/").map_ok(|{ before, .. }| before) ?? ""

	## How a Board's `scope` option names a project: by its name, a host's
	## under the host's, as `box/Feedback`.
	project_name : Tickets.Source -> Str
	project_name = |source|
		match source.provider.split_first("/") {
			Ok({ before: host, .. }) => "${host}/${source.name}"
			Err(_) => source.name
		}

	## Whether a provider keeps tickets as liton does: the daemon's own, or a
	## liton host's, under its name, as `box/tickets`.
	kept_by_liton : Str -> Bool
	kept_by_liton = |provider| provider == "tickets" or provider.ends_with("/tickets")

	## A Board pane's filter: its scope's, narrowed by what its own sets.
	board_filter : State, Str, Scope -> Tickets.Filter
	board_filter = |desk, pane, scope| {
		scoped = TicketDesk.scope_filter(desk, scope)
		own = TicketDesk.board(desk, pane).filter
		{
			sources: if (own.sources.is_empty()) scoped.sources else own.sources,
			kinds: if (own.kinds.is_empty()) scoped.kinds else own.kinds,
			assignee: if (own.assignee == Anyone) scoped.assignee else own.assignee,
			label: if (own.label.is_empty()) scoped.label else own.label,
			text: if (own.text.is_empty()) scoped.text else own.text,
		}
	}

	## A Board pane's tickets in groups: listed, by the kind of their status,
	## those started first, leaving out kinds without tickets; on a board, in a
	## column for each status of its one source, else for each kind, those
	## open first. Kinds its filter leaves out have no column.
	groups : State, Str, Scope, [List, Board] -> List(Group)
	groups = |desk, pane, scope, layout| {
		filter = TicketDesk.board_filter(desk, pane, scope)
		tickets = TicketDesk.listed(desk, { pane, filter })
		by_kind = |kind| { key: "kind:${TicketDesk.kind_name(kind)}", title: TicketDesk.kind_name(kind), kind, tickets: tickets.keep_if(|ticket| ticket.status.kind == kind) }
		shown_kind = |kind| filter.kinds.is_empty() or filter.kinds.contains(kind)
		one_source = if (filter.sources.len() == 1) desk.listing.sources.find_first(|source| filter.sources == [source.id]) else if (desk.listing.sources.len() == 1) desk.listing.sources.first() else Err(NotFound)
		hosts = tickets.map(TicketDesk.host_of).fold([], |seen, host| if (seen.contains(host)) seen else seen.append(host))
		match (layout, one_source) {
			# Every host's project of a name, listed by host.
			(List, _) if TicketDesk.across_hosts(scope) => hosts.map(|host| { key: "host:${host}", title: host, kind: Open, tickets: tickets.keep_if(|ticket| TicketDesk.host_of(ticket) == host) })
			(List, _) => [Started, Open, Done, Canceled].map(by_kind).drop_if(|group| group.tickets.is_empty())
			(Board, Ok(source)) => source.statuses.keep_if(|status| shown_kind(status.kind)).map(|status| { key: "status:${status.id}", title: status.name, kind: status.kind, tickets: tickets.keep_if(|ticket| ticket.status.id == status.id) })
			(Board, Err(_)) => [Open, Started, Done, Canceled].keep_if(shown_kind).map(by_kind)
		}
	}

	## The status of its own source a ticket moved to `status` of another
	## takes: the one of the same id, else the first of the same kind.
	status_for : State, Tickets.Summary, Tickets.Status -> Try(Str, [NotFound])
	status_for = |desk, ticket, status| {
		statuses = desk.listing.sources.find_first(|source| source.id == ticket.source).map_ok(|source| source.statuses) ?? []
		statuses.find_first(|known| known.id == status.id).on_err(|_| statuses.find_first(|known| known.kind == status.kind)).map_ok(|known| known.id)
	}

	## What a kind of status is called.
	kind_name : Tickets.Kind -> Str
	kind_name = |kind|
		match kind {
			Open => "Open"
			Started => "Started"
			Done => "Done"
			Canceled => "Canceled"
		}

	## How a Scopes pane names a scope.
	scope_name : State, Scope -> Str
	scope_name = |desk, scope|
		match scope {
			All => "All tickets"
			Mine => "Mine"
			Unassigned => "Unassigned"
			Source(source_id) => TicketDesk.source_name(desk, source_id)
			Hosts(name) => "Every host's ${name}"
			Saved(name) => name
		}

	## What a filter keeps, as "Started · Mine · bug", "" for every ticket.
	described : State, Tickets.Filter -> Str
	described = |desk, filter| {
		parts = [
			if (filter.kinds.is_empty()) "" else TicketDesk.kinds_name(filter.kinds),
			match filter.assignee {
				Me => "Mine"
				Nobody => "Unassigned"
				_ => ""
			},
			Str.join_with(filter.sources.map(|source_id| TicketDesk.source_name(desk, source_id)), ", "),
			filter.label,
			if (filter.text.is_empty()) "" else "“${filter.text}”",
		]
		Str.join_with(parts.drop_if(Str.is_empty), " · ")
	}

	## The labels the tickets have, each once, in order.
	labels : State -> List(Str)
	labels = |desk| desk.listing.tickets.join_map(|ticket| ticket.labels).fold([], |found, label| if (found.contains(label)) found else found.append(label)).sort_with(|a, b| bytes_order(a.to_utf8(), b.to_utf8()))

	## The scopes a Scopes pane offers, each by a key, with how many tickets
	## it has.
	scopes : State -> List({ key : Str, scope : Scope, name : Str, count : U64 })
	scopes = |desk| {
		listing = TicketDesk.listing_shown(desk)
		key = |scope|
			match scope {
				Source(source_id) => "source:${source_id}"
				Saved(name) => "view:${name}"
				_ => TicketDesk.scope_name(desk, scope)
			}
		counted = |scope| { key: key(scope), scope, name: TicketDesk.scope_name(desk, scope), count: listing.tickets.count_if(|ticket| Tickets.matches(TicketDesk.scope_filter(desk, scope), listing, ticket)) }
		[All, Mine, Unassigned].concat(desk.listing.sources.map(|source| Source(source.id))).concat(desk.saved.map(|kept| Saved(kept.name))).map(counted)
	}

	## The sources and tickets with the changes on their way applied, repos
	## linked too, and the projects and tickets being created, each as
	## `asking:<serial>`.
	listing_shown : State -> Tickets.Listing
	listing_shown = |desk| {
		changed = |ticket| desk.asked.map(|asked| asked.request).concat(desk.waiting).fold(ticket, |shown, request| if (Tickets.ticket_of(request) == shown.id) Tickets.changed(desk.listing, shown, request) ?? shown else shown)
		asking = |serial| "asking:${serial.to_str()}"
		linked = |source| desk.asked.fold(
			source,
			|shown, { request, .. }| match request {
				LinkRepo({ source: linked_id, repo }) if linked_id == shown.id => { ..shown, repo: if (repo == "") Err(Missing) else Ok(repo) }
				_ => shown
			},
		)
		sources = desk.listing.sources.map(linked).concat(
			desk.asked.keep_oks(
				|{ serial, request, .. }| match request {
					CreateProject({ name, .. }) => Ok({ id: asking(serial), provider: "tickets", name: name.trim(), url: "", me: Err(Missing), people: [], statuses: [], repo: Err(Missing) })
					_ => Err(NotCreating)
				},
			),
		)
		making = desk.asked.keep_oks(
			|{ serial, request, .. }| match request {
				CreateTicket({ source, title, labels: labelled, .. }) => {
					status = sources.find_first(|known| known.id == source).map_ok(|known| known.statuses).ok_or([]).find_first(|known| known.kind == Open) ?? { id: "todo", name: "Todo", kind: Open }
					Ok({ id: asking(serial), provider: "tickets", source, key: "", title: title.trim(), url: "", status, assignees: [], labels: labelled, waiting_on: [], branch: Err(Missing), updated: "" })
				}
				_ => Err(NotCreating)
			},
		)
		{ sources, tickets: desk.listing.tickets.map(changed).concat(making) }
	}

	## The projects of the daemon and its liton hosts, those being created
	## too, which new tickets go in.
	projects : State -> List(Tickets.Source)
	projects = |desk| TicketDesk.listing_shown(desk).sources.keep_if(|source| TicketDesk.kept_by_liton(source.provider))

	## The project a Board pane writes a new ticket in, if it writes one.
	composing_in : State, Str -> Try(Str, [Closed])
	composing_in = |desk, pane| desk.composing.find_first(|row| row.pane == pane).map_ok(|row| row.source).map_err(|_| Closed)

	## `desk` with pane `pane` writing a new ticket in `source`.
	compose : State, Str, Str -> State
	compose = |desk, pane, source| { ..desk, composing: desk.composing.drop_if(|row| row.pane == pane).append({ pane, source }) }

	## `desk` with pane `pane` no longer writing a new ticket.
	uncompose : State, Str -> State
	uncompose = |desk, pane| { ..desk, composing: desk.composing.drop_if(|row| row.pane == pane) }

	## `desk` once the project asked for as `serial` is `id`: the rows
	## writing in it write in `id`.
	created : State, U64, Str -> State
	created = |desk, serial, id| { ..desk, composing: desk.composing.map(|row| if (row.source == "asking:${serial.to_str()}") { ..row, source: id } else row) }

	## The tickets of a pane's list: those its filter passes, the latest
	## changed first.
	listed : State, View -> List(Tickets.Summary)
	listed = |desk, { filter, .. }| {
		listing = TicketDesk.listing_shown(desk)
		listing.tickets.keep_if(|ticket| Tickets.matches(filter, listing, ticket)).sort_with(|a, b| bytes_order(b.updated.to_utf8(), a.updated.to_utf8()))
	}

	## A ticket as listed, with its body and comments once its topic
	## answers, the edits on their way applied, and the comments on their way
	## after its own, each numbered `pending-<serial>`.
	ticket_shown : State, Str -> Try(Tickets.Ticket, [NotFound])
	ticket_shown = |desk, ticket_id| {
		listing = TicketDesk.listing_shown(desk)
		opened = desk.opened.find_first(|shown| shown.summary.id == ticket_id)
		summary = listing.tickets.find_first(|shown| shown.id == ticket_id).on_err(|_| opened.map_ok(|shown| shown.summary))?
		known = { summary, body: opened.map_ok(|shown| shown.body) ?? "", comments: opened.map_ok(|shown| shown.comments) ?? [] }
		Ok(desk.asked.fold(known, |shown, asked| if ((TicketDesk.comments(asked.request) or TicketDesk.edits(asked.request)) and Tickets.ticket_of(asked.request) == ticket_id) Tickets.applied(listing, shown, asked.request, { comment_id: "pending-${asked.serial.to_str()}", now: "" }) ?? shown else shown))
	}

	## Whether a ticket's topic has answered with its body and comments.
	loaded : State, Str -> Bool
	loaded = |desk, ticket_id| desk.opened.any(|shown| shown.summary.id == ticket_id)

	## What a pane shows of a ticket no one has.
	missing : Tickets.Ticket
	missing = { summary: { id: "", provider: "", source: "", key: "", title: "", url: "", status: { id: "", name: "", kind: Open }, assignees: [], labels: [], waiting_on: [], branch: Err(Missing), updated: "" }, body: "", comments: [] }

	## The name of a ticket's source.
	source_name : State, Str -> Str
	source_name = |desk, source_id| desk.listing.sources.find_first(|source| source.id == source_id).map_ok(|source| source.name) ?? source_id

	## Whether `request` edits a ticket.
	edits : Tickets.Request -> Bool
	edits = |request|
		match request {
			EditTicket(_) => Bool.True
			_ => Bool.False
		}

	## The ticket pane `pane` edits, "" for none.
	editing_in : State, Str -> Str
	editing_in = |desk, pane| desk.editing.find_first(|row| row.pane == pane).map_ok(|row| row.ticket) ?? ""

	## `desk` with pane `pane` editing `ticket`, "" for none.
	edit : State, Str, Str -> State
	edit = |desk, pane, ticket| { ..desk, editing: desk.editing.drop_if(|row| row.pane == pane).concat(if (ticket == "") [] else [{ pane, ticket }]) }

	## Whether `request` comments on a ticket.
	comments : Tickets.Request -> Bool
	comments = |request|
		match request {
			Comment(_) => Bool.True
			_ => Bool.False
		}

	## Each session's link, with the links and unlinks on their way applied.
	links_shown : State -> List(Tickets.Link)
	links_shown = |desk|
		desk.asked.fold(
			desk.links,
			|links, asked|
				match asked.request {
					Link({ session_id, ticket_id }) => links.drop_if(|link| link.session_id == session_id).append({ session_id, ticket_id, inferred: Bool.False })
					Unlink({ session_id }) => links.drop_if(|link| link.session_id == session_id)
					_ => links
				},
		)

	## Whether a request about the ticket is on its way.
	pending : State, Str -> Bool
	pending = |desk, ticket_id| desk.asked.any(|asked| Tickets.ticket_of(asked.request) == ticket_id or TicketDesk.unlinks(desk, asked.request, ticket_id)) or desk.waiting.any(|request| Tickets.ticket_of(request) == ticket_id)

	## Whether `request` unlinks the ticket `ticket_id` from its session.
	unlinks : State, Tickets.Request, Str -> Bool
	unlinks = |desk, request, ticket_id|
		match request {
			Unlink({ session_id }) => desk.links.any(|link| link.session_id == session_id and link.ticket_id == ticket_id)
			_ => Bool.False
		}

	## Takes the daemon's answer to the request sent as `serial`: accepted,
	## it waits for the poll numbered so; refused, it is undone.
	answered : State, U64, [Accepted(U64), Refused] -> State
	answered = |desk, serial, answer|
		match answer {
			Accepted(poll) => { ..desk, asked: desk.asked.map(|asked| if (asked.serial == serial) { ..asked, accepted: poll } else asked) }
			Refused => { ..desk, asked: desk.asked.drop_if(|asked| asked.serial == serial) }
		}

	## Drops the requests the poll numbered `serial` answered for.
	settled : State, U64 -> State
	settled = |desk, serial| { ..desk, asked: desk.asked.drop_if(|asked| asked.accepted > 0 and asked.accepted <= serial) }

	## `desk` with what a topic sent: a listing, a ticket opened, the links, or
	## the hosts' tickets triaged.
	received : State, [Listing(Tickets.Listing), Opened(Tickets.Ticket), Links(List(Tickets.Link)), Triage(Tickets.Triage)] -> State
	received = |desk, event|
		match event {
			Listing(listing) => { ..desk, listing }
			Opened(shown) => { ..desk, opened: desk.opened.drop_if(|known| known.summary.id == shown.summary.id).append(shown) }
			Links(links) => { ..desk, links }
			Triage(triage) => { ..desk, triage }
		}

	## The ticket of the daemon's own a host's ticket is triaged into, as
	## asked if a request for it is on its way: its id, "" for none, or
	## `filing` while File in is on its way.
	triaged_into : State, Str -> Str
	triaged_into = |desk, ticket_id|
		desk.asked.fold(
			desk.triage.links.find_first(|link| link.ticket_id == ticket_id).map_ok(|link| link.linked_id) ?? "",
			|so_far, asked|
				match asked.request {
					LinkTicket(link) if link.ticket_id == ticket_id => link.linked_id
					FileIn(filing) if filing.ticket_id == ticket_id => "filing"
					_ => so_far
				},
		)

	## The commit a ticket of the daemon's own was fixed in, as asked if a
	## request for it is on its way, "" for none.
	fixed_in : State, Str -> Str
	fixed_in = |desk, ticket_id|
		desk.asked.fold(
			desk.triage.fixed.find_first(|fixed| fixed.ticket_id == ticket_id).map_ok(|fixed| fixed.commit) ?? "",
			|so_far, asked|
				match asked.request {
					SetFixed(fixed) if fixed.ticket_id == ticket_id => fixed.commit.trim()
					_ => so_far
				},
		)

	## The keys of the hosts' tickets triaged into a ticket of the daemon's
	## own, as listed.
	reports_of : State, Str -> List(Str)
	reports_of = |desk, ticket_id| desk.triage.links.keep_if(|link| link.linked_id == ticket_id).map(|link| desk.listing.tickets.find_first(|shown| shown.id == link.ticket_id).map_ok(|shown| shown.key) ?? link.ticket_id)

	## The key of a ticket, as listed, else its id.
	key_of : State, Str -> Str
	key_of = |desk, ticket_id| desk.listing.tickets.find_first(|shown| shown.id == ticket_id).map_ok(|shown| shown.key) ?? ticket_id

	## The kinds of status a list's Status filter offers, by name.
	kinds : List({ name : Str, kinds : List(Tickets.Kind) })
	kinds = [
		{ name: "Open or started", kinds: [Open, Started] },
		{ name: "Open", kinds: [Open] },
		{ name: "Started", kinds: [Started] },
		{ name: "Done", kinds: [Done] },
		{ name: "Canceled", kinds: [Canceled] },
		{ name: "Any status", kinds: [] },
	]

	## The name of the status filter of `picked`, "Any status" for another.
	kinds_name : List(Tickets.Kind) -> Str
	kinds_name = |picked| TicketDesk.kinds.find_first(|named| named.kinds == picked).map_ok(|named| named.name) ?? "Any status"

	## The kinds of the status filter called `name`, none (any) for another.
	kinds_named : Str -> List(Tickets.Kind)
	kinds_named = |name| TicketDesk.kinds.find_first(|named| named.name == name).map_ok(|named| named.kinds) ?? []

	## What an assignee filter is called.
	assignee_name : [Anyone, Me, Nobody, Person(Str)] -> Str
	assignee_name = |assignee|
		match assignee {
			Me => "Me"
			Nobody => "Nobody"
			_ => "Anyone"
		}

	## The assignee filter called `name`, Anyone for another.
	assignee_named : Str -> [Anyone, Me, Nobody, Person(Str)]
	assignee_named = |name| if (name == "Me") Me else if (name == "Nobody") Nobody else Anyone
}

## Byte strings in order, as a dictionary orders words.
bytes_order : List(U8), List(U8) -> [Before, After, Same]
bytes_order = |left, right|
	match (left.first(), right.first()) {
		(Ok(first), Ok(second)) if first == second => bytes_order(left.drop_first(1), right.drop_first(1))
		(Ok(first), Ok(second)) => if (first < second) Before else After
		(Err(_), Ok(_)) => Before
		(Ok(_), Err(_)) => After
		_ => Same
	}

status : Str, Tickets.Kind -> Tickets.Status
status = |id, kind| { id, name: id, kind }

summary : Str, Str, Str -> Tickets.Summary
summary = |id, title, updated| { id, provider: "mock", source: "repo", key: "#${id.drop_prefix("t")}", title, url: "", status: status("open", Open), assignees: [], labels: [], waiting_on: [], branch: Err(Missing), updated }

desk : State
desk = {
	..TicketDesk.initial,
	listing: {
		sources: [{ id: "repo", provider: "mock", name: "repo", url: "", me: Ok({ id: "ada", name: "Ada" }), people: [{ id: "ada", name: "Ada" }, { id: "bo", name: "Bo" }], statuses: [status("open", Open), status("closed", Done)], repo: Err(Missing) }],
		tickets: [summary("t1", "Old", "2026-01-01T08:00:00.000Z"), summary("t2", "New", "2026-01-02T08:00:00.000Z")],
	},
}

# A status change shows at once, and leaves the list its filter keeps, until refused.
expect {
	asked = { ..desk, asked: [{ serial: 1, request: SetStatus({ ticket_id: "t2", status_id: "closed" }), accepted: 0 }] }
	view = TicketDesk.view(asked, "pane-1")
	TicketDesk.listed(desk, view).map(|shown| shown.key) == ["#2", "#1"]
		and TicketDesk.listed(asked, view).map(|shown| shown.key) == ["#1"]
		and TicketDesk.pending(asked, "t2")
		and TicketDesk.listed(TicketDesk.answered(asked, 1, Refused), view).len() == 2
		and TicketDesk.settled(TicketDesk.answered(asked, 1, Accepted(3)), 3).asked == []
}

# A Board lists its scope's tickets by kind, started first, and lays out
# one source's as a column per status.
expect {
	started = { ..summary("t3", "Mine", "2026-01-03T08:00:00.000Z"), status: status("doing", Started), assignees: [{ id: "ada", name: "Ada" }] }
	two = { ..desk, listing: { ..desk.listing, tickets: desk.listing.tickets.append(started) } }
	titles = |groups| groups.map(|group| (group.title, group.tickets.map(|shown| shown.key)))
	titles(TicketDesk.groups(two, "board", All, List)) == [("Started", ["#3"]), ("Open", ["#2", "#1"])]
		and titles(TicketDesk.groups(two, "board", All, Board)) == [("open", ["#2", "#1"]), ("closed", [])]
		and titles(TicketDesk.groups(two, "board", Mine, List)) == [("Started", ["#3"])]
		and TicketDesk.scopes(two).map(|scope| scope.count) == [3, 1, 2, 3]
}

# A comment on its way shows after the ticket's, and a link moves a session's.
expect {
	opened = TicketDesk.received(desk, Opened({ summary: summary("t1", "Old", ""), body: "", comments: [] }))
	asked = { ..opened, links: [{ session_id: "s", ticket_id: "t2", inferred: Bool.True }], asked: [{ serial: 4, request: Comment({ ticket_id: "t1", body: "On it" }), accepted: 0 }, { serial: 5, request: Link({ session_id: "s", ticket_id: "t1" }), accepted: 0 }] }
	TicketDesk.ticket_shown(asked, "t1").map_ok(|shown| shown.comments.map(|comment| (comment.id, comment.author.name, comment.body))) == Ok([("pending-4", "Ada", "On it")])
		and TicketDesk.links_shown(asked) == [{ session_id: "s", ticket_id: "t1", inferred: Bool.False }]
}

# A Board pane's scope option names a project, a host's under the host's,
# or else follows the Scopes pane's.
expect {
	feedback = { id: "box/tickets/p1", provider: "box/tickets", name: "Feedback", url: "", me: Err(Missing), people: [], statuses: [], repo: Err(Missing) }
	office = { ..feedback, id: "tickets/p2", provider: "tickets", name: "Office" }
	shown = { ..TicketDesk.initial, listing: { sources: [feedback, office], tickets: [] }, scope: Mine }
	[TicketDesk.pane_scope(shown, ""), TicketDesk.pane_scope(shown, "All"), TicketDesk.pane_scope(shown, "box/Feedback"), TicketDesk.pane_scope(shown, "Office"), TicketDesk.pane_scope(shown, "Feedback")] == [Mine, All, Source("box/tickets/p1"), Source("tickets/p2"), Source("Feedback")]
		and TicketDesk.kept_by_liton("box/tickets") and !TicketDesk.kept_by_liton("github")
}

# A Board scoped to `*/Feedback` lists every host's Feedback, by host.
expect {
	source = |host, name| { id: "${host}/tickets/p1", provider: "${host}/tickets", name, url: "", me: Err(Missing), people: [], statuses: [], repo: Err(Missing) }
	ticket = |host, number| { id: "${host}/tickets/${number}", provider: "${host}/tickets", source: "${host}/tickets/p1", key: "${host}/FB-${number}", title: "Hi", url: "", status: { id: "todo", name: "Todo", kind: Open }, assignees: [], labels: [], waiting_on: [], branch: Err(Missing), updated: "" }
	hosts_desk = { ..TicketDesk.initial, listing: { sources: [source("a", "Feedback"), source("b", "Feedback"), source("c", "Office")], tickets: [ticket("a", "1"), ticket("b", "2"), ticket("a", "3"), ticket("c", "4")] } }
	grouped = TicketDesk.groups(hosts_desk, "board", TicketDesk.pane_scope(hosts_desk, "*/Feedback"), List).map(|group| (group.title, group.tickets.len(), group.tickets.all(|shown| shown.key.starts_with("${group.title}/FB-"))))
	grouped == [("a", 2, Bool.True), ("b", 1, Bool.True)] and TicketDesk.scope_filter({ ..hosts_desk, listing: { sources: [], tickets: [] } }, Hosts("Feedback")).sources == ["none"]
}
