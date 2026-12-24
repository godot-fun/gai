class_name AgentSessionIndexes
extends RefCounted

## Persists the session list as `index.gai` inside the workspace's session folder
## (see [method AgentSessionScope.get_dir]), so each workspace keeps its own order, pins and
## open chat. [member active_session_id] is the one field that lives here and is read at runtime
## through [member AgentSessionManager.active_session_id], which forwards every access to it, so
## "the chat that is open" and "the chat that was open at shutdown" can never disagree.

const INDEX_FILE := "index.gai"

var pinned_indexes: Array[SessionIndex] = []
var indexes: Array[SessionIndex] = []
## The chat that was open when the app last closed; restored on boot when the index still holds it,
## otherwise the boot falls back to the first listed session. 0 before any session was ever opened.
var active_session_id: int = 0

class SessionIndex:
	var id: int = -1
	var title: String = ""
	## Set when the session finished while it was not the active one (see
	## [method AgentSessionManager.set_unread]); cleared again when the session is selected.
	var unread: bool = false

	# -----------------------------------------------------------------------
	# Deep clone
	# -----------------------------------------------------------------------

	func deep_clone() -> SessionIndex:
		var cloned := SessionIndex.new()
		cloned.id = id
		cloned.title = title
		cloned.unread = unread
		return cloned

	pass


# ---------------------------------------------------------------------------
# Query
# ---------------------------------------------------------------------------

## Indexed session count — pinned entries plus the normal list.
func size() -> int:
	return pinned_indexes.size() + indexes.size()


## Session ids in sidebar order — pinned entries first, then the normal list.
## [param max_count] of 0 (the default) returns every id, otherwise the leading [param max_count] ids.
func collect_session_ids(max_count: int = 0) -> Array[int]:
	var session_ids: Array[int] = []
	for list: Array[SessionIndex] in [pinned_indexes, indexes]:
		for session_index: SessionIndex in list:
			if max_count > 0 and session_ids.size() >= max_count:
				return session_ids
			session_ids.append(session_index.id)
	return session_ids


# ---------------------------------------------------------------------------
# Deep clone
# ---------------------------------------------------------------------------

func deep_clone() -> AgentSessionIndexes:
	var cloned := AgentSessionIndexes.new()
	cloned.active_session_id = active_session_id
	cloned.pinned_indexes.resize(pinned_indexes.size())
	for index in pinned_indexes.size():
		if pinned_indexes[index] == null:
			continue
		cloned.pinned_indexes[index] = pinned_indexes[index].deep_clone()
	cloned.indexes.resize(indexes.size())
	for index in indexes.size():
		if indexes[index] == null:
			continue
		cloned.indexes[index] = indexes[index].deep_clone()
	return cloned


# ---------------------------------------------------------------------------
# Static methods
# ---------------------------------------------------------------------------

static func get_index_path() -> String:
	return AgentSessionScope.get_dir().path_join(INDEX_FILE)


static func load_index() -> AgentSessionIndexes:
	var text := FileUtils.read_file_to_string(get_index_path())
	if StringUtils.is_not_blank(text):
		var session_indexes: AgentSessionIndexes = JsonUtils.json_to_object(text, AgentSessionIndexes)
		if session_indexes != null:
			return session_indexes
	return AgentSessionIndexes.new()


static func save_index(session_indexes: AgentSessionIndexes) -> void:
	var snapshot := session_indexes.deep_clone()
	var index_path := get_index_path()
	ExecutorHelper.execute(func() -> void:
		var json := JsonUtils.object_to_json(snapshot)
		var write_error := FileUtils.write_string_to_file(index_path, json)
		if write_error != OK:
			Log.error("agent session index save failed error:[{}]", error_string(write_error))
	)
	pass
