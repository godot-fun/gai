class_name DataMigrationMarker
extends RefCounted

## The machine-local record: the app folder that ran last and the rejected one.
##
## The record has to outlive the app folder it describes, so it sits in [method OSUtils.get_app_data_dir]
## rather than under `user://`, which the launcher redirects into that same app folder.

const FILE_NAME := "data_migration_marker.json"

## Where the record lives, resolved once at load. A variable rather than a constant so tests can point
## it at a throwaway file.
static var file_path := OSUtils.get_app_data_dir(FILE_NAME)

## App folder of the installation that ran last; the running one once a start settles it, the
## previous one until then.
var current := StringUtils.EMPTY
## App folder the user rejected; empty when nothing was rejected.
var rejected := StringUtils.EMPTY


## Missing or unreadable content falls back to an empty record.
static func load() -> DataMigrationMarker:
	if not FileAccess.file_exists(file_path):
		return DataMigrationMarker.new()
	var parsed: Variant = JsonUtils.json_to_object(FileUtils.read_file_to_string(file_path), DataMigrationMarker)
	if parsed is not DataMigrationMarker:
		return DataMigrationMarker.new()
	return parsed as DataMigrationMarker


func save() -> Error:
	var error := FileUtils.write_string_to_file(file_path, JsonUtils.object_to_json(self))
	if error != OK:
		# Only costs a repeated question or a forgotten rejection, so it must not fail the caller.
		Log.error("data migration marker save failed path:[{}] error:[{}]", file_path, error)
	return error
