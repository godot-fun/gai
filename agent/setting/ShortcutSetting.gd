class_name ShortcutSetting
extends RefCounted

## Persisted in-app shortcuts. Each shortcut is an integer: the primary key in the low bits
## and modifier flags in the high bits. Edited by [ShortcutSettingSection].

const SEARCH_SHORTCUT_KEY := "agent_search_shortcut"
## Opens chat search. Default is Ctrl+F.
const DEFAULT_SEARCH_SHORTCUT: int = KEY_F | KEY_MASK_CTRL
const PREV_USER_MESSAGE_SHORTCUT_KEY := "agent_prev_user_message_shortcut"
const NEXT_USER_MESSAGE_SHORTCUT_KEY := "agent_next_user_message_shortcut"
## Jumps to the previous user message in the chat history. Default is Ctrl+Page Up.
const DEFAULT_PREV_USER_MESSAGE_SHORTCUT: int = KEY_PAGEUP | KEY_MASK_CTRL
## Jumps to the next user message in the chat history. Default is Ctrl+Page Down.
const DEFAULT_NEXT_USER_MESSAGE_SHORTCUT: int = KEY_PAGEDOWN | KEY_MASK_CTRL
const PREV_REPLY_SHORTCUT_KEY := "agent_prev_reply_shortcut"
const NEXT_REPLY_SHORTCUT_KEY := "agent_next_reply_shortcut"
## Jumps to the previous agent reply in the chat history. Default is Ctrl+Shift+Page Up.
const DEFAULT_PREV_REPLY_SHORTCUT: int = KEY_PAGEUP | KEY_MASK_SHIFT | KEY_MASK_CTRL
## Jumps to the next agent reply in the chat history. Default is Ctrl+Shift+Page Down.
const DEFAULT_NEXT_REPLY_SHORTCUT: int = KEY_PAGEDOWN | KEY_MASK_SHIFT | KEY_MASK_CTRL
const SENSE_SHORTCUT_KEY := "agent_sense_shortcut"
## Starts and stops the global Sense push-to-talk input. Default is Ctrl+Q.
const DEFAULT_SENSE_SHORTCUT: int = KEY_Q | KEY_MASK_CTRL


static func get_search_shortcut() -> int:
	return Setting.get_int(SEARCH_SHORTCUT_KEY, DEFAULT_SEARCH_SHORTCUT)


static func set_search_shortcut(shortcut: int) -> void:
	save_shortcut(SEARCH_SHORTCUT_KEY, shortcut)
	AgentEvents.events.search_shortcut_changed.emit()
	pass


static func get_prev_user_message_shortcut() -> int:
	return Setting.get_int(PREV_USER_MESSAGE_SHORTCUT_KEY, DEFAULT_PREV_USER_MESSAGE_SHORTCUT)


static func get_next_user_message_shortcut() -> int:
	return Setting.get_int(NEXT_USER_MESSAGE_SHORTCUT_KEY, DEFAULT_NEXT_USER_MESSAGE_SHORTCUT)


static func set_prev_user_message_shortcut(shortcut: int) -> void:
	save_shortcut(PREV_USER_MESSAGE_SHORTCUT_KEY, shortcut)
	AgentEvents.events.prev_user_message_shortcut_changed.emit()
	pass


static func set_next_user_message_shortcut(shortcut: int) -> void:
	save_shortcut(NEXT_USER_MESSAGE_SHORTCUT_KEY, shortcut)
	AgentEvents.events.next_user_message_shortcut_changed.emit()
	pass


static func get_prev_reply_shortcut() -> int:
	return Setting.get_int(PREV_REPLY_SHORTCUT_KEY, DEFAULT_PREV_REPLY_SHORTCUT)


static func get_next_reply_shortcut() -> int:
	return Setting.get_int(NEXT_REPLY_SHORTCUT_KEY, DEFAULT_NEXT_REPLY_SHORTCUT)


static func set_prev_reply_shortcut(shortcut: int) -> void:
	save_shortcut(PREV_REPLY_SHORTCUT_KEY, shortcut)
	AgentEvents.events.prev_reply_shortcut_changed.emit()
	pass


static func set_next_reply_shortcut(shortcut: int) -> void:
	save_shortcut(NEXT_REPLY_SHORTCUT_KEY, shortcut)
	AgentEvents.events.next_reply_shortcut_changed.emit()
	pass


static func get_sense_shortcut() -> int:
	return Setting.get_int(SENSE_SHORTCUT_KEY, DEFAULT_SENSE_SHORTCUT)


static func set_sense_shortcut(shortcut: int) -> void:
	save_shortcut(SENSE_SHORTCUT_KEY, shortcut)
	AgentEvents.events.sense_shortcut_changed.emit()
	pass


static func is_search_shortcut_valid(shortcut: int) -> bool:
	var code := shortcut & KEY_CODE_MASK
	if code == KEY_NONE or code in [KEY_CTRL, KEY_ALT, KEY_SHIFT, KEY_META]:
		return false
	return (shortcut & (KEY_MASK_CTRL | KEY_MASK_ALT | KEY_MASK_SHIFT | KEY_MASK_META)) != 0


static func make_search_shortcut() -> Shortcut:
	var shortcut := Shortcut.new()
	shortcut.events = [make_shortcut_event(get_search_shortcut())]
	return shortcut


static func make_shortcut_event(shortcut: int) -> InputEventKey:
	var key_event := InputEventKey.new()
	key_event.keycode = (shortcut & KEY_CODE_MASK) as Key
	key_event.ctrl_pressed = (shortcut & KEY_MASK_CTRL) != 0
	key_event.alt_pressed = (shortcut & KEY_MASK_ALT) != 0
	key_event.shift_pressed = (shortcut & KEY_MASK_SHIFT) != 0
	key_event.meta_pressed = (shortcut & KEY_MASK_META) != 0
	return key_event


static func save_shortcut(setting_key: String, shortcut: int) -> void:
	Setting.set_int(setting_key, shortcut)
	Setting.save()
	pass
