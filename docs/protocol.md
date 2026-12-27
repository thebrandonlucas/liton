# liton's capability protocol

The narrow waist between liton's daemon and everything that uses it or feeds it
([design.md](design.md), Architecture). A draft, which the daemon serves at `/liton/v1` (the Wire section),
and the UI speaks.

## Capabilities

A capability is a named, versioned interface: `chat.v1`, `workspace.git.v1`,
`attention.v1`, `workspaces.v1`, `files.v1`, `review.v1`, `rooms.v1`, `tickets.v1`, `schedules.v1`, `hosts.v1`, `usage.v1`, `limits.v1`, `connections.v1`. Its types live in the `capabilities` Roc package,
which the daemon, the UI and the CLI all import, so a wire mismatch is a compile
error. Each capability defines:

- **calls**: a `Request` tag union and its `Response`, one answer per request;
- **topics**: streams of events a client can follow, each event with a cursor.

**Versions.** The major version is in the name. Within a major version, changes
are additive only: new optional fields, new tags a client may ignore. A breaking
change is a new name (`chat.v2`), offered beside the old one for as long as
clients use it. A client says which versions it accepts; the daemon answers with
the newest both share.

**Provenance.** Several providers can offer one capability. Every item they
return carries its `provider`, and a call that targets one provider names it.

## Wire

JSON over HTTP, under one prefix, `/liton/v1`. Field names and tag encodings are
those of Roc's `Json` codec for the types in `capabilities/Protocol.roc` and the
capability's own: a tag without a payload is a string (`"ListSessions"`), one
with a payload an object of one field (`{"SendMessage": {…}}`), and an optional
field is left out when absent.

A POST's body is sent as `Content-Type: application/json`. So that a page of
another site in a browser can't use it, the daemon answers `403` to a request
whose `Origin` isn't its own address, to a POST of another type, and to one
naming a host other than `LITON_HOST`, `localhost` or one of
`LITON_ALLOWED_HOSTS`.

### Authentication

Every route under `/liton/v1` but `pair`, `invite` and `login` answers only
a device signed in, and `401` to any other. The UI (`/ui`) and the docs
(`/docs`) hold no secrets and are served to anyone.

- **People.** A person is a row of the daemon's database, a human or an
  agent, holding a role (people.v1): `operator`, or one the setup declares.
  The owner is a person the daemon makes at its first start, called "Owner",
  an operator always. Every device belongs to a person, and what it may do
  is their role's: the capabilities it calls and polls, and, when it names
  `projects`, the daemon's ticket projects alone (Tickets, Sharing a
  project).
- **Passkeys.** People sign in with passkeys (WebAuthn), at the box's name
  alone: `LITON_RP_ID`, such as `box.example.ts.net`, the browser's origin
  `https://<LITON_RP_ID>`, or `http://localhost:<port>` where it is
  `localhost`. Without it, passkey routes answer `503`; to another name,
  `403` with the one to use. Each `begin` answers a challenge, 32 random
  bytes as base64url, used once within 5 minutes, and what the browser asks
  for; each `finish` takes the browser's answer, its bytes base64url. There
  is no CBOR: registering, the browser sends `getPublicKey()` (SPKI) and
  `getPublicKeyAlgorithm()`, ES256, Ed25519 or RS256, as Windows Hello
  makes, of 2048 to 4096 bits, with attestation `none`.
  The daemon checks the client data's type, challenge and origin, the
  authenticator data's site and its user present and verified, and that the
  signature counter grew (or stays 0, as a synced passkey's does), and the
  signature with `liton-verify`. A `finish` refused answers why as text, such as
  a malformed answer, a kind of key liton doesn't take or a challenge not
  the one set, which the UI shows, and the daemon logs it, without the
  challenge, key or signature.

  ```json
  POST /liton/v1/passkeys/register/begin   {} or { "code": "K7QM-4XWP" }
  { "challenge": "…", "rp_id": "box.example.ts.net", "user_id": "…", "user_name": "Ada (box.example.ts.net)", "display_name": "Ada", "exclude": ["…"], "unnamed": false }
  POST /liton/v1/passkeys/register/finish  { "challenge", "id", "public_key", "alg", "authenticator_data", "client_data", "name", "person_name" }
  POST /liton/v1/login/begin               {}
  { "challenge": "…", "rp_id": "box.example.ts.net" }
  POST /liton/v1/login/finish              { "challenge", "id", "authenticator_data", "client_data", "signature", "name" }
  { "device": { "id", "name" }, "person": { "id", "name", "role" } }
  ```

  A passkey is registered for the person signed in, or for the person a
  pairing code is for, which it spends, signing them in (`unnamed`, the owner
  still called "Owner", whom `person_name` names). Signing in asks for any of
  the box's passkeys, a synced one or a phone's by its QR code. `GET
  /liton/v1/passkeys` lists your passkeys, `{"passkeys": [{"id", "name",
  "rp_id", "backed_up", "created_at", "used_at", "current"}], "rp_id"}`, and
  `POST /liton/v1/passkeys/delete` with `{"id"}` forgets one, signing out the
  devices it signed in. A passkey of an `rp_id` not the box's is one made
  before its name changed.
- **Sessions.** Signing in makes a device, a session, its token a cookie,
  `liton_token`, `HttpOnly`, `SameSite=Strict`, and `Secure` when a proxy
  says the request came over HTTPS (`X-Forwarded-Proto` or `Forwarded`). A
  page's scripts never see it. A session lasts 30 days from its last use,
  renewed to the day; a token device doesn't expire. `POST
  /liton/v1/logout` signs the device asking out. Each poll's answer lists
  the devices signed in as the person asking since the device asking was,
  within a day, as `sign_ins`, for them to see.
- **Pairing.** A pairing code, 8 symbols such as `K7QM-4XWP`, is for a person,
  used once, for 10 minutes. `liton pair`, run on the daemon's machine,
  makes one for the owner (The CLI): on a fresh box, or for an owner who
  lost every passkey, its link makes their passkey. A device signed in makes
  one for another device of its person with `POST /liton/v1/devices/code`,
  which answers `{"code", "expires_at", "link"}`, the link at the
  manifest's `address`. A client that isn't a browser, as the CLI or
  another daemon, sends the code to `POST /liton/v1/pair` with `{"code",
  "name", "token": true}`, for a token device of the code's person, given
  in the answer, to send as `Authorization: Bearer <token>`; a browser of a
  box with no `LITON_RP_ID` gets it as the cookie.
- **Invites.** people.v1's `Invite` makes a link,
  `<address>/ui/index.html#invite=<secret>`, used once within 7 days, which
  needs no pairing code: its secret is what lets the person in. A person's
  is redeemed by making a passkey: `POST /liton/v1/invite` with
  `{"secret"}` answers what the browser asks, as `register/begin` does, with
  `invite: {"name", "role"}`, and `register/finish` makes the person, a
  member of the invite's rooms, and signs them in. An agent's, `agent: true`, is redeemed with `{"secret",
  "token": true}` for a token device alone. `Relink` makes an invite for a
  person already there, to make a passkey again.
- **Tokens.** A token is `<device id>.<secret>`, its secret 256 random bits
  as hex. The daemon keeps only its SHA-256, compares it in constant time,
  and never shows or logs a token. It keeps no secret of a passkey, only its
  public key. The daemon tries at most 10 pairings, invites and sign-ins a
  minute, right or wrong, and answers `429` beyond.
- **Devices.** `GET /liton/v1/devices` lists the devices of the person
  asking, `{"devices": [{"id", "name", "created_at", "seen_at",
  "expires_at", "current"}]}`, with times in milliseconds, `expires_at` 0
  for a token device, and the one asking `current`. `POST
  /liton/v1/devices/revoke` with `{"id"}` signs one out, whose token is
  refused from then on; revoking the device asking also clears its cookie.
- **When.** `LITON_AUTH` decides. `on`, the default, requires a device
  signed in unless the daemon listens on loopback alone (`LITON_HOST` is
  `127.0.0.1`, `::1` or `localhost`) and the request carries none of a
  proxy's `Forwarded`, `X-Forwarded-*` or `X-Real-IP` headers, so
  `zig build run` works as it is; a request without one is then the
  owner's. `required` always requires one, and is what a daemon behind a
  proxy on the same machine needs, should the proxy forward without those
  headers. `off` never does, for development only.
- **Federation.** A daemon is a client of its remotes like any other: pair it
  as the CLI does, or redeem an agent's invite for a token, and give it the
  token with `LITON_PROVIDER_TOKENS`, comma-separated as `name=token`, or as
  the password of a liton host (Hosts), which it sends as
  `Authorization: Bearer`. The remote sees it as the person the token
  belongs to, with their role, and removing that person cuts it off.

### Manifest

`GET /liton/v1/manifest` lists what the daemon offers, and the topics of each
capability as patterns:

```json
{
  "protocol": 1,
  "daemon": { "id": "liton", "name": "liton" },
  "providers": [
    { "id": "paseo", "name": "Paseo", "capabilities": [{ "name": "chat", "version": 1 }, …] }
  ],
  "transformers": [
    { "id": "attention", "name": "Attention", "offers": { "name": "attention", "version": 1 }, "uses": [{ "name": "chat", "version": 1 }] }
  ],
  "topics": [
    { "capability": { "name": "chat", "version": 1 }, "patterns": ["sessions", "timeline/<session_id>"] }, …
  ],
  "setup": {
    "default_preset": "Developer",
    "default_theme": "Pastoral",
    "presets": [{ "name": "Developer", "snapshot": { "version": 6, "shell": "Workbench", "columns": […], "collapsed": [], "hidden": [], "theme": "" } }, …],
    "themes": [{ "name": "Pastoral", "scheme": "Dark", "accent": "#e8c872", … }, …]
  },
  "access": { "role": "operator", "locked": false },
  "address": "https://box.example.ts.net",
  "version": { "version": "0.3.0", "commit": "4250da7…" }
}
```

A capability is offered when a provider supplies it or a transformer derives
it. A client binds to capabilities, never to providers; it uses the manifest to
show what is missing and who could supply it. `access` is the role of the
device asking, `operator` unless its key holds another, and whether the role
locks its UI, whose layout and Settings then stay as they are. `address` is
where the box's UI is, which the links it gives begin with: at the box's
name, `https://<LITON_RP_ID>`, with the port asked at if the request came
to that name, or `http://localhost:<port>`; without one, where the request
came to. `version` is the version of liton served, as the build wrote it
beside the UI (`www/version.json`), and the git commit it was built from,
"" for none; the daemon reads it again for each manifest and each poll,
whose answers tell it as `version` too, so a client running an older UI,
such as a tab left open across an upgrade, sees that a newer one is served.
It is left out when the daemon serves no `version.json`.

`setup` holds what the daemon's setup (design.md, Setups) offers its
clients: its presets, each a layout as a client saves it, a snapshot, with a
name, and the one a client starts with; and its themes (`Setup.Theme`) and the
one a snapshot naming none shows; and `report_project`, the project Report a
problem with liton files in, "" for the one the UI picks (Sharing a
project). Its types are `Setup.Offered`, `Setup.Preset`
and `Setup.Theme` in the `setup` package. A daemon may leave it out, and a
client then offers presets and themes of its own.

### Call

`POST /liton/v1/call`

```json
{ "capability": "chat.v1", "provider": "paseo", "request": { "SendMessage": { "session_id": "…", "text": "…" } } }
```

`provider` is optional; without it the daemon asks every provider of the
capability and merges the answers, each item tagged with its `provider`. With
it, only that provider's items and sessions are reached. The answer is the
capability's `Response`, or an error:

```json
{ "Ok": "Accepted" }
{ "Err": { "code": "NotFound", "message": "no session fix-auth" } }
```

Error codes are a closed set shared by all capabilities:

| code | when |
|---|---|
| `BadRequest` | the body isn't a call, the capability's name is malformed, or the request isn't one of the capability's requests |
| `NotFound` | no such session or pending permission request, or the named provider doesn't offer the capability |
| `Unavailable` | the provider can't be reached |
| `Refused` | the provider said no, such as to liton's password, or a transformer's guard did, such as past a limit (Limits) |
| `Unsupported` | the daemon offers no such capability or version, or the capability has no calls (`workspace.git.v1`, `files.v1`) |
| `Overloaded` | try later (not used yet) |

The calls: `chat.v1`'s `ListSessions`, `WatchSession`, `SendMessage`,
`AnswerPermission`, `Cancel`, `Create`, `Rename`, `Archive`, `Configure`,
`ListHistory`, `Unarchive` and `Reconnect`;
`attention.v1`'s `ListItems`, `Settle`, `Snooze`, `Unsettle` and `Seen`;
`workspaces.v1`'s `ListWorkspaces`, `Create`, `Rename`, `Pin`, `Archive`,
`RenameProject` and `OpenProject`; `review.v1`'s `AddComment`, `EditComment`, `DeleteComment`,
`Resolve`, `Reopen` and `Send` (Review, below); `voice.v1`'s `Begin`,
`Finish` and `Cancel` (Audio, below); `rooms.v1`'s `ListRooms`, `Send`,
`React`, `Unreact`, `Join` and `Leave` (Rooms, below); `tickets.v1`'s
`ListTickets`, `GetTicket`, `Comment`, `SetStatus`, `SetAssignees`, `Link`
and `Unlink` (Tickets, below); `schedules.v1`'s `ListSchedules`, `Inspect`, `Create`, `Update`,
`Pause`, `Resume`, `RunOnce` and `Delete` (Schedules, below); `usage.v1`'s
`Refresh` (Usage, below); `limits.v1`'s `SetLimit` and `ClearLimit`
(Limits, below).

`{"SendMessage": {"session_id", "text"}}` prompts a session's agent. While
it works on a turn, the message interrupts it, or with `"while_running":
"Steer"` joins the turn, as Paseo's `activeTurnBehavior` `steer`; Paseo
sends `"Interrupt"` as `interrupt`, and the mock takes a steer as a word that
it goes on.
Its `attachments`, if any, go with it: `{"Image": {"name", "mime_type",
"data"}}`, the bytes in base64, `{"Text": {"name", "text"}}`, a text
file's text, or `{"File": {"name", "mime_type", "data"}}`, a PDF, a Word
(.docx), Excel (.xlsx) or PowerPoint (.pptx) file or a ZIP archive (.zip),
by its type or else its name, its bytes in base64, of up to 10 MB as a
room's files are. The daemon sends a Word document, a spreadsheet, a
presentation or an archive as its text, as a room agent's `read_file`
reads it (Agents, below), a `Text` named for the file, and a PDF as
itself. Paseo gets images as its `images`, text
files as `text` attachments titled by their names, and a PDF as Paseo's
own app sends a file (Paseo 0.16): the daemon gives Paseo the file to keep
(`file.upload.request` and its binary frames), and the message's
`uploaded_file` attachment tells the agent where it is, for it to read as
it reads any file, as Claude Code reads a PDF's pages. A call holds at
most 16 MB, answered `413` beyond; an image whose `data` isn't base64, or
a file of another kind, too large or that can't be read, is `BadRequest`,
saying why.

The daemon keeps a message's files, and its timeline's `{"UserMessage":
{"text", "attachments"}}` names them: `{"Image": {"id", "name",
"mime_type"}}`, `{"Text": {"id", "name"}}` (a document sent as its text
too) or `{"File": {"id", "name", "mime_type"}}` (a PDF), `attachments` left
out for a message sent with none. `GET /liton/v1/attachments/<id>` answers
a file's bytes as its type, a `File` as a download by its name
(`Content-Disposition: attachment`), which never change, so a client
fetches them only to show them and no poll carries them. Paseo's timeline
keeps a message's text alone, so a message sent from elsewhere, as from
Paseo's own app, names no files: the daemon sends each message with a `messageId` of its own, and
knows the user message Paseo records by it (its `clientMessageId`). The same
id lets Paseo record a message that steers a turn, which joins that turn
rather than ending it.

`{"Cancel": {"session_id"}}` stops a session's running turn, as an agent's
own stop button does, and is `Accepted` once the provider stopped it (from
Paseo, its `cancel_agent_request`). A session that isn't running is left as
it is, and accepted too.

`{"Reconnect": {"session_id"}}` starts a session's agent again on the
conversation it kept, so it reads its MCP servers and their sign-ins anew,
such as one signed in to since it started (connections.v1), and is
`Accepted` once its provider did. It stops a running turn. From Paseo, it is
`refresh_agent_request`, which resumes the agent's own session in a new
process; the mock's agents have no MCP servers, and it accepts it.

`{"AnswerPermission": {"session_id", "request_id", "allowed"}}` answers a
timeline's `PermissionRequested`. A request is `{"request_id", "tool",
"description"}`, the tool and a line of what it would do, and, when its
provider tells more, its `body` as Markdown, such as a plan to approve, and
its own `choices`, each `{"id", "label", "allows", "style"}` with `style`
`Primary`, `Secondary` or `Danger`; an attention.v1 item's `permissions`
are such requests. Answering one with choices may name the choice taken,
`"choice": id`, with `allowed` as it `allows`; a choice the request doesn't
offer is `BadRequest`. The `PermissionAnswered` that follows names it too.
From Paseo, a plan's body is its request's `input.plan` and its choices its
`actions`, such as Claude's Reject, Implement and Implement with the mode it
planned from, the choice sent as `selectedActionId`. The mock asks for a
plan when a message mentions one.

Sessions, workspaces and projects are renamed, pinned and archived where
their provider keeps them:

```json
{ "capability": "chat.v1", "request": { "Rename": { "session_id": "fix-auth", "title": "Fix the login" } } }
{ "capability": "chat.v1", "request": { "Archive": { "session_id": "fix-auth" } } }
{ "capability": "workspaces.v1", "request": { "Rename": { "workspace_id": "main", "name": "Main" } } }
{ "capability": "workspaces.v1", "request": { "Pin": { "workspace_id": "main", "pinned": true } } }
{ "capability": "workspaces.v1", "request": { "Archive": { "workspace_id": "main" } } }
{ "capability": "workspaces.v1", "request": { "RenameProject": { "project_id": "liton", "name": "liton" } } }
{ "Ok": "Accepted" }
```

`OpenProject` makes a folder of the box a project with a workspace of it, or
finds the one it already is, and answers the workspace's id; a box whose
provider lists no workspace yet, such as a fresh Paseo, gets its first this
way. From Paseo, it is `open_project_request`; the mock opens none.

```json
{ "capability": "workspaces.v1", "request": { "OpenProject": { "directory": "/srv/office" } } }
{ "Ok": { "Created": { "workspace_id": "wks_0123456789abcdef" } } }
```

A session's model, mode and thinking level switch with `Configure`, each
left out to leave it as it is, the ids its agent's `models`, the session's
`modes` and the model's `thinking` levels name:

```json
{ "capability": "chat.v1", "request": { "Configure": { "session_id": "fix-auth", "model": "claude-opus-4", "mode": "plan", "thinking": "high" } } }
{ "Ok": "Accepted" }
```

Each answers `Accepted` once the provider took it, and the next listing
shows it: a new title or name, a workspace's `pinned`, and an archived
session or workspace left out. A name `""` gives back the one the provider
derives. A session has no pin of its own, as Paseo pins workspaces and not
agents: a client pins the workspace a session works in, a session without
one can't be pinned, and projects can be neither pinned nor archived. From
Paseo these are its `update_agent_request` (the agent's name),
`archive_agent_request`, `workspace.title.set.request`,
`workspace.pin.set.request`, `archive_workspace_request` and
`project.rename.request`, and `Configure` its `agent.config.apply.request`,
or with a Paseo that doesn't list `agentConfigApply` among its features,
its `set_agent_model_request`, `set_agent_mode_request` and
`set_agent_thinking_request` one after the other; the mock's agents offer
two models of three thinking levels each and a few modes, and refuse others;
Paseo can't unarchive a workspace over its protocol, and neither can liton.
The mock keeps its own changes.

`ListHistory` pages through every session a provider keeps, archived ones
too, the latest first: those whose title, agent or directory holds `search`
(`""` for all), `limit` at a time. An archived session tells when it was
`archived`. The answer's `next` is the cursor of the next page, left out
after the last; a client sends it back as `cursor`, opaque, which holds where
each provider goes on from, so the pages of several providers go on
together. `Unarchive` lists an archived session again:

```json
{ "capability": "chat.v1", "request": { "ListHistory": { "search": "login", "limit": 50 } } }
{ "Ok": { "History": { "sessions": [{ "id": "old-readme", "provider": "mock", "agent": "claude", "title": "Tidy the README", "status": "Idle", "archived": "2026-01-01T09:00:00.000Z" }], "next": "[{\"cursor\":\"50\",\"provider\":\"mock\"}]" } } }
{ "capability": "chat.v1", "request": { "Unarchive": { "session_id": "old-readme" } } }
{ "Ok": "Accepted" }
```

An archived session's timeline still follows (`timeline/<session_id>`), for
a client to show it read only. The mock keeps the sessions it archives, and
starts with one archived a day ago. From Paseo, a page is its
`fetch_agent_history_request` with archived agents included, sorted by
`updated_at`, its `pageInfo.nextCursor` the provider's cursor, and an
archived agent's `archivedAt` its `archived`; `Unarchive` is its
`refresh_agent_request`, which lists the agent again and reloads it. Paseo
lists `agentHistorySearch` among its features from 0.3.0, so each Paseo
liton speaks (0.9.2 to 0.15.3) has a history; one that doesn't list it adds
no sessions to a page.

`attention.v1` is an inbox: one item per session, those that need you first,
then the rest by when they last changed, the latest first. An item is
`{"session_id", "provider", "title", "agent", "state", "summary",
"permissions", "signature", "updated", "unread", "set_aside"}`: `state` is
`NeedsYou`, `Failed`, `Working`, `Done` or `Idle`; `summary` the agent's last
message; `updated` when the session last changed, as
`2026-01-01T09:00:00.000Z`, as its provider tells or else as the daemon saw
it; and `unread` whether it changed since it was seen, unless its agent is
working. Where rooms.v1 holds replies of the session's agent for the person
asking to approve, its `held` lists them, as rooms.v1's topic `held` does,
and it needs them; it leaves `held` out otherwise.
`{"Seen": [{"session_id", "through"}]}` marks each session seen as
its item was `updated` (a client sends it when the user opens one); through
`""`, it is unread again. Sessions it doesn't list are ignored. `Settle` and
`Snooze` take the item's `signature` and set it aside until that changes.

`Create` starts an agent, and creates a workspace:

```json
{ "capability": "chat.v1", "request": { "Create": { "place": { "Workspace": "main" }, "agent": "claude", "model": "claude-opus-4", "mode": "plan", "thinking": "high", "prompt": "Find the TODOs" } } }
{ "Ok": { "Started": { "session_id": "claude-1767258000000" } } }
{ "capability": "workspaces.v1", "request": { "Create": { "project_id": "liton", "kind": "Worktree", "branch": "docs" } } }
{ "Ok": { "Created": { "workspace_id": "workspace-1" } } }
```

An agent starts in a workspace, `{"Workspace": id}`, of the provider that
lists it, or in a directory, `{"Directory": path}`, of the provider the call
names. Its `agent` is a kind its provider offers (the `agents` topic);
`model`, `mode` and `thinking` are left out for the provider's defaults, and
`prompt` is `""` for none. A
workspace is a `Checkout` of its project's directory, or a `Worktree` on a
new branch, `branch` or one the provider names when it is left out. Both
answer once the provider made it, before it lists it; a client shows it as
starting until a listing has it. The mock provider starts its scripted
agents in its workspaces and makes workspaces of its project.

From Paseo, an agent is its `agent.create.request`, in the workspace's
directory, with an id the daemon picks, its idempotency key too; a
workspace is its `workspace.create.request`, a `wks_` id
picked likewise, a checkout its `directory` source and a worktree its
`worktree` source branched off the project's directory. Each is one write
over a connection of its own, and the next poll lists what it made. The
`agents` it starts are its available providers
(`list_available_providers_request`), asked in the daemon's cycle at most
every minute while a poll watches them.

### Subscribe

`POST /liton/v1/poll` follows any number of topics at once, each after the
cursor the client has (`""` for none):

```json
{ "topics": [
  { "capability": "chat.v1", "topic": "sessions", "after": "" },
  { "capability": "chat.v1", "topic": "timeline/fix-auth", "after": "41" },
  { "capability": "workspace.git.v1", "topic": "changes/fix-auth/Uncommitted", "after": "9618…" }
] }
```

The answer gives each topic, in order, its new events and its new cursor, or no
events when nothing changed:

```json
{ "topics": [
  { "capability": "chat.v1", "topic": "sessions", "cursor": "1433…", "events": [{ "Sessions": [ … ] }] },
  { "capability": "chat.v1", "topic": "timeline/fix-auth", "cursor": "43", "events": [{ "Entry": { "sequence": 42, "event": … } }, …] },
  { "capability": "workspace.git.v1", "topic": "changes/fix-auth/Uncommitted", "cursor": "9618…", "events": [] }
] }
```

| capability | topic | kind | event |
|---|---|---|---|
| `chat.v1` | `sessions` | snapshot | `{"Sessions": [Session]}` |
| `chat.v1` | `timeline/<session_id>` | append-only | `{"Entry": {"sequence", "event"}}`, one per entry |
| `chat.v1` | `importable` | snapshot | `{"Importable": [{"session", "directory"}]}` |
| `chat.v1` | `agents` | snapshot | `{"Agents": [{"provider", "agent", "models", "modes", "default_mode"}]}`, the kinds of agent each provider starts |
| `attention.v1` | `items` | snapshot | `{"Items": [Item]}`, what needs you first, then the latest |
| `workspaces.v1` | `list` | snapshot | `{"Listed": {"projects", "workspaces"}}` |
| `workspace.git.v1` | `changes/<context>/<scope>` | snapshot | `{"Changes": {"workspace", "status", "changes", "commits"}}` |
| `workspace.git.v1` | `file/<context>/<scope>/<path>` | snapshot | `{"File": {"path", "hunks"}}` |
| `files.v1` | `tree/<context>/<path>` | snapshot | `{"Tree": {"path", "listing"}}` |
| `files.v1` | `file/<context>/<path>` | snapshot | `{"Contents": {"path", "read"}}` |
| `voice.v1` | `status` | snapshot | `{"Status": {"stt": "Ready"}}`, or `"Loading"`, or `{"Down": reason}` |
| `review.v1` | `threads/<context>` | snapshot | `{"Threads": {"round", "next", "threads", "comments"}}` |
| `rooms.v1` | `rooms` | snapshot | `{"Rooms": [Room]}` |
| `rooms.v1` | `members/<room_id>` | snapshot | `{"Members": [Member]}` |
| `rooms.v1` | `messages/<room_id>` | append-only | `{"RoomEntry": {"sequence", "event"}}`: the room's top level and its threads' summaries |
| `rooms.v1` | `thread/<room_id>/<root>` | append-only | `{"RoomEntry": {"sequence", "event"}}`: a thread's replies |
| `rooms.v1` | `held` | snapshot | `{"Held": [Held]}`: the agents' replies held for the person asking to approve (see Rooms) |
| `rooms.v1` | `notes/<room_id>` | snapshot | `{"Notes": [Note]}`: the room's notes, the oldest first (see Rooms) |
| `rooms.v1` | `inbox` | append-only | `{"RoomEntry": {"sequence", "event"}}`: the messages, by others, for the person asking in the rooms they are a member of, each `Posted`: those that mention them, and an agent's replies in a thread they started or mentioned it in (see Rooms) |
| `tickets.v1` | `list` | snapshot | `{"Tickets": {"sources", "tickets"}}` |
| `tickets.v1` | `ticket/<ticket_id>` | snapshot | `{"Ticket": {"summary", "body", "comments"}}` |
| `tickets.v1` | `links` | snapshot | `{"Links": [{"session_id", "ticket_id", "inferred"}]}` |
| `schedules.v1` | `schedules` | snapshot | `{"Schedules": [Schedule]}` |
| `schedules.v1` | `runs/<schedule_id>` | snapshot | `{"Runs": [Run]}`, the latest first |
| `usage.v1` | `reports` | snapshot | `{"Reports": [Report]}`, each account's windows and balances |
| `limits.v1` | `status` | snapshot | `{"Limits": {"limits", "sessions", "weeks"}}`, how near each session and account is to its limit |

`importable` lists the sessions a provider keeps but doesn't run, such as a
sandboxed agent's, read only, each with the directory it worked in.

Besides its `id`, `provider`, `agent`, `title` and `status`, a session tells
what its provider knows, each field left out otherwise: `model`, the
`workspace` it works in (`{"directory", "id"}`, `id` left out when the
provider has no such workspace), the `branch` checked out there, and when its
running turn started (`running_since`) and it last changed (`updated`), as
times such as `2026-01-01T09:00:00.000Z`. Paseo's come from its agent list
(the model, `activeTurn.startedAt`, `updatedAt`, and the branch it placed the
agent on), so they cost no request of their own. `running_since` holds
while its agent works on a turn, waiting for you too, for a client to show
how long it has been working.

A session tells too, as far as its provider does, the `mode` it works in and
its `thinking` level, by their ids, the `modes` it can switch to, each
`{"id", "label"}`, and the `usage` of its last turn: `{"context_used",
"context_max", "input_tokens", "cached_input_tokens", "output_tokens",
"cost_usd"}`, each left out when not told, the tokens of its context window
used and at most, those read (of them cached) and written, and its cost in
US dollars. An `agents` kind tells the `models` it runs, each `{"id",
"label", "default", "context_max", "thinking"}` with its thinking levels
`{"id", "label", "default"}`, the `modes` it offers and its `default_mode`,
each left out when its provider doesn't tell. From Paseo, these are an
agent's `currentModeId`, `effectiveThinkingOptionId` (or its
`thinkingOptionId`), `availableModes` and `lastUsage`, and a provider's
models and modes in its `get_providers_snapshot_request`.

A session tells its `summary` too, once one is written: `{"goal", "done",
"now", "at"}`, a sentence each of what the session is for, what it has done
and what happens now, and when the turn it covers ended. It is a field of
the session rather than a topic of its own: the lists that title a session
by its goal already poll `sessions`, and a summary is three sentences.
The mock writes one after each turn from the turn itself. For Paseo's, the
daemon asks Paseo (0.15 or later, whose `server_info` lists the
`backgroundAgents` feature) for a background agent on the session's
smallest model, held to a JSON schema, 30 s after a turn ended, given what
happened since and the summary so far: one agent per summary, at most two
at a time, for the sessions whose timelines it fetches. Paseo archives the
agent once it answered, and neither Paseo's lists nor liton's show it.

Where a turn ends, a timeline has a `{"TurnEnded": {"started", "ended"}}`
after the turn's last event: once its agent finished, failed or was stopped,
and before a message that interrupts it, with when the turn started, left
out when the provider doesn't tell, and when it ended, for a client to fold
the turn and say how long it worked. From Paseo, a turn starts at its user
message, or its `activeTurn.startedAt`, and ends at the agent's `updatedAt`
once liton sees it stop, or at the turn's last entry in history fetched
after it ended. The mock times its own.

A `changes` or `file` context is a session id, or `workspace:<id>`
(`room:<id>` and `ticket:<id>` also name contexts, but no workspace, so their
events are `Unknown`); its scope
is `Uncommitted`, `AgainstBase` or `Commit:<sha>`. A `changes` event holds the
workspace (`Unknown` while it can't be read), its status, the scope's changed
files with their `fingerprint`, and the branch's commits. A `file` event holds
the hunks of one of those files, none when the scope has no such file; its path
is written with `%` as `%25` and `/` as `%2F`, so `src/Auth.roc` is
`file/fix-auth/Uncommitted/src%2FAuth.roc`.

`files.v1` reads the files of the same contexts' workspaces, a path relative
to the workspace's directory and escaped the same way, `.` for the directory
itself: `tree/fix-auth/.`, `file/workspace:main/src%2FAuth.roc`. A `tree`
event's `listing` is `{"Listed": [{"name", "kind", "size", "modified"}]}`,
each `kind` `File`, `Directory` or `Symlink` (Paseo follows links, and says
no `Symlink`). A `file` event's `read` is
`{"Text": {"text", "truncated", "size", "modified"}}`, the text's first
256 KiB at most (`truncated` if there is more), or `{"Binary": {"size",
"modified"}}`, or `"TooLarge"` (Paseo sends files up to 1 MiB). Either is
`"Unknown"` until the provider has read it, or when the context has no
workspace, and `{"Unreadable": "…"}` with why, such as when there is no such
path. Paseo answers both from its `file_explorer_request`, asked when a topic
is first polled and again only while polls watch it and what was read is 10 s
old, in the daemon's cycle of Paseo requests.

A file's bytes travel apart from the topics, as attachments' do: `GET
/liton/v1/workspace-files/<context>/<path>` answers the file at `path` of
the context's workspace, to whoever may use `files.v1`, as a download by
its name (`Content-Disposition: attachment`), with its type. Its context and
path are percent-encoded, the path's `/` as `%2F`, so `assets/deck.html` of
the session `fix-auth` is `/liton/v1/workspace-files/fix-auth/assets%2Fdeck.html`
(`Files.address`). With `?open` it is shown in place where a browser shows
such a file itself, by its extension (`Files.shown`): an HTML page sandboxed
(`Content-Security-Policy: sandbox allow-scripts allow-popups
allow-modals`), in an origin of its own, so its scripts run but reach
nothing of liton's, its cookie or its API; a PDF in the browser's viewer,
framed by liton's pages alone; an image or a text file as itself, with no
script run. Another file still downloads. The path is relative to the
workspace and never `..` or absolute, answered `404` otherwise, as a path
that isn't there is. A file larger than `LITON_FILE_LIMIT_MB` (default 50)
is `413`. Paseo reads it, refusing a path that leaves the workspace through
a link as well: the daemon asks for a token (`file_download_token_request`),
then the file from Paseo's `GET /api/files/download?token=…`, wherever
Paseo runs. A remote's workspace's file is fetched from the remote, as it
serves it. Clients show it from liton's own address, so it needs nothing
of the agent's.

A cursor is opaque to the client: for an append-only topic the last sequence
number, for a snapshot topic a fingerprint of its value, whose one event is the
whole new value. A client asks again with the cursors it was given. A topic the
daemon can't follow keeps its cursor, has no events and says why, without
failing the others: `"error": {"code": "NotFound", "message": "chat.v1 has no topic …"}`
(`Unsupported` for a capability it doesn't offer, `BadRequest` for a cursor that
isn't the topic's). A body that isn't a poll is answered `400`.

Polling a topic also tells the daemon someone wants it, which is what drives the
daemon's own budgeted work upstream (see design.md, Paseo load). The daemon
notes what all of a poll's topics want before asking upstream, so one poll costs
at most one round of upstream work.

A poll with `"cached": true` is answered at once from what the daemon keeps. It
notes what its topics want as any poll does, but asks no provider: its answer
says `"refresh": true` when the daemon has providers to ask (Paseo, remotes),
and `POST /liton/v1/refresh`, with no body, asks them what polls watch, when
due, and answers `{}` once done. A client keeps one refresh on its way and polls
again when it answers. `POST /liton/v1/tick`, as `application/json` with no body and no device, does
the rest of what a poll does, so it goes on while no client polls: room agents'
permission requests answered and their replies posted, tickets moved on and
hosts told of their triage. The daemon answers it `204` only when it is sent to
its loopback name (`127.0.0.1`, `localhost`, `[::1]`) and no proxy forwarded
it, and `403` otherwise; liton's NixOS module sends one every `tickSeconds`
(default 2) from a service beside the daemon, `liton-tick`. In a cached poll's answer, a topic whose provider hasn't
been asked about it since a poll first watched it, such as a Paseo session's
timeline or workspace, or a remote's topic, is `"refreshing": true`, with the
events the daemon kept: none if it kept nothing, which a client shows as
loading rather than empty. A poll without
`cached` asks the providers due before answering, as before, so clients that
don't refresh, and daemons polling another, see no change.

The same topics will also stream: `GET /liton/v1/stream?topic=…` as server-sent
events with the cursor as the event id, so a reconnect resumes with
`Last-Event-ID`. Polling stays as the fallback.

### Review

`review.v1` is a review of a context's code, as crit.md does it: comments
on lines of a file or a diff, and on the whole review, collected as drafts
and sent to the agent as one message. The daemon hosts it itself, as its
`review` provider, for every context while some provider offers `chat.v1`,
and keeps each context's review in SQLite; a provider outside the daemon
needn't offer it.

A context's `threads/<context>` topic is its review: the rounds sent
(`round`), its threads and the comments on the whole review. A thread is
anchored to lines, numbered from 1:

```json
{ "id": "t2", "outdated": false, "resolved": false,
  "anchor": { "path": "src/Auth.roc", "scope": "File", "side": "New", "start_line": 2, "end_line": 3, "quote": "…" },
  "comments": [{ "id": "c1", "author": "Me", "text": "Should this fall back to `/`?", "state": "Draft" }] }
```

An anchor's `scope` is `File`, the file as it is, or the diff of
`Uncommitted`, `AgainstBase` or `{"Commit": sha}` (workspace.git.v1's
scopes), on its `New` side, or its `Old` one for removed lines. `quote` is
the text of its lines. A comment is by `Me` or an `Agent`, and its `state`
is `Draft` or `{"Sent": round}`. Each poll of the topic finds a thread's
lines again in the file as the daemon has it (files.v1's `file/` topic,
asking nothing upstream): where they were, or else where the quote is,
the nearest if it is in several places, the thread moving there; a thread
whose quote is gone is `outdated`. A commit's lines and removed ones don't
move.

```json
{ "capability": "review.v1", "request": { "AddComment": { "context": "fix-auth", "place": { "Lines": { "path": "src/Auth.roc", "scope": "File", "side": "New", "start_line": 2, "end_line": 3, "quote": "…" } }, "author": "Me", "text": "Why?" } } }
{ "capability": "review.v1", "request": { "Send": { "context": "fix-auth", "session_id": "fix-auth" } } }
{ "Ok": { "Sent": { "round": 1 } } }
```

Each call names its context as topics do. `AddComment` adds a comment
under a thread (`{"Thread": id}`), on lines as a new thread (`{"Lines":
anchor}`) or on the whole review (`"Overall"`); a comment of yours is a
draft, an agent's is sent. `EditComment` and `DeleteComment` change a
draft alone (else `BadRequest`), and a thread goes with its last comment;
`Resolve` and `Reopen` a thread, which a new comment reopens. Each answers
`Accepted`, or `NotFound` for no such thread or comment. Ids are numbered
from the review's `next`, so a client applying a call to the review it has
shows what the daemon will (`Review.applied`). `Send` sends the drafts to
the session as one chat.v1 message and, once its provider took it, marks
them sent in the next round, answering `{"Sent": {"round"}}`; with no
drafts it is `BadRequest`, and a message the provider refuses leaves them
drafts, answering its error. The message is Markdown an agent can follow:

````markdown
# Review, round 1

2 comments. Each heading is a file and its lines, with the lines quoted; reply to each by its heading, then revise.

## src/Auth.roc:2-3

```roc
	redirect_to = request.came_from
	Session.start(redirect_to)
```

Should this fall back to `/`?

## Overall

Looks good otherwise.
````

A heading says where a diff's lines are, as in `src/Auth.roc:41
(the uncommitted diff, removed lines)`, and a thread's earlier comments
are quoted under its lines.

### Rooms

`rooms.v1` is rooms where people and agents talk: channels, forums, direct
conversations and announcements, from any NIP-29 relay or other source of
rooms ([research/buzz-provider.md](research/buzz-provider.md)). It names no
relay and no event kinds; ids are opaque strings, such as a group's UUID, an
event id and a public key.

```json
{ "id": "general", "provider": "mock", "name": "general", "kind": "Channel", "topic": "The team",
  "private": false, "archived": false, "joined": true, "unread": "Unknown", "links": [], "me": "you" }
{ "id": "scout", "provider": "mock", "name": "Scout", "kind": { "Agent": { "owner": "you" } }, "role": "Member", "presence": "Online" }
```

A room's `kind` is `Channel`, `Forum`, `Direct` or `Announce`; a forum's
top-level messages are its posts, each with a thread of replies. `unread` is
`{"Counted": {"messages", "mentions"}}` or `"Unknown"`: the messages at its
top level you haven't seen, and those for you anywhere in it, which
`unread_threads`, left out when unknown, counts by thread, `[{"root",
"mentions"}]`; `links` the
repositories or projects it discusses as clone URLs, and `me` your member id
there, when the provider knows it. A member is a `Person` or an `Agent`, with
its `owner` only when its provider verified it; its `role` is `Owner`,
`Admin`, `Member` or `Guest`, and its `presence` `Online`, `Away`, `Offline`
or `Unknown`.

A room's `messages/<room_id>` and a thread's `thread/<room_id>/<root>` are
append-only, each entry a `sequence` and an `event`: `{"Posted": Message}`,
`{"Edited": {"id", "text"}}`, `{"Deleted": {"id"}}`, `{"Reacted": {"id",
"emoji", "by", "added"}}`, `{"Threaded": {"root", "replies", "last_reply",
"participants"}}`, a thread's summary, `{"Typing": {"member", "place"}}`,
`{"Working": {"member", "place", "since", "steps"}}`, an agent working on a
turn where it types, since `since`, and its latest steps in plain words,
the latest last, which a client shows until it posts there, or
`{"Failed": {"id"}}`, which marks an agent's message as why it couldn't
answer.
A message is `{"id", "room_id", "author", "text", "time", "place",
"mentions", "reactions", "edited", "deleted", "files"}`, its `place` `"TopLevel"` or
`{"Reply": {"root", "parent"}}`, its reactions `[{"emoji", "by"}]`, and
its `files`, left out for none, `[{"id", "name", "mime_type", "size"}]`,
`size` in bytes. A
room's topic holds its top-level messages, what happens to them, and each
thread's summary; a thread's, its replies and what happens to them. The
sequence is the provider's, in the order events arrived, so a client resumes
after it, and orders messages by their `time`.

```json
{ "capability": "rooms.v1", "request": { "Send": { "room_id": "general", "text": "@Scout thanks", "place": { "Reply": { "root": "m1", "parent": "m1" } }, "mentions": ["scout"] } } }
{ "Ok": { "Sent": { "message_id": "m9" } } }
{ "capability": "rooms.v1", "request": { "React": { "room_id": "general", "message_id": "m1", "emoji": "+" } } }
{ "Ok": "Accepted" }
```

`Send` posts a message in a room or replies in a thread, the first reply
starting it, and answers `Sent` with its id once the provider took it; a
client shows it sending until its `Posted` arrives. Its `files`, if any,
are files of any kind the message carries, each as chat.v1's attachments
are, or `{"File": {"name", "mime_type", "data"}}`, its bytes in base64; a
message with files needs no text. `React` and `Unreact`
add and take back your reaction, `Join` and `Leave` make you a member of a
room or no longer one. Each answers `Accepted`, or `Rejected` with why, such
as for a room you haven't joined; `ListRooms` answers `{"Rooms": [Room]}`.
The mock provider keeps three rooms, one a forum, where its agents type and
then answer when a message mentions them.

The daemon keeps rooms of its own, the provider `rooms`, in its database:
a room's id is its name's letters and digits, lowercased and joined by
hyphens, a member is a person of the box (people.v1), an `Agent` when the
person is one, and `me` is the person asking. A private room is listed to
its members and to operators. A member posts and reacts, and in an
announcements room only its admins post; a room is joined freely when it is
open, else by its admins and operators, who add its members with people.v1's
`AddMember`. A request the daemon refuses answers `Rejected` with why,
such as "you aren't a member of this room: ask one of its admins to add you".
It counts what is unread in the rooms you are a member of, since you
joined: a room's `messages/<room_id>` or a thread's topic, followed, is seen
through its latest message. A message is for you when it mentions you, or
is an agent's reply in a thread you started or mentioned that agent in, as
its answer to you is; those count as `mentions` and reach your `inbox`.
It keeps a message's files, each of up to 10 MB, and `GET
/liton/v1/room-files/<id>` answers one to whoever may see its room, as its
type, which never changes: an image to show, anything else as a download by
its name (`Content-Disposition: attachment`). `GET
/liton/v1/room-files/<id>/preview` shows it in place: a PDF or an image as
itself, inline, a PDF framed by pages of the daemon alone and unsandboxed,
since a browser's PDF viewer won't open in a sandbox; a spreadsheet's first
sheet, its first 500 rows, as an HTML table; and a Word document's, a
presentation's or a text file's text, as an agent reads it, as an HTML page,
each sandboxed with no scripts. Another file answers 415 with why.
An archived room is in no one's `rooms` and refuses every request, but its
messages, members and files are kept; the topic `archived` lists the
archived rooms the person asking would see were they not, as `rooms` does.
A room's id never changes: renamed, it keeps its id, so a setup's room,
which the daemon makes at start unless it has one of that id, is neither
made again under its old name nor brought back once archived.
The box's people are people.v1's: its topic `people` lists them, each
`{"id", "name", "role", "agent", "owner", "passkeys", "devices"}`, with the
invites not used, the roles whoever asks may invite into and the agents
added, and its
requests invite (`Invite`, `Relink`), remove (`Remove`), rename (`Rename`),
cancel an invite (`Cancel`), make a room (`CreateRoom`), rename it and set
its topic and whether it is private (`UpdateRoom`, `{"room", "name",
"about", "private"}`), archive and restore it (`ArchiveRoom`,
`RestoreRoom`, `{"room"}`), and add or take a
person out of one (`AddMember`, `RemoveMember`). Its topic `audit`, which
operators alone follow, is the latest 200 changes to people, passkeys,
devices, invites, rooms and their members, who made each and when.

An agent the daemon answers as is added, not invited: an operator's
`AddAgent` makes a person holding `role`, `agent` or another role the
setup declares but `operator`, a member of its rooms
at once, with no device or link, and answers `{"Added": {"person"}}`. The
topic `people` lists each such agent under `agents`, `{"person",
"answers", "paused", "approver", "threads", "can"}`: what it answers with, `{"workspace",
"agent", "model", "instructions"}`, the workspace (workspaces.v1) whose
provider runs its sessions, the kind of agent (chat.v1's `agents`), its
model, "" for the agent's default, and what each session starts with;
whether it is paused; the role whose people approve its replies, ""
for none; and `can`, what its role lets its sessions do in liton (Agents):
the titles of their tools, such as `"Create tickets"`, and, when the role
limits its tickets to `projects`, `"In the projects Feedback"`. An
operator changes these, and its role, with `SetAgent` and `Pause`, and
`Remove` takes the agent out of its rooms, as it does a person.

Such an agent is chat routed by mentions. A message that mentions it in a
room it is a member of goes to the session behind the message's thread,
the message itself when it is at the top level: the first mention there
starts one (chat.v1's `Create`) in the agent's workspace, its prompt the
agent's name and room, its instructions, the room's notes, its five
latest other threads in the room it answered in, each by its first
message and the agent's last answer there, and the thread so far, each
message by whom said it; a later one tells the session what was said
since, steering the turn it works on if one runs (`SendMessage` with
`while_running: "Steer"`) rather than starting another. In a thread the
agent is part of, one it was mentioned in, a reply that mentions no one
but its author goes to it as though it mentioned it, to the agent that
answered there last where several are, else the one asked there last; a
reply that mentions someone else and not it leaves it out, a top-level
message asks only the agents it mentions, and what a room agent posts,
its answers, approved or not, among them, asks none. The thread shows
the agent `Typing` meanwhile, and once the turn ends, the agent's last
message of it is posted there as the agent. A room agent reads its
project and runs no commands: the daemon denies whatever its session asks
permission for, but liton's own tools (`mcp__liton__…`), each call of which
the MCP face checks against the agent's role as it is then, so a session
started before the role changed asks for the tools it gained and gets them,
and searching and fetching the web (Claude Code's
`WebSearch` and `WebFetch`) where the agent's role grants `web`, and
acts in liton only through the tools its role allows (Agents). A role grants
`web` as it does a capability, by naming it in its `capabilities`; the
agent's first prompt then says it may search, and its `can` lists
`"Search and fetch the web"`. It reads those turns while clients poll, or a
tick asks (Polling), at most once a
second, from the timelines it keeps, so it asks a provider such as Paseo
nothing a poll of them wouldn't. A paused or removed agent answers no
more. Each agent's `threads` lists `{"room_id", "root", "session_id"}`,
the latest first.

While a turn runs, its thread shows what the agent does: a `Working`
entry once it starts and each time its steps change, its latest four,
each a tool its session called in plain words, such as "Reading
prices.csv", "Searching the web: bolt prices", "Fetching example.com…",
liton's own tools by what they do, as "Filing a ticket", and a file it
attaches by its name, as "Attaching quote.pdf". A turn that gives no
answer is posted as why, in plain words, such as "Scout's session stopped
before it answered" or "Scout couldn't reach its agent service, so it
couldn't answer", marked `Failed`; when the agent service, such as Paseo
while it restarts, couldn't be reached as the agent was told, it is told
again once, 3 seconds later, typing meanwhile, before it says so.
`{"Retry": {"room_id", "message_id"}}`, by a member, tells the agent of
such a message again the thread's last message, in the thread's session,
or a new one told the whole thread if that is gone, once per message.
`{"Stop": {"room_id", "root", "member"}}`, by a person who asked the
agent in the thread, by a mention or a reply mentioning no one else, a
person of the role that approves its replies or an operator, stops the turn it works on there as chat.v1's `Cancel` does,
and its retry, and posts "Stopped by" whom as the agent; what the stopped
turn leaves isn't posted, and the next mention starts it again. Each
answers `Accepted`, or `Rejected` with why, as for an agent that isn't
working there.

An agent with an `approver` holds its replies until a person of that role,
or an operator, decides: the room sees nothing of the turn meanwhile, not
even its typing. rooms.v1's topic `held` lists the replies held for the
person asking, each `{"id", "room_id", "root", "asked", "agent",
"session_id", "text", "time"}`, `asked` the text of the thread's first
message; attention.v1's item of the session shows them too. `{"Approve":
{"held_id", "text"}}` posts one in its thread as its agent, as `text`
says, edited or not, and `{"Drop": {"held_id"}}` throws it away, each
answering `Accepted` or `Rejected` with why, and noted in the audit.

Each thread being a session of its own, what a room decides is kept as
the room's notes, which its agents save as decisions are made (Agents,
`save_note`) and each new session of them is given. The topic
`notes/<room_id>` lists them to whoever sees the room, each `{"id",
"text", "by", "time", "root"}`: the member who last wrote it and when,
and the root of the thread it was saved in, "" for none. A member keeps
them too: `{"SaveNote": {"room_id", "note_id", "text"}}` adds a note
when `note_id` is "", else rewrites that one, or deletes it when `text`
is "", answering `Accepted` or `Rejected` with why. A note holds at most
2,000 bytes. The mock's rooms keep none.

```json
{ "capability": "people.v1", "request": { "AddAgent": { "name": "Scout", "rooms": ["front-desk"], "answers": { "workspace": "main", "agent": "claude", "model": "", "instructions": "You answer the front desk." }, "approver": "", "role": "agent" } } }
{ "Ok": { "Added": { "person": "5f1c0a7e2b9d4c13" } } }
{ "capability": "people.v1", "request": { "Pause": { "person": "5f1c0a7e2b9d4c13", "paused": true } } }
{ "Ok": "Accepted" }
```

### Tickets

`tickets.v1` is the issues and tickets of the trackers providers reach,
GitHub Issues and Linear first, merged: every ticket names its `provider`,
its `source` (a repository's issues, a team's tickets) and its `url` back
there. A source tells whom it knows the user as, the people its tickets can
be assigned to, and the statuses they move between, each of a `kind`,
`Open`, `Started`, `Done` or `Canceled`, whatever the source calls it:

```json
{ "id": "thebrandonlucas/liton", "provider": "github", "name": "thebrandonlucas/liton", "url": "https://github.com/thebrandonlucas/liton",
  "me": { "id": "ada", "name": "Ada" }, "people": [{ "id": "ada", "name": "Ada" }],
  "statuses": [{ "id": "open", "name": "Open", "kind": "Open" }, { "id": "closed", "name": "Closed", "kind": "Done" }] }
```

The `list` topic holds the sources and their tickets, each a summary:

```json
{ "id": "liton#3", "provider": "github", "source": "thebrandonlucas/liton", "key": "#3", "title": "Track issues and tickets",
  "url": "https://github.com/thebrandonlucas/liton/issues/3", "status": { "id": "open", "name": "Open", "kind": "Open" },
  "assignees": [{ "id": "ada", "name": "Ada" }], "labels": ["enhancement"], "waiting_on": [], "updated": "2026-01-01T09:00:00.000Z" }
```

`key` is how its source names it (`#3`, `LIN-12`); `waiting_on` the ids of
the people it waits on, such as for an answer or a review; `branch`, left out
when the source suggests none, the branch to work on it in. A ticket's
`ticket/<ticket_id>` topic adds its `body` and its `comments`, oldest first,
each `{"id", "author", "body", "created"}`, bodies in Markdown.

```json
{ "capability": "tickets.v1", "request": { "ListTickets": { "sources": [], "kinds": ["Open", "Started"], "assignee": "Me", "label": "", "text": "login" } } }
{ "capability": "tickets.v1", "request": { "GetTicket": { "ticket_id": "liton#3" } } }
{ "capability": "tickets.v1", "request": { "Comment": { "ticket_id": "liton#3", "body": "On it." } } }
{ "capability": "tickets.v1", "request": { "SetStatus": { "ticket_id": "liton#3", "status_id": "closed" } } }
{ "capability": "tickets.v1", "request": { "SetAssignees": { "ticket_id": "liton#3", "person_ids": ["ada"] } } }
{ "capability": "tickets.v1", "request": { "Link": { "session_id": "fix-auth", "ticket_id": "liton#3" } } }
{ "capability": "tickets.v1", "request": { "Unlink": { "session_id": "fix-auth" } } }
```

`ListTickets` answers `{"Listed": {"sources", "tickets"}}`, the tickets that
pass its filter: of the `sources` named (all for none), of the `kinds` named
(any for none), assigned to `"Anyone"`, `"Me"`, `"Nobody"` or
`{"Person": id}`, with the `label` (`""` for any), and whose key or title has
`text`, ignoring case (`Tickets.matches`, which clients use on the `list`
topic too). `GetTicket` answers `{"Ticket": ticket}`. `Comment`, `SetStatus`
(one of its source's statuses) and `SetAssignees` (of its source's people,
none to unassign) change a ticket where its source keeps it and answer
`Accepted`; the next poll of its topics shows it. `EditTicket` sets its title, body and labels
the same way. A status or person its source hasn't, or an empty title, is
`BadRequest`, a ticket no provider has `NotFound`.

`links` links each session to the ticket it works for: one linked by hand,
`Link`, or else the one its branch names (`"inferred": true`), the ticket
its source suggests the branch for, or else the first whose key is in it:
`lin-12-fix-login` for LIN-12, `3-tickets`, `issue-3` or `gh-3` for #3
(`Tickets.inferred`). `Unlink` unlinks a session by hand, so no branch links
it either; `Link` links it again. The daemon keeps the links set by hand,
whichever provider has the session or the ticket.

The daemon keeps tickets of its own too, provider `tickets`, in its
database. Each of its sources is a project, made by `CreateProject` with
a name and the prefix its tickets' keys start with, in capitals, or `""`
for one made of the name: the first three letters of one word, else the
words' initials, so `liton` is LIT and `Kai box` KB. `CreateTicket` makes
a ticket of one, its key the prefix and the next number, as LIT-12, in
Todo. Both answer `{"Created": {"id", "key"}}`. Every project's tickets
move between Backlog and Todo (open), In progress and In review
(started), Done and Canceled, and can be assigned to anyone the daemon
knows (People), the person asking its `me`. `LinkRepo` names the
workspaces.v1 project a project's tickets are worked in, `""` for none,
which its source then gives as `repo`.

`AttachImage` keeps an image with a project, for its tickets' Markdown:
its file's `name`, `mime_type` (PNG, JPEG, GIF, WebP or AVIF; never SVG,
which could run as a page of the daemon's) and its bytes in base64, up to
10 MB, as a chat message's attachments hold together. The daemon keeps it
in its database, beside the project's tickets (table `ticket_images`), so
a backup of the database holds it, and answers `{"Attached": {"url"}}`,
where it serves it: `GET /liton/v1/tickets/images/<id>`, to whoever may
use `tickets.v1`, never changed, so browsers keep it. A ticket's body
shows it as `![name](url)`; clients show as images only such URLs of the
daemon's, any other image as a link, so reading a ticket tells no other
site who reads it.

```json
{ "capability": "tickets.v1", "request": { "CreateProject": { "name": "liton", "prefix": "" } } }
{ "Ok": { "Created": { "id": "tickets/9f2c41d07a3e8b15", "key": "LIT" } } }
{ "capability": "tickets.v1", "request": { "CreateTicket": { "source": "tickets/9f2c41d07a3e8b15", "title": "Drop images in the composer", "body": "", "labels": ["ui"] } } }
{ "Ok": { "Created": { "id": "tickets/1", "key": "LIT-1" } } }
{ "capability": "tickets.v1", "request": { "EditTicket": { "ticket_id": "tickets/1", "title": "Drop and paste images", "body": "In the composer.", "labels": ["ui"] } } }
{ "capability": "tickets.v1", "request": { "AttachImage": { "source": "tickets/9f2c41d07a3e8b15", "name": "shot.png", "mime_type": "image/png", "data": "iVBORw0KGgo…" } } }
{ "Ok": { "Attached": { "url": "/liton/v1/tickets/images/5b0c2e9d41f7a8c36e1d9f0b2a4c7e18" } } }
```

The daemon moves these tickets on by itself as the sessions
linked to them work, at most every 30 s, from what it last heard of those
sessions and their branches: one In progress goes to In review once none of
its sessions is running or waiting on a permission and its branch has
uncommitted changes or commits ahead of its base, and one In progress or In
review goes to Done once its branch, seen ahead of its base before, is clean
and no longer ahead. Each move is a comment by `liton`. It never moves a
ticket back, nor one whose status a person set after the daemon first saw the
newest session linked to it. For this it asks Paseo only for its agents and the
branch's status, each at most once a minute or so per ticket, and only
while some client polls the daemon.

#### Sharing a project

A box shares a project with another liton by giving it a token of a person
whose role names that project. A setup's role lists the daemon's projects
it is limited to by name, none for every project:

```roc
{ name: "vendor", capabilities: ["tickets.v1"], presets: [], locked: Bool.True, projects: ["Feedback"] }
```

A device of such a role sees those projects and their tickets alone, in
`list`, `ticket/<ticket_id>`, `links` and `ListTickets`; the mock's tickets
and a host's are left out. Any call on another project's ticket, a
`CreateTicket` in another project, `CreateProject`, `LinkRepo`, `Link`
and `Unlink` are `Refused`, and each refusal is noted in the audit as
`tickets.refused`, its subject the ticket, project or session named.

The other liton adds the box as a liton host (Hosts), with that token as its
password. The box's tickets.v1 is then routed as a remote's (Providers
outside the daemon): its sources, tickets and links merge into the
subscriber's under the host's name, the provider `box/tickets`, sources and
tickets `box/<its id>` and keys `box/FB-3`. `GetTicket`, `Comment`,
`SetStatus`, `SetAssignees`, `EditTicket` and `CreateTicket` on them
are forwarded to the box at once, and what it makes comes back under its
name; the box keeps them, and its people see them. The subscriber asks the
box about tickets at most every `LITON_TICKETS_INTERVAL_MS` (default
15000), and at once after a call it forwarded, so the box's own changes show
within that interval. `LinkRepo` on a host's project is kept by the
subscriber, naming the workspaces.v1 project of its own the tickets are
worked in, so Start works on them there. `Link` and `Unlink` stay with the
subscriber's sessions too. The box never contacts the subscriber.

A setup declares the projects a box starts with, as it does rooms:
`projects: [{ name: "Feedback", prefix: "FB" }]`. The daemon makes each at
start unless it has a project of that name, its prefix as `CreateProject`
takes it, and logs why it can't, such as its prefix being another
project's. The Kai box example (`examples/litonfile-kai-box`) starts with
Feedback, offers its staff a Feedback deck, a Board scoped to it, and
declares `vendor`. To hand it over, the box's operator runs
`liton invite --agent --role vendor "Builders' liton"` and gives the
builders the link; opened, it gives a token, and they add the box under
Settings → Hosts with it as its password. Their liton then shows the box's
feedback as `box/FB-1`. Staff report a problem with liton itself from its UI:
**Report a problem with liton**, in the connection menu and beside each
message the UI shows, files a ticket in the box's project named Feedback,
with their title and description and the context they keep of what it
attaches: the version of liton (the manifest's `version`), the surface and
pane they were on, the browser, and the last messages the UI showed.

A liton that keeps liton's own tickets, such as the builders', has no
Feedback to report to: a report there goes straight into its own tickets.
The UI files it in the daemon's own project (never a host's) that the
setup names as `report_project`, which the manifest's `setup` offers, as
in `report_project: "liton"`; else in the one named Feedback; else in its
only project; else in its only project linked to a repo. With none of
these, it says to make a project named Feedback or name one as
`report_project`.

The subscriber turns a host's ticket into work of its own, and tells the
host how it goes. `FileIn` makes a ticket in one of its own projects from a
host's, with its title and description and `Reported as box/FB-7`;
`LinkTicket` links a host's ticket to one of its own instead, so many
reports of one bug point at one ticket, `linked_id` "" undoing it; and
`SetFixed` names the commit one of its own tickets was fixed in. The
`triage` topic holds both, `{"Triage": {"links": [{"ticket_id",
"linked_id"}], "fixed": [{"ticket_id", "commit"}]}}`:

```json
{ "capability": "tickets.v1", "request": { "FileIn": { "ticket_id": "box/tickets/7", "source": "tickets/p1" } } }
{ "capability": "tickets.v1", "request": { "LinkTicket": { "ticket_id": "box/tickets/9", "linked_id": "tickets/30" } } }
{ "capability": "tickets.v1", "request": { "SetFixed": { "ticket_id": "tickets/30", "commit": "4250da7" } } }
```

As its clients poll it, at most every `LITON_TICKETS_INTERVAL_MS`, the
subscriber tells each host's ticket triaged into one of its own what
became of it, with a comment and a status, once each: at once, which of its
tickets tracks it (`Tracked as LIT-30.`), its status left as it is, so the
host's people, and its agents, see that it is taken up; In progress, being
worked on, once its ticket is started; In review, fixed in its commit, once
its ticket is Done with one; and Done, available now, once the host's
manifest gives a `version` whose commit has the fix, as `git merge-base
--is-ancestor` says in `LITON_SOURCE` (default the daemon's working
directory), the checkout of what the host runs. A ticket Done without a
commit, or Canceled, tells the host so at once. Comments go both ways as
before. A Board pane scoped to `*/Feedback`, as liton's Customer feedback
preset is, shows every host's project of that name, its list by host.

The mock provider offers it with scripted tickets of two sources, one
shaped as GitHub's issues and one as a Linear team's, and keeps the changes
calls make; its LIT-12 suggests the branch the mock's fix-auth session works
on, so that session links to it.

A provider's credentials are the daemon's alone, read from its environment
as Paseo's password is, and never reach a client.

### Schedules

`schedules.v1` runs prompts on a cadence, as Paseo's schedules do. A
schedule sends its `prompt` either to a session that exists, a heartbeat,
or to a new session each run:

```json
{ "id": "h1", "provider": "mock", "name": "Check CI", "prompt": "Is CI green?",
  "cadence": { "Every": 1800000 }, "target": { "Session": "fix-auth" },
  "status": "Active", "next_run": "2026-01-01T09:30:00.000Z", "last_run": "2026-01-01T09:00:00.000Z" }
{ "id": "n1", "provider": "mock", "name": "", "prompt": "Update the deps",
  "cadence": { "Cron": { "expression": "0 3 * * *", "timezone": "Europe/Berlin" } },
  "target": { "NewSession": { "place": { "Workspace": "main" }, "agent": "claude", "model": "opus", "isolation": "Worktree", "archive_on_finish": true } },
  "status": "Paused", "max_runs": 10, "expires": "2026-02-01T00:00:00.000Z" }
```

A cadence is `{"Every": ms}` or `{"Cron": {"expression", "timezone"}}`, the
time zone UTC when left out. A new session is started as chat.v1's `Create`
starts one, in a workspace or a directory, with the agent and, left out for
the defaults, its model, mode and thinking level; `isolation` `Local` works
in the place itself and `Worktree` in a worktree of its own, and
`archive_on_finish` archives it once its run is done. `status` is `Active`,
`Paused` or `Completed`, once it ran `max_runs` times or `expires` passed.
`next_run`, `last_run`, `max_runs` and `expires` are left out when there is
none.

A run is `{"id", "scheduled_for", "started", "ended", "status",
"session_id", "output", "error"}`, `status` `Running`, `Succeeded` or
`Failed`, `ended` left out while it runs, and the session it prompted, what
the agent answered and why it failed when its provider tells.

```json
{ "capability": "schedules.v1", "request": "ListSchedules" }
{ "Ok": { "Schedules": [ … ] } }
{ "capability": "schedules.v1", "request": { "Inspect": { "schedule_id": "h1" } } }
{ "Ok": { "Inspected": { "schedule": { … }, "runs": [ … ] } } }
{ "capability": "schedules.v1", "provider": "mock", "request": { "Create": { "name": "Check CI", "prompt": "Is CI green?", "cadence": { "Every": 1800000 }, "target": { "Session": "fix-auth" } } } }
{ "Ok": { "Created": { "schedule_id": "h2" } } }
{ "capability": "schedules.v1", "request": { "Update": { "schedule_id": "h1", "draft": { … } } } }
{ "capability": "schedules.v1", "request": { "Pause": { "schedule_id": "h1" } } }
{ "Ok": "Accepted" }
```

`Create` takes a draft, `{"name", "prompt", "cadence", "target",
"max_runs", "expires"}`, for the provider the call names, or the one that
offers schedules; a heartbeat's goes to its session's. `Update` changes a
schedule to a draft. `Pause` stops one until `Resume`, `RunOnce` runs it
now, besides its cadence, and `Delete` forgets it with its runs. Each
answers `Accepted` or `Rejected` with why, or an error, and the next poll of
`schedules` shows it.

From Paseo, each call is its `schedule/list`, `schedule/inspect`,
`schedule/create`, `schedule/update`, `schedule/pause`, `schedule/resume`,
`schedule/run-once` or `schedule/delete`, one write over a connection of
its own; a heartbeat is its `agent` target, a new session its `new-agent`
config in the directory of the place named, and a run's session its
`agentId`. The `schedules` topic is its `schedule/list`, and
`runs/<schedule_id>` its `schedule/inspect`, asked in the daemon's cycle
while polls watch them. Paseo lists no feature for schedules: each Paseo
liton speaks (0.9.2 to 0.15.3) has them, as Paseo has since well before
0.9. Paseo's schedules of a new session start it in a directory, so one
made in a workspace reads back as made in its directory.

The mock's schedules run by the daemon's clock, each due one run when a
poll or call finds it due, prompting its session or starting one in the
mock's workspaces; their cron expressions are of the minute and hour alone
(`0 9 * * *`, `*/15 * * * *`), in UTC, and their cadences every second at
most, and they don't archive the sessions they start. Its pure functions take the time, so its tests run them by a clock of
their own. A fresh mock has a schedule of a new session each night at 03:00.

### Hosts

`hosts.v1` lists and changes the daemons liton's daemon connects to: Paseo
daemons and other liton daemons (Providers outside the daemon). The daemon
offers it itself, as provider `hosts`, and keeps its hosts in its database:

```json
{ "name": "paseo", "kind": "Paseo", "target": "127.0.0.1:6767", "label": "",
  "enabled": true, "status": "Online", "version": "0.15.3",
  "last_online": "2026-01-01T09:00:00.000Z", "origin": "Environment" }
{ "name": "team", "kind": "Liton", "target": "https://liton.example", "label": "Team",
  "enabled": true, "status": { "Error": "the token was refused" }, "origin": "Added" }
```

A `Paseo` host's target is `host:port`, and it is reached over its WebSocket
with its password; a `Liton` host's is an `http://` or `https://` URL, reached
with the token it paired the daemon with (Authentication, Federation). A name
is 1 to 32 letters, digits, `-` and `_`, and names what the host offers:
`<name>/paseo` and `<name>/<id>` for a Paseo host's provider, sessions and
workspaces, and a liton host's as a remote's. The Paseo host `PASEO_*` sets
is called `paseo` and keeps bare ids, as before there were hosts. `status`
is `Connecting` until the daemon first hears from a host, then `Online`,
`Offline` when it can't be reached, `{"Error": why}` when it answers but
refuses, such as a wrong password, and `Disabled` while switched off.
`version` is what its server tells and `last_online` when it last answered,
each left out until known. `origin` is `Added` by a client, or
`Environment` or `Setup` for one the daemon's environment (`PASEO_*`,
`LITON_PROVIDERS` with `LITON_PROVIDER_TOKENS`) or setup sets again at each
start: such a host can be relabelled, disabled and enabled, but its target
and password are changed where they are set, and it can't be removed.

```json
{ "capability": "hosts.v1", "request": "ListHosts" }
{ "Ok": { "Hosts": [ … ] } }
{ "capability": "hosts.v1", "request": { "AddHost": { "name": "team", "kind": "Liton", "target": "https://liton.example", "label": "Team", "password": "…" } } }
{ "capability": "hosts.v1", "request": { "UpdateHost": { "name": "team", "label": "The team" } } }
{ "capability": "hosts.v1", "request": { "SetEnabled": { "name": "paseo", "enabled": false } } }
{ "capability": "hosts.v1", "request": { "RemoveHost": { "name": "team" } } }
{ "Ok": "Accepted" }
```

`AddHost`'s `password` is the Paseo password or the liton token, and is
written only: the daemon keeps it in its database, which it keeps readable by
its own user alone (mode 0600), and never answers or logs it. `UpdateHost`
changes the fields given and keeps the rest. Each change takes effect at
once, without a restart, and answers `Accepted` or `Rejected` with why; the
next poll of the topic `hosts` shows it.

Adding a host makes the daemon connect where it is told, from its own
machine and network, so `hosts.v1` answers only paired devices
(Authentication), and the daemon checks a target's form but not where it
leads: a paired device can point it at anything the daemon's machine
reaches. Relay pairing links and SSH tunnels to a Paseo daemon are later
work: today a Paseo host is reached directly.

### Usage

`usage.v1` tells what the accounts agents run under have used of their
plans, as their providers' usage reports tell: one report per account,
with its windows, such as a 5-hour and a weekly limit, and its balances.

```json
{ "provider": "paseo", "source": "claude", "account": "me@example.com", "plan": "Max", "status": "Available",
  "windows": [{ "id": "five_hour", "label": "Session", "short": "5h", "used_pct": 12.5, "resets_at": "2026-01-01T14:00:00.000Z" },
              { "id": "weekly", "label": "Weekly", "short": "wk", "used_pct": 41.0, "resets_at": "2026-01-05T09:00:00.000Z" }],
  "balances": [{ "id": "extra_usage", "label": "Extra usage", "used": 4.2, "limit": 50.0, "unit": "usd" }] }
{ "provider": "paseo", "source": "codex", "account": "", "plan": "", "status": { "Unavailable": "the login expired: run codex login" }, "windows": [], "balances": [] }
```

`source` is the kind of agent that runs under the account, as a session's
`agent` names it, so a client finds a session's account by its provider and
agent. A window's `id` is `weekly` for the week's; `short` is a label of a
few characters where space is tight, `""` for none; `used_pct` is a
percent, and it and `resets_at` are left out when not told. A balance's
`unit` is `usd`, `credits`, `requests` or `tokens`, and its `used`,
`remaining` and `limit` are left out when not told. `status` is
`Available`, or `{"Unavailable": why}`, such as a login that expired.

A provider asks its backend only while a poll follows `reports`, and not
more often than its backend allows. `Refresh` asks again at once:

```json
{ "capability": "usage.v1", "request": "Refresh" }
{ "Ok": "Accepted" }
```

From Paseo, the reports are its `usage.list_reports.request`'s, one
`usage.list_reports.update` per account (a source's `sourceId` its
`source`), from a Paseo whose `server_info` lists the `usageSources`
feature (0.11 and later), or else its `provider.usage.list.request`'s, from
one that lists `providerUsageList`; one that lists neither tells none. An
account whose report fails keeps the windows it last had, `Unavailable`
with why. The daemon asks in its cycle at most once a minute while a poll
follows `reports`, which Paseo answers from the reports it keeps five
minutes; after a `Refresh`, or a chat.v1 call refused as an account is over
a limit, it asks at once with `forceRefresh`, for reports fresh from each
provider, at most every 15 seconds, so an account's limit reset shows within
a poll. A window whose `resets_at` has passed reads as reset, `used_pct` 0
and its next reset untold, until a report tells it again, so no account
stays over a limit past the time it said it would reset.

The mock has an account for each kind of agent it starts, whose 5-hour and
weekly windows fill with each message its sessions are sent. Its sessions'
context grows with each message too, and a message `/compact` empties it,
as Claude's and Codex's own command does.

### Limits

`limits.v1` holds limits, each a percent: on how much of its context window
a session fills, and on how much of its 5-hour and weekly quotas an account
uses. The
`limits` transformer derives it from chat.v1's `sessions` and usage.v1's
`reports` (Transformers, below), and keeps the limits set:

```json
{ "capability": "limits.v1", "request": { "SetLimit": { "scope": { "Session": "fix-auth" }, "percent": 50 } } }
{ "capability": "limits.v1", "request": { "SetLimit": { "scope": "Week", "percent": 90 } } }
{ "capability": "limits.v1", "request": { "SetLimit": { "scope": "FiveHour", "percent": 80 } } }
{ "capability": "limits.v1", "request": { "SetLimit": { "scope": "Default", "percent": 80 } } }
{ "capability": "limits.v1", "request": { "ClearLimit": { "scope": { "Session": "fix-auth" } } } }
{ "Ok": "Accepted" }
```

A limit's scope is one session's context window, `{"Session": id}`; every
account's weekly window, `Week`, or 5-hour window, `FiveHour`; or the
context window of each session
without a limit of its own, `Default`. Setting a scope's limit replaces the
one it had, and a percent outside 1 to 100 is `Rejected` with why. The
topic `status` tells the limits set, and how near each is:

```json
{ "Limits": {
  "limits": [{ "scope": "Default", "percent": 80 }, { "scope": "Week", "percent": 90 }],
  "sessions": [{ "session_id": "fix-auth", "used_pct": 85, "limit_pct": 80, "state": "Over" }],
  "weeks": [{ "provider": "paseo", "source": "claude", "account": "me@example.com", "used_pct": 41, "limit_pct": 90, "state": "Ok", "resets_at": "2026-01-05T09:00:00.000Z" }],
  "five_hours": [{ "provider": "paseo", "source": "claude", "account": "me@example.com", "used_pct": 12, "state": "Ok" }] } }
```

A session is listed once its provider tells what its last turn used of its
context window (chat.v1's `usage`), `used_pct` rounded to a whole percent,
with the limit on it, its own or else the default, left out when there is
neither. An account is listed in `weeks` once its report tells its weekly
window, and in `five_hours` once it tells its 5-hour one, under that
window's limit. Each
`state` is `Ok` below its limit or with none, `Near` within a tenth of it,
and `Over` at it or past it.

A limit set is enforced (Transformers, Guards). Past its context limit, a
session's `SendMessage`, a steer too, is `Refused` with
`"the session is over its context limit (85% of 80%): compact or start fresh"`,
except a message starting `/compact`, which makes room where its agent
compacts; past the weekly or 5-hour limit, a message to any session whose
agent's account it is, and a `Create` of an agent of its kind, are `Refused`, `"the
claude account is over its weekly limit (92% of 90%): raise the limit or
wait until it resets"`. A turn already running is never stopped: it ends as
it would. A session's account is the report of its provider whose `source`
is its agent. A provider's own limits, such as a hard cap within a turn or
when it compacts, are beyond liton's reach.

### Connections

`connections.v1` lists the MCP servers set up for every agent on a host,
each with its state, and adds, removes, signs in to and signs out of them.
A host's agents keep them, Claude Code in its user-scope servers and its own
store of sign-ins, so one sign-in on a host serves every agent and every
workspace there, new sessions and those reconnected. The topic
`connections` holds them:

```json
{ "Connections": [
  { "provider": "connections", "name": "stripe", "transport": "http", "target": "https://mcp.stripe.com/", "scope": "user", "state": "Connected" },
  { "provider": "connections", "name": "gmail", "transport": "http", "target": "https://gmailmcp.googleapis.com/mcp/v1", "scope": "user", "state": "NeedsSignIn" },
  { "provider": "connections", "name": "notes", "transport": "stdio", "target": "notes-mcp", "scope": "user", "state": { "Failed": "spawn notes-mcp ENOENT" } },
  { "provider": "connections", "name": "claude.ai Google Drive", "transport": "http", "target": "https://drive.mcp.claude.com/mcp", "scope": "claudeai", "state": "Off" } ] }
```

`provider` names the host's provider, so a client groups servers by host.
`transport` is `http`, `sse` or `stdio`; `target` a server's URL without its
query, or a command without its arguments. `scope` is `user` for a server
set up for every folder, or the agent's name for where else it comes from,
such as `claudeai` for a claude.ai connector, which is added and removed in
claude.ai. `state` is `Connected`, `NeedsSignIn`, `Connecting`,
`{"Failed": why}` or `Off`. A server's headers, environment, OAuth client
and tokens never travel: only its state.

```json
{ "capability": "connections.v1", "provider": "connections", "request": { "Add": { "name": "stripe", "url": "https://mcp.stripe.com/" } } }
{ "capability": "connections.v1", "provider": "connections", "request": { "Add": { "name": "gmail", "url": "https://gmailmcp.googleapis.com/mcp/v1", "client_id": "1234.apps.googleusercontent.com", "client_secret": "…" } } }
{ "capability": "connections.v1", "provider": "connections", "request": { "Remove": { "name": "gmail" } } }
{ "capability": "connections.v1", "provider": "connections", "request": { "SignOut": { "name": "stripe" } } }
{ "capability": "connections.v1", "provider": "connections", "request": "Refresh" }
{ "Ok": "Accepted" }
{ "Ok": { "Rejected": "No MCP server named \"nosuch\"" } }
```

`Add` sets a server up for every folder, reached over HTTP at an `https://`
URL, or an `http://` one to the host itself; a name is 1 to 64 letters,
digits, `-` and `_`. `client_id` and `client_secret` are the OAuth client to
sign in with, for a server that registers none itself, as Google's and
GitHub's need; the secret is written only. `Remove` takes a server away and
`SignOut` forgets its sign-in. Each answers once done, and the next poll of
`connections` that shows it may come seconds later, while the agent
reaches the servers again.

Signing in is OAuth in the person's browser, which comes back to the daemon
the browser reached, wherever the agent's host is:

```json
{ "capability": "connections.v1", "provider": "connections", "request": { "SignIn": { "name": "stripe", "redirect_uri": "https://liton.example/liton/v1/connections/callback" } } }
{ "Ok": { "SignInAt": { "url": "https://access.stripe.com/mcp/oauth2/authorize?…&state=…" } } }
{ "capability": "connections.v1", "provider": "connections", "request": { "FinishSignIn": { "callback_url": "https://liton.example/liton/v1/connections/callback?code=…&state=…" } } }
{ "Ok": "Accepted" }
```

`SignIn` starts a sign-in on the host and answers the server's page to sign
in at, which sends the browser to `redirect_uri` when done; `FinishSignIn`
hands the URL it came back to, with its code and state, to the sign-in
waiting for it, whose agent keeps the sign-in. A sign-in waits 10 minutes.

A browser needn't make these calls. `GET /liton/v1/connections/sign-in/<provider>/<name>`,
opened by a device that may use `connections.v1`, starts a sign-in whose
`redirect_uri` is the daemon's own `/liton/v1/connections/callback`, at the
address the browser reached it, and redirects to the page to sign in at.
That callback, `GET /liton/v1/connections/callback?code=…&state=…`, answers
any browser, as the server's page sends it there without the daemon's
cookie: it finishes the sign-in whose `state` it carries and shows whether
it worked. A state no sign-in is waiting
for is refused.

The daemon offers `connections.v1` itself, as provider `connections`
(Claude Code), for its own machine, where `LITON_CLAUDE` names Claude Code's
command. It reads the servers from Claude Code's control requests
(`claude -p --input-format stream-json`, `mcp_status`), in the background
and in the daemon's home, at most once a minute while a poll follows
`connections` and at once after a change, so the topic shows a change
within seconds, and is refreshing until it first answered. `Add`,
`Remove` and `SignOut` are `claude mcp add --scope user`, `remove` and
`logout`, a client secret passed in Claude Code's environment alone. A
sign-in is Claude Code's `mcp_authenticate`, kept running in the
background until its callback comes, whose `mcp_oauth_callback_url` keeps
the tokens in Claude Code's own store: the same sign-in `claude mcp login`
makes, which every session on the machine uses. A session already running
keeps the servers it found when it started until it is reconnected.

### Audio

`voice.v1` is dictation: speech to text ([research/voice.md](research/voice.md)).
Its audio travels outside JSON, in numbered chunks the daemon acknowledges, so
a dropped link loses nothing:

```
POST /liton/v1/audio/voice.v1/<utterance_id>/<seq>    body: audio/L16;rate=16000;channels=1
{"Ok": {"acked": 4}}
```

A chunk is raw 16 kHz 16-bit mono PCM, little-endian, best 1 s (32,000
bytes), at most 64 KiB (a bigger one is answered `413`). The client names the utterance, 1 to 64
letters, digits, `-` and `_`, and numbers its chunks from 0, at most 300 (5
minutes). The answer acks the highest seq the daemon holds with every one
before it, and leaves `acked` out until it holds chunk 0. A chunk sent again is
acked again and kept once, so a client resends until acked. Errors are a
call's: `BadRequest` for a bad address or an odd number of bytes,
`Unsupported` when the daemon offers no `voice.v1`.

```json
{ "capability": "voice.v1", "request": { "Begin": { "utterance_id": "u1", "purpose": "Dictation" } } }
{ "capability": "voice.v1", "request": { "Finish": { "utterance_id": "u1", "last_seq": 4 } } }
{ "capability": "voice.v1", "request": { "Cancel": { "utterance_id": "u1" } } }
```

`Begin` answers `Accepted` when the engine is up, else `Unavailable`, so a
client can say so before recording; its `purpose` is `Dictation` or
`{"Conversation": {"session_id"}}`. `Finish` transcribes chunks 0 to
`last_seq` once the daemon holds them all, `{"Transcript": {"text"}}`, or
answers `{"Missing": {"from_seq"}}`, the first it lacks, for the client to
send before finishing again. It keeps the transcript in place of the audio, so
a `Finish` asked again answers the same. An engine that can't be reached is
`Unavailable`. `Cancel` drops the audio held. The daemon keeps an utterance's
audio and transcript 10 minutes at most.

The daemon's `local-speech` provider offers `voice.v1` when `LITON_STT` names
a speech engine on its machine: `sherpa=ws://127.0.0.1:6006`,
sherpa-onnx's offline WebSocket server, or `whisper=http://127.0.0.1:8178`,
whisper.cpp's whisper-server (`rig/speech/` runs either).

## Providers outside the daemon

A provider outside the daemon speaks the protocol clients do: it serves
`/liton/v1` over HTTP (Wire, above), so it can be a small HTTP server in any
language, and a liton daemon is one already, which is how daemons federate.
The daemon is its client. `examples/provider-echo/` is the smallest one, in
Roc: chat.v1 for two scripted sessions.

The contract is the manifest's `protocol` and `providers` (a provider outside
the daemon may leave out the rest), `call` for the capabilities they list,
and `poll` for their topics. A daemon is given its providers outside it by its
setup's remotes (design.md, Setups), and by `LITON_PROVIDERS`, comma-separated,
whose remotes take the place of the setup's of the same name:

```sh
LITON_PROVIDERS="echo=http://127.0.0.1:8096,team=https://liton.example"
```

A name is letters, digits, `-` and `_`. Then:

- **Names.** All a remote offers is named under its name, `<name>/<its id>`:
  its providers (`echo/echo`, `team/paseo`), sessions (`team/fix-auth`),
  projects and workspaces (and the sessions each lists). That is the
  provenance, and it keeps ids unique however many remotes there are: a
  local id never starts with a name and a `/` (Paseo's ids with a `/` start
  with `import:`). Federated again, the names nest: `home/team/fix-auth`.
- **Manifest.** The daemon asks each remote for its manifest at start, then
  every minute, and adds its providers with the capabilities the daemon routes
  (`chat.v1`, `workspaces.v1`, `workspace.git.v1`, `files.v1`, `tickets.v1`). A remote's transformers
  are left out: the daemon's own derive from every provider (Transformers).
- **Calls.** A call to a remote's session (`SendMessage`, `WatchSession`,
  `AnswerPermission`, `Cancel`), or a `Create` in its workspace or project, is
  forwarded to it with the session, workspace or project and provider as it
  names them, and its answer returned as given, what it made named under its
  name; so is a tickets.v1 call on its ticket or project (Tickets, Sharing a
  project). Lists (`ListSessions`,
  `ListWorkspaces`, `ListTickets`) merge the remotes' with the daemon's own.
- **Topics.** A topic of a remote's session or workspace
  (`timeline/team/fix-auth`, `changes/team/fix-auth/Uncommitted`,
  `tree/team/fix-auth/.`) follows the remote's own (`timeline/fix-auth`);
  `sessions`, `importable`, `agents`, workspaces.v1's and tickets.v1's `list`
  and tickets.v1's `links` merge each remote's, and `ticket/box/tickets/3`
  follows the remote's `ticket/tickets/3`. A client's poll
  notes what it wants of each remote; the daemon asks a remote at most every
  `LITON_PROVIDERS_INTERVAL_MS` (default 1000), in one poll of all that
  clients watched of it within the last 10 s, after the cursors it has, and
  answers every client from what it kept, its tickets.v1 topics at most every
  `LITON_TICKETS_INTERVAL_MS` (default 15000). However many clients poll, a remote sees one poll per interval at most.
- **Failures.** A remote that can't be reached, or answers anything but a
  manifest or a poll, is down: one line on stderr, its providers left out of
  the manifest and its sessions out of the lists, its topics and calls
  `Unavailable`, and the rest of each poll answered as before. It is asked
  again after a second, then two, doubling up to a minute, and its coming back
  is logged too.

Later, when the daemon's platform can hold connections
([research/own-platform-design.md](research/own-platform-design.md)), a
provider can instead keep one open: a stream of JSON lines on its stdin and
stdout when the daemon starts it, or a WebSocket when it runs on its own. The
same model, pushed rather than polled:

| From | Message | Meaning |
|---|---|---|
| provider | `{"hello": {"provider": {"id","name"}, "capabilities": [...], "protocol": 1}}` | what it offers |
| daemon | `{"call": {"id", "capability", "request"}}` | a call routed to it |
| provider | `{"answer": {"id", "response"}}` | the call's `Response`, or `{"error": {...}}` |
| daemon | `{"want": {"capability", "topic", "after"}}` / `{"drop": {...}}` | start or stop following a topic |
| provider | `{"events": {"capability", "topic", "cursor", "events"}}` | new events on a followed topic |

The daemon owns caching and fan-out to clients either way, so a provider sees
each topic wanted once however many clients follow it, and keeps its own
upstream within budget. A provider compiled into the daemon implements the
same exchange as a pure state machine.

## Transformers

A transformer is a part that uses capabilities and offers one: `attention.v1` is
derived from `chat.v1`. Transformers compose, which is how a setup pipes one
view of its agents into another.

A transformer is a pure Roc value, a `Transformer.Part` (`transformers/`),
which declares:

- `id` and `name`, as the manifest's `transformers` lists it;
- `offers`: the capability it offers and its topics' patterns, which the
  manifest's `topics` lists;
- `uses`: the topics it follows, such as `chat.v1`'s `sessions`, and
  `follows`, the further topics those lead to, such as each listed session's
  `timeline/<session_id>`;
- `derive`: from the latest events of those topics (a snapshot's value, a
  timeline's entries from the first), its stored state and the time, its new
  state and the events of each topic it offers;
- `call`: from the same inputs, its state, a call's body and the time, its new
  state and the call's answer;
- `guards` and `guard`: the capabilities whose calls it may refuse, and from
  its inputs, its state and such a call's body, whether to let it through or
  why not.

The daemon hosts every transformer the same way, knowing none of them:

- **Offered.** A transformer is offered once the capabilities it uses are,
  by a provider or a transformer registered before it, so one may use
  another's output but never its own. The manifest lists it with the
  capabilities of the topics it uses.
- **Inputs.** A client's poll of a transformer's topic notes that the topics
  it `uses` are wanted, as a poll of those would, recursively for a
  transformer's output; the topics it `follows` are read from what the daemon
  keeps, with no work upstream. So a transformer adds little load beyond its
  `uses`: while a client watches attention, Paseo's cycle also fetches the
  timelines of its five most recently active sessions, as it does while a
  client watches `sessions`, and attention
  derives from what the daemon has of the rest.
- **Topics.** Each poll of an offered topic derives it again and answers it
  like any topic: a snapshot by its fingerprint, entries after their
  cursor. A topic it doesn't offer is `NotFound`.
- **Calls.** A call to the capability goes to `call`, whose answer is
  returned as given.
- **Guards.** Before the daemon answers a call of a capability an offered
  transformer `guards`, it asks the transformer's `guard`, and answers
  `Refused` with its reason should it refuse. A guard only refuses: it
  can't change or cancel what the call's provider already does.
- **State.** The daemon keeps each transformer's state, its own JSON, in
  SQLite, and stores a new one only if no other was stored since it read it;
  a call that loses is asked again. Attention's state is the settles and
  snoozes that still hold, the sessions seen, and when it saw a session
  change whose provider tells no `updated`.

A setup names the transformers the daemon hosts by id, and `LITON_TRANSFORMERS`
adds to them, comma-separated. There are three: `attention` and `limits`,
which liton's own setup names, and `needs-you`, attention's items that need
you as `needs-you.v1`, to show and check composition
(`LITON_TRANSFORMERS=needs-you`).
A remote's transformers are not routed: the daemon derives its own from every
provider, local or remote.

## The CLI

`liton` speaks this protocol and prints JSON lines, so it composes with other
tools:

```sh
liton manifest
liton call chat.v1 '"ListSessions"'
liton call chat.v1 '{"SendMessage":{"session_id":"fix-auth","text":"Try again"}}'
echo '"ListItems"' | liton call attention.v1   # the request from stdin, also as -
liton watch chat.v1 timeline/fix-auth      # one event per line, until interrupted
liton watch chat.v1 timeline/fix-auth --after 41 attention.v1 items --interval 500   # several topics
liton watch chat.v1 timeline/fix-auth | jq -r '.Entry.event.AgentMessage.text // empty'
```

It finds the daemon from `LITON_URL` (default `http://127.0.0.1:8095`).
`call` prints the answer, `{"Ok": …}` or `{"Err": …}`, and exits 1 on an
error, with its message on stderr. `watch` polls every `--interval`
milliseconds (default 1000), from `--after`, the cursor of the topic before
it, if given; following several topics, it wraps each event as
`{"capability", "topic", "event"}`. It exits 1 when a topic can't be
followed. Either exits 2 on a usage error or when the daemon can't be
reached.

`liton pair`, run on the daemon's machine, prints a pairing code for a new
device of the owner (Authentication) and a link that makes the owner's
passkey in a browser. It writes the
code in the daemon's database, at `LITON_DB` (default `liton.db`), as only
someone who can write it already holds the daemon's every secret. `liton
login <code>` pairs the CLI itself and keeps its token in
`$XDG_CONFIG_HOME/liton/tokens` (by default under `~/.config`), readable by
its owner alone, for the daemon at `LITON_URL`; `LITON_TOKEN` takes its
place when set. `liton invite --role <role> [--rooms …] [--agent] <name>`
prints an invite's link, and `liton people relink (--all | <person>)` one
per person but the owner, to make a passkey again, as after the box's name
changed.

`liton setup [path]` speaks no protocol: it runs a Litonfile (by default
`./Litonfile.roc`, or the one in a directory given) with `roc`, and writes the
setup it prints to `liton.setup.json` (design.md, Setups). It exits 1 when
the Litonfile fails or prints something other than a setup, and 2 when `roc`
can't be run.

## Agents

The daemon's MCP face, `POST /liton/v1/mcp`, offers capabilities' calls as
tools, so an agent works with the same capabilities as a person, as a
person. It speaks MCP's Streamable HTTP without streams: each POST holds
one JSON-RPC message, answered as JSON, a notification `202` with nothing,
and a `GET` is `405`. It answers only a device signed in with a token,
`401` to anything else even where the daemon needs no device, and acts as
that device's person: the tools it lists are those of the capabilities
their role allows, and each `tools/call` is a `/liton/v1/call` the daemon
checks as it does any client's, including a role's `projects`. A tool's
result is the call's answer as text, `isError` when it is `Err` or
`Rejected`; a tool the role doesn't allow is a JSON-RPC error `-32602`.
Each call, and each refusal, is in the audit (`tool.called`,
`tool.refused`), by the person and device.

| tool | capability | call |
|---|---|---|
| `list_tickets` `{"text"?, "closed"?}` | tickets.v1 | `ListTickets`, open and started unless `closed` |
| `get_ticket` `{"ticket_id"}` | tickets.v1 | `GetTicket` |
| `create_ticket` `{"project", "title", "body"?, "labels"?}` | tickets.v1 | `CreateTicket` in the source `project` |
| `comment_on_ticket` `{"ticket_id", "body"}` | tickets.v1 | `Comment` |
| `move_ticket` `{"ticket_id", "status_id"}` | tickets.v1 | `SetStatus` |
| `list_rooms` `{}` | rooms.v1 | `ListRooms` |
| `read_file` `{"file_id"}` | rooms.v1 | none: a file a message carries, as `GET /liton/v1/room-files/<id>` serves it |
| `attach_file` `{"name", "content"?, "sheets"?}` | rooms.v1 | none: a file for the reply of the session's thread |
| `read_notes` `{}` | rooms.v1 | none: the notes of the room of the session's thread |
| `save_note` `{"text", "note_id"?}` | rooms.v1 | `SaveNote` in the room of the session's thread |
| `search_messages` `{"query", "room_id"?}` | rooms.v1 | none: the messages of the room of the session's thread, or `room_id`'s, that hold the words |
| `send_message` `{"room_id", "text"}` | rooms.v1 | `Send`, at the top level |

`read_file` reads a file of a room the person asking may see, by the id a
message's `files` gives it: a text file as its text; a Word document
(.docx) or a presentation (.pptx) as its text, in Markdown, headings,
list items and table rows marked, a presentation slide by slide; a
spreadsheet (.xlsx) as each sheet's values as CSV, then the formulas its
cells hold, as `B4: =SUM(B2:B3)`; a ZIP archive (.zip) as a list of its
files, then the text of each of the files above it holds, under a line
`==> <path> <==`, an image, a PDF or an archive in it listed alone, and
no more unpacked once its text reaches 80,000 bytes; an image as MCP
`image` content and a PDF as a `resource` of its bytes, for the agent's
model to read itself. Text is cut at 80,000 bytes, saying so, and any
other file is an error saying what it reads. An agent's thread names each file its messages
carry, as `[Dana attached prices.xlsx, file_id 3fa…]` after the message.

`attach_file` makes a file and keeps it for the agent's reply in the
thread its session answers in, which carries it once posted, or once
approved where its replies are; a reply dropped drops it. The daemon
makes it by its `name`'s extension, as a room agent runs no commands:
`.md`, `.txt` and `.csv` as `content` writes them, or a `.csv` of the
first of `sheets`; a Word document (`.docx`) or a PDF (`.pdf`, in
Helvetica on US Letter pages) from `content` in Markdown, its headings,
paragraphs, bold, italics, bulleted and numbered lists, rules and tables,
a table's first row bold; and a spreadsheet (`.xlsx`) from `sheets`,
each `{"name", "rows"}`, its rows lists of cells, each a string: one that
reads as a number, as `-12.5` but not `007`, is one, one starting with
`=` a formula Excel works out on opening, and the first row is bold. A
file holds at most 10 MB. Its token's device names the thread, so
`attach_file` is an error outside a room agent's session.

`read_notes` and `save_note` keep the notes (Rooms) of the room of the
session's thread, an error outside a room agent's session, as is a
`save_note` of an agent no longer a member there. `read_notes` answers
them a line each, with its id, who wrote it, when and the first message
of the thread it was saved in; `save_note` adds one, or with `note_id`
rewrites or, with `text` "", deletes it, the thread it was saved in the
session's. The session's first prompt asks the agent to save each
decision, parameter and standing instruction as it is made, and to say
where a note it relies on came from. `search_messages` answers the 20
latest messages, not deleted, of that room, or of the room `room_id`
names that the person asking sees, whose text and the names of the files
they carry hold every word of `query`, whatever their case, each with its
id, its thread, who wrote it and when, and its files' names and ids.

A room agent's session (people.v1, `AddAgent`) is given the face: the
daemon makes a token device of the agent's for each session it starts,
named for the room, and passes the face to the session as an MCP server
`liton` at `LITON_MCP_URL` with that token, its tools allowed without
asking. The session's first prompt names what they let it do. The token
is the agent's own: removing the agent revokes it, and a paused agent's
gets no tools. The tools a call may use are its role's when it is made, so
changing the agent's role (`SetAgent`) takes effect at once, though a
session started before asks permission, which is denied, for a tool it
wasn't given. An agent whose replies wait for approval gets no
`send_message`, which would post around it, and one whose role allows no
tool gets no face. The session still runs no commands of its own.

```json
POST /liton/v1/mcp  Authorization: Bearer <token>
{ "jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": { "name": "create_ticket", "arguments": { "project": "tickets/4f2a91c07b3e5d18", "title": "The printer jams" } } }
{ "jsonrpc": "2.0", "id": 3, "result": { "content": [{ "text": "{\"Ok\":{\"Created\":{\"id\":\"tickets/7\",\"key\":\"FD-7\"}}}", "type": "text" }], "isError": false } }
```

Topics aren't offered as resources yet.

## Open questions

- Whether a capability's operations should be listed like its topics, so that
  an unknown one is `Unsupported` rather than `BadRequest`.
