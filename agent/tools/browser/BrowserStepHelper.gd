class_name BrowserStepHelper
extends Object

## Converts model arguments into a typed batch. A rejected batch never exposes partial steps.

class ParseResult extends RefCounted:
	var steps: Array[BrowserStep] = []
	var error: String = StringUtils.EMPTY

	func is_valid() -> bool:
		return error.is_empty()
	pass


static func normalize_steps(raw_steps: Variant) -> ParseResult:
	var result := ParseResult.new()
	if raw_steps is not Array:
		result.error = "error: steps must be an array of step objects"
		return result
	if raw_steps.is_empty():
		result.error = "error: at least one step is required"
		return result

	var steps: Array[BrowserStep] = []
	for index in raw_steps.size():
		var entry: Variant = raw_steps[index]
		if entry is not Dictionary:
			result.error = StringUtils.format("error: steps[{}] must be an object", index)
			return result
		var step := BrowserStep.create(read_string(entry, "action"))
		result.error = read_fields(step, entry, index)
		if not result.is_valid():
			return result
		steps.append(step)
	result.steps = steps
	return result


## Read only the fields accepted by this action. Return the first validation error.
static func read_fields(step: BrowserStep, entry: Dictionary, index: int) -> String:
	var prefix := StringUtils.format("error: steps[{}]", index)
	if not BrowserStep.ACTIONS.has(step.action):
		return StringUtils.format("{}.action is not supported action:[{}] allowed:[{}]", prefix, step.action, ", ".join(BrowserStep.ACTIONS))

	var needs_target := BrowserStep.TARGETED_ACTIONS.has(step.action)
	if needs_target or step.action in [BrowserStep.ACTION_PRESS, BrowserStep.ACTION_SCROLL]:
		step.ref = read_string(entry, "ref")
		step.selector = read_string(entry, "selector")

	match step.action:
		BrowserStep.ACTION_TYPE:
			step.text = read_string(entry, "text")
			if step.text.is_empty():
				return prefix + " type needs a non-empty text"
		BrowserStep.ACTION_PRESS:
			step.key = read_string(entry, "key")
			if step.key.is_empty():
				return prefix + " press needs a non-empty key"
		BrowserStep.ACTION_SELECT:
			step.value = read_string(entry, "value")
			if step.value.is_empty():
				return prefix + " select needs a non-empty value"
		BrowserStep.ACTION_DRAG:
			step.to_ref = read_string(entry, "toRef")
			step.to_selector = read_string(entry, "toSelector")
		BrowserStep.ACTION_UPLOAD:
			step.files = read_files(entry.get("files"))
			if step.files.is_empty():
				return prefix + ".files must be a non-empty array of absolute local paths"
		BrowserStep.ACTION_SCROLL:
			step.direction = read_string(entry, "direction").to_lower()
			if step.direction not in ["", BrowserStep.DIRECTION_UP, BrowserStep.DIRECTION_DOWN]:
				return StringUtils.format("{}.direction must be up or down, got: [{}]", prefix, step.direction)
		BrowserStep.ACTION_DIALOG:
			step.value = read_string(entry, "value").to_lower()
			step.text = read_string(entry, "text")
			if step.value not in [BrowserStep.ANSWER_ACCEPT, BrowserStep.ANSWER_DISMISS]:
				return StringUtils.format("{}.value must be accept or dismiss, got: [{}]", prefix, step.value)

	if needs_target and step.ref.is_empty() and step.selector.is_empty():
		return StringUtils.format("{} {} needs a ref from the last snapshot, or a selector", prefix, step.action)
	if step.action == BrowserStep.ACTION_DRAG and step.to_ref.is_empty() and step.to_selector.is_empty():
		return prefix + " drag needs a drop target (toRef or toSelector)"
	return StringUtils.EMPTY


static func read_files(raw: Variant) -> Array[String]:
	var files: Array[String] = []
	if raw is not Array:
		return files
	for path: Variant in raw:
		if path is not String or not path.is_absolute_path() or path.contains("://"):
			return []
		files.append(path)
	return files


## Preserve numeric input as text without converting null to the literal "<null>".
static func read_string(entry: Dictionary, field: String) -> String:
	var raw: Variant = entry.get(field)
	return StringUtils.EMPTY if raw == null else str(raw).strip_edges()
