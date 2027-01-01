class_name ElectronicContours
extends VisualEffect

## Light runs along the live silhouettes of the interface and the edges of the display.
## The distance field supplies the parallel traces. Native screen pixels protect the type.

const ContourField := preload("ContourField.gd")
const CONTOURS_SHADER := preload("ElectronicContours.gdshader")
const IGNITION_SECONDS := 1.15
const RELEASE_SECONDS := 0.88
const REOPEN_SECONDS := 0.38
const PULSE_SECONDS := 1.15
const PHASE_PERIOD := 32.0
const DECAY := 0.36

var field: ContourField
var screen_rect: ColorRect
var contour_material: ShaderMaterial
var busy: Dictionary[int, Dictionary] = {}
var charge := 0.0
var brightness := 0.0
var phase := 0.0
var ignition := 1.0
var closing := false
var release := 0.0
var tool_load := 0.0
var pulse := 1.0
var fault := 0.0
var pointer := Vector2.ZERO
var pointer_light := 0.0


func _ready() -> void:
	super._ready()
	field = ContourField.new()
	add_child(field)
	field.setup(self)
	contour_material = ShaderMaterial.new()
	contour_material.shader = CONTOURS_SHADER
	contour_material.set_shader_parameter("field", field.get_texture())
	screen_rect = ColorRect.new()
	screen_rect.name = "ElectronicContoursSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A directly mounted effect can share the default canvas with the source UI.
	if get_canvas_layer_node() == null:
		screen_rect.visibility_layer = 1 << ContourField.DISPLAY_BIT
	screen_rect.material = contour_material
	add_child(screen_rect)
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(on_resized)
	sync_palette()
	on_resized()
	pass


func on_theme_changed() -> void:
	sync_palette()
	on_resized()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	contour_material.set_shader_parameter("paper", Colors.app_background)
	contour_material.set_shader_parameter("accent_color", VisualColor.appearance_color(accent))
	contour_material.set_shader_parameter("low_color", VisualColor.appearance_color(accent, 0.185, 0.82, 0.94))
	contour_material.set_shader_parameter("high_color", VisualColor.appearance_color(accent, 0.06, 0.68))
	contour_material.set_shader_parameter("signal_color", Colors.warning)
	contour_material.set_shader_parameter("error_color", Colors.error)
	contour_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	pass


func on_resized() -> void:
	if field == null:
		return
	if is_visible_in_tree() and size.x > 1.0 and size.y > 1.0:
		var rect := get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size)
		var pitch := maxf(1.0, DisplayScale.get_ui_scale())
		field.fit(rect, pitch)
		contour_material.set_shader_parameter("map_size", rect.size)
		contour_material.set_shader_parameter("pitch", pitch)
	else:
		field.shrink()
	update_processing()
	pass


func fade_in_seconds() -> float:
	return 0.12


func fade_out_seconds() -> float:
	return 0.26


func on_agent_start(_session_id: int) -> void:
	# A queued run can interrupt the final sweep or the parent alpha tween.
	brightness = brightness * modulate.a if visible else 0.0
	if brightness == 0.0:
		phase = 0.0
		ignition = 0.0
		release = 0.0
	busy.clear()
	closing = false
	tool_load = 0.0
	pulse = 1.0
	fault = 0.0
	pointer_light = 0.0
	charge = 0.88
	if field != null:
		pointer = get_local_mouse_position()
		field.priming = true
	update_processing()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	busy.clear()
	if is_user_stop(error_message):
		return
	closing = true
	discharge(StringUtils.is_not_blank(error_message))
	var remaining := (1.0 - release) * RELEASE_SECONDS - fade_out_seconds()
	if is_visible_in_tree() and remaining > 0.0:
		await get_tree().create_timer(remaining).timeout
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var reasoning := stream_kind == OpenAiClient.STREAM_KIND_REASONING
	var level := 0.66 if reasoning else 0.88
	energize(level + stream_energy_for_length(chunk.length(), 0.002, 0.0, 0.12))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	energize(0.94)
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	energize(0.78)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not busy.has(session_id):
		busy[session_id] = {}
	busy[session_id][tool_call_id] = true
	energize(1.0)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if busy.has(session_id):
		busy[session_id].erase(tool_call_id)
		if busy[session_id].is_empty():
			busy.erase(session_id)
	discharge(result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	busy.erase(session_id)
	pass


func energize(level: float) -> void:
	charge = maxf(charge, minf(level, 1.0))
	if not is_processing():
		update_processing()
	pass


func discharge(failed: bool) -> void:
	# Fast batches share one advancing front. Keep a failure visible through a
	# simultaneous successful result from another session.
	if pulse > 0.18 or failed and fault == 0.0:
		pulse = 0.0
	if failed:
		fault = 1.0
	energize(1.0)
	pass


func update_processing() -> void:
	var awake := is_visible_in_tree() and size.x > 1.0 and size.y > 1.0
	set_process(awake and (charge > 0.0 or brightness > 0.0 or not busy.is_empty()))
	if field != null:
		var drawing := is_processing() and brightness > 0.0
		screen_rect.visible = drawing
		field.set_running(drawing)
	pass


func _process(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.25)
	var cursor := get_local_mouse_position()
	if not cursor.is_equal_approx(pointer):
		if Rect2(Vector2.ZERO, size).has_point(cursor):
			pointer_light = 1.0
		pointer = cursor
	var was_drawing := screen_rect.visible
	advance(dt)
	if was_drawing != (brightness > 0.0):
		update_processing()
	if screen_rect.visible:
		field.advance(dt)
	contour_material.set_shader_parameter("brightness", brightness)
	contour_material.set_shader_parameter("cycle", phase / PHASE_PERIOD)
	contour_material.set_shader_parameter("sweep", Vector2(ignition, release))
	contour_material.set_shader_parameter("tool", Vector3(tool_load, pulse, fault))
	contour_material.set_shader_parameter("pointer", Vector3(pointer.x / size.x, pointer.y / size.y, pointer_light))
	pass


func advance(delta: float) -> void:
	var target := maxf(charge - DECAY * delta * 0.5, 0.72 if not busy.is_empty() else 0.0)
	brightness = lerpf(brightness, target, 1.0 - exp(-9.0 * delta))
	charge = maxf(0.0, charge - DECAY * delta)
	if charge == 0.0 and busy.is_empty() and brightness < 0.001:
		brightness = 0.0
	phase = fmod(phase + delta, PHASE_PERIOD)
	ignition = minf(1.0, ignition + delta / IGNITION_SECONDS)
	if closing:
		release = minf(1.0, release + delta / RELEASE_SECONDS)
	else:
		release = maxf(0.0, release - delta / REOPEN_SECONDS)
	tool_load = lerpf(tool_load, float(not busy.is_empty()), 1.0 - exp(-6.5 * delta))
	pulse = minf(1.0, pulse + delta / PULSE_SECONDS)
	fault = maxf(0.0, fault - delta / PULSE_SECONDS)
	pointer_light = maxf(0.0, pointer_light - 1.3 * delta)
	pass
