class_name PhosphorScope
extends VisualEffect

## An X-Y oscilloscope. The two streams steer a continuous trace, and tools lock the
## oscillators into a rosette. Only the phosphor moves. The UI stays in screen space.

const SCOPE_SHADER := preload("res://agent/views/visuals/phosphor_scope/PhosphorScope.gdshader")
const TRACE_SHADER := preload("res://agent/views/visuals/phosphor_scope/Trace.gdshader")
const BLOOM_SHADER := preload("res://agent/views/visuals/phosphor_scope/Bloom.gdshader")
const FREQUENCY_RATIOS: Array[float] = [1.5, 1.25]
const PHASE_PERIOD := TAU * 100.0
const OPEN_SECONDS := 0.83
const CLOSE_SECONDS := 0.86
const PING_SECONDS := 1.18
const MAX_PIXELS := 2560 * 1440
const TRACES := 40
const SIGNALS := 14
const SPARKS := 3000

var screen_rect: TextureRect
var scope_material: ShaderMaterial
var tube: SubViewport
var trace: ShaderMaterial
var reasoning_drive := 0.0
var content_drive := 0.0
var target_reasoning_drive := 0.0
var target_content_drive := 0.0
var beam_energy := 0.0
var beam_phase := 0.0
var frequency_ratio_index := 0
var phase_direction := 1.0
var sweep := 0.0
var aperture := 0.0
var closing := false
var form := 0.0
var target_form := 0.0
var tools: Dictionary[int, Dictionary] = {}
var resonance := 0.0
var lock_angle := 0.0
var target_angle := 0.0
var overtone := 0.0
var target_overtone := 0.0
var ping := 1.0
var echo := 1.0
var failure_tint := 0.0


func _ready() -> void:
	super._ready()
	tube = SubViewport.new()
	tube.name = "Phosphor"
	tube.disable_3d = true
	tube.transparent_bg = true
	tube.gui_disable_input = true
	tube.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(tube)
	trace = ShaderMaterial.new()
	trace.shader = TRACE_SHADER
	var strip := PlaneMesh.new()
	strip.orientation = PlaneMesh.FACE_Z
	strip.subdivide_width = 895
	add_beams("Persistence", strip, TRACES, 0)
	add_beams("Channels", strip, SIGNALS, 1)
	add_beams("Electrons", QuadMesh.new(), SPARKS, 2)

	var bloom := ColorRect.new()
	bloom.name = "Diffusion"
	bloom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var diffusion := ShaderMaterial.new()
	diffusion.shader = BLOOM_SHADER
	bloom.material = diffusion
	tube.add_child(bloom)
	bloom.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	scope_material = ShaderMaterial.new()
	scope_material.shader = SCOPE_SHADER
	screen_rect = TextureRect.new()
	screen_rect.name = "PhosphorScopeSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_rect.texture = tube.get_texture()
	screen_rect.material = scope_material
	add_child(screen_rect)
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	update_theme_colors()
	visibility_changed.connect(update_surface)
	update_surface()
	pass


## Each strip is a complete deflection cycle. Instance data carries the pass type
## and a normalized delay. The GPU projects all cycles from the same phase clock.
func add_beams(label: String, mesh: Mesh, count: int, kind: int) -> void:
	var batch := MultiMesh.new()
	batch.mesh = mesh
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.instance_count = count
	for i in count:
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
		batch.set_instance_custom_data(i, Color(kind, float(i) / float(count - 1), 0.0, 0.0))
	var layer := MultiMeshInstance2D.new()
	layer.name = label
	layer.multimesh = batch
	layer.material = trace
	tube.add_child(layer)
	pass


func on_resized() -> void:
	if tube != null:
		update_surface()
	pass


func update_surface() -> void:
	var live := is_visible_in_tree() and size.x > 1.0 and size.y > 1.0
	set_process(live)
	if not live:
		tube.render_target_update_mode = SubViewport.UPDATE_DISABLED
		tube.size = Vector2i(2, 2)
		return
	var scale_factor := minf(1.0, sqrt(float(MAX_PIXELS) / (size.x * size.y)))
	tube.size = Vector2i((size * scale_factor).round()).maxi(2)
	tube.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Keep the circular scale round even when the beam buffer is downsampled.
	var span := minf(size.x * 0.36, size.y * 0.493)
	var shape := Vector2(span, span * lerpf(0.91, 0.72, smoothstep(0.8, 1.5, size.aspect())))
	var origin := size * Vector2(0.5, 0.535)
	var frame := Vector4(origin.x, origin.y, shape.x, shape.y)
	trace.set_shader_parameter("frame", frame * scale_factor)
	trace.set_shader_parameter("resolution", Vector2(tube.size))
	scope_material.set_shader_parameter("frame", frame)
	scope_material.set_shader_parameter("resolution", size)
	apply_shader_state()
	pass


func on_theme_changed() -> void:
	update_theme_colors()
	pass


func on_theme_color_changed() -> void:
	update_theme_colors()
	pass


func update_theme_colors() -> void:
	var accent := ThemeColor.accent_theme_color()
	var green := Color("21ff99").lerp(accent, 0.36)
	var blue := Color("6045ff").lerp(VisualColor.shift_hsv(accent, 0.18), 0.34)
	scope_material.set_shader_parameter("paper", Colors.app_background)
	scope_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	scope_material.set_shader_parameter("primary", VisualColor.appearance_color(green))
	scope_material.set_shader_parameter("secondary", VisualColor.appearance_color(blue))
	scope_material.set_shader_parameter("flash", VisualColor.appearance_color(Color("ffad43")))
	scope_material.set_shader_parameter("error_color", Colors.error)
	pass


func fade_in_seconds() -> float:
	return 0.16


func fade_out_seconds() -> float:
	return 0.24


func on_agent_start(_session_id: int) -> void:
	tools.clear()
	closing = false
	# A queued run can take over while the previous beam is contracting.
	if not visible or aperture <= 0.0:
		sweep = 0.0
		beam_phase = 0.0
		frequency_ratio_index = 0
		phase_direction = 1.0
		reasoning_drive = 0.0
		content_drive = 0.0
		form = 0.0
		resonance = 0.0
		lock_angle = 0.0
		overtone = 0.0
		aperture = 0.0
	else:
		aperture *= modulate.a
	target_reasoning_drive = 0.0
	target_content_drive = 0.0
	beam_energy = 0.55
	target_form = 0.0
	target_angle = lock_angle
	target_overtone = overtone
	ping = 1.0
	echo = 1.0
	failure_tint = 0.0
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	tools.clear()
	if is_user_stop(error_message):
		return
	closing = true
	trigger_pulse(StringUtils.is_not_blank(error_message))
	if is_visible_in_tree():
		await get_tree().create_timer(CLOSE_SECONDS).timeout
	pass


func on_session_detached(session_id: int) -> void:
	tools.erase(session_id)
	pass


func on_turn_start(_session_id: int) -> void:
	frequency_ratio_index = 1 - frequency_ratio_index
	phase_direction *= -1.0
	target_form = 0.0
	beam_energy = combine_energy(beam_energy, 0.52)
	pass


func on_turn_end(_session_id: int) -> void:
	target_reasoning_drive = minf(target_reasoning_drive, 0.35)
	target_content_drive = minf(target_content_drive, 0.35)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length(), 0.009, 0.065, 0.22)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_drive = maxf(0.55, combine_energy(target_reasoning_drive, energy))
		target_form = 0.0
	else:
		target_content_drive = maxf(0.55, combine_energy(target_content_drive, energy))
		target_form = 1.0
	beam_energy = combine_energy(beam_energy, energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	beam_energy = combine_energy(beam_energy, 0.48)
	pass


func on_tool_execution_start(session_id: int, call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not tools.has(session_id):
		tools[session_id] = {}
	tools[session_id][call_id] = true
	target_angle = phase_kick_for_tool(tool_name)
	target_overtone = float(tool_name.hash() & 1)
	trigger_pulse(false)
	pass


func on_tool_execution_end(session_id: int, call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if tools.has(session_id):
		tools[session_id].erase(call_id)
		if tools[session_id].is_empty():
			tools.erase(session_id)
	trigger_pulse(result != null and result.is_error)
	pass


func trigger_pulse(failed: bool) -> void:
	# Near-instant tool results color the outbound wave. Later ones get a
	# second wave so a new result cannot erase the first at full brightness.
	if ping >= 0.14:
		echo = ping
		ping = 0.0
	beam_energy = 1.0
	if failed:
		failure_tint = 1.0
	pass


func _process(delta: float) -> void:
	step_scope_field(delta)
	apply_shader_state()
	pass


## The sweep keeps moving between packets. Only the signal envelopes decay to rest.
func step_scope_field(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.1)
	var follow := 1.0 - exp(-dt * 15.0)
	reasoning_drive = lerpf(reasoning_drive, target_reasoning_drive, follow)
	content_drive = lerpf(content_drive, target_content_drive, follow)
	target_reasoning_drive = move_toward(target_reasoning_drive, 0.0, dt)
	target_content_drive = move_toward(target_content_drive, 0.0, dt)
	beam_energy = move_toward(beam_energy, 0.0, 0.55 * dt)
	var motion := maxf(reasoning_drive, content_drive)
	beam_phase = fposmod(beam_phase + dt * phase_speed_for_motion(motion) * phase_direction, TAU * 8.0)
	sweep = fmod(sweep + dt * (0.59 + 0.52 * motion + 0.26 * resonance), PHASE_PERIOD)
	aperture = move_toward(aperture, 0.0 if closing else 1.0, dt / (CLOSE_SECONDS if closing else OPEN_SECONDS))
	form = move_toward(form, target_form, dt / 1.12)
	var locked := not closing and (not tools.is_empty() or ping < 0.55)
	resonance = move_toward(resonance, 1.0 if locked else 0.0, dt / (0.65 if locked else 1.05))
	lock_angle = lerp_angle(lock_angle, target_angle, 1.0 - exp(-dt * 2.4))
	overtone = move_toward(overtone, target_overtone, dt / 0.57)
	echo = minf(1.0, echo + dt / PING_SECONDS)
	ping = minf(1.0, ping + dt / PING_SECONDS)
	failure_tint = move_toward(failure_tint, 0.0, dt * 0.75)
	pass


func scope_is_idle() -> bool:
	return maxf(reasoning_drive, content_drive) < 0.001 and maxf(target_reasoning_drive, target_content_drive) == 0.0 and beam_energy == 0.0 and resonance == 0.0 and failure_tint == 0.0


func apply_shader_state() -> void:
	var drive := Vector2(reasoning_drive, content_drive)
	var ratio := FREQUENCY_RATIOS[frequency_ratio_index]
	var deflection := beam_offset(beam_phase, ratio, drive.x, drive.y, 0.055, beam_energy)
	trace.set_shader_parameter("drive", drive)
	trace.set_shader_parameter("bias", deflection)
	trace.set_shader_parameter("form", smoothstep(0.0, 1.0, form))
	trace.set_shader_parameter("resonance", smoothstep(0.0, 1.0, resonance))
	trace.set_shader_parameter("lock_angle", lock_angle)
	trace.set_shader_parameter("overtone", smoothstep(0.0, 1.0, overtone))
	trace.set_shader_parameter("sweep", sweep)
	trace.set_shader_parameter("aperture", aperture)
	trace.set_shader_parameter("pulses", Vector2(ping, echo))
	scope_material.set_shader_parameter("sweep", sweep)
	scope_material.set_shader_parameter("aperture", aperture)
	scope_material.set_shader_parameter("pulses", Vector2(ping, echo))
	scope_material.set_shader_parameter("failure", smoothstep(0.0, 0.85, failure_tint))
	pass


static func phase_speed_for_motion(motion: float) -> float:
	return 8.4 * clampf(motion, 0.0, 1.0)


static func phase_kick_for_tool(tool_name: String) -> float:
	return fposmod(float(tool_name.hash()) * 0.0011, TAU)


static func beam_offset(phase: float, ratio: float, reasoning: float, content: float, amplitude: float, beam: float = 0.0) -> Vector2:
	var gain := maxf(maxf(reasoning, content), beam * 0.58)
	var x := sin(phase) * reasoning + sin(phase * 2.0 + 0.4) * content * 0.62 + cos(phase) * gain * 0.32
	var y := sin(phase * ratio + 0.72) * content + cos(phase * ratio * 0.5) * reasoning * 0.62 + sin(phase * 0.5) * gain * 0.30
	return Vector2(x, y) * amplitude
