## `people.v1`: the people and agents of the daemon's box, each holding a
## role, and the invites that bring more. An invite is a link, used once
## within 7 days: a person's makes a passkey on the device opening it, an
## agent's gives a token, of a new person with the invite's role and rooms.
## An agent the daemon answers as itself is added, not invited. The daemon
## offers it itself, to operators and to the roles allowed it, its admins,
## who invite into any role but `operator`.
import Rooms

People := [].{

	## A person and the role they hold: `owner` the box's owner, an
	## operator always; `agent` an agent rather than a human; `passkeys` how
	## many passkeys they sign in with, and `devices` on how many devices.
	Person : { id : Str, name : Str, role : Str, agent : Bool, owner : Bool, passkeys : U32, devices : U32 }

	## An invite not used yet: for whom, its role, its rooms and when it
	## expires, as 2026-01-01T09:00:00.000Z; whether it is an agent's; and
	## the person it relinks, "" for a new one.
	Invite : { id : Str, name : Str, role : Str, rooms : List(Str), expires : Str, agent : Bool, person : Str }

	## What an added agent answers with: the workspace its sessions work in
	## (workspaces.v1), whose provider runs them, the kind of agent they are
	## (chat.v1's `agents`), its model ("" for the agent's default), and the
	## instructions each session starts with.
	Answers : { workspace : Str, agent : Str, model : Str, instructions : Str }

	## An agent the daemon answers as (`AddAgent`): its person, what it
	## answers with, whether it is paused, the role whose people approve each
	## of its replies before its room sees it ("" for none), and the threads
	## it was mentioned in, the latest first; and what its sessions can do in
	## liton, from its role: the titles of their tools, and the projects
	## their tickets are limited to, if any, as `In the projects Feedback`.
	Agent : { person : Str, answers : Answers, paused : Bool, approver : Str, threads : List(Thread), can : List(Str) }

	## A thread an agent was mentioned in, of the top-level message `root`
	## of a room, and the session (chat.v1) that answers there.
	Thread : { room_id : Str, root : Str, session_id : Str }

	## What happened in the topic `audit`, which operators alone follow: its
	## place, when, by whom and from which device, what (`person.removed`,
	## `member.added`, `device.signed_in` and the like), to what, and its
	## details as JSON.
	Audited : { seq : U64, at : Str, person : Str, device : Str, action : Str, subject : Str, detail : Str }

	## What the topic `people` holds, the roles whoever asks may invite
	## into, and the agents added.
	Listing : { people : List(Person), invites : List(Invite), roles : List(Str), agents : List(Agent) }

	## `Invite` answers `Invited` with the invite's secret, which no answer
	## holds again: `/ui/index.html#invite=<secret>` redeems it, an agent's
	## for a token alone. `Relink` is an invite for a person already there,
	## to make a passkey again, as one who lost theirs or whose box changed
	## its name does. `Remove`
	## takes a person's role, rooms and devices away, keeping their name for
	## their messages, and `Cancel` an invite not used, each answering
	## `Accepted` or `Rejected` with why. `CreateRoom` makes a room of the
	## box, for its invites to name, answering `RoomCreated` with its id, its
	## name's letters and digits, lowercased, joined by hyphens (`room_id`).
	## `UpdateRoom` renames a room, keeping its id, messages and members, and
	## sets its topic and whether it is private; `ArchiveRoom` takes it out of
	## everyone's rooms, keeping its messages and files, and `RestoreRoom`
	## brings it back, each asked as `CreateRoom` is. `AddMember`
	## makes a person a member of a room, and its admin if `admin`, which an
	## operator alone asks; `RemoveMember` takes them out, as an operator or
	## an admin of the room. `Rename` names a person: yourself, or anyone as
	## an operator. `AddAgent` makes an agent the daemon answers as, holding
	## `role`, `agent` or another the setup declares but `operator`, which
	## decides what its sessions may do in liton (`Agent.can`), a member
	## of its rooms at once, answering `Added` with its person's id;
	## `SetAgent` changes what it answers with, its role and who approves it, and
	## `Pause` stops or restarts its answers, each an operator's to ask.
	Request : [Invite({ name : Str, role : Str, rooms : List(Str), agent : Bool }), Relink({ person : Str }), Remove({ person : Str }), Cancel({ id : Str }), CreateRoom({ name : Str, about : Str, kind : Rooms.Kind, private : Bool }), UpdateRoom({ room : Str, name : Str, about : Str, private : Bool }), ArchiveRoom({ room : Str }), RestoreRoom({ room : Str }), AddMember({ room : Str, person : Str, admin : Bool }), RemoveMember({ room : Str, person : Str }), Rename({ person : Str, name : Str }), AddAgent({ name : Str, rooms : List(Str), answers : Answers, approver : Str, role : Str }), SetAgent({ person : Str, answers : Answers, approver : Str, role : Str }), Pause({ person : Str, paused : Bool })]

	Response : [Invited({ id : Str, secret : Str }), RoomCreated({ room_id : Str }), Added({ person : Str }), Accepted, Rejected(Str)]

	## The id `CreateRoom` gives a room named `name`: its letters and digits,
	## lowercased, each run of anything else a hyphen, as `Front desk` is
	## `front-desk`.
	room_id : Str -> Str
	room_id = |name| {
		spaced = name.with_ascii_lowercased().to_utf8().map(|byte| if ((byte >= 'a' and byte <= 'z') or (byte >= '0' and byte <= '9')) byte else ' ')
		Str.join_with(Str.from_utf8_lossy(spaced).split_on(" ").drop_if(|word| word == ""), "-")
	}
}

expect People.room_id(" Front  desk! 2") == "front-desk-2" and People.room_id("¡!") == ""

expect {
	asked : Try(List(People.Request), _)
	asked = Json.parse("[{\"UpdateRoom\":{\"room\":\"front-desk\",\"name\":\"Lobby\",\"about\":\"Visitors\",\"private\":false}},{\"ArchiveRoom\":{\"room\":\"front-desk\"}},{\"RestoreRoom\":{\"room\":\"front-desk\"}}]")
	asked == Ok([UpdateRoom({ room: "front-desk", name: "Lobby", about: "Visitors", private: Bool.False }), ArchiveRoom({ room: "front-desk" }), RestoreRoom({ room: "front-desk" })])
}

expect {
	asked : Try(List(People.Request), _)
	asked = Json.parse("[{\"Invite\":{\"name\":\"Dana\",\"role\":\"staff\",\"rooms\":[\"dispatch\"],\"agent\":false}},{\"Relink\":{\"person\":\"ab\"}},{\"Remove\":{\"person\":\"ab\"}},{\"Cancel\":{\"id\":\"i1\"}},{\"CreateRoom\":{\"name\":\"Front desk\",\"about\":\"\",\"kind\":\"Forum\",\"private\":true}},{\"AddMember\":{\"room\":\"dispatch\",\"person\":\"ab\",\"admin\":false}}]")
	asked == Ok([Invite({ name: "Dana", role: "staff", rooms: ["dispatch"], agent: Bool.False }), Relink({ person: "ab" }), Remove({ person: "ab" }), Cancel({ id: "i1" }), CreateRoom({ name: "Front desk", about: "", kind: Forum, private: Bool.True }), AddMember({ room: "dispatch", person: "ab", admin: Bool.False })])
}

expect {
	answers = { workspace: "w1", agent: "claude", model: "", instructions: "Answer the front desk." }
	asked : List(People.Request)
	asked = [AddAgent({ name: "Scout", rooms: ["dispatch"], answers, approver: "staff", role: "triage" }), SetAgent({ person: "ab", answers, approver: "", role: "agent" }), Pause({ person: "ab", paused: Bool.True })]
	Json.to_str(asked) == "[{\"AddAgent\":{\"answers\":{\"agent\":\"claude\",\"instructions\":\"Answer the front desk.\",\"model\":\"\",\"workspace\":\"w1\"},\"approver\":\"staff\",\"name\":\"Scout\",\"role\":\"triage\",\"rooms\":[\"dispatch\"]}},{\"SetAgent\":{\"answers\":{\"agent\":\"claude\",\"instructions\":\"Answer the front desk.\",\"model\":\"\",\"workspace\":\"w1\"},\"approver\":\"\",\"person\":\"ab\",\"role\":\"agent\"}},{\"Pause\":{\"paused\":true,\"person\":\"ab\"}}]"
}
