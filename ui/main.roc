## liton's browser UI, a WebAssembly module on roc-signals: Liton.roc's grid
## of widgets, each bound to a capability the daemon advertises.
app [main] {
	cap: "../capabilities/main.roc",
	pf: platform "https://github.com/lukewilliamboswell/roc-signals/releases/download/0.10.1/J6Dq7kXvGEmY7EeG4fTz5A2Zz5PNmZn2yk6qaTrqUtVY.tar.zst",
	setup: "../setup/main.roc",
}

import pf.Engine
import Liton

## `roc build --target=wasm32` gives the browser module.
main : Engine.Program
main = Liton.program
