class_name SearchSetting
extends RefCounted

## Persistent preferences for [SearchWindow].

## The global switch keeps searching every saved chat instead of only the active one.
const GLOBAL_KEY := "search_global"

## Match only standalone words instead of every substring hit.
const MATCH_WORD_KEY := "search_match_word"

## Distinguish upper and lower case instead of folding both sides to lower case.
const MATCH_CASE_KEY := "search_match_case"


static func get_global() -> bool:
	return Setting.get_bool(GLOBAL_KEY, true)


static func set_global(enabled: bool) -> void:
	Setting.set_bool(GLOBAL_KEY, enabled)
	Setting.save()
	pass


static func get_match_word() -> bool:
	return Setting.get_bool(MATCH_WORD_KEY, false)


static func set_match_word(enabled: bool) -> void:
	Setting.set_bool(MATCH_WORD_KEY, enabled)
	Setting.save()
	pass


static func get_match_case() -> bool:
	return Setting.get_bool(MATCH_CASE_KEY, false)


static func set_match_case(enabled: bool) -> void:
	Setting.set_bool(MATCH_CASE_KEY, enabled)
	Setting.save()
	pass
