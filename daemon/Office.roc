import Documents
import Zip

## Files a room agent makes to attach to its reply (`McpFace`'s
## `attach_file`), as it runs no commands: Markdown, text and CSV as
## written, and a Word document, a PDF or a spreadsheet the daemon writes
## from Markdown or from rows. US Letter pages, a document's first table
## row and a spreadsheet's first row bold, as headers.
Office := [].{

	## What the agent gives to make a file: its Markdown or text, and a
	## spreadsheet's sheets, each by its name, its rows of cells.
	Asked : { name : Str, content : Str, sheets : List({ name : Str, rows : List(List(Str)) }) }

	## The file `asked` makes, by its name's extension: its type and bytes,
	## or why it can't be made.
	made : Asked -> Try({ mime_type : Str, bytes : List(U8) }, Str)
	made = |{ name, content, sheets }| {
		lowered = name.with_ascii_lowercased()
		needs_content = |made_of|
			if (content.trim() == "") Err("${name} is made of `content`, in Markdown or text, which is empty") else Ok(made_of)
		if lowered.ends_with(".md") {
			needs_content({ mime_type: "text/markdown; charset=utf-8", bytes: content.to_utf8() })
		} else if lowered.ends_with(".txt") {
			needs_content({ mime_type: "text/plain; charset=utf-8", bytes: content.to_utf8() })
		} else if lowered.ends_with(".csv") {
			rows = sheets.first().map_ok(|sheet| sheet.rows) ?? []
			if (content.trim() == "" and !rows.is_empty()) Ok({ mime_type: "text/csv; charset=utf-8", bytes: Office.csv(rows).to_utf8() }) else needs_content({ mime_type: "text/csv; charset=utf-8", bytes: content.to_utf8() })
		} else if lowered.ends_with(".docx") {
			needs_content({ mime_type: "application/vnd.openxmlformats-officedocument.wordprocessingml.document", bytes: Office.docx(Office.markdown_blocks(content)) })
		} else if lowered.ends_with(".pdf") {
			needs_content({ mime_type: "application/pdf", bytes: Office.pdf(Office.markdown_blocks(content)) })
		} else if lowered.ends_with(".xlsx") {
			if (sheets.is_empty()) Err("${name} is made of `sheets`, each a name and rows of cells, which are missing") else Ok({ mime_type: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", bytes: Office.xlsx(sheets) })
		} else {
			Err("attach_file makes .md, .txt, .csv, .docx, .pdf and .xlsx files, and ${name} is none of these")
		}
	}

	## Rows as CSV, each value quoted where it needs to be.
	csv : List(List(Str)) -> Str
	csv = |rows| Str.join_with(rows.map(|row| Str.join_with(row.map(Documents.csv_value), ",")), "\n").concat("\n")

	## A run of text, bold or italic or neither.
	Span : { text : Str, bold : Bool, italic : Bool }

	## A block of Markdown: a heading of a level from 1, a paragraph, an
	## item of a bulleted or of a numbered list, a table's rows of cells, or
	## a horizontal rule.
	Block : [Heading({ level : U64, spans : List(Span) }), Paragraph(List(Span)), Bullet(List(Span)), Numbered({ number : Str, spans : List(Span) }), Table(List(List(Str))), Rule]

	## The blocks of Markdown, as far as a document needs them.
	markdown_blocks : Str -> List(Block)
	markdown_blocks = |markdown| {
		flushed = |state| {
			with_paragraph = if (state.paragraph.is_empty()) state.blocks else state.blocks.append(Paragraph(Office.inline_spans(Str.join_with(state.paragraph, " "))))
			{ blocks: if (state.table.is_empty()) with_paragraph else with_paragraph.append(Table(state.table)), paragraph: [], table: [] }
		}
		last = markdown.replace_each("\r\n", "\n").split_on("\n").fold(
			{ blocks: [], paragraph: [], table: [] },
			|state, line| {
				trimmed = line.trim()
				hashes = trimmed.to_utf8().find_first_index(|byte| byte != '#') ?? 0
				numbered = trimmed.split_first(". ")
				if trimmed == "" {
					flushed(state)
				} else if trimmed.starts_with("|") {
					cells = trimmed.drop_prefix("|").drop_suffix("|").split_on("|").map(Str.trim)
					separator = cells.all(|cell| cell != "" and cell.to_utf8().all(|byte| byte == '-' or byte == ':' or byte == ' '))
					if (separator) state else { ..state, blocks: (flushed({ ..state, table: [] })).blocks, table: state.table.append(cells) }
				} else {
					done = flushed(state)
					if hashes >= 1 and hashes <= 6 and trimmed.to_utf8().get(hashes) == Ok(' ') {
						{ ..done, blocks: done.blocks.append(Heading({ level: hashes, spans: Office.inline_spans(Str.from_utf8_lossy(trimmed.to_utf8().drop_first(hashes + 1))) })) }
					} else if ["---", "***", "___"].contains(trimmed) {
						{ ..done, blocks: done.blocks.append(Rule) }
					} else if trimmed.starts_with("- ") or trimmed.starts_with("* ") or trimmed.starts_with("+ ") {
						{ ..done, blocks: done.blocks.append(Bullet(Office.inline_spans(Str.from_utf8_lossy(trimmed.to_utf8().drop_first(2))))) }
					} else {
						match numbered {
							Ok({ before, after }) if before != "" and before.to_utf8().all(|byte| byte >= '0' and byte <= '9') => { ..done, blocks: done.blocks.append(Numbered({ number: before, spans: Office.inline_spans(after) })) }
							_ => { ..state, blocks: (flushed({ ..state, paragraph: [] })).blocks, paragraph: state.paragraph.append(trimmed) }
						}
					}
				}
			},
		)
		flushed(last).blocks
	}

	## Markdown's inline text as runs: `**bold**` and `*italic*`, code's
	## backticks dropped.
	inline_spans : Str -> List(Span)
	inline_spans = |text|
		text.replace_each("`", "").split_on("**").map_with_index(|part, outer| part.split_on("*").map_with_index(|piece, inner| { text: piece, bold: outer % 2 == 1, italic: inner % 2 == 1 })).join().drop_if(|span| span.text == "")

	## Text as XML writes it.
	escaped : Str -> Str
	escaped = |text| text.replace_each("&", "&amp;").replace_each("<", "&lt;").replace_each(">", "&gt;").replace_each("\"", "&quot;")

	## A Word document of `blocks`.
	docx : List(Block) -> List(U8)
	docx = |blocks| {
		run = |span, bold| {
			marks = Str.join_with([if (span.bold or bold) "<w:b/>" else "", if (span.italic) "<w:i/>" else ""], "")
			"<w:r>${if (marks == "") "" else "<w:rPr>${marks}</w:rPr>"}<w:t xml:space=\"preserve\">${Office.escaped(span.text)}</w:t></w:r>"
		}
		paragraph = |properties, spans| "<w:p>${if (properties == "") "" else "<w:pPr>${properties}</w:pPr>"}${Str.join_with(spans.map(|span| run(span, Bool.False)), "")}</w:p>"
		listed = "<w:ind w:left=\"720\" w:hanging=\"360\"/>"
		border = |side| "<w:${side} w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"808080\"/>"
		body = blocks.map(
			|block|
				match block {
					Heading({ level, spans }) => paragraph("<w:pStyle w:val=\"Heading${(if (level > 3) 3 else level).to_str()}\"/>", spans)
					Paragraph(spans) => paragraph("", spans)
					Bullet(spans) => paragraph(listed, [{ text: "•\t", bold: Bool.False, italic: Bool.False }].concat(spans))
					Numbered({ number, spans }) => paragraph(listed, [{ text: "${number}.\t", bold: Bool.False, italic: Bool.False }].concat(spans))
					Rule => paragraph("<w:pBdr>${border("bottom")}</w:pBdr>", [])
					Table(rows) => {
						columns = rows.fold(1, |most, row| if (row.len() > most) row.len() else most)
						shown = rows.map_with_index(
							|row, index| {
								cells = row.concat(List.repeat("", columns - row.len())).map(|cell| "<w:tc><w:p>${Str.join_with(Office.inline_spans(cell).map(|span| run(span, index == 0)), "")}</w:p></w:tc>")
								"<w:tr>${Str.join_with(cells, "")}</w:tr>"
							},
						)
						grid = Str.join_with(List.repeat("<w:gridCol w:w=\"${(9360 // columns).to_str()}\"/>", columns), "")
						"<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders>${Str.join_with(["top", "left", "bottom", "right", "insideH", "insideV"].map(border), "")}</w:tblBorders><w:tblCellMar><w:left w:w=\"80\" w:type=\"dxa\"/><w:right w:w=\"80\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr><w:tblGrid>${grid}</w:tblGrid>${Str.join_with(shown, "")}</w:tbl><w:p/>"
					}
				},
		)
		document = "${Office.declaration}<w:document xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:body>${Str.join_with(body, "")}<w:sectPr><w:pgSz w:w=\"12240\" w:h=\"15840\"/><w:pgMar w:top=\"1440\" w:right=\"1440\" w:bottom=\"1440\" w:left=\"1440\" w:header=\"720\" w:footer=\"720\" w:gutter=\"0\"/></w:sectPr></w:body></w:document>"
		heading = |level, half_points| "<w:style w:type=\"paragraph\" w:styleId=\"Heading${level}\"><w:name w:val=\"heading ${level}\"/><w:basedOn w:val=\"Normal\"/><w:next w:val=\"Normal\"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before=\"240\" w:after=\"80\"/><w:outlineLvl w:val=\"${(Documents.number(level, 10) - 1).to_str()}\"/></w:pPr><w:rPr><w:b/><w:sz w:val=\"${half_points}\"/></w:rPr></w:style>"
		styles = "${Office.declaration}<w:styles xmlns:w=\"http://schemas.openxmlformats.org/wordprocessingml/2006/main\"><w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii=\"Calibri\" w:hAnsi=\"Calibri\" w:cs=\"Calibri\"/><w:sz w:val=\"22\"/></w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after=\"120\" w:line=\"264\" w:lineRule=\"auto\"/></w:pPr></w:pPrDefault></w:docDefaults><w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/><w:qFormat/></w:style>${heading("1", "32")}${heading("2", "26")}${heading("3", "24")}</w:styles>"
		Zip.zipped([
			{ name: "[Content_Types].xml", bytes: "${Office.declaration}<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/><Override PartName=\"/word/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml\"/></Types>".to_utf8() },
			{ name: "_rels/.rels", bytes: Office.relations([("officeDocument", "word/document.xml")]).to_utf8() },
			{ name: "word/_rels/document.xml.rels", bytes: Office.relations([("styles", "styles.xml")]).to_utf8() },
			{ name: "word/document.xml", bytes: document.to_utf8() },
			{ name: "word/styles.xml", bytes: styles.to_utf8() },
		])
	}

	## An XML part's declaration.
	declaration : Str
	declaration = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"

	## A package's relationships, each of a type of officeDocument's to a
	## target, by ids rId1 on.
	relations : List((Str, Str)) -> Str
	relations = |related| {
		listed = related.map_with_index(|(kind, target), index| "<Relationship Id=\"rId${(index + 1).to_str()}\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/${kind}\" Target=\"${target}\"/>")
		"${Office.declaration}<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">${Str.join_with(listed, "")}</Relationships>"
	}

	## A spreadsheet of `sheets`: a cell that reads as a number is one, one
	## starting with `=` a formula Excel works out on opening, and any other
	## text; each sheet's first row bold.
	xlsx : List({ name : Str, rows : List(List(Str)) }) -> List(U8)
	xlsx = |sheets| {
		count = sheets.len()
		named = sheets.map_with_index(|sheet, index| { ..sheet, name: Office.sheet_name(sheet.name, index) })
		cell = |value, column, row| {
			reference = "${Office.column_letters(column)}${(row + 1).to_str()}"
			style = if (row == 0) " s=\"1\"" else ""
			if value.starts_with("=") and value.count_utf8_bytes() > 1 {
				"<c r=\"${reference}\"${style}><f>${Office.escaped(value.drop_prefix("="))}</f></c>"
			} else if Office.is_number(value) {
				"<c r=\"${reference}\"${style}><v>${value}</v></c>"
			} else if value == "" {
				""
			} else {
				"<c r=\"${reference}\"${style} t=\"inlineStr\"><is><t xml:space=\"preserve\">${Office.escaped(value)}</t></is></c>"
			}
		}
		worksheet = |rows| {
			shown = rows.map_with_index(|row, index| "<row r=\"${(index + 1).to_str()}\">${Str.join_with(row.map_with_index(|value, column| cell(value, column, index)), "")}</row>")
			"${Office.declaration}<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData>${Str.join_with(shown, "")}</sheetData></worksheet>"
		}
		numbered = |index| (index + 1).to_str()
		workbook = "${Office.declaration}<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><sheets>${Str.join_with(named.map_with_index(|sheet, index| "<sheet name=\"${Office.escaped(sheet.name)}\" sheetId=\"${numbered(index)}\" r:id=\"rId${numbered(index)}\"/>"), "")}</sheets><calcPr calcId=\"0\" fullCalcOnLoad=\"1\"/></workbook>"
		styles = "${Office.declaration}<styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><fonts count=\"2\"><font><sz val=\"11\"/><name val=\"Calibri\"/></font><font><b/><sz val=\"11\"/><name val=\"Calibri\"/></font></fonts><fills count=\"2\"><fill><patternFill patternType=\"none\"/></fill><fill><patternFill patternType=\"gray125\"/></fill></fills><borders count=\"1\"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs><cellXfs count=\"2\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\" xfId=\"0\"/><xf numFmtId=\"0\" fontId=\"1\" fillId=\"0\" borderId=\"0\" xfId=\"0\" applyFont=\"1\"/></cellXfs><cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles></styleSheet>"
		types = Str.join_with(named.map_with_index(|_, index| "<Override PartName=\"/xl/worksheets/sheet${numbered(index)}.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"), "")
		if (count == 0) [] else Zip.zipped(
			[
				{ name: "[Content_Types].xml", bytes: "${Office.declaration}<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/>${types}</Types>".to_utf8() },
				{ name: "_rels/.rels", bytes: Office.relations([("officeDocument", "xl/workbook.xml")]).to_utf8() },
				{ name: "xl/workbook.xml", bytes: workbook.to_utf8() },
				{ name: "xl/_rels/workbook.xml.rels", bytes: Office.relations(named.map_with_index(|_, index| ("worksheet", "worksheets/sheet${numbered(index)}.xml")).append(("styles", "styles.xml"))).to_utf8() },
				{ name: "xl/styles.xml", bytes: styles.to_utf8() },
			].concat(named.map_with_index(|sheet, index| { name: "xl/worksheets/sheet${numbered(index)}.xml", bytes: worksheet(sheet.rows).to_utf8() })),
		)
	}

	## A sheet's name as Excel takes it: without the characters it forbids,
	## at most 31 long, or `Sheet <n>` for none.
	sheet_name : Str, U64 -> Str
	sheet_name = |name, index| {
		kept = Str.from_utf8_lossy(name.to_utf8().drop_if(|byte| ['[', ']', ':', '*', '?', '/', '\\'].contains(byte)).take_first(31)).trim()
		if (kept == "") "Sheet ${(index + 1).to_str()}" else kept
	}

	## A column's letters, from 0 for A.
	column_letters : U64 -> Str
	column_letters = |column| {
		letter = Str.from_utf8_lossy(['A' + (column % 26).to_u8_wrap()])
		if (column < 26) letter else "${Office.column_letters(column // 26 - 1)}${letter}"
	}

	## Whether a cell's text is a number as a spreadsheet keeps it, as
	## `-12.5`: no leading zero, as an item's code may have, nor grouping.
	is_number : Str -> Bool
	is_number = |text| {
		digits = text.drop_prefix("-").to_utf8()
		parts = Str.from_utf8_lossy(digits).split_on(".")
		whole = parts.first() ?? ""
		all_digits = |part| part != "" and part.to_utf8().all(|byte| byte >= '0' and byte <= '9')
		parts.len() <= 2 and all_digits(whole) and (whole == "0" or !whole.starts_with("0")) and (parts.len() == 1 or all_digits(parts.get(1) ?? ""))
	}

	## Helvetica's widths, and Helvetica Bold's, in thousandths of the font's
	## size, of the characters 32 to 126.
	regular_widths : List(U64)
	regular_widths = [278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667, 611, 778, 722, 278, 500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469, 556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500, 278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584]

	bold_widths : List(U64)
	bold_widths = [278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556, 556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611, 975, 722, 722, 722, 722, 667, 611, 778, 722, 278, 556, 722, 611, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584, 556, 333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889, 611, 611, 611, 611, 389, 556, 333, 611, 556, 778, 556, 556, 500, 389, 280, 389, 584]

	## The width of `text`, in WinAnsi bytes, in thousandths of a point at
	## `size` points, bold or not.
	width : List(U8), Bool, U64 -> U64
	width = |text, bold, size| {
		widths = if (bold) Office.bold_widths else Office.regular_widths
		text.fold(0, |total, byte| total + (if (byte >= 32 and byte <= 126) widths.get((byte - 32).to_u64()) ?? 556 else 556) * size)
	}

	## UTF-8 text in WinAnsi, the standard fonts' encoding: Latin-1, the
	## typographic quotes, dashes, the bullet, the euro and the ellipsis,
	## and `?` for any other character.
	win_ansi : Str -> List(U8)
	win_ansi = |text| {
		bytes = text.to_utf8()
		var $out = []
		var $at = 0
		while $at < bytes.len() {
			lead = (bytes.get($at) ?? 0).to_u64()
			length = if (lead < 0x80) 1 else if (lead < 0xE0) 2 else if (lead < 0xF0) 3 else 4
			continuation = |index| (bytes.get($at + index) ?? 0).to_u64() % 64
			point = if (length == 1) lead else if (length == 2) lead % 32 * 64 + continuation(1) else if (length == 3) lead % 16 * 4096 + continuation(1) * 64 + continuation(2) else 0x10000
			mapped = [(0x20AC, 0x80), (0x201A, 0x82), (0x201E, 0x84), (0x2026, 0x85), (0x2020, 0x86), (0x2021, 0x87), (0x2030, 0x89), (0x2018, 0x91), (0x2019, 0x92), (0x201C, 0x93), (0x201D, 0x94), (0x2022, 0x95), (0x2013, 0x96), (0x2014, 0x97), (0x2122, 0x99)].find_first(|(from, _)| from == point)
			byte =
				match mapped {
					Ok((_, to)) => to
					Err(_) => if (point < 0x80 or (point >= 0xA0 and point < 0x100)) point else '?'.to_u64()
				}
			$out = $out.append(byte.to_u8_wrap())
			$at = $at + length
		}
		$out
	}

	## Something a page of a PDF shows: text at a point, in a font of a
	## size, or a rectangle's outline, in points from its bottom left.
	Drawn : [Text({ x : U64, y : U64, bold : Bool, italic : Bool, size : U64, text : List(U8) }), Box({ x : U64, y : U64, width : U64, height : U64 })]

	## The pages of a PDF laid out so far: those done, what the one being
	## laid out shows, and how far down it is, in points from its bottom.
	Flow : { pages : List(List(Drawn)), page : List(Drawn), y : U64 }

	## A line of text laid out: its pieces, each at its offset in points.
	Laid : List({ offset : U64, bold : Bool, italic : Bool, text : List(U8) })

	## Runs laid out in lines at most `wide` points wide at `size` points,
	## each word kept whole.
	wrapped : List(Span), U64, U64 -> List(Laid)
	wrapped = |spans, size, wide| {
		# Words, each of the pieces of the runs it is made of, as a word
		# whose end is bold is one word with its piece that isn't.
		words = spans.fold(
			{ words: [], joined: Bool.False },
			|so_far, span| {
				pieces = span.text.split_on(" ").map(|word| [{ bold: span.bold, italic: span.italic, text: Office.win_ansi(word) }])
				first = pieces.first() ?? []
				joined = if (so_far.joined and !span.text.starts_with(" ")) so_far.words.drop_last(1).append((so_far.words.last() ?? []).concat(first)) else so_far.words.append(first)
				{ words: joined.concat(pieces.drop_first(1)), joined: !span.text.ends_with(" ") }
			},
		).words.drop_if(|word| word.all(|piece| piece.text.is_empty()))
		space = 278 * size
		folded = words.fold(
			{ lines: [], line: [], at: 0 },
			|state, word| {
				wide_word = word.fold(0, |total, piece| total + Office.width(piece.text, piece.bold, size))
				(line, start) = if (!state.line.is_empty() and state.at + space + wide_word > wide * 1000) ([], 0) else (state.line, if (state.line.is_empty()) 0 else state.at + space)
				placed = word.fold({ pieces: [], at: start }, |so_far, piece| { pieces: so_far.pieces.append({ offset: so_far.at // 1000, bold: piece.bold, italic: piece.italic, text: piece.text }), at: so_far.at + Office.width(piece.text, piece.bold, size) })
				{ lines: if (line.is_empty() and !state.line.is_empty()) state.lines.append(state.line) else state.lines, line: line.concat(placed.pieces), at: placed.at }
			},
		)
		if (folded.line.is_empty()) folded.lines else folded.lines.append(folded.line)
	}

	## A PDF of `blocks` on US Letter pages, in Helvetica.
	pdf : List(Block) -> List(U8)
	pdf = |blocks| {
		(left, right, top, bottom) = (54.U64, 558.U64, 738.U64, 54.U64)
		content_width = right - left
		start = { pages: [], page: [], y: top }
		# Room for `height` points more, on a new page when this one is full.
		room : Flow, U64 -> Flow
		room = |state, height| if (state.y < bottom + height and !state.page.is_empty()) { pages: state.pages.append(state.page), page: [], y: top } else state
		written : Flow, List(Laid), U64, U64, U64 -> Flow
		written = |state, laid, x, size, leading|
			laid.fold(
				state,
				|so_far, line| {
					placed = room(so_far, leading)
					y = placed.y - size
					{ ..placed, page: placed.page.concat(line.map(|piece| Text({ x: x + piece.offset, y, bold: piece.bold, italic: piece.italic, size, text: piece.text }))), y: placed.y - leading }
				},
			)
		gap : Flow, U64 -> Flow
		gap = |state, points| { ..state, y: if (state.y > points) state.y - points else 0 }
		marker = |state, mark, size| Text({ x: left, y: state.y - size, bold: Bool.False, italic: Bool.False, size, text: Office.win_ansi(mark) })
		item : Flow, Str, List(Span) -> Flow
		item = |state, mark, spans| {
			laid = Office.wrapped(spans, 11, content_width - 18)
			placed = room(state, 15)
			gap(written({ ..placed, page: placed.page.append(marker(placed, mark, 11)) }, laid, left + 18, 11, 15), 3)
		}
		laid_out = blocks.fold(
			start,
			|state, block|
				match block {
					Heading({ level, spans }) => {
						size = if (level == 1) 18 else if (level == 2) 15 else 13
						gap(written(room(gap(state, 8), size * 3), Office.wrapped(spans.map(|span| { ..span, bold: Bool.True }), size, content_width), left, size, size + size // 3), 4)
					}
					Paragraph(spans) => gap(written(state, Office.wrapped(spans, 11, content_width), left, 11, 15), 6)
					Bullet(spans) => item(state, "•", spans)
					Numbered({ number, spans }) => item(state, "${number}.", spans)
					Rule => {
						placed = room(state, 12)
						{ ..placed, page: placed.page.append(Box({ x: left, y: placed.y - 6, width: content_width, height: 0 })), y: placed.y - 12 }
					}
					Table(rows) => {
						columns = rows.fold(1, |most, row| if (row.len() > most) row.len() else most)
						column_width = content_width // columns
						tabled = rows.map_with_index((|row, index| (row, index))).fold(
							state,
							|so_far, (row, index)| {
								cells = row.concat(List.repeat("", columns - row.len())).map(|cell| Office.wrapped(Office.inline_spans(cell).map(|span| if (index == 0) { ..span, bold: Bool.True } else span), 10, column_width - 8))
								height = cells.fold(1, |most, laid| if (laid.len() > most) laid.len() else most) * 13 + 6
								placed = room(so_far, height)
								drawn = cells.map_with_index(
									|laid, column| {
										x = left + column * column_width
										laid.map_with_index(|line, at| line.map(|piece| Text({ x: x + 4 + piece.offset, y: placed.y - 13 - at * 13, bold: piece.bold, italic: piece.italic, size: 10, text: piece.text }))).join().append(Box({ x, y: placed.y - height, width: column_width, height }))
									},
								)
								{ ..placed, page: placed.page.concat(drawn.join()), y: placed.y - height }
							},
						)
						gap(tabled, 8)
					}
				},
		)
		pages = laid_out.pages.append(laid_out.page)
		Office.pdf_file(pages)
	}

	## A PDF of pages of what each shows.
	pdf_file : List(List(Drawn)) -> List(U8)
	pdf_file = |pages| {
		fonts = ["Helvetica", "Helvetica-Bold", "Helvetica-Oblique", "Helvetica-BoldOblique"]
		font_of = |bold, italic| if (bold and italic) "F4" else if (bold) "F2" else if (italic) "F3" else "F1"
		string = |text| text.join_map(|byte| if (byte == '(' or byte == ')' or byte == '\\') ['\\', byte] else [byte])
		content = |drawn|
			drawn.join_map(
				|shown|
					match shown {
						Text({ x, y, bold, italic, size, text }) => "BT /${font_of(bold, italic)} ${size.to_str()} Tf ${x.to_str()} ${y.to_str()} Td (".to_utf8().concat(string(text)).concat(") Tj ET\n".to_utf8())
						Box({ x, y, width: wide, height }) => "0.5 w ${x.to_str()} ${y.to_str()} ${wide.to_str()} ${height.to_str()} re S\n".to_utf8()
					},
			)
		# Objects 1 the catalog, 2 the pages, 3 to 6 the fonts, then each page
		# and its content.
		count = pages.len()
		page_of = |index| 7 + 2 * index
		kids = Str.join_with(List.repeat(0, count).map_with_index(|_, index| "${page_of(index).to_str()} 0 R"), " ")
		resources = Str.join_with(fonts.map_with_index(|_, index| "/F${(index + 1).to_str()} ${(index + 3).to_str()} 0 R"), " ")
		objects = ["<< /Type /Catalog /Pages 2 0 R >>".to_utf8(), "<< /Type /Pages /Kids [${kids}] /Count ${count.to_str()} >>".to_utf8()]
			.concat(fonts.map(|font| "<< /Type /Font /Subtype /Type1 /BaseFont /${font} /Encoding /WinAnsiEncoding >>".to_utf8()))
			.concat(
				pages.map_with_index(
					|drawn, index| {
						stream = content(drawn)
						["<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << ${resources} >> >> /Contents ${(page_of(index) + 1).to_str()} 0 R >>".to_utf8(), "<< /Length ${stream.len().to_str()} >>\nstream\n".to_utf8().concat(stream).concat("endstream".to_utf8())]
					},
				).join(),
			)
		header = "%PDF-1.4\n%".to_utf8().concat([0xE2, 0xE3, 0xCF, 0xD3, '\n'])
		body = objects.map_with_index(|object, index| (object, index)).fold(
			{ bytes: header, offsets: [] },
			|so_far, (object, index)| { bytes: so_far.bytes.concat("${(index + 1).to_str()} 0 obj\n".to_utf8()).concat(object).concat("\nendobj\n".to_utf8()), offsets: so_far.offsets.append(so_far.bytes.len()) },
		)
		padded = |offset| {
			digits = offset.to_str()
			"${Str.repeat("0", 10 - digits.count_utf8_bytes())}${digits}"
		}
		entries = Str.join_with(body.offsets.map(|offset| "${padded(offset)} 00000 n \n"), "")
		body.bytes.concat("xref\n0 ${(objects.len() + 1).to_str()}\n0000000000 65535 f \n${entries}trailer\n<< /Size ${(objects.len() + 1).to_str()} /Root 1 0 R >>\nstartxref\n${body.bytes.len().to_str()}\n%%EOF\n".to_utf8())
	}
}

expect Office.markdown_blocks("# Quote\n\nFor **Dana**, *today*.\nThanks\n\n- One\n2. Two\n\n| Item | Price |\n|---|---:|\n| Bolt | 0.25 |\n---") == [Heading({ level: 1, spans: [{ text: "Quote", bold: Bool.False, italic: Bool.False }] }), Paragraph([{ text: "For ", bold: Bool.False, italic: Bool.False }, { text: "Dana", bold: Bool.True, italic: Bool.False }, { text: ", ", bold: Bool.False, italic: Bool.False }, { text: "today", bold: Bool.False, italic: Bool.True }, { text: ". Thanks", bold: Bool.False, italic: Bool.False }]), Bullet([{ text: "One", bold: Bool.False, italic: Bool.False }]), Numbered({ number: "2", spans: [{ text: "Two", bold: Bool.False, italic: Bool.False }] }), Table([["Item", "Price"], ["Bolt", "0.25"]]), Rule]

expect (Office.is_number("-12.5"), Office.is_number("0.25"), Office.is_number("007"), Office.is_number("1,200"), Office.is_number("")) == (Bool.True, Bool.True, Bool.False, Bool.False, Bool.False)
expect (Office.column_letters(0), Office.column_letters(25), Office.column_letters(26), Office.column_letters(701)) == ("A", "Z", "AA", "ZZ")
expect Office.win_ansi("a–€é😀") == ['a', 0x96, 0x80, 0xE9, '?']
expect Office.wrapped(Office.inline_spans("aa bb"), 10, 20).len() == 2 and Office.wrapped(Office.inline_spans("aa bb"), 10, 100).len() == 1

# A spreadsheet made reads back as the agent would read it.
expect {
	made = Office.made({ name: "Estimate.xlsx", content: "", sheets: [{ name: "Est/imate", rows: [["Item", "Qty", "Price"], ["Bolt, M6", "4", "0.25"], ["Total", "", "=B2*C2"]] }] })
	match made {
		Ok({ mime_type, bytes }) => mime_type == "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" and Documents.read({ name: "Estimate.xlsx", mime_type, bytes }) == Text("## Sheet Estimate\nItem,Qty,Price\n\"Bolt, M6\",4,0.25\nTotal,,\n\nFormulas:\nC3: =B2*C2")
		Err(_) => Bool.False
	}
}

# So does a Word document.
expect {
	made = Office.made({ name: "quote.docx", content: "# Quote\n\n- Two *bolts*\n\n| Item | Price |\n|---|---|\n| Bolt | 0.25 |", sheets: [] })
	match made {
		Ok({ mime_type, bytes }) => Documents.read({ name: "quote.docx", mime_type, bytes }) == Text("# Quote\n•\tTwo bolts\n| Item | Price |\n| Bolt | 0.25 |\n")
		Err(_) => Bool.False
	}
}

# A PDF names its pages and fonts, and its cross-reference table where each object starts.
expect {
	made = Office.made({ name: "quote.pdf", content: "# Quote (draft)\n\nTotal: **\$1.00**", sheets: [] }) ?? { mime_type: "", bytes: [] }
	text = Str.from_utf8_lossy(made.bytes)
	(objects, offset) = match text.split_last("\nstartxref\n") {
		Ok({ after, .. }) => (text.split_on(" 0 obj\n").len() - 1, Documents.number(after.split_on("\n").first() ?? "", 10))
		Err(_) => (0, 0)
	}
	made.mime_type == "application/pdf" and objects == 8 and text.contains("BT /F2 18 Tf 54 ") and text.contains(" Td (\\(draft\\)) Tj") and text.contains("/BaseFont /Helvetica-Bold") and Str.from_utf8_lossy(made.bytes.drop_first(offset).take_first(4)) == "xref"
}

expect Office.made({ name: "a.exe", content: "x", sheets: [] }) == Err("attach_file makes .md, .txt, .csv, .docx, .pdf and .xlsx files, and a.exe is none of these")
	and Office.made({ name: "a.pdf", content: " ", sheets: [] }) == Err("a.pdf is made of `content`, in Markdown or text, which is empty")
	and Office.made({ name: "rows.csv", content: "", sheets: [{ name: "", rows: [["a", "b,c"]] }] }) == Ok({ mime_type: "text/csv; charset=utf-8", bytes: "a,\"b,c\"\n".to_utf8() })

expect Office.wrapped(Office.inline_spans("for *Dana*. Ok"), 10, 200).map(|line| line.map(|piece| (piece.offset, Str.from_utf8_lossy(piece.text)))) == [[(0, "for"), (14, "Dana"), (38, "."), (43, "Ok")]]
