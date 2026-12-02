## A team's box that keeps its own tickets and shares its Feedback project
## with whoever builds the software it runs (docs/protocol.md, Sharing a
## project). It starts with two projects, Office and Feedback, and its decks
## are two Boards: Office, the team's own project, and
## Feedback, the one it shares. The builders' liton holds the role `vendor`,
## which keeps it to Feedback's tickets: an operator invites it with
## `liton invite --agent --role vendor "Builders' liton"`, and the builders
## redeem that invite for a token and add the box as a liton host with it.
## Their own setup can then offer a Board scoped to `box/Feedback`.
## `liton setup examples/litonfile-feedback-box/Litonfile.roc` evaluates it.
app [main!] {
	pf: platform "https://github.com/roc-lang/basic-cli/releases/download/0.28.1/7brgwR8YUqfeGrkdfF1V4GPPN7DnP7ftqub9KcrTEZtr.tar.zst",
	setup: "../../setup/main.roc",
}

import pf.Stdout
import setup.Default
import setup.Setup

## The Board preset, named `name`, its Board showing the project `scope`.
board_of : Str, Str -> Setup.Preset
board_of = |name, scope| {
	name,
	snapshot: {
		..Default.board.snapshot,
		grid: Default.with_tiles(Default.board.snapshot.grid, |tile| { ..tile, panes: tile.panes.map(|pane| if (pane.widget == "board") { ..pane, options: [{ key: "scope", value: scope }] } else pane) }),
	},
}

setup : Setup.Declared
setup = {
	..Default.setup,
	presets: Default.setup.presets.concat([board_of("Office", "Office"), board_of("Feedback", "Feedback")]),
	deck: [Default.developer.name, "Office", "Feedback"],
	roles: [{ name: "vendor", capabilities: ["tickets.v1"], presets: [], locked: Bool.True, projects: ["Feedback"] }],
	projects: [{ name: "Office", prefix: "" }, { name: "Feedback", prefix: "FB" }],
}

main! = |_arguments| Stdout.line!(Setup.to_json(setup))

expect setup.deck == ["Developer", "Office", "Feedback"] and setup.roles.map(|role| role.projects) == [["Feedback"]]
