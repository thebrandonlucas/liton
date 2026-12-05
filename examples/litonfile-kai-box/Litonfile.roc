## A Kai box's setup, for a client's staff: rooms, an Inbox of the agents'
## replies they approve, and Tickets, the office's own work, in the Sky
## theme. Its staff hold a role that keeps them to these, their UI locked,
## and its agents roles of their own; the owner, an
## operator, signs in on the box with `liton pair`.
##
## The box's agents answer in its rooms from chat sessions of a Paseo the
## box runs (liton.nix). The owner adds each in Settings → People, Add
## agent: its name, its rooms, the workspace and kind of agent it answers
## from, its instructions, its role, and whether staff approve its
## replies. A mention of it there then gets its answer in the thread, or,
## approved by staff, once one of them approves it from their Inbox, where
## attention.v1 shows the replies held. Its role, `agent` unless picked
## otherwise, here uses the office's tickets as well as the rooms, as the
## agent itself, so "file that as a ticket" files it, and "is there a
## ticket for that?" finds it, with what became of it. It searches and
## fetches the web (`web`) when that helps it answer.
##
## Tickets is liton's Board: staff write tickets in the box's own
## projects, work on them, and Start an agent on one, in the repo its
## project names, which they watch in the ticket's chat.
##
## Feedback is a Board of the box's Feedback project (prefix FB), which the
## box starts with: staff file bugs and wishes about liton itself there,
## and see what becomes of them. It reaches whoever builds the box's liton
## without the box contacting them: their liton subscribes to it
## (docs/protocol.md, Federation), holding the role `vendor`, which keeps it
## to Feedback's tickets. To hand it over, the box's operator runs
## `liton invite --agent --role vendor "Builders' liton"` on the box and
## gives the builder the link it prints. Opened, it gives a token, and the
## builder adds the box under Settings → Hosts with it as its password.
## Their liton then shows its tickets as `<box>/FB-1` on its Customer
## feedback Board, files them in its own projects, and tells the box how
## they go.
## `liton setup examples/litonfile-kai-box/Litonfile.roc` evaluates it into
## the liton.setup.json the box's services.liton.setupFile names (liton.nix).
app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	setup: "../../setup/main.roc",
}

import pf.Stdout
import setup.Default
import setup.Setup

## The box's own tickets: liton's Board, named for what it holds.
tickets : Setup.Preset
tickets = { ..Default.board, name: "Tickets" }

## The box's Feedback project, a Board showing it alone.
feedback : Setup.Preset
feedback = {
	name: "Feedback",
	snapshot: {
		..Default.board.snapshot,
		grid: Default.with_tiles(Default.board.snapshot.grid, |tile| { ..tile, panes: tile.panes.map(|pane| if (pane.widget == "board") { ..pane, options: [{ key: "scope", value: "Feedback" }] } else pane) }),
	},
}

setup : Setup.Declared
setup = {
	..Setup.empty,
	presets: [Default.rooms, Default.inbox, tickets, feedback],
	default_preset: Default.rooms.name,
	themes: [Default.sky],
	default_theme: Default.sky.name,
	deck: [Default.rooms.name, Default.inbox.name, tickets.name, feedback.name],
	transformers: ["attention"],
	roles: [
		{ name: "staff", capabilities: ["rooms.v1", "voice.v1", "attention.v1", "tickets.v1", "chat.v1", "workspaces.v1"], presets: [Default.rooms.name, Default.inbox.name, tickets.name, feedback.name], locked: Bool.True, projects: [] },
		{ name: "agent", capabilities: ["rooms.v1", "tickets.v1", "web"], presets: [], locked: Bool.True, projects: [] },
		{ name: "vendor", capabilities: ["tickets.v1"], presets: [], locked: Bool.True, projects: ["Feedback"] },
	],
	projects: [{ name: "Feedback", prefix: "FB" }],
}

main! = |_arguments| Stdout.line!(Setup.to_json(setup))

expect setup.presets.map(|preset| preset.name) == ["Rooms", "Inbox", "Tickets", "Feedback"] and setup.deck == ["Rooms", "Inbox", "Tickets", "Feedback"] and setup.transformers == ["attention"] and setup.roles.map(|role| (role.name, role.projects)) == [("staff", []), ("agent", []), ("vendor", ["Feedback"])] and setup.roles.keep_if(|role| role.name == "agent").map(|role| role.capabilities) == [["rooms.v1", "tickets.v1", "web"]] and setup.projects == [{ name: "Feedback", prefix: "FB" }]
