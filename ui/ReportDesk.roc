## Report a problem with liton: a ticket filed in the box's Feedback
## project (tickets.v1), its title and description the person's, with the
## context the UI attaches, each item of which they see and may remove
## before sending.
import cap.Tickets

ReportDesk := [].{

	## An item of context: what it is, and what it says.
	Item : { label : Str, value : Str }

	## The report being written, while `open`: its title, description and
	## the context kept; sent as the call numbered `serial` while `sending`;
	## why it can't be sent, or was refused; and the ticket it filed.
	Report : { open : Bool, title : Str, body : Str, context : List(Item), serial : U64, sending : Bool, failed : Str, filed : Try({ id : Str, key : Str }, [Missing]) }

	## No report being written.
	closed : Report
	closed = { open: Bool.False, title: "", body: "", context: [], serial: 0, sending: Bool.False, failed: "", filed: Err(Missing) }

	## The name of the project reports are filed in.
	project : Str
	project = "Feedback"

	## The source of the daemon's own project named Feedback, if it has one.
	source_of : List(Tickets.Source) -> Try(Str, [NoFeedback])
	source_of = |sources| sources.find_first(|source| source.provider == "tickets" and source.name == ReportDesk.project).map_ok(|source| source.id).map_err(|_| NoFeedback)

	## A report opened, with the context the UI knows: the version of liton
	## it runs, where the person was, and the errors it showed last.
	opened : { version : Str, place : Str, errors : List(Str) } -> Report
	opened = |{ version, place, errors }| {
		known = [{ label: "liton", value: version }, { label: "Where", value: place }].drop_if(|item| item.value.is_empty())
		{ ..ReportDesk.closed, open: Bool.True, context: known.concat(errors.map(|error| { label: "Error", value: error })) }
	}

	## The report with the browser it is written in attached, while it is
	## still being written.
	with_browser : Report, Str -> Report
	with_browser = |report, browser| if (report.open and report.filed.is_err() and !browser.is_empty()) { ..report, context: report.context.append({ label: "Browser", value: browser }) } else report

	## The report without its item of context at `index`.
	without : Report, U64 -> Report
	without = |report, index| { ..report, context: report.context.drop_at(index) }

	## The ticket's description: what the person wrote, then the context
	## they kept, one item a line.
	body : Report -> Str
	body = |report| {
		written = report.body.trim()
		listed = report.context.map(|item| "- **${item.label}:** ${item.value}")
		if listed.is_empty() {
			written
		} else {
			Str.join_with([written, "---", "Sent with Report a problem, with:\n${Str.join_with(listed, "\n")}"].drop_if(Str.is_empty), "\n\n")
		}
	}

	## The CreateTicket a report sends among `sources`, or why it can't.
	request : Report, List(Tickets.Source) -> Try(Tickets.Request, Str)
	request = |report, sources|
		match ReportDesk.source_of(sources) {
			Err(NoFeedback) => Err("This box has no Feedback project to report to.")
			Ok(_) if report.title.trim().is_empty() => Err("Say what went wrong in a few words.")
			Ok(source) => Ok(CreateTicket({ source, title: report.title.trim(), body: ReportDesk.body(report), labels: [] }))
		}
}

feedback : Tickets.Source
feedback = { id: "tickets/p1", provider: "tickets", name: "Feedback", url: "", me: Err(Missing), people: [], statuses: [], repo: Err(Missing) }

# Filed with its context, the description lists each item kept; without
# any, it is what the person wrote alone.
expect {
	report = ReportDesk.with_browser(ReportDesk.opened({ version: "0.3.0 (4250da7)", place: "Rooms, pane room", errors: ["Could not read the daemon's manifest."] }), "Firefox")
	written = { ..report, title: " Search hangs ", body: "It spins forever.\n" }
	ReportDesk.request(written, [feedback]) == Ok(CreateTicket({ source: "tickets/p1", title: "Search hangs", body: "It spins forever.\n\n---\n\nSent with Report a problem, with:\n- **liton:** 0.3.0 (4250da7)\n- **Where:** Rooms, pane room\n- **Error:** Could not read the daemon's manifest.\n- **Browser:** Firefox", labels: [] }))
		and ReportDesk.request({ ..written, context: [] }, [feedback]) == Ok(CreateTicket({ source: "tickets/p1", title: "Search hangs", body: "It spins forever.", labels: [] }))
}

# An item removed is left out; a report needs a title and a Feedback project.
expect {
	report = { ..ReportDesk.opened({ version: "0.3.0", place: "Settings", errors: [] }), title: "Hi" }
	ReportDesk.body(ReportDesk.without(report, 0)) == "---\n\nSent with Report a problem, with:\n- **Where:** Settings"
		and ReportDesk.request({ ..report, title: " " }, [feedback]) == Err("Say what went wrong in a few words.")
		and ReportDesk.request(report, [{ ..feedback, name: "Office" }]) == Err("This box has no Feedback project to report to.")
}
