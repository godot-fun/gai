class_name SearchSetting
extends RefCounted

## Persistent preferences for [SearchWindow].

## The global switch keeps searching every saved chat instead of only the active one.
const GLOBAL_KEY := "search_global"
const DEFAULT_GLOBAL := true


static func get_global() -> bool:
	return Setting.get_bool(GLOBAL_KEY, DEFAULT_GLOBAL)


static func set_global(enabled: bool) -> void:
	if get_global() == enabled:
		return
	Setting.set_bool(GLOBAL_KEY, enabled)
	Setting.save()
	pass
