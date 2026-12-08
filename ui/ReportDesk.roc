## Report a problem with liton: a ticket filed in the daemon's own project
## that keeps its reports (tickets.v1), its title and description the
## person's, with the context the UI attaches, each item of which they see
## and may remove before sending.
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

	## The project reports are filed in unless the setup names another, the
	## one a box's builders' liton follows.
	project : Str
	project = "Feedback"

	## The source of the daemon's own project a report is filed in: the one
	## `named` (the setup's `report_project`), else the one named Feedback,
	## else its only project, else its only project linked to a repo, as on
	## a liton that keeps liton's own tickets.
	source_of : List(Tickets.Source), Str -> Try(Str, [NoProject])
	source_of = |sources, named| {
		own = sources.keep_if(|source| source.provider == "tickets")
		called = |name| own.find_first(|source| !name.is_empty() and source.name == name)
		only = |kept| if (kept.len() == 1) kept.first().map_err(|_| NotFound) else Err(NotFound)
		called(named).on_err(|_| called(ReportDesk.project)).on_err(|_| only(own)).on_err(|_| only(own.keep_if(|source| source.repo.is_ok()))).map_ok(|source| source.id).map_err(|_| NoProject)
	}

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

	## The CreateTicket a report sends among `sources`, into the project
	## `source_of` picks for the one `named`, or why it can't.
	request : Report, List(Tickets.Source), Str -> Try(Tickets.Request, Str)
	request = |report, sources, named|
		match ReportDesk.source_of(sources, named) {
			Err(NoProject) => Err("This liton has no project to report to: make one named Feedback, or name one as its setup's report_project.")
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
	ReportDesk.request(written, [feedback], "") == Ok(CreateTicket({ source: "tickets/p1", title: "Search hangs", body: "It spins forever.\n\n---\n\nSent with Report a problem, with:\n- **liton:** 0.3.0 (4250da7)\n- **Where:** Rooms, pane room\n- **Error:** Could not read the daemon's manifest.\n- **Browser:** Firefox", labels: [] }))
		and ReportDesk.request({ ..written, context: [] }, [feedback], "") == Ok(CreateTicket({ source: "tickets/p1", title: "Search hangs", body: "It spins forever.", labels: [] }))
}

# An item removed is left out; a report needs a title and a project.
expect {
	report = { ..ReportDesk.opened({ version: "0.3.0", place: "Settings", errors: [] }), title: "Hi" }
	ReportDesk.body(ReportDesk.without(report, 0)) == "---\n\nSent with Report a problem, with:\n- **Where:** Settings"
		and ReportDesk.request({ ..report, title: " " }, [feedback], "") == Err("Say what went wrong in a few words.")
		and ReportDesk.request(report, [{ ..feedback, name: "Office" }, { ..feedback, id: "tickets/p2", name: "Home" }], "") == Err("This liton has no project to report to: make one named Feedback, or name one as its setup's report_project.")
}

# A report goes into the project the setup names, else Feedback, else the
# only project, else the only one linked to a repo; never a host's.
expect {
	liton = { ..feedback, id: "tickets/p2", name: "liton" }
	office = { ..feedback, id: "tickets/p3", name: "Office" }
	hosts = { ..feedback, id: "box/tickets/p1", provider: "box/tickets" }
	ReportDesk.source_of([liton, feedback], "liton") == Ok("tickets/p2")
		and ReportDesk.source_of([liton, feedback], "Gone") == Ok("tickets/p1")
		and ReportDesk.source_of([hosts, liton], "") == Ok("tickets/p2")
		and ReportDesk.source_of([office, { ..liton, repo: Ok("liton") }], "") == Ok("tickets/p2")
		and ReportDesk.source_of([office, liton], "") == Err(NoProject)
		and ReportDesk.source_of([hosts], "Feedback") == Err(NoProject)
}
