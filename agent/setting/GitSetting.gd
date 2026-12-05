class_name GitSetting
extends RefCounted

## Persistent preferences for the Git diff viewer.

const COLLAPSE_UNCHANGED_KEY := "git_diff_collapse_unchanged"
const DEFAULT_COLLAPSE_UNCHANGED := true


## Whether a newly opened diff should hide unchanged fragments by default.
static func get_collapse_unchanged() -> bool:
	return Setting.get_bool(COLLAPSE_UNCHANGED_KEY, DEFAULT_COLLAPSE_UNCHANGED)


static func set_collapse_unchanged(enabled: bool) -> void:
	if get_collapse_unchanged() == enabled:
		return
	Setting.set_bool(COLLAPSE_UNCHANGED_KEY, enabled)
	Setting.save()
	pass
