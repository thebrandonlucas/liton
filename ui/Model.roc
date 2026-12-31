## The UI's state and every change to it, apart from the view so they can be
## tested without a browser.
import cap.Attention
import cap.Capability
import cap.Chat
import cap.Connections
import cap.Context
import cap.Files
import cap.Hosts
import cap.Limits
import cap.People
import cap.Manifest
import cap.Protocol
import cap.Review
import cap.Rooms
import cap.Schedules
import cap.Tickets
import cap.Usage
import cap.WorkspaceGit
import cap.Workspaces
import setup.Default
import setup.Grid
import setup.Setup
import ChannelDesk
import ConnectionDesk
import Highlight
import History
import HostDesk
import LimitDesk
import Markdown
import PeopleDesk
import ReportDesk
import ReviewDesk
import ScheduleDesk
import Speech
import TicketDesk
import Widgets

Model := [].{

	## The layout's parts, as setups' presets hold them (setup/Setup.roc).
	Pane : Setup.Pane

	## A tile of the grid, holding panes.
	Tile : Grid.Tile

	## A column of panes, as snapshots before version 8 laid them out.
	Column : Setup.Column

	## A pane and column as snapshots before version 4 saved them, without options.
	OldPane : { id : Str, widget : Str, pinned : Str }

	## A column as snapshots before version 4 saved it, its panes without
	## options.
	OldColumn : { id : Str, size : U32, tabbed : Bool, active : Str, panes : List(OldPane) }

	## How tiles are laid out: a Workbench's slots, or Tiling.
	Shell : Setup.Shell

	## `collapsed` are the Workbench drawers hidden, `hidden` its panes hidden.
	Layout : { shell : Shell, grid : Grid.Layout, collapsed : List(Slot), hidden : List(Str) }

	## Where a tile sits in a Workbench, or `Free` in Tiling.
	Slot : Setup.Slot

	## The part of the model a snapshot saves: deterministic JSON others can load.
	Snapshot : Setup.Snapshot

	## A surface of the deck, by its preset's name, as it was left: its
	## layout and theme, and its own focus, so steering one doesn't move
	## another.
	Surface : { name : Str, snapshot : Snapshot, focus : List(Context.Id) }

	## The entries of a session's timeline the UI has.
	Timeline : { session_id : Str, entries : List(Chat.Entry) }

	## A message or permission answer sent, until its session's timeline shows
	## it after the event numbered `after`. `failed` says why the daemon did not
	## take it, or is "" while it waits.
	Sent : { serial : U64, session_id : Str, request : Chat.Request, after : U64, failed : Str }

	## A device paired with the daemon, as /liton/v1/devices lists it, its
	## times in milliseconds, `current` the one asking.
	Device : { id : Str, name : Str, created_at : I64, seen_at : I64, current : Bool }

	## No passkey being made or used.
	ceremony_idle : Ceremony
	ceremony_idle = { serial: 0, purpose: SignIn, options: "", unnamed: Bool.False, person_name: "", invited: "", busy: Bool.False, failed: "", begin: { serial: 0, ceremony: 0, route: "", body: "" }, ask: { serial: 0, ceremony: 0, create: Bool.False, options: "", name: "", person_name: "" }, finish: { serial: 0, ceremony: 0, route: "", body: "" } }

	## A passkey of the person signed in, as /liton/v1/passkeys lists it: the
	## site it is for, whether it is backed up, as a synced one is, its times
	## in milliseconds, and whether this browser signed in with it.
	Passkey : { id : Str, name : Str, rp_id : Str, backed_up : Bool, created_at : I64, used_at : I64, current : Bool }

	## What a passkey is wanted for: signing in, one more for the person
	## signed in, or one a pairing code or an invite's secret grants.
	Purpose : [SignIn, Register, Pair(Str), Invite(Str)]

	## A passkey being made or used (ui/Pairing.roc), numbered by `serial`:
	## what for; the daemon's challenge and what the browser is asked, once
	## it answered; whether the owner it is for still has no name, and the
	## name typed; whom an invite is for; whether it waits on the daemon or
	## the browser, and why it failed; and the requests, the challenge
	## asked for (`begin`), the browser asked (`ask`), and its answer sent
	## (`finish`), each of the ceremony numbered `ceremony`.
	Ceremony : { serial : U64, purpose : Purpose, options : Str, unnamed : Bool, person_name : Str, invited : Str, busy : Bool, failed : Str, begin : { serial : U64, ceremony : U64, route : Str, body : Str }, ask : { serial : U64, ceremony : U64, create : Bool, options : Str, name : Str, person_name : Str }, finish : { serial : U64, ceremony : U64, route : Str, body : Str } }

	## Pairing this browser with the daemon and the devices paired
	## (ui/Pairing.roc): whether the daemon answered that it isn't paired;
	## the code typed or the URL's `#pair=` gave, and whether that one is to
	## be tried once the daemon refuses; the pairing sent, its code and this
	## browser's name, by its serial, while `sending`, and why the last failed; the pairings made, each
	## asking for the manifest again; the devices last listed, and the
	## listings asked for; the revocations on their way, as `revoke` sent
	## them; and a code made for another device, while `asking` or once
	## given, with the link that pairs a browser with it; the URL's `#invite=`
	## secret, redeemed once the daemon refuses; the passkeys last listed and
	## the site they are for, those being deleted, as `delete` sent them; the
	## passkey being made or used; and the sign-outs of this browser asked.
	Pairing : { unpaired : Bool, code : Str, from_url : Bool, sent : { serial : U64, code : Str, name : Str }, sending : Bool, failed : Str, paired : U64, devices : List(Device), listings : U64, revoking : List(Str), revoke : { serial : U64, id : Str }, offer : { serial : U64, asking : Bool, code : Str, link : Str }, invite : Str, passkeys : List(Passkey), rp_id : Str, deleting : List(Str), delete : { serial : U64, id : Str }, ceremony : Ceremony, logout : U64 }

	## The UI's model: what the daemon offers and answered, the layout, and
	## what each part shows and is doing, as its fields say.
	State : {
		## The daemon, "" before its manifest is read, and what it offers.
		## `unreachable` while its manifest or last poll went unanswered.
		daemon : { id : Str, name : Str },
		unreachable : Bool,
		capabilities : List(Capability.Id),
		providers : List(Manifest.Provider),
		transformers : List(Manifest.Transformer),

		## The sessions, and below the projects and workspaces, as the daemon
		## last listed them (`listed`) with the renames, pins and archives on
		## their way applied (`Model.relisted`). An edit is shown until the
		## daemon refuses it, or until the poll numbered `accepted` answers,
		## the first sent after it accepted it (0 while it waits).
		sessions : List(Chat.Session),
		listed : { sessions : List(Chat.Session), workspaces : Workspaces.Listed },
		editing : List({ serial : U64, edit : Edit, accepted : U64 }),
		timelines : List(Timeline),

		## The contexts focused, the latest first, the last of each kind:
		## a pane following the focus shows the latest of the kinds it
		## follows (`Model.focused`), so it keeps its own while another kind
		## is focused.
		focus : List(Context.Id),

		## What a view shows within its focused context: the thread open in a
		## room, by the room and its top-level message, or the file of the
		## Review surface in view, its lines focused, or its thread focused,
		## by its id.
		sub_focus : [None, Thread({ room_id : Str, root : Str }), File(Str), Lines({ path : Str, start : U32, end : U32 }), ReviewThread(Str)],

		## The views each workspace opened beside its sessions' chats, the
		## tab it showed and the session whose chat it showed last, as a
		## Workbench showing workspaces as tabs (`Model.workspace_tabbed`)
		## left them.
		workspace_views : List(Views),

		workspaces : Workspaces.Listed,
		shell : Shell,
		frame : Setup.Frame,
		grid : Grid.Layout,
		collapsed : List(Slot),
		hidden : List(Str),

		## The tile a narrow screen shows.
		active_tile : Str,

		## The panel a narrow Workbench last scrolled to, by the reference
		## focusing it, and the URL hashes it replaced and pushed for the
		## browser's back to return to, "" for none (`Model.jump_to`);
		## `serial` counts each scroll. `url_hash` is the hash the URL shows.
		jump : { serial : U64, panel : Str, replace : Str, push : Str },
		url_hash : Str,

		## Counts on the numbers ending pane and tile ids, so each is new.
		next_id : U64,
		drafts : List({ pane : Str, text : Str }),

		## The files attached to each chat pane's composer, each by an id
		## counted on from `attachment_serial`, not sent yet.
		attachments : List({ pane : Str, id : U64, attachment : Chat.Attachment }),
		attachment_serial : U64,

		## The images pasted into or dropped on a ticket's description being
		## written, under the key of its draft, on their way to the daemon:
		## the draft names each by its `placeholder` until the daemon answers.
		ticket_images : List({ draft : Str, placeholder : Str, name : Str, mime_type : Str, data : Str }),

		## How many times a draft changed other than by typing, sent or
		## How many times a draft changed other than by typing, sent, dictated or
		## mentioned, and the draft's key (`drafts`' `pane`) of the latest, so
		## `Liton.effects` writes it into the box `composer-<key>` though focused.
		drafts_rewritten : { pane : Str, count : U64 },

		## Whether the pointer is coarse, a touch screen's, whose keyboard has
		## no Shift+Enter: Enter in a composer then starts a new line.
		coarse_pointer : Bool,

		## Whether keys are written as a Mac's (⌘B) or as others' (Ctrl+B).
		operating_system : Platform,
		outbox : { serial : U64, request : Chat.Request },
		sent : List(Sent),
		attention : List(Attention.Item),

		## A settle, snooze or mark of what was seen sent, shown until the
		## daemon's items show it, or until the poll numbered `accepted`
		## answers, the first sent after the daemon accepted it (0 while it
		## waits).
		attending : List({ serial : U64, request : Attention.Request, accepted : U64 }),
		attention_outbox : { serial : U64, request : Attention.Request },

		## The sessions an Inbox pane's rows select, for what acts on them
		## together.
		inbox_selected : List(Str),

		## The last poll sent, while `polling`, and whether another is to
		## follow it at once; the cursor of each topic polled. How many
		## seconds the poll on its way has waited (`waited`, see
		## `daemon_waited`).
		poll : Poll,
		polling : Bool,
		poll_again : Bool,
		waited : U64,
		cursors : List({ capability : Str, topic : Str, cursor : Str }),

		## The refresh of the daemon's providers (/liton/v1/refresh): whether
		## the daemon offers one, as its last poll said, whether one is on
		## its way, and the last sent's number. The sessions whose timelines
		## the daemon is fetching anew (`refreshing`).
		refresh : { offered : Bool, on_its_way : Bool, serial : U64 },
		refreshing : List(Str),
		notice : Str,
		show_settings : Bool,
		snapshot_text : Str,

		## The section Settings shows (`Model.show_section`), and whether a
		## phone shows it rather than the list of sections.
		settings_page : { section : Str, pushed : Bool },

		## The presets settings offer: the daemon's setup's, or liton's own until
		## it offers some. `kept_layout` is whether the layout shown is the one
		## the browser kept, which a setup's starting preset doesn't replace.
		presets : List(Setup.Preset),
		kept_layout : Bool,

		## The surface last opened, by its preset's name, which Settings resets
		## the layout to, "" for none: this browser's, as the layout is.
		surface : Str,

		## The surfaces this browser switches between, and the one shown by
		## its place, as it was opened: the layout above is what it shows
		## now (`Model.deck`).
		deck : List(Surface),
		deck_shown : U64,

		## How the deck last switched surfaces, toward the next or the
		## previous, each switch counted: the surface shown slides in.
		deck_slide : { serial : U64, toward : [Next, Previous] },

		## A press on the deck's strip, by its pointer and how far across the
		## strip it began, in ten thousandths, until it lifts: a swipe across
		## the strip goes to the next or previous surface.
		deck_press : [Up, Down({ pointer : U32, across : U16 })],

		## What polls answered of each session's git: its workspace, status and
		## commits, the changes of each scope asked for, and the hunks of each
		## file shown, with their fingerprint (`as_viewed`'s).
		git : List(Git),
		git_changes : List({ context : Context.Id, changes : WorkspaceGit.Changes }),
		git_hunks : List({ context : Context.Id, scope : WorkspaceGit.Scope, path : Str, hunks : List(WorkspaceGit.Hunk), fingerprint : Str }),

		## What each Changes pane shows.
		git_panes : List(GitPane),

		## What polls answered of each context's files: directories' entries,
		## and files' contents with their lines highlighted; and what each
		## Files pane shows.
		trees : List({ context : Context.Id, tree : Files.Tree }),
		texts : List({ context : Context.Id, contents : Files.Contents, lines : List(List(Highlight.Token)) }),
		file_panes : List(FilePane),

		## What polls answered of each context's review, the review.v1
		## requests on their way (sent as `call_outbox`), and the comment being
		## written. A request is applied to the review shown (`review_of`)
		## until the daemon refuses it, or until the poll numbered `accepted`
		## answers, the first sent after it accepted it (0 while it waits).
		reviews : List({ context : Context.Id, review : Review.Snapshot }),
		reviewing : List({ serial : U64, request : Review.Request, accepted : U64 }),
		composer : Composer,

		## What the Review surface's parts show (ui/ReviewDesk.roc).
		review_desk : ReviewDesk.State,

		## What polls answered of rooms.v1: the rooms, each room's members and
		## notes, and the entries of each room's messages (`root` "") and of each thread
		## (`root` its top-level message); and the requests on their way (sent as `call_outbox`). A request is shown at
		## once (`rooms_listed`, `sending_lines`) until the daemon refuses it,
		## or until the poll numbered `accepted` answers, the first sent after
		## it accepted it (0 while it waits); a message sent until a log posts
		## it, its id `message_id` once the daemon answers, or with why it
		## `failed` if the daemon refused it.
		rooms : List(Rooms.Room),
		room_members : List({ room_id : Str, members : List(Rooms.Member) }),
		room_notes : List({ room_id : Str, notes : List(Rooms.Note) }),
		room_logs : List({ room_id : Str, root : Str, entries : List(Rooms.Entry) }),
		room_asks : List({ serial : U64, request : Rooms.Request, accepted : U64, message_id : Str, failed : Str }),

		## What is typed in Rooms panes' search, which narrows their rooms.
		room_search : Str,

		## The rooms whose rows Rooms panes have scrolled out of view, as the
		## browser last told, by their ids.
		rooms_out_of_view : List(Str),

		## The channel dialog open (ui/ChannelDesk.roc); the archived rooms
		## as polls last answered them, and whether Rooms panes show them,
		## which polls them.
		channel : ChannelDesk.Form,
		rooms_archived : List(Rooms.Room),
		archived_shown : Bool,

		## The themes settings offer and the one a snapshot naming none shows:
		## the daemon's setup's, or liton's own until it offers some. `theme`
		## is the one shown, or "" for the default; `theme_chosen` whether this
		## browser has one of its own, picked or kept with its layout, which
		## a preset's theme then leaves alone. `glass` is whether tiles blur
		## what is behind them, which this browser keeps apart from the
		## snapshot.
		themes : List(Setup.Theme),
		default_theme : Str,
		theme : Str,
		theme_chosen : Bool,
		glass : Bool,

		## The background this browser shows over the theme's (`Wallpaper`):
		## an image's URL, or "" for the theme's, and its dim in percent.
		wallpaper : { url : Str, dim : [ThemeDim, Dim(U8)] },
		pairing : Pairing,

		## The devices signed in as this person since this browser was, as
		## the last poll said, and those this browser was told were theirs.
		sign_ins : List(Protocol.SignIn),
		sign_ins_seen : List(Str),

		## Whether the daemon says this device's role locks its UI: its layout,
		## its deck and Settings stay as they are, shown without their controls.
		locked : Bool,

		## The pane last clicked or focused in, which the bright edge marks.
		focused_pane : Str,

		## The pane whose ⋯ menu is open, or a row's ⋮ menu as
		## `Model.row_menu_key` names it, or "".
		menu : Str,

		## The row of a pane being renamed, by its key ("" for none), and the
		## name typed.
		renaming : { pane : Str, key : Str, text : Str },

		## The keys of a sequence typed so far outside a text field
		## (ui/Keymap.roc), and how many sequences began, so that a pause ends
		## only the one it timed.
		keys_typed : { keys : List(Str), serial : U64 },

		## The palette (ui/Palette.roc): whether it is open, what is typed in
		## it, and the entry picked by its place among those shown; and the
		## keys of the entries run from it, the latest first.
		palette : { open : Bool, query : Str, picked : U64 },
		ran : List(Str),

		## Whether the list of keys and what they run is shown.
		show_shortcuts : Bool,

		## The time, in milliseconds since 1970, as of the last minute that
		## began, or second while a chat on screen shows a turn running: what
		## rows count the time since their last activity from, and the chat
		## how long its agent has worked.
		now : I64,

		## The code block last copied, by its key, and the copy asked of the
		## clipboard; `copied` is "" again if the clipboard refused it.
		copied : Str,
		clipboard : { serial : U64, key : Str, text : Str },

		## The file of a room's message shown in place under it, by its id,
		## "" for none.
		room_file_shown : Str,

		## Whether the browser is to be asked to let liton notify you, once
		## you mention an agent, and the notifications of the latest poll
		## to show (`Model.inbox_notified`), by its `serial`.
		notifications : { asked : Bool, serial : U64, shown : List(Notification) },

		## How many times each chat pane jumped to its latest entry.
		jumps : List({ pane : Str, count : U64 }),

		## How many of its session's latest entries each chat pane shows,
		## for the panes shown more than `Model.window` (`Model.show_earlier`).
		windows : List({ pane : Str, session_id : Str, count : U64 }),

		## The folds each chat pane has opened, by their keys (`Model.Fold`).
		opened_folds : List({ pane : Str, key : Str }),

		## What voice in the composers is doing (ui/Microphone.roc).
		voice : Speech.State,

		## The form a Workspaces pane opened, to start an agent or create a
		## workspace, and what is typed in it.
		form : Form,

		## A ticket being started (`start_ticket`), and the agent and model last
		## started, which Start offers first.
		ticket_start : TicketStart,
		start_choice : { agent : Str, model : Str },

		## Agents started and workspaces created, shown starting until a listing
		## has them; the last call whose answer may take a provider a while, to
		## create one, or a review.v1 or tickets.v1 request, its capability as `key` and its
		## JSON as `text`: the shape of `clipboard`, which spares the module
		## another instance of the effect that sends it; the kinds of agent each
		## provider starts.
		creating : List(Creating),
		call_outbox : { serial : U64, key : Str, text : Str },
		agents : List(Chat.Agent),

		## What Tickets panes show (`TicketDesk`), and the tickets.v1
		## requests on their way (sent as `call_outbox`).
		tickets : TicketDesk.State,

		## What History panes searched and the daemon listed (ui/History.roc).
		history : History.State,

		## What Schedules panes show (ui/ScheduleDesk.roc), and the
		## schedules.v1 requests on their way (sent as `call_outbox`).
		schedules : ScheduleDesk.State,

		## What Settings' Hosts shows (ui/HostDesk.roc), and the hosts.v1
		## requests on their way (sent as `call_outbox`).
		hosts : HostDesk.State,

		## The accounts' usage and the limits (ui/LimitDesk.roc), and the
		## limits.v1 and usage.v1 requests on their way (sent as
		## `call_outbox`).
		limits : LimitDesk.State,

		## What Settings' Connections shows (ui/ConnectionDesk.roc), and the
		## connections.v1 requests on their way (sent as `call_outbox`).
		connections : ConnectionDesk.State,

		## What Settings' People shows (ui/PeopleDesk.roc), and the people.v1
		## requests on their way (sent as `call_outbox`).
		people : PeopleDesk.State,

		## The report of a problem with liton being written (ui/ReportDesk.roc),
		## and the last few messages the UI showed (`notice`), which it attaches;
		## the project the setup files reports in, "" for the one it picks.
		report : ReportDesk.Report,
		shown_notices : List(Str),
		report_project : Str,

		## The version of liton this page runs, as the manifest first told
		## it, and the one the daemon serves now, as its polls tell it, each
		## "" until known; and the reloads asked, to run the newer one.
		version : { running : Str, served : Str },
		reloads : U64,
	}

	## The platform the page runs on, which decides how keys are written.
	Platform : [Mac, Other]

	## A tab of a workspace's view: a session's chat, the diff Changes shows
	## in the main area, or a ticket.
	Tab : [Session(Str), Diff, Ticket(Str)]

	## What a workspace's view has open: its tabs, the one shown, and its
	## session's chat.
	Views : { workspace_id : Str, opened : List(Tab), shown : Tab, session : Str }

	## A rename, pin or archive of chat.v1's or of workspaces.v1's.
	Edit : [Chat(Chat.Request), Workspaces(Workspaces.Request)]

	## A Workspaces pane's form: an agent to start in the workspace `place`,
	## or a workspace to create of the project `place`. An agent's model,
	## mode and thinking level are "" for its provider's defaults. `failed`
	## says why the daemon didn't, "" until it refuses.
	Form : { pane : Str, kind : [Closed, Agent, Workspace], place : Str, agent : Str, model : Str, mode : Str, thinking : Str, prompt : Str, worktree : Bool, branch : Str, failed : Str }

	## A ticket being started: its id ("" for none), the call on its way for
	## it, the repo, branch, agent, model and prompt to start, and the status
	## it had.
	TicketStart : { ticket_id : Str, serial : U64, repo : Str, branch : Str, agent : Str, model : Str, prompt : Str, was : Str }

	## An agent started or a workspace created, from `form`, until a listing
	## has it; `id` is "" until the daemon answers with it.
	Creating : { serial : U64, form : Form, title : Str, id : Str }

	## A Workspaces pane's form while it is closed.
	closed_form : Form
	closed_form = { pane: "", kind: Closed, place: "", agent: "", model: "", mode: "", thinking: "", prompt: "", worktree: Bool.True, branch: "", failed: "" }

	## A poll of `subjects`, numbered by `serial`, as `topics` after the
	## cursors the UI had.
	Poll : { serial : U64, subjects : List(Protocol.Subject), topics : List(Protocol.Wanted) }

	## What polls answered of a context's git: its workspace, status and
	## commits.
	Git : { context : Context.Id, workspace : [Known(WorkspaceGit.Workspace), Unknown], status : [Status(WorkspaceGit.Status), NoStatus], commits : List(WorkspaceGit.Commit) }

	## What a Changes pane shows: its scope, the file picked, the folders
	## folded, and whether it shows in the main area.
	GitPane : { pane : Str, scope : WorkspaceGit.Scope, file : [Selected(Str), NoFile], folded : List(Str), in_main : Bool }

	## A row of a Changes pane's tree: a changed file, or a folder of them
	## with the lines they add and remove as its `file`'s.
	ChangedRow : { path : Str, folder : Bool, folded : Bool, depth : U64, file : WorkspaceGit.File }

	## What a Room pane shows: its room, "" for none, and the thread open
	## in it by its root, "" for none.
	RoomPane : { pane : Str, room_id : Str, root : Str }

	## A message as a Rooms pane shows it: its author's name and initial,
	## whether an agent, and whether it `continued` the message before it,
	## by the same author within 5 minutes, so it shows under it; how long ago it was posted (`Model.ago`), and when; its text,
	## unless deleted; its reactions, each with how many reacted, whether
	## you did and whether your reaction is on its way; and, in the room, its thread's replies, who replied, and how
	## long ago last (`threaded`), and the agents `working` in it. A message sent and not yet posted says
	## so (`status`), or why the daemon refused it (`failed`), by the
	## `serial` of its request. An agent's message saying why it couldn't
	## answer offers to `retry`: "Retry", or "Retrying…" while it asks, ""
	## for none.
	RoomLine : { id : Str, author : Str, initial : Str, agent : Bool, continued : Bool, ago : Str, time : Str, text : Str, edited : Bool, deleted : Bool, reactions : List({ emoji : Str, count : U64, mine : Bool, pending : Bool }), threaded : Bool, replies : U32, repliers : Str, participants : List({ name : Str, initial : Str, agent : Bool }), working : Str, last_reply : Str, status : Str, failed : Bool, serial : U64, files : List({ key : Str, name : Str, href : Str, image : Bool }), retry : Str }

	## An agent working in a thread, as the thread shows it under its typing
	## (`Model.thread_progress`): its member id and name, how long it has
	## worked on its turn, its latest steps, the latest first, each by its
	## place, and whether you asked it to stop.
	Progress : { member : Str, name : Str, working : Str, steps : List({ key : Str, text : Str }), stopping : Bool }

	## A notification of a message for you in a room (rooms.v1's `inbox`),
	## shown while the page is in the background: who said it where, its
	## first line, and the thread a click opens, by its `room_id` and
	## `root`, "" for the room's top level.
	Notification : { tag : Str, title : Str, body : Str, room_id : Str, root : Str }

	## A row of a Rooms pane: a room, or with `heading`, the title of a kind
	## of rooms.
	RoomRow : { key : Str, heading : Str, room : Rooms.Room }

	## A Files pane's directories open, and the file it shows, "" for none.
	FilePane : { pane : Str, folders : List(Str), file : Str }

	## The composer of a comment: on the lines `start` to `end` of a side of
	## the file or diff a pane shows, as a new thread; or a reply to a thread;
	## or a draft edited. Closed, its pane is "".
	Composer : { pane : Str, path : Str, scope : Review.Scope, side : Review.Side, start : U32, end : U32, thread : Str, editing : Str, text : Str }

	## The layout of a preset or snapshot, its parts split as `split_parts`
	## does.
	layout_of : Snapshot -> Layout
	layout_of = |{ version, shell, grid, collapsed, hidden, .. }| { shell, grid: Model.split_parts(version, grid), collapsed, hidden }

	## The grid of a snapshot of `version`, with a part split since then
	## followed by the part split from it: before version 7, a Rooms pane
	## showed a room too, which a Room pane beside it now does, and a Tickets
	## pane a ticket, as a Ticket pane now does.
	split_parts : U32, Grid.Layout -> Grid.Layout
	split_parts = |version, grid| {
		split = |listed_pane|
			match listed_pane.widget {
				"rooms" if version < 7 => [listed_pane, { id: "${listed_pane.id}-room", widget: "room", pinned: "", options: [] }]
				"tickets" if version < 7 => [listed_pane, { id: "${listed_pane.id}-ticket", widget: "ticket", pinned: "", options: [] }]
				_ => [listed_pane]
			}
		{ ..grid, tiles: grid.tiles.map(|tile| { ..tile, panes: tile.panes.join_map(split) }) }
	}

	## liton's own presets (setup/Default.roc): Developer, the default,
	## Inbox and Tiling.
	developer : Layout
	developer = Model.layout_of(Default.developer.snapshot)

	## The Inbox preset's layout.
	inbox : Layout
	inbox = Model.layout_of(Default.inbox.snapshot)

	## The Tiling preset's layout.
	tiling : Layout
	tiling = Model.layout_of(Default.tiling.snapshot)

	## The model at start, laid out as the snapshot `saved` says, or as the
	## default preset if it can't be read.
	initial : Str -> State
	initial = |saved| {
		kept = Model.restore_deck(saved)
		restored = kept.map_ok(|surfaces_kept| surfaces_kept.first().map_ok(|surface| surface.snapshot) ?? Default.developer.snapshot)
		Model.layout(
			{
				daemon: { id: "", name: "" },
				unreachable: Bool.False,
				capabilities: [],
				providers: [],
				transformers: [],
				sessions: [],
				listed: { sessions: [], workspaces: { projects: [], workspaces: [] } },
				editing: [],
				timelines: [],
				focus: [],
				sub_focus: None,
				workspace_views: [],
				workspaces: { projects: [], workspaces: [] },
				shell: Tiling,
				frame: restored.map_ok(|loaded| loaded.frame) ?? Default.developer.snapshot.frame,
				grid: Grid.empty,
				collapsed: [],
				hidden: [],
				active_tile: "",
				jump: { serial: 0, panel: "", replace: "", push: "" },
				url_hash: "",
				next_id: 1,
				drafts: [],
				attachments: [],
				attachment_serial: 0,
				ticket_images: [],
				drafts_rewritten: { pane: "", count: 0 },
				coarse_pointer: Bool.False,
				operating_system: Other,
				outbox: { serial: 0, request: ListSessions },
				sent: [],
				attention: [],
				attending: [],
				attention_outbox: { serial: 0, request: ListItems },
				inbox_selected: [],
				poll: { serial: 0, subjects: [], topics: [] },
				polling: Bool.False,
				poll_again: Bool.False,
				waited: 0,
				cursors: [],
				refresh: { offered: Bool.False, on_its_way: Bool.False, serial: 0 },
				refreshing: [],
				notice: "",
				show_settings: Bool.False,
				settings_page: { section: "surface", pushed: Bool.False },
				keys_typed: { keys: [], serial: 0 },
				palette: { open: Bool.False, query: "", picked: 0 },
				ran: [],
				show_shortcuts: Bool.False,
				snapshot_text: "",
				presets: Default.setup.presets,
				kept_layout: restored.is_ok(),
				surface: kept.map_ok(|surfaces_kept| surfaces_kept.first().map_ok(|surface| surface.name) ?? "") ?? Default.setup.default_preset,
				deck: kept ?? Model.deck_of(Default.setup.presets, Default.developer, Default.setup.deck),
				deck_shown: 0,
				deck_slide: { serial: 0, toward: Next },
				deck_press: Up,
				git: [],
				git_changes: [],
				git_hunks: [],
				git_panes: [],
				trees: [],
				texts: [],
				file_panes: [],
				reviews: [],
				reviewing: [],
				composer: Model.closed_composer,
				review_desk: ReviewDesk.initial,
				rooms: [],
				room_members: [],
				room_notes: [],
				room_logs: [],
				room_asks: [],
				room_search: "",
				rooms_out_of_view: [],
				channel: ChannelDesk.closed,
				rooms_archived: [],
				archived_shown: Bool.False,
				themes: Default.setup.themes,
				default_theme: Default.setup.default_theme,
				theme: restored.map_ok(|loaded| loaded.theme) ?? Default.developer.snapshot.theme,
				theme_chosen: restored.map_ok(|loaded| !loaded.theme.is_empty()) ?? Bool.False,
				glass: Bool.True,
				wallpaper: { url: "", dim: ThemeDim },
				locked: Bool.False,
				sign_ins: [],
				sign_ins_seen: [],
				pairing: { unpaired: Bool.False, code: "", from_url: Bool.False, sent: { serial: 0, code: "", name: "" }, sending: Bool.False, failed: "", paired: 0, devices: [], listings: 0, revoking: [], revoke: { serial: 0, id: "" }, offer: { serial: 0, asking: Bool.False, code: "", link: "" }, invite: "", passkeys: [], rp_id: "", deleting: [], delete: { serial: 0, id: "" }, ceremony: Model.ceremony_idle, logout: 0 },
				focused_pane: "",
				menu: "",
				renaming: Model.not_renaming,
				now: 0,
				copied: "",
				clipboard: { serial: 0, key: "", text: "" },
				room_file_shown: "",
				notifications: { asked: Bool.False, serial: 0, shown: [] },
				jumps: [],
				windows: [],
				opened_folds: [],
				voice: Speech.initial,
				form: Model.closed_form,
				ticket_start: Model.no_start,
				start_choice: { agent: "", model: "" },
				creating: [],
				call_outbox: { serial: 0, key: "", text: "" },
				agents: [],
				tickets: TicketDesk.initial,
				history: History.initial,
				schedules: ScheduleDesk.initial,
				hosts: HostDesk.initial,
				limits: LimitDesk.initial,
				connections: ConnectionDesk.initial,
				people: PeopleDesk.initial,
				report: ReportDesk.closed,
				shown_notices: [],
				report_project: "",
				version: { running: "", served: "" },
				reloads: 0,
			},
			restored.map_ok(Model.layout_of) ?? Model.developer,
		)
	}

	## Shows a layout, counting ids on from the numbers ending theirs. A
	## Workbench shows the panel the URL names first, or its main area.
	layout : State, Layout -> State
	layout = |state, { shell, grid, collapsed, hidden }| {
		ids = grid.tiles.join_map(|tile| tile.panes.map(|listed_pane| listed_pane.id).append(tile.id))
		next_id = ids.fold(1, |next, id| U64.max(next, (U64.from_str(id.split_last("-").map_ok(|parts| parts.after) ?? "") ?? 0) + 1))
		slot = if (shell == Workbench) Model.slot_hashed(state.url_hash) else Free
		laid = { ..state, shell, grid, next_id, collapsed, hidden }
		shown = if (shell == Workbench) Model.slot_tile(laid, slot) else grid.tiles.first().map_ok(|tile| tile.id) ?? ""
		jump = { serial: state.jump.serial + 1, panel: Model.panel_ref(slot), replace: "", push: "" }
		{ ..laid, jump, active_tile: shown }
	}

	## The snapshot of the layout as it is now.
	snapshot : State -> Snapshot
	snapshot = |state| { version: Setup.snapshot_version, shell: state.shell, frame: state.frame, grid: state.grid, collapsed: state.collapsed, hidden: state.hidden, theme: state.theme }

	## The deck as it is now, the surface shown as the layout shows it.
	deck : State -> List(Surface)
	deck = |state| state.deck.map_with_index(|surface, index| if (index == state.deck_shown) { name: state.surface, snapshot: Model.snapshot(state), focus: state.focus } else surface)

	## The deck as the browser keeps it, without the focus.
	deck_snapshot : State -> Setup.Deck
	deck_snapshot = |state| { version: Setup.snapshot_version, surfaces: Model.deck(state).map(|surface| { name: surface.name, snapshot: surface.snapshot }) }

	## A new deck: the preset a client starts with, then those `names` name.
	deck_of : List(Setup.Preset), Setup.Preset, List(Str) -> List(Surface)
	deck_of = |presets, first, names|
		names.keep_oks(|name| presets.find_first(|preset| preset.name == name and name != first.name)).prepend(first).map(|preset| { name: preset.name, snapshot: preset.snapshot, focus: [] })

	## Shows the deck's surface at `index`, as it was left, keeping the
	## one shown as it is.
	show_surface : State, U64 -> State
	show_surface = |state, index| {
		kept = Model.deck(state)
		match kept.get(index) {
			Ok(surface) if index != state.deck_shown and !state.locked => {
				laid = Model.layout({ ..state, deck: kept, deck_shown: index }, Model.layout_of(surface.snapshot))
				panel = Model.slot_of(laid, laid.active_tile)
				hash = Model.hash_of(laid, if (panel == Main) "" else Model.slot_hash(panel))
				jump = if (hash == state.url_hash) laid.jump else { ..laid.jump, replace: hash }
				deck_slide = { serial: state.deck_slide.serial + 1, toward: if (index > state.deck_shown) Next else Previous }
				{ ..laid, theme: surface.snapshot.theme, frame: surface.snapshot.frame, surface: surface.name, focus: surface.focus, sub_focus: None, focused_pane: "", menu: "", url_hash: hash, jump, deck_slide }
			}
			_ => state
		}
	}

	## Shows the deck's next or previous surface, round from its end to its
	## start.
	step_surface : State, [Next, Previous] -> State
	step_surface = |state, toward| {
		count = state.deck.len()
		index = if (toward == Next) (state.deck_shown + 1) % count else (state.deck_shown + count - 1) % count
		stepped = if (count < 2) state else Model.show_surface(state, index)
		{ ..stepped, deck_slide: { ..stepped.deck_slide, toward } }
	}

	## Adds a surface the daemon offers, by its preset's name, at the
	## deck's end.
	add_surface : State, Str -> State
	add_surface = |state, name|
		match state.presets.find_first(|preset| preset.name == name) {
			Ok(preset) => { ..state, deck: Model.deck(state).append({ name, snapshot: preset.snapshot, focus: [] }) }
			Err(NotFound) => state
		}

	## Moves the deck's surface at `index` a place toward its start or its
	## end, the surface shown staying shown.
	move_surface : State, U64, [Up, Down] -> State
	move_surface = |state, index, way| {
		other = if (way == Up) U64.max(index, 1) - 1 else index + 1
		kept = Model.deck(state)
		match (kept.get(index), kept.get(other)) {
			(Ok(moved), Ok(passed)) if other != index => {
				swapped = kept.map_with_index(|surface, at| if (at == index) passed else if (at == other) moved else surface)
				shown = if (state.deck_shown == index) other else if (state.deck_shown == other) index else state.deck_shown
				Model.with_deck_hash({ ..state, deck: swapped, deck_shown: shown })
			}
			_ => state
		}
	}

	## Removes the deck's surface at `index`, showing the one before it,
	## else after it, if it was shown. The deck keeps one.
	remove_surface : State, U64 -> State
	remove_surface = |state0, index| {
		state = if (index == state0.deck_shown) Model.show_surface(state0, if (index > 0) index - 1 else 1) else state0
		kept = Model.deck(state)
		if kept.len() < 2 or index >= kept.len() {
			state0
		} else {
			Model.with_deck_hash({ ..state, deck: kept.drop_at(index), deck_shown: if (state.deck_shown > index) state.deck_shown - 1 else state.deck_shown })
		}
	}

	## Changes the deck's surface at `index` as `change` changes the layout
	## shown, without showing it.
	on_surface : State, U64, (State -> State) -> State
	on_surface = |state, index, change|
		if index == state.deck_shown {
			change(state)
		} else {
			returned = Model.show_surface(change(Model.show_surface(state, index)), state.deck_shown)
			{ ..returned, deck_slide: state.deck_slide, url_hash: state.url_hash, jump: state.jump, active_tile: state.active_tile, focused_pane: state.focused_pane, sub_focus: state.sub_focus }
		}

	## How the daemon is reached: connecting until its manifest is read,
	## then connected, or unreachable while it doesn't answer.
	connection : State -> [Connecting, Connected, Unreachable]
	connection = |state|
		if (state.unreachable) Unreachable else if (state.daemon.id.is_empty()) Connecting else Connected

	## How a provider the daemon offers is doing, and why: as the daemon is
	## reached, and a speech provider as its engine is (`Speech.State`).
	provider_health : State, Manifest.Provider -> { health : [Ready, Starting, Down], why : Str }
	provider_health = |state, provider|
		if (Model.connection(state) == Unreachable)
			{ health: Down, why: "the daemon doesn't answer" }
		else if (provider.capabilities.contains(Capability.voice_v1))
			match state.voice.engine {
				Ready => { health: Ready, why: "its speech engine is ready" }
				Loading => { health: Starting, why: "its speech engine is loading" }
				Down(why) => { health: Down, why }
			}
		else
			{ health: Ready, why: "connected" }

	## What offers what a part needs: the first provider that offers all of
	## it, else a transformer, else liton for a part needing nothing; or "Not
	## offered".
	offered_by : State, Widgets.Widget -> Str
	offered_by = |state, widget|
		match (Widgets.missing(widget, state.capabilities), state.providers.find_first(|provider| widget.needs.all(|need| provider.capabilities.contains(need)))) {
			([_, ..], _) => "Not offered"
			(_, Ok(provider)) => provider.name
			_ if widget.needs.is_empty() => "liton"
			_ => state.transformers.find_first(|transformer| widget.needs.contains(transformer.offers)).map_ok(|transformer| transformer.name) ?? "Several providers"
		}

	## The providers and transformers offering what the parts of the deck's
	## surface at `index` need, each once, in the order its tiles list them.
	surface_providers : State, U64 -> List(Str)
	surface_providers = |state, index| {
		laid = Model.deck(state).get(index).map_ok(|surface| surface.snapshot) ?? Model.snapshot(state)
		laid.grid.tiles
			.join_map(|tile| tile.panes)
			.fold(
				[],
				|found, listed| {
					by = Model.offered_by(state, Widgets.find(listed.widget))
					if (found.contains(by) or by == "liton" or by == "Not offered") found else found.append(by)
				},
			)
	}

	## The parts the deck's surface at `index` may show, a heading over
	## those of each provider offering what they need: the first that
	## offers all of it, else a transformer, else liton for those needing
	## nothing; then those the daemon doesn't offer what they need, with
	## what is missing. Each is shown while a pane of it shows, neither
	## hidden nor in a drawer hidden.
	surface_parts : State, U64 -> List({ key : Str, heading : Bool, title : Str, detail : Str, shown : Bool, available : Bool })
	surface_parts = |state, index| {
		laid = Model.deck(state).get(index).map_ok(|surface| surface.snapshot) ?? Model.snapshot(state)
		shown = |widget| laid.grid.tiles.any(|tile| !laid.collapsed.contains(Model.slot_in(laid.shell, laid.grid, tile.id)) and tile.panes.any(|listed| listed.widget == widget.id and !laid.hidden.contains(listed.id)))
		found = Widgets.all.fold([], |so_far, widget| if (so_far.contains(Model.offered_by(state, widget))) so_far else so_far.append(Model.offered_by(state, widget)))
		groups = found.drop_if(|group| group == "Not offered").concat(found.keep_if(|group| group == "Not offered"))
		role = |widget|
			match widget.role {
				Navigator => "Navigator"
				View => "View"
				Inspector => "Inspector"
			}
		needs = |widget|
			match (widget.needs, Widgets.missing(widget, state.capabilities)) {
				([], _) => "needs nothing"
				(_, []) => "needs ${Str.join_with(widget.needs.map(Capability.to_str), ", ")}"
				(_, lacking) => "needs ${Str.join_with(lacking.map(Capability.to_str), ", ")}, which no provider offers"
			}
		groups.join_map(
			|group| {
				parts = Widgets.all.keep_if(|widget| Model.offered_by(state, widget) == group).map(|widget| { key: widget.id, heading: Bool.False, title: widget.title, detail: "${role(widget)} · ${needs(widget)}", shown: shown(widget), available: group != "Not offered" })
				parts.prepend({ key: "group:${group}", heading: Bool.True, title: group, detail: "", shown: Bool.False, available: Bool.True })
			},
		)
	}

	## Shows a part on the deck's surface at `index`, its panes hidden
	## there shown again, or else one added where it fits; or hides its
	## panes, in a Workbench, else closes them.
	show_part : State, { index : U64, widget : Str, shown : Bool } -> State
	show_part = |state, { index, widget, shown }|
		Model.on_surface(
			state,
			index,
			|laid| {
				holding = laid.grid.tiles.join_map(|tile| tile.panes.keep_if(|listed| listed.widget == widget).map(|listed| (listed.id, tile.id)))
				if !shown {
					holding.fold(laid, |so_far, (pane_id, _)| if (so_far.shell == Workbench) Model.hide_pane(so_far, pane_id) else Model.close_pane(so_far, pane_id))
				} else {
					match holding.first() {
						Ok((pane_id, tile_id)) => Model.show_pane({ ..laid, collapsed: laid.collapsed.drop_if(|slot| slot == Model.slot_of(laid, tile_id)) }, pane_id)
						Err(_) => {
							added = Model.add_pane(laid, widget)
							fits = Widgets.find(widget).slots.first() ?? Main
							if (added.shell == Workbench and fits != Main) Model.move_to_slot(added, "added-${laid.next_id.to_str()}", fits) else added
						}
					}
				}
			},
		)

	## Names the surface shown in the URL again once its place changed,
	## with the panel the URL names.
	with_deck_hash : State -> State
	with_deck_hash = |state| {
		panel = Str.split_on(state.url_hash.drop_prefix("#"), "&").drop_if(|part| part.is_empty() or part.starts_with("deck=")).map(|part| "#${part}")
		hash = Model.hash_of(state, panel.first() ?? "")
		if (hash == state.url_hash) state else { ..state, url_hash: hash, jump: { serial: state.jump.serial + 1, panel: "", replace: hash, push: "" } }
	}

	## A press lifted off the deck's strip: a swipe a fifth of its width or
	## more toward its start goes to the next surface, toward its end to
	## the previous, as a page is turned.
	deck_swiped : State, { pointer : U32, across : U16 } -> State
	deck_swiped = |state, { pointer, across }| {
		lifted = { ..state, deck_press: Up }
		match state.deck_press {
			Down(press) if press.pointer == pointer and press.across >= across + 2000 => Model.step_surface(lifted, Next)
			Down(press) if press.pointer == pointer and across >= press.across + 2000 => Model.step_surface(lifted, Previous)
			_ => lifted
		}
	}

	## Whether the deck's surface at `index` shows its tiles joined.
	joined_at : State, U64 -> Bool
	joined_at = |state, index| Model.deck(state).get(index).map_ok(|surface| surface.snapshot.frame == Joined) ?? Bool.False

	## Shows the deck's surface at `index` joined, or as tiles apart.
	join_surface : State, { index : U64, joined : Bool } -> State
	join_surface = |state, { index, joined }| {
		frame = if (joined) Joined else Tiles
		if (index == state.deck_shown) Model.with_snapshot_text({ ..state, frame: frame }) else { ..state, deck: state.deck.map_with_index(|surface, at| if (at == index) { ..surface, snapshot: { ..surface.snapshot, frame: frame } } else surface) }
	}

	## The deck's surfaces by their places, titled by their names, else
	## by their places.
	## Each has its preview's URL and whether the daemon offers what it needs.
	deck_titles : State -> List({ index : U64, title : Str, shown : Bool, preview : Str, offered : Bool })
	deck_titles = |state| Model.deck(state).map_with_index(|surface, index| { index, title: if (surface.name.is_empty()) "Surface ${(index + 1).to_str()}" else surface.name, shown: index == state.deck_shown, preview: Model.preview("surface", surface.name), offered: Model.offers(state, { name: surface.name, snapshot: surface.snapshot }) })

	## The URL of the thumbnail of a surface or a part (`kind` "surface" or
	## "widget") by its name, as `zig build devtool -- previews` renders
	## them into ui/previews.
	preview : Str, Str -> Str
	preview = |kind, name| "previews/${kind}-${Str.join_with(Str.split_on(name.with_ascii_lowercased(), " "), "-")}.webp"

	## The URL hash naming a Workbench's panel (`slot_hash`) on the deck's
	## surface shown, which it names once the deck has switched:
	## `#deck=2&left` is the left drawer of the second.
	hash_of : State, Str -> Str
	hash_of = |state, panel_hash| {
		deck_part = if (state.deck_shown > 0 or state.url_hash.contains("deck=")) ["deck=${(state.deck_shown + 1).to_str()}"] else []
		parts = deck_part.concat(if (panel_hash.is_empty()) [] else [panel_hash.drop_prefix("#")])
		if (parts.is_empty()) "" else "#${Str.join_with(parts, "&")}"
	}

	## The surface a URL hash names by its place in the deck.
	deck_hashed : Str -> Try(U64, [NotFound])
	deck_hashed = |hash|
		match Str.split_on(hash.drop_prefix("#"), "&").keep_oks(|part| if (part.starts_with("deck=")) U64.from_str(part.drop_prefix("deck=")) else Err(NotFound)) {
			[number, ..] if number >= 1 => Ok(number - 1)
			_ => Err(NotFound)
		}

	## Takes the deck another window of this browser kept, whose surfaces
	## were added, removed, moved or changed there. This window keeps
	## showing its surface, at its place, else where it moved, else the
	## nearest, as that window left it if it changed; each surface keeps
	## this window's focus.
	deck_changed : State, Str -> State
	deck_changed = |state, text|
		match Model.restore_deck(text) {
			Ok(read) => {
				own = Model.deck(state)
				followed = read.map_with_index(|surface, at| { ..surface, focus: own.get(at).map_ok(|old| if (old.name == surface.name) old.focus else []) ?? [] })
				named = |at| followed.get(at).map_ok(|surface| surface.name == state.surface) ?? Bool.False
				index = if (named(state.deck_shown)) state.deck_shown else followed.find_first_index(|surface| surface.name == state.surface) ?? U64.min(state.deck_shown, followed.len() - 1)
				moved = { ..state, deck: followed, deck_shown: index }
				match followed.get(index) {
					Ok(shown) if shown.name != state.surface or Json.to_str(shown.snapshot) != Json.to_str(Model.snapshot(state)) => { ..Model.layout(moved, Model.layout_of(shown.snapshot)), theme: shown.snapshot.theme, surface: shown.name, focus: shown.focus }
					_ => moved
				}
			}
			Err(Invalid) => state
		}

	## Reads the deck a browser kept, or a snapshot of one surface as a deck
	## of it (`restore`), its name "". A surface that doesn't read is left out.
	restore_deck : Str -> Try(List(Surface), [Invalid])
	restore_deck = |text| {
		decked : Try({ version : U32, surfaces : List({ name : Str, snapshot : Setup.Unframed }) }, _)
		decked = Json.parse(text)
		framing : Try({ surfaces : List({ snapshot : { frame : Setup.Frame } }) }, _)
		framing = Json.parse(text)
		frames = framing.map_ok(|saved| saved.surfaces.map(|surface| surface.snapshot.frame)) ?? []
		read = match decked {
			Ok({ version, surfaces: kept }) if version >= 9 => Setup.framed_presets(kept, frames).keep_oks(|surface| Model.restore(Json.to_str(surface.snapshot)).map_ok(|restored| { name: surface.name, snapshot: restored }))
			_ => Model.restore(text).map_ok(|restored| [{ name: "", snapshot: restored }]) ?? []
		}
		if (read.is_empty()) Err(Invalid) else Ok(read.map(|kept| { name: kept.name, snapshot: kept.snapshot, focus: [] }))
	}

	## A layout as a snapshot showing the setup's default theme.
	snapshot_of : Layout -> Snapshot
	snapshot_of = |{ shell, grid, collapsed, hidden }| { version: Setup.snapshot_version, shell, frame: Setup.frame_of(shell), grid, collapsed, hidden, theme: "" }

	## Opens Settings, a phone's at its list of sections, or closes it.
	toggle_settings : State -> State
	toggle_settings = |state| if (state.locked and !state.show_settings) state else Model.with_snapshot_text({ ..state, show_settings: !state.show_settings, settings_page: { ..state.settings_page, pushed: Bool.False } })

	## Opens Settings at Passkeys & devices, a locked UI's too.
	open_passkeys : State -> State
	open_passkeys = |state| { ..state, show_settings: Bool.True, settings_page: { section: "devices", pushed: Bool.True } }

	## Shows a section of Settings, over its list on a phone.
	## Opens Settings at what the daemon connects.
	show_host : State -> State
	show_host = |state| Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "host")

	## Shows Settings' section `section`.
	show_section : State, Str -> State
	show_section = |state, section| { ..state, settings_page: { section, pushed: Bool.True } }

	## The snapshot settings show, of the layout as it is now.
	with_snapshot_text : State -> State
	with_snapshot_text = |state| { ..state, snapshot_text: Json.to_str(Model.snapshot(state)) }

	## Reads a snapshot, a Workbench's only if its grid keeps a Workbench's
	## rules (`workbench_holds`). One naming no frame is in its shell's
	## (`Setup.frame_of`). Before version 8, its columns are laid out
	## as a grid (`Setup.grid_of`); before version 7, its parts split as
	## `split_parts` does; before version 6, it hides no panes; before version
	## 5, it shows the setup's default theme; before version 4, panes have
	## their options' defaults and the drawers show. A version 1 or 2 one loads in Tiling, a version 1 one with a
	## column for each pane, unless it holds just the old default's widgets:
	## then it loads the Developer preset.
	restore : Str -> Try(Snapshot, [Invalid])
	restore = |text| {
		gridded : Try(Setup.Unframed, _)
		gridded = Json.parse(text)
		framing : Try({ frame : Setup.Frame }, _)
		framing = Json.parse(text)
		# From version 4 to 7 a snapshot is laid out alike; version 5 names its
		# theme, and version 6 the panes it hides.
		laid : Try({ version : U32, shell : Shell, columns : List(Column), collapsed : List(Slot) }, _)
		laid = Json.parse(text)
		themed : Try({ theme : Str }, _)
		themed = Json.parse(text)
		hiding : Try({ hidden : List(Str) }, _)
		hiding = Json.parse(text)
		third : Try({ version : U32, shell : Shell, columns : List(OldColumn) }, _)
		third = Json.parse(text)
		second : Try({ version : U32, columns : List(OldColumn) }, _)
		second = Json.parse(text)
		first : Try({ version : U32, panes : List(OldPane) }, _)
		first = Json.parse(text)
		laid_out = |shell, columns| shell == Tiling or columns.len() == 3
		match (gridded, laid, third, second, first) {
			(Ok(saved), _, _, _, _) if saved.version >= 8 and (saved.shell == Tiling or Model.workbench_holds(saved.grid)) => Ok(Setup.framed(saved, framing.map_ok(|read| read.frame)))
			(_, Ok({ version, shell, columns, collapsed }), _, _, _) if version >= 4 and version <= 7 and laid_out(shell, columns) => Ok({ ..Model.snapshot_of({ shell, grid: Model.split_parts(version, Setup.grid_of(columns)), collapsed, hidden: if (version >= 6) hiding.map_ok(|saved| saved.hidden) ?? [] else [] }), theme: if (version >= 5) themed.map_ok(|saved| saved.theme) ?? "" else "" })
			(_, _, Ok({ version: 3, shell, columns }), _, _) if laid_out(shell, columns) => Ok(Model.snapshot_of({ shell, grid: Setup.grid_of(Model.with_options(columns)), collapsed: [], hidden: [] }))
			(_, _, _, Ok({ version: 2, columns }), _) => Ok(Model.snapshot_of(Model.migrated(Model.with_options(columns))))
			(_, _, _, _, Ok({ version: 1, panes: listed_panes })) => Ok(Model.snapshot_of(Model.migrated(Model.with_options(listed_panes.map_with_index(|listed_pane, index| { id: "column-${(index + 1).to_str()}", size: 1, tabbed: Bool.False, active: listed_pane.id, panes: [listed_pane] })))))
			_ => Err(Invalid)
		}
	}

	## Columns of panes without options, given none.
	with_options : List(OldColumn) -> List(Column)
	with_options = |columns| columns.map(|{ id, size, tabbed, active, panes: column_panes }| { id, size, tabbed, active, panes: column_panes.map(|listed_pane| { id: listed_pane.id, widget: listed_pane.widget, pinned: listed_pane.pinned, options: [] }) })

	## A snapshot's columns before version 3 as a layout: the Developer preset
	## if it is the old default, else Tiling.
	migrated : List(Column) -> Layout
	migrated = |columns|
		if (columns.map(|column| column.panes.map(|listed_pane| listed_pane.widget)) == [["sessions"], ["chat"], ["capabilities"]]) Model.developer else { shell: Tiling, grid: Setup.grid_of(columns), collapsed: [], hidden: [] }

	## Whether `grid` keeps a Workbench's rules: its left and right drawers
	## are a column each at its edges, with the main area between, each holds
	## a tile, and no tile spans two of them.
	workbench_holds : Grid.Layout -> Bool
	workbench_holds = |grid| {
		last = grid.columns.len()
		within = grid.tiles.all(|tile| if (tile.left == 0) tile.right == 1 else if (tile.right == last) tile.left + 1 == last else Bool.True)
		holds = |slot| grid.tiles.any(|tile| Model.slot_in(Workbench, grid, tile.id) == slot)
		last >= 3 and within and holds(Left) and holds(Main) and holds(Right)
	}

	## Lays out the snapshot pasted into Settings, or says it isn't one.
	load_snapshot : State -> State
	load_snapshot = |state|
		match Model.restore(state.snapshot_text) {
			Ok(loaded) => { ..Model.layout(state, Model.layout_of(loaded)), theme: loaded.theme, frame: loaded.frame, theme_chosen: !loaded.theme.is_empty(), notice: "Loaded a layout of ${loaded.grid.tiles.len().to_str()} tiles." }
			Err(Invalid) => { ..state, notice: "That is not a liton snapshot." }
		}

	## Keeps what the daemon's manifest offers: itself, its providers,
	## transformers and capabilities.
	advertise : State, Manifest.Offered -> State
	advertise = |state, offered| { ..state, unreachable: Bool.False, daemon: offered.daemon, providers: offered.providers, transformers: offered.transformers, capabilities: Manifest.offered(offered) }

	## Offers the presets and themes the daemon's setup offers, if any, and
	## shows the preset it starts with, in its theme or else the setup's
	## default, unless the layout is the one the browser kept; and keeps the
	## project it files reports in.
	set_up : State, Setup.Offered -> State
	set_up = |state1, offered| {
		state0 = { ..state1, report_project: offered.report_project }
		state = if (offered.themes.is_empty()) state0 else { ..state0, themes: offered.themes, default_theme: offered.default_theme }
		match Setup.starting(offered) {
			Err(NoPresets) => state
			Ok(_) if state.kept_layout => { ..state, presets: offered.presets }
			Ok(preset) => {
				opened = Model.deck_of(offered.presets, preset, offered.deck).keep_if(|surface| surface.name == preset.name or Model.offers(state, { name: surface.name, snapshot: surface.snapshot }))
				{ ..Model.use_preset({ ..state, presets: offered.presets, theme: if (state.theme_chosen) state.theme else "", deck: opened, deck_shown: 0 }, preset.name), kept_layout: Bool.True }
			}
		}
	}

	## Whether the daemon offers what a preset's navigators and views need,
	## those it shows as it opens (each tile's active pane, but for those of
	## a collapsed drawer), or its manifest is still to be read, as liton's
	## own presets show until the setup's arrive. An inspector without its
	## capability shows what it needs, as a pane opened from a collapsed
	## drawer does.
	offers : State, Setup.Preset -> Bool
	offers = |state, preset| {
		needed = |shown| Widgets.find(shown.widget).role != Inspector
		shown_tiles = preset.snapshot.grid.tiles.drop_if(|tile| preset.snapshot.collapsed.contains(Model.slot_in(preset.snapshot.shell, preset.snapshot.grid, tile.id)))
		opened = shown_tiles.join_map(|tile| tile.panes.keep_if(|shown| shown.id == tile.active and needed(shown)))
		state.daemon.id.is_empty() or opened.all(|shown| Widgets.missing(Widgets.find(shown.widget), state.capabilities).is_empty())
	}

	## The surfaces to open: the presets the daemon offers what they need.
	surfaces : State -> List(Setup.Preset)
	surfaces = |state| state.presets.keep_if(|preset| Model.offers(state, preset))

	## Shows a preset's layout, and its theme if it names one while this
	## browser has no theme of its own.
	use_preset : State, Str -> State
	use_preset = |state, name|
		match state.presets.find_first(|preset| preset.name == name) {
			Ok(preset) => { ..Model.layout(state, Model.layout_of(preset.snapshot)), theme: if (state.theme_chosen or preset.snapshot.theme.is_empty()) state.theme else preset.snapshot.theme, frame: preset.snapshot.frame, surface: name }
			Err(NotFound) => state
		}

	## The theme shown: the one picked, else the setup's default, else the
	## first offered.
	theme_shown : State -> Setup.Theme
	theme_shown = |state| {
		named = |name| state.themes.find_first(|theme| theme.name == name)
		match (named(state.theme), named(state.default_theme)) {
			(Ok(picked), _) => picked
			(_, Ok(default)) => default
			_ => state.themes.first() ?? Default.pastoral
		}
	}

	## Shows the theme `name`, picked in this browser.
	use_theme : State, Str -> State
	use_theme = |state, name| { ..state, theme: name, theme_chosen: Bool.True }

	## Marks the pane clicked or focused in, and shows its tile on a narrow
	## screen. Another pane's menu, or one of its rows', closes.
	focus_pane : State, { pane : Str, tile : Str } -> State
	focus_pane = |state, { pane: pane_id, tile }| { ..state, focused_pane: pane_id, active_tile: tile, menu: if (state.menu == pane_id or state.menu.starts_with("${pane_id} ")) state.menu else "" }

	## Opens a pane's menu, or closes it when open.
	toggle_menu : State, Str -> State
	toggle_menu = |state, pane_id| { ..state, menu: if (state.menu == pane_id) "" else pane_id }

	## What names a row's ⋮ menu in `menu`.
	row_menu_key : { pane_id : Str, key : Str } -> Str
	row_menu_key = |{ pane_id, key }| "${pane_id} ${key}"

	## What a row's ⋮ menu offers: on a project, a new workspace of it and
	## renaming it; on a workspace, a new agent there, and renaming, pinning
	## or unpinning and archiving it with its agents; on a session, a new agent beside it,
	## stopping it while it works, marking it read or unread unless it works,
	## renaming it, pinning or unpinning its workspace, copying its id,
	## reconnecting its MCP servers and archiving it. Each edit is offered where its capability is.
	RowAction : [NewWorkspace, NewAgent, Stop, MarkRead, MarkUnread, Rename, Pin, CopyId, Heartbeat, Reconnect, Archive]

	## The ⋮ menu of the row `key` (see `RowAction`).
	row_menu : State, Str -> List({ label : Str, action : RowAction })
	row_menu = |state, key| {
		offered = |capability, items| if (state.capabilities.contains(capability)) items else []
		pin = Model.row_workspace(state, key).map_ok(|workspace| offered(Capability.workspaces_v1, [{ label: if (workspace.pinned) "Unpin" else "Pin", action: Pin }])) ?? []
		rename = |capability| offered(capability, [{ label: "Rename", action: Rename }])
		match Context.from_str(key) {
			_ if key.starts_with("group:") => if (state.workspaces.projects.any(|project| "group:${project.id}" == key)) [{ label: "New workspace", action: NewWorkspace }].concat(rename(Capability.workspaces_v1)) else []
			Ok(Workspace(_)) => [{ label: "New agent", action: NewAgent }].concat(rename(Capability.workspaces_v1)).concat(pin).concat(offered(Capability.workspaces_v1, [{ label: "Archive workspace", action: Archive }]))
			Ok(Session(session_id)) if !Model.starting(state, session_id) => {
				listed_session = Model.session(state, session_id)
				read = state.attention.find_first(|item| item.session_id == session_id and item.state != Working).map_ok(|_| if (Model.unread(state, session_id)) [{ label: "Mark read", action: MarkRead }] else [{ label: "Mark unread", action: MarkUnread }]) ?? []
				(if (Model.row_workspace(state, key).is_ok()) [{ label: "New agent beside it", action: NewAgent }] else [])
					.concat(if (Model.busy(listed_session.status)) [{ label: "Stop agent", action: Stop }] else [])
					.concat(read)
					.concat(rename(Capability.chat_v1))
					.concat(pin)
					.append({ label: "Copy id", action: CopyId })
					.concat(offered(Capability.schedules_v1, [{ label: "Heartbeat…", action: Heartbeat }]))
					.concat(offered(Capability.chat_v1, [{ label: "Reconnect MCP servers", action: Reconnect }]))
					.concat(offered(Capability.chat_v1, [{ label: "Archive", action: Archive }]))
			}
			_ => []
		}
	}

	## The workspace a row names, or the one its session works in.
	row_workspace : State, Str -> Try(Workspaces.Workspace, [NotFound])
	row_workspace = |state, key| state.workspaces.workspaces.find_first(|workspace| Context.to_str(Workspace(workspace.id)) == key or workspace.session_ids.contains(key))

	## Does what a row's ⋮ menu offers, and closes it.
	row_act : State, { pane_id : Str, key : Str, action : RowAction } -> State
	row_act = |state0, { pane_id: asked_in, key, action }| {
		state = { ..state0, menu: "" }
		# The workspace header's menu acts as the first Workspaces pane's.
		pane_id = if (asked_in == Model.header_menu) Model.panes(state).find_first(|shown| shown.widget == "workspaces").map_ok(|shown| shown.id) ?? asked_in else asked_in
		match action {
			NewWorkspace | NewAgent => Model.open_form(state, { pane_id, key })
			Stop => Model.stop_session(state, key)
			MarkRead => Model.mark_seen(state, [key], Bool.True)
			MarkUnread => Model.mark_seen(state, [key], Bool.False)
			CopyId => Model.copy(state, { key: "id:${key}", text: key })
			Heartbeat => Model.new_schedule(state, Ok(key))
			Reconnect => Model.reconnect(state, key)
			Rename => { ..state, renaming: { pane: pane_id, key, text: Model.row_name(state, key) }, jump: { serial: state.jump.serial + 1, panel: "rename", replace: "", push: "" } }
			Pin => Model.row_workspace(state, key).map_ok(|workspace| Model.edit(state, Workspaces(Pin({ workspace_id: workspace.id, pinned: !workspace.pinned })))) ?? state
			Archive =>
				match Context.from_str(key) {
					Ok(Workspace(workspace_id)) => Model.edit(state, Workspaces(Archive({ workspace_id: workspace_id })))
					Ok(Session(session_id)) => Model.edit(state, Chat(Archive({ session_id: session_id })))
					_ => state
				}
		}
	}

	## What names the workspace header's ⋯ menu in place of a pane.
	header_menu : Str
	header_menu = "workspace-header"

	## The workspace a Workbench's main area shows as tabs: its key, its
	## name and its project's, and its uncommitted lines added and removed.
	workspace_header : State -> { key : Str, title : Str, project : Str, counts : Counts }
	workspace_header = |state|
		match Model.focused(state, [Workspace]) {
			Workspace(workspace_id) => {
				found = state.workspaces.workspaces.find_first(|workspace| workspace.id == workspace_id)
				project_id = found.map_ok(|workspace| workspace.project_id) ?? ""
				{
					key: Context.to_str(Workspace(workspace_id)),
					title: found.map_ok(|workspace| workspace.name) ?? "",
					project: state.workspaces.projects.find_first(|project| project.id == project_id).map_ok(|project| project.name) ?? "",
					counts: found.map_ok(|workspace| Model.change_counts(state, workspace)) ?? Model.no_counts,
				}
			}
			_ => { key: "", title: "", project: "", counts: Model.no_counts }
		}

	## A rename while no row is being renamed.
	not_renaming : { pane : Str, key : Str, text : Str }
	not_renaming = { pane: "", key: "", text: "" }

	## The name of the project, workspace or session a row names, as its
	## provider has it.
	row_name : State, Str -> Str
	row_name = |state, key|
		match Context.from_str(key) {
			_ if key.starts_with("group:") => state.workspaces.projects.find_first(|project| "group:${project.id}" == key).map_ok(|project| project.name) ?? ""
			Ok(Workspace(workspace_id)) => state.workspaces.workspaces.find_first(|workspace| workspace.id == workspace_id).map_ok(|workspace| workspace.name) ?? ""
			Ok(Session(session_id)) => Model.session(state, session_id).title
			_ => ""
		}

	## Renames the row being renamed to the name typed, shown at once, unless
	## it is empty or the same.
	rename_row : State -> State
	rename_row = |state0| {
		{ key, text, .. } = state0.renaming
		state = { ..state0, renaming: Model.not_renaming }
		name = text.trim()
		match Context.from_str(key) {
			_ if name.is_empty() or name == Model.row_name(state, key) => state
			_ if key.starts_with("group:") => Model.edit(state, Workspaces(RenameProject({ project_id: key.drop_prefix("group:"), name })))
			Ok(Workspace(workspace_id)) => Model.edit(state, Workspaces(Rename({ workspace_id, name })))
			Ok(Session(session_id)) => Model.edit(state, Chat(Rename({ session_id, title: name })))
			_ => state
		}
	}

	## Sends a rename, pin or archive, shown at once.
	edit : State, Edit -> State
	edit = |state, change| {
		serial = state.call_outbox.serial + 1
		text = match change {
			Chat(request) => Json.to_str({ capability: "chat.v1", request })
			Workspaces(request) => Json.to_str({ capability: "workspaces.v1", request })
		}
		Model.relisted({ ..state, editing: state.editing.append({ serial, edit: change, accepted: 0 }), call_outbox: { serial, key: "edit", text }, notice: "" })
	}

	## Takes the daemon's answer to an edit: accepted, it holds until the
	## poll it asks for shows it; refused, it is undone, with why.
	edit_answered : State, U64, Str -> State
	edit_answered = |state, serial, text| {
		answered : Try(Protocol.Answer([Accepted, Rejected(Str)]), _)
		answered = Json.parse(text)
		undone = |reason| Model.relisted({ ..state, editing: state.editing.drop_if(|asked| asked.serial == serial), notice: reason })
		match answered {
			Ok(Ok(Accepted)) => Model.poll({ ..state, editing: state.editing.map(|asked| if (asked.serial == serial) { ..asked, accepted: state.poll.serial + 1 } else asked) })
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## The sessions and workspaces as the daemon last listed them, with the
	## edits on their way applied.
	## Once workspaces are listed, a workspace focused that they no longer
	## list, nor is starting, gives way to the latest session's
	## (`Model.focus_latest`), shown as picking it would, as does its
	## session; with none left, its ticket's view is hidden.
	relisted : State -> State
	relisted = |state| {
		shown = state.editing.fold({ ..state, sessions: state.listed.sessions, workspaces: state.listed.workspaces }, |so_far, asked| Model.edited(so_far, asked.edit))
		listing_read = shown.cursors.any(|known| known.capability == "workspaces.v1")
		match Model.focused(shown, [Workspace]) {
			Workspace(workspace_id) if listing_read and !shown.workspaces.workspaces.any(|workspace| workspace.id == workspace_id) and !shown.creating.any(|creating| Model.created_id(creating) == workspace_id) => {
				moved = Model.focus_latest({ ..shown, focus: shown.focus.drop_if(|kept| [Workspace, Session].contains(Context.kind(kept))) })
				match Model.focused(moved, [Workspace]) {
					Workspace(next) => Model.show_workspace(moved, next)
					_ => { ..moved, hidden: moved.hidden.concat(Model.panes(moved).keep_if(|view| view.pinned.is_empty() and Widgets.shows(Widgets.find(view.widget), View, Ticket) and !moved.hidden.contains(view.id)).map(|view| view.id)) }
				}
			}
			_ => shown
		}
	}

	## The listings as an edit leaves them: renamed, pinned, or without what
	## it archived, a workspace with its sessions.
	edited : State, Edit -> State
	edited = |state, change| {
		listed = state.workspaces
		each_workspace = |change_one| { ..state, workspaces: { ..listed, workspaces: listed.workspaces.map(change_one) } }
		match change {
			Chat(Rename({ session_id, title })) => { ..state, sessions: state.sessions.map(|listed_session| if (listed_session.id == session_id) { ..listed_session, title } else listed_session) }
			Chat(Configure({ session_id, model, mode, thinking })) => {
				named = |chosen, kept| if (chosen.is_ok()) chosen else kept
				{ ..state, sessions: state.sessions.map(|listed_session| if (listed_session.id == session_id) { ..listed_session, model: named(model, listed_session.model), mode: named(mode, listed_session.mode), thinking: named(thinking, listed_session.thinking) } else listed_session) }
			}
			Workspaces(Rename({ workspace_id, name })) => each_workspace(|workspace| if (workspace.id == workspace_id) { ..workspace, name } else workspace)
			Workspaces(RenameProject({ project_id, name })) => { ..state, workspaces: { ..listed, projects: listed.projects.map(|project| if (project.id == project_id) { ..project, name } else project) } }
			Chat(Archive({ session_id })) => { ..each_workspace(|workspace| { ..workspace, session_ids: workspace.session_ids.drop_if(|id| id == session_id) }), sessions: state.sessions.drop_if(|listed_session| listed_session.id == session_id) }
			Workspaces(Pin({ workspace_id, pinned })) => each_workspace(|workspace| if (workspace.id == workspace_id) { ..workspace, pinned } else workspace)
			Workspaces(Archive({ workspace_id })) => {
				archived = listed.workspaces.find_first(|workspace| workspace.id == workspace_id).map_ok(|workspace| workspace.session_ids) ?? []
				{ ..state, sessions: state.sessions.drop_if(|listed_session| archived.contains(listed_session.id)), workspaces: { ..listed, workspaces: listed.workspaces.drop_if(|workspace| workspace.id == workspace_id) } }
			}
			_ => state
		}
	}

	## What a session's composer chip switches.
	Setting : [Mode, Model, Thinking]

	## Each kind of agent's models as liton offers them. Claude's, named
	## `claude-<family>-<major>[-<minor>]`, keep the two newest versions of
	## each family (Opus, Sonnet, Fable, Haiku) with their 1M variants, each
	## family's newest first, the families in the order the provider first
	## lists them; one the provider names by its id alone, as one from
	## Claude's settings, gets its family's name ("claude-opus-5-6" is
	## "Opus 5.6"). Other models stay as listed.
	recent_models : List(Chat.Agent) -> List(Chat.Agent)
	recent_models = |kinds|
		kinds.map(
			|kind| {
				models = kind.models ?? []
				parsed = models.map_with_index(|offered, index| { offered, index, version: Model.claude_version(offered.id) })
				distinct = |values| values.fold([], |so_far, value| if (so_far.contains(value)) so_far else so_far.append(value))
				families = distinct(parsed.keep_oks(|entry| entry.version.map_ok(|version| version.family)))
				later = |a, b| if (a > b) Before else if (a < b) After else Same
				two_newest = |family| distinct(parsed.keep_oks(|entry| entry.version).keep_if(|version| version.family == family).map(|version| version.number)).sort_with(later).take_first(2)
				number_of = |entry| entry.version.map_ok(|version| version.number) ?? 0
				named = |entry|
					match entry.version {
						Ok(version) if entry.offered.label == entry.offered.id => { ..entry.offered, label: version.label }
						_ => entry.offered
					}
				claude = families.join_map(
					|family| {
						kept = two_newest(family)
						parsed
							.keep_if(|entry| entry.version.map_ok(|version| version.family == family and kept.contains(version.number)) ?? Bool.False)
							.sort_with(|a, b| if (number_of(a) != number_of(b)) later(number_of(a), number_of(b)) else later(b.index, a.index))
							.map(named)
					},
				)
				others = parsed.keep_if(|entry| entry.version.is_err()).map(|entry| entry.offered)
				if (claude.is_empty()) kind else { ..kind, models: Ok(claude.concat(others)) }
			},
		)

	## A Claude model id's family and version, as `claude-opus-5-6` is Opus 5.6
	## (number 506), `claude-sonnet-5[1m]` Sonnet 5 1M and
	## `claude-haiku-4-5-20251001` Haiku 4.5; its name, for one listed by id.
	claude_version : Str -> Try({ family : Str, number : U64, label : Str }, [NotClaude])
	claude_version = |id| {
		wide = id.ends_with("[1m]")
		parts = id.drop_suffix("[1m]").split_on("-")
		# A version's part is a number of one or two digits; a date isn't.
		small = |part| if (part.to_utf8().len() <= 2) U64.from_str(part).map_err(|_| NotClaude) else Err(NotClaude)
		match parts {
			["claude", family, major, .. as rest] if !family.is_empty() =>
				match (small(major), rest.first().map_ok(small)) {
					(Ok(whole), Ok(Ok(part))) => Ok({ family, number: whole * 100 + part, label: "${Model.family_name(family)} ${whole.to_str()}.${part.to_str()}${if (wide) " 1M" else ""}" })
					(Ok(whole), _) => Ok({ family, number: whole * 100, label: "${Model.family_name(family)} ${whole.to_str()}${if (wide) " 1M" else ""}" })
					_ => Err(NotClaude)
				}
			_ => Err(NotClaude)
		}
	}

	## A model family's name, its first letter capitalized.
	family_name : Str -> Str
	family_name = |family|
		match family.to_utf8() {
			[first, .. as rest] if first >= 'a' and first <= 'z' => Str.from_utf8_lossy([first - 32].concat(rest))
			_ => family
		}

	## The kind of agent a session runs, as its provider lists it.
	agent_of : State, Chat.Session -> Try(Chat.Agent, [NotListed])
	agent_of = |state, shown_session| state.agents.find_first(|kind| kind.provider == shown_session.provider and kind.agent == shown_session.agent).map_err(|_| NotListed)

	## A session's setting and what it can switch to, each a value and its
	## label: its modes, its agent's models, or the thinking levels of the
	## model it runs. A value none of them is comes first, by its id.
	setting : State, Str, Setting -> { value : Str, label : Str, choices : List({ value : Str, label : Str }) }
	setting = |state, session_id, which| {
		shown_session = Model.session(state, session_id)
		models = Model.agent_of(state, shown_session).map_ok(|kind| kind.models ?? []) ?? []
		(current, offered) =
			match which {
				Mode => (shown_session.mode, (shown_session.modes ?? (Model.agent_of(state, shown_session).map_ok(|kind| kind.modes ?? []) ?? [])).map(|mode| { value: mode.id, label: mode.label }))
				Model => (shown_session.model, models.map(|model| { value: model.id, label: model.label }))
				Thinking => (shown_session.thinking, (models.find_first(|model| Ok(model.id) == shown_session.model).map_ok(|model| model.thinking) ?? []).map(|level| { value: level.id, label: level.label }))
			}
		value = current ?? ""
		listed_choices = if (value.is_empty() or offered.any(|choice| choice.value == value)) offered else offered.prepend({ value, label: value })
		{ value, label: listed_choices.find_first(|choice| choice.value == value).map_ok(|choice| choice.label) ?? value, choices: listed_choices }
	}

	## Switches a session's mode, model or thinking level, shown at once as
	## pending (`Model.configuring`) until a listing shows it, or undone
	## with why.
	configure : State, Str, Setting, Str -> State
	configure = |state, session_id, which, value| {
		chosen = if (value.is_empty()) Err(Missing) else Ok(value)
		if session_id.is_empty() or value.is_empty() or Model.setting(state, session_id, which).value == value {
			state
		} else {
			match which {
				Mode => Model.edit(state, Chat(Configure({ session_id, model: Err(Missing), mode: chosen, thinking: Err(Missing) })))
				Model => Model.edit(state, Chat(Configure({ session_id, model: chosen, mode: Err(Missing), thinking: Err(Missing) })))
				Thinking => Model.edit(state, Chat(Configure({ session_id, model: Err(Missing), mode: Err(Missing), thinking: chosen })))
			}
		}
	}

	## What a session's last turn used, as its composer's meter shows it:
	## the share of its context window filled, in percent, and each count
	## its provider told, said for a person. None while it tells none.
	usage_shown : State, Str -> Try({ percent : U64, context : Str, input : Str, cached : Str, output : Str, cost : Str }, [Untold])
	usage_shown = |state, session_id|
		match Model.session(state, session_id).usage {
			Err(Missing) => Err(Untold)
			Ok(used) => {
				said = |count| count.map_ok(Model.tokens_text) ?? ""
				percent = match (used.context_used, used.context_max) {
					(Ok(filled), Ok(most)) if most > 0 => U64.min(100, (filled * 100 + most // 2) // most)
					_ => 0
				}
				context = match (used.context_used, used.context_max) {
					(Ok(filled), Ok(most)) => "${Model.tokens_text(filled)} of ${Model.tokens_text(most)} (${percent.to_str()}%)"
					(Ok(filled), _) => Model.tokens_text(filled)
					_ => ""
				}
				Ok({ percent, context, input: said(used.input_tokens), cached: said(used.cached_input_tokens), output: said(used.output_tokens), cost: used.cost_usd.map_ok(Model.dollars_text) ?? "" })
			}
		}

	## A count of tokens as a person says it: 950, 41.2k, 1.2M.
	tokens_text : U64 -> Str
	tokens_text = |count| {
		tenths = |unit| {
			scaled = (count * 10 + unit // 2) // unit
			if (scaled % 10 == 0 or scaled >= 1_000) (scaled // 10).to_str() else "${(scaled // 10).to_str()}.${(scaled % 10).to_str()}"
		}
		if (count < 1_000) count.to_str() else if (count < 999_950) "${tenths(1_000)}k" else "${tenths(1_000_000)}M"
	}

	## US dollars to the cent: $0.42, or under a cent, <$0.01.
	dollars_text : Dec -> Str
	dollars_text = |amount| {
		cents = (amount * 100).round_to_u64_try() ?? 0
		padding = if (cents % 100 < 10) "0" else ""
		if (cents == 0 and amount > 0) "<$0.01" else "$${(cents // 100).to_str()}.${padding}${(cents % 100).to_str()}"
	}

	## Switches the session a chat pane shows to the mode after its own, the
	## first after the last, as Shift+Tab does in its composer.
	cycle_mode : State, Str -> State
	cycle_mode = |state, pane_id| {
		session_id = Model.session_of(state, Model.pane(state, pane_id))
		{ value, choices: modes, .. } = Model.setting(state, session_id, Mode)
		next = modes.find_first_index(|choice| choice.value == value).map_ok(|at| (at + 1) % modes.len()) ?? 0
		Model.configure(state, session_id, Mode, modes.get(next).map_ok(|choice| choice.value) ?? "")
	}

	## Whether a switch of a session's setting is on its way.
	configuring : State, Str, Setting -> Bool
	configuring = |state, session_id, which|
		state.editing.any(
			|asked| match asked.edit {
				Chat(Configure(configured)) if configured.session_id == session_id =>
					match which {
						Mode => configured.mode.is_ok()
						Model => configured.model.is_ok()
						Thinking => configured.thinking.is_ok()
					}
				_ => Bool.False
			},
		)

	## Copies a code block, shown as copied at once.
	copy : State, { key : Str, text : Str } -> State
	copy = |state, { key, text }| { ..state, copied: key, clipboard: { serial: state.clipboard.serial + 1, key, text } }

	## Takes the clipboard's answer: refused, the block isn't copied after all.
	copy_answered : State, U64, Bool -> State
	copy_answered = |state, serial, copied| if (copied or serial != state.clipboard.serial) state else { ..state, copied: "", notice: "The browser didn't let liton copy that." }

	## How many times a chat pane was jumped to its latest entry.
	jumps_of : State, Str -> U64
	jumps_of = |state, pane_id| state.jumps.find_first(|jumped| jumped.pane == pane_id).map_ok(|jumped| jumped.count) ?? 0

	## Scrolls a chat pane's timeline to its latest entry, and shows only
	## the latest of it again.
	jump_to_latest : State, Str -> State
	jump_to_latest = |state, pane_id| { ..state, jumps: state.jumps.drop_if(|jumped| jumped.pane == pane_id).append({ pane: pane_id, count: Model.jumps_of(state, pane_id) + 1 }), windows: state.windows.drop_if(|shown| shown.pane == pane_id) }

	## How many of a timeline's latest entries a chat pane shows at first;
	## `Model.show_earlier` adds half as many, few enough to draw while
	## scrolling. Each change of the state refreshes what a pane shows, so a
	## whole long timeline would make every click slow.
	window : U64
	window = 50

	## How many of its session's latest entries a chat pane shows.
	window_of : State, Pane -> U64
	window_of = |state, shown| {
		session_id = Model.session_of(state, shown)
		if (Model.option(shown, "show") == "Latest") Model.latest_window else state.windows.find_first(|kept| kept.pane == shown.id and kept.session_id == session_id).map_ok(|kept| kept.count) ?? Model.window
	}

	## How many of a timeline's latest entries a chat pane showing only the
	## latest shows.
	latest_window : U64
	latest_window = 8

	## Whether a chat pane leaves out earlier entries of its timeline.
	has_earlier : State, Pane -> Bool
	has_earlier = |state, shown| Model.option(shown, "show") != "Latest" and Model.entries(state, Model.session_of(state, shown)).len() > Model.window_of(state, shown)

	## Shows half of `Model.window` more of a chat pane's earlier entries.
	show_earlier : State, Str -> State
	show_earlier = |state, pane_id| {
		shown = Model.pane(state, pane_id)
		{ ..state, windows: state.windows.drop_if(|kept| kept.pane == pane_id).append({ pane: pane_id, session_id: Model.session_of(state, shown), count: Model.window_of(state, shown) + Model.window // 2 }) }
	}

	## How many sessions are running.
	running : State -> U64
	running = |state| state.sessions.keep_if(|listed_session| listed_session.status == Running).len()

	## Whether the layout is the preset's, as it was loaded.
	preset_shown : State, Str -> Bool
	preset_shown = |state, name| state.presets.any(|preset| preset.name == name and preset.snapshot.frame == state.frame and Model.layout_of(preset.snapshot) == { shell: state.shell, grid: state.grid, collapsed: state.collapsed, hidden: state.hidden })

	## Every pane, tile by tile.
	panes : State -> List(Pane)
	panes = |state| state.grid.tiles.join_map(|tile| tile.panes)

	## The tiles, the leftmost first, then the topmost: the order a narrow
	## screen shows them in.
	tiles_in_order : State -> List(Tile)
	tiles_in_order = |state| state.grid.tiles.sort_with(|one, other| if (one.left != other.left) (if (one.left < other.left) Before else After) else if (one.top < other.top) Before else if (one.top > other.top) After else Same)

	## The tile holding pane `id`.
	tile_of : State, Str -> Try(Tile, [NotFound])
	tile_of = |state, id| state.grid.tiles.find_first(|tile| tile.panes.any(|listed_pane| listed_pane.id == id))

	## A new pane of `widget`, focused, its tile shown on a narrow screen: a
	## tab in a Workbench's main area, or a tile of its own in a new column at
	## the right in Tiling. A Changes diff the main area showed goes back to
	## its pane, so the new tab shows its widget.
	add_pane : State, Str -> State
	add_pane = |state, widget| {
		added = { id: "added-${state.next_id.to_str()}", widget, pinned: "", options: [] }
		tile = { id: "tile-${(state.next_id + 1).to_str()}", left: 0, top: 0, right: 1, bottom: 1, active: added.id, panes: [added] }
		main = Model.slot_tile(state, Main)
		(grid, next_id, shown) =
			if (state.shell == Workbench)
				(Model.change_tile(state.grid, main, |into| { ..into, active: added.id, panes: into.panes.append(added) }), state.next_id + 1, main)
			else
				(Grid.appended(state.grid, tile), state.next_id + 2, tile.id)
		Model.show_tile({ ..state, grid, next_id, focused_pane: added.id, git_panes: state.git_panes.map(|followed| { ..followed, in_main: Bool.False }) }, shown)
	}

	## The widgets pane `id` can swap its own for: of its role, fitting its
	## slot, and whose capabilities the daemon offers, or offers once its
	## manifest is read.
	swaps : State, Str -> List(Widgets.Widget)
	swaps = |state, id| {
		own = Widgets.find(Model.pane(state, id).widget)
		slot = Model.tile_of(state, id).map_ok(|tile| Model.slot_of(state, tile.id)) ?? Free
		Widgets.all.keep_if(|widget| widget.id != own.id and widget.role == own.role and Widgets.fits(widget, slot) and (state.daemon.id.is_empty() or Widgets.missing(widget, state.capabilities).is_empty()))
	}

	## Shows `widget` in pane `id` in place of its own, with its options'
	## defaults, as its tile's tab shown, focused.
	swap_part : State, Str, Str -> State
	swap_part = |state, id, widget| {
		swapped = Model.with_panes(state, |shown| if (shown.id == id) { ..shown, widget, pinned: "", options: [] } else shown)
		{ ..swapped, focused_pane: id, hidden: state.hidden.drop_if(|hidden| hidden == id), grid: { ..swapped.grid, tiles: swapped.grid.tiles.map(|tile| if (tile.panes.any(|shown| shown.id == id)) { ..tile, active: id } else tile) } }
	}

	## Where tile `tile_id` sits in the layout (see `slot_in`).
	slot_of : State, Str -> Slot
	slot_of = |state, tile_id| Model.slot_in(state.shell, state.grid, tile_id)

	## Where tile `tile_id` sits in a grid of `shell`: in a Workbench, its
	## first column is the left drawer, its last the right drawer, and those
	## between the main area.
	slot_in : Shell, Grid.Layout, Str -> Slot
	slot_in = |shell, grid, tile_id|
		match (shell, grid.tiles.find_first(|tile| tile.id == tile_id)) {
			(Workbench, Ok(tile)) => if (tile.left == 0) Left else if (tile.right == grid.columns.len()) Right else Main
			_ => Free
		}

	## The first tile of `slot`, the leftmost and then topmost, "" for none.
	slot_tile : State, Slot -> Str
	slot_tile = |state, slot| {
		tiles = state.grid.tiles.keep_if(|tile| Model.slot_of(state, tile.id) == slot)
		tiles.find_first(|tile| !tiles.any(|other| other.left < tile.left or (other.left == tile.left and other.top < tile.top))).map_ok(|tile| tile.id) ?? ""
	}

	## What names tile `tile_id` in tests: its slot's name, and after its
	## slot's first tile, its id too.
	tile_test_name : State, Str -> Str
	tile_test_name = |state, tile_id| {
		slot = Model.slot_of(state, tile_id)
		if (Model.slot_tile(state, slot) == tile_id) Model.slot_name(slot) else "${Model.slot_name(slot)}-${tile_id}"
	}

	## A slot's name, as `left` names the left drawer.
	slot_name : Slot -> Str
	slot_name = |slot|
		match slot {
			Left => "left"
			Main => "main"
			Right => "right"
			Free => "free"
		}

	## The slot of `name`, `Free` for another.
	slot_named : Str -> Slot
	slot_named = |name| [Left, Main, Right].find_first(|slot| Model.slot_name(slot) == name) ?? Free

	## Moves a pane to the end of a Workbench slot's first tile, as its active
	## tab, and shows it and the slot's drawer.
	move_to_slot : State, Str, Slot -> State
	move_to_slot = |state, id, slot| Model.place(state, id, Into({ tile: Model.slot_tile(state, slot), at: End }))

	## Where a pane goes: into tile `tile`'s tabs, at their end or beside one
	## of them, or into a new tile on `side` of tile `tile`, which it splits.
	Drop : [Nowhere, Into({ tile : Str, at : [End, Before(Str), After(Str)] }), Beside({ tile : Str, side : Grid.Side })]

	## A drop over nothing.
	nowhere : Drop
	nowhere = Nowhere

	## The tile a drop goes into or beside, "" for none.
	drop_tile : Drop -> Str
	drop_tile = |drop|
		match drop {
			Into({ tile, .. }) | Beside({ tile, .. }) => tile
			Nowhere => ""
		}

	## Moves a pane where `drop` puts it, as its tile's active tab, showing it
	## and its slot's drawer, and closes the tile it leaves if that is now
	## empty (`closed_if_empty`). In Tiling, the narrow screen shows its tile.
	## A Workbench's grid must still keep its rules (`workbench_holds`).
	place : State, Str, Drop -> State
	place = |state, id, drop| {
		moved = Model.pane(state, id)
		from = Model.tile_of(state, id).map_ok(|tile| tile.id) ?? ""
		left_behind = { ..state.grid, tiles: state.grid.tiles.map(|tile| { ..tile, panes: tile.panes.drop_if(|listed_pane| listed_pane.id == id) }) }
		inserted = |listed_panes, beside, after| {
			index = (listed_panes.find_first_index(|listed_pane| listed_pane.id == beside) ?? listed_panes.len()) + (if (after) 1 else 0)
			listed_panes.take_first(index).append(moved).concat(listed_panes.drop_first(index))
		}
		(grid, shown, next_id) =
			match drop {
				Into({ tile: into, at }) => {
					joined = |tile|
						match at {
							End => tile.panes.append(moved)
							Before(beside) => inserted(tile.panes, beside, Bool.False)
							After(beside) => inserted(tile.panes, beside, Bool.True)
						}
					(Model.change_tile(left_behind, into, |tile| { ..tile, active: id, panes: joined(tile) }), into, state.next_id)
				}
				Beside({ tile: beside, side }) => {
					added = "tile-${state.next_id.to_str()}"
					(Grid.split(left_behind, beside, side, { id: added, left: 0, top: 0, right: 1, bottom: 1, active: id, panes: [moved] }), added, state.next_id + 1)
				}
				Nowhere => (state.grid, "", state.next_id)
			}
		slot = Model.slot_of(state, Model.drop_tile(drop))
		placed = Model.tidied(Model.closed_if_empty({ ..state, grid, next_id, active_tile: if (state.shell == Tiling) shown else state.active_tile, collapsed: state.collapsed.drop_if(|hidden| hidden == slot), hidden: state.hidden.drop_if(|hidden_id| hidden_id == id) }, from))
		if (from.is_empty() or !state.grid.tiles.any(|tile| tile.id == Model.drop_tile(drop)) or (state.shell == Workbench and !Model.workbench_holds(placed.grid))) state else placed
	}

	## `wanted` if dropping pane `id` there moves it, else nowhere: a
	## Workbench's slot must fit its widget, and only its main area splits
	## side by side; a pane alone in its tile doesn't split that tile.
	drop_place : State, Str, Drop -> Drop
	drop_place = |state, id, wanted| {
		from = Model.tile_of(state, id)
		from_id = from.map_ok(|tile| tile.id) ?? ""
		alone = from.map_ok(|tile| tile.panes.len() == 1) ?? Bool.False
		target = Model.drop_tile(wanted)
		fits = state.grid.tiles.any(|tile| tile.id == target) and Widgets.fits(Widgets.find(Model.pane(state, id).widget), Model.slot_of(state, target))
		allowed =
			match wanted {
				_ if from_id.is_empty() or !fits => Bool.False
				Into({ at: Before(beside), .. }) | Into({ at: After(beside), .. }) => beside != id
				Into({ tile, at: End }) => tile != from_id
				Beside({ tile, side }) => !(alone and tile == from_id) and (state.shell == Tiling or side == Up or side == Down or Model.slot_of(state, tile) == Main)
				Nowhere => Bool.False
			}
		if (allowed) wanted else Nowhere
	}

	## The value of a pane's option `key`, or its widget's default.
	option : Pane, Str -> Str
	option = |shown, key| Widgets.value(Widgets.find(shown.widget), shown.options, key)

	## Sets pane `id`'s option `key` to `value`.
	set_option : State, Str, Str, Str -> State
	set_option = |state, id, key, value| {
		set = |listed_pane| if (listed_pane.id == id) { ..listed_pane, options: listed_pane.options.drop_if(|old| old.key == key).append({ key, value }) } else listed_pane
		Model.with_panes(state, set)
	}

	## Every pane changed by `change`.
	with_panes : State, (Pane -> Pane) -> State
	with_panes = |state, change| { ..state, grid: { ..state.grid, tiles: state.grid.tiles.map(|tile| { ..tile, panes: tile.panes.map(change) }) } }

	## The focus reference of a Workbench slot's panel, which focusing scrolls
	## into view.
	panel_ref : Slot -> Str
	panel_ref = |slot| if (slot == Free) "" else "panel-${Model.slot_name(slot)}"

	## Shows a tile on a narrow screen, scrolling a Workbench to its panel,
	## whose hash then replaces the URL's.
	show_tile : State, Str -> State
	show_tile = |state, tile_id| Model.jump_to(state, tile_id, Replace)

	## Shows a tile as `show_tile` does. `Push` leaves the panel the user
	## is in as an entry of the browser's history, so back returns to it,
	## unless the URL names the panel shown already.
	jump_to : State, Str, [Replace, Push] -> State
	jump_to = |state, tile_id, how| {
		panel = Model.slot_hash(Model.slot_of(state, tile_id))
		(from, to) = (Model.hash_of(state, Model.slot_hash(Model.slot_of(state, state.active_tile))), Model.hash_of(state, panel))
		(replace, push) = match how {
			Replace if to != state.url_hash => (to, "")
			Push if to != state.url_hash and from != to => (from, to)
			_ => ("", "")
		}
		jump = { serial: state.jump.serial + 1, panel: Model.panel_ref(Model.slot_of(state, tile_id)), replace, push }
		if (panel.is_empty()) { ..state, active_tile: tile_id } else { ..state, active_tile: tile_id, jump, url_hash: to }
	}

	## The URL hash naming a Workbench slot's panel, and the slot a hash
	## names: the main area for none.
	slot_hash : Slot -> Str
	slot_hash = |slot| if (slot == Free) "" else "#${Model.slot_name(slot)}"

	## The slot the URL hash `hash` names (see `slot_hash`).
	slot_hashed : Str -> Slot
	slot_hashed = |hash| [Left, Right].find_first(|slot| Str.split_on(hash.drop_prefix("#"), "&").contains(Model.slot_name(slot))) ?? Main

	## Follows the browser to `url`, by its back or forward or on loading the
	## page: the deck shows the surface its hash names, without sliding,
	## and a Workbench the panel.
	went : State, Str -> State
	went = |state0, url| {
		hashed = { ..state0, url_hash: url.split_last("#").map_ok(|parts| "#${parts.after}") ?? "" }
		state = match Model.deck_hashed(hashed.url_hash) {
			Ok(index) if index != hashed.deck_shown and index < hashed.deck.len() => { ..Model.show_surface(hashed, index), url_hash: hashed.url_hash, jump: hashed.jump, deck_slide: hashed.deck_slide }
			_ => hashed
		}
		if (state.shell == Workbench) Model.layout(state, { shell: Workbench, grid: state.grid, collapsed: state.collapsed, hidden: state.hidden }) else state
	}

	## Hides a Workbench drawer, or shows it when hidden.
	toggle_drawer : State, Slot -> State
	toggle_drawer = |state, drawer| { ..state, collapsed: if (state.collapsed.contains(drawer)) state.collapsed.drop_if(|slot| slot == drawer) else state.collapsed.append(drawer) }

	## Takes pane `id` out of the layout, and its tile with it when it was the
	## last.
	close_pane : State, Str -> State
	close_pane = |state, id| {
		from = Model.tile_of(state, id).map_ok(|tile| tile.id) ?? ""
		removed = { ..state, grid: { ..state.grid, tiles: state.grid.tiles.map(|tile| { ..tile, panes: tile.panes.drop_if(|listed_pane| listed_pane.id == id) }) }, hidden: state.hidden.drop_if(|hidden_id| hidden_id == id) }
		Model.tidied(Model.closed_if_empty(removed, from))
	}

	## A tab's ×: in a Workbench it hides the pane, in Tiling it closes it.
	close_tab : State, Str -> State
	close_tab = |state, id| if (state.shell == Workbench) Model.hide_pane(state, id) else Model.close_pane(state, id)

	## A tile's panes a Workbench doesn't hide.
	shown_panes : State, Tile -> List(Pane)
	shown_panes = |state, tile| tile.panes.drop_if(|listed_pane| state.hidden.contains(listed_pane.id))

	## The panes hidden in the tile of pane `id`, which its ⋯ menu shows again.
	hidden_beside : State, Str -> List(Pane)
	hidden_beside = |state, id| Model.tile_of(state, id).map_ok(|tile| tile.panes.keep_if(|listed_pane| state.hidden.contains(listed_pane.id))) ?? []

	## What hiding a Workbench pane hides, as its ⋯ menu names it: the pane,
	## while its tile shows another, else its drawer. The main area's last
	## pane, and Tiling's, don't hide: "".
	hide_label : State, Str -> Str
	hide_label = |state, id|
		match Model.tile_of(state, id) {
			Ok(tile) if state.shell == Workbench => {
				slot = Model.slot_of(state, tile.id)
				if (Model.shown_panes(state, tile).len() > 1) "Hide ${Widgets.find(Model.pane(state, id).widget).title}" else if (slot == Left or slot == Right) "Hide ${Model.slot_name(slot)} drawer" else ""
			}
			_ => ""
		}

	## Hides a Workbench pane as `hide_label` names it, its tile showing,
	## and focusing in its place, the next it shows.
	hide_pane : State, Str -> State
	hide_pane = |state, id|
		match Model.tile_of(state, id) {
			Ok(tile) if state.shell == Workbench => {
				slot = Model.slot_of(state, tile.id)
				match Model.shown_panes(state, tile).find_first(|listed_pane| listed_pane.id != id) {
					Ok(next) => { ..state, hidden: state.hidden.append(id), focused_pane: if (state.focused_pane == id) next.id else state.focused_pane, grid: Model.change_tile(state.grid, tile.id, |holding| if (holding.active == id) { ..holding, active: next.id } else holding) }
					Err(NotFound) if slot == Left or slot == Right => { ..state, collapsed: state.collapsed.append(slot) }
					Err(NotFound) => state
				}
			}
			_ => state
		}

	## Shows a hidden pane again, as its tile's active tab, focused.
	show_pane : State, Str -> State
	show_pane = |state, id| Model.activate_tab({ ..state, hidden: state.hidden.drop_if(|hidden_id| hidden_id == id), focused_pane: id }, id)

	## Closes tile `tile_id` if it shows no panes, the tiles beside it growing
	## over it (`Grid.close`), unless it is the last of its Workbench slot,
	## which stays. A Workbench's tiles grow only within their slot, and the
	## panes it hid go to the slot's first tile left, still hidden.
	closed_if_empty : State, Str -> State
	closed_if_empty = |state, tile_id| {
		slot = Model.slot_of(state, tile_id)
		slot_tiles = Model.tiles_in_order(state).keep_if(|tile| Model.slot_of(state, tile.id) == slot and tile.id != tile_id)
		match (state.grid.tiles.find_first(|tile| tile.id == tile_id), slot_tiles.first()) {
			(Ok(closing), Ok(heir)) if Model.shown_panes(state, closing).is_empty() and (state.shell == Tiling or !slot_tiles.is_empty()) => {
				kept = Model.change_tile(state.grid, heir.id, |tile| { ..tile, panes: tile.panes.concat(closing.panes) })
				{ ..state, grid: Grid.close(kept, tile_id, |grows, closed| Model.slot_of(state, grows) == Model.slot_of(state, closed)) }
			}
			(Ok(closing), Err(_)) if closing.panes.is_empty() and state.shell == Tiling => { ..state, grid: Grid.close(state.grid, tile_id, |_, _| Bool.True) }
			_ => state
		}
	}

	## Points a tile whose active pane is gone at the first it shows, and the
	## narrow screen, if its tile is gone, at the first tile.
	tidied : State -> State
	tidied = |state| {
		tiles = state.grid.tiles.map(|tile| if (tile.panes.any(|listed_pane| listed_pane.id == tile.active)) tile else { ..tile, active: Model.shown_panes(state, tile).first().map_ok(|listed_pane| listed_pane.id) ?? "" })
		active_tile = if (tiles.any(|tile| tile.id == state.active_tile)) state.active_tile else tiles.first().map_ok(|tile| tile.id) ?? ""
		{ ..state, grid: { ..state.grid, tiles }, active_tile }
	}

	## Moves a pane into the tile beside its own on `side`, or past the grid's
	## edge into a new tile on that side of its own, unless it is alone there.
	move_pane : State, Str, Grid.Side -> State
	move_pane = |state, id, side|
		match Model.tile_of(state, id) {
			Err(NotFound) => state
			Ok(from) =>
				match Grid.beside(state.grid, from.id, side) {
					Ok(next) => Model.place(state, id, Model.drop_place(state, id, Into({ tile: next.id, at: End })))
					Err(NotFound) => Model.place(state, id, Model.drop_place(state, id, Beside({ tile: from.id, side })))
				}
		}

	## The tile of the pane focused, else the tile shown on a narrow screen,
	## which the layout's keys act on.
	focused_tile : State -> Try(Tile, [NotFound])
	focused_tile = |state| Model.tile_of(state, state.focused_pane).on_err(|_| state.grid.tiles.find_first(|tile| tile.id == state.active_tile))

	## The tile beside the focused one on `side`.
	beside_focus : State, Grid.Side -> Try(Tile, [NotFound])
	beside_focus = |state, side|
		match Model.focused_tile(state) {
			Ok(tile) => Grid.beside(state.grid, tile.id, side)
			Err(NotFound) => Err(NotFound)
		}

	## Focuses the pane the tile beside the focused one on `side` shows.
	focus_beside : State, Grid.Side -> State
	focus_beside = |state, side|
		match Model.beside_focus(state, side) {
			Ok(tile) => Model.focus_pane(state, { pane: tile.active, tile: tile.id })
			Err(NotFound) => state
		}

	## Moves the pane focused as its ⋯ menu would (`move_pane`).
	move_focused : State, Grid.Side -> State
	move_focused = |state, side| Model.move_pane(state, state.focused_pane, side)

	## Takes the pane focused out of its tile's tabs into a new tile on
	## `side` of it.
	split_focused : State, Grid.Side -> State
	split_focused = |state, side|
		match Model.tile_of(state, state.focused_pane) {
			Ok(tile) => Model.place(state, state.focused_pane, Model.drop_place(state, state.focused_pane, Beside({ tile: tile.id, side })))
			Err(NotFound) => state
		}

	## The focused tile and the one beside it on `side` in each other's
	## place; in a Workbench, only within one slot.
	swap_beside : State, Grid.Side -> State
	swap_beside = |state, side|
		match (Model.focused_tile(state), Model.beside_focus(state, side)) {
			(Ok(tile), Ok(other)) if state.shell == Tiling or Model.slot_of(state, tile.id) == Model.slot_of(state, other.id) => { ..state, grid: Grid.swapped(state.grid, tile.id, other.id) }
			_ => state
		}

	## The focused tile's panes joined into the tabs of the tile beside it on
	## `side`, where they fit, the focused pane still focused.
	join_beside : State, Grid.Side -> State
	join_beside = |state, side|
		match (Model.focused_tile(state), Model.beside_focus(state, side)) {
			(Ok(tile), Ok(other)) if tile.panes.all(|listed_pane| Widgets.fits(Widgets.find(listed_pane.widget), Model.slot_of(state, other.id))) => {
				joined = Model.tidied({ ..state, grid: Grid.join(state.grid, tile.id, other.id, |grows, closed| Model.slot_of(state, grows) == Model.slot_of(state, closed)), active_tile: other.id })
				if (state.shell == Workbench and !Model.workbench_holds(joined.grid)) state else joined
			}
			_ => state
		}

	## Moves the focused tile's edge on `side` that way (`Grid.nudged`).
	resize_focused : State, Grid.Side -> State
	resize_focused = |state, side|
		match Model.focused_tile(state) {
			Ok(tile) => { ..state, grid: Grid.nudged(state.grid, tile.id, side) }
			Err(NotFound) => state
		}

	## Where a pane's ⋯ menu moves it, each named: in a Workbench, the other
	## slots its widget fits; in Tiling, into the tile beside it each way, or
	## into a new tile on that side unless it is alone in its own.
	moves : State, Str -> List({ label : Str, move : [ToSlot(Slot), Beside(Grid.Side)] })
	moves = |state, id|
		match Model.tile_of(state, id) {
			Ok(from) if state.shell == Workbench => {
				at = Model.slot_of(state, from.id)
				[Left, Main, Right].keep_if(|to| to != at and Widgets.fits(Widgets.find(Model.pane(state, id).widget), to)).map(|to| { label: "Move to ${if (to == Main) "main area" else "${Model.slot_name(to)} drawer"}", move: ToSlot(to) })
			}
			Ok(from) =>
				[(Left, "on the left"), (Right, "on the right"), (Up, "above"), (Down, "below")]
					.keep_if(|(side, _)| Grid.beside(state.grid, from.id, side).is_ok() or from.panes.len() > 1)
					.map(|(side, name)| { label: if (Grid.beside(state.grid, from.id, side).is_ok()) "Move to the tile ${name}" else "Move to a new tile ${name}", move: Beside(side) })
			Err(NotFound) => []
		}

	## Moves a pane where its ⋯ menu's move `label` names.
	move : State, { pane_id : Str, label : Str } -> State
	move = |state, { pane_id, label }|
		match Model.moves(state, pane_id).find_first(|offered| offered.label == label) {
			Ok({ move: ToSlot(slot), .. }) => Model.move_to_slot(state, pane_id, slot)
			Ok({ move: Beside(side), .. }) => Model.move_pane(state, pane_id, side)
			Err(NotFound) => state
		}

	## `grid` with `change` made to tile `tile_id`.
	change_tile : Grid.Layout, Str, (Tile -> Tile) -> Grid.Layout
	change_tile = |grid, tile_id, change| { ..grid, tiles: grid.tiles.map(|tile| if (tile.id == tile_id) change(tile) else tile) }

	## Moves an edge of tile `tile_id` a tenth of the tracks beside it,
	## widening or narrowing it: its right edge, or at the grid's right, its
	## left.
	resize : State, Str, [Narrower, Wider] -> State
	resize = |state, tile_id, change| {
		at_right = state.grid.tiles.any(|tile| tile.id == tile_id and tile.right == state.grid.columns.len())
		{ ..state, grid: Grid.nudged(state.grid, tile_id, if ((change == Wider) == at_right) Left else Right) }
	}

	## The tracks beside a column (`Across`) or row (`Down`) line resized so
	## the line is `share` ten thousandths of the way across them.
	resize_line : State, [Across(U64), Down(U64)], U64 -> State
	resize_line = |state, line, share|
		match line {
			Across(column) => { ..state, grid: Grid.resized_columns(state.grid, column, share) }
			Down(row) => { ..state, grid: Grid.resized_rows(state.grid, row, share) }
		}

	## The lines a tile's handles move: its right edge's, unless that is the
	## grid's or a Workbench drawer's, and its bottom edge's, unless that is
	## the grid's.
	resize_lines : State, Tile -> List([Across(U64), Down(U64)])
	resize_lines = |state, tile| {
		columns = state.grid.columns.len()
		across = tile.right < columns and (state.shell == Tiling or (tile.right >= 2 and tile.right + 2 <= columns))
		(if (across) [Across(tile.right)] else []).concat(if (tile.bottom < state.grid.rows.len()) [Down(tile.bottom)] else [])
	}

	## Shows a pane in its tile's tabs.
	activate_tab : State, Str -> State
	activate_tab = |state, id| { ..state, grid: { ..state.grid, tiles: state.grid.tiles.map(|tile| if (tile.panes.any(|listed_pane| listed_pane.id == id)) { ..tile, active: id } else tile) } }

	## Pins a following pane to the context it shows, or lets a pinned one
	## follow.
	toggle_pin : State, Str -> State
	toggle_pin = |state, id| {
		pin = |listed_pane| if (listed_pane.id != id) listed_pane else if (listed_pane.pinned.is_empty()) { ..listed_pane, pinned: Context.to_str(Model.context_of(state, listed_pane)) } else { ..listed_pane, pinned: "" }
		Model.with_panes(state, pin)
	}

	## Pane `id`, or a bare pane of that id if there is none.
	pane : State, Str -> Pane
	pane = |state, id| Model.panes(state).find_first(|candidate| candidate.id == id) ?? { id, widget: "", pinned: "", options: [] }

	## The context a pane shows: the one it is pinned to, as `Context.to_str`
	## names it, or else the latest focused of the kinds its widget follows.
	context_of : State, Pane -> Context.Id
	context_of = |state, shown| {
		following = Model.focused(state, Widgets.find(shown.widget).follows)
		if (shown.pinned.is_empty()) following else Context.from_str(shown.pinned) ?? following
	}

	## The latest context focused of `kinds`, `Session("")` for none.
	focused : State, List(Context.Kind) -> Context.Id
	focused = |state, kinds| state.focus.find_first(|context| kinds.contains(Context.kind(context))) ?? Session("")

	## The focus with `context` the latest, in place of the last of its kind.
	focus_on : State, Context.Id -> State
	focus_on = |state, context| { ..state, focus: state.focus.drop_if(|kept| Context.kind(kept) == Context.kind(context)).prepend(context) }

	## The focus with `now` in place of `was`, if it holds it.
	refocused : State, Context.Id, Context.Id -> List(Context.Id)
	refocused = |state, was, now| if (state.focus.contains(was)) state.focus.map(|kept| if (kept == was) now else kept).drop_if(|kept| kept != now and Context.kind(kept) == Context.kind(now)) else state.focus

	## The session a pane shows (`session_in`).
	session_of : State, Pane -> Str
	session_of = |state, shown| Model.session_in(state, Model.context_of(state, shown))

	## The session the focus shows, as a chat following it does.
	focused_session : State -> Str
	focused_session = |state| Model.session_in(state, Model.focused(state, [Session, Workspace]))

	## A context's session, or its workspace's whose chat it showed last,
	## else its session that needs you most (see `Attention.ranks`), "" for none.
	session_in : State, Context.Id -> Str
	session_in = |state, context|
		match context {
			Session(session_id) => session_id
			Workspace(workspace_id) => {
				last = Model.views_of(state, workspace_id).session
				if (Model.workspace_tabs(state, workspace_id).contains(Session(last))) last else Model.urgent_session(state, workspace_id)
			}
			Room(_) | Ticket(_) => ""
		}

	## A workspace's session that needs you most, "" for none.
	urgent_session : State, Str -> Str
	urgent_session = |state, workspace_id| {
		placed = Model.workspace_sessions(state, workspace_id).map(|listed_session| (listed_session.id, Attention.item(listed_session, []).state))
		Attention.ranks.keep_oks(|rank| placed.find_first(|(_, state_of)| state_of == rank)).first().map_ok(|(session_id, _)| session_id) ?? ""
	}

	## Whether a Workbench shows each workspace as a view of tabs, as a
	## Workspaces pane listing its sessions as tabs asks.
	workspace_tabbed : State -> Bool
	workspace_tabbed = |state| state.shell == Workbench and Model.panes(state).any(|shown| shown.widget == "workspaces" and Model.option(shown, "sessions") == "Tabs")

	## The workspace a session works in, or an agent starting will.
	workspace_of : State, Str -> Try(Str, [NotFound])
	workspace_of = |state, session_id| {
		listed = state.workspaces.workspaces.find_first(|workspace| workspace.session_ids.contains(session_id)).map_ok(|workspace| workspace.id)
		# The workspace a session says it works in, while it is listed.
		said = state.sessions.find_first(|listed_session| listed_session.id == session_id).map_ok(|listed_session| listed_session.workspace.map_ok(|placed| placed.id ?? "") ?? "").map_ok(|workspace_id| if (state.workspaces.workspaces.any(|workspace| workspace.id == workspace_id)) workspace_id else "")
		to_start = state.creating.find_first(|creating| creating.form.kind == Agent and Model.created_id(creating) == session_id).map_ok(|creating| creating.form.place)
		match listed.on_err(|_| said).on_err(|_| to_start) {
			Ok(workspace_id) if !workspace_id.is_empty() => Ok(workspace_id)
			_ => Err(NotFound)
		}
	}

	## A workspace's tabs: a chat of each of its sessions, those starting
	## after, then the views it opened.
	workspace_tabs : State, Str -> List(Tab)
	workspace_tabs = |state, workspace_id| {
		listed = Model.workspace_sessions(state, workspace_id).map(|listed_session| listed_session.id)
		started = state.creating.keep_if(|creating| creating.form.kind == Agent and creating.form.place == workspace_id).map(Model.created_id).drop_if(|session_id| listed.contains(session_id))
		listed.concat(started).map(|session_id| Session(session_id)).concat(Model.views_of(state, workspace_id).opened)
	}

	## What workspace `workspace_id`'s view has open, nothing at first.
	views_of : State, Str -> Views
	views_of = |state, workspace_id| state.workspace_views.find_first(|views| views.workspace_id == workspace_id) ?? { workspace_id, opened: [], shown: Session(""), session: "" }

	## The tab a workspace shows: the one picked while it is still a tab,
	## else the chat `Model.session_in` it shows.
	shown_tab : State, Str -> Tab
	shown_tab = |state, workspace_id| {
		picked = Model.views_of(state, workspace_id).shown
		if (Model.workspace_tabs(state, workspace_id).contains(picked)) picked else Session(Model.session_in(state, Workspace(workspace_id)))
	}

	## The tile that shows the focused workspace's tabs, where a Workbench
	## shows workspaces as tabs: its chat's following the focus.
	workspace_tile : State -> Try(Str, [NotTabbed])
	workspace_tile = |state| {
		chats = Model.panes(state).keep_if(|shown| shown.pinned.is_empty() and Widgets.shows(Widgets.find(shown.widget), View, Workspace))
		match chats.first() {
			Ok(chat) if Model.workspace_tabbed(state) => Model.tile_of(state, chat.id).map_ok(|tile| tile.id).map_err(|_| NotTabbed)
			_ => Err(NotTabbed)
		}
	}

	## A tab of the workspace tile, as its row shows it: its title, its
	## widget's icon, a session's status, whether it is shown and whether ×
	## closes it. It shows a tab of the workspace, or another pane of the
	## tile; `pane` is the pane that shows it, which dragging the tab moves:
	## a ticket's view, else the tile's chat, with the workspace.
	TabRow : { key : Str, title : Str, widget : Str, dot : Str, shown : Bool, closes : Bool, tab : [Tab(Tab), Pane(Str)], pane : Str }

	## The workspace tile's tabs: the focused workspace's, then the other
	## panes the tile shows; all of them while no workspace is focused.
	tab_rows : State, Model.Tile -> List(TabRow)
	tab_rows = |state, tile| {
		workspace_id = match Model.focused(state, [Workspace]) {
			Workspace(id) => id
			_ => ""
		}
		views = Model.panes(state).keep_if(|shown| [Workspace, Ticket].any(|kind| Widgets.shows(Widgets.find(shown.widget), View, kind))).map(|shown| shown.id)
		others = Model.shown_panes(state, tile).drop_if(|shown| !workspace_id.is_empty() and views.contains(shown.id))
		in_view = !others.any(|shown| shown.id == tile.active)
		picked_tab = Model.shown_tab(state, workspace_id)
		view_of = |kind| tile.panes.find_first(|shown| shown.pinned.is_empty() and Widgets.shows(Widgets.find(shown.widget), View, kind)).map_ok(|shown| shown.id) ?? ""
		row = |tab| {
			(key, title, widget, dot) = match tab {
				Session(session_id) => (session_id, Model.session(state, session_id).title, "chat", Model.session_dot(state, Model.session(state, session_id)))
				Diff => ("diff", "Diff", "changes", "")
				Ticket(ticket_id) => (Context.to_str(Ticket(ticket_id)), TicketDesk.ticket_shown(state.tickets, ticket_id).map_ok(|ticket| ticket.summary.key) ?? ticket_id, "tickets", "")
			}
			shown_in = match tab {
				Ticket(_) if !view_of(Ticket).is_empty() => view_of(Ticket)
				_ => view_of(Workspace)
			}
			{ key, title, widget, dot: if (Model.starting(state, key)) "starting" else dot, shown: in_view and tab == picked_tab, closes: widget != "chat", tab: Tab(tab), pane: shown_in }
		}
		tabs = if (workspace_id.is_empty()) [] else Model.workspace_tabs(state, workspace_id).map(row)
		tabs.concat(others.map(|shown| { key: "pane:${shown.id}", title: Widgets.find(shown.widget).title, widget: shown.widget, dot: "", shown: shown.id == tile.active, closes: Bool.True, tab: Pane(shown.id), pane: shown.id }))
	}

	## Whether a pane is a view the workspace tile shows as a tab of the
	## workspace, rather than as a pane of its own.
	workspace_view : State, Str -> Bool
	workspace_view = |state, pane_id| {
		shown = Model.pane(state, pane_id)
		in_tile = Model.tile_of(state, pane_id).map_ok(|tile| Ok(tile.id) == Model.workspace_tile(state)) ?? Bool.False
		in_tile and Model.focused(state, [Workspace]) != Session("") and [Workspace, Ticket].any(|kind| Widgets.shows(Widgets.find(shown.widget), View, kind))
	}

	## Shows a tab of the workspace tile.
	pick_tab : State, [Tab(Tab), Pane(Str)] -> State
	pick_tab = |state, picked|
		match picked {
			Tab(tab) => Model.show_tab(state, tab)
			Pane(pane_id) => Model.activate_tab(state, pane_id)
		}

	## Closes a tab of the workspace tile: a view, or another pane.
	close_picked_tab : State, [Tab(Tab), Pane(Str)] -> State
	close_picked_tab = |state, picked|
		match picked {
			Tab(tab) => Model.close_workspace_tab(state, tab)
			Pane(pane_id) => Model.close_tab(state, pane_id)
		}

	## What names the workspace tile's new tab menu in `menu`.
	tab_menu : Str
	tab_menu = "new-tab"

	## What the new tab menu offers: a new agent in the workspace focused,
	## and each pane its tile hides, shown again.
	tab_menu_items : State -> List({ label : Str, pane : Str })
	tab_menu_items = |state| {
		hidden = Model.workspace_tile(state).map_ok(|tile_id| state.grid.tiles.find_first(|tile| tile.id == tile_id).map_ok(|tile| tile.panes.keep_if(|shown| state.hidden.contains(shown.id) and !Model.workspace_view(state, shown.id) and !Widgets.shows(Widgets.find(shown.widget), View, Ticket))) ?? []) ?? []
		(if (Model.focused(state, [Workspace]) == Session("")) [] else [{ label: "New agent", pane: "" }]).concat(hidden.map(|shown| { label: Widgets.find(shown.widget).title, pane: shown.id }))
	}

	## Does what the new tab menu offers: starts an agent, or shows a pane.
	pick_tab_menu : State, Str -> State
	pick_tab_menu = |state0, pane_id| {
		state = { ..state0, menu: "" }
		if (pane_id.is_empty()) Model.new_agent_tab(state) else Model.show_pane(state, pane_id)
	}

	## Closes the workspace tile's tab shown, if × closes it.
	close_shown_tab : State -> State
	close_shown_tab = |state| Model.shown_closing_tab(state).map_ok(|row| Model.close_picked_tab(state, row.tab)) ?? state

	## The workspace tile's tab shown, if × closes it.
	shown_closing_tab : State -> Try(TabRow, [NotFound])
	shown_closing_tab = |state|
		match Model.workspace_tile(state).map_ok(|tile_id| state.grid.tiles.find_first(|tile| tile.id == tile_id)) {
			Ok(Ok(tile)) => Model.tab_rows(state, tile).find_first(|row| row.shown and row.closes)
			_ => Err(NotFound)
		}

	## Opens the form to start an agent in the workspace focused, in the
	## first Workspaces pane, its drawer shown.
	new_agent_tab : State -> State
	new_agent_tab = |state|
		match Model.focused(state, [Workspace]) {
			Workspace(workspace_id) => Model.navigator_form(state, Context.to_str(Workspace(workspace_id)))
			_ => state
		}

	## Opens the form to create a workspace of the first project, as
	## `Model.new_agent_tab` does.
	new_workspace : State -> State
	new_workspace = |state| Model.navigator_form(state, "")

	## Opens the first Workspaces pane's form for the row `key` names
	## (`Model.open_form`), its drawer shown.
	navigator_form : State, Str -> State
	navigator_form = |state, key|
		match Model.panes(state).find_first(|shown| shown.widget == "workspaces") {
			Ok(listing) => {
				tile_id = Model.tile_of(state, listing.id).map_ok(|tile| tile.id) ?? ""
				opened = Model.open_form({ ..state, collapsed: state.collapsed.drop_if(|slot| slot == Model.slot_of(state, tile_id)) }, { pane_id: listing.id, key })
				if (tile_id.is_empty()) opened else Model.jump_to(opened, tile_id, Push)
			}
			Err(NotFound) => state
		}

	## Shows a tab of the workspace focused.
	show_tab : State, Tab -> State
	show_tab = |state, tab|
		match Model.focused(state, [Workspace]) {
			Workspace(workspace_id) => Model.show_workspace(Model.remember_tab(state, workspace_id, tab), workspace_id)
			_ => state
		}

	## A workspace's views with `tab` shown, and opened unless a chat.
	remember_tab : State, Str, Tab -> State
	remember_tab = |state, workspace_id, tab| {
		views = Model.views_of(state, workspace_id)
		remembered = match tab {
			Session(session_id) => { ..views, shown: tab, session: session_id }
			_ => { ..views, shown: tab, opened: if (views.opened.contains(tab)) views.opened else views.opened.drop_if(|kept| Model.same_kind(kept, tab)).append(tab) }
		}
		{ ..state, workspace_views: state.workspace_views.drop_if(|kept| kept.workspace_id == workspace_id).append(remembered) }
	}

	## Whether two tabs show the same view: a ticket is in place of another.
	same_kind : Tab, Tab -> Bool
	same_kind = |left, right|
		match (left, right) {
			(Ticket(_), Ticket(_)) => Bool.True
			_ => left == right
		}

	## Closes a view the workspace focused opened, showing its chat if it
	## was shown. A session's chat stays a tab while the session is.
	close_workspace_tab : State, Tab -> State
	close_workspace_tab = |state, tab|
		match Model.focused(state, [Workspace]) {
			Workspace(workspace_id) => {
				views = Model.views_of(state, workspace_id)
				kept = { ..views, opened: views.opened.drop_if(|opened| opened == tab), shown: if (views.shown == tab) Session("") else views.shown }
				Model.show_workspace({ ..state, workspace_views: state.workspace_views.drop_if(|old| old.workspace_id == workspace_id).append(kept) }, workspace_id)
			}
			_ => state
		}

	## Focuses a workspace and shows the tab it shows: its session's chat,
	## seen, the diff in the main area, or its ticket; a ticket's view hidden
	## while it has none open.
	show_workspace : State, Str -> State
	show_workspace = |state, workspace_id| {
		tab = Model.shown_tab(state, workspace_id)
		session_id = Model.session_in(state, Workspace(workspace_id))
		ticket_views = Model.panes(state).keep_if(|shown| shown.pinned.is_empty() and Widgets.shows(Widgets.find(shown.widget), View, Ticket)).map(|shown| shown.id)
		has_ticket = Model.views_of(state, workspace_id).opened.any(|opened| Model.same_kind(opened, Ticket("")))
		laid = {
			..state,
			git_panes: state.git_panes.map(|followed| { ..followed, in_main: tab == Diff }),
			hidden: if (has_ticket) state.hidden.drop_if(|hidden_id| ticket_views.contains(hidden_id)) else state.hidden.concat(ticket_views.drop_if(|view_id| state.hidden.contains(view_id))),
		}
		seen = if (session_id.is_empty()) laid else Model.mark_seen(Model.focus_on(laid, Session(session_id)), [session_id], Bool.True)
		match tab {
			Ticket(ticket_id) => Model.open_view(Model.focus_on(seen, Workspace(workspace_id)), Ticket(ticket_id))
			_ => Model.open_view(seen, Workspace(workspace_id))
		}
	}

	## The sessions of workspace `workspace_id`, those it lists and those that
	## say they work in it.
	workspace_sessions : State, Str -> List(Chat.Session)
	workspace_sessions = |state, workspace_id| {
		listed = state.workspaces.workspaces.find_first(|shown| shown.id == workspace_id).map_ok(|shown| shown.session_ids) ?? []
		state.sessions.keep_if(|listed_session| listed.contains(listed_session.id) or (listed_session.workspace.map_ok(|placed| placed.id == Ok(workspace_id)) ?? Bool.False))
	}

	## What a pane's context is called: its session's title, its
	## workspace's or room's name, or its ticket's key and title.
	context_title : State, Pane -> Str
	context_title = |state, shown|
		match Model.context_of(state, shown) {
			Session(session_id) => Model.session(state, session_id).title
			Workspace(workspace_id) => state.workspaces.workspaces.find_first(|listed| listed.id == workspace_id).map_ok(|listed| listed.name) ?? workspace_id
			Room(room_id) => "#${Model.room_of(state, room_id).name}"
			Ticket(ticket_id) => TicketDesk.ticket_shown(state.tickets, ticket_id).map_ok(|ticket| "${ticket.summary.key} ${ticket.summary.title}") ?? ticket_id
		}

	## The entries the UI has of session `session_id`'s timeline.
	entries : State, Str -> List(Chat.Entry)
	entries = |state, session_id|
		state.timelines.find_first(|timeline| timeline.session_id == session_id).map_ok(|timeline| timeline.entries) ?? []

	## The paths of its session's workspace an agent's reply links
	## (`Files.linked`), each once.
	linked_paths : Chat.Event -> List(Str)
	linked_paths = |event|
		match event {
			AgentMessage({ text }) => Markdown.link_targets(text).keep_oks(Files.linked).fold([], |found, path| if (found.contains(path)) found else found.append(path))
			_ => []
		}

	## The files of its session's workspace an agent's reply links, as
	## files.v1 lists their directories: each by its name and size, where it
	## downloads, and where it opens if a browser shows it (`Files.shown`),
	## else "". A link to no file the workspace has names none.
	linked_files : State, Str, Chat.Event -> List({ path : Str, name : Str, size : Str, download : Str, open : Str })
	linked_files = |state, session_id, event|
		Model.linked_paths(event).keep_oks(
			|path| {
				{ folder, name } = folder_and_name(path)
				listing = state.trees.find_first(|known| known.context == Session(session_id) and known.tree.path == folder).map_ok(|known| known.tree.listing)
				entry =
					match listing {
						Ok(Listed(listed_entries)) => listed_entries.find_first(|listed| listed.name == name and listed.kind != Directory)
						_ => Err(NotFound)
					}
				download = Files.address(Session(session_id), path)
				entry.map_ok(|listed| { path, name, size: size_text(listed.size), download, open: if (Files.shown(name) == Download) "" else "${download}?open" })
			},
		)

	## A known session, one starting, one History lists, or one named by its
	## id until the daemon lists it.
	session : State, Str -> Chat.Session
	session = |state, session_id| {
		known = state.sessions.find_first(|listed| listed.id == session_id)
		placeholder = state.creating.find_first(|creating| Model.created_id(creating) == session_id).map_ok(|creating| Chat.session({ id: session_id, provider: "", agent: creating.form.agent, title: creating.title, status: Idle }))
		in_history = state.history.sessions.find_first(|listed| listed.id == session_id)
		known ?? (placeholder ?? (in_history ?? Chat.session({ id: session_id, provider: "", agent: "", title: session_id, status: Idle })))
	}

	## The page of history History panes ask for, while one is on screen.
	history_wanted : State -> Try(History.Asked, [NotShown])
	history_wanted = |state|
		if (state.capabilities.contains(Capability.chat_v1) and Model.panes(state).any(|shown| shown.widget == "history" and Model.pane_visible(state, shown.id))) Ok(History.asked(state.history)) else Err(NotShown)

	## Takes the daemon's answer to the page of history `asked`.
	history_listed : State, History.Asked, Str -> State
	history_listed = |state, asked, text| {
		answered : Try(Protocol.Answer(Chat.Response), _)
		answered = Json.parse(text)
		page = match answered {
			Ok(Ok(History(listed))) => Ok(listed)
			Ok(Err({ message, .. })) => Err(message)
			_ => Err("The daemon did not answer.")
		}
		{ ..state, history: History.listed(state.history, asked, page) }
	}

	## History panes' rows: each session History lists, its title, project
	## (its workspace's, else its directory's name), agent, and how long ago
	## it was archived, "" if it isn't, and whether it is focused.
	history_rows : State -> List({ id : Str, title : Str, project : Str, agent : Str, archived : Str, focused : Bool })
	history_rows = |state|
		state.history.sessions.map(
			|listed_session| {
				workspace_id = listed_session.workspace.map_ok(|placed| placed.id ?? "") ?? ""
				project_id = state.workspaces.workspaces.find_first(|workspace| workspace.id == workspace_id).map_ok(|workspace| workspace.project_id) ?? ""
				directory = listed_session.workspace.map_ok(|placed| placed.directory) ?? ""
				project = state.workspaces.projects.find_first(|known| known.id == project_id).map_ok(|known| known.name) ?? (directory.split_on("/").last() ?? "")
				{ id: listed_session.id, title: listed_session.title, project, agent: listed_session.agent, archived: Model.archived_at(state, listed_session.id).map_ok(|at| Model.ago_said(state, at)) ?? "", focused: Model.focused(state, [Session, Workspace]) == Session(listed_session.id) }
			},
		)

	## When a session was archived, as History lists it, while it is: not
	## once the sessions list it again.
	archived_at : State, Str -> Try(Str, [NotArchived])
	archived_at = |state, session_id|
		if (state.sessions.any(|listed_session| listed_session.id == session_id))
			Err(NotArchived)
		else
			state.history.sessions.find_first(|listed_session| listed_session.id == session_id).map_err(|_| NotArchived)?.archived.map_err(|_| NotArchived)

	## How long ago a time was, as a sentence ends: "5m ago", or "just now".
	ago_said : State, Str -> Str
	ago_said = |state, time|
		match Model.ago(state, time) {
			"now" => "just now"
			"" => ""
			said => "${said} ago"
		}

	## Starts a session's agent again on its conversation, so it reads its
	## MCP servers and their sign-ins anew, saying so at once.
	reconnect : State, Str -> State
	reconnect = |state, session_id| { ..Model.edit(state, Chat(Reconnect({ session_id: session_id }))), notice: "Reconnecting ${Model.session(state, session_id).title}: it reads its MCP servers and sign-ins anew, and keeps its conversation." }

	## Lists an archived session again, shown unarchiving until the sessions
	## list it.
	unarchive : State, Str -> State
	unarchive = |state, session_id| Model.edit(state, Chat(Unarchive({ session_id: session_id })))

	## Whether a session is being unarchived.
	unarchiving : State, Str -> Bool
	unarchiving = |state, session_id| state.editing.any(|asked| asked.edit == Chat(Unarchive({ session_id: session_id })))

	## Shows the part `widget`, its tile's tab shown and its drawer open: its
	## pane, if the layout has one, else a new one where `add_pane` puts it,
	## in a Workbench's main area, as Paseo opens History and Schedules.
	open_part : State, Str -> State
	open_part = |state, widget|
		match Model.panes(state).find_first(|shown| shown.widget == widget) {
			Ok(found) => {
				opened = Model.show_pane(state, found.id)
				Model.tile_of(opened, found.id).map_ok(|tile| Model.show_tile({ ..opened, collapsed: opened.collapsed.drop_if(|slot| slot == Model.slot_of(opened, tile.id)) }, tile.id)) ?? opened
			}
			Err(NotFound) => Model.add_pane(state, widget)
		}

	## A tool call and the result with its `call_id`, once one arrives. Output
	## past its first 4 lines is `folded`.
	ToolCard : { tool : Str, input : Str, state : [Running, Done, Failed], output : Str, folded : Str }

	## A timeline entry as a chat shows it: its event, and the tool card or the
	## fold it is part of.
	Shown : { sequence : U64, event : Chat.Event, card : Try(ToolCard, [NotTool]), fold : Try(Fold, [NotFold]) }

	## One line standing for entries folded under it, which opening it shows
	## after it: what they did, and whether a tool call among them runs or
	## failed. Its key names its session and its first entry.
	Fold : { key : Str, summary : Str, state : [Running, Done, Failed], open : Bool }

	## A timeline as a chat pane shows it: each tool call as a card holding its
	## result, which shows no entry of its own.
	with_tool_cards : List(Chat.Entry) -> List(Shown)
	with_tool_cards = |timeline| {
		results = timeline.keep_oks(
			|entry|
				match entry.event {
					ToolResult(result) => Ok(result)
					_ => Err(NotResult)
				},
		)
		timeline.keep_oks(
			|{ sequence, event }|
				match event {
					ToolResult(_) => Err(InCard)
					ToolCall({ call_id, tool, input }) => {
						(state, lines) = match results.find_first(|result| result.call_id == call_id) {
							Ok(result) => (if (result.failed) Failed else Done, result.output.split_on("\n"))
							Err(NotFound) => (Running, [])
						}
						Ok({ sequence, event, card: Ok({ tool, input, state, output: Str.join_with(lines.take_first(4), "\n"), folded: Str.join_with(lines.drop_first(4), "\n") }), fold: Err(NotFold) })
					}
					_ => Ok({ sequence, event, card: Err(NotTool), fold: Err(NotFold) })
				},
		)
	}

	## A chat pane's entries, the latest its window holds, as its options
	## show them: tool output in full, folded or hidden; status lines or not;
	## and folded as Collapse says: nothing, tool calls in a row, or those
	## and finished turns. A result before the window is its call's, before
	## it too. A turn's end shows how long it worked, if its provider tells.
	chat_entries : State, Pane -> List(Shown)
	chat_entries = |state, shown| {
		status = |entry|
			match entry.event {
				StatusChanged(_) => Bool.True
				_ => Bool.False
			}
		untimed = |entry|
			match entry.event {
				TurnEnded({ started: Err(Missing), .. }) => Bool.True
				_ => Bool.False
			}
		card = |tool|
			match Model.option(shown, "tool_output") {
				"Full" => { ..tool, output: if (tool.folded.is_empty()) tool.output else "${tool.output}\n${tool.folded}", folded: "" }
				"Hidden" => { ..tool, output: "", folded: "" }
				_ => tool
			}
		session_id = Model.session_of(state, shown)
		timeline = Model.entries(state, session_id)
		count = Model.window_of(state, shown)
		opened = state.opened_folds.keep_if(|fold| fold.pane == shown.id).map(|fold| fold.key)
		listed = Model.with_tool_cards(if (timeline.len() > count) timeline.drop_first(timeline.len() - count) else timeline)
			.drop_if(|entry| Model.option(shown, "show_status") == "false" and status(entry))
			.map(|entry| { ..entry, card: entry.card.map_ok(card) })
		session_running = [Running, AwaitingPermission].contains(Model.session(state, session_id).status)
		folded = match Model.option(shown, "collapse") {
			"Full" => listed
			"Turns" => Model.tools_folded(Model.turns_folded(listed, session_id, opened, session_running), session_id, opened)
			_ => Model.tools_folded(listed, session_id, opened)
		}
		folded.drop_if(untimed)
	}

	## "Worked for 2m 14s", from when a turn started to when it ended, or ""
	## if either isn't a time.
	worked : Str, Str -> Str
	worked = |started, ended|
		match (epoch_ms(started), epoch_ms(ended)) {
			(Ok(from), Ok(to)) if to >= from => "Worked for ${Model.duration_text(to - from)}"
			_ => ""
		}

	## Each finished turn's work under one fold, between its message and the
	## agent's last reply, shown only once it is `opened`. A turn starts with
	## a message of the user's and ends at its `TurnEnded`, or, where its
	## provider marks none, once another message follows, the last once
	## `session_running` is false; entries before the first message are a
	## turn begun earlier.
	turns_folded : List(Shown), Str, List(Str), Bool -> List(Shown)
	turns_folded = |listed, session_id, opened, session_running| {
		is_user = |entry|
			match entry.event {
				UserMessage(_) => Bool.True
				_ => Bool.False
			}
		is_reply = |entry|
			match entry.event {
				AgentMessage(_) => Bool.True
				_ => Bool.False
			}
		is_end = |entry|
			match entry.event {
				TurnEnded(_) => Bool.True
				_ => Bool.False
			}
		under_fold = |rows, whole_turn, finished| {
			(turn, ending) = match whole_turn {
				[.. as rest, last] if is_end(last) => (rest, [last])
				_ => (whole_turn, [])
			}
			(asked, after_message) = match turn {
				[first, .. as rest] if is_user(first) => ([first], rest)
				_ => ([], turn)
			}
			reply = after_message.find_last(is_reply).map_ok(|entry| [entry]) ?? []
			work = after_message.drop_if(|entry| reply.contains(entry))
			cards = work.keep_oks(|entry| entry.card)
			messages = work.keep_if(is_reply).len()
			match work {
				[first, ..] if finished and (!cards.is_empty() or messages > 0) => {
					key = "${session_id}/turn/${first.sequence.to_str()}"
					summary = Str.join_with([Model.how_many(cards.len(), "tool call"), Model.how_many(messages, "message")].drop_if(Str.is_empty), ", ")
					state = if (cards.any(|tool| tool.state == Failed)) Failed else Done
					fold = { key, summary, state, open: opened.contains(key) }
					rows.concat(asked).append({ ..first, card: Err(NotTool), fold: Ok(fold) }).concat(if (fold.open) work else []).concat(reply).concat(ending)
				}
				_ => rows.concat(whole_turn)
			}
		}
		walked = listed.fold(
			{ rows: [], turn: [] },
			|so_far, entry|
				if is_user(entry) {
					{ rows: under_fold(so_far.rows, so_far.turn, Bool.True), turn: [entry] }
				} else if is_end(entry) {
					{ rows: under_fold(so_far.rows, so_far.turn.append(entry), Bool.True), turn: [] }
				} else {
					{ ..so_far, turn: so_far.turn.append(entry) }
				},
		)
		under_fold(walked.rows, walked.turn, !session_running)
	}

	## "3 tool calls", "1 message", or "" for none.
	how_many : U64, Str -> Str
	how_many = |count, thing| if (count == 0) "" else if (count == 1) "1 ${thing}" else "${count.to_str()} ${thing}s"

	## Runs of two or more tool calls, each under one fold, shown only once
	## it is `opened`.
	tools_folded : List(Shown), Str, List(Str) -> List(Shown)
	tools_folded = |listed, session_id, opened| {
		under_fold = |rows, run|
			match run {
				[first, _, ..] => {
					cards = run.keep_oks(|entry| entry.card)
					key = "${session_id}/tools/${first.sequence.to_str()}"
					names = cards.map(|tool| tool.tool).fold([], |found, name| if (found.contains(name)) found else found.append(name))
					state = if (cards.any(|tool| tool.state == Running)) Running else if (cards.any(|tool| tool.state == Failed)) Failed else Done
					fold = { key, summary: "${run.len().to_str()} tool calls: ${Str.join_with(names, ", ")}", state, open: opened.contains(key) }
					rows.append({ ..first, card: Err(NotTool), fold: Ok(fold) }).concat(if (fold.open) run else [])
				}
				_ => rows.concat(run)
			}
		walked = listed.fold({ rows: [], run: [] }, |so_far, entry| if (entry.card.is_ok()) { ..so_far, run: so_far.run.append(entry) } else { rows: under_fold(so_far.rows, so_far.run).append(entry), run: [] })
		under_fold(walked.rows, walked.run)
	}

	## Opens a chat pane's fold, or closes it again.
	toggle_fold : State, { pane_id : Str, key : Str } -> State
	toggle_fold = |state, { pane_id, key }| {
		opened = { pane: pane_id, key }
		{ ..state, opened_folds: if (state.opened_folds.contains(opened)) state.opened_folds.drop_if(|fold| fold == opened) else state.opened_folds.append(opened) }
	}

	## The sequence of the last entry the UI has of a session, 0 for none.
	last_sequence : State, Str -> U64
	last_sequence = |state, session_id| Model.entries(state, session_id).last().map_ok(|entry| entry.sequence) ?? 0

	## The topics the panes follow: the sessions; the timeline of each session
	## a chat pane shows; the attention items, which the title counts; of
	## each Changes pane on screen, its scope's changes and the hunks of the
	## file it shows, and of each Review pane every file's; of each Files pane on screen, its root, the directories
	## open and the file it shows, and of each chat pane's session the directories
	## of the files its agent's replies link; the workspaces, while a pane lists them
	## or an inbox's filters, Pin and New agent use them;
	## the review of the context of each, Files, Changes or Review, on screen; and
	## of Tickets panes on screen, the tickets, the links and the ticket each
	## shows. Until the manifest arrives, every capability counts as offered.
	subjects : State -> List(Protocol.Subject)
	subjects = |state| {
		offered = |id| state.daemon.id.is_empty() or state.capabilities.contains(id)
		laid_out = Model.panes(state)
		timelines = laid_out.keep_if(|shown| shown.widget == "chat").map(|shown| Model.session_of(state, shown)).drop_if(|session_id| session_id.is_empty() or session_id.starts_with("starting:")).map(|session_id| Timeline(session_id))
		items = if (offered(Capability.attention_v1)) [Items] else []
		git = |shown| {
			context = Model.context_of(state, shown)
			{ scope, file, .. } = Model.git_pane(state, shown.id)
			match file {
				Selected(path) => [Changes({ context, scope }), File({ context, scope, path })]
				NoFile => [Changes({ context, scope })]
			}
		}
		# The panes of a widget on screen that show a context.
		showing = |widget| laid_out.keep_if(|shown| shown.widget == widget and (Model.pane_visible(state, shown.id) or Model.main_diff(state) == shown.id) and Model.context_of(state, shown) != Session("") and !Context.to_str(Model.context_of(state, shown)).starts_with("starting:"))
		changes = if (offered(Capability.workspace_git_v1)) showing("changes").join_map(git).concat(showing("review").concat(showing("review-files")).concat(showing("review-threads")).join_map(|shown| Model.review_subjects(state, shown))) else []
		files = |shown| {
			context = Model.context_of(state, shown)
			{ folders, file, .. } = Model.file_pane(state, shown.id)
			folders.prepend(".").map(|path| Tree({ context, path })).concat(if (file.is_empty()) [] else [Contents({ context, path: file })])
		}
		# And the directories of the files agents' replies link in each chat
		# pane's session, to show those there (`linked_files`).
		linked = |subject|
			match subject {
				Timeline(session_id) => Model.entries(state, session_id).join_map(|entry| Model.linked_paths(entry.event)).map(|path| Tree({ context: Session(session_id), path: folder_and_name(path).folder }))
				_ => []
			}
		explored = if (offered(Capability.files_v1)) showing("files").join_map(files).concat(timelines.join_map(linked)) else []
		# The tickets and their sessions' links, and the ticket each Ticket
		# pane shows.
		desks = laid_out.keep_if(|shown| ["tickets", "ticket", "ticket-scopes", "board", "ticket-properties"].contains(shown.widget) and Model.pane_visible(state, shown.id))
		# And the projects, for a report of a problem being written.
		tickets = if (offered(Capability.tickets_v1) and (!desks.is_empty() or state.report.open)) [TicketList, TicketLinks].concat(desks.keep_if(|shown| shown.widget == "ticket" or (shown.widget == "board" and TicketDesk.board(state.tickets, shown.id).opened)).map(|shown| Model.ticket_of(state, shown.id)).drop_if(Str.is_empty).map(|ticket_id| TicketDetail(ticket_id))).append(TicketTriage) else []
		threads = if (offered(Capability.review_v1)) showing("files").concat(showing("changes")).concat(showing("review")).concat(showing("review-files")).concat(showing("review-threads")).map(|shown| Threads(Model.context_of(state, shown))) else []
		listing = if (offered(Capability.workspaces_v1) and laid_out.any(|shown| ["workspaces", "inbox", "tickets", "ticket", "board"].contains(shown.widget))) [WorkspaceList, Agents] else []
		# The kinds of agent, with their models and modes, for chat panes'
		# composers, followed last.
		agent_choices = if (offered(Capability.chat_v1) and laid_out.any(|shown| shown.widget == "chat")) [Agents] else []
		# The speech engine's, for the mic in chat and room panes' composers,
		# once offered.
		voice = if (state.capabilities.contains(Capability.voice_v1) and laid_out.any(|shown| ["chat", "rooms", "room", "thread"].contains(shown.widget))) [VoiceStatus] else []
		# The rooms, and the messages and members of the room each Room or
		# Thread pane shows, and of the thread open in it; and a Members
		# pane's room's notes.
		room_topics = |shown| {
			{ room_id, root, .. } = Model.room_pane(state, shown.id)
			(if (room_id.is_empty()) [] else [RoomMessages(room_id), RoomMembers(room_id)]).concat(if (root.is_empty()) [] else [RoomThread({ room_id, root })]).concat(if (room_id.is_empty() or shown.widget != "members") [] else [RoomNotes(room_id)])
		}
		rooms_shown = laid_out.keep_if(|shown| ["rooms", "room", "thread", "members"].contains(shown.widget) and Model.pane_visible(state, shown.id))
		rooms = if (offered(Capability.rooms_v1) and !rooms_shown.is_empty()) rooms_shown.keep_if(|shown| shown.widget != "rooms").join_map(room_topics).prepend(RoomList).concat(if (state.archived_shown and Model.manages_channels(state) and rooms_shown.any(|shown| shown.widget == "rooms")) [RoomArchived] else []) else []
		# The schedules, and the runs of the one opened, while a Schedules
		# pane is on screen.
		schedules = if (offered(Capability.schedules_v1) and laid_out.any(|shown| shown.widget == "schedules" and Model.pane_visible(state, shown.id))) [ScheduleList].concat(if (state.schedules.opened.is_empty() or state.schedules.opened.starts_with("creating:")) [] else [ScheduleRuns(state.schedules.opened)]) else []
		# The hosts, for Settings' Hosts and the host badges.
		hosts = if (state.capabilities.contains(Capability.hosts_v1)) [HostList] else []
		# The people, and the rooms an invite may name, while Settings shows them.
		# and the workspaces and kinds of agent an agent added answers from.
		people = if (state.capabilities.contains(Capability.people_v1) and state.show_settings and state.settings_page.section == "people") [PeopleList].concat(if (offered(Capability.rooms_v1)) [RoomList] else []).concat(if (offered(Capability.workspaces_v1)) [WorkspaceList] else []).concat(if (offered(Capability.chat_v1)) [Agents] else []) else []
		# The accounts' usage while Settings' Usage & limits or the
		# connection menu shows it, and the limits always, for the meter
		# beside Settings.
		accounts_shown = (state.show_settings and state.settings_page.section == "usage") or state.menu == "connection"
		usage = if (state.capabilities.contains(Capability.usage_v1) and accounts_shown) [UsageReports] else []
		limits = if (state.capabilities.contains(Capability.limits_v1)) [LimitStatus] else []
		# The MCP servers while Settings' Connections shows them.
		connections = if (state.capabilities.contains(Capability.connections_v1) and state.show_settings and state.settings_page.section == "connections") [ConnectionList] else []
		# The messages for you in the rooms, to notify you of, while rooms
		# are on screen, followed last.
		room_inbox = if (rooms.is_empty()) [] else [RoomInbox]
		all = (if (offered(Capability.chat_v1)) [Sessions] else []).concat(hosts).concat(people).concat(usage).concat(limits).concat(connections).concat(schedules).concat(timelines).concat(items).concat(changes).concat(explored).concat(listing).concat(voice).concat(threads).concat(tickets).concat(rooms).concat(agent_choices).concat(room_inbox)
		all.fold([], |found, subject| if (found.contains(subject)) found else found.append(subject))
	}

	## Sends a poll of what the panes follow, each topic after the cursor the
	## UI has, unless a poll is on its way: then another follows it.
	poll : State -> State
	poll = |state| {
		followed = Model.subjects(state)
		topics = followed.map(
			|subject| {
				{ capability, topic } = Protocol.named(subject)
				{ capability, topic, after: state.cursors.find_first(|known| known.capability == capability and known.topic == topic).map_ok(|known| known.cursor) ?? "" }
			},
		)
		if (state.polling)
			{ ..state, poll_again: Bool.True }
		else if (followed.is_empty())
			state
		else
			{ ..state, poll: { serial: state.poll.serial + 1, subjects: followed, topics }, polling: Bool.True, poll_again: Bool.False, waited: 0 }
	}

	## Whether the UI waits on the daemon: not at all, for a poll it is slow
	## to answer (one waited `slow_seconds`), or to answer at all, being
	## unreachable.
	daemon_waited : State -> [Answering, Slow, Unreachable]
	daemon_waited = |state| if (state.unreachable) Unreachable else if (state.polling and state.waited >= Model.slow_seconds) Slow else Answering

	## How long a poll waits before the UI says the daemon is slow.
	slow_seconds : U64
	slow_seconds = 3

	## Polls each second, unless a poll is still on its way, and takes the
	## time `at` once a new minute begins, or each second while a chat on
	## screen shows a turn running. Where the daemon offers a refresh, it
	## asks for one in place of the poll, which follows its answer.
	tick : State, I64 -> State
	tick = |unnoted, at| {
		state0 = Model.noted(unnoted)
		timing = Model.panes(state0).any(|shown| shown.widget == "chat" and Model.pane_visible(state0, shown.id) and Model.working(state0, shown).is_ok())
		state = if (at // 60_000 == state0.now // 60_000 and !timing) state0 else { ..state0, now: at }
		if (state.polling) { ..state, waited: state.waited + 1 } else if (state.refresh.offered and !state.refresh.on_its_way) Model.refreshed_again(state) else Model.poll(state)
	}

	## Asks the daemon to refresh its providers.
	refreshed_again : State -> State
	refreshed_again = |state| { ..state, refresh: { ..state.refresh, on_its_way: Bool.True, serial: state.refresh.serial + 1 } }

	## Takes a refresh's answer, or its failure, and polls for what it fetched.
	refreshed : State -> State
	refreshed = |state| Model.poll({ ..state, refresh: { ..state.refresh, on_its_way: Bool.False } })

	## Whether the daemon is fetching anew the timeline of a session whose
	## timeline the UI shows.
	refreshing_timeline : State, Str -> Bool
	refreshing_timeline = |state, session_id| state.refreshing.contains(session_id) and !Model.loading(state, session_id)

	## Polls at once when the topics the panes follow change, or once the
	## poll on its way answers; but in place of one that has waited a second
	## already, which `Liton.effects` then gives up, so a session picked
	## shows without waiting for a poll held up by a slow provider.
	follow : State -> State
	follow = |state|
		if (state.polling and state.poll.subjects == Model.subjects(state))
			state
		else
			Model.poll({ ..state, polling: state.polling and state.waited == 0 })

	## Takes a poll's answer, each topic's in the order asked: its events and
	## cursor, the focus on the latest session until there is one. Then sends
	## the poll asked for meanwhile, if any.
	polled : State, Poll, List(Protocol.Update) -> State
	polled = |state, sent, updates| {
		answered_topics = updates.map_with_index(|update, index| (sent.subjects.get(index), update)).fold(
			state,
			|so_far, (subject, update)|
				match subject {
					Ok(followed) if Protocol.named(followed).topic == update.topic and update.error.is_err() => Model.updated(so_far, sent.serial, followed, update)
					Ok(ConnectionList) if update.topic == "connections" => { ..so_far, connections: { ..so_far.connections, problem: update.error.map_ok(|error| error.message) ?? "" } }
					_ => so_far
				},
		)
		edits_left = answered_topics.editing.drop_if(|asked| asked.accepted > 0 and asked.accepted <= sent.serial)
		applied = if (edits_left.len() == answered_topics.editing.len()) answered_topics else Model.relisted({ ..answered_topics, editing: edits_left })
		on_tab = Model.focus_latest(applied)
		settled = { ..on_tab, polling: Bool.False, poll_again: Bool.False, tickets: TicketDesk.settled(applied.tickets, sent.serial), schedules: ScheduleDesk.settled(applied.schedules, sent.serial), hosts: HostDesk.settled(applied.hosts, sent.serial), people: PeopleDesk.settled(applied.people, sent.serial), limits: LimitDesk.settled(applied.limits, sent.serial), connections: ConnectionDesk.settled(applied.connections, sent.serial) }
		answered0 = { ..settled, sent: settled.sent.drop_if(|sent_request| Model.confirmed(settled, sent_request)), creating: settled.creating.drop_if(|creating| Model.made_listed(settled, creating)), room_asks: Model.posted_sent(settled).room_asks.drop_if(|asked| asked.message_id.is_empty() and asked.accepted > 0 and asked.accepted <= sent.serial) }
		# A timeline the daemon has yet to fetch is asked for at once.
		answered = if (answered0.refresh.offered and !answered0.refresh.on_its_way and answered0.refreshing.any(|session_id| !state.refreshing.contains(session_id))) Model.refreshed_again(answered0) else answered0
		if (state.poll_again) Model.poll(answered) else answered
	}

	## While nothing is focused, focuses the most recent session, and where
	## workspaces are tabs, the most recent of those in a workspace listed if
	## any is, and its workspace on its tab.
	focus_latest : State -> State
	focus_latest = |state| {
		tabbed = Model.workspace_tabbed(state)
		placed = state.sessions.keep_if(|listed_session| Model.workspace_of(state, listed_session.id).is_ok())
		candidates = if (tabbed and !placed.is_empty()) placed else state.sessions
		most_recent_session = Session(Model.ordered(candidates, "Latest", |listed_session| Model.changed(state, listed_session), |listed_session| listed_session.title).first().map_ok(|most_recent| most_recent.id) ?? "")
		most_recent_workspace = Model.workspace_of(state, Model.session_in(state, most_recent_session)).map_ok(|workspace_id| if (tabbed) [workspace_id] else []) ?? []
		if Model.focused(state, [Session, Workspace]) == Session("") {
			focus = state.focus.drop_if(|kept| Context.kind(kept) == Session).concat(most_recent_workspace.map(|workspace_id| Workspace(workspace_id))).append(most_recent_session)
			most_recent_workspace.fold({ ..state, focus }, |so_far, workspace_id| Model.remember_tab(so_far, workspace_id, Session(Model.session_in(state, most_recent_session))))
		} else {
			state
		}
	}

	## A poll that failed asks again with the next.
	poll_failed : State -> State
	poll_failed = |state| if (state.poll_again) Model.poll({ ..state, polling: Bool.False, unreachable: Bool.True }) else { ..state, polling: Bool.False, unreachable: Bool.True }

	## Takes a topic's update from the poll numbered `serial`.
	updated : State, U64, Protocol.Subject, Protocol.Update -> State
	updated = |state, serial, subject, { capability, topic, cursor, events, refreshing, .. }| {
		cursors = state.cursors.drop_if(|known| known.capability == capability and known.topic == topic).append({ capability, topic, cursor })
		with_events0 = events.fold({ ..state, cursors }, |so_far, event| Model.received(so_far, subject, event))
		with_events =
			match subject {
				Timeline(session_id) => { ..with_events0, refreshing: with_events0.refreshing.drop_if(|kept| kept == session_id).concat(if (refreshing == Ok(Bool.True)) [session_id] else []) }
				_ => with_events0
			}
		match subject {
			# One the daemon has yet to fetch stays loading.
			Timeline(session_id) if !with_events.timelines.any(|timeline| timeline.session_id == session_id) and refreshing != Ok(Bool.True) => { ..with_events, timelines: with_events.timelines.append({ session_id, entries: [] }) }
			RoomMessages(room_id) => Model.logged(with_events, room_id, "", [])
			RoomThread({ room_id, root }) => Model.logged(with_events, room_id, root, [])
			# What came before the first answer was there before the page.
			RoomInbox if state.cursors.any(|known| known.capability == capability and known.topic == topic) => Model.inbox_notified(with_events, events)
			# Unchanged items still settle what was set aside.
			Items => Model.attention_fetched(with_events, serial, with_events.attention)
			# The requests its review has held since the poll they waited for.
			Threads(context) => { ..with_events, reviewing: with_events.reviewing.drop_if(|asked| asked.accepted > 0 and asked.accepted <= serial and Review.context(asked.request) == Context.to_str(context)) }
			_ => with_events
		}
	}

	## Takes a topic's event: a timeline's entries after those the UI has, or
	## a snapshot's value.
	received : State, Protocol.Subject, Protocol.Event -> State
	received = |state, subject, event|
		match (subject, event) {
			(_, Sessions(sessions)) => Model.relisted({ ..state, listed: { ..state.listed, sessions } })
			(Timeline(session_id), Entry(entry)) =>
				if (entry.sequence <= Model.last_sequence(state, session_id))
					state
				else if (state.timelines.any(|timeline| timeline.session_id == session_id))
					{ ..state, timelines: state.timelines.map(|timeline| if (timeline.session_id == session_id) { ..timeline, entries: timeline.entries.append(entry) } else timeline) }
				else
					{ ..state, timelines: state.timelines.append({ session_id, entries: [entry] }) }
			(_, Items(items)) => { ..state, attention: items }
			(RoomArchived, Rooms(listed)) => { ..state, rooms_archived: listed }
			(_, Rooms(listed)) => { ..state, rooms: listed }
			(RoomMembers(room_id), Members(members)) => { ..state, room_members: state.room_members.drop_if(|known| known.room_id == room_id).append({ room_id, members }) }
			(RoomNotes(room_id), Notes(notes)) => { ..state, room_notes: state.room_notes.drop_if(|known| known.room_id == room_id).append({ room_id, notes }) }
			(RoomMessages(room_id), RoomEntry(entry)) => Model.logged(state, room_id, "", [entry])
			(RoomThread({ room_id, root }), RoomEntry(entry)) => Model.logged(state, room_id, root, [entry])
			(_, Listed(workspaces)) => Model.agent_defaults(Model.relisted({ ..state, listed: { ..state.listed, workspaces } }))
			(_, Agents(listed)) => Model.agent_defaults({ ..state, agents: Model.recent_models(listed) })
			(_, Tickets(listing)) => { ..state, tickets: TicketDesk.received(state.tickets, Listing(listing)) }
			(_, Ticket(ticket)) => { ..state, tickets: TicketDesk.received(state.tickets, Opened(ticket)) }
			(_, Links(links)) => { ..state, tickets: TicketDesk.received(state.tickets, Links(links)) }
			(_, Triage(triage)) => { ..state, tickets: TicketDesk.received(state.tickets, Triage(triage)) }
			(_, Schedules(listed)) => { ..state, schedules: ScheduleDesk.received(state.schedules, Listed(listed)) }
			(ScheduleRuns(schedule_id), Runs(runs)) => { ..state, schedules: ScheduleDesk.received(state.schedules, Ran(schedule_id, runs)) }
			(_, Hosts(listed)) => { ..state, hosts: { ..state.hosts, listed } }
			(_, Connections(listed)) => { ..state, connections: { ..state.connections, listed, problem: "" } }
			(_, Reports(reports)) => { ..state, limits: { ..state.limits, reports } }
			(_, Limits(status)) => { ..state, limits: { ..state.limits, status } }
			(_, People(listed)) => { ..state, people: { ..state.people, listed } }
			(_, Status({ stt })) => { ..state, voice: { ..state.voice, engine: stt } }
			(Changes({ context, .. }), Changes({ workspace, status, changes, commits })) =>
				{
					..state,
					git: state.git.drop_if(|known| known.context == context).append({ context, workspace, status, commits }),
					git_changes: state.git_changes.drop_if(|known| known.context == context and known.changes.scope == changes.scope).append({ context, changes }),
				}
			(File({ context, scope, .. }), File({ path, hunks })) =>
			# Fingerprinted once here, not each time a file viewed is checked.
				{ ..state, git_hunks: state.git_hunks.drop_if(|known| known.context == context and known.scope == scope and known.path == path).append({ context, scope, path, hunks, fingerprint: WorkspaceGit.fingerprint(scope, [{ file: { path, change: Modified, additions: 0, deletions: 0, body: Text }, hunks }]) }) }
			(Threads(context), Threads(review)) => { ..state, reviews: state.reviews.drop_if(|known| known.context == context).append({ context, review }) }
			(Tree({ context, .. }), Tree(tree)) => { ..state, trees: state.trees.drop_if(|known| known.context == context and known.tree.path == tree.path).append({ context, tree }) }
			(Contents({ context, .. }), Contents(contents)) => {
				lines =
					match contents.read {
						Text({ text, .. }) => Highlight.lines(contents.path.split_last(".").map_ok(|parts| parts.after) ?? "", text.drop_suffix("\n").split_on("\n").take_first(Model.lines_shown))
						_ => []
					}
				{ ..state, texts: state.texts.drop_if(|known| known.context == context and known.contents.path == contents.path).append({ context, contents, lines }) }
			}
			_ => state
		}

	## Whether a listing has what a creation made: a workspace the
	## workspaces list, or an agent its workspace lists, or that the sessions
	## list when the workspaces don't list its workspace.
	made_listed : State, Creating -> Bool
	made_listed = |state, creating| {
		id = creating.id
		workspaces = state.workspaces.workspaces
		match creating.form.kind {
			_ if id.is_empty() => Bool.False
			Workspace => workspaces.any(|workspace| workspace.id == id)
			_ => workspaces.any(|workspace| workspace.session_ids.contains(id)) or (state.sessions.any(|listed_session| listed_session.id == id) and !workspaces.any(|workspace| workspace.id == creating.form.place))
		}
	}

	## Whether a sent request's session's timeline shows it.
	confirmed : State, Sent -> Bool
	confirmed = |state, sent| {
		timeline = Model.entries(state, sent.session_id)
		match sent.request {
			SendMessage({ text, .. }) =>
				timeline.any(
					|entry|
						match entry.event {
							UserMessage({ text: said, .. }) => entry.sequence > sent.after and said == text
							_ => Bool.False
						},
				)
			AnswerPermission({ request_id, .. }) => !Chat.pending_permissions(timeline).contains(request_id) and !state.attention.any(|item| item.permissions.any(|asked| asked.request_id == request_id))
			Cancel({ session_id }) => !Model.busy(Model.session(state, session_id).status)
			_ => Bool.True
		}
	}

	## Sends a request, and shows a message or permission answer as sent until
	## its session's timeline shows it.
	send : State, Chat.Request -> State
	send = |state, request| {
		serial = state.outbox.serial + 1
		session_id = match request {
			SendMessage(message) => message.session_id
			AnswerPermission(answered) => answered.session_id
			Cancel(stopped) => stopped.session_id
			_ => ""
		}
		sent = { serial, session_id, request, after: Model.last_sequence(state, session_id), failed: "" }
		{ ..state, outbox: { serial, request }, sent: state.sent.append(sent), notice: "" }
	}

	## How long the agent of the session a chat pane shows has worked on its
	## turn, waiting for you too, as `Model.duration_text` says it, or "" if
	## its provider doesn't tell; none while it is in no turn.
	working : State, Pane -> Try(Str, [NotWorking])
	working = |state, shown| {
		shown_session = Model.session(state, Model.session_of(state, shown))
		match epoch_ms(shown_session.running_since ?? "") {
			_ if !Model.busy(shown_session.status) or Model.starting(state, shown_session.id) => Err(NotWorking)
			Ok(since) if state.now >= since => Ok(Model.duration_text(state.now - since))
			_ => Ok("")
		}
	}

	## Milliseconds as "9s", "3m 46s" or "1h 2m".
	duration_text : I64 -> Str
	duration_text = |milliseconds| {
		seconds = milliseconds // 1000
		if (seconds < 60) "${seconds.to_str()}s" else if (seconds < 3600) "${(seconds // 60).to_str()}m ${(seconds % 60).to_str()}s" else "${(seconds // 3600).to_str()}h ${(seconds % 3600 // 60).to_str()}m"
	}

	## Whether a session's agent is in a turn, which Stop ends.
	busy : Chat.Status -> Bool
	busy = |status| status == Running or status == AwaitingPermission

	## Whether a request stops a session.
	stops : Chat.Request, Str -> Bool
	stops = |request, session_id|
		match request {
			Cancel(stopped) => stopped.session_id == session_id
			_ => Bool.False
		}

	## Stops the agent of the session a pane shows, shown as stopping at once
	## until its status changes. A stop refused before is asked again.
	stop : State, Str -> State
	stop = |state, pane_id| Model.stop_session(state, Model.session_of(state, Model.pane(state, pane_id)))

	## Stops session `session_id` at once, until the daemon answers.
	stop_session : State, Str -> State
	stop_session = |state, session_id| { ..Model.send({ ..state, sent: state.sent.drop_if(|sent| Model.stops(sent.request, session_id)) }, Cancel({ session_id: session_id })), menu: "" }

	## Whether a session is being stopped, or why it wasn't.
	stopping : State, Str -> [NotStopping, Stopping, NotStopped(Str)]
	stopping = |state, session_id|
		match state.sent.find_last(|sent| Model.stops(sent.request, session_id)) {
			Ok({ failed, .. }) if failed.is_empty() => Stopping
			Ok({ failed, .. }) => NotStopped(failed)
			Err(NotFound) => NotStopping
		}

	## Takes the daemon's refusal of a request: a message or stop stays,
	## failed with `reason`, and a permission request's prompt comes back.
	refused : State, U64, Str -> State
	refused = |state, serial, reason| {
		answers_permission = |sent|
			match sent.request {
				AnswerPermission(_) => sent.serial == serial
				_ => Bool.False
			}
		sent = state.sent.drop_if(answers_permission).map(|kept| if (kept.serial == serial) { ..kept, failed: reason } else kept)
		{ ..state, sent, notice: reason }
	}

	## Takes the daemon's answer to a chat request: accepted, it polls for what
	## the request changed.
	called : State, U64, Protocol.Answer(Chat.Response) -> State
	called = |state, serial, answered|
		match answered {
			Ok(Rejected(reason)) => Model.refused(state, serial, reason)
			Ok(_) => Model.poll(state)
			Err({ message, .. }) => Model.refused(state, serial, message)
		}

	## Sends a failed message again.
	retry : State, Str -> State
	retry = |state, serial|
		match state.sent.find_first(|sent| sent.serial.to_str() == serial) {
			Ok(failed) => Model.send({ ..state, sent: state.sent.drop_if(|sent| sent.serial == failed.serial) }, failed.request)
			Err(NotFound) => state
		}

	## The messages and answers sent to a session that its timeline does not
	## show yet.
	unconfirmed : State, Str -> List(Sent)
	unconfirmed = |state, session_id| state.sent.keep_if(|sent| sent.session_id == session_id and !Model.stops(sent.request, session_id))

	## Whether a chat pane shows a session whose timeline has not arrived yet.
	loading : State, Str -> Bool
	loading = |state, session_id| !session_id.is_empty() and !state.timelines.any(|timeline| timeline.session_id == session_id)

	## What a chat pane's composer holds.
	draft : State, Str -> Str
	draft = |state, pane_id| state.drafts.find_first(|candidate| candidate.pane == pane_id).map_ok(|found| found.text) ?? ""

	## Sets what a chat pane's composer holds.
	set_draft : State, Str, Str -> State
	set_draft = |state, pane_id, text| { ..state, drafts: state.drafts.drop_if(|found| found.pane == pane_id).append({ pane: pane_id, text }) }

	## A chat pane's attachments, each by the id its × takes it off by.
	attachments_of : State, Str -> List({ id : U64, attachment : Chat.Attachment })
	attachments_of = |state, pane_id| state.attachments.keep_if(|kept| kept.pane == pane_id).map(|kept| { id: kept.id, attachment: kept.attachment })

	## The most a message's attachments hold together, as base64 or text:
	## about 10 MB of files.
	attachments_limit : U64
	attachments_limit = 14_000_000

	## What an attachment holds, as the call carries it.
	attachment_size : Chat.Attachment -> U64
	attachment_size = |attachment|
		match attachment {
			Image({ data, .. }) | File({ data, .. }) => data.to_utf8().len()
			Text({ text, .. }) => text.to_utf8().len()
		}

	## The name of an attachment's file.
	attachment_name : Chat.Attachment -> Str
	attachment_name = |attachment|
		match attachment {
			Image({ name, .. }) | Text({ name, .. }) | File({ name, .. }) => name
		}

	## An image attachment as a `data:` URL, to show it.
	image_source : Chat.Attachment -> Try(Str, [NotImage])
	image_source = |attachment|
		match attachment {
			Image({ mime_type, data, .. }) => Ok("data:${mime_type};base64,${data}")
			Text(_) | File(_) => Err(NotImage)
		}

	## Takes the files the page read for a composer (`Ports.attach`): each
	## that fits under `attachments_limit` with those there joins them at
	## once; those the page refused, or that don't fit, say why. A ticket's
	## editor's, as `ticket:<pane>`, go to its description (`attach_to_ticket`).
	## A chat's composer takes images, text files and the documents its agent
	## reads (`Chat.takes_file`), and a room's, as `room:<draft key>`, any
	## file.
	attached : State, Str -> State
	attached = |state, text| {
		given : Try({ pane : Str, attachments : List(Chat.Attachment), refused : List(Str) }, _)
		given = Json.parse(text)
		match given {
			Err(_) => state
			Ok({ pane: ticket_pane, attachments, refused: not_taken }) if ticket_pane.starts_with("ticket:") => Model.attach_to_ticket(state, ticket_pane.drop_prefix("ticket:"), attachments, not_taken)
			Ok({ pane: pane_id, attachments: given_files, refused: page_refused }) => {
				any_file = pane_id.starts_with("room:")
				attachments = given_files.drop_if(|attachment| !any_file and Model.is_other_file(attachment))
				not_taken = page_refused.concat(given_files.keep_if(|attachment| !any_file and Model.is_other_file(attachment)).map(Model.attachment_name))
				held = Model.attachments_of(state, pane_id).fold(0, |total, kept| total + Model.attachment_size(kept.attachment))
				added = attachments.fold(
					{ kept: state.attachments, serial: state.attachment_serial, size: held, left_out: [] },
					|so_far, attachment| {
						size = so_far.size + Model.attachment_size(attachment)
						if size > Model.attachments_limit {
							{ ..so_far, left_out: so_far.left_out.append(Model.attachment_name(attachment)) }
						} else {
							{ ..so_far, kept: so_far.kept.append({ pane: pane_id, id: so_far.serial + 1, attachment }), serial: so_far.serial + 1, size }
						}
					},
				)
				why = Str.join_with(
					[
						if (not_taken.is_empty()) "" else if (any_file) "Only files of up to 10 MB attach: ${Str.join_with(not_taken, ", ")}." else "Only images, text files, PDFs, Word, Excel and PowerPoint files and ZIP archives of up to 10 MB attach: ${Str.join_with(not_taken, ", ")}.",
						if (added.left_out.is_empty()) "" else "A message's attachments hold 10 MB together: ${Str.join_with(added.left_out, ", ")} didn't fit.",
					].drop_if(Str.is_empty),
					" ",
				)
				{ ..state, attachments: added.kept, attachment_serial: added.serial, notice: if (why.is_empty()) state.notice else why }
			}
		}
	}

	## Whether an attachment is a file a chat message doesn't take: neither an
	## image, a text file, nor a document its agent reads (`Chat.takes_file`).
	is_other_file : Chat.Attachment -> Bool
	is_other_file = |attachment|
		match attachment {
			File({ name, mime_type, .. }) => !Chat.takes_file(name, mime_type)
			_ => Bool.False
		}

	## Takes an attachment off its composer.
	detach : State, U64 -> State
	detach = |state, id| { ..state, attachments: state.attachments.drop_if(|kept| kept.id == id) }

	## Sends a pane's draft and attachments to the session the pane shows,
	## and clears its composer. While its agent works, the draft steers the
	## turn it works on; Stop interrupts it.
	submit : State, Str -> State
	submit = |state, pane_id| {
		text = Model.draft(state, pane_id).trim()
		attaching = Model.attachments_of(state, pane_id).map(|kept| kept.attachment)
		session_id = Model.session_of(state, Model.pane(state, pane_id))
		if ((text.is_empty() and attaching.is_empty()) or session_id.is_empty())
			state
		else
			Model.send({ ..Model.set_draft(state, pane_id, ""), attachments: state.attachments.drop_if(|kept| kept.pane == pane_id), drafts_rewritten: { pane: pane_id, count: state.drafts_rewritten.count + 1 } }, SendMessage({ session_id, text, while_running: if (Model.busy(Model.session(state, session_id).status)) Ok(Steer) else Err(Missing), attachments: if (attaching.is_empty()) Err(Missing) else Ok(attaching) }))
	}

	## The latest permission request in the session a pane shows that no answer
	## follows, in the timeline or on its way.
	pending : State, Str -> Try({ session_id : Str, asked : Chat.Permission }, [NoneWaiting])
	pending = |state, pane_id| {
		session_id = Model.session_of(state, Model.pane(state, pane_id))
		timeline = Model.entries(state, session_id)
		answering = state.sent.keep_oks(
			|sent|
				match sent.request {
					AnswerPermission(answered) => Ok(answered.request_id)
					_ => Err(NotAnswer)
				},
		)
		request_id = Chat.pending_permissions(timeline).drop_if(|id| answering.contains(id)).last() ? |_| NoneWaiting
		asked = timeline.find_first(
			|entry|
				match entry.event {
					PermissionRequested(question) => question.request_id == request_id
					_ => Bool.False
				},
		)
		match asked {
			Ok({ event: PermissionRequested(question), .. }) => Ok({ session_id, asked: question })
			_ => Err(NoneWaiting)
		}
	}

	## A permission request's choices: the provider's own, or else Allow and
	## Deny, whose ids are "".
	choices : Chat.Permission -> List(Chat.Choice)
	choices = |asked| asked.choices ?? [{ id: "", label: "Allow", allows: Bool.True, style: Primary }, { id: "", label: "Deny", allows: Bool.False, style: Danger }]

	## Answers a session's permission request with one of its choices, the
	## request hidden at once until the timeline shows the answer.
	answer : State, { session_id : Str, request_id : Str, choice : Chat.Choice } -> State
	answer = |state, { session_id, request_id, choice }| Model.send(state, AnswerPermission({ session_id, request_id, allowed: choice.allows, choice: if (choice.id.is_empty()) Err(Missing) else Ok(choice.id) }))

	## The attention items as the inbox shows them: set aside, back, read or
	## unread as soon as asked.
	inbox_items : State -> List(Attention.Item)
	inbox_items = |state| state.attention.map(|item| state.attending.fold(item, |shown, asked| Model.attended(shown, asked.request)))

	## An item as a request sent of it leaves it.
	attended : Attention.Item, Attention.Request -> Attention.Item
	attended = |item, request|
		match request {
			Settle({ session_id, .. }) if session_id == item.session_id => { ..item, set_aside: Settled }
			Snooze({ session_id, .. }) if session_id == item.session_id => { ..item, set_aside: Snoozed }
			Unsettle({ session_id }) if session_id == item.session_id => { ..item, set_aside: No }
			Seen(marks) => marks.find_first(|mark| mark.session_id == item.session_id).map_ok(|mark| { ..item, unread: item.state != Working and mark.through != item.updated }) ?? item
			_ => item
		}

	## The items in `attention_state` not set aside.
	waiting : State, Attention.State -> List(Attention.Item)
	waiting = |state, attention_state| Model.inbox_items(state).keep_if(|item| item.state == attention_state and item.set_aside == No)

	## How many items need you, as the document title and the inbox's tab
	## show.
	needs_you : State -> U64
	needs_you = |state| Model.waiting(state, NeedsYou).len()

	## Takes the items the poll numbered `asked` answered, and marks the
	## sessions a chat pane shows seen.
	attention_fetched : State, U64, List(Attention.Item) -> State
	attention_fetched = |state, asked, items| {
		answered = |attending| (attending.accepted > 0 and attending.accepted <= asked) or items.all(|item| Model.attended(item, attending.request) == item)
		fetched = { ..state, attention: items, attending: state.attending.drop_if(answered) }
		on_screen = Model.panes(fetched).keep_if(|shown| shown.widget == "chat" and Model.pane_visible(fetched, shown.id)).map(|shown| Model.session_of(fetched, shown))
		Model.mark_seen({ ..fetched, sent: fetched.sent.drop_if(|sent| Model.confirmed(fetched, sent)) }, on_screen, Bool.True)
	}

	## Sends a request of attention.v1, its change shown at once.
	attend : State, Attention.Request -> State
	attend = |state, request| {
		serial = state.attention_outbox.serial + 1
		{ ..state, attention_outbox: { serial, request }, attending: state.attending.append({ serial, request, accepted: 0 }), notice: "" }
	}

	## Settles an item, snoozes it for some minutes, or brings it back (`No`).
	set_aside : State, Str, [No, Settled, Snoozed(U32)] -> State
	set_aside = |state, session_id, asked|
		match state.attention.find_first(|item| item.session_id == session_id) {
			Err(NotFound) => state
			Ok({ signature, .. }) =>
				Model.attend(
					state,
					match asked {
						Settled => Settle({ session_id, signature })
						Snoozed(minutes) => Snooze({ session_id, signature, minutes })
						No => Unsettle({ session_id: session_id })
					},
				)
		}

	## Marks the items of sessions read as they are now (`seen`), or unread,
	## those not so already.
	mark_seen : State, List(Str), Bool -> State
	mark_seen = |state, session_ids, seen| {
		marks = Model.inbox_items(state).keep_if(|item| session_ids.contains(item.session_id) and item.unread == seen).map(|item| { session_id: item.session_id, through: if (seen) item.updated else "" })
		if (marks.is_empty()) state else Model.attend(state, Seen(marks))
	}

	## Whether a session's item is unread, as the inbox shows it.
	unread : State, Str -> Bool
	unread = |state, session_id| state.attention.find_first(|item| item.session_id == session_id).map_ok(|item| state.attending.fold(item, |shown, asked| Model.attended(shown, asked.request)).unread) ?? Bool.False

	## How long Snooze sets an item aside where no inbox pane says: as the
	## first inbox pane's does, else an hour.
	inbox_snooze_minutes : State -> U32
	inbox_snooze_minutes = |state| Model.panes(state).find_first(|shown| shown.widget == "inbox").map_ok(Model.snooze_minutes) ?? 60

	## How long an inbox pane's Snooze sets an item aside, in minutes.
	snooze_minutes : Pane -> U32
	snooze_minutes = |shown|
		match Model.option(shown, "snooze_length") {
			"1 day" => 24 * 60
			"1 week" => 7 * 24 * 60
			_ => 60
		}

	## Takes the daemon's answer to a request of attention.v1: accepted, it
	## holds until the poll it asks for shows it; refused, the item is as it
	## was, with why.
	attention_answered : State, U64, Protocol.Answer(Attention.Response) -> State
	attention_answered = |state, serial, answered|
		match answered {
			Ok(Rejected(reason)) | Err({ message: reason, .. }) => { ..state, attending: state.attending.drop_if(|asked| asked.serial == serial), notice: reason }
			Ok(_) => Model.poll({ ..state, attending: state.attending.map(|asked| if (asked.serial == serial) { ..asked, accepted: state.poll.serial + 1 } else asked) })
		}

	## The latest permission request of an item that no answer on its way
	## follows.
	item_permission : State, Str -> Try(Attention.Permission, [NoneWaiting])
	item_permission = |state, session_id| {
		answering = state.sent.keep_oks(
			|sent|
				match sent.request {
					AnswerPermission(answered) => Ok(answered.request_id)
					_ => Err(NotAnswer)
				},
		)
		permissions = state.attention.find_first(|item| item.session_id == session_id).map_ok(|item| item.permissions) ?? []
		permissions.drop_if(|asked| answering.contains(asked.request_id)).last().map_err(|_| NoneWaiting)
	}

	## Focuses a context, so panes that follow its kind show it, and shows
	## a view following it: one on screen, else the first not hidden, else
	## the first, its tab brought forward, and its column, which on a narrow
	## screen is a jump to it. A session opened is seen.
	## Where a Workbench shows workspaces as tabs (`Model.workspace_tabbed`), a session
	## opened is its workspace's tab, and a ticket a tab of the workspace
	## focused.
	open : State, Context.Id -> State
	open = |state, context| {
		focused_workspace = Model.focused(state, [Workspace])
		match context {
			_ if !Model.workspace_tabbed(state) => Model.open_view(state, context)
			Workspace(workspace_id) => Model.show_workspace(state, workspace_id)
			Session(session_id) =>
				match Model.workspace_of(state, session_id) {
					Ok(workspace_id) => Model.show_workspace(Model.remember_tab(state, workspace_id, Session(session_id)), workspace_id)
					Err(NotFound) => Model.open_view(state, context)
				}
			Ticket(ticket_id) =>
				match focused_workspace {
					Workspace(workspace_id) => Model.show_workspace(Model.remember_tab(state, workspace_id, Ticket(ticket_id)), workspace_id)
					_ => Model.open_view(state, context)
				}
			Room(_) => Model.open_view(state, context)
		}
	}

	## Opens a session as `Model.open` does, the chat showing it showing the
	## whole of it rather than only the latest.
	open_whole : State, Str -> State
	open_whole = |state, session_id| {
		opened = Model.open(state, Session(session_id))
		showing = Model.panes(opened).find_first(|shown| shown.widget == "chat" and Model.pane_visible(opened, shown.id) and Model.session_of(opened, shown) == session_id)
		showing.map_ok(|shown| Model.with_snapshot_text(Model.set_option(opened, shown.id, "show", "Whole chat"))) ?? opened
	}

	## Whether a chat pane shows only the latest of its session.
	shows_latest : State -> Bool
	shows_latest = |state| Model.panes(state).any(|shown| shown.widget == "chat" and Model.option(shown, "show") == "Latest")

	## Focuses a context and shows a view of it, as `Model.open` does.
	open_view : State, Context.Id -> State
	open_view = |state, context| {
		seen = Model.mark_seen(Model.focus_on(state, context), [Context.to_str(context)], Bool.True)
		views = Model.panes(state).keep_if(|shown| shown.pinned.is_empty() and Widgets.shows(Widgets.find(shown.widget), View, Context.kind(context)))
		match views.find_first(|shown| Model.pane_visible(state, shown.id)).on_err(|_| views.find_first(|shown| !state.hidden.contains(shown.id))).on_err(|_| views.first()).map_ok(|view| view.id) {
			Ok(view_id) => Model.tile_of(state, view_id).map_ok(|tile| Model.jump_to(Model.activate_tab({ ..seen, hidden: seen.hidden.drop_if(|hidden_id| hidden_id == view_id) }, view_id), tile.id, Push)) ?? seen
			Err(_) => seen
		}
	}

	## Whether a pane is on screen: not hidden, a tab behind another, nor in a
	## collapsed drawer.
	pane_visible : State, Str -> Bool
	pane_visible = |state, pane_id|
		match Model.tile_of(state, pane_id) {
			Ok(tile) => tile.active == pane_id and !state.collapsed.contains(Model.slot_of(state, tile.id)) and !state.hidden.contains(pane_id)
			Err(NotFound) => Bool.False
		}

	## A Changes pane shows uncommitted changes, every folder open, and no
	## file until picked, in the pane itself.
	git_pane : State, Str -> GitPane
	git_pane = |state, pane_id| state.git_panes.find_first(|shown| shown.pane == pane_id) ?? { pane: pane_id, scope: Uncommitted, file: NoFile, folded: [], in_main: Bool.False }

	## Keeps what a Changes pane shows.
	set_git_pane : State, GitPane -> State
	set_git_pane = |state, shown| { ..state, git_panes: state.git_panes.drop_if(|old| old.pane == shown.pane).append(shown) }

	## Shows a scope, or a file of it, in a Changes pane at once; the poll it
	## sends at once brings what the UI doesn't have yet.
	show_git : State, Str, WorkspaceGit.Scope, [Selected(Str), NoFile] -> State
	show_git = |state, pane_id, scope, file| Model.set_git_pane(state, { ..Model.git_pane(state, pane_id), scope, file })

	## Shows a file of a Changes pane's tree, or folds or unfolds a folder, at
	## once.
	pick_changed : State, { pane_id : Str, path : Str, folder : Bool } -> State
	pick_changed = |state, { pane_id, path, folder }| {
		shown = Model.git_pane(state, pane_id)
		if (folder) Model.set_git_pane(state, { ..shown, folded: if (shown.folded.contains(path)) shown.folded.drop_if(|folded| folded == path) else shown.folded.append(path) }) else Model.show_git(state, pane_id, shown.scope, Selected(path))
	}

	## The pane a Workbench's main area shows in its first tile, which a diff
	## opened there takes the place of; "" in another shell.
	main_area_pane : State -> Str
	main_area_pane = |state| {
		main = Model.slot_tile(state, Main)
		if (state.shell == Workbench) state.grid.tiles.find_first(|tile| tile.id == main).map_ok(|tile| tile.active) ?? "" else ""
	}

	## The Changes pane whose file's diff the main area shows, "" for none.
	main_diff : State -> Str
	main_diff = |state| {
		main = Model.main_area_pane(state)
		state.git_panes.find_first(|shown| shown.in_main and shown.file != NoFile and shown.pane != main and !main.is_empty() and Model.pane(state, shown.pane).widget == "changes").map_ok(|shown| shown.pane) ?? ""
	}

	## Shows a Changes pane's diffs in the main area, its panel on a phone, or
	## in the pane again, at once.
	show_in_main : State, Str, Bool -> State
	show_in_main = |state, pane_id, in_main|
		match Model.focused(state, [Workspace]) {
			Workspace(workspace_id) if Model.workspace_tabbed(state) => Model.show_tab(Model.set_git_pane(state, { ..Model.git_pane(state, pane_id), in_main }), if (in_main) Diff else Session(Model.session_in(state, Workspace(workspace_id))))
			_ => Model.show_in_place(state, pane_id, in_main)
		}

	## Shows a Changes pane's diffs in the main area or in the pane, as
	## `Model.show_in_main` does where workspaces aren't tabs.
	show_in_place : State, Str, Bool -> State
	show_in_place = |state, pane_id, in_main| {
		shown = Model.set_git_pane(state, { ..Model.git_pane(state, pane_id), in_main })
		if (in_main) Model.show_tile(shown, Model.slot_tile(state, Main)) else shown
	}

	## The files of the scope a Changes pane shows, as its tree's rows.
	changed_tree : State, Pane -> List(ChangedRow)
	changed_tree = |state, shown|
		match Model.git_files(state, shown) {
			Files(files) => changed_rows(files, Model.git_pane(state, shown.id).folded, "", 0)
			Loading => []
		}

	## What polls answered of `context`'s changes in `scope`.
	git_changes_of : State, Context.Id, WorkspaceGit.Scope -> Try(WorkspaceGit.Changes, [NotFound])
	git_changes_of = |state, context, scope| state.git_changes.find_first(|known| known.context == context and known.changes.scope == scope).map_ok(|known| known.changes)

	## What polls answered of the context a pane shows.
	git_of : State, Pane -> Git
	git_of = |state, shown| {
		context = Model.context_of(state, shown)
		state.git.find_first(|known| known.context == context) ?? { context, workspace: Unknown, status: NoStatus, commits: [] }
	}

	## What a Changes pane shows: its context's git, or why it can't yet.
	git_shown : State, Pane -> [NoSession, Loading, Unreadable, NotGit, Shown]
	git_shown = |state, shown|
		if (Model.context_of(state, shown) == Session(""))
			NoSession
		else if (!state.git.any(|known| known.context == Model.context_of(state, shown)))
			Loading
		else
			match Model.git_of(state, shown).workspace {
				Unknown => Unreadable
				Known({ kind: NotGit, .. }) => NotGit
				Known(_) => Shown
			}

	## The files of the scope a Changes pane shows, until its poll answers.
	git_files : State, Pane -> [Files(List(WorkspaceGit.File)), Loading]
	git_files = |state, shown| Model.git_changes_of(state, Model.context_of(state, shown), Model.git_pane(state, shown.id).scope).map_ok(|changes| Files(changes.files)) ?? Loading

	## The hunks of the file a Changes pane shows, until its poll answers, if
	## its scope has that file.
	git_hunks_of : State, Pane -> [Hunks(List(WorkspaceGit.Hunk)), Loading, NoFile]
	git_hunks_of = |state, shown| {
		context = Model.context_of(state, shown)
		{ scope, file, .. } = Model.git_pane(state, shown.id)
		match (file, Model.git_files(state, shown)) {
			(Selected(_), Loading) => Loading
			(Selected(path), Files(listed)) if listed.any(|listed_file| listed_file.path == path) => state.git_hunks.find_first(|known| known.context == context and known.scope == scope and known.path == path).map_ok(|known| Hunks(known.hunks)) ?? Loading
			_ => NoFile
		}
	}

	## A file's hunks as rows of the code view, each under its header:
	## unified, each line under its old and new numbers, or split, old beside
	## new with a removed line beside the added line replacing it.
	diff_code : Str, Str, List(WorkspaceGit.Hunk) -> List(CodeRow)
	diff_code = |diff_layout, path, hunks| {
		number = |line_number| if (line_number == 0) "" else line_number.to_str()
		kind = |line|
			match line.kind {
				Added => "added"
				Removed => "removed"
				Context => "context"
			}
		tokens = |line| Highlight.lines(path.split_last(".").map_ok(|parts| parts.after) ?? "", [line.text]).first() ?? []
		# Comments go on the new side's lines, or the old side's for removed ones.
		pick = |line| if (line.kind == Removed) { side: Old, line: line.old_line } else { side: New, line: line.new_line }
		blank = { ..Model.code_row, path, left_class: "empty", right_class: "empty" }
		old = |row, line| { ..row, old: number(line.old_line), old_pick: pick(line), left: tokens(line), left_class: kind(line) }
		new = |row, line| { ..row, new: number(line.new_line), new_pick: pick(line), right: tokens(line), right_class: kind(line) }
		rows_of = |lines|
			if diff_layout == "Split" {
				paired = lines.fold(
					{ rows: [], open: 0 },
					|so_far, line|
						match line.kind {
							Context => { rows: so_far.rows.append(new(old(blank, line), line)), open: so_far.rows.len() + 1 }
							Removed => { ..so_far, rows: so_far.rows.append(old(blank, line)) }
							Added =>
								if (so_far.open < so_far.rows.len())
									{ rows: so_far.rows.map_with_index(|row, index| if (index == so_far.open) new(row, line) else row), open: so_far.open + 1 }
								else
									{ rows: so_far.rows.append(new(blank, line)), open: so_far.rows.len() + 1 }
						},
				)
				paired.rows
			} else {
				sign = |line|
					match line.kind {
						Added => "+ "
						Removed => "- "
						Context => "  "
					}
				lines.map(|line| { ..new(blank, line), old: number(line.old_line), old_pick: pick(line), right: tokens(line).prepend({ class: "sign", text: sign(line) }) })
			}
		header = |hunk| "@@ -${hunk.old_start.to_str()},${hunk.old_count.to_str()} +${hunk.new_start.to_str()},${hunk.new_count.to_str()} @@"
		hunks.map_with_index(|hunk, at| rows_of(hunk.lines).map_with_index(|row, index| { ..row, key: "${at.to_str()}/${index.to_str()}" }).prepend({ ..blank, key: at.to_str(), right: [{ class: "", text: header(hunk) }], right_class: "hunk-header", class: "hunk" })).join_map(|rows| rows)
	}

	## The diff of the file a Changes pane shows, as rows of the code view.
	git_code : State, Pane -> List(CodeRow)
	git_code = |state, shown|
		match (Model.git_pane(state, shown.id).file, Model.git_hunks_of(state, shown)) {
			(Selected(path), Hunks(hunks)) => Model.annotated(state, shown, Model.diff_code(Model.option(shown, "diff_layout"), path, hunks))
			_ => []
		}

	## A row of a Workspaces pane: a group of workspaces, by project or by
	## what they need from you, folded or not; a workspace in it; or a
	## session in that. `key` is the context a workspace or session row
	## focuses (`Context.to_str`), or `group:` and the group's. A row is
	## `creatable` when + on it starts an agent there, or creates a workspace
	## of its project. `counts` are a group's members, or a workspace's
	## uncommitted lines added and removed, as "+3" and "−1". `age` is how
	## long ago a session or workspace last changed (`Model.age`). A
	## workspace `pinned`, or its one session, lists first.
	Row : { key : Str, kind : [Group, Workspace, Session, Folder, File, Thread], title : Str, detail : Str, second_line : Str, host : Str, counts : Counts, dot : Str, status : Str, age : Str, focused : Bool, folded : Bool, creatable : Bool, pinned : Bool, depth : U64 }

	## A row's counts, each "" when it has none (see `Row`).
	Counts : { members : Str, added : Str, removed : Str }

	## A row without counts.
	no_counts : Counts
	no_counts = { members: "", added: "", removed: "" }

	## A Workspaces pane's rows, as its options group, filter and order them,
	## by status with the pinned first apart, each under its project:
	## a workspace's one session in its place, with its branch if it is a
	## worktree and its changes, or a workspace of none or several, marked as
	## urgent as its most urgent session and unread while one is, over them
	## unless they are tabs of its view.
	workspace_rows : State, Pane -> List(Row)
	workspace_rows = |state, shown| {
		folded = Model.option(shown, "folded").split_on("\n")
		order = Model.option(shown, "order")
		# Those still starting show where they will be, idle and without git.
		placeholders = state.creating.keep_if(|creating| creating.form.kind == Workspace).map(|creating| { id: Model.created_id(creating), provider: "", project_id: creating.form.place, name: creating.title, directory: "", kind: Checkout, branch: NotGit, state: Idle, dirty: Bool.False, changes: Uncounted, pinned: Bool.False, labels: [], session_ids: [] })
		sessions_in = |workspace| {
			agents = state.creating.keep_if(|creating| creating.form.kind == Agent and creating.form.place == workspace.id).map(|creating| Model.session(state, Model.created_id(creating)))
			listed_sessions = state.sessions.keep_if(|listed_session| workspace.session_ids.contains(listed_session.id)).concat(agents.drop_if(|agent| workspace.session_ids.contains(agent.id)))
			Model.ordered(listed_sessions, order, |listed_session| Model.changed(state, listed_session), |listed_session| listed_session.title)
		}
		workspace_changed = |workspace| if (Model.starting(state, workspace.id)) Model.newest else sessions_in(workspace).map(|listed_session| Model.changed(state, listed_session)).fold(0, U64.max)
		in_order = Model.ordered(state.workspaces.workspaces.concat(placeholders), order, workspace_changed, |workspace| workspace.name).drop_if(|workspace| Model.option(shown, "show_idle") == "false" and workspace.state == Idle and !Model.starting(state, workspace.id))
		listed = in_order.keep_if(|workspace| workspace.pinned).concat(in_order.drop_if(|workspace| workspace.pinned))
		by_status = Model.option(shown, "group_by") == "Status"
		groups =
			if Model.option(shown, "group_by") == "Host" {
				known = state.hosts.listed
				hosts = listed.fold([], |found, workspace| if (found.contains(HostDesk.host_of(known, workspace.provider))) found else found.append(HostDesk.host_of(known, workspace.provider)))
				hosts.map(|host| { key: "group:host:${host}", title: if (host.is_empty()) "This daemon" else known.find_first(|listed_host| listed_host.name == host).map_ok(|listed_host| if (listed_host.label.is_empty()) host else listed_host.label) ?? host, dot: "", members: listed.keep_if(|workspace| HostDesk.host_of(known, workspace.provider) == host), creatable: Bool.False })
			} else if by_status {
				pinned = { key: "group:Pinned", title: "Pinned", dot: "group-pinned", members: listed.keep_if(|workspace| workspace.pinned), creatable: Bool.False }
				[NeedsInput, ReadyToReview, Working, Done].map(|status| { key: "group:${status_word(status)}", title: status_word(status), dot: "group-${status_class(status)}", members: listed.keep_if(|workspace| !workspace.pinned and Model.workspace_status(state, workspace) == status), creatable: Bool.False }).prepend(pinned).drop_if(|group| group.members.is_empty())
			} else {
				projects = state.workspaces.projects.map(|project| { key: "group:${project.id}", title: sentence_case(project.name), dot: "", members: listed.keep_if(|workspace| workspace.project_id == project.id), creatable: Bool.True })
				Model.ordered(projects, order, |group| group.members.map(workspace_changed).fold(0, U64.max), |group| group.title)
			}
		blank = { key: "", kind: Group, title: "", detail: "", second_line: "", host: "", counts: Model.no_counts, dot: "", status: "", age: "", focused: Bool.False, folded: Bool.False, creatable: Bool.False, pinned: Bool.False, depth: 0 }
		mark = |row| if (Model.starting(state, row.key) or Model.starting(state, row.key.drop_prefix("workspace:"))) { ..row, dot: "starting", status: "starting…", creatable: Bool.False } else row
		# Grouped by status, a workspace's branch, its project, and its
		# provider's name where several providers list workspaces, in place
		# of the branch beside its title.
		providers = state.workspaces.workspaces.fold([], |found, workspace| if (found.contains(workspace.provider)) found else found.append(workspace.provider))
		second_line_of = |workspace, branch| {
			project = state.workspaces.projects.find_first(|listed_project| listed_project.id == workspace.project_id).map_ok(|listed_project| listed_project.name) ?? ""
			host = if (providers.len() > 1) state.providers.find_first(|provider| provider.id == workspace.provider).map_ok(|provider| provider.name) ?? workspace.provider else ""
			if (by_status) Str.join_with([branch, project, host].drop_if(Str.is_empty), " · ") else ""
		}
		workspace_rows_of = |workspace| {
			sessions = sessions_in(workspace)
			branch = match workspace.branch {
				Branch(name) if name != workspace.name => name
				Detached => "detached"
				_ => ""
			}
			dot = if (workspace.session_ids.any(|session_id| Model.unread(state, session_id))) "${attention_dot(Model.workspace_rank(state, workspace))} unread" else attention_dot(Model.workspace_rank(state, workspace))
			newest_age = Model.ordered(sessions, "Latest", |listed_session| Model.changed(state, listed_session), |listed_session| listed_session.title).first().map_ok(|latest_session| Model.age(state, latest_session)) ?? ""
			row = mark({ ..blank, key: Context.to_str(Workspace(workspace.id)), kind: Workspace, title: workspace.name, host: Model.host_badge(state, workspace.provider), detail: if (by_status) "" else branch, second_line: second_line_of(workspace, branch), counts: Model.change_counts(state, workspace), dot, age: newest_age, focused: Model.focused(state, [Session, Workspace]) == Workspace(workspace.id), creatable: Bool.True, pinned: workspace.pinned })
			match sessions.first() {
				Ok(lone) if sessions.len() == 1 => {
					lone_row = Model.session_row(state, shown, lone)
					lone_branch = if (workspace.kind == Worktree) branch_name(workspace.branch) else ""
					[mark({ ..lone_row, detail: if (by_status) "" else lone_branch, second_line: second_line_of(workspace, lone_branch), counts: row.counts, focused: lone_row.focused or row.focused, creatable: Bool.True, pinned: workspace.pinned })]
				}
				_ if Model.option(shown, "sessions") == "Tabs" => [row]
				_ => sessions.map(|listed_session| mark({ ..Model.session_row(state, shown, listed_session), depth: 1 })).prepend(row)
			}
		}
		groups.join_map(
			|group| {
				header = { ..blank, key: group.key, title: group.title, dot: group.dot, counts: { ..Model.no_counts, members: group.members.len().to_str() }, folded: folded.contains(group.key), creatable: group.creatable }
				if (header.folded) [header] else group.members.join_map(workspace_rows_of).prepend(header)
			},
		)
	}

	## Where a workspace's status lists it, in Paseo's order: needing input
	## while an agent waits for you or failed, ready to review once done
	## with something unread and changes, working, or done, as an idle one is.
	workspace_status : State, Workspaces.Workspace -> [NeedsInput, ReadyToReview, Working, Done]
	workspace_status = |state, workspace|
		match Model.workspace_rank(state, workspace) {
			NeedsYou | Failed => NeedsInput
			Working => Working
			_ if workspace.session_ids.any(|session_id| Model.unread(state, session_id)) and Model.change_counts(state, workspace) != Model.no_counts => ReadyToReview
			_ => Done
		}

	## How urgent a workspace is: as its listing says, or as its most urgent
	## session is, if more.
	workspace_rank : State, Workspaces.Workspace -> Attention.State
	workspace_rank = |state, workspace| {
		ranks = Model.workspace_sessions(state, workspace.id).map(|listed_session| Attention.item(listed_session, []).state).prepend(workspace.state)
		Attention.ranks.find_first(|rank| ranks.contains(rank)) ?? workspace.state
	}

	## A session's status dot: as urgent as its attention, and unread.
	session_dot : State, Chat.Session -> Str
	session_dot = |state, listed_session| {
		dot = attention_dot(Attention.item(listed_session, []).state)
		if (Model.unread(state, listed_session.id)) "${dot} unread" else dot
	}

	## A session's title in a list `shown`: the goal its summary names, as
	## the list's Title option says by default, or else its own.
	session_title : Pane, Chat.Session -> Str
	session_title = |shown, listed_session|
		match (Model.option(shown, "title"), listed_session.summary) {
			("Goal", Ok({ goal, .. })) if !goal.is_empty() => goal
			_ => listed_session.title
		}

	## The summary a chat pane shows above its timeline, and whether open,
	## unless its session has none or its Summary option hides it.
	summary_of : State, Str -> Try({ summary : Chat.Summary, open : Bool }, [Missing])
	summary_of = |state, pane_id| {
		shown = Model.pane(state, pane_id)
		shows = Model.option(shown, "summary")
		if (shows == "Hidden") Err(Missing) else Model.session(state, Model.session_of(state, shown)).summary.map_ok(|summary| { summary, open: shows == "Open" })
	}

	## An inbox item's title in the Inbox `shown`: as its session's is in a
	## list (`session_title`), or its own while it lists no such session.
	item_title : State, Pane, Attention.Item -> Str
	item_title = |state, shown, item| state.sessions.find_first(|listed_session| listed_session.id == item.session_id).map_ok(|listed_session| Model.session_title(shown, { ..listed_session, title: item.title })) ?? item.title

	## Folds a chat pane's summary to its heading, or opens it.
	toggle_summary : State, Str -> State
	toggle_summary = |state, pane_id| Model.set_option(state, pane_id, "summary", if (Model.option(Model.pane(state, pane_id), "summary") == "Open") "Folded" else "Open")

	## A session's row, in a Workspaces or a Sessions pane `shown`.
	session_row : State, Pane, Chat.Session -> Row
	session_row = |state, shown, listed_session| {
		rank = Attention.item(listed_session, []).state
		{ key: listed_session.id, kind: Session, title: Model.session_title(shown, listed_session), detail: "", second_line: "", host: Model.host_badge(state, listed_session.provider), counts: Model.no_counts, dot: Model.session_dot(state, listed_session), status: attention_word(rank), age: Model.age(state, listed_session), focused: Model.focused(state, [Session, Workspace]) == Session(listed_session.id), folded: Bool.False, creatable: Bool.False, pinned: Bool.False, depth: 0 }
	}

	## A Sessions pane's rows: every session in its order, with its agent if
	## it shows that.
	session_rows : State, Pane -> List(Row)
	session_rows = |state, shown| Model.ordered(state.sessions, Model.option(shown, "order"), |listed_session| Model.changed(state, listed_session), |listed_session| listed_session.title).map(|listed_session| { ..Model.session_row(state, shown, listed_session), detail: if (Model.option(shown, "show_agent") == "true") listed_session.agent else "" })

	## When a session last changed, as `Attention.recency` orders times: as
	## its inbox item says, else as it does. One starting is the newest.
	changed : State, Chat.Session -> U64
	changed = |state, listed_session|
		if (Model.starting(state, listed_session.id)) Model.newest else Attention.recency(state.attention.find_first(|item| item.session_id == listed_session.id).map_ok(|item| item.updated) ?? (listed_session.updated ?? ""))

	## How long ago a session last changed, as `Model.ago` says it.
	age : State, Chat.Session -> Str
	age = |state, listed_session| {
		last_change = state.attention.find_first(|item| item.session_id == listed_session.id).map_ok(|item| item.updated) ?? (listed_session.updated ?? "")
		if (Model.starting(state, listed_session.id)) "" else Model.ago(state, last_change)
	}

	## How long ago a time such as `2026-01-01T08:00:00.000Z` was, from the
	## minute last begun, as "now", "3m", "3h", "2d" or "4w"; "" for none.
	ago : State, Str -> Str
	ago = |state, time|
		match epoch_ms(time) {
			Ok(at) if state.now > 0 => {
				minutes = (state.now - at) // 60_000
				if (minutes < 1) "now" else if (minutes < 60) "${minutes.to_str()}m" else if (minutes < 1440) "${(minutes // 60).to_str()}h" else if (minutes < 10080) "${(minutes // 1440).to_str()}d" else "${(minutes // 10080).to_str()}w"
			}
			_ => ""
		}

	## How long until a time to come, as `ago` says how long ago: "in 5m",
	## or "now" once it is due.
	until : State, Str -> Str
	until = |state, time|
		match epoch_ms(time) {
			Ok(at) if state.now > 0 and at > state.now => {
				minutes = (at - state.now + 59_999) // 60_000
				"in ${if (minutes < 60) "${minutes.to_str()}m" else if (minutes < 1440) "${(minutes // 60).to_str()}h" else "${(minutes // 1440).to_str()}d"}"
			}
			Ok(_) if state.now > 0 => "now"
			_ => ""
		}

	## Two texts in order, as a dictionary orders words, whatever their case.
	text_order : Str, Str -> [Before, After, Same]
	text_order = |left, right| {
		lower = |text| text.to_utf8().map(|byte| if (byte >= 'A' and byte <= 'Z') byte + 32 else byte)
		bytes_order(lower(left), lower(right))
	}

	## Newer than any time `Attention.recency` gives.
	newest : U64
	newest = 100_000_000_000_000_000

	## `items` in the `order` a pane's option names: by `name`, or the latest
	## first, as `changed_at` tells; those alike in the order given.
	ordered : List(a), Str, (a -> U64), (a -> Str) -> List(a)
	ordered = |items, order, changed_at, name| {
		compared = |left, right| if (left < right) Before else if (left > right) After else Same
		lower = |text| text.to_utf8().map(|byte| if (byte >= 'A' and byte <= 'Z') byte + 32 else byte)
		keyed = items.map_with_index(|item, index| { item, index, changed: changed_at(item), name: if (order == "Name") lower(name(item)) else [] })
		by = |left, right| if (order == "Name") bytes_order(left.name, right.name) else compared(right.changed, left.changed)
		keyed.sort_with(|left, right| [by(left, right), compared(left.index, right.index)].find_first(|so_far| so_far != Same) ?? Same).map(|kept| kept.item)
	}

	## A workspace's uncommitted lines added and removed: as its provider
	## counts them, else as a Changes pane last saw them; nothing when they
	## are none or unknown.
	change_counts : State, Workspaces.Workspace -> Counts
	change_counts = |state, workspace| {
		seen = workspace.session_ids.map(|session_id| Session(session_id)).prepend(Workspace(workspace.id)).keep_oks(|context| Model.git_changes_of(state, context, Uncommitted)).first()
		counted =
			match (workspace.changes, seen) {
				(Counted(counts), _) if counts.additions + counts.deletions > 0 => Ok(counts)
				(_, Ok({ files, .. })) => Ok(files.fold({ additions: 0, deletions: 0 }, |sum, file| { additions: sum.additions + file.additions, deletions: sum.deletions + file.deletions }))
				_ => Err(Unknown)
			}
		match counted {
			Ok({ additions, deletions }) if additions + deletions > 0 => { members: "", added: "+${additions.to_str()}", removed: "−${deletions.to_str()}" }
			_ => Model.no_counts
		}
	}

	## The uncommitted lines added and removed in the workspace of what a
	## pane shows, for the right drawer's button to show.
	workspace_changes : State, Pane -> Counts
	workspace_changes = |state, shown| {
		workspace_id = match Model.context_of(state, shown) {
			Workspace(id) => id
			Session(session_id) => state.workspaces.workspaces.find_first(|listed| listed.session_ids.contains(session_id)).map_ok(|listed| listed.id) ?? (Model.session(state, session_id).workspace.map_ok(|placed| placed.id ?? "") ?? "")
			Room(_) | Ticket(_) => ""
		}
		state.workspaces.workspaces.find_first(|listed| listed.id == workspace_id).map_ok(|listed| Model.change_counts(state, listed)) ?? Model.no_counts
	}

	## Folds or unfolds a group of a Workspaces pane, which the snapshot
	## keeps, or focuses a workspace or a session; opens or closes a Files
	## pane's folder, or shows its file; or jumps to a review's thread.
	pick_row : State, { pane_id : Str, key : Str } -> State
	pick_row = |state, { pane_id, key }|
		if key.starts_with("group:") {
			folded = Model.option(Model.pane(state, pane_id), "folded").split_on("\n").drop_if(Str.is_empty)
			Model.set_option(state, pane_id, "folded", Str.join_with(if (folded.contains(key)) folded.drop_if(|group| group == key) else folded.append(key), "\n"))
		} else if key.starts_with("dir:") {
			Model.toggle_folder(state, pane_id, key.drop_prefix("dir:"))
		} else if key.starts_with("file:") {
			Model.show_file(state, pane_id, key.drop_prefix("file:"))
		} else if key.starts_with("thread:") {
			Model.jump_to_thread(state, { pane_id, thread: key.drop_prefix("thread:") })
		} else if key.starts_with("comment:") {
			state
		} else {
			if (key.starts_with("starting:") or key.starts_with("workspace:starting:")) state else Context.from_str(key).map_ok(|context| Model.open(state, context)) ?? state
		}

	## What a Files pane shows: its root, and no folder open nor file until
	## picked.
	file_pane : State, Str -> FilePane
	file_pane = |state, pane_id| state.file_panes.find_first(|shown| shown.pane == pane_id) ?? { pane: pane_id, folders: [], file: "" }

	## Keeps what a Files pane shows.
	set_file_pane : State, FilePane -> State
	set_file_pane = |state, shown| { ..state, file_panes: state.file_panes.drop_if(|old| old.pane == shown.pane).append(shown) }

	## Opens a folder of a Files pane, or closes it with those in it, at once;
	## the poll it sends at once lists what the UI doesn't have yet.
	toggle_folder : State, Str, Str -> State
	toggle_folder = |state, pane_id, path| {
		shown = Model.file_pane(state, pane_id)
		Model.set_file_pane(state, { ..shown, folders: if (shown.folders.contains(path)) shown.folders.drop_if(|folder| folder == path or folder.starts_with("${path}/")) else shown.folders.append(path) })
	}

	## Shows a file in a Files pane, the folders it is in open.
	show_file : State, Str, Str -> State
	show_file = |state, pane_id, path| {
		shown = Model.file_pane(state, pane_id)
		parts = path.split_on("/")
		folders = parts.drop_last(1).map_with_index(|_, index| Str.join_with(parts.take_first(index + 1), "/"))
		Model.set_file_pane(state, { ..shown, file: path, folders: folders.fold(shown.folders, |kept, folder| if (kept.contains(folder)) kept else kept.append(folder)) })
	}

	## Shows a file in the first Files pane, as its column's tab shown, from
	## a path elsewhere, such as in Changes.
	open_file : State, Str -> State
	open_file = |state, path|
		match Model.panes(state).find_first(|shown| shown.widget == "files") {
			Ok(files) => Model.activate_tab(Model.show_file(state, files.id, path), files.id)
			Err(NotFound) => state
		}

	## A Files pane's rows: its root's entries, folders first, and under each
	## folder open its own.
	file_rows : State, Pane -> List(Row)
	file_rows = |state, shown| folder_rows(state, Model.context_of(state, shown), Model.file_pane(state, shown.id), ".", 0)

	## What a Files pane says of its root, "" once it lists it, or that it
	## is loading it.
	tree_status : State, Pane -> [Loading, Said(Str)]
	tree_status = |state, shown| {
		context = Model.context_of(state, shown)
		match state.trees.find_first(|known| known.context == context and known.tree.path == ".").map_ok(|known| known.tree.listing) {
			_ if context == Session("") => Said("Pick a session to see its files.")
			Ok(Listed([])) => Said("No files.")
			Ok(Listed(_)) => Said("")
			Ok(Unreadable(why)) => Said("Can't read its files: ${why}")
			_ => Loading
		}
	}

	## What a Files pane says of its file: why it shows none of it or not
	## all, "" when it shows it whole or there is none, or that it is
	## loading it.
	file_status : State, Pane -> [Loading, Said(Str)]
	file_status = |state, shown| {
		context = Model.context_of(state, shown)
		{ file, .. } = Model.file_pane(state, shown.id)
		match state.texts.find_first(|known| known.context == context and known.contents.path == file) {
			_ if file.is_empty() => Said("")
			Ok({ contents: { read: Binary({ size, .. }), .. }, .. }) => Said("A binary file of ${size_text(size)}.")
			Ok({ contents: { read: TooLarge, .. }, .. }) => Said("Too large to show.")
			Ok({ contents: { read: Unreadable(why), .. }, .. }) => Said("Can't read it: ${why}")
			Ok({ contents: { read: Text({ truncated: Bool.True, size, .. }), .. }, .. }) => Said("Its first ${size_text(Files.text_limit)} of ${size_text(size)}.")
			Ok({ contents: { read: Text(_), .. }, lines, .. }) if lines.len() == Model.lines_shown => Said("Its first ${Model.lines_shown.to_str()} lines.")
			Ok({ contents: { read: Text(_), .. }, .. }) => Said("")
			_ => Loading
		}
	}

	## How many of a file's lines the code view shows at most.
	lines_shown : U64
	lines_shown = 2000

	## A row of the code view, a file's or a diff's: a line under its old and
	## new numbers ("" for none), its text (`right`) and, in a split diff, the
	## old line beside it (`left`), each side's class saying whether it was
	## added, removed or neither, or a hunk's header; the composer of a
	## comment on the lines over it; or a comment of a thread on them.
	## Clicking a number picks the line it says of the file `path`
	## (`pick_line`).
	CodeRow : { key : Str, kind : [Code, Composer, Comment], path : Str, old : Str, new : Str, old_pick : Pick, new_pick : Pick, left : List(Highlight.Token), right : List(Highlight.Token), left_class : Str, right_class : Str, class : Str, note : Note }

	## Rows of the code view in chunks of `chunk_lines` lines, each with the
	## comments and composer after its lines, keyed by its first line's
	## place so a comment added leaves the others' keys. A chunk is drawn at
	## once (`eager`) when it is the first, or holds a comment, the composer
	## or the lines focused, which keys and links scroll to.
	CodeChunk : { key : Str, rows : List(CodeRow), eager : Bool }

	## How many lines a chunk of the code view holds.
	chunk_lines : U64
	chunk_lines = 25

	## A code view's rows in chunks (`CodeChunk`).
	code_chunks : List(CodeRow) -> List(CodeChunk)
	code_chunks = |rows| {
		walked = rows.fold(
			{ chunks: [], lines: 0.U64 },
			|{ chunks, lines }, row|
				match chunks.last() {
					Ok(last) if row.kind != Code or lines % Model.chunk_lines != 0 => { chunks: chunks.drop_last(1).append({ ..last, rows: last.rows.append(row) }), lines: if (row.kind == Code) lines + 1 else lines }
					_ => { chunks: chunks.append({ key: lines.to_str(), rows: [row], eager: lines == 0 }), lines: lines + 1 }
				},
		)
		walked.chunks.map(|chunk| { ..chunk, eager: chunk.eager or chunk.rows.any(|row| row.kind != Code or row.class.contains("focused")) })
	}

	## A line to comment on, on a side of a diff: none when `line` is 0.
	Pick : { side : Review.Side, line : U32 }

	## A comment as a row shows it: its thread's and its own id, who said it
	## and its state, and whether it is the thread's last, as a resolved
	## thread folded into one is, and whether its thread is focused.
	Note : { thread : Str, comment : Str, author : Str, state : Str, text : Str, last : Bool, resolved : Bool, draft : Bool, focused : Bool }

	## A blank row of the code view, which a row is made from.
	code_row : CodeRow
	code_row = { key: "", kind: Code, path: "", old: "", new: "", old_pick: { side: New, line: 0 }, new_pick: { side: New, line: 0 }, left: [], right: [], left_class: "", right_class: "", class: "", note: { thread: "", comment: "", author: "", state: "", text: "", last: Bool.False, resolved: Bool.False, draft: Bool.False, focused: Bool.False } }

	## The file a Files pane shows, as rows of the code view.
	file_code : State, Pane -> List(CodeRow)
	file_code = |state, shown| {
		context = Model.context_of(state, shown)
		{ file, .. } = Model.file_pane(state, shown.id)
		lines = state.texts.find_first(|known| known.context == context and known.contents.path == file).map_ok(|known| known.lines) ?? []
		Model.annotated(state, shown, lines.map_with_index(|tokens, index| { ..Model.code_row, key: (index + 1).to_str(), path: file, new: (index + 1).to_str(), new_pick: { side: New, line: (index + 1).to_u32_wrap() }, right: tokens }))
	}

	## The file a Files or Changes pane shows, and the scope of review.v1
	## its lines are in.
	viewed : State, Pane -> Try({ path : Str, scope : Review.Scope }, [NoFile])
	viewed = |state, shown|
		match (shown.widget, Model.git_pane(state, shown.id)) {
			("files", _) if !Model.file_pane(state, shown.id).file.is_empty() => Ok({ path: Model.file_pane(state, shown.id).file, scope: File })
			("changes", { file: Selected(path), scope: Uncommitted, .. }) => Ok({ path, scope: Uncommitted })
			("changes", { file: Selected(path), scope: AgainstBase, .. }) => Ok({ path, scope: AgainstBase })
			("changes", { file: Selected(path), scope: Commit(sha), .. }) => Ok({ path, scope: Commit(sha) })
			_ => Err(NoFile)
		}

	## The file `path` of a Review pane's scope, else the file a Files or
	## Changes pane shows.
	viewed_at : State, Pane, Str -> Try({ path : Str, scope : Review.Scope }, [NoFile])
	viewed_at = |state, shown, path| if (shown.widget == "review" and !path.is_empty()) Ok({ path, scope: Model.review_scope(state.review_desk.scope) }) else Model.viewed(state, shown)

	## The scope of review.v1 a diff of `scope` is in.
	review_scope : WorkspaceGit.Scope -> Review.Scope
	review_scope = |scope|
		match scope {
			Uncommitted => Uncommitted
			AgainstBase => AgainstBase
			Commit(sha) => Commit(sha)
		}

	## The code view's rows with the review's threads on their lines, each
	## after the line it ends on, its lines marked, and the composer after
	## the lines picked, which are marked as picked.
	annotated : State, Pane, List(CodeRow) -> List(CodeRow)
	annotated = |state, shown, rows|
		match Model.viewed(state, shown) {
			Err(NoFile) => rows
			Ok(file_viewed) => Model.annotated_on(state, shown, file_viewed, rows)
		}

	## The rows of the file or diff `path` in `scope`, annotated as
	## `annotated` says.
	annotated_on : State, Pane, { path : Str, scope : Review.Scope }, List(CodeRow) -> List(CodeRow)
	annotated_on = |state, shown, file_shown, rows| Model.annotate(Model.annotation(state, shown, file_shown), rows)

	## What annotates the rows of a file or diff: the review's threads shown
	## on it, the composer if it is on it (else closed), without its text,
	## and the thread focused, "" for none.
	Annotation : { threads : List(Review.Thread), composer : Composer, focused_thread : Str }

	## What annotates the rows of the file or diff `path` in `scope` a pane
	## shows.
	annotation : State, Pane, { path : Str, scope : Review.Scope } -> Annotation
	annotation = |state, shown, { path, scope }| {
		composer = state.composer
		threads = Model.review_of(state, Model.context_of(state, shown)).threads.keep_if(|thread| Review.shows(thread.anchor, path, scope) and !thread.outdated)
		composing_here = composer.pane == shown.id and composer.path == path and composer.scope == scope
		focused_thread =
			match state.sub_focus {
				ReviewThread(thread_id) if threads.any(|thread| thread.id == thread_id) => thread_id
				_ => ""
			}
		{ threads, composer: if (composing_here) { ..composer, text: "" } else Model.closed_composer, focused_thread }
	}

	## The rows with their annotation (`annotated`).
	annotate : Annotation, List(CodeRow) -> List(CodeRow)
	annotate = |{ threads, composer, focused_thread }, rows| {
		composing_here = composer.pane != ""
		on = |picks, side, start, end| picks.any(|picked| picked.side == side and picked.line >= start and picked.line <= end)
		composer_row = { ..Model.code_row, key: "composer", kind: Composer }
		notes = |thread| {
			last = thread.comments.len() - 1
			listed = if (thread.resolved) thread.comments.take_first(1) else thread.comments
			shown_notes = listed.map_with_index(
				|comment, index| {
					note = { thread: thread.id, comment: comment.id, author: if (comment.author == Me) "You" else "Agent", state: comment_state(comment.state), text: comment.text, last: index == last or thread.resolved, resolved: thread.resolved, draft: comment.state == Draft, focused: focused_thread == thread.id }
					if (composing_here and composer.editing == comment.id) composer_row else { ..Model.code_row, key: "${thread.id}/${comment.id}", kind: Comment, note }
				},
			)
			if (composing_here and composer.thread == thread.id) shown_notes.append(composer_row) else shown_notes
		}
		rows.join_map(
			|row| {
				picks = [row.old_pick, row.new_pick].keep_if(|picked| picked.line > 0)
				picked = composing_here and on(picks, composer.side, composer.start, composer.end)
				marked = threads.any(|thread| on(picks, thread.anchor.side, thread.anchor.start_line, thread.anchor.end_line))
				ending = threads.keep_if(|thread| on(picks, thread.anchor.side, thread.anchor.end_line, thread.anchor.end_line))
				opened = composing_here and composer.thread.is_empty() and composer.editing.is_empty() and on(picks, composer.side, composer.end, composer.end)
				class = Str.join_with([if (picked) "picked" else "", if (marked) "marked" else "", if (row.right_class == "hunk-header") "hunk" else ""].drop_if(Str.is_empty), " ")
				ending.join_map(notes).concat(if (opened) [composer_row] else []).prepend({ ..row, class })
			},
		)
	}

	## The review of a context as the daemon has it, with the requests on
	## their way applied.
	review_of : State, Context.Id -> Review.Snapshot
	review_of = |state, context| {
		stored = state.reviews.find_first(|known| known.context == context).map_ok(|known| known.review) ?? Review.empty
		state.reviewing.keep_if(|asked| Review.context(asked.request) == Context.to_str(context)).fold(stored, |review, asked| Review.applied(review, asked.request) ?? review)
	}

	## Picks a line of the file or diff a pane shows to comment on, which
	## opens the composer under it at once. With one line picked, a second
	## picks the lines from one to the other; the line picked again closes an
	## empty composer, and any other line starts again there, with what is
	## typed.
	pick_line : State, { pane_id : Str, path : Str, picked : Pick } -> State
	pick_line = |state, { pane_id, path: picked_path, picked }|
		match Model.viewed_at(state, Model.pane(state, pane_id), picked_path) {
			_ if picked.line == 0 => state
			Err(NoFile) => state
			Ok({ path, scope }) => {
				composer = state.composer
				same = composer.pane == pane_id and composer.path == path and composer.scope == scope and composer.side == picked.side and composer.thread.is_empty() and composer.editing.is_empty()
				one = composer.start == composer.end
				if same and one and composer.start != picked.line {
					Model.composing(state, { ..composer, start: U32.min(composer.start, picked.line), end: U32.max(composer.start, picked.line) })
				} else if same and one and composer.text.is_empty() {
					{ ..state, composer: Model.closed_composer }
				} else {
					Model.composing(state, { ..Model.closed_composer, pane: pane_id, path, scope, side: picked.side, start: picked.line, end: picked.line, text: if (same) composer.text else "" })
				}
			}
		}

	## The review composer while it is closed.
	closed_composer : Composer
	closed_composer = { pane: "", path: "", scope: File, side: New, start: 0, end: 0, thread: "", editing: "", text: "" }

	## Opens the composer, focused to type in at once, which scrolls it into
	## view.
	composing : State, Composer -> State
	composing = |state, composer| { ..state, composer, jump: { serial: state.jump.serial + 1, panel: "comment", replace: "", push: "" } }

	## Opens the composer to reply to a thread, or to edit a draft of it, in
	## the pane showing it.
	compose : State, { pane_id : Str, thread : Str, editing : Str } -> State
	compose = |state, { pane_id, thread, editing }| {
		threads = Model.review_of(state, Model.context_of(state, Model.pane(state, pane_id))).threads
		match Model.viewed_at(state, Model.pane(state, pane_id), threads.find_first(|shown| shown.id == thread).map_ok(|shown| shown.anchor.path) ?? "") {
			Ok({ path, scope }) => {
				text = threads.join_map(|shown| shown.comments).find_first(|comment| comment.id == editing).map_ok(|comment| comment.text) ?? ""
				Model.composing(state, { ..Model.closed_composer, pane: pane_id, path, scope, thread: if (editing.is_empty()) thread else "", editing, text })
			}
			Err(NoFile) => state
		}
	}

	## The lines picked of the file or diff the composer is on, as they read.
	quoted : State, Pane, Composer -> Str
	quoted = |state, shown, { path, scope, side, start, end, .. }| {
		context = Model.context_of(state, shown)
		on_side = |line| if (side == Old) line.old_line else line.new_line
		diff = |git_scope| (state.git_hunks.find_first(|known| known.context == context and known.scope == git_scope and known.path == path).map_ok(|known| known.hunks) ?? []).join_map(|hunk| hunk.lines).keep_if(|line| on_side(line) >= start and on_side(line) <= end and (side == New or line.kind == Removed)).map(|line| line.text)
		lines =
			match scope {
				File => (state.texts.find_first(|known| known.context == context and known.contents.path == path).map_ok(|known| known.lines) ?? []).map(|tokens| Str.join_with(tokens.map(|token| token.text), "")).sublist({ start: start.to_u64() - 1, len: (end - start + 1).to_u64() })
				Uncommitted => diff(Uncommitted)
				AgainstBase => diff(AgainstBase)
				Commit(sha) => diff(Commit(sha))
			}
		Str.join_with(lines, "\n")
	}

	## Sends the comment the composer holds, shown at once as a draft, and
	## closes it.
	submit_comment : State -> State
	submit_comment = |state| {
		composer = state.composer
		shown = Model.pane(state, composer.pane)
		context = Context.to_str(Model.context_of(state, shown))
		text = composer.text.trim()
		anchor = { path: composer.path, scope: composer.scope, side: composer.side, start_line: composer.start, end_line: composer.end, quote: Model.quoted(state, shown, composer) }
		request =
			if !composer.editing.is_empty() {
				EditComment({ context, comment_id: composer.editing, text })
			} else if !composer.thread.is_empty() {
				AddComment({ context, place: Thread(composer.thread), author: Me, text })
			} else {
				AddComment({ context, place: Lines(anchor), author: Me, text })
			}
		if (text.is_empty()) state else Model.ask_review({ ..state, composer: Model.closed_composer }, request)
	}

	## The ticket a Ticket pane shows, "" for none.
	ticket_of : State, Str -> Str
	ticket_of = |state, pane_id|
		match Model.context_of(state, Model.pane(state, pane_id)) {
			Ticket(ticket_id) => ticket_id
			_ => ""
		}

	## Changes the filter of a Tickets pane's list.
	filter_tickets : State, Str, (Tickets.Filter -> Tickets.Filter) -> State
	filter_tickets = |state, pane_id, change| { ..state, tickets: TicketDesk.with_view(state.tickets, pane_id, |view| { ..view, filter: change(view.filter) }) }

	## Shows a scope's tickets in Board panes, as lists.
	pick_scope : State, TicketDesk.Scope -> State
	pick_scope = |state, scope| { ..state, tickets: { ..state.tickets, scope, boards: state.tickets.boards.map(|board| { ..board, opened: Bool.False }) } }

	## The Board pane keys act on: the one focused, else one on screen while
	## no pane, or a Scopes or Properties pane, is focused; "" for none.
	board_in_reach : State -> Str
	board_in_reach = |state| {
		focused_widget = Model.pane(state, state.focused_pane).widget
		if (focused_widget == "board")
			state.focused_pane
		else if (["", "ticket-scopes", "ticket-properties"].contains(focused_widget))
			Model.panes(state).find_first(|shown| shown.widget == "board" and Model.pane_visible(state, shown.id)).map_ok(|shown| shown.id) ?? ""
		else
			""
	}

	## The ticket under the cursor, "" for none.
	ticket_under_cursor : State -> Str
	ticket_under_cursor = |state|
		match Model.focused(state, [Ticket]) {
			Ticket(ticket_id) => ticket_id
			_ => ""
		}

	## A Board pane's tickets, in the order it shows them.
	board_order : State, Str -> List(Str)
	board_order = |state, pane_id| TicketDesk.groups(state.tickets, pane_id, Model.board_scope(state, pane_id), Model.board_layout(state, pane_id)).join_map(|group| group.tickets.map(|ticket| ticket.id))

	## Which tickets a Board pane shows, as its `scope` option names them
	## (`TicketDesk.pane_scope`).
	board_scope : State, Str -> TicketDesk.Scope
	board_scope = |state, pane_id| TicketDesk.pane_scope(state.tickets, Model.option(Model.pane(state, pane_id), "scope"))

	## Whether a Board pane lists its tickets or lays them out as a board,
	## as its option says.
	board_layout : State, Str -> [List, Board]
	board_layout = |state, pane_id| if (Model.option(Model.pane(state, pane_id), "layout") == "Board") Board else List

	## Where the ticket under the cursor is among a Board pane's, as "2 / 5".
	ticket_place : State, Str -> Str
	ticket_place = |state, pane_id| {
		order = Model.board_order(state, pane_id)
		order.find_first_index(|ticket_id| ticket_id == Model.ticket_under_cursor(state)).map_ok(|index| "${(index + 1).to_str()} / ${order.len().to_str()}") ?? ""
	}

	## Moves the cursor of the Board in reach to the ticket after or before
	## it, or to the first if it is on none of them.
	step_ticket : State, [Next, Previous] -> State
	step_ticket = |state, way| {
		order = Model.board_order(state, Model.board_in_reach(state))
		target =
			match (order.find_first_index(|ticket_id| ticket_id == Model.ticket_under_cursor(state)), way) {
				(Ok(index), Next) => order.get(index + 1)
				(Ok(index), Previous) => if (index == 0) Err(OutOfBounds) else order.get(index - 1)
				(Err(_), _) => order.first()
			}
		target.map_ok(|ticket_id| Model.focus_on(state, Ticket(ticket_id))) ?? state
	}

	## Opens a ticket in a Board pane, in place of its list, the cursor on it.
	open_in_board : State, { pane_id : Str, ticket_id : Str } -> State
	open_in_board = |state, { pane_id, ticket_id }| { ..Model.focus_on(state, Ticket(ticket_id)), tickets: TicketDesk.with_board(state.tickets, pane_id, |board| { ..board, opened: Bool.True }) }

	## The tickets a command acts on: those selected in the Board in reach,
	## else the one under the cursor.
	tickets_acted_on : State -> List(Tickets.Summary)
	tickets_acted_on = |state| {
		selected = TicketDesk.board(state.tickets, Model.board_in_reach(state)).selected
		ids = if (selected.is_empty()) [Model.ticket_under_cursor(state)] else selected
		listed = TicketDesk.listing_shown(state.tickets).tickets
		ids.keep_oks(|ticket_id| listed.find_first(|ticket| ticket.id == ticket_id))
	}

	## Selects the ticket under the cursor in the Board in reach, or no
	## longer; or, `Clear`, selects none.
	select_ticket : State, [Toggle, Clear] -> State
	select_ticket = |state, how| {
		ticket_id = Model.ticket_under_cursor(state)
		toggled = |selected| if (selected.contains(ticket_id)) selected.drop_if(|kept| kept == ticket_id) else selected.append(ticket_id)
		{ ..state, tickets: TicketDesk.with_board(state.tickets, Model.board_in_reach(state), |board| { ..board, selected: if (how == Clear or ticket_id.is_empty()) (if (how == Clear) [] else board.selected) else toggled(board.selected) }) }
	}

	## Moves the tickets acted on to a status, each to its own source's of
	## the same id or kind (`TicketDesk.status_for`), at once.
	set_statuses : State, Tickets.Status -> State
	set_statuses = |state, status| Model.ask_tickets_all(state, Model.tickets_acted_on(state).keep_oks(|ticket| TicketDesk.status_for(state.tickets, ticket, status).map_ok(|status_id| SetStatus({ ticket_id: ticket.id, status_id }))))

	## Assigns the tickets acted on to a person too, or no longer, at once.
	assign_all : State, Str, Bool -> State
	assign_all = |state, person_id, assigned| {
		assigned_ids = |ticket| ticket.assignees.map(|person| person.id).drop_if(|id| id == person_id).concat(if (assigned) [person_id] else [])
		Model.ask_tickets_all(state, Model.tickets_acted_on(state).map(|ticket| SetAssignees({ ticket_id: ticket.id, person_ids: assigned_ids(ticket) })))
	}

	## Sends tickets.v1 requests, each shown at once: the first now, the
	## rest each once the daemon answers the one before (`send_waiting`).
	ask_tickets_all : State, List(Tickets.Request) -> State
	ask_tickets_all = |state, requests|
		match requests {
			[] => state
			[first, .. as rest] => { ..Model.ask_tickets(state, first), tickets: { ..Model.ask_tickets(state, first).tickets, waiting: state.tickets.waiting.concat(rest) } }
		}

	## The workspaces.v1 project a ticket source's tickets are worked in, as
	## shown, "" for none.
	repo_of : State, Str -> Str
	repo_of = |state, source_id| TicketDesk.listing_shown(state.tickets).sources.find_first(|source| source.id == source_id).map_ok(|source| source.repo ?? "") ?? ""

	## Sends the first request waiting.
	send_waiting : State -> State
	send_waiting = |state|
		match state.tickets.waiting {
			[first, .. as rest] => Model.ask_tickets({ ..state, tickets: { ..state.tickets, waiting: rest } }, first)
			[] => state
		}

	## Saves the filter of the Board in reach as a view named for what it
	## keeps, shows that view, and clears the Board's own filter.
	save_view : State, Str -> State
	save_view = |state, pane_id| {
		filter = TicketDesk.board_filter(state.tickets, pane_id, Model.board_scope(state, pane_id))
		name = TicketDesk.described(state.tickets, filter)
		saved = state.tickets.saved.drop_if(|kept| kept.name == name).append({ name, filter })
		cleared = TicketDesk.with_board({ ..state.tickets, saved, scope: Saved(name) }, pane_id, |board| { ..board, filter: TicketDesk.everything })
		{ ..state, tickets: cleared }
	}

	## Forgets a view saved, showing every ticket if it was shown.
	forget_view : State, Str -> State
	forget_view = |state, name| { ..state, tickets: { ..state.tickets, saved: state.tickets.saved.drop_if(|kept| kept.name == name), scope: if (state.tickets.scope == Saved(name)) All else state.tickets.scope } }

	## The views this browser kept, as JSON.
	restore_views : State, Str -> State
	restore_views = |state, text| {
		decoded : Try(List(TicketDesk.SavedView), _)
		decoded = Json.parse(text)
		{ ..state, tickets: { ..state.tickets, saved: decoded ?? [] } }
	}

	## Focuses the search of the Board in reach.
	search_board : State -> State
	search_board = |state| { ..state, jump: { serial: state.jump.serial + 1, panel: "search-${Model.board_in_reach(state)}", replace: "", push: "" } }

	## Holds a ticket's card, or moves it over a group of the Board, by the
	## group's key ("" for none), or lets it go.
	drag_card : State, [Hold(Str), Over(Str), Let] -> State
	drag_card = |state, how| {
		dragged = state.tickets.dragged
		moved =
			match how {
				Hold(ticket_id) => { ticket: ticket_id, moved: Bool.False, over: "" }
				Over(key) if !dragged.ticket.is_empty() => { ..dragged, moved: Bool.True, over: key }
				Over(_) => dragged
				Let => { ticket: "", moved: Bool.False, over: "" }
			}
		if (moved == dragged) state else { ..state, tickets: { ..state.tickets, dragged: moved } }
	}

	## Drops the card held on the group under it: the ticket takes the
	## group's status, or its source's first of the group's kind, at once.
	drop_card : State, Str -> State
	drop_card = |state, pane_id| {
		{ ticket: ticket_id, over, .. } = state.tickets.dragged
		let_go = Model.drag_card(state, Let)
		group = TicketDesk.groups(state.tickets, pane_id, Model.board_scope(state, pane_id), Model.board_layout(state, pane_id)).find_first(|shown| shown.key == over)
		ticket = TicketDesk.listing_shown(state.tickets).tickets.find_first(|shown| shown.id == ticket_id)
		match (group, ticket) {
			# A list by host has no status to take.
			(Ok(into), Ok(moved)) if !into.tickets.contains(moved) and !over.starts_with("host:") =>
				match TicketDesk.status_for(state.tickets, moved, { id: over.drop_prefix("status:"), name: into.title, kind: into.kind }) {
					Ok(status_id) => Model.ask_tickets(let_go, SetStatus({ ticket_id, status_id }))
					Err(_) => let_go
				}
			_ => let_go
		}
	}

	## Shows a Board pane's list again in place of the ticket it opened.
	back_to_list : State, Str -> State
	back_to_list = |state, pane_id| { ..state, tickets: TicketDesk.with_board(state.tickets, pane_id, |board| { ..board, opened: Bool.False }) }

	## Changes the filter of a Board pane, over its scope's.
	filter_board : State, Str, (Tickets.Filter -> Tickets.Filter) -> State
	filter_board = |state, pane_id, change| { ..state, tickets: TicketDesk.with_board(state.tickets, pane_id, |board| { ..board, filter: change(board.filter) }) }

	## Sends a review.v1 request, shown at once by applying it to the review
	## the UI has (`review_of`) until the daemon answers.
	ask_review : State, Review.Request -> State
	ask_review = |state, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, call_outbox: { serial, key: "review.v1", text: Json.to_str({ capability: "review.v1", request }) }, reviewing: state.reviewing.append({ serial, request, accepted: 0 }), notice: "" }
	}

	## Takes the daemon's answer to a review.v1 request: accepted, it holds
	## until the poll it asks for shows it; refused, it is undone, with why.
	reviewed : State, U64, Str -> State
	reviewed = |state, serial, text| {
		answered : Try(Protocol.Answer(Review.Response), _)
		answered = Json.parse(text)
		match answered {
			Ok(Ok(_)) => Model.poll({ ..state, reviewing: state.reviewing.map(|asked| if (asked.serial == serial) { ..asked, accepted: state.poll.serial + 1 } else asked) })
			Ok(Err({ message, .. })) => { ..state, reviewing: state.reviewing.drop_if(|asked| asked.serial == serial), notice: message }
			Err(_) => { ..state, reviewing: state.reviewing.drop_if(|asked| asked.serial == serial), notice: "The daemon did not answer." }
		}
	}

	## Sends a schedules.v1 request, shown at once (`ScheduleDesk`) until the
	## daemon answers.
	ask_schedules : State, Schedules.Request -> State
	ask_schedules = |state, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, call_outbox: { serial, key: "schedules.v1", text: Json.to_str({ capability: "schedules.v1", request }) }, schedules: ScheduleDesk.asking(state.schedules, serial, request), notice: "" }
	}

	## Takes the daemon's answer to a schedules.v1 request: accepted, it
	## holds until the poll it asks for shows it; refused, it is undone, with
	## why.
	schedules_answered : State, U64, Str -> State
	schedules_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Schedules.Response), _)
		answered = Json.parse(text)
		undone = |reason| { ..state, schedules: ScheduleDesk.answered(state.schedules, serial, Refused), notice: reason }
		match answered {
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Ok(_)) => Model.poll({ ..state, schedules: ScheduleDesk.answered(state.schedules, serial, Accepted(state.poll.serial + 1)) })
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## Sends a hosts.v1 request, shown at once (`HostDesk`) until the daemon
	## answers.
	ask_hosts : State, Hosts.Request -> State
	ask_hosts = |state, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, call_outbox: { serial, key: "hosts.v1", text: Json.to_str({ capability: "hosts.v1", request }) }, hosts: HostDesk.asking(state.hosts, serial, request), notice: "" }
	}

	## Takes the daemon's answer to a hosts.v1 request: accepted, it holds
	## until the poll it asks for shows it; refused, it is undone, with why.
	hosts_answered : State, U64, Str -> State
	hosts_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Hosts.Response), _)
		answered = Json.parse(text)
		undone = |reason| { ..state, hosts: HostDesk.answered(state.hosts, serial, Refused), notice: reason }
		match answered {
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Ok(_)) => Model.poll({ ..state, hosts: HostDesk.answered(state.hosts, serial, Accepted(state.poll.serial + 1)) })
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## Sets or clears a limit, shown at once (`LimitDesk`) until the daemon
	## answers: the slider of `scope` moved to `text` percent, 0 for none.
	set_limit : State, Limits.Scope, Str -> State
	set_limit = |state, scope, text|
		match LimitDesk.request_of(scope, text) {
			Ok(request) => {
				serial = state.call_outbox.serial + 1
				{ ..state, call_outbox: { serial, key: "limits.v1", text: Json.to_str({ capability: "limits.v1", request }) }, limits: LimitDesk.asking(state.limits, serial, request), notice: "" }
			}
			Err(NotANumber) => state
		}

	## Takes the daemon's answer to a limits.v1 request: accepted, it holds
	## until the poll it asks for shows it; refused, it is undone, with why.
	limits_answered : State, U64, Str -> State
	limits_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Limits.Response), _)
		answered = Json.parse(text)
		undone = |reason| { ..state, limits: LimitDesk.answered(state.limits, serial, Refused), notice: reason }
		match answered {
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Ok(Accepted)) => Model.poll({ ..state, limits: LimitDesk.answered(state.limits, serial, Accepted(state.poll.serial + 1)) })
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## Sends a people.v1 request, shown at once until the daemon answers.
	ask_people : State, People.Request -> State
	ask_people = |state, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, call_outbox: { serial, key: "people.v1", text: Json.to_str({ capability: "people.v1", request }) }, people: PeopleDesk.asking(state.people, serial, request), notice: "" }
	}

	## How a version of liton is shown and compared: its version, and the
	## commit it was built from, if known.
	version_text : Manifest.Version -> Str
	version_text = |{ version, commit }| if (commit.is_empty()) version else "${version} (${commit})"

	## Notes the version of liton the daemon serves: the first told is the
	## one this page runs.
	served : State, Try(Manifest.Version, [Missing]) -> State
	served = |state, told|
		match told {
			Err(Missing) => state
			Ok(version) => {
				text = Model.version_text(version)
				{ ..state, version: { running: if (state.version.running.is_empty()) text else state.version.running, served: text } }
			}
		}

	## Whether the daemon serves another liton than this page runs, as after
	## an upgrade while it was open.
	outdated : State -> Bool
	outdated = |state| !state.version.running.is_empty() and !state.version.served.is_empty() and state.version.running != state.version.served

	## Reloads the page, to run the liton the daemon serves.
	reload : State -> State
	reload = |state| { ..state, reloads: state.reloads + 1 }

	## Notes the message shown, keeping the last five for a report.
	noted : State -> State
	noted = |state| if (state.notice.is_empty() or state.shown_notices.last() == Ok(state.notice)) state else { ..state, shown_notices: state.shown_notices.append(state.notice).take_last(5) }

	## Where the person is, for a report: Settings, or the surface shown and
	## the pane focused.
	whereabouts : State -> Str
	whereabouts = |state| {
		focused_widget = Model.panes(state).find_first(|shown| shown.id == state.focused_pane).map_ok(|shown| ", pane ${shown.widget}") ?? ""
		if (state.show_settings) "Settings" else "${state.surface}${focused_widget}"
	}

	## Whether Report a problem is offered: while the daemon offers
	## tickets.v1, or isn't known yet, as when its manifest went unread.
	reportable : State -> Bool
	reportable = |state| state.daemon.id.is_empty() or state.capabilities.contains(Capability.tickets_v1)

	## Opens Report a problem, with the context the UI knows attached.
	open_report : State -> State
	open_report = |state0| {
		state = Model.noted(state0)
		{ ..state, report: ReportDesk.opened({ version: state.version.running, place: Model.whereabouts(state), errors: state.shown_notices }), menu: "" }
	}

	## Changes the report being written.
	with_report : State, (ReportDesk.Report -> ReportDesk.Report) -> State
	with_report = |state, change| { ..state, report: change(state.report) }

	## Sends the report written, shown as sending at once, or says why it
	## can't be.
	send_report : State -> State
	send_report = |state| {
		report = state.report
		match ReportDesk.request(report, TicketDesk.listing_shown(state.tickets).sources, state.report_project) {
			Err(why) => { ..state, report: { ..report, failed: why } }
			Ok(request) => {
				serial = state.call_outbox.serial + 1
				{ ..state, call_outbox: { serial, key: "report", text: Json.to_str({ capability: "tickets.v1", request }) }, report: { ..report, serial, sending: Bool.True, failed: "" } }
			}
		}
	}

	## Takes the daemon's answer to a report: the ticket it filed, or why it
	## didn't, the report kept to send again.
	report_answered : State, U64, Str -> State
	report_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Tickets.Response), _)
		answered = Json.parse(text)
		report = { ..state.report, sending: Bool.False }
		if serial != state.report.serial {
			state
		} else {
			match answered {
				Ok(Ok(Created(filed))) => { ..state, report: { ..report, filed: Ok(filed) } }
				Ok(Err({ message, .. })) => { ..state, report: { ..report, failed: message } }
				_ => { ..state, report: { ..report, failed: "The daemon did not answer." } }
			}
		}
	}

	## Shows the ticket a report filed, on the deck's Feedback surface if it
	## has one.
	open_filed : State -> State
	open_filed = |state|
		match state.report.filed {
			Err(Missing) => state
			Ok({ id, .. }) => {
				closed = { ..(if (state.show_settings) Model.toggle_settings(state) else state), report: ReportDesk.closed }
				shown =
					match closed.deck.find_first_index(|surface| surface.name == ReportDesk.project) {
						Ok(index) => Model.show_surface(closed, index)
						Err(_) => closed
					}
				Model.open(shown, Ticket(id))
			}
		}

	## Sends the invite Settings' People writes, or says why it can't.
	invite : State -> State
	invite = |state| {
		desk = state.people
		match PeopleDesk.request_of(desk.form) {
			Err(why) => { ..state, people: { ..desk, form: { ..desk.form, failed: why } } }
			Ok(request) => Model.ask_people({ ..state, people: { ..desk, form: PeopleDesk.blank, link: "" }, copied: if (state.copied == "invite-link") "" else state.copied }, request)
		}
	}

	## Opens the form that adds an agent, its workspace and agent the first
	## listed, or the page of the agent `person`.
	open_agent : State, Str -> State
	open_agent = |state, person| {
		desk = state.people
		workspace = state.workspaces.workspaces.first().map_ok(|listed| listed.id) ?? ""
		fresh = { ..PeopleDesk.no_agent, open: Bool.True, answers: { ..PeopleDesk.no_agent.answers, workspace, agent: Model.agent_kinds(state, workspace).first() ?? "" } }
		{ ..state, people: { ..desk, agent: if (person == "") fresh else PeopleDesk.agent_page(desk, person) } }
	}

	## The agent form with its workspace picked, and the first agent its
	## provider starts.

	## The agent form, while it adds an agent, with its workspace and agent
	## the first listed where it has none listed yet: the listings may
	## arrive after the form opens, and a dropdown only says what it shows.
	agent_defaults : State -> State
	agent_defaults = |state| {
		form = state.people.agent
		if !form.open or form.person != "" {
			state
		} else {
			listed = state.workspaces.workspaces.map(|workspace| workspace.id)
			workspace = if (listed.contains(form.answers.workspace)) form.answers.workspace else listed.first() ?? ""
			kinds = Model.agent_kinds(state, workspace)
			agent = if (kinds.contains(form.answers.agent)) form.answers.agent else kinds.first() ?? ""
			model = if (agent == form.answers.agent) form.answers.model else ""
			if (workspace == form.answers.workspace and agent == form.answers.agent) state else { ..state, people: { ..state.people, agent: { ..form, answers: { ..form.answers, workspace, agent, model } } } }
		}
	}
	pick_agent_workspace : State, Str -> State
	pick_agent_workspace = |state, workspace| {
		form = state.people.agent
		{ ..state, people: { ..state.people, agent: { ..form, answers: { ..form.answers, workspace, agent: Model.agent_kinds(state, workspace).first() ?? "", model: "" } } } }
	}

	## Whether the workspaces are listed and there are none: an agent has
	## nothing to answer from until a folder is opened as one.
	no_workspaces : State -> Bool
	no_workspaces = |state| state.cursors.any(|known| known.capability == "workspaces.v1") and state.workspaces.workspaces.is_empty()

	## Asks the daemon to open the agent form's folder as a workspace, or
	## says why it can't.
	open_folder : State -> State
	open_folder = |state| {
		form = state.people.agent
		folder = form.folder.trim()
		if folder.is_empty() {
			{ ..state, people: { ..state.people, agent: { ..form, failed: "Name the folder on the box to open." } } }
		} else {
			serial = state.call_outbox.serial + 1
			call : { capability : Str, request : Workspaces.Request }
			call = { capability: "workspaces.v1", request: OpenProject({ directory: folder }) }
			{ ..state, call_outbox: { serial, key: "open-folder", text: Json.to_str(call) }, people: { ..state.people, agent: { ..form, opening: serial, failed: "" } } }
		}
	}

	## Takes the answer to `open_folder`: opened, the next poll lists the
	## workspace, which the form then picks; refused, why.
	folder_answered : State, U64, Str -> State
	folder_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Workspaces.Response), _)
		answered = Json.parse(text)
		form = state.people.agent
		done = |failed| { ..state, people: { ..state.people, agent: { ..form, opening: 0, failed } } }
		if serial != form.opening {
			state
		} else {
			match answered {
				Ok(Ok(Created(_))) => Model.poll({ ..state, people: { ..state.people, agent: { ..form, opening: 0, failed: "", folder: "" } } })
				Ok(Ok(Rejected(reason))) => done(reason)
				Ok(Err({ message, .. })) => done(message)
				_ => done("The daemon did not answer.")
			}
		}
	}

	## Sends the agent form, adding the agent or saving its page, or says why
	## it can't. Sent, the form closes and the agent shows as asked at once.
	submit_agent : State -> State
	submit_agent = |state| {
		desk = state.people
		match PeopleDesk.agent_request(desk.agent) {
			Err(why) => { ..state, people: { ..desk, agent: { ..desk.agent, failed: why } } }
			Ok(request) => Model.ask_people({ ..state, people: { ..desk, agent: PeopleDesk.no_agent } }, request)
		}
	}

	## Takes the daemon's answer to a people.v1 request: an invite made
	## shows the link that redeems it; refused, a request is undone, with why.
	people_answered : State, U64, Str -> State
	people_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(People.Response), _)
		answered = Json.parse(text)
		undone = |reason| { ..state, people: PeopleDesk.answered(state.people, serial, Refused(reason)), notice: reason }
		accepted = |desk| Model.poll({ ..state, people: PeopleDesk.answered(desk, serial, Accepted(state.poll.serial + 1)) })
		match answered {
			Ok(Ok(Invited({ secret, .. }))) => accepted({ ..state.people, link: "${state.people.address}${state.people.page}#invite=${secret}" })
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Ok(_)) => accepted(state.people)
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## Asks the providers for their accounts' usage again, shown as
	## refreshing until the daemon answers.
	refresh_usage : State -> State
	refresh_usage = |state| {
		serial = state.call_outbox.serial + 1
		request : Usage.Request
		request = Refresh
		{ ..state, call_outbox: { serial, key: "usage.v1", text: Json.to_str({ capability: "usage.v1", request }) }, limits: { ..state.limits, refreshing: serial } }
	}

	## Takes the daemon's answer to a Refresh: the next poll shows the
	## reports.
	usage_answered : State, U64, Str -> State
	usage_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Usage.Response), _)
		answered = Json.parse(text)
		done = { ..state, limits: { ..state.limits, refreshing: if (state.limits.refreshing == serial) 0 else state.limits.refreshing } }
		match answered {
			Ok(Ok(Accepted)) => Model.poll(done)
			Ok(Err({ message, .. })) => { ..done, notice: message }
			Err(_) => { ..done, notice: "The daemon did not answer." }
		}
	}

	## Whether a session's agent makes room in its context when sent
	## `/compact`, as Claude's and Codex's do.
	compacts : Chat.Session -> Bool
	compacts = |shown_session| ["claude", "codex"].contains(shown_session.agent)

	## Sends `/compact` to the session a chat pane shows, shown as sent at
	## once, and closes its menu.
	compact : State, Str -> State
	compact = |state, pane_id| {
		session_id = Model.session_of(state, Model.pane(state, pane_id))
		if (session_id.is_empty()) state else { ..Model.send(state, SendMessage({ session_id, text: "/compact", while_running: Err(Missing), attachments: Err(Missing) })), menu: "" }
	}

	## Opens the form to start an agent of the same kind as the session a
	## chat pane shows, in its workspace, to start fresh.
	start_fresh : State, Str -> State
	start_fresh = |state, pane_id| {
		shown_session = Model.session(state, Model.session_of(state, Model.pane(state, pane_id)))
		opened = Model.navigator_form({ ..state, menu: "" }, shown_session.id)
		if (opened.form.kind == Agent and Model.agent_kinds(opened, opened.form.place).contains(shown_session.agent)) { ..opened, form: { ..opened.form, agent: shown_session.agent } } else opened
	}

	## How near the session a chat pane shows is to its limits: its context
	## (`Context`), or else its account's week (`Week`), the first Over, or
	## else Near; `Clear` while neither is.
	limit_of_pane : State, Str -> [Context(Limits.SessionStatus), Week(Limits.WeekStatus), Clear]
	limit_of_pane = |state, pane_id| {
		shown_session = Model.session(state, Model.session_of(state, Model.pane(state, pane_id)))
		context = LimitDesk.session(state.limits, shown_session.id)
		week = LimitDesk.week_of(state.limits, shown_session.provider, shown_session.agent)
		match (context, week) {
			(Ok(row), _) if row.state == Over => Context(row)
			(_, Ok(row)) if row.state == Over => Week(row)
			(Ok(row), _) if row.state == Near => Context(row)
			(_, Ok(row)) if row.state == Near => Week(row)
			_ => Clear
		}
	}

	## Sends a connections.v1 request to `provider`, shown at once
	## (`ConnectionDesk`) until the daemon answers.
	ask_connections : State, Str, Connections.Request -> State
	ask_connections = |state, provider, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, call_outbox: { serial, key: "connections.v1", text: Json.to_str({ capability: "connections.v1", provider, request }) }, connections: ConnectionDesk.asking(state.connections, serial, provider, request), notice: "" }
	}

	## Takes the daemon's answer to a connections.v1 request: accepted, it
	## holds until a poll shows it done; refused, it is undone, with why.
	connections_answered : State, U64, Str -> State
	connections_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Connections.Response), _)
		answered = Json.parse(text)
		undone = |reason| { ..state, connections: ConnectionDesk.answered(state.connections, serial, Refused), notice: reason }
		match answered {
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Ok(_)) => Model.poll({ ..state, connections: ConnectionDesk.answered(state.connections, serial, Accepted(state.poll.serial + 1)) })
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## Settings' Connections changed by `change`: the removal it asks to
	## confirm, or its dialog.
	with_connections : State, (ConnectionDesk.State -> ConnectionDesk.State) -> State
	with_connections = |state, change| { ..state, connections: change(state.connections) }

	## Opens the dialog adding a server to `provider`, from the known server
	## `known` ("" for one typed).
	add_connection : State, Str, Str -> State
	add_connection = |state, provider, known| Model.with_connections(state, |desk| { ..desk, adder: ConnectionDesk.add(provider, known), removing: "" })

	## Sends what the dialog holds, shown at once, and closes it; or says
	## why it can't.
	save_connection : State -> State
	save_connection = |state| {
		adder = state.connections.adder
		match ConnectionDesk.request_of(adder, ConnectionDesk.shown(state.connections)) {
			Err(reason) => Model.with_connections(state, |desk| { ..desk, adder: { ..desk.adder, failed: reason } })
			Ok(request) => Model.ask_connections(Model.with_connections(state, |desk| { ..desk, adder: ConnectionDesk.closed }), adder.provider, request)
		}
	}

	## Asks to confirm removing the server `key`, or, `sure`, removes it,
	## gone at once.
	remove_connection : State, Str, Bool -> State
	remove_connection = |state, key, sure|
		match ConnectionDesk.shown(state.connections).find_first(|kept| ConnectionDesk.key(kept) == key) {
			Ok(kept) if sure => Model.ask_connections(state, kept.provider, Remove({ name: kept.name }))
			Ok(_) => Model.with_connections(state, |desk| { ..desk, removing: key })
			Err(_) => state
		}

	## Forgets the sign-in of the server `key`, shown at once.
	sign_out_connection : State, Str -> State
	sign_out_connection = |state, key|
		match ConnectionDesk.shown(state.connections).find_first(|kept| ConnectionDesk.key(kept) == key) {
			Ok(kept) => Model.ask_connections(state, kept.provider, SignOut({ name: kept.name }))
			Err(_) => state
		}

	## Notes that the sign-in of the server `key` opened in another tab,
	## shown as signing in until a poll shows it connected.
	signing_in_connection : State, Str -> State
	signing_in_connection = |state, key| Model.with_connections(state, |desk| { ..desk, signing_in: desk.signing_in.drop_if(|kept| kept == key).append(key) })

	## Asks the states of the servers of `provider` again at once.
	refresh_connections : State, Str -> State
	refresh_connections = |state, provider| Model.ask_connections(state, provider, Refresh)

	## Settings' Hosts changed by `change`: its menu, the removal it asks
	## to confirm, or its dialog.
	with_hosts : State, (HostDesk.State -> HostDesk.State) -> State
	with_hosts = |state, change| { ..state, hosts: change(state.hosts) }

	## Sends what the host dialog holds, shown at once, and closes it; or
	## says why it can't.
	save_host : State -> State
	save_host = |state| {
		editor = state.hosts.editor
		match HostDesk.request_of(editor, HostDesk.shown(state.hosts)) {
			Err(reason) => Model.with_hosts(state, |desk| { ..desk, editor: { ..desk.editor, failed: reason } })
			Ok(request) => Model.ask_hosts(Model.with_hosts(state, |desk| { ..desk, editor: HostDesk.closed }), request)
		}
	}

	## Opens the host dialog on a new host, or on the host `name` to change.
	edit_host : State, Str -> State
	edit_host = |state, name|
		Model.with_hosts(
			state,
			|desk| {
				editor = if (name.is_empty()) { ..HostDesk.closed, open: Bool.True } else HostDesk.shown(desk).find_first(|host| host.name == name).map_ok(HostDesk.edit) ?? HostDesk.closed
				{ ..desk, editor, removing: "" }
			},
		)

	## The host dialog changed by `change`.
	with_host_editor : State, (HostDesk.Editor -> HostDesk.Editor) -> State
	with_host_editor = |state, change| Model.with_hosts(state, |desk| { ..desk, editor: change(desk.editor) })

	## Switches the host `name` off, or on again, shown at once.
	switch_host : State, Str -> State
	switch_host = |state, name|
		match HostDesk.shown(state.hosts).find_first(|host| host.name == name) {
			Ok(host) => Model.ask_hosts(state, SetEnabled({ name, enabled: !host.enabled }))
			Err(_) => state
		}

	## Asks to confirm removing the host `name`, or, `sure`, removes
	## it, gone at once.
	remove_host : State, Str, Bool -> State
	remove_host = |state, name, sure| if (sure) Model.ask_hosts(state, RemoveHost({ name: name })) else Model.with_hosts(state, |desk| { ..desk, removing: name })

	## The host that offers what `provider` names, while items come from
	## more than one place, the daemon's own providers counting as one: ""
	## when they don't, or for the daemon's own (`HostDesk.host_of`).
	host_badge : State, Str -> Str
	host_badge = |state, provider| {
		known = state.hosts.listed.keep_if(|host| host.enabled)
		places = state.providers.keep_if(|listed| listed.capabilities.contains(Capability.chat_v1) or listed.capabilities.contains(Capability.workspaces_v1)).map(|listed| HostDesk.host_of(known, listed.id)).fold([], |found, origin| if (found.contains(origin)) found else found.append(origin))
		if (places.len() > 1) HostDesk.host_of(known, provider) else ""
	}

	## Opens a schedule in place, showing its runs and actions, or closes it.
	open_schedule : State, Str -> State
	open_schedule = |state, schedule_id| { ..state, schedules: { ..state.schedules, opened: if (state.schedules.opened == schedule_id) "" else schedule_id } }

	## Opens the Schedules part with its editor on a new schedule: a
	## heartbeat of the session `session_id`, if given, else of a new agent
	## in the workspace focused, or the first.
	new_schedule : State, Try(Str, [Missing]) -> State
	new_schedule = |state, session_id| {
		workspace_id = match Model.focused(state, [Workspace]) {
			Workspace(id) => id
			_ => state.workspaces.workspaces.first().map_ok(|listed| listed.id) ?? ""
		}
		editor = { ..ScheduleDesk.closed, open: Bool.True, session_id: session_id ?? "", heartbeat: session_id.is_ok(), place: workspace_id, agent: Model.agent_kinds(state, workspace_id).first() ?? "" }
		Model.open_part({ ..state, schedules: { ..state.schedules, editor } }, "schedules")
	}

	## Opens the editor on a schedule, to change it.
	edit_schedule : State, Str -> State
	edit_schedule = |state, schedule_id|
		match ScheduleDesk.shown(state.schedules).find_first(|listed| listed.id == schedule_id) {
			Ok(listed) => { ..state, schedules: { ..state.schedules, editor: ScheduleDesk.edit(listed) } }
			Err(_) => state
		}

	## The editor changed by `change`.
	with_editor : State, (ScheduleDesk.Editor -> ScheduleDesk.Editor) -> State
	with_editor = |state, change| { ..state, schedules: { ..state.schedules, editor: change(state.schedules.editor) } }

	## What the editor's new agent offers, as a Workspaces pane's form does.
	editor_choices : State -> { models : List({ value : Str, label : Str }), modes : List({ value : Str, label : Str }), levels : List({ value : Str, label : Str }), defaults : { model : Str, mode : Str, thinking : Str } }
	editor_choices = |state| {
		editor = state.schedules.editor
		Model.form_choices(state, { ..Model.closed_form, kind: Agent, place: editor.place, agent: editor.agent, model: editor.model, mode: editor.mode, thinking: editor.thinking })
	}

	## Creates the schedule the editor holds, or changes the one it opened,
	## shown at once, and closes it; or says why it can't.
	save_schedule : State -> State
	save_schedule = |state| {
		editor = state.schedules.editor
		match ScheduleDesk.draft_of(editor, state.workspaces.workspaces.map(|listed| listed.id)) {
			Err(reason) => Model.with_editor(state, |shown| { ..shown, failed: reason })
			Ok(made) => {
				closed = { ..state, schedules: { ..state.schedules, editor: ScheduleDesk.closed } }
				Model.ask_schedules(closed, if (editor.schedule_id.is_empty()) Create(made) else Update({ schedule_id: editor.schedule_id, draft: made }))
			}
		}
	}

	## Sends a tickets.v1 request, shown at once (`TicketDesk`) until the
	## daemon answers.
	ask_tickets : State, Tickets.Request -> State
	ask_tickets = |state, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, call_outbox: { serial, key: "tickets.v1", text: Json.to_str({ capability: "tickets.v1", request }) }, tickets: { ..state.tickets, asked: state.tickets.asked.append({ serial, request, accepted: 0 }) }, notice: "" }
	}

	## Takes the daemon's answer to a tickets.v1 request: accepted, it holds
	## until the poll it asks for shows it; refused, it is undone, with why.
	## Then the next request waiting goes, or the next step of a ticket's
	## start (`start_ticket`) it was the first of.
	tickets_answered : State, U64, Str -> State
	tickets_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Tickets.Response), _)
		answered = Json.parse(text)
		undone = |reason| { ..state, tickets: TicketDesk.created(TicketDesk.answered(state.tickets, serial, Refused), serial, ""), notice: reason }
		taken =
			match answered {
				Ok(Ok(Created({ id, .. }))) => Model.poll({ ..state, tickets: TicketDesk.answered(TicketDesk.created(state.tickets, serial, id), serial, Accepted(state.poll.serial + 1)) })
				Ok(Ok(_)) => Model.poll({ ..state, tickets: TicketDesk.answered(state.tickets, serial, Accepted(state.poll.serial + 1)) })
				Ok(Err({ message, .. })) => undone(message)
				Err(_) => undone("The daemon did not answer.")
			}
		starts_here = !state.ticket_start.ticket_id.is_empty() and state.ticket_start.serial == serial
		match answered {
			Ok(Ok(_)) if starts_here => Model.start_worktree(taken)
			_ if starts_here => Model.send_waiting({ ..taken, ticket_start: Model.no_start })
			_ => Model.send_waiting(taken)
		}
	}

	## Saves the commit typed into a ticket's Fixed in, shown at once.
	save_fixed : State, Str -> State
	save_fixed = |state, ticket_id| Model.ask_tickets(Model.set_draft(state, "${ticket_id}/fixed", ""), SetFixed({ ticket_id, commit: Model.draft(state, "${ticket_id}/fixed") }))

	## What a host's ticket shows of its triage: the ticket of liton's own
	## its work is done in, or that File in is on its way.
	triage_text : State, Str -> Str
	triage_text = |state, ticket_id|
		match TicketDesk.triaged_into(state.tickets, ticket_id) {
			"" => "Not filed here yet"
			"filing" => "Filing…"
			linked_id => "Filed as ${TicketDesk.key_of(state.tickets, linked_id)}"
		}

	## No ticket being started.
	no_start : TicketStart
	no_start = { ticket_id: "", serial: 0, repo: "", branch: "", agent: "", model: "", prompt: "", was: "" }

	## The branch a ticket is started on: its key and the first words of its
	## title, lowercased, as `lit-1-attach-images-and`.
	branch_for : Tickets.Summary -> Str
	branch_for = |ticket| {
		words = |text| Str.from_utf8_lossy(text.with_ascii_lowercased().to_utf8().map(|byte| if ((byte >= 'a' and byte <= 'z') or (byte >= '0' and byte <= '9')) byte else ' ')).split_on(" ").drop_if(Str.is_empty)
		Str.join_with(words(ticket.key).concat(words(ticket.title).take_first(4)), "-")
	}

	## What an agent started on a ticket is asked: the ticket, its comments,
	## and to say when it is done or blocked.
	start_prompt : Tickets.Ticket -> Str
	start_prompt = |ticket| {
		comments = ticket.comments.map(|comment| "- ${comment.author.name}: ${comment.body}")
		said = if (comments.is_empty()) [] else ["Comments:\n${Str.join_with(comments, "\n")}"]
		Str.join_with(["Work on ${ticket.summary.key}: ${ticket.summary.title}", ticket.body].concat(said).append("Say when it's done or you're blocked.").drop_if(|part| part.trim().is_empty()), "\n\n")
	}

	## The kinds of agent that work in the workspaces.v1 project `repo`.
	repo_agents : State, Str -> List(Chat.Agent)
	repo_agents = |state, repo| {
		provider = state.workspaces.projects.find_first(|project| project.id == repo).map_ok(|project| project.provider) ?? ""
		state.agents.keep_if(|kind| kind.provider == provider)
	}

	## The agent and model Start offers in `repo`: the last started, if that
	## kind works there, else the first kind that does, its model its own
	## default ("").
	start_offered : State, Str -> { agent : Str, model : Str }
	start_offered = |state, repo| {
		kinds = Model.repo_agents(state, repo)
		if (kinds.any(|kind| kind.agent == state.start_choice.agent)) state.start_choice else { agent: kinds.first().map_ok(|kind| kind.agent) ?? "", model: "" }
	}

	## Why Start offers no kind of agent in `repo`, "" when it offers some:
	## no repo picked, or none listed there yet.
	start_missing : State, Str -> Str
	start_missing = |state, repo| if (repo.is_empty()) "Pick a repo to start an agent in" else if (Model.repo_agents(state, repo).is_empty()) "No kinds of agent listed in its repo yet" else ""

	## The models of the agent Start offers in `repo`, each a value and its
	## label.
	start_models : State, Str -> List({ value : Str, label : Str })
	start_models = |state, repo| {
		agent = Model.start_offered(state, repo).agent
		Model.repo_agents(state, repo).find_first(|kind| kind.agent == agent).map_ok(|kind| (kind.models ?? []).map(|offered| { value: offered.id, label: offered.label })) ?? []
	}

	## Starts an agent on a ticket of the daemon's own, in its project's repo:
	## moves it to In progress, shown at once, then makes a worktree there on
	## a branch named for it (`branch_for`), which links the session to it,
	## then starts the agent Start offers in it, asked to do it
	## (`start_prompt`). Each waits for the answer to the one before; one
	## refused is undone with why.
	start_ticket : State, Str -> State
	start_ticket = |state, ticket_id|
		match TicketDesk.ticket_shown(state.tickets, ticket_id) {
			Err(_) => state
			Ok(_) if !state.ticket_start.ticket_id.is_empty() => state
			Ok(ticket) => {
				repo = Model.repo_of(state, ticket.summary.source)
				choice = Model.start_offered(state, repo)
				if repo.is_empty() {
					{ ..state, notice: "Pick the repo its project is worked in, under Repo, first." }
				} else if choice.agent.is_empty() {
					{ ..state, notice: "No kind of agent works in that repo." }
				} else {
					asked = Model.ask_tickets(state, SetStatus({ ticket_id, status_id: "in_progress" }))
					{ ..asked, start_choice: choice, ticket_start: { ticket_id, serial: asked.call_outbox.serial, repo, branch: Model.branch_for(ticket.summary), agent: choice.agent, model: choice.model, prompt: Model.start_prompt(ticket), was: ticket.summary.status.id } }
				}
			}
		}

	## A ticket's start once its status moved: the worktree to make.
	start_worktree : State -> State
	start_worktree = |state| {
		serial = state.call_outbox.serial + 1
		call : { capability : Str, request : Workspaces.Request }
		call = { capability: "workspaces.v1", request: Create({ project_id: state.ticket_start.repo, kind: Worktree, branch: Ok(state.ticket_start.branch) }) }
		{ ..state, call_outbox: { serial, key: "start", text: Json.to_str(call) }, ticket_start: { ..state.ticket_start, serial } }
	}

	## Takes the answer to a ticket's worktree (`start_worktree`): made, the
	## agent starts in it, focused, as a Workspaces pane's form starts one;
	## refused, the ticket's status goes back, with why.
	start_answered : State, U64, Str -> State
	start_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Workspaces.Response), _)
		answered = Json.parse(text)
		start = state.ticket_start
		stopped = { ..state, ticket_start: Model.no_start }
		failed = |reason| { ..Model.ask_tickets(stopped, SetStatus({ ticket_id: start.ticket_id, status_id: start.was })), notice: reason }
		if serial != start.serial {
			state
		} else {
			match answered {
				Ok(Ok(Created({ workspace_id }))) => Model.submit_form({ ..stopped, form: { ..Model.closed_form, kind: Agent, place: workspace_id, agent: start.agent, model: start.model, prompt: start.prompt } })
				Ok(Ok(Rejected(reason))) => failed(reason)
				Ok(Err({ message, .. })) => failed(message)
				_ => failed("The daemon did not answer.")
			}
		}
	}

	## Opens a Board pane's row for a new ticket, in the project the pane is
	## scoped to, else the first of the projects, or naming a new one if
	## there are none.
	compose_ticket : State, Str -> State
	compose_ticket = |state, pane_id| {
		projects = TicketDesk.projects(state.tickets)
		scoped = projects.find_first(|project| Model.board_scope(state, pane_id) == Source(project.id))
		{ ..state, tickets: TicketDesk.compose(state.tickets, pane_id, scoped.on_err(|_| projects.first()).map_ok(|project| project.id) ?? "") }
	}

	## Puts a Board pane's new ticket in the project `source`, "" to name a
	## new one.
	choose_project : State, Str, Str -> State
	choose_project = |state, pane_id, source| { ..state, tickets: TicketDesk.compose(state.tickets, pane_id, source) }

	## Closes a Board pane's row for a new ticket.
	cancel_ticket : State, Str -> State
	cancel_ticket = |state, pane_id| { ..state, tickets: TicketDesk.uncompose(state.tickets, pane_id) }

	## Creates the project a Board pane's row names, which the row writes in
	## at once, as it is being created.
	create_project : State, Str -> State
	create_project = |state, pane_id| {
		key = "${pane_id}/new-project"
		name = Model.draft(state, key).trim()
		serial = state.call_outbox.serial + 1
		if name.is_empty() {
			{ ..state, notice: "Name the project." }
		} else {
			asked = Model.ask_tickets(Model.set_draft(state, key, ""), CreateProject({ name, prefix: "" }))
			{ ..asked, tickets: TicketDesk.compose(asked.tickets, pane_id, "asking:${serial.to_str()}") }
		}
	}

	## Creates the ticket a Board pane's row writes, shown at once, and
	## closes the row.
	create_ticket : State, Str -> State
	create_ticket = |state, pane_id| {
		key = "${pane_id}/new-ticket"
		title = Model.draft(state, key).trim()
		match TicketDesk.composing_in(state.tickets, pane_id) {
			_ if title.is_empty() => { ..state, notice: "Give the ticket a title." }
			Ok(source) if source != "" and !source.starts_with("asking:") => {
				asked = Model.ask_tickets(Model.set_draft(state, key, ""), CreateTicket({ source, title, body: "", labels: [] }))
				{ ..asked, tickets: TicketDesk.uncompose(asked.tickets, pane_id) }
			}
			_ => { ..state, notice: "Pick the project it goes in." }
		}
	}

	## Opens pane `pane_id`'s editor of the ticket `ticket_id`, with its title,
	## body and labels.
	edit_ticket : State, { pane_id : Str, ticket_id : Str } -> State
	edit_ticket = |state, { pane_id, ticket_id }| {
		shown = TicketDesk.ticket_shown(state.tickets, ticket_id) ?? TicketDesk.missing
		drafted = Model.set_draft(Model.set_draft(Model.set_draft(state, "${pane_id}/edit-title", shown.summary.title), "${pane_id}/edit-body", shown.body), "${pane_id}/edit-labels", Str.join_with(shown.summary.labels, ", "))
		{ ..drafted, tickets: TicketDesk.edit(drafted.tickets, pane_id, ticket_id) }
	}

	## Saves pane `pane_id`'s edit of the ticket `ticket_id`, shown at once, its
	## labels comma-separated, and closes the editor.
	save_ticket : State, { pane_id : Str, ticket_id : Str } -> State
	save_ticket = |state, { pane_id, ticket_id }| {
		title = Model.draft(state, "${pane_id}/edit-title").trim()
		labels = Model.draft(state, "${pane_id}/edit-labels").split_on(",").map(Str.trim).drop_if(Str.is_empty)
		if title.is_empty() {
			{ ..state, notice: "Give the ticket a title." }
		} else if state.ticket_images.any(|image| image.draft == "${pane_id}/edit-body") {
			{ ..state, notice: "Wait for its images to attach." }
		} else {
			asked = Model.ask_tickets(state, EditTicket({ ticket_id, title, body: Model.draft(state, "${pane_id}/edit-body").trim(), labels }))
			{ ..asked, tickets: TicketDesk.edit(asked.tickets, pane_id, "") }
		}
	}

	## Closes pane `pane_id`'s editor of a ticket.
	cancel_edit : State, { pane_id : Str, ticket_id : Str } -> State
	cancel_edit = |state, { pane_id, .. }| { ..state, tickets: TicketDesk.edit(state.tickets, pane_id, "") }

	## Takes images pasted into or dropped on pane `pane_id`'s editor of a
	## ticket of the daemon's own: each shows in its description at once, as
	## `![name](attaching:<n>)` with its thumbnail, while the daemon keeps it
	## (`AttachImage`), one after another. Other files say why they didn't.
	attach_to_ticket : State, Str, List(Chat.Attachment), List(Str) -> State
	attach_to_ticket = |state, pane_id, attachments, page_refused| {
		key = "${pane_id}/edit-body"
		source = (TicketDesk.ticket_shown(state.tickets, TicketDesk.editing_in(state.tickets, pane_id)) ?? TicketDesk.missing).summary.source
		images = attachments.keep_oks(
			|attachment| match attachment {
				Image(image) => Ok(image)
				Text(_) | File(_) => Err(NotImage)
			},
		)
		not_taken = page_refused.concat(attachments.drop_if(|attachment| Model.image_source(attachment).is_ok()).map(Model.attachment_name))
		numbered = images.map_with_index(|image, index| { draft: key, placeholder: "attaching:${(state.attachment_serial + index.to_u64() + 1).to_str()}", name: image.name, mime_type: image.mime_type, data: image.data })
		written = numbered.fold(Model.draft(state, key), |text, image| Str.join_with([text.trim_end(), "![${image.name}](${image.placeholder})"].drop_if(Str.is_empty), "\n\n"))
		kept = { ..Model.set_draft(state, key, written), ticket_images: state.ticket_images.concat(numbered), attachment_serial: state.attachment_serial + numbered.len().to_u64(), drafts_rewritten: { pane: key, count: state.drafts_rewritten.count + 1 } }
		asked =
			match numbered.map(|image| AttachImage({ source, name: image.name, mime_type: image.mime_type, data: image.data })) {
				[first, .. as rest] => {
					sent = Model.ask_tickets(kept, first)
					{ ..sent, tickets: { ..sent.tickets, waiting: sent.tickets.waiting.concat(rest) } }
				}
				[] => kept
			}
		{ ..asked, notice: if (not_taken.is_empty()) asked.notice else "Only images of up to 10 MB attach to a ticket: ${Str.join_with(not_taken, ", ")}." }
	}

	## Takes the daemon's answer to an image a ticket's editor attached: the
	## description names the URL the daemon keeps it at, or, refused, no
	## longer holds it.
	image_answered : State, U64, Str -> State
	image_answered = |state, serial, text|
		match state.tickets.asked.find_first(|asked| asked.serial == serial).map_ok(|asked| asked.request) {
			Ok(AttachImage({ data, .. })) =>
				match state.ticket_images.find_first(|image| image.data == data) {
					Ok(image) => {
						answered : Try(Protocol.Answer(Tickets.Response), _)
						answered = Json.parse(text)
						named = "![${image.name}](${image.placeholder})"
						written =
							match (answered, Model.draft(state, image.draft).split_first(named)) {
								(Ok(Ok(Attached({ url }))), Ok({ before, after })) => "${before}![${image.name}](${url})${after}"
								(_, Ok({ before, after })) => "${before.trim_end()}${after}".trim()
								(_, Err(_)) => Model.draft(state, image.draft)
							}
						{ ..Model.set_draft(state, image.draft, written), ticket_images: state.ticket_images.drop_if(|kept| kept.placeholder == image.placeholder), drafts_rewritten: { pane: image.draft, count: state.drafts_rewritten.count + 1 } }
					}
					Err(_) => state
				}
			_ => state
		}

	## The images a ticket's description written under `key` shows: those
	## the daemon keeps, then those on their way to it, each its source, its
	## name and whether it is on its way.
	draft_images : State, Str -> List({ key : Str, source : Str, name : Str, pending : Bool })
	draft_images = |state, key| {
		kept = Markdown.blocks(Model.draft(state, key)).join_map(|block| block.spans.concat(block.items.join_map(|item| item.spans))).keep_if(|span| span.class == "image").map(|span| { key: span.href, source: span.href, name: span.text, pending: Bool.False })
		kept.concat(state.ticket_images.keep_if(|image| image.draft == key).map(|image| { key: image.placeholder, source: "data:${image.mime_type};base64,${image.data}", name: image.name, pending: Bool.True }))
	}

	## Links the session the focus shows to a ticket by hand: the one
	## focused, or the focused workspace's that needs you most.
	link_ticket : State, Str -> State
	link_ticket = |state, ticket_id| {
		session_id = Model.focused_session(state)
		if (session_id.is_empty() or Model.starting(state, session_id)) state else Model.ask_tickets(state, Link({ session_id, ticket_id }))
	}

	## Comments a Ticket pane's draft on the ticket it shows.
	comment_ticket : State, Str -> State
	comment_ticket = |state, pane_id| {
		key = "${pane_id}/ticket"
		text = Model.draft(state, key).trim()
		ticket_id = Model.ticket_of(state, pane_id)
		if (text.is_empty() or ticket_id.is_empty()) state else Model.ask_tickets(Model.set_draft(state, key, ""), Comment({ ticket_id, body: text }))
	}

	## Assigns a ticket to a person too, or no longer.
	assign : State, { ticket_id : Str, person_id : Str }, Bool -> State
	assign = |state, { ticket_id, person_id }, assigned| {
		assignees = TicketDesk.listing_shown(state.tickets).tickets.find_first(|shown| shown.id == ticket_id).map_ok(|shown| shown.assignees.map(|person| person.id)) ?? []
		Model.ask_tickets(state, SetAssignees({ ticket_id, person_ids: if (assigned) assignees.drop_if(|id| id == person_id).append(person_id) else assignees.drop_if(|id| id == person_id) }))
	}

	## What a comment's button asks: to edit the draft, delete it, reply to
	## its thread, or resolve the thread, or reopen it if resolved.
	review_comment : State, { pane_id : Str, note : Note, action : [Edit, Delete, Reply, Resolve] } -> State
	review_comment = |state, { pane_id, note, action }| {
		context = Context.to_str(Model.context_of(state, Model.pane(state, pane_id)))
		match action {
			Edit => Model.compose(state, { pane_id, thread: note.thread, editing: note.comment })
			Reply => Model.compose(state, { pane_id, thread: note.thread, editing: "" })
			Delete => Model.ask_review(state, DeleteComment({ context, comment_id: note.comment }))
			Resolve if note.resolved => Model.ask_review(state, Reopen({ context, thread_id: note.thread }))
			Resolve => Model.ask_review(state, Resolve({ context, thread_id: note.thread }))
		}
	}

	## The review of a pane's context, as its review panel lists it in a
	## tree's rows: its threads in the order of their files and lines, each
	## where it is, its first comment's first line and its state, then its
	## comments on the whole review.
	review_rows : State, Pane -> List(Row)
	review_rows = |state, shown| {
		review = Model.review_of(state, Model.context_of(state, shown))
		first_line = |comments| comments.first().map_ok(|comment| comment.text.trim().split_on("\n").first() ?? "") ?? ""
		thread_state = |thread|
			if thread.resolved {
				"resolved"
			} else if thread.outdated {
				"outdated"
			} else if thread.comments.any(|comment| comment.state == Draft) {
				"draft"
			} else {
				"open"
			}
		paths = review.threads.fold([], |so_far, thread| if (so_far.contains(thread.anchor.path)) so_far else so_far.append(thread.anchor.path))
		threads = paths.join_map(|path| review.threads.keep_if(|thread| thread.anchor.path == path).sort_with(|a, b| if (a.anchor.start_line < b.anchor.start_line) Before else if (a.anchor.start_line > b.anchor.start_line) After else Same))
		row = |key, title, detail, status| { key, kind: Thread, title, detail, second_line: "", host: "", counts: Model.no_counts, dot: status, status, age: "", focused: Bool.False, folded: Bool.False, creatable: Bool.False, pinned: Bool.False, depth: 0 }
		threads.map(|thread| row("thread:${thread.id}", Review.lines(thread.anchor), first_line(thread.comments), thread_state(thread))).concat(review.comments.map(|comment| row("comment:${comment.id}", "Overall", first_line([comment]), comment_state(comment.state))))
	}

	## What a review panel says of its review: its drafts and rounds sent,
	## each left out while none.
	review_summary : State, Pane -> Str
	review_summary = |state, shown| {
		review = Model.review_of(state, Model.context_of(state, shown))
		drafts = Review.drafts(review)
		Str.join_with([if (drafts == 0) "" else if (drafts == 1) "1 draft" else "${drafts.to_str()} drafts", if (review.round == 0) "" else if (review.round == 1) "1 round sent" else "${review.round.to_str()} rounds sent"].drop_if(Str.is_empty), " · ")
	}

	## Adds a pane's comment on the whole review, shown at once as a draft.
	comment_overall : State, Str -> State
	comment_overall = |state, pane_id| {
		key = "${pane_id}/review"
		text = Model.draft(state, key).trim()
		context = Context.to_str(Model.context_of(state, Model.pane(state, pane_id)))
		if (text.is_empty()) state else Model.ask_review(Model.set_draft(state, key, ""), AddComment({ context, place: Overall, author: Me, text }))
	}

	## Sends the drafts of a pane's review to the session it shows, as one
	## message: they show as sent at once, and as drafts again if the daemon
	## refuses.
	send_review : State, Str -> State
	send_review = |state, pane_id| {
		shown = Model.pane(state, pane_id)
		session_id = Model.session_of(state, shown)
		context = Context.to_str(Model.context_of(state, shown))
		if session_id.is_empty() or session_id.starts_with("starting:") {
			{ ..state, notice: "There is no agent to send the review to." }
		} else if Review.drafts(Model.review_of(state, Model.context_of(state, shown))) == 0 {
			{ ..state, notice: "There are no drafts to send." }
		} else {
			Model.ask_review(state, Send({ context, session_id }))
		}
	}

	## Shows the file or diff a thread is on, the Files pane for a file's and
	## the Changes pane for a diff's, with a reply to it open, focused,
	## which scrolls to it.
	jump_to_thread : State, { pane_id : Str, thread : Str } -> State
	jump_to_thread = |state, { pane_id, thread }| {
		found = Model.review_of(state, Model.context_of(state, Model.pane(state, pane_id))).threads.find_first(|shown| shown.id == thread)
		target = |widget| Model.panes(state).find_first(|shown| shown.widget == widget).map_ok(|shown| shown.id)
		diff = |changes_id, scope, path| Ok((Model.show_git(state, changes_id, scope, Selected(path)), changes_id))
		opened =
			match (found.map_ok(|shown| shown.anchor), target("files"), target("changes")) {
				(Ok({ scope: File, path, .. }), Ok(files_id), _) => Ok((Model.show_file(state, files_id, path), files_id))
				(Ok({ scope: Uncommitted, path, .. }), _, Ok(changes_id)) => diff(changes_id, Uncommitted, path)
				(Ok({ scope: AgainstBase, path, .. }), _, Ok(changes_id)) => diff(changes_id, AgainstBase, path)
				(Ok({ scope: Commit(sha), path, .. }), _, Ok(changes_id)) => diff(changes_id, Commit(sha), path)
				_ => Err(NoPane)
			}
		match opened {
			Ok((showing, target_id)) => Model.compose(Model.activate_tab(showing, target_id), { pane_id: target_id, thread, editing: "" })
			Err(NoPane) => state
		}
	}

	## A Review surface's part's topics: its scope's changes, and for its
	## view, the hunks of each of their files with text.
	review_subjects : State, Pane -> List(Protocol.Subject)
	review_subjects = |state, shown| {
		context = Model.context_of(state, shown)
		scope = state.review_desk.scope
		files = if (shown.widget == "review") Model.git_changes_of(state, context, scope).map_ok(|changes| changes.files) ?? [] else []
		files.keep_if(|file| file.body == Text).map(|file| File({ context, scope, path: file.path })).prepend(Changes({ context, scope }))
	}

	## A Review surface's changed files, in the order its navigator's tree
	## lists them, once its poll answers.
	## Only those changed since the latest round, while it shows those and
	## this browser kept that round's files.
	review_files : State, Pane -> [Files(List(WorkspaceGit.File)), Loading]
	review_files = |state, shown|
		match (Model.all_review_files(state, shown), Model.round_kept(state, shown)) {
			(Files(files), Ok(kept)) if state.review_desk.since_round => Files(files.drop_if(|file| kept.files.contains({ path: file.path, fingerprint: Model.as_viewed(state, shown, file.path).fingerprint })))
			(listed, _) => listed
		}

	## The files of the review's scope, in its navigator's order, or Loading
	## until a poll answers.
	all_review_files : State, Pane -> [Files(List(WorkspaceGit.File)), Loading]
	all_review_files = |state, shown| {
		in_tree = |files| changed_rows(files, [], "", 0).keep_if(|row| !row.folder).keep_oks(|row| files.find_first(|file| file.path == row.path))
		Model.git_changes_of(state, Model.context_of(state, shown), state.review_desk.scope).map_ok(|changes| Files(in_tree(changes.files))) ?? Loading
	}

	## The files of a Review surface's scope as this browser saw them when
	## it sent the review's latest round, if it did.
	round_kept : State, Pane -> Try(ReviewDesk.Round, [NotFound])
	round_kept = |state, shown| {
		context = Context.to_str(Model.context_of(state, shown))
		round = Model.review_of(state, Model.context_of(state, shown)).round
		state.review_desk.rounds.find_first(|kept| kept.context == context and kept.scope == state.review_desk.scope and kept.round == round)
	}

	## Finishes a Review view's review: sends its drafts as the next round
	## (`send_review`), keeping the files of its scope as they are now, to
	## tell later which changed since.
	finish_review : State, Str -> State
	finish_review = |state, pane_id| {
		shown = Model.pane(state, pane_id)
		context = Model.context_of(state, shown)
		files =
			match Model.all_review_files(state, shown) {
				Files(listed) => listed.map(|file| { path: file.path, fingerprint: Model.as_viewed(state, shown, file.path).fingerprint })
				Loading => []
			}
		sent = Model.send_review(state, pane_id)
		if (sent.reviewing.len() > state.reviewing.len()) { ..sent, review_desk: ReviewDesk.sent_round(sent.review_desk, { context: Context.to_str(context), scope: state.review_desk.scope, round: Model.review_of(state, context).round + 1, files }) } else sent
	}

	## Shows only the files changed since the latest round, or all again.
	toggle_since_round : State -> State
	toggle_since_round = |state| { ..state, review_desk: { ..state.review_desk, since_round: !state.review_desk.since_round, seen: [], scrolling_to: "" } }

	## What a Review view says of the files changed since the latest round,
	## while it shows only those: how many, or why it can't tell.
	since_round_text : State, Pane -> Str
	since_round_text = |state, shown| {
		round = Model.review_of(state, Model.context_of(state, shown)).round.to_str()
		match (state.review_desk.since_round, Model.round_kept(state, shown), Model.review_files(state, shown)) {
			(Bool.False, _, _) => ""
			(_, Ok(_), Files([])) => "Nothing changed since round ${round}."
			(_, Ok(_), Files([_])) => "1 file changed since round ${round}."
			(_, Ok(_), Files(files)) => "${files.len().to_str()} files changed since round ${round}."
			(_, Ok(_), Loading) => ""
			(_, Err(_), _) => "liton can't tell what changed since round ${round}: this browser didn't send it, and no provider keeps the code each round was sent against (review.v1 round diffs)."
		}
	}

	## The file the Review surface has in view, "" for none.
	review_focus : State -> Str
	review_focus = |state|
		match state.sub_focus {
			File(path) => path
			Lines({ path, .. }) => path
			ReviewThread(thread_id) => Model.review_of(state, Model.focused(state, [Session, Workspace])).threads.find_first(|thread| thread.id == thread_id).map_ok(|thread| thread.anchor.path) ?? ""
			_ => ""
		}

	## The threads a Review view shows, in the order of its files and their
	## lines.
	review_threads : State, Pane -> List(Review.Thread)
	review_threads = |state, shown| {
		threads = Model.review_of(state, Model.context_of(state, shown)).threads.drop_if(|thread| thread.outdated)
		scope = Model.review_scope(state.review_desk.scope)
		by_line = |a, b| if (a.anchor.start_line < b.anchor.start_line) Before else if (a.anchor.start_line > b.anchor.start_line) After else Same
		match Model.review_files(state, shown) {
			Files(files) => files.join_map(|file| threads.keep_if(|thread| Review.shows(thread.anchor, file.path, scope)).sort_with(by_line))
			Loading => []
		}
	}

	## A hunk of a Review view's files: its file, its place among the
	## file's hunks, and its lines, on the new side or, for one that only
	## removes lines, the old.
	ReviewHunk : { path : Str, index : U64, side : Review.Side, start : U32, end : U32 }

	## The hunks a Review view shows, in the order of its files.
	review_hunks : State, Pane -> List(ReviewHunk)
	review_hunks = |state, shown| {
		context = Model.context_of(state, shown)
		scope = state.review_desk.scope
		lines = |path, index, hunk| if (hunk.new_count == 0) { path, index, side: Old, start: hunk.old_start, end: hunk.old_start + U32.max(hunk.old_count, 1) - 1 } else { path, index, side: New, start: hunk.new_start, end: hunk.new_start + hunk.new_count - 1 }
		of_file = |file| (state.git_hunks.find_first(|known| known.context == context and known.scope == scope and known.path == file.path).map_ok(|known| known.hunks) ?? []).map_with_index(|hunk, index| lines(file.path, index, hunk))
		match Model.review_files(state, shown) {
			Files(files) => files.join_map(of_file)
			Loading => []
		}
	}

	## The hunk of a Review view whose lines are focused.
	focused_hunk : State, Pane -> Try(ReviewHunk, [NotFound])
	focused_hunk = |state, shown| Model.review_hunks(state, shown).find_first(|hunk| state.sub_focus == Lines({ path: hunk.path, start: hunk.start, end: hunk.end }))

	## The hunk of a Review card of `path` whose lines are focused, by its
	## index, "" for none.
	hunk_focused : State, Pane, Str -> Str
	hunk_focused = |state, shown, path|
		match Model.focused_hunk(state, shown) {
			Ok(hunk) if hunk.path == path => hunk.index.to_str()
			_ => ""
		}

	## A Review card's rows, those of the hunk `at` marked focused.
	hunk_marked : Str, List(CodeRow) -> List(CodeRow)
	hunk_marked = |at, rows|
		if (at.is_empty()) rows else rows.map(|row| if (row.kind == Code and (row.key == at or row.key.starts_with("${at}/"))) { ..row, class: Str.join_with([row.class, "focused"].drop_if(Str.is_empty), " ") } else row)

	## Focuses the lines of the next hunk a Review view shows after the one
	## focused, or the one before it, the first of the file in view when
	## none is, and scrolls to it.
	step_hunk : State, Str, [Next, Previous] -> State
	step_hunk = |state, pane_id, way| {
		shown = Model.pane(state, pane_id)
		hunks = Model.review_hunks(state, shown)
		in_view = Model.review_focus(state)
		index =
			match (hunks.find_first_index(|hunk| state.sub_focus == Lines({ path: hunk.path, start: hunk.start, end: hunk.end })), way) {
				(Ok(found), Next) => U64.min(found + 1, hunks.len() - 1)
				(Ok(found), Previous) => if (found == 0) 0 else found - 1
				(Err(_), _) => hunks.find_first_index(|hunk| hunk.path == in_view) ?? 0
			}
		match hunks.get(index) {
			Ok(hunk) => { ..state, sub_focus: Lines({ path: hunk.path, start: hunk.start, end: hunk.end }), review_desk: ReviewDesk.scrolled_to(state.review_desk, hunk.path, [Model.hunk_ref(pane_id, hunk.path, hunk.index.to_str())]) }
			Err(_) => state
		}
	}

	## The reference of a hunk's header as a pane shows it, by its file and
	## its key among the file's rows.
	hunk_ref : Str, Str, Str -> Str
	hunk_ref = |pane_id, path, key| "${pane_id}/hunk/${path}/${key}"

	## Comments on what a Review view has focused: the lines of a hunk, as
	## picking them does, or a thread, as Reply does.
	comment_focused : State, Str -> State
	comment_focused = |state, pane_id| {
		shown = Model.pane(state, pane_id)
		match (state.sub_focus, Model.focused_hunk(state, shown)) {
			(ReviewThread(thread), _) => Model.compose(state, { pane_id, thread, editing: "" })
			(_, Ok(hunk)) => Model.composing(state, { ..Model.closed_composer, pane: pane_id, path: hunk.path, scope: Model.review_scope(state.review_desk.scope), side: hunk.side, start: hunk.start, end: hunk.end })
			_ => state
		}
	}

	## The Review view on screen, if one is.
	review_shown : State -> Try(Pane, [NotFound])
	review_shown = |state| Model.panes(state).find_first(|shown| shown.widget == "review" and Model.pane_visible(state, shown.id))

	## How many comments the threads a Review view shows have, as "3
	## comments".
	comment_count : State, Pane -> Str
	comment_count = |state, shown| {
		count = Model.review_threads(state, shown).map(|thread| thread.comments.len()).sum()
		if (count == 1) "1 comment" else "${count.to_str()} comments"
	}

	## Focuses the next thread a Review view shows after the one focused,
	## or the one before it, round from the last to the first, and scrolls
	## to it.
	step_thread : State, Str, [Next, Previous] -> State
	step_thread = |state, pane_id, way| {
		threads = Model.review_threads(state, Model.pane(state, pane_id))
		at = threads.find_first_index(|thread| state.sub_focus == ReviewThread(thread.id))
		count = threads.len()
		index =
			match (at, way) {
				(Ok(found), Next) => (found + 1) % count
				(Ok(found), Previous) => (found + count - 1) % count
				(Err(_), Next) => 0
				(Err(_), Previous) => count - 1
			}
		match threads.get(index) {
			Ok(thread) => Model.focus_thread(state, pane_id, thread)
			Err(_) => state
		}
	}

	## Focuses a thread of a Review view, its file in view, and scrolls the
	## view to its first comment.
	focus_thread : State, Str, Review.Thread -> State
	focus_thread = |state, pane_id, thread| {
		refs = thread.comments.first().map_ok(|comment| [Model.comment_ref(pane_id, comment.id)]) ?? []
		{ ..state, sub_focus: ReviewThread(thread.id), review_desk: ReviewDesk.scrolled_to(state.review_desk, thread.anchor.path, refs) }
	}

	## A thread as the Review surface's inspector lists it: where it is,
	## its state, its first comment's first line, how many comments it has,
	## and whether it is focused.
	ThreadItem : { id : Str, place : Str, state : Str, text : Str, comments : U64, resolved : Bool, focused : Bool }

	## The threads of the review a Review inspector shows, those its listing
	## picks, in the order of the view's files and lines, then those of other
	## files or scopes and those outdated.
	thread_items : State, Pane -> List(ThreadItem)
	thread_items = |state, shown| {
		all = Model.review_of(state, Model.context_of(state, shown)).threads
		in_view = Model.review_threads(state, shown)
		listed = in_view.concat(all.drop_if(|thread| in_view.any(|first| first.id == thread.id)))
		kept =
			match state.review_desk.listing {
				Open => listed.drop_if(|thread| thread.resolved)
				Resolved => listed.keep_if(|thread| thread.resolved)
				All => listed
			}
		thread_state = |thread| if (thread.resolved) "resolved" else if (thread.outdated) "outdated" else if (thread.comments.any(|comment| comment.state == Draft)) "draft" else "open"
		kept.map(|thread| { id: thread.id, place: Review.lines(thread.anchor), state: thread_state(thread), text: thread.comments.first().map_ok(|comment| comment.text.trim().split_on("\n").first() ?? "") ?? "", comments: thread.comments.len(), resolved: thread.resolved, focused: state.sub_focus == ReviewThread(thread.id) })
	}

	## Lists a Review inspector's open threads, its resolved ones, or all.
	list_threads : State, [Open, Resolved, All] -> State
	list_threads = |state, listing| { ..state, review_desk: { ..state.review_desk, listing } }

	## Acts on a thread listed in a Review inspector: focuses it in the
	## Review view, scrolled to and shown on a phone, with a reply to it
	## open for `Reply`; or resolves it, or reopens it, at once.
	act_on_thread : State, { pane_id : Str, thread : Str, action : [Focus, Reply, Resolve] } -> State
	act_on_thread = |state, { pane_id, thread: thread_id, action }| {
		context = Model.context_of(state, Model.pane(state, pane_id))
		found = Model.review_of(state, context).threads.find_first(|thread| thread.id == thread_id)
		view = Model.panes(state).find_first(|shown| shown.widget == "review" and !state.hidden.contains(shown.id))
		match (found, view, action) {
			(Ok(thread), _, Resolve) => Model.ask_review(state, if (thread.resolved) Reopen({ context: Context.to_str(context), thread_id }) else Resolve({ context: Context.to_str(context), thread_id }))
			(Ok(thread), Ok(shown), _) => {
				on_it = Model.focus_thread(Model.jump_to(Model.activate_tab(state, shown.id), Model.tile_of(state, shown.id).map_ok(|tile| tile.id) ?? "", Push), shown.id, thread)
				if (action == Reply) Model.compose(on_it, { pane_id: shown.id, thread: thread_id, editing: "" }) else on_it
			}
			_ => state
		}
	}

	## The comments of a Review inspector's review on the whole of it.
	overall_comments : State, Pane -> List(Model.Note)
	overall_comments = |state, shown| Model.review_of(state, Model.context_of(state, shown)).comments.map(|comment| { thread: "", comment: comment.id, author: if (comment.author == Me) "You" else "Agent", state: comment_state(comment.state), text: comment.text, last: Bool.True, resolved: Bool.False, draft: comment.state == Draft, focused: Bool.False })

	## Where a Review view's review is: drafts to finish into the round
	## after the last sent, a round on its way to the agent, a round sent
	## while the agent works on it or once it has, or nothing yet.
	review_round : State, Pane -> [Drafts({ round : U32, drafts : U64 }), Sending(U32), Waiting(U32), Answered(U32), NoDrafts]
	review_round = |state, shown| {
		context = Model.context_of(state, shown)
		review = Model.review_of(state, context)
		sending = state.reviewing.any(|asked| asked.accepted == 0 and Review.context(asked.request) == Context.to_str(context) and Model.sends_round(asked.request))
		drafts = Review.drafts(review)
		if drafts > 0 {
			Drafts({ round: review.round + 1, drafts })
		} else if sending {
			Sending(review.round)
		} else if review.round == 0 {
			NoDrafts
		} else if Model.busy(Model.session(state, Model.session_of(state, shown)).status) {
			Waiting(review.round)
		} else {
			Answered(review.round)
		}
	}

	## Whether `request` sends the drafts as a round.
	sends_round : Review.Request -> Bool
	sends_round = |request|
		match request {
			Send(_) => Bool.True
			_ => Bool.False
		}

	## The reference of a comment as a pane shows it.
	comment_ref : Str, Str -> Str
	comment_ref = |pane_id, comment_id| "${pane_id}/comment/${comment_id}"

	## A row of a Review navigator's tree, as Changes' are, with how many
	## threads are open on its lines and whether the view has it in view.
	ReviewRow : { path : Str, folder : Bool, folded : Bool, depth : U64, file : WorkspaceGit.File, threads : U64, focused : Bool, viewed : Bool }

	## The Review navigator's rows: the files of its scope in folders, each
	## with its open threads.
	review_tree : State, Pane -> List(ReviewRow)
	review_tree = |state, shown| {
		threads = Model.review_of(state, Model.context_of(state, shown)).threads.keep_if(|thread| !thread.resolved)
		scope = Model.review_scope(state.review_desk.scope)
		focus = Model.review_focus(state)
		row = |listed| { path: listed.path, folder: listed.folder, folded: listed.folded, depth: listed.depth, file: listed.file, threads: if (listed.folder) 0 else threads.keep_if(|thread| Review.shows(thread.anchor, listed.path, scope)).len(), focused: !listed.folder and listed.path == focus, viewed: !listed.folder and Model.viewed_file(state, shown, listed.path) }
		match Model.review_files(state, shown) {
			Files(files) => changed_rows(files, state.review_desk.folded, "", 0).map(row)
			Loading => []
		}
	}

	## Picks a row of a Review navigator: a folder folds or unfolds, and a
	## file is focused, its card scrolled to in each Review view, which a
	## phone shows.
	pick_review_file : State, { pane_id : Str, path : Str, folder : Bool } -> State
	pick_review_file = |state, { path, folder, .. }|
		if folder {
			{ ..state, review_desk: ReviewDesk.toggle_folder(state.review_desk, path) }
		} else {
			views = Model.panes(state).keep_if(|shown| shown.widget == "review" and !state.hidden.contains(shown.id))
			shown = views.first().map_ok(|view| Model.jump_to(Model.activate_tab(state, view.id), Model.tile_of(state, view.id).map_ok(|tile| tile.id) ?? "", Push)) ?? state
			{ ..shown, sub_focus: File(path), review_desk: ReviewDesk.scrolled_to(state.review_desk, path, views.map(|view| ReviewDesk.card_ref(view.id, path))) }
		}

	## A file of a Review surface's scope as it is now, to mark viewed: by
	## the fingerprint of its diff, once its hunks are known.
	as_viewed : State, Pane, Str -> ReviewDesk.Viewed
	as_viewed = |state, shown, path| {
		context = Model.context_of(state, shown)
		scope = state.review_desk.scope
		file = Model.git_changes_of(state, context, scope).map_ok(|changes| changes.files.find_first(|listed| listed.path == path) ?? { path, change: Modified, additions: 0, deletions: 0, body: Text }) ?? { path, change: Modified, additions: 0, deletions: 0, body: Text }
		# A commit's file never changes once listed; others by their hunks once known.
		fingerprint =
			match (scope, state.git_hunks.find_first(|known| known.context == context and known.scope == scope and known.path == path)) {
				(Commit(_), _) | (_, Err(_)) => WorkspaceGit.fingerprint(scope, [{ file, hunks: [] }])
				(_, Ok(known)) => known.fingerprint
			}
		{ context: Context.to_str(context), scope, path, fingerprint }
	}

	## Whether a file of a Review surface's scope is marked viewed, and
	## hasn't changed since.
	viewed_file : State, Pane, Str -> Bool
	viewed_file = |state, shown, path| state.review_desk.viewed.contains(Model.as_viewed(state, shown, path))

	## Marks a file of a Review surface's scope viewed, or unmarks it, at
	## once.
	toggle_viewed : State, { pane_id : Str, path : Str } -> State
	toggle_viewed = |state, { pane_id, path }| { ..state, review_desk: ReviewDesk.toggle_viewed(state.review_desk, Model.as_viewed(state, Model.pane(state, pane_id), path)) }

	## How many of a Review surface's files are marked viewed, as "1 / 3
	## files viewed".
	viewed_count : State, Pane -> Str
	viewed_count = |state, shown|
		match Model.review_files(state, shown) {
			Files(files) => "${files.keep_if(|file| Model.viewed_file(state, shown, file.path)).len().to_str()} / ${files.len().to_str()} files viewed"
			Loading => ""
		}

	## Shows a scope in the Review surface's parts at once, named as its
	## picker names them: `Uncommitted`, `AgainstBase` or `commit:` and a
	## commit's hash. No file of it is in view until its cards come on
	## screen.
	pick_review_scope : State, Str -> State
	pick_review_scope = |state, picked| {
		scope = if (picked == "AgainstBase") AgainstBase else if (picked.starts_with("commit:")) Commit(picked.drop_prefix("commit:")) else Uncommitted
		desk = state.review_desk
		{ ..state, review_desk: { ..desk, scope, seen: [], scrolling_to: "" }, sub_focus: if (Model.review_focus(state).is_empty()) state.sub_focus else None }
	}

	## The scope the Review surface's parts show, as `pick_review_scope`
	## names it.
	review_scope_name : State -> Str
	review_scope_name = |state|
		match state.review_desk.scope {
			Uncommitted => "Uncommitted"
			AgainstBase => "AgainstBase"
			Commit(sha) => "commit:${sha}"
		}

	## Takes a Review view's card of `path` coming on screen or leaving it:
	## the file in view is the first on screen, once a file scrolled to is.
	card_seen : State, { pane_id : Str, path : Str }, Bool -> State
	card_seen = |state, { pane_id, path }, on_screen| {
		files =
			match Model.review_files(state, Model.pane(state, pane_id)) {
				Files(listed) => listed.map(|file| file.path)
				Loading => []
			}
		was = Model.review_focus(state)
		{ desk, focused: in_view } = ReviewDesk.seen_card(state.review_desk, files, was, { path, on_screen })
		{ ..state, review_desk: desk, sub_focus: if (in_view == was or in_view.is_empty()) state.sub_focus else File(in_view) }
	}

	## The state as a Review view's cards read it: without what changes
	## often and they never read, such as the text typed in the composer,
	## the timelines, the polls and which cards are on screen, so the view
	## makes its cards again only when something they show changes (see
	## `Liton.review_view`).
	review_source : State -> State
	review_source = |state| {
		desk = state.review_desk
		{
			..state,
			composer: { ..state.composer, text: "" },
			timelines: [],
			texts: [],
			now: 0,
			poll: { serial: 0, subjects: [], topics: [] },
			polling: Bool.False,
			poll_again: Bool.False,
			cursors: [],
			drafts: [],
			review_desk: { ..desk, seen: [], scroll: { serial: 0, refs: [] }, scrolling_to: "" },
			sub_focus: match state.sub_focus {
				File(_) => None
				other => other
			},
		}
	}

	## A file of a Review pane as a card: what its diff's rows are made from,
	## its diff's (`diff_code`) annotated (`annotate`) with the hunk focused
	## marked (`hunk_marked`), or why it shows none (`note`), and whether it
	## is marked viewed.
	ReviewCard : { path : Str, file : WorkspaceGit.File, diff : CardDiff, annotation : Annotation, focused_hunk : Str, note : [Loading, Said(Str)], viewed : Bool }

	## A Review card's diff, in a layout, "Split" or not.
	CardDiff : { layout : Str, path : Str, hunks : List(WorkspaceGit.Hunk) }

	## The files of a Review pane's scope as cards, in the order the scope
	## lists them, once its poll answers.
	review_cards : State, Pane -> [Cards(List(ReviewCard)), Loading]
	review_cards = |state, shown| {
		context = Model.context_of(state, shown)
		scope = state.review_desk.scope
		card = |file| {
			hunks = state.git_hunks.find_first(|known| known.context == context and known.scope == scope and known.path == file.path)
			diff = { layout: Model.option(shown, "diff_layout"), path: file.path, hunks: hunks.map_ok(|known| known.hunks) ?? [] }
			note =
				match (file.body, hunks) {
					(Binary, _) => Said("A binary file.")
					(TooLarge, _) => Said("Too large to show.")
					(Text, Err(_)) => Loading
					(Text, Ok(_)) => Said("")
				}
			{ path: file.path, file, diff, annotation: Model.annotation(state, shown, { path: file.path, scope: Model.review_scope(scope) }), focused_hunk: Model.hunk_focused(state, shown, file.path), note, viewed: Model.viewed_file(state, shown, file.path) }
		}
		match Model.review_files(state, shown) {
			Files(files) => Cards(files.map(card))
			Loading => Loading
		}
	}

	## Opens a Workspaces pane's form: from a workspace's row, or a session's
	## alone in its workspace, to start an agent there of the first kind its
	## provider starts; from a project's,
	## to create a workspace of it, and from the pane's header (`key` ""), of
	## the first project. Other rows open none.
	open_form : State, { pane_id : Str, key : Str } -> State
	open_form = |state, { pane_id, key }| {
		project = if (key.is_empty()) state.workspaces.projects.first() else state.workspaces.projects.find_first(|listed| "group:${listed.id}" == key)
		placed = |session_id| state.workspaces.workspaces.find_first(|listed| listed.session_ids.contains(session_id)).map_ok(|listed| Workspace(listed.id)) ?? Session(session_id)
		match (Context.from_str(key).map_ok(|context| if (context == Session(key)) placed(key) else context), project) {
			(Ok(Workspace(workspace_id)), _) => { ..state, form: { ..Model.closed_form, pane: pane_id, kind: Agent, place: workspace_id, agent: Model.agent_kinds(state, workspace_id).first() ?? "" } }
			(_, Ok(picked)) => { ..state, form: { ..Model.closed_form, pane: pane_id, kind: Workspace, place: picked.id } }
			_ => state
		}
	}

	## The kinds of agent the provider of a workspace starts.
	agent_kinds : State, Str -> List(Str)
	agent_kinds = |state, workspace_id| {
		provider = state.workspaces.workspaces.find_first(|listed| listed.id == workspace_id).map_ok(|listed| listed.provider) ?? ""
		state.agents.keep_if(|kind| kind.provider == provider).map(|kind| kind.agent)
	}

	## What the form's agent offers, each a value and its label: its models,
	## its modes and the thinking levels of the model picked, or else of its
	## default one; and what each "" picks, by its label.
	form_choices : State, Form -> { models : List({ value : Str, label : Str }), modes : List({ value : Str, label : Str }), levels : List({ value : Str, label : Str }), defaults : { model : Str, mode : Str, thinking : Str } }
	form_choices = |state, form| {
		provider = state.workspaces.workspaces.find_first(|listed| listed.id == form.place).map_ok(|listed| listed.provider) ?? ""
		kind = state.agents.find_first(|offered| offered.provider == provider and offered.agent == form.agent)
		models = kind.map_ok(|offered| offered.models ?? []) ?? []
		modes = kind.map_ok(|offered| offered.modes ?? []) ?? []
		default_model = models.find_first(|offered| offered.default)
		picked = if (form.model.is_empty()) default_model else models.find_first(|offered| offered.id == form.model)
		levels = picked.map_ok(|offered| offered.thinking) ?? []
		default_mode = kind.map_ok(|offered| offered.default_mode ?? "") ?? ""
		said = |label| if (label.is_empty()) "Default" else "${label} (default)"
		{
			models: models.map(|offered| { value: offered.id, label: offered.label }),
			modes: modes.map(|offered| { value: offered.id, label: offered.label }),
			levels: levels.map(|level| { value: level.id, label: level.label }),
			defaults: {
				model: said(default_model.map_ok(|offered| offered.label) ?? ""),
				mode: said(modes.find_first(|offered| offered.id == default_mode).map_ok(|offered| offered.label) ?? ""),
				thinking: said(levels.find_first(|level| level.default).map_ok(|level| level.label) ?? ""),
			},
		}
	}

	## The form with another kind of agent picked, its model, mode and
	## thinking level back to that agent's defaults; or another model, its
	## thinking level too unless the model has it.
	pick_agent : Form, Str -> Form
	pick_agent = |form, agent| if (agent == form.agent) form else { ..form, agent, model: "", mode: "", thinking: "" }

	pick_model : State, Form, Str -> Form
	pick_model = |state, form, model| {
		picked = { ..form, model }
		if (Model.form_choices(state, picked).levels.any(|level| level.value == form.thinking)) picked else { ..picked, thinking: "" }
	}

	## Starts the agent or creates the workspace the form describes, shown
	## at once as starting, and closes the form. An agent is focused, so the
	## chat shows it starting.
	submit_form : State -> State
	submit_form = |state| {
		form = { ..state.form, failed: "" }
		serial = state.call_outbox.serial + 1
		optional = |text| if (text.trim().is_empty()) Err(Missing) else Ok(text.trim())
		prompt = form.prompt.trim()
		if form.kind == Agent {
			call : { capability : Str, request : Chat.Request }
			call = { capability: "chat.v1", request: Create({ place: Workspace(form.place), agent: form.agent, model: optional(form.model), mode: optional(form.mode), thinking: optional(form.thinking), prompt }) }
			title = if (prompt.is_empty()) "New ${form.agent} agent" else prompt.split_on("\n").first() ?? prompt
			started = { ..state, form: Model.closed_form, creating: state.creating.append({ serial, form, title, id: "" }), call_outbox: { serial, key: call.capability, text: Json.to_str(call) }, start_choice: { agent: form.agent, model: form.model }, notice: "" }
			if (form.agent.is_empty()) { ..state, form: { ..form, failed: "Pick a kind of agent." } } else Model.open(started, Session(Model.starting_key(serial)))
		} else {
			call : { capability : Str, request : Workspaces.Request }
			call = { capability: "workspaces.v1", request: Create({ project_id: form.place, kind: if (form.worktree) Worktree else Checkout, branch: optional(form.branch) }) }
			title = optional(form.branch) ?? "New workspace"
			{ ..state, form: Model.closed_form, creating: state.creating.append({ serial, form, title, id: "" }), call_outbox: { serial, key: call.capability, text: Json.to_str(call) }, notice: "" }
		}
	}

	## What a creation is named by until the daemon answers with its id.
	starting_key : U64 -> Str
	starting_key = |serial| "starting:${serial.to_str()}"

	## What names a creation: its id, or until the daemon answers, its
	## `starting_key`.
	created_id : Creating -> Str
	created_id = |creating| if (creating.id.is_empty()) Model.starting_key(creating.serial) else creating.id

	## Whether `id` names a session or workspace started that no listing has
	## yet.
	starting : State, Str -> Bool
	starting = |state, id| state.creating.any(|creating| Model.created_id(creating) == id) and !state.sessions.any(|listed_session| listed_session.id == id) and !state.workspaces.workspaces.any(|workspace| workspace.id == id)

	## Takes the daemon's answer to a creation: its id, which a focus on it
	## follows, until a listing has it; refused, it is gone, with why, and
	## its form back as it was.
	created : State, U64, Str -> State
	created = |state, serial, text| {
		answered : Try(Protocol.Answer([Started({ session_id : Str }), Created({ workspace_id : Str }), Rejected(Str)]), _)
		answered = Json.parse(text)
		made = match answered {
			Ok(Ok(Started({ session_id }))) => Ok(session_id)
			Ok(Ok(Created({ workspace_id }))) => Ok(workspace_id)
			Ok(Ok(Rejected(reason))) => Err(reason)
			Ok(Err({ message, .. })) => Err(message)
			Err(_) => Err("The daemon did not answer.")
		}
		was = Session(Model.starting_key(serial))
		match (made, state.creating.find_first(|creating| creating.serial == serial)) {
			(Ok(id), _) => Model.poll({ ..state, creating: state.creating.map(|creating| if (creating.serial == serial) { ..creating, id } else creating), focus: Model.refocused(state, was, Session(id)), workspace_views: state.workspace_views.map(|views| if (views.session == Model.starting_key(serial)) { ..views, shown: if (views.shown == Session(views.session)) Session(id) else views.shown, session: id } else views) })
			(Err(reason), Ok(undone)) => { ..state, creating: state.creating.drop_if(|creating| creating.serial == serial), form: { ..undone.form, failed: reason }, notice: reason, focus: Model.refocused(state, was, Workspace(undone.form.place)) }
			(Err(_), Err(_)) => state
		}
	}

	## The rooms as the daemon last listed them, with the channels made,
	## edited, archived and restored, and the joins and leaves, on their way
	## applied.
	rooms_listed : State -> List(Rooms.Room)
	rooms_listed = |state| {
		joined = |listed, room_id, member| listed.map(|room| if (room.id == room_id) { ..room, joined: member } else room)
		state.room_asks.fold(
			ChannelDesk.shown_rooms(state.rooms, state.rooms_archived, state.people.asked.map(|asked| asked.request)),
			|listed, asked|
				match asked.request {
					Join({ room_id }) => joined(listed, room_id, Bool.True)
					Leave({ room_id }) => joined(listed, room_id, Bool.False)
					_ => listed
				},
		)
	}

	## The archived rooms as the daemon last listed them, with those archived
	## and restored on their way applied.
	archived_listed : State -> List(Rooms.Room)
	archived_listed = |state| ChannelDesk.shown_archived(state.rooms_archived, state.rooms, state.people.asked.map(|asked| asked.request))

	## Whether the person asking may make, edit and delete channels: whoever
	## people.v1 is offered to, as it is to make rooms.
	manages_channels : State -> Bool
	manages_channels = |state| state.capabilities.contains(Capability.people_v1) and !state.locked

	## Opens the channel dialog `dialog`, closing the menu that opened it.
	open_channel : State, ChannelDesk.Dialog -> State
	open_channel = |state, dialog| {
		room_id =
			match dialog {
				Editing(shown) | Deleting(shown) => shown
				_ => ""
			}
		{ ..state, channel: ChannelDesk.opened(dialog, Model.room_of(state, room_id)), menu: "" }
	}

	## The channel dialog changed by `change`, without why it failed.
	with_channel : State, (ChannelDesk.Form -> ChannelDesk.Form) -> State
	with_channel = |state, change| { ..state, channel: { ..change(state.channel), failed: "" } }

	## Sends what the channel dialog asks, shown at once: a channel made
	## opens; or says why it can't be sent.
	save_channel : State -> State
	save_channel = |state| {
		form = state.channel
		room_id =
			match form.dialog {
				Editing(shown) | Deleting(shown) => shown
				_ => ""
			}
		match ChannelDesk.request_of(form, Model.room_of(state, room_id)) {
			Err(why) => { ..state, channel: { ..form, failed: why } }
			Ok(CreateRoom(made)) => Model.open(Model.ask_people({ ..state, channel: ChannelDesk.closed }, CreateRoom(made)), Room(People.room_id(made.name)))
			Ok(request) => Model.ask_people({ ..state, channel: ChannelDesk.closed }, request)
		}
	}

	## Shows or hides the archived channels under Rooms panes' rooms, asking
	## for them at once.
	toggle_archived : State -> State
	toggle_archived = |state| Model.poll({ ..state, archived_shown: !state.archived_shown })

	## Opens Settings' People adding an agent into the room `room_id`.
	add_agent_to : State, Str -> State
	add_agent_to = |state, room_id| {
		opened = Model.open_agent(Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "people"), "")
		{ ..opened, people: { ..opened.people, agent: { ..opened.people.agent, rooms: [room_id] } }, menu: "" }
	}

	## The rooms a Rooms pane lists, those whose name or topic has what is
	## typed in its search, under a heading of their kind: channels, forums,
	## announcements, then direct messages. A row's key is the room's id, or
	## a heading's `kind:` and its title.
	room_rows : State -> List(RoomRow)
	room_rows = |state| {
		typed = state.room_search.trim().with_ascii_lowercased()
		matches = |room| room.name.with_ascii_lowercased().contains(typed) or (room.topic ?? "").with_ascii_lowercased().contains(typed)
		listed = Model.rooms_listed(state).keep_if(matches)
		[(Channel, "Channels"), (Forum, "Forums"), (Announce, "Announcements"), (Direct, "Direct messages")].join_map(
			|(kind, title)|
				match listed.keep_if(|room| room.kind == kind) {
					[] => []
					rooms => rooms.map(|room| { key: room.id, heading: "", room }).prepend({ key: "kind:${title}", heading: title, room: Rooms.room({ id: "", provider: "", name: "", kind }) })
				},
		)
	}

	## Takes whether a room's row is in view.
	room_seen : State, Str, Bool -> State
	room_seen = |state, room_id, in_view| {
		others = state.rooms_out_of_view.drop_if(|out| out == room_id)
		{ ..state, rooms_out_of_view: if (in_view) others else others.append(room_id) }
	}

	## The unread rooms whose rows are out of view, as Rooms lists them.
	unread_out_of_view : State -> List(Str)
	unread_out_of_view = |state| {
		has_unread = |room|
			match room.unread {
				Counted({ messages, mentions }) => messages > 0 or mentions > 0
				Unknown => Bool.False
			}
		Model.room_rows(state).keep_if(|row| row.heading.is_empty() and has_unread(row.room) and state.rooms_out_of_view.contains(row.key)).map(|row| row.key)
	}

	## Scrolls the first unread room out of view into it, focusing its row.
	show_unread : State -> State
	show_unread = |state|
		match Model.unread_out_of_view(state) {
			[first, ..] => { ..state, jump: { serial: state.jump.serial + 1, panel: "room-${first}", replace: "", push: "" } }
			[] => state
		}

	## Whether a join or leave of a room is on its way.
	joining : State, Str -> Bool
	joining = |state, room_id| state.room_asks.any(|asked| asked.request == Join({ room_id: room_id }) or asked.request == Leave({ room_id: room_id }))

	## Joins a room you aren't in, or leaves one you are, shown at once.
	toggle_joined : State, Str -> State
	toggle_joined = |state, room_id|
		match Model.rooms_listed(state).find_first(|room| room.id == room_id) {
			Ok(room) if !Model.joining(state, room_id) => Model.ask_rooms(state, if (room.joined) Leave({ room_id: room_id }) else Join({ room_id: room_id }))
			_ => state
		}

	## What Room pane `pane_id` shows: the room in its context and the thread
	## open in it.
	room_pane : State, Str -> RoomPane
	room_pane = |state, pane_id| {
		room_id =
			match Model.context_of(state, Model.pane(state, pane_id)) {
				Room(shown) => shown
				_ => ""
			}
		root =
			match state.sub_focus {
				Thread(thread) if thread.room_id == room_id and !room_id.is_empty() => thread.root
				_ => ""
			}
		{ pane: pane_id, room_id, root }
	}

	## Opens a thread of the room a Room or Thread pane shows, by its root,
	## or closes it with "": in a Thread pane, shown at once, or else beside
	## the room. Closed, the Thread pane hides, and a narrow screen shows
	## the room again.
	open_thread : State, { pane_id : Str, root : Str } -> State
	open_thread = |state, { pane_id, root }| {
		threaded = { ..state, sub_focus: if (root.is_empty()) None else Thread({ room_id: Model.room_pane(state, pane_id).room_id, root }) }
		back_to_room = |closed| Model.tiles_in_order(closed).find_first(|tile| tile.panes.any(|shown| shown.widget == "room")).map_ok(|tile| Model.jump_to(closed, tile.id, Replace)) ?? closed
		match Model.panes(state).find_first(|shown| shown.widget == "thread") {
			Ok(inspector) if root.is_empty() => if (Model.pane_visible(state, inspector.id)) back_to_room(Model.put_away(threaded, inspector.id)) else threaded
			Ok(inspector) => Model.reveal(threaded, inspector.id)
			Err(NotFound) => threaded
		}
	}

	## Whether the layout has a Thread pane, where a room's thread opens.
	threads_apart : State -> Bool
	threads_apart = |state| Model.panes(state).any(|shown| shown.widget == "thread")

	## Shows the first Rooms pane and focuses its search.
	focus_rooms : State -> State
	focus_rooms = |state|
		match Model.panes(state).find_first(|shown| shown.widget == "rooms") {
			Ok(rooms) => {
				revealed = Model.reveal(state, rooms.id)
				{ ..revealed, jump: { ..revealed.jump, serial: revealed.jump.serial + 1, panel: "rooms-search" } }
			}
			Err(NotFound) => state
		}

	## Hides a pane until `reveal` shows it again, and its drawer while it
	## shows no other.
	put_away : State, Str -> State
	put_away = |state, pane_id| {
		hid = Model.hide_pane(state, pane_id)
		{ ..hid, hidden: hid.hidden.drop_if(|hidden_id| hidden_id == pane_id).append(pane_id) }
	}

	## Shows a pane: not hidden, its tab forward and its drawer open, and on
	## a narrow screen, its panel.
	reveal : State, Str -> State
	reveal = |state, pane_id|
		match Model.tile_of(state, pane_id) {
			Ok(tile) => {
				slot = Model.slot_of(state, tile.id)
				Model.jump_to(Model.activate_tab({ ..state, hidden: state.hidden.drop_if(|hidden_id| hidden_id == pane_id), collapsed: state.collapsed.drop_if(|collapsed| collapsed == slot) }, pane_id), tile.id, Push)
			}
			Err(NotFound) => state
		}

	## A room as listed, or as its id alone tells.
	room_of : State, Str -> Rooms.Room
	room_of = |state, room_id| Model.rooms_listed(state).find_first(|room| room.id == room_id) ?? Rooms.room({ id: room_id, provider: "", name: room_id, kind: Channel })

	## The entries of a room's messages, or of a thread in it by its root.
	room_log : State, Str, Str -> List(Rooms.Entry)
	room_log = |state, room_id, root| state.room_logs.find_first(|log| log.room_id == room_id and log.root == root).map_ok(|log| log.entries) ?? []

	## Whether a room's messages, or a thread's, have arrived.
	room_loaded : State, Str, Str -> Bool
	room_loaded = |state, room_id, root| state.room_logs.any(|log| log.room_id == room_id and log.root == root)

	## A room's or thread's log with the entries after those it has.
	logged : State, Str, Str, List(Rooms.Entry) -> State
	logged = |state, room_id, root, arrived| {
		known = Model.room_log(state, room_id, root)
		last = known.last().map_ok(|entry| entry.sequence) ?? 0
		{ ..state, room_logs: state.room_logs.drop_if(|log| log.room_id == room_id and log.root == root).append({ room_id, root, entries: known.concat(arrived.keep_if(|entry| entry.sequence > last)) }) }
	}

	## The members the UI has of room `room_id`.
	room_members_of : State, Str -> List(Rooms.Member)
	room_members_of = |state, room_id| state.room_members.find_first(|known| known.room_id == room_id).map_ok(|known| known.members) ?? []

	## A room's members as a Members pane lists them: people, then agents,
	## each by name, with how present, their role unless a plain member's,
	## and whose agent each is, where its provider verified it.
	room_people : State, Str -> List({ id : Str, name : Str, initial : Str, agent : Bool, presence : Str, detail : Str })
	room_people = |state, room_id| {
		me = Model.room_of(state, room_id).me ?? ""
		person = |member| {
			owner =
				match member.kind {
					Agent({ owner: Ok(owner_id) }) => if (owner_id == me) "yours" else "${Model.room_member(state, room_id, owner_id).name}'s"
					_ => ""
				}
			role =
				match member.role {
					Owner => "owner"
					Admin => "admin"
					Guest => "guest"
					Member => ""
				}
			presence =
				match member.presence {
					Online => "online"
					Away => "away"
					Offline => "offline"
					Unknown => ""
				}
			{ id: member.id, name: member.name, initial: Model.initial_of(member.name), agent: member.kind != Person, presence, detail: Str.join_with([if (member.id == me) "you" else "", role, owner].drop_if(Str.is_empty), " · ") }
		}
		members = Model.room_members_of(state, room_id)
		members.keep_if(|member| member.kind == Person).concat(members.drop_if(|member| member.kind == Person)).map(person)
	}

	## The notes of the room `room_id`, as a Members pane shows them, each
	## by whom: those added, rewritten or deleted (`SaveNote`) shown so at
	## once, pending, until the daemon has them or refuses.
	room_notes_shown : State, Str -> List({ id : Str, text : Str, by : Str, pending : Bool })
	room_notes_shown = |state, room_id| {
		kept = (state.room_notes.find_first(|known| known.room_id == room_id).map_ok(|known| known.notes) ?? []).map(|note| { id: note.id, text: note.text, by: Model.room_member(state, room_id, note.by).name, pending: Bool.False })
		state.room_asks.fold(
			kept,
			|shown, asked|
				match asked.request {
					SaveNote({ room_id: of_room, note_id: "", text }) if of_room == room_id => shown.append({ id: "saving-${asked.serial.to_str()}", text, by: "saving…", pending: Bool.True })
					SaveNote({ room_id: of_room, note_id, text: "" }) if of_room == room_id => shown.drop_if(|note| note.id == note_id)
					SaveNote({ room_id: of_room, note_id, text }) if of_room == room_id => shown.map(|note| if (note.id == note_id) { ..note, text, by: "saving…", pending: Bool.True } else note)
					_ => shown
				},
		)
	}

	## Adds the note a Members pane's field writes to the room it follows,
	## shown at once.
	add_room_note : State, Str -> State
	add_room_note = |state, pane_id| {
		key = "${pane_id}/note"
		text = Model.draft(state, key).trim()
		room_id = Model.room_pane(state, pane_id).room_id
		if (text.is_empty() or room_id.is_empty()) { ..state, notice: "Write the note." } else Model.ask_rooms(Model.set_draft(state, key, ""), SaveNote({ room_id, note_id: "", text }))
	}

	## A name's first letter, capitalised, for its avatar.
	initial_of : Str -> Str
	initial_of = |name| {
		letter = Str.from_utf8_lossy(name.to_utf8().take_first(1)).with_ascii_uppercased()
		if (letter.is_empty()) "?" else letter
	}

	## The members of the room a Room or Thread pane shows, as a message
	## @mentions them: a chip, an agent's marked.
	mention_classes : Str, State -> List({ name : Str, class : Str })
	mention_classes = |pane_id, state| Model.room_members_of(state, Model.room_pane(state, pane_id).room_id).map(|member| { name: member.name, class: if (member.kind == Person) "mention" else "mention agent" })

	## Shows the Members pane, or hides it while it shows.
	toggle_members : State -> State
	toggle_members = |state|
		match Model.panes(state).find_first(|shown| shown.widget == "members") {
			Ok(members) => if (Model.pane_visible(state, members.id)) Model.put_away(state, members.id) else Model.reveal(state, members.id)
			Err(NotFound) => state
		}

	## A room's member as its members topic tells, or as its id alone does.
	room_member : State, Str, Str -> Rooms.Member
	room_member = |state, room_id, member_id| Model.room_members_of(state, room_id).find_first(|known| known.id == member_id) ?? { id: member_id, provider: "", name: member_id, picture: Err(Missing), kind: Person, role: Member, presence: Unknown }

	## The names of the other members of the room the draft under `key` is
	## for (as `send_to_room` takes it) that start with the mention `written`
	## ends with, such as Scout for "@sc"; none if it ends with none.
	mention_choices : State, Str, Str -> List(Str)
	mention_choices = |state, key, written| {
		room_id = Model.room_pane(state, key.drop_suffix("/thread")).room_id
		me = Model.room_of(state, room_id).me ?? ""
		match mention_typed(written) {
			Ok({ typed, .. }) => Model.room_members_of(state, room_id).keep_if(|member| member.id != me and member.name.with_ascii_lowercased().starts_with(typed.with_ascii_lowercased())).map(|member| member.name)
			Err(NoMention) => []
		}
	}

	## Mentions a member as @Name in place of the mention a draft ends with.
	mention : State, { key : Str, name : Str } -> State
	mention = |state, { key, name }|
		match mention_typed(Model.draft(state, key)) {
			Ok({ before, .. }) => { ..Model.set_draft(state, key, "${before}@${name} "), drafts_rewritten: { pane: key, count: state.drafts_rewritten.count + 1 } }
			Err(NoMention) => state
		}

	## The ids of a room's members a message mentions as @Name.
	mentioned : State, Str, Str -> List(Str)
	mentioned = |state, room_id, text| {
		lowered = text.with_ascii_lowercased()
		Model.room_members_of(state, room_id).keep_if(|member| lowered.contains("@${member.name.with_ascii_lowercased()}")).map(|member| member.id)
	}

	## The top-level messages of the room a Rooms pane opened, by their times.
	room_lines : State, Str -> List(RoomLine)
	room_lines = |state, pane_id| {
		room_id = Model.room_pane(state, pane_id).room_id
		log = Model.room_log(state, room_id, "")
		threads = Rooms.threads(log)
		grouped(by_time(Rooms.messages(log).keep_if(|posted| posted.place == TopLevel)).map(|posted| { ..Model.room_line(state, posted, threads), threaded: Bool.True }).concat(Model.sending_lines(state, room_id, "")))
	}

	## The thread a Rooms pane opened: its top-level message, then its
	## replies by their times. An agent's last message there, if it says why
	## it couldn't answer, offers to retry while the agent doesn't type.
	thread_lines : State, Str -> List(RoomLine)
	thread_lines = |state, pane_id| {
		{ room_id, root, .. } = Model.room_pane(state, pane_id)
		log = Model.room_log(state, room_id, root)
		posted = Rooms.messages(Model.room_log(state, room_id, "")).keep_if(|message| message.id == root).concat(by_time(Rooms.messages(log).keep_if(|message| message.place != TopLevel)))
		agents_typing = Model.typists(state, room_id, root)
		retrying = |message_id| state.room_asks.any(|asked| asked.request == Retry({ room_id, message_id }))
		offered = |message| if (!Rooms.failed(log, message.id) or agents_typing.contains(message.author) or posted.drop_if(|later| later.author != message.author).last().map_ok(|last| last.id) != Ok(message.id)) "" else if (retrying(message.id)) "Retrying…" else "Retry"
		grouped(posted.map(|message| { ..Model.room_line(state, message, []), retry: offered(message) }).concat(Model.sending_lines(state, room_id, root)))
	}

	## Asks the agent whose message in the thread a Rooms pane opened says
	## why it couldn't answer to answer again, shown at once as retrying.
	retry_reply : State, { pane_id : Str, message_id : Str } -> State
	retry_reply = |state, { pane_id, message_id }| Model.ask_rooms(state, Retry({ room_id: Model.room_pane(state, pane_id).room_id, message_id }))

	## The agents typing in the thread a Rooms pane opened, each with how
	## long it has worked on its turn and its latest steps, the latest
	## first, as it last said (`Working`), and whether you asked it to
	## stop.
	thread_progress : State, Str -> List(Progress)
	thread_progress = |state, pane_id| {
		{ room_id, root, .. } = Model.room_pane(state, pane_id)
		said = Rooms.working(Model.room_log(state, room_id, root))
		Model.typists(state, room_id, root).keep_oks(
			|member_id| {
				member = Model.room_member(state, room_id, member_id)
				progress = said.find_first(|told| told.member == member_id)
				if member.kind == Person {
					Err(NotAgent)
				} else {
					Ok({
						member: member_id,
						name: member.name,
						working: progress.map_ok(|told| Model.working_for(state, told.since)) ?? "",
						steps: (progress.map_ok(|told| told.steps) ?? []).fold([], |latest_first, step| [step].concat(latest_first)).map_with_index(|text, index| { key: index.to_str(), text }),
						stopping: state.room_asks.any(|asked| asked.request == Stop({ room_id, root, member: member_id })),
					})
				}
			},
		)
	}

	## How long an agent has worked since `since`, as "Working for 12 s" or
	## "Working for 3 min"; "" before the clock is known.
	working_for : State, Str -> Str
	working_for = |state, since|
		match epoch_ms(since) {
			Ok(at) if state.now > 0 => {
				seconds = if (state.now > at) (state.now - at) // 1_000 else 0
				if (seconds < 60) "Working for ${seconds.to_str()} s" else "Working for ${(seconds // 60).to_str()} min"
			}
			_ => ""
		}

	## Stops the turn of the agent `member` in the thread a Rooms pane
	## opened, shown at once as stopping.
	stop_agent : State, { pane_id : Str, member : Str } -> State
	stop_agent = |state, { pane_id, member }| {
		{ room_id, root, .. } = Model.room_pane(state, pane_id)
		Model.ask_rooms(state, Stop({ room_id, root, member }))
	}

	## The messages sent to a room's top level, or to a thread by its root,
	## that no log has posted yet.
	sending_lines : State, Str, Str -> List(RoomLine)
	sending_lines = |state, room_id, root| {
		me = Model.room_of(state, room_id).me ?? ""
		state.room_asks.keep_oks(
			|asked|
				match asked.request {
					Send(sent) if sent.room_id == room_id and (if (root.is_empty()) sent.place == TopLevel else sent.place != TopLevel and Rooms.root_of(Rooms.message({ id: "", room_id, author: me, text: "", time: "", place: sent.place, mentions: [] })) == root) => {
						line = Model.room_line(state, Rooms.message({ id: "sending:${asked.serial.to_str()}", room_id, author: me, text: sent.text, time: "", place: sent.place, mentions: sent.mentions }), [])
						Ok({ ..line, author: if (Model.room_members_of(state, room_id).any(|member| member.id == me)) line.author else "You", status: if (asked.failed.is_empty()) "Sending…" else "Not sent: ${asked.failed}", failed: !asked.failed.is_empty(), serial: asked.serial, files: (sent.files ?? []).map_with_index(|file, index| { key: index.to_str(), name: Model.attachment_name(file), href: "", image: Bool.False }) })
					}
					_ => Err(NotSent)
				},
		)
	}

	## A message of a room as a line of its timeline (see `RoomLine`).
	room_line : State, Rooms.Message, List(Rooms.Thread) -> RoomLine
	room_line = |state, posted, threads| {
		author = Model.room_member(state, posted.room_id, posted.author)
		me = Model.room_of(state, posted.room_id).me ?? ""
		thread = threads.find_first(|summary| summary.root == posted.id) ?? { root: posted.id, replies: 0, last_reply: Err(Missing), participants: [] }
		{
			id: posted.id,
			author: author.name,
			initial: Model.initial_of(author.name),
			agent: author.kind != Person,
			continued: Bool.False,
			ago: Model.ago(state, posted.time),
			time: posted.time,
			text: posted.text,
			edited: posted.edited,
			deleted: posted.deleted,
			reactions: Model.reactions_shown(state, posted, me),
			threaded: Bool.False,
			replies: thread.replies,
			repliers: Str.join_with(thread.participants.map(|member_id| Model.room_member(state, posted.room_id, member_id).name), ", "),
			participants: thread.participants.map(|member_id| Model.room_member(state, posted.room_id, member_id)).map(|member| { name: member.name, initial: Model.initial_of(member.name), agent: member.kind != Person }),
			working: Str.join_with(Model.thread_working(state, posted, thread), ", "),
			last_reply: thread.last_reply.map_ok(|time| Model.ago(state, time)) ?? "",
			status: "",
			failed: Bool.False,
			serial: 0,
			retry: "",
			files: (posted.files ?? []).map(|file| { key: file.id, name: file.name, href: "/liton/v1/room-files/${file.id}", image: file.mime_type.starts_with("image/") and !file.mime_type.starts_with("image/svg") }),
		}
	}

	## A message's reactions with yours on their way applied.
	reactions_shown : State, Rooms.Message, Str -> List({ emoji : Str, count : U64, mine : Bool, pending : Bool })
	reactions_shown = |state, posted, me| {
		reacting = state.room_asks.keep_oks(
			|asked|
				match asked.request {
					React({ message_id, emoji, .. }) if message_id == posted.id => Ok({ emoji, by: me, added: Bool.True })
					Unreact({ message_id, emoji, .. }) if message_id == posted.id => Ok({ emoji, by: me, added: Bool.False })
					_ => Err(NotReacting)
				},
		)
		reacting.fold(posted.reactions, Rooms.reacted).map(|reaction| { emoji: reaction.emoji, count: reaction.by.len(), mine: reaction.by.contains(me), pending: reacting.any(|asked| asked.emoji == reaction.emoji) })
	}

	## A message's files with one name but for its extension, as an agent
	## attaches one result as .xlsx, .pdf and .docx: one item named without
	## the extension, each file a format by its extension; a file alone
	## keeps its whole name. `preview` is where a format shows in place
	## (`Model.previewed`), "" for nowhere.
	FileGroup : { key : Str, name : Str, formats : List({ key : Str, extension : Str, name : Str, href : Str, preview : Str, image : Bool }) }

	## The files of a message as items (`FileGroup`), in their order.
	file_groups : List({ key : Str, name : Str, href : Str, image : Bool }) -> List(FileGroup)
	file_groups = |files| {
		split = |name|
			match name.split_last(".") {
				Ok({ before, after }) if before != "" => (before, after)
				_ => (name, "")
			}
		folded = files.fold(
			[],
			|groups, file| {
				(base, extension) = split(file.name)
				format = { key: file.key, extension, name: file.name, href: file.href, preview: if (file.href != "" and Model.previewed(file.name)) "${file.href}/preview" else "", image: file.image }
				joins = |group| extension != "" and group.base == base and !group.formats.any(|known| known.extension == extension)
				if (groups.any(joins)) groups.map(|group| if (joins(group)) { ..group, formats: group.formats.append(format) } else group) else groups.append({ key: file.key, base, formats: [format] })
			},
		)
		folded.map(|group| { key: group.key, name: if (group.formats.len() > 1) group.base else group.formats.first().map_ok(|format| format.name) ?? group.base, formats: group.formats })
	}

	## Whether a file shows in place, by its name's extension: a PDF, a
	## spreadsheet, a Word document, a presentation, a ZIP archive or text,
	## as the daemon previews them.
	previewed : Str -> Bool
	previewed = |name| {
		extension = name.split_last(".").map_ok(|parts| parts.after.with_ascii_lowercased()) ?? ""
		["pdf", "xlsx", "xlsm", "docx", "pptx", "zip", "csv", "txt", "md", "json"].contains(extension)
	}

	## Shows a room's file in place under its message, or hides it if shown.
	toggle_room_file : State, Str -> State
	toggle_room_file = |state, file_id| { ..state, room_file_shown: if (state.room_file_shown == file_id) "" else file_id }

	## Copies a link to a message of the room a Room or Thread pane shows,
	## as its context and id name it: `room:<room>/<message>`.
	copy_link : State, { pane_id : Str, message_id : Str } -> State
	copy_link = |state, { pane_id, message_id }| Model.copy(state, { key: "link:${message_id}", text: "${Context.to_str(Room(Model.room_pane(state, pane_id).room_id))}/${message_id}" })

	## Copies a link to a room, as its context names it: `room:<room>`.
	copy_room_link : State, Str -> State
	copy_room_link = |state, room_id| Model.copy(state, { key: "room-link:${room_id}", text: Context.to_str(Room(room_id)) })

	## Reacts to a message in the room a Rooms pane opened with `emoji`, or
	## takes back your reaction if `mine`, shown at once.
	toggle_reaction : State, { pane_id : Str, message_id : Str, emoji : Str, mine : Bool } -> State
	toggle_reaction = |state, { pane_id, message_id, emoji, mine }| {
		room_id = Model.room_pane(state, pane_id).room_id
		Model.ask_rooms(state, if (mine) Unreact({ room_id, message_id, emoji }) else React({ room_id, message_id, emoji }))
	}

	## The members who type in a room's messages, or a thread's: those who
	## said they type there and posted nothing since.
	typists : State, Str, Str -> List(Str)
	typists = |state, room_id, root|
		Model.room_log(state, room_id, root).fold(
			[],
			|so_far, entry|
				match entry.event {
					Typing(typed) => if (so_far.contains(typed.member)) so_far else so_far.append(typed.member)
					Posted(posted) => so_far.drop_if(|typist| typist == posted.author)
					_ => so_far
				},
		)

	## The agents working in a message's thread, by name: those typing in
	## it, and those the message mentions that haven't answered in it, for
	## 10 minutes after it was posted.
	thread_working : State, Rooms.Message, Rooms.Thread -> List(Str)
	thread_working = |state, root, summary| {
		typed = Model.typists(state, root.room_id, root.id)
		awaited = if (state.now > 0 and state.now - (epoch_ms(root.time) ?? 0) < 600_000) root.mentions.drop_if(|member_id| summary.participants.contains(member_id) or typed.contains(member_id)) else []
		typed.concat(awaited).map(|member_id| Model.room_member(state, root.room_id, member_id)).keep_if(|member| member.kind != Person).map(|member| member.name)
	}

	## The agents working in a room, by name: typing in it, or working in
	## one of its threads (`thread_working`).
	agents_working : State, Str -> List(Str)
	agents_working = |state, room_id| {
		log = Model.room_log(state, room_id, "")
		threads = Rooms.threads(log)
		empty = |root| { root, replies: 0, last_reply: Err(Missing), participants: [] }
		typed = Model.typists(state, room_id, "").map(|member_id| Model.room_member(state, room_id, member_id)).keep_if(|member| member.kind != Person).map(|member| member.name)
		in_threads = Rooms.messages(log).keep_if(|posted| posted.place == TopLevel).join_map(|root| Model.thread_working(state, root, threads.find_first(|summary| summary.root == root.id) ?? empty(root.id)))
		typed.concat(in_threads).fold([], |names, name| if (names.contains(name)) names else names.append(name))
	}

	## Who types in a room's messages, or a thread's, as "Scout is typing…".
	typing : State, Str, Str -> Str
	typing = |state, room_id, root| {
		names = Model.typists(state, room_id, root).map(|member_id| Model.room_member(state, room_id, member_id).name)
		match names {
			[] => ""
			[one] => "${one} is typing…"
			_ => "${Str.join_with(names, ", ")} are typing…"
		}
	}

	## Sends the draft of a Rooms pane's room, or of the thread it opened
	## (key "<pane>/thread"), with the files attached to its composer (as
	## `room:<key>`), shown at once as sending, with the members it
	## mentions, and clears it. An empty draft with no files says it needs
	## text.
	send_to_room : State, Str -> State
	send_to_room = |state, key| {
		pane_id = key.drop_suffix("/thread")
		{ room_id, root, .. } = Model.room_pane(state, pane_id)
		text = Model.draft(state, key).trim()
		sent_to = if (key == pane_id) TopLevel else Reply({ root, parent: root })
		attaching = Model.attachments_of(state, "room:${key}").map(|kept| kept.attachment)
		cleared = { ..Model.set_draft(state, key, ""), attachments: state.attachments.drop_if(|kept| kept.pane == "room:${key}"), drafts_rewritten: { pane: key, count: state.drafts_rewritten.count + 1 } }
		mentions = Model.mentioned(state, room_id, text)
		# An agent mentioned answers in minutes: the browser is asked to let
		# liton say when, if it wasn't.
		asked = state.notifications.asked or mentions.any(|member_id| Model.room_member(state, room_id, member_id).kind != Person)
		if (text.is_empty() and attaching.is_empty()) { ..state, notice: "A message needs text." } else Model.ask_rooms({ ..cleared, notifications: { ..cleared.notifications, asked } }, Send({ room_id, text, place: sent_to, mentions, files: if (attaching.is_empty()) Err(Missing) else Ok(attaching) }))
	}

	## Takes the messages for you a poll of rooms.v1's `inbox` brought
	## (`events`) as notifications to show (`Notification`): who said each
	## where, and its first line, or the files it carries.
	inbox_notified : State, List(Protocol.Event) -> State
	inbox_notified = |state, events| {
		shown = events.keep_oks(
			|event|
				match event {
					RoomEntry({ event: Posted(posted), .. }) => {
						author = Model.room_members_of(state, posted.room_id).find_first(|known| known.id == posted.author).map_ok(|known| "${known.name} in ") ?? ""
						first_line = posted.text.split_on("\n").map(Str.trim).drop_if(Str.is_empty).first() ?? ""
						files = Str.join_with((posted.files ?? []).map(|file| file.name), ", ")
						Ok({ tag: posted.id, title: "${author}#${Model.room_of(state, posted.room_id).name}", body: if (first_line.is_empty()) "📎 ${files}" else first_line, room_id: posted.room_id, root: if (posted.place == TopLevel) "" else Rooms.root_of(posted) })
					}
					_ => Err(NotPosted)
				},
		)
		if (shown.is_empty()) state else { ..state, notifications: { ..state.notifications, serial: state.notifications.serial + 1, shown } }
	}

	## Opens the thread of `root` in the room `room_id`, as a notification
	## of a message there clicked asks: the room, and the thread in a
	## Thread pane, or beside it. A message at the room's top level ("")
	## opens the room alone.
	open_room_thread : State, { room_id : Str, root : Str } -> State
	open_room_thread = |state, { room_id, root }| {
		opened = { ..Model.open(state, Room(room_id)), sub_focus: if (root.is_empty()) None else Thread({ room_id, root }) }
		inspector = Model.panes(opened).find_first(|shown| shown.widget == "thread")
		match inspector {
			Ok(shown) if !root.is_empty() => Model.reveal(opened, shown.id)
			_ => opened
		}
	}

	## How many replies for you in the thread of `root`, of the room a
	## Room pane shows, you haven't seen (rooms.v1's `unread_threads`):
	## none while the thread is open.
	thread_mentions : State, { pane_id : Str, root : Str } -> U32
	thread_mentions = |state, { pane_id, root }| {
		room_id = Model.room_pane(state, pane_id).room_id
		if state.sub_focus == Thread({ room_id, root }) {
			0
		} else {
			(Model.room_of(state, room_id).unread_threads ?? []).find_first(|counted| counted.root == root).map_ok(|counted| counted.mentions) ?? 0
		}
	}

	## Sends a message the daemon refused again, or with `again` false gives
	## it up.
	resend : State, { serial : U64, again : Bool } -> State
	resend = |state, { serial, again }| {
		kept = { ..state, room_asks: state.room_asks.drop_if(|asked| asked.serial == serial) }
		match state.room_asks.find_first(|asked| asked.serial == serial) {
			Ok(asked) if again => Model.ask_rooms(kept, asked.request)
			_ => kept
		}
	}

	## Sends a rooms.v1 request, shown at once until the daemon answers.
	ask_rooms : State, Rooms.Request -> State
	ask_rooms = |state, request| {
		serial = state.call_outbox.serial + 1
		{ ..state, room_asks: state.room_asks.append({ serial, request, accepted: 0, message_id: "", failed: "" }), notice: "", call_outbox: { serial, key: "rooms.v1", text: Json.to_str({ capability: "rooms.v1", request }) } }
	}

	## The room a rooms.v1 request is of, "" for none.
	asked_room : Rooms.Request -> Str
	asked_room = |request|
		match request {
			ListRooms => ""
			Send({ room_id, .. }) => room_id
			React({ room_id, .. }) | Unreact({ room_id, .. }) => room_id
			Join({ room_id }) | Leave({ room_id }) | Retry({ room_id, .. }) | Stop({ room_id, .. }) => room_id
			Approve(_) | Drop(_) => ""
			SaveNote({ room_id, .. }) => room_id
		}

	## The replies of an Inbox item's session held for approval, but those
	## approved or dropped meanwhile, which go at once.
	held_shown : State, Attention.Item -> List(Rooms.Held)
	held_shown = |state, item| {
		decided = state.room_asks.keep_oks(
			|asked|
				match asked.request {
					Approve({ held_id, .. }) | Drop({ held_id }) => Ok(held_id)
					_ => Err(Undecided)
				},
		)
		(item.held ?? []).drop_if(|held| decided.contains(held.id))
	}

	## Approves a held reply as its draft says, if edited, or as written.
	approve_held : State, Rooms.Held -> State
	approve_held = |state, held| {
		rewritten = Model.draft(state, "held/${held.id}")
		Model.ask_rooms(state, Approve({ held_id: held.id, text: if (rewritten.trim() == "") held.text else rewritten }))
	}

	## Without the messages sent that a log has posted.
	posted_sent : State -> State
	posted_sent = |state| {
		posted = |message_id|
			state.room_logs.any(
				|log|
					log.entries.any(
						|entry|
							match entry.event {
								Posted(message) => message.id == message_id
								_ => Bool.False
							},
					),
			)
		{ ..state, room_asks: state.room_asks.drop_if(|asked| !asked.message_id.is_empty() and posted(asked.message_id)) }
	}

	## Takes the daemon's answer to a rooms.v1 request: a message sent holds
	## until a log posts it, another request accepted until the poll it asks
	## for shows it; refused, a message stays with why it failed, and another
	## request is undone, with why.
	rooms_answered : State, U64, Str -> State
	rooms_answered = |state, serial, text| {
		answered : Try(Protocol.Answer(Rooms.Response), _)
		answered = Json.parse(text)
		sends = |asked|
			match asked.request {
				Send(_) => asked.serial == serial
				_ => Bool.False
			}
		undone = |reason| { ..state, room_asks: state.room_asks.drop_if(|asked| asked.serial == serial and !sends(asked)).map(|asked| if (sends(asked)) { ..asked, failed: reason } else asked), notice: reason }
		match answered {
			Ok(Ok(Sent({ message_id }))) => Model.poll(Model.posted_sent({ ..state, room_asks: state.room_asks.map(|asked| if (asked.serial == serial) { ..asked, message_id } else asked) }))
			Ok(Ok(Rejected(reason))) => undone(reason)
			Ok(Ok(_)) => Model.poll({ ..state, room_asks: state.room_asks.map(|asked| if (asked.serial == serial) { ..asked, accepted: state.poll.serial + 1 } else asked) })
			Ok(Err({ message, .. })) => undone(message)
			Err(_) => undone("The daemon did not answer.")
		}
	}

	## What a pane's body shows: its widget, a wait for the daemon's manifest,
	## in the main area or a Tiling pane that the daemon connects nothing
	## (`Unconnected`), a placeholder naming what is missing, or in the main
	## area, a diff opened there from Changes.
	## `NoView` is a widget's that liton has no view of yet. A chat showing
	## a workspace's tabs says what to do while there is nothing to chat
	## with, where workspaces are offered: `Welcome` while no workspace is picked, `NoAgents` while the one
	## picked has none.
	Body : [Sessions, Workspaces, History, Schedules, Chat, Inbox, Changes, Files, Review, ReviewFiles, ReviewThreads, Tickets, Ticket, Scopes, Board, Properties, Rooms, Room, Thread, Members, Capabilities, Connecting, Unconnected, Missing, MainDiff, NoView, Welcome, NoAgents]

	## The capabilities a pane's widget needs that no provider supplies, as
	## `ci.v1, ...`.
	missing : State, Pane -> Str
	missing = |state, shown| Str.join_with(Widgets.missing(Widgets.find(shown.widget), state.capabilities).map(Capability.to_str), ", ")

	## What a pane shows (see `Body`).
	body : State, Pane -> Body
	body = |state, shown| {
		if (state.daemon.id.is_empty() and shown.widget != "capabilities")
			Connecting
		else if (state.providers.is_empty() and shown.widget != "capabilities" and (Model.tile_of(state, shown.id).map_ok(|tile| [Main, Free].contains(Model.slot_of(state, tile.id))) ?? Bool.False))
			Unconnected
		else if (!Model.missing(state, shown).is_empty())
			Missing
		else if (shown.id == Model.main_area_pane(state) and !Model.main_diff(state).is_empty())
			MainDiff
		else if (shown.widget == "chat" and state.capabilities.contains(Capability.workspaces_v1) and Model.tile_of(state, shown.id).map_ok(|tile| Ok(tile.id) == Model.workspace_tile(state)) == Ok(Bool.True) and Model.session_of(state, shown).is_empty())
			if (Model.focused(state, [Workspace]) == Session("")) Welcome else NoAgents
		else
			match shown.widget {
				"sessions" => Sessions
				"workspaces" => Workspaces
				"history" => History
				"schedules" => Schedules
				"chat" => Chat
				"inbox" => Inbox
				"changes" => Changes
				"files" => Files
				"review" => Review
				"review-files" => ReviewFiles
				"review-threads" => ReviewThreads
				"tickets" => Tickets
				"ticket" => Ticket
				"ticket-scopes" => Scopes
				"board" => Board
				"ticket-properties" => Properties
				"rooms" => Rooms
				"room" => Room
				"thread" => Thread
				"members" => Members
				"capabilities" => Capabilities
				_ => NoView
			}
	}
}

# A Changes pane's git and review are followed only while it is on screen.
expect {
	state = { ..Model.initial(""), focus: [Session("a")] }
	Model.subjects(state) == [Sessions, Timeline("a"), Items, Changes({ context: Session("a"), scope: Uncommitted }), WorkspaceList, Agents, Threads(Session("a"))] and Model.subjects(Model.toggle_drawer(state, Right)) == [Sessions, Timeline("a"), Items, WorkspaceList, Agents]
}

# A poll follows each topic after its cursor, and takes an entry it has once.
expect {
	sent = Model.poll({ ..Model.initial(""), focus: [Session("a")] })
	entry = Entry({ sequence: 1, event: StatusChanged(Running) })
	answer = [{ capability: "chat.v1", topic: "sessions", cursor: "s", events: [], error: Err(Missing), refreshing: Err(Missing) }, { capability: "chat.v1", topic: "timeline/a", cursor: "1", events: [entry, entry], error: Err(Missing), refreshing: Err(Missing) }]
	answered = Model.polled(sent, sent.poll, answer)
	again = Model.poll(answered)
	Model.entries(answered, "a").len() == 1 and again.poll.topics.take_first(2) == [{ capability: "chat.v1", topic: "sessions", after: "s" }, { capability: "chat.v1", topic: "timeline/a", after: "1" }]
}

# An answer names the provider's choice taken, and Allow or Deny none.
expect {
	plan = { ..Chat.permission({ request_id: "p", tool: "ExitPlanMode", description: "Plan" }), choices: Ok([{ id: "implement", label: "Implement", allows: Bool.True, style: Primary }]) }
	sent = |asked| Model.choices(asked).map(|choice| Model.answer(Model.initial(""), { session_id: "s", request_id: "p", choice }).outbox.request)
	sent(plan) == [AnswerPermission({ session_id: "s", request_id: "p", allowed: Bool.True, choice: Ok("implement") })] and sent({ ..plan, choices: Err(Missing) }) == [AnswerPermission({ session_id: "s", request_id: "p", allowed: Bool.True, choice: Err(Missing) }), AnswerPermission({ session_id: "s", request_id: "p", allowed: Bool.False, choice: Err(Missing) })]
}

# One poll at a time: what is asked meanwhile is sent once it answers, or
# in its place once it has waited a second.
expect {
	sent = Model.poll({ ..Model.initial(""), focus: [Session("a")] })
	meanwhile = Model.follow({ ..sent, focus: [Session("b")] })
	answered = Model.polled(meanwhile, sent.poll, [])
	waiting = Model.follow({ ..Model.tick(sent, 0), focus: [Session("b")] })
	Model.tick(sent, 0).poll.serial == 1 and Model.follow(sent).poll_again == Bool.False and meanwhile.poll.serial == 1 and answered.polling and answered.poll.subjects.contains(Timeline("b")) and waiting.poll.serial == 2 and waiting.poll.subjects.contains(Timeline("b"))
}

expect {
	state = { ..Model.initial(""), focus: [Session("a")] }
	pinned = Model.toggle_pin(state, "pane-2")
	Model.session_of({ ..pinned, focus: [Session("b")] }, Model.pane(pinned, "pane-2")) == "a"
}

expect {
	state = Model.initial("")
	saved = Json.to_str(Model.snapshot(Model.place(state, "pane-4", Beside({ tile: "tile-2", side: Down }))))
	Json.to_str(Model.snapshot(Model.initial(saved))) == saved
}

expect {
	saved = Json.to_str(Model.snapshot(Model.layout(Model.initial(""), Model.tiling)))
	Json.to_str(Model.snapshot(Model.initial(saved))) == saved
}

# A setup's presets replace liton's own, and its starting one shows unless
# the browser kept a layout; a preset is shown until the layout changes.
expect {
	review = { name: "Review", snapshot: { ..Default.tiling.snapshot, grid: Grid.close(Default.tiling.snapshot.grid, "tile-1", |_, _| Bool.True) } }
	fresh = Model.set_up(Model.initial(""), { ..Setup.offered(Setup.empty), presets: [Default.developer, review], default_preset: "Review" })
	kept = Model.set_up(Model.initial(Json.to_str(Model.snapshot(Model.initial("")))), { ..Setup.offered(Setup.empty), presets: [review], default_preset: "Review" })
	fresh.presets.map(|preset| preset.name) == ["Developer", "Review"] and Model.preset_shown(fresh, "Review") and !Model.preset_shown(Model.use_preset(fresh, "Developer"), "Review") and kept.shell == Workbench and kept.presets == [review] and !Model.preset_shown(Model.close_pane(fresh, "pane-2"), "Review")
}

expect Model.set_up(Model.initial(""), Setup.offered(Setup.empty)).presets == Default.setup.presets

expect {
	saved = "{\"version\":1,\"panes\":[{\"id\":\"pane-7\",\"widget\":\"chat\",\"pinned\":\"\"}]}"
	chat = { id: "pane-7", widget: "chat", pinned: "", options: [] }
	Model.restore(saved).map_ok(Model.layout_of) == Ok({ shell: Tiling, grid: Grid.single({ id: "column-1", left: 0, top: 0, right: 1, bottom: 1, active: "pane-7", panes: [chat] }), collapsed: [], hidden: [] }) and Model.initial(saved).next_id == 8
}

expect {
	version_2 : List(Model.OldColumn) -> Str
	version_2 = |columns| {
		old : { version : U32, columns : List(Model.OldColumn) }
		old = { version: 2, columns }
		Json.to_str(old)
	}
	old_columns = old_columns_of(Model.tiling, Bool.False)
	Model.restore(version_2(old_columns.map(|column| { ..column, size: 3 }))).map_ok(Model.layout_of) == Ok(Model.developer) and Model.restore(version_2(old_columns.drop_first(1))).map_ok(|layout| layout.shell) == Ok(Tiling)
}

expect {
	version_3 : { version : U32, shell : Model.Shell, columns : List(Model.OldColumn) }
	version_3 = { version: 3, shell: Workbench, columns: old_columns_of(Model.developer, Bool.True) }
	without_options = { ..Model.developer.grid, tiles: Model.developer.grid.tiles.map(|tile| { ..tile, panes: tile.panes.map(|pane| { ..pane, options: [] }) }) }
	Model.restore(Json.to_str(version_3)) == Ok(Model.snapshot_of({ ..Model.developer, grid: without_options, hidden: [] }))
}

# A Workbench's snapshot loads only if its grid keeps a Workbench's rules.
expect {
	snapshot = Model.snapshot(Model.initial(""))
	Model.restore(Json.to_str(snapshot)) == Ok(snapshot) and Model.restore(Json.to_str({ ..snapshot, grid: Grid.close(snapshot.grid, "tile-3", |_, _| Bool.True) })) == Err(Invalid)
}

expect {
	state = Model.toggle_drawer(Model.set_option(Model.initial(""), "pane-2", "show_status", "false"), Left)
	restored = Model.initial(Json.to_str(Model.snapshot(state)))
	chat = Model.pane(restored, "pane-2")
	restored.collapsed == [Left] and Model.option(chat, "show_status") == "false" and Model.option(chat, "tool_output") == "Folded"
}

expect {
	moved = Model.move_to_slot(Model.toggle_drawer(Model.initial(""), Left), "pane-3", Left)
	laid(moved) == [["pane-1", "pane-3"], ["pane-2", "pane-8"], ["pane-4", "pane-5"]] and moved.grid.tiles.map(|tile| tile.active) == ["pane-3", "pane-2", "pane-4"] and moved.collapsed == []
}

# A pane moved past the grid's edge splits its tile, unless it is alone.
expect {
	state = Model.layout(Model.initial(""), Model.tiling)
	split = Model.move_pane(Model.move_pane(state, "pane-2", Left), "pane-2", Left)
	Model.move_pane(state, "pane-1", Left).grid == state.grid and laid(split) == [["pane-2"], ["pane-1"], ["pane-3"]]
}

# A drop reorders a slot's tabs or moves a pane to another slot it fits, and
# in Tiling into a tile or a new one beside it.
expect {
	state = Model.initial("")
	reordered = Model.place(state, "pane-4", Into({ tile: "tile-3", at: Before("pane-3") }))
	tiling = Model.layout(state, Model.tiling)
	beside = Model.place(tiling, "pane-3", Beside({ tile: "tile-1", side: Left }))
	laid(reordered) == [["pane-1"], ["pane-2", "pane-8"], ["pane-4", "pane-3", "pane-5"]]
		and reordered.grid.tiles.map(|tile| tile.active) == ["pane-1", "pane-2", "pane-4"]
		and laid(Model.place(state, "pane-4", Into({ tile: "tile-2", at: After("pane-2") }))) == [["pane-1"], ["pane-2", "pane-4", "pane-8"], ["pane-3", "pane-5"]]
		and laid(beside) == [["pane-3"], ["pane-1"], ["pane-2"]]
		and beside.active_tile == Model.tile_of(beside, "pane-3").map_ok(|tile| tile.id) ?? ""
		and laid(Model.place(tiling, "pane-1", Into({ tile: "tile-2", at: End }))) == [["pane-2", "pane-1"], ["pane-3"]]
}

# Only a drop that moves a pane where it fits places it: a Workbench's
# drawers split only up or down.
expect {
	state = Model.initial("")
	tiling = Model.layout(state, Model.tiling)
	allowed = |placed, id, wanted| Model.drop_place(placed, id, wanted) == wanted
	allowed(state, "pane-4", Into({ tile: "tile-3", at: Before("pane-3") }))
		and allowed(state, "pane-4", Into({ tile: "tile-2", at: End }))
		and !allowed(state, "pane-2", Into({ tile: "tile-1", at: End }))
		and !allowed(state, "pane-4", Into({ tile: "tile-3", at: End }))
		and !allowed(state, "pane-4", Into({ tile: "tile-3", at: After("pane-4") }))
		and !allowed(state, "pane-4", Beside({ tile: "tile-3", side: Left }))
		and allowed(state, "pane-4", Beside({ tile: "tile-3", side: Down }))
		and allowed(state, "pane-4", Beside({ tile: "tile-2", side: Right }))
		and allowed(tiling, "pane-1", Beside({ tile: "tile-3", side: Right }))
		and !allowed(tiling, "pane-1", Beside({ tile: "tile-1", side: Right }))
		and !allowed(tiling, "pane-1", Into({ tile: "tile-9", at: End }))
}

# The layout's keys focus, move, swap, split, join and resize tiles by the
# one focused, within a Workbench's slots.
expect {
	tiling = { ..Model.layout(Model.initial(""), Model.tiling), focused_pane: "pane-2" }
	developer = { ..Model.initial(""), focused_pane: "pane-3" }
	joined = Model.join_beside(tiling, Left)
	split = Model.split_focused(joined, Down)
	Model.focus_beside(tiling, Right).focused_pane == "pane-3"
		and Model.focus_beside(tiling, Up) == tiling
		and laid(Model.move_focused(tiling, Right)) == [["pane-1"], ["pane-3", "pane-2"]]
		and laid(Model.swap_beside(tiling, Left)) == [["pane-2"], ["pane-1"], ["pane-3"]]
		and laid(joined) == [["pane-1", "pane-2"], ["pane-3"]]
		and Model.tile_of(joined, "pane-2").map_ok(|tile| tile.active) == Ok("pane-2")
		and laid(split) == [["pane-1", "pane-2"], ["pane-3"]]
		and split.grid.rows == [1, 1]
		and Model.resize_focused(tiling, Right).grid.columns == [100, 229, 71]
		and Model.swap_beside(developer, Left) == developer
		and Model.join_beside(developer, Left) == developer
		and Model.join_beside({ ..developer, focused_pane: "pane-1" }, Right) == { ..developer, focused_pane: "pane-1" }
}

# In a Workbench, splitting the main area adds rows the drawers span, or
# columns within it, and closing the split grows the main area back, never
# a drawer.
expect {
	state = Model.initial("")
	down = Model.place(state, "pane-4", Beside({ tile: "tile-2", side: Down }))
	across = Model.place(state, "pane-8", Beside({ tile: "tile-2", side: Left }))
	slot_of_pane = |placed, id| Model.slot_of(placed, Model.tile_of(placed, id).map_ok(|tile| tile.id) ?? "")
	down.grid.rows == [1, 1]
		and slot_of_pane(down, "pane-4") == Main
		and down.grid.tiles.keep_if(|tile| tile.bottom == 2 and tile.top == 0).len() == 2
		and Model.close_pane(down, "pane-4").grid.rows == [1]
		and slot_of_pane(across, "pane-8") == Main
		and Model.close_pane(across, "pane-8").grid == Model.change_tile(state.grid, "tile-2", |tile| { ..tile, panes: tile.panes.drop_if(|pane| pane.id == "pane-8") })
		and laid(Model.place(state, "pane-2", Beside({ tile: "tile-2", side: Left }))) == [["pane-1"], ["pane-2", "pane-8"], ["pane-3", "pane-4", "pane-5"]]
}

expect {
	closed = Model.close_pane({ ..Model.layout(Model.initial(""), Model.tiling), active_tile: "tile-2" }, "pane-2")
	closed.grid.tiles.map(|tile| tile.id) == ["tile-1", "tile-3"] and closed.active_tile == "tile-1"
}

expect {
	state = Model.add_pane(Model.close_pane(Model.initial(""), "pane-1"), "ci")
	state.grid.tiles.map(|tile| tile.panes.map(|pane| pane.widget)) == [[], ["chat", "ticket", "ci"], ["changes", "files", "tickets"]] and state.active_tile == "tile-2"
}

expect {
	call = { sequence: 1, event: ToolCall({ call_id: "c", tool: "bash", input: "ls" }) }
	result = { sequence: 2, event: ToolResult({ call_id: "c", output: "1\n2\n3\n4\n5", failed: Bool.False }) }
	Model.with_tool_cards([call, result]).map(|shown| shown.card) == [Ok({ tool: "bash", input: "ls", state: Done, output: "1\n2\n3\n4", folded: "5" })]
}

expect {
	call = { sequence: 1, event: ToolCall({ call_id: "c", tool: "bash", input: "ls" }) }
	Model.with_tool_cards([call]).map(|shown| shown.card) == [Ok({ tool: "bash", input: "ls", state: Running, output: "", folded: "" })]
}

# A theme picked is saved with the layout, and a preset keeps it; one
# never picked is the Developer preset's, else the setup's default, and a
# preset naming none keeps the one shown.
expect {
	picked = Model.use_preset(Model.use_preset(Model.use_theme(Model.initial(""), "Plain"), "Board"), "Developer")
	offered = Model.set_up(Model.initial(""), { ..Setup.offered(Setup.empty), themes: [Default.plain, Default.hypr], default_theme: "Hypr" })
	Model.theme_shown(Model.initial("")).name == "Neutral" and Model.theme_shown(Model.initial(Json.to_str(Model.snapshot(picked)))).name == "Plain" and Model.theme_shown(offered).name == "Hypr" and Model.theme_shown(Model.use_theme(offered, "Pastoral")).name == "Hypr"
}

# Focused on a workspace, Changes follows its git, and the chat its session
# that needs you most; a pane pinned then stays on the workspace.
expect {
	placed = |id, status| { ..Chat.session({ id, provider: "mock", agent: "claude", title: id, status }), workspace: Ok({ id: Ok("w1"), directory: "/w" }) }
	state = { ..Model.initial(""), focus: [Workspace("w1")], sessions: [placed("a", Idle), placed("b", AwaitingPermission)] }
	pinned = Model.toggle_pin(state, "pane-3")
	Model.subjects(state) == [Sessions, Timeline("b"), Items, Changes({ context: Workspace("w1"), scope: Uncommitted }), WorkspaceList, Agents, Threads(Workspace("w1"))] and Model.pane(pinned, "pane-3").pinned == "workspace:w1" and Model.context_of({ ..pinned, focus: [Session("a")] }, Model.pane(pinned, "pane-3")) == Workspace("w1")
}

## What a workspace or a session in `rank` is doing, as a row of the
## Workspaces pane, or a group of them, says it.
attention_word : Attention.State -> Str
attention_word = |rank|
	match rank {
		NeedsYou => "waiting for you"
		Failed => "failed"
		Working => "running"
		Done => "done"
		Idle => "idle"
	}

## A group of workspaces by their status, as the Workspaces pane heads it.
status_word : [NeedsInput, ReadyToReview, Working, Done] -> Str
status_word = |status|
	match status {
		NeedsInput => "Needs input"
		ReadyToReview => "Ready to review"
		Working => "Working"
		Done => "Done"
	}

## The class of a group's icon (ui/style.css), `group-` and this.
status_class : [NeedsInput, ReadyToReview, Working, Done] -> Str
status_class = |status|
	match status {
		NeedsInput => "waiting"
		ReadyToReview => "review"
		Working => "working"
		Done => "done"
	}

## The class of a status dot (ui/style.css) showing `rank`.
attention_dot : Attention.State -> Str
attention_dot = |rank|
	match rank {
		NeedsYou => "waiting"
		Failed => "failed"
		Working => "running"
		Done => "done"
		Idle => "idle"
	}

# Workspaces list under their project, each with its sessions. Folding a
# project hides them, and grouping by status lists what needs you first, in
# Paseo's order.
expect {
	project = { id: "p1", provider: "mock", name: "app", directory: "/app" }
	workspace = |id, rank, session_ids| { id, provider: "mock", project_id: "p1", name: id, directory: "/app", kind: Checkout, branch: Branch("main"), state: rank, dirty: Bool.False, changes: Counted({ additions: 2, deletions: 1 }), pinned: Bool.False, labels: [], session_ids }
	listed = { projects: [project], workspaces: [workspace("w1", Idle, ["s1"]), workspace("w2", NeedsYou, [])] }
	state = Model.add_pane({ ..Model.set_option(Model.initial(""), "pane-1", "sessions", "Rows"), workspaces: listed, sessions: [Chat.session({ id: "s1", provider: "mock", agent: "claude", title: "Fix", status: Idle })] }, "workspaces")
	keys = |shown| Model.workspace_rows(shown, Model.pane(shown, "pane-4")).map(|row| row.key)
	folded = Model.pick_row(state, { pane_id: "pane-4", key: "group:p1" })
	by_status = Model.set_option(state, "pane-4", "group_by", "Status")
	keys(state) == ["group:p1", "s1", "workspace:w2"]
		and keys(folded) == ["group:p1"]
		and keys(Model.pick_row(folded, { pane_id: "pane-4", key: "group:p1" })) == keys(state)
		and keys(by_status) == ["group:Needs input", "workspace:w2", "group:Done", "s1"]
		and keys({ ..by_status, attention: [{ ..Attention.item(Chat.session({ id: "s1", provider: "mock", agent: "claude", title: "Fix", status: Finished }), []), unread: Bool.True }] }) == ["group:Needs input", "workspace:w2", "group:Ready to review", "s1"]
		and keys({ ..state, sessions: state.sessions.append(Chat.session({ id: "s2", provider: "mock", agent: "claude", title: "Docs", status: Idle })), workspaces: { ..listed, workspaces: [workspace("w1", Idle, ["s1", "s2"])] } }) == ["group:p1", "workspace:w1", "s1", "s2"]
		and keys(Model.set_option(state, "pane-4", "show_idle", "false")) == ["group:p1", "workspace:w2"]
		and Model.pick_row(state, { pane_id: "pane-4", key: "workspace:w1" }).focus == [Workspace("w1")]
		and Model.workspace_rows(state, Model.pane(state, "pane-4")).map(|row| row.counts) == [{ ..Model.no_counts, members: "2" }, { members: "", added: "+2", removed: "−1" }, { members: "", added: "+2", removed: "−1" }]
		and Model.subjects(state).contains(WorkspaceList)
}

## A Files pane's rows of `folder`, `depth` folders deep, and of each folder
## open in it.
folder_rows : Model.State, Context.Id, Model.FilePane, Str, U64 -> List(Model.Row)
folder_rows = |state, context, shown, folder, depth| {
	blank = { key: "", kind: File, title: "", detail: "", second_line: "", host: "", counts: Model.no_counts, dot: "", status: "", age: "", focused: Bool.False, folded: Bool.False, creatable: Bool.False, pinned: Bool.False, depth }
	entries =
		match state.trees.find_first(|known| known.context == context and known.tree.path == folder).map_ok(|known| known.tree.listing) {
			Ok(Listed(listed)) => listed.keep_if(|entry| entry.kind == Directory).concat(listed.drop_if(|entry| entry.kind == Directory))
			_ => []
		}
	entries.join_map(
		|entry| {
			path = if (folder == ".") entry.name else "${folder}/${entry.name}"
			match entry.kind {
				Directory if shown.folders.contains(path) => folder_rows(state, context, shown, path, depth + 1).prepend({ ..blank, key: "dir:${path}", kind: Folder, title: entry.name })
				Directory => [{ ..blank, key: "dir:${path}", kind: Folder, title: entry.name, folded: Bool.True }]
				_ => [{ ..blank, key: "file:${path}", title: entry.name, detail: if (entry.kind == Symlink) "link" else "", focused: path == shown.file }]
			}
		},
	)
}

## The rows of the changed `files` in `folder`, `depth` folders deep: its
## folders first, each over its own rows unless folded, then its files.
changed_rows : List(WorkspaceGit.File), List(Str), Str, U64 -> List(Model.ChangedRow)
changed_rows = |files, folded, folder, depth| {
	inside = files.keep_if(|file| folder.is_empty() or file.path.starts_with("${folder}/"))
	rest = |file| if (folder.is_empty()) file.path else file.path.drop_prefix("${folder}/")
	child = |name| if (folder.is_empty()) name else "${folder}/${name}"
	names = inside.keep_oks(|file| rest(file).split_first("/").map_ok(|parts| parts.before)).fold([], |found, name| if (found.contains(name)) found else found.append(name))
	folders = names.join_map(
		|name| {
			path = child(name)
			under = files.keep_if(|file| file.path.starts_with("${path}/"))
			row = { path, folder: Bool.True, folded: folded.contains(path), depth, file: { path, change: Modified, additions: under.fold(0, |sum, file| file.additions + sum), deletions: under.fold(0, |sum, file| file.deletions + sum), body: Text } }
			if (row.folded) [row] else changed_rows(files, folded, path, depth + 1).prepend(row)
		},
	)
	folders.concat(inside.keep_if(|file| rest(file).split_first("/").is_err()).map(|file| { path: file.path, folder: Bool.False, folded: Bool.False, depth, file }))
}

## The directory a workspace's path is in, "." for the workspace's own, and
## its name.
folder_and_name : Str -> { folder : Str, name : Str }
folder_and_name = |path|
	match path.split_last("/") {
		Ok({ before, after }) => { folder: before, name: after }
		Err(_) => { folder: ".", name: path }
	}

expect folder_and_name("pitch/a/deck.html") == { folder: "pitch/a", name: "deck.html" } and folder_and_name("deck.html") == { folder: ".", name: "deck.html" }

## A size in bytes, as "4 KB" or "1.2 MB".
size_text : U64 -> Str
size_text = |bytes|
	if bytes < 1_000 {
		"${bytes.to_str()} bytes"
	} else if bytes < 1_000_000 {
		"${(bytes // 1_000).to_str()} KB"
	} else {
		"${(bytes // 1_000_000).to_str()}.${(bytes // 100_000 % 10).to_str()} MB"
	}

## A comment's state as its row says it.
comment_state : [Draft, Sent(U32)] -> Str
comment_state = |state|
	match state {
		Draft => "draft"
		Sent(round) => "sent in round ${round.to_str()}"
	}

## The mention a draft ends with, `@` and what is typed after it, and
## the draft before it.
mention_typed : Str -> Try({ before : Str, typed : Str }, [NoMention])
mention_typed = |text| {
	spaced = text.split_last(" ").map_ok(|parts| { before: "${parts.before} ", word: parts.after }) ?? { before: "", word: text }
	{ before, word } = spaced.word.split_last("\n").map_ok(|parts| { before: "${spaced.before}${parts.before}\n", word: parts.after }) ?? spaced
	if (word.starts_with("@")) Ok({ before, typed: word.drop_prefix("@") }) else Err(NoMention)
}

# "@sc" offers Scout, who replaces it, and the message sent mentions Scout.
expect {
	scout = { id: "scout", provider: "mock", name: "Scout", picture: Err(Missing), kind: Agent({ owner: Err(Missing) }), role: Member, presence: Online }
	state = { ..Model.initial(""), grid: Grid.single({ id: "c", left: 0, top: 0, right: 1, bottom: 1, active: "p", panes: [{ id: "p", widget: "room", pinned: "", options: [] }] }), focus: [Room("general")], room_members: [{ room_id: "general", members: [scout] }], drafts: [{ pane: "p", text: "thanks\n@sc" }] }
	chosen = Model.mention(state, { key: "p", name: "Scout" })
	Model.mention_choices(state, "p", Model.draft(state, "p")) == ["Scout"] and Model.draft(chosen, "p") == "thanks\n@Scout " and Model.send_to_room(chosen, "p").room_asks.map(|asked| asked.request) == [Send({ room_id: "general", text: "thanks\n@Scout", place: TopLevel, mentions: ["scout"], files: Err(Missing) })]
}

## Messages in the order of their times, those alike as posted.
## The panes of each column of tiles, left to right, top to bottom.
laid : Model.State -> List(List(Str))
laid = |state| {
	starting = |at| state.grid.tiles.keep_if(|tile| tile.left == at)
	in_order = |tiles| tiles.sort_with(|one, other| if (one.top < other.top) Before else if (one.top > other.top) After else Same)
	List.repeat(0, state.grid.columns.len()).map_with_index(|_, at| in_order(starting(at)).join_map(|tile| tile.panes.map(|pane| pane.id))).drop_if(List.is_empty)
}

## A layout's tiles as columns before version 8 saved them, as tabs or not.
old_columns_of : Model.Layout, Bool -> List(Model.OldColumn)
old_columns_of = |layout, tabbed| layout.grid.tiles.map(|tile| { id: tile.id, size: 1, tabbed, active: tile.active, panes: tile.panes.map(|pane| { id: pane.id, widget: pane.widget, pinned: pane.pinned }) })

## Messages, each marked as continuing the one before it when the same
## author posted both within 5 minutes; one being sent continues the one
## before it by its author.
grouped : List(Model.RoomLine) -> List(Model.RoomLine)
grouped = |lines|
	lines.fold(
		{ shown: [], before: Err(First) },
		|so_far, line| {
			continued =
				match so_far.before {
					Ok(before) => before.author == line.author and (line.time.is_empty() or (epoch_ms(line.time) ?? 0) - (epoch_ms(before.time) ?? 0) < 300_000)
					Err(First) => Bool.False
				}
			{ shown: so_far.shown.append({ ..line, continued }), before: Ok(line) }
		},
	).shown

by_time : List(Rooms.Message) -> List(Rooms.Message)
by_time = |posted| {
	keyed = posted.map_with_index(|message, index| { message, index, at: epoch_ms(message.time) ?? 0 })
	keyed.sort_with(|left, right| if (left.at < right.at or (left.at == right.at and left.index < right.index)) Before else if (left.at == right.at and left.index == right.index) Same else After).map(|kept| kept.message)
}

## A UTC time such as `2026-01-01T08:00:00.000Z` in milliseconds since
## 1970, to the second.
epoch_ms : Str -> Try(I64, [NotTime])
epoch_ms = |time| {
	bytes = time.to_utf8()
	number = |from, length| bytes.sublist({ start: from, len: length }).fold(0, |sum, digit| sum * 10 + (digit - '0').to_i64())
	shaped = bytes.len() >= 19 and bytes.get(4) == Ok('-') and bytes.get(10) == Ok('T') and bytes.get(13) == Ok(':')
	if shaped {
		(month, day) = (number(5, 2), number(8, 2))
		year = if (month <= 2) number(0, 4) - 1 else number(0, 4)
		year_of_era = year % 400
		day_of_year = (153 * (if (month > 2) month - 3 else month + 9) + 2) // 5 + day - 1
		days = (year // 400) * 146_097 + year_of_era * 365 + year_of_era // 4 - year_of_era // 100 + day_of_year - 719_468
		Ok(((days * 24 + number(11, 2)) * 60 + number(14, 2)) * 60_000 + number(17, 2) * 1000)
	} else {
		Err(NotTime)
	}
}

# A row says how long ago its session changed, from the minute last begun.
expect {
	state = { ..Model.initial(""), now: epoch_ms("2026-01-01T10:00:59Z") ?? 0 }
	changed_at = |updated| Model.age(state, { ..Chat.session({ id: "s1", provider: "mock", agent: "claude", title: "Fix", status: Idle }), updated: Ok(updated) })
	[changed_at("2026-01-01T10:00:30.000Z"), changed_at("2026-01-01T09:57:00Z"), changed_at("2026-01-01T07:00:00Z"), changed_at("2025-12-30T10:00:00Z"), changed_at("2025-12-01T10:00:00Z"), changed_at("")] == ["now", "3m", "3h", "2d", "4w", ""]
}

expect epoch_ms("1970-01-01T00:00:00Z") == Ok(0) and epoch_ms("2026-01-01T08:00:30.000Z") == Ok(1_767_254_430_000) and epoch_ms("2000-03-01T00:00:00Z") == Ok(951_868_800_000) and epoch_ms("") == Err(NotTime)

## Text with its first letter a capital, as a group's title is written.
sentence_case : Str -> Str
sentence_case = |text| {
	bytes = text.to_utf8()
	match bytes.first() {
		Ok(first) if first >= 'a' and first <= 'z' => Str.from_utf8(bytes.drop_first(1).prepend(first - 32)) ?? text
		_ => text
	}
}

## A branch's name, "detached", or "" outside git.
branch_name : [Branch(Str), Detached, NotGit] -> Str
branch_name = |branch|
	match branch {
		Branch(name) => name
		Detached => "detached"
		NotGit => ""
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

# The views saved come back as this browser kept them.
expect {
	saved = [{ name: "Started · bug", filter: { ..TicketDesk.everything, kinds: [Started], label: "bug", assignee: Person("ada") } }]
	Model.restore_views(Model.initial(""), Json.to_str(saved)).tickets.saved == saved and Model.restore_views(Model.initial(""), "nonsense").tickets.saved == []
}

# A surface is offered once the daemon offers what the parts it opens with
# need: Developer's Workspaces and Chat, but not its Changes or Tickets.
expect {
	advertised = |capabilities| { ..Model.initial(""), daemon: { id: "liton", name: "liton" }, capabilities }
	names = |state| Model.surfaces(state).map(|preset| preset.name)
	names(Model.initial("")) == ["Developer", "Inbox", "Tiling", "Chat", "Rooms", "Review", "Board", "Customer feedback"] and names(advertised([Capability.chat_v1])) == ["Tiling", "Chat"] and names(advertised([Capability.chat_v1, Capability.workspaces_v1])) == ["Developer", "Tiling", "Chat"]
}

# A part swaps for another of its role that fits its slot and whose
# capabilities are offered: Developer's hidden Ticket for a Chat, shown.
expect {
	state = { ..Model.initial(""), daemon: { id: "liton", name: "liton" }, capabilities: [Capability.chat_v1] }
	swapped = Model.swap_part(state, "pane-8", "chat")
	Model.swaps(state, "pane-8").map(|widget| widget.id) == ["chat", "capabilities"] and Model.swaps(state, "pane-1").map(|widget| widget.id) == ["sessions", "history"] and Model.pane(swapped, "pane-8").widget == "chat" and !swapped.hidden.contains("pane-8") and Model.tile_of(swapped, "pane-8").map_ok(|tile| tile.active) == Ok("pane-8")
}

# Where Workspaces lists sessions as tabs, as the Developer preset's does, a
# workspace opened shows the tab
# it last showed, its session that needs you most at first; a ticket opened
# is a tab of the workspace focused, and a session opened a tab of its own.
expect {
	project = { id: "p1", provider: "mock", name: "app", directory: "/app" }
	workspace = |id, session_ids| { id, provider: "mock", project_id: "p1", name: id, directory: "/app", kind: Worktree, branch: Branch(id), state: Idle, dirty: Bool.False, changes: Uncounted, pinned: Bool.False, labels: [], session_ids }
	session = |id, status| Chat.session({ id, provider: "mock", agent: "claude", title: id, status })
	listed = { ..Model.set_option(Model.initial(""), "pane-1", "group_by", "Project"), workspaces: { projects: [project], workspaces: [workspace("w1", ["s1", "s2"]), workspace("w2", ["s3"])] }, sessions: [session("s1", Idle), session("s2", AwaitingPermission), session("s3", Idle)] }
	chat = |state| Model.session_of(state, Model.pane(state, "pane-2"))
	first = Model.open(listed, Workspace("w1"))
	picked = Model.show_tab(first, Session("s1"))
	back = Model.open(Model.open(picked, Workspace("w2")), Workspace("w1"))
	ticketed = Model.open(back, Ticket("t1"))
	elsewhere = Model.open(ticketed, Workspace("w2"))
	chat(first) == "s2"
		and Model.workspace_tabs(first, "w1") == [Session("s1"), Session("s2")]
		and chat(picked) == "s1"
		and chat(back) == "s1"
		and Model.focused(back, [Session, Workspace]) == Workspace("w1")
		and Model.workspace_tabs(ticketed, "w1") == [Session("s1"), Session("s2"), Ticket("t1")]
		and Model.pane_visible(ticketed, "pane-8")
		and !Model.pane_visible(elsewhere, "pane-8")
		and Model.pane_visible(Model.open(elsewhere, Workspace("w1")), "pane-8")
		and Model.focused(Model.open(elsewhere, Workspace("w1")), [Ticket]) == Ticket("t1")
		and chat(Model.close_workspace_tab(ticketed, Ticket("t1"))) == "s1"
		and !Model.pane_visible(Model.close_workspace_tab(ticketed, Ticket("t1")), "pane-8")
		and Model.focused(Model.open(first, Session("s3")), [Workspace]) == Workspace("w2")
		and Model.workspace_rows(first, Model.pane(first, "pane-1")).map(|row| row.key) == ["group:p1", "workspace:w1", "s3"]
}

# A new browser's deck holds liton's: Developer, shown, then Rooms, Review
# and Board, and a setup's starting preset then those its deck names.
expect {
	fresh = Model.set_up(Model.initial(""), { ..Setup.offered(Setup.empty), presets: [Default.developer, Default.rooms, Default.board], default_preset: "Board", deck: ["Developer", "Board", "Gone"] })
	Model.initial("").deck.map(|surface| surface.name) == ["Developer", "Rooms", "Review", "Board"] and fresh.deck.map(|surface| surface.name) == ["Board", "Developer"] and fresh.surface == "Board"
}

# Each surface keeps its layout, theme and focus while another is shown,
# and the deck reads back as it was saved; a snapshot of one surface reads
# as a deck of it.
expect {
	state = { ..Model.initial(""), focus: [Session("a")] }
	rooms = { ..Model.show_surface(state, 1), focus: [Room("r")] }
	back = Model.show_surface(Model.use_theme(rooms, "Hypr"), 0)
	saved = Json.to_str(Model.deck_snapshot(back))
	restored = Model.initial(saved)
	single = Model.initial(Json.to_str(Model.snapshot(state)))
	rooms.surface == "Rooms" and rooms.focus == [Room("r")] and rooms.theme == "Sky" and back.focus == [Session("a")] and back.surface == "Developer" and Model.show_surface(back, 1).theme == "Hypr" and Model.show_surface(back, 1).focus == [Room("r")] and Json.to_str(Model.deck_snapshot(restored)) == saved and restored.deck.len() == 4 and single.deck.len() == 1 and Model.restore_deck("nonsense") == Err(Invalid)
}

# Another window's change to the deck shows here: this window keeps its
# surface where it moved, as that window left it, and its own focus.
expect {
	here = { ..Model.show_surface(Model.initial(""), 1), focus: [Room("r")] }
	there = Model.show_surface(Model.close_pane(Model.initial(""), "pane-3"), 1)
	moved = { ..there, deck: [there.deck.get(1) ?? { name: "", snapshot: Default.rooms.snapshot, focus: [] }, there.deck.get(0) ?? { name: "", snapshot: Default.developer.snapshot, focus: [] }], deck_shown: 0 }
	followed = Model.deck_changed(here, Json.to_str(Model.deck_snapshot(moved)))
	followed.deck.map(|surface| surface.name) == ["Rooms", "Developer"] and followed.deck_shown == 0 and followed.surface == "Rooms" and followed.focus == [Room("r")] and Model.deck_changed(here, "nonsense") == here and Json.to_str(Model.deck_snapshot(Model.deck_changed(here, Json.to_str(Model.deck_snapshot(here))))) == Json.to_str(Model.deck_snapshot(here))
}

# The deck's surfaces move, the one shown staying shown, and go, the one
# before it shown if it was; the deck keeps one, and adds what is offered.
expect {
	state = Model.show_surface(Model.initial(""), 1)
	moved = Model.move_surface(state, 1, Up)
	names = |shown| Model.deck(shown).map(|surface| surface.name)
	removed = Model.remove_surface(moved, 0)
	alone = [1, 1, 1].fold(removed, |so_far, _| Model.remove_surface(so_far, 0))
	names(moved) == ["Rooms", "Developer", "Review", "Board"] and moved.deck_shown == 0 and moved.url_hash == "#deck=1" and Model.move_surface(moved, 0, Up) == moved and names(removed) == ["Developer", "Review", "Board"] and removed.surface == "Developer" and names(alone) == ["Board"] and names(Model.add_surface(alone, "Inbox")) == ["Board", "Inbox"] and Model.add_surface(alone, "Gone") == alone
}

# A surface's parts, by the provider offering what they need, each shown
# while it shows there; hiding one there leaves the surface shown as it was.
expect {
	state = Model.advertise(Model.initial(""), { protocol: 1, daemon: { id: "liton", name: "liton" }, providers: [{ id: "mock", name: "Mock", capabilities: [{ name: "chat", version: 1 }, { name: "rooms", version: 1 }] }], transformers: [], topics: [] })
	parts = Model.surface_parts(state, 1)
	rooms = |shown| Model.surface_parts(shown, 1).find_first(|part| part.key == "rooms").map_ok(|part| part.shown) ?? Bool.False
	hidden = Model.show_part(state, { index: 1, widget: "rooms", shown: Bool.False })
	parts.first().map_ok(|part| part.title) == Ok("Mock") and parts.any(|part| part.key == "group:Not offered") and rooms(state) and !rooms(hidden) and Model.snapshot(hidden) == Model.snapshot(state) and hidden.deck_shown == 0 and rooms(Model.show_part(hidden, { index: 1, widget: "rooms", shown: Bool.True }))
}

expect [0, 950, 1_000, 41_234, 200_000, 999_960, 1_250_000].map(Model.tokens_text) == ["0", "950", "1k", "41.2k", "200k", "1M", "1.3M"]
expect [0.42, 0.004, 0, 12.5].map(Model.dollars_text) == ["$0.42", "<$0.01", "$0.00", "$12.50"]

# One result in three formats is one item; a file alone, or of a format
# another of its name has, keeps its own.
expect {
	file = |key, name| { key, name, href: "/liton/v1/room-files/${key}", image: Bool.False }
	groups = Model.file_groups([file("f1", "leads.xlsx"), file("f2", "leads.pdf"), file("f3", "notes.txt"), file("f4", "leads.docx"), file("f5", "leads.pdf"), file("f6", "logo.zip")])
	groups.map(|group| (group.name, group.formats.map(|format| (format.extension, format.preview)))) == [("leads", [("xlsx", "/liton/v1/room-files/f1/preview"), ("pdf", "/liton/v1/room-files/f2/preview"), ("docx", "/liton/v1/room-files/f4/preview")]), ("notes.txt", [("txt", "/liton/v1/room-files/f3/preview")]), ("leads.pdf", [("pdf", "/liton/v1/room-files/f5/preview")]), ("logo.zip", [("zip", "/liton/v1/room-files/f6/preview")])]
}

# Claude's models keep each family's two newest versions, newest first; one
# named by its id alone, from Claude's settings, gets its family's name.
expect {
	listed = ["claude-opus-5-5=Opus 5.5", "claude-opus-5=Opus 5", "claude-fable-5-1=Fable 5.1", "claude-fable-5=Fable 5", "claude-opus-4-8[1m]=Opus 4.8 1M", "claude-opus-4-8=Opus 4.8", "claude-sonnet-5-5=Sonnet 5.5", "claude-sonnet-5=Sonnet 5", "claude-sonnet-5[1m]=Sonnet 5 1M", "claude-opus-4-6=Opus 4.6", "claude-haiku-5-5=Haiku 5.5", "claude-haiku-4-5-20251001=Haiku 4.5", "claude-fable-5-2=claude-fable-5-2", "claude-opus-5-6=claude-opus-5-6", "claude-sonnet-5-6=claude-sonnet-5-6"]
	models = listed.map(|pair| pair.split_first("=").map_ok(|{ before, after }| { id: before, label: after, default: Bool.False, context_max: Err(Missing), thinking: [] }) ?? { id: pair, label: pair, default: Bool.False, context_max: Err(Missing), thinking: [] })
	claude = { ..Chat.agent_kind({ provider: "paseo", agent: "claude" }), models: Ok(models) }
	codex = { ..Chat.agent_kind({ provider: "paseo", agent: "codex" }), models: Ok([{ id: "gpt-6.1-sol", label: "GPT-6.1-Sol", default: Bool.True, context_max: Err(Missing), thinking: [] }]) }
	offered = Model.recent_models([claude, codex])
	offered.map(|kind| (kind.models ?? []).map(|model| model.label)) == [["Opus 5.6", "Opus 5.5", "Fable 5.2", "Fable 5.1", "Sonnet 5.6", "Sonnet 5.5", "Haiku 5.5", "Haiku 4.5"], ["GPT-6.1-Sol"]]
		and Model.claude_version("claude-sonnet-5[1m]").map_ok(|version| (version.number, version.label)) == Ok((500, "Sonnet 5 1M"))
		and Model.claude_version("gpt-6.1-sol").is_err()
}
