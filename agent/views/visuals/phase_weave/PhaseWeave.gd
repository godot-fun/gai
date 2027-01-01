class_name PhaseWeave
extends VisualEffect

## Treat the horizontal axis as staggered time. Each invisible vertical
## slice looks a little further back into the same gesture. Store motion
## only, so live text never leaves trails and the background stays clear.

const WEAVE_SHADER := preload("PhaseWeave.gdshader")
const TARGET_SLICE_WIDTH_PX := 38.0
const MIN_SLICE_COUNT := 28.0
const MAX_SLICE_COUNT := 96.0
const SAMPLE_RATE := 90.0
const DELAY_TICKS := 72
const TRANSIT_SECONDS := DELAY_TICKS / SAMPLE_RATE
const SETTLE_SECONDS := 5.0
const IDLE_EPSILON := 0.001

var screen_rect: ColorRect
var weave_material: ShaderMaterial
var active_slice_count := MIN_SLICE_COUNT
var slice_span := MIN_SLICE_COUNT
var temporal_energy := 0.0
var temporal_phase := 0.0
var temporal_direction := -1.0

# xy = amplitude and phase as a vector, z = event accent, w = error tint.
var motion := PackedVector4Array()
var columns := PackedVector4Array()
var head := 0
var live_ticks := 0
var fraction := 0.0
var strength := 0.0
var impulse := 0.0
var pressure := 0.0
var fault := 0.0
var sustained_time := 0.0
var busy: Dictionary[int, Dictionary] = {}
var closing := false


func _init() -> void:
	# Two extra samples bracket fractional delays. The spatial spline needs
	# one extra control point at either end of the slice boundaries.
	motion.resize(DELAY_TICKS + 3)
	columns.resize(int(MAX_SLICE_COUNT) + 3)
	pass


func _ready() -> void:
	super._ready()
	weave_material = ShaderMaterial.new()
	weave_material.shader = WEAVE_SHADER
	screen_rect = ColorRect.new()
	screen_rect.name = "PhaseWeaveSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.material = weave_material
	add_child(screen_rect)
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(update_processing)
	sync_palette()
	on_resized()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	weave_material.set_shader_parameter("paper", Colors.app_background)
	weave_material.set_shader_parameter("warp_color", VisualColor.appearance_color(accent, -0.024, 0.88))
	weave_material.set_shader_parameter("weft_color", VisualColor.appearance_color(accent, 0.226, 0.68))
	weave_material.set_shader_parameter("fault_color", Colors.error)
	weave_material.set_shader_parameter("night", ThemeColor.is_dark_theme())
	weave_material.set_shader_parameter("type_size", float(Typography.body_large))
	pass


func on_resized() -> void:
	# Keep wavelength continuous when the number of control points changes.
	slice_span = span_for_width(size.x)
	active_slice_count = slice_count_for_width(size.x)
	weave_material.set_shader_parameter("slice_count", active_slice_count)
	weave_material.set_shader_parameter("extent", size)
	weave_material.set_shader_parameter("span", slice_span)
	apply_shader_state()
	pass


func fade_in_seconds() -> float:
	return 0.10


func fade_out_seconds() -> float:
	return 0.20


func on_agent_start(_session_id: int) -> void:
	if not is_visible_in_tree():
		reset_temporal_field()
	else:
		# A queued run reuses this node and cancels the previous fade.
		closing = false
		fault = 0.0
		# Preserve the visible motion but never carry the old error tint
		# into the next run, even when it is still crossing the screen.
		var weight := modulate.a * smoothstep(0.0, 1.0, modulate.a)
		var keep := Vector4(weight, weight, weight, 0.0)
		for index in motion.size():
			motion[index] *= keep
		strength *= weight
		pressure *= weight
		apply_shader_state()
	pulse(0.94)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if is_user_stop(error_message):
		reset_temporal_field()
		return
	busy.clear()
	closing = true
	if StringUtils.is_not_blank(error_message):
		fault = 1.0
	pulse(0.86)
	# Send the final beat along the same timeline, then let the layer fade.
	if is_visible_in_tree() and is_processing():
		await get_tree().create_timer(TRANSIT_SECONDS + 0.16, false).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	pulse(0.42)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var level := 0.48 if stream_kind == OpenAiClient.STREAM_KIND_REASONING else 0.65
	energize(level + stream_energy_for_length(chunk.length(), 0.003, 0.0, 0.18))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pulse(0.72)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not busy.has(session_id):
		busy[session_id] = {}
	busy[session_id][tool_call_id] = true
	pulse(0.93)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if busy.has(session_id):
		busy[session_id].erase(tool_call_id)
		if busy[session_id].is_empty():
			busy.erase(session_id)
	if result.is_error:
		fault = 1.0
	pulse(1.0 if result.is_error else 0.82)
	pass


func on_session_detached(session_id: int) -> void:
	busy.erase(session_id)
	pass


func pulse(amount: float) -> void:
	impulse = maxf(impulse, minf(1.0, amount))
	energize(combine_energy(temporal_energy, amount))
	pass


func energize(level: float) -> void:
	# Reverse only after the tail has left the last column.
	if live_ticks == 0 and temporal_energy == 0.0 and level > 0.0:
		temporal_direction = -temporal_direction
	temporal_energy = maxf(temporal_energy, level)
	if not is_processing():
		update_processing()
	pass


func update_processing() -> void:
	if screen_rect == null:
		return
	var awake := is_visible_in_tree() and size.x > 1.0 and size.y > 1.0
	set_process(awake and (temporal_energy > 0.0 or live_ticks > 0 or not busy.is_empty()))
	screen_rect.visible = is_processing() and live_ticks > 0
	pass


func _process(delta: float) -> void:
	step_temporal_field(delta)
	apply_shader_state()
	pass


## Fixed-time samples keep the transit time independent of frame rate and
## slice count. Store a phasor so interpolation also works across the wrap.
func step_temporal_field(delta: float) -> void:
	fraction += clampf(delta, 0.0, 0.25) * SAMPLE_RATE
	var ticks := floori(fraction + 0.000001)
	fraction = maxf(0.0, fraction - ticks)
	var tool := not busy.is_empty()
	var sustain := 0.57 if tool else 0.0
	var beat_decay := (4.1 if closing else 2.1) / SAMPLE_RATE
	var energy_decay := (4.2 if closing else 0.64) / SAMPLE_RATE
	for tick in ticks:
		var target := maxf(temporal_energy, sustain)
		# Long replies keep moving, but leave the text calmer. A discrete
		# event brings back the full gesture without restarting the phase.
		if target == 0.0 or impulse > 0.0:
			sustained_time = 0.0
		else:
			sustained_time = minf(sustained_time + 1.0 / SAMPLE_RATE, SETTLE_SECONDS)
		var settled := smoothstep(1.7, SETTLE_SECONDS, sustained_time)
		target *= 1.0 - settled * (0.10 if tool else 0.42)
		strength = lerpf(strength, target, 0.118 if closing else 0.081)
		pressure = lerpf(pressure, impulse, 0.086)
		impulse = move_toward(impulse, 0.0, beat_decay)
		temporal_energy = move_toward(temporal_energy, 0.0, energy_decay)
		var speed := 1.72 + 1.12 * strength + (0.47 if tool else 0.0) - 0.33 * settled
		temporal_phase = fmod(temporal_phase + speed / SAMPLE_RATE, TAU)
		fault = move_toward(fault, 0.0, 1.75 / SAMPLE_RATE)
		head = (head + 1) % motion.size()
		if target == 0.0 and maxf(strength, pressure) < IDLE_EPSILON:
			strength = 0.0
			pressure = 0.0
			live_ticks = maxi(live_ticks - 1, 0)
		else:
			live_ticks = motion.size()
		motion[head] = Vector4(cos(temporal_phase) * strength, sin(temporal_phase) * strength, pressure, fault)
	pass


## Read one tick behind the writer so both neighboring samples exist at
## any display rate. GDScript's negative index wraps the older tap at zero.
func delayed_motion(progress: float) -> Vector4:
	var offset := clampf(progress, 0.0, 1.0) * DELAY_TICKS + 1.0 - fraction
	var start := floori(offset)
	var index := posmod(head - start, motion.size())
	return motion[index].lerp(motion[index - 1], offset - start)


func apply_shader_state() -> void:
	if weave_material == null:
		return
	update_processing()
	if not screen_rect.visible:
		return
	# The slower oscillation carries a wave across the page. A tool or
	# message boundary briefly opens the weave even between its crests.
	var count := int(active_slice_count)
	for i in range(-1, count + 2):
		var progress := float(i) / active_slice_count
		var sample := delayed_motion(progress)
		var wave := Vector2(sample.x, sample.y)
		var phase := wave.angle()
		var packet := smoothstep(-0.36, 0.98, cos(phase - progress * 4.10))
		var amplitude := lerpf(sample.z, wave.length(), packet)
		var turn := phase * 2.0 - (0.213 * slice_span + 3.0) * progress
		columns[i + 1] = Vector4(cos(turn) * amplitude, sin(turn) * amplitude, sample.z, sample.w)
	weave_material.set_shader_parameter("columns", columns)
	weave_material.set_shader_parameter("direction", temporal_direction)
	weave_material.set_shader_parameter("focus_rect", pointer_bounds())
	pass


## Hit testing always uses the original UI. Keep the point under the mouse
## and its button still, without flattening a whole panel-sized button.
func pointer_bounds() -> Vector4:
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null:
		return Vector4.ZERO
	var point := get_local_mouse_position()
	var pad := Vector2(3.5, 1.65) * Typography.body_large
	var bounds := Rect2(point - pad, pad * 2.0)
	if hovered is BaseButton:
		var to_local := get_global_transform_with_canvas().affine_inverse() * hovered.get_global_transform_with_canvas()
		var button := to_local * Rect2(Vector2.ZERO, hovered.size)
		bounds = bounds.merge(button).intersection(Rect2(point - pad * 2.0, pad * 4.0))
	return Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y)


func reset_temporal_field() -> void:
	busy.clear()
	closing = false
	fault = 0.0
	temporal_energy = 0.0
	temporal_phase = 0.0
	temporal_direction = -1.0
	pressure = 0.0
	impulse = 0.0
	strength = 0.0
	head = 0
	live_ticks = 0
	fraction = 0.0
	sustained_time = 0.0
	motion.fill(Vector4.ZERO)
	columns.fill(Vector4.ZERO)
	update_processing()
	pass


static func span_for_width(viewport_width: float) -> float:
	return clampf(viewport_width / TARGET_SLICE_WIDTH_PX, MIN_SLICE_COUNT, MAX_SLICE_COUNT)


static func slice_count_for_width(viewport_width: float) -> float:
	return roundf(span_for_width(viewport_width))
