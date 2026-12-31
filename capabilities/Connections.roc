## `connections.v1`: the MCP servers set up for every agent on a host, as
## its agents (Claude Code) keep them, each with its state, added, removed,
## signed in and signed out. One sign-in on a host serves every agent and
## workspace there. Only states travel: never a token, a header or an
## environment variable of a server.
Connections := [].{

	## `Connected`, `NeedsSignIn` until someone signs in, `Connecting` while
	## the agent reaches it, `Failed` with why, or `Off`, switched off.
	State : [Connected, NeedsSignIn, Connecting, Failed(Str), Off]

	## A server: the `provider` whose host has it, its name, how it is
	## reached (`http`, `sse` or `stdio`), its URL without a query, or its
	## command, where it is set up (`user`, for every folder, or another
	## scope its agent names, such as `claudeai` for a claude.ai connector)
	## and its state.
	Connection : { provider : Str, name : Str, transport : Str, target : Str, scope : Str, state : State }

	## A server to add for every folder, reached over HTTP at `url`, and
	## the OAuth client to sign in with where the server registers none
	## itself, each left out when not needed. `client_secret` is written
	## only.
	New : { name : Str, url : Str, client_id : Try(Str, [Missing]), client_secret : Try(Str, [Missing]) }

	## `Add` sets a server up for every agent on the host, and `Remove`
	## takes one away. `SignIn` starts a server's sign-in, whose page then
	## sends the browser back to `redirect_uri`; `FinishSignIn` hands the
	## URL it came back to, with its code, to the sign-in waiting for it.
	## `SignOut` forgets a server's sign-in, and `Refresh` asks the states
	## again at once.
	Request : [Add(New), Remove({ name : Str }), SignIn({ name : Str, redirect_uri : Str }), FinishSignIn({ callback_url : Str }), SignOut({ name : Str }), Refresh]

	## `SignInAt` answers `SignIn` with the page to sign in at.
	Response : [Accepted, SignInAt({ url : Str }), Rejected(Str)]

	## A server people often add: its name, label, URL and what signing in
	## to it needs, "" for nothing more.
	Known : { name : Str, label : Str, url : Str, note : Str }

	## The servers Settings offers to add without typing a URL.
	known : List(Known)
	known = [
		{ name: "stripe", label: "Stripe", url: "https://mcp.stripe.com/", note: "" },
		{ name: "github", label: "GitHub", url: "https://api.githubcopilot.com/mcp/", note: "Needs a GitHub OAuth app's client ID and secret, its callback the one Settings shows." },
		{ name: "gmail", label: "Gmail", url: "https://gmailmcp.googleapis.com/mcp/v1", note: "Needs a Google Cloud OAuth client's ID and secret, its redirect URI the one Settings shows." },
		{ name: "google-drive", label: "Google Drive", url: "https://drivemcp.googleapis.com/mcp/v1", note: "Needs a Google Cloud OAuth client's ID and secret, its redirect URI the one Settings shows." },
	]

	## The path of the daemon's page a sign-in comes back to, after its
	## address.
	callback_path : Str
	callback_path = "/liton/v1/connections/callback"

	## A server's name: 1 to 64 letters, digits, `-` and `_`.
	name_problem : Str -> Try({}, Str)
	name_problem = |name| {
		allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_".to_utf8()
		if name == "" or name.count_utf8_bytes() > 64 or !name.to_utf8().all(|byte| allowed.contains(byte)) {
			Err("a server's name is 1 to 64 letters, digits, - and _, not \"${name}\"")
		} else {
			Ok({})
		}
	}

	## Why `new` can't be added, if it can't: its URL is https://, or
	## http:// to this machine, without spaces or quotes.
	added_problem : New -> Try({}, Str)
	added_problem = |new| {
		Connections.name_problem(new.name)?
		local = ["http://localhost", "http://127.0.0.1", "http://[::1]"].any(|start| new.url.starts_with("${start}:") or new.url.starts_with("${start}/") or new.url == start)
		if !(new.url.starts_with("https://") or local) or new.url.to_utf8().any(|byte| byte <= ' ' or byte == '"' or byte == '\'') {
			Err("a server's URL is https://, or http:// to this machine, such as https://mcp.stripe.com/, not \"${new.url}\"")
		} else {
			Ok({})
		}
	}

	## Whether a server is signed in to through its own page, as one
	## reached over HTTP is.
	signs_in : Connection -> Bool
	signs_in = |connection| ["http", "sse"].contains(connection.transport)
}

expect Connections.name_problem("stripe").is_ok() and Connections.name_problem("google-drive").is_ok() and Connections.name_problem("a b").is_err() and Connections.name_problem("").is_err()
expect {
	new = { name: "stripe", url: "https://mcp.stripe.com/", client_id: Err(Missing), client_secret: Err(Missing) }
	Connections.added_problem(new).is_ok()
		and Connections.added_problem({ ..new, url: "http://127.0.0.1:8799/mcp" }).is_ok()
		and Connections.added_problem({ ..new, url: "http://mcp.example/" }).is_err()
		and Connections.added_problem({ ..new, url: "http://localhost.example/" }).is_err()
		and Connections.added_problem({ ..new, url: "https://x/\" -e a" }).is_err()
		and Connections.added_problem({ ..new, name: "a;b" }).is_err()
}
expect Connections.known.all(|server| Connections.added_problem({ name: server.name, url: server.url, client_id: Err(Missing), client_secret: Err(Missing) }).is_ok())
