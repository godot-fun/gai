class_name PhosphorScope
extends VisualEffect

## Dual-trace storage scope. A timebase writes two voltages into a circular
## record. Samples hold their positions while their phosphor charge decays.

const SCOPE_SHADER := preload("res://agent/views/visuals/phosphor_scope/PhosphorScope.gdshader")
const TRACE_SHADER := preload("res://agent/views/visuals/phosphor_scope/Trace.gdshader")
const BLOOM_SHADER := preload("res://agent/views/visuals/phosphor_scope/Bloom.gdshader")
const FREQUENCY_RATIOS: Array[float] = [1.5, 1.25]
const SWEEP_SAMPLES := 1200
const SWEEPS := 5
const MS_PER_DIVISION := 100
const SWEEP_SECONDS := 10 * MS_PER_DIVISION / 1000.0
const SAMPLE_TIME := SWEEP_SECONDS / SWEEP_SAMPLES
const OPEN_SECONDS := 0.66
const CLOSE_SECONDS := 0.82
const MAX_PIXELS := 2560 * 1440

var screen_rect: TextureRect
var scope_material: ShaderMaterial
var tube: SubViewport
var trace: ShaderMaterial
var scale_marks: Node2D
var scale_extent := Vector2.ZERO
var triggered := false
var trigger_x := 0.0
var history := Image.create_empty(SWEEP_SAMPLES + 1, SWEEPS, false, Image.FORMAT_RGBAF)
var recording: ImageTexture
var head := Vector2i.ZERO
var sample_remainder := 0.0
var sweep := 0.0
var aperture := 0.0
var closing := false

var reasoning_drive := 0.0
var content_drive := 0.0
var target_reasoning_drive := 0.0
var target_content_drive := 0.0
var beam_energy := 0.0
var beam_phase := 0.0
var frequency_ratio_index := 0
var phase_direction := 1.0
var voltage := Vector2.ZERO
var velocity := Vector2.ZERO
var tools: Dictionary[int, Dictionary] = {} # Session ID -> active call IDs.
var tool_gate := 0.0
var duty_cycle := 0.5
var trigger_age := 1.0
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
	recording = ImageTexture.create_from_image(history)
	trace = ShaderMaterial.new()
	trace.shader = TRACE_SHADER
	trace.set_shader_parameter("history", recording)

	# Deposit each short segment separately, including its rounded ends.
	# Two additional quads carry the writing spots. Flyback stays blank.
	var batch := MultiMesh.new()
	batch.mesh = QuadMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.instance_count = SWEEPS * SWEEP_SAMPLES * 2 + 2
	for i in batch.instance_count:
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var layer := MultiMeshInstance2D.new()
	layer.name = "Traces"
	layer.multimesh = batch
	layer.material = trace
	tube.add_child(layer)

	scale_marks = Node2D.new()
	scale_marks.name = "Readout"
	scale_marks.draw.connect(draw_scale)
	tube.add_child(scale_marks)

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


## Use the same tube as the traces for the engraved channel numbers and
## the readout. The time shown here is the actual timebase of the sampler.
func draw_scale() -> void:
	var extent := scale_extent
	if extent.y < 92.0:
		return
	var pitch := clampf(extent.y / 345.0, 0.52, 2.0)
	var font := Fonts.code()
	var font_size := roundi(Typography.TITLE_LARGE * pitch)
	var base := roundf(font_size * 0.37)
	# RGB channels here store beam currents. The final shader supplies the palette.
	var a := Color(0.38, 0.11, 0.0)
	var b := Color(0.0, 0.48, 0.0)
	var neutral := Color(0.22, 0.165, 0.0)
	var x := -extent.x - pitch * 31.0
	var y := extent.y * 5.0 / 12.0
	scale_marks.draw_string(font, Vector2(x, -y + base), "1", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, a)
	scale_marks.draw_string(font, Vector2(x, y + base), "2", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, b)
	scale_marks.draw_string(font, Vector2(extent.x + pitch * 17.0, -y + base), "T", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, a)
	if extent.x < 170.0:
		return
	var line := roundf(extent.y * 1.094)
	var left := Vector2(-extent.x, line)
	var right := Vector2(extent.x, line)
	var width := maxf(1.0, pitch * 1.55)
	var mark := Vector2(0.0, 6.0) * pitch
	var span := Vector2(28.0 * pitch, 0.0)
	scale_marks.draw_line(left - mark, left + mark, neutral, width, true)
	scale_marks.draw_line(left + span - mark, left + span + mark, neutral, width, true)
	scale_marks.draw_line(left, left + span, neutral, width, true)
	var readout := roundi(Typography.HEADLINE_SMALL * pitch * 0.82)
	scale_marks.draw_string(font, left + Vector2(41.0 * pitch, 0.37 * readout), "%d ms/div" % MS_PER_DIVISION, HORIZONTAL_ALIGNMENT_LEFT, -1, readout, neutral)
	var state := "TRIG" if triggered else "AUTO"
	var mode_color := a if triggered else neutral
	var mode_width := font.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, readout).x
	var mode_pos := right - Vector2(mode_width, 0.0)
	scale_marks.draw_string(font, mode_pos + Vector2(0.0, 0.37 * readout), state, HORIZONTAL_ALIGNMENT_LEFT, -1, readout, mode_color)
	var step := mode_pos - span
	scale_marks.draw_polyline(PackedVector2Array([step + mark - span * 0.5, step + mark, step - mark, step - mark + span * 0.5]), mode_color, width, true)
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
	var half_size := Vector2(minf(size.x * 0.41, size.y * 0.762), minf(size.y * 0.346, size.x * 0.35))
	var origin := size * Vector2(0.5, 0.526)
	var frame := Vector4(origin.x, origin.y, half_size.x, half_size.y)
	scale_extent = half_size * scale_factor
	scale_marks.position = origin * scale_factor
	scale_marks.queue_redraw()
	trace.set_shader_parameter("frame", frame * scale_factor)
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
	var phosphor := Color("8aff49").lerp(ThemeColor.accent_theme_color(), 0.14)
	scope_material.set_shader_parameter("paper", Colors.app_background)
	scope_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	scope_material.set_shader_parameter("primary", VisualColor.appearance_color(phosphor))
	scope_material.set_shader_parameter("secondary", VisualColor.appearance_color(Color("11ffd4")))
	scope_material.set_shader_parameter("error_color", Colors.error)
	pass


func fade_in_seconds() -> float:
	return 0.16


func fade_out_seconds() -> float:
	return 0.24


func on_agent_start(_session_id: int) -> void:
	tools.clear()
	closing = false
	# Queued runs can take over the warm tube during power-down.
	if not visible or aperture <= 0.0:
		history.fill(Color(0.0, 0.0, 0.0, 0.0))
		head = Vector2i.ZERO
		sample_remainder = 0.0
		sweep = 0.0
		beam_phase = 0.0
		frequency_ratio_index = 0
		phase_direction = 1.0
		reasoning_drive = 0.0
		content_drive = 0.0
		voltage = Vector2.ZERO
		velocity = Vector2.ZERO
		tool_gate = 0.0
		aperture = 0.0
	else:
		aperture *= modulate.a
	target_reasoning_drive = 0.0
	target_content_drive = 0.0
	beam_energy = 0.55
	trigger_x = 0.0
	trigger_age = 1.0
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
	else:
		target_content_drive = maxf(0.55, combine_energy(target_content_drive, energy))
	beam_energy = combine_energy(beam_energy, energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	beam_energy = combine_energy(beam_energy, 0.48)
	pass


func on_tool_execution_start(session_id: int, call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not tools.has(session_id):
		tools[session_id] = {}
	tools[session_id][call_id] = true
	duty_cycle = 0.5 + 0.13 * sin(phase_kick_for_tool(tool_name))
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
	trigger_x = float(head.x) * 2.0 / SWEEP_SAMPLES - 1.0
	trigger_age = 0.0
	beam_energy = 1.0
	failure_tint = 1.0 if failed else 0.0
	velocity.y = -1.0 if failed else 1.0
	pass


func _process(delta: float) -> void:
	step_scope_field(delta)
	apply_shader_state()
	pass


## Keep the timebase and the response of the input amplifiers independent
## of the display frame rate. Limit catch-up after the application stalls.
func step_scope_field(delta: float) -> void:
	sample_remainder += clampf(delta, 0.0, 0.25) / SAMPLE_TIME
	var count := floori(sample_remainder + 0.0000001)
	sample_remainder -= count
	for i in count:
		advance_beam()
	pass


func advance_beam() -> void:
	sweep += SAMPLE_TIME
	var follow := 1.0 - exp(-SAMPLE_TIME * 15.0)
	reasoning_drive = lerpf(reasoning_drive, target_reasoning_drive, follow)
	content_drive = lerpf(content_drive, target_content_drive, follow)
	target_reasoning_drive = move_toward(target_reasoning_drive, 0.0, SAMPLE_TIME)
	target_content_drive = move_toward(target_content_drive, 0.0, SAMPLE_TIME)
	beam_energy = move_toward(beam_energy, 0.0, 0.55 * SAMPLE_TIME)
	var motion := maxf(reasoning_drive, content_drive)
	beam_phase = fposmod(beam_phase + SAMPLE_TIME * phase_speed_for_motion(motion) * phase_direction, TAU * 8.0)
	aperture = move_toward(aperture, 0.0 if closing else 1.0, SAMPLE_TIME / (CLOSE_SECONDS if closing else OPEN_SECONDS))
	trigger_age = minf(1.0, trigger_age + SAMPLE_TIME)
	failure_tint = move_toward(failure_tint, 0.0, SAMPLE_TIME * 2.0)
	var gated := not closing and (not tools.is_empty() or trigger_age < 0.14)
	tool_gate = move_toward(tool_gate, 1.0 if gated else 0.0, SAMPLE_TIME / 0.055)

	# Duplicate just the boundary point so both ends of the raster are lit.
	var sample := read_channels()
	head.x += 1
	history.set_pixel(head.x, head.y, sample)
	if head.x == SWEEP_SAMPLES:
		head = Vector2i(0, (head.y + 1) % SWEEPS)
		history.set_pixel(0, head.y, sample)
	pass


## The upper channel carries reasoning. The lower shows the modulated reply.
## A tool gates a square-wave test signal into both amplifiers. The second
## channel shows its transient response, with ringing at each edge.
func read_channels() -> Color:
	var ratio := FREQUENCY_RATIOS[frequency_ratio_index]
	var offset := beam_offset(beam_phase, ratio, reasoning_drive, content_drive, 1.0, beam_energy)
	var angle := TAU * 3.0 * sweep + 0.62 * sin(1.78 * sweep)
	var carrier := TAU * 7.0 * sweep + 0.85 * sin(1.36 * sweep)
	var input := sin(angle + 0.31 * offset.x) + 0.052 * sin(3.0 * angle + beam_phase)
	input *= 0.39 + 0.65 * reasoning_drive + 0.12 * beam_energy
	var modulation := 0.66 + 0.34 * cos(2.0 * TAU * sweep + 1.8 * sin(sweep))
	var output := sin(carrier + offset.y * 0.66) * modulation
	output *= 0.30 + 0.80 * content_drive + 0.15 * beam_energy
	var square := 1.0 if fposmod(sweep * 3.0 + 0.06, 1.0) < duty_cycle else -1.0
	var target := Vector2(input, output).lerp(Vector2(0.75, 0.66) * square, tool_gate)

	# Second-order response in normalized time. Velocity is scaled by the
	# natural frequency so it can also be displayed on the lower channel.
	var omega := Vector2(46.0, 28.0) * (TAU * SAMPLE_TIME)
	var damping := Vector2(1.04, 0.48 - 0.27 * tool_gate)
	velocity += (target - voltage - damping * velocity) * omega
	voltage += velocity * omega
	var response := lerpf(voltage.y, velocity.y, tool_gate)
	var level_a := 0.69 + 0.40 * reasoning_drive + 0.36 * tool_gate
	var level_b := 0.52 + 0.57 * content_drive + 0.48 * tool_gate
	if trigger_age < 0.125:
		level_b += 0.68 * exp(-trigger_age * 22.0)
		if failure_tint > 0.0:
			level_b = -level_b
	return Color(clampf(voltage.x, -1.22, 1.22), clampf(response, -1.22, 1.22), level_a, level_b)


## The timebase and its pilot signal continue when both inputs are quiet.
func scope_is_idle() -> bool:
	var settling := maxf(reasoning_drive, content_drive) >= 0.001 or maxf(target_reasoning_drive, target_content_drive) > 0.0
	return not settling and beam_energy == 0.0 and tools.is_empty() and tool_gate == 0.0 and failure_tint == 0.0


func apply_shader_state() -> void:
	var active := tool_gate > 0.0 or trigger_age < 0.72
	if triggered != active:
		triggered = active
		scale_marks.queue_redraw()
	scale_marks.modulate.a = smoothstep(0.36, 0.82, aperture)
	scope_material.set_shader_parameter("trigger_x", trigger_x)
	recording.update(history)
	trace.set_shader_parameter("head", head)
	trace.set_shader_parameter("aperture", aperture)
	scope_material.set_shader_parameter("aperture", aperture)
	scope_material.set_shader_parameter("trigger", maxf(tool_gate, 1.0 - trigger_age * 3.0))
	scope_material.set_shader_parameter("failure", failure_tint)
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
