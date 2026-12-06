## The dialogs that make, edit and delete a box's channels from Rooms (docs/protocol.md,
## Rooms), and the rooms as people.v1's requests on their way change them:
## a channel made shows at once, an edited one as edited, an archived one
## among the archived and a restored one back.
import cap.People
import cap.Rooms

ChannelDesk := [].{

	## The dialog open: none, New channel, or Edit channel or Delete channel
	## of the room of that id.
	Dialog : [Closed, Creating, Editing(Str), Deleting(Str)]

	## The dialog open and what it holds: the channel's name, topic, kind
	## and whether it is private, the name typed to confirm its deletion,
	## and why it can't be sent.
	Form : { dialog : Dialog, name : Str, about : Str, kind : Rooms.Kind, private : Bool, typed : Str, failed : Str }

	closed : Form
	closed = { dialog: Closed, name: "", about: "", kind: Channel, private: Bool.False, typed: "", failed: "" }

	## The dialog `dialog` of the room `room`, holding it as it is.
	opened : Dialog, Rooms.Room -> Form
	opened = |dialog, room|
		match dialog {
			Editing(_) => { ..ChannelDesk.closed, dialog, name: room.name, about: room.topic ?? "", private: room.private }
			_ => { ..ChannelDesk.closed, dialog }
		}

	## The request the dialog sends of the room `room`, or why it can't be
	## sent: deleting archives the channel once its name is typed as it is.
	request_of : Form, Rooms.Room -> Try(People.Request, Str)
	request_of = |form, room|
		match form.dialog {
			Deleting(room_id) => if (form.typed.trim() == room.name) Ok(ArchiveRoom({ room: room_id })) else Err("Type ${room.name} to delete it.")
			Creating | Editing(_) if People.room_id(form.name) == "" => Err("Name the channel with a letter or digit.")
			Creating => Ok(CreateRoom({ name: form.name.trim(), about: form.about.trim(), kind: form.kind, private: form.private }))
			Editing(room_id) => Ok(UpdateRoom({ room: room_id, name: form.name.trim(), about: form.about.trim(), private: form.private }))
			Closed => Err("")
		}

	## The rooms `listed` with the requests `asked` applied: a channel made
	## appended, of the daemon's provider `rooms`, an edited one changed, an
	## archived one gone and one restored back from `archived`.
	shown_rooms : List(Rooms.Room), List(Rooms.Room), List(People.Request) -> List(Rooms.Room)
	shown_rooms = |rooms, archived, asked|
		asked.fold(
			rooms,
			|so_far, request|
				match request {
					CreateRoom({ name, about, kind, private }) if !so_far.any(|room| room.id == People.room_id(name)) => so_far.append({ ..Rooms.room({ id: People.room_id(name), provider: "rooms", name, kind }), topic: if (about == "") Err(Missing) else Ok(about), private })
					UpdateRoom({ room, name, about, private }) => so_far.map(|kept| if (kept.id == room) { ..kept, name, topic: if (about == "") Err(Missing) else Ok(about), private } else kept)
					ArchiveRoom({ room }) => so_far.drop_if(|kept| kept.id == room)
					RestoreRoom({ room }) => so_far.drop_if(|kept| kept.id == room).concat(archived.keep_if(|kept| kept.id == room).map(|kept| { ..kept, archived: Bool.False }))
					_ => so_far
				},
		)

	## The archived rooms `archived` with the requests `asked` applied: a
	## room of `rooms` archived appended, as the requests before changed it,
	## and one restored gone.
	shown_archived : List(Rooms.Room), List(Rooms.Room), List(People.Request) -> List(Rooms.Room)
	shown_archived = |listed, rooms, asked| {
		(_, shown) = asked.fold(
			(rooms, listed),
			|(live, so_far), request|
				match request {
					ArchiveRoom({ room }) => (live, so_far.drop_if(|kept| kept.id == room).concat(live.keep_if(|kept| kept.id == room).map(|kept| { ..kept, archived: Bool.True })))
					RestoreRoom({ room }) => (live, so_far.drop_if(|kept| kept.id == room))
					_ => (ChannelDesk.shown_rooms(live, [], [request]), so_far)
				},
		)
		shown
	}
}

expect {
	general = { ..Rooms.room({ id: "general", provider: "rooms", name: "General", kind: Channel }), topic: Ok("Everyone") }
	edit = ChannelDesk.opened(Editing("general"), general)
	(edit.name, edit.about, ChannelDesk.request_of({ ..edit, name: "Lobby" }, general), ChannelDesk.request_of({ ..edit, name: "¡!" }, general))
		== ("General", "Everyone", Ok(UpdateRoom({ room: "general", name: "Lobby", about: "Everyone", private: Bool.False })), Err("Name the channel with a letter or digit."))
}

expect {
	general = Rooms.room({ id: "general", provider: "rooms", name: "General", kind: Channel })
	deleting = ChannelDesk.opened(Deleting("general"), general)
	(ChannelDesk.request_of({ ..deleting, typed: "general" }, general), ChannelDesk.request_of({ ..deleting, typed: "General " }, general))
		== (Err("Type General to delete it."), Ok(ArchiveRoom({ room: "general" })))
		and ChannelDesk.request_of({ ..ChannelDesk.opened(Creating, general), name: " Front desk ", kind: Forum, private: Bool.True }, general) == Ok(CreateRoom({ name: "Front desk", about: "", kind: Forum, private: Bool.True }))
}

expect {
	general = Rooms.room({ id: "general", provider: "rooms", name: "General", kind: Channel })
	old = { ..Rooms.room({ id: "old", provider: "rooms", name: "Old", kind: Channel }), archived: Bool.True }
	asked = [CreateRoom({ name: "Front desk", about: "Visitors", kind: Forum, private: Bool.False }), UpdateRoom({ room: "general", name: "Lobby", about: "", private: Bool.True }), RestoreRoom({ room: "old" })]
	shown = ChannelDesk.shown_rooms([general], [old], asked)
	shown.map(|room| (room.id, room.name, room.private, room.archived)) == [("general", "Lobby", Bool.True, Bool.False), ("front-desk", "Front desk", Bool.False, Bool.False), ("old", "Old", Bool.False, Bool.False)]
		and ChannelDesk.shown_archived([old], [general], asked) == []
		and ChannelDesk.shown_rooms([general], [], [ArchiveRoom({ room: "general" })]) == []
		and ChannelDesk.shown_archived([], [general], [UpdateRoom({ room: "general", name: "Lobby", about: "", private: Bool.False }), ArchiveRoom({ room: "general" })]).map(|room| (room.id, room.name, room.archived)) == [("general", "Lobby", Bool.True)]
}
