class_name QuantumCircuit
extends VisualEffect

## Each turn becomes a quantum wire. Reasoning creates phase gates, tools become
## controlled operations, and the final answer collapses every wire to one state.

const GateLayer := preload("res://agent/views/visuals/quantum_circuit/QuantumGate.gd")
const Opening := preload("res://agent/views/visuals/quantum_circuit/QuantumOpening.gd")
const Finale := preload("res://agent/views/visuals/quantum_circuit/QuantumFinale.gd")
const AFTERGLOW_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumAfterglow.gdshader")
const ECHO_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumEcho.gdshader")
const MEASUREMENT_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumMeasurement.gdshader")
const SHOCK_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumShock.gdshader")
const CORE_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumCore.gdshader")
const WIRE_SHADER := preload("res://agent/views/visuals/quantum_circuit/QuantumWire.gdshader")
const MAX_WIRES := 4
const MAX_GATES := 14
const LEFT := 90.0
const RIGHT_INSET := 118.0
const CENTER := Vector2(0.72, 0.53)
const GATE_PITCH := 68.0
const GATE_TRAVEL_SECONDS := 0.52
const PACKET_SECONDS := 2.55
const SWEEP_END := Finale.SWEEP_SECONDS / Finale.DURATION
const IMPACT_SECONDS := 0.46
const MEASURE_SECONDS := 0.9
const SOCKET_RADIUS := 22.0
const COLLAPSE_SECONDS := Finale.DURATION
const ACCENT_COOL_HUE_OFFSET := -0.055
const ACCENT_WARM_HUE_OFFSET := 0.085

enum GateKind { HADAMARD, PHASE, ROTATION, TOOL }
enum GateState { EVOLVING, RUNNING, MEASURED, FAILED }
enum SignalKind { IDLE, REASONING, OUTPUT, TOOL }

var wires: Array[Dictionary] = []
var tool_gates: Dictionary[String, Dictionary] = {}
var active_wire: Dictionary = {}
var elapsed: float = 0.0
var pulse: float = 0.0
var core_energy := 0.16
var current_phase := 0.0
var current_speed := 0.86
var core_packets := PackedVector3Array()
var impact_age := IMPACT_SECONDS
var opening := Opening.new()
var finale := Finale.new()
var reflected_x := 0.0
var echo_columns := Vector4i.ZERO
var collapse: float = 0.0
## Animated P(q) ruler height. Eases toward target_readout_height() so the scale
## grows from the register center instead of jumping when a wire is added.
var readout_height: float = 0.0
var completing: bool = false
var ended_with_error: bool = false
var turn_serial: int = 0
var gate_serial: int = 0
var next_replacement_slot: int = 0
var circuit_tint: Color
var phase_tint: Color
var tool_tint: Color
var gate_layer: GateLayer
var trace_mesh := QuadMesh.new()
var traces: Array[MeshInstance2D] = []
var junctions: Array[PackedFloat32Array] = []
var afterglow_lead := 0.0
var afterglow_surface: ColorRect
var afterglow_material: ShaderMaterial
var echo_surface: ColorRect
var echo_material: ShaderMaterial
var core_surface: ColorRect
var shock_surface: ColorRect
var shock_material: ShaderMaterial
var measurement_surface: ColorRect
var measurement_material: ShaderMaterial
var core_caption: Node2D
var core_material: ShaderMaterial
var halo: GradientTexture2D
var highlight: Color
var orbit_positions := PackedVector2Array()
var orbit_gates: Array[Dictionary] = []
var orbit_fade := 1.0
var grid := PackedVector2Array()


func _ready() -> void:
	super._ready()
	prepare_label_fonts()
	core_packets.resize(MAX_WIRES)
	for lane in range(MAX_WIRES):
		var trace := MeshInstance2D.new()
		var shader := ShaderMaterial.new()
		shader.shader = WIRE_SHADER
		trace.material = shader
		trace.mesh = trace_mesh
		trace.show_behind_parent = true
		trace.hide()
		add_child(trace)
		traces.append(trace)
		junctions.append(PackedFloat32Array())
	# Back to front: the intake enters the glass, the pressure front leaves it,
	# then the outgoing beam crosses both layers below the engraved labels.
	echo_material = ShaderMaterial.new()
	echo_material.shader = ECHO_SHADER
	echo_surface = add_surface(echo_material)
	afterglow_material = ShaderMaterial.new()
	afterglow_material.shader = AFTERGLOW_SHADER
	afterglow_surface = add_surface(afterglow_material)
	core_material = ShaderMaterial.new()
	core_material.shader = CORE_SHADER
	core_surface = add_surface(core_material)
	shock_material = ShaderMaterial.new()
	shock_material.shader = SHOCK_SHADER
	shock_surface = add_surface(shock_material)
	measurement_material = ShaderMaterial.new()
	measurement_material.shader = MEASUREMENT_SHADER
	measurement_surface = add_surface(measurement_material)
	core_caption = Node2D.new()
	core_caption.draw.connect(draw_core_caption)
	add_child(core_caption)
	gate_layer = GateLayer.new(MAX_GATES * MAX_WIRES)
	add_child(gate_layer)
	on_resized()
	halo = GradientTexture2D.new()
	halo.width = 128
	halo.height = 128
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1.0, 0.5)
	halo.gradient = Gradient.new()
	halo.gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.4, 0.72, 1.0])
	halo.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.72), Color(Color.WHITE, 0.29), Color(Color.WHITE, 0.06), Color(Color.WHITE, 0.0)])
	refresh_palette()
	pass


## Load in reveal order. Building both system font wrappers in one frame can
## stall the first glint on a cold start. Fonts keeps the loaded files cached.
static func prepare_label_fonts() -> void:
	var semibold := await ResourceHelper.async_load(Fonts.SEMIBOLD_PATH)
	if semibold != null:
		Fonts.semibold()
	var medium := await ResourceHelper.async_load(Fonts.MEDIUM_PATH)
	if medium != null:
		Fonts.medium()
	pass


func add_surface(shader: ShaderMaterial) -> ColorRect:
	var layer := ColorRect.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.material = shader
	layer.hide()
	add_child(layer)
	return layer


func on_resized() -> void:
	if core_surface == null:
		return
	core_surface.visible = size.x >= 320.0 and size.y >= 220.0
	gate_layer.visible = core_surface.visible
	core_caption.visible = core_surface.visible
	var radius := core_radius()
	core_surface.size = Vector2.ONE * radius * 3.4
	core_surface.position = size * CENTER - core_surface.size * 0.5
	echo_surface.hide()
	resize_afterglow()
	resize_shock(radius)
	resize_measurement(radius)
	core_material.set_shader_parameter("resolution", radius)
	core_material.set_shader_parameter("hub_radius", aperture_radius() / maxf(1.0, radius))
	var span := maxf(1.0, maxf(size.x - RIGHT_INSET, size.x * CENTER.x) - LEFT)
	var slots := gate_capacity()
	var start := column_x(0, slots)
	var pitch := column_x(1, slots) - start if slots > 1 else GATE_PITCH
	var bend := bend_start()
	var hub_x := size.x * CENTER.x
	core_material.set_shader_parameter("intake_span", (hub_x - bend) / maxf(1.0, radius))
	echo_material.set_shader_parameter("hub", hub_x - LEFT)
	echo_material.set_shader_parameter("run", hub_x - aperture_radius() - LEFT)
	echo_material.set_shader_parameter("bend", bend - LEFT)
	echo_material.set_shader_parameter("first", start - LEFT)
	echo_material.set_shader_parameter("pitch", pitch)
	echo_material.set_shader_parameter("columns", slots)
	trace_mesh.size = Vector2(span, 64.0)
	trace_mesh.subdivide_width = clampi(ceili(span / 2.0), 48, 1600)
	for trace in traces:
		trace.hide()
		trace.position.x = LEFT + span * 0.5
		var shader := trace.material as ShaderMaterial
		shader.set_shader_parameter("span", span)
		shader.set_shader_parameter("hub_x", hub_x - LEFT)
		shader.set_shader_parameter("bend_start", bend - LEFT)
		shader.set_shader_parameter("column_start", start - LEFT)
		shader.set_shader_parameter("pitch", pitch)
		shader.set_shader_parameter("columns", slots)
	grid.clear()
	for x in range(0, int(size.x), 48):
		grid.append(Vector2(x, 0.0))
		grid.append(Vector2(x, size.y))
	for y in range(0, int(size.y), 48):
		grid.append(Vector2(0.0, y))
		grid.append(Vector2(size.x, y))
	pass


## Cover just the input register, behind the glass. Anchor the left socket
## in local pixels even when a compact viewport clips the outer lane glow.
func resize_echo() -> void:
	echo_surface.hide()
	if not core_surface.visible:
		return
	var center := size * CENTER
	var left := Vector2(LEFT, center.y)
	var half_height := wire_spacing() * maxi(wires.size() - 1, 0) * 0.5 + 48.0
	var region := Rect2(LEFT - 48.0, center.y - half_height, center.x - LEFT + 48.0, 2.0 * half_height)
	region = region.intersection(Rect2(Vector2.ZERO, size))
	echo_surface.position = region.position
	echo_surface.size = region.size
	echo_material.set_shader_parameter("span", region.size)
	echo_material.set_shader_parameter("origin", left - region.position)
	echo_material.set_shader_parameter("spacing", wire_spacing())
	echo_material.set_shader_parameter("lanes", wires.size())
	pass


## Bind the last light to the actual input, allowing extra space along the
## departing trace. Keep its cost independent of register length.
func resize_afterglow() -> void:
	afterglow_surface.hide()
	if not core_surface.visible:
		return
	var origin := Vector2(LEFT, size.y * CENTER.y)
	var radius := clampf(minf(size.x, size.y) * 0.042, 18.0, 34.0)
	var region := Rect2(origin - Vector2(3.0, 2.7) * radius, Vector2(9.0, 5.4) * radius)
	region = region.intersection(Rect2(Vector2.ZERO, size))
	afterglow_surface.position = region.position
	afterglow_surface.size = region.size
	afterglow_material.set_shader_parameter("origin", (origin - region.position) / radius)
	afterglow_material.set_shader_parameter("span", region.size / radius)
	afterglow_lead = Finale.rim_lead(radius, size.x * CENTER.x - aperture_radius() - LEFT)
	afterglow_material.set_shader_parameter("lead", afterglow_lead)
	pass


## Only shade the part of the expanding wave inside the overlay. Keep the
## origin in dial units so clipping an edge cannot offset the wave center.
func resize_shock(radius: float) -> void:
	shock_surface.hide()
	if not core_surface.visible:
		return
	var center := size * CENTER
	var extent := Vector2(4.4, 3.05) * radius
	var region := Rect2(center - extent, extent * 2.0).intersection(Rect2(Vector2.ZERO, size))
	shock_surface.position = region.position
	shock_surface.size = region.size
	shock_material.set_shader_parameter("origin", (center - region.position) / radius)
	shock_material.set_shader_parameter("span", region.size / radius)
	shock_material.set_shader_parameter("pixel", 1.0 / radius)
	shock_material.set_shader_parameter("aperture", aperture_radius() / radius)
	shock_material.set_shader_parameter("meter", Vector2(measurement_point().x - center.x, SOCKET_RADIUS) / radius)
	pass


## Express distances in receiver radii. The beam begins at the QPU iris
## and reaches the near side of the socket, even in a narrow window.
func resize_measurement(radius: float) -> void:
	measurement_surface.hide()
	if not core_surface.visible:
		return
	var meter := measurement_point()
	var center := size * CENTER
	var aperture := aperture_radius()
	var margin := 5.5 * SOCKET_RADIUS
	var left := center.x - SOCKET_RADIUS
	var right := minf(size.x, meter.x + margin)
	var region := Rect2(left, meter.y - margin, right - left, margin * 2.0).intersection(Rect2(Vector2.ZERO, size))
	measurement_surface.position = region.position
	measurement_surface.size = region.size
	measurement_material.set_shader_parameter("origin", (meter - region.position) / SOCKET_RADIUS)
	measurement_material.set_shader_parameter("span", region.size / SOCKET_RADIUS)
	measurement_material.set_shader_parameter("travel", (meter.x - center.x - aperture) / SOCKET_RADIUS - 1.0)
	measurement_material.set_shader_parameter("iris", aperture / SOCKET_RADIUS)
	measurement_material.set_shader_parameter("shell", radius / SOCKET_RADIUS)
	pass


func fade_out_seconds() -> float:
	return Finale.FADE_SECONDS


func on_agent_start(_session_id: int) -> void:
	# VisualControl may reuse this instance while the previous run is fading.
	wires.clear()
	for trace in traces:
		trace.hide()
	tool_gates.clear()
	active_wire = {}
	turn_serial = 0
	gate_serial = 0
	next_replacement_slot = 0
	completing = false
	ended_with_error = false
	collapse = 0.0
	opening.sample(0.0)
	finale.sample(0.0)
	reflected_x = 0.0
	echo_columns = Vector4i.ZERO
	if shock_surface != null:
		apply_exposure()
		afterglow_surface.hide()
		echo_surface.hide()
		shock_surface.hide()
		measurement_surface.hide()
	impact_age = IMPACT_SECONDS
	readout_height = 0.0
	pulse = 1.0
	queue_redraw()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	ended_with_error = StringUtils.is_not_blank(error_message)
	completing = true
	if is_inside_tree():
		await get_tree().create_timer(COLLAPSE_SECONDS).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	if not active_wire.is_empty():
		active_wire["active"] = false
	turn_serial += 1
	var wire := {"turn": turn_serial, "operation": 0, "activity": 1.0, "mix": Vector3.ZERO, "gates": [], "phase": 0.0, "decoherence": 0.0, "active": true,
		"signal_kind": SignalKind.IDLE, "signal_age": 0.0, "tool_echoes": [], "column_starts": PackedFloat64Array()}
	var lane := (turn_serial - 1) % MAX_WIRES
	if wires.size() >= MAX_WIRES:
		# Keep every visual slot stationary. Shifting the array would move all existing
		# wires upward for every new turn, which reads as a full-screen UI hitch.
		var removed: Dictionary = wires[next_replacement_slot]
		for gate: Dictionary in removed["gates"]:
			if int(gate["kind"]) == GateKind.TOOL:
				tool_gates.erase(String(gate["id"]))
		# A busy queue can rotate a slot while its pilot is still in flight.
		wire["entry"] = removed["entry"]
		wire["entry_speed"] = removed["entry_speed"]
		wire["first_pass"] = float(removed["entry"]) < Opening.REFLECTION
		# Inherit the slot's settled Y so replacement does not re-expand from center.
		wire["display_y"] = float(removed.get("display_y", size.y * CENTER.y))
		wires[next_replacement_slot] = wire
		next_replacement_slot = (next_replacement_slot + 1) % MAX_WIRES
	else:
		var entry := opening.lane_start(lane)
		wire["entry"] = entry
		wire["entry_speed"] = 1.0 + smoothstep(Opening.LAUNCH, 1.18, opening.seconds)
		wire["first_pass"] = entry < Opening.DURATION
		wires.append(wire)
	active_wire = wire
	pulse = 1.0
	pass


func on_turn_end(_session_id: int) -> void:
	if not active_wire.is_empty():
		active_wire["active"] = false
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	ensure_wire()
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		active_wire["signal_kind"] = SignalKind.REASONING
		# Keep gate density independent of the provider's stream chunk size.
		var previous := int(active_wire.get("characters", 0))
		var total := previous + chunk.length()
		active_wire["characters"] = total
		var added := ceili(total / 24.0) - ceili(previous / 24.0)
		var count := mini(MAX_GATES, added)
		gate_serial += added - count
		active_wire["operation"] += added - count
		for index in range(count):
			var kind := (turn_serial + gate_serial) % 3
			append_gate(kind, "", "")
	else:
		active_wire["signal_kind"] = SignalKind.OUTPUT
	active_wire["signal_age"] = 0.0
	pulse = 1.0
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	ensure_wire()
	active_wire["signal_kind"] = SignalKind.TOOL
	active_wire["signal_age"] = 0.0
	var gate := append_gate(GateKind.TOOL, tool_call_id, ToolVisualDisplay.gate_name(tool_name))
	gate["state"] = GateState.RUNNING
	tool_gates[tool_call_id] = gate
	pulse = 1.0
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if not tool_gates.has(tool_call_id):
		return
	var gate: Dictionary = tool_gates[tool_call_id]
	gate["state"] = GateState.FAILED if result.is_error else GateState.MEASURED
	gate["event_age"] = 0.0
	var gate_wire: Dictionary = wires[int(gate["slot"])]
	if result.is_error:
		gate_wire["decoherence"] = 1.0
	var echoes: Array = gate_wire["tool_echoes"]
	if echoes.size() >= MAX_GATES:
		echoes.pop_front()
	echoes.append({"x_ratio": float(gate["x_ratio"]), "age": 0.0, "failed": result.is_error})
	pulse = 1.0
	pass


func on_theme_changed() -> void:
	refresh_palette()
	pass


func on_theme_color_changed() -> void:
	refresh_palette()
	pass


func refresh_palette() -> void:
	circuit_tint = circuit_color()
	phase_tint = phase_color()
	tool_tint = tool_color()
	highlight = circuit_tint.lerp(Colors.primary_text, 0.78)
	if core_material != null:
		for trace in traces:
			var shader := trace.material as ShaderMaterial
			shader.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
			shader.set_shader_parameter("glint", highlight)
		gate_layer.refresh_palette()
		core_material.set_shader_parameter("surface", Colors.deep_surface)
		core_material.set_shader_parameter("glint", highlight)
		core_material.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
		shock_material.set_shader_parameter("surface", Colors.deep_surface)
		measurement_material.set_shader_parameter("surface", Colors.deep_surface)
		for layer: ShaderMaterial in [shock_material, measurement_material, echo_material, afterglow_material]:
			layer.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
			layer.set_shader_parameter("glint", Colors.primary_text.lerp(circuit_tint, 0.065))
			layer.set_shader_parameter("accent", circuit_tint)
			layer.set_shader_parameter("spectral", VisualColor.shift_hsv(tool_tint, 0.066))
	queue_redraw()
	pass


## Primary circuit tone follows the user's accent color.
static func circuit_color() -> Color:
	return VisualColor.appearance_color(ThemeColor.accent_theme_color())


## Nearby hues preserve depth without drifting away from the active theme.
static func phase_color() -> Color:
	return VisualColor.appearance_color(ThemeColor.accent_theme_color(), ACCENT_COOL_HUE_OFFSET, 0.88, 0.96)


static func tool_color() -> Color:
	return VisualColor.appearance_color(ThemeColor.accent_theme_color(), ACCENT_WARM_HUE_OFFSET, 0.96, 1.08)


func _process(delta: float) -> void:
	if not visible:
		return
	var motion_delta := delta
	if completing:
		var previous := finale.motion_time
		# Keep sampling the small afterglow during VisualControl's final fade.
		finale.sample(finale.seconds + delta)
		collapse = minf(finale.seconds / COLLAPSE_SECONDS, 1.0)
		motion_delta = maxf(0.0, finale.motion_time - previous)
	if opening.seconds < Opening.DURATION or (completing and opening.handoff < 1.0):
		opening.sample(opening.seconds + delta, finale.seconds)
	elapsed += motion_delta
	impact_age = minf(impact_age + delta, IMPACT_SECONDS)
	var contact := contact_phase()
	pulse = move_toward(pulse, 0.16, delta * 0.9)
	# Shared ease for register layout: wires + P(q) ruler expand together.
	var layout_ease := 1.0 - exp(-delta * 3.2)
	readout_height = lerpf(readout_height, target_readout_height(), layout_ease)
	# Open each new lane below its neighbor. Entering from the center would
	# sweep the active label through the previous turn's gates.
	var center_y := size.y * CENTER.y
	var spacing := wire_spacing()
	var top := center_y - spacing * float(maxi(wires.size() - 1, 0)) * 0.5
	for index in range(wires.size()):
		var wire: Dictionary = wires[index]
		var target_y := top + float(index) * spacing
		if not wire.has("display_y"):
			var start_y := center_y
			if index > 0:
				var previous_y := wire_display_y(wires[index - 1], center_y)
				start_y = minf(previous_y + spacing * 0.85, target_y + spacing * 0.35)
			wire["display_y"] = start_y
		wire["display_y"] = lerpf(float(wire["display_y"]), target_y, layout_ease)
		if float(wire["entry"]) < Opening.DURATION:
			wire["entry"] = minf(Opening.DURATION, float(wire["entry"]) + delta * float(wire["entry_speed"]))
		advance_packet(wire, delta, contact)
		var signal_mix := Vector3.ZERO
		var kind := int(wire["signal_kind"])
		if kind != SignalKind.IDLE:
			signal_mix[kind - 1] = 1.0
		wire["mix"] = (wire["mix"] as Vector3).lerp(signal_mix, 1.0 - exp(-delta * 9.0))
		wire["decoherence"] = move_toward(float(wire["decoherence"]), 0.0, delta * 0.12)
		wire["signal_age"] = float(wire.get("signal_age", 0.0)) + delta
		var echoes: Array = wire.get("tool_echoes", [])
		for echo: Dictionary in echoes:
			echo["age"] = float(echo["age"]) + delta
		for echo_index in range(echoes.size() - 1, -1, -1):
			if float((echoes[echo_index] as Dictionary)["age"]) > 3.2:
				echoes.remove_at(echo_index)
		for gate: Dictionary in wire["gates"]:
			gate["age"] = float(gate["age"]) + delta
			gate["event_age"] = float(gate["event_age"]) + delta
	if completing and collapse >= SWEEP_END * contact:
		impact_age = minf((collapse - SWEEP_END * contact) * COLLAPSE_SECONDS, IMPACT_SECONDS)
	advance_core(motion_delta)
	if completing and core_surface != null:
		apply_exposure()
	queue_redraw()
	pass


## Dim the dial, glass and readout independently. These are local alpha
## multipliers so the shared overlay tween can still be cancelled on reuse.
func apply_exposure() -> void:
	self_modulate.a = finale.instrument_alpha
	core_surface.self_modulate.a = finale.glass_alpha
	measurement_surface.self_modulate.a = finale.glass_alpha
	core_caption.self_modulate.a = finale.caption_alpha
	pass


## The luminous rim of the aperture is the physical point of contact.
func contact_phase() -> float:
	return 1.0 - aperture_radius() / maxf(aperture_radius(), size.x * CENTER.x - LEFT)


## Integrate the speed change as a lane leaves the foreground. Preserve the
## fraction of a frame left after impact, even if the front has already wrapped.
func advance_packet(wire: Dictionary, delta: float, contact: float) -> void:
	var active := bool(wire["active"])
	var target := 1.0 if active else 0.0
	var activity := float(wire["activity"])
	var next := lerpf(activity, target, 1.0 - exp(-delta * 6.0))
	var lit_seconds := target * delta + (activity - next) / 6.0
	var phase := float(wire["phase"])
	var end := phase + (0.62 * delta + 0.38 * lit_seconds) / PACKET_SECONDS
	# A turn may finish a frame before its last packet reaches the aperture.
	if activity > 0.5 and not completing and end >= (contact if phase < contact else contact + 1.0):
		var remaining := fposmod(end - contact, 1.0) / maxf(0.000001, end - phase)
		impact_age = minf(remaining * delta, IMPACT_SECONDS)
	wire["activity"] = next
	if end >= 1.0:
		wire["first_pass"] = false
	wire["phase"] = fmod(end, 1.0)
	pass


## Integrate angular speed so bursts of tokens accelerate the current without
## teleporting its crest. Integrate the exponential ease analytically.
func advance_core(delta: float) -> void:
	core_energy = lerpf(core_energy, pulse, 1.0 - exp(-delta * 8.0))
	var target := 0.86 + pulse * 0.42
	if not active_wire.is_empty():
		var mix: Vector3 = active_wire["mix"]
		target += mix.dot(Vector3(0.95, 0.28, 0.64)) * float(active_wire["activity"])
	target += finale.charge * 3.4
	target = lerpf(target, 0.38, smoothstep(-0.02, 0.30, finale.age))
	var response := 1.0 - exp(-delta * 5.0)
	current_phase += target * delta + (current_speed - target) * response / 5.0
	current_speed = lerpf(current_speed, target, response)
	pass


## Vertical pitch between qubit lanes. Caps at 72 px, then packs tighter so the
## full register still fits inside the drawable area as wires.size() grows.
func wire_spacing() -> float:
	return clampf((size.y - 154.0) / maxf(float(wires.size() - 1), 1.0), 0.0, 72.0)


## Settled / in-flight draw Y for a wire. Prefer this over recomputing from index
## so entanglement, collapse, and lane drawing stay in sync during the ease.
func wire_display_y(wire: Dictionary, fallback: float) -> float:
	return float(wire.get("display_y", fallback))


## Keep every junction on its wire as the register closes.
func settled_y(wire: Dictionary, center_y: float) -> float:
	return lerpf(wire_display_y(wire, center_y), center_y, smoothstep(-0.22, 0.51, finale.age))


func _draw() -> void:
	if size.x < 320.0 or size.y < 220.0:
		return
	reflected_x = finale.return_x(measurement_point().x - SOCKET_RADIUS, size.x * CENTER.x, aperture_radius(), LEFT)
	echo_columns = Vector4i.ZERO
	core_packets.fill(Vector3.ZERO)
	for junction in junctions:
		junction.clear()
	gate_layer.begin_frame()
	draw_background()
	draw_probability_field()
	orbit_fade = 1.0 - smoothstep(0.17, 0.94, finale.seconds)
	place_tool_orbits()
	draw_footer()
	var center_y := size.y * CENTER.y
	draw_tool_links(center_y)
	draw_entanglements(center_y)
	for index in range(wires.size()):
		draw_wire(wires[index], index, settled_y(wires[index], center_y))
	draw_qpu_core()
	if completing:
		draw_return()
		draw_afterglow()
		draw_shock()
	for index in range(orbit_gates.size()):
		var gate := orbit_gates[index]
		var pos := tool_position(orbit_positions[index])
		draw_gate(gate, pos, orbit_fade * orbit_fade * opening.instruments)
		if completing:
			glow(pos, Vector2.ONE * 21.0, gate_color(gate), sin(orbit_fade * PI) * 0.72 * opening.instruments)
	gate_layer.end_frame()
	if completing:
		draw_collapse(center_y)
	pass


func draw_background() -> void:
	if opening.field <= 0.0:
		return
	draw_multiline(grid, VisualColor.stroke(circuit_tint, 0.022 * opening.field), 1.0)
	if finale.field_progress >= 1.0:
		return
	# Fine drift follows the flow of the register, fading at the edges.
	for index in range(48):
		var ratio := fposmod(index * 0.618 + elapsed * (0.007 + 0.002 * (index % 5)), 1.0)
		var x := ratio * size.x
		var y := size.y * CENTER.y + sin(index * 2.74 + 0.11 * elapsed) * minf(0.39 * size.y, 230.0)
		var intensity := 0.5 + 0.5 * cos(index * 2.3 - elapsed * 1.65)
		var strength := sin(ratio * PI) * intensity * 0.44 * (1.0 - finale.field_progress) * opening.field
		draw_rect(Rect2(x, y, 1.2 + intensity, 1.2), VisualColor.stroke(highlight, strength))
	pass


func draw_probability_field() -> void:
	if opening.field <= 0.0:
		return
	# Interfering translucent lobes make the register read as a probability field instead
	# of a collection of independent progress bars.
	var center := Vector2(size.x * 0.52, size.y * 0.51)
	glow(center, Vector2(size.x * 0.48, minf(size.y * 0.48, 260.0)), phase_tint, (0.045 + pulse * 0.02) * (1.0 - finale.quiet) * opening.field)
	var fade := 1.0 - finale.field_progress
	if fade <= 0.0:
		return
	# Two wavefronts interfere in a narrow band behind the register.
	var steps := clampi(ceili(size.x / 8.0), 64, 220)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	points.resize(steps + 1)
	colors.resize(steps + 1)
	var amplitude := minf(70.0, size.y * 0.095) * fade
	var waves := PackedVector3Array()
	var ink := VisualColor.ink_alpha() * fade * opening.field
	for step in range(steps + 1):
		var ratio := float(step) / steps
		var envelope := sin(ratio * PI)
		var a := sin(ratio * TAU * 2.0 + elapsed * 1.1)
		var b := sin(ratio * TAU * 3.0 - elapsed * 0.8)
		waves.append(Vector3(a, b, envelope))
	for strand in range(9):
		var blend := strand / 8.0
		var tint := tool_tint.lerp(circuit_tint, blend)
		for step in range(steps + 1):
			var ratio := float(step) / steps
			var envelope := waves[step].z
			var wave := lerpf(waves[step].x, waves[step].y, blend)
			var depth := 0.5 + 0.5 * cos(ratio * 12.0 - elapsed * 1.4 + blend * PI)
			points[step] = Vector2(lerpf(74.0, size.x - 92.0, ratio), center.y + wave * amplitude * envelope)
			colors[step] = Color(tint, envelope * (0.036 + depth * 0.098) * ink)
		draw_polyline_colors(points, colors, 1.0, true)
	pass


## One shared radial falloff for the field, traveling packets and status lights.
func glow(pos: Vector2, extent: Vector2, tint: Color, strength: float) -> void:
	draw_texture_rect(halo, Rect2(pos - extent, extent * 2.0), false, VisualColor.stroke(tint, strength))
	pass


func core_radius() -> float:
	return minf(minf(size.x, size.y) * 0.17, maxf(24.0, (size.x * (1.0 - CENTER.x) - 114.0) / 1.23))


func aperture_radius() -> float:
	return maxf(18.0, core_radius() * 0.205)


func draw_qpu_core() -> void:
	var center := size * CENTER
	var radius := core_radius()
	var result := Colors.error if ended_with_error else Colors.success
	var tint := tool_tint.lerp(result, finale.settle)
	core_material.set_shader_parameter("accent", circuit_tint.lerp(result, finale.settle))
	core_material.set_shader_parameter("spectrum", VisualColor.shift_hsv(tint, 0.075 * (1.0 - finale.settle)))
	core_material.set_shader_parameter("packets", core_packets)
	core_material.set_shader_parameter("impact", 1.0 if finale.seconds >= IMPACT_SECONDS else impact_age / IMPACT_SECONDS)
	core_material.set_shader_parameter("energy", core_energy)
	var tilt := 0.35 + 0.14 * sin(elapsed * 0.4)
	core_material.set_shader_parameter("tilt", tilt)
	if completing:
		shock_material.set_shader_parameter("tilt", tilt)
	core_material.set_shader_parameter("clock_seconds", elapsed)
	core_material.set_shader_parameter("current_phase", current_phase)
	core_material.set_shader_parameter("settling", finale.settle)
	core_material.set_shader_parameter("charge", finale.charge)
	core_material.set_shader_parameter("pinch", finale.pinch)
	core_material.set_shader_parameter("flash", finale.flash)
	core_material.set_shader_parameter("reflected", Vector2((reflected_x - center.x) / radius, finale.reflection_gain))
	core_material.set_shader_parameter("iris_pass", finale.iris_pass)
	core_material.set_shader_parameter("quiet", finale.quiet)
	core_material.set_shader_parameter("opening", Vector2(opening.seconds, opening.handoff))
	core_caption.queue_redraw()
	if finale.instrument_alpha <= 0.0 or opening.dial <= 0.0:
		return
	# A calibrated outer dial and two opposing sweep heads.
	var dial := (1.0 - 0.56 * finale.quiet) * opening.dial
	draw_arc(center, radius * 1.07, 0.0, TAU, 144, VisualColor.stroke(tint, 0.22 * dial), 1.0, true)
	var marks := PackedVector2Array()
	var inks := PackedColorArray()
	for tick in range(96):
		var direction := Vector2.from_angle(tick * TAU / 96.0)
		var major := tick % 8 == 0
		var length := 0.11 if major else 0.055 if tick % 2 == 0 else 0.025
		marks.append(center + direction * radius * 1.1)
		marks.append(center + direction * radius * (1.1 + length))
		var tick_gain := 1.0
		if opening.dial < 1.0:
			var delay := 0.21 * absf(direction.y)
			tick_gain = opening.reveal(0.52 + delay, 0.76 + delay)
		inks.append(VisualColor.stroke(highlight if major else tint, dial * tick_gain * (0.85 if major else 0.48)))
	draw_multiline_colors(marks, inks, 1.2, true)
	for ring in range(2):
		var r := radius * (1.0 - ring * 0.14)
		var angle := elapsed * (0.52 if ring == 0 else -0.37) + ring * PI
		var color := circuit_tint.lerp(tint, finale.quiet) if ring == 0 else tint
		for segment in range(6):
			var start := angle + segment * TAU / 6.0
			draw_arc(center, r, start - 0.89 * opening.dial, start, 32, VisualColor.stroke(color, dial * (0.54 if segment % 3 == 0 else 0.18)), 2.0 if ring == 0 else 1.0, true)
		var head := center + Vector2.from_angle(angle) * r
		glow(head, Vector2.ONE * 16.0, color, 0.72 * (1.0 - finale.quiet) * opening.dial)
		draw_circle(head, 2.5, Color(highlight, (1.0 - finale.quiet) * opening.dial), true, -1.0, true)
	pass


## The gates stay collapsed. Only the occupied columns answer the passing
## echo, at the coordinates the register used before measurement.
func draw_return() -> void:
	if wires.is_empty() or finale.bus_phase <= 0.0 or finale.lock_age >= Finale.ECHO_END:
		echo_surface.hide()
		return
	if not echo_surface.visible:
		resize_echo()
		echo_surface.show()
	echo_material.set_shader_parameter("head", reflected_x - LEFT)
	echo_material.set_shader_parameter("phase", finale.bus_phase)
	echo_material.set_shader_parameter("occupied", echo_columns)
	echo_material.set_shader_parameter("result", Colors.error if ended_with_error else Colors.success)
	pass


## As the last packet reaches the socket, only the small local surface
## continues to animate. All earlier motions have already come to rest.
func draw_afterglow() -> void:
	afterglow_surface.visible = not wires.is_empty() and finale.arrival_age > -afterglow_lead - 0.016 and finale.seconds < Finale.END_TIME
	if not afterglow_surface.visible:
		return
	afterglow_material.set_shader_parameter("age", finale.arrival_age)
	afterglow_material.set_shader_parameter("contraction", finale.contraction)
	afterglow_material.set_shader_parameter("glimmer", finale.glimmer)
	afterglow_material.set_shader_parameter("result", Colors.error if ended_with_error else Colors.success)
	pass


func draw_shock() -> void:
	shock_surface.visible = finale.charge > 0.0 or finale.fronts.y > 0.0 or finale.fronts.w > 0.0
	if not shock_surface.visible:
		return
	shock_material.set_shader_parameter("age", finale.age)
	shock_material.set_shader_parameter("charge", finale.charge)
	shock_material.set_shader_parameter("pinch", finale.pinch)
	shock_material.set_shader_parameter("flash", finale.flash)
	shock_material.set_shader_parameter("fronts", finale.fronts)
	shock_material.set_shader_parameter("result", Colors.error if ended_with_error else Colors.success)
	shock_material.set_shader_parameter("settle", finale.settle)
	pass


## Keep labels and ruler marks in front of the pressure wave.
func draw_core_caption() -> void:
	if opening.caption <= 0.0:
		return
	var result := Colors.error if ended_with_error else Colors.success
	var color := Color(highlight.lerp(result, finale.settle), opening.caption)
	var font := Fonts.semibold()
	var width := font.get_string_size("QPU", HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.label_large).x
	core_caption.draw_string(font, size * CENTER + Vector2(-width * 0.5, 5.0), "QPU", HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.label_large, color)
	if (size.x >= 500.0 or finale.seconds < 0.36) and finale.instrument_alpha > 0.0 and opening.meter > 0.0:
		draw_quantum_readout(size.y * CENTER.y)
	if finale.reveal > 0.0:
		var ket := "|X>" if ended_with_error else "|1>"
		var color_ket := result.lerp(Colors.primary_text, 0.18 + 0.64 * finale.afterglow)
		var pos := measurement_point() + Vector2(-SOCKET_RADIUS, 5.0)
		core_caption.draw_string(font, pos, ket, HORIZONTAL_ALIGNMENT_CENTER, SOCKET_RADIUS * 2.0, Typography.label_large, VisualColor.stroke(color_ket, finale.reveal))
		var state := I18n.t("agent.visuals.state_error") if ended_with_error else I18n.t("agent.visuals.determinate_state")
		var baseline := Vector2(0.0, minf(86.0, size.y * 0.2))
		var alpha := smoothstep(0.02, 0.125, finale.lock_age)
		var tint := result.lerp(Colors.primary_text, 0.88 * finale.afterglow)
		var half_width := font.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.title_medium).x * 0.5
		draw_state_glint(baseline.y, half_width, result)
		core_caption.draw_string(font, baseline, state, HORIZONTAL_ALIGNMENT_CENTER, size.x, Typography.title_medium, VisualColor.stroke(tint, alpha))
	pass


func caption_glow(pos: Vector2, extent: Vector2, tint: Color, strength: float) -> void:
	core_caption.draw_texture_rect(halo, Rect2(pos - extent, extent * 2.0), false, VisualColor.stroke(tint, strength))
	pass


## A short exposure at the existing baseline dissolves from the center out.
func draw_state_glint(baseline: float, half_width: float, result: Color) -> void:
	var t := smoothstep(0.0, 0.48, finale.lock_age)
	var power := smoothstep(0.0, 0.11, t) * (1.0 - smoothstep(0.09, 1.0, t))
	if power <= 0.0:
		return
	var center := Vector2(size.x * 0.5, baseline - Typography.title_medium * 0.39)
	var reach := minf(104.0, size.x * 0.5 - half_width - 18.0)
	caption_glow(center, Vector2(half_width + reach, 28.0), result, power * 0.22)
	for side: float in [-1.0, 1.0]:
		var x := center.x + side * (half_width + 7.0 + reach * t)
		var head := Vector2(x, center.y)
		caption_glow(head, Vector2(42.0, 2.3), result, 0.92 * power)
		caption_glow(head, Vector2(9.0, 8.0), Colors.primary_text, 0.62 * power)
	pass


## Drive a branch from the exact same front as the wire. Reach is measured
## along the main bus so the packet always arrives before the next cycle.
func branch_progress(lane: int, x: float, reach: float) -> float:
	var distance := packet_position(wires[lane], lane) - x
	return distance / maxf(1.0, minf(reach, (size.x * CENTER.x - x) * 0.84))


func draw_entanglements(center_y: float) -> void:
	if wires.size() < 2 or finale.seconds >= 0.84 or wire_spacing() < 32.0:
		return
	var opacity := (1.0 - smoothstep(0.22, 0.84, finale.seconds)) * opening.reveal(0.87, 1.19)
	var slots := gate_capacity()
	for index in range(wires.size() - 1):
		if (index + turn_serial) % 3 == 1:
			continue
		var upper_y := settled_y(wires[index], center_y)
		var lower_index := mini(index + 1 + (index % 2), wires.size() - 1)
		var lower_y := settled_y(wires[lower_index], center_y)
		var gap := clampi(roundi((index + 1) * (slots - 1) * 0.25), 0, slots - 2) if slots >= 2 else 0
		var x := (column_x(gap, slots) + column_x(gap + 1, slots)) * 0.5 if slots > 1 else LEFT + 12.0
		var distance := inverse_lerp(size.x * CENTER.x, LEFT, x)
		var time := minf(float(wires[index]["entry"]), float(wires[lower_index]["entry"]))
		var fade := opacity * opening.link_gain(time, distance)
		var color := phase_tint if index % 2 else circuit_tint
		draw_line(Vector2(x, upper_y), Vector2(x, lower_y), VisualColor.stroke(color, fade * 0.16), 1.0, true)
		draw_circle(Vector2(x, upper_y), 3.2, VisualColor.stroke(color, fade * 0.78))
		draw_circle(Vector2(x, lower_y), 6.5, Color(Colors.outline_variant, fade * 0.9))
		draw_arc(Vector2(x, lower_y), 6.0, 0.0, TAU, 24, VisualColor.stroke(color, fade * 0.72), 1.0, true)
		junctions[index].append(x - LEFT)
		junctions[lower_index].append(x - LEFT)
		draw_relay(index, color, x, upper_y, lower_y, fade)
		draw_relay(lower_index, color, x, lower_y, upper_y, fade)
	pass


func draw_relay(lane: int, tint: Color, x: float, from_y: float, to_y: float, fade: float) -> void:
	var t := branch_progress(lane, x, absf(to_y - from_y) * 0.88)
	if t < 0.0 or t >= 1.16:
		return
	var power := (1.0 - smoothstep(0.97, 1.16, t)) * fade
	var pos := Vector2(x, lerpf(from_y, to_y, minf(t, 1.0)))
	var trail := Vector2(x, lerpf(from_y, to_y, maxf(t - 0.26, 0.0)))
	draw_line(trail, pos, VisualColor.stroke(tint, 0.64 * power), 1.4, true)
	glow(pos, Vector2(10.0, 17.0), tint, power * 0.61)
	draw_circle(pos, 2.1, VisualColor.stroke(highlight, power), true, -1.0, true)
	pass


## Desired P(q) ruler height for the current wire count. Floor at ~120 px so a
## single wire still shows a readable scale; otherwise match the register span.
func target_readout_height() -> float:
	var register_height := wire_spacing() * float(maxi(wires.size() - 1, 0))
	return maxf(register_height, minf(120.0, size.y - 154.0))


## Right-edge probability ruler. Height follows readout_height (center-out ease).
## Tick pitch stays fixed in pixels — never redistribute a fixed tick count across
## a taller spine, or the scale looks sparse as wires are added.
func draw_quantum_readout(center_y: float) -> void:
	var x := size.x - (62.0 if size.x >= 500.0 else 24.0)
	var marks := PackedVector2Array()
	var inks := PackedColorArray()
	var exposure := finale.instrument_alpha * opening.meter
	var height := readout_height * opening.meter
	if height < 1.0:
		return
	var top := center_y - height * 0.5
	var bottom := top + height
	core_caption.draw_line(Vector2(x, top), Vector2(x, bottom), VisualColor.stroke(phase_tint, 0.14 * exposure), 1.0)
	# ~17 ticks over the 120 px minimum height. Length still pulses with elapsed.
	const TICK_SPACING := 7.5
	var half_span := height * 0.5
	# Shorten only the ticks that would run through the lit output socket.
	var clearance := (SOCKET_RADIUS + 7.0) * smoothstep(0.0, 0.27, finale.release)
	var socket_gap := x - measurement_point().x
	var result := Colors.error if ended_with_error else Colors.success
	if finale.lock_age > 0.0 and finale.lock_age < Finale.SCAN_SECONDS + 0.24:
		var offset := clampf((finale.lock_age - Finale.TICK_RISE) / Finale.SCAN_SECONDS, 0.0, 1.0)
		var energy := finale.tick_response(offset)
		for side: float in [-1.0, 1.0]:
			var head := Vector2(x, center_y + side * offset * half_span)
			caption_glow(head, Vector2(17.0, 29.0), result, 0.57 * energy)
			caption_glow(head, Vector2(2.6, 35.0), Colors.primary_text, 0.85 * energy)
			caption_glow(head, Vector2(25.0, 2.7), result, 0.86 * energy)
			core_caption.draw_circle(head, 1.48, VisualColor.stroke(Colors.primary_text, energy), true, -1.0, true)
	var max_offset := floori(half_span / TICK_SPACING)
	for offset in range(-max_offset, max_offset + 1):
		var y := center_y + float(offset) * TICK_SPACING
		if y < top - 0.5 or y > bottom + 0.5:
			continue
		# Fade ticks at the moving tips so growth reads as a continuous reveal.
		var edge_fade := clampf((half_span - absf(y - center_y)) / TICK_SPACING, 0.0, 1.0)
		var wave := 0.5 + 0.5 * cos(offset * 0.76 - elapsed * 2.0)
		var probability := lerpf(0.2 + 0.8 * wave * wave, exp(-absf(offset) * 0.8), finale.field_progress)
		var response := finale.tick_response(absf(y - center_y) / half_span) if finale.lock_age > 0.0 else 0.0
		var length := (4.0 + probability * 20.0 + 11.0 * response) * lerpf(0.35, 1.0, edge_fade)
		if absf(y - center_y) < clearance:
			length = minf(length, socket_gap - sqrt(clearance * clearance - (y - center_y) * (y - center_y)))
		var alpha := (0.18 + probability * 0.32) * lerpf(0.25, 1.0, edge_fade)
		marks.append(Vector2(x - length, y))
		marks.append(Vector2(x, y))
		var ink := circuit_tint.lerp(tool_tint, probability).lerp(result, finale.reveal)
		inks.append(VisualColor.stroke(ink.lerp(Colors.primary_text, response * 0.80), lerpf(alpha * 1.6, 1.0, response) * exposure))
	core_caption.draw_multiline_colors(marks, inks, 1.7, true)
	# Grow the ruler without dragging its label through the output kets.
	var label := Vector2(x - 34.0, center_y - readout_height * 0.5 - 16.0)
	if shock_surface.visible or measurement_surface.visible:
		core_caption.draw_string_outline(Fonts.regular(), label, "P(q)", HORIZONTAL_ALIGNMENT_CENTER, 40.0, Typography.label_small, 2, Color(Colors.deep_surface, 0.74 * exposure))
	core_caption.draw_string(Fonts.regular(), label, "P(q)", HORIZONTAL_ALIGNMENT_CENTER, 40.0, Typography.label_small, VisualColor.stroke(phase_tint.lerp(result, finale.reveal), 0.78 * exposure))
	pass


func draw_footer() -> void:
	if opening.field <= 0.0:
		return
	# Top bar (rule + live / superposition labels) removed — it competed with the
	# register. Keep only the footer cue.
	draw_string(Fonts.regular(), Vector2(38.0, size.y - 27.0), I18n.t("agent.visuals.reasoning_bus"), HORIZONTAL_ALIGNMENT_LEFT, 260.0, Typography.label_small, VisualColor.stroke(Colors.secondary_text, 0.62 * opening.field))
	pass


func draw_wire(wire: Dictionary, wire_index: int, y: float) -> void:
	if finale.contraction >= 1.0 or (not completing and float(wire["entry"]) <= Opening.LAUNCH):
		traces[wire_index].hide()
		return
	var left := LEFT
	var right := size.x - RIGHT_INSET
	var decoherence := float(wire["decoherence"])
	var active := bool(wire["active"])
	var front := packet_position(wire, wire_index)
	var lit := opening.socket_gain(float(wire["entry"]))
	if active and not completing and lit > 0.0:
		draw_active_wire_effect(left, right, y, lit)
	var fade := 1.0 - smoothstep(0.22, 1.06, finale.seconds)
	var tint := circuit_tint.lerp(Colors.error, decoherence)
	var occupied := draw_lane_gates(wire, wire_index, y, front)
	echo_columns[wire_index] = occupied
	draw_trace(wire, y, tint, wire_index, front, occupied)
	if fade <= 0.0:
		return
	if size.x >= 500.0 and opening.meter > 0.0:
		var output := opening.link_gain(float(wire["entry"]), 0.66)
		draw_ket(Vector2(right + 24.0, y), "|?>", VisualColor.stroke(phase_tint, fade * 0.8 * opening.meter * output))
	fade *= lit
	if fade <= 0.0:
		return
	var socket := Vector2(left, y)
	draw_circle(socket, 3.7, Color(Colors.deep_surface, fade))
	draw_arc(socket, 3.7, 0.0, TAU, 20, VisualColor.stroke(tint, fade * 0.92), 1.2, true)
	draw_circle(socket, 1.6, VisualColor.stroke(highlight, fade))
	draw_string(Fonts.medium(), Vector2(34.0, y + 5.0), "q%02d" % int(wire["turn"]), HORIZONTAL_ALIGNMENT_LEFT, 48.0, Typography.label_small, VisualColor.stroke(highlight if active else tint, fade * (0.95 if active else 0.74)))
	var age := float(wire["entry"]) - Opening.REFLECTION
	if age > -0.071 and age < 0.29 and not completing:
		draw_socket_ignition(socket, age, tint)
	pass


## A brief corona marks the turn from the outward pilot to the first packet.
func draw_socket_ignition(pos: Vector2, age: float, tint: Color) -> void:
	var life := smoothstep(-0.071, 0.02, age) * (1.0 - smoothstep(0.03, 0.29, age))
	var radius := 3.5 + 9.5 * smoothstep(-0.04, 0.25, age)
	glow(pos, Vector2(29.0, 22.0), tint, 0.80 * life)
	glow(pos, Vector2(39.0, 2.6), highlight, 0.86 * life)
	glow(pos, Vector2(2.0, 18.0), highlight, 0.69 * life)
	for side in 2:
		var angle := side * PI + age * 5.6
		draw_arc(pos, radius, angle - 1.36, angle + 1.36, 22, VisualColor.stroke(highlight, life * 0.82), 1.0, true)
	pass


func draw_lane_gates(wire: Dictionary, wire_index: int, y: float, front: float) -> int:
	var gates: Array = wire["gates"]
	if wire_spacing() < 36.0 and wires.size() > 1 and not wire["active"]:
		return 0
	var slots := gate_capacity()
	var occupied := 0
	var opacity := lerpf(0.70, 1.0, maxf(float(wire["activity"]), smoothstep(0.0, 0.26, finale.seconds)))
	var afterglow := 0.35 * (1.0 - smoothstep(0.65, 0.94, finale.seconds))
	var clearance := 38.0 if compact_tools() else 56.0
	var first_pass := bool(wire["first_pass"])
	var starts: PackedFloat64Array = wire["column_starts"]
	var entry := packet_front(wire) if first_pass and completing else front
	# Scale exposure in long registers so the edge still takes several frames.
	var reach := clampf((size.x * CENTER.x - LEFT) * 0.11, 54.0, 260.0)
	# Newer operations take precedence if the current viewport cannot fit all gates.
	for index in range(gates.size() - 1, -1, -1):
		var gate: Dictionary = gates[index]
		if int(gate["kind"]) == GateKind.TOOL:
			continue
		var column := int(gate["operation"]) % slots
		var bit := 1 << column
		var x := column_x(column, slots)
		var pos := Vector2(x, lensed_wire_y(x, y, wire_index))
		var crowded := false
		var slot := Vector2(pos.x, wire_display_y(wire, y))
		for tool_pos in orbit_positions:
			if tool_pos.distance_to(slot) < clearance:
				crowded = true
				break
		if crowded or (occupied & bit) != 0:
			continue
		occupied |= bit
		# A single front drives the connector, dielectric and outgoing beam.
		var distance := front - x
		var dissolve := smoothstep(6.0, minf(86.0, size.x * CENTER.x - x), distance) if completing else 0.0
		var alpha := lerpf(opacity, afterglow, dissolve)
		if alpha > 0.001:
			var passage := (entry - x + 24.0) / reach if first_pass else 1.0
			var lift := opening.gate_progress(passage, elapsed - starts[column])
			if lift > 0.0:
				draw_gate(gate, pos, alpha, distance, lift)
	return occupied


## Reuse fixed columns when text streams faster than a gate can animate in.
## Adjacent operations advance left to right and never push old columns aside.
func gate_span() -> float:
	return maxf(0.0, minf(size.x - RIGHT_INSET - 42.0, size.x * CENTER.x - core_radius() - 24.0) - LEFT - 36.0)


func gate_capacity() -> int:
	return clampi(floori(gate_span() / GATE_PITCH) + 1, 1, MAX_GATES)


func column_x(column: int, slots: int) -> float:
	var stride := minf(96.0, gate_span() / maxi(1, slots - 1))
	return LEFT + 36.0 + (gate_span() - stride * (slots - 1)) * 0.5 + column * stride


func gate_x(gate: Dictionary) -> float:
	return LEFT + 36.0 + gate_span() * float(gate["x_ratio"])


func compact_tools() -> bool:
	return size.x < 500.0 or size.y < 290.0


## Reserve label space before drawing lanes. Keep the ruler and kets clear.
func place_tool_orbits() -> void:
	orbit_positions.clear()
	orbit_gates.clear()
	if orbit_fade <= 0.0:
		return
	var core := size * CENTER
	var orbit := minf(minf(size.x, size.y) * 0.245, core_radius() * 1.44 + 22.0)
	var max_x := size.x - RIGHT_INSET - 34.0
	# Process running tools before historical ones. Each lane has a preferred
	# sector, so concurrent operations stay on their own side of the equator.
	var candidates: Array[Dictionary] = []
	var completed: Array[Dictionary] = []
	for index in range(wires.size()):
		var wire: Dictionary = wires[(turn_serial - 1 - index) % wires.size()]
		var gates: Array = wire["gates"]
		for i in range(gates.size() - 1, -1, -1):
			var gate: Dictionary = gates[i]
			if int(gate["kind"]) == GateKind.TOOL:
				if int(gate["state"]) == GateState.RUNNING:
					candidates.append(gate)
				else:
					completed.append(gate)
	candidates.append_array(completed)
	var compact := compact_tools()
	var separation := 50.0 if compact else 78.0
	for gate in candidates:
		var preferred := float(gate["orbit_angle"])
		for step in range(12):
			var offset := ceili(step * 0.5) * (1.0 if step % 2 == 0 else -1.0)
			var pos := core + Vector2.from_angle(preferred + offset * TAU / 12.0) * orbit
			if size.x < 500.0:
				pos = core + Vector2(-44.0, -orbit if sin(preferred + step * PI) < 0.0 else orbit)
			elif pos.x > max_x:
				continue
			var crowded := false
			for other in orbit_positions:
				if other.distance_to(pos) < separation:
					crowded = true
					break
			if crowded:
				continue
			orbit_positions.append(pos)
			orbit_gates.append(gate)
			break
	pass


## Keep the slot reserved until its gate dissolves, even while a tool spirals in.
func tool_position(slot: Vector2) -> Vector2:
	var hub := size * CENTER
	return hub + (slot - hub).rotated((1.0 - orbit_fade) * 1.28) * orbit_fade


func draw_tool_links(center_y: float) -> void:
	var opacity := orbit_fade * opening.reveal(0.84, 1.12)
	if opacity <= 0.0:
		return
	for i in range(orbit_gates.size()):
		var gate := orbit_gates[i]
		var lane := int(gate["slot"])
		var y := settled_y(wires[lane], center_y)
		var x := gate_x(gate)
		var distance := inverse_lerp(size.x * CENTER.x, LEFT, x)
		var fade := opacity * opening.link_gain(float(wires[lane]["entry"]), distance)
		junctions[lane].append(x - LEFT)
		var socket := Vector2(x, lensed_wire_y(x, y, lane))
		var pos := tool_position(orbit_positions[i])
		var color := gate_color(gate)
		var running := int(gate["state"]) == GateState.RUNNING
		var path := PackedVector2Array()
		var colors := PackedColorArray()
		var tangent := Vector2((pos.x - socket.x) * 0.46, 0.0)
		var travel := fmod(float(gate["age"]) * 0.82, 1.0)
		var relay := branch_progress(lane, x, clampf(socket.distance_to(pos) * 0.46, 62.0, 148.0))
		gate["relay"] = exp(-absf(relay - 0.91) * 5.0)
		var relaying := relay > -0.08 and relay < 1.25
		for step in range(33):
			var t := step / 32.0
			path.append(socket.bezier_interpolate(socket + tangent, pos - tangent, pos, t))
			var wave := exp(-fposmod(travel - t, 1.0) * 8.0) * 0.62 if running else 0.0
			if relaying:
				wave = maxf(wave, exp(-absf(relay - t) * 12.0))
			colors.append(VisualColor.stroke(color.lerp(highlight, wave), fade * (0.32 + 0.65 * wave)))
		draw_polyline_colors(path, colors, 1.35 if running else 1.0, true)
		draw_circle(socket, 2.5, VisualColor.stroke(color, fade * 0.88), true, -1.0, true)
		if running:
			var packet := socket.bezier_interpolate(socket + tangent, pos - tangent, pos, travel)
			glow(packet, Vector2.ONE * 14.0, color, fade * 0.64)
			draw_circle(packet, 1.5, VisualColor.stroke(highlight, fade))
		if relaying:
			var head := socket.bezier_interpolate(socket + tangent, pos - tangent, pos, clampf(relay, 0.0, 1.0))
			var gain := smoothstep(-0.08, 0.0, relay) * (1.0 - smoothstep(0.96, 1.25, relay)) * fade
			glow(head, Vector2.ONE * 19.0, color, gain)
			draw_circle(head, 2.25, VisualColor.stroke(highlight, gain), true, -1.0, true)
	pass


func draw_active_wire_effect(left: float, right: float, y: float, opacity: float) -> void:
	var breathe := 0.5 + 0.5 * sin(elapsed * 3.4)
	var band_height := 30.0 + breathe * 6.0
	glow(Vector2((left + right) * 0.5, y), Vector2(right - left, band_height), circuit_tint, 0.055 * opacity)
	# Moving corner brackets make the lane feel selected by the runtime scheduler.
	var bracket := 13.0
	var x0 := left - 12.0
	var x1 := right + 12.0
	var y0 := y - band_height * 0.5
	var y1 := y + band_height * 0.5
	for corner: Vector2 in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x0, y1), Vector2(x1, y1)]:
		var horizontal := 1.0 if corner.x == x0 else -1.0
		var vertical := 1.0 if corner.y == y0 else -1.0
		draw_line(corner, corner + Vector2(horizontal * bracket, 0.0), VisualColor.stroke(circuit_tint, (0.48 + breathe * 0.26) * opacity), 1.0)
		draw_line(corner, corner + Vector2(0.0, vertical * bracket), VisualColor.stroke(circuit_tint, (0.48 + breathe * 0.26) * opacity), 1.0)
	var label_y := y - band_height * 0.5 - 9.0
	if wire_spacing() < 54.0 and wires.size() > 1:
		label_y = size.y * CENTER.y - target_readout_height() * 0.5 - 26.0
	var label_position := Vector2(left + 8.0, label_y)
	if size.x < 500.0:
		label_position = Vector2(34.0, 26.0)
	draw_string(Fonts.semibold(), label_position, StringUtils.format(I18n.t("agent.visuals.quantum_executing"), I18n.t(ToolVisualDisplay.RUNNING)), HORIZONTAL_ALIGNMENT_LEFT, 310.0, Typography.label_small, VisualColor.stroke(circuit_tint, (0.64 + breathe * 0.22) * opacity))
	pass


## Every lane feeds the QPU. During measurement a staggered final sweep
## crosses each column once before all lanes reach the hub together.
func packet_position(wire: Dictionary, lane: int) -> float:
	if not completing:
		return packet_front(wire)
	var start := 0.018 * lane / COLLAPSE_SECONDS
	var phase := clampf((collapse - start) / (SWEEP_END - start), 0.0, 1.0)
	return lerpf(LEFT, size.x * CENTER.x, phase)


func packet_front(wire: Dictionary) -> float:
	var phase := float(wire["phase"])
	if wire["first_pass"]:
		phase *= Opening.packet_gain(float(wire["entry"]))
	return lerpf(LEFT, size.x * CENTER.x, phase)


func bend_start() -> float:
	var slots := gate_capacity()
	var end := column_x(slots - 1, slots)
	return minf(size.x * CENTER.x - 1.0, end + 16.0)


## The straight section ends just beyond the final connector. Both halves
## of this curve match QuantumWire's vertex stage, including the readout.
func lensed_wire_y(x: float, y: float, _lane: int) -> float:
	var hub := size * CENTER
	var incoming := smoothstep(bend_start(), hub.x, x)
	var outgoing := smoothstep(hub.x, maxf(hub.x + 1.0, size.x - RIGHT_INSET), x)
	return lerpf(y, hub.y, incoming - outgoing)


func draw_trace(wire: Dictionary, y: float, tint: Color, lane: int, front: float, occupied: int) -> void:
	var trace := traces[lane]
	var shader := trace.material as ShaderMaterial
	var activity := float(wire["activity"])
	var converge := smoothstep(-0.06, 0.48, finale.age)
	var result := Colors.error if ended_with_error else Colors.success
	var hub := size * CENTER
	var distance := hub.x - front
	var release := 1.0 - smoothstep(-0.17, 0.02, finale.age) if completing else smoothstep(0.0, aperture_radius(), distance)
	var strength := smoothstep(0.0, 20.0, front - LEFT) * release
	var surge := smoothstep(0.03, 0.32, finale.seconds) * (1.0 - converge)
	# In tight windows the four light fields overlap before the beams merge.
	var room := smoothstep(20.0, 60.0, wire_spacing())
	var power := lerpf(lerpf(0.61, 1.0, activity) + surge * lerpf(0.06, 0.36, room), 1.0 / wires.size(), converge)
	var echoes: Array = wire["tool_echoes"]
	if not echoes.is_empty():
		var fronts := PackedVector3Array()
		for echo: Dictionary in echoes:
			var age := float(echo["age"])
			fronts.append(Vector3(gate_x(echo) - LEFT, age * 170.0, exp(-age) * (-16.0 if echo["failed"] else 16.0)))
		shader.set_shader_parameter("echoes", fronts)
	trace.position.y = y
	trace.show()
	shader.set_shader_parameter("hub_y", hub.y - y)
	shader.set_shader_parameter("extraction", smoothstep(0.26, Finale.SWEEP_SECONDS, finale.seconds))
	shader.set_shader_parameter("charge", finale.charge)
	shader.set_shader_parameter("pinch", finale.pinch)
	shader.set_shader_parameter("release_phase", finale.release)
	shader.set_shader_parameter("reflected", Vector2(reflected_x - LEFT, finale.reveal))
	shader.set_shader_parameter("contraction", finale.contraction)
	var pilot := Opening.pilot(float(wire["entry"]))
	var returning := strength * (1.0 - smoothstep(2.1, 3.0, pilot)) * (1.0 - opening.handoff)
	shader.set_shader_parameter("pilot", Vector3(pilot, opening.handoff, returning))
	shader.set_shader_parameter("wave", Vector2(finale.fronts.x * core_radius(), finale.fronts.y))
	shader.set_shader_parameter("occupied", occupied)
	shader.set_shader_parameter("junction_count", junctions[lane].size())
	if not junctions[lane].is_empty():
		shader.set_shader_parameter("junctions", junctions[lane])
	shader.set_shader_parameter("packet_x", front - LEFT)
	shader.set_shader_parameter("seconds", elapsed)
	shader.set_shader_parameter("activity", activity)
	shader.set_shader_parameter("power", power * VisualColor.ink_alpha())
	shader.set_shader_parameter("strength", strength * (lerpf(0.46, 1.0, activity) + lerpf(0.13, 0.97, room) * surge))
	shader.set_shader_parameter("amplitude", minf(1.0, wire_spacing() / 52.0) * lerpf(0.24, 1.0, activity) * (1.0 - converge))
	shader.set_shader_parameter("freshness", 0.34 + 0.66 * exp(-float(wire["signal_age"]) * 0.9))
	shader.set_shader_parameter("noise_amount", wire["decoherence"])
	shader.set_shader_parameter("signal_mix", wire["mix"])
	shader.set_shader_parameter("echo_count", echoes.size())
	shader.set_shader_parameter("accent", tint.lerp(result, finale.settle))
	shader.set_shader_parameter("spectral", tool_tint.lerp(tint, wire["decoherence"]).lerp(result, finale.settle))
	# Pass the original lane offset so the shell can continue the same curve.
	var radius := core_radius()
	var gain := strength * (lerpf(0.26, 1.0, activity) + surge)
	core_packets[lane] = Vector3(-distance / radius, (y - hub.y) / radius, gain)
	pass


func gate_color(gate: Dictionary) -> Color:
	match int(gate["state"]):
		GateState.FAILED:
			return Colors.error
		GateState.MEASURED:
			return Colors.success
		GateState.RUNNING:
			return tool_tint
	match int(gate["kind"]):
		GateKind.PHASE:
			return circuit_tint.lerp(tool_tint, 0.72)
		GateKind.ROTATION:
			return phase_tint
	return circuit_tint


func draw_gate(gate: Dictionary, pos: Vector2, opacity: float, distance: float = 0.0, lift: float = 1.0) -> void:
	if opacity <= 0.0:
		return
	var state := int(gate["state"])
	var kind := int(gate["kind"])
	var tool := kind == GateKind.TOOL
	var arrival := smoothstep(0.0, GATE_TRAVEL_SECONDS, float(gate["age"])) if tool else smoothstep(0.0, 0.42, lift)
	var color := gate_color(gate)
	var age := float(gate["event_age"])
	var alpha := opacity * arrival
	var spin := elapsed * (1.9 if state == GateState.RUNNING else 0.72) + float(gate["spin"])
	var compact := compact_tools()
	var radius := (16.0 if compact else 25.0) * lerpf(0.68, 1.0, arrival) if tool else 13.0 * lerpf(0.78, 1.0, smoothstep(0.0, 0.8, lift))
	var label := String(gate["label"]) if tool else gate_label(kind)
	if tool and compact:
		label = label.left(2)
	if tool:
		radius = maxf(radius, Fonts.semibold().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.label_small).x * 0.5 + 5.0)
		if age < MEASURE_SECONDS:
			draw_measurement_flash(pos, age, Color(color, opacity))
	var signal_value := clampf(distance, -256.0, 512.0)
	if tool:
		signal_value = 0.55 + 0.32 * sin(spin * 2.0) if state == GateState.RUNNING else exp(-age * 4.0)
		signal_value = maxf(signal_value, float(gate.get("relay", 0.0)))
	gate_layer.add_gate(pos, label, color, alpha, -radius if tool else radius, spin, signal_value, kind, lift)
	pass


func draw_measurement_flash(pos: Vector2, age: float, color: Color) -> void:
	var progress := clampf(age / MEASURE_SECONDS, 0.0, 1.0)
	var radius := 18.0 + progress * 58.0
	draw_arc(pos, radius, 0.0, TAU, 48, VisualColor.stroke(color, color.a * (1.0 - progress) * 0.64), 1.5, true)
	for index in range(8):
		var direction := Vector2.from_angle(index * TAU / 8.0)
		draw_line(pos + direction * 24.0, pos + direction * radius, VisualColor.stroke(color, color.a * (1.0 - progress) * 0.56), 1.0, true)
	pass


func measurement_point() -> Vector2:
	return Vector2(size.x - (94.0 if size.x >= 500.0 else 42.0), size.y * CENTER.y)


## A single pulse leaves the iris. The shader ends its path at the socket
## electrode, where two counter-rotating arcs take over the transfer.
func draw_collapse(center_y: float) -> void:
	var merge_x := size.x - RIGHT_INSET
	var feeder_alpha := smoothstep(-0.56, 0.15, finale.age) * (1.0 - finale.release) * 0.39
	if feeder_alpha > 0.02 and merge_x > size.x * CENTER.x and wires.size() > 1:
		var top := settled_y(wires.front(), center_y)
		var bottom := settled_y(wires.back(), center_y)
		draw_line(Vector2(merge_x, top), Vector2(merge_x, bottom), VisualColor.stroke(circuit_tint, feeder_alpha), 1.25, true)
	measurement_surface.visible = finale.release > 0.0
	if not measurement_surface.visible:
		return
	measurement_material.set_shader_parameter("age", finale.contact_age)
	measurement_material.set_shader_parameter("flight", finale.release)
	measurement_material.set_shader_parameter("capture", finale.capture)
	measurement_material.set_shader_parameter("reveal", finale.reveal)
	measurement_material.set_shader_parameter("afterglow", finale.afterglow)
	measurement_material.set_shader_parameter("settle", finale.settle)
	measurement_material.set_shader_parameter("reflected", Vector2((reflected_x - measurement_point().x) / SOCKET_RADIUS, finale.reflection_gain))
	measurement_material.set_shader_parameter("result", Colors.error if ended_with_error else Colors.success)
	pass


func draw_ket(pos: Vector2, text: String, color: Color) -> void:
	draw_centered_text(pos + Vector2(0.0, 5.0), text, Fonts.medium(), Typography.label_small, color)
	pass


func append_gate(kind: int, id: String, label: String) -> Dictionary:
	gate_serial += 1
	var distribution := fmod(float(gate_serial) * 0.61803398875 + float(turn_serial) * 0.137, 1.0)
	# Store only the lane index. A reference back to the wire would form a cycle.
	var gate := {
		"kind": kind, "id": id, "label": label, "state": GateState.EVOLVING,
		"age": 0.0, "event_age": 99.0, "slot": (turn_serial - 1) % MAX_WIRES,
		"spin": distribution * TAU, "x_ratio": distribution, "operation": int(active_wire["operation"]),
		"orbit_angle": [-0.61, -0.88, 0.88, 0.61][(turn_serial - 1) % MAX_WIRES] * PI,
	}
	if kind != GateKind.TOOL:
		active_wire["operation"] += 1
		# A large chunk may skip or overwrite several operations in one frame.
		# Stagger new columns even after a pause. Never re-light an existing one.
		var starts: PackedFloat64Array = active_wire["column_starts"]
		var count := mini(MAX_GATES, int(active_wire["operation"]))
		for column in range(starts.size(), count):
			starts.append(elapsed if column == 0 else maxf(elapsed, starts[-1] + Opening.COLUMN_DELAY))
	var gates: Array = active_wire["gates"]
	if gates.size() >= MAX_GATES:
		var oldest := 0
		while oldest < gates.size() and int(gates[oldest]["state"]) == GateState.RUNNING:
			oldest += 1
		if oldest == gates.size():
			if kind != GateKind.TOOL:
				return {}
			oldest = 0
		var removed: Dictionary = gates.pop_at(oldest)
		if int(removed["kind"]) == GateKind.TOOL:
			tool_gates.erase(String(removed["id"]))
	gates.append(gate)
	return gate


func ensure_wire() -> void:
	if active_wire.is_empty():
		on_turn_start(0)
	pass


static func gate_label(kind: int) -> String:
	match kind:
		GateKind.HADAMARD:
			return "H"
		GateKind.PHASE:
			return "S"
		GateKind.ROTATION:
			return "Ry"
	return "U"
