class_name ElectronicContours
extends VisualEffect

## A live relief map. Text and controls deflect the contours without moving the UI itself.
## Tools launch seismic fronts from stable positions on the map.

const CONTOURS_SHADER: Shader = preload("res://agent/views/visuals/electronic_contours/ElectronicContours.gdshader")
const TARGET_LINE_SPACING_PX := 8.5
const MIN_LINE_COUNT := 72.0
const MAX_LINE_COUNT := 260.0
const ENERGY_DECAY_PER_SECOND := 0.32
const STREAM_DECAY_PER_SECOND := 0.72
const SPRING_RATE := 8.5
## The slowest terrain oscillator runs at 1/32 of the raster phase.
const PHASE_PERIOD := TAU * 32.0
const QUAKE_SPEED := 0.72
const QUAKE_DECAY_PER_SECOND := 0.30
const ECHO_DECAY_PER_SECOND := 2.8
const IDLE_EPSILON := 0.001
const MAP_CENTER := Vector2(0.5, 0.55)

var screen_rect: ColorRect
var relief_material: ShaderMaterial
var relief_energy := 0.0
var relief_amount := 0.0
var relief_velocity := 0.0
var stream_drive := 0.0
var raster_phase := 0.0
var active_line_count := MIN_LINE_COUNT

## Each front packs the origin (xy), distance travelled (z) and signed energy (w).
## Keep the previous one alive when a result arrives before the tool's first wave has passed.
var quake := Vector4.ZERO
var echo := Vector4.ZERO

var quake_progress: float:
	get:
		return quake.z

var quake_energy: float:
	get:
		return absf(quake.w)


func _ready() -> void:
	super._ready()
	relief_material = ShaderMaterial.new()
	relief_material.shader = CONTOURS_SHADER
	sync_palette()
	screen_rect = ColorRect.new()
	screen_rect.name = "ElectronicContoursSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen_rect.material = relief_material
	add_child(screen_rect)
	visibility_changed.connect(update_processing)
	update_raster_layout()
	apply_shader_state()
	update_processing()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	relief_material.set_shader_parameter("paper", Colors.app_background)
	relief_material.set_shader_parameter("accent_color", VisualColor.appearance_color(accent))
	relief_material.set_shader_parameter("low_color", VisualColor.appearance_color(accent, 0.16))
	relief_material.set_shader_parameter("high_color", VisualColor.appearance_color(accent, -0.075))
	relief_material.set_shader_parameter("signal_color", Colors.warning)
	relief_material.set_shader_parameter("error_color", Colors.error)
	relief_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	pass


func on_resized() -> void:
	update_raster_layout()
	pass


func fade_in_seconds() -> float:
	return 0.10


func fade_out_seconds() -> float:
	return 0.34


func on_agent_start(_session_id: int) -> void:
	reset_relief(visible)
	pulse(0.55)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if is_user_stop(error_message):
		return
	var failed := StringUtils.is_not_blank(error_message)
	trigger_quake(1.0 if failed else 0.80, MAP_CENTER, failed)
	if is_visible_in_tree():
		await get_tree().create_timer(1.0 / QUAKE_SPEED - fade_out_seconds()).timeout
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	# Even one-character deltas sustain the map without making its brightness flicker
	# at the network packet rate. Longer chunks can still build up extra energy.
	stream_drive = maxf(stream_drive, 0.56 if stream_kind == OpenAiClient.STREAM_KIND_REASONING else 0.72)
	pulse(stream_energy_for_length(chunk.length(), 0.0017, 0.004, 0.042))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pulse(0.68)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	trigger_quake(0.94, tool_anchor(tool_name))
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	trigger_quake(1.0 if result.is_error else 0.78, tool_anchor(tool_name), result.is_error)
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	pulse(0.62)
	pass


func update_processing() -> void:
	set_process(is_visible_in_tree() and (relief_energy > 0.0 or stream_drive > 0.0 or relief_amount > 0.0))
	pass


func _process(delta: float) -> void:
	step_relief(delta)
	apply_shader_state()
	pass


func pulse(strength: float) -> void:
	relief_energy = combine_energy(relief_energy, strength)
	if not is_processing():
		update_processing()
	pass


func trigger_quake(strength: float, origin: Vector2 = MAP_CENTER, failed: bool = false) -> void:
	var intensity := clampf(strength, 0.0, 1.0)
	if intensity == 0.0:
		return
	pulse(intensity)
	# Coalesce near-simultaneous start/result events at the same source.
	if quake_energy > 0.0 and quake_progress < 0.10 and Vector2(quake.x, quake.y).is_equal_approx(origin):
		quake.w = combine_energy(quake_energy, intensity) * (-1.0 if failed or quake.w < 0.0 else 1.0)
		return
	echo = quake
	quake = Vector4(origin.x, origin.y, 0.0, -intensity if failed else intensity)
	pass


static func advance_front(front: Vector4, delta: float, decay: float) -> Vector4:
	if front.w == 0.0:
		return Vector4.ZERO
	front.z += delta * QUAKE_SPEED
	front.w = move_toward(front.w, 0.0, delta * decay)
	if front.z >= 1.0 or front.w == 0.0:
		return Vector4.ZERO
	return front


## Ease a wave in and out once per frame, independently of its signed simulation energy.
static func visible_front(front: Vector4) -> Vector4:
	front.w *= smoothstep(0.0, 0.045, front.z) * (1.0 - smoothstep(0.68, 1.0, front.z))
	return front


## Integrate a critically damped spring with the target sampled halfway through the step.
## Its rise and release stay smooth even when the frame rate drops during tool execution.
func step_relief(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.25)
	var charge := smoothstep(0.025, 0.68, relief_energy - ENERGY_DECAY_PER_SECOND * dt * 0.5)
	var target := maxf(charge, stream_drive - STREAM_DECAY_PER_SECOND * dt * 0.5)
	var offset := relief_amount - target
	var impulse := (relief_velocity + SPRING_RATE * offset) * dt
	var damping := exp(-SPRING_RATE * dt)
	var previous := relief_amount
	relief_amount = clampf(target + (offset + impulse) * damping, 0.0, 1.0)
	relief_velocity = (relief_velocity - SPRING_RATE * impulse) * damping
	raster_phase = fmod(raster_phase + dt * lerpf(0.28, 1.25, (previous + relief_amount) * 0.5), PHASE_PERIOD)
	relief_energy = move_toward(relief_energy, 0.0, ENERGY_DECAY_PER_SECOND * dt)
	stream_drive = move_toward(stream_drive, 0.0, STREAM_DECAY_PER_SECOND * dt)
	quake = advance_front(quake, dt, QUAKE_DECAY_PER_SECOND)
	echo = advance_front(echo, dt, ECHO_DECAY_PER_SECOND)
	if relief_energy == 0.0 and stream_drive == 0.0 and relief_amount < IDLE_EPSILON:
		relief_amount = 0.0
		relief_velocity = 0.0
		set_process(false)
	pass


func apply_shader_state() -> void:
	if relief_material == null:
		return
	# Removing the draw also skips the screen copy and mip chain during a quiet wait.
	screen_rect.visible = relief_amount > 0.0
	relief_material.set_shader_parameter("relief_amount", relief_amount)
	relief_material.set_shader_parameter("raster_phase", raster_phase)
	relief_material.set_shader_parameter("wave", visible_front(quake))
	relief_material.set_shader_parameter("echo", visible_front(echo))
	pass


func update_raster_layout() -> void:
	if relief_material == null or size.x <= 0.0 or size.y <= 0.0:
		return
	active_line_count = line_count_for_height(size.y)
	relief_material.set_shader_parameter("map_size", size)
	relief_material.set_shader_parameter("line_count", active_line_count)
	pass


## A queued run can take over midway through VisualLayer's fade. Carry only the visible
## intensity and phase across the handoff, never the previous run's impulses.
func reset_relief(keep_surface: bool = false) -> void:
	relief_energy = 0.0
	relief_amount = relief_amount * modulate.a if keep_surface else 0.0
	relief_velocity = 0.0
	stream_drive = 0.0
	if not keep_surface:
		raster_phase = 0.0
	quake = Vector4.ZERO
	echo = Vector4.ZERO
	apply_shader_state()
	update_processing()
	pass


static func line_count_for_height(viewport_height: float) -> float:
	if viewport_height <= 0.0:
		return MIN_LINE_COUNT
	return clampf(roundf(viewport_height / TARGET_LINE_SPACING_PX), MIN_LINE_COUNT, MAX_LINE_COUNT)
