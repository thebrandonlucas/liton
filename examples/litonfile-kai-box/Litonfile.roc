## A Kai box's setup, for a client's staff: rooms, and an Inbox of the
## agents' replies they approve, in the Sky theme, with no code to show.
## Its staff and its agents hold roles that keep them to the rooms, the
## staff's UI locked; the owner, an operator, signs in on the box with
## `liton pair`.
##
## The box's agents answer in its rooms from chat sessions of a Paseo the
## box runs (liton.nix). The owner adds each in Settings → People, Add
## agent: its name, its rooms, the workspace and kind of agent it answers
## from, its instructions, and whether staff approve its replies. A
## mention of it there then gets its answer in the thread, or, approved by
## staff, once one of them approves it from their Inbox, where
## attention.v1 shows the replies held. The `agent` role is for agents
## that run themselves, with a token (examples/room-agent).
## `liton setup examples/litonfile-kai-box/Litonfile.roc` evaluates it into
## the liton.setup.json the box's services.liton.setupFile names (liton.nix).
app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	setup: "../../setup/main.roc",
}

import pf.Stdout
import setup.Default
import setup.Setup

setup : Setup.Declared
setup = {
	..Setup.empty,
	presets: [Default.rooms, Default.inbox],
	default_preset: Default.rooms.name,
	themes: [Default.sky],
	default_theme: Default.sky.name,
	deck: [Default.rooms.name, Default.inbox.name],
	transformers: ["attention"],
	roles: [
		{ name: "staff", capabilities: ["rooms.v1", "voice.v1", "attention.v1"], presets: [Default.rooms.name, Default.inbox.name], locked: Bool.True },
		{ name: "agent", capabilities: ["rooms.v1"], presets: [], locked: Bool.True },
	],
}

main! = |_arguments| Stdout.line!(Setup.to_json(setup))

expect setup.presets.map(|preset| preset.name) == ["Rooms", "Inbox"] and setup.deck == ["Rooms", "Inbox"] and setup.transformers == ["attention"] and setup.roles.map(|role| role.name) == ["staff", "agent"]
