## What Settings' People shows of people.v1 (docs/protocol.md, People): the
## people, invites and agents as polls last answered them, with the requests
## on their way applied so a change shows at once, the invite being written,
## the link of the last invite made, shown once, and the agent being added
## or the agent page open.
import cap.People

PeopleDesk := [].{

	## A request sent as `serial`, shown until the daemon refuses it, or
	## until the poll numbered `accepted` answers, the first sent after the
	## daemon accepted it (0 while it waits).
	Asked : { serial : U64, request : People.Request, accepted : U64 }

	## The invite being written: whom it is for, their role and their rooms,
	## and why the daemon refused the last one.
	Form : { name : Str, role : Str, rooms : List(Str), failed : Str }

	## An agent being added (`person` "") or the page of the agent `person`:
	## whether it is open, its name and rooms, what it answers with, its
	## role (`agent` at first), the role that approves its replies ("" for
	## none), why it can't be sent, and, while no workspace is listed, the
	## folder to open as one and the call opening it (0 for none).
	AgentForm : { person : Str, open : Bool, name : Str, rooms : List(Str), answers : People.Answers, approver : Str, role : Str, failed : Str, folder : Str, opening : U64 }

	## The listing as polls answered it, the requests on their way, the
	## invite being written, the link that redeems the last one made, the
	## page's path, before its `#`, and the box's address, as the manifest
	## gives it ("" for a daemon that gives none), which links name; the person asked
	## to confirm their removal ("" for none), and the agent being added or
	## shown.
	State : { listed : People.Listing, asked : List(Asked), form : Form, link : Str, page : Str, address : Str, removing : Str, agent : AgentForm }

	initial : State
	initial = { listed: { people: [], invites: [], roles: [], agents: [] }, asked: [], form: PeopleDesk.blank, link: "", page: "", address: "", removing: "", agent: PeopleDesk.no_agent }

	blank : Form
	blank = { name: "", role: "", rooms: [], failed: "" }

	no_agent : AgentForm
	no_agent = { person: "", open: Bool.False, name: "", rooms: [], answers: { workspace: "", agent: "", model: "", instructions: "" }, approver: "", role: "agent", failed: "", folder: "", opening: 0 }

	## The roles an invite gives: people are invited, agents added.
	invite_roles : State -> List(Str)
	invite_roles = |desk| desk.listed.roles.drop_if(|role| role == "agent")

	## The roles an agent may hold: `agent`, and the others the setup
	## declares but `operator`.
	agent_roles : State -> List(Str)
	agent_roles = |desk| ["agent"].concat(desk.listed.roles.drop_if(|role| role == "agent" or role == "operator"))

	## The page of the agent `person`, as the desk shows it.
	agent_page : State, Str -> AgentForm
	agent_page = |desk, person| {
		listed = PeopleDesk.shown(desk)
		name = listed.people.find_first(|kept| kept.id == person).map_ok(|kept| kept.name) ?? ""
		match listed.agents.find_first(|kept| kept.person == person) {
			Ok(agent) => { ..PeopleDesk.no_agent, person, open: Bool.True, name, answers: agent.answers, approver: agent.approver, role: listed.people.find_first(|kept| kept.id == person).map_ok(|kept| kept.role) ?? "agent" }
			Err(_) => PeopleDesk.no_agent
		}
	}

	## What the page of the agent `person` says it can do in liton.
	can : People.Listing, Str -> Str
	can = |listed, person|
		match listed.agents.find_first(|kept| kept.person == person).map_ok(|kept| kept.can) {
			Ok([]) | Err(_) => "Only reply in its rooms: its role allows no tools."
			Ok(things) => "${Str.join_with(things, " · ")}, as its role allows."
		}

	## The request the agent form sends, or why it can't be sent.
	agent_request : AgentForm -> Try(People.Request, Str)
	agent_request = |form|
		if form.person == "" and form.name.trim() == "" {
			Err("Name the agent.")
		} else if form.answers.workspace == "" {
			Err("Pick the workspace it answers from.")
		} else if form.answers.agent == "" {
			Err("Pick the agent that answers.")
		} else if form.person == "" {
			Ok(AddAgent({ name: form.name.trim(), rooms: form.rooms, answers: form.answers, approver: form.approver, role: form.role }))
		} else {
			Ok(SetAgent({ person: form.person, answers: form.answers, approver: form.approver, role: form.role }))
		}

	## The people and invites as shown: those listed with the requests on
	## their way applied, an invite being made after the others.
	shown : State -> People.Listing
	shown = |desk|
		desk.asked.fold(
			desk.listed,
			|so_far, { request, serial, .. }|
				match request {
					Invite({ name, role, rooms, agent }) => { ..so_far, invites: so_far.invites.append({ id: "asking:${serial.to_str()}", name, role, rooms, expires: "", agent, person: "" }) }
					Remove({ person }) => { ..so_far, people: so_far.people.drop_if(|listed| listed.id == person), agents: so_far.agents.drop_if(|listed| listed.person == person) }
					Cancel({ id }) => { ..so_far, invites: so_far.invites.drop_if(|invite| invite.id == id) }
					AddAgent({ name, answers, approver, role, .. }) => {
						person = "asking:${serial.to_str()}"
						{ ..so_far, people: so_far.people.append({ id: person, name, role, agent: Bool.True, owner: Bool.False, passkeys: 0, devices: 0 }), agents: so_far.agents.append({ person, answers, paused: Bool.False, approver, threads: [], can: [] }) }
					}
					SetAgent({ person, answers, approver, role }) => { ..so_far, people: so_far.people.map(|listed| if (listed.id == person) { ..listed, role } else listed), agents: so_far.agents.map(|listed| if (listed.person == person) { ..listed, answers, approver } else listed) }
					Pause({ person, paused }) => { ..so_far, agents: so_far.agents.map(|listed| if (listed.person == person) { ..listed, paused } else listed) }
					Relink(_) | CreateRoom(_) | UpdateRoom(_) | ArchiveRoom(_) | RestoreRoom(_) | AddMember(_) | RemoveMember(_) | Rename(_) => so_far
				},
		)

	## The invite the form makes, or why it can't be sent.
	request_of : Form -> Try(People.Request, Str)
	request_of = |form|
		if form.name.trim() == "" {
			Err("Name whom the invite is for.")
		} else if form.role == "" {
			Err("Pick the role the invite gives.")
		} else {
			Ok(Invite({ name: form.name.trim(), role: form.role, rooms: form.rooms, agent: Bool.False }))
		}

	## `desk` with a request on its way as `serial`.
	asking : State, U64, People.Request -> State
	asking = |desk, serial, request| { ..desk, asked: desk.asked.append({ serial, request, accepted: 0 }), removing: "" }

	## `desk` with the daemon's answer to the request `serial`: accepted, it
	## holds until the poll numbered `poll` answers; refused, it is undone,
	## an invite's form showing why.
	answered : State, U64, [Accepted(U64), Refused(Str)] -> State
	answered = |desk, serial, answer| {
		invited = desk.asked.any(|asked| asked.serial == serial and PeopleDesk.invites(asked.request))
		match answer {
			Accepted(poll) => { ..desk, asked: desk.asked.map(|asked| if (asked.serial == serial) { ..asked, accepted: poll } else asked) }
			Refused(why) => { ..desk, asked: desk.asked.drop_if(|asked| asked.serial == serial), form: if (invited) { ..desk.form, failed: why } else desk.form }
		}
	}

	## Whether `request` makes an invite.
	invites : People.Request -> Bool
	invites = |request|
		match request {
			Invite(_) => Bool.True
			_ => Bool.False
		}

	## Drops the requests the poll numbered `serial` answered for.
	settled : State, U64 -> State
	settled = |desk, serial| { ..desk, asked: desk.asked.drop_if(|asked| asked.accepted > 0 and asked.accepted <= serial) }

	## The form with the room `room_id` picked or not.
	picked : Form, Str, Bool -> Form
	picked = |form, room_id, wanted| { ..form, rooms: if (wanted) form.rooms.drop_if(|room| room == room_id).append(room_id) else form.rooms.drop_if(|room| room == room_id) }
}

expect {
	answers = { workspace: "w1", agent: "claude", model: "", instructions: "" }
	listed = { people: [{ id: "bot", name: "Scout", role: "agent", agent: Bool.True, owner: Bool.False, passkeys: 0, devices: 0 }], invites: [], roles: ["staff", "agent"], agents: [{ person: "bot", answers, paused: Bool.False, approver: "", threads: [], can: [] }] }
	desk = PeopleDesk.asking(PeopleDesk.asking({ ..PeopleDesk.initial, listed }, 1, AddAgent({ name: "Desk", rooms: [], answers, approver: "staff", role: "staff" })), 2, Pause({ person: "bot", paused: Bool.True }))
	shown = PeopleDesk.shown(desk)
	shown.people.map(|person| person.name) == ["Scout", "Desk"]
		and shown.agents.map(|agent| (agent.person, agent.paused)) == [("bot", Bool.True), ("asking:1", Bool.False)]
		and PeopleDesk.invite_roles(desk) == ["staff"]
		and PeopleDesk.agent_page(desk, "bot").answers == answers
		and PeopleDesk.agent_request({ ..PeopleDesk.no_agent, name: "Desk", answers }) == Ok(AddAgent({ name: "Desk", rooms: [], answers, approver: "", role: "agent" }))
		and PeopleDesk.agent_request({ ..PeopleDesk.agent_page(desk, "bot"), approver: "staff" }) == Ok(SetAgent({ person: "bot", answers, approver: "staff", role: "agent" }))
		and shown.people.map(|person| person.role) == ["agent", "staff"] and PeopleDesk.agent_roles(desk) == ["agent", "staff"]
		and PeopleDesk.agent_request({ ..PeopleDesk.no_agent, name: "Desk" }).is_err()
}

expect {
	listed = { people: [{ id: "ab", name: "Dana", role: "staff", agent: Bool.False, owner: Bool.False, passkeys: 0, devices: 1 }], invites: [{ id: "i1", name: "Eli", role: "staff", rooms: [], expires: "x", agent: Bool.False, person: "" }], roles: ["staff"], agents: [] }
	desk = PeopleDesk.asking(PeopleDesk.asking({ ..PeopleDesk.initial, listed }, 1, Remove({ person: "ab" })), 2, Invite({ name: "Fay", role: "staff", rooms: ["dispatch"], agent: Bool.False }))
	shown = PeopleDesk.shown(desk)
	shown.people == []
		and shown.invites.map(|invite| (invite.name, invite.expires)) == [("Eli", "x"), ("Fay", "")]
		and PeopleDesk.answered(desk, 2, Refused("no room")).form.failed == "no room"
		and PeopleDesk.answered(desk, 1, Refused("no")).form.failed == ""
		and PeopleDesk.settled(PeopleDesk.answered(desk, 1, Accepted(4)), 4).asked.len() == 1
}

expect PeopleDesk.request_of({ ..PeopleDesk.blank, name: " Dana ", role: "staff" }) == Ok(Invite({ name: "Dana", role: "staff", rooms: [], agent: Bool.False })) and PeopleDesk.request_of(PeopleDesk.blank).is_err() and PeopleDesk.picked(PeopleDesk.picked(PeopleDesk.blank, "a", Bool.True), "a", Bool.False).rooms == []
