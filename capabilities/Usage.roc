## `usage.v1`: what the accounts agents run under have used of their plans,
## as their providers' usage reports tell: windows such as the 5-hour and
## the weekly limits, each a percent used and when it resets, and balances
## such as credits. A provider asks its backend only while a poll follows
## `reports`.
Usage := [].{

	## A limit of a plan over a window of time: its id (`weekly` for the
	## week's), its label and a short one where space is tight ("5h",
	## "wk"), the percent of it used and when it resets, as
	## 2026-01-01T09:00:00.000Z, each left out when not told.
	Window : { id : Str, label : Str, short : Str, used_pct : Try(Dec, [Missing]), resets_at : Try(Str, [Missing]) }

	## An amount an account spends, such as credits or dollars (its `unit`:
	## `usd`, `credits`, `requests` or `tokens`): how much is used, left and
	## at most, each left out when not told.
	Balance : { id : Str, label : Str, used : Try(Dec, [Missing]), remaining : Try(Dec, [Missing]), limit : Try(Dec, [Missing]), unit : Str }

	## `Available`, or `Unavailable` with why, such as a login that expired.
	Status : [Available, Unavailable(Str)]

	## An account's report: the `provider` that tells it, the `source` it
	## is of, the kind of agent that runs under it (`claude`, `codex`), the
	## account's label and plan ("" when not told), and its windows and
	## balances.
	Report : { provider : Str, source : Str, account : Str, plan : Str, status : Status, windows : List(Window), balances : List(Balance) }

	## `Refresh` asks the providers for their reports again at once, rather
	## than when they next would; the next poll of `reports` shows them.
	Request : [Refresh]

	Response : [Accepted]

	## The id of the window of a week, as Paseo names it.
	weekly_id : Str
	weekly_id = "weekly"

	## The id of the window of 5 hours, as Paseo names it.
	five_hour_id : Str
	five_hour_id = "five_hour"

	## A report's weekly window, if it has one with a percent used.
	weekly : Report -> Try(Window, [NotFound])
	weekly = |report| Usage.window(report, Usage.weekly_id)

	## A report's window `id`, if it has one with a percent used.
	window : Report, Str -> Try(Window, [NotFound])
	window = |report, id| report.windows.find_first(|kept| kept.id == id and kept.used_pct.is_ok())

	## `reports` as they stand at `now_ms`: a window whose reset time has
	## passed has reset, nothing of it used and its next reset not yet told,
	## though the report kept is from before it, so no account stays over a
	## limit past the time it said it would reset.
	reset_by : List(Report), I64 -> List(Report)
	reset_by = |reports, now_ms|
		reports.map(
			|report| {
				..report,
				windows: report.windows.map(
					|kept|
						match kept.resets_at.map_ok(Usage.epoch_ms) {
							Ok(Ok(at)) if at <= now_ms => { ..kept, used_pct: Ok(0), resets_at: Err(Missing) }
							_ => kept
						},
				),
			},
		)

	## The milliseconds since 1970 of an ISO 8601 time, as `2026-12-17T20:30:00+00:00`
	## or `…Z`, its offset, if any, taken into account.
	epoch_ms : Str -> Try(I64, [NotTime])
	epoch_ms = |time| {
		bytes = time.to_utf8()
		digits = |from, length| bytes.sublist({ start: from, len: length })
		number = |from, length| digits(from, length).fold(0, |sum, digit| sum * 10 + (digit - '0').to_i64())
		numeric = |from, length| digits(from, length).len() == length and digits(from, length).all(|digit| digit >= '0' and digit <= '9')
		shaped = bytes.len() >= 19 and bytes.get(4) == Ok('-') and bytes.get(7) == Ok('-') and bytes.get(10) == Ok('T') and bytes.get(13) == Ok(':') and bytes.get(16) == Ok(':') and numeric(0, 4) and numeric(5, 2) and numeric(8, 2) and numeric(11, 2) and numeric(14, 2) and numeric(17, 2)
		if !shaped {
			return Err(NotTime)
		}
		(month, day) = (number(5, 2), number(8, 2))
		year = if (month <= 2) number(0, 4) - 1 else number(0, 4)
		year_of_era = year % 400
		day_of_year = (153 * (if (month > 2) month - 3 else month + 9) + 2) // 5 + day - 1
		days = (year // 400) * 146_097 + year_of_era * 365 + year_of_era // 4 - year_of_era // 100 + day_of_year - 719_468
		local = ((days * 24 + number(11, 2)) * 60 + number(14, 2)) * 60_000 + number(17, 2) * 1000
		# The offset follows the seconds and any fraction of them.
		after = bytes.drop_first(19)
		rest = after.drop_first(after.find_first_index(|byte| byte != '.' and (byte < '0' or byte > '9')) ?? after.len())
		match rest {
			['+', h1, h2, ':', m1, m2, ..] | ['-', h1, h2, ':', m1, m2, ..] => {
				offset = (((h1 - '0').to_i64() * 10 + (h2 - '0').to_i64()) * 60 + (m1 - '0').to_i64() * 10 + (m2 - '0').to_i64()) * 60_000
				Ok(if (rest.first() == Ok('+')) local - offset else local + offset)
			}
			_ => Ok(local)
		}
	}
}

# A window past its reset time has reset; one before it, or with no time, stands.
expect {
	window = { id: "five_hour", label: "Session", short: "5h", used_pct: Ok(100), resets_at: Ok("2026-12-17T20:30:00+00:00") }
	report = { provider: "paseo", source: "claude", account: "a", plan: "Max", status: Available, windows: [window, { ..window, id: "weekly", resets_at: Err(Missing) }], balances: [] }
	at = Usage.epoch_ms("2026-12-17T20:30:00Z") ?? 0
	before = Usage.reset_by([report], at - 1)
	after = Usage.reset_by([report], at)
	before == [report] and after.map(|kept| kept.windows.map(|shown| (shown.id, shown.used_pct, shown.resets_at))) == [[("five_hour", Ok(0), Err(Missing)), ("weekly", Ok(100), Err(Missing))]]
}

expect Usage.epoch_ms("1970-01-01T00:00:00Z") == Ok(0) and Usage.epoch_ms("2026-12-17T20:30:00+00:00") == Usage.epoch_ms("2026-12-17T15:30:00-05:00") and Usage.epoch_ms("2026-12-17T20:30:00.250Z") == Usage.epoch_ms("2026-12-17T20:30:00Z") and Usage.epoch_ms("soon").is_err()

expect {
	week = { id: "weekly", label: "Weekly", short: "wk", used_pct: Ok(41.5), resets_at: Err(Missing) }
	report = { provider: "mock", source: "claude", account: "", plan: "Max", status: Available, windows: [{ ..week, id: "five_hour", label: "5-hour", short: "5h" }, week], balances: [] }
	Usage.weekly(report) == Ok(week) and Usage.weekly({ ..report, windows: [{ ..week, used_pct: Err(Missing) }] }).is_err()
}
