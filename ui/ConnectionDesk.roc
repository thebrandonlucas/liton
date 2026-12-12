## What Settings' Connections shows of connections.v1 (docs/protocol.md,
## Connections): the MCP servers of each host as polls last answered them,
## with the requests on their way applied so a change shows at once, and
## the dialog adding one. A client secret typed is sent once and never
## shown again.
import cap.Connections

ConnectionDesk := [].{

	## A request to `provider` sent as `serial`, shown until the daemon
	## refuses it, or until a poll after the daemon accepted it (from the
	## poll numbered `accepted`, 0 while it waits) shows it done, or
	## `patience` polls passed.
	Asked : { serial : U64, provider : Str, request : Connections.Request, accepted : U64 }

	## The dialog: closed, or a server to add to `provider`, with what is
	## typed, the note of the known server it started from ("" for none),
	## and why it can't be added.
	Adder : { open : Bool, provider : Str, name : Str, url : Str, client_id : Str, client_secret : Str, note : Str, failed : Str }

	## The servers as polls answered them, why the last poll couldn't list
	## them ("" when it could), the requests on their way, the server asked
	## to confirm its removal (its key, "" for none), the servers whose
	## sign-in was opened in another tab, and the dialog.
	State : { listed : List(Connections.Connection), problem : Str, asked : List(Asked), removing : Str, signing_in : List(Str), adder : Adder }

	initial : State
	initial = { listed: [], problem: "", asked: [], removing: "", signing_in: [], adder: ConnectionDesk.closed }

	closed : Adder
	closed = { open: Bool.False, provider: "", name: "", url: "", client_id: "", client_secret: "", note: "", failed: "" }

	## How many polls after its acceptance a request is shown, at most,
	## while the listing doesn't show it yet.
	patience : U64
	patience = 30

	## A server's key: its provider and name.
	key : Connections.Connection -> Str
	key = |connection| "${connection.provider}/${connection.name}"

	## The servers as shown: those listed with the requests on their way
	## applied, one being added after them.
	shown : State -> List(Connections.Connection)
	shown = |desk|
		desk.asked.fold(
			desk.listed,
			|so_far, { provider, request, .. }|
				match request {
					Add(new) if !so_far.any(|kept| kept.provider == provider and kept.name == new.name) => so_far.append({ provider, name: new.name, transport: "http", target: new.url, scope: "user", state: Connecting })
					Remove({ name }) => so_far.drop_if(|kept| kept.provider == provider and kept.name == name)
					SignOut({ name }) => so_far.map(|kept| if (kept.provider == provider and kept.name == name) { ..kept, state: NeedsSignIn } else kept)
					_ => so_far
				},
		)

	## What is on its way for a server: "Adding…", "Signing out…",
	## "Signing in, in the tab it opened…", or "".
	pending : State, Connections.Connection -> Str
	pending = |desk, connection| {
		asked = desk.asked.keep_oks(
			|{ provider, request, .. }|
				match request {
					Add(new) if provider == connection.provider and new.name == connection.name => Ok("Adding…")
					SignOut({ name }) if provider == connection.provider and name == connection.name => Ok("Signing out…")
					_ => Err(NotPending)
				},
		)
		match asked.last() {
			Ok(said) => said
			Err(_) => if (desk.signing_in.contains(ConnectionDesk.key(connection)) and connection.state != Connected) "Signing in, in the tab it opened…" else ""
		}
	}

	## `desk` with a request to `provider` on its way as `serial`.
	asking : State, U64, Str, Connections.Request -> State
	asking = |desk, serial, provider, request| { ..desk, asked: desk.asked.append({ serial, provider, request, accepted: 0 }), removing: "" }

	## `desk` with the daemon's answer to the request `serial`: accepted, it
	## holds until a poll from the one numbered `poll` shows it; refused, it
	## is undone.
	answered : State, U64, [Accepted(U64), Refused] -> State
	answered = |desk, serial, answer|
		match answer {
			Accepted(poll) => { ..desk, asked: desk.asked.map(|asked| if (asked.serial == serial) { ..asked, accepted: poll } else asked) }
			Refused => { ..desk, asked: desk.asked.drop_if(|asked| asked.serial == serial) }
		}

	## Drops the requests the poll numbered `serial` shows done, or that it
	## waited for long enough, and the sign-ins it shows connected.
	settled : State, U64 -> State
	settled = |desk, serial| {
		done = |{ provider, request, .. }| {
			found = desk.listed.find_first(|kept| kept.provider == provider and kept.name == ConnectionDesk.named(request))
			match (request, found) {
				(Add(_), Ok(_)) => Bool.True
				(Remove(_), Err(_)) => Bool.True
				(SignOut(_), Ok(kept)) => kept.state != Connected
				(SignOut(_), Err(_)) => Bool.True
				_ => Bool.False
			}
		}
		asked = desk.asked.drop_if(|waiting| waiting.accepted > 0 and waiting.accepted <= serial and (done(waiting) or serial - waiting.accepted >= ConnectionDesk.patience))
		{ ..desk, asked, signing_in: desk.signing_in.drop_if(|signing| desk.listed.any(|kept| ConnectionDesk.key(kept) == signing and kept.state == Connected)) }
	}

	## The name of the server a request is about, "" for none.
	named : Connections.Request -> Str
	named = |request|
		match request {
			Add(new) => new.name
			Remove({ name }) | SignIn({ name, .. }) | SignOut({ name }) => name
			FinishSignIn(_) | Refresh => ""
		}

	## The dialog opened to add a server to `provider`, from the known
	## server `known` ("" for one typed).
	add : Str, Str -> Adder
	add = |provider, known| {
		server = Connections.known.find_first(|kept| kept.name == known) ?? { name: "", label: "", url: "", note: "" }
		{ ..ConnectionDesk.closed, open: Bool.True, provider, name: server.name, url: server.url, note: server.note }
	}

	## The request the dialog makes, or why it can't be sent, checked as
	## the daemon checks it.
	request_of : Adder, List(Connections.Connection) -> Try(Connections.Request, Str)
	request_of = |adder, known| {
		typed = |text| if (text.trim().is_empty()) Err(Missing) else Ok(text.trim())
		new = { name: adder.name.trim(), url: adder.url.trim(), client_id: typed(adder.client_id), client_secret: typed(adder.client_secret) }
		Connections.added_problem(new)?
		if known.any(|kept| kept.provider == adder.provider and kept.name == new.name) {
			Err("There is a server called ${new.name} already.")
		} else {
			Ok(Add(new))
		}
	}

	## A server's state in words, and its dot's class.
	state_text : Connections.State -> { word : Str, dot : Str }
	state_text = |state|
		match state {
			Connected => { word: "Connected", dot: "online" }
			NeedsSignIn => { word: "Needs signing in", dot: "connecting" }
			Connecting => { word: "Connecting…", dot: "connecting" }
			Failed(why) => { word: "Failed: ${why}", dot: "error" }
			Off => { word: "Off", dot: "disabled" }
		}

	## Where a server comes from, in words: "" for every folder.
	scope_text : Str -> Str
	scope_text = |scope|
		match scope {
			"user" => ""
			"claudeai" => "a claude.ai connector, managed in claude.ai"
			other => "from ${other} settings"
		}

	## The daemon's page that starts a server's sign-in.
	sign_in_href : Connections.Connection -> Str
	sign_in_href = |connection| "/liton/v1/connections/sign-in/${connection.provider}/${connection.name}"
}

expect {
	stripe = { provider: "connections", name: "stripe", transport: "http", target: "https://mcp.stripe.com/", scope: "user", state: Connected }
	desk = ConnectionDesk.asking({ ..ConnectionDesk.initial, listed: [stripe] }, 1, "connections", SignOut({ name: "stripe" }))
	added = ConnectionDesk.asking(desk, 2, "connections", Add({ name: "gmail", url: "https://gmailmcp.googleapis.com/mcp/v1", client_id: Err(Missing), client_secret: Err(Missing) }))
	accepted = ConnectionDesk.answered(added, 2, Accepted(5))
	ConnectionDesk.shown(desk).map(|kept| kept.state) == [NeedsSignIn]
		and ConnectionDesk.pending(desk, stripe) == "Signing out…"
		and ConnectionDesk.shown(added).map(|kept| kept.name) == ["stripe", "gmail"]
		# Accepted, an Add holds until a poll lists it, or long enough passed.
		and ConnectionDesk.settled(accepted, 6).asked.len() == 2
		and ConnectionDesk.settled({ ..accepted, listed: [stripe, { ..stripe, name: "gmail" }] }, 6).asked.len() == 1
		and ConnectionDesk.settled(accepted, 5 + ConnectionDesk.patience).asked.len() == 1
		and ConnectionDesk.answered(desk, 1, Refused).asked.is_empty()
}

expect {
	stripe = { provider: "connections", name: "stripe", transport: "http", target: "https://mcp.stripe.com/", scope: "user", state: NeedsSignIn }
	desk = { ..ConnectionDesk.initial, listed: [stripe], signing_in: ["connections/stripe"] }
	ConnectionDesk.pending(desk, stripe) == "Signing in, in the tab it opened…"
		and ConnectionDesk.settled({ ..desk, listed: [{ ..stripe, state: Connected }] }, 1).signing_in.is_empty()
		and ConnectionDesk.request_of(ConnectionDesk.add("connections", "stripe"), [stripe]) == Err("There is a server called stripe already.")
		and ConnectionDesk.request_of({ ..ConnectionDesk.add("connections", "gmail"), client_id: " 12.apps ", client_secret: "s" }, [stripe]) == Ok(Add({ name: "gmail", url: "https://gmailmcp.googleapis.com/mcp/v1", client_id: Ok("12.apps"), client_secret: Ok("s") }))
		and ConnectionDesk.request_of(ConnectionDesk.add("connections", ""), []).is_err()
		and ConnectionDesk.sign_in_href(stripe) == "/liton/v1/connections/sign-in/connections/stripe"
}
