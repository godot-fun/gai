class_name FilterCarousel
extends VisualEffect

## Full-screen post presets advance each assistant turn; failures briefly disturb the current frame.

const SHADER_PATH := "res://agent/views/visuals/filter_carousel/FilterCarousel.gdshader"
const TRANSITION_SECONDS := 0.64
const HOLD_SECONDS := 0.72
const FAULT_SECONDS := 0.58
const PLAYBACK_STRENGTH := 0.86
const UNUSED_PRESETS := &"filter_carousel_unused_presets"

## Rotate media before repeating an algorithm in a different treatment.
## The last entry in each family is its current showcase.
const FAMILIES := [
	[1, 4, 5, 10, 11, 18, 19, 21, 22, 37, 51, 57, 70, 71, 75, 88, 94], # Photography
	[2, 3, 6, 14, 15, 20, 23, 31, 32, 47, 48, 53, 54, 55, 56, 67, 89, 92, 95], # Print
	[7, 8, 9, 16, 17, 36, 43, 44, 45, 46, 52, 64, 68, 69, 90, 96], # Displays
	[12, 24, 25, 33, 34, 35, 40, 49, 50, 58, 59, 60, 72, 84, 85, 91, 97], # Optics
	[13, 30, 38, 41, 42, 62, 63, 65, 66, 73, 74, 81, 82, 98], # Signal processing
	[26, 27, 28, 29, 39, 61, 76, 77, 78, 79, 80, 83, 86, 87, 93, 99], # Geometry and materials
]

const PRESETS: Array[Dictionary] = preload("Presets.gd").PRESETS

var screen_rect: ColorRect
var incoming: ColorRect
var filter_material: ShaderMaterial
var incoming_material: ShaderMaterial
var preset_order: Array[int] = []
var preset_cursor := -1
var current_preset_name := ""
var next_index := -1
var progress := 0.0
var hold := 0.0
var pending_turn := false
var opening_turn := false
var fault := 0.0
var activity := 0.0
var energy := 0.0
var signal_time := 0.0


func _ready() -> void:
	super._ready()
	screen_rect = create_layer()
	incoming = create_layer()
	incoming.hide()
	filter_material = screen_rect.material
	incoming_material = incoming.material
	on_theme_changed()
	set_process(false)
	pass


## Both layers read the same canvas back buffer. Only draw the second during a reveal.
func create_layer() -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader_material := ShaderMaterial.new()
	shader_material.shader = load(SHADER_PATH)
	shader_material.set_shader_parameter("strength", 0.0)
	rect.material = shader_material
	add_child(rect)
	return rect


func on_theme_changed() -> void:
	set_shared("paper", Colors.app_background)
	# Theme refresh follows a UI scale change. Keep fine rulings at least one
	# physical pixel wide on small layouts and enlarge them with the type.
	set_shared("pattern_scale", maxf(1.0, DisplayScale.get_ui_scale()))
	pass


## A queued run reuses a visible node. Reverse a partial fade from its current
## opacity so the next reveal never flashes at full intensity for one frame.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	if should_show and visible and pending_turn and modulate.a < 1.0 and fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
		fade_tween = create_tween()
		fade_tween.tween_property(self, "modulate:a", 1.0, fade_in_seconds() * (1.0 - modulate.a))
		return
	super.set_visual_visible(should_show, animated)
	pass


func set_shared(key: StringName, value: Variant) -> void:
	filter_material.set_shader_parameter(key, value)
	incoming_material.set_shader_parameter(key, value)
	pass


func on_agent_start(_session_id: int) -> void:
	set_shared("protect_text", true)
	energy = 0.0
	set_fault(0.0)
	opening_turn = true
	pending_turn = false
	resume_preset_order()
	if visible and not current_preset_name.is_empty():
		# A queued session can take over while the previous session is fading.
		pending_turn = true
	else:
		preset_cursor = 0
		apply_preset(preset_order[0])
		set_filter_strength(PLAYBACK_STRENGTH)
		hold = HOLD_SECONDS
	set_process(true)
	pass


func on_turn_start(_session_id: int) -> void:
	# The opening preset already represents the first turn.
	if opening_turn:
		opening_turn = false
		return
	pending_turn = true
	set_process(true)
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if not chunk.is_empty():
		energy = combine_energy(energy, stream_energy_for_length(chunk.length()) * 4.0)
		set_process(true)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		set_fault(1.0)
		set_process(true)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	pending_turn = false
	# The layer replaces its effect node between runs. Leave only unseen indices
	# with that layer so independent windows and previews don't consume each other.
	var layer := get_parent() as VisualLayer
	if layer != null and preset_cursor + 1 < preset_order.size():
		layer.set_meta(UNUSED_PRESETS, preset_order.slice(preset_cursor + 1))
	# VisualLayer owns the final fade and checks its run id after this await.
	if StringUtils.is_not_blank(error_message) and not is_user_stop(error_message):
		set_fault(1.0)
		set_process(true)
		await get_tree().create_timer(FAULT_SECONDS * 0.65).timeout
	pass


func set_fault(value: float) -> void:
	fault = value
	set_shared("fault", value)
	pass


## Smooth streamed updates into a small frame-wide exposure adjustment.
func update_feedback(delta: float) -> void:
	if energy > 0.0 or activity > 0.0:
		energy = move_toward(energy, 0.0, delta * 0.42)
		activity = lerpf(activity, energy, 1.0 - exp(-delta * 6.0))
		if activity < 0.001 and energy <= 0.0:
			activity = 0.0
		set_shared("activity", activity)
	if fault > 0.0:
		set_fault(maxf(0.0, fault - delta / FAULT_SECONDS))
	# Keep the two layers on one continuous clock. Noise and signal errors
	# settle as the stream slows, leaving a stable frame for reading.
	var drive := maxf(activity, fault)
	if next_index >= 0:
		drive = 1.0
	elif hold > 0.0:
		drive = maxf(drive, smoothstep(0.0, HOLD_SECONDS, hold))
	if drive > 0.0:
		signal_time += delta * drive
		set_shared("signal_time", signal_time)
	pass


## Coalesce bursts of tool turns without cutting a reveal off or skipping unseen presets.
func _process(delta: float) -> void:
	update_feedback(delta)
	if next_index >= 0:
		progress = minf(1.0, progress + delta / TRANSITION_SECONDS)
		incoming_material.set_shader_parameter("reveal", progress)
		if progress >= 1.0:
			apply_preset(next_index)
			hold = HOLD_SECONDS
	else:
		hold = maxf(0.0, hold - delta)
		if pending_turn and hold <= 0.0:
			pending_turn = false
			show_next_preset()
	set_process(next_index >= 0 or pending_turn or hold > 0.0 or fault > 0.0 or activity > 0.0 or energy > 0.0)
	pass


func resume_preset_order() -> void:
	var layer := get_parent() as VisualLayer
	if layer != null and layer.has_meta(UNUSED_PRESETS):
		preset_order = layer.get_meta(UNUSED_PRESETS)
		layer.remove_meta(UNUSED_PRESETS)
		preset_cursor = -1
	else:
		rebuild_preset_order()
	pass


## Draw one treatment from every mode per round. Interleave shuffled families
## within each round so short sessions also see a range of different processes.
func rebuild_preset_order() -> void:
	preset_order.clear()
	var remaining: Dictionary[int, Array] = {}
	for index in range(PRESETS.size()):
		var mode := int(PRESETS[index]["mode"])
		if not remaining.has(mode):
			remaining[mode] = []
		remaining[mode].append(index)
	for variants: Array in remaining.values():
		variants.shuffle()
	var featured_mode := int(FAMILIES.pick_random().back())
	while not remaining.is_empty():
		var groups: Array[Array] = []
		for family: Array in FAMILIES:
			var group := family.filter(func(mode: int) -> bool: return remaining.has(mode))
			if not group.is_empty():
				group.shuffle()
				# Reserve one of the first six places for a new process.
				if preset_order.is_empty() and group.has(featured_mode):
					group.erase(featured_mode)
					group.append(featured_mode)
				groups.append(group)
		if groups.is_empty():
			# Preserve new presets even when the family map has not caught up.
			groups.append(remaining.keys())
		groups.shuffle()
		while not groups.is_empty():
			for group: Array in groups.duplicate():
				var mode := int(group.pop_back())
				# At a round boundary even a single remaining treatment can
				# repeat the previous mode. Swap the tail of the earlier round.
				if preset_order.size() > 1 and PRESETS[preset_order.back()]["mode"] == mode:
					var previous := int(preset_order.pop_back())
					preset_order.insert(preset_order.size() - 1, previous)
				preset_order.append(remaining[mode].pop_back())
				if remaining[mode].is_empty():
					remaining.erase(mode)
				if group.is_empty():
					groups.erase(group)
	# The mode with the most treatments is also the last card of every deck.
	if preset_order.size() > 1 and PRESETS[preset_order.front()]["mode"] == PRESETS[preset_order.back()]["mode"]:
		preset_order.push_front(preset_order.pop_at(1))
	preset_cursor = -1
	pass


func show_next_preset() -> void:
	if preset_cursor + 1 >= preset_order.size():
		rebuild_preset_order()
	preset_cursor += 1
	next_index = preset_order[preset_cursor]
	progress = 0.0
	configure_preset(incoming_material, PRESETS[next_index])
	incoming_material.set_shader_parameter("reveal", 0.0)
	incoming.show()
	set_process(true)
	pass


func apply_preset(index: int) -> void:
	if filter_material == null or index < 0 or index >= PRESETS.size():
		return
	incoming.hide()
	next_index = -1
	current_preset_name = PRESETS[index]["name"]
	configure_preset(filter_material, PRESETS[index])
	pass


func configure_preset(target: ShaderMaterial, preset: Dictionary) -> void:
	# Every optional key is reset to a neutral default. Without this reset, omitted keys would leak
	# values from the previous preset and make shuffled playback order affect the resulting look.
	target.set_shader_parameter("mode", int(preset["mode"]))
	target.set_shader_parameter("treatment", int(preset.get("treatment", 0)))
	target.set_shader_parameter("contrast", float(preset.get("contrast", 1.0)))
	target.set_shader_parameter("levels", float(preset.get("levels", 6.0)))
	target.set_shader_parameter("effect_scale", float(preset.get("scale", 3.0)))
	target.set_shader_parameter("grain_strength", float(preset.get("grain", 0.0)))
	target.set_shader_parameter("vignette_strength", float(preset.get("vignette", 0.08)))
	target.set_shader_parameter("ink_color", preset.get("ink", Color("181818")))
	target.set_shader_parameter("paper_color", preset.get("paper", Color("eeeeea")))
	target.set_shader_parameter("tint_color", preset.get("tint", Color.WHITE))
	pass


func find_first_mode(mode: int) -> int:
	for index in range(PRESETS.size()):
		if int(PRESETS[index]["mode"]) == mode:
			return index
	return 0


func set_filter_strength(value: float) -> void:
	if filter_material != null:
		set_shared("strength", clampf(value, 0.0, 1.0))
	pass


func current_strength() -> float:
	if filter_material == null:
		return 0.0
	return float(filter_material.get_shader_parameter("strength"))
