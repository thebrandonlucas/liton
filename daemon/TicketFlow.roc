import cap.Chat
import cap.WorkspaceGit

## Moves the daemon's own tickets on as the agents working on them do: a
## ticket In progress to In review once its sessions' turns ended with
## changes on its branch, and a ticket In progress or In review to Done
## once its branch is merged into its base. It never moves one back, nor
## one a person moved after its newest agent started.
TicketFlow := [].{

	## Who the daemon notes a move as, in the ticket's status and comments.
	author : Str
	author = "liton"

	## What the daemon knows of a ticket linked to sessions: its status, who
	## set it and when (ms), when the daemon first saw the newest of the
	## sessions linked to it, whether its branch was ever seen ahead of its
	## base while they were, the statuses of those sessions, and the git
	## status of the branch they work on.
	Watched : { status : Str, status_by : Str, status_at : I64, seen_at : I64, was_ahead : Bool, sessions : List(Chat.Status), git : [Status(WorkspaceGit.Status), NoStatus] }

	## A move: the status a ticket goes to, and the comment noting why.
	Move : { status : Str, comment : Str }

	## Whether a branch has work not on its base: uncommitted changes, or
	## commits ahead.
	has_changes : WorkspaceGit.Status -> Bool
	has_changes = |status| status.dirty or status.ahead > 0

	## Where `watched` moves, if it does. Done needs the branch seen ahead of
	## its base before, so that a branch just made isn't taken as merged.
	moved : Watched -> Try(Move, [Stays])
	moved = |watched| {
		set_by_person = watched.status_by != TicketFlow.author and watched.status_at > watched.seen_at
		busy = watched.sessions.any(|status| status == Running or status == AwaitingPermission)
		on_its_way = watched.status == "in_progress" or watched.status == "in_review"
		match watched.git {
			_ if set_by_person or !on_its_way => Err(Stays)
			Status({ branch: Branch(branch), base: Base(base), dirty: Bool.False, ahead: 0, .. }) if watched.was_ahead =>
				Ok({ status: "done", comment: "Moved to Done: ${branch} is merged into ${base}." })
			Status(status) if watched.status == "in_progress" and !busy and !watched.sessions.is_empty() and TicketFlow.has_changes(status) => {
				branch =
					match status.branch {
						Branch(name) => name
						Detached => "its detached checkout"
					}
				ahead = if (status.ahead == 0) [] else [
					"${status.ahead.to_str()} commit${if (status.ahead == 1) "" else "s"} ahead${
						match status.base {
							Base(base) => " of ${base}"
							NoBase => ""
						}
					}",
				]
				dirty = if (status.dirty) ["uncommitted changes"] else []
				Ok({ status: "in_review", comment: "Moved to In review: the agent's turn ended with changes on ${branch} (${Str.join_with(ahead.concat(dirty), ", ")})." })
			}
			_ => Err(Stays)
		}
	}
}

expect {
	clean = { branch: Branch("lit-5-move"), base: Base("master"), dirty: Bool.False, ahead: 0, behind: 0, upstream: NoUpstream }
	started = { status: "in_progress", status_by: "owner", status_at: 1_000, seen_at: 2_000, was_ahead: Bool.False, sessions: [Idle], git: Status(clean) }
	ahead = Status({ ..clean, ahead: 2, dirty: Bool.True })
	(
		TicketFlow.moved({ ..started, git: ahead }).map_ok(|move| move.status),
		TicketFlow.moved({ ..started, git: ahead, sessions: [Idle, Running] }),
		TicketFlow.moved(started),
		TicketFlow.moved({ ..started, was_ahead: Bool.True }).map_ok(|move| move.status),
		TicketFlow.moved({ ..started, status: "in_review", status_by: TicketFlow.author, status_at: 9_000, was_ahead: Bool.True }).map_ok(|move| move.status),
		TicketFlow.moved({ ..started, status_at: 3_000, git: ahead }),
		TicketFlow.moved({ ..started, status: "done", git: ahead }),
		TicketFlow.moved({ ..started, status: "todo", was_ahead: Bool.True }),
		TicketFlow.moved({ ..started, git: NoStatus }),
	)
		== (Ok("in_review"), Err(Stays), Err(Stays), Ok("done"), Ok("done"), Err(Stays), Err(Stays), Err(Stays), Err(Stays))
}
expect TicketFlow.moved({ status: "in_progress", status_by: "", status_at: 0, seen_at: 0, was_ahead: Bool.False, sessions: [Idle], git: Status({ branch: Branch("lit-5"), base: Base("master"), dirty: Bool.True, ahead: 1, behind: 0, upstream: NoUpstream }) }).map_ok(|move| move.comment) == Ok("Moved to In review: the agent's turn ended with changes on lit-5 (1 commit ahead of master, uncommitted changes).")
