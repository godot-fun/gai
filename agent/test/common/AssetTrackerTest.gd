extends RefCounted

## AssetTracker — the media report a run appends when it added or removed asset files.

const WORKSPACE_DIR := "user://asset_tracker_workspace"


static func classify_test() -> void:
	assert(AssetTracker.classify("hero.PNG") == AssetTracker.CATEGORY_IMAGE)
	assert(AssetTracker.classify("hero.glb") == AssetTracker.CATEGORY_3D)
	assert(AssetTracker.classify("volume.bgeo.sc") == AssetTracker.CATEGORY_3D)
	assert(AssetTracker.classify("boom.wav") == AssetTracker.CATEGORY_RESOURCE)
	assert(AssetTracker.classify("voice.aiff") == AssetTracker.CATEGORY_RESOURCE)
	assert(AssetTracker.classify("voice.caf") == AssetTracker.CATEGORY_RESOURCE)
	assert(AssetTracker.classify("score.midi") == AssetTracker.CATEGORY_RESOURCE)
	# Godot's sidecar belongs to the asset, and TypeScript is source code rather than MPEG-TS media.
	assert(AssetTracker.classify("hero.png.import") == StringUtils.EMPTY)
	assert(AssetTracker.classify("web/src/api.ts") == StringUtils.EMPTY)
	assert(AssetTracker.classify("main.gd") == StringUtils.EMPTY)
	pass


## One run: the start inventory is captured on start, and the stop handler turns the difference into a chat
## entry. Code the agent edited stays out of it — that is the diff's job.
static func run_reports_only_asset_changes_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	var workspace := open_workspace(WORKSPACE_DIR)
	var session := AgentSessionStore.create_session()
	FileUtils.write_string_to_file(workspace.path_join("old.png"), "x")
	FileUtils.write_string_to_file(workspace.path_join("gone.glb"), "x")
	FileUtils.write_string_to_file(workspace.path_join("main.gd"), "print(1)")
	await AssetTracker.on_agent_start(session.id)

	FileUtils.write_string_to_file(workspace.path_join("new.png"), "x")
	FileUtils.write_string_to_file(workspace.path_join("new.wav"), "x")
	DirAccess.remove_absolute(workspace.path_join("old.png"))
	DirAccess.remove_absolute(workspace.path_join("gone.glb"))
	FileUtils.write_string_to_file(workspace.path_join("main.gd"), "print(2)")
	await AssetTracker.on_session_stop(session.id, StringUtils.EMPTY)

	# Images first, then the other media; additions before removals inside one category.
	var expected := PackedStringArray([
		"image\tadded\tnew.png",
		"image\tremoved\told.png",
		"3d\tremoved\tgone.glb",
		"resource\tadded\tnew.wav",
	])
	var entry: ChatEntry = session.chat_entries.back()
	assert(entry.kind == ChatEntry.KIND_ASSET_DIFF)
	assert(entry.body == FileUtils.NEWLINE_LF.join(expected))
	assert(AssetTracker.assets.is_empty())
	close_workspace(session, previous_workspace)
	pass


## A run whose inventory did not change adds no entry, and a run without a start inventory (the application
## restarted mid-run) reports nothing instead of claiming every asset was added.
static func run_without_changes_or_start_inventory_adds_no_entry_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	var workspace := open_workspace(WORKSPACE_DIR)
	var session := AgentSessionStore.create_session()
	FileUtils.write_string_to_file(workspace.path_join("keep.png"), "x")
	await AssetTracker.on_agent_start(session.id)
	await AssetTracker.on_session_stop(session.id, StringUtils.EMPTY)
	assert(session.chat_entries.is_empty())

	await AssetTracker.on_session_stop(session.id, "stopped")
	assert(session.chat_entries.is_empty())
	close_workspace(session, previous_workspace)
	pass


static func open_workspace(dir: String) -> String:
	var workspace := FileUtils.normalize_path(ProjectSettings.globalize_path(dir))
	FileUtils.delete_file_or_directory(workspace)
	DirAccess.make_dir_recursive_absolute(workspace)
	assert(Workspace.set_workspace_dir(workspace))
	return workspace


## Restores the workspace root but leaves the folder behind: app background work may still touch it, and a
## deleted workspace races with it. The next test recreates it from scratch.
static func close_workspace(session: AgentSession, previous_workspace: String) -> void:
	AgentSessionStore.delete_session(session.id)
	Workspace.set_workspace_dir(previous_workspace)
	pass


## The project's own ignore file decides what is reported, and the app's media rules stay out of the walk.
static func workspace_gitignore_hides_assets_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	var workspace := open_workspace(WORKSPACE_DIR)
	FileUtils.write_string_to_file(workspace.path_join("keep.png"), "x")
	FileUtils.write_string_to_file(workspace.path_join("ignored.png"), "x")
	DirAccess.make_dir_recursive_absolute(workspace.path_join("build"))
	FileUtils.write_string_to_file(workspace.path_join("build/generated.glb"), "x")
	FileUtils.write_string_to_file(workspace.path_join(".gitignore"), "ignored.png\nbuild/\n.git/\n")
	DirAccess.make_dir_recursive_absolute(workspace.path_join(".git"))
	FileUtils.write_string_to_file(workspace.path_join(".git/logo.png"), "x")

	var assets := await AssetTracker.async_scan()
	assert(assets.has("keep.png"))
	assert(not assets.has("ignored.png"))
	assert(not assets.has("build/generated.glb"))
	# Repository metadata is pruned by the same rules, once the ignore file names it.
	assert(not assets.has(".git/logo.png"))

	# Only the project's own ignore file feeds the walk.
	assert(AssetTracker.ignore_rules().has("ignored.png"))
	assert(not AssetTracker.ignore_rules().has("*.png"))
	Workspace.set_workspace_dir(previous_workspace)
	FileUtils.delete_file_or_directory(workspace)
	pass


## Every session shares one start inventory: a run that starts while another is in flight reuses the scan, and
## only the run that leaves last reports — for the workspace, not for one session.
static func overlapping_runs_share_one_start_inventory_test() -> void:
	var previous_workspace := Workspace.get_workspace_dir()
	var workspace := open_workspace(WORKSPACE_DIR)
	var first := AgentSessionStore.create_session()
	var second := AgentSessionStore.create_session()
	FileUtils.write_string_to_file(workspace.path_join("keep.png"), "x")
	RuntimeManager.get_or_create_runtime(first.id)
	await AssetTracker.on_agent_start(first.id)
	assert(not AssetTracker.assets.is_empty())

	RuntimeManager.get_or_create_runtime(second.id)
	await AssetTracker.on_agent_start(second.id)
	FileUtils.write_string_to_file(workspace.path_join("shared.glb"), "x")

	# The first run leaves while the second is still in flight: the group is not over yet.
	RuntimeManager.remove_runtime(first.id)
	await AssetTracker.on_session_stop(first.id, StringUtils.EMPTY)
	assert(first.chat_entries.is_empty())
	assert(not AssetTracker.assets.is_empty())

	RuntimeManager.remove_runtime(second.id)
	await AssetTracker.on_session_stop(second.id, StringUtils.EMPTY)
	assert(second.chat_entries.back().body.contains("3d\tadded\tshared.glb"))
	assert(AssetTracker.assets.is_empty())
	AgentSessionStore.delete_session(first.id)
	close_workspace(second, previous_workspace)
	pass
