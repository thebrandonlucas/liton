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
## attention.v1 shows the replies held. An agent of the `agent` role, as
## agents that run themselves with a token (examples/room-agent) are,
## only answers; one of `clerk` also uses the office's tickets as itself,
## so "file that as a ticket" files it.
##
## Tickets is liton's Board: staff write tickets in the box's own
## projects, work on them, and Start an agent on one, in the repo its
## project names, which they watch in the ticket's chat.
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

setup : Setup.Declared
setup = {
	..Setup.empty,
	presets: [Default.rooms, Default.inbox, tickets],
	default_preset: Default.rooms.name,
	themes: [Default.sky],
	default_theme: Default.sky.name,
	deck: [Default.rooms.name, Default.inbox.name, tickets.name],
	transformers: ["attention"],
	roles: [
		{ name: "staff", capabilities: ["rooms.v1", "voice.v1", "attention.v1", "tickets.v1", "chat.v1", "workspaces.v1"], presets: [Default.rooms.name, Default.inbox.name, tickets.name], locked: Bool.True, projects: [] },
		{ name: "agent", capabilities: ["rooms.v1"], presets: [], locked: Bool.True, projects: [] },
		{ name: "clerk", capabilities: ["rooms.v1", "tickets.v1"], presets: [], locked: Bool.True, projects: [] },
	],
}

main! = |_arguments| Stdout.line!(Setup.to_json(setup))

expect setup.presets.map(|preset| preset.name) == ["Rooms", "Inbox", "Tickets"] and setup.deck == ["Rooms", "Inbox", "Tickets"] and setup.transformers == ["attention"] and setup.roles.map(|role| role.name) == ["staff", "agent", "clerk"]
