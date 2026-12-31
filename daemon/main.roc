## liton's daemon: offers its providers' capabilities, chat.v1,
## workspace.git.v1, workspaces.v1 and files.v1, and those its transformers
## derive (transformers/), such as attention.v1 from chat.v1, at /liton/v1 in
## the capability protocol (docs/protocol.md), from what it keeps in SQLite,
## and serves the UI.
##
## LITON_PORT (default 8095), LITON_HOST (default 127.0.0.1), LITON_DB
## (default liton.db), LITON_UI (default zig-out/www) and LITON_DOCS
## (default zig-out/docs, `zig build docs`, served at /docs/index.html when
## it is there) configure it.
## It answers only requests to LITON_HOST, localhost or a name
## LITON_ALLOWED_HOSTS lists, comma-separated, such as a proxy's domain.
## LITON_MOCK=off leaves out the mock provider, and a comma-separated list
## of its parts offers only those: `agents`, its scripted sessions (chat.v1,
## workspaces.v1, workspace.git.v1, files.v1 and schedules.v1), `rooms` and `tickets`, so
## LITON_MOCK=rooms,tickets offers its rooms and tickets beside Paseo's
## agents. The default, `on`, is all of them. Setting PASEO_PASSWORD adds
## the agents of the Paseo daemon at PASEO_HOST (default 127.0.0.1) and
## PASEO_PORT (default 6767), reached over its WebSocket alone.
##
## LITON_AUTH says when /liton/v1 answers only paired devices (Auth.roc,
## docs/protocol.md, Authentication): `on`, the default, always, unless
## LITON_HOST is loopback and no proxy forwarded the request; `required`
## always; `off` never.
##
## LITON_RP_ID is the box's name, such as box.example.ts.net, the site its
## passkeys are for: people sign in with them at https://<LITON_RP_ID>, or
## at http://localhost:<port> where it is `localhost`. Unset, passkeys are
## refused. LITON_VERIFY names liton-verify, which checks their signatures
## (by default, beside the daemon).
##
## LITON_MCP_URL is where a room agent's session reaches the daemon's MCP
## face, by default `http://<LITON_HOST>:<LITON_PORT>/liton/v1/mcp` (with
## 127.0.0.1 for 0.0.0.0): set it where Paseo runs elsewhere, as a name
## LITON_ALLOWED_HOSTS lists.
##
## LITON_FILE_LIMIT_MB (default 50) is the largest file of a workspace the
## daemon serves at /liton/v1/workspace-files/ (`workspace_file!`).
##
## LITON_SETUP names the setup a Litonfile evaluates to (`liton setup`), by
## default liton.setup.json if there is one, or else liton's own
## (setup/Default.roc). It declares the remotes, the transformers and the
## presets the manifest offers clients.
##
## LITON_PROVIDERS adds providers outside the daemon to the setup's remotes,
## in place of those of the same name, each a server of /liton/v1 such as
## another liton daemon, comma-separated as `name=http://host:port` (or
## https://). Their providers, sessions and workspaces are named
## `<name>/<their id>`. The daemon asks each at most every
## LITON_PROVIDERS_INTERVAL_MS (default 1000) for all that polls watch of it,
## in one poll of its own. LITON_PROVIDER_TOKENS gives the token each was
## paired with, comma-separated as `name=token`.
##
## The Paseo host PASEO_* sets, `paseo`, and the remotes, with their tokens,
## are the daemon's first hosts (hosts.v1, docs/protocol.md, Hosts), which
## it keeps in its database, set again at each start; clients add more,
## change and switch them off while it runs. The database holds their
## passwords and tokens, so the daemon keeps it readable by its user alone.
##
## LITON_TRANSFORMERS adds transformers to the setup's, comma-separated:
## `attention`, attention.v1 from chat.v1, `limits`, limits.v1 from chat.v1
## and usage.v1, and `needs-you`, attention.v1's items that need you, as
## needs-you.v1.
##
## Paseo's sessions get a Goal / Done / Now summary after their turns,
## from a background agent Paseo runs (from Paseo 0.15; see
## `PaseoSummaries`) on the agent's smallest model, or the one
## LITON_SUMMARY_MODEL names (`model`, or `agent:model`). LITON_SUMMARY=off
## writes none.
##
## LITON_STT offers voice.v1, dictation, from a speech engine on the machine
## (providers/local-speech/, rig/speech/): `sherpa=ws://127.0.0.1:6006` for
## sherpa-onnx's offline WebSocket server, or `whisper=http://127.0.0.1:8178`
## for whisper.cpp's whisper-server. Unset, voice.v1 isn't offered.
##
## LITON_CLAUDE names Claude Code's command, such as `claude`, to offer
## connections.v1 for the MCP servers this machine's agents have for every
## folder (see `ClaudeMcp`), run in the daemon's home with util-linux's
## `setsid` from PATH. LITON_CONNECTIONS_DIR (default `<LITON_DB>.connections`)
## keeps their listing and sign-ins, readable by the daemon's user alone.
## Unset, connections.v1 isn't offered.
app [Context, program] {
	cap: "../capabilities/main.roc",
	http: "https://github.com/roc-lang/http/releases/download/1.0.0/6ZUwqYhCS8PU9Mo6MF7oV82ET2o7KYb57CLKDq4cq4sS.tar.zst",
	mock: "../providers/mock/main.roc",
	paseo: "../providers/paseo/main.roc",
	pf: platform "https://github.com/roc-lang/basic-webserver/releases/download/0.22.0/BM2BUXA8mwbcoKPUfRV8cLtsUdnsSBPwjNLPRUJQAQ7Q.tar.zst",
	remote: "../providers/remote/main.roc",
	setup: "../setup/main.roc",
	speech: "../providers/local-speech/main.roc",
	transformers: "../transformers/main.roc",
}

import pf.Cmd
import pf.Env
import pf.Http
import pf.OsStr
import pf.Path
import pf.Server
import pf.Sleep
import pf.Sqlite
import pf.Stderr
import pf.Tcp
import pf.UnixTime
import http.Request
import http.Response
import cap.Capability
import cap.Chat
import cap.Connections
import cap.Context as Focus
import cap.Files
import cap.Hosts
import cap.People
import cap.Manifest
import cap.Protocol
import cap.Review
import cap.Rooms
import cap.Schedules
import cap.Tickets
import cap.Usage
import cap.Voice
import cap.WorkspaceGit
import cap.Workspaces
import mock.Mock
import mock.MockRooms
import mock.MockSchedules
import mock.MockTickets
import paseo.Paseo
import paseo.PaseoFiles
import paseo.PaseoGit
import paseo.PaseoSchedules
import paseo.PaseoSummaries
import paseo.PaseoUsage
import paseo.PaseoWorkspaces
import paseo.WebSocket
import remote.Remote
import setup.Default
import setup.Setup
import speech.LocalSpeech
import transformers.AttentionTransformer
import transformers.LimitsTransformer
import transformers.NeedsYou
import transformers.Transformer
import Auth
import Base64
import ClaudeMcp
import Documents
import McpFace
import Office
import RoomAgents
import RoomStore
import TicketFlow
import TicketStore
import Sha256
import WebAuthn

## What each request is answered from: the database, the hosts it answers,
## when it must come from a paired device,
## the providers and transformers configured, the model Paseo's summaries
## are written with ("" for the agent's smallest), the setup it offers, and
## whether answering may ask Paseo and the remotes when due (`Ask`), or
## only reads what the daemon keeps (`Cached`, a cached poll's); the device asking,
## the owner's id, the person asking (the owner where no device
## need be), and what their role lets them do (`Access`), of the setup's
## roles; where an agent's session reaches the MCP face (`LITON_MCP_URL`);
## the directory the UI is served from; and the most bytes a file of a
## workspace may hold to be served (`LITON_FILE_LIMIT_MB`, `workspace_file!`).
## Where the daemon manages its machine's MCP servers, if it does
## (`LITON_CLAUDE`), is `claude`.
Context : { db : Sqlite.Db, allowed_hosts : List(Str), auth : Auth.Mode, mock : Mock.Parts, paseo : Try(PaseoDaemon, [Disabled]), summary_model : Try(Str, [Off]), speech : Try(LocalSpeech.Engine, [Disabled]), remotes : List(Remote.Endpoint), remote_interval_ms : I64, tickets_interval_ms : I64, transformers : List(Transformer.Part), setup : Setup.Offered, upstream : [Ask, Cached], asking : [Device(Str), Open], owner : Str, person : Str, rp_id : Str, verify : Str, roles : List(Setup.Role), access : Access, mcp_url : Str, ui_path : Str, file_limit_bytes : U64, claude : Try(Claude, [Disabled]) }

## Where the Paseo daemon is, and its password.
PaseoDaemon : { host : Str, port : U16, password : Str }

## The server: set up by `init!`, answering with `respond!`.
program = { init!, respond!, shutdown! }

## The environment variable `name`, or `default` when it isn't set.
env_or! : Str, Str => Str
env_or! = |name, default| Env.var_str!(OsStr.from_str(name)) ?? default

## Reads the configuration, opens the database and seeds the mock, and
## asks each remote for its manifest, before serving.
init! : () => Try({ config : Server.Config, context : Context }, [Exit(I64)])
init! = || {
	port = U16.from_str(env_or!("LITON_PORT", "8095")) ?? 8095
	host = env_or!("LITON_HOST", "127.0.0.1")
	db_path = env_or!("LITON_DB", "liton.db")
	kept_private!(db_path) ? |err| {
		logged!("liton: can't make ${db_path} readable by this user alone: ${Str.inspect(err)}")
		Exit(2)
	}
	db = Sqlite.open!(Sqlite.default_config(Path.utf8(db_path))) ? |_| Exit(2)
	# liton 0.1's people were its relay's keys, which 0.2 doesn't carry over.
	from_0_1 : List({ name : Str })
	from_0_1 = Sqlite.query_many!({ db, query: "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN ('nostr_events', 'key_roles') AND NOT EXISTS (SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'persons');", params: {}, limits: Sqlite.default_query_limits }) ? |_| Exit(3)
	if !from_0_1.is_empty() {
		logged!("liton: ${db_path} is from liton 0.1; 0.2 starts fresh: move liton.db aside")
		return Err(Exit(3))
	}
	create_tables!(db) ? |_| Exit(3)
	owner = owner_made!(db) ? |_| Exit(3)
	kept_private!(db_path) ? |_| Exit(2)
	# A password Paseo refused may have been fixed since.
	Sqlite.execute!({ db, query: "DELETE FROM paseo_listings WHERE what = 'refusal';", params: {} }) ? |_| Exit(3)
	mock = checked!(mock_parts(env_or!("LITON_MOCK", "on")))?
	if mock.agents {
		seed!(db) ? |_| Exit(4)
	}
	if mock.rooms {
		mock_rooms_seeded!(db) ? |_| Exit(4)
	}
	password = env_or!("PASEO_PASSWORD", "")
	paseo = if (password == "") Err(Disabled) else Ok({ host: env_or!("PASEO_HOST", "127.0.0.1"), port: U16.from_str(env_or!("PASEO_PORT", "6767")) ?? 6767, password })
	stt = env_or!("LITON_STT", "")
	speech = if (stt == "") Err(Disabled) else Ok(checked!(LocalSpeech.engine(stt))?)
	setup = checked!(setup!(env_or!("LITON_SETUP", "")))?
	remotes = checked!(Remote.declared(setup.remotes, env_or!("LITON_PROVIDERS", "")))?
	remote_interval_ms = I64.from_str(env_or!("LITON_PROVIDERS_INTERVAL_MS", "1000")) ?? 1_000
	tickets_interval_ms = I64.from_str(env_or!("LITON_TICKETS_INTERVAL_MS", "15000")) ?? 15_000
	ui_path = env_or!("LITON_UI", "zig-out/www")
	ui = Server.file_root({ id: "ui", path: Path.utf8(ui_path) })
	docs_path = env_or!("LITON_DOCS", "zig-out/docs")
	docs = Server.file_root({ id: "docs", path: Path.utf8(docs_path) })
	# Without the docs built, no /docs, as the platform refuses a missing root.
	docs_built = Path.is_dir!(Path.utf8(docs_path)) ?? Bool.False
	config =
		Server.default_config
			.with_listen({ host, port })
			.with_file_roots(if (docs_built) [ui, docs] else [ui])
			.with_native_routes({ files: [Server.static_mount({ at: "/ui", files: ui })].concat(if (docs_built) [Server.static_mount({ at: "/docs", files: docs })] else []), liveness: [], readiness: [] })
			# Above /liton/v1/call's own limit, so a call over it is answered
			# why, and not cut off by the platform's 1 MB.
			.with_request_body_limit(2 * call_limit_bytes)
	transformers = checked!(transformers_named(setup.transformers.concat(env_or!("LITON_TRANSFORMERS", "").split_on(","))))?
	allowed_hosts = [host, "localhost", "127.0.0.1", "[::1]"].concat(env_or!("LITON_ALLOWED_HOSTS", "").split_on(",").map(|name| name.trim()).drop_if(|name| name == ""))
	summary_model = if (env_or!("LITON_SUMMARY", "on") == "off") Err(Off) else Ok(env_or!("LITON_SUMMARY_MODEL", ""))
	auth = checked!(Auth.mode(env_or!("LITON_AUTH", ""), host))?
	from_environment = checked!(Remote.parsed(env_or!("LITON_PROVIDERS", "")))?.map(|endpoint| endpoint.name)
	tokens = env_or!("LITON_PROVIDER_TOKENS", "")
	seeded_paseo =
		match paseo {
			Ok(daemon) => [{ name: "paseo", kind: "Paseo", target: "${daemon.host}:${daemon.port.to_str()}", secret: daemon.password, origin: "Environment" }]
			Err(Disabled) => []
		}
	seeded_remotes = remotes.map(|endpoint| { name: endpoint.name, kind: "Liton", target: endpoint.url, secret: remote_token(tokens, endpoint.name) ?? "", origin: if (from_environment.contains(endpoint.name)) "Environment" else "Setup" })
	hosts_seeded!(db, seeded_paseo.concat(seeded_remotes)) ? |_| Exit(3)
	mcp_host = if (["0.0.0.0", ""].contains(host)) "127.0.0.1" else if (host == "::") "[::1]" else if (host.contains(":")) "[${host}]" else host
	mcp_url = env_or!("LITON_MCP_URL", "http://${mcp_host}:${port.to_str()}/liton/v1/mcp")
	claude = checked!(claude_kept!(env_or!("LITON_CLAUDE", ""), env_or!("LITON_CONNECTIONS_DIR", "${db_path}.connections")))?
	context = hosted!({ db, allowed_hosts, auth, mock, paseo, summary_model, speech, remotes, remote_interval_ms, tickets_interval_ms, transformers, setup: Setup.offered(setup), upstream: Ask, asking: Open, owner, person: owner, rp_id: env_or!("LITON_RP_ID", "").trim(), verify: env_or!("LITON_VERIFY", verify_beside!()), roles: setup.roles, access: Operator, mcp_url, ui_path, file_limit_bytes: (U64.from_str(env_or!("LITON_FILE_LIMIT_MB", "50")) ?? 50) * 1024 * 1024, claude }) ? |_| Exit(3)
	# Each remote starts unasked, and its manifest is asked for at once.
	Sqlite.execute!({ db, query: "DELETE FROM remotes;", params: {} }) ? |_| Exit(3)
	Sqlite.execute!({ db, query: "INSERT INTO remotes (name) SELECT name FROM hosts WHERE kind = 'Liton';", params: {} }) ? |_| Exit(3)
	remotes_cycle!(context) ? |_| Exit(3)
	setup_rooms_kept!(context, setup.rooms) ? |_| Exit(3)
	setup_projects_kept!(context, setup.projects) ? |_| Exit(3)
	Ok({ config, context })
}

## liton-verify beside the daemon's program, as a release ships it.
verify_beside! : () => Str
verify_beside! = || {
	daemon_path = Env.exe_path!().map_ok(Path.display) ?? ""
	directory = daemon_path.split_last("/").map_ok(|{ before, .. }| before) ?? "."
	"${directory}/liton-verify"
}

## The owner's id, the person called "Owner", an operator, made at the
## first start. Devices paired before people came, each an operator's, are
## theirs.
owner_made! : Sqlite.Db => Try(Str, _)
owner_made! = |db| {
	Sqlite.execute!({ db, query: "INSERT INTO persons (id, name, role, agent, owner, created_at) SELECT lower(hex(randomblob(8))), 'Owner', 'operator', 0, 1, :now WHERE NOT EXISTS (SELECT 1 FROM persons WHERE owner = 1);", params: { now: now_ms!() } })?
	found : { id : Str }
	found = Sqlite.query!({ db, query: "SELECT id FROM persons WHERE owner = 1;", params: {}, limits: Sqlite.default_query_limits })?
	Sqlite.execute!({ db, query: "UPDATE devices SET person_id = :owner WHERE person_id = '';", params: { owner: found.id } })?
	Ok(found.id)
}

## Keeps the setup's rooms: makes those the box hasn't, as on a box rebuilt
## from its setup, keeps each open or closed as declared, and makes the
## owner an admin of each.
setup_rooms_kept! : Context, List(Setup.Room) => Try({}, _)
setup_rooms_kept! = |context, declared| {
	for room in declared {
		_ = room_created!(context, room)?
		Sqlite.execute!({ db: context.db, query: "UPDATE rooms SET open = :open WHERE id = :id;", params: { id: RoomStore.id_of_name(room.name), open: if (room.open) 1.I64 else 0 } })?
		transaction = Sqlite.begin!(context.db, Immediate)?
		member_added!(transaction, context, RoomStore.id_of_name(room.name), context.owner, Bool.True)?
		transaction.commit!()?
	}
	Ok({})
}

## Keeps the setup's ticket projects: makes those the box has none of the
## name of, as on a box rebuilt from its setup, and logs why one can't be,
## such as its prefix being another project's.
setup_projects_kept! : Context, List(Setup.Project) => Try({}, _)
setup_projects_kept! = |context, declared| {
	for project in declared {
		if !ticket_projects!(context.db)?.any(|kept| kept.name == project.name.trim()) {
			match tickets_call!(context, Err(Missing), CreateProject(project))? {
				Ok(_) => {}
				Err({ message, .. }) => logged!("liton: can't make the setup's project ${project.name}: ${message}")
			}
		}
	}
	Ok({})
}

## The setup at `named`, or at liton.setup.json if `named` is "" and there
## is one, or else liton's own.
setup! : Str => Try(Setup.Declared, Str)
setup! = |named| {
	path = if (named == "") "liton.setup.json" else named
	match Path.read_utf8!(Path.utf8(path)) {
		Ok(text) => Setup.from_json(text).map_err(|_| "${path} is not a setup, as `liton setup` writes from a Litonfile")
		Err(_) if named == "" => Ok(Default.setup)
		Err(problem) => Err("can't read the setup ${path}: ${Str.inspect(problem)}")
	}
}

## The transformers `named`, in the order each may use the one before.
transformers_named : List(Str) -> Try(List(Transformer.Part), Str)
transformers_named = |named| {
	ids = named.map(|id| id.trim()).drop_if(|id| id == "")
	known = [AttentionTransformer.part, LimitsTransformer.part, NeedsYou.part]
	match ids.find_first(|id| !known.any(|part| part.id == id)) {
		Ok(unknown) => Err("no transformer is called ${unknown}; there are ${Str.join_with(known.map(|part| part.id), ", ")}")
		Err(NotFound) => Ok(known.keep_if(|part| ids.contains(part.id)))
	}
}

## The parts of the mock LITON_MOCK names: all for `on` (or nothing),
## none for `off`, or else some of `agents`, `rooms` and `tickets`,
## comma-separated.
mock_parts : Str -> Try(Mock.Parts, Str)
mock_parts = |named| {
	names = named.split_on(",").map(|name| name.trim()).drop_if(|name| name == "")
	known = ["agents", "rooms", "tickets"]
	if names.is_empty() or names == ["on"] {
		Ok({ agents: Bool.True, rooms: Bool.True, tickets: Bool.True })
	} else if names == ["off"] {
		Ok({ agents: Bool.False, rooms: Bool.False, tickets: Bool.False })
	} else {
		match names.find_first(|name| !known.contains(name)) {
			Ok(unknown) => Err("LITON_MOCK is on, off or some of ${Str.join_with(known, ", ")}, comma-separated, not ${unknown}")
			Err(NotFound) => Ok({ agents: names.contains("agents"), rooms: names.contains("rooms"), tickets: names.contains("tickets") })
		}
	}
}

expect mock_parts("rooms, tickets") == Ok({ agents: Bool.False, rooms: Bool.True, tickets: Bool.True }) and mock_parts("on") == mock_parts("agents,rooms,tickets") and mock_parts("off").map_ok(|parts| parts.agents or parts.rooms or parts.tickets) == Ok(Bool.False) and mock_parts("rooms,nope").is_err()

## What `given` holds, or else its problem on stderr and the daemon stopped.
checked! : Try(a, Str) => Try(a, [Exit(I64)])
checked! = |given|
	match given {
		Ok(value) => Ok(value)
		Err(problem) => {
			logged!(problem)
			Err(Exit(5))
		}
	}

## Nothing to do at shutdown. Stopped by SIGTERM, as systemd stops a
## service, the daemon exits 0 rather than the platform's 143, which would
## leave a service stopped or restarted as failed.
shutdown! : Server.ShutdownReason, Context => Try({}, [Exit(I64)])
shutdown! = |reason, _context|
	match reason {
		Terminate => Err(Exit(0))
		_ => Ok({})
	}

## Answers a request: the UI's redirect, the protocol's manifest, calls
## and polls, voice's audio, and pairing and the devices paired, refusing
## other sites and, where LITON_AUTH asks it to, devices not paired.
respond! : Server.Request, Context => Try(Server.Outcome, [ServerErr(Str)])
respond! = |request, context| {
	asked = {
		authority: match request.authority() {
			Present(named) => Present({ host: named.host(), port: named.port() })
			Absent => Absent
		},
		posted: match request.method() {
			POST => Bool.True
			_ => Bool.False
		},
		headers: request.headers().map(|field| { name: field.name, value: field.value }),
	}
	response =
		match cross_site_refusal(context.allowed_hosts, asked) {
			Err(why) => Ok(text(403, why))
			Ok({}) => routed!(context, request, asked.headers)
		}
	match response {
		Ok(answer) => Ok(Server.respond(answer))
		Err(err) => Ok(Server.respond(text(500, Str.inspect(err))))
	}
}

## Answers a request of this site, once its device is known: every route of
## /liton/v1 but pairing answers a device that must be paired and isn't
## with 401.
routed! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
routed! = |started, request, headers| {
	served = hosted!(started)?
	path =
		match request.target() {
			Resource({ raw_path, .. }) => raw_path
			_ => ""
		}
	# `?open`: a workspace's file to show in place (`workspace_file!`).
	opened =
		match request.target() {
			Resource({ raw_query: Present(query), .. }) => query.split_on("&").contains("open")
			_ => Bool.False
		}
	if path == "/liton/v1/tick" {
		return ticked!(served, request, headers)
	}
	seen = if (path.starts_with("/liton/v1/") and !["/liton/v1/pair", "/liton/v1/invite", "/liton/v1/login/begin", "/liton/v1/login/finish", Connections.callback_path].contains(path)) signed_in!(served, headers)? else Ok(Open)
	context = asked_by!(served, seen ?? Open)?
	match (seen, request.method(), path) {
		(_, POST, "/liton/v1/passkeys/register/begin") => register_begun!(context, request, headers, seen.is_ok())
		(_, POST, "/liton/v1/passkeys/register/finish") => register_finished!(context, request, headers)
		(Err(Unpaired), _, _) =>
			Ok(text(401, "this device isn't signed in: sign in with a passkey, or pair it with a code from `liton pair` on the daemon's machine or Settings → Passkeys & devices on a device signed in").add_header("WWW-Authenticate", "Bearer realm=\"liton\""))
		(_, _, _) if !route_allowed(context.access, path) => Ok(text(403, "this device's role can't use ${path}"))
		(_, GET, "/") => Ok(Response.from_status(302).with_headers([{ name: "Location", value: "/ui/index.html" }]))
		(_, GET, "/liton/v1/manifest") => manifest!(context, ui_address(context, request, headers))
		(_, POST, "/liton/v1/call") => call!(context, request)
		(Ok(Device(_)), POST, "/liton/v1/mcp") => mcp!(context, request)
		(Ok(Device(_)), _, "/liton/v1/mcp") => Ok(text(405, "the MCP face answers POSTs alone: it streams nothing").add_header("Allow", "POST"))
		(_, _, "/liton/v1/mcp") => Ok(text(401, "the MCP face answers a device signed in with a token, as an agent's session is").add_header("WWW-Authenticate", "Bearer realm=\"liton\""))
		(_, POST, "/liton/v1/poll") => polled_topics!(context, request)
		(_, POST, "/liton/v1/refresh") => refreshed!(context)
		(_, POST, "/liton/v1/pair") => paired!(context, request, headers)
		(_, POST, "/liton/v1/invite") => invited!(context, request, headers)
		(Ok(device), GET, "/liton/v1/devices") => devices!(context, device)
		(_, POST, "/liton/v1/devices/code") => pairing_code!(context, request, headers)
		(Ok(device), POST, "/liton/v1/devices/revoke") => revoked!(context, request, device)
		(_, GET, "/liton/v1/passkeys") => passkeys!(context)
		(_, POST, "/liton/v1/passkeys/delete") => passkey_deleted!(context, request)
		(_, POST, "/liton/v1/login/begin") => login_begun!(context, request, headers)
		(_, POST, "/liton/v1/login/finish") => login_finished!(context, request, headers)
		(Ok(Device(id)), POST, "/liton/v1/logout") => logged_out!(context, id)
		(_, POST, _) if path.starts_with(audio_route) => audio_chunk!(context, request, path.drop_prefix(audio_route))
		(_, GET, _) if path == Connections.callback_path => sign_in_callback!(context, request, headers)
		(_, GET, _) if path.starts_with(connections_route) => sign_in_page!(context, request, headers, path.drop_prefix(connections_route))
		(_, GET, _) if path.starts_with(attachments_route) => attachment!(context, path.drop_prefix(attachments_route))
		(_, GET, _) if path.starts_with(room_files_route) => room_file!(context, path.drop_prefix(room_files_route))
		(_, GET, _) if path.starts_with(Files.route) => workspace_file!(context, path.drop_prefix(Files.route), opened)
		(_, GET, _) if path.starts_with(TicketStore.image_route) => ticket_image!(context.db, path.drop_prefix(TicketStore.image_route))
		_ => Ok(text(404, "Not found"))
	}
}

## The context of a request from `asking`: its person, the owner where no
## device need be, and what their role lets them do.
asked_by! : Context, [Device(Str), Open] => Try(Context, _)
asked_by! = |served, asking| {
	signing_in : List({ person_id : Str })
	signing_in = match asking {
		Device(id) => Sqlite.query_many!({ db: served.db, query: "SELECT person_id FROM devices WHERE id = :id;", params: { id }, limits: Sqlite.default_query_limits })?
		Open => []
	}
	person = signing_in.first().map_ok(|row| row.person_id) ?? served.owner
	held : List({ role : Str })
	held = Sqlite.query_many!({ db: served.db, query: "SELECT role FROM persons WHERE id = :person;", params: { person }, limits: Sqlite.default_query_limits })?
	Ok({ ..served, asking, person, access: access_of(served.roles, held.first().map_ok(|row| row.role) ?? "") })
}

## The device a request comes from, by the token it shows (`Auth.credential`):
## `Device(id)` when the token is one paired and its session hasn't ended
## (`session_ms`, kept to the day), else `Open` when this request
## needn't be paired (`Auth.required`), or else `Unpaired`. A device's last
## use is kept to the minute.
signed_in! : Context, List({ name : Str, value : Str }) => Try(Try([Device(Str), Open], [Unpaired]), _)
signed_in! = |context, headers| {
	unknown = if (Auth.required(context.auth, headers)) Err(Unpaired) else Ok(Open)
	match Auth.credential(headers) {
		Ok({ id, secret }) => {
			now = now_ms!()
			kept : List({ token_hash : Str })
			kept = Sqlite.query_many!({ db: context.db, query: "SELECT token_hash FROM devices WHERE id = :id AND (expires_at = 0 OR expires_at > :now);", params: { id, now }, limits: Sqlite.default_query_limits })?
			match kept {
				[{ token_hash }] if Auth.same(Sha256.hex(secret.to_utf8()), token_hash) => {
					Sqlite.execute!({ db: context.db, query: "UPDATE devices SET seen_at = :now WHERE id = :id AND seen_at < :since;", params: { id, now, since: now - 60_000 } })?
					Sqlite.execute!({ db: context.db, query: "UPDATE devices SET expires_at = :expires_at WHERE id = :id AND expires_at != 0 AND expires_at < :since;", params: { id, expires_at: now + session_ms, since: now + session_ms - 86_400_000 } })?
					Ok(Ok(Device(id)))
				}
				_ => Ok(unknown)
			}
		}
		Err(Missing) => Ok(unknown)
	}
}

## How long a pairing code lasts.
pairing_code_ms : I64
pairing_code_ms = 600_000

## How many pairings the daemon tries a minute, right or wrong: an 8-symbol
## code has 2^40 values, so guessing one before it expires is hopeless.
pairings_per_minute : I64
pairings_per_minute = 10

## Answers /liton/v1/pair: a pairing code, used once, for a token of a new
## device of the person it is for, the owner's from `liton pair`. A browser gets it as an HttpOnly cookie, out of its scripts'
## reach; a client asking `token: true`, as the CLI or another daemon, in
## the answer too.
paired! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
paired! = |context, request, headers| {
	db = context.db
	if !attempt_allowed!(db)? {
		return Ok(text(429, "too many pairing attempts; try again in a minute"))
	}
	given : Try({ code : Str, name : Try(Str, [Missing]), token : Try(Bool, [Missing]) }, _)
	given = Json.parse(read_json!(request)?)
	match given {
		Err(_) => Ok(text(400, "a pairing is {\"code\": \"ABCD-EFGH\", \"name\": \"this device's name\"}"))
		Ok({ code, name, token: wants_token }) => {
			used : List({ person_id : Str })
			used = Sqlite.query_many!({ db, query: "DELETE FROM pairing_codes WHERE code = :code AND expires_at > :now RETURNING person_id;", params: { code: Auth.typed_code(code), now: now_ms!() }, limits: Sqlite.default_query_limits })?
			person = used.first().map_ok(|row| if (row.person_id == "") context.owner else row.person_id) ?? ""
			if person == "" {
				return Ok(text(401, "that pairing code is wrong, used or expired"))
			}
			transaction = Sqlite.begin!(db, Immediate)?
			{ device, token } = device_made!(transaction, name ?? "", person)?
			audited!(transaction, { ..context, person, asking: Device(device.id) }, "device.paired", device.id, Json.to_str({ name: device.name }))?
			transaction.commit!()?
			body = if (wants_token == Ok(Bool.True)) Json.to_str({ device, token }) else Json.to_str({ device: device })
			Ok(json(body).add_header("Set-Cookie", Auth.cookie(token, Auth.secure(headers))))
		}
	}
}

## Whether the daemon tries another pairing or invite this minute
## (`pairings_per_minute`), counting this one if so.
attempt_allowed! : Sqlite.Db => Try(Bool, _)
attempt_allowed! = |db| {
	now = now_ms!()
	Sqlite.execute!({ db, query: "DELETE FROM pairing_attempts WHERE at < :since;", params: { since: now - 60_000 } })?
	attempts : { count : I64 }
	attempts = Sqlite.query!({ db, query: "SELECT count(*) AS count FROM pairing_attempts;", params: {}, limits: Sqlite.default_query_limits })?
	if attempts.count >= pairings_per_minute {
		return Ok(Bool.False)
	}
	Sqlite.execute!({ db, query: "INSERT INTO pairing_attempts (at) VALUES (:now);", params: { now } })?
	Ok(Bool.True)
}

## A new device of the person `person_id`, called `name`, and its token.
device_made! : Sqlite.Transaction, Str, Str => Try({ device : { id : Str, name : Str }, token : Str }, _)
device_made! = |transaction, name, person_id| {
	now = now_ms!()
	# SQLite's randomblob is its ChaCha20 generator, seeded from the system's.
	random : { id : Str, secret : Str }
	random = transaction.query!({ query: "SELECT lower(hex(randomblob(8))) AS id, lower(hex(randomblob(32))) AS secret;", params: {}, limits: Sqlite.default_query_limits })?
	trimmed = Str.from_utf8_lossy(name.trim().to_utf8().take_first(80))
	device = { id: random.id, name: if (trimmed == "") "A device" else trimmed }
	transaction.execute!({ query: "INSERT INTO devices (id, name, token_hash, created_at, seen_at, person_id) VALUES (:id, :name, :token_hash, :now, :now, :person_id);", params: { id: device.id, name: device.name, token_hash: Sha256.hex(random.secret.to_utf8()), now, person_id } })?
	Ok({ device, token: "${random.id}.${random.secret}" })
}

## Notes in the audit that the person and device asking in `context` did
## `action` to `subject`, as the JSON `detail` tells.
audited! : Sqlite.Transaction, Context, Str, Str, Str => Try({}, _)
audited! = |transaction, context, action, subject, detail| {
	device_id =
		match context.asking {
			Device(id) => id
			Open => ""
		}
	transaction.execute!({ query: "INSERT INTO audit (at, person_id, device_id, action, subject, detail) VALUES (:at, :person_id, :device_id, :action, :subject, :detail);", params: { at: now_ms!(), person_id: context.person, device_id, action, subject, detail } })
}

## The people of the box and how they get in, which the daemon offers
## itself.
people_provider : Manifest.Provider
people_provider = { id: "people", name: "People", capabilities: [Capability.people_v1] }

## How long an invite lasts: 7 days.
invite_ms : I64
invite_ms = 604_800_000

## The topic `people`: the owner first, then the people holding a role, by
## name, the invites not used yet, the roles the person asking may invite
## into, an operator any, an admin any but `operator`, and the agents added.
people! : Context => Try(People.Listing, _)
people! = |{ db, roles, access, .. }| {
	listed : List({ id : Str, name : Str, role : Str, agent : I64, owner : I64, passkeys : I64, devices : I64 })
	listed = Sqlite.query_many!({ db, query: "SELECT id, name, role, agent, owner, (SELECT count(*) FROM passkeys WHERE passkeys.person_id = persons.id) AS passkeys, (SELECT count(*) FROM devices WHERE devices.person_id = persons.id) AS devices FROM persons WHERE role != '' ORDER BY owner DESC, name, id;", params: {}, limits: Sqlite.default_query_limits })?
	invites : List({ id : Str, name : Str, role : Str, rooms : Str, expires_at : I64, agent : I64, person_id : Str })
	invites = Sqlite.query_many!({ db, query: "SELECT id, name, role, rooms, expires_at, agent, person_id FROM invites WHERE expires_at > :now ORDER BY expires_at;", params: { now: now_ms!() }, limits: Sqlite.default_query_limits })?
	agents : List({ person_id : Str, workspace : Str, agent : Str, model : Str, instructions : Str, approver : Str, paused : I64, role : Str })
	agents = Sqlite.query_many!({ db, query: "SELECT person_id, workspace, room_agents.agent AS agent, model, instructions, approver, paused, persons.role AS role FROM room_agents JOIN persons ON persons.id = room_agents.person_id WHERE persons.role != '' ORDER BY room_agents.created_at;", params: {}, limits: Sqlite.default_query_limits })?
	threads : List({ person_id : Str, room_id : Str, root : Str, session_id : Str })
	threads = Sqlite.query_many!({ db, query: "SELECT person_id, room_id, root, session_id FROM agent_threads ORDER BY created_at DESC;", params: {}, limits: Sqlite.default_query_limits })?
	Ok({
		people: listed.map(|person| { id: person.id, name: person.name, role: person.role, agent: person.agent == 1, owner: person.owner == 1, passkeys: person.passkeys.to_u32_wrap(), devices: person.devices.to_u32_wrap() }),
		invites: invites.map(|invite| { id: invite.id, name: invite.name, role: invite.role, rooms: Json.parse(invite.rooms) ?? [], expires: Chat.timestamp(invite.expires_at), agent: invite.agent == 1, person: invite.person_id }),
		roles: (if (access == Operator) ["operator"] else []).concat(roles.map(|role| role.name)),
		agents: agents.map(|row| { person: row.person_id, answers: { workspace: row.workspace, agent: row.agent, model: row.model, instructions: row.instructions }, paused: row.paused == 1, approver: row.approver, threads: threads.keep_if(|thread| thread.person_id == row.person_id).map(|thread| { room_id: thread.room_id, root: thread.root, session_id: thread.session_id }), can: agent_can(access_of(roles, row.role), row.approver != "") }),
	})
}

## What an agent of `access` can do in liton, as its page in Settings →
## People lists it: its tools' titles, and the projects its tickets are
## limited to, if any. `held`: its replies are approved first.
agent_can : Access, Bool -> List(Str)
agent_can = |access, held| {
	tools = McpFace.offered(|capability| allows(access, capability), held)
	projects = scoped_projects(access)
	limited = if (projects.is_empty() or !tools.any(|tool| tool.capability == "tickets.v1")) [] else ["In the projects ${Str.join_with(projects, ", ")}"]
	web = if (allows(access, "web")) ["Search and fetch the web"] else []
	tools.map(|tool| tool.title).concat(limited).concat(web)
}

expect {
	agent = { name: "agent", capabilities: ["rooms.v1", "tickets.v1"], presets: [], locked: Bool.True, projects: ["Feedback"] }
	agent_can(Holding(agent), Bool.True) == ["List tickets", "Read a ticket", "Create tickets", "Comment on tickets", "Move tickets", "List rooms", "Read files in rooms", "Attach files to replies", "Read room notes", "Save room notes", "Search rooms", "In the projects Feedback"]
		and agent_can(Holding({ ..agent, capabilities: ["rooms.v1"] }), Bool.False) == ["List rooms", "Read files in rooms", "Attach files to replies", "Read room notes", "Save room notes", "Search rooms", "Post in rooms"]
		and agent_can(Holding({ ..agent, capabilities: [] }), Bool.False) == []
		and agent_can(Holding({ ..agent, capabilities: ["web"] }), Bool.False) == ["Search and fetch the web"]
}

## Answers a people.v1 request. An invite is into a role the setup declares,
## or `operator` by an operator alone, and into rooms the box has. Removing
## a person takes their devices and rooms away and leaves their name to
## their messages; the owner stays, and only an operator removes an
## operator. A room's members are added by an operator or an admin of it,
## its admins by an operator alone. Only an operator adds an agent, a person
## holding the role `agent`, and sets or pauses what it answers with.
people_call! : Context, People.Request => Try(Protocol.Answer(People.Response), _)
people_call! = |context, asked| {
	db = context.db
	refused = |why| Ok(Ok(Rejected(why)))
	rooms : List({ id : Str })
	rooms = Sqlite.query_many!({ db, query: "SELECT id FROM rooms WHERE archived = 0;", params: {}, limits: Sqlite.default_query_limits })?
	match asked {
		Invite({ name, role, rooms: named, agent }) =>
			if name.trim() == "" {
				refused("an invite names whom it is for")
			} else if role == "operator" and context.access != Operator {
				refused("only an operator invites an operator")
			} else if role != "operator" and !context.roles.any(|declared| declared.name == role) {
				refused("the setup declares no role ${role}")
			} else {
				match named.find_first(|room_id| !rooms.any(|room| room.id == room_id)) {
					Ok(missing) => refused("there is no room ${missing}")
					Err(_) => {
						transaction = Sqlite.begin!(db, Immediate)?
						random : { id : Str, secret : Str }
						random = transaction.query!({ query: "SELECT lower(hex(randomblob(8))) AS id, lower(hex(randomblob(16))) AS secret;", params: {}, limits: Sqlite.default_query_limits })?
						transaction.execute!({ query: "INSERT INTO invites (id, secret_hash, name, role, rooms, expires_at, agent) VALUES (:id, :secret_hash, :name, :role, :rooms, :expires_at, :agent);", params: { id: random.id, secret_hash: Sha256.hex(random.secret.to_utf8()), name: name.trim(), role, rooms: Json.to_str(named), expires_at: now_ms!() + invite_ms, agent: if (agent) 1.I64 else 0 } })?
						audited!(transaction, context, "invite.made", random.id, Json.to_str({ name: name.trim(), role, rooms: named, agent }))?
						transaction.commit!()?
						Ok(Ok(Invited(random)))
					}
				}
			}
		Relink({ person }) => {
			found : List({ name : Str, role : Str, agent : I64 })
			found = Sqlite.query_many!({ db, query: "SELECT name, role, agent FROM persons WHERE id = :person AND role != '';", params: { person }, limits: Sqlite.default_query_limits })?
			match found {
				[{ role: "operator", .. }] if context.access != Operator => refused("only an operator relinks an operator")
				[kept] => {
					transaction = Sqlite.begin!(db, Immediate)?
					random : { id : Str, secret : Str }
					random = transaction.query!({ query: "SELECT lower(hex(randomblob(8))) AS id, lower(hex(randomblob(16))) AS secret;", params: {}, limits: Sqlite.default_query_limits })?
					transaction.execute!({ query: "INSERT INTO invites (id, secret_hash, name, role, rooms, expires_at, agent, person_id) VALUES (:id, :secret_hash, :name, :role, '[]', :expires_at, :agent, :person);", params: { id: random.id, secret_hash: Sha256.hex(random.secret.to_utf8()), name: kept.name, role: kept.role, expires_at: now_ms!() + invite_ms, agent: kept.agent, person } })?
					audited!(transaction, context, "invite.made", random.id, Json.to_str({ relink: person }))?
					transaction.commit!()?
					Ok(Ok(Invited(random)))
				}
				_ => refused("there is no person ${person}")
			}
		}
		Remove({ person }) => {
			found : List({ role : Str, owner : I64 })
			found = Sqlite.query_many!({ db, query: "SELECT role, owner FROM persons WHERE id = :person AND role != '';", params: { person }, limits: Sqlite.default_query_limits })?
			match found {
				[{ owner: 1, .. }] => refused("the owner can't be removed")
				[{ role: "operator", .. }] if context.access != Operator => refused("only an operator removes an operator")
				[_] => {
					transaction = Sqlite.begin!(db, Immediate)?
					transaction.execute!({ query: "DELETE FROM devices WHERE person_id = :person;", params: { person } })?
					transaction.execute!({ query: "DELETE FROM passkeys WHERE person_id = :person;", params: { person } })?
					transaction.execute!({ query: "DELETE FROM members WHERE person_id = :person;", params: { person } })?
					transaction.execute!({ query: "DELETE FROM room_agents WHERE person_id = :person;", params: { person } })?
					transaction.execute!({ query: "UPDATE persons SET role = '' WHERE id = :person;", params: { person } })?
					audited!(transaction, context, "person.removed", person, "{}")?
					transaction.commit!()?
					Ok(Ok(Accepted))
				}
				_ => refused("there is no person ${person}")
			}
		}
		Cancel({ id }) => {
			transaction = Sqlite.begin!(db, Immediate)?
			cancelled : List({ id : Str })
			cancelled = transaction.query_many!({ query: "DELETE FROM invites WHERE id = :id RETURNING id;", params: { id }, limits: Sqlite.default_query_limits })?
			if cancelled.is_empty() {
				return refused("there is no invite ${id}")
			}
			audited!(transaction, context, "invite.cancelled", id, "{}")?
			transaction.commit!()?
			Ok(Ok(Accepted))
		}
		CreateRoom(room) =>
			match room_created!(context, { name: room.name, about: room.about, kind: room.kind, private: room.private, open: Bool.False })? {
				Ok(room_id) => Ok(Ok(RoomCreated({ room_id: room_id })))
				Err(why) => refused(why)
			}
		UpdateRoom({ room, name, about, private }) =>
			match RoomStore.change_refusal(kept_room!(db, room)?, room, Update(name)) {
				Err(why) => refused(why)
				Ok({}) => {
					transaction = Sqlite.begin!(db, Immediate)?
					transaction.execute!({ query: "UPDATE rooms SET name = :name, about = :about, private = :private WHERE id = :room;", params: { room, name: name.trim(), about: about.trim(), private: if (private) 1.I64 else 0 } })?
					audited!(transaction, context, "room.updated", room, Json.to_str({ name: name.trim(), about: about.trim(), private }))?
					transaction.commit!()?
					Ok(Ok(Accepted))
				}
			}
		ArchiveRoom({ room }) => room_archived!(context, room, Bool.True)
		RestoreRoom({ room }) => room_archived!(context, room, Bool.False)
		RemoveMember({ room, person }) => {
			admins : List({ admin : I64 })
			admins = Sqlite.query_many!({ db, query: "SELECT admin FROM members WHERE room_id = :room AND person_id = :person AND admin = 1;", params: { room, person: context.person }, limits: Sqlite.default_query_limits })?
			if context.access != Operator and admins.is_empty() {
				refused("only an operator or an admin of the room removes its members")
			} else {
				transaction = Sqlite.begin!(db, Immediate)?
				removed : List({ room_id : Str })
				removed = transaction.query_many!({ query: "DELETE FROM members WHERE room_id = :room AND person_id = :person RETURNING room_id;", params: { room, person }, limits: Sqlite.default_query_limits })?
				if removed.is_empty() {
					return refused("${person} isn't a member of ${room}")
				}
				audited!(
					transaction,
					context,
					"member.removed",
					room,
					Json.to_str({ person: person }),
				)?
				transaction.commit!()?
				Ok(Ok(Accepted))
			}
		}
		Rename({ person, name }) => {
			named = Str.from_utf8_lossy(name.trim().to_utf8().take_first(80))
			if named == "" {
				refused("a person's name has a letter or digit")
			} else if person != context.person and context.access != Operator {
				refused("only an operator renames someone else")
			} else {
				transaction = Sqlite.begin!(db, Immediate)?
				renamed : List({ id : Str })
				renamed = transaction.query_many!({ query: "UPDATE persons SET name = :name WHERE id = :person AND role != '' RETURNING id;", params: { person, name: named }, limits: Sqlite.default_query_limits })?
				if renamed.is_empty() {
					return refused("there is no person ${person}")
				}
				audited!(transaction, context, "person.renamed", person, Json.to_str({ name: named }))?
				transaction.commit!()?
				Ok(Ok(Accepted))
			}
		}
		AddAgent({ name, rooms: named, answers, approver, role }) =>
			match agent_refusal(context, rooms.map(|room| room.id), named, answers, approver, role) {
				Err(why) => refused(why)
				Ok({}) if name.trim() == "" => refused("an agent has a name")
				Ok({}) => {
					transaction = Sqlite.begin!(db, Immediate)?
					made : { id : Str }
					made = transaction.query!({ query: "INSERT INTO persons (id, name, role, agent, created_at) VALUES (lower(hex(randomblob(8))), :name, :role, 1, :now) RETURNING id;", params: { name: Str.from_utf8_lossy(name.trim().to_utf8().take_first(80)), role, now: now_ms!() }, limits: Sqlite.default_query_limits })?
					transaction.execute!({ query: "INSERT INTO room_agents (person_id, workspace, agent, model, instructions, approver, created_at) VALUES (:person, :workspace, :agent, :model, :instructions, :approver, :now);", params: { person: made.id, workspace: answers.workspace, agent: answers.agent, model: answers.model, instructions: answers.instructions, approver, now: now_ms!() } })?
					for room in named {
						member_added!(transaction, context, room, made.id, Bool.False)?
					}
					audited!(transaction, context, "agent.added", made.id, Json.to_str({ name: name.trim(), rooms: named, answers, approver, role }))?
					transaction.commit!()?
					Ok(Ok(Added({ person: made.id })))
				}
			}
		SetAgent({ person, answers, approver, role }) =>
			match agent_refusal(context, [], [], answers, approver, role) {
				Err(why) => refused(why)
				Ok({}) => {
					transaction = Sqlite.begin!(db, Immediate)?
					set : List({ person_id : Str })
					set = transaction.query_many!({ query: "UPDATE room_agents SET workspace = :workspace, agent = :agent, model = :model, instructions = :instructions, approver = :approver WHERE person_id = :person RETURNING person_id;", params: { person, workspace: answers.workspace, agent: answers.agent, model: answers.model, instructions: answers.instructions, approver }, limits: Sqlite.default_query_limits })?
					if set.is_empty() {
						return refused("there is no agent ${person}")
					}
					transaction.execute!({ query: "UPDATE persons SET role = :role WHERE id = :person AND role != '';", params: { person, role } })?
					audited!(transaction, context, "agent.set", person, Json.to_str({ answers, approver, role }))?
					transaction.commit!()?
					Ok(Ok(Accepted))
				}
			}
		Pause({ person, paused }) =>
			if context.access != Operator {
				refused("only an operator pauses an agent")
			} else {
				transaction = Sqlite.begin!(db, Immediate)?
				set : List({ person_id : Str })
				set = transaction.query_many!({ query: "UPDATE room_agents SET paused = :paused WHERE person_id = :person RETURNING person_id;", params: { person, paused: if (paused) 1.I64 else 0 }, limits: Sqlite.default_query_limits })?
				if set.is_empty() {
					return refused("there is no agent ${person}")
				}
				audited!(transaction, context, if (paused) "agent.paused" else "agent.resumed", person, "{}")?
				transaction.commit!()?
				Ok(Ok(Accepted))
			}
		AddMember({ room, person, admin }) => {
			admins : List({ admin : I64 })
			admins = Sqlite.query_many!({ db, query: "SELECT admin FROM members WHERE room_id = :room AND person_id = :person AND admin = 1;", params: { room, person: context.person }, limits: Sqlite.default_query_limits })?
			known : List({ id : Str })
			known = Sqlite.query_many!({ db, query: "SELECT id FROM persons WHERE id = :person AND role != '';", params: { person }, limits: Sqlite.default_query_limits })?
			if !rooms.any(|kept| kept.id == room) {
				refused("there is no room ${room}")
			} else if known.is_empty() {
				refused("there is no person ${person}")
			} else if admin and context.access != Operator {
				refused("only an operator makes a room's admins")
			} else if context.access != Operator and admins.is_empty() {
				refused("only an operator or an admin of the room adds its members")
			} else {
				transaction = Sqlite.begin!(db, Immediate)?
				member_added!(transaction, context, room, person, admin)?
				transaction.commit!()?
				Ok(Ok(Accepted))
			}
		}
	}
}

## Archives the room `room_id`, taking it out of everyone's rooms and keeping
## its messages, members and files, or restores it, noted in the audit.
room_archived! : Context, Str, Bool => Try(Protocol.Answer(People.Response), _)
room_archived! = |context, room_id, archiving|
	match RoomStore.change_refusal(kept_room!(context.db, room_id)?, room_id, if (archiving) Archive else Restore) {
		Err(why) => Ok(Ok(Rejected(why)))
		Ok({}) => {
			transaction = Sqlite.begin!(context.db, Immediate)?
			transaction.execute!({ query: "UPDATE rooms SET archived = :archived WHERE id = :room_id;", params: { room_id, archived: if (archiving) 1.I64 else 0 } })?
			audited!(transaction, context, if (archiving) "room.archived" else "room.restored", room_id, "{}")?
			transaction.commit!()?
			Ok(Ok(Accepted))
		}
	}

## Makes `person` a member of the room `room_id`, its admin if `admin`, or
## no longer if not, noted in the audit if that changes anything.
member_added! : Sqlite.Transaction, Context, Str, Str, Bool => Try({}, _)
member_added! = |transaction, context, room_id, person, admin| {
	changed : List({ room_id : Str })
	changed = transaction.query_many!({ query: "INSERT INTO members (room_id, person_id, admin, added_by, added_at) VALUES (:room_id, :person, :admin, :added_by, :now) ON CONFLICT (room_id, person_id) DO UPDATE SET admin = excluded.admin WHERE members.admin != excluded.admin RETURNING room_id;", params: { room_id, person, admin: if (admin) 1.I64 else 0, added_by: context.person, now: now_ms!() }, limits: Sqlite.default_query_limits })?
	if changed.is_empty() {
		return Ok({})
	}
	audited!(transaction, context, "member.added", room_id, Json.to_str({ person, admin }))
}

## Why an operator alone adds agents, or sets what one answers with: in a
## workspace, as a kind of agent, in rooms of the box (`known`), its replies
## approved by no one or by a role there is.
agent_refusal : Context, List(Str), List(Str), People.Answers, Str, Str -> Try({}, Str)
agent_refusal = |context, known, rooms, answers, approver, role|
	if context.access != Operator {
		Err("only an operator adds agents and sets what they answer with")
	} else if answers.workspace == "" or answers.agent == "" {
		Err("an agent answers from a workspace, as a kind of agent")
	} else if role == "operator" or (role != "agent" and !context.roles.any(|declared| declared.name == role)) {
		Err("an agent holds the role agent or another the setup declares, but operator")
	} else if approver != "" and approver != "operator" and !context.roles.any(|declared| declared.name == approver) {
		Err("the setup declares no role ${approver}")
	} else {
		match rooms.find_first(|room_id| !known.contains(room_id)) {
			Ok(missing) => Err("there is no room ${missing}")
			Err(_) => Ok({})
		}
	}

## Makes the room `room`, its id its name's (`RoomStore.id_of_name`), and
## the owner and the person asking its admins, or says why not: a room of
## that id was made already, even if archived since. Joined freely if `open`.
room_created! : Context, { name : Str, about : Str, kind : Rooms.Kind, private : Bool, open : Bool } => Try(Try(Str, Str), _)
room_created! = |context, { name, about, kind, private, open }| {
	room_id = RoomStore.id_of_name(name)
	if room_id == "" {
		return Ok(Err("a room's name needs a letter or digit"))
	}
	transaction = Sqlite.begin!(context.db, Immediate)?
	made : List({ id : Str })
	made = transaction.query_many!({ query: "INSERT INTO rooms (id, name, about, kind, private, open, created_by, created_at) VALUES (:id, :name, :about, :kind, :private, :open, :created_by, :now) ON CONFLICT (id) DO NOTHING RETURNING id;", params: { id: room_id, name: name.trim(), about: about.trim(), kind: RoomStore.kind_text(kind), private: if (private) 1.I64 else 0, open: if (open) 1.I64 else 0, created_by: context.person, now: now_ms!() }, limits: Sqlite.default_query_limits })?
	if made.is_empty() {
		return Ok(Err("there is a room ${room_id} already"))
	}
	audited!(transaction, context, "room.made", room_id, Json.to_str({ name: name.trim(), kind: RoomStore.kind_text(kind), private, open }))?
	for admin in if (context.person == context.owner) [context.owner] else [context.owner, context.person] {
		member_added!(transaction, context, room_id, admin, Bool.True)?
	}
	transaction.commit!()?
	Ok(Ok(room_id))
}

## Answers /liton/v1/invite: an invite's secret, good once within its 7
## days. An agent's, asked `token: true`, gives a token device of a new
## agent person, named as the invite and holding its role, a member of its
## rooms, or of the person it relinks; the token comes in the answer and as
## a cookie. A person's answers what the browser asks to make a passkey,
## which /liton/v1/passkeys/register/finish then makes for the new person,
## or the person it relinks, spending the invite (`grant_spent!`).
invited! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
invited! = |context, request, headers| {
	db = context.db
	if !attempt_allowed!(db)? {
		return Ok(text(429, "too many pairing attempts; try again in a minute"))
	}
	given : Try({ secret : Str, name : Try(Str, [Missing]), token : Try(Bool, [Missing]) }, _)
	given = Json.parse(read_json!(request)?)
	match given {
		Ok({ secret, name, token: wants_token }) => {
			found : List({ id : Str, name : Str, role : Str, agent : I64, person_id : Str })
			found = Sqlite.query_many!({ db, query: "SELECT id, name, role, agent, person_id FROM invites WHERE secret_hash = :secret_hash AND expires_at > :now;", params: { secret_hash: Sha256.hex(secret.to_utf8()), now: now_ms!() }, limits: Sqlite.default_query_limits })?
			match (found, wants_token == Ok(Bool.True)) {
				([invite], Bool.True) if invite.agent == 1 => {
					transaction = Sqlite.begin!(db, Immediate)?
					made : { id : Str }
					made = transaction.query!({ query: "SELECT CASE WHEN :person = '' THEN lower(hex(randomblob(8))) ELSE :person END AS id;", params: { person: invite.person_id }, limits: Sqlite.default_query_limits })?
					match grant_spent!(transaction, context, "invite:${invite.id}", made.id, "")? {
						Err(why) => Ok(text(401, why))
						Ok({}) => {
							{ device, token } = device_made!(transaction, name ?? invite.name, made.id)?
							audited!(transaction, { ..context, person: made.id, asking: Device(device.id) }, "device.paired", device.id, Json.to_str({ name: device.name }))?
							transaction.commit!()?
							person = { id: made.id, name: invite.name, role: invite.role }
							Ok(json(Json.to_str({ device, person, token })).add_header("Set-Cookie", Auth.cookie(token, Auth.secure(headers))))
						}
					}
				}
				([invite], Bool.False) if invite.agent == 0 =>
					match passkey_site(context, request, headers) {
						Err(refused) => Ok(refused)
						Ok({ rp_id, .. }) => {
							made : { id : Str }
							made = Sqlite.query!({ db, query: "SELECT CASE WHEN :person = '' THEN lower(hex(randomblob(8))) ELSE :person END AS id;", params: { person: invite.person_id }, limits: Sqlite.default_query_limits })?
							kept : List({ id : Str })
							kept = Sqlite.query_many!({ db, query: "SELECT id FROM passkeys WHERE person_id = :person AND rp_id = :rp_id;", params: { person: made.id, rp_id }, limits: Sqlite.default_query_limits })?
							challenge = challenge_made!(db, "register", made.id, "invite:${invite.id}")?
							Ok(json(Json.to_str({ challenge, rp_id, user_id: WebAuthn.base64url(made.id.to_utf8()), user_name: "${invite.name} (${rp_id})", display_name: invite.name, exclude: kept.map(|row| row.id), unnamed: Bool.False, invite: { name: invite.name, role: invite.role } })))
						}
					}
				([invite], _) if invite.agent == 1 => Ok(text(400, "this invite is an agent's: redeem it with {\"secret\": \"…\", \"token\": true} for a token"))
				([_], _) => Ok(text(400, "this invite is a person's: open its link in a browser to make a passkey"))
				_ => Ok(text(401, "that invite is wrong, used or expired"))
			}
		}
		_ => Ok(text(400, "an invite is redeemed with {\"secret\": \"…\"}"))
	}
}

## Spends what grants a new passkey or token of `person_id`, or says why it
## can't: a pairing code (`pair:<code>`), which names the owner
## `person_name` while they are still called "Owner"; or an invite
## (`invite:<id>`), which makes the person it is for, holding its role and
## a member of its rooms, unless it relinks one already there.
grant_spent! : Sqlite.Transaction, Context, Str, Str, Str => Try(Try({}, Str), _)
grant_spent! = |transaction, context, grant, person_id, person_name| {
	now = now_ms!()
	as_person = { ..context, person: person_id }
	if grant.starts_with("pair:") {
		spent : List({ code : Str })
		spent = transaction.query_many!({ query: "DELETE FROM pairing_codes WHERE code = :code AND expires_at > :now RETURNING code;", params: { code: grant.drop_prefix("pair:"), now }, limits: Sqlite.default_query_limits })?
		if spent.is_empty() {
			return Ok(Err("that pairing code was used or expired meanwhile"))
		}
		named = Str.from_utf8_lossy(person_name.trim().to_utf8().take_first(80))
		renamed : List({ id : Str })
		renamed = if (named == "") [] else transaction.query_many!({ query: "UPDATE persons SET name = :name WHERE id = :id AND owner = 1 AND name = 'Owner' RETURNING id;", params: { id: person_id, name: named }, limits: Sqlite.default_query_limits })?
		if !renamed.is_empty() {
			audited!(transaction, as_person, "person.renamed", person_id, Json.to_str({ name: named }))?
		}
		return Ok(Ok({}))
	}
	used : List({ id : Str, name : Str, role : Str, rooms : Str, agent : I64, person_id : Str })
	used = transaction.query_many!({ query: "DELETE FROM invites WHERE id = :id AND expires_at > :now RETURNING id, name, role, rooms, agent, person_id;", params: { id: grant.drop_prefix("invite:"), now }, limits: Sqlite.default_query_limits })?
	match used {
		[invite] if invite.person_id == "" => {
			transaction.execute!({ query: "INSERT INTO persons (id, name, role, agent, created_at) VALUES (:id, :name, :role, :agent, :now);", params: { id: person_id, name: invite.name, role: invite.role, agent: invite.agent, now } })?
			audited!(transaction, as_person, "invite.redeemed", invite.id, Json.to_str({ person: person_id, name: invite.name, role: invite.role }))?
			rooms : List(Str)
			rooms = Json.parse(invite.rooms) ?? []
			for room in rooms {
				member_added!(transaction, as_person, room, person_id, Bool.False)?
			}
			Ok(Ok({}))
		}
		[invite] => {
			kept : List({ id : Str })
			kept = transaction.query_many!({ query: "SELECT id FROM persons WHERE id = :id AND role != '';", params: { id: invite.person_id }, limits: Sqlite.default_query_limits })?
			if kept.is_empty() {
				return Ok(Err("the person this invite relinks was removed"))
			}
			audited!(transaction, as_person, "invite.redeemed", invite.id, Json.to_str({ person: person_id, relink: Bool.True }))
				.map_ok(|_| Ok({}))
		}
		_ => Ok(Err("that invite was used or expired meanwhile"))
	}
}

## Answers /liton/v1/devices: the devices of the person asking, the oldest
## first, the one asking marked `current`, each with when its session ends
## (0 for a token device, which doesn't). A token is never shown.
devices! : Context, [Device(Str), Open] => Try(Response, _)
devices! = |{ db, person, .. }, asking| {
	listed : List({ id : Str, name : Str, created_at : I64, seen_at : I64, expires_at : I64 })
	listed = Sqlite.query_many!({ db, query: "SELECT id, name, created_at, seen_at, expires_at FROM devices WHERE person_id = :person ORDER BY created_at, id;", params: { person }, limits: Sqlite.default_query_limits })?
	Ok(json(Json.to_str({ devices: listed.map(|{ id, name, created_at, seen_at, expires_at }| { id, name, created_at, seen_at, expires_at, current: asking == Device(id) }) })))
}

## Answers /liton/v1/devices/code: a new pairing code for another device of
## the person asking, for `pairing_code_ms`, when it expires, and the link
## to the UI that pairs a browser with it, at the box's `ui_address`.
pairing_code! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
pairing_code! = |context, request, headers| {
	{ db, person, .. } = context
	now = now_ms!()
	Sqlite.execute!({ db, query: "DELETE FROM pairing_codes WHERE expires_at <= :now;", params: { now } })?
	random : { bytes : Sqlite.Blob }
	random = Sqlite.query!({ db, query: "SELECT randomblob(8) AS bytes;", params: {}, limits: Sqlite.default_query_limits })?
	code = Auth.code(random.bytes.to_bytes())
	expires_at = now + pairing_code_ms
	Sqlite.execute!({ db, query: "INSERT INTO pairing_codes (code, expires_at, person_id) VALUES (:code, :expires_at, :person);", params: { code, expires_at, person } })?
	link = "${ui_address(context, request, headers)}/ui/index.html#pair=${code}"
	Ok(json(Json.to_str({ code, expires_at, link })))
}

## Answers /liton/v1/devices/revoke: forgets the device `id` names, one of
## the person asking, so its token is refused from then on. The device
## revoking itself is signed out.
revoked! : Context, Server.Request, [Device(Str), Open] => Try(Response, _)
revoked! = |context, request, asking| {
	db = context.db
	given : Try({ id : Str }, _)
	given = Json.parse(read_json!(request)?)
	match given {
		Err(_) => Ok(text(400, "a revocation is {\"id\": \"the device's id\"}"))
		Ok({ id }) => {
			transaction = Sqlite.begin!(db, Immediate)?
			revoked : List({ id : Str })
			revoked = transaction.query_many!({ query: "DELETE FROM devices WHERE id = :id AND person_id = :person RETURNING id;", params: { id, person: context.person }, limits: Sqlite.default_query_limits })?
			if !revoked.is_empty() {
				audited!(transaction, context, "device.revoked", id, "{}")?
			}
			transaction.commit!()?
			Ok(if (asking == Device(id)) json("{}").add_header("Set-Cookie", Auth.cleared_cookie) else json("{}"))
		}
	}
}

## How long a session a passkey opens lasts unused: 30 days from its last
## use.
session_ms : I64
session_ms = 2_592_000_000

## How long a passkey's challenge lasts: 5 minutes.
challenge_ms : I64
challenge_ms = 300_000

## The site passkeys are for, LITON_RP_ID, and the origin a browser on it
## shows, when the request came to it; else why passkeys can't be used.
passkey_site : Context, Server.Request, List({ name : Str, value : Str }) -> Try({ rp_id : Str, origin : Str }, Response)
passkey_site = |context, request, headers| {
	rp_id = context.rp_id
	(host, _) = served_at(request)
	if rp_id == "" {
		Err(text(503, "passkeys need the box's name: set LITON_RP_ID, such as box.example.ts.net"))
	} else if !host.caseless_ascii_equals(rp_id) {
		Err(text(403, "passkeys are for ${rp_id}: open https://${rp_id}/ui/index.html to use them"))
	} else {
		Ok({ rp_id, origin: ui_address(context, request, headers) })
	}
}

## The host and the port, as `:8095` or "", a request came to.
served_at : Server.Request -> (Str, Str)
served_at = |request|
	match request.authority() {
		Present(named) =>
			match named.port() {
				Present(number) => (named.host(), ":${number.to_str()}")
				Absent => (named.host(), "")
			}
		Absent => ("", "")
	}

## Where the box's UI is, for the links it gives: at its name
## (`LITON_RP_ID`), where passkeys work, `https://<name>`, with the port
## the request came to if it came to that name, or `http://localhost:<port>`;
## without a name, where the request came to.
ui_address : Context, Server.Request, List({ name : Str, value : Str }) -> Str
ui_address = |{ rp_id, .. }, request, headers| {
	(host, port) = served_at(request)
	secure = Auth.secure(headers)
	if rp_id == "" {
		"${if (secure) "https" else "http"}://${if (host == "") "localhost" else host}${port}"
	} else if rp_id == "localhost" and !secure {
		"http://localhost${port}"
	} else if host.caseless_ascii_equals(rp_id) {
		"https://${rp_id}${port}"
	} else {
		"https://${rp_id}"
	}
}

## A new challenge, to `purpose` (`register` or `login`), for the person
## `person_id` ("" for whoever answers it), given by `grant`, an invite or a
## pairing code ("" for none), as base64url.
challenge_made! : Sqlite.Db, Str, Str, Str => Try(Str, _)
challenge_made! = |db, purpose, person_id, grant| {
	now = now_ms!()
	Sqlite.execute!({ db, query: "DELETE FROM challenges WHERE expires_at <= :now;", params: { now } })?
	random : { id : Str, bytes : Sqlite.Blob }
	random = Sqlite.query!({ db, query: "SELECT lower(hex(randomblob(8))) AS id, randomblob(32) AS bytes;", params: {}, limits: Sqlite.default_query_limits })?
	challenge = WebAuthn.base64url(random.bytes.to_bytes())
	Sqlite.execute!({ db, query: "INSERT INTO challenges (id, challenge, purpose, person_id, grant, expires_at) VALUES (:id, :challenge, :purpose, :person_id, :grant, :expires_at);", params: { id: random.id, challenge, purpose, person_id, grant, expires_at: now + challenge_ms } })?
	Ok(challenge)
}

## The challenge `challenge` to `purpose`, used up, if it is one not
## expired: whom it is for, and what grants it.
challenge_taken! : Sqlite.Transaction, Str, Str => Try(Try({ person_id : Str, grant : Str }, [NoChallenge]), _)
challenge_taken! = |transaction, challenge, purpose| {
	taken : List({ person_id : Str, grant : Str })
	taken = transaction.query_many!({ query: "DELETE FROM challenges WHERE challenge = :challenge AND purpose = :purpose AND expires_at > :now RETURNING person_id, grant;", params: { challenge, purpose, now: now_ms!() }, limits: Sqlite.default_query_limits })?
	Ok(taken.first().map_err(|_| NoChallenge))
}

## Answers /liton/v1/passkeys/register/begin: a challenge to make a
## passkey for this box with, for the person signed in, or the one a
## pairing `code` is for, which the passkey made spends; and what the
## browser asks for it: the site, the person, and the passkeys they have,
## not to make twice, and whether they are the owner still called "Owner",
## to be named.
register_begun! : Context, Server.Request, List({ name : Str, value : Str }), Bool => Try(Response, _)
register_begun! = |context, request, headers, signed| {
	given : Try({ code : Try(Str, [Missing]) }, _)
	given = Json.parse(read_json!(request)?)
	db = context.db
	match (passkey_site(context, request, headers), given) {
		(Err(refused), _) => Ok(refused)
		(_, Err(_)) => Ok(text(400, "a passkey is asked for with {}, or {\"code\": \"ABCD-EFGH\"} for a pairing code's person"))
		(Ok({ rp_id, .. }), Ok({ code })) => {
			granted : Try({ person : Str, grant : Str }, Str)
			granted =
				match code {
					Ok(typed) => {
						if !attempt_allowed!(db)? {
							return Ok(text(429, "too many pairing attempts; try again in a minute"))
						}
						codes : List({ person_id : Str })
						codes = Sqlite.query_many!({ db, query: "SELECT person_id FROM pairing_codes WHERE code = :code AND expires_at > :now;", params: { code: Auth.typed_code(typed), now: now_ms!() }, limits: Sqlite.default_query_limits })?
						codes.first().map_ok(|row| { person: if (row.person_id == "") context.owner else row.person_id, grant: "pair:${Auth.typed_code(typed)}" }).map_err(|_| "that pairing code is wrong, used or expired")
					}
					Err(Missing) if signed => Ok({ person: context.person, grant: "" })
					Err(Missing) => Err("sign in first, or make a passkey with a pairing code")
				}
			match granted {
				Err(why) => Ok(text(401, why))
				Ok({ person, grant }) => {
					named : { name : Str, owner : I64 }
					named = Sqlite.query!({ db, query: "SELECT name, owner FROM persons WHERE id = :id;", params: { id: person }, limits: Sqlite.default_query_limits })?
					kept : List({ id : Str })
					kept = Sqlite.query_many!({ db, query: "SELECT id FROM passkeys WHERE person_id = :person AND rp_id = :rp_id;", params: { person, rp_id }, limits: Sqlite.default_query_limits })?
					challenge = challenge_made!(db, "register", person, grant)?
					Ok(json(Json.to_str({ challenge, rp_id, user_id: WebAuthn.base64url(person.to_utf8()), user_name: "${named.name} (${rp_id})", display_name: named.name, exclude: kept.map(|row| row.id), unnamed: named.owner == 1 and named.name == "Owner" })))
				}
			}
		}
	}
}

## A new session of the person `person_id` on a device called `name`,
## signed in by the passkey `passkey_id`, lasting `session_ms` from its last
## use, noted in the audit, and its token.
session_made! : Sqlite.Transaction, Context, Str, Str, Str => Try({ device : { id : Str, name : Str }, token : Str }, _)
session_made! = |transaction, context, person_id, passkey_id, name| {
	{ device, token } = device_made!(transaction, name, person_id)?
	transaction.execute!({ query: "UPDATE devices SET passkey_id = :passkey_id, expires_at = :expires_at WHERE id = :id;", params: { id: device.id, passkey_id, expires_at: now_ms!() + session_ms } })?
	audited!(transaction, { ..context, person: person_id, asking: Device(device.id) }, "device.signed_in", device.id, Json.to_str({ name: device.name, passkey: passkey_id }))?
	Ok({ device, token })
}

## Answers /liton/v1/passkeys/register/finish: the new passkey of the person
## the challenge is for, once the browser's answer is checked
## (`WebAuthn.checked`): its credential id, its public key as SPKI, its
## algorithm, ES256, Ed25519 or RS256, the authenticator data and client
## data, each base64url, and a name for it. A refusal says why, and the
## daemon logs it (`passkey_refused!`).
register_finished! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
register_finished! = |context, request, headers| {
	given : Try({ challenge : Str, id : Str, public_key : Str, alg : I64, authenticator_data : Str, client_data : Str, name : Try(Str, [Missing]), person_name : Try(Str, [Missing]) }, _)
	given = Json.parse(read_json!(request)?)
	match (passkey_site(context, request, headers), given) {
		(Err(refused), _) => Ok(refused)
		(_, Err(_)) => Ok(passkey_refused!("register", 400, "the browser's answer was malformed: a passkey is {\"challenge\", \"id\", \"public_key\", \"alg\", \"authenticator_data\", \"client_data\", \"name\"}, its bytes base64url"))
		(Ok({ rp_id, origin }), Ok(made)) =>
			match (WebAuthn.from_base64url(made.public_key), WebAuthn.from_base64url(made.authenticator_data), WebAuthn.from_base64url(made.client_data)) {
				(Ok(spki), Ok(authenticator_data), Ok(client_data)) => {
					transaction = Sqlite.begin!(context.db, Immediate)?
					match challenge_taken!(transaction, made.challenge, "register")? {
						Err(NoChallenge) => Ok(passkey_refused!("register", 401, "that passkey request expired or was used; try again"))
						Ok({ person_id, grant }) =>
							match (WebAuthn.checked({ type: "webauthn.create", challenge: made.challenge, origin, rp_id }, client_data, authenticator_data), WebAuthn.public_key(made.alg, spki)) {
								(Err(why), _) => Ok(passkey_refused!("register", 400, why))
								(_, Err(Unsupported)) => Ok(passkey_refused!("register", 400, "this kind of passkey (COSE algorithm ${made.alg.to_str()}) isn't one liton takes: ES256, Ed25519, or RS256 of 2048 to 4096 bits"))
								(Ok(data), Ok(key)) => {
									now = now_ms!()
									name = Str.from_utf8_lossy((made.name ?? "").trim().to_utf8().take_first(80))
									stored : List({ id : Str })
									stored = transaction.query_many!({ query: "INSERT INTO passkeys (id, person_id, rp_id, alg, public_key, sign_count, backed_up, name, created_at, used_at) VALUES (:id, :person_id, :rp_id, :alg, :public_key, :sign_count, :backed_up, :name, :now, 0) ON CONFLICT (id) DO NOTHING RETURNING id;", params: { id: made.id, person_id, rp_id, alg: made.alg, public_key: Sqlite.Blob.from_bytes(key), sign_count: data.sign_count.to_i64(), backed_up: if (data.backed_up) 1.I64 else 0, name: if (name == "") "A passkey" else name, now }, limits: Sqlite.default_query_limits })?
									if stored.is_empty() {
										return Ok(passkey_refused!("register", 409, "that passkey is registered already"))
									}
									as_person = { ..context, person: person_id }
									audited!(transaction, as_person, "passkey.added", made.id, Json.to_str({ name, rp_id, backed_up: data.backed_up }))?
									if grant == "" {
										transaction.commit!()?
										return Ok(json(Json.to_str({ passkey: { id: made.id, name } })))
									}
									match grant_spent!(transaction, context, grant, person_id, made.person_name ?? "")? {
										Err(why) => return Ok(passkey_refused!("register", 401, why))
										Ok({}) => {}
									}
									{ device, token } = session_made!(transaction, context, person_id, made.id, if (name == "") "A device" else name)?
									person : { id : Str, name : Str, role : Str }
									person = transaction.query!({ query: "SELECT id, name, role FROM persons WHERE id = :id;", params: { id: person_id }, limits: Sqlite.default_query_limits })?
									transaction.commit!()?
									Ok(json(Json.to_str({ passkey: { id: made.id, name }, device, person })).add_header("Set-Cookie", Auth.cookie(token, Auth.secure(headers))))
								}
							}
					}
				}
				_ => Ok(passkey_refused!("register", 400, "the browser's answer was malformed: a passkey's public_key, authenticator_data and client_data are base64url"))
			}
	}
}

## Answers /liton/v1/login/begin: a challenge any passkey of this box
## answers, the person being whom it is for.
login_begun! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
login_begun! = |context, request, headers|
	match passkey_site(context, request, headers) {
		Err(refused) => Ok(refused)
		Ok(_) if !attempt_allowed!(context.db)? => Ok(text(429, "too many sign-in attempts; try again in a minute"))
		Ok({ rp_id, .. }) => Ok(json(Json.to_str({ challenge: challenge_made!(context.db, "login", "", "")?, rp_id })))
	}

## Answers /liton/v1/login/finish: a passkey's answer to a challenge, its
## credential id, authenticator data, client data and signature, each
## base64url, checked (`WebAuthn.checked`, liton-verify), for a session of
## the passkey's person on a new device called `name`, lasting `session_ms`
## from its last use, its token a cookie.
login_finished! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
login_finished! = |context, request, headers| {
	given : Try({ challenge : Str, id : Str, authenticator_data : Str, client_data : Str, signature : Str, name : Try(Str, [Missing]) }, _)
	given = Json.parse(read_json!(request)?)
	match (passkey_site(context, request, headers), given) {
		(Err(refused), _) => Ok(refused)
		(_, Err(_)) => Ok(passkey_refused!("sign-in", 400, "the browser's answer was malformed: a sign-in is {\"challenge\", \"id\", \"authenticator_data\", \"client_data\", \"signature\", \"name\"}, its bytes base64url"))
		(Ok(_), _) if !attempt_allowed!(context.db)? => Ok(text(429, "too many sign-in attempts; try again in a minute"))
		(Ok({ rp_id, origin }), Ok(answered)) =>
			match (WebAuthn.from_base64url(answered.authenticator_data), WebAuthn.from_base64url(answered.client_data), WebAuthn.from_base64url(answered.signature)) {
				(Ok(authenticator_data), Ok(client_data), Ok(signature)) => {
					transaction = Sqlite.begin!(context.db, Immediate)?
					kept : List({ person_id : Str, alg : I64, public_key : Sqlite.Blob, sign_count : I64, name : Str, role : Str })
					kept = transaction.query_many!({ query: "SELECT person_id, alg, public_key, sign_count, persons.name AS name, role FROM passkeys JOIN persons ON persons.id = passkeys.person_id WHERE passkeys.id = :id AND rp_id = :rp_id;", params: { id: answered.id, rp_id }, limits: Sqlite.default_query_limits })?
					match (challenge_taken!(transaction, answered.challenge, "login")?, kept) {
						(Err(NoChallenge), _) => Ok(passkey_refused!("sign-in", 401, "that sign-in expired or was used; try again"))
						(_, [passkey]) if passkey.role != "" =>
							match WebAuthn.checked({ type: "webauthn.get", challenge: answered.challenge, origin, rp_id }, client_data, authenticator_data) {
								Err(why) => Ok(passkey_refused!("sign-in", 401, why))
								Ok(data) if !WebAuthn.counted(passkey.sign_count.to_u32_wrap(), data.sign_count) => Ok(passkey_refused!("sign-in", 401, "this passkey's counter went back, as a copy's would: sign in with another"))
								Ok(_) if !verified!(context.verify, passkey.alg, passkey.public_key.to_bytes(), WebAuthn.signed_message(authenticator_data, client_data), signature) => Ok(passkey_refused!("sign-in", 401, "the passkey's signature is wrong"))
								Ok(data) => {
									now = now_ms!()
									transaction.execute!({ query: "UPDATE passkeys SET sign_count = :sign_count, backed_up = :backed_up, used_at = :now WHERE id = :id;", params: { id: answered.id, sign_count: data.sign_count.to_i64(), backed_up: if (data.backed_up) 1.I64 else 0, now } })?
									{ device, token } = session_made!(transaction, context, passkey.person_id, answered.id, answered.name ?? "")?
									transaction.commit!()?
									person = { id: passkey.person_id, name: passkey.name, role: passkey.role }
									Ok(json(Json.to_str({ device, person })).add_header("Set-Cookie", Auth.cookie(token, Auth.secure(headers))))
								}
							}
						_ => Ok(passkey_refused!("sign-in", 401, "this passkey isn't one of this box's people's: ask an operator for an invite"))
					}
				}
				_ => Ok(passkey_refused!("sign-in", 400, "the browser's answer was malformed: a sign-in's authenticator_data, client_data and signature are base64url"))
			}
	}
}

## A passkey refused making (`register`) or signing in (`sign-in`), with
## `status` and why, for the person, logged for the operator. Neither holds
## a secret: no challenge, key, signature or token.
passkey_refused! : Str, U16, Str => Response
passkey_refused! = |ceremony, status, why| {
	logged!("liton: refused a passkey's ${ceremony} (${status.to_str()}): ${why}")
	text(status, why)
}

## Whether `signature` of `message` is the key's, of the COSE algorithm
## `alg`, as liton-verify at `verifier` says.
verified! : Str, I64, List(U8), List(U8), List(U8) => Bool
verified! = |verifier, alg, key, message, signature|
	match Cmd.new_str(verifier).args_str([alg.to_str(), WebAuthn.hex(key), WebAuthn.hex(message), WebAuthn.hex(signature)]).exec_exit_code!() {
		Ok(0) => Bool.True
		Ok(_) => Bool.False
		Err(problem) => {
			logged!("liton: can't run ${verifier} to check a passkey: ${Str.inspect(problem)}")
			Bool.False
		}
	}

## Answers /liton/v1/logout: signs the device asking out, forgetting it.
logged_out! : Context, Str => Try(Response, _)
logged_out! = |context, device_id| {
	transaction = Sqlite.begin!(context.db, Immediate)?
	transaction.execute!({ query: "DELETE FROM devices WHERE id = :id;", params: { id: device_id } })?
	audited!(transaction, context, "device.signed_out", device_id, "{}")?
	transaction.commit!()?
	Ok(json("{}").add_header("Set-Cookie", Auth.cleared_cookie))
}

## Answers /liton/v1/passkeys: the passkeys of the person asking, the oldest
## first, each with the site it is for, whether it is backed up, as a synced
## one is, and whether this device signed in with it; and the box's site.
passkeys! : Context => Try(Response, _)
passkeys! = |context| {
	current =
		match context.asking {
			Device(id) => id
			Open => ""
		}
	listed : List({ id : Str, name : Str, rp_id : Str, backed_up : I64, created_at : I64, used_at : I64, current : I64 })
	listed = Sqlite.query_many!({ db: context.db, query: "SELECT id, name, rp_id, backed_up, created_at, used_at, EXISTS (SELECT 1 FROM devices WHERE devices.id = :current AND passkey_id = passkeys.id) AS current FROM passkeys WHERE person_id = :person ORDER BY created_at, id;", params: { person: context.person, current }, limits: Sqlite.default_query_limits })?
	Ok(json(Json.to_str({ passkeys: listed.map(|row| { id: row.id, name: row.name, rp_id: row.rp_id, backed_up: row.backed_up == 1, created_at: row.created_at, used_at: row.used_at, current: row.current == 1 }), rp_id: context.rp_id })))
}

## Answers /liton/v1/passkeys/delete: forgets a passkey of the person
## asking, and signs out the devices it signed in.
passkey_deleted! : Context, Server.Request => Try(Response, _)
passkey_deleted! = |context, request| {
	given : Try({ id : Str }, _)
	given = Json.parse(read_json!(request)?)
	match given {
		Err(_) => Ok(text(400, "a passkey to delete is {\"id\": \"its credential id\"}"))
		Ok({ id }) => {
			transaction = Sqlite.begin!(context.db, Immediate)?
			deleted : List({ id : Str })
			deleted = transaction.query_many!({ query: "DELETE FROM passkeys WHERE id = :id AND person_id = :person RETURNING id;", params: { id, person: context.person }, limits: Sqlite.default_query_limits })?
			if deleted.is_empty() {
				return Ok(text(404, "you have no passkey ${id}"))
			}
			signed_out : List({ id : Str })
			signed_out = transaction.query_many!({ query: "DELETE FROM devices WHERE passkey_id = :id RETURNING id;", params: { id }, limits: Sqlite.default_query_limits })?
			audited!(transaction, context, "passkey.deleted", id, "{}")?
			transaction.commit!()?
			Ok(if (signed_out.any(|device| context.asking == Device(device.id))) json("{}").add_header("Set-Cookie", Auth.cleared_cookie) else json("{}"))
		}
	}
}

## Why the daemon refuses a request, if it does, so that a page of another
## site in the browser can't drive its agents: a host it isn't reached by,
## as a rebound DNS name gives; an Origin other than the host's own; or a
## POST of a type any page may send any site without asking it first.
cross_site_refusal : List(Str), { authority : [Absent, Present({ host : Str, port : [Absent, Present(U16)] })], posted : Bool, headers : List({ name : Str, value : Str }) } -> Try({}, Str)
cross_site_refusal = |allowed_hosts, { authority, posted, headers }| {
	header = |name| headers.find_first(|field| field.name.caseless_ascii_equals(name)).map_ok(|field| field.value.trim())
	content_type = (header("Content-Type") ?? "").with_ascii_lowercased()
	match authority {
		Absent => Err("the request names no host")
		Present({ host, .. }) if !allowed_hosts.any(|allowed| allowed.caseless_ascii_equals(host)) =>
			Err("this daemon isn't reached as ${host}; LITON_ALLOWED_HOSTS lists the names it is, besides LITON_HOST and localhost")
		Present({ host, port }) => {
			served = match port {
				Present(number) => "${host}:${number.to_str()}"
				Absent => host
			}
			match header("Origin") {
				Ok(origin) if !(origin.split_first("://").map_ok(|{ after, .. }| after.caseless_ascii_equals(served)) ?? Bool.False) =>
					Err("a page of ${origin} can't use the daemon at ${served}")
				_ if posted and (content_type == "" or ["text/plain", "application/x-www-form-urlencoded", "multipart/form-data"].any(|simple| content_type.starts_with(simple))) =>
					Err("a POST sends its body as application/json")
				_ => Ok({})
			}
		}
	}
}

## A 200 response of the JSON `body`.
json : Str -> Response
json = |body|
	Response.from_status(200)
		.with_headers([{ name: "Content-Type", value: "application/json; charset=utf-8" }])
		.with_body(body.to_utf8())

## A plain-text response of `body` with `status`.
text : U16, Str -> Response
text = |status, body|
	Response.from_status(status)
		.with_headers([{ name: "Content-Type", value: "text/plain; charset=utf-8" }])
		.with_body(body.to_utf8())

## A request's body, up to 64 KiB.
read_json! : Server.Request => Try(Str, _)
read_json! = |request| {
	body = request.body().with_limit(64 * 1024).read_all!()?
	Str.from_utf8(body)
}

## Answers /liton/v1/manifest, once the remotes due are asked, with the
## presets the setup offers clients, as the device asking sees them, and
## its `access`: its role, and whether its UI is locked.
manifest! : Context, Str => Try(Response, _)
manifest! = |context, address_given| {
	remotes_cycle!(context)?
	{ protocol, daemon, providers, transformers, topics } = offered_to(context.access, offered!(context)?)
	access = match context.access {
		Operator => { role: "operator", locked: Bool.False }
		Holding(role) => { role: role.name, locked: role.locked }
	}
	Ok(json(Json.to_str({ protocol, daemon, providers, transformers, topics, setup: setup_to(context.access, context.setup), access, address: address_given, version: served_version!(context) })))
}

## The version of liton the daemon serves, as its build wrote it beside the
## UI (version.json), read each time, so a UI deployed without restarting
## the daemon is told; none without one.
served_version! : Context => Try(Manifest.Version, [Missing])
served_version! = |context| {
	read : Try(Manifest.Version, _)
	read = Json.parse(Path.read_utf8!(Path.utf8("${context.ui_path}/version.json")) ?? "")
	read.map_err(|_| Missing)
}

## What a device's role lets it do: everything, the owner's and any key's
## that holds no role, or what the role it holds declares.
Access : [Operator, Holding(Setup.Role)]

## The access of a person holding the role `held` among `roles`: one the
## setup no longer declares, or none, as a person removed holds, lets them
## do nothing.
access_of : List(Setup.Role), Str -> Access
access_of = |roles, held|
	if held == "operator" {
		Operator
	} else {
		Holding(roles.find_first(|role| role.name == held) ?? { name: held, capabilities: [], presets: [], locked: Bool.True, projects: [] })
	}

## Whether `access` lets a device call and poll `capability`.
allows : Access, Str -> Bool
allows = |access, capability|
	match access {
		Operator => Bool.True
		Holding(role) => role.capabilities.contains(capability)
	}

## The ticket projects `access` limits a device to, by name, none for every
## one.
scoped_projects : Access -> List(Str)
scoped_projects = |access|
	match access {
		Operator => []
		Holding(role) => role.projects
	}

## Whether `access` lets a device use the route `path`: voice's audio is
## voice.v1's, a message's files chat.v1's, and tickets' images
## tickets.v1's.
route_allowed : Access, Str -> Bool
route_allowed = |access, path|
	if path.starts_with(audio_route) {
		allows(access, "voice.v1")
	} else if path.starts_with(attachments_route) {
		allows(access, "chat.v1")
	} else if path.starts_with(connections_route) {
		allows(access, "connections.v1")
	} else if path.starts_with(room_files_route) {
		allows(access, "rooms.v1")
	} else if path.starts_with(TicketStore.image_route) {
		allows(access, "tickets.v1")
	} else if path.starts_with(Files.route) {
		allows(access, "files.v1")
	} else {
		Bool.True
	}

## An image a ticket shows, by its id, as kept (`AttachImage`): never
## changed, so kept by the browser, and never taken for another type.
ticket_image! : Sqlite.Db, Str => Try(Response, _)
ticket_image! = |db, id| {
	rows : List({ mime_type : Str, data : Sqlite.Blob })
	rows = Sqlite.query_many!({ db, query: "SELECT mime_type, data FROM ticket_images WHERE id = :id;", params: { id }, limits: Sqlite.default_query_limits })?
	match rows {
		[{ mime_type, data }] => Ok(Response.from_status(200).with_headers([{ name: "Content-Type", value: mime_type }, { name: "Cache-Control", value: "private, max-age=31536000, immutable" }, { name: "X-Content-Type-Options", value: "nosniff" }]).with_body(data.to_bytes()))
		_ => Ok(text(404, "no such image"))
	}
}

## The manifest as `access` sees it: the providers, transformers and topics
## of the capabilities it allows.
offered_to : Access, Manifest.Offered -> Manifest.Offered
offered_to = |access, offered| {
	allowed = |id| allows(access, Capability.to_str(id))
	providers = offered.providers.map(|provider| { ..provider, capabilities: provider.capabilities.keep_if(allowed) }).drop_if(|provider| provider.capabilities.is_empty())
	{ ..offered, providers, transformers: offered.transformers.keep_if(|part| allowed(part.offers)), topics: offered.topics.keep_if(|topics| allowed(topics.capability)) }
}

## The setup as `access` is offered it: the presets of its role, the
## default one of them or else the first, and the deck of them.
setup_to : Access, Setup.Offered -> Setup.Offered
setup_to = |access, setup|
	match access {
		Operator => setup
		Holding(role) => {
			presets = setup.presets.keep_if(|preset| role.presets.contains(preset.name))
			default_preset = if (presets.any(|preset| preset.name == setup.default_preset)) setup.default_preset else presets.first().map_ok(|preset| preset.name) ?? ""
			{ ..setup, presets, default_preset, deck: setup.deck.keep_if(|name| role.presets.contains(name)) }
		}
	}

## Why a device whose role is `access` may not call or poll `capability`.
refusal : Access, Str -> Protocol.Error
refusal = |access, capability| {
	named = match access {
		Operator => "operator"
		Holding(role) => role.name
	}
	{ code: Refused, message: "this device's role, ${named}, can't use ${capability}" }
}

## What the daemon offers, with the providers of the remotes that are up.
offered! : Context => Try(Manifest.Offered, _)
offered! = |context| Ok(offered(context, remotes_up!(context)?.fold([], |so_far, up| so_far.concat(Remote.providers(up.name, up.advertised)))))

## What /liton/v1/manifest answers: the enabled providers, then the remotes',
## and the transformers whose capabilities they offer (see
## `Transformer.offered`).
offered : Context, List(Manifest.Provider) -> Manifest.Offered
offered = |{ mock, paseo, speech, transformers, claude, .. }, remote_providers| {
	local = [Mock.offering(mock)].drop_if(|provider| provider.capabilities.is_empty()).concat(if (paseo.is_ok()) [Paseo.provider] else []).concat(if (speech.is_ok()) [LocalSpeech.provider] else [])
	# The daemon hosts review.v1 itself, for every context, while some provider offers the chat it sends reviews to.
	chats = Manifest.capabilities({ protocol: Manifest.protocol, providers: local.concat(remote_providers) }).contains(Capability.chat_v1)
	providers = local.concat(if (chats) [review_provider] else []).concat(remote_providers).append(rooms_provider).append(tickets_provider).append(hosts_provider).append(people_provider).concat(if (claude.is_ok()) [connections_provider] else [])
	provided = Manifest.capabilities({ protocol: Manifest.protocol, providers })
	offered_parts = Transformer.offered(transformers, provided)
	{ protocol: Manifest.protocol, daemon: { id: "liton", name: "liton" }, providers, transformers: offered_parts.map(Transformer.declared), topics: Protocol.topics.keep_if(|topics| provided.contains(topics.capability)).concat(offered_parts.map(|part| part.offers)) }
}

## The offered transformer whose capability a call or topic names.
transformer_of : Context, Manifest.Offered, Str -> Try(Transformer.Part, [NotTransformed])
transformer_of = |context, manifest, capability|
	context.transformers.find_first(|part| Capability.to_str(part.offers.capability) == capability and manifest.transformers.any(|offered_part| offered_part.id == part.id)).map_err(|_| NotTransformed)

## The most a /liton/v1/call may hold: 16 MB, for a message's attachments.
call_limit_bytes : U64
call_limit_bytes = 16 * 1024 * 1024

## Answers a /liton/v1/call by its capability (see docs/protocol.md).
call! : Context, Server.Request => Try(Response, _)
call! = |context, request| {
	body =
		match request.body().with_limit(call_limit_bytes).read_all!() {
			Err(RequestBodyErr(TooLarge(_))) => return Ok(text(413, "a call holds at most 16 MB: send smaller attachments"))
			read => Str.from_utf8(read?)?
		}
	Ok(json(called!(context, body)?))
}

## The answer to the call `body`, as JSON, by the person and role asking,
## or why they may not make it.
called! : Context, Str => Try(Str, _)
called! = |context, body| {
	addressed : Try(Protocol.Addressed, _)
	addressed = Json.parse(body)
	manifest = offered!(context)?
	routed =
		match addressed {
			Ok(asked) => Protocol.routed(manifest, asked).map_ok(|id| (Capability.to_str(id), asked.provider))
			Err(_) => Err({ code: BadRequest, message: "expected a call, such as {\"capability\":\"chat.v1\",\"request\":\"ListSessions\"}" })
		}
	match routed {
		Ok((capability, _)) if !allows(context.access, capability) => {
			refused : Protocol.Answer({})
			refused = Err(refusal(context.access, capability))
			return Ok(Json.to_str(refused))
		}
		Ok((capability, _)) =>
			match guarded!(context, manifest, capability, body)? {
				Err(why) if LimitsTransformer.account_refusal(why) => {
					# The account's limit may have been reset since the report
					# kept: ask again, fresh, so a send after it goes through.
					fresh_usage_wanted!(context.db)?
					return Ok(Json.to_str(call_failed({ code: Refused, message: "${why} (liton is asking for the account's usage again, so if it was reset, send again in a few seconds)" })))
				}
				Err(why) => return Ok(Json.to_str(call_failed({ code: Refused, message: why })))
				Ok({}) => {}
			}
		Err(_) => {}
	}
	match routed.map_ok(|(capability, _)| transformer_of(context, manifest, capability)) {
		Ok(Ok(part)) => return Ok(transformer_call!(context, manifest, part, body)?)
		_ => {}
	}
	unanswered : Str -> Protocol.Error
	unanswered = |capability| { code: BadRequest, message: "expected a ${capability} request" }
	answered =
		match routed {
			Ok(("chat.v1", provider)) => {
				decoded : Try(Protocol.Call(Chat.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Chat.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => chat_call!(context, provider, asked)?
					Err(_) => Err(unanswered("chat.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("workspaces.v1", provider)) => {
				decoded : Try(Protocol.Call(Workspaces.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Workspaces.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => workspaces_call!(context, provider, asked)?
					Err(_) => Err(unanswered("workspaces.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("review.v1", _)) => {
				decoded : Try(Protocol.Call(Review.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Review.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => review_call!(context, asked)?
					Err(_) => Err(unanswered("review.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("rooms.v1", _)) => {
				decoded : Try(Protocol.Call(Rooms.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Rooms.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => rooms_call!(context, asked)?
					Err(_) => Err(unanswered("rooms.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("tickets.v1", provider)) => {
				decoded : Try(Protocol.Call(Tickets.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Tickets.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => tickets_call!(context, provider, asked)?
					Err(_) => Err(unanswered("tickets.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("schedules.v1", provider)) => {
				decoded : Try(Protocol.Call(Schedules.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Schedules.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => schedules_call!(context, provider, asked)?
					Err(_) => Err(unanswered("schedules.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("people.v1", _)) => {
				decoded : Try(Protocol.Call(People.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(People.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => people_call!(context, asked)?
					Err(_) => Err(unanswered("people.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("hosts.v1", _)) => {
				decoded : Try(Protocol.Call(Hosts.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Hosts.Response)
				answer = match decoded {
					Ok({ request: asked, .. }) => hosts_call!(context.db, asked)?
					Err(_) => Err(unanswered("hosts.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("usage.v1", _)) => {
				decoded : Try(Protocol.Call(Usage.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Usage.Response)
				answer = match decoded {
					Ok({ request: Refresh, .. }) => {
						fresh_usage_wanted!(context.db)?
						Ok(Accepted)
					}
					Err(_) => Err(unanswered("usage.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("connections.v1", _)) => {
				decoded : Try(Protocol.Call(Connections.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Connections.Response)
				answer = match (decoded, context.claude) {
					(Ok({ request: asked, .. }), Ok(claude)) => connections_call!(context, claude, asked)?
					_ => Err(unanswered("connections.v1"))
				}
				Json.to_str(answer)
			}
			Ok(("voice.v1", _)) => {
				decoded : Try(Protocol.Call(Voice.Request), _)
				decoded = Json.parse(body)
				answer : Protocol.Answer(Voice.Response)
				answer = match (decoded, context.speech) {
					(Ok({ request: asked, .. }), Ok(engine)) => voice_call!(context, engine, asked)?
					_ => Err(unanswered("voice.v1"))
				}
				Json.to_str(answer)
			}
			Ok((capability, _)) => Json.to_str(call_failed({ code: Unsupported, message: "${capability} has no calls; poll its topics" }))
			Err(error) => Json.to_str(call_failed(error))
		}
	Ok(answered)
}

## Answers /liton/v1/mcp, the daemon's MCP face (`McpFace`): a JSON-RPC
## message of an agent's session, as the person its token is of. A
## notification answers 202 and nothing. A message holds as much as a call
## (`call_limit_bytes`), since attach_file carries a whole file's rows.
mcp! : Context, Server.Request => Try(Response, _)
mcp! = |context, request| {
	body =
		match request.body().with_limit(call_limit_bytes).read_all!() {
			Err(RequestBodyErr(TooLarge(_))) => return Ok(text(413, "an MCP message holds at most 16 MB"))
			read => Str.from_utf8(read?)?
		}
	answer = mcp_answered!(context, body)?
	if (answer == "") Ok(Response.from_status(202)) else Ok(json(answer))
}

## The tools the person asking gets: those of the capabilities their role
## allows, none while they are a paused agent, and none that post while
## the agent's replies wait for approval.
face_tools! : Context => Try(List(McpFace.Tool), _)
face_tools! = |context| {
	agent : List({ paused : I64, approver : Str })
	agent = Sqlite.query_many!({ db: context.db, query: "SELECT paused, approver FROM room_agents WHERE person_id = :person;", params: { person: context.person }, limits: Sqlite.default_query_limits })?
	if agent.any(|row| row.paused == 1) {
		Ok([])
	} else {
		Ok(McpFace.offered(|capability| allows(context.access, capability), agent.any(|row| row.approver != "")))
	}
}

## What the MCP face answers the JSON-RPC message `body` with, "" for a
## notification. A tool's call is the daemon's to check, as any client's
## is, and each call or refusal is noted in the audit, by the person and
## device asking.
mcp_answered! : Context, Str => Try(Str, _)
mcp_answered! = |context, body| {
	audited_tool! = |action, tool, detail| {
		transaction = Sqlite.begin!(context.db, Immediate)?
		audited!(transaction, context, action, tool, detail)?
		transaction.commit!()
	}
	match McpFace.message(body) {
		Err(why) => Ok(McpFace.malformed(why))
		Ok(Notification) => Ok("")
		Ok(Request({ id, method: "initialize" })) => {
			named : List({ name : Str })
			named = Sqlite.query_many!({ db: context.db, query: "SELECT name FROM persons WHERE id = :person;", params: { person: context.person }, limits: Sqlite.default_query_limits })?
			Ok(McpFace.result(id, McpFace.initialized(body, named.first().map_ok(|row| row.name) ?? "you")))
		}
		Ok(Request({ id, method: "ping" })) => Ok(McpFace.result(id, "{}"))
		Ok(Request({ id, method: "tools/list" })) => Ok(McpFace.result(id, McpFace.listed(face_tools!(context)?)))
		Ok(Request({ id, method: "tools/call" })) => {
			name = McpFace.tool_named(body)
			match (face_tools!(context)?.find_first(|tool| tool.name == name), McpFace.tools.find_first(|tool| tool.name == name)) {
				(Ok(tool), _) if tool.name == "attach_file" => {
					answer =
						match McpFace.file_made(body) {
							Err(why) => Err(why)
							Ok(asked) => file_attached!(context, asked)?
						}
					audited_tool!("tool.called", tool.name, Json.to_str({ capability: tool.capability, failed: answer.is_err() }))?
					match answer {
						Ok(said) => Ok(McpFace.result(id, McpFace.called(said)))
						Err(why) => Ok(McpFace.result(id, McpFace.called_failed(why)))
					}
				}
				(Ok(tool), _) if ["read_notes", "save_note", "search_messages"].contains(tool.name) => {
					answer = room_tool_answered!(context, tool.name, body)?
					audited_tool!("tool.called", tool.name, Json.to_str({ capability: tool.capability, failed: answer.is_err() }))?
					match answer {
						Ok(said) => Ok(McpFace.result(id, McpFace.called(said)))
						Err(why) => Ok(McpFace.result(id, McpFace.called_failed(why)))
					}
				}
				(Ok(tool), _) if tool.name == "read_file" => {
					answer =
						match McpFace.file_asked(body) {
							Err(why) => Err(why)
							Ok(file_id) => room_file_seen!(context, file_id)?
						}
					audited_tool!("tool.called", tool.name, Json.to_str({ capability: tool.capability, failed: answer.is_err() }))?
					match answer {
						Ok(file) => Ok(McpFace.result(id, McpFace.file_read(file)))
						Err(why) => Ok(McpFace.result(id, McpFace.called_failed(why)))
					}
				}
				(Ok(tool), _) =>
					match McpFace.call(tool, body) {
						Err(why) => Ok(McpFace.error(id, -32602, why))
						Ok(call) => {
							answer = called!(context, call)?
							audited_tool!("tool.called", tool.name, Json.to_str({ capability: tool.capability, failed: McpFace.failed(answer) }))?
							Ok(McpFace.result(id, McpFace.called(answer)))
						}
					}
				(_, Ok(known)) => {
					audited_tool!("tool.refused", known.name, Json.to_str({ capability: known.capability }))?
					Ok(McpFace.error(id, -32602, "${name} isn't yours to use: your role, ${role_of(context.access)}, doesn't allow ${known.capability}, or you are paused"))
				}
				_ => Ok(McpFace.error(id, -32602, "there is no tool ${name}"))
			}
		}
		Ok(Request({ id, method })) => Ok(McpFace.error(id, -32601, "the MCP face has no method ${method}"))
	}
}

## Makes the file `asked` (`Office.made`) and keeps it for the reply of
## the agent whose session asks, in its thread (`session_granted!`), which
## carries it once posted (`message_posted!`); answers what it attached,
## or why it didn't.
file_attached! : Context, Office.Asked => Try(Try(Str, Str), _)
file_attached! = |context, asked| {
	threads = session_threads!(context)?
	match (threads, Office.made(asked)) {
		([], _) => Ok(Err("attach_file attaches a file to your reply in a room's thread, so it works in a room agent's session alone"))
		(_, Err(why)) => Ok(Err(why))
		(_, Ok({ bytes, .. })) if bytes.len() > RoomStore.file_limit_bytes => Ok(Err("${asked.name} would hold more than 10 MB"))
		([{ room_id, root }, ..], Ok({ mime_type, bytes })) => {
			name = RoomStore.file_name(asked.name)
			transaction = Sqlite.begin!(context.db, Immediate)?
			match room_files_kept!(transaction, room_id, { author: context.person, root }, [File({ name, mime_type, data: Base64.encoded(bytes) })])? {
				Ok({}) => {
					transaction.commit!()?
					Ok(Ok("Attached ${name}, ${bytes.len().to_str()} bytes: it goes with your reply in the thread."))
				}
				Err(why) => {
					_ = transaction.rollback!()
					Ok(Err(why))
				}
			}
		}
	}
}

## The thread the room agent's session asking answers in, by the device
## its token is of (`session_granted!`): none outside such a session.
session_threads! : Context => Try(List({ room_id : Str, root : Str }), _)
session_threads! = |context|
	match context.asking {
		Device(device_id) => Sqlite.query_many!({ db: context.db, query: "SELECT room_id, root FROM session_threads WHERE device_id = :device_id;", params: { device_id }, limits: Sqlite.default_query_limits })
		Open => Ok([])
	}

## What a call of the tool `tool` on a room answers, from its arguments in
## `body`, or why it failed: the notes of the room of the session's thread
## (`read_notes`), one saved there (`save_note`), or the messages of that
## room, or another the person asking sees, that hold words
## (`search_messages`).
room_tool_answered! : Context, Str, Str => Try(Try(Str, Str), _)
room_tool_answered! = |context, tool, body| {
	db = context.db
	thread = session_threads!(context)?.first()
	searched = if (tool == "search_messages") McpFace.search_asked(body) else Ok({ query: "", room_id: "" })
	room_id =
		match (searched, thread) {
			(Ok({ room_id: named, .. }), _) if named != "" => named
			(_, Ok(session)) => session.room_id
			_ => return Ok(Err("${tool} works on the room of a room agent's thread, so it works in a room agent's session alone${if (tool == "search_messages") ", unless you name a room_id" else ""}"))
		}
	found = kept_room!(db, room_id)?
	asked = if (tool == "save_note") SaveNote({ room_id, note_id: "", text: "" }) else ListRooms
	match (RoomStore.refusal(found, room_id, asker!(context, room_id)?, asked), found) {
		(Err(why), _) => Ok(Err(why))
		(Ok({}), Err(NoRoom)) => Ok(Err("there is no room ${room_id}"))
		(Ok({}), Ok(room)) =>
			match tool {
				"read_notes" => {
					notes = room_notes!(db, room.id)?
					Ok(Ok(if (notes.is_empty()) "#${room.name} keeps no notes yet." else "The notes kept in #${room.name}, each with its note_id:\n${RoomAgents.noted(notes.map(|note| { ..noted_of(note), text: "${note.text} [note_id ${note.id}]" }))}"))
				}
				"save_note" =>
					match McpFace.note_asked(body) {
						Err(why) => Ok(Err(why))
						Ok({ text: written, note_id }) =>
							match note_saved!(db, { room_id: room.id, author: context.person, root: thread.map_ok(|session| session.root) ?? "", note_id, text: written })? {
								Ok(saved) => Ok(Ok(if (written.trim() == "") "Deleted note ${saved}." else "Saved note ${saved} in #${room.name}: you are given it in each of its threads."))
								Err(why) => Ok(Err(why))
							}
					}
				_ =>
					match searched {
						Err(why) => Ok(Err(why))
						Ok({ query, .. }) => {
							rows : List({ id : Str, root : Str, name : Str, text : Str, created_at : I64 })
							rows = Sqlite.query_many!({ db, query: "SELECT messages.id AS id, messages.root AS root, coalesce(persons.name, messages.author) AS name, messages.text AS text, messages.created_at AS created_at FROM messages LEFT JOIN persons ON persons.id = messages.author WHERE messages.room_id = :room_id AND messages.deleted_at = 0 AND NOT EXISTS (SELECT 1 FROM json_each(:words) WHERE instr(lower(messages.text || ' ' || coalesce((SELECT group_concat(name, ' ') FROM room_files WHERE room_files.message_id = messages.id), '')), lower(value)) = 0) ORDER BY messages.created_at DESC, messages.rowid DESC LIMIT 20;", params: { room_id: room.id, words: Json.to_str(query.split_on(" ").drop_if(|word| word == "")) }, limits: Sqlite.default_query_limits })?
							files : List({ id : Str, message_id : Str, name : Str })
							files = Sqlite.query_many!({ db, query: "SELECT id, message_id, name FROM room_files WHERE message_id IN (SELECT value FROM json_each(:ids)) ORDER BY created_at, position;", params: { ids: Json.to_str(rows.map(|row| row.id)) }, limits: Sqlite.default_query_limits })?
							Ok(Ok(McpFace.found(room.name, rows.map(|row| { id: row.id, root: row.root, by: row.name, time: Chat.timestamp(row.created_at), text: RoomAgents.cut(row.text, 500), files: files.keep_if(|file| file.message_id == row.id).map(|file| "${file.name}, file_id ${file.id}") }))))
						}
					}
			}
	}
}

## A file a message of a room carries, by its id, to the person asking
## if they may see its room; or why not.
room_file_seen! : Context, Str => Try(Try({ name : Str, mime_type : Str, bytes : List(U8) }, Str), _)
room_file_seen! = |context, file_id| {
	rows : List({ room_id : Str, name : Str, mime_type : Str, bytes : Sqlite.Blob })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT room_id, name, mime_type, bytes FROM room_files WHERE id = :id AND message_id != '';", params: { id: file_id }, limits: { ..Sqlite.default_query_limits, max_bytes: call_limit_bytes } })?
	match rows {
		[file] =>
			match RoomStore.refusal(kept_room!(context.db, file.room_id)?, file.room_id, asker!(context, file.room_id)?, ListRooms) {
				Ok({}) => Ok(Ok({ name: file.name, mime_type: file.mime_type, bytes: file.bytes.to_bytes() }))
				Err(_) => Ok(Err("there is no file ${file_id}"))
			}
		_ => Ok(Err("there is no file ${file_id}"))
	}
}

## A call's answer that it failed with `error`.
call_failed : Protocol.Error -> Protocol.Answer({})
call_failed = |error| Err(error)

## Answers a /liton/v1/poll: notes what all its topics watch, so that one
## Paseo cycle asks about them all, then answers each, a topic it can't
## follow with why. A cached poll asks no provider, and says which topics
## are refreshing (see `refreshing!`).
polled_topics! : Context, Server.Request => Try(Response, _)
polled_topics! = |context0, request| {
	decoded : Try(Protocol.Poll, _)
	decoded = Json.parse(read_json!(request)?)
	match decoded {
		Err(_) => Ok(text(400, "expected a poll, such as {\"topics\":[{\"capability\":\"chat.v1\",\"topic\":\"sessions\",\"after\":\"\"}]}"))
		Ok({ topics, cached }) => {
			context = if (cached == Ok(Bool.True)) { ..context0, upstream: Cached } else context0
			manifest = offered!(context)?
			for { capability, topic, .. } in topics.keep_if(|wanted| allows(context.access, wanted.capability)) {
				watched!(context, manifest, { capability, topic })?
			}
			paseo_cycle!(context)?
			remotes_cycle!(context)?
			room_agents_cycle!(context)?
			ticket_flow_cycle!(context)?
			triage_cycle!(context)?
			var $updates = []
			for wanted in topics {
				if !allows(context.access, wanted.capability) {
					$updates = $updates.append(Protocol.failed(wanted, refusal(context.access, wanted.capability)))
				} else {
					update = topic_update!(context, manifest, wanted)?
					$updates = $updates.append(
						match if (context.upstream == Cached) refreshing!(context, manifest, wanted)? else Fresh {
							Refreshing => { ..update, refreshing: Ok(Bool.True) }
							# Not what the topic holds, which a client would show.
							Unanswered => { ..update, events: [], cursor: wanted.after, refreshing: Ok(Bool.True) }
							Fresh => update
						},
					)
				}
			}
			polled : Protocol.Polled
			polled = { topics: $updates, refresh: if (context.upstream == Cached) Ok(context.paseo.is_ok() or !context.remotes.is_empty()) else Err(Missing), sign_ins: sign_ins!(context)?, version: served_version!(context) }
			Ok(json(Json.to_str(polled)))
		}
	}
}

## The devices signed in as the person asking since the device asking was,
## within a day, so a sign-in that wasn't theirs is seen; none where no
## device asks.
sign_ins! : Context => Try(Try(List(Protocol.SignIn), [Missing]), _)
sign_ins! = |{ db, person, asking, .. }|
	match asking {
		Open => Ok(Err(Missing))
		Device(id) => {
			rows : List({ id : Str, name : Str, created_at : I64 })
			rows = Sqlite.query_many!({ db, query: "SELECT id, name, created_at FROM devices WHERE person_id = :person AND id != :id AND created_at > :since AND created_at > (SELECT created_at FROM devices WHERE id = :id) ORDER BY created_at, id;", params: { person, id, since: now_ms!() - 86_400_000 }, limits: Sqlite.default_query_limits })?
			Ok(Ok(rows.map(|row| { id: row.id, name: row.name, at: Chat.timestamp(row.created_at) })))
		}
	}

## Answers a /liton/v1/refresh: asks Paseo and the remotes, when due, about
## what polls watch, as a poll that isn't cached does before answering. A
## poll that watches something new meanwhile makes the next cycle due at
## once (see `wanted!`), which this then runs too, up to three in all.
refreshed! : Context => Try(Response, _)
refreshed! = |context| {
	for _cycle in [1, 2, 3] {
		paseo_cycle!(context)?
		remotes_cycle!(context)?
	}
	Ok(json("{}"))
}

## Answers a POST /liton/v1/tick, which a timer beside the daemon sends
## (nix/module.nix), so the work a poll does goes on while no one polls: a
## room agent's permissions answered and its reply posted, tickets moved
## and hosts told of their triage. It answers this machine alone, a request
## to the daemon's loopback name that no proxy forwarded, and tells nothing.
ticked! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
ticked! = |context, request, headers| {
	host =
		match request.authority() {
			Present(named) => named.host()
			Absent => ""
		}
	if !tick_allowed(host, headers) {
		return Ok(text(403, "a tick comes from the daemon's own machine, to its loopback address"))
	}
	match request.method() {
		POST => {
			room_agents_cycle!(context)?
			ticket_flow_cycle!(context)?
			triage_cycle!(context)?
			Ok(Response.from_status(204))
		}
		_ => Ok(text(405, "a tick is a POST").add_header("Allow", "POST"))
	}
}

## Whether a tick is this machine's: to a loopback name, past no proxy.
tick_allowed : Str, List({ name : Str, value : Str }) -> Bool
tick_allowed = |host, headers| ["127.0.0.1", "localhost", "[::1]", "::1"].contains(host) and !Auth.required(Loopback, headers)

expect tick_allowed("127.0.0.1", []) and !tick_allowed("liton.example", []) and !tick_allowed("127.0.0.1", [{ name: "X-Forwarded-For", value: "1.2.3.4" }])

## Whether a topic's provider hasn't been asked about it since a poll first
## watched it (`Refreshing`): a Paseo session's timeline, until a cycle
## fetched it, a remote's topic, until the remote first answered it, or a
## Paseo workspace's git, `Unanswered` while Paseo never read it.
refreshing! : Context, Manifest.Offered, Protocol.Wanted => Try([Fresh, Refreshing, Unanswered], _)
refreshing! = |context, manifest, wanted| {
	db = context.db
	# FIXME: works around a Roc runtime failure, not reported upstream yet: a
	# local effectful closure called with two record shapes as `params`, as
	# both queries here once shared, passed `roc check` but failed each query
	# with ParameterValueOutsideRecord. Each shape now has its own query.
	paseo_pending! = |kinds, subject| {
		rows : List({ subject : Str })
		rows = Sqlite.query_many!({ db, query: "SELECT subject FROM paseo_pending WHERE subject = :subject AND kind IN (SELECT value FROM json_each(:kinds));", params: { subject, kinds: Json.to_str(kinds) }, limits: Sqlite.default_query_limits })?
		Ok(if (rows.is_empty()) Fresh else Refreshing)
	}
	match Protocol.subject(manifest, wanted).map_ok(|subject| (subject, Remote.routed(context.remotes, subject))) {
		Ok((_, Ok({ endpoint, subject: theirs }))) => {
			named = Protocol.named(theirs)
			rows : List({ topic : Str })
			rows = Sqlite.query_many!({ db, query: "SELECT topic FROM remote_pending WHERE remote = :remote AND capability = :capability AND topic = :topic;", params: { remote: endpoint.name, capability: named.capability, topic: named.topic }, limits: Sqlite.default_query_limits })?
			Ok(if (rows.is_empty()) Fresh else Refreshing)
		}
		Ok((Timeline(session_id), Err(Merged))) => paseo_pending!(["timeline"], session_id)
		Ok((Changes({ context: focus, .. }), Err(Merged))) | Ok((File({ context: focus, .. }), Err(Merged))) =>
			match located!(context, focus)? {
				PaseoDirectory(directory) =>
					match paseo_pending!(["workspace", "uncommitted", "base"], directory)? {
						Refreshing if cached!(db, directory, "workspace")?.is_err() => Ok(Unanswered)
						pending => Ok(pending)
					}
				_ => Ok(Fresh)
			}
		_ => Ok(Fresh)
	}
}

## Notes that a poll watches a topic's subject, so the next cycle asks Paseo
## about it.
interested! : Context, Protocol.Subject => Try({}, _)
interested! = |context, subject| {
	db = context.db
	match Remote.routed(context.remotes, subject) {
		Ok({ endpoint, subject: theirs }) => return remote_wanted!(db, endpoint.name, theirs)
		Err(Merged) =>
			for endpoint in context.remotes {
				for needed in Remote.merged(subject) {
					remote_wanted!(db, endpoint.name, needed)?
				}
			}
	}
	match subject {
		Timeline(session_id) =>
			match provider!(context, session_id)? {
				PaseoSession(_) => wanted!(db, "timeline", session_id)
				_ => Ok({})
			}
		Changes({ context: focus, scope }) => git_interested!(context, focus, { scope, file: NoFile })
		File({ context: focus, scope, path }) => git_interested!(context, focus, { scope, file: Selected(path) })
		Tree({ context: focus, path }) => files_interested!(context, focus, "tree", path)
		Contents({ context: focus, path }) => files_interested!(context, focus, "file", path)
		# The newest sessions' timelines too, so that one picked is usually kept.
		Sessions if context.paseo.is_ok() => {
			wanted!(db, "agent_list", "")?
			wanted!(db, "newest", "")
		}
		Importable if context.paseo.is_ok() => wanted!(db, "importable", "")
		Agents if context.paseo.is_ok() => wanted!(db, "agent_kinds", "")
		WorkspaceList if context.paseo.is_ok() => {
			wanted!(db, "agent_list", "")?
			wanted!(db, "workspace_list", "")
		}
		UsageReports => if (context.paseo.is_ok()) wanted!(db, "usage", "") else Ok({})
		VoiceStatus | Threads(_) | RoomList | RoomMembers(_) | RoomMessages(_) | RoomThread(_) | RoomInbox | RoomHeld | RoomArchived | RoomNotes(_) | TicketList | TicketDetail(_) => Ok({})
		ScheduleList => if (context.paseo.is_ok()) wanted!(db, "schedules", "") else Ok({})
		ScheduleRuns(schedule_id) => if (context.paseo.is_ok()) wanted!(db, "schedule_runs", schedule_id) else Ok({})
		_ => if (context.paseo.is_ok()) wanted!(db, "agent_list", "") else Ok({})
	}
}

## Notes that a poll watches what is asked of a context's workspace.
git_interested! : Context, Focus.Id, WorkspaceGit.Asked => Try({}, _)
git_interested! = |context, focus, asked|
	match located!(context, focus)? {
		PaseoDirectory(directory) => git_wanted!(context.db, directory, asked)
		_ => Ok({})
	}

## Notes that a poll watches a directory's listing ("tree") or a file
## ("file") of a context's workspace.
files_interested! : Context, Focus.Id, Str, Str => Try({}, _)
files_interested! = |context, focus, kind, path|
	match located!(context, focus)? {
		PaseoDirectory(directory) => wanted!(context.db, kind, Json.to_str({ directory, path }))
		_ => Ok({})
	}

## A files.v1 topic's event: the directory (`Tree`) or file (`Contents`) at
## `path` of a context's workspace, as its provider has it; `Unknown` while
## Paseo hasn't answered, or there is no workspace.
explored! : Context, [Tree, Contents], Focus.Id, Str => Try(Protocol.Event, _)
explored! = |context, what, focus, path| {
	unknown = if (what == Tree) Tree({ path, listing: Unknown }) else Contents({ path, read: Unknown })
	match located!(context, focus)? {
		MockWorkspace(_) => Ok(if (what == Tree) Tree(Mock.tree(path)) else Contents(Mock.contents(path)))
		PaseoDirectory(directory) => {
			cached : Try(Protocol.Event, _)
			cached = Json.parse(file_cached!(context.db, directory, "${if (what == Tree) "tree" else "file"} ${path}")?.map_ok(|row| row.value) ?? "")
			Ok(cached ?? unknown)
		}
		Nowhere => Ok(unknown)
	}
}

## A topic's update: a timeline's entries after its cursor, or a snapshot of
## anything else.
update! : Context, Protocol.Wanted, Protocol.Subject => Try(Protocol.Update, _)
update! = |context, wanted, subject| {
	match Remote.routed(context.remotes, subject) {
		Ok({ endpoint, subject: theirs }) => return remote_update!(context, wanted, endpoint, theirs)
		Err(Merged) => {}
	}
	match subject {
		Sessions => Ok(Protocol.snapshot(wanted, Sessions(sessions!(context)?)))
		Timeline(session_id) =>
			match Protocol.sequence(wanted) {
				Ok(after) => Ok(Protocol.appended(wanted, visible!(context.db, session_id, after)?))
				Err(error) => Ok(Protocol.failed(wanted, error))
			}
		# A transformer offers attention.v1 and limits.v1 (see `topic_update!`), never a provider.
		Items | LimitStatus => Ok(Protocol.failed(wanted, { code: Unsupported, message: "no provider offers ${wanted.capability}" }))
		WorkspaceList => Ok(Protocol.snapshot(wanted, Listed(workspaces!(context)?)))
		Importable => Ok(Protocol.snapshot(wanted, Importable(importable!(context)?)))
		Agents => Ok(Protocol.snapshot(wanted, Agents(agents!(context)?)))
		Changes({ context: focus, scope }) => Ok(Protocol.snapshot(wanted, Changes(WorkspaceGit.snapshot(scope, git_found!(context, focus, { scope, file: NoFile })?))))
		File({ context: focus, scope, path }) => Ok(Protocol.snapshot(wanted, File(WorkspaceGit.file_hunks(path, git_found!(context, focus, { scope, file: Selected(path) })?))))
		Tree({ context: focus, path }) => Ok(Protocol.snapshot(wanted, explored!(context, Tree, focus, path)?))
		Contents({ context: focus, path }) => Ok(Protocol.snapshot(wanted, explored!(context, Contents, focus, path)?))
		VoiceStatus => Ok(Protocol.snapshot(wanted, Status({ stt: speech_status!(context)? })))
		Threads(_) => Ok(Protocol.snapshot(wanted, Threads(reviewed!(context, wanted.topic.drop_prefix("threads/"))?)))
		RoomList | RoomMembers(_) | RoomMessages(_) | RoomThread(_) | RoomInbox | RoomHeld | RoomArchived | RoomNotes(_) => rooms_update!(context, wanted, subject)
		TicketList => {
			all = tickets!(context)?
			Ok(Protocol.snapshot(wanted, Tickets({ sources: all.sources, tickets: all.tickets.map(|shown| shown.summary) })))
		}
		TicketDetail(ticket_id) =>
			match tickets!(context)?.tickets.find_first(|shown| shown.summary.id == ticket_id) {
				Ok(shown) => Ok(Protocol.snapshot(wanted, Ticket(shown)))
				Err(_) => Ok(Protocol.failed(wanted, { code: NotFound, message: "no ticket ${ticket_id}" }))
			}
		TicketLinks => Ok(Protocol.snapshot(wanted, Links(ticket_links!(context)?)))
		TicketTriage => Ok(Protocol.snapshot(wanted, Triage(triage!(context.db)?)))
		ScheduleList => Ok(Protocol.snapshot(wanted, Schedules(schedules!(context)?.map(|kept| kept.schedule).concat(paseo_schedules!(context)?))))
		ScheduleRuns(schedule_id) =>
			match schedules!(context)?.find_first(|kept| kept.schedule.id == schedule_id) {
				Ok(kept) => Ok(Protocol.snapshot(wanted, Runs(kept.runs)))
				Err(_) if context.paseo.is_ok() =>
					match paseo_runs!(context, schedule_id)? {
						Ok(runs) => Ok(Protocol.snapshot(wanted, Runs(runs)))
						Err(NotCached) => Ok({ capability: wanted.capability, topic: wanted.topic, cursor: wanted.after, events: [], error: Err(Missing), refreshing: Err(Missing) })
					}
				Err(_) => Ok(Protocol.failed(wanted, { code: NotFound, message: "no schedule ${schedule_id}" }))
			}
		HostList => Ok(Protocol.snapshot(wanted, Hosts(hosts!(context.db)?)))
		UsageReports => Ok(Protocol.snapshot(wanted, Reports(usage_reports!(context)?)))
		ConnectionList =>
			match context.claude {
				Ok(claude) => connections_update!(context, claude, wanted)
				Err(Disabled) => Ok(Protocol.failed(wanted, { code: Unsupported, message: "the daemon manages no MCP servers: set LITON_CLAUDE to Claude Code's command" }))
			}
		PeopleList => Ok(Protocol.snapshot(wanted, People(people!(context)?)))
		PeopleAudit if context.access != Operator => Ok(Protocol.failed(wanted, { code: Refused, message: "only an operator follows the audit" }))
		PeopleAudit => {
			rows : List({ seq : I64, at : I64, name : Str, device_id : Str, action : Str, subject : Str, detail : Str })
			rows = Sqlite.query_many!({ db: context.db, query: "SELECT * FROM (SELECT seq, at, coalesce(persons.name, audit.person_id) AS name, device_id, action, subject, detail FROM audit LEFT JOIN persons ON persons.id = audit.person_id ORDER BY seq DESC LIMIT 200) ORDER BY seq;", params: {}, limits: Sqlite.default_query_limits })?
			Ok(Protocol.snapshot(wanted, Audit(rows.map(|row| { seq: row.seq.to_u64_wrap(), at: Chat.timestamp(row.at), person: row.name, device: row.device_id, action: row.action, subject: row.subject, detail: row.detail }))))
		}
	}
}

## A topic of a remote's session or workspace, from what the remote last
## answered: a timeline's entries kept as the session's, or the last
## snapshot; no events before the remote answered. A remote that is down
## fails the topic `Unavailable`, and one that offers no such capability
## `Unsupported`.
remote_update! : Context, Protocol.Wanted, Remote.Endpoint, Protocol.Subject => Try(Protocol.Update, _)
remote_update! = |context, wanted, endpoint, theirs| {
	named = Protocol.named(theirs)
	offers = remotes_up!(context)?.find_first(|up| up.name == endpoint.name).map_ok(|up| Manifest.capabilities(up.advertised))
	rows : List({ event : Str, error : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT event, error FROM remote_topics WHERE remote = :remote AND capability = :capability AND topic = :topic;", params: { remote: endpoint.name, capability: named.capability, topic: named.topic }, limits: Sqlite.default_query_limits })?
	failure : Try(Protocol.Error, _)
	failure = Json.parse(rows.first().map_ok(|row| row.error) ?? "")
	event : Try(Protocol.Event, _)
	event = Json.parse(rows.first().map_ok(|row| row.event) ?? "")
	match (offers, failure, theirs) {
		(Err(_), _, _) => Ok(Protocol.failed(wanted, { code: Unavailable, message: "the provider ${endpoint.name} can't be reached" }))
		(Ok(capabilities), _, _) if !capabilities.contains(Capability.from_str(named.capability) ?? Capability.chat_v1) => Ok(Protocol.failed(wanted, { code: Unsupported, message: "the provider ${endpoint.name} offers no ${named.capability}" }))
		(_, Ok(error), _) => Ok(Protocol.failed(wanted, error))
		(_, _, Timeline(session_id)) =>
			match Protocol.sequence(wanted) {
				Ok(after) => Ok(Protocol.appended(wanted, visible!(context.db, Remote.prefixed(endpoint.name, session_id), after)?))
				Err(error) => Ok(Protocol.failed(wanted, error))
			}
		_ =>
			match event {
				Ok(answered) => Ok(Protocol.snapshot(wanted, Remote.event(endpoint.name, answered)))
				Err(_) => Ok({ capability: wanted.capability, topic: wanted.topic, cursor: wanted.after, events: [], error: Err(Missing), refreshing: Err(Missing) })
			}
	}
}

## Answers a chat.v1 request, of `provider`'s sessions alone if it names one.
chat_call! : Context, Try(Str, [Missing]), Chat.Request => Try(Protocol.Answer(Chat.Response), _)
chat_call! = |context, provider, asked| {
	db = context.db
	match Remote.chat_owner(context.remotes, asked) {
		Ok(endpoint) if Remote.serves(endpoint.name, provider) => return Ok(forwarded!(context.db, endpoint, provider, asked))
		_ => {}
	}
	match asked {
		ListSessions => Ok(Ok(Sessions(sessions!(context)?.keep_if(|session| Protocol.serves(provider, session.provider)))))
		WatchSession({ session_id, after }) =>
			match routed_provider!(context, provider, session_id)? {
				NoSession => Ok(no_session(session_id))
				_ => Ok(Ok(Entries(timelines!(context, [{ session_id, after }])?.first().map_ok(|timeline| timeline.entries) ?? [])))
			}
		SendMessage({ session_id, text: message, while_running, attachments }) => {
			request_id = "liton-send-${now_ms!().to_str()}"
			routed = routed_provider!(context, provider, session_id)?
			taken = (attachments ?? []).map_try(Documents.for_chat)
			kept =
				match (routed, taken) {
					(NoSession, _) => Ok([])
					(_, Ok(files)) => attachments_kept!(db, session_id, request_id, files)?.map_err(|Invalid| "a chat message's images are their bytes in base64")
					(_, Err(why)) => Err(why)
				}
			match (routed, kept) {
				(_, Err(why)) => Ok(Err({ code: BadRequest, message: why }))
				(MockSession, Ok(attached)) => {
					timeline = visible!(db, session_id, 0)?
					with_files = |event|
						match event {
							UserMessage({ text: said, .. }) if said == message and !attached.is_empty() => UserMessage({ text: said, attachments: Ok(attached) })
							_ => event
						}
					schedule!(db, session_id, |next| (if (while_running == Ok(Steer) and Mock.status(timeline) == Running) Mock.on_steer(message, next) else Mock.on_message(message, next)).map(|scheduled| { ..scheduled, event: with_files(scheduled.event) }))?
					Ok(Ok(Accepted))
				}
				(PaseoSession(daemon), Ok(_)) => {
					files = taken ?? []
					outcome =
						match uploads!(daemon, files, request_id) {
							Ok(kept_files) => written!(daemon, Paseo.send_request(session_id, message, while_running, files, kept_files, request_id), request_id, Paseo.sent)
							Err(err) => Err(err)
						}
					if outcome.is_err() {
						Sqlite.execute!({ db, query: "DELETE FROM attachments WHERE message_id = :request_id;", params: { request_id } })?
					}
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				(_, _) => Ok(no_session(session_id))
			}
		}
		AnswerPermission({ session_id, request_id, allowed, choice }) => {
			timeline = visible!(db, session_id, 0)?
			if !Chat.pending_permissions(timeline).contains(request_id) {
				Ok(Err({ code: NotFound, message: "no pending permission request ${request_id}" }))
			} else if !Chat.answerable(timeline, request_id, allowed, choice) {
				Ok(Err({ code: BadRequest, message: "permission request ${request_id} offers no such choice" }))
			} else {
				match routed_provider!(context, provider, session_id)? {
					MockSession => {
						schedule!(db, session_id, |next| Mock.on_answer(request_id, allowed, choice, next))?
						Ok(Ok(Accepted))
					}
					PaseoSession(daemon) => {
						outcome = written!(daemon, Paseo.permission_answer(session_id, request_id, allowed, choice), request_id, Paseo.resolved)
						if outcome.is_ok() {
							known = state_of!(db, session_id)?
							store!(db, session_id, known.stored, { state: Paseo.forget_answered(known.state, request_id), events: [PermissionAnswered({ request_id, allowed, choice })] })?
						}
						forget_check!(db, "cycle")?
						Ok(paseo_answer(outcome))
					}
					NoSession => Ok(no_session(session_id))
				}
			}
		}
		Cancel({ session_id }) =>
			match routed_provider!(context, provider, session_id)? {
				MockSession => {
					Sqlite.execute!({ db, query: "DELETE FROM entries WHERE session_id = :session_id AND visible_at > :now;", params: { session_id, now: now_ms!() } })?
					timeline = visible!(db, session_id, 0)?
					schedule!(db, session_id, |_| Mock.on_cancel(timeline))?
					Ok(Ok(Accepted))
				}
				PaseoSession(daemon) => {
					request_id = "liton-cancel-${now_ms!().to_str()}"
					outcome = written!(daemon, Paseo.cancel_request(session_id, request_id), request_id, Paseo.canceled)
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				NoSession => Ok(no_session(session_id))
			}
		Rename({ session_id, title }) =>
			match routed_provider!(context, provider, session_id)? {
				MockSession => {
					Sqlite.execute!({ db, query: "UPDATE sessions SET title = :title WHERE id = :session_id;", params: { session_id, title: if (title == "") session_id else title } })?
					Ok(Ok(Accepted))
				}
				PaseoSession(daemon) => {
					request_id = "liton-rename-${now_ms!().to_str()}"
					outcome = written!(daemon, Paseo.rename_request(session_id, title, request_id), request_id, |answer_text, id| Paseo.accepted(answer_text, "update_agent_response", id))
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				NoSession => Ok(no_session(session_id))
			}
		Archive({ session_id }) =>
			match routed_provider!(context, provider, session_id)? {
				MockSession => {
					Sqlite.execute!({ db, query: "UPDATE sessions SET archived = :now WHERE id = :session_id;", params: { session_id, now: now_ms!() } })?
					Ok(Ok(Accepted))
				}
				PaseoSession(daemon) => {
					request_id = "liton-archive-${now_ms!().to_str()}"
					outcome = written!(daemon, Paseo.archive_request(session_id, request_id), request_id, Paseo.archived)
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				NoSession => Ok(no_session(session_id))
			}
		Create(asked_create) => started!(context, provider, asked_create, Err(Missing))
		ListHistory(asked_history) =>
			match history!(context, provider, asked_history)? {
				Ok(page) => Ok(Ok(History(page)))
				Err(error) => Ok(Err(error))
			}
		Unarchive({ session_id }) =>
			match routed_provider!(context, provider, session_id)? {
				MockSession => {
					Sqlite.execute!({ db, query: "UPDATE sessions SET archived = 0 WHERE id = :session_id;", params: { session_id } })?
					Ok(Ok(Accepted))
				}
				PaseoSession(daemon) => {
					request_id = "liton-unarchive-${now_ms!().to_str()}"
					outcome = written!(daemon, Paseo.refresh_request(session_id, request_id), request_id, Paseo.refreshed)
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				NoSession => Ok(no_session(session_id))
			}
		Reconnect({ session_id }) =>
			match routed_provider!(context, provider, session_id)? {
				# The mock's agents have no MCP servers to read again.
				MockSession => Ok(Ok(Accepted))
				PaseoSession(daemon) => {
					request_id = "liton-reconnect-${now_ms!().to_str()}"
					outcome = written!(daemon, Paseo.refresh_request(session_id, request_id), request_id, Paseo.refreshed)
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				NoSession => Ok(no_session(session_id))
			}
		Configure({ session_id, model, mode, thinking }) =>
			match routed_provider!(context, provider, session_id)? {
				MockSession => {
					stored : { agent : Str, model : Str, mode : Str, thinking : Str }
					stored = Sqlite.query!({ db, query: "SELECT agent, model, mode, thinking FROM sessions WHERE id = :session_id;", params: { session_id }, limits: Sqlite.default_query_limits })?
					match Mock.configured(stored.agent, { model: stored.model, mode: stored.mode, thinking: stored.thinking }, { model, mode, thinking }) {
						Ok(settings) => {
							Sqlite.execute!({ db, query: "UPDATE sessions SET model = :model, mode = :mode, thinking = :thinking WHERE id = :session_id;", params: { session_id, model: settings.model, mode: settings.mode, thinking: settings.thinking } })?
							Ok(Ok(Accepted))
						}
						Err(reason) => Ok(Ok(Rejected(reason)))
					}
				}
				PaseoSession(daemon) => {
					outcome = configured!(daemon, session_id, { model, mode, thinking }, "liton-configure-${now_ms!().to_str()}")
					forget_check!(db, "cycle")?
					Ok(paseo_answer(outcome))
				}
				NoSession => Ok(no_session(session_id))
			}
	}
}

## Where each provider's history goes on from, as a ListHistory cursor
## holds it: those it leaves out have no more.
HistoryCursor : List({ provider : Str, cursor : Str })

## A page of history (see `Chat.Request`): of each provider the call
## reaches, or that `cursor` goes on with, its next `limit` sessions, the
## latest first, archived ones too, and where each goes on from.
history! : Context, Try(Str, [Missing]), { search : Str, cursor : Try(Str, [Missing]), limit : U64 } => Try(Protocol.Answer({ sessions : List(Chat.Session), next : Try(Str, [Missing]) }), _)
history! = |context, provider, { search, cursor, limit }| {
	db = context.db
	from_cursor : Try(HistoryCursor, _)
	from_cursor = Json.parse(cursor ?? "")
	# A provider's cursor, or "" to start it, or Err when it has no more.
	start = |id| match cursor {
		Err(Missing) => if (Protocol.serves(provider, id)) Ok("") else Err(Done)
		Ok(_) => (from_cursor ?? []).find_first(|kept| kept.provider == id).map_ok(|kept| kept.cursor).map_err(|_| Done)
	}
	var $sessions = []
	var $next = []
	match start(Mock.provider.id) {
		Ok(at) if context.mock.agents => {
			rows : List({ id : Str, agent : Str, title : Str, model : Str, mode : Str, thinking : Str, archived : I64 })
			rows = Sqlite.query_many!({ db, query: "SELECT id, agent, title, model, mode, thinking, archived FROM sessions WHERE provider = 'mock' ORDER BY position;", params: {}, limits: Sqlite.default_query_limits })?
			listed = mock_workspaces!(db)?
			var $mock = []
			for row in rows {
				shown = Mock.session({ id: row.id, agent: row.agent, title: row.title, settings: { model: row.model, mode: row.mode, thinking: row.thinking } }, listed, timed!(db, row.id, now_ms!())?)
				$mock = $mock.append({ ..shown, archived: if (row.archived > 0) Ok(Chat.timestamp(row.archived)) else Err(Missing) })
			}
			offset = U64.from_str(at) ?? 0
			page = Mock.history($mock, { search, offset, limit })
			$sessions = $sessions.concat(page.sessions)
			$next = if (page.more) $next.append({ provider: Mock.provider.id, cursor: (offset + limit).to_str() }) else $next
		}
		_ => {}
	}
	match (start(Paseo.provider.id), context.paseo) {
		(Ok(at), Ok(daemon)) =>
			match paseo_history!(db, daemon, { search, cursor: at, limit }) {
				Ok(Ok(page)) => {
					$sessions = $sessions.concat(page.agents.map(|{ session, .. }| session))
					$next = page.next.map_ok(|cursor_next| $next.append({ provider: Paseo.provider.id, cursor: cursor_next })) ?? $next
				}
				Ok(Err(NoSearch)) => {}
				Err(err) => return Ok(Err(paseo_error(err)))
			}
		_ => {}
	}
	next : HistoryCursor
	next = $next
	Ok(Ok({ sessions: $sessions, next: if (next.is_empty()) Err(Missing) else Ok(Json.to_str(next)) }))
}

## A page of Paseo's agent history, over a connection of its own, its
## agents kept so that an archived one's timeline and Unarchive reach
## Paseo; `NoSearch` from a Paseo that doesn't search its history (before
## 0.3.0), which has none to page through.
paseo_history! : Sqlite.Db, PaseoDaemon, { search : Str, cursor : Str, limit : U64 } => Try(Try({ agents : List({ session : Chat.Session, directory : Str, workspace_id : Str }), next : Try(Str, [Missing]) }, [NoSearch]), _)
paseo_history! = |db, daemon, asked| {
	{ connection, features } = connected!(daemon, "liton-daemon-history")?
	request_id = "liton-history-${now_ms!().to_str()}"
	if !features.agent_history_search {
		_ = connection.write!(WebSocket.close(websocket_mask))
		return Ok(Err(NoSearch))
	}
	answered = exchange!(connection, Paseo.history_request(asked, request_id), request_id)
	_ = connection.write!(WebSocket.close(websocket_mask))
	page = Paseo.history_answer(answered?, request_id)?
	for { session, .. } in page.agents {
		Sqlite.execute!({ db, query: "INSERT INTO paseo_history (id, listed) VALUES (:id, :listed) ON CONFLICT (id) DO UPDATE SET listed = excluded.listed;", params: { id: session.id, listed: Json.to_str(session) } })?
	}
	Ok(Ok(page))
}

## Starts an agent in a workspace of the provider that has it, or in a
## directory of Paseo's, when the call names it.
started! : Context, Try(Str, [Missing]), Chat.Create, Try(Granted, [Missing]) => Try(Protocol.Answer(Chat.Response), _)
started! = |context, provider, { place, agent, model, mode, thinking, prompt }, granted| {
	db = context.db
	mock_listed = if (context.mock.agents and Protocol.serves(provider, Mock.provider.id)) mock_workspaces!(db)? else []
	paseo_listed = if (context.paseo.is_ok() and Protocol.serves(provider, Paseo.provider.id)) paseo_listed!(db)?.workspaces else []
	match (place, context.paseo) {
		(Workspace(workspace_id), _) if mock_listed.any(|shown| shown.id == workspace_id) =>
			match (Mock.agents.any(|kind| kind.agent == agent), Mock.configured(agent, { model: "", mode: "", thinking: "" }, { model, mode, thinking })) {
				(Bool.False, _) => Ok(Ok(Rejected("the mock provider starts no ${agent} agent")))
				(_, Err(reason)) => Ok(Ok(Rejected(reason)))
				(_, Ok(settings)) => {
					if Mock.restarts(prompt) {
						if !recently_checked!(db, "mock-restart", 60_000)? {
							return Ok(Err({ code: Unavailable, message: "mock: ConnectionRefused" }))
						}
					}
					session_id = "${agent}-${now_ms!().to_str()}"
					title = if (prompt.is_empty()) "New ${agent} agent" else prompt.split_on("\n").first() ?? prompt
					next : { position : I64 }
					next = Sqlite.query!({ db, query: "SELECT coalesce(max(position), -1) + 1 AS position FROM sessions WHERE provider = 'mock';", params: {}, limits: Sqlite.default_query_limits })?
					Sqlite.execute!({ db, query: "INSERT INTO sessions (id, provider, agent, title, position, workspace_id, model, mode, thinking) VALUES (:id, 'mock', :agent, :title, :position, :workspace_id, :model, :mode, :thinking);", params: { id: session_id, agent, title, position: next.position, workspace_id, model: settings.model, mode: settings.mode, thinking: settings.thinking } })?
					scheduled =
						match granted {
							Ok({ token, .. }) if Mock.files_ticket(prompt) => Mock.ended(Err(Missing), now_ms!(), Mock.on_tools(prompt, mock_tools_used!(context, token, prompt)?))
							Ok({ token, .. }) if Mock.attaches_quote(prompt) => Mock.ended(Err(Missing), now_ms!(), Mock.on_attached(prompt, mock_tool_used!(context, token, "attach_file", Mock.quote_asked(prompt))?))
							_ if Mock.fails(prompt) => Mock.ended(Err(Missing), now_ms!(), Mock.on_failure(prompt))
							Ok({ token, .. }) if Mock.noting(prompt).is_ok() => {
								{ tool, input } = Mock.noting(prompt) ?? { tool: "read_notes", input: "{}" }
								Mock.ended(Err(Missing), now_ms!(), Mock.on_noted(prompt, mock_tool_used!(context, token, tool, input)?))
							}
							_ => Mock.on_create(prompt)
						}
					insert_events!(db, session_id, 1, scheduled, now_ms!())?
					Ok(Ok(Started({ session_id: session_id })))
				}
			}
		(Workspace(workspace_id), Ok(daemon)) if paseo_listed.any(|shown| shown.id == workspace_id) => {
			cwd = paseo_listed.find_first(|shown| shown.id == workspace_id).map_ok(|shown| shown.directory) ?? ""
			paseo_started!(context, daemon, { agent, cwd, workspace_id: Ok(workspace_id), model, mode, thinking, prompt, granted })
		}
		(Directory(directory), Ok(daemon)) if provider == Ok(Paseo.provider.id) => paseo_started!(context, daemon, { agent, cwd: directory, workspace_id: Err(Missing), model, mode, thinking, prompt, granted })
		(Workspace(workspace_id), _) => Ok(Err({ code: NotFound, message: "no workspace ${workspace_id}" }))
		(Directory(_), _) => Ok(Err({ code: NotFound, message: "name a provider that starts agents in a directory, such as paseo" }))
	}
}

## What a session is given to act as its agent through the MCP face: a
## token of a device of the agent's, and the tools its role allows.
Granted : { token : Str, tools : List(McpFace.Tool) }

## The tools the mock's agent uses to file the ticket `prompt` asks for,
## through the MCP face as an MCP client would, with the session's
## `token`: it lists the tickets for a project, then creates one there.
mock_tools_used! : Context, Str, Str => Try(List(Mock.Used), _)
mock_tools_used! = |served, token, prompt| {
	seen = signed_in!(served, [{ name: "Authorization", value: "Bearer ${token}" }])?
	context =
		match seen {
			Ok(Device(id)) => asked_by!(served, Device(id))?
			_ => return Ok([{ tool: "list_tickets", input: "{}", output: "the session's token was refused", failed: Bool.True }])
		}
	used! = |id, tool, input| {
		{ text: output, failed } = McpFace.outcome(mcp_answered!(context, McpFace.request(id, tool, input))?)
		Ok({ tool, input, output, failed })
	}
	listed = used!(1, "list_tickets", "{}")?
	match (listed.failed, Mock.ticket_asked(prompt, listed.output)) {
		(Bool.False, Ok(asked)) => Ok([listed, used!(2, "create_ticket", asked)?])
		(Bool.False, Err(NoProject)) => Ok([{ ..listed, output: "there is no project to file it in", failed: Bool.True }])
		_ => Ok([listed])
	}
}

## The tool `tool` the mock's agent calls with `input`, through the MCP
## face as an MCP client would, with the session's `token`.
mock_tool_used! : Context, Str, Str, Str => Try(List(Mock.Used), _)
mock_tool_used! = |served, token, tool, input|
	match signed_in!(served, [{ name: "Authorization", value: "Bearer ${token}" }])? {
		Ok(Device(id)) => {
			{ text: output, failed } = McpFace.outcome(mcp_answered!(asked_by!(served, Device(id))?, McpFace.request(1, tool, input))?)
			Ok([{ tool, input, output, failed }])
		}
		_ => Ok([{ tool, input, output: "the session's token was refused", failed: Bool.True }])
	}

## Starts a Paseo agent, as an id the daemon picks (see `Paseo.create_request`),
## over a connection of its own, and lets the next poll list it at once.
paseo_started! : Context, PaseoDaemon, { agent : Str, cwd : Str, workspace_id : Try(Str, [Missing]), model : Try(Str, [Missing]), mode : Try(Str, [Missing]), thinking : Try(Str, [Missing]), prompt : Str, granted : Try(Granted, [Missing]) } => Try(Protocol.Answer(Chat.Response), _)
paseo_started! = |context, daemon, { agent, cwd, workspace_id, model, mode, thinking, prompt, granted }| {
	request_id = "liton-create-${now_ms!().to_str()}"
	agent_id = Paseo.uuid("${request_id} ${cwd} ${agent} ${prompt}")
	mcp = granted.map_ok(|{ token, tools }| { url: context.mcp_url, token, tools: tools.map(|tool| tool.name) })
	outcome = written!(daemon, Paseo.create_request({ agent_id, agent, cwd, workspace_id, model, mode, thinking, prompt, request_id, mcp }), request_id, Paseo.created)
	forget_check!(context.db, "cycle")?
	match outcome {
		Ok(session_id) => Ok(Ok(Started({ session_id: session_id })))
		Err(err) => Ok(Err(paseo_error(err)))
	}
}

## Answers a workspaces.v1 request, of `provider`'s projects alone if it
## names one.
workspaces_call! : Context, Try(Str, [Missing]), Workspaces.Request => Try(Protocol.Answer(Workspaces.Response), _)
workspaces_call! = |context, provider, asked| {
	db = context.db
	match Remote.workspaces_owner(context.remotes, asked) {
		Ok(endpoint) if Remote.serves(endpoint.name, provider) => return Ok(forwarded_workspaces!(context.db, endpoint, provider, asked))
		Ok(_) => return Ok(Err({ code: NotFound, message: "no such workspace or project of the provider named" }))
		Err(Local) => {}
	}
	match asked {
		ListWorkspaces => {
			listed = workspaces!(context)?
			Ok(Ok(Listed({ projects: listed.projects.keep_if(|project| Protocol.serves(provider, project.provider)), workspaces: listed.workspaces.keep_if(|workspace| Protocol.serves(provider, workspace.provider)) })))
		}
		Rename({ workspace_id, .. }) => workspace_changed!(context, provider, workspace_id, asked)
		Pin({ workspace_id, .. }) => workspace_changed!(context, provider, workspace_id, asked)
		Archive({ workspace_id }) => workspace_changed!(context, provider, workspace_id, asked)
		RenameProject({ project_id, name }) => {
			mock_owns = context.mock.agents and Protocol.serves(provider, Mock.provider.id) and Mock.projects.any(|project| project.id == project_id)
			paseo_projects = if (context.paseo.is_ok() and Protocol.serves(provider, Paseo.provider.id)) paseo_listed!(db)?.projects else []
			match (mock_owns, paseo_projects.any(|project| project.id == project_id), context.paseo) {
				(Bool.True, _, _) => {
					Sqlite.execute!({ db, query: "INSERT INTO mock_projects (id, name) VALUES (:id, :name) ON CONFLICT (id) DO UPDATE SET name = excluded.name;", params: { id: project_id, name } })?
					Ok(Ok(Accepted))
				}
				(_, Bool.True, Ok(daemon)) => {
					request_id = "liton-project-${now_ms!().to_str()}"
					outcome = written!(daemon, PaseoWorkspaces.rename_project_request(project_id, name, request_id), request_id, |answer_text, id| Paseo.accepted(answer_text, "project.rename.response", id))
					forget_check!(db, "cycle")?
					Ok(paseo_workspaces_answer(outcome))
				}
				_ => Ok(Err({ code: NotFound, message: "no project ${project_id}" }))
			}
		}
		OpenProject({ directory }) => {
			match (context.paseo, Protocol.serves(provider, Paseo.provider.id)) {
				(Ok(daemon), Bool.True) => {
					request_id = "liton-project-${now_ms!().to_str()}"
					outcome = written!(daemon, PaseoWorkspaces.open_request(directory, request_id), request_id, PaseoWorkspaces.opened)
					forget_check!(db, "cycle")?
					match outcome {
						Ok(made_id) => Ok(Ok(Created({ workspace_id: made_id })))
						Err(err) => Ok(Err(paseo_error(err)))
					}
				}
				_ => Ok(Err({ code: NotFound, message: "name a provider that opens folders, such as paseo" }))
			}
		}
		Create({ project_id, kind, branch }) => {
			paseo_projects = if (context.paseo.is_ok() and Protocol.serves(provider, Paseo.provider.id)) paseo_listed!(db)?.projects else []
			match (Mock.projects.find_first(|project| project.id == project_id), paseo_projects.find_first(|project| project.id == project_id), context.paseo) {
				(Ok(project), _, _) if context.mock.agents and Protocol.serves(provider, Mock.provider.id) => {
					made : { count : I64 }
					made = Sqlite.query!({ db, query: "SELECT count(*) AS count FROM mock_workspaces WHERE id LIKE 'workspace-%';", params: {}, limits: Sqlite.default_query_limits })?
					number = (made.count + 1).to_str()
					workspace = Mock.made_workspace(project, "workspace-${number}", kind, branch ?? "work-${number}")
					Sqlite.execute!({ db, query: "INSERT INTO mock_workspaces (id, value) VALUES (:id, :value);", params: { id: workspace.id, value: Json.to_str(workspace) } })?
					Ok(Ok(Created({ workspace_id: workspace.id })))
				}
				(_, Ok(project), Ok(daemon)) => {
					request_id = "liton-workspace-${now_ms!().to_str()}"
					workspace_id = "wks_${Paseo.hex("${request_id} ${project.directory}")}"
					outcome = written!(daemon, PaseoWorkspaces.create_request({ workspace_id, project, kind, branch, request_id }), request_id, PaseoWorkspaces.created)
					forget_check!(db, "cycle")?
					match outcome {
						Ok(made_id) => Ok(Ok(Created({ workspace_id: made_id })))
						Err(err) => Ok(Err(paseo_error(err)))
					}
				}
				_ => Ok(Err({ code: NotFound, message: "no project ${project_id}" }))
			}
		}
	}
}

## Renames, pins or archives a workspace of the mock's, keeping the change
## (see `Mock.with_changes`), or of Paseo's.
workspace_changed! : Context, Try(Str, [Missing]), Str, Workspaces.Request => Try(Protocol.Answer(Workspaces.Response), _)
workspace_changed! = |context, provider, workspace_id, asked| {
	db = context.db
	mock_listed = if (context.mock.agents and Protocol.serves(provider, Mock.provider.id)) mock_workspaces!(db)? else []
	paseo_listed = if (context.paseo.is_ok() and Protocol.serves(provider, Paseo.provider.id)) paseo_listed!(db)?.workspaces else []
	match (mock_listed.find_first(|shown| shown.id == workspace_id), paseo_listed.any(|shown| shown.id == workspace_id), context.paseo) {
		(Ok(shown), _, _) => {
			changed =
				match asked {
					Rename({ name, .. }) => Json.to_str({ ..shown, name: if (name == "") shown.id else name })
					Pin({ pinned, .. }) => Json.to_str({ ..shown, pinned })
					_ => ""
				}
			Sqlite.execute!({ db, query: "INSERT INTO mock_workspaces (id, value) VALUES (:id, :value) ON CONFLICT (id) DO UPDATE SET value = excluded.value;", params: { id: workspace_id, value: changed } })?
			Ok(Ok(Accepted))
		}
		(_, Bool.True, Ok(daemon)) => {
			request_id = "liton-workspace-${now_ms!().to_str()}"
			outcome =
				match asked {
					Rename({ name, .. }) => written!(daemon, PaseoWorkspaces.rename_request(workspace_id, name, request_id), request_id, |answer_text, id| Paseo.accepted(answer_text, "workspace.title.set.response", id))
					Pin({ pinned, .. }) => written!(daemon, PaseoWorkspaces.pin_request(workspace_id, pinned, request_id), request_id, |answer_text, id| Paseo.accepted(answer_text, "workspace.pin.set.response", id))
					_ => written!(daemon, PaseoWorkspaces.archive_request(workspace_id, request_id), request_id, PaseoWorkspaces.archived)
				}
			forget_check!(db, "cycle")?
			Ok(paseo_workspaces_answer(outcome))
		}
		_ => Ok(Err({ code: NotFound, message: "no workspace ${workspace_id}" }))
	}
}

## The kinds of agent each provider starts.
agents! : Context => Try(List(Chat.Agent), _)
agents! = |context| {
	from_remotes = merged_events!(context, Agents)?.fold(
		[],
		|so_far, event| match event {
			Agents(listed) => so_far.concat(listed)
			_ => so_far
		},
	)
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT value FROM paseo_listings WHERE what = 'agent_kinds';", params: {}, limits: Sqlite.default_query_limits })?
	from_paseo : Try(List(Chat.Agent), _)
	from_paseo = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	Ok((if (context.mock.agents) Mock.agents else []).concat(if (context.paseo.is_ok()) from_paseo ?? [] else []).concat(from_remotes))
}

## tickets.v1's tickets with their sources: the mock's, as calls changed
## them, the daemon's own, and the remotes' as last listed, each worked in
## the repo named here; of its role's projects alone, if it names
## any (`TicketStore.scoped`).
tickets! : Context => Try({ sources : List(Tickets.Source), tickets : List(Tickets.Ticket) }, _)
tickets! = |context| {
	mocked =
		if context.mock.tickets {
			rows : List({ value : Str })
			rows = Sqlite.query_many!({ db: context.db, query: "SELECT value FROM mock_tickets;", params: {}, limits: Sqlite.default_query_limits })?
			{ sources: MockTickets.sources, tickets: MockTickets.with_changes(rows.keep_oks(|row| Json.parse(row.value))) }
		} else {
			{ sources: [], tickets: [] }
		}
	kept = kept_tickets!(context)?
	repos : List({ source : Str, repo : Str })
	repos = Sqlite.query_many!({ db: context.db, query: "SELECT source, repo FROM remote_ticket_repos;", params: {}, limits: Sqlite.default_query_limits })?
	from_remotes = merged_events!(context, TicketList)?.fold(
		{ sources: [], tickets: [] },
		|so_far, event|
			match event {
				Tickets(listed) => {
					sources: so_far.sources.concat(listed.sources.map(|source| { ..source, repo: repos.find_first(|row| row.source == source.id).map_ok(|row| row.repo).map_err(|_| Missing) })),
					tickets: so_far.tickets.concat(listed.tickets.map(|summary| { summary, body: "", comments: [] })),
				}
				_ => so_far
			},
	)
	Ok(TicketStore.scoped(scoped_projects(context.access), { sources: mocked.sources.concat(kept.sources).concat(from_remotes.sources), tickets: mocked.tickets.concat(kept.tickets).concat(from_remotes.tickets) }))
}

## The daemon's own projects (`TicketStore`).
ticket_projects! : Sqlite.Db => Try(List(TicketStore.Project), _)
ticket_projects! = |db| Sqlite.query_many!({ db, query: "SELECT id, name, prefix, repo FROM ticket_projects ORDER BY created_at, id;", params: {}, limits: Sqlite.default_query_limits })

## The daemon's own tickets with their comments, and its projects as
## sources, whose tickets anyone the daemon knows may be assigned, `me` the
## person asking.
kept_tickets! : Context => Try({ sources : List(Tickets.Source), tickets : List(Tickets.Ticket) }, _)
kept_tickets! = |context| {
	db = context.db
	projects = ticket_projects!(db)?
	people : List(Tickets.Person)
	people = Sqlite.query_many!({ db, query: "SELECT id, name FROM persons ORDER BY name, id;", params: {}, limits: Sqlite.default_query_limits })?
	me = people.find_first(|person| person.id == context.person).map_err(|_| Missing)
	rows : List({ seq : I64, project_id : Str, number : I64, title : Str, body : Str, status : Str, labels : Str, assignees : Str, updated_at : I64 })
	rows = Sqlite.query_many!({ db, query: "SELECT seq, project_id, number, title, body, status, labels, assignees, updated_at FROM tickets ORDER BY seq;", params: {}, limits: Sqlite.default_query_limits })?
	comments : List({ seq : I64, ticket_seq : I64, author : Str, body : Str, created_at : I64 })
	comments = Sqlite.query_many!({ db, query: "SELECT seq, ticket_seq, author, body, created_at FROM ticket_comments ORDER BY seq;", params: {}, limits: Sqlite.default_query_limits })?
	person = |id| people.find_first(|known| known.id == id) ?? (if (id == "") Tickets.you else { id, name: id })
	tickets = rows.keep_oks(
		|row| {
			labels : List(Str)
			labels = Json.parse(row.labels) ?? []
			assignees : List(Str)
			assignees = Json.parse(row.assignees) ?? []
			commented = comments.keep_if(|comment| comment.ticket_seq == row.seq).map(|comment| { id: "${TicketStore.id_of(row.seq)}/${comment.seq.to_str()}", author: person(comment.author), body: comment.body, created: Chat.timestamp(comment.created_at) })
			projects.find_first(|project| project.id == row.project_id).map_ok(|project| TicketStore.ticket({ seq: row.seq, project, number: row.number, title: row.title, body: row.body, status: row.status, labels, assignees, updated: Chat.timestamp(row.updated_at) }, people, commented))
		},
	)
	Ok({ sources: projects.map(|project| TicketStore.as_source(project, people, me)), tickets })
}

## Each session's ticket: linked by hand, or named by its branch, then the
## remotes' links; those of its tickets alone for a role limited to some
## projects.
ticket_links! : Context => Try(List(Tickets.Link), _)
ticket_links! = |context| {
	by_hand : List(Tickets.Linked)
	by_hand = Sqlite.query_many!({ db: context.db, query: "SELECT session_id, ticket_id FROM ticket_links;", params: {}, limits: Sqlite.default_query_limits })?
	sessions = sessions!(context)?.map(|session| { id: session.id, branch: session.branch })
	tickets = tickets!(context)?.tickets.map(|shown| shown.summary)
	from_remotes = merged_events!(context, TicketLinks)?.fold(
		[],
		|so_far, event|
			match event {
				Links(links) => so_far.concat(links)
				_ => so_far
			},
	)
	links = Tickets.links(sessions, by_hand, tickets).concat(from_remotes)
	Ok(if (scoped_projects(context.access).is_empty()) links else links.keep_if(|link| tickets.any(|ticket| ticket.id == link.ticket_id)))
}

## The hosts' tickets triaged into the daemon's own, and the commits its
## own were fixed in.
triage! : Sqlite.Db => Try(Tickets.Triage, _)
triage! = |db| {
	links : List({ ticket_id : Str, linked_seq : I64 })
	links = Sqlite.query_many!({ db, query: "SELECT ticket_id, linked_seq FROM ticket_triage ORDER BY ticket_id;", params: {}, limits: Sqlite.default_query_limits })?
	fixed : List({ seq : I64, fixed_in : Str })
	fixed = Sqlite.query_many!({ db, query: "SELECT seq, fixed_in FROM tickets WHERE fixed_in != '' ORDER BY seq;", params: {}, limits: Sqlite.default_query_limits })?
	Ok({ links: links.map(|row| { ticket_id: row.ticket_id, linked_id: TicketStore.id_of(row.linked_seq) }), fixed: fixed.map(|row| { ticket_id: TicketStore.id_of(row.seq), commit: row.fixed_in }) })
}

## Tells each host's ticket triaged into one of the daemon's own how its
## work goes (`TicketStore.progress`), at most every
## LITON_TICKETS_INTERVAL_MS: a comment and a status, forwarded to the host,
## noted as told once the host took both. Whether a host runs a liton with a
## fix, the daemon asks git, in LITON_SOURCE (default its working
## directory), of the commit the host's manifest gives.
triage_cycle! : Context => Try({}, _)
triage_cycle! = |asking| {
	context = { ..asking, access: Operator }
	db = context.db
	rows : List({ ticket_id : Str, told : Str, number : I64, prefix : Str, status : Str, fixed_in : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT ticket_triage.ticket_id AS ticket_id, ticket_triage.told AS told, tickets.number AS number, ticket_projects.prefix AS prefix, tickets.status AS status, tickets.fixed_in AS fixed_in FROM ticket_triage JOIN tickets ON tickets.seq = ticket_triage.linked_seq JOIN ticket_projects ON ticket_projects.id = tickets.project_id WHERE ticket_triage.told != 'available';", params: {}, limits: Sqlite.default_query_limits })?
	if rows.is_empty() or recently_checked!(db, "triage", context.tickets_interval_ms)? {
		return Ok({})
	}
	for row in rows {
		match Remote.owner(context.remotes, row.ticket_id) {
			Err(_) => {}
			Ok(endpoint) => {
				# The host is asked which liton it runs only while a fix waits on it.
				host_has_fix = row.status == "done" and row.fixed_in != "" and has_commit!(remote_version!(db, endpoint), row.fixed_in)
				match TicketStore.progress({ told: row.told, linked_key: "${row.prefix}-${row.number.to_str()}", status: row.status, fixed_in: row.fixed_in, host_has_fix }) {
					Err(Stays) => {}
					Ok(next) => {
						commented = forwarded_tickets!(db, endpoint, Err(Missing), Comment({ ticket_id: row.ticket_id, body: next.comment }))?
						moved = if (next.status == "") Ok(Accepted) else forwarded_tickets!(db, endpoint, Err(Missing), SetStatus({ ticket_id: row.ticket_id, status_id: next.status }))?
						if (commented, moved) == (Ok(Accepted), Ok(Accepted)) {
							Sqlite.execute!({ db, query: "UPDATE ticket_triage SET told = :told WHERE ticket_id = :ticket_id;", params: { ticket_id: row.ticket_id, told: next.told } })?
						}
					}
				}
			}
		}
	}
	Ok({})
}

## The commit the liton host `endpoint` runs, as its manifest tells now,
## "" if it tells none or can't be asked.
remote_version! : Sqlite.Db, Remote.Endpoint => Str
remote_version! = |db, endpoint| {
	told : Try({ version : Manifest.Version }, _)
	told = Json.parse(remote_asked!(db, endpoint, GET, "manifest", "") ?? "")
	told.map_ok(|{ version }| version.commit) ?? ""
}

## Whether the commit `running` has `fix`, as git says in LITON_SOURCE: no
## when it can't say, as when either is unknown there.
has_commit! : Str, Str => Bool
has_commit! = |running, fix|
	if running == "" or !TicketStore.is_commit(fix) {
		Bool.False
	} else {
		match Cmd.new_str("git").args_str(["-C", env_or!("LITON_SOURCE", "."), "merge-base", "--is-ancestor", fix, running]).exec_exit_code!() {
			Ok(0) => Bool.True
			_ => Bool.False
		}
	}

## How often, at most, the daemon moves its tickets on (`ticket_flow_cycle!`).
ticket_flow_interval_ms : I64
ticket_flow_interval_ms = 30_000

## Moves the daemon's own tickets In progress or In review on as the
## sessions linked to them work (`TicketFlow`), at most every
## `ticket_flow_interval_ms`, from what the daemon last heard of those
## sessions and their branches, and notes each move in a comment. It asks
## Paseo nothing itself: when what it has is older than the interval, it
## notes Paseo's agents and the branch's status as wanted for a cycle or two
## (`flow_wanted!`), so a ticket costs Paseo a question or two a minute.
ticket_flow_cycle! : Context => Try({}, _)
ticket_flow_cycle! = |asking| {
	# Every ticket, whoever polled: a role limited to some projects sees less.
	context = { ..asking, access: Operator }
	db = context.db
	moving : List({ seq : I64, status : Str, status_by : Str, status_at : I64 })
	moving = Sqlite.query_many!({ db, query: "SELECT seq, status, status_by, status_at FROM tickets WHERE status IN ('in_progress', 'in_review');", params: {}, limits: Sqlite.default_query_limits })?
	if moving.is_empty() {
		return Ok({})
	}
	if recently_checked!(db, "ticket_flow", ticket_flow_interval_ms)? {
		return Ok({})
	}
	sessions = mock_sessions!(context)?.concat(if (context.paseo.is_ok()) registered!(db)? else [])
	by_hand : List(Tickets.Linked)
	by_hand = Sqlite.query_many!({ db, query: "SELECT session_id, ticket_id FROM ticket_links;", params: {}, limits: Sqlite.default_query_limits })?
	links = Tickets.links(sessions.map(|session| { id: session.id, branch: session.branch }), by_hand, tickets!(context)?.tickets.map(|shown| shown.summary))
	if context.paseo.is_ok() {
		flow_wanted!(db, "agent_list", "")?
	}
	for ticket in moving {
		linked = links.keep_if(|link| link.ticket_id == TicketStore.id_of(ticket.seq)).map(|link| link.session_id)
		if !linked.is_empty() {
			# When the newest of its agents was first seen, so that a ticket
			# started again is moved on again.
			Sqlite.execute!({ db, query: "INSERT INTO ticket_flow (ticket_seq, session_id, seen_at) SELECT :seq, value, :now FROM json_each(:linked) WHERE true ON CONFLICT (ticket_seq, session_id) DO NOTHING;", params: { seq: ticket.seq, linked: Json.to_str(linked), now: now_ms!() } })?
			flow : { seen_at : I64, was_ahead : I64 }
			flow = Sqlite.query!({ db, query: "SELECT max(seen_at) AS seen_at, max(was_ahead) AS was_ahead FROM ticket_flow WHERE ticket_seq = :seq AND session_id IN (SELECT value FROM json_each(:linked));", params: { seq: ticket.seq, linked: Json.to_str(linked) }, limits: Sqlite.default_query_limits })?
			git = flow_git!(context, linked)?
			ahead_now =
				match git {
					Status(status) => status.ahead > 0
					NoStatus => Bool.False
				}
			if ahead_now and flow.was_ahead == 0 {
				Sqlite.execute!({ db, query: "UPDATE ticket_flow SET was_ahead = 1 WHERE ticket_seq = :seq AND session_id IN (SELECT value FROM json_each(:linked));", params: { seq: ticket.seq, linked: Json.to_str(linked) } })?
			}
			watched = { status: ticket.status, status_by: ticket.status_by, status_at: ticket.status_at, seen_at: flow.seen_at, was_ahead: ahead_now or flow.was_ahead == 1, sessions: sessions.keep_if(|session| linked.contains(session.id)).map(|session| session.status), git }
			match TicketFlow.moved(watched) {
				Ok(move) => flow_moved!(db, ticket, move)?
				Err(Stays) => {}
			}
		}
	}
	Ok({})
}

## The git status of the branch the first of `session_ids` with a workspace
## works on, as last fetched, noted as wanted (`flow_wanted!`) when that was
## `ticket_flow_interval_ms` ago or more.
flow_git! : Context, List(Str) => Try([Status(WorkspaceGit.Status), NoStatus], _)
flow_git! = |context, session_ids|
	match session_ids.first() {
		Err(_) => Ok(NoStatus)
		Ok(session_id) =>
			match located!(context, Session(session_id))? {
				MockWorkspace(workspace_id) => Ok(Mock.git(workspace_id, Uncommitted, NoFile).status)
				PaseoDirectory(directory) => {
					cached = cached!(context.db, directory, "workspace")?
					now = now_ms!()
					if cached.map_ok(|row| now - row.fetched_at >= ticket_flow_interval_ms) ?? Bool.True {
						flow_wanted!(context.db, "workspace", directory)?
					}
					known : Try({ status : [Status(WorkspaceGit.Status), NoStatus] }, _)
					known = Json.parse(cached.map_ok(|row| row.value) ?? "")
					Ok(known.map_ok(|{ status }| status) ?? NoStatus)
				}
				Nowhere => flow_git!(context, session_ids.drop_first(1))
			}
	}

## Notes `subject` as wanted as `kind`, as `wanted!` does a poll's, but for
## the next cycle or two only, and without making a cycle due at once.
flow_wanted! : Sqlite.Db, Str, Str => Try({}, _)
flow_wanted! = |db, kind, subject|
	Sqlite.execute!({ db, query: "INSERT INTO paseo_interests (kind, subject, wanted_at) VALUES (:kind, :subject, :at) ON CONFLICT (kind, subject) DO UPDATE SET wanted_at = max(paseo_interests.wanted_at, excluded.wanted_at);", params: { kind, subject, at: now_ms!() - interest_ms + 2 * paseo_interval_ms } })

## Moves a ticket of the daemon's own as `move` says, with its comment,
## unless its status changed since the flow read it.
flow_moved! : Sqlite.Db, { seq : I64, status : Str, status_by : Str, status_at : I64 }, TicketFlow.Move => Try({}, _)
flow_moved! = |db, ticket, move| {
	now = now_ms!()
	transaction = Sqlite.begin!(db, Immediate)?
	claimed : List({ seq : I64 })
	claimed = transaction.query_many!({ query: "UPDATE tickets SET status = :status, status_by = :author, status_at = :now, updated_at = :now WHERE seq = :seq AND status = :was AND status_at = :was_at RETURNING seq;", params: { seq: ticket.seq, status: move.status, author: TicketFlow.author, now, was: ticket.status, was_at: ticket.status_at }, limits: Sqlite.default_query_limits })?
	if !claimed.is_empty() {
		transaction.execute!({ query: "INSERT INTO ticket_comments (ticket_seq, author, body, created_at) VALUES (:seq, :author, :body, :now);", params: { seq: ticket.seq, author: TicketFlow.author, body: move.comment, now } })?
	}
	transaction.commit!()
}

## Answers a tickets.v1 request. The mock's tickets keep their changes, and
## the daemon's own are made and changed in its tables; links set by hand
## are the daemon's, whoever has the session or ticket. A role limited to
## some projects is refused the rest, noted in the audit.
tickets_call! : Context, Try(Str, [Missing]), Tickets.Request => Try(Protocol.Answer(Tickets.Response), _)
tickets_call! = |context, provider, asked| {
	db = context.db
	all = tickets!(context)?
	tickets = all.tickets.keep_if(|shown| Protocol.serves(provider, shown.summary.provider))
	listing = { sources: all.sources.keep_if(|source| Protocol.serves(provider, source.provider)), tickets: tickets.map(|shown| shown.summary) }
	now = now_ms!()
	no_ticket = |ticket_id| Err({ code: NotFound, message: Tickets.refusal(NotFound(ticket_id)) })
	refused = |message| Ok(Err({ code: BadRequest, message }))
	linked! = |session_id, ticket_id| {
		Sqlite.execute!({ db, query: "INSERT INTO ticket_links (session_id, ticket_id) VALUES (:session_id, :ticket_id) ON CONFLICT (session_id) DO UPDATE SET ticket_id = excluded.ticket_id;", params: { session_id, ticket_id } })?
		Ok(Ok(Accepted))
	}
	trimmed = |labels| labels.map(Str.trim).drop_if(Str.is_empty)
	match TicketStore.scope_refusal(scoped_projects(context.access), listing, asked) {
		Err({ subject, why }) => {
			transaction = Sqlite.begin!(db, Immediate)?
			audited!(
				transaction,
				context,
				"tickets.refused",
				subject,
				Json.to_str({ why: why }),
			)?
			transaction.commit!()?
			return Ok(Err({ code: Refused, message: why }))
		}
		Ok({}) => {}
	}
	match Remote.tickets_owner(context.remotes, asked) {
		Ok(endpoint) if Remote.serves(endpoint.name, provider) => return forwarded_tickets!(context.db, endpoint, provider, asked)
		_ => {}
	}
	match asked {
		ListTickets(filter) => Ok(Ok(Listed(Tickets.filtered(listing, filter))))
		GetTicket({ ticket_id }) =>
			match tickets.find_first(|shown| shown.summary.id == ticket_id) {
				Ok(shown) => Ok(Ok(Ticket(shown)))
				Err(_) => Ok(no_ticket(ticket_id))
			}
		Link({ session_id, ticket_id }) => if (tickets.any(|shown| shown.summary.id == ticket_id)) linked!(session_id, ticket_id) else Ok(no_ticket(ticket_id))
		Unlink({ session_id }) => linked!(session_id, "")
		CreateProject(project) => {
			projects = ticket_projects!(db)?
			match TicketStore.refusal(projects, asked) {
				Err(why) => refused(why)
				Ok(_) => {
					random : { id : Str }
					random = Sqlite.query!({ db, query: "SELECT lower(hex(randomblob(8))) AS id;", params: {}, limits: Sqlite.default_query_limits })?
					made = { id: random.id, name: project.name.trim(), prefix: TicketStore.prefix_asked(project), repo: "" }
					Sqlite.execute!({ db, query: "INSERT INTO ticket_projects (id, name, prefix, created_by, created_at) VALUES (:id, :name, :prefix, :created_by, :now);", params: { id: made.id, name: made.name, prefix: made.prefix, created_by: context.person, now } })?
					Ok(Ok(Created({ id: TicketStore.source_id(made), key: made.prefix })))
				}
			}
		}
		LinkRepo({ source, repo }) if Remote.owner(context.remotes, source).is_ok() => {
			Sqlite.execute!({ db, query: "INSERT INTO remote_ticket_repos (source, repo) VALUES (:source, :repo) ON CONFLICT (source) DO UPDATE SET repo = excluded.repo;", params: { source, repo: repo.trim() } })?
			Ok(Ok(Accepted))
		}
		LinkRepo({ source, repo }) =>
			match TicketStore.refusal(ticket_projects!(db)?, asked) {
				Err(why) => refused(why)
				Ok(_) => {
					Sqlite.execute!({ db, query: "UPDATE ticket_projects SET repo = :repo WHERE id = :id;", params: { id: TicketStore.project_of(source) ?? "", repo: repo.trim() } })?
					Ok(Ok(Accepted))
				}
			}
		AttachImage({ source, name, mime_type, data }) =>
			match TicketStore.refusal(ticket_projects!(db)?, asked).map_ok(|_| TicketStore.image_bytes(mime_type, data)) {
				Ok(Err(why)) => refused(why)
				Err(why) => refused(why)
				Ok(Ok(bytes)) => {
					random : { id : Str }
					random = Sqlite.query!({ db, query: "SELECT lower(hex(randomblob(16))) AS id;", params: {}, limits: Sqlite.default_query_limits })?
					Sqlite.execute!({ db, query: "INSERT INTO ticket_images (id, project_id, name, mime_type, data, created_by, created_at) VALUES (:id, :project_id, :name, :mime_type, :data, :created_by, :now);", params: { id: random.id, project_id: TicketStore.project_of(source) ?? "", name, mime_type, data: Sqlite.Blob.from_bytes(bytes), created_by: context.person, now } })?
					Ok(Ok(Attached({ url: "${TicketStore.image_route}${random.id}" })))
				}
			}
		FileIn({ ticket_id, source }) =>
			match (Remote.owner(context.remotes, ticket_id), tickets.find_first(|shown| shown.summary.id == ticket_id)) {
				(_, Err(_)) => Ok(no_ticket(ticket_id))
				(Err(_), _) => refused("${ticket_id} is not a host's ticket")
				(Ok(endpoint), Ok(shown)) => {
					# The listing holds no description: the host gives it.
					body =
						match forwarded_tickets!(db, endpoint, Err(Missing), GetTicket({ ticket_id: ticket_id }))? {
							Ok(Ticket(full)) => full.body.trim()
							_ => ""
						}
					reported = "Reported as ${shown.summary.key}."
					made = tickets_call!(context, Err(Missing), CreateTicket({ source, title: shown.summary.title, body: Str.join_with([body, reported].drop_if(Str.is_empty), "\n\n"), labels: [] }))?
					match made {
						Ok(Created({ id, .. })) => {
							Sqlite.execute!({ db, query: "INSERT INTO ticket_triage (ticket_id, linked_seq) VALUES (:ticket_id, :seq) ON CONFLICT (ticket_id) DO UPDATE SET linked_seq = excluded.linked_seq, told = '';", params: { ticket_id, seq: TicketStore.seq_of(id) ?? 0.I64 } })?
							Ok(made)
						}
						_ => Ok(made)
					}
				}
			}
		LinkTicket({ ticket_id, linked_id }) =>
			match (Remote.owner(context.remotes, ticket_id), TicketStore.seq_of(linked_id)) {
				(Err(_), _) => refused("${ticket_id} is not a host's ticket")
				(Ok(_), _) if linked_id == "" => {
					Sqlite.execute!({ db, query: "DELETE FROM ticket_triage WHERE ticket_id = :ticket_id;", params: { ticket_id } })?
					Ok(Ok(Accepted))
				}
				(Ok(_), Ok(seq)) if tickets.any(|shown| shown.summary.id == ticket_id) and tickets.any(|shown| shown.summary.id == linked_id) => {
					Sqlite.execute!({ db, query: "INSERT INTO ticket_triage (ticket_id, linked_seq) VALUES (:ticket_id, :seq) ON CONFLICT (ticket_id) DO UPDATE SET linked_seq = excluded.linked_seq, told = '';", params: { ticket_id, seq } })?
					Ok(Ok(Accepted))
				}
				_ => Ok(no_ticket(if (tickets.any(|shown| shown.summary.id == ticket_id)) linked_id else ticket_id))
			}
		SetFixed({ ticket_id, commit }) =>
			match TicketStore.seq_of(ticket_id) {
				Ok(seq) if tickets.any(|shown| shown.summary.id == ticket_id) =>
					if commit.trim() == "" or TicketStore.is_commit(commit.trim()) {
						Sqlite.execute!({ db, query: "UPDATE tickets SET fixed_in = :commit, updated_at = :now WHERE seq = :seq;", params: { seq, commit: commit.trim(), now } })?
						Ok(Ok(Accepted))
					} else {
						refused("a commit is 7 to 40 hex digits, in lowercase, as 4250da7")
					}
				_ => Ok(no_ticket(ticket_id))
			}
		CreateTicket({ source, title, body, labels }) => {
			projects = ticket_projects!(db)?
			match (TicketStore.refusal(projects, asked), projects.find_first(|project| TicketStore.project_of(source) == Ok(project.id))) {
				(Err(why), _) => refused(why)
				(Ok(_), Err(_)) => refused("there is no project ${source}")
				(Ok(_), Ok(project)) => {
					made : { seq : I64, number : I64 }
					made = Sqlite.query!({ db, query: "INSERT INTO tickets (project_id, number, title, body, status, labels, assignees, created_by, created_at, updated_at) VALUES (:project_id, (SELECT coalesce(max(number), 0) + 1 FROM tickets WHERE project_id = :project_id), :title, :body, :status, :labels, '[]', :created_by, :now, :now) RETURNING seq, number;", params: { project_id: project.id, title: title.trim(), body: body.trim(), status: TicketStore.new_status, labels: Json.to_str(trimmed(labels)), created_by: context.person, now }, limits: Sqlite.default_query_limits })?
					Ok(Ok(Created({ id: TicketStore.id_of(made.seq), key: TicketStore.key(project, made.number) })))
				}
			}
		}
		_ =>
			match (TicketStore.seq_of(Tickets.ticket_of(asked)), tickets.find_first(|shown| shown.summary.id == Tickets.ticket_of(asked))) {
				(Ok(_), Err(_)) => Ok(no_ticket(Tickets.ticket_of(asked)))
				(Ok(seq), Ok(shown)) =>
					match Tickets.applied(listing, shown, asked, { comment_id: "", now: "" }) {
						Err(problem) => refused(Tickets.refusal(problem))
						Ok(changed) => {
							when_commented = match asked {
								Comment({ body, .. }) => [body.trim()]
								_ => []
							}
							for body in when_commented {
								Sqlite.execute!({ db, query: "INSERT INTO ticket_comments (ticket_seq, author, body, created_at) VALUES (:seq, :author, :body, :now);", params: { seq, author: context.person, body, now } })?
							}
							summary = changed.summary
							Sqlite.execute!({ db, query: "UPDATE tickets SET title = :title, body = :body, status = :status, labels = :labels, assignees = :assignees, updated_at = :now, status_by = CASE WHEN status = :status THEN status_by ELSE :person END, status_at = CASE WHEN status = :status THEN status_at ELSE :now END WHERE seq = :seq;", params: { seq, title: summary.title, body: changed.body, status: summary.status.id, labels: Json.to_str(summary.labels), assignees: Json.to_str(summary.assignees.map(|person| person.id)), now, person: context.person } })?
							Ok(Ok(Accepted))
						}
					}
				(Err(_), _) =>
					match MockTickets.changed(tickets, asked, Chat.timestamp(now)) {
						Ok(changed) => {
							Sqlite.execute!({ db, query: "INSERT INTO mock_tickets (id, value) VALUES (:id, :value) ON CONFLICT (id) DO UPDATE SET value = excluded.value;", params: { id: changed.summary.id, value: Json.to_str(changed) } })?
							Ok(Ok(Accepted))
						}
						Err(NotFound(ticket_id)) => Ok(no_ticket(ticket_id))
						Err(problem) => refused(Tickets.refusal(problem))
					}
			}
	}
}

## The mock's schedules, each run first if it is due (see
## `mock_schedules_due!`).
schedules! : Context => Try(List(MockSchedules.Kept), _)
schedules! = |context|
	if context.mock.agents {
		mock_schedules_due!(context)?
		mock_schedules!(context.db)
	} else {
		Ok([])
	}

## The mock's schedules as the daemon keeps them, in the order made.
mock_schedules! : Sqlite.Db => Try(List(MockSchedules.Kept), _)
mock_schedules! = |db| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT value FROM mock_schedules ORDER BY position;", params: {}, limits: Sqlite.default_query_limits })?
	rows.map_try(
		|row| {
			kept : Try(MockSchedules.Kept, _)
			kept = Json.parse(row.value)
			kept
		},
	)
}

## Keeps a mock schedule, after those made before it.
schedule_kept! : Sqlite.Db, MockSchedules.Kept => Try({}, _)
schedule_kept! = |db, kept|
	Sqlite.execute!({ db, query: "INSERT INTO mock_schedules (id, position, value) VALUES (:id, (SELECT coalesce(max(position), -1) + 1 FROM mock_schedules), :value) ON CONFLICT (id) DO UPDATE SET value = excluded.value;", params: { id: kept.schedule.id, value: Json.to_str(kept) } })

## Runs each mock schedule due by now (`MockSchedules.due`) once: it
## prompts its session, or starts one, and keeps the run.
mock_schedules_due! : Context => Try({}, _)
mock_schedules_due! = |context| {
	for kept in mock_schedules!(context.db)? {
		match MockSchedules.due(kept, now_ms!()) {
			Ok({ scheduled_for, kept: next }) => schedule_kept!(context.db, MockSchedules.ran(next, scheduled_for, now_ms!(), schedule_prompted!(context, next.schedule)?))?
			Err(NotDue) => {}
		}
	}
	Ok({})
}

## Prompts a mock schedule's session, or starts one for it, and answers
## with the session prompted, or why it couldn't.
schedule_prompted! : Context, Schedules.Schedule => Try(Try(Str, Str), _)
schedule_prompted! = |context, { prompt, target, .. }|
	match target {
		Session(session_id) =>
			match provider!(context, session_id)? {
				MockSession => {
					schedule!(context.db, session_id, |next| Mock.on_message(prompt, next))?
					Ok(Ok(session_id))
				}
				_ => Ok(Err("no session ${session_id}"))
			}
		NewSession({ place, agent, model, mode, thinking, .. }) =>
			match started!(context, Ok(Mock.provider.id), { place, agent, model, mode, thinking, prompt }, Err(Missing))? {
				Ok(Started({ session_id })) => Ok(Ok(session_id))
				Ok(Rejected(reason)) => Ok(Err(reason))
				Ok(_) => Ok(Err("the session didn't start"))
				Err({ message, .. }) => Ok(Err(message))
			}
	}

## Paseo's schedules as the cycle last listed them, none before or with
## Paseo off.
paseo_schedules! : Context => Try(List(Schedules.Schedule), _)
paseo_schedules! = |context| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT value FROM paseo_listings WHERE what = 'schedules';", params: {}, limits: Sqlite.default_query_limits })?
	kept : Try(List(Schedules.Schedule), _)
	kept = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	Ok(if (context.paseo.is_ok()) kept ?? [] else [])
}

## The runs of a schedule of Paseo's as the cycle last inspected it.
paseo_runs! : Context, Str => Try(Try(List(Schedules.Run), [NotCached]), _)
paseo_runs! = |context, schedule_id| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT value FROM paseo_listings WHERE what = :what;", params: { what: "runs ${schedule_id}" }, limits: Sqlite.default_query_limits })?
	kept : Try(List(Schedules.Run), _)
	kept = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	Ok(kept.map_err(|_| NotCached))
}

## Answers a schedules.v1 request of a schedule of Paseo's, over a
## connection of its own, and lets the next poll ask again at once. A new
## session's workspace is its directory, as Paseo starts it there.
paseo_schedules_call! : Context, PaseoDaemon, Schedules.Request => Try(Protocol.Answer(Schedules.Response), _)
paseo_schedules_call! = |context, daemon, asked| {
	request_id = "liton-schedule-${now_ms!().to_str()}"
	cwd! = |target|
		match target {
			NewSession({ place: Directory(directory), .. }) => Ok(directory)
			NewSession({ place: Workspace(workspace_id), .. }) => Ok(paseo_listed!(context.db)?.workspaces.find_first(|shown| shown.id == workspace_id).map_ok(|shown| shown.directory) ?? "")
			Session(_) => Ok("")
		}
	schedule_id = Schedules.schedule_of(asked)
	answered =
		match asked {
			ListSchedules => written!(daemon, PaseoSchedules.request("list", "", request_id), request_id, PaseoSchedules.listed).map_ok(|listed| Schedules(listed))
			Inspect(_) => written!(daemon, PaseoSchedules.request("inspect", schedule_id, request_id), request_id, |answer_text, id| PaseoSchedules.inspected(answer_text, "inspect", id)).map_ok(|found| Inspected(found))
			Create(draft) => written!(daemon, PaseoSchedules.create_request(draft, cwd!(draft.target)?, request_id), request_id, |answer_text, id| PaseoSchedules.inspected(answer_text, "create", id)).map_ok(|made| Created({ schedule_id: made.schedule.id }))
			Update({ draft, .. }) => written!(daemon, PaseoSchedules.update_request(schedule_id, draft, cwd!(draft.target)?, request_id), request_id, |answer_text, id| PaseoSchedules.took(answer_text, "update", id)).map_ok(|_| Accepted)
			Pause(_) => written!(daemon, PaseoSchedules.request("pause", schedule_id, request_id), request_id, |answer_text, id| PaseoSchedules.took(answer_text, "pause", id)).map_ok(|_| Accepted)
			Resume(_) => written!(daemon, PaseoSchedules.request("resume", schedule_id, request_id), request_id, |answer_text, id| PaseoSchedules.took(answer_text, "resume", id)).map_ok(|_| Accepted)
			RunOnce(_) => written!(daemon, PaseoSchedules.request("run-once", schedule_id, request_id), request_id, |answer_text, id| PaseoSchedules.took(answer_text, "run-once", id)).map_ok(|_| Accepted)
			Delete(_) => written!(daemon, PaseoSchedules.request("delete", schedule_id, request_id), request_id, |answer_text, id| PaseoSchedules.took(answer_text, "delete", id)).map_ok(|_| Accepted)
		}
	forget_check!(context.db, "cycle")?
	match answered {
		Ok(response) => Ok(Ok(response))
		Err(Refused(reason)) => Ok(Ok(Rejected(reason)))
		Err(err) => Ok(Err(paseo_error(err)))
	}
}

## Answers a schedules.v1 request, of the mock's schedules (see
## `MockSchedules`).
schedules_call! : Context, Try(Str, [Missing]), Schedules.Request => Try(Protocol.Answer(Schedules.Response), _)
schedules_call! = |context, provider, asked| {
	db = context.db
	kept = if (Protocol.serves(provider, Mock.provider.id)) schedules!(context)? else []
	found = kept.find_first(|listed| listed.schedule.id == Schedules.schedule_of(asked))
	# Paseo's: a schedule the mock doesn't have, or one made for Paseo's session or place.
	paseo_owns =
		match asked {
			ListSchedules => Bool.False
			Create({ target: Session(session_id), .. }) => provider == Ok(Paseo.provider.id) or provider!(context, session_id)? != MockSession
			Create({ target: NewSession({ place: Workspace(workspace_id), .. }), .. }) => provider == Ok(Paseo.provider.id) or !(mock_workspaces!(db)?.any(|shown| shown.id == workspace_id) and Protocol.serves(provider, Mock.provider.id))
			Create(_) => provider == Ok(Paseo.provider.id)
			_ => found.is_err()
		}
	match context.paseo {
		Ok(daemon) if paseo_owns and Protocol.serves(provider, Paseo.provider.id) => return paseo_schedules_call!(context, daemon, asked)
		Ok(daemon) if asked == ListSchedules and Protocol.serves(provider, Paseo.provider.id) =>
			match paseo_schedules_call!(context, daemon, ListSchedules)? {
				Ok(Schedules(listed)) => return Ok(Ok(Schedules(kept.map(|listed_kept| listed_kept.schedule).concat(listed))))
				other => return Ok(other)
			}
		_ => {}
	}
	no_schedule = Err({ code: NotFound, message: "no schedule ${Schedules.schedule_of(asked)}" })
	changed! = |change|
		match found {
			Ok(listed) =>
				match change(listed) {
					Ok(next) => {
						schedule_kept!(db, next)?
						Ok(Ok(Accepted))
					}
					Err(reason) => Ok(Ok(Rejected(reason)))
				}
			Err(_) => Ok(no_schedule)
		}
	match asked {
		ListSchedules => Ok(Ok(Schedules(kept.map(|listed| listed.schedule))))
		Inspect(_) =>
			match found {
				Ok(listed) => Ok(Ok(Inspected({ schedule: listed.schedule, runs: listed.runs })))
				Err(_) => Ok(no_schedule)
			}
		Create(draft) if Protocol.serves(provider, Mock.provider.id) and context.mock.agents => {
			schedule_id = "schedule-${now_ms!().to_str()}"
			match MockSchedules.created(schedule_id, draft, now_ms!()) {
				Ok(made) => {
					schedule_kept!(db, made)?
					Ok(Ok(Created({ schedule_id: schedule_id })))
				}
				Err(reason) => Ok(Ok(Rejected(reason)))
			}
		}
		Create(_) => Ok(Err({ code: NotFound, message: "no provider makes schedules" }))
		Update({ draft, .. }) => changed!(|listed| MockSchedules.updated(listed, draft, now_ms!()))
		Pause(_) => changed!(|listed| Ok(MockSchedules.paused(listed)))
		Resume(_) => changed!(|listed| Ok(MockSchedules.resumed(listed, now_ms!())))
		RunOnce(_) =>
			match found {
				Ok(listed) => {
					schedule_kept!(db, MockSchedules.ran(listed, now_ms!(), now_ms!(), schedule_prompted!(context, listed.schedule)?))?
					Ok(Ok(Accepted))
				}
				Err(_) => Ok(no_schedule)
			}
		Delete({ schedule_id }) =>
			if found.is_ok() {
				Sqlite.execute!({ db, query: "DELETE FROM mock_schedules WHERE id = :schedule_id;", params: { schedule_id } })?
				Ok(Ok(Accepted))
			} else {
				Ok(no_schedule)
			}
	}
}

## review.v1, which the daemon hosts itself (see `offered`).
review_provider : Manifest.Provider
review_provider = { id: "review", name: "Review", capabilities: [Capability.review_v1] }

## Answers a review.v1 request. `Send` sends the drafts to the session as
## one message, and marks them sent once its provider took it.
review_call! : Context, Review.Request => Try(Protocol.Answer(Review.Response), _)
review_call! = |context, asked| {
	key = Review.context(asked)
	refused = |problem| {
		code =
			match problem {
				NotFound(_) => NotFound
				_ => BadRequest
			}
		{ code, message: Review.refusal(problem) }
	}
	answered = |changed, response|
		match changed {
			Ok(review) => Ok(response(review))
			Err(problem) => Err(refused(problem))
		}
	stored = review_stored!(context.db, key)?
	match (asked, Review.applied(stored.review, asked)) {
		(_, Err(problem)) => Ok(Err(refused(problem)))
		(Send({ session_id, .. }), Ok(_)) =>
			match chat_call!(context, Err(Missing), SendMessage({ session_id, text: Review.message(stored.review), while_running: Err(Missing), attachments: Err(Missing) }))? {
				Err(error) => Ok(Err(error))
				Ok(Rejected(reason)) => Ok(Err({ code: Refused, message: reason }))
				Ok(_) => Ok(answered(review_changed!(context.db, key, |review| Review.applied(review, asked))?, |review| Sent({ round: review.round })))
			}
		(_, Ok(_)) => Ok(answered(review_changed!(context.db, key, |review| Review.applied(review, asked))?, |_| Accepted))
	}
}

## A context's review, its threads moved to where their lines are in the
## files as the daemon has them now (`Review.relocated`), which it stores.
reviewed! : Context, Str => Try(Review.Snapshot, _)
reviewed! = |context, key| {
	stored = review_stored!(context.db, key)?
	paths = stored.review.threads.fold([], |so_far, thread| if (so_far.contains(thread.anchor.path)) so_far else so_far.append(thread.anchor.path))
	var $texts = []
	for path in paths {
		read =
			match Focus.from_str(key) {
				Ok(focus) => update!(context, { capability: "files.v1", topic: "", after: "" }, Contents({ context: focus, path }))?.events
				Err(_) => []
			}
		$texts = match read {
			[Contents({ read: Text({ text: now, truncated: Bool.False, .. }), .. })] => $texts.append((path, now))
			_ => $texts
		}
	}
	texts = $texts
	relocated = |review| texts.fold(review, |so_far, (path, now)| Review.relocated(so_far, path, now))
	if (relocated(stored.review) == stored.review) Ok(stored.review) else Ok(review_changed!(context.db, key, |review| Ok(relocated(review)))? ?? stored.review)
}

## A context's review as stored, and its JSON, "" before it has one.
review_stored! : Sqlite.Db, Str => Try({ value : Str, review : Review.Snapshot }, _)
review_stored! = |db, key| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT value FROM reviews WHERE context = :context;", params: { context: key }, limits: Sqlite.default_query_limits })?
	value = rows.first().map_ok(|row| row.value) ?? ""
	decoded : Try(Review.Snapshot, _)
	decoded = Json.parse(value)
	Ok({ value, review: decoded ?? Review.empty })
}

## Changes a context's review and stores it, unless another was stored since
## it was read: then it changes that one.
review_changed! : Sqlite.Db, Str, (Review.Snapshot -> Try(Review.Snapshot, problem)) => Try(Try(Review.Snapshot, problem), _)
review_changed! = |db, key, change| {
	stored = review_stored!(db, key)?
	match change(stored.review) {
		Err(problem) => Ok(Err(problem))
		Ok(changed) => {
			swapped : List({ context : Str })
			swapped = Sqlite.query_many!({ db, query: "INSERT INTO reviews (context, value) VALUES (:context, :value) ON CONFLICT (context) DO UPDATE SET value = excluded.value WHERE reviews.value = :stored RETURNING context;", params: { context: key, value: Json.to_str(changed), stored: stored.value }, limits: Sqlite.default_query_limits })?
			if (swapped.is_empty()) review_changed!(db, key, change) else Ok(Ok(changed))
		}
	}
}

## The answer for a session no provider has.
no_session : Str -> Protocol.Answer(a)
no_session = |session_id| Err({ code: NotFound, message: "no session ${session_id}" })

## The enabled provider a session belongs to, or `NoSession` when the call
## names another.
routed_provider! : Context, Try(Str, [Missing]), Str => Try([MockSession, PaseoSession(PaseoDaemon), NoSession], _)
routed_provider! = |context, provider, session_id| {
	found = provider!(context, session_id)?
	owner = match found {
		MockSession => Mock.provider.id
		PaseoSession(_) => Paseo.provider.id
		NoSession => ""
	}
	Ok(if (Protocol.serves(provider, owner)) found else NoSession)
}

## What a provider has of a context's workspace for what is asked, `Unknown`
## when the workspace can't be read.
git_found! : Context, Focus.Id, WorkspaceGit.Asked => Try(Try(WorkspaceGit.Found, [Unknown]), _)
git_found! = |context, focus, poll|
	match located!(context, focus)? {
		MockWorkspace(workspace_id) => Ok(Ok(Mock.git(workspace_id, poll.scope, poll.file)))
		PaseoDirectory(directory) =>
			match paseo_git!(context, directory, poll) {
				Ok(Ok(found)) => Ok(Ok(found))
				Ok(Err(NothingCached)) => Ok(Err(Unknown))
				Err(err) => {
					logged!("Paseo: answering a git poll of ${directory} failed: ${Str.inspect(err)}")
					Ok(Err(Unknown))
				}
			}
		Nowhere => Ok(Err(Unknown))
	}

## Where a context's workspace is: a mock workspace, or a Paseo directory. A
## session's is the one it works in; a room or a ticket has none.
located! : Context, Focus.Id => Try([MockWorkspace(Str), PaseoDirectory(Str), Nowhere], _)
located! = |context, focus|
	match focus {
		Session(session_id) =>
			match provider!(context, session_id)? {
				MockSession => Ok(mock_workspaces!(context.db)?.find_first(|shown| shown.session_ids.contains(session_id)).map_ok(|shown| MockWorkspace(shown.id)) ?? Nowhere)
				PaseoSession(_) => {
					rows : List({ directory : Str })
					rows = Sqlite.query_many!({ db: context.db, query: "SELECT directory FROM sessions WHERE id = :session_id;", params: { session_id }, limits: Sqlite.default_query_limits })?
					Ok(rows.first().map_ok(|row| paseo_directory(row.directory)) ?? Nowhere)
				}
				NoSession => Ok(Nowhere)
			}
		Workspace(workspace_id) =>
			if context.mock.agents and mock_workspaces!(context.db)?.any(|shown| shown.id == workspace_id) {
				Ok(MockWorkspace(workspace_id))
			} else if context.paseo.is_ok() {
				Ok(paseo_listed!(context.db)?.workspaces.find_first(|shown| shown.id == workspace_id).map_ok(|shown| paseo_directory(shown.directory)) ?? Nowhere)
			} else {
				Ok(Nowhere)
			}
		Room(_) | Ticket(_) => Ok(Nowhere)
	}

## A directory Paseo can tell the git of. A remote agent's, such as a
## sandboxed one's, is "/", which Paseo has nothing to tell of.
paseo_directory : Str -> [PaseoDirectory(Str), Nowhere]
paseo_directory = |directory| if (directory == "" or directory == "/") Nowhere else PaseoDirectory(directory)

## A Paseo directory's workspace, from what the git cache holds of it once
## the cycle asked Paseo what is due.
paseo_git! : Context, Str, WorkspaceGit.Asked => Try(Try(WorkspaceGit.Found, [NothingCached]), _)
paseo_git! = |context, directory, poll| {
	db = context.db
	git_wanted!(db, directory, poll)?
	selected = selected_commit_file(poll)
	paseo_cycle!(context)?
	known : Try({ workspace : WorkspaceGit.Workspace, status : [Status(WorkspaceGit.Status), NoStatus] }, _)
	known = Json.parse(cached!(db, directory, "workspace")?.map_ok(|row| row.value) ?? "")
	commits : Try(List(WorkspaceGit.Commit), _)
	commits = Json.parse(cached!(db, directory, "commits")?.map_ok(|row| row.value) ?? "")
	selected_hunks : Try(List(WorkspaceGit.Hunk), _)
	selected_hunks =
		match selected {
			Ok({ what, .. }) => Json.parse(cached!(db, directory, what)?.map_ok(|row| row.value) ?? "")
			Err(NoFile) => Ok([])
		}
	scope_diff =
		match poll.scope {
			Uncommitted => cached!(db, directory, "uncommitted")?
			AgainstBase => cached!(db, directory, "base")?
			Commit(_) => Err(NothingCached)
		}
	cached_diff : Try(List(WorkspaceGit.FileDiff), _)
	cached_diff = Json.parse(scope_diff.map_ok(|row| row.value) ?? "")
	diff =
		match poll.scope {
			Commit(sha) => ((commits ?? []).find_first(|commit| commit.sha == sha).map_ok(|commit| commit.files) ?? []).map(|file| { file, hunks: if (poll.file == Selected(file.path)) selected_hunks ?? [] else [] })
			_ => cached_diff ?? []
		}
	fingerprint =
		match (poll.scope, scope_diff) {
			(Commit(_), _) => WorkspaceGit.fingerprint(poll.scope, diff)
			(_, Ok(row)) => row.fingerprint
			(_, Err(NothingCached)) => WorkspaceGit.fingerprint(poll.scope, [])
		}
	Ok(known.map_ok(|{ workspace, status }| { workspace, status, fingerprint, diff, commits: commits ?? [] }).map_err(|_| NothingCached))
}

## Notes that a poll watches a Paseo directory's workspace, the poll's scope
## and, of a commit, the selected file not cached yet.
git_wanted! : Sqlite.Db, Str, WorkspaceGit.Asked => Try({}, _)
git_wanted! = |db, directory, poll| {
	wanted!(db, "workspace", directory)?
	match (poll.scope, selected_commit_file(poll)) {
		(Uncommitted, _) => wanted!(db, "uncommitted", directory)
		(AgainstBase, _) => wanted!(db, "base", directory)
		(_, Ok({ sha, path, what })) => if (cached!(db, directory, what)?.is_err()) wanted!(db, "commit_file", Json.to_str({ directory, sha, path })) else Ok({})
		_ => Ok({})
	}
}

## The file a poll of a commit selects, and what the git cache holds it as.
selected_commit_file : WorkspaceGit.Asked -> Try({ sha : Str, path : Str, what : Str }, [NoFile])
selected_commit_file = |poll|
	match (poll.scope, poll.file) {
		(Commit(sha), Selected(path)) => Ok({ sha, path, what: "commit ${sha} ${path}" })
		_ => Err(NoFile)
	}

## Notes that a poll watches a topic: a provider's subject, or what a
## transformer offering it uses, as a client's poll of those would, and the
## newest Paseo sessions' timelines, which it may follow (see `newest_timelines`).
watched! : Context, Manifest.Offered, Transformer.Topic => Try({}, _)
watched! = |context, manifest, { capability, topic }|
	match transformer_of(context, manifest, capability) {
		Ok(part) => {
			for used in part.uses {
				watched!(context, manifest, used)?
			}
			if (context.paseo.is_ok()) wanted!(context.db, "newest", "") else Ok({})
		}
		Err(_) =>
			match Protocol.subject(manifest, { capability, topic, after: "" }) {
				Ok(subject) => interested!(context, subject)
				Err(_) => Ok({})
			}
	}

## A topic's update: from the transformer that offers it, or of its subject.
topic_update! : Context, Manifest.Offered, Protocol.Wanted => Try(Protocol.Update, _)
topic_update! = |context, manifest, wanted|
	match transformer_of(context, manifest, wanted.capability) {
		Ok(part) => Ok(Transformer.update(derived!(context, manifest, part)?.topics, wanted))
		Err(_) =>
			match Protocol.subject(manifest, wanted) {
				Ok(subject) => update!(context, wanted, subject)
				Err(error) => Ok(Protocol.failed(wanted, error))
			}
	}

## A transformer's inputs: the events the daemon has of the topics it uses,
## then of those they lead it to follow, read from what the daemon keeps.
inputs! : Context, Manifest.Offered, Transformer.Part => Try(List(Transformer.Input), _)
inputs! = |context, manifest, part| {
	read! = |topics| topics.map_try(|{ capability, topic }| Ok({ capability, topic, events: topic_update!(context, manifest, { capability, topic, after: "" })?.events }))
	used = read!(part.uses)?
	Ok(used.concat(read!((part.follows)(used))?))
}

## What a transformer derives now, its state stored when that changed.
derived! : Context, Manifest.Offered, Transformer.Part => Try({ state : Str, topics : List(Transformer.Derived) }, _)
derived! = |context, manifest, part| {
	inputs = inputs!(context, manifest, part)?
	stored = transformer_state!(context.db, state_key(context, part))?
	derived = (part.derive)(inputs, stored, now_ms!())
	_ = state_swapped!(context.db, state_key(context, part), stored, derived.state)?
	Ok(derived)
}

## Answers a call to a transformer's capability, storing the state it leaves,
## or asking it again when a request stored another since its state was read.
transformer_call! : Context, Manifest.Offered, Transformer.Part, Str => Try(Str, _)
transformer_call! = |context, manifest, part, body| {
	inputs = inputs!(context, manifest, part)?
	transformer_answered!(context, part, inputs, body)
}

# A function of its own, not a closure in `transformer_call!` that calls
# itself: built with --opt=dev on nightly-2026-11-15-f25da45, that closure
# crashed the daemon with SIGILL on about half of attention.v1's calls. Not
# reported upstream yet (roc-issues roc/BUG-040); keep this until a Roc
# nightly that fixes it is pinned.

## What a transformer answers a call with, given its inputs, asking it again
## when a request stored another state since its state was read.
transformer_answered! : Context, Transformer.Part, List(Transformer.Input), Str => Try(Str, _)
transformer_answered! = |context, part, inputs, body| {
	stored = transformer_state!(context.db, state_key(context, part))?
	called = (part.call)(inputs, stored, body, now_ms!())
	if (state_swapped!(context.db, state_key(context, part), stored, called.state)?) Ok(called.answer) else transformer_answered!(context, part, inputs, body)
}

## Whether the offered transformers that guard `capability` let a call of
## it, `body`, through, or why the first that refuses it does.
guarded! : Context, Manifest.Offered, Str, Str => Try(Try({}, Str), _)
guarded! = |context, manifest, capability, body| {
	guarding = context.transformers.keep_if(|part| part.guards.contains(capability) and manifest.transformers.any(|offered_part| offered_part.id == part.id))
	for part in guarding {
		match (part.guard)(inputs!(context, manifest, part)?, transformer_state!(context.db, state_key(context, part))?, body) {
			Err(why) => return Ok(Err(why))
			Ok({}) => {}
		}
	}
	Ok(Ok({}))
}

## What a transformer's state is stored under: its id and the person's
## asking, so each person's settles, snoozes and marks seen are their own.
state_key : Context, Transformer.Part -> Str
state_key = |{ person, .. }, part| "${part.id}/${person}"

## A transformer's state as last stored, "" before.
transformer_state! : Sqlite.Db, Str => Try(Str, _)
transformer_state! = |db, transformer| {
	rows : List({ state : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT state FROM transformer_states WHERE transformer = :transformer;", params: { transformer }, limits: Sqlite.default_query_limits })?
	Ok(rows.first().map_ok(|row| row.state) ?? "")
}

## Stores a transformer's state unless another was stored since `stored` was
## read, and says whether it did.
state_swapped! : Sqlite.Db, Str, Str, Str => Try(Bool, _)
state_swapped! = |db, transformer, stored, state|
	if state == stored {
		Ok(Bool.True)
	} else {
		swapped : List({ transformer : Str })
		swapped = Sqlite.query_many!({ db, query: "INSERT INTO transformer_states (transformer, state) VALUES (:transformer, :state) ON CONFLICT (transformer) DO UPDATE SET state = excluded.state WHERE transformer_states.state = :stored RETURNING transformer;", params: { transformer, state, stored }, limits: Sqlite.default_query_limits })?
		Ok(!swapped.is_empty())
	}

## The usage reports of the mock's accounts, whose windows fill with the
## messages sent to its sessions, then of Paseo's as the cycle last fetched
## them (none before).
usage_reports! : Context => Try(List(Usage.Report), _)
usage_reports! = |context| {
	mock =
		if context.mock.agents {
			asked : List({ agent : Str, asked : I64 })
			asked = Sqlite.query_many!({ db: context.db, query: "SELECT sessions.agent AS agent, count(*) AS asked FROM entries JOIN sessions ON sessions.id = entries.session_id WHERE sessions.provider = 'mock' AND entries.event LIKE '{\"UserMessage\"%' AND entries.visible_at <= :now GROUP BY sessions.agent;", params: { now: now_ms!() }, limits: Sqlite.default_query_limits })?
			Mock.usage_reports(asked.map(|row| { agent: row.agent, asked: row.asked.to_u64_wrap() }), now_ms!())
		} else {
			[]
		}
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT value FROM paseo_listings WHERE what = 'usage';", params: {}, limits: Sqlite.default_query_limits })?
	paseo : Try(List(Usage.Report), _)
	paseo = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	# A window past the reset time its report told has reset since.
	Ok(Usage.reset_by(mock.concat(if (context.paseo.is_ok()) paseo ?? [] else []), now_ms!()))
}

## How often, at most, the daemon asks Paseo for its usage reports while a
## poll follows them: Paseo asks each account's provider in turn.
usage_interval_ms : I64
usage_interval_ms = 60_000

## Asks Paseo for its accounts' usage reports, if it tells them, `fresh`
## from each provider or as Paseo kept them, and keeps them; what it last
## told is kept when asking fails.
usage_fetched! : Sqlite.Db, Tcp.Connection, Paseo.Features, Bool => Try({}, _)
usage_fetched! = |db, connection, features, fresh| {
	request_id = "liton-usage-${now_ms!().to_str()}"
	match PaseoUsage.request(features, request_id, fresh) {
		Err(NoUsage) => Ok({})
		Ok(request) => {
			connection.write!(WebSocket.text(request, websocket_mask)).map_err(|err| ConnectionLost(Str.inspect(err)))?
			reports = usage_read!(connection, request_id, [])?
			Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES ('usage', :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { value: Json.to_str(reports) } })
		}
	}
}

## The reports Paseo sends for `request_id` after `so_far`, until it says
## they all came.
usage_read! : Tcp.Connection, Str, List(Usage.Report) => Try(List(Usage.Report), _)
usage_read! = |connection, request_id, so_far| {
	received = message!(connection, []).map_err(|err| ConnectionLost(Str.inspect(err)))?
	match PaseoUsage.answer(Paseo.provider.id, received, request_id) {
		Reported(report) => usage_read!(connection, request_id, so_far.append(report))
		Listed(reports) => Ok(reports)
		Done => Ok(so_far)
		Failed(why) => Err(UsageFailed(why))
		Other => usage_read!(connection, request_id, so_far)
	}
}

## Every enabled provider's projects and workspaces, each workspace with its
## sessions and as urgent as the most urgent of them. Paseo's come from what
## the cycle last listed, its agents placed by the workspace each works in.
workspaces! : Context => Try(Workspaces.Listed, _)
workspaces! = |context| {
	db = context.db
	if context.paseo.is_ok() {
		wanted!(db, "workspace_list", "")?
	}
	sessions = sessions!(context)?
	from_mock = if (context.mock.agents) { projects: mock_projects!(db)?, workspaces: mock_workspaces!(db)? } else { projects: [], workspaces: [] }
	from_paseo = if (context.paseo.is_ok()) paseo_listed!(db)? else { projects: [], workspaces: [] }
	placed : List({ id : Str, workspace_id : Str })
	placed = Sqlite.query_many!({ db, query: "SELECT id, workspace_id FROM sessions WHERE provider = 'paseo' ORDER BY position;", params: {}, limits: Sqlite.default_query_limits })?
	paseo_workspaces = from_paseo.workspaces.map(|shown| { ..shown, session_ids: placed.keep_if(|row| row.workspace_id == shown.id).map(|row| row.id) })
	# A remote's workspaces come with the state it counted.
	from_remotes = merged_events!(context, WorkspaceList)?.fold(
		{ projects: [], workspaces: [] },
		|so_far, event| match event {
			Listed(listed) => { projects: so_far.projects.concat(listed.projects), workspaces: so_far.workspaces.concat(listed.workspaces) }
			_ => so_far
		},
	)
	Ok({ projects: from_mock.projects.concat(from_paseo.projects).concat(from_remotes.projects), workspaces: from_mock.workspaces.concat(paseo_workspaces).map(|shown| { ..shown, state: Workspaces.state(sessions, shown.session_ids) }).concat(from_remotes.workspaces) })
}

## The mock provider's workspaces as changed, then those made since, each
## listing the sessions started in it too, without those archived. An
## archived workspace is kept as "".
mock_workspaces! : Sqlite.Db => Try(List(Workspaces.Workspace), _)
mock_workspaces! = |db| {
	made : List({ id : Str, value : Str })
	made = Sqlite.query_many!({ db, query: "SELECT id, value FROM mock_workspaces ORDER BY rowid;", params: {}, limits: Sqlite.default_query_limits })?
	archived : List({ id : Str })
	archived = Sqlite.query_many!({ db, query: "SELECT id FROM sessions WHERE provider = 'mock' AND archived > 0;", params: {}, limits: Sqlite.default_query_limits })?
	started : List({ id : Str, workspace_id : Str })
	started = Sqlite.query_many!({ db, query: "SELECT id, workspace_id FROM sessions WHERE provider = 'mock' AND workspace_id != '' AND archived = 0 ORDER BY position;", params: {}, limits: Sqlite.default_query_limits })?
	stored = made.map(
		|row| {
			workspace : Try(Workspaces.Workspace, _)
			workspace = Json.parse(row.value)
			{ id: row.id, workspace: workspace.map_err(|_| Archived) }
		},
	)
	gone = archived.map(|row| row.id)
	Ok(Mock.with_changes(stored).map(|shown| { ..shown, session_ids: shown.session_ids.concat(started.keep_if(|row| row.workspace_id == shown.id and !shown.session_ids.contains(row.id)).map(|row| row.id)).drop_if(|id| gone.contains(id)) }))
}

## The mock provider's projects, each by the name it was given, if any.
mock_projects! : Sqlite.Db => Try(List(Workspaces.Project), _)
mock_projects! = |db| {
	named : List({ id : Str, name : Str })
	named = Sqlite.query_many!({ db, query: "SELECT id, name FROM mock_projects;", params: {}, limits: Sqlite.default_query_limits })?
	Ok(Mock.projects.map(|project| { ..project, name: named.find_first(|row| row.id == project.id and row.name != "").map_ok(|row| row.name) ?? project.name }))
}

## Paseo's projects and workspaces as the cycle last listed them, none before.
paseo_listed! : Sqlite.Db => Try(Workspaces.Listed, _)
paseo_listed! = |db| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT value FROM paseo_listings WHERE what = 'workspaces';", params: {}, limits: Sqlite.default_query_limits })?
	listed : Try(Workspaces.Listed, _)
	listed = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	Ok(listed ?? { projects: [], workspaces: [] })
}

## The time, in ms since the epoch.
now_ms! : () => I64
now_ms! = || (UnixTime.now!().nanos_since_epoch() // 1_000_000).to_i64_wrap()

## Creates the tables the daemon keeps, where they aren't yet.
create_tables! : Sqlite.Db => Try({}, _)
create_tables! = |db| {
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS sessions (id TEXT PRIMARY KEY, agent TEXT NOT NULL, title TEXT NOT NULL, position INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS entries (session_id TEXT NOT NULL, sequence INTEGER NOT NULL, visible_at INTEGER NOT NULL, event TEXT NOT NULL, PRIMARY KEY (session_id, sequence));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS paseo_states (session_id TEXT PRIMARY KEY, state TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS attachments (id TEXT PRIMARY KEY, session_id TEXT NOT NULL, message_id TEXT NOT NULL, position INTEGER NOT NULL, name TEXT NOT NULL, mime_type TEXT NOT NULL, bytes BLOB NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE INDEX IF NOT EXISTS attachments_by_session ON attachments (session_id);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS paseo_checks (what TEXT PRIMARY KEY, checked_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS connection_sign_ins (state TEXT PRIMARY KEY, provider TEXT NOT NULL, name TEXT NOT NULL, directory TEXT NOT NULL, redirect_uri TEXT NOT NULL, started_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS transformer_states (transformer TEXT PRIMARY KEY, state TEXT NOT NULL);", params: {} })?
	# Settles and snoozes kept before transformers came are attention's state.
	asides : List({ name : Str })
	asides = Sqlite.query_many!({ db, query: "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'attention_asides';", params: {}, limits: Sqlite.default_query_limits })?
	if !asides.is_empty() {
		Sqlite.execute!({ db, query: "INSERT OR IGNORE INTO transformer_states (transformer, state) SELECT 'attention', json_group_array(json_object('session_id', session_id, 'signature', signature, 'snoozed_until', snoozed_until)) FROM attention_asides;", params: {} })?
		Sqlite.execute!({ db, query: "DROP TABLE attention_asides;", params: {} })?
	}
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS paseo_interests (kind TEXT NOT NULL, subject TEXT NOT NULL, wanted_at INTEGER NOT NULL, PRIMARY KEY (kind, subject));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS remote_pending (remote TEXT NOT NULL, capability TEXT NOT NULL, topic TEXT NOT NULL, PRIMARY KEY (remote, capability, topic));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS paseo_pending (kind TEXT NOT NULL, subject TEXT NOT NULL, since INTEGER NOT NULL, PRIMARY KEY (kind, subject));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS git_cache (directory TEXT NOT NULL, what TEXT NOT NULL, status TEXT NOT NULL, fingerprint TEXT NOT NULL, fetched_at INTEGER NOT NULL, value TEXT NOT NULL, PRIMARY KEY (directory, what));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS paseo_listings (what TEXT PRIMARY KEY, value TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS paseo_history (id TEXT PRIMARY KEY, listed TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS mock_workspaces (id TEXT PRIMARY KEY, value TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS mock_projects (id TEXT PRIMARY KEY, name TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS reviews (context TEXT PRIMARY KEY, value TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_events (room_id TEXT NOT NULL, sequence INTEGER NOT NULL, visible_at INTEGER NOT NULL, event TEXT NOT NULL, PRIMARY KEY (room_id, sequence));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_joins (room_id TEXT PRIMARY KEY, joined INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS mock_tickets (id TEXT PRIMARY KEY, value TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS mock_schedules (id TEXT PRIMARY KEY, position INTEGER NOT NULL, value TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS ticket_links (session_id TEXT PRIMARY KEY, ticket_id TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS ticket_triage (ticket_id TEXT PRIMARY KEY, linked_seq INTEGER NOT NULL, told TEXT NOT NULL DEFAULT '');", params: {} })?
	# The workspaces.v1 project each remote's ticket source is worked in here.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS remote_ticket_repos (source TEXT PRIMARY KEY, repo TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS ticket_projects (id TEXT PRIMARY KEY, name TEXT NOT NULL, prefix TEXT NOT NULL UNIQUE, created_by TEXT NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS tickets (seq INTEGER PRIMARY KEY AUTOINCREMENT, project_id TEXT NOT NULL, number INTEGER NOT NULL, title TEXT NOT NULL, body TEXT NOT NULL, status TEXT NOT NULL, labels TEXT NOT NULL, assignees TEXT NOT NULL, created_by TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, UNIQUE (project_id, number));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS ticket_flow (ticket_seq INTEGER NOT NULL, session_id TEXT NOT NULL, seen_at INTEGER NOT NULL, was_ahead INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (ticket_seq, session_id));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS ticket_comments (seq INTEGER PRIMARY KEY AUTOINCREMENT, ticket_seq INTEGER NOT NULL, author TEXT NOT NULL, body TEXT NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS ticket_images (id TEXT PRIMARY KEY, project_id TEXT NOT NULL, name TEXT NOT NULL, mime_type TEXT NOT NULL, data BLOB NOT NULL, created_by TEXT NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS file_cache (directory TEXT NOT NULL, what TEXT NOT NULL, fetched_at INTEGER NOT NULL, value TEXT NOT NULL, PRIMARY KEY (directory, what));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS remotes (name TEXT PRIMARY KEY, manifest TEXT NOT NULL DEFAULT '', manifest_at INTEGER NOT NULL DEFAULT 0, checked_at INTEGER NOT NULL DEFAULT 0, failures INTEGER NOT NULL DEFAULT 0);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS remote_topics (remote TEXT NOT NULL, capability TEXT NOT NULL, topic TEXT NOT NULL, wanted_at INTEGER NOT NULL, cursor TEXT NOT NULL DEFAULT '', event TEXT NOT NULL DEFAULT '', error TEXT NOT NULL DEFAULT '', PRIMARY KEY (remote, capability, topic));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS voice_chunks (utterance_id TEXT NOT NULL, seq INTEGER NOT NULL, pcm BLOB NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (utterance_id, seq));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS voice_transcripts (utterance_id TEXT PRIMARY KEY, text TEXT NOT NULL, at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS summaries (session_id TEXT PRIMARY KEY, value TEXT NOT NULL DEFAULT '', through INTEGER NOT NULL DEFAULT 0, agent_id TEXT NOT NULL DEFAULT '', asking_through INTEGER NOT NULL DEFAULT 0, asking_at TEXT NOT NULL DEFAULT '', asked_at INTEGER NOT NULL DEFAULT 0);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS devices (id TEXT PRIMARY KEY, name TEXT NOT NULL, token_hash TEXT NOT NULL, created_at INTEGER NOT NULL, seen_at INTEGER NOT NULL, person_id TEXT NOT NULL, passkey_id TEXT NOT NULL DEFAULT '', expires_at INTEGER NOT NULL DEFAULT 0);", params: {} })?
	# The passkeys people sign in with, each by its credential id, the site
	# it is for and its public key, and the challenges a passkey answers,
	# each used once within 5 minutes.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS passkeys (id TEXT PRIMARY KEY, person_id TEXT NOT NULL, rp_id TEXT NOT NULL, alg INTEGER NOT NULL, public_key BLOB NOT NULL, sign_count INTEGER NOT NULL, backed_up INTEGER NOT NULL, name TEXT NOT NULL, created_at INTEGER NOT NULL, used_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS challenges (id TEXT PRIMARY KEY, challenge TEXT NOT NULL UNIQUE, purpose TEXT NOT NULL, person_id TEXT NOT NULL DEFAULT '', grant TEXT NOT NULL DEFAULT '', expires_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS pairing_codes (code TEXT PRIMARY KEY, expires_at INTEGER NOT NULL, person_id TEXT NOT NULL DEFAULT '');", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS pairing_attempts (at INTEGER NOT NULL);", params: {} })?
	# The invites not used yet, each kept by its secret's SHA-256.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS invites (id TEXT PRIMARY KEY, secret_hash TEXT NOT NULL UNIQUE, name TEXT NOT NULL, role TEXT NOT NULL, rooms TEXT NOT NULL, expires_at INTEGER NOT NULL, agent INTEGER NOT NULL DEFAULT 0, person_id TEXT NOT NULL DEFAULT '');", params: {} })?
	# The people of the box, humans and agents, its owner one of them: what
	# they can do is their role's, `operator` or one the setup declares, and
	# a person removed keeps a row with no role, which old messages name.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS persons (id TEXT PRIMARY KEY, name TEXT NOT NULL, role TEXT NOT NULL, agent INTEGER NOT NULL DEFAULT 0, owner INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE UNIQUE INDEX IF NOT EXISTS persons_one_owner ON persons (owner) WHERE owner = 1;", params: {} })?
	# The agents the daemon answers as in their rooms, each a person, and
	# what each answers with (people.v1's `AddAgent`).
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_agents (person_id TEXT PRIMARY KEY, workspace TEXT NOT NULL, agent TEXT NOT NULL, model TEXT NOT NULL, instructions TEXT NOT NULL, approver TEXT NOT NULL, paused INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL);", params: {} })?
	# The replies of agents held for a person to approve before their rooms
	# see them.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS held_replies (id TEXT PRIMARY KEY, person_id TEXT NOT NULL, room_id TEXT NOT NULL, root TEXT NOT NULL, session_id TEXT NOT NULL, text TEXT NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	# The session behind each thread an agent was mentioned in: when it was
	# last told what was said there (a message's created_at), whether it
	# answers, the entry of its timeline its answer is read after, since when
	# it works on its turn and the steps it showed (`progress_shown!`), and
	# whether its last turn was stopped (`agent_stopped!`).
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS agent_threads (person_id TEXT NOT NULL, room_id TEXT NOT NULL, root TEXT NOT NULL, session_id TEXT NOT NULL, told_at INTEGER NOT NULL, answering INTEGER NOT NULL DEFAULT 1, read_through INTEGER NOT NULL DEFAULT 0, created_at INTEGER NOT NULL, PRIMARY KEY (person_id, room_id, root));", params: {} })?
	# The threads whose agent couldn't reach its agent service, told again
	# once at `due_at`, 0 once it was.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS agent_retries (person_id TEXT NOT NULL, room_id TEXT NOT NULL, root TEXT NOT NULL, due_at INTEGER NOT NULL, PRIMARY KEY (person_id, room_id, root));", params: {} })?
	# The rooms, their members, and what is said in them: a room's id is its
	# name's, a reply has its thread's root and its parent, and each change
	# a room's messages topic shows is an entry, with the thread it is in.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS rooms (id TEXT PRIMARY KEY, name TEXT NOT NULL, about TEXT NOT NULL, kind TEXT NOT NULL, private INTEGER NOT NULL, open INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0, created_by TEXT NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS members (room_id TEXT NOT NULL, person_id TEXT NOT NULL, admin INTEGER NOT NULL DEFAULT 0, added_by TEXT NOT NULL, added_at INTEGER NOT NULL, PRIMARY KEY (room_id, person_id));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS messages (id TEXT PRIMARY KEY, room_id TEXT NOT NULL, author TEXT NOT NULL, text TEXT NOT NULL, root TEXT NOT NULL DEFAULT '', parent TEXT NOT NULL DEFAULT '', created_at INTEGER NOT NULL, edited_at INTEGER NOT NULL DEFAULT 0, deleted_at INTEGER NOT NULL DEFAULT 0);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE INDEX IF NOT EXISTS messages_by_root ON messages (room_id, root);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS mentions (message_id TEXT NOT NULL, person_id TEXT NOT NULL, PRIMARY KEY (message_id, person_id));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS reactions (message_id TEXT NOT NULL, person_id TEXT NOT NULL, emoji TEXT NOT NULL, created_at INTEGER NOT NULL, PRIMARY KEY (message_id, person_id, emoji));", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_entries (seq INTEGER PRIMARY KEY AUTOINCREMENT, room_id TEXT NOT NULL, thread TEXT NOT NULL, event TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE INDEX IF NOT EXISTS room_entries_by_thread ON room_entries (room_id, thread, seq);", params: {} })?
	# What each person last saw of a room's top level ('') and of each
	# thread, by its latest message's rowid then (`kept_update!`). A box
	# that kept none yet has its people's rooms seen as they are now, so
	# what they read before isn't unread.
	marks_kept : List({ name : Str })
	marks_kept = Sqlite.query_many!({ db, query: "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'room_reads';", params: {}, limits: Sqlite.default_query_limits })?
	unmarked = marks_kept.is_empty()
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_reads (person_id TEXT NOT NULL, room_id TEXT NOT NULL, root TEXT NOT NULL, read_through INTEGER NOT NULL, PRIMARY KEY (person_id, room_id, root));", params: {} })?
	if unmarked {
		Sqlite.execute!({ db, query: "INSERT INTO room_reads (person_id, room_id, root, read_through) SELECT members.person_id, members.room_id, places.root, places.last FROM members JOIN (SELECT room_id, root, max(rowid) AS last FROM messages GROUP BY room_id, root) AS places ON places.room_id = members.room_id;", params: {} })?
	}
	# The files messages carry, each a message's once posted, and until then
	# (`message_id` '') its author's next message's in the thread of `root`.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_files (id TEXT PRIMARY KEY, room_id TEXT NOT NULL, root TEXT NOT NULL, author TEXT NOT NULL, message_id TEXT NOT NULL DEFAULT '', position INTEGER NOT NULL, name TEXT NOT NULL, mime_type TEXT NOT NULL, size INTEGER NOT NULL, bytes BLOB NOT NULL, created_at INTEGER NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE INDEX IF NOT EXISTS room_files_by_message ON room_files (room_id, author, root, message_id);", params: {} })?
	# The thread a room agent's session answers in, by the device its token
	# is of (`session_granted!`), which its files go to (`file_attached!`).
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS session_threads (device_id TEXT PRIMARY KEY, room_id TEXT NOT NULL, root TEXT NOT NULL);", params: {} })?
	# The notes of each room its members and agents keep (rooms.v1's
	# `SaveNote`), each by whom last wrote it, and the thread it was saved
	# in, '' for none, which every new session of the room's agents is given.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS room_notes (id TEXT PRIMARY KEY, room_id TEXT NOT NULL, author TEXT NOT NULL, text TEXT NOT NULL, root TEXT NOT NULL, created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL);", params: {} })?
	# Who changed the people, their devices, the invites, the rooms and their
	# members, and how, the latest last.
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS audit (seq INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, person_id TEXT NOT NULL, device_id TEXT NOT NULL, action TEXT NOT NULL, subject TEXT NOT NULL, detail TEXT NOT NULL);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS hosts (name TEXT PRIMARY KEY, kind TEXT NOT NULL, target TEXT NOT NULL, label TEXT NOT NULL DEFAULT '', secret TEXT NOT NULL DEFAULT '', enabled INTEGER NOT NULL DEFAULT 1, origin TEXT NOT NULL, position INTEGER NOT NULL, status TEXT NOT NULL DEFAULT '', version TEXT NOT NULL DEFAULT '', online_at INTEGER NOT NULL DEFAULT 0);", params: {} })?
	Sqlite.execute!({ db, query: "CREATE TABLE IF NOT EXISTS voice_status (engine TEXT PRIMARY KEY, status TEXT NOT NULL, checked_at INTEGER NOT NULL);", params: {} })?
	# Sessions stored before Paseo came are all the mock provider's, and
	# Paseo's stored before git, workspaces or the WebSocket listing came have
	# no directory, workspace or listing until listed again. Devices, pairing
	# codes and invites kept before people came are the owner's
	# (`owner_made!`), and their devices' sessions don't expire. Ticket
	# projects made before repos came name none, and tickets whose status was
	# set before who set it was kept, by no one, at 0, and before fixes were
	# kept, fixed in no commit; remote topics kept before
	# their answers were timed are due; agents' threads kept before they showed
	# their steps or were stopped show none and weren't, and messages from
	# before agents' failures were marked are none.
	added = [("sessions", "provider", "TEXT NOT NULL DEFAULT 'mock'"), ("sessions", "directory", "TEXT NOT NULL DEFAULT ''"), ("sessions", "workspace_id", "TEXT NOT NULL DEFAULT ''"), ("sessions", "listed", "TEXT NOT NULL DEFAULT ''"), ("sessions", "archived", "INTEGER NOT NULL DEFAULT 0"), ("sessions", "model", "TEXT NOT NULL DEFAULT ''"), ("sessions", "mode", "TEXT NOT NULL DEFAULT ''"), ("sessions", "thinking", "TEXT NOT NULL DEFAULT ''"), ("devices", "person_id", "TEXT NOT NULL DEFAULT ''"), ("devices", "passkey_id", "TEXT NOT NULL DEFAULT ''"), ("devices", "expires_at", "INTEGER NOT NULL DEFAULT 0"), ("pairing_codes", "person_id", "TEXT NOT NULL DEFAULT ''"), ("invites", "agent", "INTEGER NOT NULL DEFAULT 0"), ("invites", "person_id", "TEXT NOT NULL DEFAULT ''"), ("ticket_projects", "repo", "TEXT NOT NULL DEFAULT ''"), ("tickets", "status_by", "TEXT NOT NULL DEFAULT ''"), ("tickets", "status_at", "INTEGER NOT NULL DEFAULT 0"), ("tickets", "fixed_in", "TEXT NOT NULL DEFAULT ''"), ("remote_topics", "answered_at", "INTEGER NOT NULL DEFAULT 0"), ("agent_threads", "working_since", "INTEGER NOT NULL DEFAULT 0"), ("agent_threads", "steps", "TEXT NOT NULL DEFAULT '[]'"), ("agent_threads", "stopping", "INTEGER NOT NULL DEFAULT 0"), ("messages", "failed", "INTEGER NOT NULL DEFAULT 0")]
	for (table, column, definition) in added {
		existing : List({ name : Str })
		existing = Sqlite.query_many!({ db, query: "SELECT name FROM pragma_table_info(:table) WHERE name = :column;", params: { table, column }, limits: Sqlite.default_query_limits })?
		if existing.is_empty() {
			Sqlite.execute!({ db, query: "ALTER TABLE ${table} ADD COLUMN ${column} ${definition};", params: {} })?
		}
	}
	# A session from before session_threads, whose agent goes on answering in
	# its thread, gets its thread too: the first the device's agent started in
	# the room the device is named for ("Session in #general") within a
	# minute after the device was made, as `agent_told!` makes the device
	# just before the thread. After the columns above, which an older
	# database gains only here (devices.person_id among them).
	Sqlite.execute!({ db, query: "INSERT OR IGNORE INTO session_threads (device_id, room_id, root) SELECT devices.id, agent_threads.room_id, agent_threads.root FROM devices JOIN rooms ON devices.name = 'Session in #' || rooms.name JOIN agent_threads ON agent_threads.person_id = devices.person_id AND agent_threads.room_id = rooms.id AND agent_threads.created_at BETWEEN devices.created_at AND devices.created_at + 60000 WHERE devices.id NOT IN (SELECT device_id FROM session_threads) AND agent_threads.created_at = (SELECT min(earliest.created_at) FROM agent_threads AS earliest WHERE earliest.person_id = devices.person_id AND earliest.room_id = rooms.id AND earliest.created_at BETWEEN devices.created_at AND devices.created_at + 60000);", params: {} })?
	Ok({})
}

## Gives a database without mock sessions the mock provider's seed sessions.
seed! : Sqlite.Db => Try({}, _)
seed! = |db| {
	count : { count : I64 }
	count = Sqlite.query!({ db, query: "SELECT count(*) AS count FROM sessions WHERE provider = 'mock';", params: {}, limits: Sqlite.default_query_limits })?
	if count.count == 0 {
		for (seed, position) in Mock.seeds.map_with_index(|seed, position| (seed, position)) {
			Sqlite.execute!({ db, query: "INSERT INTO sessions (id, provider, agent, title, position) VALUES (:id, 'mock', :agent, :title, :position);", params: { id: seed.id, agent: seed.agent, title: seed.title, position: position.to_i64_wrap() } })?
			insert_events!(db, seed.id, 1, Mock.ended(Err(Missing), now_ms!(), seed.events.map(|event| { delay_ms: 0, event })), now_ms!())?
		}
		# A nightly schedule, of a new session each night.
		nightly = { name: "Nightly dependencies", prompt: "Update the dependencies and run the tests.", cadence: Cron({ expression: "0 3 * * *", timezone: Err(Missing) }), target: NewSession({ place: Workspace("main"), agent: "claude", model: Err(Missing), mode: Err(Missing), thinking: Err(Missing), isolation: Worktree, archive_on_finish: Bool.True }), max_runs: Err(Missing), expires: Err(Missing) }
		match MockSchedules.created("nightly", nightly, now_ms!()) {
			Ok(kept) => schedule_kept!(db, kept)?
			Err(_) => {}
		}
		# Archived a day ago, after a day's work.
		for (seed, position) in Mock.archived_seeds.map_with_index(|seed, position| (seed, position + Mock.seeds.len())) {
			Sqlite.execute!({ db, query: "INSERT INTO sessions (id, provider, agent, title, position, archived) VALUES (:id, 'mock', :agent, :title, :position, :archived);", params: { id: seed.id, agent: seed.agent, title: seed.title, position: position.to_i64_wrap(), archived: now_ms!() - 86_400_000 } })?
			insert_events!(db, seed.id, 1, Mock.ended(Err(Missing), now_ms!() - 2 * 86_400_000, seed.events.map(|event| { delay_ms: 0, event })), now_ms!() - 2 * 86_400_000)?
		}
	}
	Ok({})
}

## Stores the mock's `scheduled` events of a session from sequence `first`,
## each shown its delay after `start`.
insert_events! : Sqlite.Db, Str, U64, List(Mock.Scheduled), I64 => Try({}, _)
insert_events! = |db, session_id, first, scheduled, start| {
	for ({ delay_ms, event }, index) in scheduled.map_with_index(|item, index| (item, index)) {
		Sqlite.execute!({
			db,
			query: "INSERT INTO entries (session_id, sequence, visible_at, event) VALUES (:session_id, :sequence, :visible_at, :event);",
			params: { session_id, sequence: (first + index).to_i64_wrap(), visible_at: start + delay_ms.to_i64_wrap(), event: Json.to_str(event) },
		})?
	}
	Ok({})
}

## Stores what the provider schedules after a session's last event, so the
## events become visible in sequence order, each turn that ends with its end.
schedule! : Sqlite.Db, Str, (U64 -> List(Mock.Scheduled)) => Try({}, _)
schedule! = |db, session_id, plan| {
	last : { sequence : I64, visible_at : I64 }
	last = Sqlite.query!({ db, query: "SELECT coalesce(max(sequence), 0) AS sequence, coalesce(max(visible_at), 0) AS visible_at FROM entries WHERE session_id = :session_id;", params: { session_id }, limits: Sqlite.default_query_limits })?
	next = last.sequence.to_u64_wrap() + 1
	now = now_ms!()
	start = if (now > last.visible_at) now else last.visible_at
	insert_events!(db, session_id, next, Mock.ended(Mock.turn_started(timed!(db, session_id, start)?), start, plan(next)), start)
}

## Keeps the files a message is sent with (`Documents.for_chat`), under the
## id it is sent by, for its timeline to name (`files_sent!`) and
## /liton/v1/attachments to serve; `Invalid` when an image's bytes aren't
## base64.
attachments_kept! : Sqlite.Db, Str, Str, List(Chat.Attachment) => Try(Try(List(Chat.Attached), [Invalid]), _)
attachments_kept! = |db, session_id, message_id, attachments| {
	files = attachments.map(
		|attachment|
			match attachment {
				Image({ name, mime_type, data }) => Base64.decoded(data).map_ok(|bytes| { name, mime_type, bytes })
				Text({ name, text: content }) => Ok({ name, mime_type: "text/plain; charset=utf-8", bytes: content.to_utf8() })
				File({ name, mime_type, data }) => Base64.decoded(data).map_ok(|bytes| { name, mime_type, bytes })
			},
	)
	if files.any(|file| file.is_err()) {
		return Ok(Err(Invalid))
	}
	now = now_ms!()
	var $kept = []
	for file in files.keep_oks(|file| file) {
		made : { id : Str }
		made = Sqlite.query!({ db, query: "SELECT lower(hex(randomblob(16))) AS id;", params: {}, limits: Sqlite.default_query_limits })?
		Sqlite.execute!({ db, query: "INSERT INTO attachments (id, session_id, message_id, position, name, mime_type, bytes, created_at) VALUES (:id, :session_id, :message_id, :position, :name, :mime_type, :bytes, :now);", params: { id: made.id, session_id, message_id, position: $kept.len().to_i64_wrap(), name: file.name, mime_type: file.mime_type, bytes: Sqlite.Blob.from_bytes(file.bytes), now } })?
		$kept = $kept.append(attached_as({ id: made.id, name: file.name, mime_type: file.mime_type }))
	}
	Ok(Ok($kept))
}

## The files of the messages liton sent a session (`attachments_kept!`).
files_sent! : Sqlite.Db, Str => Try(List(Paseo.Sent), _)
files_sent! = |db, session_id| {
	rows : List({ id : Str, message_id : Str, name : Str, mime_type : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT id, message_id, name, mime_type FROM attachments WHERE session_id = :session_id ORDER BY created_at, position;", params: { session_id }, limits: Sqlite.default_query_limits })?
	Ok(rows.map(|row| { message_id: row.message_id, attached: attached_as({ id: row.id, name: row.name, mime_type: row.mime_type }) }))
}

## A file a message was sent with as its timeline names it, by its type: an
## image, a text file, or another file, such as a PDF.
attached_as : { id : Str, name : Str, mime_type : Str } -> Chat.Attached
attached_as = |{ id, name, mime_type }|
	if mime_type.starts_with("image/") {
		Image({ id, name, mime_type })
	} else if mime_type.starts_with("text/") {
		Text({ id, name })
	} else {
		File({ id, name, mime_type })
	}

expect attached_as({ id: "a", name: "brief.pdf", mime_type: "application/pdf" }) == File({ id: "a", name: "brief.pdf", mime_type: "application/pdf" }) and attached_as({ id: "b", name: "prices.xlsx", mime_type: "text/plain; charset=utf-8" }) == Text({ id: "b", name: "prices.xlsx" })

## Gives Paseo the PDFs a message is sent with (`File`s, see
## `Documents.for_chat`) to keep for its agent, over a connection of its
## own, and answers where it keeps them, for the message to name.
uploads! : PaseoDaemon, List(Chat.Attachment), Str => Try(List(Paseo.Uploaded), _)
uploads! = |daemon, attachments, request_id| {
	files = attachments.keep_oks(
		|attachment|
			match attachment {
				File({ name, mime_type, data }) => Base64.decoded(data).map_ok(|bytes| { name, mime_type, bytes })
				Image(_) | Text(_) => Err(NotFile)
			},
	)
	if files.is_empty() {
		return Ok([])
	}
	{ connection, .. } = connected!(daemon, "liton-daemon-writes")?
	modified_at = Chat.timestamp(now_ms!())
	sent! = |file, upload_id| {
		connection.write!(WebSocket.text(Paseo.upload_request({ name: file.name, mime_type: file.mime_type, size: file.bytes.len() }, modified_at, upload_id), websocket_mask)).map_err(|err| ConnectionLost(Str.inspect(err)))?
		for frame in Paseo.upload_frames(file, modified_at, upload_id) {
			connection.write!(WebSocket.frame(Binary, frame, websocket_mask)).map_err(|err| ConnectionLost(Str.inspect(err)))?
		}
		Paseo.uploaded(reply!(connection, upload_id)?, upload_id)
	}
	kept = files.map_with_index(|file, index| (file, index)).map_try!(|(file, index)| sent!(file, "${request_id}-file-${index.to_str()}"))
	_ = connection.write!(WebSocket.close(websocket_mask))
	kept
}

## Answers GET /liton/v1/attachments/<id>: a file a message was sent with,
## as its type, which never changes: an image or a text file to show,
## another, such as a PDF, to download by its name. Its own scripts, as an
## SVG's, don't run.
attachment! : Context, Str => Try(Response, _)
attachment! = |context, id| {
	rows : List({ name : Str, mime_type : Str, bytes : Sqlite.Blob })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT name, mime_type, bytes FROM attachments WHERE id = :id;", params: { id }, limits: { ..Sqlite.default_query_limits, max_bytes: call_limit_bytes } })?
	match rows {
		[file] => {
			download =
				match attached_as({ id, name: file.name, mime_type: file.mime_type }) {
					File(_) => [{ name: "Content-Disposition", value: "attachment; filename=\"${header_file_name(file.name)}\"" }]
					Image(_) | Text(_) => []
				}
			Ok(Response.from_status(200).with_headers([{ name: "Content-Type", value: file.mime_type }, { name: "Cache-Control", value: "private, max-age=31536000, immutable" }, { name: "X-Content-Type-Options", value: "nosniff" }, { name: "Content-Security-Policy", value: "default-src 'none'; style-src 'unsafe-inline'; sandbox" }].concat(download)).with_body(file.bytes.to_bytes()))
		}
		_ => Ok(text(404, "no attachment ${id}"))
	}
}

## A session's events, each with when it becomes visible, up to `until`.
timed! : Sqlite.Db, Str, I64 => Try(List({ visible_at : I64, event : Chat.Event }), _)
timed! = |db, session_id, until| {
	rows : List({ visible_at : I64, event : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT visible_at, event FROM entries WHERE session_id = :session_id AND visible_at <= :until ORDER BY sequence;", params: { session_id, until }, limits: Sqlite.default_query_limits })?
	rows.map_try(
		|{ visible_at, event }| {
			parsed : Try(Chat.Event, _)
			parsed = Json.parse(event)
			parsed.map_ok(|known| { visible_at, event: known })
		},
	)
}

## The enabled provider a session belongs to.
provider! : Context, Str => Try([MockSession, PaseoSession(PaseoDaemon), NoSession], _)
provider! = |{ db, mock, paseo, .. }, session_id| {
	rows : List({ provider : Str })
	# An archived Paseo agent its history listed is Paseo's too.
	rows = Sqlite.query_many!({ db, query: "SELECT provider FROM sessions WHERE id = :session_id UNION ALL SELECT 'paseo' AS provider FROM paseo_history WHERE id = :session_id;", params: { session_id }, limits: Sqlite.default_query_limits })?
	Ok(
		match (rows.first().map_ok(|row| row.provider), paseo) {
			(Ok("mock"), _) => if (mock.agents) MockSession else NoSession
			(Ok("paseo"), Ok(daemon)) => PaseoSession(daemon)
			_ => NoSession
		},
	)
}

## Each watched session's entries after its `after`, once Paseo's watched
## sessions are synced when due (see `paseo_cycle!`).
timelines! : Context, List({ session_id : Str, after : U64 }) => Try(List({ session_id : Str, entries : List(Chat.Entry) }), _)
timelines! = |context, watches| {
	for { session_id, .. } in watches {
		interested!(context, Timeline(session_id))?
	}
	paseo_cycle!(context)?
	var $timelines = []
	for { session_id, after } in watches {
		$timelines = $timelines.append({ session_id, entries: visible!(context.db, session_id, after)? })
	}
	Ok($timelines)
}

## A mock session's entries after `after` that are due by now.
visible! : Sqlite.Db, Str, U64 => Try(List(Chat.Entry), _)
visible! = |db, session_id, after| {
	rows : List({ sequence : I64, event : Str })
	rows = Sqlite.query_many!({
		db,
		query: "SELECT sequence, event FROM entries WHERE session_id = :session_id AND sequence > :after AND visible_at <= :now ORDER BY sequence;",
		params: { session_id, after: after.to_i64_wrap(), now: now_ms!() },
		limits: Sqlite.default_query_limits,
	})?
	rows.map_try(
		|row| {
			event : Try(Chat.Event, _)
			event = Json.parse(row.event)
			Ok({ sequence: row.sequence.to_u64_wrap(), event: event? })
		},
	)
}

## The mock sessions, then Paseo's, then each remote's.
sessions! : Context => Try(List(Chat.Session), _)
sessions! = |context| {
	{ db, paseo, .. } = context
	var $sessions = mock_sessions!(context)?
	if paseo.is_ok() {
		wanted!(db, "agent_list", "")?
		paseo_cycle!(context)?
		refused = refusal!(db)?.map_ok(|{ reason, .. }| [Paseo.refused_session(reason)]) ?? []
		$sessions = $sessions.concat(refused).concat(registered!(db)?)
	}
	remote_sessions = merged_events!(context, Sessions)?.fold(
		[],
		|so_far, event| match event {
			Sessions(listed) => so_far.concat(listed)
			_ => so_far
		},
	)
	Ok($sessions.concat(remote_sessions))
}

## The mock's sessions, as far as their scripts have played.
mock_sessions! : Context => Try(List(Chat.Session), _)
mock_sessions! = |{ db, mock, .. }| {
	rows : List({ id : Str, agent : Str, title : Str, model : Str, mode : Str, thinking : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT id, agent, title, model, mode, thinking FROM sessions WHERE provider = 'mock' AND archived = 0 ORDER BY position;", params: {}, limits: Sqlite.default_query_limits })?
	mock_listed = if (mock.agents) mock_workspaces!(db)? else []
	var $sessions = []
	for row in if (mock.agents) rows else [] {
		$sessions = $sessions.append(Mock.session({ id: row.id, agent: row.agent, title: row.title, settings: { model: row.model, mode: row.mode, thinking: row.thinking } }, mock_listed, timed!(db, row.id, now_ms!())?))
	}
	Ok($sessions)
}

## The Paseo agents the cycle last listed, as they were listed, or, listed
## before that was kept, with their last synced status, each with its
## summary once one was written.
registered! : Sqlite.Db => Try(List(Chat.Session), _)
registered! = |db| {
	rows : List({ id : Str, agent : Str, title : Str, listed : Str, summary : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT s.id AS id, s.agent AS agent, s.title AS title, s.listed AS listed, coalesce(m.value, '') AS summary FROM sessions s LEFT JOIN summaries m ON m.session_id = s.id WHERE s.provider = 'paseo' ORDER BY s.position;", params: {}, limits: Sqlite.default_query_limits })?
	var $sessions = []
	for row in rows {
		listed : Try(Chat.Session, _)
		listed = Json.parse(row.listed)
		session =
			match listed {
				Ok(known) => known
				Err(_) => Chat.session({ id: row.id, provider: Paseo.provider.id, agent: row.agent, title: row.title, status: state_of!(db, row.id)?.state.status })
			}
		summary : Try(Chat.Summary, _)
		summary = Json.parse(row.summary)
		$sessions = $sessions.append({ ..session, summary: summary.map_err(|_| Missing) })
	}
	Ok($sessions)
}

## How often, at most, the daemon runs a cycle (see `paseo_cycle!`), which
## lists Paseo's agents too. The UI polls every second, from every open tab;
## each sync was a new WebSocket session on Paseo, and one per second per tab
## kept Paseo's event loop busy enough that its own clients timed out.
paseo_interval_ms : I64
paseo_interval_ms = 3_000

## How long the daemon keeps asking Paseo about what a poll watched, such as
## a session's timeline or a directory's git status, after the last poll
## that did.
interest_ms : I64
interest_ms = 10_000

## How many of the Paseo sessions that changed last have their timelines
## fetched in each cycle while a client watches the sessions or a
## transformer, so that a session picked near the top of a list shows at
## once, and attention's summaries follow them though no client watches
## their timelines. Each is
## one more request on the cycle's one connection, asked after the one
## before, two when Paseo's page leaves out the agent (see `fetch!`); one
## a client watches costs nothing more.
newest_timelines : U64
newest_timelines = 5

## How long a cycle may run before another can start: Paseo answers a
## directory's first status in seconds, and Tcp gives up after 30.
cycle_lease_ms : I64
cycle_lease_ms = 30_000

## How often, at most, the daemon asks Paseo for the sessions its providers
## keep: for each, Paseo may read a provider's history from disk.
importable_interval_ms : I64
importable_interval_ms = 60_000

## Notes that a poll watches `subject` as `kind`: "agent_list",
## "workspace_list", "importable", "agent_kinds" or "newest" (no subject),
## "timeline" (a session id), "workspace",
## "uncommitted" or "base" (a directory), "commit_file", or "tree" or "file"
## (a directory and a path in it). What no poll watched within `interest_ms`
## is asked about in a cycle at once, and is pending until a cycle did.
wanted! : Sqlite.Db, Str, Str => Try({}, _)
wanted! = |db, kind, subject| {
	now = now_ms!()
	watched : List({ kind : Str })
	watched = Sqlite.query_many!({ db, query: "SELECT kind FROM paseo_interests WHERE kind = :kind AND subject = :subject AND wanted_at > :since;", params: { kind, subject, since: now - interest_ms }, limits: Sqlite.default_query_limits })?
	Sqlite.execute!({ db, query: "INSERT INTO paseo_interests (kind, subject, wanted_at) VALUES (:kind, :subject, :now) ON CONFLICT (kind, subject) DO UPDATE SET wanted_at = excluded.wanted_at;", params: { kind, subject, now } })?
	if watched.is_empty() {
		Sqlite.execute!({ db, query: "INSERT INTO paseo_pending (kind, subject, since) VALUES (:kind, :subject, :now) ON CONFLICT (kind, subject) DO NOTHING;", params: { kind, subject, now } })?
		forget_check!(db, "cycle")
	} else {
		Ok({})
	}
}

## Whether `what` ran within `interval_ms`: a cycle ("cycle"), every
## `paseo_interval_ms`, or the importable sessions' listing ("importable"),
## every `importable_interval_ms`. If not, records that it runs now.
recently_checked! : Sqlite.Db, Str, I64 => Try(Bool, _)
recently_checked! = |db, what, interval_ms| {
	now = now_ms!()
	claimed : List({ what : Str })
	claimed = Sqlite.query_many!({ db, query: "INSERT INTO paseo_checks (what, checked_at) VALUES (:what, :now) ON CONFLICT (what) DO UPDATE SET checked_at = excluded.checked_at WHERE paseo_checks.checked_at <= :since RETURNING what;", params: { what, now, since: now - interval_ms }, limits: Sqlite.default_query_limits })?
	Ok(claimed.is_empty())
}

## Lets the next poll ask about `what` at once (after a send, say).
forget_check! : Sqlite.Db, Str => Try({}, _)
forget_check! = |db, what| Sqlite.execute!({ db, query: "DELETE FROM paseo_checks WHERE what = :what;", params: { what } })

## Has the next cycle ask Paseo for its usage reports at once and fresh from
## each provider, past the five minutes Paseo keeps one: after Refresh, or a
## call refused as an account is over a limit, which may have been reset
## since the report kept.
fresh_usage_wanted! : Sqlite.Db => Try({}, _)
fresh_usage_wanted! = |db| {
	forget_check!(db, "usage")?
	forget_check!(db, "cycle")?
	Sqlite.execute!({ db, query: "INSERT INTO paseo_checks (what, checked_at) VALUES ('usage_fresh', 0) ON CONFLICT (what) DO NOTHING;", params: {} })
}

## How often, at most, the daemon asks Paseo for usage fresh from each
## provider, so refused sends don't each ask the provider again.
fresh_usage_interval_ms : I64
fresh_usage_interval_ms = 15_000

## Writes `line` to stderr.
logged! : Str => {}
logged! = |line| {
	_ = Stderr.line!(line)
	{}
}

## Sends one write, such as a prompt, over a connection of its own, and reads
## Paseo's answer to it with `answer`.
written! : PaseoDaemon, Str, Str, (Str, Str -> Try(answer, _)) => Try(answer, _)
written! = |daemon, request, request_id, answer| {
	{ connection, .. } = connected!(daemon, "liton-daemon-writes")?
	answered = exchange!(connection, request, request_id)
	_ = connection.write!(WebSocket.close(websocket_mask))
	answer(answered?, request_id)
}

## Switches a Paseo agent's model, mode or thinking level over a connection
## of its own, in one request where Paseo can (see
## `Paseo.configure_requests`), else one after the other until Paseo
## refuses one.
configured! : PaseoDaemon, Str, { model : Try(Str, [Missing]), mode : Try(Str, [Missing]), thinking : Try(Str, [Missing]) }, Str => Try({}, _)
configured! = |daemon, agent_id, changes, request_id| {
	{ connection, features } = connected!(daemon, "liton-daemon-writes")?
	outcome = applied!(connection, Paseo.configure_requests(features, agent_id, changes, request_id))
	_ = connection.write!(WebSocket.close(websocket_mask))
	outcome
}

## Sends each of `requests` in turn, until Paseo refuses one.
applied! : Tcp.Connection, List({ request : Str, answer : Str, request_id : Str }) => Try({}, _)
applied! = |connection, requests|
	match requests.first() {
		Err(_) => Ok({})
		Ok(asked) =>
			match Paseo.accepted(exchange!(connection, asked.request, asked.request_id)?, asked.answer, asked.request_id) {
				Ok({}) => applied!(connection, requests.drop_first(1))
				Err(refused) => Err(refused)
			}
	}

## Paseo refusing a request or liton's password is `Refused`; any other
## failure, such as not reaching Paseo, `Unavailable`.
paseo_answer : Try({}, _) -> Protocol.Answer(Chat.Response)
paseo_answer = |outcome|
	match outcome {
		Ok({}) => Ok(Accepted)
		Err(err) => Err(paseo_error(err))
	}

## A workspaces.v1 call's answer from whether Paseo took it.
paseo_workspaces_answer : Try({}, _) -> Protocol.Answer(Workspaces.Response)
paseo_workspaces_answer = |outcome|
	match outcome {
		Ok({}) => Ok(Accepted)
		Err(err) => Err(paseo_error(err))
	}

## Why talking to Paseo failed, as the protocol says it.
paseo_error : _ -> Protocol.Error
paseo_error = |err|
	match err {
		Refused(reason) => { code: Refused, message: reason }
		HelloRejected(reason) => { code: Refused, message: Paseo.refusal(reason) }
		other => { code: Unavailable, message: "Paseo: ${Str.inspect(other)}" }
	}

## How long the daemon waits after Paseo refused its password before asking
## again, unless a poll watches something new or a send asks at once.
refused_wait_ms : I64
refused_wait_ms = 60_000

## Why Paseo last refused liton, and when, until a connection succeeds.
refusal! : Sqlite.Db => Try(Try({ reason : Str, at : I64 }, [NotRefused]), _)
refusal! = |db| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT value FROM paseo_listings WHERE what = 'refusal';", params: {}, limits: Sqlite.default_query_limits })?
	refused : Try({ reason : Str, at : I64 }, _)
	refused = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	Ok(refused.map_err(|_| NotRefused))
}

## A Paseo session's state from its last sync, and its JSON ("" before the first).
state_of! : Sqlite.Db, Str => Try({ stored : Str, state : Paseo.State }, _)
state_of! = |db, session_id| {
	rows : List({ state : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT state FROM paseo_states WHERE session_id = :session_id;", params: { session_id }, limits: Sqlite.default_query_limits })?
	stored = rows.first().map_ok(|row| row.state) ?? ""
	decoded : Try(Paseo.State, _)
	decoded = Json.parse(stored)
	Ok({ stored, state: if (stored == "") Paseo.initial else decoded? })
}

## Appends a sync's events and stores its state, unless another sync of the
## session stored since `stored` was read: then only that one appends.
store! : Sqlite.Db, Str, Str, { state : Paseo.State, events : List(Chat.Event) } => Try({}, _)
store! = |db, session_id, stored, { state, events }| {
	transaction = Sqlite.begin!(db, Immediate)?
	swapped : List({ session_id : Str })
	swapped = transaction.query_many!({ query: "INSERT INTO paseo_states (session_id, state) VALUES (:session_id, :state) ON CONFLICT (session_id) DO UPDATE SET state = excluded.state WHERE paseo_states.state = :stored RETURNING session_id;", params: { session_id, state: Json.to_str(state), stored }, limits: Sqlite.default_query_limits })?
	if swapped.is_empty() {
		return transaction.rollback!()
	}
	last : { sequence : I64 }
	last = transaction.query!({ query: "SELECT coalesce(max(sequence), 0) AS sequence FROM entries WHERE session_id = :session_id;", params: { session_id }, limits: Sqlite.default_query_limits })?
	now = now_ms!()
	for (event, index) in events.map_with_index(|event, index| (event, index)) {
		transaction.execute!({ query: "INSERT INTO entries (session_id, sequence, visible_at, event) VALUES (:session_id, :sequence, :visible_at, :event);", params: { session_id, sequence: last.sequence + 1 + index.to_i64_wrap(), visible_at: now, event: Json.to_str(event) } })?
	}
	transaction.commit!()
}

## Asks Paseo, at most every `paseo_interval_ms`, about all that polls
## watched within `interest_ms`, over one WebSocket connection: its agents
## and its workspaces, each timeline's new entries, those of the
## `newest_timelines` sessions too while a transformer is watched, then each directory's
## status and, when due (see `PaseoGit.refresh`), its commits and diffs, then
## the commit files not cached yet, then the listings and files fetched
## `PaseoFiles.lifetime_ms` ago or never, then the summaries due (see
## `summarized!`). Nothing watched, no connection. A
## question that fails is logged and the next asked; a lost connection ends
## the cycle. What is pending (see `wanted!`) is asked first, and what a
## poll first watches while it runs, next (see `asked_each!`).
## Once Paseo refuses liton's password, the cycle waits `refused_wait_ms`.
## A cached poll's (`Cached`) runs none.
paseo_cycle! : Context => Try({}, _)
paseo_cycle! = |{ db, paseo, summary_model, upstream, .. }|
	match paseo {
		Err(Disabled) => Ok({})
		Ok(_) if upstream == Cached => Ok({})
		Ok(daemon) =>
			if recently_checked!(db, "cycle", paseo_interval_ms)? or (refusal!(db)?.map_ok(|{ at, .. }| at + refused_wait_ms) ?? 0) > now_ms!() {
				Ok({})
			} else {
				began = now_ms!()
				Sqlite.execute!({ db, query: "DELETE FROM paseo_interests WHERE wanted_at <= :since;", params: { since: began - interest_ms } })?
				Sqlite.execute!({ db, query: "DELETE FROM paseo_pending WHERE NOT EXISTS (SELECT 1 FROM paseo_interests i WHERE i.kind = paseo_pending.kind AND i.subject = paseo_pending.subject);", params: {} })?
				Sqlite.execute!({ db, query: "DELETE FROM file_cache WHERE fetched_at <= :since;", params: { since: now_ms!() - file_cache_ms } })?
				watched : List({ kind : Str, subject : Str })
				watched = Sqlite.query_many!({ db, query: "SELECT kind, subject FROM paseo_interests;", params: {}, limits: Sqlite.default_query_limits })?
				newest = if (watched.any(|item| item.kind == "newest")) Paseo.newest(registered!(db)?, newest_timelines).map(|session_id| { kind: "timeline", subject: session_id }) else []
				# Summaries pick their models from the kinds of agent.
				kinds = if (summary_model.is_ok() and !watched.is_empty()) [{ kind: "agent_kinds", subject: "" }] else []
				wanted = watched.concat(newest.drop_if(|item| watched.contains(item))).concat(kinds.drop_if(|item| watched.contains(item)))
				if !wanted.is_empty() {
					held!(db, now_ms!() + cycle_lease_ms)?
					match connected!(daemon, "liton-daemon") {
						Ok({ connection, features }) => {
							Sqlite.execute!({ db, query: "DELETE FROM paseo_listings WHERE what = 'refusal';", params: {} })?
							host_status!(db, "paseo", Online, features.version)?
							# What a client waits for, pending, first.
							pending : List({ kind : Str, subject : Str })
							pending = Sqlite.query_many!({ db, query: "SELECT kind, subject FROM paseo_pending;", params: {}, limits: Sqlite.default_query_limits })?
							by_kind = ["agent_list", "workspace_list", "importable", "agent_kinds", "schedules", "schedule_runs", "timeline", "workspace", "uncommitted", "base", "commit_file", "tree", "file"].fold([], |so_far, kind| so_far.concat(wanted.keep_if(|item| item.kind == kind)))
							asked_each!(db, connection, by_kind.keep_if(|item| pending.contains(item)).concat(by_kind.drop_if(|item| pending.contains(item))), 1, began)
							# Fresh from each provider when asked for (`fresh_usage_wanted!`),
							# at most every fresh_usage_interval_ms; else Paseo's, kept five minutes.
							marked : List({ what : Str })
							marked = Sqlite.query_many!({ db, query: "SELECT what FROM paseo_checks WHERE what = 'usage_fresh';", params: {}, limits: Sqlite.default_query_limits })?
							fresh = !marked.is_empty() and !recently_checked!(db, "usage_forced", fresh_usage_interval_ms)?
							due = fresh or !recently_checked!(db, "usage", usage_interval_ms)?
							if watched.any(|item| item.kind == "usage") and due {
								match usage_fetched!(db, connection, features, fresh) {
									Ok({}) => if (fresh) forget_check!(db, "usage_fresh")? else {}
									Err(err) => logged!("Paseo: asking for its usage failed: ${Str.inspect(err)}")
								}
							}
							match summary_model {
								Ok(configured) if features.background_agents =>
									match summarized!(db, connection, configured) {
										Ok({}) => {}
										Err(err) => logged!("Paseo: writing summaries failed: ${Str.inspect(err)}")
									}
								_ => {}
							}
							_ = connection.write!(WebSocket.close(websocket_mask))
							{}
						}
						Err(HelloRejected(reason)) => {
							logged!("Paseo: ${Paseo.refusal(reason)}. Asking again in ${(refused_wait_ms // 1000).to_str()} s.")
							host_status!(db, "paseo", Error(Paseo.refusal(reason)), Err(Missing))?
							Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES ('refusal', :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { value: Json.to_str({ reason, at: now_ms!() }) } })?
						}
						Err(err) => {
							logged!("Paseo: connecting to its WebSocket failed: ${Str.inspect(err)}")
							host_status!(db, "paseo", Offline, Err(Missing))?
						}
					}
					held!(db, now_ms!())?
				}
				Ok({})
			}
	}

## Keeps the next cycle from starting before `until`, `paseo_interval_ms`
## after it.
held! : Sqlite.Db, I64 => Try({}, _)
held! = |db, until| Sqlite.execute!({ db, query: "UPDATE paseo_checks SET checked_at = :until WHERE what = 'cycle';", params: { until } })

## A WebSocket connection to Paseo as `client_id`, once Paseo welcomed its
## hello. The password goes both in the WebSocket protocol and in the hello
## (see `Paseo.hello`), with the features Paseo lists. Paseo refusing it is
## `HelloRejected`.
connected! : PaseoDaemon, Str => Try({ connection : Tcp.Connection, features : Paseo.Features }, _)
connected! = |daemon, client_id| {
	connection = Tcp.connect!(daemon.host, daemon.port)?
	connection.write_utf8!(WebSocket.handshake({ host: daemon.host, port: daemon.port, path: "/ws", protocol: Paseo.protocol(daemon.password), key: "bGl0b24tZGFlbW9uLWtleQ==" }))?
	status_line = connection.read_line!()?
	if !WebSocket.accepted(status_line) {
		return Err(HandshakeRefused(status_line.trim()))
	}
	skip_headers!(connection)?
	connection.write!(WebSocket.text(Paseo.hello(client_id, daemon.password), websocket_mask))?
	features = greeted!(connection)?
	Ok({ connection, features })
}

## Waits for Paseo's welcome. Paseo 0.9, and 0.15 given a wrong password in
## the WebSocket protocol, close with 4401 instead of rejecting the hello.
greeted! : Tcp.Connection => Try(Paseo.Features, _)
greeted! = |connection|
	match message!(connection, []) {
		Ok(received) =>
			match Paseo.greeting(received) {
				Welcomed(features) => Ok(features)
				Rejected(reason) => Err(HelloRejected(reason))
				NotGreeting => greeted!(connection)
			}
		Err(ClosedByPaseo({ code: 4401, reason })) => Err(HelloRejected(reason))
		Err(err) => Err(err)
	}

## Asks about each of `wanted` in turn, the `number`th first, until the
## connection is lost, but first about what a poll first watched since the
## cycle `began`. Each asked is no longer pending (see `wanted!`).
asked_each! : Sqlite.Db, Tcp.Connection, List({ kind : Str, subject : Str }), U64, I64 => {}
asked_each! = |db, connection, wanted, number, began| {
	arrived : List({ kind : Str, subject : Str })
	arrived = Sqlite.query_many!({ db, query: "SELECT kind, subject FROM paseo_pending WHERE since > :began ORDER BY since;", params: { began }, limits: Sqlite.default_query_limits }) ?? []
	match arrived.concat(wanted).first() {
		Err(_) => {}
		Ok({ kind, subject }) =>
			match asked!(db, connection, { kind, subject }, "liton-${number.to_str()}") {
				Err(ConnectionLost(err)) => logged!("Paseo: its WebSocket failed, asking about the ${kind} ${subject}: ${err}")
				outcome => {
					match outcome {
						Ok({}) => {}
						Err(err) => logged!("Paseo: asking about the ${kind} ${subject} failed: ${Str.inspect(err)}")
					}
					_ = Sqlite.execute!({ db, query: "DELETE FROM paseo_pending WHERE kind = :kind AND subject = :subject;", params: { kind, subject } })
					asked_each!(db, connection, if (arrived.is_empty()) wanted.drop_first(1) else wanted, number + 1, began)
				}
			}
	}
}

## Asks Paseo about one thing a poll watched, and keeps the answer.
asked! : Sqlite.Db, Tcp.Connection, { kind : Str, subject : Str }, Str => Try({}, _)
asked! = |db, connection, { kind, subject }, request_id|
	match kind {
		"agent_list" => listed_agents!(db, connection, request_id)
		"workspace_list" => listed_workspaces!(db, connection, request_id)
		"importable" => listed_importable!(db, connection, request_id)
		"agent_kinds" => listed_agent_kinds!(db, connection, request_id)
		"schedules" => {
			listed = PaseoSchedules.listed(exchange!(connection, PaseoSchedules.request("list", "", request_id), request_id)?, request_id)?
			Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES ('schedules', :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { value: Json.to_str(listed) } })
		}
		"schedule_runs" => {
			found = PaseoSchedules.inspected(exchange!(connection, PaseoSchedules.request("inspect", subject, request_id), request_id)?, "inspect", request_id)?
			Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES (:what, :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { what: "runs ${subject}", value: Json.to_str(found.runs) } })
		}
		"timeline" => fetch!(db, connection, subject, request_id, 10)
		"workspace" => checked_out!(db, connection, subject, request_id)
		"uncommitted" => diffed!(db, connection, subject, Uncommitted, request_id)
		"base" => diffed!(db, connection, subject, AgainstBase, request_id)
		"commit_file" => commit_file!(db, connection, subject, request_id)
		"tree" => explored_by_paseo!(db, connection, kind, subject, request_id)
		"file" => explored_by_paseo!(db, connection, kind, subject, request_id)
		_ => Ok({})
	}

## Writes the summaries of Paseo's sessions (see `PaseoSummaries`): keeps
## those their agents finished, gives up on those that failed or took
## `PaseoSummaries.given_up_ms` (archiving the agent), then starts an
## agent for each session due one. A session whose summary failed, or
## whose agent offers no small model, waits for its next turn; one whose
## agent's models Paseo doesn't list yet waits for them.
summarized! : Sqlite.Db, Tcp.Connection, Str => Try({}, _)
summarized! = |db, connection, configured| {
	now = now_ms!()
	writing : List({ session_id : Str, agent_id : Str, asking_through : I64, asking_at : Str, asked_at : I64 })
	writing = Sqlite.query_many!({ db, query: "SELECT session_id, agent_id, asking_through, asking_at, asked_at FROM summaries WHERE agent_id != '';", params: {}, limits: Sqlite.default_query_limits })?
	for job in writing {
		request_id = "liton-summary-${job.agent_id}"
		answered = PaseoSummaries.finished(exchange!(connection, PaseoSummaries.finished_request(job.agent_id, request_id), request_id)?, request_id)
		done! = |value| Sqlite.execute!({ db, query: "UPDATE summaries SET value = :value, through = asking_through, agent_id = '' WHERE session_id = :session_id;", params: { session_id: job.session_id, value } })
		given_up! = |why| {
			logged!("Paseo: no summary of ${job.session_id}: ${why}")
			archive_id = "${request_id}-archive"
			_ = exchange!(connection, Paseo.archive_request(job.agent_id, archive_id), archive_id)
			Sqlite.execute!({ db, query: "UPDATE summaries SET through = asking_through, agent_id = '' WHERE session_id = :session_id;", params: { session_id: job.session_id } })
		}
		match answered {
			Ok(Writing) if now - job.asked_at < PaseoSummaries.given_up_ms => {}
			Ok(Written({ goal, done, now: next })) => done!(Json.to_str({ goal, done, now: next, at: job.asking_at }))?
			Ok(Writing) => given_up!("its agent took too long")?
			Ok(Failed(why)) => given_up!(why)?
			Err(err) => given_up!(Str.inspect(err))?
		}
	}
	rows : List({ session_id : Str, agent : Str, directory : Str, workspace_id : Str, listed : Str, value : Str, through : I64, agent_id : Str, ended_through : I64, ended_ms : I64, ended_event : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT s.id AS session_id, s.agent AS agent, s.directory AS directory, s.workspace_id AS workspace_id, s.listed AS listed, coalesce(m.value, '') AS value, coalesce(m.through, 0) AS through, coalesce(m.agent_id, '') AS agent_id, coalesce(t.sequence, 0) AS ended_through, coalesce(t.visible_at, 0) AS ended_ms, coalesce(t.event, '') AS ended_event FROM sessions s LEFT JOIN summaries m ON m.session_id = s.id LEFT JOIN (SELECT session_id, max(sequence) AS sequence, visible_at, event FROM entries WHERE event LIKE '{\"TurnEnded\"%' GROUP BY session_id) t ON t.session_id = s.id WHERE s.provider = 'paseo';", params: {}, limits: Sqlite.default_query_limits })?
	status_of = |row| {
		listed : Try(Chat.Session, _)
		listed = Json.parse(row.listed)
		listed.map_ok(|session| session.status) ?? Running
	}
	kinds_rows : List({ value : Str })
	kinds_rows = Sqlite.query_many!({ db, query: "SELECT value FROM paseo_listings WHERE what = 'agent_kinds';", params: {}, limits: Sqlite.default_query_limits })?
	kinds : Try(List(Chat.Agent), _)
	kinds = Json.parse(kinds_rows.first().map_ok(|row| row.value) ?? "")
	candidates = rows
		.drop_if(|row| PaseoSummaries.model(kinds ?? [], row.agent, configured) == Err(NotListed))
		.map(|row| { session_id: row.session_id, status: status_of(row), ended_through: row.ended_through.to_u64_wrap(), ended_ms: row.ended_ms, summarized_through: row.through.to_u64_wrap(), writing: row.agent_id != "" })
	for session_id in PaseoSummaries.due(candidates, now) {
		row = rows.find_first(|each| each.session_id == session_id)?
		ended : Try(Chat.Event, _)
		ended = Json.parse(row.ended_event)
		asking_at =
			match ended {
				Ok(TurnEnded({ ended: at, .. })) => at
				_ => ""
			}
		started_writing! = |agent_id| Sqlite.execute!({ db, query: "INSERT INTO summaries (session_id, agent_id, asking_through, asking_at, asked_at) VALUES (:session_id, :agent_id, :asking_through, :asking_at, :now) ON CONFLICT (session_id) DO UPDATE SET agent_id = excluded.agent_id, asking_through = excluded.asking_through, asking_at = excluded.asking_at, asked_at = excluded.asked_at;", params: { session_id, agent_id, asking_through: row.ended_through, asking_at, now } })
		skipped! = || Sqlite.execute!({ db, query: "INSERT INTO summaries (session_id, through) VALUES (:session_id, :through) ON CONFLICT (session_id) DO UPDATE SET through = excluded.through;", params: { session_id, through: row.ended_through } })
		match PaseoSummaries.model(kinds ?? [], row.agent, configured) {
			Err(Missing) => skipped!()?
			Err(NotListed) => {}
			Ok(chosen) => {
				previous : Try(Chat.Summary, _)
				previous = Json.parse(row.value)
				since = visible!(db, session_id, row.through.to_u64_wrap())?.keep_if(|entry| entry.sequence.to_i64_wrap() <= row.ended_through)
				request_id = "liton-summary-create-${session_id}"
				agent_id = Paseo.uuid("liton-summary ${session_id} ${row.ended_through.to_str()}")
				workspace_id = if (row.workspace_id == "") Err(Missing) else Ok(row.workspace_id)
				asked = PaseoSummaries.create_request({ agent_id, session_id, chosen, cwd: row.directory, workspace_id, asked: PaseoSummaries.prompt(previous.map_err(|_| Missing), since), request_id })
				match Paseo.created(exchange!(connection, asked, request_id)?, request_id) {
					Ok(made) => started_writing!(made)?
					Err(err) => {
						logged!("Paseo: starting the summary of ${session_id} failed: ${Str.inspect(err)}")
						skipped!()?
					}
				}
			}
		}
	}
	Ok({})
}

## Keeps the agents Paseo lists in the registry, in its order, with the
## title, status, directory and workspace of each, and drops those it no
## longer lists, such as archived ones.
listed_agents! : Sqlite.Db, Tcp.Connection, Str => Try({}, _)
listed_agents! = |db, connection, request_id| {
	listed = Paseo.agents_answer(exchange!(connection, Paseo.agents_request(request_id), request_id)?, request_id)?
	for ({ session, directory, workspace_id }, position) in listed.map_with_index(|agent, position| (agent, position)) {
		Sqlite.execute!({ db, query: "INSERT INTO sessions (id, provider, agent, title, position, directory, workspace_id, listed) VALUES (:id, 'paseo', :agent, :title, :position, :directory, :workspace_id, :listed) ON CONFLICT (id) DO UPDATE SET agent = excluded.agent, title = excluded.title, position = excluded.position, directory = excluded.directory, workspace_id = excluded.workspace_id, listed = excluded.listed;", params: { id: session.id, agent: session.agent, title: session.title, position: position.to_i64_wrap(), directory, workspace_id, listed: Json.to_str(session) } })?
	}
	Sqlite.execute!({ db, query: "DELETE FROM sessions WHERE provider = 'paseo' AND id NOT IN (SELECT value FROM json_each(:ids));", params: { ids: Json.to_str(listed.map(|{ session, .. }| session.id)) } })
}

## Keeps the projects and workspaces Paseo lists.
listed_workspaces! : Sqlite.Db, Tcp.Connection, Str => Try({}, _)
listed_workspaces! = |db, connection, request_id| {
	listed = PaseoWorkspaces.answer(exchange!(connection, PaseoWorkspaces.request(request_id), request_id)?, request_id)?
	Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES ('workspaces', :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { value: Json.to_str(listed) } })
}

## Keeps the sessions Paseo's providers keep, every `importable_interval_ms`
## at most.
listed_importable! : Sqlite.Db, Tcp.Connection, Str => Try({}, _)
listed_importable! = |db, connection, request_id|
	if recently_checked!(db, "importable", importable_interval_ms)? {
		Ok({})
	} else {
		listed = Paseo.importable_answer(exchange!(connection, Paseo.importable_request(request_id), request_id)?, request_id)?
		Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES ('importable', :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { value: Json.to_str(listed) } })
	}

## Keeps the kinds of agent Paseo can start, every `importable_interval_ms`
## at most: Paseo checks each provider's command to answer. Each has its
## models and modes, as far as Paseo's providers snapshot lists them.
listed_agent_kinds! : Sqlite.Db, Tcp.Connection, Str => Try({}, _)
listed_agent_kinds! = |db, connection, request_id|
	if recently_checked!(db, "agent_kinds", importable_interval_ms)? {
		Ok({})
	} else {
		kinds = Paseo.agent_kinds(exchange!(connection, Paseo.agent_kinds_request(request_id), request_id)?, request_id)?
		snapshot_id = "${request_id}-providers"
		listed = exchange!(connection, Paseo.providers_snapshot_request(snapshot_id), snapshot_id).map_ok(|answered| Paseo.with_choices(kinds, answered, snapshot_id) ?? kinds) ?? kinds
		Sqlite.execute!({ db, query: "INSERT INTO paseo_listings (what, value) VALUES ('agent_kinds', :value) ON CONFLICT (what) DO UPDATE SET value = excluded.value;", params: { value: Json.to_str(listed) } })
	}

## The sessions Paseo's providers keep that Paseo doesn't run, as the cycle
## last listed them (none before), then the remotes' importable sessions.
importable! : Context => Try(List(Chat.Importable), _)
importable! = |context| {
	rows : List({ value : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT value FROM paseo_listings WHERE what = 'importable';", params: {}, limits: Sqlite.default_query_limits })?
	listed : Try(List(Chat.Importable), _)
	listed = Json.parse(rows.first().map_ok(|row| row.value) ?? "")
	from_remotes = merged_events!(context, Importable)?.fold(
		[],
		|so_far, event| match event {
			Importable(kept) => so_far.concat(kept)
			_ => so_far
		},
	)
	Ok((if (context.paseo.is_ok()) listed ?? [] else []).concat(from_remotes))
}

## Sends a request, and answers the message that answers it, skipping
## Paseo's others. Failing to write or read is `ConnectionLost`.
exchange! : Tcp.Connection, Str, Str => Try(Str, _)
exchange! = |connection, request, request_id| {
	connection.write!(WebSocket.text(request, websocket_mask)).map_err(|err| ConnectionLost(Str.inspect(err)))?
	reply!(connection, request_id)
}

## The message of Paseo's that answers `request_id`, skipping others.
reply! : Tcp.Connection, Str => Try(Str, _)
reply! = |connection, request_id| {
	answer = message!(connection, []).map_err(|err| ConnectionLost(Str.inspect(err)))?
	if (Paseo.answers_request(answer, request_id)) Ok(answer) else reply!(connection, request_id)
}

## What the git cache holds of a directory: "workspace" (its workspace and
## status), "commits", "uncommitted" or "base" (a diff), or
## "commit <sha> <path>" (a file's hunks), with the status it was fetched at.
Cached : { status : Str, fingerprint : Str, fetched_at : I64, value : Str }

## What the git cache holds of `directory` (see `Cached`).
cached! : Sqlite.Db, Str, Str => Try(Try(Cached, [NothingCached]), _)
cached! = |db, directory, what| {
	rows : List(Cached)
	rows = Sqlite.query_many!({ db, query: "SELECT status, fingerprint, fetched_at, value FROM git_cache WHERE directory = :directory AND what = :what;", params: { directory, what }, limits: Sqlite.default_query_limits })?
	Ok(rows.first().map_err(|_| NothingCached))
}

## Keeps what was fetched of `directory`'s git, at its status.
cache! : Sqlite.Db, Str, Str, { status : Str, fingerprint : Str, value : Str } => Try({}, _)
cache! = |db, directory, what, { status, fingerprint, value }|
	Sqlite.execute!({ db, query: "INSERT INTO git_cache (directory, what, status, fingerprint, fetched_at, value) VALUES (:directory, :what, :status, :fingerprint, :now, :value) ON CONFLICT (directory, what) DO UPDATE SET status = excluded.status, fingerprint = excluded.fingerprint, fetched_at = excluded.fetched_at, value = excluded.value;", params: { directory, what, status, fingerprint, now: now_ms!(), value } })

## When the cached `what` was fetched, and at what status.
fetched! : Sqlite.Db, Str, Str => Try(Try({ status : WorkspaceGit.Status, fetched_at : I64 }, [NothingCached]), _)
fetched! = |db, directory, what|
	match cached!(db, directory, what)? {
		Err(NothingCached) => Ok(Err(NothingCached))
		Ok(row) => {
			status : Try(WorkspaceGit.Status, _)
			status = Json.parse(row.status)
			Ok(status.map_ok(|parsed| { status: parsed, fetched_at: row.fetched_at }).map_err(|_| NothingCached))
		}
	}

## Asks for a directory's status and keeps it, then its commits when due.
checked_out! : Sqlite.Db, Tcp.Connection, Str, Str => Try({}, _)
checked_out! = |db, connection, directory, request_id| {
	checkout = PaseoGit.status_answer(exchange!(connection, PaseoGit.status_request(directory, request_id), request_id)?, directory, request_id)?
	cache!(db, directory, "workspace", { status: "", fingerprint: "", value: Json.to_str(checkout) })?
	match checkout.status {
		Status(status) if PaseoGit.refresh(Commits, fetched!(db, directory, "commits")?, status, now_ms!()) => {
			commits_id = "${request_id}-commits"
			commits = PaseoGit.commits_answer(exchange!(connection, PaseoGit.commits_request(directory, commits_id), commits_id)?, commits_id)?
			cache!(db, directory, "commits", { status: Json.to_str(status), fingerprint: "", value: Json.to_str(commits) })
		}
		_ => Ok({})
	}
}

## Fetches a directory's diff when due by the status just asked for.
diffed! : Sqlite.Db, Tcp.Connection, Str, WorkspaceGit.Scope, Str => Try({}, _)
diffed! = |db, connection, directory, scope, request_id| {
	what = if (scope == Uncommitted) "uncommitted" else "base"
	known : Try({ status : [Status(WorkspaceGit.Status), NoStatus] }, _)
	known = Json.parse(cached!(db, directory, "workspace")?.map_ok(|row| row.value) ?? "")
	match known.map_ok(|{ status }| status) {
		Ok(Status(status)) if PaseoGit.refresh(Diff, fetched!(db, directory, what)?, status, now_ms!()) => {
			# A diff Paseo can't make, such as against a base it can't find, is
			# kept empty, so it is asked for again only when a diff would be.
			answered = PaseoGit.diff_answer(exchange!(connection, PaseoGit.diff_request(directory, scope, request_id), request_id)?, request_id)
			cache!(db, directory, what, { status: Json.to_str(status), fingerprint: WorkspaceGit.fingerprint(scope, answered ?? []), value: Json.to_str(answered ?? []) })?
			answered.map_ok(|_| {})
		}
		_ => Ok({})
	}
}

## Fetches the hunks of a file in a commit, which never change, once. One
## Paseo failed to give is asked for again `commit_file_retry_ms` later,
## not at each cycle.
commit_file! : Sqlite.Db, Tcp.Connection, Str, Str => Try({}, _)
commit_file! = |db, connection, subject, request_id| {
	decoded : Try({ directory : Str, sha : Str, path : Str }, _)
	decoded = Json.parse(subject)
	{ directory, sha, path } = decoded?
	what = "commit ${sha} ${path}"
	since = now_ms!() - commit_file_retry_ms
	failed = cached!(db, directory, "failed ${what}")?.map_ok(|row| row.fetched_at > since) ?? Bool.False
	if cached!(db, directory, what)?.is_ok() or failed {
		Ok({})
	} else {
		asked = exchange!(connection, PaseoGit.commit_file_request(directory, sha, path, request_id), request_id)
		answered = match asked {
			Ok(answer) => PaseoGit.commit_file_answer(answer, request_id)
			Err(err) => Err(err)
		}
		match answered {
			Ok(hunks) => cache!(db, directory, what, { status: "", fingerprint: "", value: Json.to_str(hunks) })
			Err(ConnectionLost(lost)) => Err(ConnectionLost(lost))
			Err(err) => {
				cache!(db, directory, "failed ${what}", { status: "", fingerprint: "", value: Str.inspect(err) })?
				Err(err)
			}
		}
	}
}

## How long the daemon waits before asking again for a commit's file Paseo
## failed to give.
commit_file_retry_ms : I64
commit_file_retry_ms = 60_000

## How long the daemon keeps a listing or a file no poll watches any more.
file_cache_ms : I64
file_cache_ms = 600_000

## Fetches a directory's listing ("tree") or a file ("file") a poll watched,
## unless it was fetched within `PaseoFiles.lifetime_ms`, and keeps it as its
## topic's event.
explored_by_paseo! : Sqlite.Db, Tcp.Connection, Str, Str, Str => Try({}, _)
explored_by_paseo! = |db, connection, kind, subject, request_id| {
	decoded : Try({ directory : Str, path : Str }, _)
	decoded = Json.parse(subject)
	{ directory, path } = decoded?
	what = "${kind} ${path}"
	since = now_ms!() - PaseoFiles.lifetime_ms
	if file_cached!(db, directory, what)?.map_ok(|row| row.fetched_at > since) ?? Bool.False {
		Ok({})
	} else {
		event : Protocol.Event
		event =
			if kind == "tree" {
				Tree(PaseoFiles.tree_answer(exchange!(connection, PaseoFiles.tree_request(directory, path, request_id), request_id)?, path, request_id)?)
			} else {
				Contents(PaseoFiles.contents_answer(exchange!(connection, PaseoFiles.contents_request(directory, path, request_id), request_id)?, path, request_id)?)
			}
		Sqlite.execute!({ db, query: "INSERT INTO file_cache (directory, what, fetched_at, value) VALUES (:directory, :what, :now, :value) ON CONFLICT (directory, what) DO UPDATE SET fetched_at = excluded.fetched_at, value = excluded.value;", params: { directory, what, now: now_ms!(), value: Json.to_str(event) } })
	}
}

## What the file cache holds of a directory: "tree <path>" or "file <path>",
## a files.v1 topic's event.
file_cached! : Sqlite.Db, Str, Str => Try(Try({ fetched_at : I64, value : Str }, [NothingCached]), _)
file_cached! = |db, directory, what| {
	rows : List({ fetched_at : I64, value : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT fetched_at, value FROM file_cache WHERE directory = :directory AND what = :what;", params: { directory, what }, limits: Sqlite.default_query_limits })?
	Ok(rows.first().map_err(|_| NothingCached))
}

## The mask of the frames the daemon sends Paseo: a client masks its
## frames, and any fixed mask does.
websocket_mask : List(U8)
websocket_mask = [0x6C, 0x69, 0x74, 0x6E]

## Reads the handshake response's headers, through the blank line.
skip_headers! : Tcp.Connection => Try({}, _)
skip_headers! = |connection| if (connection.read_line!()?.trim() == "") Ok({}) else skip_headers!(connection)

## Fetches the page after a session's state and stores what it adds, again
## while Paseo has newer entries, `pages` times at most.
fetch! : Sqlite.Db, Tcp.Connection, Str, Str, U64 => Try({}, _)
fetch! = |db, connection, session_id, request_id, pages| {
	known = state_of!(db, session_id)?
	page_id = "${request_id}-page-${pages.to_str()}"
	page = Paseo.timeline_page(exchange!(connection, Paseo.timeline_request(known.state, session_id, page_id), page_id)?, page_id)?
	snapshot =
		match page.agent {
			Ok(agent) => agent
			Err(Null) => {
				agent_id = "${page_id}-agent"
				Paseo.agent_snapshot(exchange!(connection, Paseo.agent_request(session_id, agent_id), agent_id)?, agent_id)?
			}
		}
	sent = if (page.entries.any(|entry| entry.item.client_message_id.is_ok())) files_sent!(db, session_id)? else []
	updated = Paseo.update(known.state, page, snapshot, sent)
	if updated.state != known.state or !updated.events.is_empty() {
		store!(db, session_id, known.stored, updated)?
	}
	if (page.has_newer and pages > 1) fetch!(db, connection, session_id, request_id, pages - 1) else Ok({})
}

## The next text message, after `received` of its fragments, answering pings.
message! : Tcp.Connection, List(U8) => Try(Str, _)
message! = |connection, received| {
	first_two = connection.read_exactly!(2)?
	header = WebSocket.header(first_two.concat(connection.read_exactly!(WebSocket.header_rest_size(first_two))?))
	payload = WebSocket.unmask(read_bytes!(connection, header.length)?, header.mask)
	match header.opcode {
		Text | Continuation => if (header.fin) Str.from_utf8(received.concat(payload)) else message!(connection, received.concat(payload))
		Ping => {
			connection.write!(WebSocket.frame(Pong, payload, websocket_mask))?
			message!(connection, received)
		}
		Close => Err(ClosedByPaseo(WebSocket.closed(payload)))
		_ => message!(connection, received)
	}
}

## `count` bytes, read 8 MiB at a time, the most Tcp reads at once: a diff
## can be bigger.
read_bytes! : Tcp.Connection, U64 => Try(List(U8), _)
read_bytes! = |connection, count|
	if (count <= 8_388_608) connection.read_exactly!(count) else Ok(connection.read_exactly!(8_388_608)?.concat(read_bytes!(connection, count - 8_388_608)?))

## How long the daemon waits for a remote's answer, and how long a remote's
## cycle may run before another can start.
remote_timeout_ms : I64
remote_timeout_ms = 5_000

## How often, at most, the daemon asks a remote for its manifest again.
remote_manifest_ms : I64
remote_manifest_ms = 60_000

## Notes that a poll watches a remote's topic, as the remote names it,
## pending until the remote first answers it.
remote_wanted! : Sqlite.Db, Str, Protocol.Subject => Try({}, _)
remote_wanted! = |db, remote, subject| {
	named = Protocol.named(subject)
	Sqlite.execute!({ db, query: "INSERT OR IGNORE INTO remote_pending (remote, capability, topic) SELECT :remote, :capability, :topic WHERE NOT EXISTS (SELECT 1 FROM remote_topics WHERE remote = :remote AND capability = :capability AND topic = :topic);", params: { remote, capability: named.capability, topic: named.topic } })?
	Sqlite.execute!({ db, query: "INSERT INTO remote_topics (remote, capability, topic, wanted_at) VALUES (:remote, :capability, :topic, :now) ON CONFLICT (remote, capability, topic) DO UPDATE SET wanted_at = excluded.wanted_at;", params: { remote, capability: named.capability, topic: named.topic, now: now_ms!() } })
}

## The remotes that answered when last asked, in LITON_PROVIDERS's order,
## with what they offer.
remotes_up! : Context => Try(List({ name : Str, advertised : Manifest.Advertised }), _)
remotes_up! = |context| {
	rows : List({ name : Str, manifest : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT name, manifest FROM remotes WHERE failures = 0 AND manifest != '';", params: {}, limits: Sqlite.default_query_limits })?
	var $up = []
	for endpoint in context.remotes {
		advertised : Try(Manifest.Advertised, _)
		advertised = Json.parse(rows.find_first(|row| row.name == endpoint.name).map_ok(|row| row.manifest) ?? "")
		match advertised {
			Ok(parsed) => {
				$up = $up.append({ name: endpoint.name, advertised: parsed })
			}
			Err(_) => {}
		}
	}
	Ok($up)
}

## What each remote that is up last answered of `subject`, a list liton
## merges, its ids under the remote's name. Notes that the remotes' lists are
## watched, and asks the remotes when due.
merged_events! : Context, Protocol.Subject => Try(List(Protocol.Event), _)
merged_events! = |context, subject| {
	for endpoint in context.remotes {
		for needed in Remote.merged(subject) {
			remote_wanted!(context.db, endpoint.name, needed)?
		}
	}
	remotes_cycle!(context)?
	named = Protocol.named(subject)
	var $events = []
	for up in remotes_up!(context)? {
		rows : List({ event : Str })
		rows = Sqlite.query_many!({ db: context.db, query: "SELECT event FROM remote_topics WHERE remote = :remote AND capability = :capability AND topic = :topic AND error = '';", params: { remote: up.name, capability: named.capability, topic: named.topic }, limits: Sqlite.default_query_limits })?
		event : Try(Protocol.Event, _)
		event = Json.parse(rows.first().map_ok(|row| row.event) ?? "")
		match event {
			Ok(answered) => {
				$events = $events.append(Remote.event(up.name, answered))
			}
			Err(_) => {}
		}
	}
	Ok($events)
}

## Forwards a chat.v1 call to the remote whose session it names. A remote
## that can't be reached, or answers what isn't an answer, is `Unavailable`.
forwarded! : Sqlite.Db, Remote.Endpoint, Try(Str, [Missing]), Chat.Request => Protocol.Answer(Chat.Response)
forwarded! = |db, endpoint, provider, asked| {
	unavailable = |problem| Err({ code: Unavailable, message: "the provider ${endpoint.name}: ${problem}" })
	match remote_asked!(db, endpoint, POST, "call", Json.to_str(Remote.call(endpoint.name, provider, asked))) {
		Ok(body) => {
			answer : Try(Protocol.Answer(Chat.Response), _)
			answer = Json.parse(body)
			answer.map_ok(|answered| Remote.chat_answer(endpoint.name, answered)) ?? unavailable("its answer isn't a chat.v1 answer")
		}
		Err(err) => unavailable(Str.inspect(err))
	}
}

## Forwards a tickets.v1 call to the remote whose ticket or project it
## names, as `forwarded!` does a chat.v1 call, and makes its tickets due,
## so the change shows at the next cycle.
forwarded_tickets! : Sqlite.Db, Remote.Endpoint, Try(Str, [Missing]), Tickets.Request => Try(Protocol.Answer(Tickets.Response), _)
forwarded_tickets! = |db, endpoint, provider, asked| {
	unavailable = |problem| Err({ code: Unavailable, message: "the provider ${endpoint.name}: ${problem}" })
	answer =
		match remote_asked!(db, endpoint, POST, "call", Json.to_str(Remote.tickets_call(endpoint.name, provider, asked))) {
			Ok(body) => {
				parsed : Try(Protocol.Answer(Tickets.Response), _)
				parsed = Json.parse(body)
				parsed.map_ok(|answered| Remote.tickets_answer(endpoint.name, answered)) ?? unavailable("its answer isn't a tickets.v1 answer")
			}
			Err(err) => unavailable(Str.inspect(err))
		}
	Sqlite.execute!({ db, query: "UPDATE remote_topics SET answered_at = 0 WHERE remote = :remote AND capability = 'tickets.v1';", params: { remote: endpoint.name } })?
	Ok(answer)
}

## Forwards a workspaces.v1 Create to the remote whose project it names,
## as `forwarded!` does a chat.v1 call.
forwarded_workspaces! : Sqlite.Db, Remote.Endpoint, Try(Str, [Missing]), Workspaces.Request => Protocol.Answer(Workspaces.Response)
forwarded_workspaces! = |db, endpoint, provider, asked| {
	unavailable = |problem| Err({ code: Unavailable, message: "the provider ${endpoint.name}: ${problem}" })
	match remote_asked!(db, endpoint, POST, "call", Json.to_str(Remote.workspaces_call(endpoint.name, provider, asked))) {
		Ok(body) => {
			answer : Try(Protocol.Answer(Workspaces.Response), _)
			answer = Json.parse(body)
			answer.map_ok(|answered| Remote.workspaces_answer(endpoint.name, answered)) ?? unavailable("its answer isn't a workspaces.v1 answer")
		}
		Err(err) => unavailable(Str.inspect(err))
	}
}

## The body of a remote's 200 answer to `what` under its /liton/v1, within
## `remote_timeout_ms`, asked with the token its host keeps.
remote_asked! : Sqlite.Db, Remote.Endpoint, [GET, POST], Str, Str => Try(Str, _)
remote_asked! = |db, endpoint, method, what, body| {
	asked = Request.from_method(if (method == GET) GET else POST).with_uri("${endpoint.url}/liton/v1/${what}").with_body(body.to_utf8()).with_timeout(TimeoutMilliseconds(remote_timeout_ms.to_u64_wrap()))
	response = Http.send!(remote_signed!(db, endpoint, if (method == GET) asked else asked.add_header("Content-Type", "application/json"))?)?
	if response.status() != 200 {
		return Err(AnsweredStatus(response.status()))
	}
	Str.from_utf8(response.body())
}

## The token `tokens`, LITON_PROVIDER_TOKENS, gives the remote `name`.
remote_token : Str, Str -> Try(Str, [NoToken])
remote_token = |tokens, name|
	tokens.split_on(",").map(|pair| pair.trim()).find_first(|pair| pair.starts_with("${name}=")).map_ok(|pair| pair.drop_prefix("${name}=")).map_err(|_| NoToken)

expect remote_token("peer=abc.def, team=123.456", "team") == Ok("123.456") and remote_token("peer=abc.def", "team") == Err(NoToken)

## Runs each remote's cycle that is due, unless a cached poll's (`Cached`).
remotes_cycle! : Context => Try({}, _)
remotes_cycle! = |context| {
	if context.upstream == Cached {
		return Ok({})
	}
	for endpoint in context.remotes {
		remote_cycle!(context, endpoint)?
	}
	Ok({})
}

## Asks a remote, at most every `remote_interval_ms`, in one poll of its
## /liton/v1, about all that polls watched of it within `interest_ms`, its
## tickets at most every `tickets_interval_ms` (forwarded calls make them
## due at once, see `forwarded_tickets!`), and
## keeps its answers for every client; first its manifest, when the daemon has
## none, it is `remote_manifest_ms` old or the remote was down. Nothing
## watched, no poll. A remote that fails is down: left out of the manifest
## and the lists, its topics `Unavailable`, and asked again after
## `Remote.backoff_ms`. Going down and coming back are logged once.
remote_cycle! : Context, Remote.Endpoint => Try({}, _)
remote_cycle! = |context, endpoint| {
	db = context.db
	now = now_ms!()
	claimed : List({ manifest : Str, manifest_at : I64, failures : I64 })
	claimed = Sqlite.query_many!({ db, query: "UPDATE remotes SET checked_at = :until WHERE name = :name AND checked_at <= :since RETURNING manifest, manifest_at, failures;", params: { name: endpoint.name, until: now + remote_timeout_ms, since: now - context.remote_interval_ms }, limits: Sqlite.default_query_limits })?
	match claimed.first() {
		Err(_) => Ok({})
		Ok(remote) =>
			match asked_remote!(context, endpoint, remote) {
				Ok({}) => {
					if remote.failures > 0 {
						logged!("liton: the provider ${endpoint.name} answers again")
					}
					host_status!(db, endpoint.name, Online, Err(Missing))?
					Sqlite.execute!({ db, query: "UPDATE remotes SET checked_at = :now, failures = 0 WHERE name = :name;", params: { name: endpoint.name, now: now_ms!() } })
				}
				Err(err) => {
					failures = remote.failures + 1
					if remote.failures == 0 {
						logged!("liton: the provider ${endpoint.name} at ${endpoint.url} can't be reached, asking again with backoff: ${Str.inspect(err)}")
					}
					status : Hosts.Status
					status =
						match err {
							AnsweredStatus(401) => Error("it refused the token: pair this daemon with it again")
							AnsweredStatus(code) => Error("it answered ${code.to_str()}")
							NotAManifest | NotAPoll => Error("it doesn't answer as a liton daemon")
							_ => Offline
						}
					host_status!(db, endpoint.name, status, Err(Missing))?
					Sqlite.execute!({ db, query: "UPDATE remotes SET checked_at = :at, failures = :failures WHERE name = :name;", params: { name: endpoint.name, failures, at: now_ms!() + Remote.backoff_ms(failures) - context.remote_interval_ms } })
				}
			}
	}
}

## One cycle's asking of a remote (see `remote_cycle!`).
asked_remote! : Context, Remote.Endpoint, { manifest : Str, manifest_at : I64, failures : I64 } => Try({}, _)
asked_remote! = |context, endpoint, remote| {
	db = context.db
	now = now_ms!()
	manifest =
		if remote.manifest == "" or remote.manifest_at <= now - remote_manifest_ms or remote.failures > 0 {
			fetched : Try(Manifest.Advertised, _)
			fetched = Json.parse(remote_asked!(db, endpoint, GET, "manifest", "")?)
			kept = Json.to_str(fetched.map_err(|_| NotAManifest)?)
			Sqlite.execute!({ db, query: "UPDATE remotes SET manifest = :manifest, manifest_at = :now WHERE name = :name;", params: { name: endpoint.name, manifest: kept, now } })?
			kept
		} else {
			remote.manifest
		}
	advertised : Try(Manifest.Advertised, _)
	advertised = Json.parse(manifest)
	offers = Manifest.capabilities(advertised.map_err(|_| NotAManifest)?)
	wanted : List(Protocol.Wanted)
	wanted = Sqlite.query_many!({ db, query: "SELECT capability, topic, cursor AS after FROM remote_topics WHERE remote = :name AND wanted_at > :since AND (capability != 'tickets.v1' OR answered_at <= :due);", params: { name: endpoint.name, since: now - interest_ms, due: now - context.tickets_interval_ms }, limits: Sqlite.default_query_limits })?
	poll : Protocol.Poll
	poll = { topics: wanted.keep_if(|topic| Capability.from_str(topic.capability).map_ok(|id| offers.contains(id)) ?? Bool.False), cached: Err(Missing) }
	if poll.topics.is_empty() {
		return Ok({})
	}
	polled : Try(Protocol.Polled, _)
	polled = Json.parse(remote_asked!(db, endpoint, POST, "poll", Json.to_str(poll))?)
	for update in polled.map_err(|_| NotAPoll)?.topics {
		kept!(db, endpoint.name, update)?
	}
	Ok({})
}

## Keeps a remote's update of a topic: a timeline's entries as its session's
## in liton, any other topic's last event, and the cursor to ask after next,
## or why the topic can't be followed.
kept! : Sqlite.Db, Str, Protocol.Update => Try({}, _)
kept! = |db, remote, update| {
	now = now_ms!()
	for event in update.events {
		match event {
			Entry(entry) => Sqlite.execute!({ db, query: "INSERT OR IGNORE INTO entries (session_id, sequence, visible_at, event) VALUES (:session_id, :sequence, :now, :event);", params: { session_id: Remote.prefixed(remote, update.topic.drop_prefix("timeline/")), sequence: entry.sequence.to_i64_wrap(), now, event: Json.to_str(entry.event) } })?
			_ => {}
		}
	}
	snapshot =
		match update.events.last() {
			Ok(Entry(_)) | Err(_) => ""
			Ok(event) => Json.to_str(event)
		}
	error =
		match update.error {
			Ok(failed) => Json.to_str(failed)
			Err(Missing) => ""
		}
	Sqlite.execute!({ db, query: "DELETE FROM remote_pending WHERE remote = :remote AND capability = :capability AND topic = :topic;", params: { remote, capability: update.capability, topic: update.topic } })?
	Sqlite.execute!({ db, query: "UPDATE remote_topics SET cursor = :cursor, error = :error, answered_at = :now, event = CASE WHEN :event = '' THEN event ELSE :event END WHERE remote = :remote AND capability = :capability AND topic = :topic;", params: { remote, capability: update.capability, topic: update.topic, cursor: update.cursor, error, now, event: snapshot } })
}

## connections.v1, which the daemon offers itself for its own machine's
## Claude Code, where LITON_CLAUDE names it (see `ClaudeMcp`).
connections_provider : Manifest.Provider
connections_provider = { id: "connections", name: "Claude Code", capabilities: [Capability.connections_v1] }

## Claude Code's command, and the directory its listing and sign-ins are
## kept in, readable by the daemon's user alone.
Claude : { command : Str, directory : Str }

## How often, at most, the daemon asks Claude Code for its servers' states
## while a poll follows them; at once after a change.
connections_interval_ms : I64
connections_interval_ms = 60_000

## How long a sign-in waits for its callback, as `ClaudeMcp.sign_in_script`
## does.
sign_in_ms : I64
sign_in_ms = 600_000

## The servers of the daemon's machine, as its last listing told, asking
## again in the background when due. Until a first listing, none, as
## refreshing.
connections_update! : Context, Claude, Protocol.Wanted => Try(Protocol.Update, _)
connections_update! = |context, claude, wanted| {
	if context.upstream == Ask and !recently_checked!(context.db, "connections", connections_interval_ms)? {
		connections_probed!(claude)?
	}
	match Path.read_utf8!(Path.utf8("${claude.directory}/listing.out")) {
		Err(_) => Ok({ ..Protocol.snapshot(wanted, Connections([])), events: [], cursor: wanted.after, refreshing: Ok(Bool.True) })
		Ok(output) =>
			match ClaudeMcp.listed(connections_provider.id, output) {
				Ok(listed) => Ok(Protocol.snapshot(wanted, Connections(listed)))
				Err(NoListing) => Ok(Protocol.failed(wanted, { code: Unavailable, message: "Claude Code couldn't list its MCP servers: ${ClaudeMcp.complaint(output)}" }))
			}
	}
}

## Asks Claude Code for its servers' states in the background, for the
## topic to show once it answers (`ClaudeMcp.probe_script`).
connections_probed! : Claude => Try({}, _)
connections_probed! = |claude|
	Cmd.new_str("setsid").args_str(["-f", "sh", "-c", ClaudeMcp.probe_script, "sh", claude.command, claude.directory, now_ms!().to_str(), ClaudeMcp.initialize, ClaudeMcp.status_request]).exec_cmd!()

## Answers a connections.v1 call to the daemon's machine.
connections_call! : Context, Claude, Connections.Request => Try(Protocol.Answer(Connections.Response), _)
connections_call! = |context, claude, request| {
	claude_said! = |args, secret| {
		command = Cmd.new_str(claude.command).args_str(args).with_working_dir(Path.utf8(env_or!("HOME", "/"))).with_timeout_millis(30_000)
		match (if (secret == "") command else command.env_str("MCP_CLIENT_SECRET", secret)).exec_output!() {
			Ok(_) => {
				connections_probed!(claude)?
				Ok(Ok(Accepted))
			}
			Err(NonZeroExitCode({ stdout_utf8_lossy, stderr_utf8_lossy, .. })) => Ok(Ok(Rejected(ClaudeMcp.complaint("${stdout_utf8_lossy}\n${stderr_utf8_lossy}"))))
			Err(err) => Ok(Ok(Rejected("Claude Code didn't run: ${Str.inspect(err)}")))
		}
	}
	match request {
		Add(new) =>
			match Connections.added_problem(new) {
				Err(why) => Ok(Ok(Rejected(why)))
				Ok({}) => {
					client = new.client_id.map_ok(|id| ["--client-id", id]) ?? []
					secret = new.client_secret ?? ""
					claude_said!(["mcp", "add", "--scope", "user", "--transport", "http"].concat(client).concat(if (secret == "") [] else ["--client-secret"]).concat([new.name, new.url]), secret)
				}
			}
		Remove({ name }) => if (Connections.name_problem(name).is_ok()) claude_said!(["mcp", "remove", "--scope", "user", name], "") else Ok(Ok(Rejected("there is no server ${name}")))
		SignOut({ name }) => if (Connections.name_problem(name).is_ok()) claude_said!(["mcp", "logout", name], "") else Ok(Ok(Rejected("there is no server ${name}")))
		Refresh => {
			connections_probed!(claude)?
			Ok(Ok(Accepted))
		}
		SignIn({ name, redirect_uri }) => sign_in_started!(context, claude, name, redirect_uri)
		FinishSignIn({ callback_url }) => sign_in_finished!(context, claude, callback_url)
	}
}

## Starts the sign-in of the server `name` in the background, coming back
## to `redirect_uri`, and answers its page once Claude Code tells it, keeping
## its state to find it by when the browser comes back.
sign_in_started! : Context, Claude, Str, Str => Try(Protocol.Answer(Connections.Response), _)
sign_in_started! = |context, claude, name, redirect_uri| {
	db = context.db
	now = now_ms!()
	expired : List({ directory : Str })
	expired = Sqlite.query_many!({ db, query: "DELETE FROM connection_sign_ins WHERE started_at <= :since RETURNING directory;", params: { since: now - sign_in_ms }, limits: Sqlite.default_query_limits })?
	for old in expired {
		_ = Path.delete_all!(Path.utf8(old.directory))
	}
	if !(redirect_uri.starts_with("https://") or redirect_uri.starts_with("http://")) {
		return Ok(Ok(Rejected("a sign-in comes back to an http:// or https:// URL, not \"${redirect_uri}\"")))
	}
	random : { id : Str }
	random = Sqlite.query!({ db, query: "SELECT lower(hex(randomblob(16))) AS id;", params: {}, limits: Sqlite.default_query_limits })?
	directory = "${claude.directory}/sign-in-${random.id}"
	Path.create_dir!(Path.utf8(directory))?
	Cmd.new_str("setsid").args_str(["-f", "sh", "-c", ClaudeMcp.sign_in_script, "sh", claude.command, directory, ClaudeMcp.initialize, ClaudeMcp.authenticate(name, redirect_uri)]).exec_cmd!()?
	answered! = |tries| {
		output = Path.read_utf8!(Path.utf8("${directory}/out")) ?? ""
		match ClaudeMcp.answer(output, "authenticate") {
			Answered(line) => ClaudeMcp.sign_in_page(line).map_err(|_| "Claude Code started no sign-in for ${name}: it may need none")
			Failed(why) => Err(why)
			Waiting if tries == 0 or (Path.is_file!(Path.utf8("${directory}/exited")) ?? Bool.False) => Err(ClaudeMcp.complaint(output))
			Waiting => {
				Sleep.millis!(200)
				answered!(tries - 1)
			}
		}
	}
	match answered!(150) {
		Ok(page) => {
			state = page.state
			Sqlite.execute!({ db, query: "INSERT INTO connection_sign_ins (state, provider, name, directory, redirect_uri, started_at) VALUES (:state, :provider, :name, :directory, :redirect_uri, :now) ON CONFLICT (state) DO NOTHING;", params: { state, provider: connections_provider.id, name, directory, redirect_uri, now } })?
			Ok(Ok(SignInAt({ url: page.url })))
		}
		Err(why) => {
			_ = Path.write_utf8!(Path.utf8("${directory}/callback"), "")
			Ok(Ok(Rejected(why)))
		}
	}
}

## Hands the query of the URL a sign-in's browser came back to, with its
## code, to the sign-in its state names, and answers once Claude Code kept the sign-in, or why not.
sign_in_finished! : Context, Claude, Str => Try(Protocol.Answer(Connections.Response), _)
sign_in_finished! = |context, claude, callback_url| {
	db = context.db
	waiting : List({ name : Str, directory : Str, redirect_uri : Str })
	waiting = match ClaudeMcp.callback_state(callback_url) {
		Ok(state) => Sqlite.query_many!({ db, query: "DELETE FROM connection_sign_ins WHERE state = :state AND started_at > :since RETURNING name, directory, redirect_uri;", params: { state, since: now_ms!() - sign_in_ms }, limits: Sqlite.default_query_limits })?
		Err(NoState) => []
	}
	match waiting {
		[{ name, directory, redirect_uri }] => {
			# Claude Code takes the URL it sent the browser to, as it sent it.
			query = (callback_url.split_first("?") ?? { before: "", after: "" }).after
			Path.write_utf8!(Path.utf8("${directory}/callback.line"), "${ClaudeMcp.callback(name, "${redirect_uri}?${query}")}\n")?
			Path.write_utf8!(Path.utf8("${directory}/callback"), "")?
			finished! = |tries| {
				output = Path.read_utf8!(Path.utf8("${directory}/out")) ?? ""
				match ClaudeMcp.answer(output, "callback") {
					Answered(_) => Ok({})
					Failed(why) => Err(why)
					Waiting if tries == 0 or (Path.is_file!(Path.utf8("${directory}/exited")) ?? Bool.False) => Err(ClaudeMcp.complaint(output))
					Waiting => {
						Sleep.millis!(200)
						finished!(tries - 1)
					}
				}
			}
			outcome = finished!(150)
			connections_probed!(claude)?
			match outcome {
				Ok({}) => Ok(Ok(Accepted))
				Err(why) => Ok(Ok(Rejected(why)))
			}
		}
		_ => Ok(Ok(Rejected("no sign-in is waiting for this callback: it may have taken over 10 minutes, or finished already")))
	}
}

## Answers GET /liton/v1/connections/sign-in/<provider>/<name>: starts the
## sign-in of the server `name` of `provider`, coming back to this daemon's
## callback at the address the browser reached it, and sends the browser to
## its page.
sign_in_page! : Context, Server.Request, List({ name : Str, value : Str }), Str => Try(Response, _)
sign_in_page! = |context, request, headers, rest| {
	redirect_uri = "${ui_address(context, request, headers)}${Connections.callback_path}"
	answer =
		match (rest.split_last("/"), context.claude) {
			(Ok({ before: provider, after: name }), Ok(claude)) if provider == connections_provider.id => connections_call!(context, claude, SignIn({ name, redirect_uri }))?
			_ => Ok(Rejected("no host offers connections as ${rest}"))
		}
	match answer {
		Ok(SignInAt({ url })) => Ok(Response.from_status(302).with_headers([{ name: "Location", value: url }, { name: "Cache-Control", value: "no-store" }]))
		Ok(Rejected(why)) => Ok(text(409, "Couldn't start signing in: ${why}"))
		_ => Ok(text(409, "Couldn't start signing in"))
	}
}

## Answers GET /liton/v1/connections/callback, where a sign-in's page sends
## the browser back: finishes the sign-in its state names and says how it
## went.
sign_in_callback! : Context, Server.Request, List({ name : Str, value : Str }) => Try(Response, _)
sign_in_callback! = |context, request, headers| {
	query =
		match request.target() {
			Resource({ raw_query: Present(raw), .. }) => raw
			_ => ""
		}
	callback_url = "${ui_address(context, request, headers)}${Connections.callback_path}?${query}"
	finished =
		match context.claude {
			Ok(claude) => sign_in_finished!(context, claude, callback_url)?
			Err(Disabled) => Ok(Rejected("this daemon manages no MCP servers"))
		}
	match finished {
		Ok(Accepted) => Ok(text(200, "Signed in. Every agent on this host has it now, in new sessions and those reconnected. You can close this tab.").add_header("Cache-Control", "no-store"))
		Ok(Rejected(why)) => Ok(text(409, "Signing in didn't work: ${why}").add_header("Cache-Control", "no-store"))
		_ => Ok(text(409, "Signing in didn't work"))
	}
}

## hosts.v1, which the daemon offers itself (see `offered`).
hosts_provider : Manifest.Provider
hosts_provider = { id: "hosts", name: "Hosts", capabilities: [Capability.hosts_v1] }

## The context with the hosts enabled now: the liton hosts as its remotes,
## and the Paseo host `paseo` as its Paseo, so a host added, changed or
## switched off counts from the next request.
hosted! : Context => Try(Context, _)
hosted! = |context| {
	rows : List({ name : Str, kind : Str, target : Str, secret : Str })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT name, kind, target, secret FROM hosts WHERE enabled = 1 ORDER BY origin = 'Added', position;", params: {}, limits: Sqlite.default_query_limits })?
	remotes = rows.keep_if(|row| row.kind == "Liton").map(|row| { name: row.name, url: row.target })
	paseo =
		match rows.find_first(|row| row.kind == "Paseo" and row.name == "paseo").map_ok(|row| (Paseo.address(row.target), row.secret)) {
			Ok((Ok({ host, port }), password)) => Ok({ host, port, password })
			_ => Err(Disabled)
		}
	Ok({ ..context, remotes, paseo })
}

## Sets the hosts the environment and the setup name, `seeded`: the Paseo
## host PASEO_* sets, `paseo`, then the remotes, each keeping its label and
## whether it is enabled, and forgets those set so before that they no
## longer name. A host they name takes the place of one added so.
hosts_seeded! : Sqlite.Db, List({ name : Str, kind : Str, target : Str, secret : Str, origin : Str }) => Try({}, _)
hosts_seeded! = |db, seeded| {
	Sqlite.execute!({ db, query: "DELETE FROM hosts WHERE origin != 'Added' AND name NOT IN (SELECT value FROM json_each(:names));", params: { names: Json.to_str(seeded.map(|host| host.name)) } })?
	for (host, position) in seeded.map_with_index(|host, position| (host, position)) {
		Sqlite.execute!({ db, query: "INSERT INTO hosts (name, kind, target, secret, origin, position) VALUES (:name, :kind, :target, :secret, :origin, :position) ON CONFLICT (name) DO UPDATE SET kind = excluded.kind, target = excluded.target, secret = excluded.secret, origin = excluded.origin, position = excluded.position;", params: { name: host.name, kind: host.kind, target: host.target, secret: host.secret, origin: host.origin, position: position.to_i64_wrap() } })?
	}
	Ok({})
}

## The hosts, those the environment and the setup set first, as hosts.v1
## lists them: never with their passwords or tokens.
hosts! : Sqlite.Db => Try(List(Hosts.Host), _)
hosts! = |db| {
	rows : List({ name : Str, kind : Str, target : Str, label : Str, enabled : I64, origin : Str, status : Str, version : Str, online_at : I64 })
	rows = Sqlite.query_many!({ db, query: "SELECT name, kind, target, label, enabled, origin, status, version, online_at FROM hosts ORDER BY origin = 'Added', position;", params: {}, limits: Sqlite.default_query_limits })?
	Ok(
		rows.map(
			|row| {
				status : Try(Hosts.Status, _)
				status = Json.parse(row.status)
				{
					name: row.name,
					kind: if (row.kind == "Liton") Liton else Paseo,
					target: row.target,
					label: row.label,
					enabled: row.enabled != 0,
					status: if (row.enabled == 0) Disabled else status ?? Connecting,
					version: if (row.version == "") Err(Missing) else Ok(row.version),
					last_online: if (row.online_at == 0) Err(Missing) else Ok(Chat.timestamp(row.online_at)),
					origin: match row.origin {
						"Environment" => Environment
						"Setup" => Setup
						_ => Added
					},
				}
			},
		),
	)
}

## Answers a hosts.v1 request, each change at once (see `hosted!`). A
## changed target, password or switch starts the host's status afresh.
hosts_call! : Sqlite.Db, Hosts.Request => Try(Protocol.Answer(Hosts.Response), _)
hosts_call! = |db, asked| {
	known = hosts!(db)?
	host_named = |name| known.find_first(|host| host.name == name).map_err(|_| { code: NotFound, message: "no host ${name}" })
	match asked {
		ListHosts => Ok(Ok(Hosts(known)))
		AddHost(new) =>
			match Hosts.added_problem(known, new) {
				Err(why) => Ok(Ok(Rejected(why)))
				Ok({}) if new.kind == Paseo and new.name != "paseo" => Ok(Ok(Rejected("liton connects to one Paseo host for now, called paseo")))
				Ok({}) => {
					Sqlite.execute!({ db, query: "INSERT INTO hosts (name, kind, target, label, secret, origin, position) VALUES (:name, :kind, :target, :label, :secret, 'Added', (SELECT coalesce(max(position), 0) + 1 FROM hosts));", params: { name: new.name, kind: if (new.kind == Liton) "Liton" else "Paseo", target: new.target, label: new.label, secret: new.password } })?
					Sqlite.execute!({ db, query: "INSERT OR IGNORE INTO remotes (name) SELECT name FROM hosts WHERE name = :name AND kind = 'Liton';", params: { name: new.name } })?
					Ok(Ok(Accepted))
				}
			}
		UpdateHost(change) =>
			match host_named(change.name) {
				Err(error) => Ok(Err(error))
				Ok(host) =>
					match Hosts.changed_problem(host, change) {
						Err(why) => Ok(Ok(Rejected(why)))
						Ok({}) => {
							afresh = change.target.is_ok() or change.password.is_ok()
							Sqlite.execute!({ db, query: "UPDATE hosts SET target = :target, label = :label, secret = CASE WHEN :replace = 1 THEN :secret ELSE secret END, status = CASE WHEN :afresh = 1 THEN '' ELSE status END WHERE name = :name;", params: { name: host.name, target: change.target ?? host.target, label: change.label ?? host.label, replace: if (change.password.is_ok()) 1.I64 else 0, secret: change.password ?? "", afresh: if (afresh) 1.I64 else 0 } })?
							host_restarted!(db, host, afresh)?
							Ok(Ok(Accepted))
						}
					}
			}
		RemoveHost({ name }) =>
			match host_named(name).map_ok(|host| (host, Hosts.removed_problem(host))) {
				Err(error) => Ok(Err(error))
				Ok((_, Err(why))) => Ok(Ok(Rejected(why)))
				Ok((host, Ok({}))) => {
					Sqlite.execute!({ db, query: "DELETE FROM hosts WHERE name = :name;", params: { name } })?
					Sqlite.execute!({ db, query: "DELETE FROM remotes WHERE name = :name;", params: { name } })?
					Sqlite.execute!({ db, query: "DELETE FROM remote_topics WHERE remote = :name;", params: { name } })?
					Sqlite.execute!({ db, query: "DELETE FROM remote_pending WHERE remote = :name;", params: { name } })?
					host_restarted!(db, host, Bool.True)?
					Ok(Ok(Accepted))
				}
			}
		SetEnabled({ name, enabled }) =>
			match host_named(name) {
				Err(error) => Ok(Err(error))
				Ok(host) => {
					Sqlite.execute!({ db, query: "UPDATE hosts SET enabled = :enabled, status = '' WHERE name = :name;", params: { name, enabled: if (enabled) 1.I64 else 0 } })?
					host_restarted!(db, host, Bool.True)?
					Ok(Ok(Accepted))
				}
			}
	}
}

## Notes how the host `name` was found: `Online` now, with the version it
## told, if any, or else why not.
host_status! : Sqlite.Db, Str, Hosts.Status, Try(Str, [Missing]) => Try({}, _)
host_status! = |db, name, status, version| {
	online = if (status == Online) now_ms!() else 0
	Sqlite.execute!({ db, query: "UPDATE hosts SET status = :status, version = CASE WHEN :version = '' THEN version ELSE :version END, online_at = max(online_at, :online) WHERE name = :name;", params: { name, status: Json.to_str(status), version: version ?? "", online } })
}

## Forgets that the Paseo host `paseo` refused liton, when it changed, so
## the next cycle asks it at once rather than waiting.
host_restarted! : Sqlite.Db, Hosts.Host, Bool => Try({}, _)
host_restarted! = |db, host, changed|
	if (changed and host.kind == Paseo) Sqlite.execute!({ db, query: "DELETE FROM paseo_listings WHERE what = 'refusal';", params: {} }) else Ok({})

## Makes the database `path`, with SQLite's journal beside it, readable and
## writable by the daemon's user alone (0600), as it keeps the hosts'
## passwords and tokens, creating it empty first so it is never open to
## others. FIXME: basic-webserver can't set a file's mode, so this runs
## chmod until it can.
kept_private! : Str => Try({}, _)
kept_private! = |path| {
	if !(Path.exists!(Path.utf8(path)) ?? Bool.False) {
		Path.write_bytes!(Path.utf8(path), [])?
	}
	var $files = []
	for file in [path, "${path}-wal", "${path}-shm"] {
		if Path.exists!(Path.utf8(file)) ?? Bool.False {
			$files = $files.append(file)
		}
	}
	Cmd.exec_str!("chmod", ["600"].concat($files))
}

## Where clients post an utterance's audio, `<utterance_id>/<seq>` after it.
audio_route : Str
audio_route = "/liton/v1/audio/voice.v1/"

## Where a browser starts a server's sign-in, by its provider and name after
## it (connections.v1).
connections_route : Str
connections_route = "/liton/v1/connections/sign-in/"

## Claude Code's command LITON_CLAUDE names, and `directory`, made readable
## by the daemon's user alone, to keep its listing and sign-ins in; unset
## or `off`, the daemon manages no MCP servers.
claude_kept! : Str, Str => Try(Try(Claude, [Disabled]), Str)
claude_kept! = |command, directory|
	if ["", "off"].contains(command.trim()) {
		Ok(Err(Disabled))
	} else {
		match Cmd.exec_str!("sh", ["-c", "mkdir -p \"$1\" && chmod 700 \"$1\"", "sh", directory]) {
			Ok({}) => Ok(Ok({ command: command.trim(), directory }))
			_ => Err("liton: can't make ${directory}, for Claude Code's MCP servers (LITON_CONNECTIONS_DIR)")
		}
	}

## Where clients get a file a message was sent with, by its id after it.
attachments_route : Str
attachments_route = "/liton/v1/attachments/"

## Where the daemon serves the files messages of its rooms carry, by id.
room_files_route : Str
room_files_route = "/liton/v1/room-files/"

## The most a chunk of audio may hold: a 1 s chunk is 32,000 bytes.
chunk_limit_bytes : U64
chunk_limit_bytes = 64 * 1024

## How long the daemon keeps an utterance's audio and transcript.
utterance_ms : I64
utterance_ms = 600_000

## How often, at most, the daemon asks the speech engine whether it is up.
speech_status_ms : I64
speech_status_ms = 5_000

## Answers a chunk of an utterance's audio, raw 16 kHz 16-bit mono PCM: keeps
## it, unless a chunk of its seq is kept already, and acks those kept. One
## over `chunk_limit_bytes` is answered 413.
audio_chunk! : Context, Server.Request, Str => Try(Response, _)
audio_chunk! = |context, request, rest| {
	answered = |answer| {
		typed : Protocol.Answer(Voice.Acked)
		typed = answer
		json(Json.to_str(typed))
	}
	match (context.speech, Voice.chunk(rest)) {
		(Err(Disabled), _) => Ok(answered(Err({ code: Unsupported, message: "the daemon offers no voice.v1" })))
		(_, Err(problem)) => Ok(answered(Err({ code: BadRequest, message: problem })))
		(_, Ok({ utterance_id, seq })) =>
			match request.body().with_limit(chunk_limit_bytes).read_all!() {
				Err(RequestBodyErr(TooLarge(_))) => Ok(answered(Err({ code: BadRequest, message: "a chunk holds at most ${chunk_limit_bytes.to_str()} bytes" })).with_status(413))
				Err(err) => Err(err)
				Ok(pcm) if pcm.len() % 2 == 1 => Ok(answered(Err({ code: BadRequest, message: "a chunk holds 16-bit samples, an even number of bytes" })))
				Ok(pcm) => {
					db = context.db
					now = now_ms!()
					expired!(db, now)?
					Sqlite.execute!({ db, query: "INSERT OR IGNORE INTO voice_chunks (utterance_id, seq, pcm, at) VALUES (:utterance_id, :seq, :pcm, :now);", params: { utterance_id, seq: seq.to_i64_wrap(), pcm: Sqlite.Blob.from_bytes(pcm), now } })?
					Ok(answered(Ok(Voice.acked(chunks_held!(db, utterance_id)?))))
				}
			}
	}
}

## Drops the audio and transcripts older than `utterance_ms`.
expired! : Sqlite.Db, I64 => Try({}, _)
expired! = |db, now| {
	Sqlite.execute!({ db, query: "DELETE FROM voice_chunks WHERE at <= :since;", params: { since: now - utterance_ms } })?
	Sqlite.execute!({ db, query: "DELETE FROM voice_transcripts WHERE at <= :since;", params: { since: now - utterance_ms } })
}

## The seqs of an utterance's chunks kept, in order.
chunks_held! : Sqlite.Db, Str => Try(List(U64), _)
chunks_held! = |db, utterance_id| {
	rows : List({ seq : I64 })
	rows = Sqlite.query_many!({ db, query: "SELECT seq FROM voice_chunks WHERE utterance_id = :utterance_id ORDER BY seq;", params: { utterance_id }, limits: Sqlite.default_query_limits })?
	Ok(rows.map(|row| row.seq.to_u64_wrap()))
}

## Answers a voice.v1 request. `Finish` transcribes the chunks from 0 to its
## `last_seq` once all are kept, then keeps the transcript in place of the
## audio, so a `Finish` asked again answers the same.
voice_call! : Context, LocalSpeech.Engine, Voice.Request => Try(Protocol.Answer(Voice.Response), _)
voice_call! = |context, engine, asked| {
	db = context.db
	match asked {
		Begin(_) =>
			match speech_status!(context)? {
				Ready => Ok(Ok(Accepted))
				Loading => Ok(Err({ code: Unavailable, message: "${LocalSpeech.named(engine)} is loading its model" }))
				Down(reason) => Ok(Err({ code: Unavailable, message: reason }))
			}
		Cancel({ utterance_id }) => {
			Sqlite.execute!({ db, query: "DELETE FROM voice_chunks WHERE utterance_id = :utterance_id;", params: { utterance_id } })?
			Ok(Ok(Accepted))
		}
		Finish({ last_seq, .. }) if last_seq >= Voice.max_chunks => Ok(Err({ code: BadRequest, message: "an utterance has at most ${Voice.max_chunks.to_str()} chunks" }))
		Finish({ utterance_id, last_seq }) => {
			expired!(db, now_ms!())?
			kept : List({ text : Str })
			kept = Sqlite.query_many!({ db, query: "SELECT text FROM voice_transcripts WHERE utterance_id = :utterance_id;", params: { utterance_id }, limits: Sqlite.default_query_limits })?
			count = Voice.contiguous(chunks_held!(db, utterance_id)?)
			match kept.first() {
				Ok({ text: transcript }) => Ok(Ok(Transcript({ text: transcript })))
				Err(_) if count <= last_seq => Ok(Ok(Missing({ from_seq: count })))
				Err(_) => {
					rows : List({ pcm : Sqlite.Blob })
					rows = Sqlite.query_many!({ db, query: "SELECT pcm FROM voice_chunks WHERE utterance_id = :utterance_id AND seq <= :last_seq ORDER BY seq;", params: { utterance_id, last_seq: last_seq.to_i64_wrap() }, limits: { ..Sqlite.default_query_limits, max_bytes: Voice.max_chunks * chunk_limit_bytes } })?
					match transcribed!(engine, rows.fold([], |pcm, row| pcm.concat(row.pcm.to_bytes()))) {
						Ok(transcript) => {
							Sqlite.execute!({ db, query: "INSERT OR REPLACE INTO voice_transcripts (utterance_id, text, at) VALUES (:utterance_id, :text, :now);", params: { utterance_id, text: transcript, now: now_ms!() } })?
							Sqlite.execute!({ db, query: "DELETE FROM voice_chunks WHERE utterance_id = :utterance_id;", params: { utterance_id } })?
							Ok(Ok(Transcript({ text: transcript })))
						}
						Err(err) => Ok(Err({ code: Unavailable, message: "${LocalSpeech.named(engine)}: ${Str.inspect(err)}" }))
					}
				}
			}
		}
	}
}

## The engine's transcript of an utterance.
transcribed! : LocalSpeech.Engine, List(U8) => Try(Str, _)
transcribed! = |engine, pcm|
	match engine {
		Sherpa(address) => {
			connection = sherpa_connected!(address)?
			connection.write!(WebSocket.frame(Binary, LocalSpeech.samples(pcm), websocket_mask))?
			answer = message!(connection, [])?
			_ = connection.write!(WebSocket.text("Done", websocket_mask))
			_ = connection.write!(WebSocket.close(websocket_mask))
			LocalSpeech.sherpa_text(answer)
		}
		Whisper(url) => {
			{ content_type, body } = LocalSpeech.inference(pcm)
			response = Http.send!(Request.from_method(POST).with_uri("${url}/inference").with_body(body).add_header("Content-Type", content_type).with_timeout(TimeoutMilliseconds(60_000)))?
			if response.status() != 200 {
				return Err(AnsweredStatus(response.status()))
			}
			LocalSpeech.whisper_text(Str.from_utf8(response.body())?)
		}
	}

## A WebSocket connection to sherpa-onnx's server.
sherpa_connected! : { host : Str, port : U16, path : Str } => Try(Tcp.Connection, _)
sherpa_connected! = |{ host, port, path }| {
	connection = Tcp.connect!(host, port)?
	connection.write_utf8!(WebSocket.handshake({ host, port, path, protocol: "liton", key: "bGl0b24tZGFlbW9uLWtleQ==" }))?
	status_line = connection.read_line!()?
	if !WebSocket.accepted(status_line) {
		return Err(HandshakeRefused(status_line.trim()))
	}
	skip_headers!(connection)?
	Ok(connection)
}

## Whether the speech engine is up, asked at most every `speech_status_ms`.
speech_status! : Context => Try(Voice.Engine, _)
speech_status! = |context|
	match context.speech {
		Err(Disabled) => Ok(Down("LITON_STT names no speech engine"))
		Ok(engine) => {
			named = LocalSpeech.named(engine)
			now = now_ms!()
			rows : List({ status : Str })
			rows = Sqlite.query_many!({ db: context.db, query: "SELECT status FROM voice_status WHERE engine = :named AND checked_at > :since;", params: { named, since: now - speech_status_ms }, limits: Sqlite.default_query_limits })?
			known : Try(Voice.Engine, _)
			known = Json.parse(rows.first().map_ok(|row| row.status) ?? "")
			match known {
				Ok(status) => Ok(status)
				Err(_) => {
					status =
						match engine {
							Sherpa(address) =>
								match sherpa_connected!(address) {
									Ok(connection) => {
										_ = connection.write!(WebSocket.close(websocket_mask))
										Ready
									}
									Err(err) => Down("${named} can't be reached: ${Str.inspect(err)}")
								}
							Whisper(url) =>
								match Http.send!(Request.from_method(GET).with_uri("${url}/health").with_timeout(TimeoutMilliseconds(2_000))) {
									Ok(response) if response.status() == 200 => Ready
									Ok(response) if response.status() == 503 => Loading
									Ok(response) => Down("${named} answered ${response.status().to_str()}")
									Err(err) => Down("${named} can't be reached: ${Str.inspect(err)}")
								}
						}
					Sqlite.execute!({ db: context.db, query: "INSERT OR REPLACE INTO voice_status (engine, status, checked_at) VALUES (:named, :status, :now);", params: { named, status: Json.to_str(status), now } })?
					Ok(status)
				}
			}
		}
	}

expect transformers_named(["needs-you", " attention", ""]).map_ok(|parts| parts.map(|part| part.id)) == Ok(["attention", "needs-you"]) and transformers_named(["attention", "nope"]).is_err()

## Gives a database without room events the mock rooms' seed events
## (providers/mock/MockRooms.roc).
mock_rooms_seeded! : Sqlite.Db => Try({}, _)
mock_rooms_seeded! = |db| {
	count : { count : I64 }
	count = Sqlite.query!({ db, query: "SELECT count(*) AS count FROM room_events;", params: {}, limits: Sqlite.default_query_limits })?
	if count.count == 0 {
		for room in MockRooms.rooms {
			room_events_inserted!(db, room.id, 1, MockRooms.seed(room.id).map(|event| { delay_ms: 0, event }), 0)?
		}
	}
	Ok({})
}

## Stores the mock's `scheduled` events of a room from sequence `first`,
## each shown its delay after `start`.
room_events_inserted! : Sqlite.Db, Str, U64, List(MockRooms.Scheduled), I64 => Try({}, _)
room_events_inserted! = |db, room_id, first, scheduled, start| {
	for ({ delay_ms, event }, index) in scheduled.map_with_index(|item, index| (item, index)) {
		Sqlite.execute!({ db, query: "INSERT INTO room_events (room_id, sequence, visible_at, event) VALUES (:room_id, :sequence, :visible_at, :event);", params: { room_id, sequence: (first + index).to_i64_wrap(), visible_at: start + delay_ms.to_i64_wrap(), event: Json.to_str(event) } })?
	}
	Ok({})
}

## A mock room's events visible now, in order.
room_log! : Sqlite.Db, Str => Try(List(Rooms.Entry), _)
room_log! = |db, room_id| {
	rows : List({ sequence : I64, event : Str })
	rows = Sqlite.query_many!({ db, query: "SELECT sequence, event FROM room_events WHERE room_id = :room_id AND visible_at <= :now ORDER BY sequence;", params: { room_id, now: now_ms!() }, limits: Sqlite.default_query_limits })?
	rows.map_try(
		|row| {
			event : Try(Rooms.Event, _)
			event = Json.parse(row.event)
			Ok({ sequence: row.sequence.to_u64_wrap(), event: event? })
		},
	)
}

## The mock's rooms, each joined or left as you last did, and as recent as
## its last message visible.
mock_rooms! : Sqlite.Db => Try(List(Rooms.Room), _)
mock_rooms! = |db| {
	joins : List({ room_id : Str, joined : I64 })
	joins = Sqlite.query_many!({ db, query: "SELECT room_id, joined FROM room_joins;", params: {}, limits: Sqlite.default_query_limits })?
	var $rooms = []
	for room in MockRooms.rooms {
		posted = Rooms.messages(room_log!(db, room.id)?)
		joined = joins.find_first(|row| row.room_id == room.id).map_ok(|row| row.joined == 1) ?? room.joined
		$rooms = $rooms.append({ ..room, joined, updated: posted.last().map_ok(|last| last.time).map_err(|_| Missing) })
	}
	Ok($rooms)
}

## The rooms the daemon keeps in its tables (`RoomStore`).
rooms_provider : Manifest.Provider
rooms_provider = { id: RoomStore.provider, name: "Rooms", capabilities: [Capability.rooms_v1] }

## The tickets the daemon keeps itself, which it always offers.
tickets_provider : Manifest.Provider
tickets_provider = { id: TicketStore.provider, name: "Tickets", capabilities: [Capability.tickets_v1] }

## A room's row.
RoomRow : { id : Str, name : Str, about : Str, kind : Str, private : I64, open : I64, archived : I64 }

## A message's row.
MessageRow : { id : Str, room_id : Str, author : Str, text : Str, root : Str, parent : Str, created_at : I64 }

## The room a row keeps.
kept_of : RoomRow -> RoomStore.Kept
kept_of = |row| { id: row.id, name: row.name, about: row.about, kind: row.kind, private: row.private == 1, open: row.open == 1, archived: row.archived == 1 }

## The room of the id `room_id`, if the daemon keeps one.
kept_room! : Sqlite.Db, Str => Try(Try(RoomStore.Kept, [NoRoom]), _)
kept_room! = |db, room_id| {
	found : List(RoomRow)
	found = Sqlite.query_many!({ db, query: "SELECT id, name, about, kind, private, open, archived FROM rooms WHERE id = :room_id;", params: { room_id }, limits: Sqlite.default_query_limits })?
	Ok(found.first().map_ok(kept_of).map_err(|_| NoRoom))
}

## The rooms the person asking sees, as they see them: those not archived,
## or if `archived` those archived, that are public or that they are a
## member of, or every one to an operator. A room they are a member of
## counts what they haven't seen (`unread_by_person`): its top level's
## messages, and the messages for them (`for_person`) anywhere in it, by
## thread too.
kept_rooms! : Context, Bool => Try(List(Rooms.Room), _)
kept_rooms! = |{ db, person, access, .. }, archived| {
	rows : List({ id : Str, name : Str, about : Str, kind : Str, private : I64, open : I64, archived : I64, joined : I64, updated : I64, messages : I64, mentions : I64 })
	rows = Sqlite.query_many!({ db, query: "SELECT id, name, about, kind, private, open, archived, EXISTS (SELECT 1 FROM members WHERE members.room_id = rooms.id AND person_id = :person) AS joined, coalesce((SELECT max(created_at) FROM messages WHERE messages.room_id = rooms.id), 0) AS updated, (SELECT count(*) FROM messages AS said WHERE said.room_id = rooms.id AND said.root = '' AND ${unread_by_person}) AS messages, (SELECT count(*) FROM messages AS said WHERE said.room_id = rooms.id AND ${unread_by_person} AND ${for_person}) AS mentions FROM rooms WHERE archived = :archived AND (private = 0 OR :operator = 1 OR EXISTS (SELECT 1 FROM members WHERE members.room_id = rooms.id AND person_id = :person)) ORDER BY created_at, id;", params: { person, archived: if (archived) 1.I64 else 0, operator: if (access == Operator) 1.I64 else 0 }, limits: Sqlite.default_query_limits })?
	threads : List({ room_id : Str, root : Str, mentions : I64 })
	threads = Sqlite.query_many!({ db, query: "SELECT said.room_id AS room_id, said.root AS root, count(*) AS mentions FROM messages AS said WHERE said.root != '' AND said.room_id IN (SELECT room_id FROM members WHERE person_id = :person) AND ${unread_by_person} AND ${for_person} GROUP BY said.room_id, said.root ORDER BY min(said.rowid);", params: { person }, limits: Sqlite.default_query_limits })?
	Ok(
		rows.map(
			|row| {
				room = RoomStore.room(kept_of({ id: row.id, name: row.name, about: row.about, kind: row.kind, private: row.private, open: row.open, archived: row.archived }), { joined: row.joined == 1, updated: if (row.updated == 0) Err(Missing) else Ok(Chat.timestamp(row.updated)), me: person })
				if row.joined == 1 {
					{ ..room, unread: Counted({ messages: row.messages.to_u32_wrap(), mentions: row.mentions.to_u32_wrap() }), unread_threads: Ok(threads.keep_if(|thread| thread.room_id == row.id).map(|thread| { root: thread.root, mentions: thread.mentions.to_u32_wrap() })) }
				} else {
					room
				}
			},
		),
	)
}

## Whether the message `said` is unread by the person `:person`: someone
## else's, not deleted, posted since they joined its room and after what
## they last saw where it is, its room's top level or its thread
## (`room_reads`).
unread_by_person : Str
unread_by_person = "said.author != :person AND said.deleted_at = 0 AND said.created_at >= coalesce((SELECT added_at FROM members WHERE members.room_id = said.room_id AND members.person_id = :person), 0) AND said.rowid > coalesce((SELECT read_through FROM room_reads WHERE room_reads.person_id = :person AND room_reads.room_id = said.room_id AND room_reads.root = said.root), 0)"

## Whether the message `said` is for the person `:person`: it mentions
## them, or it is an agent's reply in a thread they started or mentioned
## that agent in, as an agent's answer to them is.
for_person : Str
for_person = "(EXISTS (SELECT 1 FROM mentions WHERE mentions.message_id = said.id AND mentions.person_id = :person) OR (said.root != '' AND said.author IN (SELECT person_id FROM room_agents) AND EXISTS (SELECT 1 FROM messages AS asked WHERE asked.room_id = said.room_id AND asked.author = :person AND (asked.id = said.root OR (asked.root = said.root AND EXISTS (SELECT 1 FROM mentions WHERE mentions.message_id = asked.id AND mentions.person_id = said.author))))))"

## What the person asking is of the room `room_id`: an operator of the box,
## a member, an admin.
asker! : Context, Str => Try(RoomStore.Asker, _)
asker! = |context, room_id| {
	membership : List({ admin : I64 })
	membership = Sqlite.query_many!({ db: context.db, query: "SELECT admin FROM members WHERE room_id = :room_id AND person_id = :person;", params: { room_id, person: context.person }, limits: Sqlite.default_query_limits })?
	Ok({ operator: context.access == Operator, member: !membership.is_empty(), admin: membership.any(|row| row.admin == 1) })
}

## Keeps the files `files` for the next message `author` posts in the
## room `room_id`, in the thread of `root` ("" for the top level), which
## carries them (`message_posted!`); or answers why one isn't taken.
room_files_kept! : Sqlite.Transaction, Str, { author : Str, root : Str }, List(Chat.Attachment) => Try(Try({}, Str), _)
room_files_kept! = |transaction, room_id, { author, root }, files| {
	now = now_ms!()
	for (file, position) in files.map_with_index(|file, position| (file, position)) {
		match RoomStore.upload(file) {
			Err(why) => return Ok(Err(why))
			Ok({ name, mime_type, bytes }) => transaction.execute!({ query: "INSERT INTO room_files (id, room_id, root, author, position, name, mime_type, size, bytes, created_at) VALUES (lower(hex(randomblob(16))), :room_id, :root, :author, :position, :name, :mime_type, :size, :bytes, :now);", params: { room_id, root, author, position: position.to_i64_wrap(), name, mime_type, size: bytes.len().to_i64_wrap(), bytes: Sqlite.Blob.from_bytes(bytes), now } })?
		}
	}
	Ok(Ok({}))
}

## Answers GET /liton/v1/room-files/<id>: a file a message of a room
## carries, to whoever sees the room, as its type, which never changes:
## an image to show, anything else to download by its name. Its own
## scripts, as an SVG's, don't run. GET /liton/v1/room-files/<id>/preview
## shows it in place (`Documents.preview`): a PDF as itself, in the
## browser's viewer, which a sandboxed page can't open, so only pages of
## this site may frame it; anything else as a page of HTML, sandboxed.
room_file! : Context, Str => Try(Response, _)
room_file! = |context, asked| {
	(id, previewed) = if (asked.ends_with("/preview")) (asked.drop_suffix("/preview"), Bool.True) else (asked, Bool.False)
	strict = "default-src 'none'; style-src 'unsafe-inline'; sandbox"
	served = |type, disposition, policy, bytes| Ok(Response.from_status(200).with_headers([{ name: "Content-Type", value: type }, { name: "Content-Disposition", value: disposition }, { name: "Cache-Control", value: "private, max-age=31536000, immutable" }, { name: "X-Content-Type-Options", value: "nosniff" }, { name: "Content-Security-Policy", value: policy }]).with_body(bytes))
	match room_file_seen!(context, id)? {
		Err(why) => Ok(text(404, why))
		Ok(file) if previewed =>
			match Documents.preview(file) {
				Itself if Documents.kind_of(file.name, file.mime_type) == Pdf => served("application/pdf", "inline", "frame-ancestors 'self'", file.bytes)
				Itself => served(file.mime_type, "inline", strict, file.bytes)
				Page(html) => served("text/html; charset=utf-8", "inline", strict, html.to_utf8())
				Unpreviewable(why) => Ok(text(415, why))
			}
		Ok(file) => {
			shown = file.mime_type.starts_with("image/") and !file.mime_type.starts_with("image/svg")
			served(file.mime_type, if (shown) "inline" else "attachment; filename=\"${header_file_name(file.name)}\"", strict, file.bytes)
		}
	}
}

## A file's name as Content-Disposition quotes it: without quotes,
## backslashes or control characters, which would end the header or the
## name early, and "file" if nothing is left.
header_file_name : Str -> Str
header_file_name = |name| {
	kept = Str.from_utf8_lossy(name.to_utf8().drop_if(|byte| byte < 32 or byte == 127 or byte == '"' or byte == '\\')).trim()
	if (kept == "") "file" else kept
}

expect header_file_name("quote \"final\".pdf") == "quote final.pdf" and header_file_name("a\r\nSet-Cookie: x.txt") == "aSet-Cookie: x.txt" and header_file_name("\"") == "file" and header_file_name("Präsentation.pptx") == "Präsentation.pptx"

## Answers GET /liton/v1/workspace-files/<context>/<path> (`Files.address`):
## a file of a context's workspace as its provider reads it, within the
## workspace, of `file_limit_bytes` at most, to download by its name; with
## `?open`, as a browser shows it (`workspace_file_served`). A remote's
## workspace's comes from the remote.
workspace_file! : Context, Str, Bool => Try(Response, _)
workspace_file! = |context, asked, opened|
	match Files.addressed(asked) {
		Err(NotAddress) => Ok(text(404, "no such file"))
		Ok({ path, .. }) if Files.linked(path) != Ok(path) => Ok(text(404, "${path} is not a path within a workspace"))
		Ok({ context: focus, path }) =>
			match Remote.routed(context.remotes, Contents({ context: focus, path })) {
				Ok({ endpoint, subject: Contents(theirs) }) => remote_file!(context, endpoint, "${Files.address(theirs.context, theirs.path)}${if (opened) "?open" else ""}")
				_ =>
					match workspace_bytes!(context, focus, path)? {
						Ok(file) if file.bytes.len() <= context.file_limit_bytes => Ok(workspace_file_served(file, opened))
						Ok(file) => Ok(text(413, "${path} holds ${file.bytes.len().to_str()} bytes, more than the ${context.file_limit_bytes.to_str()} the daemon serves"))
						Err(TooLarge(size)) => Ok(text(413, "${path} holds ${size.to_str()} bytes, more than the ${context.file_limit_bytes.to_str()} the daemon serves"))
						Err(Unreadable(why)) => Ok(text(404, why))
					}
			}
	}

## The file at `path` of a context's workspace, its name, type and bytes:
## the mock's, or Paseo's, which refuses a path out of the workspace,
## through `..` or a link, and is asked for no more than `file_limit_bytes`.
workspace_bytes! : Context, Focus.Id, Str => Try(Try({ name : Str, mime_type : Str, bytes : List(U8) }, [TooLarge(U64), Unreadable(Str)]), _)
workspace_bytes! = |context, focus, path| {
	name = path.split_last("/").map_ok(|parts| parts.after) ?? path
	match (located!(context, focus)?, context.paseo) {
		(MockWorkspace(_), _) => Ok(Mock.bytes(path).map_ok(|bytes| { name, mime_type: workspace_file_type(name), bytes }).map_err(|_| Unreadable("no file ${path}")))
		(PaseoDirectory(directory), Ok(daemon)) => {
			{ connection, .. } = connected!(daemon, "liton-daemon-writes")?
			request_id = "download-${now_ms!().to_str()}"
			given = PaseoFiles.download_answer(exchange!(connection, PaseoFiles.download_request(directory, path, request_id), request_id)?, request_id)
			_ = connection.write!(WebSocket.close(websocket_mask))
			match given {
				Err(Refused(why)) => Ok(Err(Unreadable(why)))
				Err(err) => Err(err)
				Ok({ size, .. }) if size > context.file_limit_bytes => Ok(Err(TooLarge(size)))
				Ok({ token, name: kept_name, mime_type, .. }) => {
					host = if (daemon.host.contains(":")) "[${daemon.host}]" else daemon.host
					response = Http.send_with!(Request.from_method(GET).with_uri("http://${host}:${daemon.port.to_str()}/api/files/download?token=${token}").with_timeout(TimeoutMilliseconds(60_000)), Http.default_config.with_max_response_bytes(context.file_limit_bytes))?
					Ok(if (response.status() == 200) Ok({ name: kept_name, mime_type, bytes: response.body() }) else Err(Unreadable("Paseo answered ${response.status().to_str()} for ${path}")))
				}
			}
		}
		_ => Ok(Err(Unreadable("${Focus.to_str(focus)} has no workspace here")))
	}
}

## A file as a remote serves it at `address`, with the headers that say
## how to show it, the remote asked with the token its host keeps.
remote_file! : Context, Remote.Endpoint, Str => Try(Response, _)
remote_file! = |context, endpoint, address| {
	asked = Request.from_method(GET).with_uri("${endpoint.url}${address}").with_timeout(TimeoutMilliseconds(60_000))
	match Http.send_with!(remote_signed!(context.db, endpoint, asked)?, Http.default_config.with_max_response_bytes(context.file_limit_bytes)) {
		Ok(response) => {
			kept = response.headers().keep_if(|header| ["content-type", "content-disposition", "content-security-policy", "x-content-type-options", "cache-control"].contains(header.name.with_ascii_lowercased()))
			Ok(Response.from_status(response.status()).with_headers(kept).with_body(response.body()))
		}
		Err(err) => Ok(text(502, "the provider ${endpoint.name} didn't send the file: ${Str.inspect(err)}"))
	}
}

## `asked` with the token the remote's host keeps, if any.
remote_signed! : Sqlite.Db, Remote.Endpoint, Request => Try(Request, _)
remote_signed! = |db, endpoint, asked| {
	kept : List({ secret : Str })
	kept = Sqlite.query_many!({ db, query: "SELECT secret FROM hosts WHERE name = :name;", params: { name: endpoint.name }, limits: Sqlite.default_query_limits })?
	Ok(
		match kept.first() {
			Ok({ secret }) if secret != "" => asked.add_header("Authorization", "Bearer ${secret}")
			_ => asked
		},
	)
}

## A workspace's file's type by its name, where its provider tells none.
workspace_file_type : Str -> Str
workspace_file_type = |name|
	match Files.shown(name) {
		Page => "text/html"
		Pdf => "application/pdf"
		Image(type) => type
		Text => "text/plain; charset=utf-8"
		Download => "application/octet-stream"
	}

## A workspace's file as `workspace_file!` answers it: to download by its
## name, or `opened` as a browser shows it (`Files.shown`), else still to
## download. A page runs sandboxed, in an origin of its own, so its scripts
## reach nothing of liton's; a PDF shows in the browser's viewer, which
## won't open sandboxed; an image or text shows as itself, no script run.
## Never cached, as a workspace's files change.
workspace_file_served : { name : Str, mime_type : Str, bytes : List(U8) }, Bool -> Response
workspace_file_served = |{ name, mime_type, bytes }, opened| {
	strict = "default-src 'none'; style-src 'unsafe-inline'; sandbox"
	shown = if (opened) Files.shown(name) else Download
	(type, disposition, policy) =
		match shown {
			Page => ("text/html", "inline", "sandbox allow-scripts allow-popups allow-modals")
			Pdf => ("application/pdf", "inline", "frame-ancestors 'self'")
			Image(image_type) => (image_type, "inline", strict)
			Text => ("text/plain; charset=utf-8", "inline", strict)
			Download => (mime_type, "attachment; filename=\"${header_file_name(name)}\"", strict)
		}
	Response.from_status(200).with_headers([{ name: "Content-Type", value: type }, { name: "Content-Disposition", value: disposition }, { name: "Cache-Control", value: "private, no-cache" }, { name: "X-Content-Type-Options", value: "nosniff" }, { name: "Content-Security-Policy", value: policy }]).with_body(bytes)
}

expect {
	header = |response, name| response.headers().find_first(|kept| kept.name == name).map_ok(|kept| kept.value) ?? ""
	deck = { name: "deck.html", mime_type: "text/html", bytes: [] }
	downloaded = workspace_file_served(deck, Bool.False)
	opened = workspace_file_served(deck, Bool.True)
	header(downloaded, "Content-Disposition") == "attachment; filename=\"deck.html\""
		and header(opened, "Content-Disposition") == "inline"
		and header(opened, "Content-Security-Policy") == "sandbox allow-scripts allow-popups allow-modals"
		and header(workspace_file_served({ name: "book.xlsx", mime_type: "application/zip", bytes: [] }, Bool.True), "Content-Disposition") == "attachment; filename=\"book.xlsx\""
		and header(workspace_file_served({ name: "logo.svg", mime_type: "image/svg+xml", bytes: [] }, Bool.True), "Content-Security-Policy") == "default-src 'none'; style-src 'unsafe-inline'; sandbox"
}

## Adds to a room's messages topic the entry of `event`, in the thread
## `RoomStore.thread_of` says, of a message in the thread of `root`.
room_entry_added! : Sqlite.Transaction, Str, Rooms.Event, Str => Try({}, _)
room_entry_added! = |transaction, room_id, event, root|
	transaction.execute!({ query: "INSERT INTO room_entries (room_id, thread, event) VALUES (:room_id, :thread, :event);", params: { room_id, thread: RoomStore.thread_of(event, root), event: Json.to_str(event) } })

## Posts a message in the room `room_id`, a reply in the thread of `root`
## unless that is "", noting whom it mentions, with its entry and its
## thread's summary, and answers its id. It carries the files its author
## kept for their next message there (`room_files_kept!`).
message_posted! : Sqlite.Transaction, Str, { author : Str, text : Str, root : Str, parent : Str, mentioned : List(Str) } => Try(Str, _)
message_posted! = |transaction, room_id, { author, text: said, root, parent, mentioned }| {
	now = now_ms!()
	made : { id : Str }
	made = transaction.query!({ query: "INSERT INTO messages (id, room_id, author, text, root, parent, created_at) VALUES (lower(hex(randomblob(8))), :room_id, :author, :text, :root, :parent, :now) RETURNING id;", params: { room_id, author, text: said, root, parent, now }, limits: Sqlite.default_query_limits })?
	for mention in mentioned {
		transaction.execute!({ query: "INSERT INTO mentions (message_id, person_id) VALUES (:message_id, :person_id);", params: { message_id: made.id, person_id: mention } })?
	}
	transaction.execute!({ query: "UPDATE room_files SET message_id = :message_id WHERE room_id = :room_id AND author = :author AND root = :root AND message_id = '';", params: { message_id: made.id, room_id, author, root } })?
	files : List({ id : Str, name : Str, mime_type : Str, size : I64 })
	files = transaction.query_many!({ query: "SELECT id, name, mime_type, size FROM room_files WHERE message_id = :message_id ORDER BY created_at, position;", params: { message_id: made.id }, limits: Sqlite.default_query_limits })?
	posted = RoomStore.message({ id: made.id, room_id, author, text: said, root, parent, created_at: now }, mentioned)
	room_entry_added!(transaction, room_id, Posted({ ..posted, files: if (files.is_empty()) Err(Missing) else Ok(files.map(|file| { id: file.id, name: file.name, mime_type: file.mime_type, size: file.size.to_u64_wrap() })) }), root)?
	if root != "" {
		replies : List(MessageRow)
		replies = transaction.query_many!({ query: "SELECT id, room_id, author, text, root, parent, created_at FROM messages WHERE room_id = :room_id AND root = :root ORDER BY created_at, rowid;", params: { room_id, root }, limits: Sqlite.default_query_limits })?
		room_entry_added!(transaction, room_id, Threaded(Rooms.thread(replies.map(|row| RoomStore.message(row, [])), root)), "")?
	}
	Ok(made.id)
}

## An agent added (people.v1's `AddAgent`), as its row and its person's
## keep it.
RoomAgent : { person_id : Str, name : Str, role : Str, workspace : Str, agent : Str, model : Str, instructions : Str, approver : Str }

## Whether the role `role` lets its room agents search and fetch the web
## (`RoomAgents.web_tools`): it grants `web`, as a role's capabilities
## grant calls.
searches_web : List(Setup.Role), Str -> Bool
searches_web = |roles, role| role != "" and allows(access_of(roles, role), "web")

## How often, at most, polls look at the turns room agents' sessions work
## on (`room_agents_cycle!`). It reads the timelines the daemon keeps, which
## Paseo's cycle fetches no more often than it does for a client's poll.
room_agents_interval_ms : I64
room_agents_interval_ms = 1_000

## How long after an agent couldn't reach its agent service, such as
## Paseo while it restarts, it is told again (`agent_told!`).
agent_retry_ms : I64
agent_retry_ms = 3_000

## How many of its other threads in the room, the latest first, a room
## agent's new session is told of (`agent_told!`), each by its first
## message and the agent's last answer there.
earlier_threads : I64
earlier_threads = 5

## The agents the daemon answers as among `people`, in the room `room_id`:
## added, neither paused nor removed, and members there.
room_agents_in! : Sqlite.Db, Str, List(Str) => Try(List(RoomAgent), _)
room_agents_in! = |db, room_id, people|
	Sqlite.query_many!({ db, query: "SELECT room_agents.person_id AS person_id, persons.name AS name, persons.role AS role, workspace, room_agents.agent AS agent, model, instructions, approver FROM room_agents JOIN persons ON persons.id = room_agents.person_id JOIN members ON members.person_id = room_agents.person_id AND members.room_id = :room_id WHERE persons.role != '' AND paused = 0 AND room_agents.person_id IN (SELECT value FROM json_each(:people));", params: { room_id, people: Json.to_str(people) }, limits: Sqlite.default_query_limits })

## Tells each agent a message of the person asking in the thread of `root`
## of the room `room` asks (`RoomAgents.addressed`) what was said there
## since it was last told (`agent_told!`): those among `mentioned`, or,
## for a reply (`replying`) that mentions no one, the agent of the thread
## that answered there last, else asked there last. An agent that can't be
## told is logged; the message was posted all the same.
mentions_routed! : Context, RoomStore.Kept, { root : Str, replying : Bool }, List(Str) => Try({}, _)
mentions_routed! = |context, room, { root, replying }, mentioned| {
	db = context.db
	by_agent : List({ person_id : Str })
	by_agent = Sqlite.query_many!({ db, query: "SELECT person_id FROM room_agents WHERE person_id = :person;", params: { person: context.person }, limits: Sqlite.default_query_limits })?
	in_thread : List({ person_id : Str })
	in_thread = if (replying) Sqlite.query_many!({ db, query: "SELECT person_id FROM agent_threads WHERE room_id = :room_id AND root = :root ORDER BY coalesce((SELECT max(created_at) FROM messages WHERE messages.room_id = agent_threads.room_id AND messages.root = agent_threads.root AND messages.author = agent_threads.person_id), 0) DESC, created_at DESC;", params: { room_id: room.id, root }, limits: Sqlite.default_query_limits })? else []
	active = room_agents_in!(db, room.id, in_thread.map(|row| row.person_id))?
	addressed = RoomAgents.addressed({ mentioned, author: context.person, replying, by_agent: !by_agent.is_empty(), in_thread: in_thread.map(|row| row.person_id).keep_if(|id| active.any(|agent| agent.person_id == id)) })
	for agent in room_agents_in!(db, room.id, addressed)? {
		match agent_told!(context, room, root, agent) {
			Ok({}) => {}
			Err(err) => logged!("liton: ${agent.name} wasn't told of its mention in ${room.id}: ${Str.inspect(err)}")
		}
	}
	Ok({})
}

## Tells `agent` what was said in the thread of `root` of the room `room`
## since it was last told, by whom: the thread's session's first prompt,
## which starts it in the agent's workspace, with the room's notes and the
## agent's latest other threads there (`earlier_threads`), or a message to
## it, which steers the turn it works on, if one runs. The room shows the
## agent typing there until it answers (`room_agents_cycle!`); a session
## that can't start or be told answers why at once (`failure_given!`),
## unless its agent service couldn't be reached: then it is told again
## once, `agent_retry_ms` later.
agent_told! : Context, RoomStore.Kept, Str, RoomAgent => Try({}, _)
agent_told! = |context, room, root, agent| {
	db = context.db
	threads : List({ session_id : Str, told_at : I64, answering : I64 })
	threads = Sqlite.query_many!({ db, query: "SELECT session_id, told_at, answering FROM agent_threads WHERE person_id = :person AND room_id = :room_id AND root = :root;", params: { person: agent.person_id, room_id: room.id, root }, limits: Sqlite.default_query_limits })?
	told_at = threads.first().map_ok(|thread| thread.told_at) ?? 0
	said : List({ id : Str, name : Str, text : Str, created_at : I64 })
	said = Sqlite.query_many!({ db, query: "SELECT messages.id AS id, coalesce(persons.name, messages.author) AS name, text, messages.created_at AS created_at FROM messages LEFT JOIN persons ON persons.id = messages.author WHERE room_id = :room_id AND (messages.id = :root OR root = :root) AND deleted_at = 0 AND messages.created_at > :told_at AND author != :person ORDER BY messages.created_at, messages.rowid;", params: { room_id: room.id, root, told_at, person: agent.person_id }, limits: Sqlite.default_query_limits })?
	files : List({ id : Str, message_id : Str, name : Str })
	files = Sqlite.query_many!({ db, query: "SELECT id, message_id, name FROM room_files WHERE message_id IN (SELECT value FROM json_each(:ids)) ORDER BY created_at, position;", params: { ids: Json.to_str(said.map(|row| row.id)) }, limits: Sqlite.default_query_limits })?
	prompt = |first, tools, notes, earlier| RoomAgents.prompt({ name: agent.name, room: room.name, instructions: agent.instructions, said: said.map(|row| { name: row.name, text: row.text, files: files.keep_if(|file| file.message_id == row.id).map(|file| { id: file.id, name: file.name }) }), first, tools: tools.map(|tool| tool.title), web: searches_web(context.roles, agent.role), keeps_notes: tools.any(|tool| tool.name == "save_note"), notes: notes.map(noted_of), earlier })
	told = said.last().map_ok(|row| row.created_at) ?? told_at
	answer =
		match threads {
			[] => {
				granted = session_granted!(context, agent, room, root)?
				tools = granted.map_ok(|given| given.granted.tools) ?? []
				earlier : List(RoomAgents.Earlier)
				earlier = Sqlite.query_many!({ db, query: "SELECT asked, answered FROM (SELECT coalesce((SELECT text FROM messages WHERE messages.id = agent_threads.root), '') AS asked, coalesce((SELECT text FROM messages WHERE messages.room_id = agent_threads.room_id AND messages.root = agent_threads.root AND messages.author = agent_threads.person_id AND messages.deleted_at = 0 ORDER BY messages.created_at DESC, messages.rowid DESC LIMIT 1), '') AS answered, told_at FROM agent_threads WHERE person_id = :person AND room_id = :room_id AND root != :root) WHERE answered != '' ORDER BY told_at DESC LIMIT :limit;", params: { person: agent.person_id, room_id: room.id, root, limit: earlier_threads }, limits: Sqlite.default_query_limits })?
				started = started!(context, Err(Missing), { place: Workspace(agent.workspace), agent: agent.agent, model: if (agent.model == "") Err(Missing) else Ok(agent.model), mode: Err(Missing), thinking: Err(Missing), prompt: prompt(Bool.True, tools, room_notes!(db, room.id)?, earlier) }, granted.map_ok(|given| given.granted))?
				match (started, granted) {
					(Ok(Started(_)), _) | (_, Err(_)) => {}
					(_, Ok({ device_id, .. })) => {
						Sqlite.execute!({ db, query: "DELETE FROM devices WHERE id = :id;", params: { id: device_id } })?
						Sqlite.execute!({ db, query: "DELETE FROM session_threads WHERE device_id = :id;", params: { id: device_id } })?
					}
				}
				started
			}
			[thread, ..] => {
				last = visible!(db, thread.session_id, 0)?.last().map_ok(|entry| entry.sequence.to_i64_wrap()) ?? 0
				sent = chat_call!(context, Err(Missing), SendMessage({ session_id: thread.session_id, text: prompt(Bool.False, [], [], []), while_running: if (thread.answering == 1) Ok(Steer) else Err(Missing), attachments: Err(Missing) }))?
				if sent == Ok(Accepted) {
					Sqlite.execute!({ db, query: "UPDATE agent_threads SET told_at = :told, read_through = CASE WHEN answering = 1 THEN read_through ELSE max(read_through, :last) END, answering = 1 WHERE person_id = :person AND room_id = :room_id AND root = :root;", params: { told, last, person: agent.person_id, room_id: room.id, root } })?
				}
				sent
			}
		}
	transaction = Sqlite.begin!(db, Immediate)?
	retried : List({ due_at : I64 })
	retried = transaction.query_many!({ query: "DELETE FROM agent_retries WHERE person_id = :person AND room_id = :room_id AND root = :root RETURNING due_at;", params: { person: agent.person_id, room_id: room.id, root }, limits: Sqlite.default_query_limits })?
	asked_in = { approver: agent.approver, person_id: agent.person_id, room_id: room.id, root, session_id: threads.first().map_ok(|known| known.session_id) ?? "" }
	match answer {
		Ok(Started({ session_id })) => {
			transaction.execute!({ query: "INSERT INTO agent_threads (person_id, room_id, root, session_id, told_at, created_at) VALUES (:person, :room_id, :root, :session_id, :told, :now);", params: { person: agent.person_id, room_id: room.id, root, session_id, told, now: now_ms!() } })?
			if agent.approver == "" {
				room_entry_added!(transaction, room.id, Typing({ member: agent.person_id, place: Reply({ root, parent: root }) }), root)?
			}
		}
		Ok(Accepted) if agent.approver == "" => room_entry_added!(transaction, room.id, Typing({ member: agent.person_id, place: Reply({ root, parent: root }) }), root)?
		Err({ code: Unavailable, .. }) if retried.is_empty() => {
			transaction.execute!({ query: "INSERT INTO agent_retries (person_id, room_id, root, due_at) VALUES (:person, :room_id, :root, :due);", params: { person: agent.person_id, room_id: room.id, root, due: now_ms!() + agent_retry_ms } })?
			if agent.approver == "" {
				room_entry_added!(transaction, room.id, Typing({ member: agent.person_id, place: Reply({ root, parent: root }) }), root)?
			}
		}
		Err({ code: Unavailable, .. }) => failure_given!(transaction, asked_in, RoomAgents.failure(agent.name, Unreachable))?
		Ok(Rejected(why)) | Err({ message: why, .. }) => failure_given!(transaction, asked_in, RoomAgents.failure(agent.name, Refused(why)))?
		Ok(_) => {}
	}
	transaction.commit!()
}

## What a new session of `agent` in the thread of `root` of `room` is
## given to act as the agent (`Granted`): the tools its role allows, and
## the token of a device of its own, made for it alone and that thread,
## which removing the agent revokes; none when its role allows no tool. A
## paused agent's token gets no tools.
session_granted! : Context, RoomAgent, RoomStore.Kept, Str => Try(Try({ device_id : Str, granted : Granted }, [Missing]), _)
session_granted! = |context, agent, room, root| {
	as_agent = { ..context, person: agent.person_id, access: access_of(context.roles, agent.role) }
	tools = face_tools!(as_agent)?
	if tools.is_empty() {
		return Ok(Err(Missing))
	}
	transaction = Sqlite.begin!(context.db, Immediate)?
	{ device, token } = device_made!(transaction, "Session in #${room.name}", agent.person_id)?
	transaction.execute!({ query: "INSERT INTO session_threads (device_id, room_id, root) VALUES (:device_id, :room_id, :root);", params: { device_id: device.id, room_id: room.id, root } })?
	audited!(transaction, { ..as_agent, asking: Device(device.id) }, "device.paired", device.id, Json.to_str({ name: device.name }))?
	transaction.commit!()?
	Ok(Ok({ device_id: device.id, granted: { token, tools } }))
}

## Gives an agent's reply in the thread of `root`: posted there as the
## agent, or held for a person of the role `approver` to approve, unless
## that is "", which the room sees nothing of until then.
reply_given! : Sqlite.Transaction, { approver : Str, person_id : Str, room_id : Str, root : Str, session_id : Str }, Str => Try({}, _)
reply_given! = |transaction, { approver, person_id, room_id, root, session_id }, reply|
	if approver == "" {
		message_posted!(transaction, room_id, { author: person_id, text: reply, root, parent: root, mentioned: [] }).map_ok(|_| {})
	} else {
		transaction.execute!({ query: "INSERT INTO held_replies (id, person_id, room_id, root, session_id, text, created_at) VALUES (lower(hex(randomblob(8))), :person, :room_id, :root, :session_id, :text, :now);", params: { person: person_id, room_id, root, session_id, text: reply, now: now_ms!() } })
	}

## Gives why an agent's turn in the thread of `root` gave no answer, as
## `reply_given!` gives a reply: posted, it is marked so (`Failed`), and
## rooms.v1's `Retry` tells the agent again.
failure_given! : Sqlite.Transaction, { approver : Str, person_id : Str, room_id : Str, root : Str, session_id : Str }, Str => Try({}, _)
failure_given! = |transaction, thread, why|
	if thread.approver != "" {
		reply_given!(transaction, thread, why)
	} else {
		message_id = message_posted!(transaction, thread.room_id, { author: thread.person_id, text: why, root: thread.root, parent: thread.root, mentioned: [] })?
		transaction.execute!({ query: "UPDATE messages SET failed = 1 WHERE id = :message_id;", params: { message_id } })?
		room_entry_added!(transaction, thread.room_id, Failed({ id: message_id }), thread.root)
	}

## The role a person's access holds: `operator`, or one the setup declares.
role_of : Access -> Str
role_of = |access|
	match access {
		Operator => "operator"
		Holding(role) => role.name
	}

## The replies held for the person asking to approve: those of agents
## their role approves for, or every one to an operator, the oldest first.
held_replies! : Context => Try(List(Rooms.Held), _)
held_replies! = |context| {
	rows : List({ id : Str, room_id : Str, root : Str, asked : Str, person_id : Str, session_id : Str, text : Str, created_at : I64 })
	rows = Sqlite.query_many!({ db: context.db, query: "SELECT held_replies.id AS id, held_replies.room_id AS room_id, held_replies.root AS root, coalesce((SELECT text FROM messages WHERE messages.id = held_replies.root), '') AS asked, held_replies.person_id AS person_id, session_id, held_replies.text AS text, held_replies.created_at AS created_at FROM held_replies JOIN room_agents ON room_agents.person_id = held_replies.person_id WHERE :role = 'operator' OR room_agents.approver = :role ORDER BY held_replies.created_at;", params: { role: role_of(context.access) }, limits: Sqlite.default_query_limits })?
	Ok(rows.map(|row| { id: row.id, room_id: row.room_id, root: row.root, asked: row.asked, agent: row.person_id, session_id: row.session_id, text: row.text, time: Chat.timestamp(row.created_at) }))
}

## Approves a held reply, posting it in its thread as its agent as `text`
## says, or drops it, as a person of the role that approves
## the agent's replies or an operator, noted in the audit.
held_decided! : Context, Str, [Approved(Str), Dropped] => Try(Protocol.Answer(Rooms.Response), _)
held_decided! = |context, held_id, decision| {
	transaction = Sqlite.begin!(context.db, Immediate)?
	found : List({ person_id : Str, room_id : Str, root : Str, approver : Str, role : Str })
	found = transaction.query_many!({ query: "SELECT held_replies.person_id AS person_id, room_id, root, approver, persons.role AS role FROM held_replies JOIN room_agents ON room_agents.person_id = held_replies.person_id JOIN persons ON persons.id = held_replies.person_id WHERE held_replies.id = :held_id;", params: { held_id }, limits: Sqlite.default_query_limits })?
	refused! = |why| {
		_ = transaction.rollback!()
		Ok(Ok(Rejected(why)))
	}
	match (found, decision) {
		([held], _) if context.access != Operator and held.approver != role_of(context.access) => refused!("only an operator or a person of the role ${held.approver} approves this agent's replies")
		([held], Approved(reply)) if reply.trim() == "" or held.role == "" => refused!(if (held.role == "") "the agent was removed" else "a reply says something")
		([held], _) => {
			transaction.execute!({ query: "DELETE FROM held_replies WHERE id = :held_id;", params: { held_id } })?
			match decision {
				Approved(reply) => message_posted!(transaction, held.room_id, { author: held.person_id, text: reply.trim(), root: held.root, parent: held.root, mentioned: [] }).map_ok(|_| {})?
				Dropped => transaction.execute!({ query: "DELETE FROM room_files WHERE room_id = :room_id AND author = :person AND root = :root AND message_id = '';", params: { room_id: held.room_id, person: held.person_id, root: held.root } })?
			}
			audited!(transaction, context, if (decision == Dropped) "reply.dropped" else "reply.approved", held_id, Json.to_str({ agent: held.person_id, room: held.room_id }))?
			transaction.commit!()?
			Ok(Ok(Accepted))
		}
		_ => refused!("there is no held reply ${held_id}")
	}
}

## Posts, as each room agent, in its thread, the answer of each turn of its
## sessions that ended, or why it gave none (`failure_given!`), unless the
## agent was paused or removed meanwhile, showing its steps there while it
## works (`progress_shown!`), and denies what they ask permission for but
## liton's own tools, whose calls the MCP face checks against the agent's
## role (`session_granted!`), and searching and fetching the web, where its
## role grants `web` (`searches_web`): a room agent runs no commands. It
## tells again the agents whose agent service couldn't be reached
## (`agent_told!`) once that is due. At most every
## `room_agents_interval_ms`, while one answers or is to be told again.
room_agents_cycle! : Context => Try({}, _)
room_agents_cycle! = |context| {
	db = context.db
	answering : List({ person_id : Str, role : Str, approver : Str, room_id : Str, root : Str, session_id : Str, read_through : I64, working_since : I64, steps : Str, stopping : I64 })
	answering = Sqlite.query_many!({ db, query: "SELECT agent_threads.person_id AS person_id, coalesce(persons.role, '') AS role, coalesce(room_agents.approver, '') AS approver, room_id, root, session_id, read_through, working_since, steps, stopping FROM agent_threads LEFT JOIN persons ON persons.id = agent_threads.person_id LEFT JOIN room_agents ON room_agents.person_id = agent_threads.person_id WHERE answering = 1;", params: {}, limits: Sqlite.default_query_limits })?
	retrying : List({ due_at : I64 })
	retrying = Sqlite.query_many!({ db, query: "SELECT due_at FROM agent_retries WHERE due_at > 0 LIMIT 1;", params: {}, limits: Sqlite.default_query_limits })?
	if answering.is_empty() and retrying.is_empty() {
		return Ok({})
	}
	if recently_checked!(db, "room_agents", room_agents_interval_ms)? {
		return Ok({})
	}
	due : List({ person_id : Str, room_id : Str, root : Str })
	due = Sqlite.query_many!({ db, query: "UPDATE agent_retries SET due_at = 0 WHERE due_at > 0 AND due_at <= :now RETURNING person_id, room_id, root;", params: { now: now_ms!() }, limits: Sqlite.default_query_limits })?
	for retry in due {
		match (kept_room!(db, retry.room_id)?, room_agents_in!(db, retry.room_id, [retry.person_id])?) {
			(Ok(room), [agent]) =>
				match agent_told!(context, room, retry.root, agent) {
					Ok({}) => {}
					Err(err) => logged!("liton: ${agent.name} wasn't told again in ${room.id}: ${Str.inspect(err)}")
				}
			_ => Sqlite.execute!({ db, query: "DELETE FROM agent_retries WHERE person_id = :person AND room_id = :room_id AND root = :root;", params: { person: retry.person_id, room_id: retry.room_id, root: retry.root } })?
		}
	}
	for thread in answering {
		read = timelines!(context, [{ session_id: thread.session_id, after: thread.read_through.to_u64_wrap() }])?.first().map_ok(|shown| shown.entries) ?? []
		timeline = if (thread.stopping == 1) RoomAgents.told_again(read) else read
		turn = RoomAgents.turn(timeline, |tool| RoomAgents.liton_tool(tool) or (searches_web(context.roles, thread.role) and RoomAgents.web_tools.contains(tool)))
		match turn {
			Ended(_) => {}
			_ if thread.approver != "" => {}
			_ => progress_shown!(db, { person_id: thread.person_id, room_id: thread.room_id, root: thread.root, read_through: thread.read_through, working_since: thread.working_since, steps: thread.steps }, timeline)?
		}
		match turn {
			Working => {}
			Asking(pending) =>
				for { request_id, allowed, choice } in pending {
					_ = chat_call!(context, Err(Missing), AnswerPermission({ session_id: thread.session_id, request_id, allowed, choice }))?
				}
			Ended({ through, answer, failed }) => {
				transaction = Sqlite.begin!(db, Immediate)?
				claimed : List({ person_id : Str })
				claimed = transaction.query_many!({ query: "UPDATE agent_threads SET answering = 0, read_through = :through, working_since = 0, steps = '[]', stopping = 0 WHERE person_id = :person AND room_id = :room_id AND root = :root AND answering = 1 AND read_through = :read_through RETURNING person_id;", params: { through: through.to_i64_wrap(), person: thread.person_id, room_id: thread.room_id, root: thread.root, read_through: thread.read_through }, limits: Sqlite.default_query_limits })?
				active : List({ approver : Str, name : Str })
				active = transaction.query_many!({ query: "SELECT approver, persons.name AS name FROM room_agents JOIN persons ON persons.id = room_agents.person_id JOIN members ON members.person_id = room_agents.person_id AND members.room_id = :room_id WHERE room_agents.person_id = :person AND persons.role != '' AND paused = 0;", params: { person: thread.person_id, room_id: thread.room_id }, limits: Sqlite.default_query_limits })?
				match (claimed, active) {
					([_], [{ approver, name }]) => {
						given = { approver, person_id: thread.person_id, room_id: thread.room_id, root: thread.root, session_id: thread.session_id }
						match RoomAgents.reply(name, { answer, failed }) {
							Answered(reply) => reply_given!(transaction, given, reply)?
							Unanswered(why) => failure_given!(transaction, given, why)?
						}
					}
					_ => {}
				}
				transaction.commit!()?
			}
		}
	}
	Ok({})
}

## Shows in the thread of an agent's turn what it does, as the turn's
## `timeline` tells (`RoomAgents.steps`), and since when it works, when
## that changed (`Working`). A file it reads is named from the thread's,
## and one it attaches from those it attached for its reply.
progress_shown! : Sqlite.Db, { person_id : Str, room_id : Str, root : Str, read_through : I64, working_since : I64, steps : Str }, List(Chat.Entry) => Try({}, _)
progress_shown! = |db, thread, timeline| {
	files : List({ id : Str, name : Str, author : Str, message_id : Str })
	files = Sqlite.query_many!({ db, query: "SELECT id, name, author, message_id FROM room_files WHERE room_id = :room_id AND (root = :root OR message_id = :root) ORDER BY created_at, position;", params: { room_id: thread.room_id, root: thread.root }, limits: Sqlite.default_query_limits })?
	attached = files.keep_if(|file| file.author == thread.person_id and file.message_id == "").map(|file| file.name)
	steps = RoomAgents.steps(timeline, { attached, files: files.map(|file| { id: file.id, name: file.name }) }).take_last(RoomAgents.shown_steps)
	if thread.working_since != 0 and Json.to_str(steps) == thread.steps {
		return Ok({})
	}
	since = if (thread.working_since == 0) now_ms!() else thread.working_since
	transaction = Sqlite.begin!(db, Immediate)?
	changed : List({ person_id : Str })
	changed = transaction.query_many!({ query: "UPDATE agent_threads SET working_since = :since, steps = :steps WHERE person_id = :person AND room_id = :room_id AND root = :root AND answering = 1 AND read_through = :read_through AND working_since = :working_since AND steps = :was RETURNING person_id;", params: { since, steps: Json.to_str(steps), person: thread.person_id, room_id: thread.room_id, root: thread.root, read_through: thread.read_through, working_since: thread.working_since, was: thread.steps }, limits: Sqlite.default_query_limits })?
	if !changed.is_empty() {
		room_entry_added!(transaction, thread.room_id, Working({ member: thread.person_id, place: Reply({ root: thread.root, parent: thread.root }), since: Chat.timestamp(since), steps }), thread.root)?
	}
	transaction.commit!()
}

## Answers a rooms.v1 request of the room `room`, one the daemon keeps, by
## the person asking, unless `RoomStore.refusal` refuses it. Each change and
## its entry are written together.
kept_call! : Context, RoomStore.Kept, Rooms.Request => Try(Protocol.Answer(Rooms.Response), _)
kept_call! = |context, room, asked| {
	db = context.db
	person = context.person
	refused = |why| Ok(Ok(Rejected(why)))
	match RoomStore.refusal(Ok(room), room.id, asker!(context, room.id)?, asked) {
		Err(why) => return refused(why)
		Ok({}) => {}
	}
	match asked {
		Send({ text: said, place, mentions, files, .. }) => {
			{ root, parent } =
				match place {
					TopLevel => { root: "", parent: "" }
					Reply(reply) => reply
				}
			roots : List({ id : Str })
			roots = Sqlite.query_many!({ db, query: "SELECT id FROM messages WHERE room_id = :room_id AND ((id = :root AND root = '') OR (id = :parent AND (id = :root OR root = :root)));", params: { room_id: room.id, root, parent }, limits: Sqlite.default_query_limits })?
			known : List({ id : Str })
			known = Sqlite.query_many!({ db, query: "SELECT id FROM persons WHERE id IN (SELECT value FROM json_each(:mentions));", params: { mentions: Json.to_str(mentions) }, limits: Sqlite.default_query_limits })?
			mentioned = mentions.fold([], |so_far, id| if (so_far.contains(id) or !known.any(|row| row.id == id)) so_far else so_far.append(id))
			if said.trim() == "" and (files ?? []).is_empty() {
				refused("a message says something")
			} else if root != "" and roots.len() != (if (root == parent) 1 else 2) {
				refused("there is no thread ${root} to reply to ${parent} in")
			} else {
				transaction = Sqlite.begin!(db, Immediate)?
				match room_files_kept!(transaction, room.id, { author: person, root }, files ?? [])? {
					Ok({}) => {}
					Err(why) => {
						_ = transaction.rollback!()
						return refused(why)
					}
				}
				made_id = message_posted!(transaction, room.id, { author: person, text: said, root, parent, mentioned })?
				transaction.commit!()?
				mentions_routed!(context, room, { root: if (root == "") made_id else root, replying: root != "" }, mentioned)?
				Ok(Ok(Sent({ message_id: made_id })))
			}
		}
		React({ message_id, emoji, .. }) | Unreact({ message_id, emoji, .. }) => {
			added =
				match asked {
					React(_) => Bool.True
					_ => Bool.False
				}
			target : List({ root : Str })
			target = Sqlite.query_many!({ db, query: "SELECT root FROM messages WHERE room_id = :room_id AND id = :message_id AND deleted_at = 0;", params: { room_id: room.id, message_id }, limits: Sqlite.default_query_limits })?
			match target {
				[{ root }] if emoji != "" => {
					transaction = Sqlite.begin!(db, Immediate)?
					changed : List({ emoji : Str })
					changed =
						if added {
							transaction.query_many!({ query: "INSERT INTO reactions (message_id, person_id, emoji, created_at) VALUES (:message_id, :person, :emoji, :now) ON CONFLICT DO NOTHING RETURNING emoji;", params: { message_id, person, emoji, now: now_ms!() }, limits: Sqlite.default_query_limits })?
						} else {
							transaction.query_many!({ query: "DELETE FROM reactions WHERE message_id = :message_id AND person_id = :person AND emoji = :emoji RETURNING emoji;", params: { message_id, person, emoji }, limits: Sqlite.default_query_limits })?
						}
					if !changed.is_empty() {
						room_entry_added!(transaction, room.id, Reacted({ id: message_id, emoji, by: person, added }), root)?
					}
					transaction.commit!()?
					Ok(Ok(Accepted))
				}
				_ => refused("there is no message ${message_id} to react to")
			}
		}
		Join(_) | Leave(_) => {
			transaction = Sqlite.begin!(db, Immediate)?
			changed : List({ room_id : Str })
			changed =
				match asked {
					Join(_) => transaction.query_many!({ query: "INSERT INTO members (room_id, person_id, admin, added_by, added_at) VALUES (:room_id, :person, 0, :person, :now) ON CONFLICT DO NOTHING RETURNING room_id;", params: { room_id: room.id, person, now: now_ms!() }, limits: Sqlite.default_query_limits })?
					_ => transaction.query_many!({ query: "DELETE FROM members WHERE room_id = :room_id AND person_id = :person RETURNING room_id;", params: { room_id: room.id, person }, limits: Sqlite.default_query_limits })?
				}
			if !changed.is_empty() {
				audited!(transaction, context, if (asked == Join({ room_id: room.id })) "member.joined" else "member.left", room.id, "{}")?
			}
			transaction.commit!()?
			Ok(Ok(Accepted))
		}
		ListRooms => Ok(Ok(Rooms(kept_rooms!(context, Bool.False)?)))
		Approve(_) | Drop(_) => refused("a held reply is no room's to decide")
		Retry({ message_id, .. }) => agent_retried!(context, room, message_id)
		Stop({ root, member, .. }) => agent_stopped!(context, room, root, member)
		SaveNote({ note_id, text: written, .. }) =>
			match note_saved!(db, { room_id: room.id, author: person, root: "", note_id, text: written })? {
				Ok(_) => Ok(Ok(Accepted))
				Err(why) => refused(why)
			}
	}
}

## Asks the agent whose message `message_id` in the room `room` says why it
## couldn't answer (`failure_given!`) to answer its thread's last message
## again (`agent_told!`): in the thread's session, or in a new one, told the
## whole thread, if that is gone. Each such message is retried once.
agent_retried! : Context, RoomStore.Kept, Str => Try(Protocol.Answer(Rooms.Response), _)
agent_retried! = |context, room, message_id| {
	db = context.db
	failed : List({ author : Str, root : Str })
	failed = Sqlite.query_many!({ db, query: "SELECT author, root FROM messages WHERE id = :message_id AND room_id = :room_id AND failed = 1 AND deleted_at = 0;", params: { message_id, room_id: room.id }, limits: Sqlite.default_query_limits })?
	match failed {
		[{ author, root }] =>
			match room_agents_in!(db, room.id, [author])? {
				[agent] => {
					claimed : List({ id : Str })
					claimed = Sqlite.query_many!({ db, query: "UPDATE messages SET failed = 0 WHERE id = :message_id AND failed = 1 RETURNING id;", params: { message_id }, limits: Sqlite.default_query_limits })?
					if claimed.is_empty() {
						return Ok(Ok(Rejected("${agent.name} was asked again already")))
					}
					threads : List({ session_id : Str })
					threads = Sqlite.query_many!({ db, query: "SELECT session_id FROM agent_threads WHERE person_id = :person AND room_id = :room_id AND root = :root;", params: { person: agent.person_id, room_id: room.id, root }, limits: Sqlite.default_query_limits })?
					for thread in threads {
						match routed_provider!(context, Err(Missing), thread.session_id)? {
							NoSession => Sqlite.execute!({ db, query: "DELETE FROM agent_threads WHERE person_id = :person AND room_id = :room_id AND root = :root;", params: { person: agent.person_id, room_id: room.id, root } })?
							_ => Sqlite.execute!({ db, query: "UPDATE agent_threads SET told_at = coalesce((SELECT max(created_at) FROM messages WHERE room_id = :room_id AND (id = :root OR root = :root) AND author != :person AND deleted_at = 0), 1) - 1 WHERE person_id = :person AND room_id = :room_id AND root = :root;", params: { person: agent.person_id, room_id: room.id, root } })?
						}
					}
					agent_told!(context, room, root, agent)?
					Ok(Ok(Accepted))
				}
				_ => Ok(Ok(Rejected("the agent is paused or no longer in this room")))
			}
		_ => Ok(Ok(Rejected("there is no failed reply ${message_id} to retry")))
	}
}

## Stops the turn the agent `member` works on in the thread of `root` of the
## room `room`, as a person who asked it there, by a mention or a reply
## that mentions no one else (`RoomAgents.addressed`), a person of the role
## that approves its replies or an operator: its session's turn as chat.v1's
## `Cancel` does, or the retry it waits for, and the thread says who
## stopped it. What the stopped turn leaves after its agent is told again
## isn't taken for that turn's (`RoomAgents.told_again`).
agent_stopped! : Context, RoomStore.Kept, Str, Str => Try(Protocol.Answer(Rooms.Response), _)
agent_stopped! = |context, room, root, member| {
	db = context.db
	agents : List({ name : Str, approver : Str })
	agents = Sqlite.query_many!({ db, query: "SELECT persons.name AS name, approver FROM room_agents JOIN persons ON persons.id = room_agents.person_id WHERE room_agents.person_id = :member;", params: { member }, limits: Sqlite.default_query_limits })?
	asked : List({ id : Str })
	asked = Sqlite.query_many!({ db, query: "SELECT messages.id AS id FROM messages WHERE room_id = :room_id AND (messages.id = :root OR root = :root) AND author = :person AND (EXISTS (SELECT 1 FROM mentions WHERE message_id = messages.id AND person_id = :member) OR (root = :root AND NOT EXISTS (SELECT 1 FROM mentions WHERE message_id = messages.id AND person_id != :person))) LIMIT 1;", params: { member, room_id: room.id, root, person: context.person }, limits: Sqlite.default_query_limits })?
	working : List({ session_id : Str })
	working = Sqlite.query_many!({ db, query: "SELECT session_id FROM agent_threads WHERE person_id = :member AND room_id = :room_id AND root = :root AND answering = 1;", params: { member, room_id: room.id, root }, limits: Sqlite.default_query_limits })?
	retrying : List({ due_at : I64 })
	retrying = Sqlite.query_many!({ db, query: "SELECT due_at FROM agent_retries WHERE person_id = :member AND room_id = :room_id AND root = :root;", params: { member, room_id: room.id, root }, limits: Sqlite.default_query_limits })?
	role = role_of(context.access)
	match agents {
		[agent] if role != "operator" and asked.is_empty() and (agent.approver == "" or agent.approver != role) => Ok(Ok(Rejected("only who asked ${agent.name} here, a person who approves its replies or an operator stops it")))
		[agent] if working.is_empty() and retrying.is_empty() => Ok(Ok(Rejected("${agent.name} isn't working in this thread")))
		[agent] => {
			for thread in working {
				match chat_call!(context, Err(Missing), Cancel({ session_id: thread.session_id }))? {
					Ok(_) => {}
					Err({ message, .. }) => logged!("liton: stopping ${agent.name}'s session ${thread.session_id} failed: ${message}")
				}
			}
			stopper : List({ name : Str })
			stopper = Sqlite.query_many!({ db, query: "SELECT name FROM persons WHERE id = :person;", params: { person: context.person }, limits: Sqlite.default_query_limits })?
			transaction = Sqlite.begin!(db, Immediate)?
			transaction.execute!({ query: "UPDATE agent_threads SET answering = 0, working_since = 0, steps = '[]', stopping = 1 WHERE person_id = :member AND room_id = :room_id AND root = :root;", params: { member, room_id: room.id, root } })?
			transaction.execute!({ query: "DELETE FROM agent_retries WHERE person_id = :member AND room_id = :room_id AND root = :root;", params: { member, room_id: room.id, root } })?
			if agent.approver == "" {
				_ = message_posted!(transaction, room.id, { author: member, text: RoomAgents.stopped(stopper.first().map_ok(|person| person.name) ?? "someone"), root, parent: root, mentioned: [] })?
			}
			transaction.commit!()?
			Ok(Ok(Accepted))
		}
		_ => Ok(Ok(Rejected("there is no agent ${member} here")))
	}
}

## The most a note holds, as each is in every first prompt of the room's
## agents (`agent_told!`).
note_limit_bytes : U64
note_limit_bytes = 2_000

## A note of a room as its row keeps it, with the name of whom last wrote
## it and the first message of the thread it was saved in, "" for none.
NoteRow : { id : Str, text : Str, author : Str, name : Str, root : Str, asked : Str, updated_at : I64 }

## A note as the room's agents are told it (`RoomAgents.noted`).
noted_of : NoteRow -> RoomAgents.Noted
noted_of = |note| { text: note.text, by: note.name, day: Str.from_utf8_lossy(Chat.timestamp(note.updated_at).to_utf8().take_first(10)), asked: note.asked }

## The notes of the room `room_id`, the oldest first.
room_notes! : Sqlite.Db, Str => Try(List(NoteRow), _)
room_notes! = |db, room_id|
	Sqlite.query_many!({ db, query: "SELECT room_notes.id AS id, room_notes.text AS text, room_notes.author AS author, coalesce(persons.name, room_notes.author) AS name, room_notes.root AS root, coalesce((SELECT text FROM messages WHERE messages.id = room_notes.root), '') AS asked, room_notes.updated_at AS updated_at FROM room_notes LEFT JOIN persons ON persons.id = room_notes.author WHERE room_notes.room_id = :room_id ORDER BY room_notes.created_at, room_notes.rowid;", params: { room_id }, limits: Sqlite.default_query_limits })

## Saves a note of the room `room_id` as `author` writes it, in the thread
## of `root` ("" for none): a new one when `note_id` is "", else that note
## rewritten, or deleted when `text` is "". Answers its id, or why not.
note_saved! : Sqlite.Db, { room_id : Str, author : Str, root : Str, note_id : Str, text : Str } => Try(Try(Str, Str), _)
note_saved! = |db, { room_id, author, root, note_id, text: written }| {
	said = written.trim()
	now = now_ms!()
	if said.to_utf8().len() > note_limit_bytes {
		Ok(Err("a note holds at most ${note_limit_bytes.to_str()} bytes: keep each decision as a note of its own"))
	} else if note_id == "" and said == "" {
		Ok(Err("a note says something"))
	} else if note_id == "" {
		made : { id : Str }
		made = Sqlite.query!({ db, query: "INSERT INTO room_notes (id, room_id, author, text, root, created_at, updated_at) VALUES (lower(hex(randomblob(8))), :room_id, :author, :text, :root, :now, :now) RETURNING id;", params: { room_id, author, text: said, root, now }, limits: Sqlite.default_query_limits })?
		Ok(Ok(made.id))
	} else {
		changed : List({ id : Str })
		changed =
			if said == "" {
				Sqlite.query_many!({ db, query: "DELETE FROM room_notes WHERE id = :note_id AND room_id = :room_id RETURNING id;", params: { note_id, room_id }, limits: Sqlite.default_query_limits })?
			} else {
				Sqlite.query_many!({ db, query: "UPDATE room_notes SET text = :text, author = :author, updated_at = :now WHERE id = :note_id AND room_id = :room_id RETURNING id;", params: { text: said, author, now, note_id, room_id }, limits: Sqlite.default_query_limits })?
			}
		if (changed.is_empty()) Ok(Err("there is no note ${note_id} in this room")) else Ok(Ok(note_id))
	}
}

## A topic of the room `room`, one the daemon keeps, unless the person
## asking can't see it: its members, or the entries of its top level ("")
## or of a thread after the cursor, which the person then saw.
kept_update! : Context, Protocol.Wanted, RoomStore.Kept, Protocol.Subject => Try(Protocol.Update, _)
kept_update! = |context, wanted, room, subject| {
	db = context.db
	match RoomStore.refusal(Ok(room), room.id, asker!(context, room.id)?, ListRooms) {
		Err(why) => return Ok(Protocol.failed(wanted, { code: NotFound, message: why }))
		Ok({}) => {}
	}
	match subject {
		RoomMembers(_) => {
			rows : List({ id : Str, name : Str, agent : I64, owner : I64, admin : I64 })
			rows = Sqlite.query_many!({ db, query: "SELECT persons.id, persons.name, persons.agent, persons.owner, members.admin FROM members JOIN persons ON persons.id = members.person_id WHERE members.room_id = :room_id ORDER BY members.added_at, persons.name;", params: { room_id: room.id }, limits: Sqlite.default_query_limits })?
			Ok(Protocol.snapshot(wanted, Members(rows.map(|row| RoomStore.member({ id: row.id, name: row.name, agent: row.agent == 1, owner: row.owner == 1, admin: row.admin == 1 })))))
		}
		RoomNotes(_) => Ok(Protocol.snapshot(wanted, Notes(room_notes!(db, room.id)?.map(|note| { id: note.id, text: note.text, by: note.author, time: Chat.timestamp(note.updated_at), root: note.root }))))
		_ =>
			match Protocol.sequence(wanted) {
				Err(error) => Ok(Protocol.failed(wanted, error))
				Ok(after) => {
					thread =
						match subject {
							RoomThread({ root, .. }) => root
							_ => ""
						}
					# Seen through its latest message, before its entries are
					# read, so none posted meanwhile is seen without being shown.
					Sqlite.execute!({ db, query: "INSERT INTO room_reads (person_id, room_id, root, read_through) SELECT :person, :room_id, :root, coalesce(max(rowid), 0) FROM messages WHERE room_id = :room_id AND root = :root ON CONFLICT (person_id, room_id, root) DO UPDATE SET read_through = max(read_through, excluded.read_through);", params: { person: context.person, room_id: room.id, root: thread } })?
					rows : List({ seq : I64, event : Str })
					rows = Sqlite.query_many!({ db, query: "SELECT seq, event FROM room_entries WHERE room_id = :room_id AND thread = :thread AND seq > :after ORDER BY seq;", params: { room_id: room.id, thread, after: after.to_i64_wrap() }, limits: Sqlite.default_query_limits })?
					Ok(Protocol.room_appended(wanted, room_entries_of(rows)))
				}
			}
	}
}

## The entries of rows of `room_entries`.
room_entries_of : List({ seq : I64, event : Str }) -> List(Rooms.Entry)
room_entries_of = |rows|
	rows.keep_oks(
		|row| {
			event : Try(Rooms.Event, _)
			event = Json.parse(row.event)
			event.map_ok(|shown| { sequence: row.seq.to_u64_wrap(), event: shown })
		},
	)

## The room a rooms.v1 request is of, "" for none.
asked_room : Rooms.Request -> Str
asked_room = |asked|
	match asked {
		ListRooms => ""
		Send({ room_id, .. }) => room_id
		React({ room_id, .. }) | Unreact({ room_id, .. }) | Retry({ room_id, .. }) | Stop({ room_id, .. }) => room_id
		Join({ room_id }) | Leave({ room_id }) => room_id
		Approve(_) | Drop(_) => ""
		SaveNote({ room_id, .. }) => room_id
	}

## Answers a rooms.v1 request, of a room the daemon keeps (`kept_call!`)
## or of the mock's.
rooms_call! : Context, Rooms.Request => Try(Protocol.Answer(Rooms.Response), _)
rooms_call! = |context, asked| {
	db = context.db
	match asked {
		Approve({ held_id, text: approved }) => return held_decided!(context, held_id, Approved(approved))
		Drop({ held_id }) => return held_decided!(context, held_id, Dropped)
		_ => {}
	}
	rooms = if (context.mock.rooms) mock_rooms!(db)? else []
	match kept_room!(db, asked_room(asked))? {
		Ok(room) => return kept_call!(context, room, asked)
		Err(NoRoom) => {}
	}
	room_of = |room_id| rooms.find_first(|room| room.id == room_id).map_err(|_| { code: NotFound, message: "no room ${room_id}" })
	# A room's next events follow its last, even one still to come.
	following! = |room_id| {
		last : { sequence : I64, visible_at : I64 }
		last = Sqlite.query!({ db, query: "SELECT coalesce(max(sequence), 0) AS sequence, coalesce(max(visible_at), 0) AS visible_at FROM room_events WHERE room_id = :room_id;", params: { room_id }, limits: Sqlite.default_query_limits })?
		now = now_ms!()
		Ok({ next: last.sequence.to_u64_wrap() + 1, start: if (now > last.visible_at) now else last.visible_at })
	}
	joined! = |room_id, joined| Sqlite.execute!({ db, query: "INSERT INTO room_joins (room_id, joined) VALUES (:room_id, :joined) ON CONFLICT (room_id) DO UPDATE SET joined = excluded.joined;", params: { room_id, joined: if (joined) 1.I64 else 0 } })
	refused = |why| Ok(Ok(Rejected(why)))
	match asked {
		ListRooms => Ok(Ok(Rooms(kept_rooms!(context, Bool.False)?.concat(rooms))))
		Approve(_) | Drop(_) => refused("a held reply is no room's to decide")
		Retry(_) | Stop(_) => refused("the mock's agents answer at once")
		SaveNote(_) => refused("the mock's rooms keep no notes")
		Send(sending) =>
			match room_of(sending.room_id) {
				Err(error) => Ok(Err(error))
				Ok(room) => {
					{ next, start } = following!(room.id)?
					match MockRooms.on_send({ room, posted: Rooms.messages(room_log!(db, room.id)?), text: sending.text, place: sending.place, mentions: sending.mentions, next, at: start }) {
						Err(why) => refused(why)
						Ok({ message_id, scheduled }) => {
							room_events_inserted!(db, room.id, next, scheduled, start)?
							Ok(Ok(Sent({ message_id: message_id })))
						}
					}
				}
			}
		React({ room_id, message_id, emoji }) | Unreact({ room_id, message_id, emoji }) =>
			match room_of(room_id) {
				Err(error) => Ok(Err(error))
				Ok(room) => {
					{ next, start } = following!(room_id)?
					match MockRooms.on_react(room, Rooms.messages(room_log!(db, room_id)?), { message_id, emoji, added: asked == React({ room_id, message_id, emoji }) }) {
						Err(why) => refused(why)
						Ok(scheduled) => {
							room_events_inserted!(db, room_id, next, scheduled, start)?
							Ok(Ok(Accepted))
						}
					}
				}
			}
		Join({ room_id }) | Leave({ room_id }) =>
			match room_of(room_id) {
				Err(error) => Ok(Err(error))
				Ok(_) => {
					joined!(room_id, asked == Join({ room_id: room_id }))?
					Ok(Ok(Accepted))
				}
			}
	}
}

## A rooms.v1 topic: the rooms, those archived, a room's members, or the entries of a
## room's top level or of a thread after the cursor, of the rooms the daemon
## keeps (`kept_update!`) and the mock's; or the inbox, the messages posted
## after the cursor for the person asking (`for_person`), by someone else,
## in the rooms they are a member of.
rooms_update! : Context, Protocol.Wanted, Protocol.Subject => Try(Protocol.Update, _)
rooms_update! = |context, wanted, subject| {
	rooms = if (context.mock.rooms) mock_rooms!(context.db)? else []
	asked = match subject {
		RoomMembers(room_id) | RoomMessages(room_id) | RoomNotes(room_id) => room_id
		RoomThread({ room_id, .. }) => room_id
		_ => ""
	}
	match kept_room!(context.db, asked)? {
		Ok(room) => return kept_update!(context, wanted, room, subject)
		Err(NoRoom) => {}
	}
	missing = |room_id| Protocol.failed(wanted, { code: NotFound, message: "no room ${room_id}" })
	known = |room_id| rooms.any(|room| room.id == room_id)
	match subject {
		RoomMembers(room_id) => Ok(if (known(room_id)) Protocol.snapshot(wanted, Members(MockRooms.members_of(room_id))) else missing(room_id))
		RoomMessages(room_id) => if (known(room_id)) room_entries!(context.db, wanted, room_id, "") else Ok(missing(room_id))
		RoomThread({ room_id, root }) => if (known(room_id)) room_entries!(context.db, wanted, room_id, root) else Ok(missing(room_id))
		RoomHeld => Ok(Protocol.snapshot(wanted, Held(held_replies!(context)?)))
		RoomArchived => Ok(Protocol.snapshot(wanted, Rooms(kept_rooms!(context, Bool.True)?)))
		RoomNotes(room_id) => Ok(if (known(room_id)) Protocol.snapshot(wanted, Notes([])) else missing(room_id))
		RoomInbox =>
			match Protocol.sequence(wanted) {
				Err(error) => Ok(Protocol.failed(wanted, error))
				Ok(after) => {
					rows : List({ seq : I64, event : Str })
					rows = Sqlite.query_many!({ db: context.db, query: "SELECT seq, event FROM room_entries JOIN messages AS said ON said.id = json_extract(event, '$.Posted.id') WHERE seq > :after AND said.author != :person AND room_entries.room_id IN (SELECT room_id FROM members WHERE person_id = :person) AND ${for_person} ORDER BY seq;", params: { person: context.person, after: after.to_i64_wrap() }, limits: Sqlite.default_query_limits })?
					Ok(Protocol.room_appended(wanted, room_entries_of(rows)))
				}
			}
		_ => Ok(Protocol.snapshot(wanted, Rooms(kept_rooms!(context, Bool.False)?.concat(rooms))))
	}
}

## A room's entries in its top level ("") or a thread after the cursor.
room_entries! : Sqlite.Db, Protocol.Wanted, Str, Str => Try(Protocol.Update, _)
room_entries! = |db, wanted, room_id, thread|
	match Protocol.sequence(wanted) {
		Err(error) => Ok(Protocol.failed(wanted, error))
		Ok(after) => {
			log = room_log!(db, room_id)?
			posted = Rooms.messages(log)
			Ok(Protocol.room_appended(wanted, log.keep_if(|entry| entry.sequence > after and Rooms.place_of(posted, entry.event) == thread)))
		}
	}

expect {
	allowed_hosts = ["127.0.0.1", "localhost", "liton.example"]
	asked = |host, port, posted, headers| cross_site_refusal(allowed_hosts, { authority: Present({ host, port }), posted, headers })
	json_type = { name: "content-type", value: "application/json" }
	asked("127.0.0.1", Present(8095), Bool.True, [json_type, { name: "Origin", value: "http://127.0.0.1:8095" }]).is_ok()
		and asked("liton.example", Absent, Bool.True, [{ name: "Origin", value: "https://liton.example" }, json_type]).is_ok()
		and asked("localhost", Present(8095), Bool.True, [json_type]).is_ok()
		and asked("rebound.example", Present(8095), Bool.False, []).is_err()
		and asked("127.0.0.1", Present(8095), Bool.True, [json_type, { name: "Origin", value: "https://elsewhere.example" }]).is_err()
		and asked("127.0.0.1", Present(8095), Bool.True, [json_type, { name: "Origin", value: "http://localhost:3000" }]).is_err()
		and asked("127.0.0.1", Present(8095), Bool.True, [json_type, { name: "Origin", value: "null" }]).is_err()
		and asked("127.0.0.1", Present(8095), Bool.True, [{ name: "Content-Type", value: "text/plain;charset=UTF-8" }]).is_err()
		and asked("127.0.0.1", Present(8095), Bool.True, []).is_err()
		and asked("127.0.0.1", Present(8095), Bool.False, []).is_ok()
		and cross_site_refusal(allowed_hosts, { authority: Absent, posted: Bool.False, headers: [] }).is_err()
}

expect {
	staff = { name: "staff", capabilities: ["rooms.v1", "attention.v1"], presets: ["Rooms"], locked: Bool.True, projects: [] }
	held = access_of([staff], "staff")
	(held == Holding(staff), access_of([staff], "") == Holding({ ..staff, name: "", capabilities: [], presets: [] }), access_of([staff], "operator"), access_of([], "staff") == Holding({ ..staff, capabilities: [], presets: [] }))
		== (Bool.True, Bool.True, Operator, Bool.True)
		and [allows(held, "rooms.v1"), allows(held, "chat.v1"), allows(Operator, "chat.v1")] == [Bool.True, Bool.False, Bool.True]
		and ["/liton/v1/devices", "/liton/v1/devices/code", "/liton/v1/manifest", audio_route, "${TicketStore.image_route}abc"].map(|path| route_allowed(held, path)) == [Bool.True, Bool.True, Bool.True, Bool.False, Bool.False]
}

expect {
	staff = Holding({ name: "staff", capabilities: ["rooms.v1", "attention.v1"], presets: ["Rooms"], locked: Bool.True, projects: [] })
	full = { protocol: 1, daemon: { id: "liton", name: "liton" }, providers: [{ id: "mock", name: "Mock", capabilities: [Capability.chat_v1, Capability.rooms_v1] }, { id: "hosts", name: "Hosts", capabilities: [Capability.hosts_v1] }], transformers: [AttentionTransformer.part, NeedsYou.part].map(Transformer.declared), topics: Protocol.topics }
	seen = offered_to(staff, full)
	shown = setup_to(staff, Setup.offered(Default.setup))
	seen.providers == [{ id: "mock", name: "Mock", capabilities: [Capability.rooms_v1] }]
		and seen.transformers.map(|part| part.id) == ["attention"]
		and seen.topics.map(|topics| Capability.to_str(topics.capability)) == ["rooms.v1"]
		and offered_to(Operator, full) == full
		and shown.presets.map(|preset| preset.name) == ["Rooms"] and shown.default_preset == "Rooms" and shown.deck == ["Rooms"]
}
