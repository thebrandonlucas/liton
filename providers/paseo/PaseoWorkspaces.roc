import cap.Workspaces
import Paseo

## Paseo's projects and workspaces as workspaces.v1's, from its WebSocket, and
## the workspaces liton creates, renames, pins and archives there, and the
## projects it renames.
PaseoWorkspaces := [].{

	## A workspace as `fetch_workspaces_response` describes it. Paseo leaves
	## out its git (`git_runtime`) until it has looked, so the branch falls
	## back to the one Paseo placed it on (`project`).
	Descriptor : {
		id : Str,
		project_id : Str,
		project_display_name : Str,
		project_root_path : Str,
		workspace_directory : Try(Str, [Missing]),
		project_kind : Str,
		workspace_kind : Str,
		name : Str,
		pinned_at : Try(Try(Str, [Null]), [Missing]),
		labels : Try(List(Str), [Missing]),
		diff_stat : Try(Try({ additions : U32, deletions : U32 }, [Null]), [Missing]),
		git_runtime : Try(Try({ current_branch : Try(Try(Str, [Null]), [Missing]), is_dirty : Try(Try(Bool, [Null]), [Missing]) }, [Null]), [Missing]),
		project : Try({ checkout : { current_branch : Try(Try(Str, [Null]), [Missing]) } }, [Missing]),
	}

	## A project none of whose workspaces is open.
	EmptyProject : { project_id : Str, project_display_name : Str, project_root_path : Str }

	## As many as Paseo lists at once.
	request : Str -> Str
	request = |request_id| Json.to_str({ type: "session", message: { type: "fetch_workspaces_request", requestId: request_id, page: { limit: 200.U16 } } })

	## The projects and workspaces in a `fetch_workspaces_response`, each
	## workspace Idle and without sessions: the daemon places its agents in
	## them.
	answer : Str, Str -> Try(Workspaces.Listed, [OtherMessage, InvalidJson(Str), MissingRequiredField(Str)])
	answer = |text, request_id| {
		answered : Try({ message : { payload : { entries : List(Descriptor), empty_projects : Try(List(EmptyProject), [Missing]) } } }, _)
		answered = Json.parser_camel()(Paseo.answer_to(text, "fetch_workspaces_response", request_id)?)
		payload = answered?.message.payload
		projects = payload.entries.map(|shown| { project_id: shown.project_id, project_display_name: shown.project_display_name, project_root_path: shown.project_root_path }).concat(payload.empty_projects ?? []).fold(
			[],
			|so_far, project| if (so_far.any(|known| known.id == project.project_id)) so_far else so_far.append({ id: project.project_id, provider: "paseo", name: project.project_display_name, directory: project.project_root_path }),
		)
		Ok({ projects, workspaces: payload.entries.map(workspace) })
	}

	## Creates a workspace of `project` as `workspace_id`, an id liton picks
	## (`wks_` and 16 hex digits), which makes the same request sent again
	## create no second one: a checkout of the project's directory, or a
	## worktree branched off it on `branch`, or a branch Paseo names. Paseo
	## answers once it made it (see `created`).
	create_request : { workspace_id : Str, project : Workspaces.Project, kind : [Checkout, Worktree], branch : Try(Str, [Missing]), request_id : Str } -> Str
	create_request = |{ workspace_id, project, kind, branch, request_id }| {
		source : { kind : Str, path : Try(Str, [Missing]), cwd : Try(Str, [Missing]), projectId : Str, action : Try(Str, [Missing]), branchName : Try(Str, [Missing]) }
		source =
			match kind {
				Checkout => { kind: "directory", path: Ok(project.directory), cwd: Err(Missing), projectId: project.id, action: Err(Missing), branchName: Err(Missing) }
				Worktree => { kind: "worktree", path: Err(Missing), cwd: Ok(project.directory), projectId: project.id, action: Ok("branch-off"), branchName: branch }
			}
		Json.to_str({ type: "session", message: { type: "workspace.create.request", requestId: request_id, workspaceId: workspace_id, idempotencyKey: workspace_id, source } })
	}

	## The id of the workspace a `workspace.create.response` says Paseo made.
	created : Str, Str -> Try(Str, [OtherMessage, Refused(Str), InvalidJson(Str), MissingRequiredField(Str)])
	created = |text, request_id| PaseoWorkspaces.workspace_made(text, "workspace.create.response", request_id, "Paseo did not create the workspace")

	## Opens `directory` as a project of Paseo's, with a workspace of it:
	## made, or found if it was opened before. Paseo answers with an
	## `open_project_response` (see `opened`).
	open_request : Str, Str -> Str
	open_request = |directory, request_id| Json.to_str({ type: "session", message: { type: "open_project_request", cwd: directory, requestId: request_id } })

	## The id of the workspace an `open_project_response` says Paseo opened.
	opened : Str, Str -> Try(Str, [OtherMessage, Refused(Str), InvalidJson(Str), MissingRequiredField(Str)])
	opened = |text, request_id| PaseoWorkspaces.workspace_made(text, "open_project_response", request_id, "Paseo did not open the folder")

	## The id of the workspace an answer of `kind` to `request_id` names, or
	## why it names none.
	workspace_made : Str, Str, Str, Str -> Try(Str, [OtherMessage, Refused(Str), InvalidJson(Str), MissingRequiredField(Str)])
	workspace_made = |text, kind, request_id, otherwise| {
		answered : Try({ message : { payload : { workspace : Try({ id : Str }, [Null]), error : Try(Str, [Null]) } } }, _)
		answered = Json.parser_camel()(Paseo.write_answer(text, kind, request_id)?)
		payload = answered?.message.payload
		match payload.workspace {
			Ok({ id }) => Ok(id)
			Err(Null) => Err(Refused(payload.error ?? otherwise))
		}
	}

	## Renames a workspace, or gives it back the name Paseo derives from its
	## branch or directory with "". Paseo answers with a
	## `workspace.title.set.response` (see `Paseo.accepted`).
	rename_request : Str, Str, Str -> Str
	rename_request = |workspace_id, name, request_id| Json.to_str({ type: "session", message: { type: "workspace.title.set.request", workspaceId: workspace_id, title: name, requestId: request_id } })

	## Pins or unpins a workspace. Paseo answers with a
	## `workspace.pin.set.response` (see `Paseo.accepted`).
	pin_request : Str, Bool, Str -> Str
	pin_request = |workspace_id, pinned, request_id| Json.to_str({ type: "session", message: { type: "workspace.pin.set.request", workspaceId: workspace_id, pinned, requestId: request_id } })

	## Archives a workspace: Paseo lists it no more. It answers with an
	## `archive_workspace_response` (see `archived`).
	archive_request : Str, Str -> Str
	archive_request = |workspace_id, request_id| Json.to_str({ type: "session", message: { type: "archive_workspace_request", workspaceId: workspace_id, requestId: request_id } })

	## Whether the `archive_workspace_response` to `request_id` says the
	## workspace was archived, or why not.
	archived : Str, Str -> Try({}, [OtherMessage, Refused(Str), InvalidJson(Str), MissingRequiredField(Str)])
	archived = |text, request_id| {
		answered : Try({ message : { payload : { error : Try(Str, [Null]) } } }, _)
		answered = Json.parser_camel()(Paseo.write_answer(text, "archive_workspace_response", request_id)?)
		match answered?.message.payload.error {
			Ok(reason) => Err(Refused(reason))
			Err(Null) => Ok({})
		}
	}

	## Renames a project, or gives it back the name Paseo derives with "".
	## Paseo answers with a `project.rename.response` (see `Paseo.accepted`).
	rename_project_request : Str, Str, Str -> Str
	rename_project_request = |project_id, name, request_id| Json.to_str({ type: "session", message: { type: "project.rename.request", projectId: project_id, customName: name, requestId: request_id } })
}

workspace : PaseoWorkspaces.Descriptor -> Workspaces.Workspace
workspace = |shown| {
	is_git = shown.project_kind == "git"
	runtime_branch = shown.git_runtime.map_ok(|runtime| runtime.map_ok(|known| known.current_branch ?? Err(Null)) ?? Err(Null)) ?? Err(Null)
	placed_branch = shown.project.map_ok(|placed| placed.checkout.current_branch ?? Err(Null)) ?? Err(Null)
	branch =
		match (is_git, runtime_branch, placed_branch) {
			(Bool.False, _, _) => NotGit
			(_, Ok(name), _) => Branch(name)
			(_, _, Ok(name)) => Branch(name)
			_ => Detached
		}
	kind =
		match shown.workspace_kind {
			"worktree" => Worktree
			"directory" => Directory
			_ => if (is_git) Checkout else Directory
		}
	{
		id: shown.id,
		provider: "paseo",
		project_id: shown.project_id,
		name: shown.name,
		directory: shown.workspace_directory ?? shown.project_root_path,
		kind,
		branch,
		state: Idle,
		dirty: shown.git_runtime.map_ok(|runtime| runtime.map_ok(|known| known.is_dirty.map_ok(|dirty| dirty ?? Bool.False) ?? Bool.False) ?? Bool.False) ?? Bool.False,
		changes: shown.diff_stat.map_ok(|stat| stat.map_ok(|counts| Counted(counts)) ?? Uncounted) ?? Uncounted,
		pinned: shown.pinned_at.map_ok(|pinned| pinned.is_ok()) ?? Bool.False,
		labels: shown.labels ?? [],
		session_ids: [],
	}
}

# Synthetic fixtures in Paseo's shapes.

descriptor : Str -> Str
descriptor = |fields|
	\\{"projectId":"p1","projectDisplayName":"app","projectRootPath":"/work/app","archivingAt":null,"status":"running","statusEnteredAt":null,"activityAt":null,"scripts":[],"githubRuntime":{"featuresEnabled":true,"pullRequest":null},${fields}}

expect {
	worktree = descriptor(
		\\"id":"w1","workspaceDirectory":"/work/app-fix","worktreeSlug":"app-fix","projectKind":"git","workspaceKind":"worktree","name":"fix-login","title":null,"pinnedAt":"2026-01-01T00:00:00.000Z","labels":["auth"],"diffStat":{"additions":3,"deletions":1},"gitRuntime":{"currentBranch":"fix-login","remoteUrl":null,"isPaseoOwnedWorktree":true,"isDirty":true,"aheadBehind":null}
	)
	looked_at_later = descriptor(
		\\"id":"w2","projectKind":"git","workspaceKind":"local_checkout","name":"main","project":{"projectKey":"p1","projectName":"app","checkout":{"cwd":"/work/app","isGit":true,"currentBranch":"main","remoteUrl":null,"isPaseoOwnedWorktree":false,"mainRepoRoot":null}}
	)
	plain = "{\"id\":\"w3\",\"projectId\":\"p2\",\"projectDisplayName\":\"notes\",\"projectRootPath\":\"/notes\",\"workspaceDirectory\":\"/notes\",\"projectKind\":\"non_git\",\"workspaceKind\":\"local_checkout\",\"name\":\"notes\",\"status\":\"done\",\"activityAt\":null,\"diffStat\":null,\"gitRuntime\":null}"
	empty = "{\"projectId\":\"p3\",\"projectDisplayName\":\"old\",\"projectRootPath\":\"/old\",\"projectKind\":\"git\"}"
	text = "{\"type\":\"session\",\"message\":{\"type\":\"fetch_workspaces_response\",\"payload\":{\"requestId\":\"r1\",\"entries\":[${worktree},${looked_at_later},${plain}],\"emptyProjects\":[${empty}],\"pageInfo\":{\"nextCursor\":null,\"prevCursor\":null,\"hasMore\":false}}}}"
	none = { id: "", provider: "paseo", project_id: "p1", name: "", directory: "/work/app", kind: Checkout, branch: Detached, state: Idle, dirty: Bool.False, changes: Uncounted, pinned: Bool.False, labels: [], session_ids: [] }
	PaseoWorkspaces.answer(text, "r1")
		== Ok({
			projects: [{ id: "p1", provider: "paseo", name: "app", directory: "/work/app" }, { id: "p2", provider: "paseo", name: "notes", directory: "/notes" }, { id: "p3", provider: "paseo", name: "old", directory: "/old" }],
			workspaces: [
				{ ..none, id: "w1", name: "fix-login", directory: "/work/app-fix", kind: Worktree, branch: Branch("fix-login"), dirty: Bool.True, changes: Counted({ additions: 3, deletions: 1 }), pinned: Bool.True, labels: ["auth"] },
				{ ..none, id: "w2", name: "main", branch: Branch("main") },
				{ ..none, id: "w3", project_id: "p2", name: "notes", directory: "/notes", kind: Directory, branch: NotGit },
			],
		})
}

expect PaseoWorkspaces.answer("{\"type\":\"session\",\"message\":{\"type\":\"rpc_error\",\"payload\":{\"requestId\":\"r1\",\"requestType\":\"fetch_workspaces_request\",\"error\":\"boom\"}}}", "r1").map_ok(|_| {}) == Err(OtherMessage)

expect {
	project = { id: "p1", provider: "paseo", name: "app", directory: "/work/app" }
	checkout = PaseoWorkspaces.create_request({ workspace_id: "wks_0123456789abcdef", project, kind: Checkout, branch: Err(Missing), request_id: "r1" })
	worktree = PaseoWorkspaces.create_request({ workspace_id: "wks_0123456789abcdef", project, kind: Worktree, branch: Ok("docs"), request_id: "r1" })
	checkout.contains("\"source\":{\"kind\":\"directory\",\"path\":\"/work/app\",\"projectId\":\"p1\"}") and worktree.contains("\"source\":{\"action\":\"branch-off\",\"branchName\":\"docs\",\"cwd\":\"/work/app\",\"kind\":\"worktree\",\"projectId\":\"p1\"}")
}

expect PaseoWorkspaces.created("{\"type\":\"session\",\"message\":{\"type\":\"workspace.create.response\",\"payload\":{\"requestId\":\"r1\",\"workspace\":{\"id\":\"wks_0123456789abcdef\"},\"setupTerminalId\":null,\"error\":null}}}", "r1") == Ok("wks_0123456789abcdef")

expect {
	answer = |payload| "{\"type\":\"session\",\"message\":{\"type\":\"open_project_response\",\"payload\":{\"requestId\":\"r1\",${payload}}}}"
	written = PaseoWorkspaces.open_request("/srv/office", "r1") == "{\"message\":{\"cwd\":\"/srv/office\",\"requestId\":\"r1\",\"type\":\"open_project_request\"},\"type\":\"session\"}"
	opened = PaseoWorkspaces.opened(answer("\"workspace\":{\"id\":\"wks_0123456789abcdef\",\"projectId\":\"office\"},\"error\":null"), "r1") == Ok("wks_0123456789abcdef")
	missing = PaseoWorkspaces.opened(answer("\"workspace\":null,\"error\":\"Directory not found: /srv/nope\",\"errorCode\":\"directory_not_found\""), "r1") == Err(Refused("Directory not found: /srv/nope"))
	written and opened and missing
}

expect {
	writes = [PaseoWorkspaces.rename_request("w1", "Login", "r1"), PaseoWorkspaces.pin_request("w1", Bool.True, "r1"), PaseoWorkspaces.archive_request("w1", "r1"), PaseoWorkspaces.rename_project_request("p1", "", "r1")]
	writes
		== [
			"{\"message\":{\"requestId\":\"r1\",\"title\":\"Login\",\"type\":\"workspace.title.set.request\",\"workspaceId\":\"w1\"},\"type\":\"session\"}",
			"{\"message\":{\"pinned\":true,\"requestId\":\"r1\",\"type\":\"workspace.pin.set.request\",\"workspaceId\":\"w1\"},\"type\":\"session\"}",
			"{\"message\":{\"requestId\":\"r1\",\"type\":\"archive_workspace_request\",\"workspaceId\":\"w1\"},\"type\":\"session\"}",
			"{\"message\":{\"customName\":\"\",\"projectId\":\"p1\",\"requestId\":\"r1\",\"type\":\"project.rename.request\"},\"type\":\"session\"}",
		]
}

expect {
	answer = |error| "{\"type\":\"session\",\"message\":{\"type\":\"archive_workspace_response\",\"payload\":{\"requestId\":\"r1\",\"workspaceId\":\"w1\",\"archivedAt\":null,\"error\":${error}}}}"
	pinned = "{\"type\":\"session\",\"message\":{\"type\":\"workspace.pin.set.response\",\"payload\":{\"requestId\":\"r1\",\"workspaceId\":\"w1\",\"accepted\":true,\"pinnedAt\":\"2026-01-01T00:00:00.000Z\",\"error\":null}}}"
	PaseoWorkspaces.archived(answer("null"), "r1") == Ok({}) and PaseoWorkspaces.archived(answer("\"Workspace not found\""), "r1") == Err(Refused("Workspace not found")) and Paseo.accepted(pinned, "workspace.pin.set.response", "r1") == Ok({})
}
