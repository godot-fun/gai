class_name GitCheckpointManager
extends Object

## Workspace snapshots for chat revert — four shadow Git repositories under the agent data
## folder (`Workspace.get_workspace_data_dir(CHECKPOINTS_SUBDIR)`).
##
## Every command uses an isolated [GitUtils.Git] context, so the user's own repository is never
## read or written. A snapshot is taken before each user turn and reverting restores that state.
const CHECKPOINTS_SUBDIR := "checkpoints"
const CHECKPOINT_REPO_SHARD_COUNT := 4
const SHALLOW_FILE := "shallow"
const COMMIT_MESSAGE := "gai checkpoint message"
const MAX_CHECKPOINTS := 64
const CHECKPOINTS_AFTER_CLEANUP := 32


static func _static_init() -> void:
	async_cleanup()
	pass

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

static func create_git_context(session_id: int) -> GitHelper.Git:
	var workspace := Workspace.get_workspace_dir()
	var repo_shard_index := posmod(session_id, CHECKPOINT_REPO_SHARD_COUNT)
	var git_dir := Workspace.get_workspace_data_dir(CHECKPOINTS_SUBDIR).path_join(str(repo_shard_index))
	return GitHelper.Git.new(git_dir, workspace)


## Brings the shadow repository's `info/exclude` in line with [member GitIgnore.ignore_rules].
static func ensure_exclude_file(git_dir: String) -> void:
	GitIgnore.refresh_ignore_rules()
	var exclude_path := git_dir.path_join("info/exclude")
	var exclude_rules := StringBuilder.new(GitIgnore.ignore_rules).build_joined(FileUtils.NEWLINE_LF) + FileUtils.NEWLINE_LF
	if FileUtils.read_file_to_string(exclude_path) == exclude_rules:
		return
	var write_error := FileUtils.write_string_to_file(exclude_path, exclude_rules)
	if write_error != OK:
		Log.error("agent checkpoint exclude write failed path:[{}] error:[{}]", exclude_path, error_string(write_error))
	pass


static func async_ensure_repo(git: GitHelper.Git) -> Error:
	var git_dir := git.git_dir
	# A killed Git process leaves `*.lock` files behind; the shadow repository is ours alone, so drop
	# them before use and a crashed snapshot never blocks the next command.
	await GitHelper.async_clear_stale_locks(git_dir)
	if DirAccess.dir_exists_absolute(git_dir):
		# Supplying --work-tree makes Git report false even for a valid bare repository.
		var check := await git.async_is_bare()
		if check.exit_code == 0 and check.output.build_string().strip_edges() == "true":
			return OK
		# A missing Git executable is an environment failure, not repository corruption.
		if check.exit_code < 0:
			Log.error("agent checkpoint validation failed to start git:[{}]", check.output.build_string())
			return ERR_UNAVAILABLE
		Log.error("agent checkpoint repository is invalid, recreating:[{}]", check.output.build_string())
		var remove_error := remove_checkpoint_repo(git_dir)
		if remove_error != OK:
			return remove_error
	var mkdir_error := DirAccess.make_dir_recursive_absolute(git_dir.get_base_dir())
	if mkdir_error != OK:
		Log.error("agent checkpoint parent directory create failed path:[{}] error:[{}]", git_dir.get_base_dir(), mkdir_error)
		return mkdir_error
	var init := await git.async_init_bare()
	if init.exit_code != 0:
		Log.error("agent checkpoint init failed:[{}]", init.output.build_string())
		return ERR_CANT_CREATE
	ensure_exclude_file(git_dir)
	return OK


## Deletes only the exact shadow repository path after validation has declared it invalid.
static func remove_checkpoint_repo(git_dir: String) -> Error:
	var checkpoints_dir := Workspace.get_workspace_data_dir(CHECKPOINTS_SUBDIR).simplify_path()
	var relative_path := git_dir.simplify_path().trim_prefix(checkpoints_dir + "/")
	if not relative_path.is_valid_int() or int(relative_path) < 0 or int(relative_path) >= CHECKPOINT_REPO_SHARD_COUNT:
		Log.error("agent checkpoint refused unexpected delete path:[{}]", git_dir)
		return ERR_INVALID_PARAMETER
	var error := FileUtils.delete_file_or_directory(git_dir)
	if error != OK:
		Log.error("agent checkpoint repository delete failed:[{}] error:[{}]", git_dir, error_string(error))
	return error


static func async_stage_workspace(git: GitHelper.Git) -> Error:
	var add := await git.async_stage_all()
	if add.exit_code == 0:
		return OK
	Log.error("agent checkpoint stage failed:[{}]", add.output.build_string())
	return ERR_CANT_CREATE


# ---------------------------------------------------------------------------
# Snapshot / restore
# ---------------------------------------------------------------------------

## Commits the current workspace state and returns the commit id; empty when unavailable.
static func async_snapshot(session_id: int) -> String:
	var git := create_git_context(session_id)
	var repo_error := await async_ensure_repo(git)
	if repo_error != OK:
		return StringUtils.EMPTY
	var stage_error := await async_stage_workspace(git)
	if stage_error != OK:
		return StringUtils.EMPTY
	var previous_head := await git.async_get_head()
	if previous_head.exit_code == 0:
		var diff := await git.async_has_staged_changes()
		if diff.exit_code == 0:
			return previous_head.output.build_string().strip_edges()
		if diff.exit_code > 1:
			Log.error("agent checkpoint tree comparison failed:[{}]", diff.output.build_string())
			return StringUtils.EMPTY
	var commit := await git.async_commit(COMMIT_MESSAGE)
	if commit.exit_code != 0:
		Log.error("agent checkpoint commit failed:[{}]", commit.output.build_string())
		return StringUtils.EMPTY
	var head := await git.async_get_head()
	if head.exit_code != 0:
		Log.error("agent checkpoint head lookup failed:[{}]", head.output.build_string())
		return StringUtils.EMPTY
	var sha := head.output.build_string().strip_edges()
	return sha


## At startup, trims every repository exceeding [constant MAX_CHECKPOINTS].
static func async_cleanup() -> void:
	var workspace := Workspace.get_workspace_dir()
	for repo_shard_index in range(CHECKPOINT_REPO_SHARD_COUNT):
		var git_dir := Workspace.get_workspace_data_dir(CHECKPOINTS_SUBDIR).path_join(str(repo_shard_index))
		var git := GitHelper.Git.new(git_dir, workspace)
		var repo_error := await async_ensure_repo(git)
		if repo_error != OK:
			continue
		ensure_exclude_file(git_dir)
		var history := await git.async_list_commits(MAX_CHECKPOINTS + 1)
		if history.exit_code != 0:
			# An initialized repository without its first commit has nothing to clean.
			continue
		var commits := history.output.build_string().strip_edges().split(FileUtils.NEWLINE_LF, false)
		if commits.size() > MAX_CHECKPOINTS:
			var boundary := commits[CHECKPOINTS_AFTER_CLEANUP - 1].strip_edges()
			if FileUtils.write_string_to_file(git.git_dir.path_join(SHALLOW_FILE), boundary + FileUtils.NEWLINE_LF) != OK:
				Log.error("agent checkpoint shallow boundary write failed:[{}]", boundary)
				continue
		var reflog := await git.async_expire_reflogs()
		if reflog.exit_code != 0:
			Log.error("agent checkpoint reflog cleanup failed:[{}]", reflog.output.build_string())
			continue
		var gc := await git.async_gc_prune_now()
		if gc.exit_code != 0:
			Log.error("agent checkpoint gc failed:[{}]", gc.output.build_string())
	pass


## Reverts the workspace to [param sha]: files changed since then are put back, files created since are removed.
## Returns an error when Git cannot complete the restore; callers must keep chat history intact on failure.
static func async_restore(session_id: int, sha: String) -> Error:
	if StringUtils.is_blank(sha):
		return ERR_INVALID_PARAMETER
	var git := create_git_context(session_id)
	var repo_error := await async_ensure_repo(git)
	if repo_error != OK:
		return repo_error
	var stage_error := await async_stage_workspace(git)
	if stage_error != OK:
		return stage_error
	var diff := await git.async_get_staged_name_status(sha)
	if diff.exit_code != 0:
		Log.error("agent checkpoint restore diff failed:[{}]", diff.output.build_string())
		return ERR_FILE_CANT_READ
	# Added / copied / renamed targets did not exist at the checkpoint — revert removes them.
	var removed := PackedStringArray()
	for line in diff.output.build_string().split(FileUtils.NEWLINE_LF, false):
		var parts := line.split("\t", false)
		if parts.size() < 2:
			continue
		var status := parts[0].strip_edges()
		if status.begins_with("A") or status.begins_with("C") or status.begins_with("R"):
			removed.append(parts[parts.size() - 1].strip_edges())
	# `:/` is the worktree root regardless of the process working directory.
	var checkout := await git.async_checkout_tree(sha)
	if checkout.exit_code != 0:
		Log.error("agent checkpoint restore checkout failed:[{}]", checkout.output.build_string())
		return ERR_CANT_CREATE
	for path in removed:
		var absolute_path := Workspace.get_workspace_dir().path_join(path)
		if not FileAccess.file_exists(absolute_path):
			continue
		var error := DirAccess.remove_absolute(absolute_path)
		if error != OK:
			Log.error("agent checkpoint restore delete failed path:[{}] error:[{}]", absolute_path, error)
			return error
	return OK
