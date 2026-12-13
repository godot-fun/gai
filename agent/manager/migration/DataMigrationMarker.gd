class_name DataMigrationMarker
extends RefCounted

## The machine-local record in `user://`: the app folder that ran last and the rejected one.

## Where the record lives; outside the app dir so it survives moves.
const FILE_PATH := "user://data_migration_marker.json"

## App folder of the installation that ran last; the running one once a start settles it, the
## previous one until then.
var current := StringUtils.EMPTY
## App folder the user rejected; empty when nothing was rejected.
var rejected := StringUtils.EMPTY


## Missing or unreadable content falls back to an empty record.
static func load() -> DataMigrationMarker:
	if not FileAccess.file_exists(FILE_PATH):
		return DataMigrationMarker.new()
	var parsed: Variant = JsonUtils.json_to_object(FileUtils.read_file_to_string(FILE_PATH), DataMigrationMarker)
	if parsed is not DataMigrationMarker:
		return DataMigrationMarker.new()
	return parsed as DataMigrationMarker


func save() -> Error:
	return FileUtils.write_string_to_file(FILE_PATH, JsonUtils.object_to_json(self))

