## liton's UI: a grid of tiles of panes, each a widget bound to a capability
## the daemon advertises, and the effects that keep them current.
import pf.Engine exposing [Elem, Handler, HandlerOf, In, Root, Row, RowRef, Signal, State]
import pf.Html
import cap.Attention
import cap.Capability
import cap.Chat
import cap.Connections
import cap.Limits
import cap.Manifest
import cap.Protocol
import cap.Review
import cap.Rooms
import cap.Tickets
import cap.WorkspaceGit
import setup.Setup
import Highlight
import Markdown
import Microphone
import Ports
import Themes
import Model
import Keymap
import Palette
import Commands
import Conversation
import TicketDesk
import ReviewDesk
import Widgets
import Dropdown
import Drag
import Wallpaper
import Spinner
import History
import ChannelDesk
import ConnectionDesk
import HostDesk
import LimitDesk
import PeopleDesk
import ScheduleDesk
import InboxDesk
import Menu
import Summary
import Pairing
import ReportDesk

Liton := [].{

	## The model, and apart from it the drag of a pane and what is typed in
	## composers, so that a pointer's moves wake only what shows the drag and
	## a key only the composer.
	Ctx : In(In(In(Root, Model.State), Drag.Gesture), Conversation.Typed)

	## What a tile's view reads: its row of the grid's tiles.
	TileCtx : Row(Ctx, Model.Tile)

	## What a pane's view reads: its row of its tile's panes.
	PaneCtx : Row(TileCtx, Model.Pane)

	## Where the browser keeps the layout's snapshot.
	snapshot_key : Str
	snapshot_key = "liton.snapshot"

	## Whether tiles blur what is behind them, "on" or "off": this browser's,
	## not the snapshot's, as it is about the device.
	glass_key : Str
	glass_key = "liton.glass"

	## The surface last opened, `Model.State`'s `surface`.
	surface_key : Str
	surface_key = "liton.surface"

	## "mac" on a Mac, whose keys are written ⌘B: ui/ports.mjs writes it as
	## the page loads, as roc-signals's boot doesn't tell the platform.
	platform_key : Str
	platform_key = "liton.platform"

	## The ticket views saved, which this browser keeps.
	views_key : Str
	views_key = "liton.ticket-views"

	## The media query of a touch screen, where Enter in the composer starts a
	## new line rather than sending.
	coarse_pointer_query : Str
	coarse_pointer_query = "(pointer: coarse)"

	## The UI: its state restored from what the browser keeps, and its page.
	program : Engine.Program
	program = Engine.program_boot(
		{ storage_keys: [Liton.snapshot_key, Liton.views_key, Liton.glass_key, Liton.surface_key, Wallpaper.url_key, Wallpaper.dim_key, ReviewDesk.viewed_key], session_keys: [Liton.platform_key], media: [Liton.coarse_pointer_query], max_inflight: 32 },
		|boot| Engine.state(Pairing.restored(Model.restore_views(Wallpaper.restored(Model.went({ ..Liton.restored_surface(Model.initial(Engine.boot_storage(boot, Liton.snapshot_key) ?? ""), Engine.boot_storage(boot, Liton.surface_key)), review_desk: { ..ReviewDesk.initial, viewed: ReviewDesk.restored(Engine.boot_storage(boot, ReviewDesk.viewed_key) ?? "") }, glass: Engine.boot_storage(boot, Liton.glass_key) != Ok("off"), coarse_pointer: Engine.boot_media(boot, Liton.coarse_pointer_query) ?? Bool.False, operating_system: if (Engine.boot_session(boot, Liton.platform_key) == Ok("mac")) Mac else Other, now: boot.now_ms }, boot.url), Engine.boot_storage(boot, Wallpaper.url_key) ?? "", Engine.boot_storage(boot, Wallpaper.dim_key) ?? ""), Engine.boot_storage(boot, Liton.views_key) ?? "[]"), boot.url), |model| Engine.state(Drag.idle, |drag| Engine.state([], |typed| Liton.page(model.lift().lift(), drag.lift(), typed)))),
	).with_ports(Ports.registrations)

	## The surface the browser kept, else the one the model starts with,
	## where the deck kept doesn't name it, as one from before decks.
	restored_surface : Model.State, Try(Str, _) -> Model.State
	restored_surface = |state, kept|
		match kept {
			Ok(surface) if state.surface.is_empty() => { ..state, surface }
			_ => state
		}

	## The theme is custom properties on the root (`Themes.style`), which the
	## stylesheet alone uses. Keys run commands as `Keymap.defaults` binds
	## them, and a sequence begun ends after a pause.
	page : State(Ctx, Model.State), State(Ctx, Drag.Gesture), State(Ctx, Conversation.Typed) -> Elem(Ctx)
	page = |model, drag, typed| {
		# The layout shown: while a pane is dragged, as if dropped where it is.
		laid = model.signal().map2(drag.signal(), Drag.previewed)
		Engine.element(
			"div",
			[
				Engine.class("liton"),
				# Focus moving outside the menu open closes it, as the tiles' and
				# panes' own focus handlers, nearer what is focused, also see to.
				Engine.on("focus", model.set_value(Menu.focused)),
				Engine.attr_s("style", model.signal().map(|state| Themes.style(Wallpaper.over(Model.theme_shown(state), state), state.glass))),
				Engine.on_document_key({ keymap: Engine.const(Keymap.heard(Keymap.defaults)) }, model.set_value_by(drag.signal(), |state, gesture, key| if (Drag.dragging(gesture) and key.key == "Escape") state else Keymap.pressed(Keymap.defaults, state, Keymap.name(key))).also(drag.set_value(|gesture, key| Drag.key_pressed(gesture, key.key)))),
			],
			[
				# A Workbench has no bar: its drawers' buttons are in the main
				# area's header, Settings and what needs you in the left drawer's.
				Engine.when(model.signal().map(|state| state.shell != Workbench), || Liton.bar(model), || Engine.text("")),
				Html.div(
					"work",
					[
						# Shown by CSS on narrow screens: Tiling shows the tile picked here,
						# and a Workbench, which is swiped through, scrolls to it. Its left
						# drawer's tab counts what needs you, unless an inbox does.
						Html.div(
							"tile-tabs",
							[
								Engine.each(
									laid.map(Model.tiles_in_order).map(|drawn| Engine.Rows.distinct(drawn, |tile| tile.id)),
									|row|
										Html.button_s(
											row.field(|tile| tile).map2(laid.lift_row(), Liton.tile_tab_label),
											[
												# Its icon is its active pane's widget's (style.css).
												Engine.class_s(row.field(|tile| tile.panes.find_first(|pane| pane.id == tile.active).map_ok(|pane| "widget-${pane.widget}") ?? "")),
												Html.flag("aria-pressed", row.key().map2(model.signal().lift_row(), |key, state| key == state.active_tile)),
												Engine.test_id_s(row.key().map2(model.signal().lift_row(), |key, state| "show-${Model.tile_test_name(state, key)}")),
												Engine.attr_presence("data-badge", row.field(|tile| tile).map2(model.signal().lift_row(), |tile, state| if (Model.slot_of(state, tile.id) != Left or Model.panes(state).any(|pane| pane.widget == "inbox") or Model.needs_you(state) == 0) Absent else Present(Model.needs_you(state).to_str()))),
											],
											model.lift_row().update_by(row.key(), Model.show_tile),
										),
								),
							],
						),
						# The tiles laid out on the grid's tracks (`Liton.grid_style`).
						# `focusing` dims the panes not focused (style.css): a class, as
						# a :has() selector there restyled every pane on each change.
						# `threads-apart` lays the right drawer over the main area on
						# a narrower screen, as a thread opened from it shows there.
						Html.div_attrs(
							[
								Engine.class_s(laid.map(|state| "grid ${if (state.shell == Workbench) "workbench" else "tiling"}${if (Model.panes(state).any(|pane| pane.id == state.focused_pane)) " focusing" else ""}${if (Model.threads_apart(state)) " threads-apart" else ""}${Liton.slide_class(state)}")),
								Engine.attr_s("style", laid.map(Liton.grid_style)),
								Engine.attr_s("data-frame", laid.map(|state| if (state.frame == Joined) "joined" else "tiles")),
								Engine.test_id("grid"),
							],
							[Engine.each(laid.map(Model.tiles_in_order).map(|drawn| Engine.Rows.distinct(drawn, |tile| tile.id)), |row| Liton.tile_view(model, drag, typed, laid, row))],
						),
						Liton.deck_indicator(model),
						Liton.ghost(model, drag),
						Liton.settings(model),
						Liton.toast(model),
					],
				),
				# Under the menu open, the top layer's: a click anywhere else closes it.
				Engine.when(
					model.signal().map(|state| !state.menu.is_empty()),
					|| Html.div_attrs([Engine.class("menu-backdrop"), Engine.test_id("menu-backdrop"), Engine.on_click(model.update(|state| { ..state, menu: "" }))], []),
					|| Engine.text(""),
				),
				Liton.report_dialog(model),
				Liton.channel_dialog(model),
				Liton.palette(model),
				Liton.shortcuts(model),
				Pairing.screen(model),
				Pairing.sign_ins(model),
			].concat(Liton.effects(model)).concat(Pairing.effects(model)).concat(Liton.drag_effects(model, drag)).concat(Microphone.effects(model, typed)).concat(Wallpaper.effects(model)),
		)
	}

	## The class sliding the surface the deck switched to in from the side
	## it lies on, a new animation for each switch (style.css).
	slide_class : Model.State -> Str
	slide_class = |state|
		if (state.deck_slide.serial == 0) "" else " deck-in-${if (state.deck_slide.toward == Next) "next" else "previous"}-${(state.deck_slide.serial % 2).to_str()}"

	## How far across the zone under it a pointer is, in ten thousandths.
	across_zone : Engine.Pointer -> U16
	across_zone = |pointer|
		match pointer.at {
			In({ x, .. }) => x
			Outside => 5000
		}

	## The strip under the tiles: which daemon this is (`Liton.connection`),
	## and the deck's surfaces, by name, the one shown pressed, while it
	## holds more than one: a click goes to one, and a swipe across them, as
	## a phone's, to the next or previous.
	deck_indicator : State(Ctx, Model.State) -> Elem(Ctx)
	deck_indicator = |model|
		Html.div(
			"strip",
			[
				Liton.connection(model),
				Engine.when(
					model.signal().map(|state| state.deck.len() > 1 and !state.locked),
					||
						Engine.element(
							"nav",
							[
								Engine.class("deck"),
								Html.aria_label("Deck"),
								Engine.test_id("deck"),
								# A pointer zone on a touch screen only, so a mouse's click is in none.
								Html.zone_s(model.signal().map(|state| if (state.coarse_pointer) "deck" else "")),
								Engine.on_pointer(Down, model.set_value(|state, pointer| { ..state, deck_press: Down({ pointer: pointer.id, across: Liton.across_zone(pointer) }) })),
								Html.on_pointer_up(model.set_value(|state, pointer| Model.deck_swiped(state, { pointer: pointer.id, across: Liton.across_zone(pointer) }))),
								Html.on_pointer_cancel(model.set_value(|state, _| { ..state, deck_press: Up })),
							],
							[
								Engine.each(
									model.signal().map(Model.deck_titles).map(|drawn| Engine.Rows.distinct(drawn, |surface| surface.index.to_str())),
									|row|
										Engine.element(
											"button",
											[
												Engine.attr("type", "button"),
												Engine.class("deck-surface"),
												Html.aria_label_s(row.field(|surface| "Surface ${(surface.index + 1).to_str()}: ${surface.title}")),
												Html.flag("aria-pressed", row.field(|surface| surface.shown)),
												Engine.on_click(model.lift_row().update_by(row.field(|surface| surface.index), Model.show_surface)),
											],
											[Engine.text_s(row.field(|surface| surface.title))],
										),
								),
							],
						),
					|| Engine.text(""),
				),
			],
		)

	## Which daemon this is and how it is reached: its name and a dot,
	## whose menu lists each provider it offers with how it is doing and
	## what it offers, and goes to Settings' Host.
	connection : State(Ctx, Model.State) -> Elem(Ctx)
	connection = |model| {
		state_name = |state|
			match Model.connection(state) {
				Connecting => "connecting"
				Connected => "connected"
				Unreachable => "unreachable"
			}
		health_name = |health|
			match health {
				Ready => "ready"
				Starting => "starting"
				Down => "down"
			}
		daemon_name = |state| if (state.daemon.name.is_empty()) "liton" else state.daemon.name
		Menu.menu(
			model,
			Engine.const("connection"),
			"connection",
			[
				Engine.class_s(model.signal().map(|state| "connection-button ${state_name(state)}")),
				Html.aria_label_s(model.signal().map(|state| "Connection: ${daemon_name(state)}, ${state_name(state)}")),
				Engine.attr_s("title", model.signal().map(|state| "${daemon_name(state)}: ${state_name(state)}")),
				Engine.attr_s("data-name", model.signal().map(daemon_name)),
				Engine.test_id("connection"),
			],
			"connection-menu",
			[],
			[
				Html.p_s(model.signal().map(|state| "${daemon_name(state)} · ${state_name(state)}"), [Engine.class("connection-title")]),
				# Each account's 5-hour and weekly windows (usage.v1).
				Engine.each(
					model.signal().map(|state| LimitDesk.rows(state.limits, Bool.True)).map(|drawn| Engine.Rows.distinct(drawn, |row| row.key)),
					|row| Liton.usage_window(model.signal().lift_row(), row.field(|shown| shown), "usage-summary"),
				),
				Engine.each(
					model.signal().map(|state| state.providers.map(|provider| { provider, health: Model.provider_health(state, provider) })).map(|drawn| Engine.Rows.distinct(drawn, |listed| listed.provider.id)),
					|row|
						Html.div_s(
							row.field(|listed| "connection-provider ${health_name(listed.health.health)}"),
							[
								Html.span_s(row.field(|listed| listed.provider.name), [Engine.class("provider-name")]),
								Html.span_s(row.field(|listed| listed.health.why), [Engine.class("provider-health")]),
								Html.span_s(row.field(|listed| "offers ${Str.join_with(listed.provider.capabilities.map(Capability.to_str), ", ")}"), [Engine.class("provider-offers")]),
							],
						),
				),
				Engine.when(model.signal().map(|state| state.providers.is_empty()), || Html.p("No providers yet.", "help"), || Engine.text("")),
				# The hosts it connects to (hosts.v1), each with its status.
				Engine.each(
					model.signal().map(|state| HostDesk.shown(state.hosts)).map(|drawn| Engine.Rows.distinct(drawn, |host| host.name)),
					|row|
						Html.div_s(
							row.field(
								|host| match host.status {
									Online => "connection-provider connection-host ready"
									Connecting => "connection-provider connection-host starting"
									Disabled => "connection-provider connection-host disabled"
									_ => "connection-provider connection-host down"
								},
							),
							[
								Html.span_s(row.field(|host| if (host.label.is_empty()) "Host ${host.name}" else "Host ${host.label}"), [Engine.class("provider-name")]),
								Html.span_s(row.field(|host| Str.join_with([host.target, HostDesk.status_text(host.status).word, host.version ?? ""].drop_if(Str.is_empty), " · ")), [Engine.class("provider-health")]),
							],
						),
				),
				Engine.when(model.signal().map(|state| !state.hosts.listed.is_empty()), || Menu.item(Engine.const("hosts"), Engine.const("Hosts settings"), model.update(|state| { ..Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "hosts"), menu: "" })), || Engine.text("")),
				Engine.when(model.signal().map(|state| state.capabilities.contains(Capability.usage_v1) or state.capabilities.contains(Capability.limits_v1)), || Menu.item(Engine.const("usage"), Engine.const("Usage & limits"), model.update(|state| { ..Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "usage"), menu: "" })), || Engine.text("")),
				Menu.item(Engine.const("host"), Engine.const("Host settings"), model.update(|state| { ..Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "host"), menu: "" })),
				# Into the box's Feedback project (ui/ReportDesk.roc).
				Engine.when(model.signal().map(Model.reportable), || Menu.item(Engine.const("report"), Engine.const("Report a problem with liton"), model.update(Model.open_report)), || Engine.text("")),
			],
		)
	}

	## While a pane is held, the page reports the pointer (`Drag.pointer`):
	## its moves drag the pane, and its release drops it.
	drag_effects : State(Ctx, Model.State), State(Ctx, Drag.Gesture) -> List(Elem(Ctx))
	drag_effects = |model, drag| [
		Engine.watch_latest(
			# A locked UI's layout stays as it is: the pane held doesn't move.
			drag.signal().map2(model.signal(), |gesture, state| if (state.locked) NotHolding else Drag.held(gesture)),
			|held|
				match held {
					Holding({ pointer, column, row, .. }) => [Drag.pointer.ask({ pointer, column, row })]
					NotHolding => []
				},
			model.on_result(
				|state, held, res|
					match (held, res) {
						(Holding(holding), Ok(at)) => Drag.dropped(state, holding, at)
						_ => state
					},
			).also(
				drag.on_result(
					|gesture, _, res|
						match res {
							Ok(at) => Drag.heard(gesture, at)
							Err(_) => Drag.idle
						},
				),
			),
		),
	]

	## A picture of the pane dragged, its title, following the pointer.
	ghost : State(Ctx, Model.State), State(Ctx, Drag.Gesture) -> Elem(Ctx)
	ghost = |model, drag|
		Engine.when(
			drag.signal().map(Drag.dragging),
			||
				Html.div_attrs(
					[
						Engine.class("drag-ghost"),
						Engine.test_id("drag-ghost"),
						Engine.attr("aria-hidden", "true"),
						Engine.attr_s(
							"style",
							drag.signal().map(
								|gesture|
									match gesture {
										Dragging({ at, .. }) => "transform: translate(${at.x.to_str()}px, ${at.y.to_str()}px)"
										_ => ""
									},
							),
						),
					],
					[
						Engine.text_s(
							model.signal().map2(
								drag.signal(),
								|state, gesture|
									match gesture {
										Dragging({ pane, .. }) => Liton.label(state, Model.pane(state, pane))
										_ => ""
									},
							),
						),
					],
				),
			|| Engine.text(""),
		)

	## Every request to the daemon is a call or a poll of /liton/v1
	## (docs/protocol.md). One poll at a time follows every topic the panes
	## show, each second and at once when what they show changes, from what
	## the daemon keeps; one refresh at a time, where the daemon offers it,
	## has it ask its providers, and a poll follows its answer. The
	## manifest is asked for again once this browser is paired, and a 401
	## shows the pair screen (ui/Pairing.roc).
	effects : State(Ctx, Model.State) -> List(Elem(Ctx))
	effects = |model| [
		Engine.watch(
			model.signal().map(|state| state.pairing.paired),
			|_| [Engine.http_body({ url: "/liton/v1/manifest", timeout: Ms(5000) })],
			model.on_result(
				|state, _, res| {
					text = res ?? ""
					decoded : Try(Manifest.Offered, _)
					decoded = Json.parse(text)
					# The setup's presets and themes, which a daemon may leave out.
					match (res, decoded) {
						(Err(Status(401)), _) => Pairing.refused(state)
						(_, Ok(offered)) => Model.set_up(Model.served({ ..Model.advertise(state, offered), locked: Liton.locked_by(text), people: { ..state.people, address: Liton.address_in(text) } }, Liton.version_in(text)), Setup.offered_from_json(text) ?? Setup.offered(Setup.empty))
						(_, Err(_)) => { ..state, notice: "Could not read the daemon's manifest.", unreachable: Bool.True }
					}
				},
			),
		),
		Engine.watch(Engine.const({}), |_| [Engine.interval(1000)], model.on_result(|state, _, at| Model.tick(state, at ?? state.now))),
		Engine.watch_changes(model.signal().map(|state| state.palette.picked), |_| [Engine.command(Engine.scroll_into_view("palette-picked", {}))], Engine.ignore({})),
		# A file picked in the Review surface's navigator scrolls its view to it.
		Engine.watch_changes(model.signal().map(|state| state.review_desk.scroll), |scroll| scroll.refs.map(|ref| Engine.command(Engine.scroll_into_view(ref, { block: Start }))), Engine.ignore({})),
		Engine.watch(model.signal().map(|state| state.keys_typed), |typed| if (typed.keys.is_empty()) [] else [Engine.timer(1500)], model.on_result(|state, typed, _| Keymap.paused(state, typed.serial))),
		Engine.watch(model.signal().map(Model.subjects), |_| [Engine.again({})], model.on_result(|state, _, _| Model.follow(state))),
		# The latest poll only: one replaced on its way is given up (see `Model.follow`).
		Engine.watch_latest(
			model.signal().map(|state| state.poll),
			|poll| if (poll.topics.is_empty()) [] else [Engine.http_body({ method: "POST", url: "/liton/v1/poll", headers: [("Content-Type", "application/json")], body: Json.to_str({ topics: poll.topics, cached: Bool.True }), timeout: Ms(10000), max_bytes: Liton.answer_limit_bytes })],
			model.on_result(
				|state, poll, res| {
					decoded : Try(Protocol.Polled, _)
					decoded = Json.parse(res ?? "")
					match (res, decoded) {
						(Err(Status(401)), _) => Pairing.refused(Model.poll_failed(state))
						(_, Ok(answer)) => Model.polled(Model.served({ ..state, unreachable: Bool.False, refresh: { ..state.refresh, offered: answer.refresh == Ok(Bool.True) }, sign_ins: answer.sign_ins ?? [] }, answer.version), poll, answer.topics)
						(_, Err(_)) => Model.poll_failed(state)
					}
				},
			),
		),
		# Paseo answers a directory's first status in seconds, and the daemon
		# gives up on it after 30.
		Engine.watch_changes(
			model.signal().map(|state| state.refresh.serial),
			|_| [Engine.http_body({ method: "POST", url: "/liton/v1/refresh", headers: [("Content-Type", "application/json")], body: "{}", timeout: Ms(35000) })],
			model.on_result(|state, _, _| Model.refreshed(state)),
		),
		Engine.watch_changes(
			model.signal().map(|state| state.attention_outbox),
			|outbox| [Liton.call(Json.to_str({ capability: "attention.v1", request: outbox.request }))],
			model.on_result(
				|state, outbox, res| {
					decoded : Try(Protocol.Answer(Attention.Response), _)
					decoded = Json.parse(res ?? "")
					Model.attention_answered(state, outbox.serial, decoded ?? Err({ code: Unavailable, message: "The daemon did not answer." }))
				},
			),
		),
		# The page of history a History pane on screen asks for, the latest
		# asked superseding the others.
		Engine.watch_latest(
			model.signal().map(Model.history_wanted),
			|wanted| wanted.map_ok(|asked| [Liton.call(Json.to_str({ capability: "chat.v1", request: ListHistory({ search: asked.search, cursor: asked.cursor, limit: History.page_size }) }))]) ?? [],
			model.on_result(|state, wanted, res| wanted.map_ok(|asked| Model.history_listed(state, asked, res ?? "")) ?? state),
		),
		Engine.watch(model.signal().map(Model.needs_you), |count| [Engine.command(Engine.title(if (count == 0) "liton" else "(${count.to_str()}) liton"))], Engine.ignore({})),
		Engine.watch_changes(
			model.signal().map(|state| state.outbox),
			|outbox| [Liton.call(Json.to_str({ capability: "chat.v1", request: outbox.request }))],
			model.on_result(
				|state, outbox, res| {
					decoded : Try(Protocol.Answer(Chat.Response), _)
					decoded = Json.parse(res ?? "")
					Model.called(state, outbox.serial, decoded ?? Err({ code: Unavailable, message: "The daemon did not answer." }))
				},
			),
		),
		# An agent or workspace to create, whose answer may take a provider a
		# while, a review.v1, rooms.v1 or tickets.v1 request, or an edit of a listing.
		Engine.watch_changes(
			model.signal().map(|state| state.call_outbox),
			|outbox| [Engine.http_body({ method: "POST", url: "/liton/v1/call", headers: [("Content-Type", "application/json")], body: outbox.text, timeout: Ms(60000), max_bytes: Liton.answer_limit_bytes })],
			model.on_result(
				|state, outbox, res|
					match outbox.key {
						"review.v1" => Model.reviewed(state, outbox.serial, res ?? "")
						"rooms.v1" => Model.rooms_answered(state, outbox.serial, res ?? "")
						"tickets.v1" => Model.tickets_answered(Model.image_answered(state, outbox.serial, res ?? ""), outbox.serial, res ?? "")
						"start" => Model.start_answered(state, outbox.serial, res ?? "")
						"open-folder" => Model.folder_answered(state, outbox.serial, res ?? "")
						"schedules.v1" => Model.schedules_answered(state, outbox.serial, res ?? "")
						"hosts.v1" => Model.hosts_answered(state, outbox.serial, res ?? "")
						"connections.v1" => Model.connections_answered(state, outbox.serial, res ?? "")
						"limits.v1" => Model.limits_answered(state, outbox.serial, res ?? "")
						"usage.v1" => Model.usage_answered(state, outbox.serial, res ?? "")
						"people.v1" => Model.people_answered(state, outbox.serial, res ?? "")
						"report" => Model.report_answered(state, outbox.serial, res ?? "")
						"edit" => Model.edit_answered(state, outbox.serial, res ?? "")
						_ => Model.created(state, outbox.serial, res ?? "")
					},
			),
		),

		Engine.watch(model.signal().map(|state| state.jump), |jump| [(jump.replace, Engine.replace(jump.replace)), (jump.push, Engine.push(jump.push)), (jump.panel, Focus(jump.panel))].keep_if(|(text, _)| !text.is_empty()).map(|(_, command)| Engine.command(command)), Engine.ignore({})),
		# The browser's back and forward show the panel the URL names.
		Engine.watch(
			Engine.const({}),
			|_| [Engine.popstate({})],
			model.on_result(
				|state, _, res|
					match res {
						Ok(url) => Model.went(state, url)
						Err(_) => state
					},
			),
		),
		Engine.watch(
			Engine.const({}),
			|_| [Engine.media_changes(Liton.coarse_pointer_query)],
			model.on_result(|state, _, res| { ..state, coarse_pointer: res ?? state.coarse_pointer }),
		),
		# A draft sent or dictated replaces what its box shows, focused or not.
		Engine.watch_changes(model.signal().map(|state| state.drafts_rewritten), |rewritten| [Engine.command(ApplyValue("composer-${rewritten.pane}")), Engine.command(Focus("composer-${rewritten.pane}"))], Engine.ignore({})),
		# The pane that jumped is the latest in `jumps`.
		Engine.watch_changes(model.signal().map(|state| state.jumps), |jumps| jumps.last().map_ok(|jumped| [Engine.command(Focus("latest-${jumped.pane}"))]) ?? [], Engine.ignore({})),
		# A report of a problem opened attaches the browser it is written in.
		Engine.watch_changes(
			model.signal().map(|state| state.report.open),
			|open| if (open) [Ports.browser.ask({})] else [],
			model.on_result(|state, _, res| Model.with_report(state, |report| ReportDesk.with_browser(report, res ?? ""))),
		),
		Engine.watch_changes(model.signal().map(|state| state.reloads), |_| [Engine.command(Ports.reload.send({}))], Engine.ignore({})),
		# Once you mention an agent, the browser is asked to let liton notify
		# you; then each message for you notifies you while the page is in
		# the background, and a click opens its thread.
		Engine.watch_changes(model.signal().map(|state| state.notifications.asked), |asked| if (asked) [Engine.command(Ports.notify_permission.send({}))] else [], Engine.ignore({})),
		Engine.watch_changes(model.signal().map(|state| { serial: state.notifications.serial, shown: state.notifications.shown }), |{ shown, .. }| shown.map(|notification| Engine.command(Ports.notify.send(notification))), Engine.ignore({})),
		Engine.watch(
			Engine.const({}),
			|_| [Ports.notified.ask({})],
			model.on_result(
				|state, _, res| {
					clicked : Try({ room_id : Str, root : Str }, _)
					clicked = Json.parse(res ?? "")
					match clicked {
						Ok(thread) => Model.open_room_thread(state, thread)
						Err(_) => state
					}
				},
			),
		),
		Engine.watch_changes(
			model.signal().map(|state| state.clipboard),
			|clipboard| [Ports.copy.ask(clipboard.text)],
			model.on_result(|state, clipboard, res| Model.copy_answered(state, clipboard.serial, res == Ok(Bool.True))),
		),
		Engine.watch_changes(
			model.signal().map(|state| Json.to_str(Model.deck_snapshot(state))),
			|text| [Engine.command(Engine.storage_set(Local, { key: Liton.snapshot_key, value: text }))],
			Engine.ignore({}),
		),
		Engine.watch_changes(model.signal().map(|state| Json.to_str(state.tickets.saved)), |text| [Engine.command(Engine.storage_set(Local, { key: Liton.views_key, value: text }))], Engine.ignore({})),
		Engine.watch(model.signal().map(|state| state.surface), |surface| [Engine.command(Engine.storage_set(Local, { key: Liton.surface_key, value: surface }))], Engine.ignore({})),
		Engine.watch_changes(model.signal().map(|state| state.review_desk.viewed), |viewed| [Engine.command(Engine.storage_set(Local, { key: ReviewDesk.viewed_key, value: Json.to_str(viewed) }))], Engine.ignore({})),
		Engine.watch_changes(model.signal().map(|state| state.glass), |glass| [Engine.command(Engine.storage_set(Local, { key: Liton.glass_key, value: if (glass) "on" else "off" }))], Engine.ignore({})),
		# A trackpad's swipe across the page goes to the deck's next or
		# previous surface, while nothing covers it.
		Engine.watch(
			model.signal().map(|state| state.deck.len() > 1 and !state.locked),
			|several| if (several) [Ports.swipe.ask({})] else [],
			model.on_result(
				|state, _, res|
					match res {
						_ if state.show_settings or state.palette.open => state
						Ok("next") => Model.step_surface(state, Next)
						Ok("previous") => Model.step_surface(state, Previous)
						_ => state
					},
			),
		),
		# Files dropped on, pasted into or picked for a chat's composer.
		Engine.watch(
			Engine.const({}),
			|_| [Ports.attach.ask({})],
			model.on_result(
				|state, _, res|
					match res {
						Ok(text) => Model.attached(state, text)
						_ => state
					},
			),
		),
		# Another window's change to the deck, such as a surface added there,
		# shows here too.
		Engine.watch(
			Engine.const({}),
			|_| [Engine.storage_changes(Liton.snapshot_key)],
			model.on_result(
				|state, _, res|
					match res {
						Ok(Set(text)) => Model.deck_changed(state, text)
						_ => state
					},
			),
		),
	]

	## The most an answer of the daemon's may hold, past roc-signals's 8 MB
	## default: a call carries attachments of up to 16 MB (the daemon's
	## `call_limit_bytes`), and a call's answer or a poll can carry them back.
	answer_limit_bytes : U64
	answer_limit_bytes = 64 * 1024 * 1024

	## A call, its JSON `body` naming the capability and holding the request.
	## It may carry a message's attachments, up to a call's 16 MB, which take
	## more than a few seconds to send over a slow link, so it waits as long
	## as the room's composer does before saying the daemon didn't answer.
	call : Str -> Engine.Ask(Str, Engine.HttpError)
	call = |body| Engine.http_body({ method: "POST", url: "/liton/v1/call", headers: [("Content-Type", "application/json")], body, timeout: Ms(60000), max_bytes: Liton.answer_limit_bytes })

	## Tiling's bar over the tiles: liton's name and, as status modules, what
	## needs you, the agents running and Settings, which picks the preset (as
	## Alt+1 to 9 do).
	bar : State(Ctx, Model.State) -> Elem(Ctx)
	bar = |model|
		Engine.element(
			"header",
			[Engine.class("bar")],
			[
				Html.span_s(Engine.const("liton"), [Engine.class("brand")]),
				Html.div(
					"modules",
					[
						Liton.count_module(model.signal().map(Model.needs_you), "needs-you", "need you"),
						Liton.count_module(model.signal().map(Model.running), "running", "running"),
						Liton.usage_meter(model),
						Liton.settings_toggle(model, "module icon settings-toggle"),
					],
				),
			],
		)

	## Where the box's UI is, as a manifest's `address` says, such as
	## `https://box.example.ts.net`; "" from a daemon that doesn't say.
	address_in : Str -> Str
	address_in = |text| {
		said : Try({ address : Str }, _)
		said = Json.parse(text)
		said.map_ok(|{ address }| address) ?? ""
	}

	## The version of liton a manifest says the daemon serves, if it says.
	version_in : Str -> Try(Manifest.Version, [Missing])
	version_in = |text| {
		said : Try({ version : Manifest.Version }, _)
		said = Json.parse(text)
		said.map_ok(|{ version }| version).map_err(|_| Missing)
	}

	## Whether a manifest's `access` says this device's UI is locked; one
	## from before roles says nothing, so it isn't.
	locked_by : Str -> Bool
	locked_by = |text| {
		said : Try({ access : { locked : Bool } }, _)
		said = Json.parse(text)
		said.map_ok(|{ access }| access.locked) ?? Bool.False
	}

	## How much of their limits the accounts nearest them have used, beside
	## Settings: a bar each for the 5-hour window and the week, filling up
	## to the limit, or the whole window with none, amber near it and red
	## past it, opening Settings' Usage & limits. Nothing before an account
	## tells its usage.
	usage_meter : State(ctx, Model.State) -> Elem(ctx)
	usage_meter = |model| {
		shown = model.signal().map(|state| LimitDesk.meter(state.limits))
		said = shown.map(|windows| Str.join_with(windows.map(|window| "${window.short} ${window.used_pct.to_str()}%${window.limit_pct.map_ok(|most| " of ${most.to_str()}%") ?? ""}"), " · "))
		Engine.when(
			shown.map(|windows| !windows.is_empty()),
			|| Engine.element(
				"button",
				[Engine.attr("type", "button"), Engine.class("module usage-meter"), Html.aria_label_s(said.map(|text| "Usage: ${text}")), Engine.attr_s("title", said), Engine.test_id("usage-meter"), Engine.on_click(model.update(|state| { ..Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "usage"), menu: "" }))],
				[
					Engine.each(
						shown.map(|drawn| Engine.Rows.distinct(drawn, |window| window.short)),
						|row|
							Engine.element(
								"span",
								[Engine.class("usage-meter-window")],
								[
									Html.span_s(row.field(|window| window.short), [Engine.class("usage-meter-name")]),
									Html.span_s(Engine.const(""), [Engine.class_s(row.field(|window| Liton.limit_class("usage-bar", window.state))), Engine.attr_s("style", row.field(|window| "--used: ${window.fill.to_str()}")), Engine.attr("aria-hidden", "true")]),
								],
							),
					),
				],
			),
			|| Engine.text(""),
		)
	}

	## Opens or closes Settings; in a locked UI, opens its Passkeys & devices
	## alone.
	settings_toggle : State(ctx, Model.State), Str -> Elem(ctx)
	settings_toggle = |model, class| Engine.when(model.signal().map(|state| !state.locked), || Html.button("", [Engine.class(class), Html.aria_label("Settings"), Engine.attr_s("title", model.signal().map(|state| "Settings (${Keymap.text_of(state.operating_system, Keymap.defaults, "settings")})")), Html.flag("aria-expanded", model.signal().map(|state| state.show_settings))], model.update(Model.toggle_settings)), || Html.button("Passkeys & devices", [Engine.class("account-toggle")], model.update(Model.open_passkeys)))

	## The palette over everything, which a click outside closes: a box to
	## type in, and the entries what is typed matches, each with its group
	## and keys. The arrows, or Ctrl+N and Ctrl+P, pick one, and Enter or a
	## click runs it. Ctrl+K, heard here though a text box, closes it.
	palette : State(Ctx, Model.State) -> Elem(Ctx)
	palette = |model| {
		moves = [Engine.Chord.plain("ArrowDown"), Engine.Chord.plain("ArrowUp"), Engine.Chord.plain("Enter"), Engine.Chord.plain("n").with_ctrl(), Engine.Chord.plain("p").with_ctrl(), Engine.Chord.plain("k").with_ctrl()]
		moved = |state, key|
			match key.key {
				"Enter" => Palette.run_picked(state)
				"k" => Commands.close(state)
				"ArrowUp" | "p" => Palette.move(state, Up)
				_ => Palette.move(state, Down)
			}
		shown = model.signal().map(Palette.shown)
		Engine.when(
			model.signal().map(|state| state.palette.open),
			||
				Html.div(
					"palette-layer",
					[
						Html.div_attrs([Engine.class("palette-backdrop"), Engine.on_click(model.update(Commands.close))], []),
						Html.section_attrs(
							"Palette",
							[Engine.class("palette"), Engine.attr("role", "dialog")],
							[
								# Password managers fill any text box that looks like a login unless
								# told not to, each by its own attribute (Bitwarden, 1Password,
								# LastPass, Dashlane); a search combobox reads as no login.
								Html.text_input(Engine.const("Command or place"), "search", model.signal().map(|state| state.palette.query), [Engine.ref("palette"), Engine.attr("placeholder", "Type a command, session or workspace"), Engine.attr("autocomplete", "off"), Engine.attr("role", "combobox"), Engine.attr("aria-autocomplete", "list"), Engine.attr("spellcheck", "false"), Engine.attr("data-bwignore", "true"), Engine.attr("data-1p-ignore", "true"), Engine.attr("data-lpignore", "true"), Engine.attr("data-form-type", "other"), Engine.on_key({ keymap: Engine.const(Engine.Keymap.prevent(moves)) }, model.set_value(moved))], model.set_value(Palette.typed)),
								Engine.when(shown.map(List.is_empty), || Html.p("Nothing matches.", "palette-empty"), || Engine.text("")),
								Html.ul(
									[Engine.class("palette-entries"), Engine.attr("role", "listbox"), Html.aria_label("Commands and places")],
									[
										Engine.each(
											shown.map(|drawn| Engine.Rows.distinct(drawn, |entry| entry.key)),
											|row|
												Html.li(
													[],
													[
														Engine.element(
															"button",
															[
																Engine.attr("type", "button"),
																Engine.attr("role", "option"),
																Engine.class("palette-entry"),
																Html.aria_label_s(row.field(|entry| entry.title)),
																Html.flag("aria-selected", row.field(|entry| entry.picked)),
																Engine.ref_s(row.field(|entry| if (entry.picked) "palette-picked" else "")),
																Engine.on_click(model.lift_row().update_by(row.key(), Palette.run)),
															],
															[
																Html.span_s(row.field(|entry| entry.title), [Engine.class("palette-title")]),
																Html.span_s(row.field(|entry| entry.group), [Engine.class("palette-group")]),
																Engine.element("kbd", [], [Engine.text_s(row.field(|entry| entry.keys))]),
															],
														),
													],
												),
										),
									],
								),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## The keys and what each runs, as `Keymap.defaults` binds them, which
	## Escape or a click outside closes.
	shortcuts : State(Ctx, Model.State) -> Elem(Ctx)
	shortcuts = |model|
		Engine.when(
			model.signal().map(|state| state.show_shortcuts),
			||
				Html.div(
					"palette-layer",
					[
						Html.div_attrs([Engine.class("palette-backdrop"), Engine.on_click(model.update(Commands.close))], []),
						Html.section_attrs(
							"Keys",
							[Engine.class("palette shortcuts"), Engine.attr("role", "dialog")],
							[
								Html.h2("Keys", ""),
								Liton.key_list(model),
							],
						),
					],
				),
			|| Engine.text(""),
		)

	## What went wrong last, over the tiles until dismissed or replaced; and
	## while the daemon answers slowly or not at all, that it is waited for.
	toast : State(Ctx, Model.State) -> Elem(Ctx)
	toast = |model|
		Html.div(
			"toasts",
			[
				Engine.when(
					model.signal().map(|state| Model.daemon_waited(state) != Answering),
					|| Html.div_attrs([Engine.class("toast waiting"), Engine.attr("role", "status"), Engine.test_id("daemon-waited")], [Spinner.spinner("Connecting", Inline), Html.span_s(model.signal().map(|state| if (Model.daemon_waited(state) == Unreachable) "Can't reach the daemon. Trying again…" else "Waiting for the daemon…"), [])]),
					|| Engine.text(""),
				),
				# A tab left open across an upgrade runs the old UI until reloaded.
				Engine.when(
					model.signal().map(Model.outdated),
					|| Html.div_attrs([Engine.class("toast"), Engine.attr("role", "status"), Engine.test_id("outdated")], [Html.span_s(Engine.const("A new version of liton is available."), []), Html.button("Reload to update", [Engine.class("primary")], model.update(Model.reload))]),
					|| Engine.text(""),
				),
				Liton.notice(model),
			],
		)

	## What went wrong last, until dismissed or replaced.
	notice : State(Ctx, Model.State) -> Elem(Ctx)
	notice = |model|
		Engine.when(
			model.signal().map(|state| !state.notice.is_empty()),
			|| Html.div_attrs([Engine.class("toast"), Engine.attr("role", "status")], [Html.span_s(model.signal().map(|state| state.notice), [Engine.test_id("notice")]), Engine.when(model.signal().map(Model.reportable), || Html.button("Report a problem", [], model.update(Model.open_report)), || Engine.text("")), Liton.icon_button(Engine.const("Dismiss"), "icon dismiss", model.update(|state| { ..state, notice: "" }))]),
			|| Engine.text(""),
		)

	## A count and what it counts, marked while it isn't 0.
	count_module : Signal(Ctx, U64), Str, Str -> Elem(Ctx)
	count_module = |count, class, counted|
		Engine.element(
			"span",
			[Engine.class_s(count.map(|shown| if (shown > 0) "module ${class} counting" else "module ${class}")), Engine.test_id(class)],
			[Html.span_s(count.map(|shown| shown.to_str()), [Engine.class("count")]), Html.span_s(Engine.const(" ${counted}"), [Engine.class("counted")])],
		)

	## Shows or hides a drawer, named by its panes when hovered, with the
	## `workspace_changes` shown beside its icon, which is the
	## stylesheet's, as are those of every button of class `icon`.
	drawer_toggle : State(ctx, Model.State), Model.Slot, Signal(ctx, Model.Counts) -> Elem(ctx)
	drawer_toggle = |model, drawer, workspace_changes| {
		command = if (drawer == Left) "drawer.left" else "drawer.right"
		panes = model.signal().map(|state| "${Str.join_with(state.grid.tiles.keep_if(|tile| Model.slot_of(state, tile.id) == drawer).join_map(|tile| Model.shown_panes(state, tile).map(|pane| Liton.label(state, pane))), " · ")} (${Keymap.text_of(state.operating_system, Keymap.defaults, command)})")
		Engine.element(
			"button",
			[
				Engine.attr("type", "button"),
				Engine.class("icon drawer-toggle drawer-${Model.slot_name(drawer)}"),
				Html.aria_label(if (drawer == Left) "Left drawer" else "Right drawer"),
				Engine.attr_s("title", panes),
				Html.flag("aria-expanded", model.signal().map(|state| !state.collapsed.contains(drawer))),
				Engine.on_click(model.update(|state| Model.toggle_drawer(state, drawer))),
			],
			[Html.span_s(workspace_changes.map(|counts| counts.added), [Engine.class("added")]), Html.span_s(workspace_changes.map(|counts| counts.removed), [Engine.class("removed")])],
		)
	}

	## Where a pane's header is in a Workbench: the main area's shown tab,
	## with the drawers' buttons at its ends, or the left drawer's, with
	## Settings, which CSS moves to its bottom left on a wide screen. While
	## the left drawer is hidden or empty, Settings is in the main area's.
	## A workspace tile's header has them in its place.
	header_place : Model.State, Model.Tile, Str -> [MainTab, MainTabWithSettings, LeftTab, Elsewhere]
	header_place = |state, tile, pane_id| {
		left_shown = !state.collapsed.contains(Left) and state.grid.tiles.any(|listed| Model.slot_of(state, listed.id) == Left and !listed.panes.is_empty())
		first = tile.id == Model.slot_tile(state, Model.slot_of(state, tile.id))
		match Model.slot_of(state, tile.id) {
			_ if state.shell != Workbench or tile.active != pane_id or !first or Model.workspace_tile(state) == Ok(tile.id) => Elsewhere
			Main => if (left_shown) MainTab else MainTabWithSettings
			Left => LeftTab
			_ => Elsewhere
		}
	}

	## What Settings says the keys do, written as the platform writes them.
	keys_help : Model.Platform -> Str
	keys_help = |system| {
		key = |command| Keymap.text_of(system, Keymap.defaults, command)
		heard = if (system == Mac) "in a text box too" else "outside a text box"
		"${Keymap.text(system, ["Alt+1"])} to ${Keymap.text(system, ["Alt+9"])} show them too, in this order, outside a text box, and ${Keymap.text(system, ["Mod+1"])} to ${Keymap.text(system, ["Mod+9"])}, or G then 1 to 9, go to that workspace. D then ] or [ goes to the deck's next or previous surface, and D then 1 to 9 to that one, as a swipe across a trackpad with two fingers, or across the deck's strip on a phone, goes to the next or previous: three fingers are the system's, which a page can't hear. ${key("drawer.left")} and ${key("drawer.right")} show or hide the drawers, ${key("settings")} opens Settings and ${key("palette")} the palette of commands and places, ${heard}; ? outside a text box lists every key, and Escape closes the palette, the keys, a menu or Settings, or else stops the chat's agent."
	}

	## Settings, a page of its own: a rail of its sections, App's, the
	## surface's and the snapshot, beside the section picked, which opens at
	## the surface's. On a phone the rail is a list, and a section picked
	## covers it until its ← goes back.
	settings : State(Ctx, Model.State) -> Elem(Ctx)
	settings = |model| {
		picked = model.signal().map(|state| if (state.locked) "devices" else state.settings_page.section)
		shown = |section, view| Engine.when(picked.map(|id| id == section), view, || Engine.text(""))
		unlocked = |view| Engine.when(model.signal().map(|state| !state.locked), view, || Engine.text(""))
		Engine.when(
			model.signal().map(|state| state.show_settings),
			||
				Html.section_attrs(
					"Settings",
					[Engine.class_s(model.signal().map(|state| if (state.settings_page.pushed) "settings pushed" else "settings"))],
					[
						Engine.element(
							"nav",
							[Engine.class("settings-rail"), Html.aria_label("Sections")],
							[
								Html.button("← Back", [Engine.class("settings-close"), Html.aria_label("Close settings")], model.update(Model.toggle_settings)),
								unlocked(|| Html.h3("App", "settings-group")),
							]
								.concat(Liton.settings_sections.map(|(section, title)| unlocked(|| Liton.section_button(model, section, title))))
								.concat([unlocked(|| Html.h3("Host", "settings-group")), unlocked(|| Html.button_s(model.signal().map(|state| if (state.daemon.name.is_empty()) "This daemon" else state.daemon.name), [Html.flag("aria-pressed", model.signal().map(|state| state.settings_page.section == "host"))], model.update(|state| Model.show_section(state, "host")))), unlocked(|| Liton.section_button(model, "hosts", "Hosts")), unlocked(|| Liton.section_button(model, "usage", "Usage & limits")), Engine.when(model.signal().map(|state| state.capabilities.contains(Capability.connections_v1) and !state.locked), || Liton.section_button(model, "connections", "Connections"), || Engine.text("")), Liton.section_button(model, "devices", "Passkeys & devices"), Engine.when(model.signal().map(|state| state.capabilities.contains(Capability.people_v1) and !state.locked), || Liton.section_button(model, "people", "People"), || Engine.text(""))])
								.concat([unlocked(|| Html.h3("Surface", "settings-group")), unlocked(|| Liton.section_button(model, "deck", "Deck")), unlocked(|| Liton.section_button(model, "surface", "Surface")), unlocked(|| Liton.section_button(model, "snapshot", "Snapshot"))]),
						),
						Html.div(
							"settings-detail",
							[
								Html.div(
									"settings-header",
									[
										Html.button("←", [Engine.class("back-to-sections"), Html.aria_label("Back to the sections")], model.update(|state| { ..state, settings_page: { ..state.settings_page, pushed: Bool.False } })),
										Html.h2_s(model.signal().map(|state| if (state.settings_page.section == "host") "Host · ${state.daemon.name}" else Liton.section_title(state.settings_page.section)), []),
									],
								),
								shown("appearance", || Liton.appearance(model)),
								shown("keys", || Liton.keys_section(model)),
								shown("voice", || Liton.voice_section(model)),
								shown("about", || Liton.about(model)),
								shown("host", || Liton.host_section(model)),
								shown("hosts", || Liton.hosts_section(model)),
								shown("usage", || Liton.usage_section(model)),
								shown("connections", || Liton.connections_section(model)),
								shown("devices", || Pairing.section(model)),
								shown("people", || Liton.people_section(model)),
								shown("deck", || Liton.deck_section(model)),
								shown("surface", || Liton.surface_section(model)),
								shown("snapshot", || Liton.snapshot_section(model)),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## App's sections in Settings' rail, by id and title.
	settings_sections : List((Str, Str))
	settings_sections = [("appearance", "Appearance"), ("keys", "Keys"), ("voice", "Voice"), ("about", "About")]

	## The title of Settings' section `section`.
	section_title : Str -> Str
	section_title = |section| Liton.settings_sections.concat([("hosts", "Hosts"), ("usage", "Usage & limits"), ("connections", "Connections"), ("devices", "Passkeys & devices"), ("people", "People"), ("deck", "Deck"), ("surface", "Surface"), ("snapshot", "Snapshot")]).find_first(|(id, _)| id == section).map_ok(|(_, title)| title) ?? section

	## Settings' Usage & limits: each account's windows, how much of each
	## is used, the weekly one amber near the weekly limit and red past it,
	## and when each resets, with Refresh; and the weekly limit and each
	## session's default context limit, each a slider set once let go and
	## shown at once.
	usage_section : State(Ctx, Model.State) -> Elem(Ctx)
	usage_section = |model| {
		desk = model.signal().map(|state| state.limits)
		limit_row = |scope, name, test_name, help|
			Html.div(
				"settings-row limit-row",
				[
					Html.p(name, "settings-row-title"),
					Html.span_s(desk.map(|shown| if (LimitDesk.pending(shown, scope)) "${LimitDesk.limit_text(LimitDesk.percent(shown, scope))} · saving…" else LimitDesk.limit_text(LimitDesk.percent(shown, scope))), [Engine.class("limit-value"), Engine.test_id(test_name)]),
					Liton.limit_slider(Engine.const(name), desk.map(|shown| LimitDesk.percent(shown, scope)), model.set_value(|state, text| Model.set_limit(state, scope, text))),
					Html.p(help, "help"),
				],
			)
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"Accounts",
					[
						Engine.each(
							desk.map(|shown| LimitDesk.rows(shown, Bool.False)).map(|drawn| Engine.Rows.distinct(drawn, |row| row.key)),
							|row| Liton.usage_window(model.signal().lift_row(), row.field(|shown| shown), "usage-window"),
						),
						Engine.when(desk.map(|shown| shown.reports.is_empty()), || Html.div("settings-row", [Html.p("No account tells its usage yet. Paseo tells its accounts' plans from 0.11.", "help")]), || Engine.text("")),
						Html.div("settings-row", [Html.button_s(desk.map(|shown| if (shown.refreshing > 0) "Refreshing…" else "Refresh"), [Html.boolean("disabled", desk.map(|shown| shown.refreshing > 0))], model.update(Model.refresh_usage))]),
					],
				),
				Liton.settings_card(
					"Limits",
					[
						limit_row(Week, "Weekly limit", "weekly-limit", "Of each account's weekly quota. Past it, the daemon refuses new messages to its sessions and new agents on it; a turn already running finishes."),
						limit_row(FiveHour, "5-hour limit", "five-hour-limit", "Of each account's 5-hour window. Past it, the daemon refuses new messages to its sessions and new agents on it; a turn already running finishes. Below 100% keeps the rest in reserve."),
						limit_row(Default, "Each session's context", "default-limit", "Of its context window, for each session without a limit of its own, set from its composer's context meter. Past it, the daemon refuses new messages to it but /compact."),
					],
				),
			],
		)
	}

	## A window of an account's plan: its name, a bar of how much is used,
	## amber or red as its week nears or passed the weekly limit, and the
	## percent, with when it resets; or, heading its windows, an account,
	## with why it tells no usage, if it doesn't.
	usage_window : Signal(ctx, Model.State), Signal(ctx, LimitDesk.Row), Str -> Elem(ctx)
	usage_window = |state, window, class|
		Html.div_s(
			window.map(|shown| if (shown.account) "settings-row usage-account" else class),
			[
				Html.span_s(window.map(|shown| shown.title), [Engine.class_s(window.map(|shown| if (shown.account) "settings-row-title" else "usage-window-name"))]),
				Html.span_s(Engine.const(""), [Engine.class_s(window.map(|shown| if (shown.account) "usage-bar hidden" else Liton.limit_class("usage-bar", shown.state))), Engine.attr_s("style", window.map(|shown| "--used: ${shown.percent.to_str()}")), Engine.attr("aria-hidden", "true")]),
				Html.span_s(window.map2(state, |shown, now| if (shown.account) shown.detail else Str.join_with(["${shown.percent.to_str()}%", if (shown.detail.is_empty()) "" else "resets ${Model.until(now, shown.detail)}"].drop_if(Str.is_empty), " · ")), [Engine.class_s(window.map(|shown| if (shown.account) "help limit-warning over" else "usage-window-used"))]),
			],
		)

	## A section in Settings' rail, pressed while shown.
	section_button : State(Ctx, Model.State), Str, Str -> Elem(Ctx)
	section_button = |model, section, title| Html.button(title, [Html.flag("aria-pressed", model.signal().map(|state| state.settings_page.section == section))], model.update(|state| Model.show_section(state, section)))

	## A card of settings under its title, as Paseo's: rows that touch.
	settings_card : Str, List(Elem(ctx)) -> Elem(ctx)
	settings_card = |title, rows| Html.div("settings-card-group", [Html.h3(title, ""), Html.div("settings-card", rows)])

	## The theme, the glass and the background.
	appearance : State(Ctx, Model.State) -> Elem(Ctx)
	appearance = |model|
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"Theme",
					[
						Html.div(
							"choices settings-row",
							[
								Engine.each(
									model.signal().map(|state| state.themes).map(|drawn| Engine.Rows.distinct(drawn, |theme| theme.name)),
									|row|
										Engine.element(
											"button",
											[
												Engine.attr("type", "button"),
												Engine.class("theme-choice"),
												Engine.attr_s("aria-label", row.key().map(|name| "${name} theme")),
												Html.flag("aria-pressed", row.key().map2(model.signal().lift_row(), |name, state| Model.theme_shown(state).name == name)),
												Engine.on_click(model.lift_row().update_by(row.key(), |state, name| Model.with_snapshot_text(Model.use_theme(state, name)))),
											],
											[Html.span_s(Engine.const(""), [Engine.class("swatch"), Engine.attr_s("style", row.field(Themes.swatch))]), Engine.text_s(row.key())],
										),
								),
							],
						),
						Html.div(
							"settings-row",
							[
								Engine.element("label", [Engine.class("toggle")], [Html.checkbox(Engine.const("Glass"), model.signal().map(|state| state.glass), [], model.set_value(|state, checked| { ..state, glass: checked })), Engine.text("Glass")]),
								Html.p("Blurs what is behind the tiles. Blurring is work for the graphics card: turn it off on a slow device.", "help"),
							],
						),
					],
				),
				Liton.settings_card("Background", [Html.div("settings-row", [Wallpaper.settings(model)])]),
			],
		)

	## The keys and the commands they run, as `⇧?` lists them.
	keys_section : State(Ctx, Model.State) -> Elem(Ctx)
	keys_section = |model|
		Html.div(
			"settings-section",
			[
				Html.p_s(model.signal().map(|state| Liton.keys_help(state.operating_system)), [Engine.class("help")]),
				Liton.settings_card("Bound", [Liton.key_list(model)]),
			],
		)

	## Each command bound, by its title, with its keys.
	key_list : State(Ctx, Model.State) -> Elem(Ctx)
	key_list = |model|
		Html.ul(
			[Engine.class("palette-entries")],
			[Engine.each(model.signal().map(|state| Keymap.listed(Keymap.defaults, state)).map(|drawn| Engine.Rows.distinct(drawn, |bound| bound.title)), |row| Html.li([Engine.class("shortcut")], [Html.span_s(row.field(|bound| bound.title), [Engine.class("palette-title")]), Engine.element("kbd", [], [Engine.text_s(row.field(|bound| bound.keys))])]))],
		)

	## The voice that speaks replies, while the daemon offers voice.v1.
	voice_section : State(Ctx, Model.State) -> Elem(Ctx)
	voice_section = |model|
		Html.div(
			"settings-section",
			[
				Microphone.settings(model, Liton.choices),
				Engine.when(model.signal().map(|state| state.capabilities.contains(Capability.voice_v1)), || Engine.text(""), || Html.p("No provider of this daemon offers voice.v1.", "help")),
			],
		)

	## The version of liton this page runs, the versions of what it speaks,
	## and its API docs.
	about : State(Ctx, Model.State) -> Elem(Ctx)
	about = |model|
		Liton.settings_card(
			"liton",
			[
				Html.div("settings-row", [Html.p("Version", ""), Html.p_s(model.signal().map(|state| if (state.version.running.is_empty()) "Not told by the daemon" else state.version.running), [Engine.class("help")])]),
				Html.div("settings-row", [Html.p("Protocol", ""), Html.p("liton/v1, version ${Manifest.protocol.to_str()}", "help")]),
				Html.div("settings-row", [Html.p("Snapshots", ""), Html.p("version ${Setup.snapshot_version.to_str()}", "help")]),
				Html.div("settings-row", [Html.p("Docs", ""), Engine.element("a", [Engine.attr("href", "/docs/index.html"), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener noreferrer"), Engine.class("help")], [Engine.text("The API, from the code's comments")])]),
			],
		)

	## Settings' Hosts: the daemons this one connects to (hosts.v1), each
	## with its status dot, version and when it was last online, and a ⋮
	## menu to change, switch off or on, or remove it, a removal asking to be
	## confirmed; and Add host, opening the dialog.
	## Settings' People (ui/PeopleDesk.roc): an invite to write, into a role
	## and the box's rooms, its link once made, or an agent to add; the
	## agent being added or the agent page open (`agent_card`); the invites
	## not used, each to cancel; and the people holding a role, each to
	## remove, once confirmed, as that revokes their devices, an agent's to
	## open.
	people_section : State(Ctx, Model.State) -> Elem(Ctx)
	people_section = |model| {
		desk = model.signal().map(|state| state.people)
		form = desk.map(|shown| shown.form)
		set_form = |change| model.set_value(|state, text| { ..state, people: { ..state.people, form: change(state.people.form, text) } })
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"Invite",
					[
						Html.div("settings-row", [Html.text_input(Engine.const("Who the invite is for"), "text", form.map(|shown| shown.name), [Engine.attr("placeholder", "Dana")], set_form(|shown, name| { ..shown, name }))]),
						Html.div(
							"settings-row people-roles",
							[
								Engine.text("Role"),
								Html.div_attrs(
									[Engine.class("choices"), Engine.attr("role", "group"), Engine.attr("aria-label", "Role")],
									[
										Engine.each(
											desk.map(PeopleDesk.invite_roles).map(|drawn| Engine.Rows.distinct(drawn, |role| role)),
											|row| Html.button_s(row.key(), [Html.flag("aria-pressed", row.key().map2(model.signal().lift_row(), |role, state| state.people.form.role == role))], model.lift_row().update_by(row.key(), |state, role| { ..state, people: { ..state.people, form: { ..state.people.form, role } } })),
										),
									],
								),
							],
						),
						Engine.each(
							model.signal().map(|state| state.rooms.keep_if(|room| room.provider == "rooms").map(|room| room.id)).map(|drawn| Engine.Rows.distinct(drawn, |room_id| room_id)),
							|row|
								Html.div(
									"settings-row",
									[
										Engine.element(
											"label",
											[Engine.class("toggle")],
											[
												Html.checkbox(row.key().map(|room_id| "In #${room_id}"), row.key().map2(model.signal().lift_row(), |room_id, state| state.people.form.rooms.contains(room_id)), [], model.lift_row().set_value_by(row.key(), |state, room_id, wanted| { ..state, people: { ..state.people, form: PeopleDesk.picked(state.people.form, room_id, wanted) } })),
												Engine.text_s(row.key().map(|room_id| "#${room_id}")),
											],
										),
									],
								),
						),
						Html.div(
							"settings-row",
							[
								Html.button("Make the invite link", [Engine.class("primary")], model.update(Model.invite)),
								Html.button("Add agent", [], model.update(|state| Model.open_agent(state, ""))),
								Html.p_s(form.map(|shown| shown.failed), [Engine.class("help"), Engine.attr("role", "alert"), Engine.test_id("invite-failed")]),
							],
						),
						Engine.when(
							desk.map(|shown| !shown.link.is_empty()),
							|| Html.div("settings-row", [Html.p_s(desk.map(|shown| shown.link), [Engine.class("help pair-link"), Engine.test_id("invite-link")]), Pairing.copy_button(model, "invite-link", desk.map(|shown| shown.link), "Copy the invite link"), Html.p("It lets one person in, once, within 7 days, with no pairing code: send it to them. It isn't shown again.", "help")]),
							|| Engine.text(""),
						),
					],
				),
				Engine.when(desk.map(|shown| shown.agent.open), || Liton.agent_card(model), || Engine.text("")),
				Liton.settings_card(
					"Invites",
					[
						Engine.each(
							desk.map(|shown| PeopleDesk.shown(shown).invites).map(|drawn| Engine.Rows.distinct(drawn, |invite| invite.id)),
							|row|
								Html.div(
									"settings-row",
									[
										Html.div(
											"device-text",
											[
												Html.span_s(row.field(|invite| invite.name), [Engine.class("settings-row-title")]),
												Html.p_s(row.field(|invite| Str.join_with([invite.role].concat(invite.rooms.map(|room| "#${room}")).append(if (invite.expires.is_empty()) "Inviting…" else "expires ${invite.expires}"), " · ")), [Engine.class("help")]),
											],
										),
										Html.button_s(row.field(|invite| "Cancel the invite of ${invite.name}"), [], model.lift_row().update_by(row.key(), |state, id| Model.ask_people(state, Cancel({ id: id })))),
									],
								),
						),
					],
				),
				Liton.settings_card(
					"People",
					[
						Engine.each(
							desk.map(|shown| PeopleDesk.shown(shown).people).map(|drawn| Engine.Rows.distinct(drawn, |person| person.id)),
							|row| {
								removing = row.key().map2(model.signal().lift_row(), |id, state| state.people.removing == id)
								Html.div(
									"settings-row",
									[
										Html.div("device-text", [Html.span_s(row.field(|person| person.name), [Engine.class("settings-row-title")]), Html.p_s(row.key().map2(model.signal().lift_row(), |id, state| Liton.person_detail(state, id)), [Engine.class("help")])]),
										Engine.when(
											row.field(|person| person.agent),
											|| Html.button_s(row.field(|person| "Open ${person.name}"), [], model.lift_row().update_by(row.key(), Model.open_agent)),
											|| Engine.text(""),
										),
										Engine.when(
											removing,
											|| Html.button_s(row.field(|person| "Remove ${person.name} and revoke their devices"), [Engine.class("danger")], model.lift_row().update_by(row.key(), |state, id| Model.ask_people(state, Remove({ person: id })))),
											|| Html.button_s(row.field(|person| "Remove ${person.name}"), [], model.lift_row().update_by(row.key(), |state, id| { ..state, people: { ..state.people, removing: id } })),
										),
									],
								)
							},
						),
					],
				),
			],
		)
	}

	## What People says of a person: their role, and an agent's paused.
	person_detail : Model.State, Str -> Str
	person_detail = |state, id| {
		listed = PeopleDesk.shown(state.people)
		role = listed.people.find_first(|person| person.id == id).map_ok(|person| person.role) ?? ""
		paused = listed.agents.any(|agent| agent.person == id and agent.paused)
		if (paused) "${role} · paused" else role
	}

	## The agent being added, or the page of one: its name and rooms when
	## added, the workspace and agent it answers from, its model and
	## instructions, its role, and who approves its replies; and on its page, the
	## threads it answered in, each with Open session, which shows the chat
	## behind it, what its role lets it do in liton, Pause or Resume, and
	## Remove.
	agent_card : State(Ctx, Model.State) -> Elem(Ctx)
	agent_card = |model| {
		form = model.signal().map(|state| state.people.agent)
		adding = form.map(|shown| shown.person == "")
		set = |change| model.set_value(|state, text| { ..state, people: { ..state.people, agent: change(state.people.agent, text) } })
		set_answers = |change| set(|shown, text| { ..shown, answers: change(shown.answers, text) })
		models = model.signal().map(|state| (state.agents.find_first(|kind| kind.agent == state.people.agent.answers.agent and Model.agent_kinds(state, state.people.agent.answers.workspace).contains(kind.agent)).map_ok(|kind| kind.models ?? []) ?? []).map(|offered| { value: offered.id, label: offered.label }))
		paused = model.signal().map(|state| PeopleDesk.shown(state.people).agents.any(|agent| agent.person == state.people.agent.person and agent.paused))
		Html.div(
			"settings-card-group",
			[
				Engine.element("h3", [], [Engine.text_s(form.map(|shown| if (shown.person == "") "Add agent" else shown.name))]),
				Html.div(
					"settings-card",
					[
						Engine.when(adding, || Html.div("settings-row", [Html.text_input(Engine.const("The agent's name"), "text", form.map(|shown| shown.name), [Engine.attr("placeholder", "Scout")], set(|shown, name| { ..shown, name }))]), || Engine.text("")),
						# With no workspace listed, the agent has nothing to answer
						# from, its Agent and Model nothing to offer: a folder of
						# the box is opened as one.
						Engine.when(
							model.signal().map(Model.no_workspaces),
							||
								Html.div(
									"settings-row",
									[
										Html.p("No workspace to answer from yet: open a folder on the box as one.", "help"),
										Html.text_input(Engine.const("Folder to open"), "text", form.map(|shown| shown.folder), [Engine.attr("placeholder", "/srv/office")], set(|shown, folder| { ..shown, folder })),
										Html.button_s(form.map(|shown| if (shown.opening == 0) "Open folder" else "Opening…"), [], model.update(Model.open_folder)),
									],
								),
							|| Html.div("settings-row", [Engine.text("Workspace"), Dropdown.select(Engine.const("Workspace"), form.map(|shown| shown.answers.workspace), [], Liton.choices(model.signal().map(|state| state.workspaces.workspaces.map(|listed| { value: listed.id, label: listed.name }))), model.set_value(Model.pick_agent_workspace))]),
						),
						Html.div("settings-row", [Engine.text("Agent"), Dropdown.select(Engine.const("Agent"), form.map(|shown| shown.answers.agent), [], Liton.choices(model.signal().map(|state| Model.agent_kinds(state, state.people.agent.answers.workspace).map(|agent| { value: agent, label: agent }))), set_answers(|answers, agent| { ..answers, agent, model: "" }))]),
						Html.div("settings-row", [Engine.text("Model"), Dropdown.select(Engine.const("Model"), form.map(|shown| shown.answers.model), [], [Dropdown.option("", "Default")].concat(Liton.choices(models)), set_answers(|answers, chosen| { ..answers, model: chosen }))]),
						Html.div("settings-row", [Html.textarea(Engine.const("Instructions"), form.map(|shown| shown.answers.instructions), [Engine.attr("rows", "3"), Engine.attr("placeholder", "What it is for, and how it answers")], set_answers(|answers, instructions| { ..answers, instructions }))]),
						Engine.when(
							adding,
							||
								Engine.each(
									model.signal().map(|state| state.rooms.keep_if(|room| room.provider == "rooms").map(|room| room.id)).map(|drawn| Engine.Rows.distinct(drawn, |room_id| room_id)),
									|row| Html.div("settings-row", [Engine.element("label", [Engine.class("toggle")], [Html.checkbox(row.key().map(|room_id| "Answers in #${room_id}"), row.key().map2(model.signal().lift_row(), |room_id, state| state.people.agent.rooms.contains(room_id)), [], model.lift_row().set_value_by(row.key(), |state, room_id, wanted| { ..state, people: { ..state.people, agent: { ..state.people.agent, rooms: if (wanted) state.people.agent.rooms.drop_if(|room| room == room_id).append(room_id) else state.people.agent.rooms.drop_if(|room| room == room_id) } } })), Engine.text_s(row.key().map(|room_id| "#${room_id}"))])]),
								),
							|| Engine.text(""),
						),
						Html.div("settings-row", [Engine.text("Its role"), Dropdown.select(Engine.const("Its role"), form.map(|shown| shown.role), [], Liton.choices(model.signal().map(|state| PeopleDesk.agent_roles(state.people).map(|role| { value: role, label: role }))), set(|shown, role| { ..shown, role }))]),
						Html.div("settings-row", [Engine.text("Replies approved by"), Dropdown.select(Engine.const("Replies approved by"), form.map(|shown| shown.approver), [], [Dropdown.option("", "No one")].concat(Liton.choices(model.signal().map(|state| PeopleDesk.invite_roles(state.people).map(|role| { value: role, label: role })))), set(|shown, approver| { ..shown, approver }))]),
						Html.div(
							"settings-row",
							[
								Html.button_s(adding.map(|yes| if (yes) "Add the agent" else "Save"), [Engine.class("primary")], model.update(Model.submit_agent)),
								Html.button("Cancel", [], model.update(|state| { ..state, people: { ..state.people, agent: PeopleDesk.no_agent } })),
								Html.p_s(form.map(|shown| shown.failed), [Engine.class("help"), Engine.attr("role", "alert"), Engine.test_id("agent-failed")]),
							],
						),
						Engine.when(
							adding.map(|yes| !yes),
							|| Html.div("settings-row", [Engine.text("In liton"), Html.p_s(model.signal().map(|state| PeopleDesk.can(PeopleDesk.shown(state.people), state.people.agent.person)), [Engine.class("help"), Engine.test_id("agent-can")])]),
							|| Engine.text(""),
						),
						Engine.each(
							model.signal().map(|state| PeopleDesk.shown(state.people).agents.find_first(|agent| agent.person == state.people.agent.person).map_ok(|agent| agent.threads) ?? []).map(|drawn| Engine.Rows.distinct(drawn, |thread| thread.session_id)),
							|row|
								Html.div(
									"settings-row",
									[
										Html.span_s(row.field(|thread| "A thread in #${thread.room_id}"), [Engine.class("settings-row-title")]),
										Html.button("Open session", [], model.lift_row().update_by(row.key(), |state, session_id| { ..Model.open(state, Session(session_id)), show_settings: Bool.False })),
									],
								),
						),
						Engine.when(
							adding.map(|yes| !yes),
							||
								Html.div(
									"settings-row",
									[
										Html.button_s(paused.map(|yes| if (yes) "Resume" else "Pause"), [], model.update(|state| Model.ask_people(state, Pause({ person: state.people.agent.person, paused: !PeopleDesk.shown(state.people).agents.any(|agent| agent.person == state.people.agent.person and agent.paused) })))),
										Html.button("Remove the agent", [Engine.class("danger")], model.update(|state| Model.ask_people({ ..state, people: { ..state.people, agent: PeopleDesk.no_agent } }, Remove({ person: state.people.agent.person })))),
									],
								),
							|| Engine.text(""),
						),
					],
				),
			],
		)
	}

	hosts_section : State(Ctx, Model.State) -> Elem(Ctx)
	hosts_section = |model| {
		desk = model.signal().map(|state| state.hosts)
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"Hosts",
					[
						Engine.each(
							desk.map(HostDesk.shown).map(|drawn| Engine.Rows.distinct(drawn, |host| host.name)),
							|row| {
								name = row.key()
								state = model.signal().lift_row()
								Html.div(
									"settings-row host-row",
									[
										Engine.element("span", [Engine.class_s(row.field(|host| "host-dot ${HostDesk.status_text(host.status).dot}")), Engine.attr("aria-hidden", "true")], []),
										Html.div(
											"host-text",
											[
												Html.span_s(row.field(|host| if (host.label.is_empty()) host.name else host.label), [Engine.class("settings-row-title")]),
												Engine.element("span", [Engine.class_s(name.map2(state, |named, shown| "host-badge host-hue-${HostDesk.hue(shown.hosts.listed, named).to_str()}"))], [Engine.text_s(name)]),
												Html.p_s(
													row.field(|host| host).map2(
														state,
														|host, shown| {
															pending = HostDesk.pending(shown.hosts, host.name)
															kind = if (host.kind == Paseo) "Paseo" else "liton"
															online = host.last_online.map_ok(|at| "last online ${Model.ago(shown, at)}") ?? ""
															origin = match host.origin {
																Environment => "set by the environment"
																Setup => "set by the setup"
																Added => ""
															}
															Str.join_with([kind, host.target, if (pending.is_empty()) HostDesk.status_text(host.status).word else pending, host.version ?? "", online, origin].drop_if(Str.is_empty), " · ")
														},
													),
													[Engine.class("help"), Engine.test_id("host-detail")],
												),
											],
										),
										Menu.menu(
											model.lift_row(),
											name.map(|named| "host:${named}"),
											"row-menu",
											[Engine.class("icon menu-toggle row-menu-toggle"), Html.aria_label_s(name.map(|named| "${named} menu"))],
											"",
											[],
											[
												Menu.item(Engine.const("rename"), Engine.const("Edit"), model.lift_row().update_by(name, |shown, named| { ..Model.edit_host(shown, named), menu: "" })),
												Menu.item(Engine.const("hide"), row.field(|host| if (host.enabled) "Disable" else "Enable"), model.lift_row().update_by(name, |shown, named| { ..Model.switch_host(shown, named), menu: "" })),
												Engine.when(row.field(|host| host.origin == Added), || Menu.item(Engine.const("archive"), Engine.const("Remove"), model.lift_row().update_by(name, |shown, named| { ..Model.remove_host(shown, named, Bool.False), menu: "" })), || Engine.text("")),
											],
										),
										Engine.when(
											name.map2(state, |named, shown| shown.hosts.removing == named),
											||
												Html.div(
													"host-confirm",
													[
														Html.p_s(name.map(|named| "Remove ${named}? This daemon disconnects from it and forgets its password."), [Engine.class("help")]),
														Html.button_s(name.map(|named| "Remove ${named}"), [Engine.class("danger")], model.lift_row().update_by(name, |shown, named| Model.remove_host(shown, named, Bool.True))),
														Html.button("Keep it", [], model.lift_row().update(|shown| Model.with_hosts(shown, |kept| { ..kept, removing: "" }))),
													],
												),
											|| Engine.text(""),
										),
									],
								)
							},
						),
						Engine.when(desk.map(|shown| HostDesk.shown(shown).is_empty()), || Html.div("settings-row", [Html.p("No hosts yet: this daemon offers only its own providers.", "help")]), || Engine.text("")),
						Html.div(
							"settings-row",
							[
								Html.button("Add host", [], model.update(|state| Model.edit_host(state, ""))),
								Html.p("A Paseo daemon by host:port and its password, or another liton daemon by its URL and the token it paired this one with. Adding one makes this daemon connect where you point it, from its machine.", "help"),
							],
						),
					],
				),
				Liton.host_dialog(model),
			],
		)
	}

	## Settings' Connections: the MCP servers set up for every agent on each
	## host offering connections.v1, each with its state, Sign in (opening
	## the server's page in a new tab), Sign out and Remove, shown at once;
	## and adding one, from the servers people often add or by URL.
	connections_section : State(Ctx, Model.State) -> Elem(Ctx)
	connections_section = |model| {
		desk = model.signal().map(|state| state.connections)
		provider = model.signal().map(|state| state.providers.find_first(|listed| listed.capabilities.contains(Capability.connections_v1)).map_ok(|listed| listed.id) ?? "")
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"MCP servers",
					[
						Html.p("Set up for every agent and workspace on this daemon's machine. One sign-in serves them all: new sessions have it, and a running one once reconnected from its chat.", "help settings-row"),
						Engine.each(
							desk.map(ConnectionDesk.shown).map(|drawn| Engine.Rows.distinct(drawn, ConnectionDesk.key)),
							|row| {
								key = row.key()
								state = model.signal().lift_row()
								server = row.field(|kept| kept)
								user_scope = server.map(|kept| kept.scope == "user")
								Html.div(
									"settings-row host-row connection-row",
									[
										Engine.element("span", [Engine.class_s(server.map(|kept| "host-dot ${ConnectionDesk.state_text(kept.state).dot}")), Engine.attr("aria-hidden", "true")], []),
										Html.div(
											"host-text",
											[
												Html.span_s(server.map(|kept| kept.name), [Engine.class("settings-row-title")]),
												Html.p_s(
													server.map2(
														state,
														|kept, shown| {
															pending = ConnectionDesk.pending(shown.connections, kept)
															Str.join_with([if (pending.is_empty()) ConnectionDesk.state_text(kept.state).word else pending, kept.target, ConnectionDesk.scope_text(kept.scope)].drop_if(Str.is_empty), " · ")
														},
													),
													[Engine.class("help"), Engine.test_id("connection-detail")],
												),
											],
										),
										Engine.when(
											server.map(|kept| Connections.signs_in(kept) and kept.state != Connected and kept.state != Off),
											||
												Engine.element(
													"a",
													[Engine.attr_s("href", server.map(ConnectionDesk.sign_in_href)), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener"), Engine.class("button"), Html.aria_label_s(server.map(|kept| "Sign in to ${kept.name}")), Engine.on_click(model.lift_row().update_by(key, Model.signing_in_connection))],
													[Engine.text("Sign in")],
												),
											|| Engine.text(""),
										),
										Engine.when(
											server.map(|kept| Connections.signs_in(kept) and kept.state == Connected),
											|| Html.button_s(Engine.const("Sign out"), [Html.aria_label_s(server.map(|kept| "Sign out of ${kept.name}"))], model.lift_row().update_by(key, Model.sign_out_connection)),
											|| Engine.text(""),
										),
										Engine.when(
											user_scope,
											|| Html.button_s(Engine.const("Remove"), [Html.aria_label_s(server.map(|kept| "Remove ${kept.name}"))], model.lift_row().update_by(key, |shown, keyed| Model.remove_connection(shown, keyed, Bool.False))),
											|| Engine.text(""),
										),
										Engine.when(
											key.map2(state, |keyed, shown| shown.connections.removing == keyed),
											||
												Html.div(
													"host-confirm",
													[
														Html.p_s(server.map(|kept| "Remove ${kept.name}? No agent on this machine will have it, and its sign-in is forgotten."), [Engine.class("help")]),
														Html.button_s(server.map(|kept| "Yes, remove ${kept.name}"), [Engine.class("danger")], model.lift_row().update_by(key, |shown, keyed| Model.remove_connection(shown, keyed, Bool.True))),
														Html.button("Keep it", [], model.lift_row().update(|shown| Model.with_connections(shown, |kept| { ..kept, removing: "" }))),
													],
												),
											|| Engine.text(""),
										),
									],
								)
							},
						),
						Engine.when(desk.map(|shown| !shown.problem.is_empty()), || Html.div("settings-row", [Html.p_s(desk.map(|shown| shown.problem), [Engine.class("help limit-warning over"), Engine.test_id("connections-problem")])]), || Engine.text("")),
						Engine.when(desk.map(|shown| ConnectionDesk.shown(shown).is_empty() and shown.problem.is_empty()), || Html.div("settings-row", [Html.p("No MCP servers yet, or the daemon is still asking for them.", "help")]), || Engine.text("")),
						Html.div("settings-row", [Html.button("Check again", [], model.update_by(provider, Model.refresh_connections))]),
					],
				),
				Liton.settings_card(
					"Add a server",
					[
						Html.div(
							"settings-row connection-known",
							Connections.known.map(|known| Html.button(known.label, [], model.update_by(provider, |state, offering| Model.add_connection(state, offering, known.name))))
								.append(Html.button("Another, by URL", [], model.update_by(provider, |state, offering| Model.add_connection(state, offering, "")))),
						),
						Html.p("It is set up for every folder, as `claude mcp add --scope user` does, then signed in to from its row.", "help settings-row"),
					],
				),
				Liton.connection_dialog(model),
			],
		)
	}

	## The dialog adding an MCP server: its name and URL, and the OAuth
	## client to sign in with where the server registers none, with the
	## redirect URI that client needs.
	connection_dialog : State(Ctx, Model.State) -> Elem(Ctx)
	connection_dialog = |model| {
		adder = model.signal().map(|state| state.connections.adder)
		set = |change| model.set_value(|state, text| Model.with_connections(state, |desk| { ..desk, adder: change(desk.adder, text) }))
		close = model.update(|state| Model.with_connections(state, |desk| { ..desk, adder: ConnectionDesk.closed }))
		Engine.when(
			adder.map(|shown| shown.open),
			||
				Html.div(
					"palette-layer",
					[
						Html.div_attrs([Engine.class("palette-backdrop"), Engine.on_click(close)], []),
						Html.section_attrs(
							"MCP server",
							[Engine.class("palette host-dialog"), Engine.attr("role", "dialog")],
							[
								Html.form(
									"MCP server",
									[Engine.on("submit", model.update(Model.save_connection))],
									[
										Html.h2("Add an MCP server", ""),
										Html.text_input(Engine.const("Name"), "text", adder.map(|shown| shown.name), [Engine.attr("placeholder", "Name, such as stripe"), Engine.attr("autocomplete", "off"), Engine.attr("spellcheck", "false")], set(|shown, text| { ..shown, name: text })),
										Html.text_input(Engine.const("URL"), "text", adder.map(|shown| shown.url), [Engine.attr("placeholder", "https://mcp.example.com/"), Engine.attr("autocomplete", "off"), Engine.attr("spellcheck", "false")], set(|shown, text| { ..shown, url: text })),
										Html.p_s(adder.map(|shown| shown.note), [Engine.class("help")]),
										Html.text_input(Engine.const("OAuth client ID"), "text", adder.map(|shown| shown.client_id), [Engine.attr("placeholder", "Only if the server needs one"), Engine.attr("autocomplete", "off"), Engine.attr("spellcheck", "false")], set(|shown, text| { ..shown, client_id: text })),
										Html.text_input(Engine.const("OAuth client secret"), "password", adder.map(|shown| shown.client_secret), [Engine.attr("placeholder", "Only if the server needs one"), Engine.attr("autocomplete", "new-password")], set(|shown, text| { ..shown, client_secret: text })),
										Html.p_s(model.signal().map(|state| "A secret is sent once, kept by the agent and never shown again. An OAuth client's redirect URI is ${state.people.address}${Connections.callback_path}."), [Engine.class("help")]),
										Html.p_s(adder.map(|shown| shown.failed), [Engine.class("pair-failed"), Engine.attr("role", "alert"), Engine.test_id("connection-failed")]),
										Html.div(
											"host-actions",
											[
												Html.button("Cancel", [], close),
												Html.button("Add", [Engine.attr("type", "submit"), Engine.class("primary")], model.update(Model.save_connection)),
											],
										),
									],
								),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## The badge of the host `host` names, in its identity colour, or
	## nothing for "" (`Model.host_badge`).
	host_badge : Signal(ctx, Model.State), Signal(ctx, Str) -> Elem(ctx)
	host_badge = |state, host|
		Html.span_s(host, [Engine.class_s(host.map2(state, |named, shown| if (named.is_empty()) "host-badge empty" else "host-badge host-hue-${HostDesk.hue(shown.hosts.listed, named).to_str()}")), Engine.test_id("host-badge")])

	## The dialog reporting a problem with liton (ui/ReportDesk.roc): what
	## went wrong, in a title and a description, and the context attached,
	## each item of which can be removed; once sent, the ticket it filed.
	report_dialog : State(Ctx, Model.State) -> Elem(Ctx)
	report_dialog = |model| {
		report = model.signal().map(|state| state.report)
		set = |change| model.set_value(|state, text| Model.with_report(state, |shown| change(shown, text)))
		close = model.update(|state| { ..state, report: ReportDesk.closed })
		filed_key = report.map(|shown| shown.filed.map_ok(|filed| filed.key) ?? "")
		Engine.when(
			report.map(|shown| shown.open),
			||
				Html.div(
					"palette-layer",
					[
						Html.div_attrs([Engine.class("palette-backdrop"), Engine.on_click(close)], []),
						Html.section_attrs(
							"Report a problem",
							[Engine.class("palette host-dialog report-dialog"), Engine.attr("role", "dialog")],
							[
								Engine.when(
									report.map(|shown| shown.filed.is_ok()),
									||
										Html.div(
											"report-filed",
											[
												Html.h2_s(filed_key.map(|key| "Filed as ${key}"), []),
												Html.p("Thank you. Its status shows on the Feedback deck as it is worked on.", "help"),
												Html.div("host-actions", [Html.button("Close", [], close), Html.button_s(filed_key.map(|key| "Open ${key}"), [Engine.class("primary")], model.update(Model.open_filed))]),
											],
										),
									||
										Html.form(
											"Report a problem",
											[Engine.on("submit", model.update(Model.send_report))],
											[
												Html.h2_s(Engine.const("Report a problem with liton"), []),
												Html.text_input(Engine.const("What went wrong"), "text", report.map(|shown| shown.title), [Engine.attr("placeholder", "In a few words, such as: Search never finishes")], set(|shown, title| { ..shown, title })),
												Html.textarea(Engine.const("Details"), report.map(|shown| shown.body), [Engine.attr("rows", "4"), Engine.attr("placeholder", "What you did, what you expected, and what happened")], set(|shown, body| { ..shown, body })),
												Html.p_s(report.map(|shown| if (shown.context.is_empty()) "Nothing else is sent." else "Sent with it, to help find the cause; remove what you'd rather not send:"), [Engine.class("help")]),
												Engine.each(
													report.map(|shown| shown.context.map_with_index(|item, index| { item, index })).map(|drawn| Engine.Rows.distinct(drawn, |entry| entry.index.to_str())),
													|row|
														Html.div(
															"report-context",
															[
																Html.span_s(row.field(|entry| entry.item.label), [Engine.class("settings-row-title")]),
																Html.span_s(row.field(|entry| entry.item.value), [Engine.class("help")]),
																Liton.icon_button(row.field(|entry| "Remove ${entry.item.label}"), "icon dismiss", model.lift_row().update_by(row.field(|entry| entry.index), |state, index| Model.with_report(state, |shown| ReportDesk.without(shown, index)))),
															],
														),
												),
												Html.p_s(report.map(|shown| shown.failed), [Engine.class("pair-failed"), Engine.attr("role", "alert"), Engine.test_id("report-failed")]),
												Html.div(
													"host-actions",
													[
														Html.button("Cancel", [], close),
														Html.button_s(report.map(|shown| if (shown.sending) "Sending…" else "Send report"), [Engine.attr("type", "submit"), Engine.class("primary"), Html.boolean("disabled", report.map(|shown| shown.sending))], model.update(Model.send_report)),
													],
												),
											],
										),
								),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## The dialog making a channel, its name, topic, kind and whether it is
	## private; editing one, its name, topic and whether it is private; or
	## deleting one, once its name is typed, which archives it.
	channel_dialog : State(Ctx, Model.State) -> Elem(Ctx)
	channel_dialog = |model| {
		form = model.signal().map(|state| state.channel)
		set = |change| model.set_value(|state, text| Model.with_channel(state, |shown| change(shown, text)))
		close = model.update(|state| { ..state, channel: ChannelDesk.closed })
		named = model.signal().map(
			|state|
				match state.channel.dialog {
					Editing(room_id) | Deleting(room_id) => Model.room_of(state, room_id).name
					_ => ""
				},
		)
		deleting = form.map(
			|shown|
				match shown.dialog {
					Deleting(_) => Bool.True
					_ => Bool.False
				},
		)
		title = form.map2(
			named,
			|shown, name|
				match shown.dialog {
					Creating => "New channel"
					Editing(_) => "Edit #${name}"
					_ => "Delete #${name}"
				},
		)
		Engine.when(
			form.map(|shown| shown.dialog != Closed),
			||
				Html.div(
					"palette-layer",
					[
						Html.div_attrs([Engine.class("palette-backdrop"), Engine.on_click(close)], []),
						Html.section_attrs(
							"Channel",
							[Engine.class("palette host-dialog channel-dialog"), Engine.attr("role", "dialog")],
							[
								Html.form(
									"Channel",
									[Engine.on("submit", model.update(Model.save_channel))],
									[
										Html.h2_s(title, []),
										Engine.when(
											deleting,
											||
												Html.div(
													"host-fields",
													[
														Html.p_s(named.map(|name| "#${name} leaves everyone's rooms at once. Its messages and files are kept, and an operator can restore it from Archived channels. Type its name to delete it."), [Engine.class("help")]),
														Html.text_input(Engine.const("Channel name"), "text", form.map(|shown| shown.typed), [Engine.attr_s("placeholder", named), Engine.attr("autocomplete", "off"), Engine.attr("spellcheck", "false")], set(|shown, typed| { ..shown, typed })),
													],
												),
											||
												Html.div(
													"host-fields",
													[
														Html.text_input(Engine.const("Name"), "text", form.map(|shown| shown.name), [Engine.attr("placeholder", "Name, such as Front desk"), Engine.attr("autocomplete", "off")], set(|shown, name| { ..shown, name })),
														Html.text_input(Engine.const("Topic"), "text", form.map(|shown| shown.about), [Engine.attr("placeholder", "Topic (optional)")], set(|shown, topic| { ..shown, about: topic })),
														Engine.when(
															form.map(|shown| shown.dialog == Creating),
															|| Dropdown.select(Engine.const("Kind"), form.map(|shown| Str.inspect(shown.kind)), [], [Dropdown.option("Channel", "Text channel"), Dropdown.option("Forum", "Forum"), Dropdown.option("Announce", "Announcements")], set(|shown, text| { ..shown, kind: if (text == "Forum") Forum else if (text == "Announce") Announce else Channel })),
															|| Engine.text(""),
														),
														Engine.element("label", [Engine.class("toggle")], [Html.checkbox(Engine.const("Private"), form.map(|shown| shown.private), [], model.set_value(|state, checked| Model.with_channel(state, |shown| { ..shown, private: checked }))), Engine.text("Private: only its members and operators see it")]),
													],
												),
										),
										Html.p_s(form.map(|shown| shown.failed), [Engine.class("pair-failed"), Engine.attr("role", "alert"), Engine.test_id("channel-failed")]),
										Html.div(
											"host-actions",
											[
												Html.button("Cancel", [], close),
												Html.button_s(
													form.map(
														|shown|
															match shown.dialog {
																Creating => "Create channel"
																Editing(_) => "Save"
																_ => "Delete channel"
															},
													),
													[Engine.attr("type", "submit"), Engine.class_s(deleting.map(|yes| if (yes) "danger" else "primary")), Html.boolean("disabled", deleting.map2(form.map2(named, |shown, name| shown.typed.trim() != name), |yes, mistyped| yes and mistyped))],
													model.update(Model.save_channel),
												),
											],
										),
									],
								),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## The dialog adding a host, or changing one: its kind and name only
	## while adding, its target, label and password or token, which is sent
	## once and never shown again.
	host_dialog : State(Ctx, Model.State) -> Elem(Ctx)
	host_dialog = |model| {
		editor = model.signal().map(|state| state.hosts.editor)
		set = |change| model.set_value(|state, text| Model.with_host_editor(state, |shown| change(shown, text)))
		adding = editor.map(|shown| shown.editing.is_empty())
		Engine.when(
			editor.map(|shown| shown.open),
			||
				Html.div(
					"palette-layer",
					[
						Html.div_attrs([Engine.class("palette-backdrop"), Engine.on_click(model.update(|state| Model.with_host_editor(state, |_| HostDesk.closed)))], []),
						Html.section_attrs(
							"Host",
							[Engine.class("palette host-dialog"), Engine.attr("role", "dialog")],
							[
								Html.form(
									"Host",
									[Engine.on("submit", model.update(Model.save_host))],
									[
										Html.h2_s(editor.map(|shown| if (shown.editing.is_empty()) "Add host" else "Edit ${shown.editing}"), []),
										Engine.when(
											adding,
											||
												Html.div(
													"host-fields",
													[
														Dropdown.select(Engine.const("Kind"), editor.map(|shown| if (shown.kind == Liton) "Liton" else "Paseo"), [], [Dropdown.option("Paseo", "Paseo daemon"), Dropdown.option("Liton", "liton daemon")], set(|shown, text| { ..shown, kind: if (text == "Liton") Liton else Paseo })),
														Html.text_input(Engine.const("Name"), "text", editor.map(|shown| shown.name), [Engine.attr("placeholder", "Name, such as laptop"), Engine.attr("autocomplete", "off"), Engine.attr("spellcheck", "false")], set(|shown, text| { ..shown, name: text })),
													],
												),
											|| Engine.text(""),
										),
										Html.text_input(Engine.const("Target"), "text", editor.map(|shown| shown.target), [Engine.attr_s("placeholder", editor.map(|shown| if (shown.kind == Liton) "URL, such as https://liton.example" else "host:port, such as 127.0.0.1:6767")), Engine.attr("autocomplete", "off"), Engine.attr("spellcheck", "false")], set(|shown, text| { ..shown, target: text })),
										Html.text_input(Engine.const("Label"), "text", editor.map(|shown| shown.label), [Engine.attr("placeholder", "Label (optional)")], set(|shown, text| { ..shown, label: text })),
										Html.text_input(editor.map(|shown| if (shown.kind == Liton) "Token" else "Password"), "password", editor.map(|shown| shown.password), [Engine.attr_s("placeholder", editor.map(|shown| if (!shown.editing.is_empty()) "Leave empty to keep it" else if (shown.kind == Liton) "Token it paired this daemon with" else "Paseo's password")), Engine.attr("autocomplete", "new-password")], set(|shown, text| { ..shown, password: text })),
										Html.p("It is sent once, kept by the daemon and never shown again.", "help"),
										Html.p_s(editor.map(|shown| shown.failed), [Engine.class("pair-failed"), Engine.attr("role", "alert"), Engine.test_id("host-failed")]),
										Html.div(
											"host-actions",
											[
												Html.button("Cancel", [], model.update(|state| Model.with_host_editor(state, |_| HostDesk.closed))),
												Html.button_s(adding.map(|new| if (new) "Add" else "Save"), [Engine.attr("type", "submit"), Engine.class("primary")], model.update(Model.save_host)),
											],
										),
									],
								),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## What the daemon offers: its providers, each remote's under its name,
	## with the capabilities each supplies, and its transformers, each with
	## what it derives from what.
	host_section : State(Ctx, Model.State) -> Elem(Ctx)
	host_section = |model| {
		row = |title, detail| Html.div("settings-row", [Html.span_s(title, [Engine.class("settings-row-title")]), Html.p_s(detail, [Engine.class("help")])])
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"Providers",
					[Engine.each(model.signal().map(|state| state.providers).map(|drawn| Engine.Rows.distinct(drawn, |provider| provider.id)), |provider| row(provider.field(|shown| "${shown.name} (${shown.id})"), provider.field(|shown| Str.join_with(shown.capabilities.map(Capability.to_str), ", "))))],
				),
				Liton.settings_card(
					"Remotes",
					[
						Engine.each(model.signal().map(Liton.remotes).map(|drawn| Engine.Rows.distinct(drawn, |remote| remote.name)), |remote| row(remote.key(), remote.field(|shown| "${shown.count.to_str()} providers"))),
						Engine.when(model.signal().map(|state| Liton.remotes(state).is_empty()), || Html.div("settings-row", [Html.p("No remotes: every provider runs in this daemon.", "help")]), || Engine.text("")),
					],
				),
				Liton.settings_card(
					"Transformers",
					[Engine.each(model.signal().map(|state| state.transformers).map(|drawn| Engine.Rows.distinct(drawn, |transformer| transformer.id)), |transformer| row(transformer.field(|shown| shown.name), transformer.field(|shown| "${Capability.to_str(shown.offers)} from ${Str.join_with(shown.uses.map(Capability.to_str), ", ")}")))],
				),
			],
		)
	}

	## The remotes whose providers the daemon offers, as their ids name
	## them (`<remote>/<id>`), each with how many.
	remotes : Model.State -> List({ name : Str, count : U64 })
	remotes = |state|
		state.providers.fold(
			[],
			|found, provider|
				match Str.split_on(provider.id, "/") {
					[name, _, ..] => if (found.any(|remote| remote.name == name)) found.map(|remote| if (remote.name == name) { ..remote, count: remote.count + 1 } else remote) else found.append({ name, count: 1 })
					_ => found
				},
		)

	## Who supplies what a surface shows, as Settings' Deck says it.
	supplied_by : List(Str) -> Str
	supplied_by = |names| if (names.is_empty()) "" else "from ${Str.join_with(names, ", ")}"

	## The deck: its surfaces in order, each to join its panes or not, to
	## move toward its start or end or to remove, and the surfaces the
	## daemon offers to add.
	deck_section : State(Ctx, Model.State) -> Elem(Ctx)
	deck_section = |model| {
		button = |named, text, disabled, handler| Engine.element("button", [Engine.attr("type", "button"), Engine.class("deck-move"), Html.aria_label_s(named), Engine.attr_s("title", named), Html.boolean("disabled", disabled), Engine.on_click(handler)], [Engine.text(text)])
		Html.div(
			"settings-section",
			[
				Html.p("The surfaces you switch between, in this order. Each window shows one, which its URL names, so a window on another monitor can show another.", "help"),
				Liton.settings_card(
					"Surfaces",
					[
						Engine.each(
							model.signal().map(Model.deck_titles).map(|drawn| Engine.Rows.distinct(drawn, |surface| surface.index.to_str())),
							|row| {
								rows = model.lift_row()
								title = row.field(|surface| surface.title)
								index = row.field(|surface| surface.index)
								Html.div_attrs(
									[Engine.class("deck-entry"), Engine.attr_s("data-surface", title)],
									[
										Html.div(
											"settings-row deck-row",
											[
												Liton.thumbnail(row.field(|surface| surface.preview), row.field(|surface| surface.offered)),
												Html.span_s(title, [Engine.class("settings-row-title")]),
												Html.span_s(index.map2(rows.signal(), |at, state| Liton.supplied_by(Model.surface_providers(state, at))), [Engine.class("help deck-from")]),
												Html.span_s(row.field(|surface| if (surface.shown) "Shown here" else ""), [Engine.class("help deck-shown")]),
												Engine.element("label", [Engine.class("toggle deck-joined")], [Html.checkbox(title.map(|name| "Join the panes of ${name}"), index.map2(rows.signal(), |at, state| Model.joined_at(state, at)), [], rows.set_value_by(index, |state, at, checked| Model.join_surface(state, { index: at, joined: checked }))), Engine.text("Joined")]),
												button(title.map(|name| "Move ${name} up"), "↑", index.map(|at| at == 0), rows.update_by(index, |state, at| Model.move_surface(state, at, Up))),
												button(title.map(|name| "Move ${name} down"), "↓", index.map2(rows.signal(), |at, state| at + 1 >= state.deck.len()), rows.update_by(index, |state, at| Model.move_surface(state, at, Down))),
												button(title.map(|name| "Remove ${name}"), "Remove", rows.signal().map(|state| state.deck.len() < 2), rows.update_by(index, Model.remove_surface)),
											],
										),
										Liton.surface_parts(rows, title, index),
									],
								)
							},
						),
					],
				),
				Liton.settings_card(
					"Add a surface",
					[
						Html.div(
							"choices settings-row",
							[
								Engine.each(
									model.signal().map(Model.surfaces).map(|drawn| Engine.Rows.distinct(drawn, |preset| preset.name)),
									|row|
										Engine.element(
											"button",
											[Engine.attr("type", "button"), Engine.class("deck-add"), Html.aria_label_s(row.key().map(|name| "Add ${name}")), Engine.on_click(model.lift_row().update_by(row.key(), Model.add_surface))],
											[Liton.thumbnail(row.key().map(|name| Model.preview("surface", name)), Engine.const(Bool.True)), Engine.text_s(row.key())],
										),
								),
							],
						),
					],
				),
			],
		)
	}

	## A static thumbnail of a surface or part, greyed where the daemon
	## doesn't offer what it needs. An animated one, a short loop of it in
	## use, would take its place on hover; none is made yet.
	thumbnail : Signal(ctx, Str), Signal(ctx, Bool) -> Elem(ctx)
	thumbnail = |url, offered| Engine.element("img", [Engine.attr_s("src", url), Engine.attr("alt", ""), Engine.attr("loading", "lazy"), Engine.class_s(offered.map(|available| if (available) "preview" else "preview unavailable"))], [])

	## A deck's surface's parts to check, folded: by the provider offering
	## what each needs, with its role and what it needs, greyed where the
	## daemon doesn't offer it. Unchecking one hides it there, and checking
	## one shows it again or adds it where it fits.
	surface_parts : State(Row(Ctx, a), Model.State), Signal(Row(Ctx, a), Str), Signal(Row(Ctx, a), U64) -> Elem(Row(Ctx, a))
	surface_parts = |model, title, index|
		Engine.element(
			"details",
			[Engine.class("deck-parts")],
			[
				Engine.element("summary", [Html.aria_label_s(title.map(|name| "Parts of ${name}"))], [Engine.text("Parts")]),
				Engine.each(
					index.map2(model.signal(), |at, state| Model.surface_parts(state, at)).map(|drawn| Engine.Rows.distinct(drawn, |part| part.key)),
					|row| {
						rows = model.lift_row()
						at = index.lift_row()
						Html.div(
							"deck-part-row",
							[
								Engine.when(
									row.field(|part| part.heading),
									|| Engine.element("h4", [Engine.class("deck-provider")], [Engine.text_s(row.field(|part| part.title))]),
									||
										Engine.element(
											"label",
											[Engine.class_s(row.field(|part| if (part.available) "deck-part" else "deck-part unavailable")), Engine.attr_s("data-widget", row.key())],
											[
												Html.checkbox(
													row.field(|part| part.title).map2(title.lift_row(), |part, surface| "${part} on ${surface}"),
													row.field(|part| part.shown),
													[Html.boolean("disabled", row.field(|part| !part.available and !part.shown))],
													rows.set_value_by(row.key().map2(at, |widget, surface| (widget, surface)), |state, (widget, surface), checked| Model.show_part(state, { index: surface, widget, shown: checked })),
												),
												Liton.thumbnail(row.key().map(|widget| Model.preview("widget", widget)), row.field(|part| part.available)),
												Html.span_s(row.field(|part| part.title), [Engine.class("deck-part-title")]),
												Html.span_s(row.field(|part| part.detail), [Engine.class("help")]),
											],
										),
								),
							],
						)
					},
				),
			],
		)

	## The surface open: the surfaces to open instead, those the daemon
	## offers what they need; whether its panes are joined; its tiles' panes
	## to swap, move, remove or set the options of; and, once changed, a
	## reset to the surface opened.
	surface_section : State(Ctx, Model.State) -> Elem(Ctx)
	surface_section = |model|
		Html.div(
			"settings-section",
			[
				Liton.settings_card(
					"Open a surface",
					[
						Html.div(
							"choices settings-row",
							[
								Engine.each(
									model.signal().map(Model.surfaces).map(|drawn| Engine.Rows.distinct(drawn, |preset| preset.name)),
									|row|
										Html.button_s(
											row.key().map(|name| "${name} preset"),
											[Html.flag("aria-pressed", row.key().map2(model.signal().lift_row(), |name, state| Model.preset_shown(state, name)))],
											model.lift_row().update_by(row.key(), |state, name| Model.with_snapshot_text(Model.use_preset(state, name))),
										),
								),
							],
						),
					],
				),
				Liton.settings_card(
					"Frame",
					[
						Html.div(
							"settings-row",
							[
								Engine.element("label", [Engine.class("toggle")], [Html.checkbox(Engine.const("Joined"), model.signal().map(|state| state.frame == Joined), [], model.set_value(|state, checked| Model.join_surface(state, { index: state.deck_shown, joined: checked }))), Engine.text("Joined")]),
								Html.p("Shows this surface's panes in one frame under one header, apart by lines you drag to resize them. Off, each pane is a tile of its own, with the theme's gap between them.", "help"),
							],
						),
					],
				),
				Liton.settings_card("Layout", [Engine.each(model.signal().map(Model.tiles_in_order).map(|drawn| Engine.Rows.distinct(drawn, |tile| tile.id)), |row| Liton.settings_tile(model, row))]),
				Engine.when(
					model.signal().map(|state| state.presets.any(|preset| preset.name == state.surface) and !Model.preset_shown(state, state.surface)),
					|| Html.div("choices", [Html.button_s(model.signal().map(|state| "Reset to ${state.surface}"), [], model.update(|state| Model.with_snapshot_text(Model.use_preset(state, state.surface))))]),
					|| Engine.text(""),
				),
			],
		)

	## The layout as a snapshot, to copy and share, or to paste and load.
	snapshot_section : State(Ctx, Model.State) -> Elem(Ctx)
	snapshot_section = |model|
		Html.div(
			"settings-section",
			[
				Html.p("This layout as a snapshot. Copy it to share it, or paste one and load it.", "help"),
				Html.textarea(Engine.const("Snapshot"), model.signal().map(|state| state.snapshot_text), [], model.set_value(|state, text| { ..state, snapshot_text: text })),
				Html.div("choices", [Html.button("Load snapshot", [], model.update(Model.load_snapshot))]),
			],
		)

	## A tile's panes in settings, under the slot it is in.
	settings_tile : State(Ctx, Model.State), RowRef(Ctx, Model.Tile) -> Elem(TileCtx)
	settings_tile = |model0, row| {
		model = model0.lift_row()
		slot = row.key().map2(model.signal(), |tile_id, state| Model.slot_of(state, tile_id))
		Html.div(
			"settings-tile",
			[
				Html.span_s(slot.map(Liton.slot_title), [Engine.class("settings-slot")]),
				Engine.each(row.field(|tile| tile.panes).map(|drawn| Engine.Rows.distinct(drawn, |pane| pane.id)), |pane_row| Liton.settings_pane(model, slot, pane_row)),
			],
		)
	}

	## What a Workbench's slot is called, as a tile's menu names it.
	slot_title : Model.Slot -> Str
	slot_title = |slot|
		match slot {
			Left => "Left drawer"
			Main => "Main area"
			Right => "Right drawer"
			Free => "Tile"
		}

	## A pane in settings: in a Workbench, the slots its widget fits to move it
	## to; Remove; and, folded, a form of its widget's options.
	settings_pane : State(TileCtx, Model.State), Signal(TileCtx, Model.Slot), RowRef(TileCtx, Model.Pane) -> Elem(PaneCtx)
	settings_pane = |model0, slot, row| {
		model = model0.lift_row()
		id = row.key()
		pane = row.field(|shown| shown)
		title = row.field(|shown| Widgets.find(shown.widget).title)
		Engine.element(
			"details",
			[Engine.class("settings-pane")],
			[
				Engine.element(
					"summary",
					[],
					[
						Html.span_s(title, [Engine.class("settings-pane-title")]),
						Engine.when(
							model.signal().map2(id, |state, pane_id| !Model.swaps(state, pane_id).is_empty()),
							||
								Dropdown.select(
									title.map(|name| "Swap ${name} for"),
									row.field(|shown| shown.widget),
									[],
									[Engine.each(model.signal().map2(pane, |state, shown| Model.swaps(state, shown.id).prepend(Widgets.find(shown.widget))).map(|drawn| Engine.Rows.distinct(drawn, |widget| widget.id)), |choice| Engine.element("option", [Engine.prop_s(Engine.Prop.value, choice.key())], [Engine.text_s(choice.field(|widget| widget.title))]))],
									model.set_value_by(id, |state, pane_id, widget| Model.with_snapshot_text(Model.swap_part(state, pane_id, widget))),
								),
							|| Engine.text(""),
						),
						Engine.when(
							model.signal().map(|state| state.shell == Workbench),
							||
								Dropdown.select(
									title.map(|name| "Move ${name} to"),
									slot.lift_row().map(Model.slot_name),
									[],
									[Engine.each(row.field(|shown| Widgets.find(shown.widget).slots).map(|drawn| Engine.Rows.distinct(drawn, Model.slot_name)), |choice| Engine.element("option", [Engine.prop_s(Engine.Prop.value, choice.key())], [Engine.text_s(choice.field(Liton.slot_title))]))],
									model.set_value_by(id, |state, pane_id, name| Model.with_snapshot_text({ ..Model.move_to_slot(state, pane_id, Model.slot_named(name)), show_settings: Bool.False })),
								),
							|| Engine.text(""),
						),
						Html.button("Remove", [Html.aria_label_s(title.map(|name| "Remove ${name}"))], model.update_by(id, |state, pane_id| Model.with_snapshot_text(Model.close_pane(state, pane_id)))),
					],
				),
				Engine.each(row.field(|shown| Widgets.find(shown.widget).options).map(|drawn| Engine.Rows.distinct(drawn, |option| option.key)), |option_row| Liton.option_control(model, pane, option_row)),
			],
		)
	}

	## A control for one of a pane's options, from its kind: a checkbox, a
	## drop-down of its choices, or a text box.
	option_control : State(PaneCtx, Model.State), Signal(PaneCtx, Model.Pane), RowRef(PaneCtx, Widgets.Option) -> Elem(Row(PaneCtx, Widgets.Option))
	option_control = |model0, pane0, row| {
		model = model0.lift_row()
		pane = pane0.lift_row()
		option_label = row.field(|option| option.label)
		value = pane.map2(row.key(), Model.option)
		option_of = pane.map2(row.key(), |shown, key| { pane_id: shown.id, key })
		set = model.set_value_by(option_of, |state, { pane_id, key }, text| Model.with_snapshot_text(Model.set_option(state, pane_id, key, text)))
		set_checked = model.set_value_by(option_of, |state, { pane_id, key }, checked| Model.with_snapshot_text(Model.set_option(state, pane_id, key, if (checked) "true" else "false")))
		option_choices = row.field(
			|option|
				match option.kind {
					Choice({ choices: listed, .. }) => listed
					_ => []
				},
		)
		control = row.field(
			|option|
				match option.kind {
					Bool(_) => Checkbox
					Choice(_) => Choices
					Text(_) => Typed
				},
		)
		Html.div(
			"settings-option",
			[
				Engine.when(
					control.map(|kind| kind == Checkbox),
					|| Engine.element("label", [], [Html.checkbox(option_label, value.map(|shown| shown == "true"), [], set_checked), Engine.text_s(option_label)]),
					|| Engine.when(
						control.map(|kind| kind == Typed),
						|| Engine.element("label", [], [Engine.text_s(option_label), Html.text_input(option_label, "text", value, [], set)]),
						|| Engine.element("label", [], [Engine.text_s(option_label), Dropdown.select(option_label, value, [], [Engine.each(option_choices.map(|drawn| Engine.Rows.distinct(drawn, |choice| choice)), |choice| Dropdown.option_s(choice.key()))], set)]),
					),
				),
				Html.p_s(row.field(|option| option.help), [Engine.class("help")]),
			],
		)
	}

	## A tile on the grid: a bar of its tabs, each with a × that hides it in
	## a Workbench and closes it in Tiling, and in Tiling its controls, over
	## its panes, the active one shown. A Workbench slot's first tile is its
	## panel.
	tile_view : State(Ctx, Model.State), State(Ctx, Drag.Gesture), State(Ctx, Conversation.Typed), Signal(Ctx, Model.State), RowRef(Ctx, Model.Tile) -> Elem(TileCtx)
	tile_view = |model0, drag0, typed0, laid0, row| {
		model = model0.lift_row()
		drag = drag0.lift_row()
		typed = typed0.lift_row()
		laid = laid0.lift_row()
		id = row.key()
		tile = row.field(|shown| shown)
		panel = id.map2(laid, |tile_id, state| if (Model.slot_tile(state, Model.slot_of(state, tile_id)) == tile_id) Model.slot_of(state, tile_id) else Free)
		tiling = model.signal().map(|state| state.shell == Tiling)
		classes = tile.map2(laid, |shown, state| Liton.tile_class(state, shown))
		over = model.signal().map2(drag.signal(), Drag.over)
		Engine.element(
			"div",
			[
				Engine.class_s(classes.map2(id.map2(over, Liton.tile_drop_class), Liton.joined_classes)),
				Engine.test_id_s(id.map2(laid, |tile_id, state| "slot-${Model.tile_test_name(state, tile_id)}")),
				Engine.attr_s("data-tile", id),
				Engine.attr_s("data-lines", tile.map2(laid, |shown, state| Liton.tile_lines(state, shown))),
				Engine.attr_s("style", tile.map(|shown| "grid-area: ${(shown.top + 1).to_str()} / ${(shown.left + 1).to_str()} / ${(shown.bottom + 1).to_str()} / ${(shown.right + 1).to_str()}")),
				# Swiping shows no state, but using a panel says it is the one shown.
				Engine.on("focus", model.set_value_by(id, |state, tile_id, value| Menu.focused({ ..state, active_tile: tile_id }, value))),
			],
			[
				Engine.switch(
					panel,
					[Left, Main, Right, Free],
					|shown| if (shown == Free) Engine.text("") else Engine.element("span", [Engine.ref(Model.panel_ref(shown)), Engine.attr("tabindex", "-1"), Engine.class("panel-anchor")], []),
				),
				Engine.when(
					id.map2(laid, |tile_id, state| Model.workspace_tile(state) == Ok(tile_id)),
					|| Html.div("workspace-view-header", [Liton.workspace_header(model, drag, tile), Liton.workspace_tabs(model, drag, tile)]),
					# A joined frame's tabs are in its shown pane's header.
					|| Engine.when(laid.map(|state| state.frame == Joined), || Engine.text(""), || Liton.tile_tabs(model, drag, laid, id, tile, tiling)),
				),
				Engine.each(row.field(|shown| shown.panes).map(|drawn| Engine.Rows.distinct(drawn, |pane| pane.id)), |pane_row| Liton.pane_view(model, drag, typed, laid, tile, pane_row)),
				# Handles on its right and bottom edges move the lines there.
				Engine.each(
					tile.map2(laid, |shown, state| Model.resize_lines(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |line| if (Liton.across(line)) "right" else "bottom")),
					|line_row|
						Html.div_attrs(
							[
								Engine.class_s(line_row.key().map(|edge| "resize-line ${edge}")),
								Engine.attr("role", "separator"),
								Engine.attr_s("aria-orientation", line_row.key().map(|edge| if (edge == "right") "vertical" else "horizontal")),
								Engine.test_id_s(line_row.key().map2(id.lift_row(), |edge, tile_id| "resize-${tile_id}-${edge}")),
								Html.on_pointer_down_capture(drag.lift_row().set_value_by(line_row.field(|line| line), Drag.pressed_line)),
								Html.on_pointer_up(drag.lift_row().set_value(Drag.released)),
							],
							[],
						),
				),
			],
		)
	}

	## A tile's bar of its tabs, each with a × that hides it in a Workbench
	## and closes it in Tiling, and in Tiling its controls. In a joined
	## frame it is in its shown pane's header, in place of the pane's title.
	tile_tabs : State(ctx, Model.State), State(ctx, Drag.Gesture), Signal(ctx, Model.State), Signal(ctx, Str), Signal(ctx, Model.Tile), Signal(ctx, Bool) -> Elem(ctx)
	tile_tabs = |model, drag, laid, id, tile, tiling|
		Html.div(
			"tile-header",
			[
				Engine.each(
					tile.map2(laid, |shown, state| Model.shown_panes(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |pane| pane.id)),
					|tab|
						Engine.element(
							"span",
							[Engine.class_s(tab.key().map2(drag.signal().lift_row(), |pane_id, gesture| Liton.joined_classes("tab", Liton.pane_drag_class(pane_id, gesture)))), Engine.attr_s("data-tab", tab.key())],
							[
								Html.button_s(
									tab.field(|pane| pane).map2(model.signal().lift_row(), |pane, state| Liton.label(state, pane)),
									[Engine.class_s(tab.field(|pane| "tab-select widget-${pane.widget}")), Html.flag("aria-pressed", tab.key().map2(tile.lift_row(), |key, shown| key == shown.active))].concat(Liton.grip(drag.lift_row(), tab.key())),
									model.lift_row().update_by(tab.key(), Model.activate_tab),
								),
								Liton.icon_button(tab.field(|pane| pane).map2(model.signal().lift_row(), |pane, state| "${if (state.shell == Workbench) "Hide" else "Close"} the ${Widgets.find(pane.widget).title} tab"), "icon tab-close", model.lift_row().update_by(tab.key(), Model.close_tab)),
							],
						),
				),
				Engine.when(
					tiling,
					||
						Html.div(
							"tile-controls",
							[
								Html.icon_button("−", Engine.const("Make tile narrower"), [Engine.class("resize")], model.update_by(id, |state, tile_id| Model.resize(state, tile_id, Narrower))),
								Html.icon_button("+", Engine.const("Make tile wider"), [Engine.class("resize")], model.update_by(id, |state, tile_id| Model.resize(state, tile_id, Wider))),
							],
						),
					|| Engine.text(""),
				),
			],
		)

	## The header of the workspace a Workbench shows as tabs: the left
	## drawer's button, its name and project, its ⋯ menu (`Model.row_menu`),
	## and the right drawer's button with its changes; Settings while the
	## left drawer is hidden. Dragging its name moves the workspace's view,
	## as its chat's tab does.
	workspace_header : State(TileCtx, Model.State), State(TileCtx, Drag.Gesture), Signal(TileCtx, Model.Tile) -> Elem(TileCtx)
	workspace_header = |model, drag, tile| {
		chat_pane = tile.map2(model.signal(), |shown, state| Model.tab_rows(state, shown).find_first(|row| row.widget == "chat").map_ok(|row| row.pane) ?? "")
		header = model.signal().map(Model.workspace_header)
		left_shown = model.signal().map(|state| !state.collapsed.contains(Left) and state.grid.tiles.any(|listed| Model.slot_of(state, listed.id) == Left and !listed.panes.is_empty()))
		Html.div(
			"workspace-header",
			[
				Liton.drawer_toggle(model, Left, Engine.const(Model.no_counts)),
				Html.span_s(header.map(|shown| shown.title), [Engine.class("workspace-title"), Engine.test_id("workspace-title")].concat(Liton.grip(drag, chat_pane))),
				Html.span_s(header.map(|shown| shown.project), [Engine.class("workspace-project")]),
				Engine.when(header.map(|shown| !shown.key.is_empty()), || Liton.row_menu(model, header.map(|shown| { pane_id: Model.header_menu, key: shown.key }), Engine.const("Workspace")), || Engine.text("")),
				# FIXME: Paseo's run ▷, open in editor and git split button
				# (Commit, then View PR or Merge PR, or Archive) go here, once a
				# capability offers them: workspace.git.v1 only reads, so it
				# needs Commit and Push commands, and a forge capability (or
				# workspace.git) CreatePullRequest, MergePullRequest and the PR's
				# state.
				Html.div("git-actions", []),
				Liton.drawer_toggle(model, Right, header.map(|shown| shown.counts)),
				Engine.when(left_shown, || Engine.text(""), || Html.div("usage-and-settings", [Liton.usage_meter(model), Liton.settings_toggle(model, "icon settings-toggle")])),
			],
		)
	}

	## The workspace tile's tabs (`Model.tab_rows`): a chat of each of the
	## focused workspace's sessions with its status, then the views it
	## opened and the tile's other panes, which drag as a tile's tabs do,
	## each with a × that closes it, and + with its menu of a new agent in
	## the workspace and the tile's panes hidden (`Model.tab_menu_items`).
	workspace_tabs : State(TileCtx, Model.State), State(TileCtx, Drag.Gesture), Signal(TileCtx, Model.Tile) -> Elem(TileCtx)
	workspace_tabs = |model, drag, tile|
		Html.div_attrs(
			[Engine.class("workspace-tabs"), Engine.attr("role", "tablist"), Html.aria_label_s(Engine.const("Tabs"))],
			[
				Engine.each(
					tile.map2(model.signal(), |shown, state| Model.tab_rows(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |tab| tab.key)),
					|tab| {
						# A tab drags the pane that shows it, as a tile's tab does.
						pane_id = tab.field(|shown| shown.pane)
						button = |dragging|
							Engine.element(
								"button",
								[
									Engine.attr("type", "button"),
									Engine.attr("role", "tab"),
									Engine.class_s(tab.field(|shown| "tab-select widget-${shown.widget}${if (shown.dot.is_empty() or shown.dot == "idle") "" else " with-status"}")),
									Html.flag("aria-selected", tab.field(|shown| shown.shown)),
									Engine.on_click(model.lift_row().update_by(tab.field(|shown| shown.tab), Model.pick_tab)),
								].concat(dragging),
								[
									Html.span_s(Engine.const(""), [Engine.class_s(tab.field(|shown| "status-dot ${shown.dot}")), Engine.attr("aria-hidden", "true")]),
									Html.span_s(tab.field(|shown| shown.title), [Engine.class("tab-title")]),
								],
							)
						Engine.element(
							"span",
							[Engine.class_s(tab.field(|shown| if (shown.shown) "workspace-tab shown" else "workspace-tab")), Engine.attr_s("data-tab", pane_id)],
							[
								Engine.when(pane_id.map(|id| id.is_empty()), || button([]), || button(Liton.grip(drag.lift_row(), pane_id))),
								Engine.when(tab.field(|shown| shown.closes), || Liton.icon_button(tab.field(|shown| "Close ${shown.title}"), "icon tab-close", model.lift_row().update_by(tab.field(|shown| shown.tab), Model.close_picked_tab)), || Engine.text("")),
							],
						)
					},
				),
				Menu.menu(
					model,
					Engine.const(Model.tab_menu),
					"row-menu tab-menu",
					[Engine.class("icon new-tab"), Html.aria_label("New tab"), Engine.attr_s("title", model.signal().map(|state| "New tab (${Keymap.text_of(state.operating_system, Keymap.defaults, "tab.new")})"))],
					"",
					[],
					[Engine.each(model.signal().map(Model.tab_menu_items).map(|drawn| Engine.Rows.distinct(drawn, |item| item.label)), |item| Menu.item(item.field(|shown| if (shown.pane.is_empty()) "new-agent" else "show"), item.field(|shown| shown.label), model.lift_row().update_by(item.field(|shown| shown.pane), Model.pick_tab_menu)))],
				),
			],
		)

	## Whether a grid line runs across, between rows, rather than down.
	across : [Across(U64), Down(U64)] -> Bool
	across = |line|
		match line {
			Across(_) => Bool.True
			Down(_) => Bool.False
		}

	## The grid's tracks as CSS: a Workbench's drawers as wide as a drawer is
	## (the right one's `--right-drawer` where the stylesheet narrows it),
	## none while collapsed, and the main area's tracks and Tiling's weighed
	## by their sizes, none narrower than the widest pane of a tile over it
	## alone needs.
	grid_style : Model.State -> Str
	grid_style = |state| {
		tracks = state.grid.columns.len()
		widest = |track| state.grid.tiles.keep_if(|tile| tile.left == track and tile.right == track + 1).join_map(|tile| tile.panes).fold(0, |wide, pane| U32.max(wide, Widgets.find(pane.widget).minimum_width))
		column = |size, track|
			match state.shell {
				Workbench if track == 0 => if (state.collapsed.contains(Left)) "0px" else "minmax(200px, 280px)"
				Workbench if track + 1 == tracks => if (state.collapsed.contains(Right)) "0px" else "var(--right-drawer, minmax(240px, 380px))"
				_ => "minmax(${widest(track).to_str()}px, ${size.to_str()}fr)"
			}
		"grid-template-columns: ${Str.join_with(state.grid.columns.map_with_index(column), " ")}; grid-template-rows: ${Str.join_with(state.grid.rows.map(|size| "minmax(0, ${size.to_str()}fr)"), " ")}"
	}

	## A pane of a tile: its header and its widget's view.
	pane_view : State(TileCtx, Model.State), State(TileCtx, Drag.Gesture), State(TileCtx, Conversation.Typed), Signal(TileCtx, Model.State), Signal(TileCtx, Model.Tile), RowRef(TileCtx, Model.Pane) -> Elem(PaneCtx)
	pane_view = |model0, drag0, typed0, laid, tile, row| {
		model = model0.lift_row()
		drag = drag0.lift_row()
		typed = typed0.lift_row()
		id = row.key()
		title = row.field(|pane| Widgets.find(pane.widget).title)
		shown = row.field(|pane| pane).map2(model.signal(), |pane, state| { pane: pane, state: state })
		place = id.map2(tile.lift_row(), |pane_id, group| { pane_id, group }).map2(model.signal(), |{ pane_id, group }, state| Liton.header_place(state, group, pane_id))
		room = id.map2(model.signal(), |pane_id, state| Model.room_of(state, Model.room_pane(state, pane_id).room_id))
		Engine.element(
			"section",
			[
				Html.aria_label_s(title),
				Engine.class_s(id.map2(tile.lift_row(), |pane_id, group| { pane_id, group }).map2(laid.lift_row(), |{ pane_id, group }, state| Str.join_with(["pane", if (pane_id != group.active or state.hidden.contains(pane_id)) "hidden" else "", if (pane_id == state.focused_pane) "focused" else ""].drop_if(Str.is_empty), " ")).map2(id.map2(drag.signal(), Liton.pane_drag_class), Liton.joined_classes)),
				# A tab of the workspace a Workbench shows has no header of its own.
				Engine.attr_presence("data-tab-view", id.map2(model.signal(), |pane_id, state| if (Model.workspace_view(state, pane_id)) Present("") else Absent)),
				# Clicking anywhere in it focuses it, or what was clicked in it.
				Engine.attr("tabindex", "-1"),
				Engine.on("focus", model.set_value_by(id.map2(tile.lift_row(), |pane_id, group| { pane: pane_id, tile: group.id }), |state, at, value| Menu.focused(Model.focus_pane(state, at), value))),
			],
			[
				Html.div_attrs(
					[Engine.class("pane-header"), Engine.attr("data-part", "header"), Engine.test_id_s(id.map(|pane_id| "header-${pane_id}"))],
					[
						Engine.when(place.map(|at| at == MainTab or at == MainTabWithSettings), || Liton.drawer_toggle(model, Left, Engine.const(Model.no_counts)), || Engine.text("")),
						Engine.when(
							shown.map(|{ pane, state }| Liton.tabs_in_header(state, pane)),
							|| Liton.tile_tabs(model, drag, laid.lift_row(), tile.lift_row().map(|group| group.id), tile.lift_row(), model.signal().map(|state| state.shell == Tiling)),
							|| Engine.text(""),
						),
						# Dragging its header moves the pane, as its tab does.
						Engine.element(
							"div",
							[Engine.class("pane-grip"), Engine.test_id_s(id.map(|pane_id| "grip-${pane_id}"))].concat(Liton.grip(drag, id)),
							[
								Engine.switch(
									shown.map(|{ pane, state }| Liton.heading_of(state, pane)),
									[AgentHeading, RoomHeading, PaneHeading, TabsHeading],
									|heading|
										match heading {
											TabsHeading => Engine.text("")
											AgentHeading => Liton.agent_header(shown.map(|{ pane, state }| Liton.agent_of(state, pane)))
											RoomHeading =>
												Html.div(
													"pane-heading",
													[
														# Double-clicked, it opens Edit channel to rename it.
														Html.span_s(room.map(|opened| "#${opened.name}"), [Engine.class("pane-title room-title"), Engine.test_id("room-title"), Engine.on("dblclick", model.update_by(room.map(|opened| opened.id), |state, room_id| if (Model.manages_channels(state)) Model.open_channel(state, Editing(room_id)) else state))]),
														Html.span_s(room.map(|opened| opened.topic ?? ""), [Engine.class("pane-context room-topic")]),
													],
												)
											PaneHeading =>
												Html.div(
													"pane-heading",
													[
														Html.span_s(shown.map(|{ pane, state }| Liton.label(state, pane)), [Engine.class("pane-title")]),
														# A view that names its context itself leaves it out here.
														Html.span_s(shown.map(|{ pane, state }| if (!Widgets.find(pane.widget).follows.is_empty() and !["review", "ticket", "board", "room"].contains(pane.widget)) Model.context_title(state, pane) else ""), [Engine.class("pane-context")]),
													],
												)
										},
								),
							],
						),
						# A joined frame's header holds the Review view's bar.
						Engine.when(shown.map(|{ pane, state }| Liton.review_bar_in_header(state, pane)), || Liton.review_bar(model, row.field(|pane| pane)), || Engine.text("")),
						Html.span_s(row.field(|pane| if (pane.pinned.is_empty()) "" else "pinned"), [Engine.class("badge pinned")]),
						Html.span_s(shown.map(|{ pane, state }| if ((pane.widget == "workspaces" or pane.widget == "sessions") and Model.needs_you(state) > 0) Model.needs_you(state).to_str() else ""), [Engine.class("needs-you-count"), Engine.attr("title", "Need you"), Engine.test_id("header-needs-you")]),
						Engine.when(
							row.field(|pane| pane.widget == "workspaces"),
							|| Liton.icon_button(Engine.const("New workspace"), "icon new-workspace", model.update_by(id, |state, pane_id| Model.open_form(state, { pane_id, key: "" }))),
							|| Engine.text(""),
						),
						Engine.when(
							shown.map(|{ pane, state }| pane.widget == "rooms" and Model.manages_channels(state)),
							|| Liton.icon_button(Engine.const("New channel"), "icon new-channel", model.update(|state| Model.open_channel(state, Creating))),
							|| Engine.text(""),
						),
						Engine.when(shown.map(|{ pane, state }| Liton.heading_of(state, pane) == RoomHeading), || Liton.room_controls(model, id, room), || Engine.text("")),
						Engine.when(
							shown.map(|{ pane, state }| pane.widget == "thread" and !Model.room_pane(state, pane.id).root.is_empty()),
							|| Liton.icon_button(Engine.const("Close the thread"), "icon dismiss", model.update_by(id, |state, pane_id| Model.open_thread(state, { pane_id, root: "" }))),
							|| Engine.text(""),
						),
						Engine.when(place.map(|at| at == LeftTab or at == MainTabWithSettings), || Html.div("usage-and-settings", [Liton.usage_meter(model), Liton.settings_toggle(model, "icon settings-toggle")]), || Engine.text("")),
						Liton.pane_menu(model, id, title, shown),
						Engine.when(place.map(|at| at == MainTab or at == MainTabWithSettings), || Liton.drawer_toggle(model, Right, shown.map(|{ pane, state }| Model.workspace_changes(state, pane))), || Engine.text("")),
					],
				),
				Engine.switch(
					shown.map(|{ pane, state }| Model.body(state, pane)),
					[Sessions, Workspaces, History, Schedules, Chat, Inbox, Changes, Files, Review, ReviewFiles, ReviewThreads, Tickets, Ticket, Scopes, Board, Properties, Rooms, Room, Thread, Members, Capabilities, Connecting, Unconnected, Missing, MainDiff, NoView, Welcome, NoAgents],
					|body|
						match body {
							Sessions => Liton.tree(model, id, shown.map(|{ pane, state }| Model.session_rows(state, pane)), Menus)
							Workspaces => Html.div("workspaces-pane", [Liton.nav_rows(model, id, shown), Liton.create_form(model, id), Liton.tree(model, id, shown.map(|{ pane, state }| Model.workspace_rows(state, pane)), Menus)])
							History => Liton.history(model)
							Schedules => Liton.schedules(model)
							Chat => Liton.chat(model, typed, id, shown)
							Inbox => Liton.inbox(model, row.field(|pane| pane))
							Changes => Liton.changes(model, id, row.field(|pane| pane))
							Files => Liton.files_pane(model, id, row.field(|pane| pane))
							Review => Liton.review_view(model, id, row.field(|pane| pane))
							ReviewFiles => Liton.review_files(model, id, row.field(|pane| pane))
							ReviewThreads => Liton.review_threads(model, id, row.field(|pane| pane))
							Tickets => Liton.tickets(model, id)
							Ticket => Liton.ticket_view(model, id)
							Scopes => Liton.scopes(model)
							Board => Liton.board(model, id)
							Properties => Liton.properties(model, id)
							Rooms => Liton.rooms(model)
							Room => Liton.room_view(model, typed, id)
							Thread => Liton.thread_view(model, typed, id)
							Members => Liton.members_view(model, id)
							Capabilities => Liton.capabilities(model)
							MainDiff => Liton.main_diff(model, id)
							Connecting => Html.p("Connecting to the daemon…", "missing")
							Unconnected =>
								Liton.empty_state(
									Engine.const("Nothing is connected"),
									"liton's daemon connects no providers yet. Start it with PASEO_PASSWORD set to connect Paseo, or LITON_PROVIDERS for other providers, and what they offer appears here.",
									[Html.button("See the host's settings", [Engine.class("empty-action")], model.update(Model.show_host))],
								)
							NoView => Html.p("liton can't show this widget yet.", "missing")
							Welcome => Liton.welcome(model)
							NoAgents =>
								Liton.empty_state(
									shown.map(|{ state, .. }| "No agents in ${Model.workspace_header(state).title} yet"),
									"Start one to work in this workspace: it shows here as a tab.",
									[Html.button("Start an agent", [Engine.class("empty-action")], model.update(Model.new_agent_tab))],
								)
							Missing =>
								Html.p_s(
									shown.map(|{ pane, state }| "This widget needs ${Model.missing(state, pane)}, which no connected provider supplies. Connect one that does, and it fills in here."),
									[Engine.class("missing")],
								)
						},
				),
			],
		)
	}

	## What a pane's header names: a chat's agent; a room shown, in place
	## of a header of its own; in a joined frame, only its tile's tabs, while
	## it shows more than one (`TabsHeading`, `Liton.tabs_in_header`); or the
	## pane's title.
	heading_of : Model.State, Model.Pane -> [AgentHeading, RoomHeading, PaneHeading, TabsHeading]
	heading_of = |state, pane|
		if (pane.widget == "chat" and !Model.session_of(state, pane).is_empty())
			AgentHeading
		else if (pane.widget == "room" and Model.body(state, pane) == Room and !Model.room_pane(state, pane.id).room_id.is_empty())
			RoomHeading
		else if (Liton.tabs_in_header(state, pane))
			TabsHeading
		else
			PaneHeading

	## Whether a pane's header shows its tile's tabs, as a joined frame's
	## shown pane's does while the tile shows more than one, but for the
	## workspace tile, whose tabs are its own (`Liton.workspace_tabs`).
	tabs_in_header : Model.State, Model.Pane -> Bool
	tabs_in_header = |state, pane| state.frame == Joined and state.grid.tiles.any(|tile| tile.active == pane.id and Model.shown_panes(state, tile).len() > 1 and Model.workspace_tile(state) != Ok(tile.id))

	## What lets a tab or header drag pane `id`: its press, and the release
	## or cancel of a press that never moved, a click. The page reports the
	## rest of a drag (`Liton.drag_effects`).
	grip : State(ctx, Drag.Gesture), Signal(ctx, Str) -> List(Engine.Attr(ctx))
	grip = |drag, id| [
		Html.on_pointer_down_capture(drag.set_value_by(id, Drag.pressed)),
		Html.on_pointer_up(drag.set_value(Drag.released)),
		Html.on_pointer_cancel(drag.set_value(Drag.released)),
	]

	## How a tile shows a pane dragged into its tabs. The layout shown as if
	## dropped shows the rest.
	tile_drop_class : Str, Model.Drop -> Str
	tile_drop_class = |tile_id, drop|
		match drop {
			Into({ tile, .. }) if tile == tile_id => "drop-into"
			_ => ""
		}

	## How a tab or pane shows it is the one dragged.
	pane_drag_class : Str, Drag.Gesture -> Str
	pane_drag_class = |pane_id, gesture|
		match gesture {
			Dragging(held) if held.pane == pane_id => "dragged"
			_ => ""
		}

	## Two class lists as one, either of them possibly "".
	joined_classes : Str, Str -> Str
	joined_classes = |first, second| Str.join_with([first, second].drop_if(Str.is_empty), " ")

	## In a joined frame, the edges of a tile where a hairline parts it
	## from the tiles beside it: "left" unless at the frame's edge or a hidden
	## drawer's, and "top" unless at the frame's.
	tile_lines : Model.State, Model.Tile -> Str
	tile_lines = |state, tile| {
		after_hidden_drawer = state.shell == Workbench and tile.left == 1 and state.collapsed.contains(Left)
		lines = [if (tile.left > 0 and !after_hidden_drawer) "left" else "", if (tile.top > 0) "top" else ""]
		if (state.frame == Joined) Str.join_with(lines.drop_if(Str.is_empty), " ") else ""
	}

	## A tile's classes: its slot's, `tabbed` while it shows more than one
	## pane, `shown` while a narrow screen shows it, `collapsed` while its
	## drawer is, and `workspace-tile` while it shows a workspace's tabs.
	tile_class : Model.State, Model.Tile -> Str
	tile_class = |state, tile| {
		slot = Model.slot_of(state, tile.id)
		classes = [
			if (slot == Free) "" else "slot slot-${Model.slot_name(slot)}",
			if (Model.shown_panes(state, tile).len() > 1) "tabbed" else "",
			if (tile.id == state.active_tile) "shown" else "",
			if (state.collapsed.contains(slot)) "collapsed" else "",
			if (Model.workspace_tile(state) == Ok(tile.id)) "workspace-tile" else "",
		]
		Str.join_with(classes.drop_if(|class| class.is_empty()).prepend("tile"), " ")
	}

	## A tile's tab on a narrow screen: its shown panes' titles, or while it
	## shows none, its active pane's.
	tile_tab_label : Model.Tile, Model.State -> Str
	tile_tab_label = |tile, state| {
		shown = Model.shown_panes(state, tile)
		if (shown.is_empty()) tile.panes.find_first(|pane| pane.id == tile.active).map_ok(|pane| Liton.label(state, pane)) ?? "" else Str.join_with(shown.map(|pane| Liton.label(state, pane)), " · ")
	}

	## A pane's title, the inbox's with how many items need you.
	label : Model.State, Model.Pane -> Str
	label = |state, pane| {
		title = Widgets.find(pane.widget).title
		count = Model.needs_you(state)
		if (pane.widget == "inbox" and count > 0) "${title} (${count.to_str()})" else title
	}

	## What a chat pane's header tells of its session's agent: its status as a
	## dot and a word, its kind and model, where it works, and why a stop was
	## refused (`not_stopped`).
	Agent : { title : Str, status : Str, dot : Str, reason : Str, kind : Str, place : Str, not_stopped : Str }

	## How a chat pane's header shows its session's agent.
	agent_of : Model.State, Model.Pane -> Agent
	agent_of = |state, pane| {
		session = Model.session(state, Model.session_of(state, pane))
		# Waiting for you only while there is a prompt to answer.
		asking = Model.loading(state, session.id) or Model.pending(state, pane.id).is_ok()
		(status, dot) = match session.status {
			_ if Model.starting(state, session.id) => ("starting…", "starting")
			Running => ("running", "running")
			AwaitingPermission if asking => ("waiting for you", "waiting")
			AwaitingPermission => ("running", "running")
			Failed(_) => ("failed", "failed")
			other => (Liton.status_text(other), "idle")
		}
		model = session.model.map_ok(|name| name.drop_prefix("${session.agent}-")) ?? ""
		directory = session.workspace.map_ok(|workspace| workspace.directory.drop_suffix("/").split_last("/").map_ok(|parts| parts.after) ?? workspace.directory) ?? ""
		not_stopped = match Model.stopping(state, session.id) {
			NotStopped(reason) if Model.busy(session.status) => "Not stopped: ${reason}"
			_ => ""
		}
		{
			title: session.title,
			status,
			dot,
			reason: match session.status {
				Failed(reason) => reason
				_ => ""
			},
			kind: Str.join_with([session.agent, model].drop_if(Str.is_empty), " · "),
			place: Str.join_with([directory, session.branch ?? ""].drop_if(Str.is_empty), " · "),
			not_stopped,
		}
	}

	## A chat pane's header: its session's title and status, and under them
	## the agent and where it works.
	agent_header : Signal(PaneCtx, Agent) -> Elem(PaneCtx)
	agent_header = |agent|
		Html.div(
			"agent-header",
			[
				Html.div(
					"agent-line",
					[
						Html.span_s(Engine.const(""), [Engine.class_s(agent.map(|shown| "status-dot ${shown.dot}")), Engine.attr("aria-hidden", "true"), Engine.attr_s("title", agent.map(|shown| if (shown.reason.is_empty()) shown.status else "${shown.status}: ${shown.reason}"))]),
						Html.span_s(agent.map(|shown| shown.title), [Engine.class("pane-title"), Engine.attr_s("title", agent.map(|shown| shown.title)), Engine.test_id("session-title")]),
						Html.span_s(agent.map(|shown| shown.status), [Engine.class_s(agent.map(|shown| "status-word ${shown.dot}")), Engine.attr_s("title", agent.map(|shown| shown.reason)), Engine.test_id("session-status")]),
						Html.span_s(agent.map(|shown| shown.not_stopped), [Engine.class("stop-status failed"), Engine.test_id("stop-failed")]),
					],
				),
				Html.div("agent-meta", [Html.span_s(agent.map(|shown| shown.kind), [Engine.class("agent-kind")]), Html.span_s(agent.map(|shown| shown.place), [Engine.class("agent-place")])]),
			],
		)

	## An icon's button, its name for screen readers also its tooltip.
	icon_button : Signal(ctx, Str), Str, HandlerOf(ctx, Engine.Click) -> Elem(ctx)
	icon_button = |name, class, handler| Engine.element("button", [Engine.attr("type", "button"), Engine.class(class), Html.aria_label_s(name), Engine.attr_s("title", name), Engine.on_click(handler)], [])

	## What makes a list's row answer a click anywhere in it, not only on
	## its main control's text, with `activate`, that control's own handler.
	## A click reaches the nearest handler, so the row's other controls, such
	## as + and ⋮, keep theirs; the main control stays the row's one
	## focusable control, named for screen readers.
	row_activates : HandlerOf(ctx, Engine.Click) -> List(Engine.Attr(ctx))
	row_activates = |activate| [Engine.on_click(activate), Engine.attr("data-activates", "row")]

	## A pane's ⋯ menu: the session it follows or is pinned to, Pin, where it
	## moves, and in Tiling Close; in a Workbench, Hide, and Show for each
	## pane its tile hides. Each closes the menu. A locked UI shows none.
	pane_menu : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Str), Signal(PaneCtx, { pane : Model.Pane, state : Model.State }) -> Elem(PaneCtx)
	pane_menu = |model, id, title, shown| {
		Engine.when(model.signal().map(|state| !state.locked), || Liton.unlocked_pane_menu(model, id, title, shown), || Engine.text(""))
	}

	## A pane's ⋯ menu, as `pane_menu` shows it while the UI isn't locked.
	unlocked_pane_menu : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Str), Signal(PaneCtx, { pane : Model.Pane, state : Model.State }) -> Elem(PaneCtx)
	unlocked_pane_menu = |model, id, title, shown| {
		closing = |change| |state, pane_id| { ..change(state, pane_id), menu: "" }
		Menu.menu(
			model,
			id,
			"pane-menu",
			[Engine.class("icon menu-toggle"), Html.aria_label_s(title.map(|name| "${name} menu")), Engine.attr_s("title", title.map(|name| "${name} menu"))],
			"",
			[],
			[
				Html.p_s(shown.map(|{ pane, state }| Liton.context_label(state, pane)), [Engine.class("pane-context")]),
				Engine.when(
					shown.map(|{ pane, .. }| !Widgets.find(pane.widget).follows.is_empty()),
					|| Menu.item(shown.map(|{ pane, .. }| if (pane.pinned.is_empty()) "pin" else "unpin"), shown.map(|{ pane, .. }| if (pane.pinned.is_empty()) "Pin" else "Unpin"), model.update_by(id, closing(Model.toggle_pin))),
					|| Engine.text(""),
				),
				Html.div(
					"moves",
					[
						Engine.each(
							id.map2(model.signal(), |pane_id, state| Model.moves(state, pane_id).map(|offered| offered.label)).map(|drawn| Engine.Rows.distinct(drawn, |move_label| move_label)),
							|move_row| Menu.item(Engine.const("move"), move_row.key(), model.lift_row().update_by(id.lift_row().map2(move_row.key(), |pane_id, move_label| { pane_id, label: move_label }), |state, asked| { ..Model.move(state, asked), menu: "" })),
						),
					],
				),
				Engine.when(model.signal().map(|state| state.shell == Tiling), || Menu.item(Engine.const("close"), Engine.const("Close pane"), model.update_by(id, closing(Model.close_pane))), || Engine.text("")),
				Engine.when(
					id.map2(model.signal(), |pane_id, state| !Model.hide_label(state, pane_id).is_empty()),
					|| Menu.item(Engine.const("hide"), id.map2(model.signal(), |pane_id, state| Model.hide_label(state, pane_id)), model.update_by(id, closing(Model.hide_pane))),
					|| Engine.text(""),
				),
				Engine.each(
					id.map2(model.signal(), |pane_id, state| Model.hidden_beside(state, pane_id)).map(|drawn| Engine.Rows.distinct(drawn, |pane| pane.id)),
					|hidden_row| Menu.item(Engine.const("show"), hidden_row.field(|pane| "Show ${Widgets.find(pane.widget).title}"), model.lift_row().update_by(hidden_row.key(), closing(Model.show_pane))),
				),
			],
		)
	}

	## An Inbox surface's list: its tabs and Focus, which pick what it
	## lists (`InboxDesk.counted`), Jump to and New agent; counters by state,
	## each of which shows only that state, and Mark read for those shown
	## unread; then the items.
	inbox : State(PaneCtx, Model.State), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	inbox = |model, pane| {
		id = pane.map(|shown| shown.id)
		set_option = |state, pane_id, key, value| Model.with_snapshot_text(Model.set_option(state, pane_id, key, value))
		rows = pane.map2(model.signal(), |shown, state| InboxDesk.rows(state, shown))
		unread = rows.map(|listed| listed.keep_if(|row| row.item.unread).map(|row| row.item.session_id))
		tab = |name|
			Engine.element(
				"button",
				[Engine.attr("type", "button"), Engine.class("inbox-tab"), Html.aria_label(name), Html.flag("aria-pressed", pane.map(|shown| Model.option(shown, "list") == name)), Engine.on_click(model.update_by(id, |state, pane_id| set_option(state, pane_id, "list", name)))],
				[Engine.text(name), Html.span_s(model.signal().map(|state| InboxDesk.tab_count(state, name)).map(|count| if (count == 0) "" else count.to_str()), [Engine.class("count"), Engine.test_id("tab-count-${name}")])],
			)
		Html.div(
			"inbox",
			[
				Html.div(
					"inbox-top",
					[
						Html.div_attrs([Engine.class("inbox-tabs"), Engine.attr("role", "group"), Html.aria_label("List")], [tab("Inbox"), tab("All"), tab("Snoozed")]),
						Html.button("Focus", [Engine.class("inbox-focus"), Engine.attr("title", "Only what waits on you"), Html.flag("aria-pressed", pane.map(|shown| Model.option(shown, "focus") == "true"))], model.update_by(pane, |state, shown| set_option(state, shown.id, "focus", if (Model.option(shown, "focus") == "true") "false" else "true"))),
						Html.span_s(Engine.const(""), [Engine.class("spacer")]),
						Engine.element("button", [Engine.attr("type", "button"), Engine.class("jump-to"), Html.aria_label("Jump to"), Engine.on_click(model.update(Commands.open_palette))], [Engine.text("Jump to"), Engine.element("kbd", [], [Engine.text_s(model.signal().map(|state| Keymap.text_of(state.operating_system, Keymap.defaults, "palette")))])]),
						Engine.when(
							model.signal().map(|state| InboxDesk.new_agent_key(state).is_ok()),
							|| Html.button("New agent", [Engine.class("new-agent-button")], model.update_by(id, |state, pane_id| Model.open_form(state, { pane_id, key: InboxDesk.new_agent_key(state) ?? "" }))),
							|| Engine.text(""),
						),
					],
				),
				Liton.create_form(model, id),
				Html.div(
					"inbox-counters",
					[
						Engine.each(
							pane.map2(model.signal(), |shown, state| InboxDesk.counters(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |counter| counter.label)),
							|row|
								Engine.element(
									"button",
									[
										Engine.attr("type", "button"),
										Engine.class_s(row.field(|counter| "inbox-counter ${Liton.attention_word_class(counter.state)}")),
										Html.flag("aria-pressed", row.field(|counter| counter.picked)),
										Engine.test_id_s(row.field(|counter| "counter-${InboxDesk.state_key(counter.state)}")),
										Engine.on_click(model.lift_row().update_by(row.field(|counter| counter).map2(id.lift_row(), |counter, pane_id| { counter, pane_id }), |state, { counter, pane_id }| set_option(state, pane_id, "status", if (counter.picked) "" else InboxDesk.state_key(counter.state)))),
									],
									[Html.span_s(row.field(|counter| counter.count.to_str()), [Engine.class("count")]), Html.span_s(row.key(), [Engine.class("label")])],
								),
						),
						Engine.when(
							unread.map(|ids| !ids.is_empty()),
							|| Html.button_s(unread.map(|ids| "Mark ${ids.len().to_str()} read"), [Engine.class("mark-read")], model.update_by(unread, |state, ids| Model.mark_seen(state, ids, Bool.True))),
							|| Engine.text(""),
						),
					],
				),
				Html.div(
					"inbox-filters",
					InboxDesk.filters.map(|filter| Liton.inbox_filter(model, pane, filter.label, Liton.choices(pane.map2(model.signal(), |shown, state| InboxDesk.choices(state, shown, filter.key))), filter.key))
						.concat([
							Liton.inbox_filter(model, pane, "Group", ["Status", "Project", "Provider", "None"].map(|choice| Dropdown.option(choice, choice)), "group"),
							Liton.inbox_filter(model, pane, "Sort", ["Updated", "Project", "Status", "Title"].map(|choice| Dropdown.option(choice, choice)), "sort"),
							Html.button_s(
								pane.map(|shown| if (Model.option(shown, "direction") == "Ascending") "↑" else "↓"),
								[Engine.class("sort-direction"), Html.aria_label("Sort direction"), Engine.attr_s("title", pane.map(|shown| Model.option(shown, "direction")))],
								model.update_by(pane, |state, shown| set_option(state, shown.id, "direction", if (Model.option(shown, "direction") == "Ascending") "Descending" else "Ascending")),
							),
						]),
				),
				Liton.inbox_select(model, pane, rows),
				Liton.inbox_items(model, pane, rows),
				Html.p_s(rows.map2(pane, |listed, shown| if (!listed.is_empty()) "" else if (Model.option(shown, "list") == "Snoozed") "Nothing is snoozed." else "Nothing here: you are all caught up."), [Engine.class("inbox-empty")]),
			],
		)
	}

	## What selects an Inbox pane's rows: Select, for all of them or none,
	## and those unread, idle or running; while some are, how many, and Mark
	## read, Settle and Snooze for them all, each at once.
	inbox_select : State(PaneCtx, Model.State), Signal(PaneCtx, Model.Pane), Signal(PaneCtx, List(InboxDesk.Row)) -> Elem(PaneCtx)
	inbox_select = |model, pane, rows| {
		selected = rows.map2(model.signal(), |listed, state| InboxDesk.selected(state, listed))
		all_selected = rows.map2(selected, |listed, picked| !listed.is_empty() and picked.len() == listed.len())
		quick = |name, keeps|
			Html.button_s(
				rows.map(|listed| "${name} ${listed.count_if(|row| keeps(row.item)).to_str()}"),
				[Engine.class("quick-select"), Html.aria_label("Select ${name.with_ascii_lowercased()}")],
				model.update_by(rows, |state, listed| { ..state, inbox_selected: listed.keep_if(|row| keeps(row.item)).map(|row| row.item.session_id) }),
			)
		bulk = |name, act| Html.button(name, [Html.aria_label("${name} the selected")], model.update_by(selected.map2(pane, |picked, shown| { picked, shown }), |state, { picked, shown }| InboxDesk.act_on_selected(state, picked, |acted, session_id| act(acted, shown, session_id))))
		Html.div(
			"inbox-select",
			[
				Engine.element("label", [Engine.class("select-all")], [Html.checkbox(Engine.const("Select all"), all_selected, [], model.set_value_by(rows, |state, listed, checked| { ..state, inbox_selected: if (checked) listed.map(|row| row.item.session_id) else [] })), Engine.text("Select")]),
				quick("Unread", |item| item.unread),
				quick("Idle", |item| item.state == Idle),
				quick("Running", |item| item.state == Working),
				Engine.when(
					selected.map(|picked| !picked.is_empty()),
					||
						Html.div(
							"inbox-bulk",
							[
								Html.span_s(selected.map(|picked| "${picked.len().to_str()} selected"), [Engine.class("selected-count"), Engine.test_id("selected-count")]),
								Html.button("Mark read", [Html.aria_label("Mark the selected read")], model.update_by(selected, |state, picked| { ..Model.mark_seen(state, picked, Bool.True), inbox_selected: [] })),
								bulk("Settle", |state, _, session_id| Model.set_aside(state, session_id, Settled)),
								bulk("Snooze", |state, shown, session_id| Model.set_aside(state, session_id, Snoozed(Model.snooze_minutes(shown)))),
								Html.button("Clear", [Html.aria_label("Select none")], model.update(|state| { ..state, inbox_selected: [] })),
							],
						),
					|| Engine.text(""),
				),
			],
		)
	}

	## A drop-down of an Inbox pane's option `key`, named `name`, of
	## `options`, which sets it at once.
	inbox_filter : State(PaneCtx, Model.State), Signal(PaneCtx, Model.Pane), Str, List(Elem(PaneCtx)), Str -> Elem(PaneCtx)
	inbox_filter = |model, pane, name, options, key|
		Engine.element(
			"label",
			[Engine.class("inbox-filter")],
			[Engine.text(name), Dropdown.select(Engine.const(name), pane.map(|shown| Model.option(shown, key)), [], options, model.set_value_by(pane, |state, shown, value| Model.with_snapshot_text(Model.set_option(state, shown.id, key, value))))],
		)

	## Each row, under its group's heading if it starts one: a checkbox that
	## selects it; its title, which opens it, as a click anywhere in it does;
	## its status word, short id, agent and why it is listed; its provider,
	## model and thinking level; the permission it asks for; how long ago it
	## changed; and its actions as icons, shown while hovered: Snooze, Open in
	## the whole chat (while a chat shows only the latest), Pin its
	## workspace (where workspaces.v1 lists it), Mark read or unread (not
	## while working) and Settle, or Bring back once set aside.
	inbox_items : State(PaneCtx, Model.State), Signal(PaneCtx, Model.Pane), Signal(PaneCtx, List(InboxDesk.Row)) -> Elem(PaneCtx)
	inbox_items = |model0, pane, items|
		Html.ul(
			[Engine.class("inbox-items"), Engine.test_id("inbox-rows")],
			[
				Engine.each(
					items.map(|drawn| Engine.Rows.distinct(drawn, |listed| listed.item.session_id)),
					|row| {
						model = model0.lift_row()
						id = row.key()
						shown_item = row.field(|listed| listed.item)
						title = shown_item.map2(model.signal(), |item, state| { item, state }).map2(pane.lift_row(), |{ item, state }, shown| Model.item_title(state, shown, item))
						permission = id.map2(model.signal(), |session_id, state| Model.item_permission(state, session_id).map_ok(|asked| { session_id, asked }))
						snooze_length = pane.lift_row().map(|shown| Model.option(shown, "snooze_length"))
						workspace = id.map2(model.signal(), |session_id, state| if (state.capabilities.contains(Capability.workspaces_v1)) Model.row_workspace(state, session_id) else Err(NotFound))
						opens = model.update_by(id, |state, session_id| Model.open(state, Session(session_id)))
						# What a click on it alone does, not the row's.
						apart = Engine.on_click(model.update(|state| state))
						icon = |name, class, handler| Liton.icon_button(name, "icon ${class}", handler)
						Html.li(
							[Engine.class_s(shown_item.map2(model.signal(), |item, state| Str.join_with(["inbox-item", if (Session(item.session_id) == Model.focused(state, [Session, Workspace])) "focused" else "", if (item.unread) "unread" else "", if (item.state == Working) "working" else "", if (state.inbox_selected.contains(item.session_id)) "selected" else ""].drop_if(Str.is_empty), " "))), Engine.attr("data-part", "item")].concat(Liton.row_activates(opens)),
							[
								# The first row of a group heads it, a click on which opens nothing.
								Engine.when(
									row.field(|listed| listed.starts_group),
									|| Html.div_attrs([Engine.class("inbox-group"), Engine.attr("data-part", "group"), Engine.test_id_s(row.field(|listed| "group-${listed.group}")), apart], [Html.span_s(row.field(|listed| listed.group), [Engine.class("group-title")]), Html.span_s(row.field(|listed| listed.group_count.to_str()), [Engine.class("count")])]),
									|| Engine.text(""),
								),
								Html.div(
									"inbox-row",
									[
										Engine.element("span", [Engine.class("row-check"), apart], [Html.checkbox(title.map(|name| "Select ${name}"), id.map2(model.signal(), |session_id, state| state.inbox_selected.contains(session_id)), [], model.set_value_by(id, InboxDesk.select))]),
										Html.div(
											"inbox-main",
											[
												Html.button_s(title, [Engine.class("row-title")], opens),
												Html.div(
													"status-line",
													[
														Html.span_s(shown_item.map(|item| InboxDesk.state_word(item.state)), [Engine.class_s(shown_item.map(|item| "status-word ${Liton.attention_word_class(item.state)}")), Engine.test_id("attention-state")]),
														Html.span_s(id.map(InboxDesk.short_id), [Engine.class("short-id")]),
														Html.span_s(shown_item.map(|item| item.agent), [Engine.class("agent")]),
														Liton.host_badge(model.signal(), shown_item.map2(model.signal(), |item, state| Model.host_badge(state, item.provider))),
														Html.span_s(shown_item.map(InboxDesk.reason), [Engine.class("reason")]),
													],
												),
												# Near or past its context limit (limits.v1), it says so.
												Html.p_s(shown_item.map(|item| item.warning ?? ""), [Engine.class_s(shown_item.map(|item| if (item.warning.map_ok(|said| said.starts_with("Over")) ?? Bool.False) "limit-warning over" else "limit-warning")), Engine.test_id("limit-warning")]),
												Html.div(
													"details",
													[
														Html.span_s(row.field(|listed| listed.provider), [Engine.class("detail"), Engine.attr("data-label", "Provider")]),
														Html.span_s(row.field(|listed| listed.model), [Engine.class("detail"), Engine.attr("data-label", "Model")]),
														Html.span_s(row.field(|listed| listed.thinking), [Engine.class("detail"), Engine.attr("data-label", "Thinking")]),
													],
												),
												Engine.when(
													permission.map(|asked| asked.is_ok()),
													|| Html.div_attrs([apart], [Liton.permission_card(model, id.map(|session_id| "inbox/${session_id}/permission"), permission.map(|asked| asked ?? Liton.no_permission), title)]),
													|| Engine.text(""),
												),
												Engine.when(
													shown_item.map2(model.signal(), |item, state| !Model.held_shown(state, item).is_empty()),
													|| Html.div_attrs([apart], [Liton.held_card(model, shown_item.map2(model.signal(), |item, state| Model.held_shown(state, item).first() ?? Liton.no_held))]),
													|| Engine.text(""),
												),
												Html.span_s(id.map2(model.signal(), |session_id, state| Str.join_with(Model.unconfirmed(state, session_id).keep_oks(Liton.answering), " ")), [Engine.class("sent-status"), Engine.test_id("answer-status")]),
											],
										),
										Html.div(
											"inbox-side",
											[
												Html.span_s(shown_item.map2(model.signal(), |item, state| Liton.ago_text(Model.ago(state, item.updated))), [Engine.class("age")]),
												Engine.when(
													shown_item.map(|item| item.set_aside == No),
													||
														Html.div_attrs(
															[Engine.class("inbox-actions"), Engine.attr("data-part", "actions")],
															[
																icon(title.map2(snooze_length, |name, length| "Snooze ${name} for ${length}"), "snooze", model.update_by(id.map2(pane.lift_row(), |session_id, shown| { session_id, minutes: Model.snooze_minutes(shown) }), |state, { session_id, minutes }| Model.set_aside(state, session_id, Snoozed(minutes)))),
																Engine.when(
																	model.signal().map(Model.shows_latest),
																	|| icon(title.map(|name| "Open ${name} in the whole chat"), "open-chat", model.update_by(id, Model.open_whole)),
																	|| Engine.text(""),
																),
																Engine.when(
																	workspace.map(|found| found.is_ok()),
																	|| icon(title.map2(workspace, |name, found| if (found.map_ok(|listed| listed.pinned) ?? Bool.False) "Unpin the workspace of ${name}" else "Pin the workspace of ${name}"), "pin", model.update_by(workspace, |state, found| found.map_ok(|listed| Model.edit(state, Workspaces(Pin({ workspace_id: listed.id, pinned: !listed.pinned })))) ?? state)),
																	|| Engine.text(""),
																),
																icon(shown_item.map(|item| if (item.unread) "Mark ${item.title} read" else "Mark ${item.title} unread"), "mark", model.update_by(shown_item, |state, marked| Model.mark_seen(state, [marked.session_id], marked.unread))),
																icon(title.map(|name| "Settle ${name}"), "settle", model.update_by(id, |state, session_id| Model.set_aside(state, session_id, Settled))),
															],
														),
													|| Html.div_attrs([Engine.class("inbox-actions"), Engine.attr("data-part", "actions")], [Html.button("Bring back", [Html.aria_label_s(title.map(|name| "Bring back ${name}"))], model.update_by(id, |state, session_id| Model.set_aside(state, session_id, No)))]),
												),
											],
										),
									],
								),
							],
						)
					},
				),
			],
		)

	## A reply an agent's session wrote in a room, held for approval: what
	## it answers, the reply, to edit, and Approve, which posts it as edited,
	## or Drop, each hiding it at once.
	held_card : State(ctx, Model.State), Signal(ctx, Rooms.Held) -> Elem(ctx)
	held_card = |model, held|
		Html.div_attrs(
			[Engine.class("permission held-reply"), Engine.attr("data-part", "held")],
			[
				Html.p_s(held.map(|reply| "Its reply in #${reply.room_id} to \"${reply.asked}\" waits for your approval."), [Engine.class("help")]),
				Html.textarea(Engine.const("Reply to approve"), held.map2(model.signal(), |reply, state| if (Model.draft(state, "held/${reply.id}") == "") reply.text else Model.draft(state, "held/${reply.id}")), [Engine.attr("rows", "3")], model.set_value_by(held.map(|reply| "held/${reply.id}"), Model.set_draft)),
				Html.div(
					"permission-actions",
					[
						Html.button("Approve", [Engine.class("primary")], model.update_by(held, Model.approve_held)),
						Html.button("Drop", [], model.update_by(held, |state, reply| Model.ask_rooms(state, Drop({ held_id: reply.id })))),
					],
				),
			],
		)

	## No held reply, while none shows.
	no_held : Rooms.Held
	no_held = { id: "", room_id: "", root: "", asked: "", agent: "", session_id: "", text: "", time: "" }

	## How long ago, as `Model.ago` says it, as a row's right side does.
	ago_text : Str -> Str
	ago_text = |ago| if (ago.is_empty() or ago == "now") ago else "${ago} ago"

	## A permission request waiting for an answer, as a card: what its tool
	## would do, its body as Markdown, if any, and a button for each of its
	## choices (`Model.choices`) as its provider styles it, named for screen
	## readers with what it is `of`, such as an inbox item's title. An answer
	## hides it at once (`Model.answer`).
	permission_card : State(ctx, Model.State), Signal(ctx, Str), Signal(ctx, { session_id : Str, asked : Chat.Permission }), Signal(ctx, Str) -> Elem(ctx)
	permission_card = |model, key, waiting, of|
		Html.div_attrs(
			[Engine.class("permission"), Engine.attr("data-part", "permission")],
			[
				Html.span_s(waiting.map(|{ asked, .. }| if (asked.choices.is_ok()) asked.description else "Allow ${asked.tool}: ${asked.description}?"), [Engine.class("permission-title")]),
				Engine.when(waiting.map(|{ asked, .. }| asked.body.is_ok()), || Liton.markdown(model, key, waiting.map(|{ asked, .. }| Markdown.blocks(asked.body ?? ""))), || Engine.text("")),
				Html.div(
					"permission-choices",
					[
						Engine.each(
							waiting.map(|{ asked, .. }| Model.choices(asked)).map(|drawn| Engine.Rows.distinct(drawn, |choice| choice.label)),
							|row|
								Html.button_s(
									row.field(|choice| choice.label),
									[Engine.class_s(row.field(|choice| Liton.choice_class(choice.style))), Html.aria_label_s(row.field(|choice| choice.label).map2(of.lift_row(), |choice_label, name| if (name.is_empty()) choice_label else "${choice_label} ${name}"))],
									model.lift_row().update_by(row.field(|choice| choice).map2(waiting.lift_row(), |choice, { session_id, asked }| { session_id, request_id: asked.request_id, choice }), Model.answer),
								),
						),
					],
				),
			],
		)

	## A permission card's value while it has none to show.
	no_permission : { session_id : Str, asked : Chat.Permission }
	no_permission = { session_id: "", asked: Chat.permission({ request_id: "", tool: "", description: "" }) }

	## The class of a permission choice's button, by its style.
	choice_class : [Primary, Secondary, Danger] -> Str
	choice_class = |style|
		match style {
			Primary => "allow"
			Secondary => "secondary"
			Danger => "deny"
		}

	## "Allowing…" or "Denying…" for an answer on its way.
	answering : Model.Sent -> Try(Str, [NotAnswer])
	answering = |sent|
		match sent.request {
			AnswerPermission(_) => Ok(Liton.sent_text(sent.request))
			_ => Err(NotAnswer)
		}

	## How a badge names an attention state, such as "needs you".
	attention_text : Attention.State -> Str
	attention_text = |state|
		match state {
			NeedsYou => "needs you"
			Failed => "failed"
			Working => "working"
			Done => "done"
			Idle => "idle"
		}

	## The class that colours a state's word, in a counter or a row.
	attention_word_class : Attention.State -> Str
	attention_word_class = |state|
		match state {
			NeedsYou => "waiting"
			Failed => "failed"
			Working => "running"
			Done => "done"
			Idle => "idle"
		}

	## The classes of an attention state's badge.
	attention_class : Attention.State -> Str
	attention_class = |state|
		match state {
			NeedsYou => "badge waiting"
			Failed => "badge failed"
			_ => "badge"
		}

	## What a pane follows or is pinned to, "" for one that follows nothing.
	context_label : Model.State, Model.Pane -> Str
	context_label = |state, pane|
		if (Widgets.find(pane.widget).follows.is_empty())
			""
		else {
			title = Model.context_title(state, pane)
			if (pane.pinned.is_empty()) "following ${title}" else "pinned to ${title}"
		}

	## A Tickets pane: its filters, which `Tickets.matches` applies, over its
	## tickets, the latest changed first, the one focused marked, each with
	## its key, title, which focuses it, status, assignees, source and how
	## long ago it changed.
	tickets : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	tickets = |model, id| {
		view = id.map2(model.signal(), |pane_id, state| TicketDesk.view(state.tickets, pane_id))
		filtered = |change| model.set_value_by(id, |state, pane_id, text| Model.filter_tickets(state, pane_id, |filter| change(filter, text)))
		listed = view.map2(model.signal(), |shown, state| TicketDesk.listed(state.tickets, shown))
		Html.div(
			"tickets",
			[
				Html.div_attrs(
					[Engine.class("ticket-filters"), Engine.attr("data-part", "filters")],
					[
						Html.text_input(Engine.const("Search tickets"), "search", view.map(|shown| shown.filter.text), [Engine.attr("placeholder", "Search tickets")], filtered(|filter, text| { ..filter, text })),
						Dropdown.select(Engine.const("Source"), view.map(|shown| shown.filter.sources.first() ?? ""), [], [Dropdown.option("", "All sources")].concat(Liton.choices(model.signal().map(|state| state.tickets.listing.sources.map(|source| { value: source.id, label: source.name })))), filtered(|filter, text| { ..filter, sources: if (text.is_empty()) [] else [text] })),
						Dropdown.select(Engine.const("Status"), view.map(|shown| TicketDesk.kinds_name(shown.filter.kinds)), [], TicketDesk.kinds.map(|named| Dropdown.option(named.name, named.name)), filtered(|filter, text| { ..filter, kinds: TicketDesk.kinds_named(text) })),
						Dropdown.select(Engine.const("Assignee"), view.map(|shown| TicketDesk.assignee_name(shown.filter.assignee)), [], [Dropdown.option("Anyone", "Anyone"), Dropdown.option("Me", "Assigned to me"), Dropdown.option("Nobody", "Unassigned")], filtered(|filter, text| { ..filter, assignee: TicketDesk.assignee_named(text) })),
					],
				),
				Html.ul(
					[Engine.class("ticket-list"), Engine.attr("data-part", "list")],
					[
						Engine.each(
							listed.map(|drawn| Engine.Rows.distinct(drawn, |ticket| ticket.id)),
							|row| {
								state = model.signal().lift_row()
								opens = model.lift_row().update_by(row.key(), |shown, ticket_id| Model.open(shown, Ticket(ticket_id)))
								Html.li(
									[Engine.class_s(row.key().map2(state, |ticket_id, shown| if (Model.focused(shown, [Ticket]) == Ticket(ticket_id)) "ticket-row focused" else "ticket-row")), Engine.attr("data-part", "ticket")].concat(Liton.row_activates(opens)),
									[
										Engine.element(
											"button",
											[Engine.attr("type", "button"), Engine.class("ticket-title"), Html.aria_label_s(row.field(|ticket| "${ticket.key} ${ticket.title}")), Engine.on_click(opens)],
											[Html.span_s(row.field(|ticket| ticket.key), [Engine.class("ticket-key")]), Engine.text_s(row.field(|ticket| ticket.title))],
										),
										Html.div(
											"ticket-meta",
											[
												Html.span_s(row.field(|ticket| ticket.status.name), [Engine.class_s(row.field(|ticket| Liton.kind_class(ticket.status.kind))), Engine.test_id("ticket-status")]),
												Html.span_s(row.field(|ticket| Str.join_with(ticket.assignees.map(|person| person.name), ", ")), [Engine.class("assignees")]),
												Html.span_s(row.field(|ticket| ticket.source).map2(state, |source_id, shown| TicketDesk.source_name(shown.tickets, source_id)), [Engine.class("source")]),
												Html.span_s(row.field(|ticket| ticket.updated).map2(state, |updated, shown| Model.ago(shown, updated)), [Engine.class("age")]),
											],
										),
									],
								)
							},
						),
					],
				),
				Spinner.or_text(listed.map2(model.signal(), |shown, state| if (state.tickets.listing.sources.is_empty()) Loading else Said(if (shown.is_empty()) "No tickets match." else "")), Pane, [Engine.class("ticket-empty")]),
			],
		)
	}

	## A Ticket pane: the ticket it shows, or where to pick one.
	ticket_view : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	ticket_view = |model, id| {
		ticket_id = id.map2(model.signal(), |pane_id, state| Model.ticket_of(state, pane_id))
		Engine.when(ticket_id.map(Str.is_empty), || Html.p("Pick a ticket in Tickets to show it here.", "missing"), || Liton.ticket_detail(model, id, ticket_id))
	}

	## A ticket shown: its key, a link to it where its source keeps it, its
	## title, status, assignees and labels, its fields and sessions
	## (`ticket_fields`, `ticket_sessions`), and its body and comments
	## (`ticket_discussion`).
	ticket_detail : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	ticket_detail = |model, id, opened_ticket| {
		shown = opened_ticket.map2(model.signal(), |opened_id, state| TicketDesk.ticket_shown(state.tickets, opened_id) ?? TicketDesk.missing)
		summary = shown.map(|opened| opened.summary)
		Html.div_attrs(
			[Engine.class("ticket"), Engine.attr("data-part", "ticket")],
			[
				Liton.ticket_bar(model, summary),
				Liton.ticket_heading(model, id, opened_ticket),
				Html.div(
					"ticket-meta",
					[
						Html.span_s(summary.map(|listed| listed.status.name), [Engine.class_s(summary.map(|listed| Liton.kind_class(listed.status.kind))), Engine.test_id("ticket-status")]),
						Html.span_s(summary.map(|listed| Str.join_with(listed.assignees.map(|person| person.name), ", ")), [Engine.class("assignees")]),
						Html.span_s(summary.map(|listed| Str.join_with(listed.labels, " · ")), [Engine.class("labels")]),
					],
				),
				Liton.ticket_fields(model, summary),
				Liton.ticket_sessions(model, summary),
			].concat(Liton.ticket_discussion(model, id, opened_ticket)),
		)
	}

	## A ticket's title, with Edit for one of the daemon's own, which
	## edits its title, body and labels in place, saved at once.
	ticket_heading : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	ticket_heading = |model, id, ticket_id| {
		summary = ticket_id.map2(model.signal(), |shown_id, state| (TicketDesk.ticket_shown(state.tickets, shown_id) ?? TicketDesk.missing).summary)
		asked = id.map2(ticket_id, |pane_id, shown_id| { pane_id, ticket_id: shown_id })
		drafted = |name| id.map2(model.signal(), |pane_id, state| Model.draft(state, "${pane_id}/${name}"))
		set_draft = |name| model.set_value_by(id.map(|pane_id| "${pane_id}/${name}"), Model.set_draft)
		Engine.when(
			asked.map2(model.signal(), |editor, state| editor.ticket_id != "" and TicketDesk.editing_in(state.tickets, editor.pane_id) == editor.ticket_id),
			||
				Html.div_attrs(
					[Engine.class("ticket-editor"), Engine.attr("data-part", "editor"), Engine.attr_s("data-attach-to", id.map(|pane_id| "ticket:${pane_id}"))],
					[
						Html.text_input(Engine.const("Ticket title"), "text", drafted("edit-title"), [], set_draft("edit-title")),
						Html.textarea(Engine.const("Ticket body"), drafted("edit-body"), [Engine.attr("rows", "6"), Engine.attr("placeholder", "Describe it, in Markdown, pasting or dropping images"), Engine.ref_s(id.map(|pane_id| "composer-${pane_id}/edit-body"))], set_draft("edit-body")),
						Liton.draft_images(model, id.map(|pane_id| "${pane_id}/edit-body")),
						Html.text_input(Engine.const("Labels"), "text", drafted("edit-labels"), [Engine.attr("placeholder", "bug, ui")], set_draft("edit-labels")),
						Html.div("ticket-editor-actions", [Html.button("Save", [Engine.class("primary")], model.update_by(asked, Model.save_ticket)), Html.button("Cancel", [], model.update_by(asked, Model.cancel_edit))]),
					],
				),
			||
				Html.div(
					"ticket-title",
					[
						Engine.element("h3", [Engine.class("ticket-heading")], [Engine.text_s(summary.map(|listed| if (listed.id.is_empty()) "No such ticket" else listed.title))]),
						Engine.when(summary.map(|listed| TicketDesk.kept_by_liton(listed.provider)), || Html.button("Edit", [Html.aria_label("Edit the ticket")], model.update_by(asked, Model.edit_ticket)), || Engine.text("")),
					],
				),
		)
	}

	## The images a ticket's description being written under `key` shows,
	## each a thumbnail, one on its way to the daemon marked Attaching….
	draft_images : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	draft_images = |model, key|
		Html.div(
			"ticket-images",
			[
				Engine.each(
					key.map2(model.signal(), |shown_key, state| Model.draft_images(state, shown_key)).map(|drawn| Engine.Rows.distinct(drawn, |image| image.key)),
					|row|
						Html.div_attrs(
							[Engine.class_s(row.field(|image| if (image.pending) "ticket-image pending" else "ticket-image"))],
							[
								Engine.element("img", [Engine.attr_s("src", row.field(|image| image.source)), Engine.attr_s("alt", row.field(|image| image.name))], []),
								Html.span_s(row.field(|image| if (image.pending) "Attaching…" else ""), [Engine.class("ticket-image-status"), Engine.test_id("ticket-image-status")]),
							],
						),
				),
			],
		)

	## A ticket's key and a link to it where its source keeps it, if it
	## has one.
	ticket_bar : State(PaneCtx, Model.State), Signal(PaneCtx, Tickets.Summary) -> Elem(PaneCtx)
	ticket_bar = |model, summary|
		Html.div(
			"ticket-bar",
			[
				Html.span_s(summary.map(|listed| listed.key), [Engine.class("ticket-key")]),
				Engine.when(summary.map(|listed| listed.url != ""), || Engine.element("a", [Engine.attr_s("href", summary.map(|listed| listed.url)), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener noreferrer"), Engine.class("ticket-link")], [Engine.text_s(summary.map2(model.signal(), |listed, state| "Open in ${TicketDesk.source_name(state.tickets, listed.source)}"))]), || Engine.text("")),
			],
		)

	## A ticket's status and its assignees, of its source's people, each
	## changed at once, saving until the daemon has it, each a row of its
	## name and its value.
	ticket_fields : State(PaneCtx, Model.State), Signal(PaneCtx, Tickets.Summary) -> Elem(PaneCtx)
	ticket_fields = |model, summary|
		Html.div_attrs(
			[Engine.class("ticket-fields"), Engine.attr("data-part", "fields")],
			[
				Html.div(
					"ticket-field",
					[
						Html.span_s(Engine.const("Status"), [Engine.class("field-name"), Engine.attr("aria-hidden", "true")]),
						Dropdown.select(Engine.const("Set status"), summary.map(|listed| listed.status.id), [], Liton.choices(summary.map2(model.signal(), |listed, state| (state.tickets.listing.sources.find_first(|source| source.id == listed.source).map_ok(|source| source.statuses) ?? []).map(|status| { value: status.id, label: status.name }))), model.set_value_by(summary.map(|listed| listed.id), |state, ticket_id, status_id| Model.ask_tickets(state, SetStatus({ ticket_id, status_id })))),
						Html.span_s(summary.map2(model.signal(), |listed, state| if (TicketDesk.pending(state.tickets, listed.id)) "Saving…" else ""), [Engine.class("ticket-saving"), Engine.test_id("ticket-saving")]),
					],
				),
				# A host's ticket, filed in a project of liton's own or linked to
				# one of its tickets, where its work is done.
				Engine.when(
					summary.map(|listed| listed.provider.ends_with("/tickets")),
					||
						Html.div(
							"ticket-field ticket-triage",
							[
								Html.span_s(Engine.const("Here"), [Engine.class("field-name"), Engine.attr("aria-hidden", "true")]),
								Html.span_s(summary.map2(model.signal(), |listed, state| Model.triage_text(state, listed.id)), [Engine.test_id("ticket-triaged")]),
								Engine.when(
									summary.map2(model.signal(), |listed, state| TicketDesk.triaged_into(state.tickets, listed.id) == ""),
									||
										Html.div(
											"ticket-triage-actions",
											[
												Dropdown.select(Engine.const("File in"), Engine.const(""), [], Liton.choices(model.signal().map(|state| [{ value: "", label: "File in…" }].concat(state.tickets.listing.sources.keep_if(|source| source.provider == "tickets").map(|source| { value: source.id, label: source.name })))), model.set_value_by(summary.map(|listed| listed.id), |state, ticket_id, source| if (source == "") state else Model.ask_tickets(state, FileIn({ ticket_id, source })))),
												Dropdown.select(Engine.const("Link to a ticket"), Engine.const(""), [], Liton.choices(model.signal().map(|state| [{ value: "", label: "Link to a ticket…" }].concat(state.tickets.listing.tickets.keep_if(|shown| shown.provider == "tickets").map(|shown| { value: shown.id, label: "${shown.key} ${shown.title}" })))), model.set_value_by(summary.map(|listed| listed.id), |state, ticket_id, linked_id| if (linked_id == "") state else Model.ask_tickets(state, LinkTicket({ ticket_id, linked_id })))),
											],
										),
									|| Html.button("Unlink", [], model.update_by(summary.map(|listed| listed.id), |state, ticket_id| Model.ask_tickets(state, LinkTicket({ ticket_id, linked_id: "" })))),
								),
							],
						),
					|| Engine.text(""),
				),
				# A ticket of liton's own: the commit it was fixed in, which the
				# hosts' tickets triaged into it are told of, and those tickets.
				Engine.when(
					summary.map(|listed| listed.provider == "tickets"),
					||
						Html.form(
							"Fixed in",
							[Engine.class("ticket-field ticket-fixed"), Engine.on("submit", model.update_by(summary.map(|listed| listed.id), Model.save_fixed))],
							[
								Html.span_s(Engine.const("Fixed in"), [Engine.class("field-name"), Engine.attr("aria-hidden", "true")]),
								Html.text_input(Engine.const("Fixed in commit"), "text", summary.map2(model.signal(), |listed, state| if (Model.draft(state, "${listed.id}/fixed") == "") TicketDesk.fixed_in(state.tickets, listed.id) else Model.draft(state, "${listed.id}/fixed")), [Engine.attr("placeholder", "The commit, such as 4250da7"), Engine.attr("spellcheck", "false")], model.set_value_by(summary.map(|listed| "${listed.id}/fixed"), Model.set_draft)),
								Html.span_s(summary.map2(model.signal(), |listed, state| Liton.reported_as(TicketDesk.reports_of(state.tickets, listed.id))), [Engine.class("help"), Engine.test_id("ticket-reports")]),
							],
						),
					|| Engine.text(""),
				),
				Engine.when(
					summary.map(|listed| TicketDesk.kept_by_liton(listed.provider)),
					|| Html.div(
						"ticket-field",
						[
							Html.span_s(Engine.const("Repo"), [Engine.class("field-name"), Engine.attr("aria-hidden", "true")]),
							Dropdown.select(Engine.const("Set the repo"), summary.map2(model.signal(), |listed, state| Model.repo_of(state, listed.source)), [], Liton.choices(model.signal().map(|state| [{ value: "", label: "None" }].concat(state.workspaces.projects.map(|project| { value: project.id, label: project.name })))), model.set_value_by(summary.map(|listed| listed.source), |state, source, repo| Model.ask_tickets(state, LinkRepo({ source, repo })))),
						],
					),
					|| Engine.text(""),
				),
				Engine.when(
					summary.map(|listed| TicketDesk.kept_by_liton(listed.provider)),
					|| Html.div(
						"ticket-field ticket-start",
						[
							Html.span_s(Engine.const("Agent"), [Engine.class("field-name"), Engine.attr("aria-hidden", "true")]),
							Html.span_s(summary.map2(model.signal(), |listed, state| Model.start_missing(state, Model.repo_of(state, listed.source))), [Engine.class("ticket-start-missing"), Engine.test_id("ticket-start-missing")]),
							Dropdown.select(Engine.const("Agent to start"), summary.map2(model.signal(), |listed, state| Model.start_offered(state, Model.repo_of(state, listed.source)).agent), [], Liton.choices(summary.map2(model.signal(), |listed, state| Model.repo_agents(state, Model.repo_of(state, listed.source)).map(|kind| { value: kind.agent, label: kind.agent }))), model.set_value(|state, agent| { ..state, start_choice: { agent, model: "" } })),
							Dropdown.select(Engine.const("Model to start"), summary.map2(model.signal(), |listed, state| Model.start_offered(state, Model.repo_of(state, listed.source)).model), [], Liton.choices(summary.map2(model.signal(), |listed, state| [{ value: "", label: "Default model" }].concat(Model.start_models(state, Model.repo_of(state, listed.source))))), model.set_value_by(summary.map(|listed| listed.source), |state, source, picked| { ..state, start_choice: { ..Model.start_offered(state, Model.repo_of(state, source)), model: picked } })),
							Html.button_s(summary.map2(model.signal(), |listed, state| if (state.ticket_start.ticket_id == listed.id) "Starting…" else "Start"), [Html.boolean("disabled", summary.map2(model.signal(), |listed, state| state.ticket_start.ticket_id == listed.id)), Engine.class("primary")], model.update_by(summary.map(|listed| listed.id), Model.start_ticket)),
						],
					),
					|| Engine.text(""),
				),
				Engine.element(
					"fieldset",
					[Engine.class("ticket-field ticket-people")],
					[
						Engine.element("legend", [Engine.class("field-name")], [Engine.text("Assignees")]),
						Engine.each(
							summary.map2(model.signal(), |listed, state| (state.tickets.listing.sources.find_first(|source| source.id == listed.source).map_ok(|source| source.people) ?? []).map(|person| { ticket_id: listed.id, person, assigned: listed.assignees.contains(person) })).map(|drawn| Engine.Rows.distinct(drawn, |choice| choice.person.id)),
							|row| Engine.element("label", [], [Html.checkbox(row.field(|choice| choice.person.name), row.field(|choice| choice.assigned), [], model.lift_row().set_value_by(row.field(|choice| { ticket_id: choice.ticket_id, person_id: choice.person.id }), Model.assign)), Engine.text_s(row.field(|choice| choice.person.name))]),
						),
					],
				),
			],
		)

	## The sessions working on a ticket, each with its status, to open in a
	## chat or unlink, and to link the session focused.
	ticket_sessions : State(PaneCtx, Model.State), Signal(PaneCtx, Tickets.Summary) -> Elem(PaneCtx)
	ticket_sessions = |model, summary|
		Html.div_attrs(
			[Engine.class("ticket-sessions"), Engine.attr("data-part", "sessions")],
			[
				Engine.each(
					summary.map2(model.signal(), |listed, state| TicketDesk.links_shown(state.tickets).keep_if(|link| link.ticket_id == listed.id)).map(|drawn| Engine.Rows.distinct(drawn, |link| link.session_id)),
					|row| {
						session = row.key().map2(model.signal().lift_row(), |session_id, state| Model.session(state, session_id))
						title = session.map(|shown| shown.title)
						Html.div(
							"ticket-session",
							[
								Html.span_s(Engine.const(""), [Engine.class_s(session.map(|shown| "status-dot ${Liton.status_dot(shown.status)}")), Engine.attr("aria-hidden", "true")]),
								Html.button_s(title, [Engine.class("session-title"), Html.aria_label_s(title.map(|name| "Open ${name}"))], model.lift_row().update_by(row.key(), |state, session_id| Model.open(state, Session(session_id)))),
								Html.span_s(session.map(|shown| Liton.status_text(shown.status)), [Engine.class("status-word")]),
								Html.span_s(row.field(|link| if (link.inferred) "by its branch" else "linked"), [Engine.class("link-kind")]),
								Html.button("Unlink", [Html.aria_label_s(title.map(|name| "Unlink ${name}"))], model.lift_row().update_by(row.key(), |state, unlinked| Model.ask_tickets(state, Unlink({ session_id: unlinked })))),
							],
						)
					},
				),
				Engine.when(
					summary.map2(model.signal(), |listed, state| Liton.linkable(state, listed.id)),
					|| Html.button_s(model.signal().map(|state| "Link to ${Model.session(state, Model.focused_session(state)).title}"), [Engine.class("link-session")], model.update_by(summary.map(|listed| listed.id), Model.link_ticket)),
					|| Engine.text(""),
				),
			],
		)

	## A ticket's body and comments as Markdown, once loaded, and a comment
	## to add, shown at once, saving until the daemon has it.
	ticket_discussion : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Str) -> List(Elem(PaneCtx))
	ticket_discussion = |model, id, opened_ticket| {
		shown = opened_ticket.map2(model.signal(), |opened_id, state| TicketDesk.ticket_shown(state.tickets, opened_id) ?? TicketDesk.missing)
		[
			Spinner.or_text(opened_ticket.map2(model.signal(), |opened_id, state| if (TicketDesk.loaded(state.tickets, opened_id)) Said("") else Loading), Pane, [Engine.class("ticket-empty")]),
			Liton.markdown(model, id.map(|pane_id| "${pane_id}/ticket"), shown.map(|opened| Markdown.blocks(opened.body))),
			Html.ul(
				[Engine.class("ticket-comments")],
				[
					Engine.each(
						shown.map(|opened| opened.comments).map(|drawn| Engine.Rows.distinct(drawn, |posted| posted.id)),
						|row|
							Html.li(
								[Engine.class_s(row.key().map(|comment_id| if (comment_id.starts_with("pending-")) "ticket-comment pending" else "ticket-comment")), Engine.attr("data-part", "comment")],
								[
									Html.div(
										"comment-header",
										[
											Html.span_s(row.field(|posted| posted.author.name), [Engine.class("comment-author")]),
											Html.span_s(row.field(|posted| posted.created).map2(model.signal().lift_row(), |created, state| Model.ago(state, created)), [Engine.class("age")]),
										],
									),
									Liton.markdown(model.lift_row(), row.key().map(|comment_id| "comment/${comment_id}"), row.field(|posted| Markdown.blocks(posted.body))),
								],
							),
					),
				],
			),
			Html.form(
				"New comment",
				[Engine.class("ticket-composer"), Engine.attr("data-part", "composer"), Engine.on("submit", model.update_by(id, Model.comment_ticket))],
				[
					Html.textarea(Engine.const("Comment on this ticket"), id.map2(model.signal(), |pane_id, state| Model.draft(state, "${pane_id}/ticket")), [Engine.attr("rows", "3"), Engine.attr("placeholder", "Comment, in Markdown")], model.set_value_by(id.map(|pane_id| "${pane_id}/ticket"), Model.set_draft)),
					Html.div("comment-actions", [Html.submit_button("Comment", [])]),
				],
			),
		]
	}

	## A Scopes pane: every ticket, yours, those assigned to nobody and each
	## source's, each with how many tickets it has, the one Board panes show
	## marked.
	scopes : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	scopes = |model|
		Html.ul(
			[Engine.class("scopes"), Engine.attr("data-part", "scope")],
			[
				Engine.each(
					model.signal().map(|state| TicketDesk.scopes(state.tickets)).map(|drawn| Engine.Rows.distinct(drawn, |listed| listed.key)),
					|row|
						Html.li(
							[],
							[
								Engine.element(
									"button",
									[Engine.attr("type", "button"), Engine.class("scope"), Html.aria_label_s(row.field(|listed| listed.name)), Html.flag("aria-pressed", row.field(|listed| listed.scope).map2(model.signal().lift_row(), |scope, state| state.tickets.scope == scope)), Engine.on_click(model.lift_row().update_by(row.field(|listed| listed.scope), Model.pick_scope))],
									[Html.span_s(row.field(|listed| listed.name), [Engine.class("scope-name")]), Html.span_s(row.field(|listed| listed.count.to_str()), [Engine.class("count")])],
								),
								Engine.when(
									row.key().map(|key| key.starts_with("view:")),
									|| Html.button("×", [Engine.class("forget"), Html.aria_label_s(row.field(|listed| "Forget ${listed.name}"))], model.lift_row().update_by(row.field(|listed| listed.name), Model.forget_view)),
									|| Engine.text(""),
								),
							],
						),
				),
			],
		)

	## A Board pane: the ticket it opened, else its list.
	board : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	board = |model, id| Engine.when(id.map2(model.signal(), |pane_id, state| TicketDesk.board(state.tickets, pane_id).opened), || Liton.board_ticket_opened(model, id), || Liton.board_list(model, id))

	## A ticket a Board opened: the way back to the list, its key, where it
	## is in the list, as "2 / 5", with the tickets before and after it a
	## click away, its title, and its body and comments.
	board_ticket_opened : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	board_ticket_opened = |model, id| {
		ticket_id = model.signal().map(Model.ticket_under_cursor)
		summary = ticket_id.map2(model.signal(), |shown_id, state| (TicketDesk.ticket_shown(state.tickets, shown_id) ?? TicketDesk.missing).summary)
		Html.div(
			"board ticket",
			[
				Html.div(
					"board-bar",
					[
						Html.button("← List", [Html.aria_label("Back to the list")], model.update_by(id, Model.back_to_list)),
						Html.span_s(summary.map(|listed| listed.key), [Engine.class("ticket-key")]),
						Html.span_s(id.map2(model.signal(), |pane_id, state| Model.ticket_place(state, pane_id)), [Engine.class("ticket-place"), Engine.test_id("ticket-place")]),
						Html.button("↑", [Html.aria_label("Previous ticket"), Engine.class("step")], model.update(|state| Model.step_ticket(state, Previous))),
						Html.button("↓", [Html.aria_label("Next ticket"), Engine.class("step")], model.update(|state| Model.step_ticket(state, Next))),
					],
				),
				Liton.ticket_heading(model, id, ticket_id),
			].concat(Liton.ticket_discussion(model, id, ticket_id)),
		)
	}

	## A Board pane's list: the tickets of the scope picked, those its search
	## matches, in groups by the kind of their status, or on a board in
	## A Board pane's row for a new ticket, while it writes one: the project
	## it goes in, of the daemon's own, or a new one to name and create
	## first, then its title.
	board_compose : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	board_compose = |model, id| {
		source = id.map2(model.signal(), |pane_id, state| TicketDesk.composing_in(state.tickets, pane_id))
		drafted = |name| id.map2(model.signal(), |pane_id, state| Model.draft(state, "${pane_id}/${name}"))
		set_draft = |name| model.set_value_by(id.map(|pane_id| "${pane_id}/${name}"), Model.set_draft)
		Engine.when(
			source.map(|chosen| chosen.is_ok()),
			||
				Html.div_attrs(
					[Engine.class("board-compose"), Engine.attr("data-part", "compose")],
					[
						Dropdown.select(Engine.const("Project"), source.map(|chosen| chosen ?? ""), [], Liton.choices(model.signal().map(|state| TicketDesk.projects(state.tickets).map(|project| { value: project.id, label: TicketDesk.project_name(project) }))).append(Dropdown.option("", "New project…")), model.set_value_by(id, Model.choose_project)),
						Engine.when(
							source.map(|chosen| chosen == Ok("")),
							|| Html.div("compose-fields", [Html.text_input(Engine.const("Project name"), "text", drafted("new-project"), [Engine.attr("placeholder", "liton")], set_draft("new-project")), Html.button("Create project", [Engine.class("primary")], model.update_by(id, Model.create_project))]),
							|| Html.div("compose-fields", [Html.text_input(Engine.const("Title"), "text", drafted("new-ticket"), [Engine.attr("placeholder", "What needs doing")], set_draft("new-ticket")), Html.button("Create", [Engine.class("primary")], model.update_by(id, Model.create_ticket))]),
						),
						Html.button("Cancel", [], model.update_by(id, Model.cancel_ticket)),
					],
				),
			|| Engine.text(""),
		)
	}

	## columns by status, each with how many it has (`TicketDesk.groups`).
	board_list : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	board_list = |model, id| {
		layout = id.map2(model.signal(), |pane_id, state| Model.board_layout(state, pane_id))
		groups = id.map2(model.signal(), |pane_id, state| TicketDesk.groups(state.tickets, pane_id, Model.board_scope(state, pane_id), Model.board_layout(state, pane_id)))
		laid_out = |name, value| Html.button(name, [Engine.class("layout"), Html.aria_label("Show as a ${name.with_ascii_lowercased()}"), Html.flag("aria-pressed", layout.map(|shown| shown == value))], model.update_by(id, |state, pane_id| Model.set_option(state, pane_id, "layout", name)))
		Engine.element(
			"div",
			[Engine.class_s(layout.map(|shown| if (shown == Board) "board columns" else "board"))],
			[
				Html.div(
					"board-bar",
					[
						Html.span_s(id.map2(model.signal(), |pane_id, state| TicketDesk.scope_name(state.tickets, Model.board_scope(state, pane_id))), [Engine.class("board-scope")]),
						Html.text_input(Engine.const("Search tickets"), "search", id.map2(model.signal(), |pane_id, state| TicketDesk.board(state.tickets, pane_id).filter.text), [Engine.attr("placeholder", "Search"), Engine.ref_s(id.map(|pane_id| "search-${pane_id}"))], model.set_value_by(id, |state, pane_id, text| Model.filter_board(state, pane_id, |filter| { ..filter, text }))),
						Html.span_s(id.map2(model.signal(), |pane_id, state| TicketDesk.board(state.tickets, pane_id).selected.len()).map(|count| if (count == 0) "" else "${count.to_str()} selected"), [Engine.class("selected-count"), Engine.test_id("selected-count")]),
						Html.span_s(id.map2(model.signal(), |pane_id, state| TicketDesk.described(state.tickets, { ..TicketDesk.board(state.tickets, pane_id).filter, text: "" })), [Engine.class("board-filter"), Engine.test_id("board-filter")]),
						Engine.when(
							id.map2(model.signal(), |pane_id, state| TicketDesk.board(state.tickets, pane_id).filter != TicketDesk.everything),
							|| Html.div("board-filter-actions", [Html.button("Save view", [], model.update_by(id, Model.save_view)), Html.button("×", [Html.aria_label("Clear the filter")], model.update_by(id, |state, pane_id| Model.filter_board(state, pane_id, |_| TicketDesk.everything)))]),
							|| Engine.text(""),
						),
						Html.button("New ticket", [Engine.class("new-ticket")], model.update_by(id, Model.compose_ticket)),
						laid_out("List", List),
						laid_out("Board", Board),
					],
				),
				Liton.board_compose(model, id),
				# A card held moves over the groups, each a pointer zone once it
				# moves (so a click is in no zone), and
				# dropped on another takes its status (`Model.drop_card`).
				Html.div_attrs(
					[
						Engine.class("board-groups"),
						Html.on_pointer_move_paced(model.set_value(|state, pointer| if (pointer.buttons == 0) Model.drag_card(state, Let) else Model.drag_card(state, Over(Liton.zone_under(pointer))))),
						Html.on_pointer_up(model.set_value_by(id, |state, pane_id, _| Model.drop_card(state, pane_id))),
						Html.on_pointer_cancel(model.update(|state| Model.drag_card(state, Let))),
					],
					[
						Engine.each(
							groups.map(|drawn| Engine.Rows.distinct(drawn, |group| group.key)),
							|group_row|
								Engine.element(
									"section",
									[Engine.class_s(group_row.key().map2(model.signal().lift_row(), |key, state| if (state.tickets.dragged.over == key and !state.tickets.dragged.ticket.is_empty()) "board-group drop-over" else "board-group")), Engine.attr("data-part", "group"), Html.aria_label_s(group_row.field(|group| group.title)), Html.zone_s(group_row.key().map2(model.signal().lift_row(), |key, state| if (state.tickets.dragged.moved) key else ""))],
									[
										Html.div("board-group-header", [Html.span_s(group_row.field(|group| group.title), [Engine.class("group-title")]), Html.span_s(group_row.field(|group| group.tickets.len().to_str()), [Engine.class("count"), Engine.test_id_s(group_row.key().map(|key| "group-${key}"))])]),
										Html.ul([Engine.class("board-rows")], [Engine.each(group_row.field(|group| group.tickets).map(|drawn| Engine.Rows.distinct(drawn, |ticket| ticket.id)), |row| Liton.board_ticket(model.lift_row(), id.lift_row(), row))]),
									],
								),
						),
					],
				),
				Spinner.or_text(groups.map2(model.signal(), |shown, state| if (state.tickets.listing.sources.is_empty()) Loading else Said(if (shown.all(|group| group.tickets.is_empty())) "No tickets match." else "")), Pane, [Engine.class("ticket-empty")]),
			],
		)
	}

	## A ticket of a Board: its key and title, which open it, its labels,
	## the session working on it with its status, and its assignees, marked
	## while under the cursor.
	board_ticket : State(ctx, Model.State), Signal(ctx, Str), RowRef(ctx, Tickets.Summary) -> Elem(Row(ctx, Tickets.Summary))
	board_ticket = |model, id, row| {
		state = model.signal().lift_row()
		session = row.key().map2(state, |ticket_id, shown| Liton.ticket_session(shown, ticket_id))
		opens = model.lift_row().update_by(row.key().map2(id.lift_row(), |ticket_id, pane_id| { pane_id, ticket_id }), Model.open_in_board)
		Html.li(
			[Engine.class_s(row.key().map2(id.lift_row(), |ticket_id, pane_id| { ticket_id, pane_id }).map2(state, |{ ticket_id, pane_id }, shown| Str.join_with(["board-ticket", if (Model.focused(shown, [Ticket]) == Ticket(ticket_id)) "focused" else "", if (TicketDesk.board(shown.tickets, pane_id).selected.contains(ticket_id)) "selected" else ""].drop_if(Str.is_empty), " "))), Engine.attr("data-part", "ticket"), Engine.test_id_s(row.key().map(|ticket_id| "ticket-${ticket_id}")), Html.on_pointer_down(model.lift_row().set_value_by(row.key(), |shown, ticket_id, pointer| if (pointer.button == Main and pointer.kind != Touch) Model.drag_card(shown, Hold(ticket_id)) else shown))].concat(Liton.row_activates(opens)),
			[
				Engine.element(
					"button",
					[Engine.attr("type", "button"), Engine.class("ticket-title"), Html.aria_label_s(row.field(|ticket| "${ticket.key} ${ticket.title}")), Engine.on_click(opens)],
					[Html.span_s(row.field(|ticket| ticket.key), [Engine.class("ticket-key")]), Engine.text_s(row.field(|ticket| ticket.title))],
				),
				Html.span_s(row.field(|ticket| Str.join_with(ticket.labels, " · ")), [Engine.class("labels")]),
				Html.span_s(Engine.const(""), [Engine.class_s(session.map(|linked| if (linked.title.is_empty()) "" else "status-dot ${linked.dot}")), Engine.attr("aria-hidden", "true")]),
				Html.span_s(session.map(|linked| linked.title), [Engine.class("session"), Engine.attr_s("title", session.map(|linked| linked.status))]),
				Html.span_s(row.field(|ticket| Str.join_with(ticket.assignees.map(|person| person.name), ", ")), [Engine.class("assignees")]),
			],
		)
	}

	## The pointer zone under a pointer, "" for none.
	zone_under : Engine.Pointer -> Str
	zone_under = |pointer|
		match pointer.at {
			In({ zone, .. }) => zone
			Outside => ""
		}

	## The first session working on a ticket: its title, status and dot, ""
	## for none.
	ticket_session : Model.State, Str -> { title : Str, status : Str, dot : Str }
	ticket_session = |state, ticket_id|
		match TicketDesk.links_shown(state.tickets).find_first(|link| link.ticket_id == ticket_id) {
			Ok(link) => {
				session = Model.session(state, link.session_id)
				{ title: session.title, status: Liton.status_text(session.status), dot: Liton.status_dot(session.status) }
			}
			Err(_) => { title: "", status: "", dot: "" }
		}

	## A session's status as its dot shows it.
	status_dot : Chat.Status -> Str
	status_dot = |status|
		match status {
			Running => "running"
			AwaitingPermission => "waiting"
			Failed(_) => "failed"
			Finished => "done"
			Idle => "idle"
		}

	## A Properties pane: the key, title, status, assignees and labels of the
	## ticket under the cursor, a link to where its source keeps it, and the
	## sessions working on it.
	properties : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	properties = |model, id| {
		ticket_id = id.map2(model.signal(), |pane_id, state| Model.ticket_of(state, pane_id))
		summary = ticket_id.map2(model.signal(), |shown_id, state| (TicketDesk.ticket_shown(state.tickets, shown_id) ?? TicketDesk.missing).summary)
		Engine.when(
			ticket_id.map(Str.is_empty),
			|| Html.p("Pick a ticket to see its properties.", "missing"),
			||
				Html.div(
					"ticket properties",
					[
						Liton.ticket_bar(model, summary),
						Html.p_s(summary.map(|listed| listed.title), [Engine.class("properties-title")]),
						Liton.ticket_fields(model, summary),
						Html.div("ticket-field ticket-labels", [Html.span_s(Engine.const("Labels"), [Engine.class("field-name")]), Html.span_s(summary.map(|listed| if (listed.labels.is_empty()) "None" else Str.join_with(listed.labels, " · ")), [Engine.class("labels")])]),
						Liton.ticket_sessions(model, summary),
					],
				),
		)
	}

	## Whether the session the focus shows can be linked to a ticket: one
	## that isn't starting nor linked to it already.
	linkable : Model.State, Str -> Bool
	linkable = |state, ticket_id| {
		session_id = Model.focused_session(state)
		!session_id.is_empty() and !Model.starting(state, session_id) and !TicketDesk.links_shown(state.tickets).contains({ session_id, ticket_id, inferred: Bool.False }) and !TicketDesk.links_shown(state.tickets).contains({ session_id, ticket_id, inferred: Bool.True })
	}

	## A status's badge, as its kind shows.
	kind_class : [Open, Started, Done, Canceled] -> Str
	kind_class = |kind|
		match kind {
			Open => "badge"
			Started => "badge started"
			Done => "badge done"
			Canceled => "badge canceled"
		}

	## Rows of a tree, Workspaces', Sessions', Files' or a review's threads: a
	## dot for each one's state (a workspace's is its most urgent session's),
	## its title, its branch or agent, its changes, its status, how long ago
	## it last changed, and +, on a
	## workspace's to start an agent there and on a project's to create a
	## workspace of it. A group folds, as a folder does, indented by its
	## depth; a workspace, a session or a file is focused, and a thread jumps
	## to its lines. With `Menus`, a project's, workspace's or session's row
	## has a ⋮ menu (`Model.row_menu`), which a right-click opens too. The
	## widgets share it, as one list of rows, each with
	## every part the stylesheet hides where it doesn't apply, to keep the
	## module small.
	tree : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, List(Model.Row)), [Menus, NoMenus] -> Elem(PaneCtx)
	tree = |model0, id, rows, menus|
		Html.ul(
			[Engine.class("tree"), Engine.attr("data-part", "list")],
			[
				Engine.each(
					rows.map(|drawn| Engine.Rows.distinct(drawn, |row| row.key)),
					|row| {
						model = model0.lift_row()
						kind = row.field(
							|shown|
								match shown.kind {
									Group => "group"
									Workspace => "workspace"
									Session => "session"
									Folder => "folder"
									File => "file"
									Thread => "thread"
								},
						)
						asked = row.key().map2(id.lift_row(), |key, pane_id| { pane_id, key })
						picks = model.update_by(asked, Model.pick_row)
						Html.li(
							[
								Engine.class_s(row.field(|shown| shown).map2(kind, |shown, name| "tree-row tree-${name}${if (shown.focused) " focused" else ""}${if (shown.folded) " folded" else ""}${if (shown.creatable) " creatable" else ""}${if (shown.pinned) " pinned" else ""}${if (menus == Menus and Liton.has_menu(shown)) " has-menu" else ""}")),
								Engine.attr_s("data-part", kind),
								Engine.attr_s("style", row.field(|shown| "--depth: ${shown.depth.to_str()}")),
							].concat(Liton.row_activates(picks)).concat(if (menus == Menus) [Engine.on_with("contextmenu", { prevent: Bool.True }, model.update_by(asked, |state, at| if (Model.row_menu(state, at.key).is_empty()) state else { ..state, menu: Model.row_menu_key(at) }))] else []),
							[
								Html.span_s(Engine.const(""), [Engine.class_s(row.field(|shown| "status-dot ${shown.dot}")), Engine.attr("aria-hidden", "true"), Engine.attr_s("title", row.field(|shown| shown.status))]),
								if (menus == Menus) Liton.row_title(model, asked, row.field(|shown| shown.title)) else Html.button_s(row.field(|shown| shown.title), [Engine.class("row-title")], picks),
								Html.span_s(row.field(|shown| shown.detail), [Engine.class("branch")]),
								Liton.host_badge(model.signal(), row.field(|shown| shown.host)),
								Html.span_s(row.field(|shown| shown.counts.members), [Engine.class("counts")]),
								Html.span_s(row.field(|shown| shown.counts.added), [Engine.class("added")]),
								Html.span_s(row.field(|shown| shown.counts.removed), [Engine.class("removed")]),
								Html.span_s(row.field(|shown| shown.status), [Engine.class_s(row.field(|shown| "status-word ${shown.dot}")), Engine.test_id("row-status")]),
								Html.span_s(row.field(|shown| shown.age), [Engine.class("age"), Engine.test_id("row-age")]),
								Html.span_s(row.field(|shown| shown.second_line), [Engine.class("second-line")]),
								Liton.icon_button(row.field(|shown| if (shown.kind == Group) "New workspace in ${shown.title}" else if (shown.kind == Session) "New agent beside ${shown.title}" else "New agent in ${shown.title}"), "icon new-agent", model.update_by(asked, Model.open_form)),
							].concat(if (menus == Menus) [Liton.row_menu(model, asked, row.field(|shown| shown.title))] else []),
						)
					},
				),
			],
		)

	## What the main area says while no workspace is picked: on a first run,
	## that projects come from the daemon's providers, with what is connected
	## a click away; else to pick a workspace or create one.
	welcome : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	welcome = |model|
		Engine.when(
			model.signal().map(|state| state.workspaces.projects.is_empty()),
			||
				Liton.empty_state(
					Engine.const("No projects yet"),
					"liton shows the projects of the providers its daemon connects. Start the daemon with PASEO_PASSWORD set to connect Paseo, or LITON_PROVIDERS for other providers, and their projects and workspaces appear here.",
					[Html.button("See what's connected", [Engine.class("empty-action")], model.update(|state| Model.add_pane(state, "capabilities")))],
				),
			||
				Liton.empty_state(
					Engine.const("Pick a workspace"),
					"Its agents show here as tabs, its changes and files beside them.",
					[Html.button("Create a workspace", [Engine.class("empty-action")], model.update(Model.new_workspace))],
				),
		)

	## An empty state: what is missing, why, and the actions that fill it.
	empty_state : Signal(ctx, Str), Str, List(Elem(ctx)) -> Elem(ctx)
	empty_state = |title, text, actions|
		Html.div_attrs(
			[Engine.class("empty-state"), Engine.test_id("empty-state")],
			[
				Html.p_s(title, [Engine.class("empty-title")]),
				Html.p(text, "empty-text"),
				Html.div("empty-actions", actions),
			],
		)

	## A Workspaces pane's rows over its list where it lists sessions as
	## tabs, as Paseo's navigator has them: New workspace, and Search, which
	## opens the palette, History, which opens the sessions' history, and
	## Schedules, while the daemon offers them.
	nav_rows : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, { pane : Model.Pane, state : Model.State }) -> Elem(PaneCtx)
	nav_rows = |model, id, shown|
		Engine.when(
			shown.map(|{ pane, .. }| Model.option(pane, "sessions") == "Tabs"),
			||
				Html.div(
					"nav-rows",
					[
						Html.button("New workspace", [Engine.class("nav-row nav-new-workspace"), Engine.test_id("nav-new-workspace")], model.update_by(id, |state, pane_id| Model.open_form(state, { pane_id, key: "" }))),
						Html.button_s(model.signal().map(|state| "Search ${Keymap.text_of(state.operating_system, Keymap.defaults, "palette")}"), [Engine.class("nav-row nav-search"), Html.aria_label_s(Engine.const("Search"))], model.update(Commands.open_palette)),
						Html.button("History", [Engine.class("nav-row nav-history"), Engine.test_id("nav-history")], model.update(|state| Model.open_part(state, "history"))),
						Engine.when(model.signal().map(|state| state.capabilities.contains(Capability.schedules_v1)), || Html.button("Schedules", [Engine.class("nav-row nav-schedules"), Engine.test_id("nav-schedules")], model.update(|state| Model.open_part(state, "schedules"))), || Engine.text("")),
					],
				),
			|| Engine.text(""),
		)

	## A row's title, which picks it, or while it is being renamed, a field
	## of its name, which Enter saves and Escape leaves.
	row_title : State(ctx, Model.State), Signal(ctx, { pane_id : Str, key : Str }), Signal(ctx, Str) -> Elem(ctx)
	row_title = |model, asked, title|
		Engine.when(
			asked.map2(model.signal(), |at, state| state.renaming.pane == at.pane_id and state.renaming.key == at.key),
			|| Html.form("Rename", [Engine.class("rename-form"), Engine.on("submit", model.update(Model.rename_row)), Engine.on_click(model.update(|state| state))], [Html.text_input(Engine.const("New name"), "text", model.signal().map(|state| state.renaming.text), [Engine.ref("rename"), Engine.class("rename")], model.set_value(|state, text| { ..state, renaming: { ..state.renaming, text } }))]),
			|| Html.button_s(title, [Engine.class("row-title")], model.update_by(asked, Model.pick_row)),
		)

	## Whether a row has a ⋮ menu: a project's, a workspace's, or a session's
	## not still starting.
	has_menu : Model.Row -> Bool
	has_menu = |row| row.kind == Workspace or (row.kind == Session and row.dot != "starting") or (row.kind == Group and row.creatable)

	## A row's ⋮ and, while open, its menu (`Model.row_menu`), each of whose
	## actions closes it.
	row_menu : State(ctx, Model.State), Signal(ctx, { pane_id : Str, key : Str }), Signal(ctx, Str) -> Elem(ctx)
	row_menu = |model, asked, title|
		Menu.menu(
			model,
			asked.map(Model.row_menu_key),
			"row-menu",
			[Engine.class("icon menu-toggle row-menu-toggle"), Html.aria_label_s(title.map(|name| "${name} menu")), Engine.attr_s("title", title.map(|name| "${name} menu"))],
			"",
			[],
			[
				Engine.each(
					asked.map2(model.signal(), |at, state| Model.row_menu(state, at.key)).map(|drawn| Engine.Rows.distinct(drawn, |item| item.label)),
					|item| Menu.item(item.field(|shown| Liton.row_action_icon(shown)), item.field(|shown| shown.label), model.lift_row().update_by(item.field(|shown| shown.action).map2(asked.lift_row(), |action, { pane_id, key }| { pane_id, key, action }), Model.row_act)),
				),
			],
		)

	## The icon of a row's ⋮ menu's item (style.css's `.item-*`).
	row_action_icon : { label : Str, action : Model.RowAction } -> Str
	row_action_icon = |item|
		match item.action {
			NewWorkspace => "new-workspace"
			NewAgent => "new-agent"
			Stop => "stop"
			MarkRead => "read"
			MarkUnread => "unread"
			Rename => "rename"
			Pin => if (item.label == "Unpin") "unpin" else "pin"
			CopyId => "copy"
			Archive => "archive"
			Heartbeat => "heartbeat"
			Reconnect => "reconnect"
		}

	## A Workspaces pane's form, while open in it: an agent to start in a
	## workspace, of a kind its provider offers, with a model, a mode and a
	## thinking level, picked of those it offers, and a first prompt; or a workspace to create of a project, a worktree on a new
	## branch or a checkout. Either shows starting at once. Both are one
	## form, whose class shows the fields of the one open, to keep the
	## module small.
	create_form : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	create_form = |model, id| {
		form = id.map2(model.signal(), |pane_id, state| if (state.form.pane == pane_id) state.form else Model.closed_form)
		set = |change| model.set_value(|state, text| { ..state, form: change(state.form, text) })
		field = |name, part, placeholder, value, change| Html.text_input(Engine.const(name), "text", form.map(value), [Engine.attr("placeholder", placeholder), Engine.class(part)], set(change))
		# What the agent picked offers: a drop-down of each, its first
		# option its default, while it offers any.
		offered = form.map2(model.signal(), |shown, state| Model.form_choices(state, shown))
		default_option = |said| Engine.element("option", [Engine.prop(Engine.Prop.value, "")], [Engine.text_s(said)])
		picker = |name, value, listed, default_label, change|
			Engine.when(
				offered.map(|offers| !listed(offers).is_empty()),
				|| Dropdown.select(Engine.const(name), form.map(value), [Engine.class("agent-field")], [default_option(offered.map(default_label))].concat(Liton.choices(offered.map(listed))), set(change)),
				|| Engine.text(""),
			)
		Engine.when(
			form.map(|shown| shown.kind != Closed),
			||
				Html.form(
					"New agent or workspace",
					[Engine.class_s(form.map(|shown| if (shown.kind == Agent) "create-form for-agent" else "create-form for-workspace")), Engine.on("submit", model.update(Model.submit_form))],
					[
						Html.p_s(form.map2(model.signal(), |shown, state| if (shown.kind == Agent) "New agent in ${state.workspaces.workspaces.find_first(|listed| listed.id == shown.place).map_ok(|listed| listed.name) ?? shown.place}" else "New workspace"), [Engine.class("create-title")]),
						Dropdown.select(Engine.const("Agent"), form.map(|shown| shown.agent), [Engine.class("agent-field")], Liton.choices(form.map2(model.signal(), |shown, state| Model.agent_kinds(state, shown.place).map(|agent| { value: agent, label: agent }))), set(Model.pick_agent)),
						Engine.when(
							offered.map(|offers| offers.models.is_empty()),
							|| field("Model", "agent-field", "Model (optional)", |shown| shown.model, |shown, text| { ..shown, model: text }),
							|| Dropdown.select(Engine.const("Model"), form.map(|shown| shown.model), [Engine.class("agent-field")], [default_option(offered.map(|offers| offers.defaults.model))].concat(Liton.choices(offered.map(|offers| offers.models))), model.set_value(|state, text| { ..state, form: Model.pick_model(state, state.form, text) })),
						),
						picker("Mode", |shown| shown.mode, |offers| offers.modes, |offers| offers.defaults.mode, |shown, text| { ..shown, mode: text }),
						picker("Thinking", |shown| shown.thinking, |offers| offers.levels, |offers| offers.defaults.thinking, |shown, text| { ..shown, thinking: text }),
						field("First prompt", "agent-field", "First prompt (optional)", |shown| shown.prompt, |shown, text| { ..shown, prompt: text }),
						Dropdown.select(Engine.const("Project"), form.map(|shown| shown.place), [Engine.class("workspace-field")], Liton.choices(model.signal().map(|state| state.workspaces.projects.map(|project| { value: project.id, label: project.name }))), set(|shown, text| { ..shown, place: text })),
						Dropdown.select(Engine.const("Kind"), form.map(|shown| if (shown.worktree) "Worktree" else "Checkout"), [Engine.class("workspace-field")], [Dropdown.option("Worktree", "Worktree on a new branch"), Dropdown.option("Checkout", "Checkout of the project")], set(|shown, text| { ..shown, worktree: text == "Worktree" })),
						field("Branch", "workspace-field", "Branch (optional)", |shown| shown.branch, |shown, text| { ..shown, branch: text }),
						Html.p_s(form.map(|shown| shown.failed), [Engine.class("create-failed"), Engine.test_id("create-failed")]),
						Html.div(
							"create-actions",
							[
								Html.submit_button("Start", [Engine.class("agent-field")]),
								Html.submit_button("Create", [Engine.class("workspace-field")]),
								Html.button("Cancel", [], model.update(|state| { ..state, form: Model.closed_form })),
							],
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## A drop-down's options, each a value and what it says, as twelve
	## options, those left over hidden: of more, only the first twelve show.

	## What a ticket of liton's own says of the hosts' tickets triaged into
	## it, as `Reported as box/FB-1, box/FB-4`, "" for none.
	reported_as : List(Str) -> Str
	reported_as = |keys| if (keys.is_empty()) "" else "Reported as ${Str.join_with(keys, ", ")}"

	## Twelve elements cost the module far less than a list of them would.
	choices : Signal(ctx, List({ value : Str, label : Str })) -> List(Elem(ctx))
	choices = |listed| {
		slot = |index| {
			choice = listed.map(|shown| shown.get(index) ?? { value: "", label: "" })
			Engine.element("option", [Engine.prop_s(Engine.Prop.value, choice.map(|shown| shown.value)), Html.boolean("hidden", choice.map(|shown| shown.value.is_empty()))], [Engine.text_s(choice.map(|shown| shown.label))])
		}
		[0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11].map(slot)
	}

	## A chat pane: its session's summary, its timeline, a permission it
	## asks for, and the composer.
	chat : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str), Signal(PaneCtx, { pane : Model.Pane, state : Model.State }) -> Elem(PaneCtx)
	chat = |model0, typed, id, shown| {
		pending = id.map2(model0.signal(), |pane_id, state| Model.pending(state, pane_id))
		chip = shown.map(|{ pane, state }| Liton.model_chip(Model.session(state, Model.session_of(state, pane))))
		Html.div(
			"chat",
			Conversation.timeline(
				model0,
				id,
				{ class: "timeline", part: "timeline", jump: "Jump to latest", earlier: shown.map(|{ pane, state }| Model.has_earlier(state, pane)), loading: shown.map(|{ pane, state }| Model.loading(state, Model.session_of(state, pane))) },
				[
					Engine.each(
						shown.map(|{ pane, state }| Model.chat_entries(state, pane)).map(|drawn| Engine.Rows.distinct(drawn, |entry| entry.fold.map_ok(|fold| fold.key) ?? entry.sequence.to_str())),
						|row|
							Html.li(
								[Engine.class_s(row.field(|entry| if (entry.fold.is_ok()) "entry fold" else Liton.entry_class(entry.event))), Engine.attr("data-part", "bubble")],
								[
									Engine.switch(
										row.field(|entry| if (entry.fold.is_ok()) Fold else if (entry.card.is_ok()) Card else if (Liton.message(entry.event).is_ok()) Message else Plain),
										[Fold, Card, Message, Plain],
										|kind|
											match kind {
												Fold => Liton.fold_line(model0.lift_row(), id.lift_row(), row.field(|entry| entry.fold ?? { key: "", summary: "", state: Done, open: Bool.False }))
												Card => Liton.tool_card(row.field(|entry| entry.card ?? { tool: "", input: "", state: Running, output: "", folded: "" }), shown.lift_row().map(|{ pane, .. }| Model.option(pane, "collapse") == "Full"))
												Message => Liton.markdown(model0.lift_row(), row.key().map2(id.lift_row(), |sequence, pane_id| "${pane_id}/${sequence}"), row.field(|entry| Markdown.blocks(Liton.message(entry.event) ?? "")))
												Plain => Html.pre_s(row.field(|entry| Liton.describe(entry.event)), [])
											},
									),
									Liton.sent_files(row.field(|entry| Liton.files_of(entry.event))),
									Liton.linked_files(row.field(|entry| entry.event).map2(shown.lift_row(), |event, { pane, state }| Model.linked_files(state, Model.session_of(state, pane), event))),
								],
							),
					),
					Engine.each(
						shown.map(|{ pane, state }| Model.unconfirmed(state, Model.session_of(state, pane))).map(|drawn| Engine.Rows.distinct(drawn, |sent| sent.serial.to_str())),
						|row|
							Html.li(
								[Engine.class_s(row.field(|sent| Liton.sent_class(sent))), Engine.attr("data-part", "bubble")],
								[
									Html.pre_s(row.field(|sent| Liton.sent_text(sent.request)), []),
									Html.span_s(row.field(|sent| Liton.sent_attachments(sent.request)), [Engine.class("sent-attachments"), Engine.test_id("sent-attachments")]),
									Conversation.sent_state({ status: row.field(|sent| Liton.sent_status(sent)), failed: row.field(|sent| !sent.failed.is_empty()), test_id: "sent-status" }, [{ label: "Retry", handler: model0.lift_row().update_by(row.key(), Model.retry) }]),
								],
							),
					),
					# While the agent works on a turn: a loader and for how long.
					Engine.when(
						shown.map(|{ pane, state }| Model.working(state, pane).is_ok()),
						|| Html.li([Engine.class("entry working"), Engine.attr("role", "status"), Html.aria_label("Working")], [Html.span_s(Engine.const(""), [Engine.class("loader"), Engine.attr("aria-hidden", "true")]), Html.span_s(shown.map(|{ pane, state }| Model.working(state, pane) ?? ""), [Engine.class("elapsed"), Engine.test_id("working")])]),
						|| Engine.text(""),
					),
					# While the daemon fetches what is newer than it kept.
					Engine.when(
						shown.map(|{ pane, state }| Model.refreshing_timeline(state, Model.session_of(state, pane))),
						|| Html.li([Engine.class("entry refreshing")], [Spinner.spinner("Refreshing", Inline)]),
						|| Engine.text(""),
					),
				],
			).concat([
				Engine.when(
					pending.map(|waiting| waiting.is_ok()),
					|| Liton.permission_card(model0, id.map(|pane_id| "${pane_id}/permission"), pending.map(|waiting| waiting ?? Liton.no_permission), Engine.const("")),
					|| Engine.text(""),
				),
				# Near or past a limit, it says so, and past one offers a way on.
				Liton.limit_bar(model0, id),
				# An archived session's chat reads only, with Unarchive.
				Engine.when(
					shown.map(|{ pane, state }| Model.archived_at(state, Model.session_of(state, pane)).is_ok()),
					|| Liton.archived_bar(model0, shown.map(|{ pane, state }| Model.session_of(state, pane))),
					||
						Conversation.composer(
							model0,
							typed,
							id,
							{ form: "Send a message", name: "Message", placeholder: shown.map(|{ pane, state }| if (Model.busy(Model.session(state, Model.session_of(state, pane)).status)) "Steer: add to the turn it is working on" else "Message the agent"), send: Microphone.send(Chat), completions: |_, _, _| [], shift_tab: Runs(Model.cycle_mode) },
							[
								Liton.attachments(model0, id),
								Html.div(
									"composer-chips",
									[
										Liton.setting_chip(model0, id, Mode, "Mode", Html.span_s(Engine.const(""), [Engine.class("model-chip")])),
										Liton.setting_chip(model0, id, Model, "Model", Html.span_s(chip.map(|named| named.name), [Engine.class("model-chip"), Engine.attr_s("title", chip.map(|named| named.title)), Engine.test_id("model-chip")])),
										Liton.setting_chip(model0, id, Thinking, "Thinking", Html.span_s(Engine.const(""), [Engine.class("model-chip")])),
									],
								),
								Liton.attach_button(id),
								Liton.context_meter(model0, id),
								Microphone.controls(model0, typed, id, Chat),
								# One round button: Send, or Stop while the agent works and
								# nothing is typed, then a ring until it stops.
								Engine.switch(
									shown.map2(typed.signal(), |{ pane, state }, kept| Liton.composer_action(state, pane, Conversation.draft(state, kept, pane.id))),
									[Send, Stop, Stopping],
									|action|
										match action {
											Send => Conversation.send_button("Send")
											Stop => Html.icon_button("", Engine.const("Stop"), [Engine.class("send stop")], model0.update_by(id, Model.stop))
											Stopping => Html.span_s(Engine.const("Stopping…"), [Engine.class("send stopping"), Engine.attr("role", "status"), Engine.test_id("stop-status")])
										},
								),
							],
						),
				),
			]).prepend(Summary.view(model0, id)).prepend(Liton.session_overview(model0, id, shown)),
		)
	}

	## A Schedules pane: New schedule, the editor while open, and a row for
	## each schedule with its status, cadence in words, target and next run;
	## a row opened shows Pause or Resume, Run now, Edit and Delete, each
	## shown at once, and its runs, each opening its session.
	schedules : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	schedules = |model| {
		desk = model.signal().map(|state| state.schedules)
		Html.div(
			"schedules",
			[
				Html.div("schedules-bar", [Html.button("New schedule", [Engine.class("schedules-new")], model.update(|state| Model.new_schedule(state, Err(Missing))))]),
				Engine.when(desk.map(|shown| shown.editor.open), || Liton.schedule_editor(model), || Engine.text("")),
				Html.ul(
					[Engine.class("schedule-list"), Engine.attr("data-part", "list")],
					[
						Engine.each(
							desk.map(ScheduleDesk.shown).map(|drawn| Engine.Rows.distinct(drawn, |schedule| schedule.id)),
							|row| {
								state = model.signal().lift_row()
								schedule_id = row.key()
								opened = schedule_id.map2(state, |id, shown| shown.schedules.opened == id)
								pending = schedule_id.map2(state, |id, shown| ScheduleDesk.pending(shown.schedules, id))
								act = |change| model.lift_row().update_by(schedule_id, change)
								Html.li(
									[Engine.class_s(opened.map(|open| if (open) "schedule-row opened" else "schedule-row")), Engine.attr("data-part", "schedule")],
									[
										Engine.element(
											"button",
											[Engine.attr("type", "button"), Engine.class("schedule-title"), Engine.attr_s("aria-expanded", opened.map(|open| if (open) "true" else "false")), Engine.on_click(act(Model.open_schedule))],
											[Engine.text_s(row.field(|schedule| if (schedule.name.is_empty()) schedule.prompt.split_on("\n").first() ?? schedule.prompt else schedule.name))],
										),
										Html.div(
											"schedule-meta",
											[
												Html.span_s(row.field(|schedule| Liton.schedule_status(schedule.status)), [Engine.class_s(row.field(|schedule| "schedule-status ${Liton.schedule_status(schedule.status).with_ascii_lowercased()}")), Engine.test_id("schedule-status")]),
												Html.span_s(row.field(|schedule| ScheduleDesk.cadence_text(schedule.cadence)), [Engine.class("cadence")]),
												Html.span_s(row.field(|schedule| schedule.target).map2(state, |target, shown| Liton.target_text(shown, target)), [Engine.class("target")]),
												Html.span_s(row.field(|schedule| schedule.next_run).map2(state, |next, shown| next.map_ok(|at| "next ${Model.until(shown, at)}") ?? ""), [Engine.class("next-run")]),
												Html.span_s(pending, [Engine.class("schedule-pending"), Engine.attr("role", "status"), Engine.test_id("schedule-pending")]),
											],
										),
										Engine.when(
											opened,
											||
												Html.div(
													"schedule-detail",
													[
														Html.p_s(row.field(|schedule| schedule.prompt), [Engine.class("schedule-prompt")]),
														Html.div(
															"schedule-actions",
															[
																Engine.when(
																	row.field(|schedule| schedule.status == Paused),
																	|| Html.button("Resume", [], act(|shown, id| Model.ask_schedules(shown, Resume({ schedule_id: id })))),
																	|| Html.button("Pause", [], act(|shown, id| Model.ask_schedules(shown, Pause({ schedule_id: id })))),
																),
																Html.button("Run now", [], act(|shown, id| Model.ask_schedules(shown, RunOnce({ schedule_id: id })))),
																Html.button("Edit", [], act(Model.edit_schedule)),
																Html.button("Delete", [Engine.class("danger")], act(|shown, id| Model.ask_schedules(shown, Delete({ schedule_id: id })))),
															],
														),
														Liton.schedule_runs(model.lift_row(), schedule_id),
													],
												),
											|| Engine.text(""),
										),
									],
								)
							},
						),
					],
				),
				Html.p_s(desk.map(|shown| if (ScheduleDesk.shown(shown).is_empty()) "No schedules yet." else ""), [Engine.class("schedules-empty")]),
			],
		)
	}

	## A schedule's status as a row says it.
	schedule_status : [Active, Paused, Completed] -> Str
	schedule_status = |status|
		match status {
			Active => "Active"
			Paused => "Paused"
			Completed => "Completed"
		}

	## Whom a schedule prompts: its session, or a new agent and where.
	target_text : Model.State, [Session(Str), NewSession({ place : [Workspace(Str), Directory(Str)], agent : Str, model : Try(Str, [Missing]), mode : Try(Str, [Missing]), thinking : Try(Str, [Missing]), isolation : [Local, Worktree], archive_on_finish : Bool })] -> Str
	target_text = |state, target|
		match target {
			Session(session_id) => "Heartbeat: ${Model.session(state, session_id).title}"
			NewSession({ place, agent, .. }) => {
				placed_in = match place {
					Workspace(workspace_id) => state.workspaces.workspaces.find_first(|listed| listed.id == workspace_id).map_ok(|listed| listed.name) ?? workspace_id
					Directory(directory) => directory.split_on("/").last() ?? directory
				}
				"New ${agent} in ${placed_in}"
			}
		}

	## The runs of a schedule opened, the latest first, each with when it
	## ran, how it went and what it said; one that prompted a session opens
	## it.
	schedule_runs : State(ctx, Model.State), Signal(ctx, Str) -> Elem(ctx)
	schedule_runs = |model, schedule_id|
		Html.ul(
			[Engine.class("schedule-runs"), Engine.attr("data-part", "runs"), Html.aria_label("Runs")],
			[
				Engine.each(
					schedule_id.map2(model.signal(), |id, state| ScheduleDesk.runs_of(state.schedules, id)).map(|drawn| Engine.Rows.distinct(drawn, |run| run.id)),
					|row| {
						state = model.signal().lift_row()
						opens = model.lift_row().update_by(row.field(|run| run.session_id ?? ""), |shown, session_id| if (session_id.is_empty()) shown else Model.open(shown, Session(session_id)))
						Html.li(
							[Engine.class_s(row.field(|run| if (run.status == Failed) "schedule-run failed" else "schedule-run"))],
							[
								Engine.element(
									"button",
									[Engine.attr("type", "button"), Engine.class("run-open"), Html.boolean("disabled", row.field(|run| run.session_id.is_err())), Engine.on_click(opens)],
									[
										Html.span_s(row.field(|run| run.started).map2(state, |started, shown| Model.ago_said(shown, started)), [Engine.class("run-when")]),
										Html.span_s(row.field(|run| if (run.status == Running) "Running" else if (run.status == Failed) "Failed" else "Done"), [Engine.class("run-status")]),
										Html.span_s(row.field(|run| (run.error ?? (run.output ?? "")).split_on("\n").first() ?? ""), [Engine.class("run-said")]),
									],
								),
							],
						)
					},
				),
				Engine.when(
					schedule_id.map2(model.signal(), |id, state| ScheduleDesk.runs_known(state.schedules, id) and ScheduleDesk.runs_of(state.schedules, id).is_empty()),
					|| Html.li([Engine.class("schedule-run none")], [Engine.text("No runs yet.")]),
					|| Engine.text(""),
				),
			],
		)

	## The schedule editor: its name and prompt, a cadence preset or a cron
	## expression with its time zone, and its target, the session it was
	## opened for (a heartbeat) or a new agent with the place, agent, model,
	## mode and thinking pickers a new agent's form has.
	schedule_editor : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	schedule_editor = |model| {
		editor = model.signal().map(|state| state.schedules.editor)
		set = |change| model.set_value(|state, text| Model.with_editor(state, |shown| change(shown, text)))
		field = |name, part, placeholder, value, change| Html.text_input(Engine.const(name), "text", editor.map(value), [Engine.attr("placeholder", placeholder), Engine.class(part)], set(change))
		offered = model.signal().map(Model.editor_choices)
		default_option = |said| Engine.element("option", [Engine.prop(Engine.Prop.value, "")], [Engine.text_s(said)])
		picker = |name, value, listed, default_label, change|
			Engine.when(
				offered.map(|offers| !listed(offers).is_empty()),
				|| Dropdown.select(Engine.const(name), editor.map(value), [], [default_option(offered.map(default_label))].concat(Liton.choices(offered.map(listed))), set(change)),
				|| Engine.text(""),
			)
		Html.form(
			"Schedule",
			[Engine.class("schedule-editor"), Engine.attr("data-part", "editor"), Engine.on("submit", model.update(Model.save_schedule))],
			[
				Html.p_s(editor.map(|shown| if (shown.schedule_id.is_empty()) "New schedule" else "Edit schedule"), [Engine.class("create-title")]),
				field("Name", "schedule-name", "Name (optional)", |shown| shown.name, |shown, text| { ..shown, name: text }),
				Html.textarea(Engine.const("Prompt"), editor.map(|shown| shown.prompt), [Engine.attr("placeholder", "The prompt it sends"), Engine.class("schedule-prompt-field")], set(|shown, text| { ..shown, prompt: text })),
				Dropdown.select(Engine.const("Cadence"), editor.map(|shown| shown.cadence), [], ScheduleDesk.presets.map(|preset| Dropdown.option(preset.key, preset.label)).append(Dropdown.option("cron", "Cron expression…")), set(|shown, text| { ..shown, cadence: text })),
				Engine.when(
					editor.map(|shown| shown.cadence == "cron"),
					|| Html.div("schedule-cron", [field("Cron expression", "cron", "0 9 * * *", |shown| shown.expression, |shown, text| { ..shown, expression: text }), field("Time zone", "timezone", "UTC", |shown| shown.timezone, |shown, text| { ..shown, timezone: text })]),
					|| Engine.text(""),
				),
				Dropdown.select(
					Engine.const("Target"),
					editor.map(|shown| if (shown.heartbeat) "heartbeat" else "new"),
					[],
					[Dropdown.option("new", "A new agent each run")].concat([Engine.element("option", [Engine.prop(Engine.Prop.value, "heartbeat"), Html.boolean("hidden", editor.map(|shown| shown.session_id.is_empty()))], [Engine.text_s(editor.map2(model.signal(), |shown, state| "This session (heartbeat): ${Model.session(state, shown.session_id).title}"))])]),
					set(|shown, text| { ..shown, heartbeat: text == "heartbeat" and !shown.session_id.is_empty() }),
				),
				Engine.when(
					editor.map(|shown| !shown.heartbeat),
					||
						Html.div(
							"schedule-agent",
							[
								Dropdown.select(Engine.const("Workspace"), editor.map(|shown| shown.place), [], Liton.choices(model.signal().map(|state| state.workspaces.workspaces.map(|listed| { value: listed.id, label: listed.name }))), model.set_value(|state, text| Model.with_editor(state, |shown| { ..shown, place: text, agent: if (Model.agent_kinds(state, text).contains(shown.agent)) shown.agent else Model.agent_kinds(state, text).first() ?? "" }))),
								Dropdown.select(Engine.const("Agent"), editor.map(|shown| shown.agent), [], Liton.choices(editor.map2(model.signal(), |shown, state| Model.agent_kinds(state, shown.place).map(|agent| { value: agent, label: agent }))), set(|shown, text| if (text == shown.agent) shown else { ..shown, agent: text, model: "", mode: "", thinking: "" })),
								picker("Model", |shown| shown.model, |offers| offers.models, |offers| offers.defaults.model, |shown, text| { ..shown, model: text }),
								picker("Mode", |shown| shown.mode, |offers| offers.modes, |offers| offers.defaults.mode, |shown, text| { ..shown, mode: text }),
								picker("Thinking", |shown| shown.thinking, |offers| offers.levels, |offers| offers.defaults.thinking, |shown, text| { ..shown, thinking: text }),
								Engine.element("label", [Engine.class("toggle")], [Html.checkbox(Engine.const("In a worktree of its own"), editor.map(|shown| shown.worktree), [], model.set_value(|state, checked| Model.with_editor(state, |shown| { ..shown, worktree: checked }))), Engine.text("In a worktree of its own")]),
								Engine.element("label", [Engine.class("toggle")], [Html.checkbox(Engine.const("Archive when done"), editor.map(|shown| shown.archive_on_finish), [], model.set_value(|state, checked| Model.with_editor(state, |shown| { ..shown, archive_on_finish: checked }))), Engine.text("Archive when done")]),
							],
						),
					|| Engine.text(""),
				),
				Html.p_s(editor.map(|shown| shown.failed), [Engine.class("create-failed"), Engine.test_id("schedule-failed")]),
				Html.div(
					"create-actions",
					[
						Html.submit_button("Save", []),
						Html.button("Cancel", [], model.update(|state| Model.with_editor(state, |_| ScheduleDesk.closed))),
					],
				),
			],
		)
	}

	## In place of an archived session's composer: when it was archived, and
	## Unarchive, which lists it again, unarchiving until it is.
	archived_bar : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	archived_bar = |model, session_id|
		Html.div_attrs(
			[Engine.class("archived-bar"), Engine.attr("data-part", "composer")],
			[
				Html.span_s(session_id.map2(model.signal(), |id, state| "Archived ${Model.archived_at(state, id).map_ok(|at| Model.ago_said(state, at)) ?? ""}"), [Engine.class("archived-when"), Engine.test_id("archived-when")]),
				Engine.when(
					session_id.map2(model.signal(), |id, state| Model.unarchiving(state, id)),
					|| Html.span_s(Engine.const("Unarchiving…"), [Engine.class("unarchive pending"), Engine.attr("role", "status"), Engine.test_id("unarchive-status")]),
					|| Html.button("Unarchive", [Engine.class("unarchive")], model.update_by(session_id, Model.unarchive)),
				),
			],
		)

	## A History pane: a search over every session the providers keep,
	## archived ones too, and a row for each found, the latest first, that
	## opens its chat; then more, while there are.
	history : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	history = |model|
		Html.div(
			"history",
			[
				Html.div_attrs(
					[Engine.class("history-search"), Engine.attr("data-part", "search")],
					[Html.text_input(Engine.const("Search history"), "search", model.signal().map(|state| state.history.search), [Engine.attr("placeholder", "Search history")], model.set_value(|state, text| { ..state, history: History.searched(state.history, text) }))],
				),
				Html.ul(
					[Engine.class("history-list"), Engine.attr("data-part", "list")],
					[
						Engine.each(
							model.signal().map(Model.history_rows).map(|drawn| Engine.Rows.distinct(drawn, |row| row.id)),
							|row| {
								opens = model.lift_row().update_by(row.key(), |state, session_id| Model.open(state, Session(session_id)))
								Html.li(
									[Engine.class_s(row.field(|shown| if (shown.focused) "history-row focused" else "history-row")), Engine.attr("data-part", "session")].concat(Liton.row_activates(opens)),
									[
										Engine.element("button", [Engine.attr("type", "button"), Engine.class("history-title"), Engine.on_click(opens)], [Engine.text_s(row.field(|shown| shown.title))]),
										Html.div(
											"history-meta",
											[
												Html.span_s(row.field(|shown| shown.project), [Engine.class("project")]),
												Html.span_s(row.field(|shown| shown.agent), [Engine.class("agent")]),
												Html.span_s(row.field(|shown| if (shown.archived.is_empty()) "" else "Archived ${shown.archived}"), [Engine.class("archived"), Engine.test_id("history-archived")]),
											],
										),
									],
								)
							},
						),
					],
				),
				Spinner.or_text(model.signal().map(|state| if (History.loading(state.history)) Loading else Said(if (!state.history.failed.is_empty()) state.history.failed else if (state.history.sessions.is_empty()) "No sessions match." else "")), Pane, [Engine.class("history-empty")]),
				Engine.when(model.signal().map(|state| state.history.next.is_ok() and !History.loading(state.history)), || Html.button("Show more", [Engine.class("history-more")], model.update(|state| { ..state, history: History.more(state.history) })), || Engine.text("")),
			],
		)

	## Over a chat pane showing only the latest (its option `show`), the
	## session's status, where it works and how long it has worked or since
	## it was active; Show the whole chat, Snooze, Pin its workspace and
	## Rename, over its summary (`Summary.view`). A pane that shows the
	## whole chat after showing the latest has Show the latest only.
	session_overview : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, { pane : Model.Pane, state : Model.State }) -> Elem(PaneCtx)
	session_overview = |model, id, shown| {
		session = shown.map(|{ pane, state }| Model.session(state, Model.session_of(state, pane)))
		agent = shown.map(|{ pane, state }| Liton.agent_of(state, pane))
		show = |value| model.update_by(id, |state, pane_id| Model.with_snapshot_text(Model.set_option(state, pane_id, "show", value)))
		workspace = session.map2(model.signal(), |listed, state| if (state.capabilities.contains(Capability.workspaces_v1)) Model.row_workspace(state, listed.id) else Err(NotFound))
		icon = |name, class, handler| Liton.icon_button(Engine.const(name), "icon ${class}", handler)
		Engine.switch(
			shown.map(|{ pane, state }| if (Model.session_of(state, pane).is_empty()) NoSession else if (Model.option(pane, "show") == "Latest") Latest else if (pane.options.any(|set| set.key == "show")) Whole else NoSession),
			[Latest, Whole, NoSession],
			|showing|
				match showing {
					Latest =>
						Html.div_attrs(
							[Engine.class("session-overview"), Engine.attr("data-part", "overview")],
							[
								Html.div(
									"overview-line",
									[
										Html.span_s(agent.map(|told| told.status), [Engine.class_s(agent.map(|told| "status-word ${told.dot}")), Engine.test_id("overview-status")]),
										Html.span_s(agent.map(|told| told.place), [Engine.class("overview-place")]),
										Html.span_s(shown.map(|{ pane, state }| Liton.activity_text(state, pane)), [Engine.class("overview-activity"), Engine.test_id("overview-activity")]),
									],
								),
								Html.div(
									"overview-actions",
									[
										icon("Show the whole chat", "expand", show("Whole chat")),
										Engine.when(
											session.map2(model.signal(), |listed, state| state.attention.any(|item| item.session_id == listed.id)),
											|| icon("Snooze", "snooze", model.update_by(session, |state, listed| Model.set_aside(state, listed.id, Snoozed(Model.inbox_snooze_minutes(state))))),
											|| Engine.text(""),
										),
										Engine.when(
											workspace.map(|found| found.is_ok()),
											|| Liton.icon_button(workspace.map(|found| if (found.map_ok(|listed| listed.pinned) ?? Bool.False) "Unpin its workspace" else "Pin its workspace"), "icon pin", model.update_by(workspace, |state, found| found.map_ok(|listed| Model.edit(state, Workspaces(Pin({ workspace_id: listed.id, pinned: !listed.pinned })))) ?? state)),
											|| Engine.text(""),
										),
										Engine.when(
											model.signal().map(|state| state.capabilities.contains(Capability.chat_v1)),
											|| icon("Rename", "rename", model.update_by(id.map2(session, |pane_id, listed| { pane_id, key: listed.id }), |state, { pane_id, key }| Model.row_act(state, { pane_id, key, action: Rename }))),
											|| Engine.text(""),
										),
									],
								),
								Engine.when(
									id.map2(model.signal(), |pane_id, state| state.renaming.pane == pane_id),
									|| Html.form("Rename", [Engine.class("rename-form"), Engine.on("submit", model.update(Model.rename_row))], [Html.text_input(Engine.const("New name"), "text", model.signal().map(|state| state.renaming.text), [Engine.ref("rename"), Engine.class("rename")], model.set_value(|state, text| { ..state, renaming: { ..state.renaming, text } }))]),
									|| Engine.text(""),
								),
							],
						)
					Whole => Html.div("overview-whole", [Html.button("Show the latest only", [Engine.class("show-latest")], show("Latest"))])
					NoSession => Engine.text("")
				},
		)
	}

	## How long the agent of a chat pane's session has worked on its turn,
	## or else how long ago it was active, as `Model.age` says it.
	activity_text : Model.State, Model.Pane -> Str
	activity_text = |state, pane| {
		ago = Model.age(state, Model.session(state, Model.session_of(state, pane)))
		match Model.working(state, pane) {
			Ok(worked) if !worked.is_empty() => "running for ${worked}"
			_ if ago.is_empty() => ""
			_ if ago == "now" => "active now"
			_ => "active ${ago} ago"
		}
	}

	## What a composer's round button does with `draft` in it: send, or stop
	## its session's agent while it works and nothing is typed, or nothing
	## while it stops.
	composer_action : Model.State, Model.Pane, Str -> [Send, Stop, Stopping]
	composer_action = |state, pane, draft| {
		session = Model.session(state, Model.session_of(state, pane))
		match Model.stopping(state, session.id) {
			Stopping => Stopping
			_ if Model.busy(session.status) and draft.is_empty() => Stop
			_ => Send
		}
	}

	## A drop-down in a chat pane's composer, named `name`, that switches the
	## setting `which` of the session the pane shows (`Model.setting`),
	## pending until it is switched; `otherwise` while it offers no choices.
	setting_chip : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Model.Setting, Str, Elem(PaneCtx) -> Elem(PaneCtx)
	setting_chip = |model, id, which, name, otherwise| {
		session_id = id.map2(model.signal(), |pane_id, state| Model.session_of(state, Model.pane(state, pane_id)))
		shown = session_id.map2(model.signal(), |session, state| { setting: Model.setting(state, session, which), pending: Model.configuring(state, session, which) })
		Engine.when(
			shown.map(|chip| !chip.setting.choices.is_empty()),
			|| Dropdown.select(Engine.const(name), shown.map(|chip| chip.setting.value), [Engine.class_s(shown.map(|chip| if (chip.pending) "chip pending" else "chip")), Engine.attr_s("title", shown.map(|chip| if (chip.pending) "${name}: switching to ${chip.setting.label}…" else "${name}: ${chip.setting.label}"))], Liton.choices(shown.map(|chip| chip.setting.choices)), model.set_value_by(session_id, |state, session, value| Model.configure(state, session, which, value))),
			|| otherwise,
		)
	}

	## A ring in a chat pane's composer of how much of its session's context
	## window the last turn filled, while its provider tells what it used,
	## amber near its limit and red past it, that opens a list of the tokens
	## it read and wrote and what it cost, and, while the daemon keeps
	## limits, a slider of the session's limit and Compact.
	context_meter : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	context_meter = |model, id| {
		key = id.map(|pane_id| "${pane_id} context")
		session_id = id.map2(model.signal(), |pane_id, state| Model.session_of(state, Model.pane(state, pane_id)))
		used = session_id.map2(model.signal(), |session, state| Model.usage_shown(state, session))
		shown = used.map(|told| told ?? { percent: 0, context: "", input: "", cached: "", output: "", cost: "" })
		limit = session_id.map2(
			model.signal(),
			|session, state| {
				limits = LimitDesk.limits(state.limits)
				{
					state: LimitDesk.session(state.limits, session).map_ok(|row| row.state) ?? Ok,
					percent: Limits.session_limit(limits, session) ?? 0,
					own: Limits.limit_of(limits, Session(session)).is_ok(),
					pending: LimitDesk.pending(state.limits, Session(session)),
					offered: state.capabilities.contains(Capability.limits_v1),
					compacts: Model.compacts(Model.session(state, session)),
				}
			},
		)
		row = |named, value| Html.div_s(value.map(|said| if (said.is_empty()) "usage-row hidden" else "usage-row"), [Html.span_s(Engine.const(named), []), Html.span_s(value, [])])
		Engine.when(
			used.map(|told| told.is_ok()),
			||
				Menu.menu(
					model,
					key,
					"context-meter",
					[
						Engine.class_s(limit.map(|shown_limit| Liton.limit_class("context-ring", shown_limit.state))),
						Engine.attr_s("style", shown.map(|told| "--used: ${told.percent.to_str()}")),
						Html.aria_label_s(shown.map(|told| "Context: ${told.percent.to_str()}% used")),
						Engine.attr_s("title", shown.map2(limit, |told, shown_limit| Str.join_with([if (told.context.is_empty()) "What the last turn used" else "Context: ${told.context}", if (shown_limit.percent == 0) "" else "limit ${shown_limit.percent.to_str()}%"].drop_if(Str.is_empty), " · "))),
					],
					"usage",
					[Engine.test_id("context-usage")],
					[
						Html.p_s(Engine.const("Last turn"), [Engine.class("usage-title")]),
						row("Context", shown.map(|told| told.context)),
						row("Input", shown.map(|told| told.input)),
						row("Cached input", shown.map(|told| told.cached)),
						row("Output", shown.map(|told| told.output)),
						row("Cost", shown.map(|told| told.cost)),
						Engine.when(
							limit.map(|shown_limit| shown_limit.offered),
							||
								Html.div(
									"usage-limit",
									[
										Html.div_s(
											limit.map(|shown_limit| if (shown_limit.pending) "usage-row pending" else "usage-row"),
											[
												Html.span_s(Engine.const("Limit"), []),
												Html.span_s(limit.map(|shown_limit| "${LimitDesk.limit_text(shown_limit.percent)}${if (shown_limit.percent > 0 and !shown_limit.own) " (default)" else ""}"), [Engine.test_id("context-limit")]),
											],
										),
										# Its own focus handler, nearer it than the tile's, keeps the menu open.
										Html.div_attrs([Engine.on("focus", model.set_value(|state, _| state))], [Liton.limit_slider(Engine.const("Context limit"), limit.map(|shown_limit| shown_limit.percent), model.set_value_by(session_id, |state, session, text| Model.set_limit(state, Session(session), text)))]),
										Engine.when(limit.map(|shown_limit| shown_limit.compacts), || Html.button("Compact", [Engine.class("usage-compact"), Html.aria_label("Compact the context"), Engine.attr("title", "Send /compact, which makes room in the context"), Engine.attr("value", Menu.inside)], model.update_by(id, Model.compact)), || Engine.text("")),
									],
								),
							|| Engine.text(""),
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## Above a chat pane's composer, while its session nears or passed its
	## context limit, or its account its weekly limit, how near, and past
	## one, what the daemon refuses and the ways on: Compact, where its agent
	## compacts, and Start fresh, a new agent in its workspace; or, past the
	## weekly limit, Raise the limit, in Settings.
	limit_bar : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	limit_bar = |model, id| {
		shown = id.map2(model.signal(), |pane_id, state| { limit: Model.limit_of_pane(state, pane_id), compacts: Model.compacts(Model.session(state, Model.session_of(state, Model.pane(state, pane_id)))) })
		kind = shown.map(
			|near|
				match near.limit {
					Context(row) if row.state == Over => ContextOver
					Context(_) => ContextNear
					Week(row) if row.state == Over => WeekOver
					Week(_) => WeekNear
					Clear => Clear
				},
		)
		said = shown.map(
			|near|
				match near.limit {
					Context(row) if row.state == Over => "Over its context limit: ${row.used_pct.to_str()}% of ${(row.limit_pct ?? 0).to_str()}%. New messages are refused until you compact it or start fresh."
					Context(row) => "Near its context limit: ${row.used_pct.to_str()}% of ${(row.limit_pct ?? 0).to_str()}%."
					Week(row) if row.state == Over => "The ${row.source} account is over its weekly limit: ${row.used_pct.to_str()}% of ${(row.limit_pct ?? 0).to_str()}%. New messages and agents on it are refused."
					Week(row) => "The ${row.source} account is near its weekly limit: ${row.used_pct.to_str()}% of ${(row.limit_pct ?? 0).to_str()}%."
					Clear => ""
				},
		)
		compact = Engine.when(shown.map(|near| near.compacts), || Html.button("Compact", [Engine.attr("title", "Send /compact, which makes room in the context")], model.update_by(id, Model.compact)), || Engine.text(""))
		warned = |class, actions| Html.div_attrs([Engine.class(class), Engine.attr("role", "status"), Engine.test_id("limit-bar")], [Html.span_s(said, [Engine.class("limit-said")])].concat(actions))
		Engine.switch(
			kind,
			[Clear, ContextNear, ContextOver, WeekNear, WeekOver],
			|which|
				match which {
					Clear => Engine.text("")
					ContextNear => warned("limit-bar near", [compact])
					ContextOver => warned("limit-bar over", [compact, Html.button("Start fresh", [Engine.attr("title", "Start an agent of its kind in its workspace")], model.update_by(id, Model.start_fresh))])
					WeekNear => warned("limit-bar near", [])
					WeekOver => warned("limit-bar over", [Html.button("Raise the limit", [], model.update(|state| { ..Model.show_section(if (state.show_settings) state else Model.toggle_settings(state), "usage"), menu: "" }))])
				},
		)
	}

	## A class with " near" or " over" after it as `state` is.
	limit_class : Str, Limits.State -> Str
	limit_class = |class, state|
		match state {
			Over => "${class} over"
			Near => "${class} near"
			Ok => class
		}

	## A slider of a limit's percent, named `name`, 0 for none, that sets it
	## once let go.
	limit_slider : Signal(ctx, Str), Signal(ctx, U64), Handler(ctx) -> Elem(ctx)
	limit_slider = |name, percent, handler| Engine.element("input", [Engine.attr_s("aria-label", name), Engine.attr("type", "range"), Engine.attr("min", "0"), Engine.attr("max", "100"), Engine.attr("step", "5"), Engine.class("limit-slider"), Engine.prop_s(Engine.Prop.value, percent.map(|chosen| chosen.to_str())), Html.on_change(handler)], [])

	## The composer's chip: the model a session runs, or its agent when the
	## provider doesn't tell the model, and nothing without a session.
	model_chip : Chat.Session -> { name : Str, title : Str }
	model_chip = |session|
		match session.model {
			Ok(model) => { name: model.drop_prefix("${session.agent}-"), title: "${session.agent}, running ${model}" }
			Err(Missing) => { name: session.agent, title: if (session.agent.is_empty()) "" else "${session.agent}: its provider doesn't say which model it runs" }
		}

	## The git of the session a pane shows: its branch, the files of the scope
	## picked, the diff of the file picked and the branch's commits. Polls
	## follow them only while it is on screen (see `Model.subjects`).
	changes : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	changes = |model, id, pane| {
		shown = pane.map2(model.signal(), |pane_shown, state| { pane: pane_shown, state })
		git = shown.map(|{ pane: pane_shown, state }| Model.git_of(state, pane_shown))
		scope = id.map2(model.signal(), |pane_id, state| Model.git_pane(state, pane_id).scope)
		files = shown.map(|{ pane: pane_shown, state }| Model.git_files(state, pane_shown))
		Html.div(
			"changes",
			[
				Engine.switch(
					shown.map(|{ pane: pane_shown, state }| Model.git_shown(state, pane_shown)),
					[NoSession, Loading, Unreadable, NotGit, Shown],
					|showing|
						match showing {
							NoSession => Html.p("Pick a session to see its changes.", "missing")
							Loading => Spinner.spinner("Loading", Pane)
							Unreadable => Html.p("Can't read this workspace right now.", "missing")
							NotGit => Html.p("Not a git workspace.", "missing")
							Shown =>
								Html.div(
									"git",
									[
										Liton.review_panel(model, id, pane),
										Html.div_attrs(
											[Engine.class("git-status"), Engine.attr("data-part", "status")],
											[
												Html.span_s(git.map(|known| Liton.branch_text(known.status)), [Engine.class("branch")]),
												Html.span_s(git.map(|known| Liton.base_text(known.status)), [Engine.test_id("ahead-behind")]),
												Html.span_s(git.map(|known| if (Liton.dirty(known.status)) "uncommitted changes" else ""), [Engine.class("badge dirty")]),
											],
										),
										Html.div("choices", [Liton.scope_picker(model, id, scope, git), Html.span_s(files.map(|listed| Liton.total_lines(listed).added), [Engine.class("added")]), Html.span_s(files.map(|listed| Liton.total_lines(listed).removed), [Engine.class("removed")])]),
										Engine.when(files.map(|listed| listed == Loading), || Spinner.spinner("Loading", Pane), || Html.p_s(files.map2(scope, Liton.no_files_text), [Engine.class("missing")])),
										Html.ul([Engine.class("git-files git-tree"), Engine.attr("data-part", "files")], [Engine.each(shown.map(|{ pane: pane_shown, state }| Model.changed_tree(state, pane_shown)).map(|drawn| Engine.Rows.distinct(drawn, |row| if (row.folder) "folder:${row.path}" else row.path)), |row| Liton.changed_row(model, id, row))]),
										Engine.when(id.map2(model.signal(), |pane_id, state| Model.main_diff(state) != pane_id), || Liton.file_diff(model, id, pane), || Engine.text("")),
										Engine.when(shown.map(|{ pane: pane_shown, state }| Model.option(pane_shown, "show_commits") == "true" and !Model.git_of(state, pane_shown).commits.is_empty()), || Liton.git_commits(model, id, git), || Engine.text("")),
									],
								)
						},
				),
			],
		)
	}

	## The scope a Changes pane shows, uncommitted or against the base, or the
	## commit picked below; another shows its files at once. Top-level
	## because, as a closure inside `changes`, it keeps `roc check`
	## (nightly-2026-11-07) from ever finishing; not reported upstream yet.
	scope_picker : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, WorkspaceGit.Scope), Signal(PaneCtx, Model.Git) -> Elem(PaneCtx)
	scope_picker = |model, id, scope, git| {
		value = scope.map(|current| if (current == Uncommitted) "Uncommitted" else if (current == AgainstBase) "AgainstBase" else "Commit")
		pick = |state, pane_id, picked| Model.show_git(state, pane_id, if (picked == "Uncommitted") Uncommitted else if (picked == "AgainstBase") AgainstBase else Model.git_pane(state, pane_id).scope, NoFile)
		commit = Engine.element("option", [Engine.prop(Engine.Prop.value, "Commit"), Html.boolean("hidden", value.map(|shown| shown != "Commit"))], [Engine.text_s(scope.map2(git, Liton.commit_text))])
		Dropdown.select(Engine.const("Scope"), value, [Engine.class("scope")], [Dropdown.option("Uncommitted", "Uncommitted"), Dropdown.option("AgainstBase", "Against base"), commit], model.set_value_by(id, pick))
	}

	## How many files a scope changes, as "3 files".
	file_count : [Files(List(WorkspaceGit.File)), Loading] -> Str
	file_count = |listed|
		match listed {
			Files([_]) => "1 file"
			Files(files) => "${files.len().to_str()} files"
			Loading => ""
		}

	## The lines a scope's files add and remove, as "+14" and "−3".
	total_lines : [Files(List(WorkspaceGit.File)), Loading] -> { added : Str, removed : Str }
	total_lines = |listed|
		match listed {
			Files(files) if !files.is_empty() => { added: "+${files.fold(0, |sum, file| file.additions + sum).to_str()}", removed: "−${files.fold(0, |sum, file| file.deletions + sum).to_str()}" }
			_ => { added: "", removed: "" }
		}

	## A pane's review, over its files or changes, while it has drafts or
	## threads open: its drafts and the rounds sent, Send review while it has
	## drafts, which sends the drafts to the agent as one message,
	## and, opened, its threads, each jumping to its lines, and a comment on
	## the whole review.
	review_panel : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	review_panel = |model, id, pane| {
		key = id.map(|pane_id| "${pane_id}/review")
		review = pane.map2(model.signal(), |shown, state| Model.review_of(state, Model.context_of(state, shown)))
		Html.div_attrs(
			[Engine.class("review-panel"), Engine.attr("data-part", "review"), Html.boolean("hidden", review.map2(model.signal(), |shown, state| !state.capabilities.contains(Capability.review_v1) or (Review.drafts(shown) == 0 and shown.threads.all(|thread| thread.resolved))))],
			[
				Engine.element(
					"details",
					[],
					[
						Engine.element("summary", [], [Html.span_s(Engine.const("Review"), [Engine.class("review-title")]), Html.span_s(pane.map2(model.signal(), |shown, state| Model.review_summary(state, shown)), [Engine.class("review-summary"), Engine.test_id("review-summary")])]),
						Liton.tree(model, id, pane.map2(model.signal(), |shown, state| Model.review_rows(state, shown)), NoMenus),
						Html.form(
							"Comment on the whole review",
							[Engine.class("review-overall"), Engine.on("submit", model.update_by(id, Model.comment_overall))],
							[
								Html.textarea(Engine.const("Comment on the whole review"), key.map2(model.signal(), |draft_key, state| Model.draft(state, draft_key)), [Engine.attr("rows", "2"), Engine.attr("placeholder", "On the whole review, in Markdown")], model.set_value_by(key, Model.set_draft)),
								Html.submit_button("Add", []),
							],
						),
					],
				),
				Engine.when(review.map(|shown| Review.drafts(shown) > 0), || Html.button("Send review", [Engine.class("send-review"), Engine.attr("title", "Send the drafts to the agent as one message")], model.update_by(id, Model.send_review)), || Engine.text("")),
			],
		)
	}

	## The Review surface's view (docs/research/surfaces.md, Review): every
	## file of the scope its parts show as a card, its diff with the review's
	## threads at their lines and the composer under the lines picked. Polls
	## follow them only while it is on screen (see `Model.subjects`).
	review_view : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	review_view = |model, id, pane| {
		shown = pane.map2(model.signal(), |pane_shown, state| { pane: pane_shown, state })
		Html.div(
			"review",
			[
				Engine.switch(
					shown.map(|{ pane: pane_shown, state }| Model.git_shown(state, pane_shown)),
					[NoSession, Loading, Unreadable, NotGit, Shown],
					|showing|
						match showing {
							NoSession => Html.p("Pick a session to review its changes.", "missing")
							Loading => Spinner.spinner("Loading", Pane)
							Unreadable => Html.p("Can't read this workspace right now.", "missing")
							NotGit => Html.p("Not a git workspace.", "missing")
							Shown =>
								Html.div(
									"review-cards",
									[
										Engine.when(pane.map2(model.signal(), |shown_pane, state| Liton.review_bar_in_header(state, shown_pane)), || Engine.text(""), || Liton.review_bar(model, pane)),
										Html.p_s(shown.map(|{ pane: pane_shown, state }| Model.since_round_text(state, pane_shown)), [Engine.class("since-round-note"), Engine.test_id("since-round-note")]),
										# The cards are made again only when what they show changes,
										# not at each key typed in the composer.
										Engine.derive(
											shown.map(|{ pane: pane_shown, state }| { pane: pane_shown, state: Model.review_source(state) }),
											|source| {
												cards = source.map(|{ pane: pane_shown, state }| Model.review_cards(state, pane_shown))
												Html.div(
													"review-card-list",
													[
														Spinner.or_text(cards.map(|listed| if (listed == Loading) Loading else Said(if (listed == Cards([])) "No changes to review." else "")), Pane, [Engine.class("missing")]),
														Engine.each(
															cards.map(
																|listed|
																	match listed {
																		Cards(found) => found
																		Loading => []
																	},
															).map(|drawn| Engine.Rows.distinct(drawn, |card| card.path)),
															|card| Liton.review_card(model.lift(), id.lift(), card),
														),
													],
												)
											},
										),
									],
								)
						},
				),
			],
		)
	}

	## Whether the Review view's bar is in its pane's header, as in a
	## joined frame, rather than over its cards.
	review_bar_in_header : Model.State, Model.Pane -> Bool
	review_bar_in_header = |state, pane| state.frame == Joined and pane.widget == "review" and Model.body(state, pane) == Review and Model.git_shown(state, pane) == Shown

	## The Review view's bar: the branch, how many files are marked viewed,
	## how many comments its threads have, with the previous and next thread,
	## the round and Finish review, which sends the drafts to the agent as
	## the next round, once one is sent, Since round, which shows only the
	## files changed since, and the scope its parts show,
	## uncommitted or against the base, or one of the branch's commits;
	## another shows its files at once.
	review_bar : State(PaneCtx, Model.State), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	review_bar = |model, pane| {
		git = pane.map2(model.signal(), |shown, state| Model.git_of(state, shown))
		commit = |row| Engine.element("option", [Engine.prop_s(Engine.Prop.value, row.key().map(|sha| "commit:${sha}"))], [Engine.text_s(row.field(|listed| "${listed.short_sha} ${listed.subject}"))])
		Html.div_attrs(
			[Engine.class("review-bar"), Engine.attr("data-part", "header")],
			[
				Html.span_s(git.map(|known| Liton.branch_text(known.status)), [Engine.class("branch")]),
				Html.span_s(pane.map2(model.signal(), |shown, state| Model.viewed_count(state, shown)), [Engine.class("viewed-count"), Engine.test_id("viewed-count")]),
				Html.div(
					"comment-steps",
					[
						Html.button("‹", [Html.aria_label("Previous comment"), Engine.attr("title", "Previous comment")], model.update_by(pane.map(|shown| shown.id), |state, pane_id| Model.step_thread(state, pane_id, Previous))),
						Html.span_s(pane.map2(model.signal(), |shown, state| Model.comment_count(state, shown)), [Engine.class("comment-count"), Engine.test_id("comment-count")]),
						Html.button("›", [Html.aria_label("Next comment"), Engine.attr("title", "Next comment")], model.update_by(pane.map(|shown| shown.id), |state, pane_id| Model.step_thread(state, pane_id, Next))),
					],
				),
				Html.span_s(pane.map2(model.signal(), |shown, state| Liton.round_text(Model.review_round(state, shown))), [Engine.class_s(pane.map2(model.signal(), |shown, state| if (Model.review_round(state, shown) == NoDrafts) "review-round" else "review-round active")), Engine.test_id("review-round")]),
				Html.button(
					"Finish review",
					[Engine.class("finish-review"), Engine.attr("title", "Send the drafts to the agent as one message"), Html.boolean("disabled", pane.map2(model.signal(), |shown, state| Review.drafts(Model.review_of(state, Model.context_of(state, shown))) == 0))],
					model.update_by(pane.map(|shown| shown.id), Model.finish_review),
				),
				Engine.when(
					pane.map2(model.signal(), |shown, state| Model.review_of(state, Model.context_of(state, shown)).round > 0),
					|| Html.button_s(pane.map2(model.signal(), |shown, state| "Since round ${Model.review_of(state, Model.context_of(state, shown)).round.to_str()}"), [Engine.class("since-round"), Html.flag("aria-pressed", model.signal().map(|state| state.review_desk.since_round)), Engine.attr("title", "Show only the files changed since the latest round")], model.update(Model.toggle_since_round)),
					|| Engine.text(""),
				),
				Engine.element(
					"select",
					[Engine.attr("aria-label", "Scope"), Engine.class("scope"), Engine.prop_s(Engine.Prop.value, model.signal().map(Model.review_scope_name)), Engine.on("change", model.set_value(Model.pick_review_scope))],
					[Dropdown.option("Uncommitted", "Uncommitted"), Dropdown.option("AgainstBase", "Against the base"), Engine.each(git.map(|known| known.commits).map(|drawn| Engine.Rows.distinct(drawn, |listed| listed.sha)), commit)],
				),
			],
		)
	}

	## The Review surface's inspector: the review's threads, those open,
	## resolved or all, each focusing its lines in the view, with Reply and
	## Resolve or Reopen; then the review's comments on the whole of it, and
	## one to add.
	review_threads : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	review_threads = |model, id, pane| {
		listing = model.signal().map(|state| state.review_desk.listing)
		show = |title, picked| Html.button(title, [Html.flag("aria-pressed", listing.map(|shown| shown == picked))], model.update(|state| Model.list_threads(state, picked)))
		key = id.map(|pane_id| "${pane_id}/review")
		Html.div(
			"review-threads",
			[
				Html.div_attrs([Engine.class("choices"), Engine.attr("role", "group"), Engine.attr("aria-label", "Threads listed")], [show("Open", Open), show("Resolved", Resolved), show("All", All)]),
				Html.p_s(pane.map2(model.signal(), |shown, state| if (Model.thread_items(state, shown).is_empty()) "No threads here yet. Pick lines in the view to comment on them." else ""), [Engine.class("missing")]),
				Html.ul([Engine.class("thread-list"), Engine.attr("data-part", "threads")], [Engine.each(pane.map2(model.signal(), |shown, state| Model.thread_items(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |item| item.id)), |item| Liton.thread_item(model, id, item))]),
				Html.h3("Review conversation", "conversation-title"),
				Html.div_attrs([Engine.class("conversation"), Engine.attr("data-part", "conversation")], [Engine.each(pane.map2(model.signal(), |shown, state| Model.overall_comments(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |note| note.comment)), |note| Liton.comment(model.lift_row(), note.field(|shown| shown).map2(id.lift_row(), |shown, pane_id| { pane_id, note: shown })))]),
				Html.form(
					"Add to the review conversation",
					[Engine.class("review-overall"), Engine.on("submit", model.update_by(id, Model.comment_overall))],
					[
						Html.textarea(Engine.const("Comment on the whole review"), key.map2(model.signal(), |draft_key, state| Model.draft(state, draft_key)), [Engine.attr("rows", "2"), Engine.attr("placeholder", "On the whole review, in Markdown")], model.set_value_by(key, Model.set_draft)),
						Html.submit_button("Add", []),
					],
				),
			],
		)
	}

	## A thread of the Review surface's inspector: where it is, which
	## focuses it in the view, its state, its first line and how many
	## comments it has, and Reply and Resolve or Reopen. Top-level for the
	## reason `scope_picker` is.
	thread_item : State(PaneCtx, Model.State), Signal(PaneCtx, Str), RowRef(PaneCtx, Model.ThreadItem) -> Elem(Row(PaneCtx, Model.ThreadItem))
	thread_item = |model0, id, item| {
		model = model0.lift_row()
		shown = item.field(|listed| listed)
		acting = |action| shown.map2(id.lift_row(), |listed, pane_id| { pane_id, thread: listed.id, action })
		focuses = model.update_by(acting(Focus), Model.act_on_thread)
		Html.li(
			[Engine.class_s(shown.map(|listed| "thread-item ${listed.state}${if (listed.focused) " focused" else ""}")), Engine.attr("data-part", "thread")].concat(Liton.row_activates(focuses)),
			[
				Html.button_s(shown.map(|listed| listed.place), [Engine.class("thread-place")], focuses),
				Html.span_s(shown.map(|listed| listed.state), [Engine.class_s(shown.map(|listed| "status-word ${listed.state}")), Engine.test_id_s(shown.map(|listed| "thread-state-${listed.id}"))]),
				Html.span_s(shown.map(|listed| if (listed.comments == 1) "1 comment" else "${listed.comments.to_str()} comments"), [Engine.class("thread-comments")]),
				Html.p_s(shown.map(|listed| listed.text), [Engine.class("thread-text")]),
				Html.div(
					"thread-actions",
					[
						Html.button("Reply", [Html.aria_label_s(shown.map(|listed| "Reply to ${listed.place}"))], model.update_by(acting(Reply), Model.act_on_thread)),
						Html.button_s(shown.map(|listed| if (listed.resolved) "Reopen" else "Resolve"), [Html.aria_label_s(shown.map(|listed| "${if (listed.resolved) "Reopen" else "Resolve"} ${listed.place}"))], model.update_by(acting(Resolve), Model.act_on_thread)),
					],
				),
			],
		)
	}

	## What a Review view's bar says of its round (`Model.review_round`).
	round_text : [Drafts({ round : U32, drafts : U64 }), Sending(U32), Waiting(U32), Answered(U32), NoDrafts] -> Str
	round_text = |round|
		match round {
			Drafts({ round: number, drafts }) => "Round ${number.to_str()} · ${if (drafts == 1) "1 draft" else "${drafts.to_str()} drafts"}"
			Sending(number) => "Sending round ${number.to_str()}…"
			Waiting(number) => "Round ${number.to_str()} sent · waiting for the agent"
			Answered(number) => "Round ${number.to_str()} sent · the agent has answered"
			NoDrafts => "No drafts yet"
		}

	## The Review surface's navigator: its changed files as a tree, as
	## Changes lists them, each with how many threads are open on it; the
	## file the view has in view is marked, and picking one scrolls the view
	## to it.
	review_files : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	review_files = |model, id, pane| {
		files = pane.map2(model.signal(), |shown, state| Model.review_files(state, shown))
		Html.div(
			"review-files",
			[
				Html.div(
					"choices",
					[
						Html.span_s(files.map(Liton.file_count), [Engine.class("file-count")]),
						Html.span_s(files.map(|listed| Liton.total_lines(listed).added), [Engine.class("added")]),
						Html.span_s(files.map(|listed| Liton.total_lines(listed).removed), [Engine.class("removed")]),
					],
				),
				Spinner.or_text(files.map(|listed| if (listed == Loading) Loading else Said(if (listed == Files([])) "No changes." else "")), Pane, [Engine.class("missing")]),
				Html.ul([Engine.class("git-files git-tree"), Engine.attr("data-part", "files")], [Engine.each(pane.map2(model.signal(), |shown, state| Model.review_tree(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |row| if (row.folder) "folder:${row.path}" else row.path)), |row| Liton.review_file_row(model, id, row))]),
			],
		)
	}

	## A row of the Review surface's navigator, as `changed_row` draws
	## Changes', with how many threads are open on the file, marked once
	## the file is viewed. Top-level for
	## the reason `scope_picker` is.
	review_file_row : State(PaneCtx, Model.State), Signal(PaneCtx, Str), RowRef(PaneCtx, Model.ReviewRow) -> Elem(Row(PaneCtx, Model.ReviewRow))
	review_file_row = |model, id, row| {
		shown = row.field(|listed| listed)
		asked = shown.map2(id.lift_row(), |listed, pane_id| { pane_id, path: listed.path, folder: listed.folder })
		picks = model.lift_row().update_by(asked, Model.pick_review_file)
		Html.li(
			[Engine.class_s(shown.map(|listed| if (listed.viewed) "git-file viewed" else if (!listed.folder) "git-file" else if (listed.folded) "git-file git-folder folded" else "git-file git-folder")), Engine.attr("data-part", "file"), Engine.attr_s("style", shown.map(|listed| "--depth: ${listed.depth.to_str()}"))].concat(Liton.row_activates(picks)),
			[
				Html.button_s(
					shown.map(|listed| listed.path.split_last("/").map_ok(|parts| parts.after) ?? listed.path),
					[
						Html.aria_label_s(shown.map(|listed| if (listed.folder) listed.path else Liton.file_label(listed.file))),
						Engine.attr_presence("aria-current", shown.map(|listed| if (listed.focused) Present("true") else Absent)),
						Engine.attr_presence("aria-expanded", shown.map(|listed| if (listed.folder) Present(if (listed.folded) "false" else "true") else Absent)),
					],
					picks,
				),
				Html.span_s(shown.map(|listed| if (listed.folder) "" else Liton.change_text(listed.file.change)), [Engine.class_s(shown.map(|listed| "change ${Liton.change_text(listed.file.change)}"))]),
				Html.span_s(shown.map(|listed| if (listed.threads == 0) "" else listed.threads.to_str()), [Engine.class("thread-count"), Engine.attr("title", "Open threads"), Engine.test_id("thread-count")]),
				Html.span_s(shown.map(|listed| Liton.file_lines(listed.file)), [Engine.class("lines")]),
			],
		)
	}

	## A file of a Review pane as a card: its path, how it changed and by
	## how many lines, and Viewed, which marks it viewed and folds its diff,
	## over its diff. Its coming on screen and leaving it
	## tells the file in view (`Model.card_seen`). Top-level for the reason
	## `scope_picker` is.
	review_card : State(ctx, Model.State), Signal(ctx, Str), RowRef(ctx, Model.ReviewCard) -> Elem(Row(ctx, Model.ReviewCard))
	review_card = |model, id, card| {
		file = card.field(|shown| shown.file)
		Html.div_attrs(
			[Engine.class_s(card.field(|shown| if (shown.viewed) "review-card viewed" else "review-card")), Engine.attr("data-part", "file"), Engine.attr("role", "group"), Html.aria_label_s(card.key()), Engine.ref_s(card.key().map2(id.lift_row(), |path, pane_id| ReviewDesk.card_ref(pane_id, path))), Engine.on_seen({}, model.lift_row().set_value_by(card.key().map2(id.lift_row(), |path, pane_id| { pane_id, path }), |state, at, seen| Model.card_seen(state, at, seen.intersecting)))],
			[
				Html.div(
					"review-card-header",
					[
						Html.span_s(card.key(), [Engine.class("file-path")]),
						Html.span_s(file.map(|shown| Liton.change_text(shown.change)), [Engine.class_s(file.map(|shown| "badge change ${Liton.change_text(shown.change)}"))]),
						Html.span_s(file.map(Liton.file_lines), [Engine.class("lines")]),
						Html.button("Viewed", [Engine.class("viewed-toggle"), Html.aria_label_s(card.key().map(|path| "Viewed ${path}")), Html.flag("aria-pressed", card.field(|shown| shown.viewed)), Engine.attr("title", "Mark the file viewed, which folds it")], model.lift_row().update_by(card.key().map2(id.lift_row(), |path, pane_id| { pane_id, path }), Model.toggle_viewed)),
					],
				),
				Spinner.or_text(card.field(|shown| shown.note), Inline, [Engine.class("missing")]),
				# Its diff's rows are made again only when its diff changes, and
				# annotated only when its annotation does.
				Engine.derive(
					card.field(|shown| shown.diff),
					|diff| {
						code = diff.map(|shown| Model.diff_code(shown.layout, shown.path, shown.hunks))
						Engine.derive(
							card.field(|shown| (shown.annotation, shown.focused_hunk)).lift(),
							|annotation| Html.div("review-diff", [Liton.code_view(model.lift_row().lift().lift(), id.lift_row().lift().lift(), diff.map(|shown| if (shown.layout == "Split") "code-view split" else "code-view unified").lift(), code.lift().map2(annotation, |rows, (card_annotation, focused_hunk)| Model.hunk_marked(focused_hunk, Model.annotate(card_annotation, rows))))]),
						)
					},
				),
			],
		)
	}

	## A context's files: its folders, each opened to list it, and the file
	## picked, its lines numbered and highlighted. Polls follow them only
	## while it is on screen (see `Model.subjects`).
	files_pane : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	files_pane = |model, id, pane| {
		shown = pane.map2(model.signal(), |pane_shown, state| { pane: pane_shown, state })
		Html.div(
			"files",
			[
				Liton.review_panel(model, id, pane),
				Spinner.or_text(shown.map(|{ pane: pane_shown, state }| Model.tree_status(state, pane_shown)), Pane, [Engine.class("missing")]),
				Liton.tree(model, id, shown.map(|{ pane: pane_shown, state }| Model.file_rows(state, pane_shown)), NoMenus),
				Html.div_attrs(
					[Engine.class("file-view"), Engine.attr("data-part", "file")],
					[
						Html.p_s(id.map2(model.signal(), |pane_id, state| Model.file_pane(state, pane_id).file), [Engine.class("file-path")]),
						Spinner.or_text(shown.map(|{ pane: pane_shown, state }| Model.file_status(state, pane_shown)), Inline, [Engine.class("missing"), Engine.test_id("file-status")]),
						Liton.code_view(model, id, Engine.const("code-view file"), shown.map(|{ pane: pane_shown, state }| Model.file_code(state, pane_shown))),
					],
				),
			],
		)
	}

	## Rows of code, a file's or a diff's, `class` saying which: each line
	## under its old and new numbers, an old line beside the new in a split
	## diff, highlighted; and between them, the review's threads on the lines
	## they end on, and the composer of a comment under the lines picked.
	## Clicking a number picks its line (`Model.pick_line`).
	code_view : State(ctx, Model.State), Signal(ctx, Str), Signal(ctx, Str), Signal(ctx, List(Model.CodeRow)) -> Elem(ctx)
	code_view = |model, id, class, rows|
		Html.div_attrs(
			[Engine.class_s(class)],
			[Engine.each(rows.map(Model.code_chunks).map(|drawn| Engine.Rows.distinct(drawn, |chunk| chunk.key)), |chunk| Liton.code_chunk(model, id, chunk))],
		)

	## A chunk of a code view's rows (`Model.code_chunks`), drawn once it
	## comes within reach of the screen, or at once when `eager`; until then
	## a blank of its height, so a long diff draws only what is read.
	code_chunk : State(ctx, Model.State), Signal(ctx, Str), RowRef(ctx, Model.CodeChunk) -> Elem(Row(ctx, Model.CodeChunk))
	code_chunk = |model, id, chunk|
		Html.div(
			"code-chunk",
			[
				Engine.state(
					Bool.False,
					|seen|
						Engine.when(
							chunk.field(|shown| shown.eager).lift().map2(seen.signal(), |eager, was_seen| eager or was_seen),
							|| Liton.code_rows(model.lift_row().lift(), id.lift_row().lift(), chunk.field(|shown| shown.rows).lift()),
							|| Html.div_attrs([Engine.class("code-chunk-blank"), Engine.attr_s("style", chunk.field(|shown| "--rows: ${shown.rows.len().to_str()}").lift()), Engine.on_seen({ ahead: Bool.True }, seen.set_value(|was_seen, at| was_seen or at.intersecting))], []),
						),
				),
			],
		)

	## The rows of a code view, as `code_view` says.
	code_rows : State(ctx, Model.State), Signal(ctx, Str), Signal(ctx, List(Model.CodeRow)) -> Elem(ctx)
	code_rows = |model0, id, rows|
		Html.div_attrs(
			[Engine.class("code-rows")],
			[
				Engine.each(
					rows.map(|drawn| Engine.Rows.distinct(drawn, |row| row.key)),
					|row| {
						model = model0.lift_row()
						asked = |pick| row.field(|shown| (shown.path, pick(shown))).map2(id.lift_row(), |(path, picked), pane_id| { pane_id, path, picked })
						# A row of an each is one element, a hunk's header named to be
						# scrolled to.
						Html.div_attrs(
							[
								Engine.class("code-item"),
								Engine.ref_s(row.field(|shown| shown).map2(id.lift_row(), |shown, pane_id| if (shown.right_class == "hunk-header") Model.hunk_ref(pane_id, shown.path, shown.key) else "")),
								Engine.test_id_s(row.field(|shown| if (shown.right_class == "hunk-header") "hunk-${shown.path}/${shown.key}" else "")),
							],
							[
								Engine.switch(
									row.field(|shown| shown.kind),
									[Code, Composer, Comment],
									|kind|
										match kind {
											Code =>
												Html.div_attrs(
													[Engine.class_s(row.field(|shown| "code-row ${shown.class}")), Engine.attr("data-part", "line")],
													[
														Html.button_s(row.field(|shown| shown.old), [Engine.class("number")], model.update_by(asked(|shown| shown.old_pick), Model.pick_line)),
														Liton.highlighted(row.field(|shown| "left ${shown.left_class}"), row.field(|shown| shown.left)),
														Html.button_s(row.field(|shown| shown.new), [Engine.class("number")], model.update_by(asked(|shown| shown.new_pick), Model.pick_line)),
														Liton.highlighted(row.field(|shown| "right ${shown.right_class}"), row.field(|shown| shown.right)),
													],
												)
											Composer => Liton.comment_composer(model)
											Comment => Liton.comment(model, row.field(|shown| shown.note).map2(id.lift_row(), |note, pane_id| { pane_id, note }))
										},
								),
							],
						)
					},
				),
			],
		)

	## The composer of a comment on lines, a reply or a draft edited, in
	## Markdown: Comment, or Ctrl+Enter or Cmd+Enter, keeps it as a draft at
	## once, Cancel closes it.
	comment_composer : State(ctx, Model.State) -> Elem(ctx)
	comment_composer = |model|
		Html.form(
			"Comment",
			[Engine.class("comment-composer"), Engine.attr("data-part", "composer"), Engine.on("submit", model.update(Model.submit_comment))],
			[
				Html.p_s(model.signal().map(|state| Liton.composing(state.composer)), [Engine.class("composer-title")]),
				Html.textarea(Engine.const("Your comment"), model.signal().map(|state| state.composer.text), [Engine.attr("rows", "3"), Engine.attr("placeholder", "Comment, in Markdown"), Engine.ref("comment"), Engine.on_key({ keymap: Engine.const(Engine.Keymap.prevent([Engine.Chord.plain("Enter").with_ctrl(), Engine.Chord.plain("Enter").with_meta()])) }, model.set_value(|state, _| Commands.run_first(state, ["review.submit"])))], model.set_value(|state, text| { ..state, composer: { ..state.composer, text } })),
				Html.div("comment-actions", [Html.submit_button("Comment", []), Html.button("Cancel", [], model.update(|state| { ..state, composer: Model.closed_composer }))]),
			],
		)

	## What the review composer is for: editing a draft, a reply, or a comment
	## on lines.
	composing : Model.Composer -> Str
	composing = |composer|
		if !composer.editing.is_empty() {
			"Edit your draft"
		} else if !composer.thread.is_empty() {
			"Reply"
		} else {
			"Comment on ${Review.lines({ path: composer.path, scope: composer.scope, side: composer.side, start_line: composer.start, end_line: composer.end, quote: "" })}${if (composer.side == Old) ", removed" else ""}"
		}

	## A comment of a thread, as written, who said it and its state; Edit
	## and Delete for a draft, and under a thread's last, Reply and Resolve,
	## or Reopen for a resolved thread, folded to its first comment. The
	## stylesheet hides what doesn't apply.
	comment : State(ctx, Model.State), Signal(ctx, { pane_id : Str, note : Model.Note }) -> Elem(ctx)
	comment = |model, noted| {
		note = noted.map(|{ note: shown, .. }| shown)
		named = noted.map(|{ pane_id, note: shown }| Model.comment_ref(pane_id, shown.comment))
		# One handler for every button, to keep the module small.
		acting = |action| noted.map(|{ pane_id, note: shown }| { pane_id, note: shown, action })
		flags = |shown| Str.join_with(["comment", if (shown.draft) "draft" else "", if (shown.last) "last" else "", if (shown.resolved) "resolved" else "", if (shown.focused) "focused" else ""].drop_if(Str.is_empty), " ")
		Html.div_attrs(
			[Engine.class_s(note.map(flags)), Engine.attr("data-part", "comment"), Engine.ref_s(named), Engine.test_id_s(note.map(|shown| "comment-${shown.comment}"))],
			[
				Html.div(
					"comment-header",
					[
						Html.span_s(note.map(|shown| shown.author), [Engine.class("comment-author")]),
						Html.span_s(note.map(|shown| if (shown.resolved) "resolved" else shown.state), [Engine.class("badge"), Engine.test_id("comment-state")]),
						Html.button("Edit", [Engine.class("for-draft")], model.update_by(acting(Edit), Model.review_comment)),
						Html.button("Delete", [Engine.class("for-draft")], model.update_by(acting(Delete), Model.review_comment)),
					],
				),
				Html.p_s(note.map(|shown| shown.text), [Engine.class("comment-text")]),
				Html.div(
					"thread-actions",
					[
						Html.button("Reply", [Engine.class("for-open")], model.update_by(acting(Reply), Model.review_comment)),
						Html.button_s(note.map(|shown| if (shown.resolved) "Reopen" else "Resolve"), [], model.update_by(acting(Resolve), Model.review_comment)),
					],
				),
			],
		)
	}

	## A line's text, its runs in their classes (ui/Highlight.roc).
	highlighted : Signal(ctx, Str), Signal(ctx, List(Highlight.Token)) -> Elem(ctx)
	highlighted = |class, listed| Engine.element("span", [Engine.class_s(class)], [Engine.each(listed.map(|shown| shown.map_with_index(|token, index| { index: index.to_str(), token })).map(|drawn| Engine.Rows.distinct(drawn, |keyed| keyed.index)), |token| Html.span_s(token.field(|keyed| keyed.token.text), [Engine.class_s(token.field(|keyed| keyed.token.class))]))])

	## A changed file: its path, which picks it, how it changed and by how many
	## lines.
	git_file : Signal(ctx, WorkspaceGit.File), Signal(ctx, Bool), HandlerOf(ctx, Engine.Click) -> Elem(ctx)
	git_file = |file, picked, pick|
		Html.li(
			[Engine.class("git-file"), Engine.attr("data-part", "file")],
			[
				Html.button_s(file.map(Liton.file_label), [Html.flag("aria-pressed", picked)], pick),
				Html.span_s(file.map(|shown| Liton.change_text(shown.change)), [Engine.class_s(file.map(|shown| "badge change ${Liton.change_text(shown.change)}"))]),
				Html.span_s(file.map(Liton.file_lines), [Engine.class("lines")]),
			],
		)

	## A row of a Changes pane's tree, indented by its depth: a folder, which
	## folds, or a file, which shows its diff; its name, named by its path to
	## a screen reader, how it changed as a coloured square, and by how many
	## lines. Top-level for the reason `scope_picker` is.
	changed_row : State(PaneCtx, Model.State), Signal(PaneCtx, Str), RowRef(PaneCtx, Model.ChangedRow) -> Elem(Row(PaneCtx, Model.ChangedRow))
	changed_row = |model, id, row| {
		shown = row.field(|changed| changed)
		asked = shown.map2(id.lift_row(), |changed, pane_id| { pane_id, path: changed.path, folder: changed.folder })
		picked = asked.map2(model.signal().lift_row(), |{ pane_id, path, folder }, state| !folder and Model.git_pane(state, pane_id).file == Selected(path))
		picks = model.lift_row().update_by(asked, Model.pick_changed)
		Html.li(
			[Engine.class_s(shown.map(|changed| if (!changed.folder) "git-file" else if (changed.folded) "git-file git-folder folded" else "git-file git-folder")), Engine.attr("data-part", "file"), Engine.attr_s("style", shown.map(|changed| "--depth: ${changed.depth.to_str()}"))].concat(Liton.row_activates(picks)),
			[
				Html.button_s(
					shown.map(|changed| changed.path.split_last("/").map_ok(|parts| parts.after) ?? changed.path),
					[
						Html.aria_label_s(shown.map(|changed| if (changed.folder) changed.path else Liton.file_label(changed.file))),
						Engine.attr_presence("aria-pressed", shown.map2(picked, |changed, is_picked| if (changed.folder) Absent else Present(if (is_picked) "true" else "false"))),
						Engine.attr_presence("aria-expanded", shown.map(|changed| if (changed.folder) Present(if (changed.folded) "false" else "true") else Absent)),
					],
					picks,
				),
				Html.span_s(shown.map(|changed| if (changed.folder) "" else Liton.change_text(changed.file.change)), [Engine.class_s(shown.map(|changed| "change ${Liton.change_text(changed.file.change)}"))]),
				Html.span_s(shown.map(|changed| Liton.file_lines(changed.file)), [Engine.class("lines")]),
			],
		)
	}

	## The diff of a Changes pane's file picked, once its hunks are known.
	file_diff : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	file_diff = |model, id, pane|
		Engine.switch(
			pane.map2(
				model.signal(),
				|shown, state|
					match Model.git_hunks_of(state, shown) {
						Hunks(_) => Shown
						Loading => Loading
						NoFile => NoFile
					},
			),
			[Shown, Loading, NoFile],
			|hunks_shown|
				match hunks_shown {
					NoFile => Engine.text("")
					Loading => Spinner.spinner("Loading", Pane)
					Shown => Liton.git_diff(model, id, pane)
				},
		)

	## The main area's pane while a Changes pane's diff shows in its place:
	## Back to it, and the diff.
	main_diff : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	main_diff = |model, id| {
		changes_id = model.signal().map(Model.main_diff)
		Html.div(
			"changes main-diff",
			[
				Html.button_s(id.map2(model.signal(), |pane_id, state| "Back to ${Widgets.find(Model.pane(state, pane_id).widget).title}"), [Engine.class("back")], model.update_by(changes_id, |state, pane_id| Model.show_in_main(state, pane_id, Bool.False))),
				Liton.file_diff(model, changes_id, changes_id.map2(model.signal(), |pane_id, state| Model.pane(state, pane_id))),
			],
		)
	}

	## A file's diff in the code view, in one column or old beside new, under
	## its path, which Open in Files shows in the Files pane and Open in main
	## area in the main area, in place of the chat, until Back.
	git_diff : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Pane) -> Elem(PaneCtx)
	git_diff = |model, id, pane| {
		rows = pane.map2(model.signal(), |shown, state| Model.git_code(state, shown))
		path = id.map2(
			model.signal(),
			|pane_id, state|
				match Model.git_pane(state, pane_id).file {
					Selected(selected) => selected
					NoFile => ""
				},
		)
		Html.div(
			"file-diff",
			[
				Html.div("diff-path", [Html.span_s(path, [Engine.class("file-path")]), Html.button("Open in Files", [Html.boolean("hidden", model.signal().map(|state| !Model.panes(state).any(|shown| shown.widget == "files")))], model.update_by(path, Model.open_file)), Html.button("Open in main area", [Html.boolean("hidden", id.map2(model.signal(), |pane_id, state| Model.main_area_pane(state).is_empty() or Model.main_area_pane(state) == pane_id or Model.main_diff(state) == pane_id))], model.update_by(id, |state, pane_id| Model.show_in_main(state, pane_id, Bool.True)))]),
				Engine.when(rows.map(|listed| listed.is_empty()), || Html.p("No diff to show.", "missing"), || Engine.text("")),
				Liton.code_view(model, id, pane.map(|shown| if (Model.option(shown, "diff_layout") == "Split") "code-view split" else "code-view unified"), rows),
			],
		)
	}

	## The branch's commits, folded away, each with its files, which pick that
	## commit's diff of them.
	git_commits : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Model.Git) -> Elem(PaneCtx)
	git_commits = |model, id, git|
		Engine.element(
			"details",
			[Engine.class("git-commits"), Engine.attr("data-part", "commits")],
			[
				Engine.element("summary", [], [Engine.text_s(git.map(|known| "Commits (${known.commits.len().to_str()})"))]),
				Html.ul(
					[Engine.class("commits")],
					[
						Engine.each(
							git.map(|known| known.commits).map(|drawn| Engine.Rows.distinct(drawn, |commit| commit.sha)),
							|row|
								Html.li(
									[Engine.class("commit")],
									[
										Html.div(
											"commit-line",
											[
												Html.span_s(row.field(|commit| commit.short_sha), [Engine.class("sha")]),
												Html.span_s(row.field(|commit| commit.subject), [Engine.class("subject")]),
												Html.span_s(row.field(|commit| if (commit.pushed) "pushed" else "not pushed"), [Engine.class("badge")]),
											],
										),
										Html.div("session-meta", [Engine.text_s(row.field(|commit| "${commit.author} · ${commit.date.split_first("T").map_ok(|parts| parts.before) ?? commit.date}"))]),
										Html.ul(
											[Engine.class("git-files")],
											[
												Engine.each(
													row.field(|commit| commit.files).map(|drawn| Engine.Rows.distinct(drawn, |file| file.path)),
													|file_row| {
														asked = file_row.key().map2(row.key().lift_row(), |path, sha| { path, sha }).map2(id.lift_row().lift_row(), |{ path, sha }, pane_id| { path, sha, pane_id })
														picked = asked.map2(model.signal().lift_row().lift_row(), |{ path, sha, pane_id }, state| Model.git_pane(state, pane_id).scope == Commit(sha) and Model.git_pane(state, pane_id).file == Selected(path))
														Liton.git_file(file_row.field(|file| file), picked, model.lift_row().lift_row().update_by(asked, |state, { path, sha, pane_id }| Model.show_git(state, pane_id, Commit(sha), Selected(path))))
													},
												),
											],
										),
									],
								),
						),
					],
				),
			],
		)

	## The branch checked out, "detached", or "" without a status.
	branch_text : [Status(WorkspaceGit.Status), NoStatus] -> Str
	branch_text = |status|
		match status {
			Status({ branch: Branch(name), .. }) => name
			Status({ branch: Detached, .. }) => "detached"
			NoStatus => ""
		}

	## "1 ahead / 0 behind main", against the base.
	base_text : [Status(WorkspaceGit.Status), NoStatus] -> Str
	base_text = |status|
		match status {
			Status({ base: Base(name), ahead, behind, .. }) => "${ahead.to_str()} ahead / ${behind.to_str()} behind ${name}"
			_ => ""
		}

	## Whether a workspace has uncommitted changes.
	dirty : [Status(WorkspaceGit.Status), NoStatus] -> Bool
	dirty = |status|
		match status {
			Status(known) => known.dirty
			NoStatus => Bool.False
		}

	## The commit a pane shows the files of, by its short sha.
	commit_text : WorkspaceGit.Scope, Model.Git -> Str
	commit_text = |scope, git|
		match scope {
			Commit(sha) => "Commit ${git.commits.find_first(|commit| commit.sha == sha).map_ok(|commit| commit.short_sha) ?? sha}"
			_ => ""
		}

	## What a Changes pane says of a scope without changed files, "" while
	## loading or with some.
	no_files_text : [Files(List(WorkspaceGit.File)), Loading], WorkspaceGit.Scope -> Str
	no_files_text = |files, scope|
		match (files, scope) {
			(Files([]), Uncommitted) => "Working tree clean"
			(Files([]), AgainstBase) => "No changes against the base"
			(Files([]), _) => "No files changed"
			_ => ""
		}

	## A path, or a rename's old path → new path.
	file_label : WorkspaceGit.File -> Str
	file_label = |file|
		match file.change {
			Renamed({ from }) if !from.is_empty() => "${from} → ${file.path}"
			_ => file.path
		}

	## How a file changed, such as "added".
	change_text : WorkspaceGit.Change -> Str
	change_text = |change|
		match change {
			Added => "added"
			Modified => "modified"
			Deleted => "deleted"
			Renamed(_) => "renamed"
		}

	## "+3 −1", or what a diff can't show.
	file_lines : WorkspaceGit.File -> Str
	file_lines = |file|
		match file.body {
			Text => "+${file.additions.to_str()} −${file.deletions.to_str()}"
			Binary => "Binary"
			TooLarge => "Too large"
		}

	## A Room pane: the room it shows, or where to pick one.
	room_view : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	room_view = |model, typed, id| Engine.when(id.map2(model.signal(), |pane_id, state| Model.room_pane(state, pane_id).room_id.is_empty()), || Html.p("Pick a room in Rooms to show it here.", "missing"), || Liton.room_opened(model, typed, id))

	## A Rooms pane: a search, which narrows the rooms at once, over the
	## rooms the daemon lists under a heading of their kind
	## (`Model.room_rows`), the one focused marked, each one's name, which
	## focuses it, a dot while it has unread messages, how many mention you,
	## and Join or Leave; while unread rooms are scrolled out of view, a
	## pill counting them, which scrolls to the first; and to whoever may
	## make rooms, the archived channels (`archived_rooms`).
	rooms : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	rooms = |model0|
		Html.div(
			"rooms-nav",
			[
				Html.text_input(Engine.const("Search rooms"), "search", model0.signal().map(|state| state.room_search), [Engine.class("room-search"), Engine.ref("rooms-search"), Engine.attr("placeholder", "Search rooms"), Engine.attr("autocomplete", "off")], model0.set_value(|state, typed| { ..state, room_search: typed })),
				Html.ul([Engine.class("room-list"), Engine.attr("data-part", "list")], [Engine.each(model0.signal().map(Model.room_rows).map(|drawn| Engine.Rows.distinct(drawn, |row| row.key)), |row| Liton.room_row(model0, row))]),
				Engine.when(model0.signal().map(|state| Model.room_rows(state).is_empty() and !state.rooms.is_empty()), || Html.p("No rooms match.", "missing"), || Engine.text("")),
				# The unread rooms scrolled out of view, which it scrolls to.
				Engine.when(
					model0.signal().map(|state| !Model.unread_out_of_view(state).is_empty()),
					|| Html.button_s(model0.signal().map(|state| "${Model.unread_out_of_view(state).len().to_str()} unread"), [Engine.class("unread-pill"), Html.aria_label("Show the unread rooms")], model0.update(Model.show_unread)),
					|| Engine.text(""),
				),
				Engine.when(model0.signal().map(Model.manages_channels), || Liton.archived_rooms(model0), || Engine.text("")),
			],
		)

	## Archived channels, under the rooms, to whoever may make rooms: shown,
	## each archived room's name and Restore, which brings it back at once.
	archived_rooms : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	archived_rooms = |model0| {
		shown = model0.signal().map(|state| state.archived_shown)
		Html.div(
			"rooms-archived",
			[
				Html.button("Archived channels", [Engine.class("rooms-archived-toggle"), Html.flag("aria-expanded", shown)], model0.update(Model.toggle_archived)),
				Engine.when(
					shown,
					||
						Html.ul(
							[Engine.class("room-list")],
							[
								Engine.each(
									model0.signal().map(Model.archived_listed).map(|drawn| Engine.Rows.distinct(drawn, |room| room.id)),
									|row| {
										model = model0.lift_row()
										Html.li(
											[Engine.class("room-row archived")],
											[
												Html.span_s(row.field(Liton.room_name), [Engine.class("room-name")]),
												Html.button_s(row.field(|_room| "Restore"), [Html.aria_label_s(row.field(|room| "Restore ${Liton.room_name(room)}"))], model.update_by(row.key(), |state, room_id| Model.ask_people(state, RestoreRoom({ room: room_id })))),
											],
										)
									},
								),
							],
						),
					|| Engine.text(""),
				),
				Engine.when(shown.map2(model0.signal(), |open, state| open and Model.archived_listed(state).is_empty()), || Html.p("No archived channels.", "missing"), || Engine.text("")),
			],
		)
	}

	## A heading of a kind of rooms, or a room's row.
	room_row : State(PaneCtx, Model.State), RowRef(PaneCtx, Model.RoomRow) -> Elem(Row(PaneCtx, Model.RoomRow))
	room_row = |model0, row| {
		model = model0.lift_row()
		room = row.field(|shown| shown.room)
		heading = row.field(|shown| shown.heading)
		opens = model.update_by(row.field(|shown| shown), |state, shown| if (shown.heading.is_empty()) Model.open(state, Room(shown.key)) else state)
		# One element, as a row of `each` must be.
		Html.li(
			[Engine.class_s(row.field(|shown| shown).map2(model.signal(), |shown, state| if (!shown.heading.is_empty()) "room-group" else Liton.joined_classes(Liton.room_row_class(shown.room), if (Model.focused(state, [Room]) == Room(shown.key)) "focused" else ""))), Engine.attr("data-part", "room")].concat(Liton.row_activates(opens)),
			[
				Engine.when(
					heading.map(|title| !title.is_empty()),
					|| Engine.text_s(heading),
					||
						Html.div(
							"room-line",
							[
								Html.button_s(room.map(Liton.room_name), [Engine.class("room-name"), Engine.ref_s(row.key().map(|room_id| "room-${room_id}")), Engine.on_seen({}, model.set_value_by(row.key(), |state, room_id, seen| Model.room_seen(state, room_id, seen.intersecting)))], opens),
								Html.span_s(room.map(|shown| Liton.room_unread(shown.kind, shown.unread)), [Engine.class("room-unread"), Engine.test_id("room-unread")]),
								Liton.join_controls(model, room),
							],
						),
				),
			],
		)
	}

	## A room's name as listed: a direct conversation's as it is, the
	## others' after #.
	room_name : Rooms.Room -> Str
	room_name = |room| if (room.kind == Direct) room.name else "#${room.name}"

	## A room's row: unread while it has messages you haven't read, and
	## muted while you aren't in it.
	room_row_class : Rooms.Room -> Str
	room_row_class = |room| {
		unread =
			match room.unread {
				Counted({ messages, .. }) => messages > 0
				Unknown => Bool.False
			}
		Str.join_with(["room-row", if (unread) "unread" else "", if (room.joined) "" else "not-joined"].drop_if(Str.is_empty), " ")
	}

	## Whether you are in a room, and Join or Leave it, which shows at once.
	join_controls : State(ctx, Model.State), Signal(ctx, Rooms.Room) -> Elem(ctx)
	join_controls = |model, room|
		Html.div(
			"room-join",
			[
				Html.span_s(room.map2(model.signal(), |shown, state| if (Model.joining(state, shown.id)) (if (shown.joined) "Joining…" else "Leaving…") else if (shown.joined) "" else "Not joined"), [Engine.class("room-joined")]),
				Html.button_s(room.map(|shown| if (shown.joined) "Leave" else "Join"), [Html.aria_label_s(room.map(|shown| if (shown.joined) "Leave #${shown.name}" else "Join #${shown.name}"))], model.update_by(room.map(|shown| shown.id), Model.toggle_joined)),
			],
		)

	## A room shown: its name and topic, Join or Leave, and its messages,
	## the newest at the bottom, with who is typing. A forum's are its posts.
	## A thread opened shows in the Thread pane, or without one, beside
	## them, or in their place in a narrow pane.
	room_opened : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	room_opened = |model, typed, id| {
		opened = id.map2(model.signal(), |pane_id, state| Model.room_pane(state, pane_id))
		room_id = opened.map(|shown| shown.room_id)
		shown = room_id.map2(model.signal(), |opened_id, state| Model.room_of(state, opened_id))
		beside = opened.map2(model.signal(), |{ root, .. }, state| !root.is_empty() and !Model.threads_apart(state))
		Html.div_s(
			shown.map2(beside, |room, threaded| Str.join_with(["room", if (room.kind == Forum) "forum" else "", if (threaded) "threaded" else ""].drop_if(Str.is_empty), " ")),
			[Html.div("room-main", Liton.room_main(model, typed, id, room_id, shown)), Engine.when(beside, || Liton.room_thread(model, typed, id, opened, "Thread"), || Engine.text(""))],
		)
	}

	## A Thread pane: the thread open in the room it follows, or where to
	## open one.
	thread_view : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	thread_view = |model, typed, id| {
		opened = id.map2(model.signal(), |pane_id, state| Model.room_pane(state, pane_id))
		Engine.when(opened.map(|{ root, .. }| root.is_empty()), || Html.p("Open a message's thread to show it here.", "missing"), || Liton.room_thread(model, typed, id, opened, ""))
	}

	## A room's controls, in its pane's header beside its name and topic:
	## its members, which show the Members pane, and its ⋯ menu.
	room_controls : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Rooms.Room) -> Elem(PaneCtx)
	room_controls = |model, id, shown|
		Html.div(
			"room-controls",
			[
				Engine.when(
					model.signal().map(|state| Model.panes(state).any(|pane| pane.widget == "members")),
					|| Html.button_s(shown.map2(model.signal(), |opened, state| Liton.members_text(Model.room_members_of(state, opened.id).len())), [Engine.class("room-members"), Html.flag("aria-pressed", model.signal().map(|state| Model.panes(state).any(|pane| pane.widget == "members" and Model.pane_visible(state, pane.id))))], model.update(Model.toggle_members)),
					|| Engine.text(""),
				),
				Liton.room_menu(model, id, shown),
			],
		)

	## A room's messages, who is typing and the agents working; and Join,
	## if you aren't in it, over its composer. Its pane's header names it.
	room_main : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str), Signal(PaneCtx, Str), Signal(PaneCtx, Rooms.Room) -> List(Elem(PaneCtx))
	room_main = |model, typed, id, room_id, shown| {
		messages = Engine.each(id.map2(model.signal(), |pane_id, state| Model.room_lines(state, pane_id)).map(|drawn| Engine.Rows.distinct(drawn, |line| line.id)), |row| Liton.room_message(model, id, row))
		Conversation.timeline(model, id, { class: "timeline room-timeline", part: "room", jump: "Jump to latest", earlier: Engine.const(Bool.False), loading: room_id.map2(model.signal(), |opened, state| !Model.room_loaded(state, opened, "")) }, [messages])
			.concat([
				Html.p_s(room_id.map2(model.signal(), |opened, state| Model.typing(state, opened, "")), [Engine.class("room-typing"), Engine.attr("role", "status"), Engine.test_id("room-typing")]),
				# The agents working in the room or its threads.
				Html.div(
					"agents-working",
					[
						Engine.each(room_id.map2(model.signal(), |opened, state| Model.agents_working(state, opened)).map(|drawn| Engine.Rows.distinct(drawn, |name| name)), |name| Liton.avatar(name.key().map(|agent_name| { initial: Model.initial_of(agent_name), agent: Bool.True }))),
						Html.span_s(room_id.map2(model.signal(), |opened, state| Liton.working_text(Model.agents_working(state, opened))), [Engine.attr("role", "status"), Engine.test_id("agents-working")]),
					],
				),
				# A room you aren't in, read before you join it.
				Engine.when(
					shown.map(|room| !room.joined),
					|| Html.div("room-preview", [Html.span_s(shown.map(|room| "You haven't joined ${Liton.room_name(room)}."), []), Liton.join_controls(model, shown)]),
					|| Engine.text(""),
				),
				Liton.room_composer(model, typed, id, Room, shown.map(|room| if (room.kind == Forum) "New post in #${room.name}" else "Message #${room.name}")),
			])
	}

	## A Members pane: the people and agents in the room it follows, each
	## with an avatar, an agent's marked, how present, their role and whose
	## agent each is; then the room's notes (`room_notes`).
	members_view : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	members_view = |model, id| {
		room_id = id.map2(model.signal(), |pane_id, state| Model.room_pane(state, pane_id).room_id)
		Engine.when(
			room_id.map(Str.is_empty),
			|| Html.p("Pick a room in Rooms to see who is in it.", "missing"),
			|| Html.div("room-members-pane", [Liton.member_list(model, room_id), Liton.room_notes(model, id, room_id)]),
		)
	}

	## The notes a room's members and agents keep of what was decided there,
	## which its agents are given in each thread: each by whom, with × to
	## delete it, and a field to add one, each change shown at once.
	room_notes : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	room_notes = |model, id, room_id| {
		key = id.map(|pane_id| "${pane_id}/note")
		Html.section(
			"Notes",
			"room-notes",
			[
				Html.h3("Notes", "room-notes-title"),
				Html.ul(
					[Engine.class("note-list"), Engine.attr("data-part", "notes")],
					[
						Engine.each(
							room_id.map2(model.signal(), |shown, state| Model.room_notes_shown(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |note| note.id)),
							|row|
								Html.li(
									[Engine.class_s(row.field(|note| if (note.pending) "note pending" else "note")), Engine.attr("data-part", "note")],
									[
										Html.span_s(row.field(|note| note.text), [Engine.class("note-text")]),
										Html.span_s(row.field(|note| note.by), [Engine.class("note-by")]),
										Liton.icon_button(row.field(|note| "Delete the note ${note.text}"), "icon dismiss", model.lift_row().update_by(row.field(|note| note.id).map2(room_id.lift_row(), |note_id, shown| { note_id, room_id: shown }), |state, { note_id, room_id: shown }| if (note_id.starts_with("saving-")) state else Model.ask_rooms(state, SaveNote({ room_id: shown, note_id, text: "" })))),
									],
								),
						),
					],
				),
				Html.div("compose-fields", [Html.text_input(Engine.const("New note"), "text", key.map2(model.signal(), |draft_key, state| Model.draft(state, draft_key)), [Engine.attr("placeholder", "A decision, such as: quotes are in euros")], model.set_value_by(key, Model.set_draft)), Html.button("Add note", [], model.update_by(id, Model.add_room_note))]),
			],
		)
	}

	## The people and agents of the room `room_id`, people first.
	member_list : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	member_list = |model, room_id|
		Html.ul(
			[Engine.class("member-list"), Engine.attr("data-part", "list")],
			[
				Engine.each(
					room_id.map2(model.signal(), |shown, state| Model.room_people(state, shown)).map(|drawn| Engine.Rows.distinct(drawn, |person| person.id)),
					|row|
						Html.li(
							[Engine.class_s(row.field(|person| if (person.agent) "member agent" else "member")), Engine.attr("data-part", "member")],
							[
								Liton.avatar(row.field(|person| { initial: person.initial, agent: person.agent })),
								Html.span_s(row.field(|person| person.name), [Engine.class("member-name")]),
								Html.span_s(row.field(|person| person.detail), [Engine.class("member-detail")]),
								Html.span_s(row.field(|person| person.presence), [Engine.class_s(row.field(|person| "presence ${person.presence}"))]),
							],
						),
				),
			],
		)

	## A person's round avatar, their initial, or an agent's square one
	## with a robot's badge, which a screen reader names.
	avatar : Signal(ctx, { initial : Str, agent : Bool }) -> Elem(ctx)
	avatar = |shown| Html.span_s(shown.map(|{ initial, .. }| initial), [Engine.class_s(shown.map(|{ agent, .. }| if (agent) "avatar agent" else "avatar")), Engine.attr("aria-hidden", "true")])

	## The thread a Room or Thread pane opened: its top-level message, its
	## replies and who is typing in it, and in a Room pane × to close it,
	## under `title`.
	room_thread : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str), Signal(PaneCtx, Model.RoomPane), Str -> Elem(PaneCtx)
	room_thread = |model, typed, id, opened, title| {
		# A Thread pane's header has its title and × in its place.
		header = if (title.is_empty()) [] else [Html.div("room-header", [Html.span_s(Engine.const(title), [Engine.class("room-title")]), Liton.icon_button(Engine.const("Close the thread"), "icon dismiss", model.update_by(id, |state, pane_id| Model.open_thread(state, { pane_id, root: "" })))])]
		replies = Engine.each(id.map2(model.signal(), |pane_id, state| Model.thread_lines(state, pane_id)).map(|drawn| Engine.Rows.distinct(drawn, |line| line.id)), |row| Liton.room_message(model, id, row))
		Html.section(
			if (title.is_empty()) "Thread messages" else title,
			"room-thread-pane",
			header
				.concat(Conversation.timeline(model, id.map(|pane_id| "${pane_id}/thread"), { class: "timeline room-timeline", part: "thread", jump: "Jump to latest reply", earlier: Engine.const(Bool.False), loading: opened.map2(model.signal(), |{ room_id, root, .. }, state| !Model.room_loaded(state, room_id, root)) }, [replies]))
				.concat([
					Html.p_s(opened.map2(model.signal(), |{ room_id, root, .. }, state| Model.typing(state, room_id, root)), [Engine.class("room-typing"), Engine.attr("role", "status"), Engine.test_id("thread-typing")]),
					Html.div("thread-progress", [Engine.each(id.map2(model.signal(), |pane_id, state| Model.thread_progress(state, pane_id)).map(|drawn| Engine.Rows.distinct(drawn, |shown| shown.member)), |row| Liton.agent_progress(model, id, row))]),
					Liton.room_composer(model, typed, id, Thread, Engine.const("Reply in the thread")),
				]),
		)
	}

	## An agent working in a thread: how long it has worked on its turn,
	## Stop, which shows it stopping at once, and its latest steps, the
	## latest first.
	agent_progress : State(PaneCtx, Model.State), Signal(PaneCtx, Str), RowRef(PaneCtx, Model.Progress) -> Elem(Row(PaneCtx, Model.Progress))
	agent_progress = |model0, id, row| {
		model = model0.lift_row()
		Html.div_attrs(
			[Engine.class("agent-progress"), Engine.attr("role", "status"), Html.aria_label_s(row.field(|shown| "${shown.name}'s progress"))],
			[
				Html.div(
					"agent-progress-header",
					[
						Html.span_s(row.field(|shown| shown.working), [Engine.class("agent-working")]),
						Html.button_s(row.field(|shown| if (shown.stopping) "Stopping…" else "Stop"), [Engine.class("stop-agent"), Html.aria_label_s(row.field(|shown| "Stop ${shown.name}")), Html.boolean("disabled", row.field(|shown| shown.stopping))], model.update_by(row.key().map2(id.lift_row(), |member, pane_id| { pane_id, member }), Model.stop_agent)),
					],
				),
				Html.ul(
					[Engine.class("agent-steps")],
					[Engine.each(row.field(|shown| shown.steps).map(|drawn| Engine.Rows.distinct(drawn, |step| step.key)), |step| Html.li([], [Engine.text_s(step.field(|shown| shown.text))]))],
				),
			],
		)
	}

	## The composer of a Rooms pane's room, or of the thread it opened, as
	## the chat's: Send shows the message at once as sending. A mention being
	## typed offers the room's members it may name. Files of any kind attach
	## to it as to the chat's, as `room:<draft key>`, and its mic dictates
	## as the chat's does.
	room_composer : State(PaneCtx, Model.State), State(PaneCtx, Conversation.Typed), Signal(PaneCtx, Str), [Room, Thread], Signal(PaneCtx, Str) -> Elem(PaneCtx)
	room_composer = |model, typed, id, place, placeholder| {
		key = id.map(|pane_id| if (place == Thread) "${pane_id}/thread" else pane_id)
		attaching = key.map(|draft_key| "room:${draft_key}")
		Conversation.composer(
			model,
			typed,
			key,
			{ form: if (place == Thread) "Reply in the thread" else "Send to the room", name: if (place == Thread) "Your reply" else "Your message", placeholder, send: Microphone.send(Room), completions: Model.mention_choices, shift_tab: Ignored },
			[Liton.attachments(model, attaching), Liton.attach_button_titled(attaching, "Attach files"), Microphone.controls(model, typed, key, Room), Conversation.send_button(if (place == Thread) "Send the reply" else "Send to the room")],
		)
	}

	## A message: its author's avatar, who wrote it, a person or an agent,
	## how long ago, and whether edited, all but under a message they wrote
	## just before (`Model.RoomLine`'s `continued`); its text as Markdown,
	## unless deleted; its reactions; its actions, as the pointer is over
	## it; and its thread's replies.
	room_message : State(PaneCtx, Model.State), Signal(PaneCtx, Str), RowRef(PaneCtx, Model.RoomLine) -> Elem(Row(PaneCtx, Model.RoomLine))
	room_message = |model0, id, row| {
		model = model0.lift_row()
		Html.li(
			[Engine.class_s(row.field(|line| Str.join_with(["room-message", if (line.agent) "agent" else "", if (line.continued) "continued" else "", if (line.deleted) "deleted" else "", if (line.failed) "failed" else if (line.status.is_empty()) "" else "pending"].drop_if(Str.is_empty), " "))), Engine.attr("data-part", "message")],
			[
				Liton.avatar(row.field(|line| { initial: line.initial, agent: line.agent })),
				Html.div(
					"room-meta",
					[
						Html.span_s(row.field(|line| line.author), [Engine.class("room-author")]),
						Html.span_s(row.field(|line| if (line.agent) "agent" else ""), [Engine.class("room-agent")]),
						Engine.element("time", [Engine.attr_s("datetime", row.field(|line| line.time)), Engine.attr_s("title", row.field(|line| line.time))], [Engine.text_s(row.field(|line| line.ago))]),
						Html.span_s(row.field(|line| if (line.edited and !line.deleted) "edited" else ""), [Engine.class("room-edited")]),
					],
				),
				Engine.when(
					row.field(|line| line.deleted),
					|| Html.p("This message was deleted.", "room-deleted"),
					|| Liton.markdown(model, row.key().map2(id.lift_row(), |message_id, pane_id| "${pane_id}/${message_id}"), row.field(|line| line.text).map2(id.lift_row().map2(model.signal(), Model.mention_classes), |text, names| Markdown.mentions(Markdown.blocks(text), names))),
				),
				Liton.room_files(model, row.field(|line| if (line.deleted) [] else line.files)),
				# An agent's message saying why it couldn't answer asks it again.
				Engine.when(
					row.field(|line| line.retry != ""),
					|| Html.button_s(row.field(|line| line.retry), [Engine.class("retry-reply"), Html.boolean("disabled", row.field(|line| line.retry != "Retry"))], model.update_by(row.key().map2(id.lift_row(), |message_id, pane_id| { pane_id, message_id }), Model.retry_reply)),
					|| Engine.text(""),
				),
				Html.div(
					"room-reactions",
					[
						Engine.each(
							row.field(|line| line.reactions).map(|drawn| Engine.Rows.distinct(drawn, |reaction| reaction.emoji)),
							|reaction|
								Html.button_s(
									reaction.field(|shown| "${shown.emoji} ${shown.count.to_str()}"),
									[Engine.class_s(reaction.field(|shown| if (shown.pending) "reaction pending" else "reaction")), Html.flag("aria-pressed", reaction.field(|shown| shown.mine)), Html.aria_label_s(reaction.field(|shown| if (shown.mine) "Take back ${shown.emoji}" else "React with ${shown.emoji}"))],
									model.lift_row().update_by(reaction.field(|shown| shown).map2(row.key().lift_row().map2(id.lift_row().lift_row(), |message_id, pane_id| { message_id, pane_id }), |shown, { message_id, pane_id }| { pane_id, message_id, emoji: shown.emoji, mine: shown.mine }), Model.toggle_reaction),
								),
						),
					],
				),
				# Over the message as the pointer is, or a key focuses in it:
				# the reactions no one has made yet, Reply in its thread, and
				# Copy link. Absolute, so hidden it leaves no gap.
				Engine.when(
					row.field(|line| !line.deleted and line.status.is_empty()),
					||
						Html.div(
							"message-actions",
							[
								Engine.each(
									row.field(|line| Liton.reaction_choices.drop_if(|emoji| line.reactions.any(|reaction| reaction.emoji == emoji))).map(|drawn| Engine.Rows.distinct(drawn, |emoji| emoji)),
									|choice| Html.button_s(choice.key(), [Engine.class("react"), Html.aria_label_s(choice.key().map(|emoji| "React with ${emoji}"))], model.lift_row().update_by(choice.key().map2(row.key().lift_row().map2(id.lift_row().lift_row(), |message_id, pane_id| { message_id, pane_id }), |emoji, { message_id, pane_id }| { pane_id, message_id, emoji, mine: Bool.False }), Model.toggle_reaction)),
								),
								Engine.when(row.field(|line| line.threaded), || Html.button("Reply", [Engine.class("reply"), Html.aria_label("Reply in the thread")], model.update_by(row.key().map2(id.lift_row(), |root, pane_id| { pane_id, root }), Model.open_thread)), || Engine.text("")),
								Html.button_s(row.key().map2(model.signal(), |message_id, state| if (state.copied == "link:${message_id}") "Copied" else "Copy link"), [Engine.class("copy-link"), Html.aria_label("Copy link")], model.update_by(row.key().map2(id.lift_row(), |message_id, pane_id| { message_id, pane_id }), Model.copy_link)),
							],
						),
					|| Engine.text(""),
				),
				Conversation.sent_state(
					{ status: row.field(|line| line.status), failed: row.field(|line| line.failed), test_id: "room-sent-status" },
					[
						{ label: "Retry", handler: model.update_by(row.field(|line| { serial: line.serial, again: Bool.True }), Model.resend) },
						{ label: "Discard", handler: model.update_by(row.field(|line| { serial: line.serial, again: Bool.False }), Model.resend) },
					],
				),
				Engine.when(
					row.field(|line| line.threaded and line.status.is_empty() and (line.replies > 0 or !line.working.is_empty())),
					||
						Html.div(
							"room-thread",
							[
								Engine.each(row.field(|line| line.participants).map(|drawn| Engine.Rows.distinct(drawn, |person| person.name)), |person| Liton.avatar(person.field(|shown| { initial: shown.initial, agent: shown.agent }))),
								Html.button_s(row.field(Liton.replies_text), [Engine.test_id("room-replies")], model.update_by(row.key().map2(id.lift_row(), |root, pane_id| { pane_id, root }), Model.open_thread)),
								Html.span_s(
									row.key().map2(id.lift_row(), |root, pane_id| { pane_id, root }).map2(model.signal(), |asked, state| Model.thread_mentions(state, asked)).map(|count| if (count == 0) "" else "@${count.to_str()}"),
									[Engine.class("room-unread thread-unread"), Engine.attr("title", "Replies for you"), Engine.test_id("thread-unread")],
								),
								Html.span_s(row.field(|line| if (line.working.is_empty()) "" else "working"), [Engine.class("working-badge"), Engine.attr_s("title", row.field(|line| "${line.working} working in the thread")), Engine.test_id("thread-working")]),
								Html.span_s(row.field(|line| line.last_reply), [Engine.class("room-last-reply")]),
							],
						),
					|| Engine.text(""),
				),
			],
		)
	}

	## "Scout is working", "Scout and Patch are working", or "" for none.
	working_text : List(Str) -> Str
	working_text = |names|
		match names {
			[] => ""
			[one] => "${one} is working"
			_ => "${Str.join_with(names.drop_last(1), ", ")} and ${names.last() ?? ""} are working"
		}

	## A room's ⋯ menu: Copy link, which copies the room as its context
	## names it, and Leave or Join, each closing it.
	room_menu : State(PaneCtx, Model.State), Signal(PaneCtx, Str), Signal(PaneCtx, Rooms.Room) -> Elem(PaneCtx)
	room_menu = |model, id, room| {
		# Named after its pane, which keeps it open as it is focused.
		key = id.map(|pane_id| "${pane_id} room")
		Menu.menu(
			model,
			key,
			"pane-menu room-menu",
			[Engine.class("icon menu-toggle"), Html.aria_label("Room actions"), Engine.attr("title", "Room actions")],
			"",
			[],
			[
				Menu.item(Engine.const("link"), room.map(|shown| "Copy link to ${Liton.room_name(shown)}"), model.update_by(room.map(|shown| shown.id), |state, room_id| { ..Model.copy_room_link(state, room_id), menu: "" })),
				Menu.item(room.map(|shown| if (shown.joined) "leave" else "join"), room.map(|shown| if (shown.joined) "Leave ${Liton.room_name(shown)}" else "Join ${Liton.room_name(shown)}"), model.update_by(room.map(|shown| shown.id), |state, room_id| { ..Model.toggle_joined(state, room_id), menu: "" })),
				# To whoever may make rooms: rename, edit or delete it, and add
				# an agent to it in Settings → People.
				Engine.when(
					model.signal().map(Model.manages_channels),
					||
						Html.div(
							"menu-group",
							[
								Menu.item(Engine.const("rename"), Engine.const("Edit channel"), model.update_by(room.map(|shown| shown.id), |state, room_id| Model.open_channel(state, Editing(room_id)))),
								Menu.item(Engine.const("new-agent"), room.map(|shown| "Add a bot to ${Liton.room_name(shown)}"), model.update_by(room.map(|shown| shown.id), Model.add_agent_to)),
								Menu.item(Engine.const("delete"), Engine.const("Delete channel"), model.update_by(room.map(|shown| shown.id), |state, room_id| Model.open_channel(state, Deleting(room_id)))),
							],
						),
					|| Engine.text(""),
				),
			],
		)
	}

	## "1 member" or "3 members".
	members_text : U64 -> Str
	members_text = |count| if (count == 1) "1 member" else "${count.to_str()} members"

	## The reactions a message offers to make: a +, as a like, and two more.
	reaction_choices : List(Str)
	reaction_choices = ["+", "👀", "🎉"]

	## A thread's replies and who replied, as "2 replies · Scout, Ada", or
	## "Thread" while an agent works on its first.
	replies_text : Model.RoomLine -> Str
	replies_text = |line|
		match line.replies {
			0 => "Thread"
			1 => "1 reply · ${line.repliers}"
			count => "${count.to_str()} replies · ${line.repliers}"
		}

	## What a room's row counts: the mentions of you, as "@1", or in a
	## direct conversation, the messages unread.
	room_unread : Rooms.Kind, [Counted({ messages : U32, mentions : U32 }), Unknown] -> Str
	room_unread = |kind, unread|
		match unread {
			Counted({ mentions, .. }) if mentions > 0 => "@${mentions.to_str()}"
			Counted({ messages, .. }) if kind == Direct and messages > 0 => messages.to_str()
			_ => ""
		}

	## The providers and transformers, each with what it offers.
	capabilities : State(PaneCtx, Model.State) -> Elem(PaneCtx)
	capabilities = |model|
		Html.pre_s(
			model.signal().map(
				|state|
					Str.join_with(
						state.providers
							.map(|provider| "${provider.name} (${provider.id})\n${Str.join_with(provider.capabilities.map(|id| "  ${Capability.to_str(id)}"), "\n")}")
							.concat(state.transformers.map(|transformer| "${transformer.name} (${transformer.id})\n  ${Capability.to_str(transformer.offers)} from ${Str.join_with(transformer.uses.map(Capability.to_str), ", ")}")),
						"\n\n",
					),
			),
			[Engine.class("manifest"), Engine.attr("data-part", "manifest")],
		)

	## How a session's status reads, such as "idle".
	status_text : Chat.Status -> Str
	status_text = |status|
		match status {
			Idle => "idle"
			Running => "running"
			AwaitingPermission => "waiting for you"
			Finished => "finished"
			Failed(reason) => "failed: ${reason}"
		}

	## A tool call as one muted line, its tool and the first line of its
	## input, which opens on the rest of its input and its output, all but
	## the output's first lines folded away, and is `open` at first or not.
	## It shimmers while running and is red once failed; the state's word is
	## for screen readers.
	tool_card : Signal(ctx, Model.ToolCard), Signal(ctx, Bool) -> Elem(ctx)
	tool_card = |card, open| {
		state = card.map(|shown| Liton.tool_state(shown.state))
		input = card.map(|shown| shown.input.split_first("\n") ?? { before: shown.input, after: "" })
		Engine.element(
			"details",
			[Engine.class_s(state.map(|name| "tool-card ${name}")), Engine.attr("data-part", "tool-card"), Html.boolean("open", open)],
			[
				Engine.element(
					"summary",
					[Engine.class("tool-line")],
					[
						Html.span_s(card.map(|shown| shown.tool), [Engine.class("tool-name")]),
						Html.span_s(input.map(|lines| lines.before), [Engine.class("tool-target")]),
						Html.span_s(state, [Engine.class("tool-state"), Engine.test_id("tool-state")]),
					],
				),
				Html.pre_s(input.map(|lines| lines.after), [Engine.class("tool-input")]),
				Html.pre_s(card.map(|shown| shown.output), [Engine.class("tool-output")]),
				Engine.when(
					card.map(|shown| !shown.folded.is_empty()),
					||
						Engine.element(
							"details",
							[Engine.class("tool-more")],
							[
								Engine.element("summary", [], [Engine.text_s(card.map(|shown| "${shown.folded.split_on("\n").len().to_str()} more lines"))]),
								Html.pre_s(card.map(|shown| shown.folded), [Engine.class("tool-output")]),
							],
						),
					|| Engine.text(""),
				),
			],
		)
	}

	## A fold's line, which opens it or closes it again. Like a tool call's,
	## it shimmers while one under it runs and is red if one failed.
	fold_line : State(ctx, Model.State), Signal(ctx, Str), Signal(ctx, Model.Fold) -> Elem(ctx)
	fold_line = |model, id, fold|
		Html.button_s(
			fold.map(|shown| shown.summary),
			[
				Engine.attr("type", "button"),
				Engine.class_s(fold.map(|shown| "fold-line ${Liton.tool_state(shown.state)}")),
				Html.flag("aria-expanded", fold.map(|shown| shown.open)),
			],
			model.update_by(fold.map2(id, |shown, pane_id| { pane_id, key: shown.key }), Model.toggle_fold),
		)

	## How a tool call's state reads, such as "running".
	tool_state : [Running, Done, Failed] -> Str
	tool_state = |state|
		match state {
			Running => "running"
			Done => "done"
			Failed => "failed"
		}

	## A message's text, which shows as Markdown.
	message : Chat.Event -> Try(Str, [NotMessage])
	message = |event|
		match event {
			UserMessage({ text, .. }) | AgentMessage({ text }) => Ok(text)
			_ => Err(NotMessage)
		}

	## Markdown's blocks as elements (ui/Markdown.roc), each code block's
	## Copy keyed under `key`.
	markdown : State(ctx, Model.State), Signal(ctx, Str), Signal(ctx, List(Markdown.Block)) -> Elem(ctx)
	markdown = |model0, key0, blocks|
		Html.div(
			"markdown",
			[
				Engine.each(
					blocks.map(|drawn| Engine.Rows.distinct(drawn, |block| block.key)),
					|row| {
						model = model0.lift_row()
						key = key0.lift_row().map2(row.key(), |entry, index| "${entry}/${index}")
						attrs = |name| [Engine.class(name)]
						Html.div_attrs(
							[Engine.class_s(row.field(|block| if (block.quote > 0) "md-block quoted" else "md-block")), Engine.attr_s("style", row.field(|block| "--indent: ${block.indent.to_str()}"))],
							[
								Engine.switch(
									row.field(|block| block.kind),
									[Paragraph, Heading, Code, List, Rule, Table],
									|kind|
										match kind {
											Table =>
												Html.div(
													"md-table",
													[
														Engine.element(
															"table",
															[],
															[
																Engine.element("thead", [], [Engine.element("tr", [], [Liton.cells("th", "columnheader", row.field(|block| block.table.head))])]),
																Engine.element(
																	"tbody",
																	[],
																	[Engine.each(row.field(|block| block.table.rows.map_with_index(|row_cells, index| { index: index.to_str(), row_cells })).map(|drawn| Engine.Rows.distinct(drawn, |keyed| keyed.index)), |table_row| Engine.element("tr", [], [Liton.cells("td", "cell", table_row.field(|keyed| keyed.row_cells))]))],
																),
															],
														),
													],
												)
											Paragraph => Engine.element("p", attrs("md-p"), [Liton.spans(row.field(|block| block.spans))])
											Heading => Engine.element("p", attrs("md-h").concat([Engine.attr("role", "heading"), Engine.attr_s("aria-level", row.field(|block| block.level.to_str()))]), [Liton.spans(row.field(|block| block.spans))])
											Rule => Engine.element("hr", attrs("md-rule"), [])
											Code => Liton.code_block(model, key, row.field(|block| block.code), attrs("md-code"))
											List =>
												Engine.element(
													"ul",
													attrs("md-list"),
													[
														Engine.each(
															row.field(|block| block.items.map_with_index(|item, index| { index: index.to_str(), item })).map(|drawn| Engine.Rows.distinct(drawn, |keyed| keyed.index)),
															|item| Html.li([Engine.class("md-item"), Engine.attr_s("style", item.field(|keyed| "--depth: ${keyed.item.depth.to_str()}"))], [Html.span_s(item.field(|keyed| keyed.item.marker), [Engine.class("md-marker")]), Engine.element("span", [], [Liton.spans(item.field(|keyed| keyed.item.spans))])]),
														),
													],
												)
										},
								),
							],
						)
					},
				),
			],
		)

	## A table row's cells, `tag` elements of `role`, each aligned as its
	## column is.
	cells : Engine.Tag, Str, Signal(ctx, List(Markdown.Cell)) -> Elem(ctx)
	cells = |tag, role, listed|
		Engine.each(
			listed.map(|shown| shown.map_with_index(|cell, index| { index: index.to_str(), cell })).map(|drawn| Engine.Rows.distinct(drawn, |keyed| keyed.index)),
			|cell| Engine.element(tag, [Engine.attr("role", role), Engine.class_s(cell.field(|keyed| if (keyed.cell.align.is_empty()) "md-cell" else "md-cell align-${keyed.cell.align}"))], [Liton.spans(cell.field(|keyed| keyed.cell.spans))]),
		)

	## Inline Markdown: text, set as its class says, links, which open in a
	## new tab, and images the daemon keeps, each a link to itself.
	spans : Signal(ctx, List(Markdown.Span)) -> Elem(ctx)
	spans = |listed|
		Engine.each(
			listed.map(|shown| shown.map_with_index(|span, index| { index: index.to_str(), span })).map(|drawn| Engine.Rows.distinct(drawn, |keyed| keyed.index)),
			|row|
				Engine.element(
					"span",
					[Engine.class_s(row.field(|keyed| keyed.span.class))],
					[
						Engine.when(
							row.field(|keyed| !keyed.span.href.is_empty()),
							||
								Engine.element(
									"a",
									[Engine.attr_s("href", row.field(|keyed| keyed.span.href)), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener noreferrer")],
									[
										Engine.when(
											row.field(|keyed| keyed.span.class == "image"),
											|| Engine.element("img", [Engine.attr_s("src", row.field(|keyed| keyed.span.href)), Engine.attr_s("alt", row.field(|keyed| keyed.span.text)), Engine.test_id("markdown-image")], []),
											|| Engine.text_s(row.field(|keyed| keyed.span.text)),
										),
									],
								),
							|| Engine.text_s(row.field(|keyed| keyed.span.text)),
						),
					],
				),
		)

	## A code block: its language and Copy, which says Copied at once, over
	## its highlighted lines.
	code_block : State(ctx, Model.State), Signal(ctx, Str), Signal(ctx, { language : Str, text : Str, lines : List(List(Highlight.Token)) }), List(Engine.Attr(ctx)) -> Elem(ctx)
	code_block = |model, key, code, attrs|
		Html.div_attrs(
			attrs,
			[
				Html.div(
					"md-code-bar",
					[
						Html.span_s(code.map(|shown| shown.language), [Engine.class("md-language")]),
						Html.button_s(key.map2(model.signal(), |copying, state| if (state.copied == copying) "Copied" else "Copy"), [Engine.class("copy"), Engine.attr("title", "Copy the code")], model.update_by(key.map2(code, |copying, shown| { key: copying, text: shown.text }), Model.copy)),
					],
				),
				Engine.element(
					"pre",
					[],
					[
						Engine.element(
							"code",
							[],
							[
								Engine.each(
									code.map(|shown| shown.lines.map_with_index(|tokens, index| { index: index.to_str(), tokens })).map(|drawn| Engine.Rows.distinct(drawn, |keyed| keyed.index)),
									|line| Liton.highlighted(Engine.const("line"), line.field(|keyed| keyed.tokens)),
								),
							],
						),
					],
				),
			],
		)

	## An event as one line of text.
	describe : Chat.Event -> Str
	describe = |event|
		match event {
			UserMessage({ text, .. }) => text
			AgentMessage({ text }) => text
			ToolCall({ tool, input, .. }) => "${tool}: ${input}"
			ToolResult({ output, .. }) => output
			PermissionRequested({ tool, description, .. }) => "asks to ${tool}: ${description}"
			PermissionAnswered({ allowed, .. }) => if (allowed) "allowed" else "denied"
			StatusChanged(status) => Liton.status_text(status)
			TurnEnded({ started, ended }) => Model.worked(started ?? "", ended)
		}

	## What a request on its way shows: a message's text, or "Allowing…" or
	## "Denying…".
	sent_text : Chat.Request -> Str
	sent_text = |request|
		match request {
			SendMessage({ text, .. }) => text
			AnswerPermission({ allowed, .. }) => if (allowed) "Allowing…" else "Denying…"
			_ => ""
		}

	## What a message on its way attaches, as "📎 shot.png, notes.md", "" for
	## nothing.
	sent_attachments : Chat.Request -> Str
	sent_attachments = |request|
		match request {
			SendMessage({ attachments: Ok(attached), .. }) if !attached.is_empty() => "📎 ${Str.join_with(attached.map(Model.attachment_name), ", ")}"
			_ => ""
		}

	## The files a user's message was sent with.
	files_of : Chat.Event -> List(Chat.Attached)
	files_of = |event|
		match event {
			UserMessage({ attachments: Ok(files), .. }) => files
			_ => []
		}

	## A sent file's id, name, and whether it is an image.
	file_facts : Chat.Attached -> { id : Str, name : Str, image : Bool }
	file_facts = |file|
		match file {
			Image({ id, name, .. }) => { id, name, image: Bool.True }
			Text({ id, name }) | File({ id, name, .. }) => { id, name, image: Bool.False }
		}

	## The files a message was sent with, each an image's thumbnail or another
	## file's name, which opens the file, full size, in a new tab, or downloads
	## a PDF.
	sent_files : Signal(ctx, List(Chat.Attached)) -> Elem(ctx)
	sent_files = |files| Liton.files_shown(files.map(|shown| shown.map(Liton.file_facts).map(|file| { key: file.id, name: file.name, href: "/liton/v1/attachments/${file.id}", image: file.image })))

	## Files a message carries, each an image's thumbnail or another file's
	## name, which opens or downloads it at `href` in a new tab; one with
	## no `href`, on its way, shows its name alone.
	files_shown : Signal(ctx, List({ key : Str, name : Str, href : Str, image : Bool })) -> Elem(ctx)
	files_shown = |files|
		Engine.when(
			files.map(|shown| !shown.is_empty()),
			||
				Html.div(
					"sent-files",
					[
						Engine.each(
							files.map(|drawn| Engine.Rows.distinct(drawn, |file| file.key)),
							|row| {
								href = row.field(|file| file.href)
								name = row.field(|file| file.name)
								# One element a row, as Engine.each needs.
								Engine.element(
									"span",
									[Engine.class("sent-file-slot")],
									[
										Engine.when(
											row.field(|file| file.href.is_empty()),
											|| Html.span_s(name.map(|shown| "📄 ${shown}"), [Engine.class("sent-file sent-file-name")]),
											||
												Engine.element(
													"a",
													[Engine.attr_s("href", href), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener"), Engine.class_s(row.field(|file| if (file.image) "sent-file image" else "sent-file")), Engine.attr_s("title", name), Html.aria_label_s(name.map(|shown| "Open ${shown}"))],
													[
														Engine.when(
															row.field(|file| file.image),
															|| Engine.element("img", [Engine.attr_s("src", href), Engine.attr_s("alt", name), Engine.attr("loading", "lazy"), Engine.class("sent-thumb"), Engine.test_id("sent-thumb")], []),
															|| Html.span_s(name.map(|shown| "📄 ${shown}"), [Engine.class("sent-file-name")]),
														),
													],
												),
										),
									],
								)
							},
						),
					],
				),
			|| Engine.text(""),
		)

	## The files of its session's workspace an agent's reply links
	## (`Model.linked_files`), each by its name and size, with Open where a
	## browser shows it, in a new tab, and Download.
	linked_files : Signal(ctx, List({ path : Str, name : Str, size : Str, download : Str, open : Str })) -> Elem(ctx)
	linked_files = |files|
		Engine.when(
			files.map(|shown| !shown.is_empty()),
			||
				Html.div(
					"linked-files",
					[
						Engine.each(
							files.map(|drawn| Engine.Rows.distinct(drawn, |file| file.path)),
							|row| {
								name = row.field(|file| file.name)
								Html.div_attrs(
									[Engine.class("linked-file"), Engine.test_id("linked-file")],
									[
										Html.span_s(name.map(|shown| "📄 ${shown}"), [Engine.class("linked-file-name"), Engine.attr_s("title", row.field(|file| file.path))]),
										Html.span_s(row.field(|file| file.size), [Engine.class("linked-file-size")]),
										Engine.when(
											row.field(|file| !file.open.is_empty()),
											|| Engine.element("a", [Engine.attr_s("href", row.field(|file| file.open)), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener"), Engine.class("linked-file-action"), Html.aria_label_s(name.map(|shown| "Open ${shown}"))], [Engine.text("Open")]),
											|| Engine.text(""),
										),
										Engine.element("a", [Engine.attr_s("href", row.field(|file| file.download)), Engine.attr_s("download", name), Engine.class("linked-file-action"), Html.aria_label_s(name.map(|shown| "Download ${shown}"))], [Engine.text("Download")]),
									],
								)
							},
						),
					],
				),
			|| Engine.text(""),
		)

	## The files a room's message carries, a file in several formats as one
	## item (`Model.file_groups`), "📄 leads — xlsx · pdf · docx": an image
	## as its thumbnail, which opens it; a file the daemon previews as a
	## button that shows it in place under the message, or hides it, with
	## ↓ to download it; and any other by its name, which downloads it. One
	## on its way shows its name alone.
	room_files : State(ctx, Model.State), Signal(ctx, List({ key : Str, name : Str, href : Str, image : Bool })) -> Elem(ctx)
	room_files = |model, files| {
		chips = files.map(
			|shown|
				Model.file_groups(shown).join_map(
					|group| {
						several = group.formats.len() > 1
						group.formats.map_with_index(|format, index| { key: format.key, name: format.name, href: format.href, preview: format.preview, image: format.image, label: if (several) format.extension else "📄 ${format.name}", lead: if (!several) "" else if (index == 0) "📄 ${group.name} —" else "·" })
					},
				),
		)
		previewed = chips.map2(model.signal(), |listed, state| listed.find_first(|chip| chip.key == state.room_file_shown and chip.preview != "").map_ok(|chip| { name: chip.name, preview: chip.preview }) ?? { name: "", preview: "" })
		Engine.when(
			chips.map(|listed| !listed.is_empty()),
			||
				Html.div(
					"room-files",
					[
						Html.div(
							"sent-files",
							[
								Engine.each(
									chips.map(|drawn| Engine.Rows.distinct(drawn, |chip| chip.key)),
									|row| {
										name = row.field(|chip| chip.name)
										href = row.field(|chip| chip.href)
										Engine.element(
											"span",
											[Engine.class("room-file"), Engine.attr("data-part", "file")],
											[
												Html.span_s(row.field(|chip| chip.lead), [Engine.class("room-file-lead")]),
												Engine.when(
													row.field(|chip| chip.href.is_empty()),
													|| Html.span_s(row.field(|chip| chip.label), [Engine.class("sent-file sent-file-name")]),
													||
														Engine.when(
															row.field(|chip| chip.preview.is_empty()),
															||
																Engine.element(
																	"a",
																	[Engine.attr_s("href", href), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener"), Engine.class_s(row.field(|chip| if (chip.image) "sent-file image" else "sent-file")), Engine.attr_s("title", name), Html.aria_label_s(name.map(|shown| "Open ${shown}"))],
																	[
																		Engine.when(
																			row.field(|chip| chip.image),
																			|| Engine.element("img", [Engine.attr_s("src", href), Engine.attr_s("alt", name), Engine.attr("loading", "lazy"), Engine.class("sent-thumb"), Engine.test_id("sent-thumb")], []),
																			|| Html.span_s(row.field(|chip| chip.label), [Engine.class("sent-file-name")]),
																		),
																	],
																),
															||
																Html.div(
																	"sent-file",
																	[
																		Html.button_s(row.field(|chip| chip.label), [Engine.class("sent-file-name file-show"), Html.flag("aria-pressed", row.key().map2(model.lift_row().signal(), |key, state| state.room_file_shown == key)), Html.aria_label_s(name.map(|shown| "Show ${shown}"))], model.lift_row().update_by(row.key(), Model.toggle_room_file)),
																		Engine.element("a", [Engine.attr_s("href", href), Engine.attr("target", "_blank"), Engine.attr("rel", "noopener"), Engine.class("file-download"), Engine.attr_s("title", name.map(|shown| "Download ${shown}")), Html.aria_label_s(name.map(|shown| "Download ${shown}"))], [Engine.text("↓")]),
																	],
																),
														),
												),
											],
										)
									},
								),
							],
						),
						Engine.when(
							previewed.map(|shown| !shown.preview.is_empty()),
							|| Engine.element("iframe", [Engine.attr_s("src", previewed.map(|shown| shown.preview)), Engine.attr_s("title", previewed.map(|shown| "Preview of ${shown.name}")), Engine.class("file-preview"), Engine.test_id("file-preview")], []),
							|| Engine.text(""),
						),
					],
				),
			|| Engine.text(""),
		)
	}

	## A chat composer's attachments, each an image's thumbnail or a text
	## file's name, with × to take it off.
	attachments : State(PaneCtx, Model.State), Signal(PaneCtx, Str) -> Elem(PaneCtx)
	attachments = |model, id|
		Html.div(
			"composer-attachments",
			[
				Engine.each(
					id.map2(model.signal(), |pane_id, state| Model.attachments_of(state, pane_id)).map(|drawn| Engine.Rows.distinct(drawn, |kept| kept.id.to_str())),
					|row| {
						name = row.field(|kept| Model.attachment_name(kept.attachment))
						Html.div(
							"attachment",
							[
								Engine.when(
									row.field(|kept| Model.image_source(kept.attachment).is_ok()),
									|| Engine.element("img", [Engine.attr_s("src", row.field(|kept| Model.image_source(kept.attachment) ?? "")), Engine.attr_s("alt", name), Engine.class("attachment-thumb")], []),
									|| Html.span_s(name, [Engine.class("attachment-name")]),
								),
								Html.button_s(Engine.const("×"), [Html.aria_label_s(name.map(|shown| "Remove ${shown}"))], model.lift_row().update_by(row.field(|kept| kept.id), Model.detach)),
							],
						)
					},
				),
			],
		)

	## A chat composer's Attach button: a file picker, which the page reads
	## (`Ports.attach`) as it does files dropped on or pasted into the
	## composer.
	attach_button : Signal(PaneCtx, Str) -> Elem(PaneCtx)
	attach_button = |id| Liton.attach_button_titled(id, "Attach images or text files")

	## An Attach button, titled `title` for what it takes.
	attach_button_titled : Signal(PaneCtx, Str), Str -> Elem(PaneCtx)
	attach_button_titled = |id, title|
		Engine.element(
			"label",
			[Engine.class("attach"), Engine.attr("title", title)],
			[
				Engine.element("input", [Engine.attr("type", "file"), Engine.attr("multiple", ""), Engine.attr_s("data-attach", id), Engine.class("attach-input")], []),
				Html.span_s(Engine.const("Attach"), [Engine.class("attach-label")]),
			],
		)

	## A message's state; an answer's is in its text.
	sent_status : Model.Sent -> Str
	sent_status = |sent|
		match sent.request {
			SendMessage(_) => if (sent.failed.is_empty()) "Sending…" else "Not sent: ${sent.failed}"
			_ => ""
		}

	## The classes of a request on its way, as its timeline entry.
	sent_class : Model.Sent -> Str
	sent_class = |sent|
		match sent.request {
			SendMessage(_) => if (sent.failed.is_empty()) "entry user pending" else "entry user failed"
			_ => "entry answer pending"
		}

	## The classes of a timeline entry, by its event.
	entry_class : Chat.Event -> Str
	entry_class = |event|
		match event {
			UserMessage(_) => "entry user"
			AgentMessage(_) => "entry agent"
			ToolCall(_) => "entry tool"
			ToolResult({ failed, .. }) => if (failed) "entry result failed" else "entry result"
			PermissionRequested(_) => "entry permission"
			PermissionAnswered(_) => "entry answer"
			StatusChanged(_) => "entry status"
			TurnEnded(_) => "entry turn-end"
		}
}
