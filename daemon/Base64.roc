## Base64 (RFC 4648) as a browser writes a file's bytes: the standard
## alphabet, padded with `=`. The URL-safe alphabet reads too.
Base64 := [].{

	## The bytes `text` holds, or `Invalid` when it isn't base64.
	decoded : Str -> Try(List(U8), [Invalid])
	decoded = |text| {
		values = text.to_utf8().drop_if(|symbol| symbol == '=').map(Base64.value)
		count = values.len()
		if (values.contains(64) or count % 4 == 1) Err(Invalid) else {
			var $bytes = List.with_capacity(count * 3 // 4)
			var $start = 0
			while $start < count {
				left = count - $start
				group = (values.get($start) ?? 0) * 262144 + (values.get($start + 1) ?? 0) * 4096 + (values.get($start + 2) ?? 0) * 64 + (values.get($start + 3) ?? 0)
				$bytes = $bytes.append((group // 65536).to_u8_wrap())
				$bytes = if (left > 2) $bytes.append((group // 256 % 256).to_u8_wrap()) else $bytes
				$bytes = if (left > 3) $bytes.append((group % 256).to_u8_wrap()) else $bytes
				$start = $start + 4
			}
			Ok($bytes)
		}
	}

	## `bytes` in base64, padded.
	encoded : List(U8) -> Str
	encoded = |bytes| {
		alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".to_utf8()
		symbol = |six_bits| alphabet.get(six_bits.to_u64()) ?? '='
		count = bytes.len()
		var $text = List.with_capacity((count + 2) // 3 * 4)
		var $start = 0
		while $start < count {
			left = count - $start
			group = (bytes.get($start) ?? 0).to_u32() * 65536 + (bytes.get($start + 1) ?? 0).to_u32() * 256 + (bytes.get($start + 2) ?? 0).to_u32()
			$text = $text.append(symbol(group // 262144)).append(symbol(group // 4096 % 64))
			$text = $text.append(if (left > 1) symbol(group // 64 % 64) else '=').append(if (left > 2) symbol(group % 64) else '=')
			$start = $start + 3
		}
		Str.from_utf8_lossy($text)
	}

	## A symbol's value, 64 for one that isn't base64.
	value : U8 -> U32
	value = |symbol|
		if symbol >= 'A' and symbol <= 'Z' {
			(symbol - 'A').to_u32()
		} else if symbol >= 'a' and symbol <= 'z' {
			(symbol - 'a').to_u32() + 26
		} else if symbol >= '0' and symbol <= '9' {
			(symbol - '0').to_u32() + 52
		} else if symbol == '+' or symbol == '-' {
			62
		} else if symbol == '/' or symbol == '_' {
			63
		} else {
			64
		}
}

expect Base64.decoded("iVBORw0KGgo=") == Ok([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
expect Base64.decoded("aGk=") == Ok("hi".to_utf8()) and Base64.decoded("aGk") == Ok("hi".to_utf8()) and Base64.decoded("") == Ok([])
expect Base64.decoded("+/8=") == Ok([0xfb, 0xff]) and Base64.decoded("-_8") == Ok([0xfb, 0xff])
expect Base64.decoded("a") == Err(Invalid) and Base64.decoded("a*bc") == Err(Invalid)
expect Base64.encoded("hi".to_utf8()) == "aGk=" and Base64.encoded([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) == "iVBORw0KGgo=" and Base64.encoded([]) == "" and Base64.encoded("abc".to_utf8()) == "YWJj"
