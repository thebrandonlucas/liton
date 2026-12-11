import Context

## `files.v1`: the files of the directory a session works in, or a workspace
## is: a directory's entries and a file's contents, each a snapshot topic a
## client follows while it shows them (docs/protocol.md). Only reads.
Files := [].{

	## What an entry of a directory is.
	Kind : [File, Directory, Symlink]

	## `size` in bytes, `modified` a time such as 2026-01-01T09:00:00.000Z.
	Entry : { name : Str, kind : Kind, size : U64, modified : Str }

	## The one event of a `tree/<context>/<path>` topic: the entries of the
	## directory at `path`, relative to the workspace's own (`.`). `Unknown`
	## until the provider has read it, or when the context has no workspace;
	## `Unreadable` with why, such as when there is no such directory.
	Tree : { path : Str, listing : [Listed(List(Entry)), Unknown, Unreadable(Str)] }

	## The one event of a `file/<context>/<path>` topic: a text file's text,
	## its first `text_limit` bytes at most and `truncated` if it has more, or
	## that it is binary, or too large for the provider to send.
	Contents : {
		path : Str,
		read : [Text({ text : Str, truncated : Bool, size : U64, modified : Str }), Binary({ size : U64, modified : Str }), TooLarge, Unknown, Unreadable(Str)],
	}

	## The most bytes of a file's text a `file/` topic holds: 256 KiB.
	text_limit : U64
	text_limit = 262_144

	## Where the daemon serves a file of a context's workspace, its bytes as
	## they are (docs/protocol.md, Files): `<route><context>/<path>`, each
	## percent-encoded, the path's `/` too (`Files.address`).
	route : Str
	route = "/liton/v1/workspace-files/"

	## Where the daemon serves the file at `path` of `context`'s workspace,
	## to download; with `?open`, to show in place.
	address : Context.Id, Str -> Str
	address = |context, path| "${Files.route}${Str.join_with(Context.to_str(context).split_on("/").map(encoded), "/")}/${encoded(path)}"

	## The context and path an address names after `route`, or `NotAddress`.
	addressed : Str -> Try({ context : Context.Id, path : Str }, [NotAddress])
	addressed = |after_route|
		match after_route.split_last("/") {
			Ok({ before, after }) => {
				context = Context.from_str(decoded(before)?).map_err(|_| NotAddress)?
				path = decoded(after)?
				if (path == "") Err(NotAddress) else Ok({ context, path })
			}
			Err(_) => Err(NotAddress)
		}

	## The path a reply's link names in its session's workspace, without
	## `./`: a relative one, not a URL, an anchor or a path out of the
	## workspace through `..`; else `NotInWorkspace`.
	linked : Str -> Try(Str, [NotInWorkspace])
	linked = |target| {
		path = target.drop_prefix("./")
		scheme = path.split_first(":").map_ok(|parts| !parts.before.contains("/")) ?? Bool.False
		if path == "" or scheme or path.starts_with("/") or path.starts_with("#") or path.starts_with("?") or path.ends_with("/") or path.split_on("/").any(|part| part == ".." or part == "." or part == "") {
			Err(NotInWorkspace)
		} else {
			Ok(path)
		}
	}

	## How a browser shows a file of this name itself, by its extension: an
	## HTML page, a PDF, an image of its type or text; else `Download`.
	Shown : [Page, Pdf, Image(Str), Text, Download]

	## How a browser shows the file `name` itself (see `Shown`).
	shown : Str -> Files.Shown
	shown = |name| {
		extension = name.split_last(".").map_ok(|parts| parts.after.with_ascii_lowercased()) ?? ""
		images = [("png", "image/png"), ("jpg", "image/jpeg"), ("jpeg", "image/jpeg"), ("gif", "image/gif"), ("webp", "image/webp"), ("avif", "image/avif"), ("svg", "image/svg+xml")]
		if ["html", "htm"].contains(extension) {
			Page
		} else if extension == "pdf" {
			Pdf
		} else if ["txt", "md", "markdown", "csv", "tsv", "json", "log", "yaml", "yml", "toml"].contains(extension) {
			Text
		} else {
			images.find_first(|(known, _)| known == extension).map_ok(|(_, type)| Image(type)) ?? Download
		}
	}

	## A file's text, cut to its first `text_limit` bytes at most, before a
	## character that would not fit.
	capped : Str -> { text : Str, truncated : Bool }
	capped = |whole| {
		bytes = whole.to_utf8()
		if bytes.len() <= Files.text_limit {
			{ text: whole, truncated: Bool.False }
		} else {
			{ text: Str.from_utf8(bytes.take_first(starting(bytes, Files.text_limit))) ?? "", truncated: Bool.True }
		}
	}
}

## `text` percent-encoded as a URL's path segment: each byte but letters,
## digits, `-`, `.`, `_` and `~` as `%XX`.
encoded : Str -> Str
encoded = |text| {
	hex = "0123456789ABCDEF".to_utf8()
	kept = |byte| (byte >= 'a' and byte <= 'z') or (byte >= 'A' and byte <= 'Z') or (byte >= '0' and byte <= '9') or ['-', '.', '_', '~'].contains(byte)
	Str.from_utf8_lossy(text.to_utf8().join_map(|byte| if (kept(byte)) [byte] else ['%', hex.get((byte // 16).to_u64()) ?? '0', hex.get((byte % 16).to_u64()) ?? '0']))
}

## A percent-encoded `text` decoded, or `NotAddress` if a `%` isn't followed
## by two hex digits or the bytes aren't UTF-8.
decoded : Str -> Try(Str, [NotAddress])
decoded = |text| {
	bytes = text.to_utf8()
	digit = |at|
		match bytes.get(at) {
			Ok(byte) if byte >= '0' and byte <= '9' => Ok(byte - '0')
			Ok(byte) if byte >= 'a' and byte <= 'f' => Ok(byte - 'a' + 10)
			Ok(byte) if byte >= 'A' and byte <= 'F' => Ok(byte - 'A' + 10)
			_ => Err(NotAddress)
		}
	var $out = []
	var $at = 0
	while $at < bytes.len() {
		byte = bytes.get($at) ?? 0
		if byte == '%' {
			$out = $out.append(digit($at + 1)? * 16 + digit($at + 2)?)
			$at = $at + 3
		} else {
			$out = $out.append(byte)
			$at = $at + 1
		}
	}
	Str.from_utf8($out).map_err(|_| NotAddress)
}

## Where the character that `at` is in starts: before UTF-8's continuation
## bytes, 0b10xxxxxx.
starting : List(U8), U64 -> U64
starting = |bytes, at|
	match bytes.get(at) {
		Ok(byte) if byte >= 0x80 and byte < 0xC0 and at > 0 => starting(bytes, at - 1)
		_ => at
	}

expect Files.capped("short") == { text: "short", truncated: Bool.False }

expect {
	# Each "é" is 2 bytes, so the limit falls inside one.
	capped = Files.capped("a${Str.repeat("é", Files.text_limit.to_u64() // 2)}")
	capped.truncated and capped.text.count_utf8_bytes() == Files.text_limit - 1 and Str.from_utf8(capped.text.to_utf8()).is_ok()
}

expect {
	contents : Files.Contents
	contents = { path: "README.md", read: Text({ text: "Hi", truncated: Bool.False, size: 2, modified: "2026-01-01T09:00:00.000Z" }) }
	Json.to_str(contents) == "{\"path\":\"README.md\",\"read\":{\"Text\":{\"modified\":\"2026-01-01T09:00:00.000Z\",\"size\":2,\"text\":\"Hi\",\"truncated\":false}}}"
}

expect Files.address(Session("peer/fix auth"), "pitch/ambient deck%.html") == "/liton/v1/workspace-files/peer/fix%20auth/pitch%2Fambient%20deck%25.html"
expect Files.address(Workspace("w1"), "Präsentation.pdf") == "/liton/v1/workspace-files/workspace%3Aw1/Pr%C3%A4sentation.pdf"
expect [(Session("peer/fix auth"), "pitch/ambient deck%.html"), (Workspace("w1"), "Präsentation.pdf"), (Session("import:a/b"), "a?b#c.txt")].all(|(context, path)| Files.addressed(Files.address(context, path).drop_prefix(Files.route)) == Ok({ context, path }))
expect ["fix-auth", "fix-auth/", "/a.txt", "fix-auth/%2", "fix-auth/%FF"].all(|asked| Files.addressed(asked) == Err(NotAddress))
expect Files.linked("./pitch/ambient-deck.html") == Ok("pitch/ambient-deck.html") and Files.linked("deck.pdf") == Ok("deck.pdf")
expect ["https://example.com/a.pdf", "mailto:a@b.c", "javascript:alert(1)", "/etc/passwd", "../secret.txt", "a/../../b", "#top", "docs/", "a//b", ""].all(|target| Files.linked(target) == Err(NotInWorkspace))
expect Files.shown("deck.HTML") == Page and Files.shown("a.pdf") == Pdf and Files.shown("logo.png") == Image("image/png") and Files.shown("notes.md") == Text and Files.shown("book.xlsx") == Download and Files.shown("Makefile") == Download
