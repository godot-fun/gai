class_name DataMigrationManager
extends RefCounted

## Moves the previous installation's `cloud/` folder into the current one.
##
## The shared data folder ([method Workspace.get_shared_data_dir]) is anchored to the app directory,
## so moving the application loses `cloud/`. Caches and checkpoints rebuild themselves and stay
## behind. This class remembers the previous app directory in a machine-level record
## ([DataMigrationMarker]), asks once, copies `cloud/` next to its target as `cloud.gai_copied`,
## replaces the target with it and restarts, so the next process reads the migrated settings instead
## of the empty ones loaded at startup.
##
## Nothing staged is ever applied by a later start: this process already loaded [Setting] from the
## pre-migration folder and would save that state back over the migrated one. The source is only
## copied, never moved, so [method bootstrap] throws a staged copy away and asks again instead —
## one more click is cheaper than trusting a copy across a crash.

const ERROR_COPY := "agent.data_migration.error_copy"
const ERROR_REPLACE := "agent.data_migration.error_replace"

## Transient folders `cloud/` turns into; every one of them is cleaned up instead of kept.
const TEMP_COPYING_SUFFIX := ".gai_copying"
const TEMP_COPIED_SUFFIX := ".gai_copied"
const TEMP_REPLACED_SUFFIX := ".gai_replaced"
const TEMP_SUFFIXES: Array[String] = [TEMP_COPYING_SUFFIX, TEMP_COPIED_SUFFIX, TEMP_REPLACED_SUFFIX]

## This machine's marker, read once here and written back through [method DataMigrationMarker.save].
static var marker := DataMigrationMarker.load()


# ---------------------------------------------------------------------------
# Staging paths
# ---------------------------------------------------------------------------

## Finished copy of `cloud/`, waiting to replace its target. The suffix only appears after the copy
## completed, so its presence means the replace can run.
static func copied_path(target_data_dir: String) -> String:
	var cloud_path := target_data_dir.path_join(Workspace.CLOUD_SUBDIR)
	return cloud_path.get_base_dir().path_join(cloud_path.get_file() + TEMP_COPIED_SUFFIX)


## In-progress copy of `cloud/`; renamed to [method copied_path] once complete, cleaned up instead of
## used when the process dies.
static func copying_path(target_data_dir: String) -> String:
	var cloud_path := target_data_dir.path_join(Workspace.CLOUD_SUBDIR)
	return cloud_path.get_base_dir().path_join(cloud_path.get_file() + TEMP_COPYING_SUFFIX)


## Target folder moved aside by the replace, kept for the short window between the two renames. The
## unique id means an older copy is never overwritten before the replace succeeds.
static func replaced_path(target_data_dir: String) -> String:
	var cloud_path := target_data_dir.path_join(Workspace.CLOUD_SUBDIR)
	var name := cloud_path.get_file() + TEMP_REPLACED_SUFFIX + "_" + str(IdUtils.uuid())
	return cloud_path.get_base_dir().path_join(name)


## Removes every [constant TEMP_SUFFIXES] folder under [param target_data_dir]. A staged copy is
## always a duplicate of a source that still exists, so dropping it costs a re-copy, never data.
static func cleanup_temp_dirs(target_data_dir: String) -> void:
	for path: String in FileUtils.get_all_directories_in_folder(target_data_dir, true):
		for suffix: String in TEMP_SUFFIXES:
			if not path.get_file().contains(suffix):
				continue
			FileUtils.delete_file_or_directory(path)
			break
	pass


# ---------------------------------------------------------------------------
# Source
# ---------------------------------------------------------------------------

## Resolves the folder picked in the window to the data folder holding `cloud/`; the pick may be the
## app folder or its data folder.
static func resolve_source_root(raw: String) -> String:
	var path := FileUtils.normalize_path(raw)
	# `DirAccess` treats an empty path as the current folder, so a cleared field must not resolve.
	if path.is_empty() or not FileUtils.exists(path):
		return StringUtils.EMPTY
	var nested := path.path_join(Workspace.data_dir)
	return nested if FileUtils.exists(nested) else path


# ---------------------------------------------------------------------------
# Copy and replace
# ---------------------------------------------------------------------------

## Copies `cloud/` from the data folder [param source] into the shared data folder and replaces the
## target with it. The copied suffix is only written after the copy completed, so a crash in between
## is finished by [method bootstrap]. The caller checks the source first; returns an error key, empty
## when the migration went through.
static func async_migrate(source: String) -> String:
	var target_data_dir := Workspace.get_shared_data_dir()
	cleanup_temp_dirs(target_data_dir)
	var source_dir := source.path_join(Workspace.CLOUD_SUBDIR)
	var copying_dir := copying_path(target_data_dir)
	var copied_dir := copied_path(target_data_dir)
	var copy_result: Variant = await ExecutorHelper.async_execute_pooled(func() -> Error: return FileUtils.copy(source_dir, copying_dir))
	# The suffix is the readiness flag, so a half-copied folder never gets the copied name.
	var promoted: bool = copy_result == OK and DirAccess.rename_absolute(copying_dir, copied_dir) == OK
	if promoted:
		# A failed replace leaves nothing behind that a later start would pick up.
		return finish_migration()
	Log.error("data migration copy failed error:[{}]", copy_result)
	FileUtils.delete_file_or_directory(copying_dir)
	FileUtils.delete_file_or_directory(copied_dir)
	return ERROR_COPY


## Puts the copied `cloud/` in place of the shared data folder's own and settles the marker, so the
## next start neither asks again nor restarts. The caller quits right after, which is what keeps the
## pre-migration state in memory from reaching the migrated folder. Returns an error key, empty when
## the target is in place.
static func finish_migration() -> String:
	var copied_dir := copied_path(Workspace.get_shared_data_dir())
	if not FileUtils.exists(copied_dir):
		return StringUtils.EMPTY
	var cloud_dir := Workspace.get_shared_data_dir().path_join(Workspace.CLOUD_SUBDIR)
	# 1. Move the live folder aside; an older copy gets a fresh name.
	var replaced := StringUtils.EMPTY
	var aside_ok := true
	if FileUtils.exists(cloud_dir):
		replaced = replaced_path(Workspace.get_shared_data_dir())
		aside_ok = DirAccess.rename_absolute(cloud_dir, replaced) == OK
	# 2. Promote the copied folder.
	var promoted: bool = aside_ok and DirAccess.rename_absolute(copied_dir, cloud_dir) == OK
	if not promoted:
		# Put the live folder back when the promote failed after it was moved aside.
		if not replaced.is_empty() and FileUtils.exists(replaced) and not FileUtils.exists(cloud_dir):
			DirAccess.rename_absolute(replaced, cloud_dir)
		Log.error("data migration failed errors:[{}]", ERROR_REPLACE)
		return ERROR_REPLACE
	# 3. The replace already succeeded; a failed delete only leaves cleanup for the next start.
	if not replaced.is_empty():
		FileUtils.delete_file_or_directory(replaced)
	marker.current = Workspace.get_app_dir()
	marker.save()
	Log.info("data migration finished")
	return StringUtils.EMPTY


# ---------------------------------------------------------------------------
# Startup
# ---------------------------------------------------------------------------

## Settles what the last run left behind, then decides whether to ask about a migration. Runs first
## thing in [method Agent._ready]; only the window itself is delayed, so startup carries on while it
## waits.
static func bootstrap() -> void:
	# Only a release installation carries user data worth carrying over; a development run neither
	# asks nor records itself.
	if Engine.is_editor_hint() or OSUtils.is_headless() or not OSUtils.is_release():
		return
	# A crashed run leaves only staged copies behind, and every one of them duplicates a source that
	# still exists, so dropping them costs a re-copy while applying them costs the migrated settings.
	cleanup_temp_dirs(Workspace.get_shared_data_dir())
	# The app folder that ran last is worth offering while it holds data and was not rejected; until
	# this start records the running app, [member DataMigrationMarker.current] is that folder.
	var source := marker.current
	var cloud_dir := source.path_join(Workspace.data_dir).path_join(Workspace.CLOUD_SUBDIR)
	var worth_asking := (not source.is_empty()
			and not FileUtils.is_same_path(source, Workspace.get_app_dir())
			and not FileUtils.is_same_path(source, marker.rejected)
			and not FileUtils.get_all_files_in_folder(cloud_dir, true).is_empty())
	if not worth_asking:
		marker.current = Workspace.get_app_dir()
		marker.save()
		return
	# Crude but effective: I18n and the UI tree need a moment before a window can be presented.
	await ThreadUtils.async_sleep(TimeUtils.MILLIS_PER_SECOND)
	DataMigrationWindow.show_window()
	pass


## Records a refusal for the folder [method bootstrap] raised; it is not offered again automatically.
static func reject() -> void:
	marker.rejected = marker.current
	marker.current = Workspace.get_app_dir()
	marker.save()
	pass
