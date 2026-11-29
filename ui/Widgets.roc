## The widgets a layout can hold, declared as data apart from their views:
## its role, the capabilities each needs, the slots it fits and its minimum
## width, the kinds of context it sets the focus to and those it shows,
## following the focus or pinned, its options, and the parts of it that are
## stable hooks for styling. When a widget is relevant (a `when` expression
## over the focus) is still to come.
import cap.Capability
import cap.Context
import setup.Setup

Widgets := [].{

	## Where a column sits (Setup.Slot).
	Slot : Setup.Slot

	## An option's kind, from a closed set, with its default. Int,
	## CapabilityRef, ContextRef and ThemeToken are next.
	Kind : [Bool(Bool), Choice({ default : Str, choices : List(Str) }), Text(Str)]

	## A widget's option: its key in a pane's options, how Settings labels and
	## explains it, and its kind and default.
	Option : { key : Str, label : Str, help : Str, kind : Kind }

	## A navigator chooses what is in focus, a view shows it large, and an
	## inspector shows details of it beside the view.
	Role : [Navigator, View, Inspector]

	## A widget: what it is called and its role, the capabilities it needs,
	## where it fits and how narrow, the contexts it sets and follows, its
	## options, and the parts it holds.
	Widget : { id : Str, title : Str, role : Role, needs : List(Capability.Id), slots : List(Slot), minimum_width : U32, sets : List(Context.Kind), follows : List(Context.Kind), options : List(Option), parts : List(Str) }

	## Every widget, in the order Settings offers them.
	all : List(Widget)
	all = [
		{
			id: "sessions",
			title: "Sessions",
			role: Navigator,
			needs: [Capability.chat_v1],
			slots: [Left, Main],
			minimum_width: 200,
			sets: [Session],
			follows: [],
			options: [{ key: "show_agent", label: "Show agent", help: "Name the agent under each session.", kind: Bool(Bool.True) }, Widgets.order, Widgets.title],
			parts: ["header", "list", "session"],
		},
		{
			id: "workspaces",
			title: "Workspaces",
			role: Navigator,
			needs: [Capability.workspaces_v1],
			slots: [Left, Main],
			minimum_width: 220,
			sets: [Workspace, Session],
			follows: [],
			options: [
				{ key: "group_by", label: "Group by", help: "List workspaces under their project, under what they need from you, or under the host they are on.", kind: Choice({ default: "Project", choices: ["Project", "Status", "Host"] }) },
				{ key: "show_idle", label: "Show idle workspaces", help: "List workspaces whose agents need nothing.", kind: Bool(Bool.True) },
				{ key: "sessions", label: "Sessions", help: "List each workspace's sessions under it, or, in a Workbench, as tabs of the workspace the main area shows.", kind: Choice({ default: "Rows", choices: ["Rows", "Tabs"] }) },
				Widgets.order,
				Widgets.title,
			],
			parts: ["header", "list", "group", "workspace", "session"],
		},
		{
			id: "history",
			title: "History",
			role: Navigator,
			needs: [Capability.chat_v1],
			slots: [Left, Main],
			minimum_width: 240,
			sets: [Session],
			follows: [],
			options: [],
			parts: ["header", "search", "list", "session"],
		},
		{
			id: "schedules",
			title: "Schedules",
			role: Navigator,
			needs: [Capability.schedules_v1],
			slots: [Left, Main],
			minimum_width: 260,
			sets: [Session],
			follows: [],
			options: [],
			parts: ["header", "editor", "list", "schedule", "runs"],
		},
		{
			id: "chat",
			title: "Chat",
			role: View,
			needs: [Capability.chat_v1],
			slots: [Main, Right],
			minimum_width: 300,
			sets: [],
			follows: [Session, Workspace],
			options: [
				{ key: "tool_output", label: "Tool output", help: "How much of a tool call's output its card shows.", kind: Choice({ default: "Folded", choices: ["Full", "Folded", "Hidden"] }) },
				{ key: "show_status", label: "Show status lines", help: "Show when the agent starts, stops or waits.", kind: Bool(Bool.True) },
				{ key: "show", label: "Show", help: "Show the whole chat, or, as the Inbox does, its status, actions and latest activity over the composer.", kind: Choice({ default: "Whole chat", choices: ["Whole chat", "Latest"] }) },
				{ key: "collapse", label: "Collapse", help: "Show every tool call open, fold tool calls in a row into one line, or also fold each finished turn's work into one.", kind: Choice({ default: "Tools", choices: ["Full", "Tools", "Turns"] }) },
				{ key: "summary", label: "Summary", help: "Show the session's summary, its goal, what it has done and what happens now, above its timeline: open, folded to its heading, or not at all.", kind: Choice({ default: "Open", choices: ["Open", "Folded", "Hidden"] }) },
			],
			parts: ["header", "summary", "timeline", "bubble", "tool-card", "permission", "composer"],
		},
		{
			id: "inbox",
			title: "Inbox",
			role: Navigator,
			needs: [Capability.attention_v1],
			slots: [Left, Main],
			minimum_width: 240,
			sets: [Session],
			follows: [],
			options: [
				{ key: "list", label: "List", help: "List what is in the inbox, everything, or what is snoozed or settled.", kind: Choice({ default: "Inbox", choices: ["Inbox", "All", "Snoozed"] }) },
				{ key: "focus", label: "Focus", help: "List only what waits on you.", kind: Bool(Bool.False) },
				{ key: "group", label: "Group", help: "Group sessions by status, project or provider, or not at all.", kind: Choice({ default: "Status", choices: ["Status", "Project", "Provider", "None"] }) },
				{ key: "sort", label: "Sort", help: "Sort sessions in each group by when they last changed, project, status or title.", kind: Choice({ default: "Updated", choices: ["Updated", "Project", "Status", "Title"] }) },
				{ key: "direction", label: "Direction", help: "Sort descending, the latest first, or ascending.", kind: Choice({ default: "Descending", choices: ["Descending", "Ascending"] }) },
				{ key: "snooze_length", label: "Snooze length", help: "How long Snooze sets an item aside.", kind: Choice({ default: "1 hour", choices: ["1 hour", "1 day", "1 week"] }) },
				Widgets.title,
			],
			parts: ["header", "section", "item", "actions"],
		},
		{
			id: "changes",
			title: "Changes",
			role: Inspector,
			needs: [Capability.workspace_git_v1],
			slots: [Right, Main],
			minimum_width: 240,
			sets: [],
			follows: [Session, Workspace],
			options: [
				{ key: "diff_layout", label: "Diff layout", help: "Show a file's diff in one column, or old beside new.", kind: Choice({ default: "Unified", choices: ["Unified", "Split"] }) },
				{ key: "show_commits", label: "Show commits", help: "List the branch's commits under its changes.", kind: Bool(Bool.True) },
			],
			parts: ["header", "status", "files", "file", "hunk", "line", "commits"],
		},
		{
			id: "review-files",
			title: "Changed files",
			role: Navigator,
			needs: [Capability.workspace_git_v1, Capability.review_v1],
			slots: [Left, Right],
			minimum_width: 220,
			sets: [],
			follows: [Session, Workspace],
			options: [],
			parts: ["header", "files", "file"],
		},
		{
			id: "review",
			title: "Review",
			role: View,
			needs: [Capability.workspace_git_v1, Capability.review_v1],
			slots: [Main],
			minimum_width: 360,
			sets: [],
			follows: [Session, Workspace],
			options: [{ key: "diff_layout", label: "Diff layout", help: "Show each file's diff in one column, or old beside new.", kind: Choice({ default: "Unified", choices: ["Unified", "Split"] }) }],
			parts: ["header", "file", "hunk", "line", "comment", "composer"],
		},
		{
			id: "review-threads",
			title: "Threads",
			role: Inspector,
			needs: [Capability.workspace_git_v1, Capability.review_v1],
			slots: [Right, Left],
			minimum_width: 240,
			sets: [],
			follows: [Session, Workspace],
			options: [],
			parts: ["header", "threads", "thread", "conversation", "composer"],
		},
		{
			id: "files",
			title: "Files",
			role: Inspector,
			needs: [Capability.files_v1],
			slots: [Right, Main],
			minimum_width: 240,
			sets: [],
			follows: [Session, Workspace],
			options: [],
			parts: ["header", "list", "folder", "file", "line"],
		},
		{
			id: "tickets",
			title: "Tickets",
			role: Navigator,
			needs: [Capability.tickets_v1],
			slots: [Left, Main, Right],
			minimum_width: 260,
			sets: [Ticket],
			follows: [],
			options: [],
			parts: ["header", "filters", "list", "ticket"],
		},
		{
			id: "ticket",
			title: "Ticket",
			role: View,
			needs: [Capability.tickets_v1],
			slots: [Main, Right],
			minimum_width: 300,
			sets: [],
			follows: [Ticket],
			options: [],
			parts: ["header", "ticket", "fields", "sessions", "comment", "composer"],
		},
		{
			id: "ticket-scopes",
			title: "Scopes",
			role: Navigator,
			needs: [Capability.tickets_v1],
			slots: [Left, Main],
			minimum_width: 200,
			sets: [],
			follows: [],
			options: [],
			parts: ["header", "scope"],
		},
		{
			id: "board",
			title: "Board",
			role: View,
			needs: [Capability.tickets_v1],
			slots: [Main],
			minimum_width: 360,
			sets: [Ticket],
			follows: [Ticket],
			options: [
				{ key: "layout", label: "Layout", help: "List the tickets grouped by what their status means, or lay them out as a board, a column for each status.", kind: Choice({ default: "List", choices: ["List", "Board"] }) },
				{ key: "scope", label: "Scope", help: "Show the tickets a Scopes pane picks (left empty), All, or one project's, by its name, a host's as box/Feedback.", kind: Text("") },
			],
			parts: ["header", "group", "ticket"],
		},
		{
			id: "ticket-properties",
			title: "Properties",
			role: Inspector,
			needs: [Capability.tickets_v1],
			slots: [Right, Main],
			minimum_width: 240,
			sets: [],
			follows: [Ticket],
			options: [],
			parts: ["header", "fields", "sessions"],
		},
		{
			id: "rooms",
			title: "Rooms",
			role: Navigator,
			needs: [Capability.rooms_v1],
			slots: [Left, Main, Right],
			minimum_width: 200,
			sets: [Room],
			follows: [],
			options: [],
			parts: ["header", "list", "room"],
		},
		{
			id: "room",
			title: "Room",
			role: View,
			needs: [Capability.rooms_v1],
			slots: [Main, Right],
			minimum_width: 260,
			sets: [],
			follows: [Room],
			options: [],
			parts: ["header", "room", "message", "thread", "composer"],
		},
		{
			id: "thread",
			title: "Thread",
			role: Inspector,
			needs: [Capability.rooms_v1],
			slots: [Right, Main],
			minimum_width: 280,
			sets: [],
			follows: [Room],
			options: [],
			parts: ["header", "message", "composer"],
		},
		{
			id: "members",
			title: "Members",
			role: Inspector,
			needs: [Capability.rooms_v1],
			slots: [Left, Main, Right],
			minimum_width: 220,
			sets: [],
			follows: [Room],
			options: [],
			parts: ["header", "list", "member"],
		},
		{ id: "capabilities", title: "Capabilities", role: View, needs: [], slots: [Left, Main, Right], minimum_width: 200, sets: [], follows: [], options: [], parts: ["header", "manifest"] },
		{ id: "ci", title: "CI runs", role: Inspector, needs: [{ name: "ci", version: 1 }], slots: [Main, Right], minimum_width: 240, sets: [], follows: [Session, Workspace], options: [], parts: ["header"] },
	]

	## The order of a list of sessions or workspaces: the latest first, or by name.
	order : Option
	order = { key: "order", label: "Order", help: "List the latest first, or by name.", kind: Choice({ default: "Latest", choices: ["Latest", "Name"] }) }

	## What titles a session in a list: the goal its summary names, once it
	## has one, or its first message, as its provider titles it.
	title : Option
	title = { key: "title", label: "Title", help: "Title each session by the goal its summary names, once it has one, or by its first message.", kind: Choice({ default: "Goal", choices: ["Goal", "First message"] }) }

	## The widget `id`, or a bare view of that id if there is none.
	find : Str -> Widget
	find = |id| Widgets.all.find_first(|widget| widget.id == id) ?? { id, title: id, role: View, needs: [], slots: [Left, Main, Right], minimum_width: 200, sets: [], follows: [], options: [], parts: [] }

	## Whether a widget in `role` shows the focus when it is of `kind`.
	shows : Widget, Role, Context.Kind -> Bool
	shows = |widget, role, kind| widget.role == role and widget.follows.contains(kind)

	## The capabilities a widget needs that `advertised` lacks.
	missing : Widget, List(Capability.Id) -> List(Capability.Id)
	missing = |widget, advertised| widget.needs.drop_if(|required| Capability.satisfies(advertised, required))

	## Whether a widget fits a slot. Tiling's `Free` columns take any.
	fits : Widget, Slot -> Bool
	fits = |widget, slot| slot == Free or widget.slots.contains(slot)

	## An option's value as a pane saves it: `"true"` or `"false"`, the
	## choice, or the text.
	default : Option -> Str
	default = |option|
		match option.kind {
			Bool(on) => if (on) "true" else "false"
			Choice({ default: chosen, .. }) => chosen
			Text(written) => written
		}

	## The value of option `key` of `widget` among `values`, or its default.
	value : Widget, List({ key : Str, value : Str }), Str -> Str
	value = |widget, values, key|
		match values.find_first(|set| set.key == key) {
			Ok(set) => set.value
			Err(NotFound) => widget.options.find_first(|option| option.key == key).map_ok(Widgets.default) ?? ""
		}
}

expect Widgets.missing(Widgets.find("chat"), [Capability.chat_v1]) == []
expect Widgets.missing(Widgets.find("ci"), [Capability.chat_v1]) == [{ name: "ci", version: 1 }]
expect Widgets.value(Widgets.find("chat"), [], "tool_output") == "Folded" and Widgets.value(Widgets.find("chat"), [{ key: "show_status", value: "false" }], "show_status") == "false"
