## liton's browser UI, a WebAssembly module on roc-signals: Liton.roc's grid
## of widgets, each bound to a capability the daemon advertises.
app [main] {
	cap: "../capabilities/main.roc",
	pf: platform "https://github.com/lukewilliamboswell/roc-signals/releases/download/0.11.0/5AhS5bAmYak6AUMZuL31ggVCWPXkoM3oTAp6dJ38k3kH.tar.zst",
	setup: "../setup/main.roc",
}

import pf.Engine
import Liton

## `roc build --target=wasm32` gives the browser module.
main : Engine.Program
main = Liton.program
