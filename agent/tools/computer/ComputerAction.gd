class_name ComputerAction
extends IJsonSerializable

const LIST_APPS := "list_apps"
const LIST_WINDOWS := "list_windows"
const SCREENSHOT_MONITOR := "screenshot_monitor"
const SCREENSHOT_WINDOW := "screenshot_window"
const OPEN_APP := "open_app"
const WAIT := "wait"
const TYPE := "type"
const KEYPRESS := "keypress"
const MOVE := "move"
const DOUBLE_CLICK := "double_click"
const CLICK := "click"
const SCROLL := "scroll"
const DRAG := "drag"

const KEYS := {
	"ctrl": 17, "shift": 16, "alt": 18, "win": 91,
	"enter": 13, "return": 13, "tab": 9, "escape": 27, "esc": 27, "space": 32, "backspace": 8,
	"delete": 46, "insert": 45, "home": 36, "end": 35, "pageup": 33, "pagedown": 34,
	"left": 37, "up": 38, "right": 39, "down": 40, "minus": 189, "plus": 187
}


# ---------------------------------------------------------------------------
var action := ""


## JSON deserialization instantiates this base class. Concrete actions return null on success without output.
func async_execute(_mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> AgentToolResult:
	return AgentToolResult.error("Unsupported action")


func validate_step(mapping: ComputerScreenshot, is_last: bool) -> String:
	var error := validate()
	return validate_context(mapping, is_last) if error.is_empty() else error


func validate() -> String:
	return ""


func validate_context(_mapping: ComputerScreenshot, _is_last: bool) -> String:
	return ""


func _to_string() -> String:
	return action


func format_action(params: String, keys: Array[String]) -> String:
	if not keys.is_empty():
		return StringUtils.format("{}({}, {})", action, params, ", ".join(keys))
	return StringUtils.format("{}({})", action, params)


# ---------------------------------------------------------------------------
## Observations return data to the model and must end the action batch.
@abstract
class ObservationAction extends ComputerAction:

	func validate_context(_mapping: ComputerScreenshot, is_last: bool) -> String:
		return "" if is_last else StringUtils.format("{} must be last", action)


# ---------------------------------------------------------------------------
class ListApps extends ObservationAction:
	var query: String

	func _init() -> void:
		action = LIST_APPS
		pass

	func async_execute(_mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		return await ComputerHelper.async_app(query, false, cancel_scope)

	func _to_string() -> String:
		return action if query.is_empty() else StringUtils.format("{}({})", action, query)


# ---------------------------------------------------------------------------
class ListWindows extends ObservationAction:

	func _init() -> void:
		action = LIST_WINDOWS
		pass

	func async_execute(_mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> AgentToolResult:
		return AgentToolResult.ok("\n".join(NativeOS.list_windows()))


# ---------------------------------------------------------------------------
class ScreenshotMonitor extends ObservationAction:
	var screen := -1

	func _init() -> void:
		action = SCREENSHOT_MONITOR
		pass

	func async_execute(_mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		return await ComputerScreenshot.async_capture_monitor(screen, cancel_scope)

	func validate() -> String:
		return "" if screen == -1 or (screen >= 0 and screen < DisplayServer.get_screen_count()) else "Invalid screen"

	func _to_string() -> String:
		return action if screen == -1 else StringUtils.format("{}({})", action, screen)


# ---------------------------------------------------------------------------
class ScreenshotWindow extends ObservationAction:
	var window := 0

	func _init() -> void:
		action = SCREENSHOT_WINDOW
		pass

	func async_execute(_mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		return await ComputerScreenshot.async_capture_window(window, cancel_scope)

	func validate() -> String:
		return "Invalid window" if window < 0 else ""

	func _to_string() -> String:
		return action if window == 0 else StringUtils.format("{}({})", action, window)


# ---------------------------------------------------------------------------
class OpenApp extends ComputerAction:
	var app: String

	func _init() -> void:
		action = OPEN_APP
		pass

	func async_execute(_mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		return await ComputerHelper.async_app(app, true, cancel_scope)

	func validate() -> String:
		return "Missing app" if app.strip_edges().is_empty() else ""

	func _to_string() -> String:
		return StringUtils.format("{}({})", action, app)


# ---------------------------------------------------------------------------
class Wait extends ComputerAction:

	func _init() -> void:
		action = WAIT
		pass

	func async_execute(_mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		await ThreadUtils.async_sleep_cancel(TimeUtils.MILLIS_PER_SECOND_3, cancel_scope)
		return null


# ---------------------------------------------------------------------------
@abstract
class InputAction extends ComputerAction:

	func input_result(error: String) -> AgentToolResult:
		if error.is_empty():
			return null
		NativeOS.release_inputs()
		return AgentToolResult.error(error)


# ---------------------------------------------------------------------------
class TypeText extends InputAction:
	var text: String

	func _init() -> void:
		action = TYPE
		pass

	func async_execute(_mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		return input_result(await ComputerHelper.async_type_text(text, cancel_scope))

	func validate() -> String:
		return "Expected non-empty text" if text.is_empty() else ""

	func _to_string() -> String:
		return StringUtils.format("{}({})", action, text)


# ---------------------------------------------------------------------------
class Keypress extends InputAction:
	var keys: Array[String] = []

	func _init() -> void:
		action = KEYPRESS
		pass

	func async_execute(_mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> AgentToolResult:
		return input_result(NativeOS.keypress(key_codes(keys)))

	func validate() -> String:
		if keys.is_empty():
			return "Expected a keys array with a key for keypress"
		return validate_keys(keys)

	func _to_string() -> String:
		return StringUtils.format("{}({})", action, ", ".join(keys))


# ---------------------------------------------------------------------------
@abstract
class MouseAction extends InputAction:
	var x := -1
	var y := -1

	func validate_context(mapping: ComputerScreenshot, _is_last: bool) -> String:
		if mapping == null:
			return "Take a screenshot before using coordinates"
		if mapping.target_changed():
			return "Target changed, take a new screenshot"
		return "" if within_image(mapping) else "Point outside the latest image"

	## Earlier steps can move the window or open a modal dialog after batch validation.
	func async_execute(mapping: ComputerScreenshot, cancel_scope: CancelScope) -> AgentToolResult:
		if mapping.window != -1 and mapping.target_changed():
			return AgentToolResult.error("Target changed, take a new screenshot")
		return input_result(await async_mouse(mapping, cancel_scope))

	@abstract
	func async_mouse(mapping: ComputerScreenshot, cancel_scope: CancelScope) -> String

	func point() -> Vector2i:
		return Vector2i(x, y)

	func within_image(mapping: ComputerScreenshot) -> bool:
		return mapping.contains_point(point())

	func validate() -> String:
		return validate_mouse([])

	func validate_mouse(keys: Array[String]) -> String:
		if x < 0 or y < 0:
			return "Invalid coordinate"
		return validate_keys(keys)

	func _to_string() -> String:
		return StringUtils.format("{}({}, {})", action, x, y)


# ---------------------------------------------------------------------------
class Move extends MouseAction:

	func _init() -> void:
		action = MOVE
		pass

	func async_mouse(mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> String:
		return NativeOS.mouse_move(mapping.image_to_screen(point()))


# ---------------------------------------------------------------------------
class DoubleClick extends MouseAction:

	func _init() -> void:
		action = DOUBLE_CLICK
		pass

	func async_mouse(mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> String:
		return NativeOS.mouse_double_click(mapping.image_to_screen(point()))


# ---------------------------------------------------------------------------
class Click extends MouseAction:
	var mouse := "left"
	var keys: Array[String] = []

	func _init() -> void:
		action = CLICK
		pass

	func async_mouse(mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> String:
		return NativeOS.mouse_click(mapping.image_to_screen(point()), mouse, key_codes(keys))

	func validate() -> String:
		if mouse not in ["left", "right", "wheel", "back", "forward"]:
			return "Invalid mouse value"
		return validate_mouse(keys)

	func _to_string() -> String:
		var params := StringUtils.format("{}, {}", x, y) if mouse == "left" else StringUtils.format("{}, {}, {}", x, y, mouse)
		return format_action(params, keys)


# ---------------------------------------------------------------------------
class Scroll extends MouseAction:
	var scroll_x := 0
	var scroll_y := 0
	var keys: Array[String] = []

	func _init() -> void:
		action = SCROLL
		pass

	func async_mouse(mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> String:
		return NativeOS.mouse_scroll(mapping.image_to_screen(point()), scroll_x, scroll_y, key_codes(keys))

	func validate() -> String:
		if absi(scroll_x) > 1000 or absi(scroll_y) > 1000 or (scroll_x == 0 and scroll_y == 0):
			return "Invalid scroll amount"
		return validate_mouse(keys)

	func _to_string() -> String:
		return format_action(StringUtils.format("{}, {}, {}, {}", x, y, scroll_x, scroll_y), keys)


# ---------------------------------------------------------------------------
class Drag extends MouseAction:
	var to_x := -1
	var to_y := -1
	var keys: Array[String] = []

	func _init() -> void:
		action = DRAG
		pass

	func async_mouse(mapping: ComputerScreenshot, cancel_scope: CancelScope) -> String:
		var start := mapping.image_to_screen(point())
		var end := mapping.image_to_screen(target_point())
		return await ComputerHelper.async_drag(start, end, key_codes(keys), cancel_scope)

	func target_point() -> Vector2i:
		return Vector2i(to_x, to_y)

	func within_image(mapping: ComputerScreenshot) -> bool:
		return super.within_image(mapping) and mapping.contains_point(target_point())

	func validate() -> String:
		if to_x < 0 or to_y < 0:
			return "Invalid coordinate"
		return validate_mouse(keys)

	func _to_string() -> String:
		return format_action(StringUtils.format("{}, {} → {}, {}", x, y, to_x, to_y), keys)


# ---------------------------------------------------------------------------
func deserialize(data: Dictionary) -> Variant:
	var result: ComputerAction
	match data.get("action"):
		LIST_APPS:
			result = ListApps.new()
		LIST_WINDOWS:
			result = ListWindows.new()
		SCREENSHOT_MONITOR:
			result = ScreenshotMonitor.new()
		SCREENSHOT_WINDOW:
			result = ScreenshotWindow.new()
		OPEN_APP:
			result = OpenApp.new()
		WAIT:
			result = Wait.new()
		TYPE:
			result = TypeText.new()
		KEYPRESS:
			result = Keypress.new()
		MOVE:
			result = Move.new()
		DOUBLE_CLICK:
			result = DoubleClick.new()
		CLICK:
			result = Click.new()
		SCROLL:
			result = Scroll.new()
		DRAG:
			result = Drag.new()
		_:
			return null
	# Guard input that the default JSON converter would coerce or truncate.
	for field in data:
		if field is not String or field not in result:
			continue
		var value: Variant = data[field]
		match typeof(result.get(field)):
			TYPE_INT:
				if field == "window":
					if not NumberUtils.is_number(value) or value < 0 or value > 0xffffffff or floorf(value) != value:
						return null
				elif not NumberUtils.is_int32(value):
					return null
			TYPE_STRING:
				if value is not String:
					return null
			TYPE_ARRAY:
				if value is not Array or not value.all(func(key: Variant) -> bool: return key is String):
					return null
	return JsonDeserializer.deserialize_object(result, data)


# ---------------------------------------------------------------------------
static func validate_keys(keys: Array[String]) -> String:
	if not keys.is_empty() and key_codes(keys).is_empty():
		return "Unknown key combination"
	return ""


static func key_codes(keys: Array[String]) -> PackedInt32Array:
	var codes := PackedInt32Array()
	for item in keys:
		var key := item.strip_edges().to_lower()
		var code: int = KEYS.get(key, 0)
		if key.length() == 1 and "abcdefghijklmnopqrstuvwxyz0123456789".contains(key):
			code = key.to_upper().unicode_at(0)
		elif key.begins_with("f"):
			var suffix := key.substr(1)
			var number := int(suffix) if suffix.is_valid_int() else 0
			if number >= 1 and number <= 24:
				code = 111 + number
		if code == 0 or code in codes:
			return PackedInt32Array()
		codes.append(code)
	return codes
