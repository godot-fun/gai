extends RefCounted

## The chat that was open when the app closed comes back on boot, and a record that no longer
## resolves — unlisted id, deleted file, an index written before the field existed — falls back to
## the first listed session.

const RESTORE_DIR := "user://session_restore"


# ---------------------------------------------------------------------------
# Boot
# ---------------------------------------------------------------------------

func boot_restores_the_open_session_test() -> void:
	var rig := begin("open", 12, [11, 12, 13], [11, 12, 13])
	AgentSessionManager.select_default_session()
	assert(AgentSessionManager.active_session_id == 12)
	end(rig)
	pass


## The open chat wins even over the first pinned entry, which is not in this list.
func boot_restores_a_pinned_open_session_test() -> void:
	var rig := begin("open_pinned", 22, [21], [21, 22])
	var pinned := AgentSessionIndexes.SessionIndex.new()
	pinned.id = 22
	pinned.title = "chat 22"
	AgentSessionManager.session_indexes.pinned_indexes.append(pinned)
	AgentSessionManager.select_default_session()
	assert(AgentSessionManager.active_session_id == 22)
	end(rig)
	pass


func boot_falls_back_when_the_recorded_session_is_not_listed_test() -> void:
	var rig := begin("unlisted", 12, [11, 13], [11, 12, 13])
	AgentSessionManager.select_default_session()
	assert(AgentSessionManager.active_session_id == 11)
	assert(AgentSessionManager.session_indexes.active_session_id == 11)
	end(rig)
	pass


func boot_falls_back_when_the_recorded_file_is_gone_test() -> void:
	var rig := begin("no_file", 12, [11, 12], [11])
	AgentSessionManager.select_default_session()
	assert(AgentSessionManager.active_session_id == 11)
	end(rig)
	pass


## An index written before the field existed reads as "no open chat" and keeps booting on entry one.
func boot_falls_back_on_an_old_index_test() -> void:
	var rig := begin("old_index", 0, [11, 12], [11, 12])
	AgentSessionManager.select_default_session()
	assert(AgentSessionManager.active_session_id == 11)
	end(rig)
	pass


func boot_creates_a_session_when_the_index_is_empty_test() -> void:
	var rig := begin("empty", 0, [], [])
	AgentSessionManager.select_default_session()
	var session_id := AgentSessionManager.active_session_id
	assert(session_id != 0)
	assert(AgentSessionManager.has_index(session_id))
	assert(AgentSessionManager.session_indexes.active_session_id == session_id)
	AgentSessionStore.delete_session(session_id)
	end(rig)
	pass


# ---------------------------------------------------------------------------
# Selection & persistence
# ---------------------------------------------------------------------------

func select_session_records_the_open_chat_test() -> void:
	var rig := begin("record", 0, [11, 12], [11, 12])
	AgentSessionManager.select_session(12)
	assert(AgentSessionManager.session_indexes.active_session_id == 12)
	# The write path deep-clones the index, so the field has to survive the clone.
	assert(AgentSessionManager.session_indexes.deep_clone().active_session_id == 12)
	end(rig)
	pass


func old_index_json_without_the_field_loads_as_no_open_chat_test() -> void:
	var indexes: AgentSessionIndexes = JsonUtils.json_to_object('{"pinned_indexes":[],"indexes":[]}', AgentSessionIndexes)
	assert(indexes != null and indexes.active_session_id == 0)
	var round_trip: AgentSessionIndexes = JsonUtils.json_to_object(JsonUtils.object_to_json(indexes), AgentSessionIndexes)
	assert(round_trip.active_session_id == 0)
	pass


# ---------------------------------------------------------------------------
# Fixture — a throwaway session folder, with the real index and selection stashed
# ---------------------------------------------------------------------------

func begin(name: String, open_session_id: int, listed_session_ids: Array[int], on_disk_session_ids: Array[int]) -> Dictionary:
	var rig := {
		"indexes": AgentSessionManager.session_indexes,
		"active_session_id": AgentSessionManager.active_session_id,
		"dir": AgentSessionScope.resolved_dir,
	}
	DirAccess.make_dir_recursive_absolute(RESTORE_DIR.path_join(name))
	AgentSessionScope.resolved_dir = RESTORE_DIR.path_join(name)
	AgentSessionStore.sessions.clear()
	var indexes := AgentSessionIndexes.new()
	indexes.active_session_id = open_session_id
	for session_id: int in listed_session_ids:
		var session_index := AgentSessionIndexes.SessionIndex.new()
		session_index.id = session_id
		session_index.title = "chat %d" % session_id
		indexes.indexes.append(session_index)
	FileUtils.write_string_to_file(AgentSessionIndexes.get_index_path(), JsonUtils.object_to_json(indexes))
	for session_id: int in on_disk_session_ids:
		write_session_file(session_id)
	AgentSessionManager.session_indexes = AgentSessionIndexes.load_index()
	return rig


func end(rig: Dictionary) -> void:
	AgentSessionManager.session_indexes = rig["indexes"] as AgentSessionIndexes
	AgentSessionManager.active_session_id = rig["active_session_id"] as int
	AgentSessionScope.resolved_dir = rig["dir"] as String
	AgentSessionStore.sessions.clear()
	pass


func write_session_file(session_id: int) -> void:
	var session := AgentSession.new(session_id)
	FileUtils.write_string_to_file(AgentSessionStore.get_session_path(session_id), JsonUtils.object_to_json(session))
	pass
