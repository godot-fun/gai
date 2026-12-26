class_name BrowserStep
extends IJsonSerializable

## One browser action. Unset fields are omitted from the request.

const ACTION_CLICK := "click"
const ACTION_TYPE := "type"
const ACTION_PRESS := "press"
const ACTION_HOVER := "hover"
const ACTION_HOLD := "hold"
const ACTION_DRAG := "drag"
const ACTION_UPLOAD := "upload"
const ACTION_SELECT := "select"
const ACTION_SCROLL := "scroll"
const ACTION_DIALOG := "dialog"
const ACTION_BACK := "back"
const ACTION_FORWARD := "forward"
const ACTION_RELOAD := "reload"

const ACTIONS: PackedStringArray = [
	ACTION_CLICK, ACTION_TYPE, ACTION_PRESS, ACTION_HOVER, ACTION_HOLD, ACTION_DRAG,
	ACTION_UPLOAD, ACTION_SELECT, ACTION_SCROLL, ACTION_DIALOG, ACTION_BACK, ACTION_FORWARD, ACTION_RELOAD,
]
## Actions that need an element handle from the last snapshot (or an explicit selector).
const TARGETED_ACTIONS: PackedStringArray = [ACTION_CLICK, ACTION_TYPE, ACTION_HOVER, ACTION_HOLD, ACTION_DRAG, ACTION_UPLOAD, ACTION_SELECT]

## [member value] of [constant ACTION_DIALOG]: click OK, or click Cancel.
const ANSWER_ACCEPT := "accept"
const ANSWER_DISMISS := "dismiss"

const DIRECTION_UP := "up"
const DIRECTION_DOWN := "down"

var action: String = StringUtils.EMPTY
## Handle printed by a snapshot, e.g. the `e12` of `[ref=e12]`.
var ref: String = StringUtils.EMPTY
## Playwright selector, used when [member ref] is blank.
var selector: String = StringUtils.EMPTY
## Drop target for [constant ACTION_DRAG]. The source uses [member ref] or [member selector].
var to_ref: String = StringUtils.EMPTY
var to_selector: String = StringUtils.EMPTY
var text: String = StringUtils.EMPTY
var key: String = StringUtils.EMPTY
var files: Array[String] = []
## `select` option value, or the [constant ACTION_DIALOG] answer in [constant ANSWER_ACCEPT] or
## [constant ANSWER_DISMISS].
var value: String = StringUtils.EMPTY
## [constant DIRECTION_UP] or [constant DIRECTION_DOWN]; blank means down. `scroll` always
## moves one viewport, so there is no distance to configure.
var direction: String = StringUtils.EMPTY


static func create(step_action: String) -> BrowserStep:
	var step := BrowserStep.new()
	step.action = step_action
	return step


func to_dict() -> Dictionary[String, Variant]:
	var data: Dictionary[String, Variant] = {"action": action}
	set_if_not_blank(data, "ref", ref)
	set_if_not_blank(data, "selector", selector)
	set_if_not_blank(data, "toRef", to_ref)
	set_if_not_blank(data, "toSelector", to_selector)
	set_if_not_blank(data, "text", text)
	set_if_not_blank(data, "key", key)
	set_if_not_blank(data, "value", value)
	set_if_not_blank(data, "direction", direction)
	if not files.is_empty():
		data["files"] = files
	return data


static func set_if_not_blank(data: Dictionary[String, Variant], field: String, field_value: String) -> void:
	if StringUtils.is_not_blank(field_value):
		data[field] = field_value
	pass


func serialize() -> String:
	return JsonUtils.object_to_json(to_dict())
