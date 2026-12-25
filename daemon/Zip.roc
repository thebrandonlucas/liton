## ZIP archives, as Word, Excel and PowerPoint files are: their files read,
## stored or compressed with DEFLATE (RFC 1951), and archives written,
## stored. basic-webserver offers no compression, and Roc's integers have no
## shifts, so a shift by n is a multiplication or division by 2^n.
Zip := [].{

	## A file of an archive: its name and bytes.
	Entry : { name : Str, bytes : List(U8) }

	## The most a file read out of an archive may hold, so that a small
	## archive can't unpack into a huge one: 64 MB.
	limit_bytes : U64
	limit_bytes = 64 * 1024 * 1024

	## The names of the files an archive holds, in its order, or why it
	## isn't one.
	names : List(U8) -> Try(List(Str), Str)
	names = |archive| Zip.listed(archive).map_ok(|entries| entries.map(|entry| entry.name))

	## The file named `name` of an archive, unpacked, or why it can't be.
	file : List(U8), Str -> Try(List(U8), Str)
	file = |archive, name|
		match Zip.listed(archive) {
			Err(why) => Err(why)
			Ok(entries) =>
				match entries.find_first(|entry| entry.name == name) {
					Err(_) => Err("the archive has no ${name}")
					Ok(entry) => Zip.unpacked(archive, entry)
				}
		}

	## A file an archive's central directory lists: its name, how it is
	## compressed, its size compressed and where its header is.
	Listed : { name : Str, method : U64, compressed : U64, offset : U64 }

	## The file `entry` of an archive, unpacked, or why it can't be.
	unpacked : List(U8), Listed -> Try(List(U8), Str)
	unpacked = |archive, entry| {
		local = entry.offset
		if (Zip.word(archive, local) != 0x04034b50) Err("${entry.name}'s header is missing") else {
			start = local + 30 + Zip.half(archive, local + 26) + Zip.half(archive, local + 28)
			packed = archive.sublist({ start, len: entry.compressed })
			match entry.method {
				0 => Ok(packed)
				8 => Zip.inflated(packed, Zip.limit_bytes)
				method => Err("${entry.name} is compressed in a way liton doesn't read (${method.to_str()})")
			}
		}
	}

	## The files an archive's central directory lists, in its order, or why
	## it isn't an archive.
	listed : List(U8) -> Try(List(Listed), Str)
	listed = |archive| {
		length = archive.len()
		var $end = if (length < 22) 0 else length - 22
		var $found = Bool.False
		while !$found and $end > 0 and length - $end < 22 + 65536 {
			if Zip.word(archive, $end) == 0x06054b50 {
				$found = Bool.True
			} else {
				$end = $end - 1
			}
		}
		if (!$found and !(length >= 22 and Zip.word(archive, 0) == 0x06054b50)) Err("it isn't a ZIP archive") else {
			count = Zip.half(archive, $end + 10)
			var $at = Zip.word(archive, $end + 16)
			var $listed = []
			var $index = 0
			while $index < count and Zip.word(archive, $at) == 0x02014b50 {
				name_length = Zip.half(archive, $at + 28)
				$listed = $listed.append({ name: Str.from_utf8_lossy(archive.sublist({ start: $at + 46, len: name_length })), method: Zip.half(archive, $at + 10), compressed: Zip.word(archive, $at + 20), offset: Zip.word(archive, $at + 42) })
				$at = $at + 46 + name_length + Zip.half(archive, $at + 30) + Zip.half(archive, $at + 32)
				$index = $index + 1
			}
			Ok($listed)
		}
	}

	## An archive of `entries`, stored, as Word and Excel open it.
	zipped : List(Entry) -> List(U8)
	zipped = |entries| {
		var $archive = []
		var $directory = []
		for entry in entries {
			name = entry.name.to_utf8()
			crc = Zip.crc32(entry.bytes)
			size = entry.bytes.len()
			# Version 2.0, no flags but UTF-8 names, stored, 1980-01-01.
			common = Zip.le(20, 2).concat(Zip.le(0x0800, 2)).concat(Zip.le(0, 2)).concat(Zip.le(0, 2)).concat(Zip.le(0x21, 2)).concat(Zip.le(crc, 4)).concat(Zip.le(size, 4)).concat(Zip.le(size, 4)).concat(Zip.le(name.len(), 2)).concat(Zip.le(0, 2))
			$directory = $directory.concat(Zip.le(0x02014b50, 4)).concat(Zip.le(20, 2)).concat(common).concat(Zip.le(0, 2)).concat(Zip.le(0, 2)).concat(Zip.le(0, 2)).concat(Zip.le(0, 4)).concat(Zip.le($archive.len(), 4)).concat(name)
			$archive = $archive.concat(Zip.le(0x04034b50, 4)).concat(common).concat(name).concat(entry.bytes)
		}
		count = entries.len()
		$archive.concat($directory).concat(Zip.le(0x06054b50, 4)).concat(Zip.le(0, 4)).concat(Zip.le(count, 2)).concat(Zip.le(count, 2)).concat(Zip.le($directory.len(), 4)).concat(Zip.le($archive.len(), 4)).concat(Zip.le(0, 2))
	}

	## `value`'s lowest `count` bytes, the lowest first.
	le : U64, U64 -> List(U8)
	le = |value, count| List.repeat(0, count).map_with_index(|_, index| (value // Zip.power(8 * index) % 256).to_u8_wrap())

	## 2^n, for n up to 63.
	power : U64 -> U64
	power = |n| {
		var $result = 1
		var $left = n
		while $left > 0 {
			$result = $result * 2
			$left = $left - 1
		}
		$result
	}

	## The two bytes at `at`, the lowest first.
	half : List(U8), U64 -> U64
	half = |bytes, at| (bytes.get(at) ?? 0).to_u64() + (bytes.get(at + 1) ?? 0).to_u64() * 256

	## The four bytes at `at`, the lowest first.
	word : List(U8), U64 -> U64
	word = |bytes, at| Zip.half(bytes, at) + Zip.half(bytes, at + 2) * 65536

	## The CRC-32 (ISO 3309) a ZIP archive checks each file by.
	crc32 : List(U8) -> U64
	crc32 = |bytes| {
		var $crc = 0xFFFFFFFF.U64
		for byte in bytes {
			$crc = $crc.bitwise_xor(byte.to_u64())
			var $bit = 0
			while $bit < 8 {
				$crc = if ($crc % 2 == 1) ($crc // 2).bitwise_xor(0xEDB88320) else $crc // 2
				$bit = $bit + 1
			}
		}
		$crc.bitwise_xor(0xFFFFFFFF)
	}

	## A Huffman code, as DEFLATE's are canonical: how many codes there are
	## of each length up to 15, and the symbols in the order of their codes.
	Code : { counts : List(I64), symbols : List(I64) }

	## The canonical code of symbols with the code lengths `lengths`, 0 for
	## a symbol not used.
	code : List(I64) -> Code
	code = |lengths| {
		counts = lengths.fold(List.repeat(0, 16), |so_far, length| so_far.set(length.to_u64_wrap(), (so_far.get(length.to_u64_wrap()) ?? 0) + 1) ?? so_far)
		var $offsets = [0.I64, 0]
		var $length = 1
		while $length < 15 {
			$offsets = $offsets.append(($offsets.get($length) ?? 0) + (counts.get($length) ?? 0))
			$length = $length + 1
		}
		var $symbols = List.repeat(0, lengths.len())
		var $symbol = 0
		for length in lengths {
			if length != 0 {
				at = $offsets.get(length.to_u64_wrap()) ?? 0
				$symbols = $symbols.set(at.to_u64_wrap(), $symbol) ?? $symbols
				$offsets = $offsets.set(length.to_u64_wrap(), at + 1) ?? $offsets
			}
			$symbol = $symbol + 1
		}
		{ counts: counts.set(0, 0) ?? counts, symbols: $symbols }
	}

	## The `count` bits of `input` from the bit `at` on, the first lowest.
	bits : List(U8), U64, U64 -> I64
	bits = |input, at, count| {
		var $value = 0
		var $index = 0
		while $index < count {
			position = at + $index
			byte = (input.get(position // 8) ?? 0).to_i64()
			$value = $value + (byte // Zip.power(position % 8).to_i64_wrap()) % 2 * Zip.power($index).to_i64_wrap()
			$index = $index + 1
		}
		$value
	}

	## The symbol `code` reads at the bit `at` of `input`, and the bit after
	## it, or `Invalid`.
	decoded : List(U8), U64, Code -> Try((I64, U64), [Invalid])
	decoded = |input, at, { counts, symbols }| {
		var $code = 0
		var $first = 0
		var $index = 0
		var $length = 1
		var $found = Err(Invalid)
		while $length <= 15 and $found == Err(Invalid) {
			$code = $code + Zip.bits(input, at + $length - 1, 1)
			count = counts.get($length) ?? 0
			if $code - count < $first {
				$found = Ok((symbols.get(($index + $code - $first).to_u64_wrap()) ?? 0, at + $length))
			} else {
				$index = $index + count
				$first = ($first + count) * 2
				$code = $code * 2
				$length = $length + 1
			}
		}
		$found
	}

	## What DEFLATE's length symbols 257 and on, and its distance symbols,
	## add to their extra bits, and how many extra bits each has.
	length_bases : List(I64)
	length_bases = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]

	length_extra : List(U64)
	length_extra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]

	distance_bases : List(I64)
	distance_bases = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577]

	distance_extra : List(U64)
	distance_extra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]

	## The order a dynamic block gives its code length code's lengths in.
	length_order : List(U64)
	length_order = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

	## The bytes raw DEFLATE data holds, if no more than `limit`, or why it
	## can't be read.
	inflated : List(U8), U64 -> Try(List(U8), Str)
	inflated = |input, limit| {
		var $at = 0
		var $out = List.with_capacity(input.len() * 4)
		var $last = Bool.False
		var $failed = ""
		while !$last and $failed == "" {
			$last = Zip.bits(input, $at, 1) == 1
			kind = Zip.bits(input, $at + 1, 2)
			$at = $at + 3
			read =
				match kind {
					0 => {
						start = ($at + 7) // 8
						length = Zip.half(input, start)
						Ok({ at: (start + 4 + length) * 8, out: $out.concat(input.sublist({ start: start + 4, len: length })) })
					}
					1 => Zip.block(input, $at, $out, Zip.fixed_lengths, Zip.fixed_distances, limit)
					2 =>
						match Zip.dynamic(input, $at) {
							Ok({ at, lengths, distances }) => Zip.block(input, at, $out, lengths, distances, limit)
							Err(why) => Err(why)
						}
					_ => Err("a block of a kind DEFLATE has not")
				}
			match read {
				Ok({ at, out }) => {
					$at = at
					$out = out
					if $out.len() > limit or $at > input.len() * 8 + 8 {
						$failed = if ($out.len() > limit) "it unpacks into more than ${limit.to_str()} bytes" else "it ends early"
					}
				}
				Err(why) => {
					$failed = why
				}
			}
		}
		if ($failed == "") Ok($out) else Err("the file can't be unpacked: ${$failed}")
	}

	## DEFLATE's fixed codes.
	fixed_lengths : Code
	fixed_lengths = Zip.code(List.repeat(8, 144).concat(List.repeat(9, 112)).concat(List.repeat(7, 24)).concat(List.repeat(8, 8)))

	fixed_distances : Code
	fixed_distances = Zip.code(List.repeat(5, 30))

	## A dynamic block's codes, read from its header at `at`, and the bit
	## its data starts at.
	dynamic : List(U8), U64 -> Try({ at : U64, lengths : Code, distances : Code }, Str)
	dynamic = |input, at| {
		literals = Zip.bits(input, at, 5).to_u64_wrap() + 257
		distances = Zip.bits(input, at + 5, 5).to_u64_wrap() + 1
		header = Zip.bits(input, at + 10, 4).to_u64_wrap() + 4
		order_lengths = Zip.length_order.map_with_index(|symbol, index| (symbol, if (index < header) Zip.bits(input, at + 14 + 3 * index, 3) else 0))
		length_code = Zip.code(List.repeat(0, 19).map_with_index(|_, symbol| order_lengths.find_first(|(of, _)| of == symbol).map_ok(|(_, length)| length) ?? 0))
		var $at = at + 14 + 3 * header
		var $lengths = []
		var $failed = ""
		while $lengths.len() < literals + distances and $failed == "" {
			match Zip.decoded(input, $at, length_code) {
				Err(_) => {
					$failed = "a code length can't be read"
				}
				Ok((symbol, after)) => {
					$at = after
					if symbol < 16 {
						$lengths = $lengths.append(symbol)
					} else {
						(repeated, extra, base) = if (symbol == 16) ($lengths.last() ?? 0, 2, 3) else if (symbol == 17) (0, 3, 3) else (0, 7, 11)
						times = base + Zip.bits(input, $at, extra)
						$at = $at + extra
						$lengths = $lengths.concat(List.repeat(repeated, times.to_u64_wrap()))
					}
				}
			}
		}
		if ($failed != "") Err($failed) else Ok({ at: $at, lengths: Zip.code($lengths.take_first(literals)), distances: Zip.code($lengths.drop_first(literals)) })
	}

	## A compressed block's data, read from `at` onto `out` with the codes
	## `lengths` and `distances`, and the bit after its end.
	block : List(U8), U64, List(U8), Code, Code, U64 -> Try({ at : U64, out : List(U8) }, Str)
	block = |input, at, out, lengths, distances, limit| {
		var $at = at
		var $out = out
		var $done = Bool.False
		var $failed = ""
		while !$done and $failed == "" {
			match Zip.decoded(input, $at, lengths) {
				Err(_) => {
					$failed = "a symbol can't be read"
				}
				Ok((symbol, after)) => {
					$at = after
					if symbol < 256 {
						$out = $out.append(symbol.to_u8_wrap())
					} else if symbol == 256 {
						$done = Bool.True
					} else {
						index = (symbol - 257).to_u64_wrap()
						length = (Zip.length_bases.get(index) ?? 0) + Zip.bits(input, $at, Zip.length_extra.get(index) ?? 0)
						$at = $at + (Zip.length_extra.get(index) ?? 0)
						match Zip.decoded(input, $at, distances) {
							Ok((distance_symbol, past)) if distance_symbol < 30 and index < 29 => {
								extra = Zip.distance_extra.get(distance_symbol.to_u64_wrap()) ?? 0
								distance = ((Zip.distance_bases.get(distance_symbol.to_u64_wrap()) ?? 0) + Zip.bits(input, past, extra)).to_u64_wrap()
								$at = past + extra
								if distance > $out.len() or $out.len() > limit {
									$failed = if (distance > $out.len()) "a distance reaches before the start" else "it unpacks into too much"
								} else {
									var $copied = 0
									while $copied < length.to_u64_wrap() {
										$out = $out.append($out.get($out.len() - distance) ?? 0)
										$copied = $copied + 1
									}
								}
							}
							_ => {
								$failed = "a distance can't be read"
							}
						}
					}
					if $at > input.len() * 8 + 8 {
						$failed = "it ends early"
					}
				}
			}
		}
		if ($failed == "") Ok({ at: $at, out: $out }) else Err($failed)
	}
}

# "hello hello hello\n" compressed by zlib as raw DEFLATE, with fixed codes
# and a match.
expect Zip.inflated([0xcb, 0x48, 0xcd, 0xc9, 0xc9, 0x57, 0xc8, 0x40, 0x90, 0x5c, 0x00], 100) == Ok("hello hello hello\n".to_utf8())

# A dynamic block, compressed by zlib at its best.
expect Zip.inflated([0xb5, 0xcb, 0x47, 0x16, 0x82, 0x30, 0x00, 0x45, 0xd1, 0xad, 0xfc, 0x15, 0x70, 0xec, 0x65, 0x68, 0xef, 0x8a, 0x8a, 0x75, 0x16, 0x20, 0x40, 0x68, 0x81, 0x84, 0xd0, 0x56, 0x6f, 0x36, 0xe1, 0xf8, 0xdd, 0x67, 0x05, 0x14, 0xb9, 0x62, 0x4e, 0x04, 0x5b, 0xf0, 0x2a, 0x85, 0xc7, 0x6b, 0x84, 0x2a, 0xc9, 0x24, 0x78, 0x49, 0x05, 0x0a, 0x9d, 0x63, 0xd2, 0x36, 0x70, 0xb9, 0x6f, 0xc0, 0xfa, 0x1b, 0x36, 0x89, 0x76, 0x49, 0x03, 0x5b, 0xa3, 0x8a, 0x15, 0x01, 0x3c, 0x56, 0x52, 0x9d, 0x5a, 0x9a, 0x22, 0x66, 0xb9, 0xe2, 0x42, 0xbf, 0xbe, 0x34, 0xd0, 0xe9, 0xf6, 0xfa, 0x83, 0xe1, 0x68, 0x3c, 0x99, 0x82, 0xd8, 0x8e, 0x4b, 0x3d, 0x3f, 0x60, 0x61, 0x14, 0x27, 0x29, 0xcf, 0x72, 0x21, 0x0b, 0x55, 0x56, 0x75, 0xd3, 0x62, 0x36, 0x5f, 0x2c, 0x57, 0xeb, 0xcd, 0x76, 0xb7, 0x3f, 0x1c, 0x4f, 0xe7, 0x8b, 0x79, 0xbd, 0xdd, 0xad, 0xc7, 0xf3, 0xf5, 0xfe, 0x7c, 0x7f], 1000) == Ok("The quick brown fox jumps over the lazy dog. The quick brown fox jumps over the lazy dog. The quick brown fox jumps over the lazy dog. Pack my box with five dozen liquor jugs. 0123456789 abcdefghijklmnopqrstuvwxyz ABCDEFGHIJKLMNOPQRSTUVWXYZ".to_utf8())

# A stored block.
expect Zip.inflated([0x01, 0x03, 0x00, 0xfc, 0xff, 0x61, 0x62, 0x63], 100) == Ok("abc".to_utf8())

expect Zip.crc32("123456789".to_utf8()) == 0xCBF43926

# An archive written reads back.
expect {
	archive = Zip.zipped([{ name: "a.txt", bytes: "alpha".to_utf8() }, { name: "dir/b.xml", bytes: "<b/>".to_utf8() }])
	(Zip.names(archive), Zip.file(archive, "dir/b.xml"), Zip.file(archive, "c")) == (Ok(["a.txt", "dir/b.xml"]), Ok("<b/>".to_utf8()), Err("the archive has no c"))
}

expect Zip.names("not a zip".to_utf8()) == Err("it isn't a ZIP archive")
