import cap.Chat
import cap.Rooms
import cap.People
import Base64

## The rooms the daemon keeps in its own tables, as `rooms.v1` shows them,
## provider `rooms`: who may do what in a room, and its rows as rooms,
## members and messages. A room's id is its name's (`id_of_name`).
RoomStore := [].{

	## The provider the daemon's rooms are named by.
	provider : Str
	provider = "rooms"

	## A room as its row keeps it.
	Kept : { id : Str, name : Str, about : Str, kind : Str, private : Bool, open : Bool, archived : Bool }

	## The person asking of a room: whether they are an operator of the box,
	## and a member and an admin of the room.
	Asker : { operator : Bool, member : Bool, admin : Bool }

	## The id of a room named `name` (`People.room_id`).
	id_of_name : Str -> Str
	id_of_name = People.room_id

	## How a room's row keeps its kind.
	kind_text : Rooms.Kind -> Str
	kind_text = |kind|
		match kind {
			Channel => "Channel"
			Forum => "Forum"
			Direct => "Direct"
			Announce => "Announce"
		}

	## The kind a room's row keeps.
	kind_of : Str -> Rooms.Kind
	kind_of = |text|
		match text {
			"Forum" => Forum
			"Direct" => Direct
			"Announce" => Announce
			_ => Channel
		}

	## The room `kept` as the person `me` sees it, `joined` if a member, last
	## posted in at `updated`.
	room : Kept, { joined : Bool, updated : Try(Str, [Missing]), me : Str } -> Rooms.Room
	room = |kept, { joined, updated, me }| {
		..Rooms.room({ id: kept.id, provider: RoomStore.provider, name: kept.name, kind: RoomStore.kind_of(kept.kind) }),
		topic: if (kept.about == "") Err(Missing) else Ok(kept.about),
		private: kept.private,
		archived: kept.archived,
		joined,
		updated,
		me: Ok(me),
	}

	## A member of a room, as their person's row and the membership's say.
	member : { id : Str, name : Str, agent : Bool, owner : Bool, admin : Bool } -> Rooms.Member
	member = |{ id, name, agent, owner, admin }| {
		id,
		provider: RoomStore.provider,
		name,
		picture: Err(Missing),
		kind: if (agent) Agent({ owner: Err(Missing) }) else Person,
		role: if (owner) Owner else if (admin) Admin else Member,
		presence: Unknown,
	}

	## A message as its row keeps it, posted at `created_at` milliseconds,
	## a reply with its thread's `root` and its `parent`.
	message : { id : Str, room_id : Str, author : Str, text : Str, root : Str, parent : Str, created_at : I64 }, List(Str) -> Rooms.Message
	message = |row, mentions|
		Rooms.message({ id: row.id, room_id: row.room_id, author: row.author, text: row.text, time: Chat.timestamp(row.created_at), place: if (row.root == "") TopLevel else Reply({ root: row.root, parent: row.parent }), mentions })

	## The most a file a message carries may hold: 10 MB.
	file_limit_bytes : U64
	file_limit_bytes = 10 * 1024 * 1024

	## A file sent with a message as kept: its name (`file_name`), type
	## and bytes; or why it isn't taken, its bytes not base64 or too many.
	## A text file is typed by its name (`text_type`).
	upload : Chat.Attachment -> Try({ name : Str, mime_type : Str, bytes : List(U8) }, Str)
	upload = |attachment| {
		decoded = |name, data| Base64.decoded(data).map_err(|_| "${name} isn't base64")
		kept =
			match attachment {
				Image({ name, mime_type, data }) => decoded(name, data).map_ok(|bytes| { name, mime_type, bytes })
				File({ name, mime_type, data }) => decoded(name, data).map_ok(|bytes| { name, mime_type: if (mime_type == "") "application/octet-stream" else mime_type, bytes })
				Text({ name, text }) => Ok({ name, mime_type: RoomStore.text_type(name), bytes: text.to_utf8() })
			}
		match kept {
			Ok(file) if file.bytes.len() > RoomStore.file_limit_bytes => Err("${file.name} holds more than 10 MB")
			Ok(file) => Ok({ ..file, name: RoomStore.file_name(file.name) })
			Err(why) => Err(why)
		}
	}

	## A file's name as kept and given in a download: the last part of its
	## path, without quotes or control characters, "file" if nothing is left.
	file_name : Str -> Str
	file_name = |name| {
		last = name.split_on("/").last() ?? name
		kept = Str.from_utf8_lossy((last.split_on("\\").last() ?? last).to_utf8().drop_if(|byte| byte < 32 or byte == 127 or byte == '"'))
		if (kept.trim() == "") "file" else kept.trim()
	}

	## The type of a text file, by its name's extension, in UTF-8.
	text_type : Str -> Str
	text_type = |name| {
		lowered = name.with_ascii_lowercased()
		kind =
			if lowered.ends_with(".csv") {
				"text/csv"
			} else if lowered.ends_with(".md") {
				"text/markdown"
			} else if lowered.ends_with(".json") {
				"application/json"
			} else {
				"text/plain"
			}
		"${kind}; charset=utf-8"
	}

	## Why `asked` of the room `found` is refused to `asker`, if it is. A
	## private room is there only for its members and the box's operators;
	## a member posts, reacts and retries, and in an announcement room only its admins
	## post; a room is joined freely when `open`, else by its admins and the
	## box's operators; anyone leaves.
	refusal : Try(Kept, [NoRoom]), Str, Asker, Rooms.Request -> Try({}, Str)
	refusal = |found, room_id, asker, asked| {
		not_member = "you aren't a member of this room: ask one of its admins to add you"
		match found {
			Ok(kept) if !kept.archived and (!kept.private or asker.member or asker.operator) =>
				match asked {
					ListRooms => Ok({})
					Send(_) if !asker.member => Err(not_member)
					Send(_) if kept.kind == "Announce" and !asker.admin => Err("only its admins post here")
					React(_) | Unreact(_) | Retry(_) | SaveNote(_) if !asker.member => Err(not_member)
					Join(_) if !(kept.open or asker.member or asker.operator or asker.admin) => Err("the room is closed and you weren't invited: ask one of its admins to add you")
					_ => Ok({})
				}
			_ => Err("there is no room ${room_id}")
		}
	}

	## Why the room `found` isn't renamed to `name` (`Update`), archived or
	## restored, if it isn't: an archived room is restored before it changes.
	change_refusal : Try(Kept, [NoRoom]), Str, [Update(Str), Archive, Restore] -> Try({}, Str)
	change_refusal = |found, room_id, change|
		match (found, change) {
			(Err(NoRoom), _) => Err("there is no room ${room_id}")
			(Ok(kept), Update(_)) if kept.archived => Err("#${kept.name} is archived: restore it first")
			(Ok(_), Update(name)) if RoomStore.id_of_name(name) == "" => Err("a room's name needs a letter or digit")
			(Ok(kept), Archive) if kept.archived => Err("#${kept.name} is archived already")
			(Ok(kept), Restore) if !kept.archived => Err("#${kept.name} isn't archived")
			_ => Ok({})
		}

	## The thread an entry of `event` belongs to: "" for the room's top
	## level, else its root's id. A reaction is where its message, of root
	## `root`, is; a thread's summary is at the top level, beside its root.
	thread_of : Rooms.Event, Str -> Str
	thread_of = |event, root|
		match event {
			Posted({ place: Reply(reply), .. }) | Typing({ place: Reply(reply), .. }) | Working({ place: Reply(reply), .. }) => reply.root
			Reacted(_) | Edited(_) | Deleted(_) | Failed(_) => root
			_ => ""
		}
}

expect [Channel, Forum, Direct, Announce].map(|kind| RoomStore.kind_of(RoomStore.kind_text(kind))) == [Channel, Forum, Direct, Announce]
expect {
	room = Ok({ id: "news", name: "News", about: "", kind: "Announce", private: Bool.False, open: Bool.False, archived: Bool.False })
	asker = { operator: Bool.False, member: Bool.True, admin: Bool.False }
	sent = Send({ room_id: "news", text: "hi", place: TopLevel, mentions: [], files: Err(Missing) })
	refused = |found, who, asked| RoomStore.refusal(found, "news", who, asked)
	refused(room, asker, sent) == Err("only its admins post here")
		and refused(room, { ..asker, admin: Bool.True }, sent) == Ok({})
		and refused(room, { ..asker, member: Bool.False }, React({ room_id: "news", message_id: "m", emoji: "+" })) == Err("you aren't a member of this room: ask one of its admins to add you")
		and refused(room, { ..asker, member: Bool.False, operator: Bool.True }, SaveNote({ room_id: "news", note_id: "", text: "x" })) == Err("you aren't a member of this room: ask one of its admins to add you")
		and refused(room, asker, SaveNote({ room_id: "news", note_id: "", text: "x" })) == Ok({})
		and refused(room, { ..asker, member: Bool.False }, Join({ room_id: "news" })) == Err("the room is closed and you weren't invited: ask one of its admins to add you")
		and refused(room, { ..asker, member: Bool.False, operator: Bool.True }, Join({ room_id: "news" })) == Ok({})
		and refused(room.map_ok(|kept| { ..kept, open: Bool.True }), { ..asker, member: Bool.False }, Join({ room_id: "news" })) == Ok({})
		and refused(room.map_ok(|kept| { ..kept, private: Bool.True }), { ..asker, member: Bool.False }, Join({ room_id: "news" })) == Err("there is no room news")
		and refused(room.map_ok(|kept| { ..kept, archived: Bool.True }), asker, sent) == Err("there is no room news")
		and refused(Err(NoRoom), asker, Leave({ room_id: "news" })) == Err("there is no room news")
}
expect {
	room : Try(RoomStore.Kept, [NoRoom])
	room = Ok({ id: "news", name: "News", about: "", kind: "Announce", private: Bool.False, open: Bool.False, archived: Bool.False })
	archived = room.map_ok(|kept| { ..kept, archived: Bool.True })
	changed = |found, change| RoomStore.change_refusal(found, "news", change)
	(changed(room, Update("Updates")), changed(room, Update("¡!")), changed(archived, Update("Updates")), changed(room, Archive), changed(archived, Archive), changed(archived, Restore), changed(room, Restore), changed(Err(NoRoom), Archive))
		== (Ok({}), Err("a room's name needs a letter or digit"), Err("#News is archived: restore it first"), Ok({}), Err("#News is archived already"), Ok({}), Err("#News isn't archived"), Err("there is no room news"))
}
expect {
	reply = RoomStore.message({ id: "r1", room_id: "general", author: "bo", text: "yes", root: "m1", parent: "m1", created_at: 1_700_000_000_000 }, ["ada"])
	(reply.place, reply.time, RoomStore.thread_of(Posted(reply), "m1"), RoomStore.thread_of(Reacted({ id: "r1", emoji: "+", by: "ada", added: Bool.True }), "m1"), RoomStore.thread_of(Threaded(Rooms.thread([reply], "m1")), ""), RoomStore.thread_of(Typing({ member: "scout", place: reply.place }), ""))
		== (Reply({ root: "m1", parent: "m1" }), "2023-11-14T22:13:20.000Z", "m1", "m1", "", "m1")
}
expect {
	shown = RoomStore.member({ id: "p1", name: "Scout", agent: Bool.True, owner: Bool.False, admin: Bool.True })
	(shown.kind, shown.role, RoomStore.member({ id: "p0", name: "Ada", agent: Bool.False, owner: Bool.True, admin: Bool.True }).role) == (Agent({ owner: Err(Missing) }), Admin, Owner)
}
expect {
	upload = |attachment| RoomStore.upload(attachment).map_ok(|file| (file.name, file.mime_type, file.bytes))
	upload(File({ name: "C:\\quotes\\Q-1\"a\".pdf", mime_type: "application/pdf", data: "JVBERg==" })) == Ok(("Q-1a.pdf", "application/pdf", "%PDF".to_utf8()))
		and upload(Text({ name: "rows.csv", text: "a,b" })) == Ok(("rows.csv", "text/csv; charset=utf-8", "a,b".to_utf8()))
		and upload(Image({ name: "../shot.png", mime_type: "image/png", data: "*" })) == Err("../shot.png isn't base64")
		and RoomStore.file_name(" ") == "file"
}
