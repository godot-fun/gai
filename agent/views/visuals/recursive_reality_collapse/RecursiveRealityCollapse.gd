class_name RecursiveRealityCollapse
extends VisualEffect

## The live desktop is the silvering of a spiral of glass mirrors. Messages
## open the shaft, tools send light along it and the last session closes it.
const REALITY_SHADER := preload("RecursiveRealityCollapse.gdshader")
const SPLINTER_SHADER := preload("Splinters.gdshader")
const INSCRIPTION_SHADER := preload("Inscription.gdshader")
const SPLINTER_COUNT := 910
const MirrorStack := preload("MirrorStack.gd")
const MAX_DEPTH := 11.0
const OPEN_DEPTH := 4.2
const SPRING_RATE := 9.0
const COLLAPSE_SECONDS := 1.08
const ECHO_INTERVAL_SECONDS := 0.54
const ECHO_SECONDS := 1.36
const ECHO_MIN_CHARACTERS := 7
const ECHO_MAX_CHARACTERS := 18
const MAX_TEXT_ECHOES := 2

class Echo extends Label:
	var owner_id: int
	var tool: bool
	var age := 0.0
	var side: float
	var birth: int

var screen_rect: ColorRect
var snapshot: BackBufferCopy
var reality_material := ShaderMaterial.new()
var splinter_material := ShaderMaterial.new()
var ink_material := ShaderMaterial.new()
var glass: Array[ShaderMaterial] = [reality_material, splinter_material, ink_material]
var splinters: MultiMeshInstance2D
var stack := MirrorStack.new()
var eye := Vector2.ZERO
var depth := 0.0
var target_depth := 0.0
var depth_velocity := 0.0
var event_energy := 0.0
var energy := 0.0
var phase := 0.0
var wave_time := 1.0
var wave_strength := 0.0
var returning := false
var fault := 0.0
var tool_light := 0.0
var closing := false
var closure := 0.0
var tools: Dictionary[int, Dictionary] = {}
var pending: Dictionary[int, String] = {}
var echo_cooldown := 0.0
var next_side := 1.0
var text_echoes: Array[Echo] = []


func _ready() -> void:
	super._ready()
	reality_material.shader = REALITY_SHADER
	# Capture after the sidebar, wallpaper and any earlier screen readers.
	snapshot = BackBufferCopy.new()
	snapshot.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(snapshot)
	screen_rect = ColorRect.new()
	screen_rect.name = "RecursiveRealitySurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.material = reality_material
	add_child(screen_rect)
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ink_material.shader = INSCRIPTION_SHADER
	splinter_material.shader = SPLINTER_SHADER
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.mesh = QuadMesh.new()
	mesh.instance_count = SPLINTER_COUNT
	for i in SPLINTER_COUNT:
		mesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
	splinters = MultiMeshInstance2D.new()
	splinters.multimesh = mesh
	splinters.material = splinter_material
	add_child(splinters)
	visibility_changed.connect(sync_visibility)
	sync_palette()
	sync_visibility()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	var aqua := VisualColor.appearance_color(accent, 0.028, 0.84)
	var indigo := VisualColor.appearance_color(accent, 0.225, 0.74)
	var amber := VisualColor.appearance_color(accent, -0.372, 0.76)
	for paint in glass:
		paint.set_shader_parameter("paper", Colors.app_background)
		paint.set_shader_parameter("night", ThemeColor.is_dark_theme())
		paint.set_shader_parameter("aqua", aqua)
		paint.set_shader_parameter("indigo", indigo)
		paint.set_shader_parameter("amber", amber)
		paint.set_shader_parameter("fault_color", Colors.error)
	for echo in text_echoes:
		style_echo(echo)
	pass


func on_resized() -> void:
	sync_visibility()
	pass


func sync_visibility() -> void:
	var awake := is_visible_in_tree() and size.x > 1.0 and size.y > 1.0
	set_process(awake and (target_depth > 0.0 or depth > 0.0 or closing))
	snapshot.visible = is_processing()
	screen_rect.visible = snapshot.visible
	splinters.visible = snapshot.visible
	if screen_rect.visible:
		apply_shader_state()
	else:
		for echo in text_echoes:
			echo.hide()
	pass


func fade_in_seconds() -> float:
	return 0.16


func fade_out_seconds() -> float:
	return 0.16


func on_agent_start(_session_id: int) -> void:
	# A queued run can catch the previous one in mid-collapse.
	if is_visible_in_tree() and depth > 0.0 and closure < 0.83:
		clear_sessions()
		closing = false
		depth_velocity = 0.0
		fault = 0.0
		tool_light = 0.0
		event_energy = 0.0
	else:
		reset_reality()
	target_depth = maxf(OPEN_DEPTH, depth)
	pulse(0.82)
	if is_inside_tree():
		sync_visibility()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	tools.clear()
	pending.clear()
	if is_user_stop(error_message):
		reset_reality()
		return
	if StringUtils.is_not_blank(error_message):
		fault = 1.0
	begin_collapse(1.0)
	while closing:
		if not is_visible_in_tree() or not is_processing() or not can_process() or is_zero_approx(Engine.time_scale):
			reset_reality()
			break
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	target_depth = maxf(OPEN_DEPTH, target_depth)
	pulse(0.48)
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var content := stream_kind == OpenAiClient.STREAM_KIND_CONTENT
	var impulse := stream_energy_for_length(chunk.length(), 0.009, 0.025, 0.38)
	target_depth = minf(MAX_DEPTH, target_depth + 0.12 + impulse)
	event_energy = combine_energy(event_energy, impulse + (0.11 if content else 0.06))
	# Only the length of reasoning drives motion. Inscribe visible answer
	# text and localized tool names, never arguments or private reasoning.
	if not content:
		return
	var tail := chunk.right(ECHO_MAX_CHARACTERS + 1).replace("\n", " ").replace("\r", " ").replace("\t", " ")
	var previous: String = pending.get(session_id, "")
	var phrase := (previous + tail).right(ECHO_MAX_CHARACTERS + 1)
	# Stream chunks can straddle a sentence boundary. Keep the start
	# of the next sentence instead of hanging it off the moving label.
	var line := phrase.left(sentence_end(phrase)) if echo_cooldown <= 0.0 else phrase
	if should_emit_echo(line, echo_cooldown):
		spawn_text_echo(session_id, line)
		phrase = phrase.substr(line.length()).strip_edges()
	if phrase.is_empty():
		pending.erase(session_id)
	else:
		pending[session_id] = phrase
	pass


func on_message_complete(session_id: int, _usage: OpenAiUsage) -> void:
	var tail: String = pending.get(session_id, "")
	if echo_cooldown <= 0.0 and not tail.strip_edges().is_empty():
		spawn_text_echo(session_id, tail)
	pending.erase(session_id)
	# The next tool may start in the same frame. Send a compression wave
	# down the mirrors and reserve the full implosion for the last stop.
	pulse(0.94)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not tools.has(session_id):
		tools[session_id] = {}
	tools[session_id][tool_call_id] = true
	target_depth = minf(MAX_DEPTH, target_depth + 1.4)
	pulse(1.0)
	spawn_text_echo(session_id, ToolVisualDisplay.upper_name(tool_name), true)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if tools.has(session_id):
		tools[session_id].erase(tool_call_id)
		if tools[session_id].is_empty():
			tools.erase(session_id)
	if result.is_error:
		fault = 1.0
	pulse(1.0 if result.is_error else 0.88, true)
	pass


func on_session_detached(session_id: int) -> void:
	tools.erase(session_id)
	pending.erase(session_id)
	for i in range(text_echoes.size() - 1, -1, -1):
		if text_echoes[i].owner_id == session_id:
			remove_echo(i)
	if text_echoes.is_empty():
		echo_cooldown = 0.0
	pass


func pulse(strength: float, from_center: bool = false) -> void:
	event_energy = combine_energy(event_energy, strength)
	# Reflect a wave in place when a tool finishes before its light
	# reaches the center. Mirroring the time preserves its envelope.
	if wave_time >= 0.91 or wave_time <= 0.09:
		wave_time = 0.0
		wave_strength = strength
	elif returning != from_center:
		wave_time = 1.0 - wave_time
	returning = from_center
	pass


func _process(delta: float) -> void:
	step_reality(delta)
	if not is_processing():
		return
	# Let the near panes follow slowly, while the reading mask below
	# reacts in the very same frame as the pointer.
	var target := Vector2.ZERO
	if not closing and get_viewport().gui_get_hovered_control() != null:
		target = (get_local_mouse_position() * 2.0 / size - Vector2.ONE).limit_length()
	eye = eye.lerp(target, 1.0 - exp(-3.6 * delta))
	apply_shader_state()
	pass


func step_reality(delta: float) -> void:
	var dt := maxf(0.0, delta)
	var last_closure := closure
	if closing:
		closure = minf(1.0, closure + dt / COLLAPSE_SECONDS)
		if closure >= 1.0:
			reset_reality()
			return
	else:
		# Reverse the unfinished part of a close on a queued restart.
		closure = move_toward(closure, 0.0, dt * 1.5)
		# Exact critically damped response, including frames lost while
		# the window is being resized. No per-frame integration cap.
		var offset := depth - target_depth
		var slope := depth_velocity + offset * SPRING_RATE
		var decay := exp(-SPRING_RATE * dt)
		depth = clampf(target_depth + (offset + slope * dt) * decay, 0.0, MAX_DEPTH)
		depth_velocity = (depth_velocity - slope * SPRING_RATE * dt) * decay
	var last_energy := energy
	var last_tool := tool_light
	var last_event := event_energy
	tool_light = lerpf(tool_light, 0.0 if tools.is_empty() else 1.0, 1.0 - exp(-5.0 * dt))
	event_energy = move_toward(event_energy, 0.0, dt * 0.55)
	var drive := maxf((event_energy + last_event) * 0.5, (tool_light + last_tool) * 0.265)
	energy = lerpf(energy, drive, 1.0 - exp(-6.0 * dt))
	phase += dt * (0.41 + 0.455 * (last_energy + energy) + 0.90 * (last_closure + closure))
	fault = move_toward(fault, 0.0, dt * 0.93)
	wave_time = minf(1.0, wave_time + dt * 1.32)
	echo_cooldown = maxf(0.0, echo_cooldown - dt)
	for i in range(text_echoes.size() - 1, -1, -1):
		text_echoes[i].age += dt
		if text_echoes[i].age >= ECHO_SECONDS:
			remove_echo(i)
	pass


func begin_collapse(strength: float) -> void:
	if depth <= 0.0:
		reset_reality()
		return
	closing = true
	target_depth = 0.0
	depth_velocity = 0.0
	pulse(clampf(strength, 0.0, 1.0))
	pass


func apply_shader_state() -> void:
	if screen_rect == null:
		return
	var impact := pow(sin(wave_time * PI), 2.0) * wave_strength
	var wave := Vector2(1.0 - wave_time if returning else wave_time, impact)
	stack.configure(size, depth, phase, energy, closure, wave, eye)
	var error_light := smoothstep(0.0, 0.82, fault) * (1.0 - smoothstep(0.87, 1.0, fault))
	reality_material.set_shader_parameter("planes", stack.planes)
	reality_material.set_shader_parameter("plane_count", stack.count)
	var bounds := reading_bounds()
	for paint in glass:
		paint.set_shader_parameter("extent", size)
		paint.set_shader_parameter("focus", stack.focus)
		paint.set_shader_parameter("radius", stack.radius)
		paint.set_shader_parameter("phase", phase)
		paint.set_shader_parameter("motion", Vector4(energy, tool_light, error_light, closure))
		paint.set_shader_parameter("wave", wave)
		paint.set_shader_parameter("reading", bounds)
	for echo in text_echoes:
		place_echo(echo)
	pass


func reading_bounds() -> Vector4:
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null:
		return Vector4.ZERO
	var point := get_local_mouse_position()
	var pad := Vector2(4.0, 1.6) * Typography.body_large
	var bounds := Rect2(point - pad, pad * 2.0)
	if hovered is BaseButton:
		var local := get_global_transform_with_canvas().affine_inverse() * hovered.get_global_transform_with_canvas()
		bounds = bounds.merge(local * Rect2(Vector2.ZERO, hovered.size))
	return Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y)


func spawn_text_echo(session_id: int, text: String, tool: bool = false) -> void:
	if text.is_empty() or not is_inside_tree() or size.x <= 1.0 or size.y <= 1.0:
		return
	var echo: Echo
	if text_echoes.size() >= MAX_TEXT_ECHOES:
		echo = text_echoes.pop_front()
	else:
		echo = Echo.new()
		echo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		echo.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		echo.material = ink_material
		echo.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		echo.add_theme_font_override("font", Fonts.medium())
		add_child(echo)
	echo.owner_id = session_id
	echo.age = 0.0
	echo.tool = tool
	echo.side = next_side if text_echoes.is_empty() else -text_echoes[-1].side
	echo.birth = floori(stack.travel)
	next_side = -echo.side
	echo.text = trim_echo_text(text)
	style_echo(echo)
	echo.reset_size()
	echo.pivot_offset = echo.size * 0.5
	echo.modulate.a = 0.0
	text_echoes.append(echo)
	echo_cooldown = ECHO_INTERVAL_SECONDS
	pass


func style_echo(echo: Echo) -> void:
	var tint := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	if echo.tool:
		tint = tint.lerp(Colors.success, 0.6)
	# Rasterize at double size before rotating the glyphs onto a moving edge.
	echo.add_theme_font_size_override("font_size", Typography.label_large * 2)
	echo.add_theme_color_override("font_color", tint.lerp(Colors.primary_text, 0.58))
	echo.add_theme_color_override("font_outline_color", Color(Colors.app_background, 0.90))
	echo.add_theme_constant_override("outline_size", ControlSize.border_lg)
	pass


func place_echo(echo: Echo) -> void:
	var index := 1 + floori(stack.travel) - echo.birth
	if index < 0 or index >= stack.count:
		echo.hide()
		return
	echo.show()
	var t := echo.age / ECHO_SECONDS
	var u := 1.0 - pow(1.0 - t, 5.0)
	var side := echo.side
	var edge := Vector2(side * (t - 0.5) * 0.81, side * 1.13)
	var from := echo_origin(depth, size, phase, side) + stack.focus - size * 0.5
	var to := stack.project(index, edge)
	var tangent := stack.project(index, edge + Vector2.RIGHT) - to
	echo.position = from.lerp(to, u) - echo.pivot_offset
	echo.rotation = tangent.angle()
	var room := 1.52 * tangent.length() / maxf(echo.size.x, 1.0)
	echo.scale = Vector2.ONE * lerpf(0.25, 1.0, u) * minf(0.5, room)
	echo.modulate.a = smoothstep(0.08, 0.31, t) * (1.0 - smoothstep(0.66, 0.95, t)) * (1.0 - closure)
	pass


func remove_echo(index: int) -> void:
	var echo := text_echoes[index]
	echo.hide()
	echo.queue_free()
	text_echoes.remove_at(index)
	pass


func clear_sessions() -> void:
	tools.clear()
	pending.clear()
	echo_cooldown = 0.0
	next_side = 1.0
	while not text_echoes.is_empty():
		remove_echo(text_echoes.size() - 1)
	pass


func reset_reality() -> void:
	clear_sessions()
	closing = false
	closure = 0.0
	depth = 0.0
	target_depth = 0.0
	depth_velocity = 0.0
	phase = 0.0
	energy = 0.0
	event_energy = 0.0
	tool_light = 0.0
	wave_time = 1.0
	wave_strength = 0.0
	returning = false
	stack.count = 0
	stack.radius = 0.0
	stack.travel = 0.0
	eye = Vector2.ZERO
	fault = 0.0
	if is_inside_tree():
		sync_visibility()
	pass


static func sentence_end(text: String) -> int:
	for i in range(ECHO_MIN_CHARACTERS - 1, text.length() - 1):
		if text[i] in "。！？!?" or (text[i] == "." and text[i + 1] == " "):
			return i + 1
	return text.length()


static func should_emit_echo(text: String, cooldown: float) -> bool:
	if cooldown > 0.0:
		return false
	var stripped := text.strip_edges()
	if stripped.length() >= ECHO_MAX_CHARACTERS:
		return true
	if stripped.length() < ECHO_MIN_CHARACTERS:
		return false
	return stripped[-1] in ".!?。！？"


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
