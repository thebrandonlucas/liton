import cap.Connections

## Claude Code's MCP servers as connections.v1's: the pure parts of asking
## Claude Code for them and signing in to them, which the daemon does on
## its own machine.
##
## Claude Code answers control requests as JSON lines on stdin when run
## with `-p --input-format stream-json --output-format stream-json`, without a model turn: `mcp_status` tells each
## server's state, `mcp_authenticate` starts a sign-in whose page sends the
## browser to the redirect URI it is given, and `mcp_oauth_callback_url`
## finishes it with the URL the browser came back to, keeping the tokens in
## Claude Code's own store, where every session on the machine finds them.
## A sign-in lives in the process that started it, so the daemon starts one
## in the background, in a session of its own (`setsid -f`, from
## util-linux), so it outlives the command that started it
## (`sign_in_script`), and hands it the callback through a
## file. The listing is asked in the background too (`probe_script`), as
## reaching every server takes seconds.
ClaudeMcp := [].{

	## How the daemon starts a sign-in, as `sh -c`'s script, with Claude
	## Code's command, the sign-in's directory, and the `initialize` and
	## `authenticate` lines as its arguments: writing
	## Claude Code's answers to `out`; once `callback` appears it sends the
	## line in `callback.line`, if there is one, and waits for its answer,
	## then ends. It waits
	## 10 minutes for a callback, and writes `exited` when Claude Code ends.
	sign_in_script : Str
	sign_in_script =
		\\exec </dev/null >/dev/null 2>&1; cd ~ 2>/dev/null; umask 077
		\\{ printf '%s\n' "$3" "$4"; i=0
		\\  while [ ! -f "$2/callback" ] && [ $i -lt 600 ]; do sleep 1; i=$((i+1)); done
		\\  if [ -f "$2/callback.line" ]; then cat "$2/callback.line"; i=0
		\\    while ! grep -q '"request_id":"callback"' "$2/out" && [ $i -lt 60 ]; do sleep 1; i=$((i+1)); done; fi
		\\} | "$1" -p --no-session-persistence --setting-sources user --input-format stream-json --output-format stream-json --verbose > "$2/out" 2>&1
		\\echo "$?" > "$2/exited"

	## How the daemon asks for the servers' states, as `sh -c`'s script,
	## with Claude Code's command, the directory, a serial and the
	## `initialize` and `status_request` lines: asking
	## each second, for 20 at most, until no server is still connecting, and
	## then writing what Claude Code answered to `listing.out`, unless a
	## later serial wrote it already.
	probe_script : Str
	probe_script =
		\\exec </dev/null >/dev/null 2>&1; cd ~ 2>/dev/null; umask 077; out=$(mktemp "$2/probe.XXXXXX") || exit
		\\{ printf '%s\n' "$4"; i=0
		\\  while [ $i -lt 20 ]; do printf '%s\n' "$5"; sleep 1; i=$((i+1))
		\\    last=$(grep '"mcpServers"' "$out" | tail -n 1)
		\\    [ -n "$last" ] && ! printf '%s' "$last" | grep -q '"status":"pending"' && break; done
		\\} | "$1" -p --no-session-persistence --setting-sources user --input-format stream-json --output-format stream-json --verbose > "$out" 2>&1
		\\if [ "$(cat "$2/listing.serial" 2>/dev/null || echo 0)" -le "$3" ]; then echo "$3" > "$2/listing.serial"; mv "$out" "$2/listing.out"; else rm -f "$out"; fi

	## The line that starts Claude Code's control session.
	initialize : Str
	initialize = control("initialize", "{\"subtype\":\"initialize\"}")

	## The line that asks each server's state.
	status_request : Str
	status_request = control("status", "{\"subtype\":\"mcp_status\"}")

	## The line that starts the sign-in of the server `name`, coming back to
	## `redirect_uri`.
	authenticate : Str, Str -> Str
	authenticate = |name, redirect_uri| control("authenticate", Json.to_str({ subtype: "mcp_authenticate", serverName: name, redirectUri: redirect_uri }))

	## The line that finishes the sign-in of `name` with the URL the
	## browser came back to.
	callback : Str, Str -> Str
	callback = |name, callback_url| control("callback", Json.to_str({ subtype: "mcp_oauth_callback_url", serverName: name, callbackUrl: callback_url }))

	## The servers Claude Code's last `mcp_status` answer in `output` lists,
	## each told by `provider`: those of every folder and from elsewhere,
	## such as claude.ai, but not a project's or a folder's own. Their
	## headers and environment are never read. `NoListing` when it holds
	## none.
	listed : Str, Str -> Try(List(Connections.Connection), [NoListing])
	listed = |provider, output| {
		answers = output.split_on("\n").keep_if(|line| line.contains("\"mcpServers\""))
		parsed : Try({ response : { response : { mcp_servers : List(Server) } } }, _)
		parsed = Json.parser_camel()(answers.last() ?? "")
		match parsed {
			Ok({ response: { response: { mcp_servers } } }) => Ok(mcp_servers.drop_if(|server| ["project", "local"].contains(server.scope ?? "")).map(|server| connection(provider, server)))
			Err(_) => Err(NoListing)
		}
	}

	## What `output` says of the control request `request_id`: not answered
	## yet, answered, with its line, or failed with why.
	answer : Str, Str -> [Waiting, Answered(Str), Failed(Str)]
	answer = |output, request_id| {
		response_of : Str -> Try({ subtype : Str, request_id : Str, error : Try(Str, [Missing]) }, [Other])
		response_of = |line| {
			parsed : Try({ type : Str, response : { subtype : Str, request_id : Str, error : Try(Str, [Missing]) } }, _)
			parsed = Json.parse(line)
			match parsed {
				Ok({ type: "control_response", response }) if response.request_id == request_id => Ok(response)
				_ => Err(Other)
			}
		}
		match output.split_on("\n").find_first(|line| response_of(line).is_ok()) {
			Ok(line) =>
				match response_of(line) {
					Ok({ subtype: "success", .. }) => Answered(line)
					Ok({ error, .. }) => Failed(error ?? "Claude Code refused it")
					Err(Other) => Waiting
				}
			Err(_) => Waiting
		}
	}

	## The page and state of the sign-in `authenticate` started, from its
	## answer's line.
	sign_in_page : Str -> Try({ url : Str, state : Str }, [NoPage])
	sign_in_page = |line| {
		parsed : Try({ response : { response : { auth_url : Try(Str, [Missing]), state : Try(Str, [Missing]) } } }, _)
		parsed = Json.parser_camel()(line)
		match parsed {
			Ok({ response: { response: { auth_url: Ok(url), state: Ok(state) } } }) => Ok({ url, state })
			_ => Err(NoPage)
		}
	}

	## The last line of `output` that isn't JSON, such as a shell's
	## "command not found", to tell why Claude Code didn't answer.
	complaint : Str -> Str
	complaint = |output| {
		said = output.split_on("\n").map(|line| line.trim()).drop_if(|line| line == "" or line.starts_with("{"))
		said.last() ?? "Claude Code didn't answer"
	}

	## The `state` a callback URL's query carries, as sent.
	callback_state : Str -> Try(Str, [NoState])
	callback_state = |url| {
		query = (url.split_first("?") ?? { before: "", after: "" }).after
		pairs = (query.split_first("#") ?? { before: query, after: "" }).before.split_on("&")
		match pairs.keep_if(|pair| pair.starts_with("state=")).first() {
			Ok(pair) if pair != "state=" => Ok(pair.drop_prefix("state="))
			_ => Err(NoState)
		}
	}

	## A URL as shown: without a user, query or fragment, which may hold a
	## key.
	shown_url : Str -> Str
	shown_url = |url| {
		cut = (url.split_first("?") ?? { before: url, after: "" }).before
		bare = (cut.split_first("#") ?? { before: cut, after: "" }).before
		match bare.split_first("://") {
			Ok({ before: scheme, after: rest }) => {
				authority = (rest.split_first("/") ?? { before: rest, after: "" })
				host = (authority.before.split_last("@") ?? { before: "", after: authority.before }).after
				"${scheme}://${host}${rest.drop_prefix(authority.before)}"
			}
			Err(_) => bare
		}
	}
}

## A server as `mcp_status` lists it: its config's type, URL and command,
## and nothing else of it.
Server : { name : Str, status : Str, error : Try(Str, [Missing]), scope : Try(Str, [Missing]), config : Try({ type : Try(Str, [Missing]), url : Try(Str, [Missing]), command : Try(Str, [Missing]) }, [Missing]) }

connection : Str, Server -> Connections.Connection
connection = |provider, server| {
	config = server.config ?? { type: Err(Missing), url: Err(Missing), command: Err(Missing) }
	kind = config.type ?? (if (config.url.is_ok()) "http" else "stdio")
	transport = if (kind == "sse") "sse" else if (kind == "stdio") "stdio" else if (config.url.is_ok()) "http" else kind
	state =
		match server.status {
			"connected" => Connected
			"needs-auth" => NeedsSignIn
			"pending" => Connecting
			"disabled" => Off
			"failed" => Failed(server.error ?? "it couldn't be reached")
			other => Failed(server.error ?? other)
		}
	{ provider, name: server.name, transport, target: config.url.map_ok(ClaudeMcp.shown_url) ?? (config.command ?? ""), scope: server.scope ?? "user", state }
}

control : Str, Str -> Str
control = |request_id, request| "{\"type\":\"control_request\",\"request_id\":\"${request_id}\",\"request\":${request}}"

expect ClaudeMcp.initialize == "{\"type\":\"control_request\",\"request_id\":\"initialize\",\"request\":{\"subtype\":\"initialize\"}}"
expect ClaudeMcp.authenticate("stripe", "https://liton.example/cb") == "{\"type\":\"control_request\",\"request_id\":\"authenticate\",\"request\":{\"redirectUri\":\"https://liton.example/cb\",\"serverName\":\"stripe\",\"subtype\":\"mcp_authenticate\"}}"
expect ClaudeMcp.callback("stripe", "https://liton.example/cb?code=c&state=s") == "{\"type\":\"control_request\",\"request_id\":\"callback\",\"request\":{\"callbackUrl\":\"https://liton.example/cb?code=c&state=s\",\"serverName\":\"stripe\",\"subtype\":\"mcp_oauth_callback_url\"}}"

# The last listing counts; a project's server and every header and
# environment variable are left out.
expect {
	output =
		\\{"type":"control_response","response":{"subtype":"success","request_id":"initialize","response":{"commands":[]}}}
		\\{"type":"control_response","response":{"subtype":"success","request_id":"status","response":{"mcpServers":[{"name":"stripe","status":"pending","config":{"type":"http","url":"https://mcp.stripe.com/"},"scope":"user"}]}}}
		\\{"type":"control_response","response":{"subtype":"success","request_id":"status","response":{"mcpServers":[{"name":"stripe","status":"connected","config":{"type":"http","url":"https://mcp.stripe.com/","headers":{"Authorization":"Bearer t0ken"}},"scope":"user","source":"user"},{"name":"notes","status":"failed","error":"spawn notes-mcp ENOENT","config":{"type":"stdio","command":"notes-mcp","args":["--key","t0ken"],"env":{"KEY":"t0ken"}},"scope":"user"},{"name":"repo","status":"connected","config":{"type":"stdio","command":"x"},"scope":"project"},{"name":"keyed","status":"needs-auth","config":{"type":"sse","url":"https://me:t0ken@mcp.example/sse?key=t0ken"},"scope":"user"},{"name":"claude.ai Gmail","status":"disabled","config":{"type":"claudeai-proxy","url":"https://gmail.mcp.claude.com/mcp","id":"x"},"scope":"claudeai"}]}}}
	listed = ClaudeMcp.listed("connections", output)
	listed
		== Ok([
			{ provider: "connections", name: "stripe", transport: "http", target: "https://mcp.stripe.com/", scope: "user", state: Connected },
			{ provider: "connections", name: "notes", transport: "stdio", target: "notes-mcp", scope: "user", state: Failed("spawn notes-mcp ENOENT") },
			{ provider: "connections", name: "keyed", transport: "sse", target: "https://mcp.example/sse", scope: "user", state: NeedsSignIn },
			{ provider: "connections", name: "claude.ai Gmail", transport: "http", target: "https://gmail.mcp.claude.com/mcp", scope: "claudeai", state: Off },
		])
		and !Str.inspect(listed).contains("t0ken")
}
expect ClaudeMcp.listed("connections", "sh: claude: not found") == Err(NoListing) and ClaudeMcp.complaint("sh: claude: not found\n") == "sh: claude: not found"

expect {
	output =
		\\{"type":"control_response","response":{"subtype":"success","request_id":"initialize","response":{}}}
		\\{"type":"control_response","response":{"subtype":"success","request_id":"authenticate","response":{"authUrl":"https://access.stripe.com/authorize?state=s1","requiresUserAction":true,"state":"s1"}}}
		\\{"type":"control_response","response":{"subtype":"error","request_id":"callback","error":"Callback URL not accepted"}}
	match ClaudeMcp.answer(output, "authenticate") {
		Answered(line) => ClaudeMcp.sign_in_page(line) == Ok({ url: "https://access.stripe.com/authorize?state=s1", state: "s1" }) and ClaudeMcp.answer(output, "callback") == Failed("Callback URL not accepted") and ClaudeMcp.answer(output, "status") == Waiting
		_ => Bool.False
	}
}

expect ClaudeMcp.callback_state("https://liton.example/cb?code=c1&state=a_b-C") == Ok("a_b-C") and ClaudeMcp.callback_state("https://liton.example/cb?code=c1") == Err(NoState) and ClaudeMcp.callback_state("https://x/cb?state=") == Err(NoState)
expect ClaudeMcp.shown_url("https://me:k@mcp.example/a?key=k#f") == "https://mcp.example/a" and ClaudeMcp.shown_url("https://mcp.stripe.com/") == "https://mcp.stripe.com/"
