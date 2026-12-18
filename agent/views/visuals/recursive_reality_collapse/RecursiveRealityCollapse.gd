class_name RecursiveRealityCollapse
extends VisualEffect

## Folds the rendered application into a recursive stack of moving realities. Streamed text
## opens progressively deeper copies and occasionally escapes from the innermost visible layer;
## message completion pulls every layer back through the original surface at once.

const REALITY_SHADER: Shader = preload("res://agent/views/visuals/recursive_reality_collapse/RecursiveRealityCollapse.gdshader")
const MAX_DEPTH := 7.0
const DEPTH_SPRING := 42.0
const DEPTH_DAMPING := 10.5
const ECHO_INTERVAL_SECONDS := 0.28
const ECHO_MIN_CHARACTERS := 7
const ECHO_MAX_CHARACTERS := 18
const MAX_TEXT_ECHOES := 4

var screen_rect: ColorRect
var reality_material: ShaderMaterial
var depth: float = 0.0
var target_depth: float = 0.0
var depth_velocity: float = 0.0
var event_energy: float = 0.0
var collapse_wave: float = 0.0
var phase: float = 0.0
var direction: float = 1.0
var echo_cooldown: float = 0.0
var pending_echo_text: String = ""
var text_echoes: Array[Label] = []


func _ready() -> void:
	super._ready()
	screen_rect = ColorRect.new()
	screen_rect.name = "RecursiveRealitySurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reality_material = ShaderMaterial.new()
	reality_material.shader = REALITY_SHADER
	reality_material.set_shader_parameter("accent_color", ThemeColor.accent_theme_color())
	screen_rect.material = reality_material
	add_child(screen_rect)
	apply_shader_state()
	pass


func on_theme_color_changed() -> void:
	update_accent_color()
	pass


func fade_in_seconds() -> float:
	return 0.18


func fade_out_seconds() -> float:
	return 0.30


func on_agent_start(_session_id: int) -> void:
	reset_reality()
	target_depth = 2.7
	event_energy = 0.72
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	begin_collapse(1.0 if StringUtils.is_not_blank(error_message) else 0.78)
	if not is_inside_tree():
		return
	var start_msec := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_msec < 1250 and (depth > 0.04 or absf(depth_velocity) > 0.08):
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	if target_depth < 1.8:
		target_depth = 1.8
	direction = -direction
	event_energy = combine_energy(event_energy, 0.42)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var depth_step := clampf(0.10 + float(chunk.length()) * 0.010, 0.10, 0.46)
	target_depth = minf(MAX_DEPTH, maxf(target_depth, depth + 0.35) + depth_step)
	event_energy = combine_energy(event_energy, clampf(0.08 + float(chunk.length()) * 0.006, 0.08, 0.34))
	pending_echo_text += chunk.replace("\n", " ")
	if should_emit_echo(pending_echo_text, echo_cooldown):
		spawn_text_echo(trim_echo_text(pending_echo_text), stream_kind)
		pending_echo_text = ""
		echo_cooldown = ECHO_INTERVAL_SECONDS
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	if not pending_echo_text.strip_edges().is_empty():
		spawn_text_echo(trim_echo_text(pending_echo_text), OpenAiClient.STREAM_KIND_CONTENT)
	pending_echo_text = ""
	begin_collapse(0.72)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	target_depth = minf(MAX_DEPTH, maxf(target_depth, depth) + 1.15)
	event_energy = combine_energy(event_energy, 0.88)
	spawn_text_echo(ToolVisualDisplay.localized_name(tool_name, tool_name.to_upper()), "tool")
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	direction = -direction
	event_energy = combine_energy(event_energy, 1.0 if result.is_error else 0.62)
	if result.is_error:
		collapse_wave = 1.0
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	step_reality(delta)
	apply_shader_state()
	pass


func step_reality(delta: float) -> void:
	var safe_delta := minf(delta, 1.0 / 20.0)
	var acceleration := (target_depth - depth) * DEPTH_SPRING - depth_velocity * DEPTH_DAMPING
	depth_velocity += acceleration * safe_delta
	depth = clampf(depth + depth_velocity * safe_delta, 0.0, MAX_DEPTH)
	if depth <= 0.0 and depth_velocity < 0.0:
		depth_velocity = 0.0
	phase = fmod(phase + safe_delta * lerpf(0.55, 2.8, event_energy), TAU * 16.0)
	event_energy = move_toward(event_energy, 0.0, safe_delta * 0.62)
	collapse_wave = move_toward(collapse_wave, 0.0, safe_delta * 1.35)
	echo_cooldown = maxf(0.0, echo_cooldown - safe_delta)
	pass


func begin_collapse(strength: float) -> void:
	target_depth = 0.0
	depth_velocity -= 2.8 + clampf(strength, 0.0, 1.0) * 3.8
	collapse_wave = maxf(collapse_wave, clampf(strength, 0.0, 1.0))
	event_energy = combine_energy(event_energy, strength)
	pass


func apply_shader_state() -> void:
	if reality_material == null:
		return
	reality_material.set_shader_parameter("recursion_depth", depth)
	reality_material.set_shader_parameter("depth_velocity", depth_velocity / 8.0)
	reality_material.set_shader_parameter("event_energy", event_energy)
	reality_material.set_shader_parameter("collapse_wave", collapse_wave)
	reality_material.set_shader_parameter("phase", phase)
	reality_material.set_shader_parameter("direction", direction)
	pass


func update_accent_color() -> void:
	if reality_material != null:
		reality_material.set_shader_parameter("accent_color", ThemeColor.accent_theme_color())
	for echo: Label in text_echoes:
		if is_instance_valid(echo):
			echo.add_theme_color_override("font_color", ThemeColor.accent_theme_color())
	pass


func spawn_text_echo(text: String, stream_kind: String) -> void:
	if text.is_empty() or not is_inside_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	prune_text_echoes()
	if text_echoes.size() >= MAX_TEXT_ECHOES:
		var oldest: Label = text_echoes.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	var echo := Label.new()
	echo.name = "RealityTextEcho"
	echo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	echo.text = text
	echo.add_theme_font_override("font", Fonts.medium())
	echo.add_theme_font_size_override("font_size", Typography.label_large)
	var color := ThemeColor.accent_theme_color()
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		color = color.lerp(Colors.secondary_text, 0.42)
	elif stream_kind == "tool":
		color = color.lerp(Colors.success, 0.34)
	echo.add_theme_color_override("font_color", color)
	echo.add_theme_color_override("font_outline_color", Color(Colors.app_background, 0.92))
	echo.add_theme_constant_override("outline_size", 5)
	# Draw before the sampling surface. The phrase is therefore captured by the screen shader and
	# appears inside successive realities instead of floating above them like a HUD caption.
	add_child(echo)
	move_child(echo, screen_rect.get_index())
	echo.reset_size()
	var start := echo_origin(depth, size, phase, direction) - echo.size * 0.5
	var radial := (start + echo.size * 0.5 - size * 0.5).normalized()
	if radial == Vector2.ZERO:
		radial = Vector2.from_angle(phase + depth)
	echo.position = start
	echo.pivot_offset = echo.size * 0.5
	echo.scale = Vector2.ONE * 0.07
	echo.modulate.a = 0.0
	text_echoes.append(echo)
	var tween := echo.create_tween().set_parallel(true)
	tween.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(echo, "scale", Vector2.ONE * 0.86, 0.74)
	tween.tween_property(echo, "position", start + radial * minf(size.length() * 0.075, 104.0), 0.74)
	tween.tween_property(echo, "modulate:a", 0.92, 0.16)
	var fade := echo.create_tween()
	fade.tween_interval(0.38)
	fade.tween_property(echo, "modulate:a", 0.0, 0.34)
	fade.tween_callback(func() -> void:
		text_echoes.erase(echo)
		if is_instance_valid(echo):
			echo.queue_free()
	)
	pass


func prune_text_echoes() -> void:
	text_echoes = text_echoes.filter(func(echo: Label) -> bool: return is_instance_valid(echo))
	pass


func reset_reality() -> void:
	depth = 0.0
	target_depth = 0.0
	depth_velocity = 0.0
	event_energy = 0.0
	collapse_wave = 0.0
	phase = 0.0
	direction = 1.0
	echo_cooldown = 0.0
	pending_echo_text = ""
	for echo: Label in text_echoes:
		if is_instance_valid(echo):
			echo.queue_free()
	text_echoes.clear()
	apply_shader_state()
	pass


static func should_emit_echo(text: String, cooldown: float) -> bool:
	if cooldown > 0.0:
		return false
	var stripped := text.strip_edges()
	if stripped.length() >= ECHO_MAX_CHARACTERS:
		return true
	if stripped.length() < ECHO_MIN_CHARACTERS:
		return false
	return stripped.ends_with(".") or stripped.ends_with("!") or stripped.ends_with("?") or stripped.ends_with("。") or stripped.ends_with("！") or stripped.ends_with("？")


static func trim_echo_text(text: String) -> String:
	var stripped := " ".join(text.strip_edges().split(" ", false))
	if stripped.length() <= ECHO_MAX_CHARACTERS:
		return stripped
	return "…" + stripped.right(ECHO_MAX_CHARACTERS - 1)


static func echo_origin(current_depth: float, viewport_size: Vector2, current_phase: float, current_direction: float) -> Vector2:
	var safe_depth := clampf(current_depth, 0.0, MAX_DEPTH)
	var radius := minf(viewport_size.x, viewport_size.y) * (0.018 + safe_depth * 0.006)
	var angle := current_phase * 0.73 + safe_depth * 1.618 * current_direction
	return viewport_size * 0.5 + Vector2(cos(angle), sin(angle) * 0.58) * radius


static func combine_energy(current: float, incoming: float) -> float:
	var safe_current := clampf(current, 0.0, 1.0)
	var safe_incoming := clampf(incoming, 0.0, 1.0)
	return 1.0 - (1.0 - safe_current) * (1.0 - safe_incoming)
