class_name RippleSurface
extends SimulationEffect

## A shallow pool above the interface. Reasoning falls as fine rain, answers
## skip across the water, and a running tool keeps ringing at its own anchor.

const FIELD_SHADER := preload("RippleSurfaceField.gdshader")
const DISPLAY_SHADER := preload("RippleSurface.gdshader")
# Six steps cover SimulationEffect's maximum frame delta of 1/20 s.
# A front travels less than 0.8 cells per step at the highest field density.
const STEPS_PER_SECOND := 120.0
const PASS_COUNT := 6
const FIELD_ROWS := 384
const PLANE_WIDTH := 0.65
const RESIZE_DELAY := 0.12
const WAVE_SPEED := 0.246
const RUN_DAMPING := 0.59
const SETTLE_DAMPING := 0.09
const DROP_COST := 0.065
const DRIZZLE_COST := 0.078
const MAX_DROPS_PER_FRAME := 2 # One per stream, regardless of chunk size.
const SKIP_INTERVAL := 0.24
const RAIN_INTERVAL := 0.35
const STILL_SECONDS := 1.35
const MAX_SPLASHES := 4
const FALL_SECONDS := 0.36
const IMPACT_PHASE := 0.093
const SPLASH_SECONDS := 0.78
const OPENING := Vector2(0.61, 0.46)
const LINE_START := Vector2(0.19, 0.66)


class ToolWake:
	var session_id: int
	var call_id: String
	var point: Vector2

	func _init(session: int, call: String, anchor: Vector2) -> void:
		session_id = session
		call_id = call
		point = anchor
		pass


var content_rain := 0.0
var reasoning_rain := 0.0
var caret := LINE_START
var damping := RUN_DAMPING
var drop_delay := 0.0
var drizzle_delay := 0.0
var quiet_time := 0.0
var sequence := 0
var steps := 0
var step_fraction := 0.0
var resize_delay := 0.0
var fault_position := OPENING
var tool_wakes: Array[ToolWake] = []
var last_touch := Vector2.INF
var next_touch := 0.0
## xy = impact, z = size. Time runs from -1 to 0 on the way in, then to 1 on the rebound.
var splashes := PackedVector4Array()
var splash_count := 0


func _init() -> void:
	splashes.resize(MAX_SPLASHES)
	pass


func field_shader() -> Shader:
	return FIELD_SHADER


func display_shader() -> Shader:
	return DISPLAY_SHADER


func pass_kinds() -> PackedInt32Array:
	var kinds := PackedInt32Array()
	for i in range(PASS_COUNT):
		kinds.append(i)
	return kinds


## Keep a fixed density in pool space. Only the final optical pass runs
## at the full display resolution, even on a 4K desktop.
func compute_field_size() -> Vector2i:
	var extent := get_viewport().get_visible_rect().size
	var density := minf(1.0, FIELD_ROWS / maxf(extent.y, 1.0))
	return Vector2i(maxi(16, roundi(extent.x * PLANE_WIDTH * density)), maxi(16, roundi(extent.y * density)))


func on_viewport_size_changed() -> void:
	resize_delay = 0.0
	if compute_field_size() == chain.viewports[0].size:
		return
	if not chain.running or reset_frames > 0:
		super.on_viewport_size_changed()
	else:
		resize_delay = RESIZE_DELAY
	pass


## Stretch the existing texture during a window drag. When the aspect
## settles, seed the new grid from the last frame entirely on the GPU.
func transfer_field() -> void:
	var previous := chain
	previous.set_running(false)
	previous.name = "PreviousChain"
	chain = SimulationChain.new()
	chain.name = "SimulationChain"
	add_child(chain)
	chain.setup(field_shader(), pass_kinds(), compute_field_size())
	chain.set_pass_param(0, "state_tex", previous.get_texture())
	display_material.set_shader_parameter("field_tex", chain.get_texture())
	await RenderingServer.frame_post_draw
	chain.set_pass_param(0, "state_tex", chain.get_texture())
	previous.queue_free()
	pass


func activity_decay_per_second() -> float:
	return 0.72


func on_agent_start(session_id: int) -> void:
	super.on_agent_start(session_id)
	content_rain = 0.0
	reasoning_rain = 0.0
	drop_delay = 0.0
	drizzle_delay = 0.0
	quiet_time = 0.0
	sequence = 0
	caret = LINE_START
	next_touch = 0.0
	last_touch = Vector2.INF
	tool_wakes.clear()
	damping = RUN_DAMPING
	splash_count = 0
	steps = 0
	step_fraction = 0.0
	splash(OPENING, 1.0, true)
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	damping = SETTLE_DAMPING
	tool_wakes.clear()
	content_rain = 0.0
	reasoning_rain = 0.0
	if is_user_stop(error_message):
		activity_floor = 0.0
		failure_tint = 0.0
		return
	if StringUtils.is_not_blank(error_message):
		fault_position = OPENING
		queue_impulse(fault_position, 0.038, -0.85)
	await super.on_agent_end(session_id, error_message)
	pass


func on_turn_start(_session_id: int) -> void:
	queue_impulse(next_rain_position(), 0.026, -0.54)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length(), 0.0022, 0.014, 0.065)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_rain = minf(2.0 * DRIZZLE_COST, reasoning_rain + energy)
	else:
		content_rain = minf(2.0 * DROP_COST, content_rain + energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	content_rain = 0.0
	reasoning_rain = 0.0
	splash(caret, 0.54)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var anchor := tool_anchor(tool_name)
	tool_wakes.append(ToolWake.new(session_id, tool_call_id, anchor))
	splash(anchor, 0.91)
	pass


func on_session_detached(session_id: int) -> void:
	for i in range(tool_wakes.size() - 1, -1, -1):
		if tool_wakes[i].session_id == session_id:
			tool_wakes.remove_at(i)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	for i in range(tool_wakes.size()):
		var wake := tool_wakes[i]
		if wake.session_id == session_id and wake.call_id == tool_call_id:
			tool_wakes.remove_at(i)
			break
	var anchor := tool_anchor(tool_name)
	if result.is_error:
		failure_tint = 1.0
		fault_position = anchor
		for index in range(3):
			queue_impulse(anchor + Vector2.from_angle(float(index) * TAU / 3.0) * 0.048, 0.022, -0.44)
	else:
		queue_impulse(anchor, 0.025, 0.7)
	pass


## Observe clicks without consuming them. A slow drag leaves a wake even
## when the control underneath owns the actual selection or drag.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or activity_floor == 0.0 or not event is InputEventMouse:
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var point := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		splash(point / size, 0.73)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if field_time < next_touch or point.distance_to(last_touch) < 0.032 * size.y:
			return
		queue_impulse(point / size, 0.013, -0.11)
	else:
		return
	last_touch = point
	next_touch = field_time + 0.085
	pass


func step_field(delta: float) -> void:
	if resize_delay > 0.0:
		resize_delay = maxf(0.0, resize_delay - delta)
		if resize_delay == 0.0:
			transfer_field()
	# Fixed steps keep the number of writes to the half-float field
	# independent of the display refresh rate.
	if reset_frames > 0:
		steps = 0
		step_fraction = 0.0
	else:
		step_fraction += delta * STEPS_PER_SECOND
		steps = clampi(floori(step_fraction + 0.000001), 0, PASS_COUNT)
		step_fraction = maxf(0.0, step_fraction - steps)
	if activity_floor <= 0.0:
		return
	drop_delay -= delta
	drizzle_delay -= delta
	if content_rain >= DROP_COST and drop_delay <= 0.0:
		content_rain -= DROP_COST
		drop_delay = SKIP_INTERVAL + maxf(-delta, drop_delay)
		advance_caret()
		queue_impulse(caret, 0.018, -0.26)
	if reasoning_rain >= DRIZZLE_COST and drizzle_delay <= 0.0:
		reasoning_rain -= DRIZZLE_COST
		drizzle_delay = RAIN_INTERVAL + maxf(-delta, drizzle_delay)
		queue_impulse(next_rain_position(), 0.015, -0.18)
	quiet_time = quiet_time + delta if impulse_shapes.is_empty() else 0.0
	if quiet_time >= STILL_SECONDS:
		quiet_time = 0.0
		if tool_wakes.is_empty():
			splash(next_rain_position(), 0.58, true)
		else:
			# Rotate long-running tools instead of piling up waves in one frame.
			var wake: ToolWake = tool_wakes.pop_front()
			tool_wakes.append(wake)
			queue_impulse(wake.point, 0.024, -0.48)
	pass


## The first impact displaces water. As the cavity closes it throws a
## droplet into the air, which makes its own wave on re-entry.
func splash(point: Vector2, strength: float, falling: bool = false) -> void:
	if strength <= 0.0:
		return
	for i in range(splash_count):
		var current := splashes[i]
		if Vector2(current.x, current.y).distance_to(point) < 0.035:
			if current.w < 0.0 or current.w > 0.24:
				queue_impulse(point, 0.02, -0.37 * strength)
			return
	if splash_count >= MAX_SPLASHES:
		queue_impulse(point, 0.014 + 0.016 * strength, -0.95 * strength)
		return
	if not falling and not impact(point, strength):
		return
	splashes[splash_count] = Vector4(point.x, point.y, strength, -1.0 if falling else 0.0)
	splash_count += 1
	pass


func impact(point: Vector2, strength: float) -> bool:
	return queue_impulse(point, 0.010 * strength, -0.068 * strength)


func advance_splashes(delta: float) -> void:
	for i in range(splash_count - 1, -1, -1):
		var drop := splashes[i]
		var previous := drop.w
		var point := Vector2(drop.x, drop.y)
		var elapsed := delta / sqrt(drop.z)
		if previous < 0.0:
			drop.w += elapsed / FALL_SECONDS
			if drop.w >= 0.0:
				impact(point, drop.z)
				drop.w *= FALL_SECONDS / SPLASH_SECONDS
		else:
			drop.w += elapsed / SPLASH_SECONDS
		# Integrate the displaced volume as the bead sinks. Contact
		# starts at a point, then the cavity widens under the crown.
		if previous < IMPACT_PHASE and drop.w > 0.0:
			var pressure := smoothstep(0.0, IMPACT_PHASE, drop.w) - smoothstep(0.0, IMPACT_PHASE, previous)
			var reach := minf(1.0, drop.w / IMPACT_PHASE)
			var radius := (0.014 + 0.016 * drop.z) * (1.0 - 0.7 * (1.0 - reach) * (1.0 - reach))
			queue_impulse(point, radius, -1.04 * pressure * drop.z)
		if previous < 0.29 and drop.w >= 0.29:
			queue_impulse(point, 0.023 * drop.z, 0.29 * drop.z)
		if drop.w > 0.95:
			var entry := smoothstep(0.95, 1.0, drop.w) - smoothstep(0.95, 1.0, previous)
			queue_impulse(point, 0.016, -0.25 * drop.z * entry)
		if drop.w < 1.0:
			splashes[i] = drop
		else:
			splash_count -= 1
			splashes[i] = splashes[splash_count]
	pass


## Low-discrepancy steps spread successive hits over different parts of
## the window, including long silences between streamed messages.
func next_rain_position() -> Vector2:
	sequence += 1
	return Vector2(0.1 + fmod(0.46 + sequence * 0.754878, 1.0) * 0.8, 0.14 + fmod(sequence * 0.56984, 1.0) * 0.65)


func advance_caret() -> void:
	caret.x += 0.095
	if caret.x > 0.83:
		caret.x = 0.17
		caret.y = 0.56 if caret.y > 0.73 else caret.y + 0.12
	pass


## Time impact, rebound and re-entry to the exact simulation step.
## External events go to the first step. A frame with no steps leaves them queued.
func flush_impulses() -> void:
	for index in range(steps):
		advance_splashes(1.0 / STEPS_PER_SECOND)
		chain.set_pass_param(index, "impulse_count", impulse_shapes.size())
		if impulse_shapes.is_empty():
			continue
		quiet_time = 0.0
		var hits := PackedVector4Array(impulse_shapes)
		hits.resize(MAX_IMPULSES)
		chain.set_pass_param(index, "impulse_shapes", hits)
		impulse_shapes.clear()
		impulse_vectors.clear()
	pass


func apply_field_state() -> void:
	var travel := WAVE_SPEED * chain.viewports[0].size.y / STEPS_PER_SECOND
	chain.set_param("steps", steps)
	chain.set_param("travel", travel)
	chain.set_param("retention", pow(damping, 1.0 / STEPS_PER_SECOND))
	display_material.set_shader_parameter("lead", travel * step_fraction)
	display_material.set_shader_parameter("fault_position", fault_position)
	display_material.set_shader_parameter("splash_count", splash_count)
	if splash_count > 0:
		var ahead := step_fraction / STEPS_PER_SECOND
		display_material.set_shader_parameter("splash_lead", Vector2(ahead / FALL_SECONDS, ahead / SPLASH_SECONDS))
		display_material.set_shader_parameter("splashes", splashes)
	pass


func update_theme_presentation() -> void:
	if display_material == null:
		return
	var accent := ThemeColor.accent_theme_color()
	# Keep the hue rotation continuous across the whole color picker.
	var offset := sin((0.64 - accent.h) * TAU) * (0.12 if ThemeColor.is_light_theme() else 0.15)
	var deep := VisualColor.appearance_color(accent, offset, 0.85, 0.88)
	display_material.set_shader_parameter("paper", Colors.app_background)
	display_material.set_shader_parameter("accent_color", VisualColor.appearance_color(accent))
	display_material.set_shader_parameter("deep_color", deep)
	display_material.set_shader_parameter("error_color", Colors.error)
	display_material.set_shader_parameter("daylight", ThemeColor.is_light_theme())
	pass
