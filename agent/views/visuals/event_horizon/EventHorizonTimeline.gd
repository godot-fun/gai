class_name EventHorizonTimeline
extends RefCounted

## A tiny deterministic replacement for the film's GSAP master timeline. One
## [EventHorizonTimeline] owns a single sequence: `to`/`set_value` tween fields on any
## object, `call_at` fires one-shot steps, `pause_at` holds time until [method resume].
## Time is advanced explicitly by the director, so replays and manual stepping behave
## exactly like the browser build and never stack.

class Entry extends RefCounted:
	var target: Object
	var property: StringName
	var from_value: Variant
	var to_value: Variant
	## Start values are captured when the tween first becomes active, so chained tweens
	## on the same property start from the value the previous one reached.
	var from_captured := false
	var start := 0.0
	var duration := 0.0
	var easing := "linear"
	var order := 0


class CallStep extends RefCounted:
	var at := 0.0
	var callback: Callable
	var pause := false
	var fired := false


var time := 0.0
var paused := false
var finished := false
var cursor := 0.0
var _entries: Array[Entry] = []
var _steps: Array[CallStep] = []
var _order := 0


func duration() -> float:
	var total := cursor
	for step: CallStep in _steps:
		total = maxf(total, step.at)
	return total


func property_tween(target: Object, properties: Dictionary, seconds: float, at := -1.0, easing := "linear") -> void:
	var start_time := at if at >= 0.0 else cursor
	for key: Variant in properties:
		var property := StringName(key)
		var entry := Entry.new()
		entry.target = target
		entry.property = property
		entry.from_value = target.get(property)
		entry.to_value = properties[key]
		entry.start = start_time
		entry.duration = maxf(0.0, seconds)
		entry.easing = easing
		entry.order = _order
		_order += 1
		_entries.append(entry)
	cursor = maxf(cursor, start_time + maxf(0.0, seconds))
	finished = false
	pass


func set_value(target: Object, properties: Dictionary, at := -1.0) -> void:
	property_tween(target, properties, 0.0, at)
	pass


func call_at(at: float, callback: Callable) -> void:
	var step := CallStep.new()
	step.at = at
	step.callback = callback
	_steps.append(step)
	cursor = maxf(cursor, at)
	finished = false
	pass


## Fires [param callback] at [param at] and freezes the clock until [method resume].
func pause_at(at: float, callback: Callable) -> void:
	var step := CallStep.new()
	step.at = at
	step.callback = callback
	step.pause = true
	_steps.append(step)
	cursor = maxf(cursor, at)
	finished = false
	pass


func resume() -> void:
	paused = false
	pass


func is_paused() -> bool:
	return paused


func kill() -> void:
	_entries.clear()
	_steps.clear()
	finished = true
	pass


func advance(dt: float) -> void:
	if paused or finished:
		return
	set_time(time + dt)
	pass


## Absolute-time evaluation, used by the director's wall clock so the film keeps its
## authored real-time length even when a frame runs long.
func set_time(value: float) -> void:
	if paused or finished or value <= time:
		return
	time = value
	var pending: Array[CallStep] = []
	for step: CallStep in _steps:
		if not step.fired and time >= step.at:
			pending.append(step)
	pending.sort_custom(func(a: CallStep, b: CallStep) -> bool: return a.at < b.at)
	for step: CallStep in pending:
		step.fired = true
		if step.pause:
			paused = true
		step.callback.call()
	apply_values()
	if time >= duration() + 1e-4:
		finished = true
	pass


## Evaluates every property to the value of the latest tween that has started.
func apply_values() -> void:
	var latest: Dictionary[String, Entry] = {}
	for entry: Entry in _entries:
		if entry.start > time + 1e-6:
			continue
		var key := "%d|%s" % [entry.target.get_instance_id(), entry.property]
		var current: Entry = latest.get(key)
		if current == null or entry.start > current.start or (entry.start == current.start and entry.order > current.order):
			latest[key] = entry
	for key: String in latest:
		var entry: Entry = latest[key]
		if not is_instance_valid(entry.target):
			continue
		if entry.duration <= 0.0:
			entry.target.set(entry.property, entry.to_value)
			continue
		if not entry.from_captured:
			entry.from_value = entry.target.get(entry.property)
			entry.from_captured = true
		var k := clampf((time - entry.start) / entry.duration, 0.0, 1.0)
		entry.target.set(entry.property, lerp_value(entry.from_value, entry.to_value, ease_value(entry.easing, k)))
	pass


static func ease_value(kind: String, t: float) -> float:
	var k := clampf(t, 0.0, 1.0)
	match kind:
		"power1.in":
			return k
		"power1.out":
			return 1.0 - pow(1.0 - k, 2.0)
		"power1.inOut":
			return 3.0 * k * k - 2.0 * k * k * k
		"power2.in":
			return k * k
		"power2.out":
			return 1.0 - pow(1.0 - k, 3.0)
		"power2.inOut":
			return 4.0 * k * k * k if k < 0.5 else 1.0 - pow(-2.0 * k + 2.0, 3.0) * 0.5
		"power3.in":
			return k * k * k
		"power3.out":
			return 1.0 - pow(1.0 - k, 4.0)
		"power3.inOut":
			return 4.0 * k * k * k if k < 0.5 else 1.0 - pow(-2.0 * k + 2.0, 4.0) * 0.5
		"expo.in":
			return 0.0 if k <= 0.0 else pow(2.0, 10.0 * k - 10.0)
		"expo.out":
			return 1.0 if k >= 1.0 else 1.0 - pow(2.0, -10.0 * k)
		"sine.inOut":
			return -(cos(PI * k) - 1.0) * 0.5
		"power2.outElastic", "elastic":
			return 1.0 - pow(1.0 - k, 3.0)
		_:
			return k


static func lerp_value(from_value: Variant, to_value: Variant, k: float) -> Variant:
	if from_value is float or to_value is float or from_value is int or to_value is int:
		return lerpf(float(from_value), float(to_value), k)
	if from_value is Vector2 and to_value is Vector2:
		return (from_value as Vector2).lerp(to_value, k)
	if from_value is Vector3 and to_value is Vector3:
		return (from_value as Vector3).lerp(to_value, k)
	if from_value is Color and to_value is Color:
		return (from_value as Color).lerp(to_value, k)
	return to_value if k >= 0.5 else from_value
