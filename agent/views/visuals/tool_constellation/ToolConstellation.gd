class_name ToolConstellation
extends VisualEffect

## Event-driven star map of the agent core, invoked tools, and their execution history.
## Inner orbit holds live calls; settled tools drift outward into a persistent history.

const StarWhalePass := preload("StarWhale.gd")

## Inverse camera distance in units of the outer orbital radius.
const PERSPECTIVE := 0.31
const BELT_RADII := Vector4(0.50, 0.72, 0.86, 1.0)
const GRAIN_COUNT := 7800
const MAX_NODES := 14
const LABELED_HISTORY_COUNT := 6
const BASE_VIEWPORT_SHORT_SIDE := 900.0
const MIN_DISPLAY_SCALE := 1.0
const MAX_DISPLAY_SCALE := 1.3
const CURVE_STEPS := 48
const CONTACT := 0.43
const GOLDEN_ANGLE := 2.399963
const MIN_TOOL_PLAY_SECONDS := 1.35
const RESULT_HOLD_SECONDS := 0.7
const COMPLETE_SECONDS := 2.8
const RING_EXPAND_SECONDS := 3.6
const RING_LAYER_COUNT := 4
const ERROR_PULSE_SECONDS := 0.55

enum ExecutionState { RUNNING, SUCCESS, FAILED }
enum ToolFamily { GENERIC, READ, WRITE, SEARCH, SHELL, WEB, IMAGE, AUDIO }


class QueuedToolCall extends RefCounted:
	var id: String
	var name: String

	func _init(call_id: String, tool_name: String) -> void:
		id = call_id
		name = tool_name
		pass


class ConstellationNode extends RefCounted:
	var id: String
	var name: String
	var sequence: int
	var family: ToolFamily
	var state: ExecutionState = ExecutionState.RUNNING
	var growth: float = 0.0
	var settle: float = 0.0
	var orbit: float = 0.0
	var label_side := Vector2.ZERO

	func _init(call_id: String, tool_name: String, spawn_sequence: int) -> void:
		id = call_id
		name = tool_name
		sequence = spawn_sequence
		family = ToolConstellation.tool_family(tool_name) as ToolFamily
		pass


var nodes: Array[ConstellationNode] = []
var active_calls: Dictionary[String, int] = {}
var pending_calls: Array[QueuedToolCall] = []
var pending_results: Dictionary[String, AgentToolResult] = {}
var playing_call: QueuedToolCall
var playing_seconds: float = 0.0
var result_hold_seconds: float = 0.0
var spawn_sequence: int = 0
var elapsed: float = 0.0
var core_pulse: float = 0.0
var absorb_flash: float = 0.0
var completion: float = 0.0
var completing: bool = false
var ended_with_error: bool = false
## Remaining seconds of the red error pulse.
var error_pulse: float = 0.0
## 0 = rings collapsed at the core, 1 = fully expanded field.
var field_spread: float = 0.0
var core: ColorRect
var core_material := ShaderMaterial.new()
var halo := GradientTexture2D.new()
var limb := GradientTexture2D.new()
var plasma: Color
var ice: Color
var gold: Color
var burst: ColorRect
var burst_material := ShaderMaterial.new()
var nebula: ColorRect
var nebula_material := ShaderMaterial.new()
var whale: StarWhalePass
var dust: MultiMeshInstance2D
var dust_material := ShaderMaterial.new()
var generation := 0
var closing_spread := 1.0
var arrival := 0.0
var dust_time := 0.0
## Screen offset of the camera in the central plane. Perspective scales it with depth.
var camera_pan := Vector2.ZERO


func on_agent_start(_session_id: int) -> void:
	generation += 1
	elapsed = 0.0
	dust_time = 0.0
	arrival = 0.0
	camera_pan = Vector2.ZERO
	closing_spread = 1.0
	absorb_flash = 0.0
	completing = false
	completion = 0.0
	ended_with_error = false
	error_pulse = 0.0
	spawn_sequence = 0
	playing_call = null
	playing_seconds = 0.0
	result_hold_seconds = 0.0
	nodes.clear()
	active_calls.clear()
	pending_calls.clear()
	pending_results.clear()
	field_spread = 0.0
	core_pulse = 1.0
	queue_redraw()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var ending_generation := generation
	# Drain the independent tool timeline so fast real executions remain readable.
	ended_with_error = StringUtils.is_not_blank(error_message)
	if ended_with_error:
		error_pulse = ERROR_PULSE_SECONDS
	var fallback_result := AgentToolResult.ok("completed") if not ended_with_error else AgentToolResult.error(error_message)
	if playing_call != null:
		var playing_id := playing_call.id
		if not pending_results.has(playing_id):
			pending_results[playing_id] = fallback_result
	for pending_call: QueuedToolCall in pending_calls:
		var pending_id := pending_call.id
		if not pending_results.has(pending_id):
			pending_results[pending_id] = fallback_result
	core_pulse = 1.0
	queue_redraw()
	if not is_inside_tree():
		return
	while not pending_calls.is_empty() or playing_call != null or result_hold_seconds > 0.0:
		await get_tree().process_frame
		if generation != ending_generation or not is_inside_tree():
			return
	closing_spread = field_spread
	completing = true
	completion = 0.0
	while completion < 1.0:
		await get_tree().process_frame
		if generation != ending_generation or not is_inside_tree():
			return
	pass


func on_turn_start(_session_id: int) -> void:
	core_pulse = 1.0
	queue_redraw()
	pass


func on_turn_end(_session_id: int) -> void:
	core_pulse = maxf(core_pulse, 0.45)
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	core_pulse = 1.0
	pass


func on_message_update(_session_id: int, _chunk: String, _stream_kind: String) -> void:
	core_pulse = 1.0
	queue_redraw()
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	pending_calls.append(QueuedToolCall.new(tool_call_id, tool_name))
	start_next_queued_call()
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	pending_results[tool_call_id] = result
	pass


func _process(delta: float) -> void:
	advance_animation(delta)
	pass


## Both normal playback and single-frame preview use the same animation clock.
func advance_animation(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	arrival = move_toward(arrival, 1.0, delta * 1.8)
	core_pulse = move_toward(core_pulse, 0.0, delta * 1.8)
	absorb_flash = move_toward(absorb_flash, 0.0, delta * 2.4)
	error_pulse = move_toward(error_pulse, 0.0, delta)
	if completing:
		completion = minf(completion + delta / COMPLETE_SECONDS, 1.0)
		field_spread = closing_spread * (1.0 - completion)
	else:
		field_spread = move_toward(field_spread, 1.0, delta / RING_EXPAND_SECONDS)
	advance_tool_queue(delta)
	dust_time += delta * (1.0 + 4.5 * launch_kick())
	for node: ConstellationNode in nodes:
		node.growth = move_toward(node.growth, 1.0, delta * 3.2)
		if node.state != ExecutionState.RUNNING:
			var previous_settle := node.settle
			node.settle = move_toward(previous_settle, 1.0, delta * 1.6)
			if node.state == ExecutionState.SUCCESS and previous_settle < 0.98 and node.settle >= 0.98:
				absorb_flash = 1.0
		var target_orbit := target_orbit_for(node)
		node.orbit = move_toward(node.orbit, target_orbit, delta * 1.7)
	queue_redraw()
	pass


func advance_tool_queue(delta: float) -> void:
	if result_hold_seconds > 0.0:
		result_hold_seconds = maxf(0.0, result_hold_seconds - delta)
		if result_hold_seconds <= 0.0:
			playing_call = null
			start_next_queued_call()
		return
	if playing_call == null:
		start_next_queued_call()
		return
	playing_seconds += delta
	var tool_call_id := playing_call.id
	if playing_seconds < MIN_TOOL_PLAY_SECONDS or not pending_results.has(tool_call_id):
		return
	complete_playing_call(pending_results[tool_call_id])
	pass


func start_next_queued_call() -> void:
	if playing_call != null or result_hold_seconds > 0.0 or pending_calls.is_empty():
		return
	playing_call = pending_calls.pop_front()
	playing_seconds = 0.0
	var tool_call_id := playing_call.id
	var tool_name := playing_call.name
	var node := ConstellationNode.new(tool_call_id, tool_name, spawn_sequence)
	spawn_sequence += 1
	var slot_index := nodes.size()
	if nodes.size() >= MAX_NODES:
		# Replace in place so orbital slots keep their screen positions.
		slot_index = oldest_settled_node_index()
		nodes[slot_index] = node
	else:
		nodes.append(node)
	active_calls[tool_call_id] = slot_index
	core_pulse = 1.0
	queue_redraw()
	pass


func complete_playing_call(result: AgentToolResult) -> void:
	var tool_call_id := playing_call.id
	if active_calls.has(tool_call_id):
		var index: int = active_calls[tool_call_id]
		if index >= 0 and index < nodes.size():
			nodes[index].state = ExecutionState.FAILED if result.is_error else ExecutionState.SUCCESS
			nodes[index].settle = 0.0
			if result.is_error:
				error_pulse = ERROR_PULSE_SECONDS
	active_calls.erase(tool_call_id)
	pending_results.erase(tool_call_id)
	result_hold_seconds = RESULT_HOLD_SECONDS
	core_pulse = 1.0
	queue_redraw()
	pass



func _ready() -> void:
	super()
	setup_nebula()
	setup_dust()
	whale = StarWhalePass.new()
	whale.show_behind_parent = true
	add_child(whale)
	core = ColorRect.new()
	core.mouse_filter = Control.MOUSE_FILTER_IGNORE
	core_material.shader = preload("StellarCore.gdshader")
	core.material = core_material
	add_child(core)
	burst = ColorRect.new()
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst_material.shader = preload("Starburst.gdshader")
	burst.material = burst_material
	add_child(burst)
	setup_radial_gradient(halo, [0.0, 0.08, 0.23, 0.55, 1.0], [1.0, 0.75, 0.33, 0.085, 0.0])
	setup_radial_gradient(limb, [0.0, 0.41, 0.74, 0.9, 0.97, 1.0], [0.0, 0.11, 0.24, 0.8, 0.22, 0.0])
	pass


static func setup_radial_gradient(texture: GradientTexture2D, stops: PackedFloat32Array, opacity: PackedFloat32Array) -> void:
	var colors := PackedColorArray()
	for alpha in opacity:
		colors.append(Color(Color.WHITE, alpha))
	var gradient := Gradient.new()
	gradient.offsets = stops
	gradient.colors = colors
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 256
	texture.height = 256
	pass


## Tileable noise is a single 16 KiB base level shared by all octaves.
func setup_nebula() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 57039
	var data := PackedByteArray()
	data.resize(128 * 128)
	for i in data.size():
		data[i] = rng.randi() & 255
	var texture := Image.create_from_data(128, 128, false, Image.FORMAT_R8, data)
	texture.generate_mipmaps()
	nebula_material.shader = preload("TidalNebula.gdshader")
	nebula_material.set_shader_parameter("grain", ImageTexture.create_from_image(texture))
	nebula = ColorRect.new()
	nebula.show_behind_parent = true
	nebula.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nebula.material = nebula_material
	add_child(nebula)
	pass


func sync_nebula(center: Vector2, fade: float) -> void:
	nebula.size = size
	nebula.modulate.a = fade
	nebula_material.set_shader_parameter("source", center / size)
	nebula_material.set_shader_parameter("scale_xy", size / (orbit_axes() * Vector2(1.12, 1.78)))
	nebula_material.set_shader_parameter("drift", camera_pan / size * 0.032)
	nebula_material.set_shader_parameter("clock", elapsed)
	nebula_material.set_shader_parameter("pulse", launch_kick())
	nebula_material.set_shader_parameter("flare", maxf(absorb_flash, smoothstep(0.32, 0.64, completion)))
	var wave := -1.0
	if playing_call != null:
		wave = minf(playing_seconds / 0.76, 1.5)
	nebula_material.set_shader_parameter("wave", wave)
	nebula_material.set_shader_parameter("spread", field_spread)
	nebula_material.set_shader_parameter("azure", plasma)
	nebula_material.set_shader_parameter("ice", ice)
	nebula_material.set_shader_parameter("ember", gold)
	nebula_material.set_shader_parameter("daylight", not ThemeColor.is_dark_theme())
	pass


## One GPU batch for all four belts. The shader moves each grain in local space.
func setup_dust() -> void:
	dust = MultiMeshInstance2D.new()
	dust.show_behind_parent = true
	dust_material.shader = preload("OrbitalDust.gdshader")
	dust_material.set_shader_parameter("perspective", PERSPECTIVE)
	dust_material.set_shader_parameter("radii", BELT_RADII)
	dust.material = dust_material
	var grains := MultiMesh.new()
	grains.transform_format = MultiMesh.TRANSFORM_2D
	grains.use_custom_data = true
	grains.mesh = QuadMesh.new()
	grains.instance_count = GRAIN_COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 12371
	for i in GRAIN_COUNT:
		grains.set_instance_transform_2d(i, Transform2D.IDENTITY)
		grains.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), i % RING_LAYER_COUNT))
	dust.multimesh = grains
	add_child(dust)
	pass


func sync_dust(center: Vector2, fade: float) -> void:
	dust.position = center
	var extent := orbit_axes()
	var spread := Vector4.ZERO
	var basis_x := PackedVector3Array()
	var basis_y := PackedVector3Array()
	for i in RING_LAYER_COUNT:
		var plane := orbital_plane(i - 1)
		basis_x.append(plane.x)
		basis_y.append(plane.y)
		spread[i] = layer_spread(i + 1, RING_LAYER_COUNT)
	var density := clampf(minf(extent.x, extent.y) / 230.0, 0.56, maxf(1.35, detail_scale()))
	dust.multimesh.visible_instance_count = mini(GRAIN_COUNT, int(extent.x * extent.y / 12.0))
	dust.modulate.a = fade * (0.86 if ThemeColor.is_dark_theme() else 0.67)
	dust_material.set_shader_parameter("axes", camera_scale())
	dust_material.set_shader_parameter("basis_x", basis_x)
	dust_material.set_shader_parameter("basis_y", basis_y)
	dust_material.set_shader_parameter("kick", launch_kick())
	var contact_phase := 0.0
	if playing_call != null and active_calls.has(playing_call.id):
		contact_phase = clampf((playing_seconds - CONTACT) / 0.86, 0.0, 1.0)
		dust_material.set_shader_parameter("contact_point", node_world(active_calls[playing_call.id]))
	dust_material.set_shader_parameter("contact_phase", contact_phase)
	dust_material.set_shader_parameter("spread", spread)
	dust_material.set_shader_parameter("clock", elapsed)
	dust_material.set_shader_parameter("completion", completion)
	dust_material.set_shader_parameter("orbit_time", dust_time)
	dust_material.set_shader_parameter("pan", camera_pan)
	dust_material.set_shader_parameter("density", density)
	dust_material.set_shader_parameter("cold", ice)
	dust_material.set_shader_parameter("warm", VisualColor.appearance_color(Colors.error) if ended_with_error else gold)
	pass


## Keep the flash on a separate clock from the collapsing orbits. Short calls
## can end before the field has finished opening.
func sync_burst(center: Vector2) -> void:
	var opening := elapsed / 1.24
	var closing := (completion - 0.62) / 0.38
	var phase := closing if closing > 0.0 else opening
	burst.visible = phase > 0.0 and phase < 1.0
	if not burst.visible:
		return
	var extent := orbit_axes() * 1.13
	burst.size = extent * 2.0
	burst.position = center - extent
	var tint := ice
	if closing > 0.0:
		tint = VisualColor.appearance_color(Colors.error) if ended_with_error else gold
	burst_material.set_shader_parameter("stretch", extent / minf(extent.x, extent.y))
	burst_material.set_shader_parameter("phase", phase)
	burst_material.set_shader_parameter("intensity", smoothstep(0.0, 0.12, phase) * 1.35)
	burst_material.set_shader_parameter("tint", tint)
	burst_material.set_shader_parameter("pearl", Color.WHITE if ThemeColor.is_dark_theme() else plasma)
	pass


func _draw() -> void:
	core.visible = size.x >= 120.0 and size.y >= 120.0
	nebula.visible = core.visible
	dust.visible = core.visible
	if not core.visible:
		whale.hide()
		burst.hide()
		return
	camera_pan = camera_offset()
	var center := field_center()
	var dark := ThemeColor.is_dark_theme()
	var base := ThemeColor.accent_theme_color()
	plasma = VisualColor.appearance_color(Color("489aff").lerp(base, 0.37))
	ice = VisualColor.appearance_color(Color("95faff").lerp(base, 0.18))
	gold = VisualColor.appearance_color(Color("ffcf83")) if dark else VisualColor.ink_color(Color("ea891b"), 0.0, 1.1, 0.61)
	var fade := smoothstep(0.0, 0.6, arrival) * (1.0 - smoothstep(0.72, 1.0, completion))
	var impact := maxf(absorb_flash, core_pulse * 0.5)
	var radius := star_radius() * (1.0 + launch_kick() * 0.135 + 0.022 * sin(elapsed * 1.8) + impact * 0.055)
	radius *= lerpf(0.22, 1.0, 1.0 - pow(1.0 - arrival, 3.0)) * (1.0 - smoothstep(0.53, 0.78, completion))
	var error := maxf(error_pulse / ERROR_PULSE_SECONDS, completion if ended_with_error else 0.0)
	var tint := plasma.lerp(gold, smoothstep(0.24, 0.65, completion)).lerp(Colors.error, error)
	var target := Vector2.ZERO
	if playing_call != null and active_calls.has(playing_call.id):
		var slot := active_calls[playing_call.id]
		var point := node_world(slot)
		var surface_t := radius / maxf(project(point, camera_scale()).length(), 1.0)
		target = project(flight_point(point, surface_t), camera_scale()).normalized() * lerpf(0.72, 1.0, nodes[slot].growth)
	core_material.set_shader_parameter("target", target)
	core_material.set_shader_parameter("highlight", gold)
	core.size = Vector2.ONE * radius * 6.0
	core.position = center - core.size * 0.5
	core.modulate.a = fade
	core_material.set_shader_parameter("clock", elapsed)
	core_material.set_shader_parameter("energy", impact)
	core_material.set_shader_parameter("launch", launch_kick())
	core_material.set_shader_parameter("daylight", not dark)
	core_material.set_shader_parameter("plasma", tint)
	core_material.set_shader_parameter("hot", ice.lerp(gold, error))
	core_material.set_shader_parameter("shadow", Color("071531") if dark else Color("eaf8ff"))
	draw_halo(center, radius * 5.5, tint, (0.48 if dark else 0.16) * fade)
	sync_nebula(center, fade)
	sync_dust(center, fade)
	draw_swimmer(center, fade)
	draw_sky(center, fade)
	draw_orbits(center, fade)
	draw_echo(center, radius, tint, fade)
	draw_tools(center, fade)
	sync_burst(center)
	pass


## Emerge on a spiral. On completion the swimmer banks inward along the same
## orbit, so very short requests can reverse course without teleporting.
static func whale_position(time: float, end_phase: float) -> Vector3:
	var birth := smoothstep(0.12, 2.05, time)
	var dive := smoothstep(0.04, 0.72, end_phase)
	var a := 2.74 - time * 0.328 + 0.92 * (1.0 - birth) - 1.18 * dive
	var point := Vector3(0.655 * cos(a), 0.363 * sin(a) - 0.035 * cos(a), 0.77 * sin(a))
	return point * birth * (1.0 - dive)


func draw_swimmer(center: Vector2, fade: float) -> void:
	var point := whale_position(elapsed, completion)
	var lens := camera_scale()
	var pos := center + project(point, lens)
	var next := whale_position(elapsed + 0.025, completion + 0.025 / COMPLETE_SECONDS)
	var previous := whale_position(elapsed - 0.025, completion - 0.025 / COMPLETE_SECONDS)
	var velocity := next - previous
	var heading := Vector3(velocity.x, -velocity.y, velocity.z)
	var extent := orbit_axes()
	var presence := smoothstep(0.32, 1.76, elapsed) * (1.0 - smoothstep(0.24, 0.70, completion))
	var span := minf(extent.x, extent.y * 1.71) * 0.59 / (1.0 - point.z * PERSPECTIVE)
	span *= lerpf(0.30, 1.0, presence)
	var opacity := fade * (0.82 + point.z * 0.19)
	for i in nodes.size():
		var distance := pos.distance_to(node_position(i, nodes.size(), center))
		var clearance := span * (0.46 if nodes[i].state == ExecutionState.RUNNING else 0.32)
		opacity = minf(opacity, lerpf(0.36, 1.0, smoothstep(clearance * 0.23, clearance, distance)))
	var track := PackedVector2Array()
	for i in 45:
		var delay := i * 0.068
		var past := whale_position(elapsed - delay, completion - delay / COMPLETE_SECONDS)
		track.append(center + project(past, lens) - pos)
	whale.swim(pos, heading, span, elapsed, launch_kick(), opacity, presence, track)
	pass


func draw_tools(center: Vector2, fade: float) -> void:
	var positions := PackedVector2Array()
	var order: Array[int] = []
	var depths := PackedFloat32Array()
	var lens := camera_scale()
	for i in nodes.size():
		var point := node_world(i)
		positions.append(center + project(point, lens))
		depths.append(point.z)
		order.append(i)
		draw_link(nodes[i], center, point, fade)
		if nodes[i].state == ExecutionState.RUNNING:
			draw_impact(center, point, gold, (playing_seconds - CONTACT) / 0.68, fade)
		elif nodes[i].settle < 1.0:
			draw_impact(center, point, state_color(nodes[i]), nodes[i].settle, fade * 0.76)
	order.sort_custom(func(a: int, b: int) -> bool: return depths[a] < depths[b])
	for i in order:
		draw_beacon(nodes[i], positions[i], depths[i], fade)
	draw_labels(center, positions, fade)
	pass


## Returning energy sends a decelerating light front across the orbital plane.
func draw_echo(center: Vector2, radius: float, tint: Color, fade: float) -> void:
	var power := maxf(absorb_flash, 1.0 - arrival)
	if completing and completion >= 0.74:
		power = 1.0 - smoothstep(0.74, 1.0, completion)
	if power <= 0.01:
		return
	var wave := lerpf(radius / orbit_axes().x, 0.64, 1.0 - power * power)
	var points := PackedVector2Array()
	var plane := orbital_plane(0.0)
	var lens := camera_scale()
	for i in 97:
		points.append(center + project(orbital_point(i * TAU / 96.0, plane, wave), lens))
	draw_polyline(points, Color(tint, 0.32 * power * fade), 1.2, true)
	draw_polyline(points, Color(tint, 0.065 * power * fade), 5.0, true)
	pass


func draw_halo(pos: Vector2, radius: float, color: Color, opacity: float) -> void:
	draw_texture_rect(halo, Rect2(pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, Color(color, opacity if ThemeColor.is_dark_theme() else opacity * 0.5))
	pass


func draw_sky(center: Vector2, fade: float) -> void:
	for i in mini(190, int(size.x * size.y / 4200.0)):
		var seed_angle := i * GOLDEN_ANGLE
		var depth := fposmod(0.754878 * i, 1.0)
		var pos := Vector2(fposmod(i * 0.56984 + 0.15, 1.0), depth) * size
		pos += Vector2.from_angle(seed_angle + elapsed * (0.035 + 0.07 * depth)) * (2.0 + 11.0 * depth)
		pos += (pos - center) * (0.036 * depth * launch_kick()) + camera_pan * depth * 0.55
		var intensity := 0.5 + 0.45 * sin(elapsed * (0.6 + depth) + seed_angle)
		var color := gold if i % 7 == 0 else ice
		var alpha := fade * intensity * smoothstep(0.0, 0.25, pos.distance_to(center) / size.y) * whale.background_visibility(pos)
		draw_circle(pos, 0.45 + 0.75 * intensity, VisualColor.stroke(color, alpha * 0.62), true, -1, true)
		if i % 11 == 0:
			draw_spark(pos, color, 3.0 + 3.0 * intensity, alpha)
	pass


func draw_spark(pos: Vector2, color: Color, reach: float, alpha: float) -> void:
	draw_halo(pos, reach * 3.5, color, 0.44 * alpha)
	var points := PackedVector2Array()
	for i in 8:
		points.append(pos + Vector2.from_angle(i * PI / 4.0) * reach * (1.0 if i % 2 == 0 else 0.17))
	draw_colored_polygon(points, Color(color, alpha))
	pass


func field_center() -> Vector2:
	return field_half() - Vector2.DOWN * orbit_axes().y * 0.23 + camera_pan


func field_half() -> Vector2:
	return size * 0.5


func display_scale() -> float:
	return minf(detail_scale(), MAX_DISPLAY_SCALE)


## At native 4K the rings still need fine margins, but their beacons and trails
## should subtend the same angle as at 1080p.
func detail_scale() -> float:
	return clampf(minf(size.x, size.y) / BASE_VIEWPORT_SHORT_SIDE, MIN_DISPLAY_SCALE, 2.4)


func orbit_axes() -> Vector2:
	var half := field_half()
	var margin := minf(48.0 * display_scale(), minf(half.x, half.y) * 0.26)
	var axes := half - (Vector2.ONE * margin).max(half * Vector2(0.055, 0.095))
	return Vector2(minf(axes.x, axes.y * 2.25), minf(axes.y, axes.x * 1.45))


func star_radius() -> float:
	var axes := orbit_axes()
	return minf(axes.x, axes.y) * 0.255


func orbit_radius(orbit: float) -> float:
	return orbit_axes().x * orbit_fraction(orbit)


static func orbit_fraction(orbit: float) -> float:
	var lower := clampi(floori(orbit) + 1, 0, RING_LAYER_COUNT - 2)
	return lerpf(BELT_RADII[lower], BELT_RADII[lower + 1], clampf(orbit + 1.0 - lower, 0.0, 1.0))


## Each belt has its own orbital plane. Positive Z points toward the camera.
## The same two basis vectors also drive the GPU particle projection.
func orbital_plane(orbit: float) -> Basis:
	var roll := -0.095 + 0.068 * sin(elapsed * 0.24) + (orbit - 1.0) * 0.028
	var pitch := 1.01 + 0.04 * sin(elapsed * 0.19 + orbit * 0.3)
	if orbit < 0.0:
		roll = 0.34 * cos(elapsed * 0.16)
		pitch = 1.21 + 0.16 * sin(elapsed * 0.33)
	return Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)


func orbital_point(angle: float, plane: Basis, radius: float) -> Vector3:
	return (plane.x * cos(angle) + plane.y * sin(angle)) * radius


func camera_scale() -> Vector2:
	return orbit_axes() * Vector2(0.93, 1.61) * (1.0 + 0.044 * launch_kick())


func launch_kick() -> float:
	if playing_call == null:
		return 0.0
	return smoothstep(0.10, 0.32, playing_seconds) * (1.0 - smoothstep(0.32, 0.86, playing_seconds))


func camera_offset() -> Vector2:
	var motion := Vector2(sin(elapsed * 0.22) * 0.012, sin(elapsed * 0.31) * 0.015)
	if playing_call != null and active_calls.has(playing_call.id):
		var point := node_world(active_calls[playing_call.id])
		motion -= Vector2(point.x, point.y * 1.6) * 0.082 * launch_kick()
	# Intersect the allowed camera translations for every visible beacon. Solve
	# in the central plane because each projected point has a different magnification.
	var axes := orbit_axes()
	var lens := camera_scale()
	var offset := axes * motion
	var half := field_half()
	for i in nodes.size():
		var p := node_world(i)
		var inverse_zoom := 1.0 - p.z * PERSPECTIVE
		var padding := beacon_radius(nodes[i], p.z) * 1.4 + 2.0
		var limit := (half - Vector2.ONE * padding) * inverse_zoom
		var origin := Vector2.DOWN * axes.y * 0.23 * inverse_zoom - Vector2(p.x, p.y) * lens
		offset = offset.clamp(origin - limit, origin + limit)
	return offset


func project(point: Vector3, scale_xy: Vector2) -> Vector2:
	var lens := 1.0 / (1.0 - point.z * PERSPECTIVE)
	return Vector2(point.x, point.y) * scale_xy * lens + camera_pan * (lens - 1.0)


func node_world(index: int) -> Vector3:
	var orbit := nodes[index].orbit if index < nodes.size() else 0.0
	var layer := clampi(roundi(orbit) + 2, 2, RING_LAYER_COUNT)
	var spread := layer_spread(layer, RING_LAYER_COUNT) if completing else 1.0
	# Five and fourteen are coprime. Retiring a node leaves all other slots undisturbed.
	var angle := (index * 5.0 - 1.0) * TAU / MAX_NODES + elapsed * 0.083
	return orbital_point(angle, orbital_plane(orbit), orbit_fraction(orbit) * spread)


func node_position(index: int, _count: int, center: Vector2) -> Vector2:
	return center + project(node_world(index), camera_scale())


func draw_orbits(center: Vector2, fade: float) -> void:
	var lens := camera_scale()
	for layer in range(1, RING_LAYER_COUNT + 1):
		var spread := layer_spread(layer, RING_LAYER_COUNT)
		if spread < 0.01:
			continue
		var plane := orbital_plane(layer - 2)
		var radius := spread * BELT_RADII[layer - 1]
		var color := ice if layer % 2 == 0 else plasma
		var alpha := fade * spread * (1.0 if ThemeColor.is_dark_theme() else 0.64)
		var line := PackedVector2Array()
		var shades := PackedColorArray()
		for i in 161:
			var point := orbital_point(TAU * i / 160.0, plane, radius)
			var depth := smoothstep(-0.84, 0.84, point.z)
			line.append(center + project(point, lens))
			shades.append(VisualColor.stroke(color, lerpf(0.085, 0.42, depth) * alpha * whale.background_visibility(line[-1])))
		draw_polyline_colors(line, shades, 1.1, true)
		var head := elapsed * (0.12 + 0.037 * layer) + layer * GOLDEN_ANGLE
		line.clear()
		shades.clear()
		for i in 38:
			var point := orbital_point(head - i * 0.021, plane, radius)
			line.append(center + project(point, lens))
			shades.append(Color(color, 0.83 * alpha * (1.0 - i / 37.0) * whale.background_visibility(line[-1])))
		draw_polyline_colors(line, shades, 1.55, true)
		draw_spark(line[0], gold if layer % 2 else ice, 6.0 + 3.0 * sin(head), alpha * whale.background_visibility(line[0]))
		if layer == 4:
			for i in 96:
				var tick := orbital_point(i * TAU / 96, plane, radius)
				var start := center + project(tick * 1.025, lens)
				var end := center + project(tick * (1.054 if i % 8 == 0 else 1.035), lens)
				draw_line(start, end, VisualColor.stroke(color, (0.25 + 0.17 * tick.z) * alpha), 1.0, true)
	pass


func state_color(node: ConstellationNode) -> Color:
	match node.state:
		ExecutionState.FAILED:
			return VisualColor.appearance_color(Colors.error)
		ExecutionState.RUNNING:
			return gold
	return ice.lerp(plasma, node.family / 10.0)


## A ballistic arc in camera space. Near-side calls rise towards the viewer,
## distant calls bend sideways so their approach still clears the stellar limb.
static func flight_point(destination: Vector3, t: float) -> Vector3:
	var bend := Vector3(destination.y, -destination.x, 0.48)
	return destination * t + bend * (0.63 * t * (1.0 - t))


func draw_link(node: ConstellationNode, center: Vector2, destination: Vector3, fade: float) -> void:
	var lens := camera_scale()
	if project(destination, lens).length() < star_radius() * 0.75:
		return
	var color := state_color(node)
	var running := node.state == ExecutionState.RUNNING
	var launch := smoothstep(0.10, CONTACT, playing_seconds) if running else 1.0
	if launch < 0.005:
		return
	var points := PackedVector2Array()
	var alpha := fade * (1.0 - node.settle * 0.81)
	for i in range(CURVE_STEPS + 1):
		var t := i * launch / CURVE_STEPS
		points.append(center + project(flight_point(destination, t), lens))
	draw_polyline(points, VisualColor.stroke(color, 0.64 * alpha), 1.15, true)
	if not running and node.settle >= 1.0:
		return
	var charge := launch_kick() if running else 1.0 - node.settle
	var head := 1.0 - node.settle
	if running:
		head = launch if playing_seconds < CONTACT else fposmod(playing_seconds - CONTACT, 0.88) / 0.88
	draw_polyline(points, Color(color, 0.08 * alpha), 5.0, true)
	draw_filaments(center, destination, lens, launch, charge, color, alpha)
	draw_comet(center, destination, lens, head, running, color, fade)
	pass


## Two strands wind around the path. Their distance and brightness taper at both ends.
func draw_filaments(center: Vector2, destination: Vector3, lens: Vector2, launch: float, power: float, color: Color, fade: float) -> void:
	var axis := destination.normalized()
	var side := axis.cross(Vector3.BACK).normalized()
	var up := side.cross(axis)
	for strand in 2:
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 49:
			var t := i * launch / 48.0
			var phase := t * TAU * 1.6 - elapsed * 7.0 + PI * strand
			var radius := sin(t * PI) * (0.012 + 0.036 * power)
			var twist := side * cos(phase) + up * sin(phase)
			var pos := flight_point(destination, t) + twist * radius
			points.append(center + project(pos, lens))
			var brightness := (0.19 + power * 0.6) * (0.73 + 0.27 * twist.z)
			colors.append(Color(color, brightness * fade))
		draw_polyline_colors(points, colors, 1.2, true)
		draw_polyline(points, Color(color, 0.086 * power * fade), 5.0, true)
	# Sparks shed from the two strands fan out behind the advancing head.
	if power > 0.01:
		for i in 64:
			var t := (i + 0.5) / 64.0
			var lag := launch - t
			if lag <= 0.0:
				break
			var a := i * GOLDEN_ANGLE + 6.0 * elapsed
			var direction := side * cos(a) + up * sin(a)
			var spread := (0.018 + 0.086 * lag) * sin(PI * t) * (0.55 + 0.44 * sin(i * 4.9))
			var offset := direction * spread
			var tip := center + project(flight_point(destination, t) + offset, lens)
			var tail := center + project(flight_point(destination, maxf(t - 0.045 * power, 0.0)) + offset * 1.18, lens)
			var spark := fade * power * smoothstep(0.0, 0.05, lag) * (1.0 - lag)
			draw_line(tail, tip, VisualColor.stroke(color, spark * 0.72), 1.0 + 0.52 * direction.z, true)
			if i % 6 == 2:
				draw_spark(tip, color, 3.2 * detail_scale(), spark)
	pass


func draw_comet(center: Vector2, destination: Vector3, lens: Vector2, head: float, outbound: bool, color: Color, fade: float) -> void:
	var hot := color.lerp(Color.WHITE, 0.76) if ThemeColor.is_dark_theme() else color.darkened(0.23)
	var power := launch_kick() if outbound else 0.65
	var tip := flight_point(destination, head)
	var size_factor := detail_scale() / (1.0 - tip.z * PERSPECTIVE)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 33:
		var age := i / 32.0
		var t := head + (-1.0 if outbound else 1.0) * age * 0.44
		if t < 0.0 or t > 1.0:
			break
		var pos := center + project(flight_point(destination, t), lens)
		points.append(pos)
		colors.append(Color(hot.lerp(color, age), fade * pow(1.0 - age, 2.0)))
	if points.size() < 2:
		return
	var span := (5.0 + 9.0 * power) * size_factor
	draw_polyline(points, Color(color, 0.07 * fade), span * 1.2, true)
	draw_polyline_colors(points, colors, span * 0.37, true)
	draw_halo(points[0], span * 4.5, color, fade)
	if power > 0.0:
		var flare := Vector2(span * 5.2, span * 0.42)
		draw_texture_rect(halo, Rect2(points[0] - flare, flare * 2.0), false, Color(hot, fade * power))
	draw_spark(points[0], hot, span, fade)
	pass


## Project both endpoints of each spark in the expanding shell to preserve foreshortening.
func draw_impact(center: Vector2, destination: Vector3, color: Color, phase: float, fade: float) -> void:
	if phase <= 0.0 or phase >= 1.0:
		return
	var lens := camera_scale()
	var pos := center + project(destination, lens)
	var power := (1.0 - phase) * (1.0 - phase) * fade
	var radius := 1.0 - pow(1.0 - phase, 3.0)
	var reach := minf(star_radius() * 2.8, 192.0 * detail_scale())
	var flash := Vector2(reach, reach * 0.075)
	draw_texture_rect(halo, Rect2(pos - flash, 2.0 * flash), false, Color(color, power))
	draw_halo(pos, reach, color, power)
	var plane := orbital_plane(-1.0)
	var ring := PackedVector2Array()
	for i in 65:
		var offset := orbital_point(i * TAU / 64.0, plane, 0.28 * radius)
		ring.append(center + project(destination + offset, lens))
	draw_polyline(ring, Color(color, 0.82 * power), 1.5, true)
	draw_polyline(ring, Color(color, 0.14 * power), 7.0, true)
	for i in 72:
		var z := (i + 0.5) / 36.0 - 1.0
		var xy := Vector2.from_angle(i * GOLDEN_ANGLE) * sqrt(1.0 - z * z)
		var ray := Vector3(xy.x, xy.y, z) * (0.08 + 0.25 * fposmod(i * 0.618, 1.0))
		var end := center + project(destination + ray * radius, lens)
		var start := center + project(destination + ray * maxf(0.0, radius - 0.18 * (1.0 - phase)), lens)
		var strength := power * (0.7 + z * 0.3)
		draw_line(start, end, Color(color, strength), 1.4 + z * 0.8, true)
		if i % 5 == 0:
			draw_spark(end, color, 4.0 + z * 2.0, strength)
	pass


func beacon_radius(node: ConstellationNode, depth: float) -> float:
	var radius := minf(star_radius() * 0.46, 25.0 * detail_scale())
	return radius * (1.0 - node.settle * 0.35) / (1.0 - depth * lerpf(0.40, 0.56, node.settle))


## A shaded limb on the star-facing side keeps the glyph legible through the orbit.
func draw_lit_sphere(pos: Vector2, radius: float, color: Color, alpha: float) -> void:
	var direction := pos.direction_to(field_center())
	var surface := Colors.deep_surface.lerp(color, 0.055)
	draw_circle(pos, radius, Color(surface, alpha), true, -1, true)
	var box := Rect2(pos - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
	draw_texture_rect(limb, box, false, Color(color, alpha * 0.23))
	var angle := direction.angle()
	for i in 8:
		var fraction := i / 8.0
		var span := 1.42 - 0.63 * fraction
		var strength := pow(1.0 - fraction, 2.0)
		draw_arc(pos, radius * (0.965 - 0.042 * i), angle - span, angle + span, 32, Color(color, 0.45 * strength * alpha), radius * 0.065, true)
	draw_arc(pos, radius, 0, TAU, 60, Color(color, 0.52 * alpha), 1.25, true)
	draw_arc(pos, radius, angle - 1.1, angle + 1.1, 32, Color(color, alpha), 1.85, true)
	draw_halo(pos + direction * radius * 0.93, radius * 0.96, color, 0.48 * alpha)
	var shine := pos + direction.rotated(0.38) * radius * 0.77
	var glint := color.lerp(Color.WHITE, 0.86) if ThemeColor.is_dark_theme() else color.darkened(0.28)
	draw_halo(shine, radius * 0.39, glint, 0.72 * alpha)
	draw_arc(pos, radius * 0.77, angle + 0.19, angle + 0.48, 10, Color(glint, 0.81 * alpha), maxf(1.0, radius * 0.045), true)
	pass


## A local echo identifies the type of call even while the label is fading in.
func draw_signature(node: ConstellationNode, pos: Vector2, radius: float, color: Color, alpha: float) -> void:
	var t := clampf((playing_seconds - CONTACT) / 0.88, 0.0, 1.0)
	var power := smoothstep(0.0, 0.17, t) * (1.0 - smoothstep(0.55, 1.0, t))
	if power < 0.01:
		return
	var reach := radius * (1.5 + 1.3 * smoothstep(0.0, 1.0, t))
	var ink := Color(color, 0.69 * alpha * power)
	var polar := field_center().angle_to_point(pos)
	match node.family:
		ToolFamily.SEARCH:
			for i in 4:
				var angle := polar + t * TAU * 0.6 + i * PI * 0.5
				draw_arc(pos, reach, angle, angle + 0.72, 24, ink, 1.35, true)
				draw_spark(pos + Vector2.from_angle(angle + 0.72) * reach, color, 4.5, ink.a)
		ToolFamily.WEB, ToolFamily.GENERIC:
			for arm in 3:
				var ring := PackedVector2Array()
				for i in 49:
					var p := Vector2.from_angle(TAU * i / 48.0) * Vector2(reach, reach * 0.42)
					ring.append(pos + p.rotated(t * 1.65 + arm * PI / 3.0))
				draw_polyline(ring, Color(color, ink.a * 0.64), 1.0, true)
				draw_spark(ring[(int(t * 48) + 16 * arm) % 48], color, 6.0, ink.a)
		ToolFamily.AUDIO, ToolFamily.SHELL:
			for i in 48:
				var direction := Vector2.from_angle(i * TAU / 48.0)
				var height := 0.08 + 0.45 * pow(0.5 + 0.5 * sin(i * 1.8 - t * 19.0), 2.0)
				var start := pos + direction * reach * 0.82
				draw_line(start, start + direction * height * radius, ink, 1.4, true)
		ToolFamily.READ, ToolFamily.IMAGE:
			for i in 4:
				var offset := Vector2.from_angle(PI * (0.25 + 0.5 * i)) * reach
				var corner := pos + offset
				draw_polyline(PackedVector2Array([corner - Vector2(offset.x * 0.49, 0.0), corner, corner - Vector2(0.0, offset.y * 0.49)]), ink, 1.6, true)
			var beam := Vector2(reach * 0.79, 0.0)
			var scan := pos + Vector2.DOWN * (t - 0.5) * reach * 1.4
			draw_line(scan - beam, scan + beam, ink, 1.5, true)
		ToolFamily.WRITE:
			for i in 2:
				var points := PackedVector2Array()
				for j in 42:
					var fraction := j / 41.0
					var angle := t * TAU + i * PI + fraction * PI * 0.9
					points.append(pos + Vector2.from_angle(angle) * reach * (0.68 + 0.46 * fraction))
				draw_polyline(points, ink, 1.35, true)
				draw_spark(points[-1], color, 7.0, ink.a)
	pass


func draw_beacon(node: ConstellationNode, pos: Vector2, depth: float, fade: float) -> void:
	var running := node.state == ExecutionState.RUNNING
	var failed := node.state == ExecutionState.FAILED
	var color := state_color(node)
	var alpha := fade * smoothstep(0.24, 0.95, node.growth)
	if running:
		alpha *= smoothstep(CONTACT - 0.07, CONTACT + 0.05, playing_seconds)
	if completing:
		alpha *= smoothstep(0.0, 0.82, layer_spread(roundi(node.orbit) + 2, RING_LAYER_COUNT))
	if alpha < 0.01:
		return
	alpha *= 1.0 + minf(0.0, depth) * 0.38 * node.settle
	var radius := beacon_radius(node, depth)
	if running:
		var strike := maxf(0.0, playing_seconds - CONTACT)
		radius *= 1.0 + 0.26 * sin(strike * 21.0) * exp(-strike * 7.0)
	draw_halo(pos, radius * 4.8, color, alpha * (0.66 if running else 0.36))
	if running:
		draw_signature(node, pos, radius, color, alpha)
	draw_lit_sphere(pos, radius, color, alpha)
	if running:
		for i in 3:
			var angle := elapsed * 1.5 + i * TAU / 3.0
			draw_arc(pos, radius * 1.32, angle, angle + 1.25, 25, Color(color, alpha), 1.8, true)
	elif node.settle < 1.0:
		draw_arc(pos, radius * (1.0 + node.settle * 2.3), 0, TAU, 60, Color(color, alpha * (1.0 - node.settle)), 1.5, true)
	if radius > 7.0:
		if failed:
			for sign_x in [-1, 1]:
				var arm := Vector2(sign_x, 1.0) * radius * 0.36
				draw_line(pos - arm, pos + arm, Color(color, alpha), 1.7, true)
		else:
			draw_family_motif(pos, radius, node.family, color, alpha)
	else:
		draw_circle(pos, radius * 0.42, Color(color, alpha), true, -1, true)
	pass


## Keep a name on the same side while the orbit moves. In a crowded window a
## horizontal fallback is preferable to joining the names of neighboring tools.
static func label_direction(node: ConstellationNode, pos: Vector2, offset: Vector2, extent: Vector2, bounds: Rect2, occupied: Array[Rect2]) -> Vector2:
	var vertical := Vector2.DOWN if node.sequence % 2 == 0 else Vector2.UP
	var outward := Vector2.LEFT if pos.x < bounds.get_center().x else Vector2.RIGHT
	var sides: Array[Vector2] = [vertical, -vertical, outward, -outward]
	if node.label_side != Vector2.ZERO:
		sides.erase(node.label_side)
		sides.push_front(node.label_side)
	for side in sides:
		var rect := Rect2(pos + offset * side - extent * 0.5, extent).grow(1.0)
		if bounds.encloses(rect) and not occupied.any(func(other: Rect2) -> bool: return other.intersects(rect)):
			return side
	return Vector2.ZERO


## Draw labels last, reserving every beacon and the central disk before placing recent names.
func draw_labels(center: Vector2, positions: PackedVector2Array, fade: float) -> void:
	if star_radius() < 34.0 or completion >= 0.15:
		return
	var reserve := Vector2(2.0, 1.28) * star_radius()
	var occupied: Array[Rect2] = [Rect2(center - reserve, reserve * 2.0)]
	if whale.visible and whale.visibility > 0.4:
		var half_size := Vector2(0.38, 0.16) * whale.span
		occupied.append(Rect2(whale.position - half_size, half_size * 2.0))
	for i in nodes.size():
		var clearance := beacon_radius(nodes[i], node_world(i).z) * 1.35
		occupied.append(Rect2(positions[i], Vector2.ZERO).grow(clearance))
	var bounds := Rect2(Vector2.ZERO, size).grow(-5)
	var font := Fonts.semibold()
	var scale_factor := detail_scale()
	var pixels := roundi(minf(Typography.label_medium, 16.0) * scale_factor)
	for age in mini(nodes.size(), LABELED_HISTORY_COUNT):
		var index := (spawn_sequence - 1 - age) % MAX_NODES
		var node := nodes[index]
		var label := ToolVisualDisplay.title_name(node.name)
		var extent := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels)
		if extent.x > 150.0 * scale_factor:
			continue
		var pos := positions[index]
		var clearance := maxf(21.0 * scale_factor, beacon_radius(node, node_world(index).z) * 1.4 + 6.0 * scale_factor)
		var offset := Vector2.ONE * clearance + extent * 0.5
		node.label_side = label_direction(node, pos, offset, extent, bounds, occupied)
		if node.label_side == Vector2.ZERO:
			continue
		var mid := pos + offset * node.label_side
		occupied.append(Rect2(mid - extent * 0.5, extent).grow_individual(pixels, 2, pixels, 2))
		var color := Colors.primary_text if node.state == ExecutionState.SUCCESS else state_color(node)
		var alpha := fade * smoothstep(0.65, 1.0, node.growth) * (1.0 - smoothstep(0.0, 0.15, completion))
		if node.state == ExecutionState.RUNNING:
			alpha *= smoothstep(CONTACT, CONTACT + 0.18, playing_seconds)
		draw_caption(mid + Vector2.DOWN * (font.get_ascent(pixels) - extent.y * 0.5), label, font, pixels, Color(color, alpha * 0.9), extent.x + 4)
	pass


func draw_caption(pos: Vector2, text: String, font: Font, font_size: int, color: Color, limit: float) -> void:
	var width := minf(limit, size.x - 12.0)
	var origin := Vector2(clampf(pos.x - width * 0.5, 6.0, size.x - width - 6.0), pos.y).round()
	draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color(Colors.app_background, color.a))
	draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
	pass


func draw_family_motif(center: Vector2, radius: float, family: ToolFamily, color: Color, alpha: float) -> void:
	var ink := Color(color, alpha)
	var width := clampf(radius * 0.095, 1.0, maxf(2.0, detail_scale() * 1.65))
	var r := radius * 0.53
	match family:
		ToolFamily.READ:
			draw_rect(Rect2(center - Vector2(0.76, 1) * r, Vector2(1.52, 2) * r), ink, false, width, true)
			for line in 2:
				var start := center + Vector2(-0.38, -0.32 + line * 0.58) * r
				draw_line(start, start + Vector2.RIGHT * r * (0.77 if line == 0 else 0.52), ink, width, true)
		ToolFamily.WRITE:
			var pencil := PackedVector2Array([Vector2(-0.94, 0.94), Vector2(-0.76, 0.26), Vector2(0.48, -0.98), Vector2(0.98, -0.48), Vector2(-0.26, 0.76), Vector2(-0.94, 0.94)])
			draw_polyline(Transform2D(0.0, Vector2.ONE * r, 0.0, center) * pencil, ink, width, true)
			draw_line(center + Vector2(0.08, 0.94) * r, center + Vector2(1, 0.94) * r, ink, width, true)
		ToolFamily.SEARCH:
			draw_arc(center - Vector2.ONE * r * 0.2, r * 0.73, 0.0, TAU, 32, ink, width, true)
			draw_line(center + Vector2.ONE * r * 0.32, center + Vector2.ONE * r, ink, width * 1.25, true)
		ToolFamily.SHELL:
			var tip := center + Vector2.LEFT * r * 0.16
			draw_polyline(PackedVector2Array([tip - Vector2.ONE * r * 0.67, tip, tip + Vector2(-1, 1) * r * 0.67]), ink, width, true)
			draw_line(center + Vector2(0.08, 0.67) * r, center + Vector2(1, 0.67) * r, ink, width, true)
		ToolFamily.WEB:
			draw_arc(center, r, 0.0, TAU, 36, ink, width, true)
			var meridian := PackedVector2Array()
			for i in 33:
				meridian.append(center + Vector2.from_angle(i * TAU / 32.0) * r * Vector2(0.43, 1))
			draw_polyline(meridian, ink, width * 0.85, true)
			draw_line(center - Vector2.RIGHT * r, center + Vector2.RIGHT * r, ink, width, true)
		ToolFamily.IMAGE:
			draw_rect(Rect2(center - Vector2(1, 0.8) * r, Vector2(2, 1.6) * r), ink, false, width, true)
			draw_circle(center + Vector2(0.47, -0.31) * r, r * 0.17, ink, true, -1, true)
			draw_polyline(PackedVector2Array([center + Vector2(-0.94, 0.41) * r, center - Vector2.ONE * r * 0.28, center + Vector2(0.78, 0.78) * r]), ink, width, true)
		ToolFamily.AUDIO:
			for bar in 5:
				var x := center.x + r * (bar - 2) * 0.45
				var h := r * (0.32 + 0.62 * absf(sin(elapsed * 4.0 + bar)))
				draw_line(Vector2(x, center.y - h), Vector2(x, center.y + h), ink, width, true)
		_:
			draw_spark(center, color, r * 1.24, alpha)
	pass


## Expand from the center, retract from the outermost orbit.
func layer_spread(layer_from_inside: int, layer_count: int) -> float:
	var index := clampi(layer_from_inside, 1, layer_count) - 1
	var count := float(maxi(layer_count, 1))
	# A shared curve in both directions avoids a snap when a short run ends mid-expansion.
	var slot := 1.0 / (count + 0.12)
	return smoothstep(index * slot, (index + 1.12) * slot, field_spread)


func target_orbit_for(node: ConstellationNode) -> float:
	if node.state == ExecutionState.RUNNING:
		return 0.0
	var age := spawn_sequence - node.sequence
	return 2.0 if age > 10 else 1.0


func oldest_settled_node_index() -> int:
	var replace_index := 0
	var oldest_sequence := 0
	var found := false
	for index in range(nodes.size()):
		if nodes[index].state == ExecutionState.RUNNING:
			continue
		var sequence := nodes[index].sequence
		if not found or sequence < oldest_sequence:
			replace_index = index
			oldest_sequence = sequence
			found = true
	return replace_index


static func tool_family(tool_name: String) -> int:
	var normalized := tool_name.to_lower()
	if "image" in normalized or "vision" in normalized or "screenshot" in normalized:
		return ToolFamily.IMAGE
	if "audio" in normalized or "speech" in normalized or "voice" in normalized or "transcri" in normalized:
		return ToolFamily.AUDIO
	if "web" in normalized or "fetch" in normalized or "http" in normalized:
		return ToolFamily.WEB
	if "read" in normalized or "list" in normalized or "glob" in normalized:
		return ToolFamily.READ
	if "write" in normalized or "edit" in normalized or "create" in normalized:
		return ToolFamily.WRITE
	if "search" in normalized or "find" in normalized or "grep" in normalized:
		return ToolFamily.SEARCH
	if "shell" in normalized or "bash" in normalized or "exec" in normalized or "terminal" in normalized:
		return ToolFamily.SHELL
	return ToolFamily.GENERIC


static func make_node(tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant], sequence: int) -> ConstellationNode:
	return ConstellationNode.new(tool_call_id, tool_name, sequence)
