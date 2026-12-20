class_name AgentSetting
extends RefCounted

## Persisted agent preferences — notification behavior for finished runs plus the toolbar toggles
## (Jarvis orb, Markdown rendering, skill index / memory / AGENTS.md prompts).
##
## Behavior lives in [AgentNotification] and the matching `agent/views/toolbar` toggle; the fields are
## edited by [AgentSettingWindow].
##
## Setters that change an already rendered UI announce it on [AgentEvents].

# ----------------------------------------------------------------------------------------------------------------------
# Toolbar toggles
# ----------------------------------------------------------------------------------------------------------------------

# ---------------------------------------------------- Editor ----------------------------------------------------------

const WORKSPACE_EDITOR_KEY := "agent_workspace_editor"
const CUSTOM_EDITOR_PATH_KEY := "agent_custom_editor_path"


static func get_workspace_editor() -> String:
	return Setting.get_string(WORKSPACE_EDITOR_KEY, "builtin")


static func set_workspace_editor(editor_id: String) -> void:
	Setting.set_string(WORKSPACE_EDITOR_KEY, editor_id)
	Setting.save()
	pass


static func get_custom_editor_path() -> String:
	return Setting.get_string(CUSTOM_EDITOR_PATH_KEY, "").strip_edges()


static func set_custom_editor_path(path: String) -> void:
	var normalized := FileUtils.normalize_path(path.strip_edges())
	if get_custom_editor_path() == normalized:
		return
	Setting.set_string(CUSTOM_EDITOR_PATH_KEY, normalized)
	Setting.save()
	EditorDiscovery.invalidate_cache()
	pass

# ------------------------------------------------ Visual presentation ------------------------------------------------

## [VisualsButton] — visual presentation id persisted as int (default matches random).
const VISUAL_TYPE_KEY := "agent_visual_type"
static func get_visual_type() -> int:
	return Setting.get_int(VISUAL_TYPE_KEY, 1)


static func set_visual_type(visual_type: int) -> void:
	if get_visual_type() == visual_type:
		return
	Setting.set_int(VISUAL_TYPE_KEY, visual_type)
	Setting.save()
	pass


# ------------------------------------------------ Markdown rendering ------------------------------------------------

## Render chat bubble bodies as BBCode instead of raw text.
const MARKDOWN_ENABLED_KEY := "agent_markdown_enabled"


static func get_markdown_enabled() -> bool:
	return Setting.get_bool(MARKDOWN_ENABLED_KEY, true)


## Announces the switch on [signal AgentEvents.events.markdown_changed] so open chat histories
## re-render their bubbles.
static func set_markdown_enabled(enabled: bool) -> void:
	if get_markdown_enabled() == enabled:
		return
	Setting.set_bool(MARKDOWN_ENABLED_KEY, enabled)
	Setting.save()
	AgentEvents.events.markdown_changed.emit(enabled)
	pass


# ---------------------------------------------------- Skill prompt ----------------------------------------------------

## [SkillToggle] — keep the generated skill index inside new sessions.
const SKILL_IN_PROMPT_ENABLED_KEY := "agent_skill_in_prompt_enabled"


static func get_skill_in_prompt_enabled() -> bool:
	return Setting.get_bool(SKILL_IN_PROMPT_ENABLED_KEY, true)


static func set_skill_in_prompt_enabled(enabled: bool) -> void:
	Setting.set_bool(SKILL_IN_PROMPT_ENABLED_KEY, enabled)
	Setting.save()
	pass


# --------------------------------------------------- Memory prompt ----------------------------------------------------

## [MemoryToggle] — keep the generated memory index inside new sessions.
const MEMORY_IN_PROMPT_ENABLED_KEY := "agent_memory_in_prompt_enabled"


static func get_memory_in_prompt_enabled() -> bool:
	return Setting.get_bool(MEMORY_IN_PROMPT_ENABLED_KEY, true)


static func set_memory_in_prompt_enabled(enabled: bool) -> void:
	Setting.set_bool(MEMORY_IN_PROMPT_ENABLED_KEY, enabled)
	Setting.save()
	pass


# -------------------------------------------------- AGENTS.md prompt -------------------------------------------------

## [AgentPromptToggle] — keep the project prompt (AGENTS.md) inside new sessions.
const AGENT_PROMPT_IN_PROMPT_ENABLED_KEY := "agent_agents_md_in_prompt_enabled"


static func get_agent_prompt_in_prompt_enabled() -> bool:
	return Setting.get_bool(AGENT_PROMPT_IN_PROMPT_ENABLED_KEY, true)


static func set_agent_prompt_in_prompt_enabled(enabled: bool) -> void:
	Setting.set_bool(AGENT_PROMPT_IN_PROMPT_ENABLED_KEY, enabled)
	Setting.save()
	pass


# -------------------------------------------------- System prompt ----------------------------------------------------

## [SystemPromptToggle] — keep the system prompt (SYSTEM.md) inside new sessions.
const SYSTEM_PROMPT_IN_PROMPT_ENABLED_KEY := "agent_system_prompt_in_prompt_enabled"


static func get_system_prompt_in_prompt_enabled() -> bool:
	return Setting.get_bool(SYSTEM_PROMPT_IN_PROMPT_ENABLED_KEY, true)


static func set_system_prompt_in_prompt_enabled(enabled: bool) -> void:
	Setting.set_bool(SYSTEM_PROMPT_IN_PROMPT_ENABLED_KEY, enabled)
	Setting.save()
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Agent
# ----------------------------------------------------------------------------------------------------------------------

# ----------------------------------------------- Maximum agent turns -------------------------------------------------

const MAX_TURNS_KEY := "agent_max_turns"
const DEFAULT_MAX_TURNS := 64
const MIN_MAX_TURNS := 1
const MAX_MAX_TURNS := 256


## Maximum number of model/tool rounds allowed in a single agent run.
static func get_max_turns() -> int:
	return clampi(Setting.get_int(MAX_TURNS_KEY, DEFAULT_MAX_TURNS), MIN_MAX_TURNS, MAX_MAX_TURNS)


static func set_max_turns(turns: int) -> void:
	Setting.set_int(MAX_TURNS_KEY, clampi(turns, MIN_MAX_TURNS, MAX_MAX_TURNS))
	Setting.save()
	pass


# ------------------------------------------- Context image limit ------------------------------------------------------

const MAX_CONTEXT_IMAGES_KEY := "agent_max_context_images"
const DEFAULT_MAX_CONTEXT_IMAGES := 16
const MIN_MAX_CONTEXT_IMAGES := 1
const MAX_MAX_CONTEXT_IMAGES := 128


## Maximum number of images included in each model request. Stored session images are not deleted.
static func get_max_context_images() -> int:
	return clampi(Setting.get_int(MAX_CONTEXT_IMAGES_KEY, DEFAULT_MAX_CONTEXT_IMAGES), MIN_MAX_CONTEXT_IMAGES, MAX_MAX_CONTEXT_IMAGES)


static func set_max_context_images(images: int) -> void:
	Setting.set_int(MAX_CONTEXT_IMAGES_KEY, clampi(images, MIN_MAX_CONTEXT_IMAGES, MAX_MAX_CONTEXT_IMAGES))
	Setting.save()
	pass


# ------------------------------------------- Automatic compaction -----------------------------------------------------

const AUTO_COMPACT_ENABLED_KEY := "agent_auto_compact_enabled"
const AUTO_COMPACT_RATIO_KEY := "agent_auto_compact_ratio"
## Thresholds offered in the settings, as shares of the model context window.
const AUTO_COMPACT_RATIO_OPTIONS: Array[float] = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
const DEFAULT_AUTO_COMPACT_RATIO := 0.7


## Compact the context automatically once the last request used the configured share of the model window.
static func get_auto_compact_enabled() -> bool:
	return Setting.get_bool(AUTO_COMPACT_ENABLED_KEY, true)


static func set_auto_compact_enabled(enabled: bool) -> void:
	Setting.set_bool(AUTO_COMPACT_ENABLED_KEY, enabled)
	Setting.save()
	pass


## Share of the model window that triggers automatic compaction, one of [constant AUTO_COMPACT_RATIO_OPTIONS].
static func get_auto_compact_ratio() -> float:
	return Setting.get_float(AUTO_COMPACT_RATIO_KEY, DEFAULT_AUTO_COMPACT_RATIO)


static func set_auto_compact_ratio(ratio: float) -> void:
	Setting.set_float(AUTO_COMPACT_RATIO_KEY, ratio)
	Setting.save()
	pass


# --------------------------------------------- Compact kept rounds ---------------------------------------------------

const COMPACT_KEEP_ROUNDS_KEY := "agent_compact_keep_rounds"
const DEFAULT_COMPACT_KEEP_ROUNDS := 3
const MIN_COMPACT_KEEP_ROUNDS := 1
const MAX_COMPACT_KEEP_ROUNDS := 8


## Recent user rounds kept verbatim when compaction replaces the older context with a summary; at least one.
static func get_compact_keep_rounds() -> int:
	return clampi(Setting.get_int(COMPACT_KEEP_ROUNDS_KEY, DEFAULT_COMPACT_KEEP_ROUNDS), MIN_COMPACT_KEEP_ROUNDS, MAX_COMPACT_KEEP_ROUNDS)


static func set_compact_keep_rounds(rounds: int) -> void:
	Setting.set_int(COMPACT_KEEP_ROUNDS_KEY, clampi(rounds, MIN_COMPACT_KEEP_ROUNDS, MAX_COMPACT_KEEP_ROUNDS))
	Setting.save()
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Notifications
# ----------------------------------------------------------------------------------------------------------------------

# ------------------------------------------------ Notification window -------------------------------------------------

const NOTIFICATION_WINDOW_ENABLED_KEY := "agent_notification_window"

static func get_notification_window() -> bool:
	return Setting.get_bool(NOTIFICATION_WINDOW_ENABLED_KEY, true)


static func set_notification_window(enabled: bool) -> void:
	Setting.set_bool(NOTIFICATION_WINDOW_ENABLED_KEY, enabled)
	Setting.save()
	pass


# ------------------------------------------------- Notification sound -------------------------------------------------

const NOTIFICATION_SOUND_ENABLED_KEY := "agent_notification_sound"


static func get_notification_sound() -> bool:
	return Setting.get_bool(NOTIFICATION_SOUND_ENABLED_KEY, true)


static func set_notification_sound(enabled: bool) -> void:
	Setting.set_bool(NOTIFICATION_SOUND_ENABLED_KEY, enabled)
	Setting.save()
	pass


# -------------------------------------------- Notification sound duration --------------------------------------------

const NOTIFICATION_SOUND_SECONDS_KEY := "agent_notification_sound_seconds"
const DEFAULT_SOUND_SECONDS := 15
const MIN_SOUND_SECONDS := 1
const MAX_SOUND_SECONDS := 120


## Playback length in seconds — the clip is silenced once it elapses.
static func get_notification_sound_seconds() -> int:
	return clampi(Setting.get_int(NOTIFICATION_SOUND_SECONDS_KEY, DEFAULT_SOUND_SECONDS), MIN_SOUND_SECONDS, MAX_SOUND_SECONDS)


static func set_notification_sound_seconds(seconds: int) -> void:
	Setting.set_int(NOTIFICATION_SOUND_SECONDS_KEY, clampi(seconds, MIN_SOUND_SECONDS, MAX_SOUND_SECONDS))
	Setting.save()
	pass


# --------------------------------------------- Notification sound volume ---------------------------------------------

const NOTIFICATION_SOUND_VOLUME_KEY := "agent_notification_sound_volume"
const DEFAULT_SOUND_VOLUME := 100
const MIN_SOUND_VOLUME := 0
const MAX_SOUND_VOLUME := 100


## Playback volume of the notification music as a percentage — 100 keeps the clip at full loudness.
static func get_notification_sound_volume() -> int:
	return clampi(Setting.get_int(NOTIFICATION_SOUND_VOLUME_KEY, DEFAULT_SOUND_VOLUME), MIN_SOUND_VOLUME, MAX_SOUND_VOLUME)


static func set_notification_sound_volume(volume: int) -> void:
	Setting.set_int(NOTIFICATION_SOUND_VOLUME_KEY, clampi(volume, MIN_SOUND_VOLUME, MAX_SOUND_VOLUME))
	Setting.save()
	pass


## [method get_notification_sound_volume] as the 0–1 linear gain [Audio] players expect.
static func get_notification_sound_volume_linear() -> float:
	return get_notification_sound_volume() / 100.0


# --------------------------------------------- Notification sound folder ---------------------------------------------

const NOTIFICATION_SOUND_FOLDER_KEY := "agent_notification_sound_folder"
const DEFAULT_SOUND_FOLDER := "res://test/asset/"


## Folder holding the notification clips — a `res://` folder or any OS folder.
static func get_notification_sound_folder() -> String:
	return Setting.get_string(NOTIFICATION_SOUND_FOLDER_KEY, DEFAULT_SOUND_FOLDER).strip_edges()


static func set_notification_sound_folder(folder: String) -> void:
	Setting.set_string(NOTIFICATION_SOUND_FOLDER_KEY, folder.strip_edges())
	Setting.save()
	pass
