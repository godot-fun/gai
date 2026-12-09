class_name SearchSetting
extends RefCounted

## Persistent preferences for [SearchWindow].

## The global switch keeps searching every saved chat instead of only the active one.
const GLOBAL_KEY := "search_global"

## Match only standalone words instead of every substring hit.
const MATCH_WORD_KEY := "search_match_word"


static func get_global() -> bool:
	return Setting.get_bool(GLOBAL_KEY, true)


static func set_global(enabled: bool) -> void:
	if get_global() == enabled:
		return
	Setting.set_bool(GLOBAL_KEY, enabled)
	Setting.save()
	pass


static func get_match_word() -> bool:
	return Setting.get_bool(MATCH_WORD_KEY, false)


static func set_match_word(enabled: bool) -> void:
	if get_match_word() == enabled:
		return
	Setting.set_bool(MATCH_WORD_KEY, enabled)
	Setting.save()
	pass
