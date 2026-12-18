extends RefCounted

enum Group { NETWORK, FILES, CODE, OTHER }
var families: Dictionary[String, Group] = {}
var upstream: Dictionary[String, String] = {}
var shared: Dictionary[String, String] = {}
var slots: Array[String] = []
var loads: Dictionary[String, int] = {}


func clear() -> void:
	families.clear()
	upstream.clear()
	shared.clear()
	slots.clear()
	loads.clear()
	pass


## Link an explicit predecessor only if it is a live call in this session.
## A common file is a symmetric association, never a dependency. Keep only
## a session-scoped digest while that call is in flight.
func add(session: int, key: String, family: Group, args: Dictionary[String, Variant]) -> void:
	families[key] = family
	upstream.erase(key)
	shared.erase(key)
	var source: Variant = args.get("source_tool_call_id", args.get("depends_on", ""))
	if source is Array and source.size() == 1:
		source = source[0]
	var prefix := str(session)+"/"
	if source is String and not source.is_empty():
		var previous := prefix + str(source)
		if previous != key and families.has(previous):
			upstream[key] = previous
	var path: Variant = args.get("path", "")
	if family == Group.FILES and path is String and not path.is_empty():
		shared[key] = (prefix + str(path).simplify_path()).sha256_text()
	pass


func remove(key: String) -> void:
	families.erase(key)
	upstream.erase(key)
	shared.erase(key)
	for other: String in upstream.keys():
		if upstream[other] == key:
			upstream.erase(other)
	slots.erase(key)
	loads.erase(key)
	pass


## Reserve representation for each active family, then share additional
## slots fairly. Preserve the previous orbital order when a call returns.
func allocate(capacity: int) -> void:
	var groups: Array = [[], [], [], []]
	for key: String in families:
		groups[families[key]].append(key)
	var selected: Array[String] = []
	for rank in range(capacity):
		for group: Array in groups:
			if rank < group.size() and selected.size() < capacity:
				selected.append(group[rank])
	for key in slots.duplicate():
		if not selected.has(key):
			slots.erase(key)
	for key: String in families:
		if selected.has(key) and not slots.has(key):
			slots.append(key)
	loads.clear()
	for group: Array in groups:
		var visible: Array[String] = []
		for key: String in group:
			if slots.has(key):
				visible.append(key)
		if visible.is_empty():
			continue
		for i in range(group.size()):
			var owner := visible[i % visible.size()]
			loads[owner] = loads.get(owner, 0) + 1
	pass


func connected_to(key: String) -> String:
	if upstream.has(key) and slots.has(upstream[key]):
		return upstream[key]
	if shared.has(key):
		for other in slots:
			if other == key:
				break
			if shared.get(other, "") == shared[key] and upstream.get(other, "") != key:
				return other
	return ""
