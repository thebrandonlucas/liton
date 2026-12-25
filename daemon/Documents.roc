import Base64
import cap.Chat
import RoomStore
import Zip

## Files people share in rooms as an agent reads them: a text file as its
## text, a Word document's or a presentation's text, a spreadsheet's sheets
## as CSV, and a PDF or an image as itself, which the agent's model reads.
Documents := [].{

	## What a file reads as: text, an image or a PDF for the model to read
	## itself, or why it can't be read.
	Read : [Text(Str), Image, Pdf, Unreadable(Str)]

	## The most text a file reads as, about 20,000 tokens, under what an
	## MCP client such as Claude Code takes from a tool: beyond it, the text
	## is cut and says so.
	text_limit : U64
	text_limit = 80_000

	## What the file `name` of the type `mime_type` reads as.
	read : { name : Str, mime_type : Str, bytes : List(U8) } -> Read
	read = |{ name, mime_type, bytes }| {
		kind = Documents.kind_of(name, mime_type)
		unpacked = |extract|
			match extract(bytes) {
				Ok(text) => Text(Documents.cut(text))
				Err(why) => Unreadable("${name} can't be read: ${why}")
			}
		match kind {
			Word => unpacked(Documents.word_text)
			Excel => unpacked(Documents.sheets_text)
			PowerPoint => unpacked(Documents.slides_text)
			Zip => unpacked(Documents.archive_text)
			Pdf => Pdf
			Image => Image
			Other =>
				match Str.from_utf8(bytes) {
					Ok(text) => Text(Documents.cut(text))
					Err(_) => Unreadable("liton reads text, PDF, Word (.docx), Excel (.xlsx) and PowerPoint (.pptx) files, ZIP archives and images, and ${name} is none of these")
				}
		}
	}

	## A file sent with a chat message as its session takes it: a Word
	## document, a spreadsheet, a presentation or a ZIP archive as its text
	## (`read`), named for its file, and a PDF as itself, for its agent to
	## read. Or why it isn't taken: its bytes not base64, over 10 MB,
	## unreadable, or of another kind.
	for_chat : Chat.Attachment -> Try(Chat.Attachment, Str)
	for_chat = |attachment|
		match attachment {
			Image(_) | Text(_) => Ok(attachment)
			File({ data, .. }) => {
				file = RoomStore.upload(attachment)?
				match Documents.kind_of(file.name, file.mime_type) {
					Pdf => Ok(File({ name: file.name, mime_type: "application/pdf", data }))
					Word | Excel | PowerPoint | Zip =>
						match Documents.read(file) {
							Text(text) => Ok(Text({ name: file.name, text }))
							Unreadable(why) => Err(why)
							Image | Pdf => Err("${file.name} can't be read")
						}
					Image | Other => Err("a chat message takes images, text files, PDFs, Word (.docx), Excel (.xlsx) and PowerPoint (.pptx) files and ZIP archives, and ${file.name} is none of these")
				}
			}
		}

	## How a file shows in place: a PDF or an image as itself, in the
	## browser's viewer; a spreadsheet's first sheet as a table, its first
	## `preview_rows` rows; and what else liton reads (`read`) as its text;
	## each of these a page of HTML. Or why it can't be shown.
	Preview : [Itself, Page(Str), Unpreviewable(Str)]

	## The most rows of a sheet a preview shows.
	preview_rows : U64
	preview_rows = 500

	## How the file `name` of the type `mime_type` shows in place.
	preview : { name : Str, mime_type : Str, bytes : List(U8) } -> Preview
	preview = |file| {
		page = |body| Page("<!doctype html><meta charset=\"utf-8\"><title>${Documents.escaped(file.name)}</title><style>body{margin:8px;font:13px system-ui,sans-serif;color-scheme:light dark}table{border-collapse:collapse}th,td{border:1px solid #8886;padding:2px 6px;text-align:left;vertical-align:top;white-space:pre-wrap}caption{padding:4px 0;font-weight:600;text-align:left}pre{margin:0;font:13px ui-monospace,monospace;white-space:pre-wrap}</style>${body}")
		match Documents.kind_of(file.name, file.mime_type) {
			Pdf | Image => Itself
			Excel =>
				match Documents.sheets(file.bytes) {
					Ok([{ name, cells: Ok({ rows, .. }) }, ..]) => {
						cell = |tag, value| "<${tag}>${Documents.escaped(value)}</${tag}>"
						shown = rows.take_first(Documents.preview_rows).map_with_index(|row, index| "<tr>${Str.join_with(row.map(|value| cell(if (index == 0) "th" else "td", value)), "")}</tr>")
						more = if (rows.len() > Documents.preview_rows) "<p>…and ${(rows.len() - Documents.preview_rows).to_str()} more rows</p>" else ""
						page("<table><caption>${Documents.escaped(name)}</caption>${Str.join_with(shown, "")}</table>${more}")
					}
					Ok([{ cells: Err(why), .. }, ..]) | Err(why) => Unpreviewable("${file.name} can't be read: ${why}")
					Ok([]) => page("<p>This spreadsheet has no sheets.</p>")
				}
			_ =>
				match Documents.read(file) {
					Text(text) => page("<pre>${Documents.escaped(text)}</pre>")
					Unreadable(why) => Unpreviewable(why)
					Image | Pdf => Itself
				}
		}
	}

	## Text as HTML shows it, its markup characters escaped.
	escaped : Str -> Str
	escaped = |text| text.replace_each("&", "&amp;").replace_each("<", "&lt;").replace_each(">", "&gt;").replace_each("\"", "&quot;")

	## The kind of a file, by its type or else its name's extension.
	kind_of : Str, Str -> [Word, Excel, PowerPoint, Zip, Pdf, Image, Other]
	kind_of = |name, mime_type| {
		lowered = name.with_ascii_lowercased()
		ends = |extensions| extensions.any(|extension| lowered.ends_with(extension))
		if mime_type == "application/vnd.openxmlformats-officedocument.wordprocessingml.document" or ends([".docx"]) {
			Word
		} else if mime_type == "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" or ends([".xlsx", ".xlsm"]) {
			Excel
		} else if mime_type == "application/vnd.openxmlformats-officedocument.presentationml.presentation" or ends([".pptx"]) {
			PowerPoint
		} else if ["application/zip", "application/x-zip-compressed"].contains(mime_type) or ends([".zip"]) {
			Zip
		} else if mime_type == "application/pdf" or ends([".pdf"]) {
			Pdf
		} else if ["image/png", "image/jpeg", "image/gif", "image/webp"].contains(mime_type) {
			Image
		} else {
			Other
		}
	}

	## `text`, cut at `text_limit`, saying so.
	cut : Str -> Str
	cut = |text| {
		bytes = text.to_utf8()
		if (bytes.len() <= Documents.text_limit) text else "${Str.from_utf8_lossy(bytes.take_first(Documents.text_limit))}\n\n[cut: the file holds more than this]"
	}

	## A piece of XML: a tag opening, by its name without its prefix, with
	## its attributes as written, `closed` if it closes itself; a tag closing;
	## or text, its references replaced.
	Token : [Open({ name : Str, attributes : Str, closed : Bool }), Close(Str), Text(Str)]

	## The pieces of an XML document, its declaration and comments left out.
	parsed : List(U8) -> List(Token)
	parsed = |xml| {
		length = xml.len()
		after = |from, byte| {
			var $at = from
			while $at < length and xml.get($at) != Ok(byte) {
				$at = $at + 1
			}
			$at
		}
		local = |name| name.split_on(":").last() ?? name
		var $at = 0
		var $tokens = []
		while $at < length {
			if xml.get($at) == Ok('<') {
				end = after($at, '>')
				inner = xml.sublist({ start: $at + 1, len: end - $at - 1 })
				first = inner.first() ?? ' '
				if first == '/' {
					$tokens = $tokens.append(Close(local(Str.from_utf8_lossy(inner.drop_first(1)).trim())))
				} else if first != '?' and first != '!' {
					closed = inner.last() == Ok('/')
					tag = if (closed) inner.drop_last(1) else inner
					name_length = tag.find_first_index(|byte| byte == ' ' or byte == '\n' or byte == '\t' or byte == '\r') ?? tag.len()
					$tokens = $tokens.append(Open({ name: local(Str.from_utf8_lossy(tag.take_first(name_length))), attributes: Str.from_utf8_lossy(tag.drop_first(name_length)), closed }))
				}
				$at = end + 1
			} else {
				end = after($at, '<')
				$tokens = $tokens.append(Text(Documents.unescaped(Str.from_utf8_lossy(xml.sublist({ start: $at, len: end - $at })))))
				$at = end
			}
		}
		$tokens
	}

	## The value of the attribute `key` among `attributes`, "" for none.
	attribute : Str, Str -> Str
	attribute = |attributes, key| {
		spaced = " ${attributes}".replace_each("\n", " ").replace_each("\t", " ").replace_each("\r", " ")
		match spaced.split_on(" ${key}=\"") {
			[_, value, ..] => Documents.unescaped(value.split_on("\"").first() ?? "")
			_ => ""
		}
	}

	## XML text with its references replaced by what they stand for.
	unescaped : Str -> Str
	unescaped = |text|
		if !text.contains("&") {
			text
		} else {
			parts = text.split_on("&")
			rest = parts.drop_first(1).map(
				|part| {
					(reference, after) =
						match part.split_on(";") {
							[named, .. as others] if named.count_utf8_bytes() <= 8 => (named, Str.join_with(others, ";"))
							_ => ("", part)
						}
					replaced =
						match reference {
							"lt" => Ok("<")
							"gt" => Ok(">")
							"amp" => Ok("&")
							"quot" => Ok("\"")
							"apos" => Ok("'")
							_ if reference.starts_with("#x") => Documents.character_of(Documents.number(reference.drop_prefix("#x"), 16))
							_ if reference.starts_with("#") => Documents.character_of(Documents.number(reference.drop_prefix("#"), 10))
							_ => Err(NotReference)
						}
					match replaced {
						Ok(character) => "${character}${after}"
						Err(_) => "&${part}"
					}
				},
			)
			Str.join_with([parts.first() ?? ""].concat(rest), "")
		}

	## The number `digits` writes in the base `base`, 0 if it isn't one.
	number : Str, U64 -> U64
	number = |digits, base|
		digits.to_utf8().fold(
			0,
			|so_far, digit| {
				value = if (digit >= '0' and digit <= '9') (digit - '0').to_u64() else if (digit >= 'a' and digit <= 'f') (digit - 'a').to_u64() + 10 else if (digit >= 'A' and digit <= 'F') (digit - 'A').to_u64() + 10 else 99
				if (value >= base) so_far else so_far * base + value
			},
		)

	## The character of the code point `point`, in UTF-8.
	character_of : U64 -> Try(Str, [NotReference])
	character_of = |point| {
		bytes =
			if point < 0x80 {
				[point]
			} else if point < 0x800 {
				[0xC0 + point // 64, 0x80 + point % 64]
			} else if point < 0x10000 {
				[0xE0 + point // 4096, 0x80 + point // 64 % 64, 0x80 + point % 64]
			} else {
				[0xF0 + point // 262144, 0x80 + point // 4096 % 64, 0x80 + point // 64 % 64, 0x80 + point % 64]
			}
		Str.from_utf8(bytes.map(|byte| byte.to_u8_wrap())).map_err(|_| NotReference)
	}

	## The text of an XML part of an archive.
	xml_part : List(U8), Str -> Try(List(Token), Str)
	xml_part = |archive, name| Zip.file(archive, name).map_ok(Documents.parsed)

	## A Word document's text, in Markdown: its paragraphs, a heading's
	## marked by its level, a list's items by a dash, and its tables as
	## rows of cells.
	word_text : List(U8) -> Try(Str, Str)
	word_text = |archive|
		Documents.xml_part(archive, "word/document.xml").map_ok(
			|tokens| {
				folded = tokens.fold(
					{ text: "", line: "", prefix: "", in_text: Bool.False, in_cell: Bool.False, cell: "", cells: [] },
					|so_far, token|
						match token {
							Open({ name: "p", closed: Bool.False, .. }) => { ..so_far, line: "", prefix: "" }
							Open({ name: "pStyle", attributes, .. }) => {
								style = Documents.attribute(attributes, "w:val")
								level = if (style == "Title") 1 else if (style.starts_with("Heading")) Documents.number(style.drop_prefix("Heading"), 10) else 0
								if (level == 0) so_far else { ..so_far, prefix: "${Str.repeat("#", level)} " }
							}
							Open({ name: "numPr", .. }) => { ..so_far, prefix: "- " }
							Open({ name: "t", closed: Bool.False, .. }) => { ..so_far, in_text: Bool.True }
							Close("t") => { ..so_far, in_text: Bool.False }
							Text(text) if so_far.in_text => { ..so_far, line: "${so_far.line}${text}" }
							Open({ name: "tab", .. }) => { ..so_far, line: "${so_far.line}\t" }
							Open({ name: "br", .. }) | Open({ name: "cr", .. }) => { ..so_far, line: "${so_far.line}\n" }
							Close("p") if so_far.in_cell => { ..so_far, cell: Str.join_with([so_far.cell, so_far.line.trim()].drop_if(Str.is_empty), " ") }
							Close("p") => { ..so_far, text: "${so_far.text}${so_far.prefix}${so_far.line}\n" }
							Open({ name: "tr", closed: Bool.False, .. }) => { ..so_far, cells: [] }
							Open({ name: "tc", closed: Bool.False, .. }) => { ..so_far, in_cell: Bool.True, cell: "" }
							Close("tc") => { ..so_far, in_cell: Bool.False, cells: so_far.cells.append(so_far.cell.replace_each("|", "\\|")) }
							Close("tr") => { ..so_far, text: "${so_far.text}| ${Str.join_with(so_far.cells, " | ")} |\n" }
							_ => so_far
						},
				)
				folded.text
			},
		)

	## A presentation's text, slide by slide, in the slides' order.
	slides_text : List(U8) -> Try(Str, Str)
	slides_text = |archive|
		Zip.names(archive).map_ok(
			|names| {
				slides = names.keep_if(|name| name.starts_with("ppt/slides/slide") and name.ends_with(".xml")).sort_with(
					|a, b| {
						(first, second) = (Documents.number(a.drop_prefix("ppt/slides/slide").drop_suffix(".xml"), 10), Documents.number(b.drop_prefix("ppt/slides/slide").drop_suffix(".xml"), 10))
						if (first < second) Before else if (first > second) After else Same
					},
				)
				texts = slides.map_with_index(
					|name, index| {
						tokens = Documents.xml_part(archive, name) ?? []
						folded = tokens.fold(
							{ text: "", in_text: Bool.False },
							|so_far, token|
								match token {
									Open({ name: "t", closed: Bool.False, .. }) => { ..so_far, in_text: Bool.True }
									Close("t") => { ..so_far, in_text: Bool.False }
									Text(text) if so_far.in_text => { ..so_far, text: "${so_far.text}${text}" }
									Close("p") => { ..so_far, text: "${so_far.text}\n" }
									_ => so_far
								},
						)
						"## Slide ${(index + 1).to_str()}\n${folded.text.trim()}"
					},
				)
				Str.join_with(texts, "\n\n")
			},
		)

	## A spreadsheet's sheets, each by its name, its cells' values as CSV
	## rows and then the formulas its cells hold, by cell.
	sheets_text : List(U8) -> Try(Str, Str)
	sheets_text = |archive|
		Documents.sheets(archive).map_ok(
			|read_sheets| {
				texts = read_sheets.map(
					|sheet|
						match sheet.cells {
							Ok(cells) => "## Sheet ${sheet.name}\n${Documents.cells_text(cells)}"
							Err(why) => "## Sheet ${sheet.name}\n(it can't be read: ${why})"
						},
				)
				Str.join_with(texts, "\n\n")
			},
		)

	## A ZIP archive's files listed, folders and macOS's `__MACOSX/` and
	## `.DS_Store` left out, then the text of each that liton reads as text
	## (`read`) under a line naming it, until the text reaches `text_limit`.
	## An image, a PDF, an archive within it, a file that can't be read or
	## one past the limit is listed alone, saying so, and not unpacked.
	archive_text : List(U8) -> Try(Str, Str)
	archive_text = |archive|
		Zip.listed(archive).map_ok(
			|listed| {
				files = listed.drop_if(|entry| entry.name.ends_with("/") or entry.name.starts_with("__MACOSX/") or entry.name == ".DS_Store" or entry.name.ends_with("/.DS_Store"))
				folded = files.fold(
					{ lines: [], texts: [], length: 0 },
					|so_far, entry| {
						not_unpacked = |why| { ..so_far, lines: so_far.lines.append("- ${entry.name} (${why}, not unpacked)") }
						lowered = entry.name.with_ascii_lowercased()
						if (so_far.length >= Documents.text_limit) not_unpacked("past the text limit") else
							match Documents.kind_of(entry.name, "") {
								Zip => not_unpacked("an archive")
								Pdf => not_unpacked("a PDF")
								_ if [".png", ".jpg", ".jpeg", ".gif", ".webp"].any(|extension| lowered.ends_with(extension)) => not_unpacked("an image")
								_ =>
									match Zip.unpacked(archive, entry).map_ok(|bytes| Documents.read({ name: entry.name, mime_type: "", bytes })) {
										Ok(Text(text)) => { lines: so_far.lines.append("- ${entry.name}"), texts: so_far.texts.append("==> ${entry.name} <==\n${text}"), length: so_far.length + text.count_utf8_bytes() }
										_ => not_unpacked("can't be read")
									}
							}
					},
				)
				Str.join_with(["Files:\n${Str.join_with(folded.lines, "\n")}"].concat(folded.texts), "\n\n")
			},
		)

	## A spreadsheet's sheets in its order, each by its name with its
	## cells (`sheet_cells`), or why they can't be read.
	sheets : List(U8) -> Try(List({ name : Str, cells : Try(Cells, Str) }), Str)
	sheets = |archive|
		match (Documents.xml_part(archive, "xl/workbook.xml"), Documents.xml_part(archive, "xl/_rels/workbook.xml.rels")) {
			(Ok(workbook), Ok(relations)) => {
				shared = Documents.shared_strings(Documents.xml_part(archive, "xl/sharedStrings.xml") ?? [])
				relation_targets = relations.keep_oks(
					|token|
						match token {
							Open({ name: "Relationship", attributes, .. }) => Ok((Documents.attribute(attributes, "Id"), Documents.attribute(attributes, "Target")))
							_ => Err(NotRelationship)
						},
				)
				named = workbook.keep_oks(
					|token|
						match token {
							Open({ name: "sheet", attributes, .. }) => Ok((Documents.attribute(attributes, "name"), Documents.attribute(attributes, "r:id")))
							_ => Err(NotSheet)
						},
				)
				Ok(
					named.map(
						|(sheet_name, relation)| {
							target = relation_targets.find_first(|(id, _)| id == relation).map_ok(|(_, found)| found) ?? ""
							path = if (target.starts_with("/")) target.drop_prefix("/") else "xl/${target}"
							{ name: sheet_name, cells: Documents.xml_part(archive, path).map_ok(|tokens| Documents.sheet_cells(tokens, shared)) }
						},
					),
				)
			}
			(Err(why), _) | (_, Err(why)) => Err(why)
		}

	## A spreadsheet's shared strings, each the text of its runs.
	shared_strings : List(Token) -> List(Str)
	shared_strings = |tokens| {
		folded = tokens.fold(
			{ strings: [], current: "", in_text: Bool.False },
			|so_far, token|
				match token {
					Open({ name: "si", closed: Bool.False, .. }) => { ..so_far, current: "" }
					Close("si") => { ..so_far, strings: so_far.strings.append(so_far.current) }
					Open({ name: "t", closed: Bool.False, .. }) => { ..so_far, in_text: Bool.True }
					Close("t") => { ..so_far, in_text: Bool.False }
					Text(text) if so_far.in_text => { ..so_far, current: "${so_far.current}${text}" }
					_ => so_far
				},
		)
		folded.strings
	}

	## A sheet's values in rows from its first, each value at its column,
	## and the formulas it holds, as `D5: =SUM(D2:D4)`.
	Cells : { rows : List(List(Str)), formulas : List(Str) }

	## A sheet's cells (`Cells`).
	sheet_cells : List(Token), List(Str) -> Cells
	sheet_cells = |tokens, shared| {
		folded = tokens.fold(
			{ cells: [], formulas: [], reference: "", kind: "", value: "", formula: "", reading: None },
			|so_far, token|
				match token {
					Open({ name: "c", attributes, closed }) => {
						started = { ..so_far, reference: Documents.attribute(attributes, "r"), kind: Documents.attribute(attributes, "t"), value: "", formula: "" }
						if (closed) so_far else started
					}
					Open({ name: "v", closed: Bool.False, .. }) => { ..so_far, reading: Value }
					Open({ name: "f", closed: Bool.False, .. }) => { ..so_far, reading: Formula }
					Open({ name: "t", closed: Bool.False, .. }) => { ..so_far, reading: Value }
					Close("v") | Close("f") | Close("t") => { ..so_far, reading: None }
					Text(text) if so_far.reading == Value => { ..so_far, value: "${so_far.value}${text}" }
					Text(text) if so_far.reading == Formula => { ..so_far, formula: "${so_far.formula}${text}" }
					Close("c") => {
						value =
							match so_far.kind {
								"s" => shared.get(Documents.number(so_far.value, 10)) ?? ""
								"b" => if (so_far.value == "1") "TRUE" else "FALSE"
								_ => so_far.value
							}
						{ row, column } = Documents.cell_at(so_far.reference)
						{ ..so_far, cells: so_far.cells.append({ row, column, value }), formulas: if (so_far.formula == "") so_far.formulas else so_far.formulas.append("${so_far.reference}: =${so_far.formula}") }
					}
					_ => so_far
				},
		)
		last_row = folded.cells.fold(0, |most, cell| if (cell.row > most) cell.row else most)
		last_column = folded.cells.fold(0, |most, cell| if (cell.column > most) cell.column else most)
		rows = List.repeat("", last_row).map_with_index(
			|_, row| {
				in_row = folded.cells.keep_if(|cell| cell.row == row + 1)
				List.repeat("", last_column).map_with_index(|_, column| in_row.find_first(|cell| cell.column == column + 1).map_ok(|cell| cell.value) ?? "")
			},
		)
		{ rows, formulas: folded.formulas }
	}

	## A sheet's cells as CSV rows, then the formulas it holds.
	cells_text : Cells -> Str
	cells_text = |{ rows, formulas }| {
		listed = if (formulas.is_empty()) "" else "\n\nFormulas:\n${Str.join_with(formulas, "\n")}"
		"${Str.join_with(rows.map(|row| Str.join_with(row.map(Documents.csv_value), ",")), "\n")}${listed}"
	}

	## The row and column, each from 1, of a cell's reference such as `B12`.
	cell_at : Str -> { row : U64, column : U64 }
	cell_at = |reference| {
		bytes = reference.to_utf8()
		letters = bytes.take_first(bytes.find_first_index(|byte| byte >= '0' and byte <= '9') ?? bytes.len())
		column = letters.fold(0, |so_far, letter| so_far * 26 + (letter.to_u64() - 'A'.to_u64() + 1))
		{ row: Documents.number(Str.from_utf8_lossy(bytes.drop_first(letters.len())), 10), column }
	}

	## A value as a CSV field: quoted when it holds a comma, a quote or a
	## line break.
	csv_value : Str -> Str
	csv_value = |value|
		if value.contains(",") or value.contains("\"") or value.contains("\n") {
			"\"${value.replace_each("\"", "\"\"")}\""
		} else {
			value
		}
}

expect Documents.parsed("<?xml version=\"1.0\"?><w:p a=\"1\"><w:t>A &amp; B&#233;</w:t><w:br/></w:p>".to_utf8()) == [Open({ name: "p", attributes: " a=\"1\"", closed: Bool.False }), Open({ name: "t", attributes: "", closed: Bool.False }), Text("A & Bé"), Close("t"), Open({ name: "br", attributes: "", closed: Bool.True }), Close("p")]
expect Documents.attribute(" r=\"B2\" t=\"s\"", "t") == "s" and Documents.attribute(" ref=\"x\"", "r") == "" and Documents.unescaped("a &x b &lt;&#x41;") == "a &x b <A"
expect Documents.cell_at("AB12") == { row: 12, column: 28 } and Documents.csv_value("a,\"b\"") == "\"a,\"\"b\"\"\""

# A spreadsheet, as Excel writes its parts, with a shared string and a formula.
expect {
	workbook = "<workbook><sheets><sheet name=\"Prices\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>"
	relations = "<Relationships><Relationship Id=\"rId1\" Target=\"worksheets/sheet1.xml\" Type=\"x\"/></Relationships>"
	strings = "<sst><si><t>Item</t></si><si><r><t>Pri</t></r><r><t>ce</t></r></si><si><t>Bolt, M6</t></si></sst>"
	sheet = "<worksheet><sheetData><row r=\"1\"><c r=\"A1\" t=\"s\"><v>0</v></c><c r=\"B1\" t=\"s\"><v>1</v></c></row><row r=\"2\"><c r=\"A2\" t=\"s\"><v>2</v></c><c r=\"B2\"><v>0.25</v></c></row><row r=\"4\"><c r=\"B4\"><f>SUM(B2:B3)</f><v>0.25</v></c></row></sheetData></worksheet>"
	archive = Zip.zipped([{ name: "xl/workbook.xml", bytes: workbook.to_utf8() }, { name: "xl/_rels/workbook.xml.rels", bytes: relations.to_utf8() }, { name: "xl/sharedStrings.xml", bytes: strings.to_utf8() }, { name: "xl/worksheets/sheet1.xml", bytes: sheet.to_utf8() }])
	shown =
		match Documents.preview({ name: "prices.xlsx", mime_type: "", bytes: archive }) {
			Page(html) => html.split_on("</style>").last() ?? ""
			_ => ""
		}
	Documents.read({ name: "prices.xlsx", mime_type: "", bytes: archive }) == Text("## Sheet Prices\nItem,Price\n\"Bolt, M6\",0.25\n,\n,0.25\n\nFormulas:\nB4: =SUM(B2:B3)")
		and shown == "<table><caption>Prices</caption><tr><th>Item</th><th>Price</th></tr><tr><td>Bolt, M6</td><td>0.25</td></tr><tr><td></td><td></td></tr><tr><td></td><td>0.25</td></tr></table>"
}

# A PDF or an image shows as itself; text, escaped; what liton can't read, not at all.
expect {
	page = |name, text| Documents.preview({ name, mime_type: "", bytes: text.to_utf8() })
	page("quote.pdf", "%PDF") == Itself
		and Documents.preview({ name: "shot.png", mime_type: "image/png", bytes: [] }) == Itself
		and (
			match page("notes.md", "<b>&") {
				Page(html) => html.ends_with("<pre>&lt;b&gt;&amp;</pre>") and html.contains("<title>notes.md</title>")
				_ => Bool.False
			}
		)
		and page("a.xlsx", "x") == Unpreviewable("a.xlsx can't be read: it isn't a ZIP archive")
		and Documents.preview({ name: "x.bin", mime_type: "", bytes: [0xff] }) == Unpreviewable("liton reads text, PDF, Word (.docx), Excel (.xlsx) and PowerPoint (.pptx) files, ZIP archives and images, and x.bin is none of these")
}

# A Word document's heading, list item, paragraph and table.
expect {
	document = "<w:document><w:body><w:p><w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr><w:r><w:t>Quote</w:t></w:r></w:p><w:p><w:pPr><w:numPr/></w:pPr><w:r><w:t xml:space=\"preserve\">Two </w:t></w:r><w:r><w:t>bolts</w:t></w:r></w:p><w:tbl><w:tr><w:tc><w:p><w:r><w:t>Item</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>Price</w:t></w:r></w:p></w:tc></w:tr></w:tbl><w:p><w:r><w:t>Thanks</w:t></w:r></w:p></w:body></w:document>"
	Documents.read({ name: "quote.docx", mime_type: "", bytes: Zip.zipped([{ name: "word/document.xml", bytes: document.to_utf8() }]) }) == Text("# Quote\n- Two bolts\n| Item | Price |\nThanks\n")
}

expect {
	slide = |text| "<p:sld><a:p><a:r><a:t>${text}</a:t></a:r></a:p></p:sld>".to_utf8()
	archive = Zip.zipped([{ name: "ppt/slides/slide10.xml", bytes: slide("Ten") }, { name: "ppt/slides/slide2.xml", bytes: slide("Two") }])
	Documents.read({ name: "deck.pptx", mime_type: "", bytes: archive }) == Text("## Slide 1\nTwo\n\n## Slide 2\nTen")
}

expect Documents.read({ name: "a.pdf", mime_type: "application/pdf", bytes: [] }) == Pdf and Documents.read({ name: "notes.md", mime_type: "text/markdown", bytes: "# Hi".to_utf8() }) == Text("# Hi")
expect Documents.read({ name: "x.bin", mime_type: "", bytes: [0xff, 0xfe] }) == Unreadable("liton reads text, PDF, Word (.docx), Excel (.xlsx) and PowerPoint (.pptx) files, ZIP archives and images, and x.bin is none of these")
expect Documents.read({ name: "a.xlsx", mime_type: "", bytes: [1, 2] }) == Unreadable("a.xlsx can't be read: it isn't a ZIP archive")

# An archive's files listed, those read as text unpacked under their names and the rest not, its folders and macOS's own files left out.
expect {
	deck = Zip.zipped([{ name: "ppt/slides/slide1.xml", bytes: "<p:sld><a:p><a:r><a:t>Hi</a:t></a:r></a:p></p:sld>".to_utf8() }])
	archive = Zip.zipped([{ name: "notes/", bytes: [] }, { name: "notes/readme.md", bytes: "# Read me".to_utf8() }, { name: "__MACOSX/notes/._readme.md", bytes: [0] }, { name: "notes/.DS_Store", bytes: [0] }, { name: "deck.pptx", bytes: deck }, { name: "logo.png", bytes: [0x89, 0x50] }, { name: "brief.pdf", bytes: "%PDF".to_utf8() }, { name: "old.zip", bytes: [] }, { name: "x.bin", bytes: [0xff] }])
	Documents.read({ name: "files", mime_type: "application/zip", bytes: archive }) == Text("Files:\n- notes/readme.md\n- deck.pptx\n- logo.png (an image, not unpacked)\n- brief.pdf (a PDF, not unpacked)\n- old.zip (an archive, not unpacked)\n- x.bin (can't be read, not unpacked)\n\n==> notes/readme.md <==\n# Read me\n\n==> deck.pptx <==\n## Slide 1\nHi")
}

# An archive's text stops unpacking at the text limit, and is cut there; a file that isn't an archive can't be read.
expect {
	long = Str.repeat("a", Documents.text_limit)
	archive = Zip.zipped([{ name: "a.txt", bytes: long.to_utf8() }, { name: "b.txt", bytes: "b".to_utf8() }])
	Documents.read({ name: "texts.zip", mime_type: "", bytes: archive }) == Text(Documents.cut("Files:\n- a.txt\n- b.txt (past the text limit, not unpacked)\n\n==> a.txt <==\n${long}"))
		and Documents.read({ name: "a.zip", mime_type: "", bytes: [1, 2] }) == Unreadable("a.zip can't be read: it isn't a ZIP archive")
}

# A chat message's spreadsheet or archive goes as its text, named for it, a PDF as itself; another file, or one unread, is refused.
expect {
	sheet = "<worksheet><sheetData><row r=\"1\"><c r=\"A1\"><v>4</v></c><c r=\"B1\"><f>A1*2</f><v>8</v></c></row></sheetData></worksheet>"
	archive = Zip.zipped([{ name: "xl/workbook.xml", bytes: "<workbook><sheets><sheet name=\"Prices\" r:id=\"rId1\"/></sheets></workbook>".to_utf8() }, { name: "xl/_rels/workbook.xml.rels", bytes: "<Relationships><Relationship Id=\"rId1\" Target=\"worksheets/sheet1.xml\"/></Relationships>".to_utf8() }, { name: "xl/worksheets/sheet1.xml", bytes: sheet.to_utf8() }])
	file = |name, bytes| File({ name, mime_type: "", data: Base64.encoded(bytes) })
	Documents.for_chat(file("prices.xlsx", archive)) == Ok(Text({ name: "prices.xlsx", text: "## Sheet Prices\n4,8\n\nFormulas:\nB1: =A1*2" }))
		and Documents.for_chat(file("files.zip", Zip.zipped([{ name: "notes.md", bytes: "# Notes".to_utf8() }]))) == Ok(Text({ name: "files.zip", text: "Files:\n- notes.md\n\n==> notes.md <==\n# Notes" }))
		and Documents.for_chat(file("brief.pdf", "%PDF-1.4".to_utf8())) == Ok(File({ name: "brief.pdf", mime_type: "application/pdf", data: Base64.encoded("%PDF-1.4".to_utf8()) }))
		and Documents.for_chat(file("setup.exe", [0x4d, 0x5a])) == Err("a chat message takes images, text files, PDFs, Word (.docx), Excel (.xlsx) and PowerPoint (.pptx) files and ZIP archives, and setup.exe is none of these")
		and Documents.for_chat(file("a.docx", [1, 2])) == Err("a.docx can't be read: it isn't a ZIP archive")
		and Documents.for_chat(File({ name: "b.pdf", mime_type: "application/pdf", data: "not base64!" })) == Err("b.pdf isn't base64")
		and Documents.for_chat(Text({ name: "notes.md", text: "# Notes" })) == Ok(Text({ name: "notes.md", text: "# Notes" }))
}
