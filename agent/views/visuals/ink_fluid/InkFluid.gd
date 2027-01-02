class_name InkFluid
extends SimulationEffect

## Two moving brushes feed a shared current. The coarse grid solves the
## water velocity, while a finer pair of passes transports the pigments.
const FIELD_SHADER := preload("InkFluidField.gdshader")
const DISPLAY_SHADER := preload("InkFluid.gdshader")
const PIGMENT_SHADER := preload("InkPigment.gdshader")
const PRESSURE_ITERATIONS := 7
const MAX_GRID := 512
const POUR_COST := 0.048
const POUR_INTERVAL := 0.22
const RESIZE_DELAY := 0.14

var pigment: SimulationChain
var resize_delay := 0.0
var content_pour := 0.0
var reasoning_pour := 0.0
var content_delay := 0.0
var reasoning_delay := 0.0
var quiet_time := 0.0
var next_answer := false
var pointer := Vector2.INF
var brush_tip := Vector2.INF
var fault_position := Vector2.ZERO


func field_shader() -> Shader:
	return FIELD_SHADER


func display_shader() -> Shader:
	return DISPLAY_SHADER


func pass_kinds() -> PackedInt32Array:
	var kinds := PackedInt32Array([0])
	for _index in range(PRESSURE_ITERATIONS):
		kinds.append(1)
	kinds.append(2)
	return kinds


func compute_field_size() -> Vector2i:
	var extent := get_viewport().get_visible_rect().size
	return field_size_for_screen(extent, maxf(2.0, maxf(extent.x, extent.y) / MAX_GRID))


func _ready() -> void:
	super._ready()
	setup_grids()
	pass


func setup_grids() -> void:
	# Start with a wide pressure stencil to move water across a whole plume,
	# then refine at cell scale to retain the small eddies.
	for i in range(PRESSURE_ITERATIONS):
		chain.set_pass_param(i + 1, "spacing", float(maxi(16 >> i, 1)))
	# The innermost viewports draw first, before the solver overwrites
	# last frame's projected velocity and its fresh pigment deposits.
	pigment = SimulationChain.new()
	pigment.name = "Pigment"
	chain.viewports[0].add_child(pigment)
	pigment.setup(PIGMENT_SHADER, PackedInt32Array([0, 1]), chain.viewports[0].size * 2)
	pigment.set_param("flow_tex", chain.get_texture())
	display_material.set_shader_parameter("field_tex", pigment.get_texture())
	pass


func _process(delta: float) -> void:
	super._process(delta)
	pigment.set_running(chain.running)
	pass


func on_viewport_size_changed() -> void:
	resize_delay = RESIZE_DELAY
	pass


## Stretch during a drag, then sample both old grids for a single frame
## to preserve momentum and pigment when the window settles.
func resize_grids() -> void:
	var grid := compute_field_size()
	if grid == chain.viewports[0].size:
		return
	var old_flow := chain
	var old_pigment := pigment
	old_flow.set_running(false)
	old_pigment.set_running(false)
	old_flow.name = "PreviousFlow"
	chain = SimulationChain.new()
	chain.name = "SimulationChain"
	add_child(chain)
	chain.setup(field_shader(), pass_kinds(), grid)
	setup_grids()
	chain.set_pass_param(0, "state_tex", old_flow.get_texture())
	pigment.set_pass_param(0, "state_tex", old_pigment.get_texture())
	pigment.set_param("flow_tex", old_flow.get_texture())
	await RenderingServer.frame_post_draw
	chain.set_pass_param(0, "state_tex", chain.get_texture())
	pigment.set_pass_param(0, "state_tex", pigment.get_texture())
	pigment.set_param("flow_tex", chain.get_texture())
	old_flow.queue_free()
	pass


func activity_decay_per_second() -> float:
	return 0.74


func on_agent_start(session_id: int) -> void:
	super.on_agent_start(session_id)
	content_pour = 0.0
	reasoning_pour = 0.0
	content_delay = 0.0
	reasoning_delay = 0.0
	quiet_time = 0.0
	next_answer = false
	pointer = Vector2.INF
	brush_tip = Vector2.INF
	queue_impulse(Vector2(0.2, 0.63), 0.222, 1.0, Vector4(0.47, -0.23, 0.47, 0.7))
	queue_impulse(Vector2(0.795, 0.58), 0.209, -0.95, Vector4(-0.38, 0.28, -0.46, 2.2))
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	content_pour = 0.0
	reasoning_pour = 0.0
	if is_user_stop(error_message):
		activity_floor = 0.0
		failure_tint = 0.0
		return
	if StringUtils.is_not_blank(error_message):
		fault_position = Vector2(0.5, 0.64)
		queue_impulse(fault_position, 0.115, 1.0, Vector4(0.0, -0.2, -0.5, field_time))
	await super.on_agent_end(session_id, error_message)
	pass


func on_turn_start(_session_id: int) -> void:
	var point := Vector2(0.5 + 0.19 * sin(field_time), 0.76)
	queue_impulse(point, 0.215, 0.59, Vector4(-0.31, 0.083, -0.25, field_time + 1.4))
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length(), 0.003, 0.015, 0.065)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_pour = minf(reasoning_pour + energy, 2.0 * POUR_COST)
	else:
		content_pour = minf(content_pour + energy, 2.0 * POUR_COST)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	content_pour = 0.0
	reasoning_pour = 0.0
	pour(true, 1.4)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	queue_impulse(tool_anchor(tool_name), 0.134, 0.9, Vector4(0.06, -0.08, 0.5, field_time))
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	var anchor := tool_anchor(tool_name)
	if result.is_error:
		failure_tint = 1.0
		fault_position = anchor
		queue_impulse(anchor, 0.115, 1.0, Vector4(-0.14, 0.18, -0.55, field_time))
	else:
		queue_impulse(anchor, 0.067, -0.7, Vector4(0.12, 0.05, -0.34, field_time))
	pass


func pour(answer: bool, strength: float) -> void:
	var t := field_time * 0.86
	if answer:
		var tip := Vector2(0.48 - 0.36 * cos(t), 0.72 - 0.145 * sin(t * 2.0 + 0.6))
		queue_impulse(tip, 0.126 * strength, 0.38 * strength, Vector4(0.21 * sin(t), -0.15, 0.21 * cos(t * 2.3), t))
	else:
		var tip := Vector2(0.57 + 0.31 * cos(t * 0.89), 0.4 + 0.18 * sin(t * 1.7))
		queue_impulse(tip, 0.123 * strength, -0.38 * strength, Vector4(-0.18 * sin(t), 0.12, -0.19 * sin(t * 2.1), t))
	quiet_time = 0.0
	pass


## Observe left drags without intercepting clicks or text selection.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or activity_floor <= 0.0 or not event is InputEventMouse:
		return
	var point := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	if not Rect2(Vector2.ZERO, size).has_point(point):
		brush_tip = Vector2.INF
		pointer = Vector2.INF
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = point if event.pressed else Vector2.INF
		brush_tip = pointer
		if event.pressed:
			queue_impulse(point / size, 0.062, 0.66, Vector4(0.08, -0.09, 0.34, field_time))
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		pointer = point
		if brush_tip == Vector2.INF:
			brush_tip = point
	pass


func drag_brush() -> void:
	if pointer == Vector2.INF or minf(size.x, size.y) <= 0.0:
		return
	var motion := (pointer - brush_tip) / minf(size.x, size.y)
	if motion.length() < 0.018:
		return
	var direction := motion.normalized() * 0.13
	queue_impulse(pointer / size, 0.048, 0.36, Vector4(direction.x, direction.y, 0.055, field_time))
	brush_tip = pointer
	pass


func step_field(delta: float) -> void:
	if resize_delay > 0.0:
		resize_delay = maxf(0.0, resize_delay - delta)
		if resize_delay == 0.0:
			resize_grids()
	if chain != null:
		chain.set_pass_param(0, "dt", delta)
		pigment.set_param("dt", delta)
		pigment.set_param("reset", reset_frames > 0)
		display_material.set_shader_parameter("fault_position", fault_position)
	content_delay = maxf(0.0, content_delay - delta)
	reasoning_delay = maxf(0.0, reasoning_delay - delta)
	if content_pour >= POUR_COST and content_delay <= 0.0:
		content_pour -= POUR_COST
		content_delay = POUR_INTERVAL
		pour(true, 1.0)
	if reasoning_pour >= POUR_COST and reasoning_delay <= 0.0:
		reasoning_pour -= POUR_COST
		reasoning_delay = POUR_INTERVAL
		pour(false, 1.0)
	if activity_floor > 0.0:
		drag_brush()
		quiet_time += delta
		if quiet_time > 0.92:
			pour(next_answer, 1.22)
			next_answer = not next_answer
	pass


func update_theme_presentation() -> void:
	if display_material == null:
		return
	var accent := ThemeColor.accent_theme_color()
	# A neutral accent has no meaningful hue. Let it approach silver
	# and slate instead of saturating the color picker's default red.
	var chroma := smoothstep(0.0, 0.45, accent.s * accent.v)
	var answer := VisualColor.appearance_color(accent, 0.0, 0.94)
	var thought := VisualColor.appearance_color(accent, 0.156, 0.88)
	answer.s *= chroma
	thought = Color.from_hsv(0.605, 0.32, thought.v * 0.82).lerp(thought, chroma)
	display_material.set_shader_parameter("paper", Colors.app_background)
	display_material.set_shader_parameter("answer_color", answer)
	display_material.set_shader_parameter("thought_color", thought)
	display_material.set_shader_parameter("error_color", Colors.error)
	display_material.set_shader_parameter("daylight", ThemeColor.is_light_theme())
	pass
