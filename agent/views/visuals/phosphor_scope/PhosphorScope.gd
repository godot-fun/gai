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
const PULSE_SECONDS := 0.0125
const MAX_PIXELS := 2560 * 1440

## Preserve the pulse width of each active tool, including calls that
## start in the same sample and complete out of order.
class ToolPulse:
	var order: int
	var duty: float

	func _init(sequence: int, pulse_width: float) -> void:
		order = sequence
		duty = pulse_width
		pass


static var geometry: MultiMesh
# The pilot comes from a cold start and never contains message data.
static var pilot: Image
static var pilot_voltage: Vector2
static var pilot_velocity: Vector2

var screen_rect: TextureRect
var scope_material: ShaderMaterial
var tube: SubViewport
var trace: ShaderMaterial
var diffusion: ShaderMaterial
var history := Image.create_empty(SWEEP_SAMPLES + 1, SWEEPS, false, Image.FORMAT_RGBAH)
var recording: ImageTexture
var head := Vector2i.ZERO
var pilot_pending := false
var sample_index := 0
var sample_remainder := 0.0
var shutter := 1.0 / 60.0
var sweep := 0.0
var aperture := 0.0
var closing := false

var reasoning_drive := 0.0
var content_drive := 0.0
var target_reasoning_drive := 0.0
var target_content_drive := 0.0
var packet_charge := Vector2.ZERO
var packet_drive := Vector2.ZERO
var harmonic_drive := Vector2.ZERO
var phase_bias := Vector2.ZERO
var deflection_energy := 0.0
var beam_energy := 0.0
var beam_phase := 0.0
var frequency_ratio_index := 0
var phase_direction := 1.0
var voltage := Vector2.ZERO
var velocity := Vector2.ZERO
var tools: Dictionary[int, Dictionary] = {} # Session -> call ID -> ToolPulse.
var active_pulse: ToolPulse
var call_sequence := 0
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

	var layer := MultiMeshInstance2D.new()
	layer.name = "Traces"
	layer.multimesh = beam_geometry()
	layer.material = trace
	tube.add_child(layer)

	var bloom := ColorRect.new()
	bloom.name = "Diffusion"
	bloom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diffusion = ShaderMaterial.new()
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


## The batch has no per-run state. The two end quads carry the writing spots.
## Build the packed 2D identity transforms once for all subsequent scopes.
static func beam_geometry() -> MultiMesh:
	if geometry != null:
		return geometry
	var count := SWEEPS * SWEEP_SAMPLES * 2 + 2
	var transforms := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0])
	while transforms.size() < count * 8:
		transforms.append_array(transforms.duplicate())
	transforms.resize(count * 8)
	geometry = MultiMesh.new()
	geometry.mesh = QuadMesh.new()
	geometry.transform_format = MultiMesh.TRANSFORM_2D
	geometry.instance_count = count
	geometry.buffer = transforms
	return geometry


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
	# The phosphor and the faint reference grid use the same full-width
	# geometry. Leave room for the glow around large deflections.
	var factor := minf(1.0, sqrt(float(MAX_PIXELS) / (size.x * size.y)))
	tube.size = Vector2i((size * factor).floor()).maxi(2)
	var center := Vector2(0.5, 0.514)
	var extent := Vector2(0.5, 0.438)
	var tube_size := Vector2(tube.size)
	var scale_extent := extent * tube_size
	var origin := center * tube_size
	var pitch := clampf(minf(tube_size.y / 1024.0, tube_size.x / 1366.0), 0.54, 2.0)
	diffusion.set_shader_parameter("radius_bias", log(pitch) / log(2.0))
	trace.set_shader_parameter("frame", Vector4(origin.x, origin.y, scale_extent.x, scale_extent.y))
	trace.set_shader_parameter("pitch", pitch)
	scope_material.set_shader_parameter("frame", Vector4(center.x * size.x, center.y * size.y, extent.x * size.x, extent.y * size.y))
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
	active_pulse = null
	call_sequence = 0
	closing = false
	# Queued runs can take over the warm tube during power-down.
	pilot_pending = not visible or aperture <= 0.0
	if pilot_pending:
		history.fill(Color(0.0, 0.0, 0.0, 0.0))
		head = Vector2i.ZERO
		sample_index = 0
		sample_remainder = 0.0
		sweep = 0.0
		beam_phase = 0.0
		frequency_ratio_index = 0
		phase_direction = 1.0
		reasoning_drive = 0.0
		content_drive = 0.0
		harmonic_drive = Vector2.ZERO
		phase_bias = Vector2.ZERO
		voltage = Vector2.ZERO
		velocity = Vector2.ZERO
		tool_gate = 0.0
		aperture = 0.0
	else:
		aperture *= modulate.a
	target_reasoning_drive = 0.0
	target_content_drive = 0.0
	packet_charge = Vector2.ZERO
	packet_drive = Vector2.ZERO
	beam_energy = 0.55
	trigger_age = 1.0
	failure_tint = 0.0
	if pilot_pending:
		deflection_energy = beam_energy
		prime_timebase()
	pass


## Record one quiet sweep leading up to t=0. Reuse the response of both
## amplifiers so the first live sample joins the resting wave at flyback.
func prime_timebase() -> void:
	if pilot == null:
		pilot = Image.create_empty(SWEEP_SAMPLES + 1, 1, false, history.get_format())
		# Allow the amplifiers to settle before the first visible column.
		for x in range(-ceili(0.16 / SAMPLE_TIME), SWEEP_SAMPLES + 1):
			sweep = (x - SWEEP_SAMPLES) * SAMPLE_TIME
			var pair := read_channels()
			if x >= 0:
				pilot.set_pixel(x, 0, pair)
		pilot_voltage = voltage
		pilot_velocity = velocity
	voltage = pilot_voltage
	velocity = pilot_velocity
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	tools.clear()
	active_pulse = null
	if is_user_stop(error_message):
		return
	closing = true
	trigger_pulse(StringUtils.is_not_blank(error_message))
	if is_visible_in_tree():
		await get_tree().create_timer(CLOSE_SECONDS).timeout
	pass


func on_session_detached(session_id: int) -> void:
	if not tools.has(session_id):
		return
	var removed: Dictionary = tools[session_id]
	tools.erase(session_id)
	if active_pulse in removed.values():
		resume_latest_tool()
		if active_pulse == null:
			trigger_age = 1.0
			failure_tint = 0.0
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
	# Short fragments (often one to seven characters) still differ in
	# strength. A pasted block cannot overdrive the input indefinitely.
	var energy := 0.049 + 0.175 * (1.0 - exp(-0.092 * chunk.length()))
	# A short attack reacts to the arrival of each packet. The slower
	# envelope holds the fundamental during the gaps in a stream.
	var attack := 0.21 + 3.0 * energy
	var sustain := 0.44 + 1.65 * energy
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		packet_charge.x = combine_energy(packet_charge.x, attack)
		target_reasoning_drive = maxf(sustain, combine_energy(target_reasoning_drive, energy))
	else:
		packet_charge.y = combine_energy(packet_charge.y, attack)
		target_content_drive = maxf(sustain, combine_energy(target_content_drive, energy))
	beam_energy = combine_energy(beam_energy, energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	beam_energy = combine_energy(beam_energy, 0.48)
	pass


func on_tool_execution_start(session_id: int, call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not tools.has(session_id):
		tools[session_id] = {}
	duty_cycle = 0.5 + 0.13 * sin(phase_kick_for_tool(tool_name))
	# Several calls can arrive between the same two samples.
	call_sequence += 1
	active_pulse = ToolPulse.new(call_sequence, duty_cycle)
	tools[session_id][call_id] = active_pulse
	trigger_pulse(false)
	pass


func on_tool_execution_end(session_id: int, call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if not tools.has(session_id) or not tools[session_id].has(call_id):
		return
	var pulse: ToolPulse = tools[session_id][call_id]
	tools[session_id].erase(call_id)
	if tools[session_id].is_empty():
		tools.erase(session_id)
	trigger_pulse(result != null and result.is_error)
	if active_pulse == pulse:
		resume_latest_tool()
	pass


func resume_latest_tool() -> void:
	active_pulse = null
	for calls: Dictionary in tools.values():
		for pulse: ToolPulse in calls.values():
			if active_pulse == null or pulse.order > active_pulse.order:
				active_pulse = pulse
	if active_pulse != null:
		duty_cycle = active_pulse.duty
	pass


func trigger_pulse(failed: bool) -> void:
	# Coalesce events between samples. An immediate retry must not
	# erase a failure before the beam has recorded any part of it.
	if failed:
		failure_tint = 1.0
	elif trigger_age > 0.0:
		failure_tint = 0.0
	trigger_age = 0.0
	beam_energy = 1.0
	pass


func _process(delta: float) -> void:
	step_scope_field(delta)
	apply_shader_state(delta)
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
	if pilot_pending:
		history.blit_rect(pilot, Rect2i(Vector2i.ZERO, pilot.get_size()), Vector2i(0, SWEEPS - 1))
		history.set_pixel(0, 0, pilot.get_pixel(SWEEP_SAMPLES, 0))
		pilot_pending = false
	sample_index += 1
	sweep = sample_index * SAMPLE_TIME
	var follow := 1.0 - exp(-SAMPLE_TIME * 15.0)
	packet_drive = packet_drive.lerp(packet_charge, 1.0 - exp(-SAMPLE_TIME * 82.0))
	packet_charge *= 1.0 - follow
	reasoning_drive = lerpf(reasoning_drive, target_reasoning_drive, follow)
	content_drive = lerpf(content_drive, target_content_drive, follow)
	target_reasoning_drive = move_toward(target_reasoning_drive, 0.0, SAMPLE_TIME)
	target_content_drive = move_toward(target_content_drive, 0.0, SAMPLE_TIME)
	beam_energy = move_toward(beam_energy, 0.0, 0.55 * SAMPLE_TIME)
	var motion := maxf(reasoning_drive, content_drive)
	beam_phase = fposmod(beam_phase + SAMPLE_TIME * phase_speed_for_motion(motion) * phase_direction, TAU * 8.0)

	# A packet brightens the spot immediately. The deflection plates
	# follow a slower envelope so arrivals near a crest don't kink it.
	var ratio := FREQUENCY_RATIOS[frequency_ratio_index]
	var offset := beam_offset(beam_phase, ratio, reasoning_drive, content_drive, 1.0, beam_energy)
	var tracking := 1.0 - exp(-SAMPLE_TIME * 34.0)
	harmonic_drive = harmonic_drive.lerp(packet_drive, tracking)
	phase_bias = phase_bias.lerp(offset, tracking)
	deflection_energy = lerpf(deflection_energy, beam_energy, tracking)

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


## The slower reasoning trace and the modulated reply share a timebase.
## Each carrier continues between packets and borrows a little of the
## other channel's envelope when quiet.
func stream_voltages() -> Vector2:
	var drift := 0.78 * sin(1.71 * sweep) + 0.12 * sin(3.82 * sweep)
	var angle := TAU * 3.0 * sweep + drift + 0.38 * phase_bias.x
	var input := sin(angle) + 0.026 * sin(3.0 * angle + beam_phase)
	input *= 0.50 + 0.48 * reasoning_drive + 0.12 * (content_drive + deflection_energy)
	input += 0.19 * harmonic_drive.x * sin(2.0 * angle + 0.25 * beam_phase)

	var carrier := TAU * 7.0 * sweep + sin(1.42 * sweep) + 0.25 * sin(angle - 0.25 * beam_phase)
	var envelope := TAU * 2.0 * sweep + 1.88 * sin(sweep) + 0.20 * sin(0.5 * beam_phase)
	var modulation := 0.63 + 0.32 * cos(envelope) + 0.05 * cos(2.0 * envelope + drift)
	var wave := carrier + 0.66 * phase_bias.y + 0.36 * harmonic_drive.y * sin(carrier + 0.5 * beam_phase)
	var output := sin(wave) * modulation
	output *= 0.445 + 0.69 * content_drive + 0.15 * reasoning_drive + 0.12 * deflection_energy
	output += 0.11 * harmonic_drive.y * sin(2.0 * wave + drift)
	return Vector2(input, output)


## A tool gates a square wave into both amplifiers. The second channel
## shows its transient response, with ringing at each edge.
func read_channels() -> Color:
	var stream := stream_voltages()
	var square := 1.0 if fposmod(sweep * 3.0 + 0.06, 1.0) < duty_cycle else -1.0
	var gate := smoothstep(0.0, 1.0, tool_gate)
	# Calls can run alongside a second session's stream. Keep a small
	# share of each incoming signal on its own channel during a pulse.
	# Explicit weights keep the other input exactly silent at full gate.
	var target := stream * (1.0 - gate) + Vector2(0.75, 0.66) * (square * gate)
	target.x += 0.16 * gate * packet_drive.x * stream.x
	# Inject a short, raised-cosine pulse into the input. The amplifier
	# keeps its momentum across a trigger, even in the middle of a peak.
	if trigger_age < PULSE_SECONDS:
		var pulse := 0.5 - 0.5 * cos(TAU * trigger_age / PULSE_SECONDS)
		target.y += pulse * (-1.12 if failure_tint > 0.0 else 1.12)

	# Second-order response in normalized time. Velocity is scaled by the
	# natural frequency so it can also be displayed on the lower channel.
	# Vary the ringing during long calls while keeping each edge locked.
	var resonance := 28.0 + gate * (1.72 * sin(sweep * 1.87) + 0.50 * sin(sweep * 4.25))
	var omega := Vector2(46.0, resonance) * (TAU * SAMPLE_TIME)
	var damping := Vector2(1.04, 0.48 - (0.27 + 0.016 * sin(sweep * 2.98)) * gate)
	velocity += (target - voltage - damping * velocity) * omega
	voltage += velocity * omega
	var response := voltage.y * (1.0 - gate) + (velocity.y + 0.28 * packet_drive.y * stream.y) * gate
	var level_a := 0.57 + 0.43 * reasoning_drive + 0.42 * gate + 0.30 * packet_drive.x + 0.11 * beam_energy
	var level_b := 0.43 + 0.66 * content_drive + 0.50 * gate + 0.36 * packet_drive.y + 0.09 * beam_energy
	if trigger_age < 0.125:
		level_b += 0.68 * exp(-trigger_age * 22.0)
		if failure_tint > 0.0:
			level_b = -level_b
	return Color(limit_voltage(voltage.x), limit_voltage(response), level_a, level_b)


## Leave the normal range linear and round the strongest peaks at the
## edge of a channel. The amplifier state itself is never clipped.
static func limit_voltage(value: float) -> float:
	var peak := absf(value)
	if peak <= 0.96:
		return value
	return signf(value) * (0.96 + 0.26 * tanh((peak - 0.96) / 0.26))


## The timebase and its pilot signal continue when both inputs are quiet.
func scope_is_idle() -> bool:
	var settling := maxf(reasoning_drive, content_drive) >= 0.001 or maxf(target_reasoning_drive, target_content_drive) > 0.0
	return not settling and beam_energy == 0.0 and tools.is_empty() and tool_gate == 0.0 and failure_tint == 0.0


func apply_shader_state(frame_seconds: float = 0.0) -> void:
	if not is_visible_in_tree():
		return
	# A displayed frame can span multiple simulation steps.
	if frame_seconds > 0.0:
		shutter = clampf(frame_seconds, 1.0 / 240.0, 1.0 / 30.0)
	tube.render_target_update_mode = SubViewport.UPDATE_ONCE
	recording.update(history)
	# Display one sample behind the clock so we can interpolate between
	# known voltages. The duplicated flyback point belongs to both rows.
	var segment := head - Vector2i.RIGHT
	if segment.x < 0:
		segment = Vector2i(SWEEP_SAMPLES - 1, (head.y + SWEEPS - 1) % SWEEPS)
	var blend := clampf(sample_remainder, 0.0, 1.0)
	var sample := history.get_pixelv(segment).lerp(history.get_pixelv(segment + Vector2i.RIGHT), blend)
	# One projection for the recorded segments and the native-resolution
	# highlights, even when the phosphor buffer is downsampled at 4K.
	var rise := smoothstep(0.24, 0.97, aperture)
	var span := Vector3(smoothstep(0.055, 0.44, aperture), 0.5 * rise, 0.4 * rise)
	var x := ((segment.x + blend) * 2.0 / SWEEP_SAMPLES - 1.0) * span.x
	var spots := Vector3(x, -span.y - sample.r * span.z, span.y - sample.g * span.z)
	scope_material.set_shader_parameter("spots", spots)
	trace.set_shader_parameter("span", span)
	trace.set_shader_parameter("head", segment)
	trace.set_shader_parameter("sample_blend", blend)
	trace.set_shader_parameter("shutter", shutter)
	trace.set_shader_parameter("aperture", aperture)
	scope_material.set_shader_parameter("aperture", aperture)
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
