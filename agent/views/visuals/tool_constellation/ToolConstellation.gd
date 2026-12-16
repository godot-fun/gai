class_name ToolConstellation
extends VisualEffect

## Event-driven star map of the agent core, invoked tools, and their execution history.
## Inner orbit holds live calls; settled tools drift outward into a persistent history.

const StarWhalePass := preload("StarWhale.gd")
const Stage := preload("OrbitalStage.gd")
const NebulaField := preload("NebulaField.gd")
const WhaleMotion := preload("WhaleMotion.gd")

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
const CONTACT := 0.48
const JET_SECONDS := 0.86
const IMPACT_SECONDS := 0.86
const GOLDEN_ANGLE := 2.399963
const MIN_TOOL_PLAY_SECONDS := 1.35
const RESULT_HOLD_SECONDS := 0.7
const COMPLETE_SECONDS := 2.8
const RING_EXPAND_SECONDS := 3.6
const RING_LAYER_COUNT := 4
const ERROR_PULSE_SECONDS := 0.55

enum ExecutionState { RUNNING, SUCCESS, FAILED }
enum ToolFamily { GENERIC, READ, WRITE, SEARCH, SHELL, WEB, IMAGE, AUDIO, EDIT, FETCH }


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
var core: Stage
var core_material: ShaderMaterial
var motion := WhaleMotion.new()
var orientation := Basis.IDENTITY
var captions: Node2D
var planet_positions := PackedVector2Array()
var label_fade := 0.0
var swimmer_point := Vector3.ZERO
var halo := GradientTexture2D.new()
var plasma: Color
var ice: Color
var gold: Color
var burst: ColorRect
var burst_material := ShaderMaterial.new()
var nebula: NebulaField
var whale: StarWhalePass
var stream: Line2D
var stream_material := ShaderMaterial.new()
var dust: MultiMeshInstance2D
var dust_material := ShaderMaterial.new()
var generation := 0
var closing_spread := 1.0
var arrival := 0.0
var dust_time := 0.0
## Screen offset of the camera in the central plane. Perspective scales it with depth.
var camera_pan := Vector2.ZERO
var frame_fit := 1.0


func on_agent_start(session_id: int) -> void:
	generation += 1
	motion.reset(session_id)
	orientation = Basis.IDENTITY
	elapsed = 0.0
	dust_time = 0.0
	arrival = 0.0
	camera_pan = Vector2.ZERO
	frame_fit = 1.0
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
	var cue := Vector3.ZERO
	if playing_call != null and active_calls.has(playing_call.id):
		cue = node_world(active_calls[playing_call.id])
	motion.advance(delta, cue, launch_kick(), absorb_flash, completion)
	orientation = camera_orientation(cue)
	motion.steer(delta, completion, 1.0 / COMPLETE_SECONDS if completing else 0.0, orientation)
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
	nebula = NebulaField.new()
	add_child(nebula)
	setup_dust()
	whale = StarWhalePass.new()
	whale.show_behind_parent = true
	add_child(whale)
	stream = Line2D.new()
	stream.texture_mode = Line2D.LINE_TEXTURE_STRETCH
	stream.show_behind_parent = true
	stream.antialiased = true
	stream_material.shader = preload("PlasmaTrail.gdshader")
	stream.material = stream_material
	add_child(stream)
	core = Stage.new()
	add_child(core)
	core_material = core.light
	whale.attach(core)
	captions = Node2D.new()
	captions.draw.connect(draw_captions)
	add_child(captions)
	burst = ColorRect.new()
	burst.mouse_filter = Control.MOUSE_FILTER_IGNORE
	burst_material.shader = preload("Starburst.gdshader")
	burst.material = burst_material
	add_child(burst)
	visibility_changed.connect(on_effect_visibility_changed)
	setup_radial_gradient(halo, [0.0, 0.08, 0.23, 0.55, 1.0], [1.0, 0.75, 0.33, 0.085, 0.0])
	pass


func on_effect_visibility_changed() -> void:
	if is_visible_in_tree():
		queue_redraw()
	else:
		core.set_rendering(false)
		nebula.set_rendering(false)
		whale.rest()
		# VisualControl keeps the last effect alive between runs. Relinquish
		# the full-sized color, depth and MSAA targets while the chat is idle.
		core.world.size = Vector2i(2, 2)
		nebula.volume.size = Vector2i(2, 2)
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


## Keep the head at the impact site until the ejecta disperse. Subsequent
## pulses only start once the first jet has cooled.
func comet_progress(node: ConstellationNode) -> float:
	if node.state != ExecutionState.RUNNING:
		return 1.0 - node.settle
	if playing_seconds < JET_SECONDS:
		return emission_progress()
	return fposmod(playing_seconds - JET_SECONDS, 0.88) / 0.88


## Position and radiant intensity of the moving point light, in orbit units.
func comet_light() -> Vector4:
	if playing_call == null or nodes.is_empty():
		return Vector4.ZERO
	var index := (spawn_sequence - 1) % MAX_NODES
	var node := nodes[index]
	var outbound := node.state == ExecutionState.RUNNING
	var t := comet_progress(node)
	var position_3d := flight_point(node_world(index), t, not outbound)
	var luminosity := 0.91 * launch_kick() + 0.35 * tool_focus() if outbound else sin(PI * t)
	return Vector4(position_3d.x, position_3d.y, position_3d.z, luminosity)


func sync_nebula(center: Vector2, fade: float) -> void:
	nebula.modulate.a = fade
	nebula.sync_camera(size, center, camera_scale(), camera_pan, orientation, eye_distance())
	var source := comet_light()
	nebula.sync_light(elapsed, field_spread, motion.eclipse, source, plasma, ice, gold)
	var location := core.world_position(Vector3(source.x, source.y, source.z))
	whale.skin.set_shader_parameter("comet", Vector4(location.x, location.y, location.z, source.w))
	nebula.detail.set_shader_parameter("pulse", launch_kick())
	nebula.detail.set_shader_parameter("flare", maxf(absorb_flash, smoothstep(0.32, 0.64, completion)))
	var wave := -1.0
	var phase := 0.0
	if playing_call != null:
		wave = minf(playing_seconds / 0.76, 1.5)
		if active_calls.has(playing_call.id):
			var point := node_world(active_calls[playing_call.id])
			var reach := minf(star_radius() * 3.9, minf(size.x, size.y) * 0.39)
			nebula.detail.set_shader_parameter("impact_center", (center + project(point, camera_scale())) / size)
			nebula.detail.set_shader_parameter("impact_scale", size * (1.0 - point.z / eye_distance()) / reach)
			phase = impact_phase()
	nebula.detail.set_shader_parameter("impact_phase", phase)
	nebula.detail.set_shader_parameter("wave", wave)
	pass


## One GPU batch for all four belts. The shader moves each grain in local space.
func setup_dust() -> void:
	dust = MultiMeshInstance2D.new()
	dust.show_behind_parent = true
	dust_material.shader = preload("OrbitalDust.gdshader")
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
	dust.modulate.a = fade * (0.86 if ThemeColor.is_dark_theme() else 0.67) * (1.0 - 0.31 * motion.eclipse)
	dust_material.set_shader_parameter("gathering", charge_strength())
	dust_material.set_shader_parameter("swimmer", swimmer_point)
	dust_material.set_shader_parameter("heading", motion.heading)
	dust_material.set_shader_parameter("span", core.world_span(whale.span, swimmer_point.z) if whale.visible else 0.0)
	dust_material.set_shader_parameter("release", motion.release)
	dust_material.set_shader_parameter("axes", camera_scale())
	dust_material.set_shader_parameter("perspective", 1.0 / eye_distance())
	dust_material.set_shader_parameter("basis_x", basis_x)
	dust_material.set_shader_parameter("basis_y", basis_y)
	dust_material.set_shader_parameter("kick", launch_kick())
	var contact_phase := 0.0
	if playing_call != null and active_calls.has(playing_call.id):
		contact_phase = impact_phase()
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
	var glint := whale.visible and motion.release > 0.001 and not completing
	burst_material.set_shader_parameter("rim_glint", glint)
	if glint:
		var direction := center.direction_to(whale.position + whale.tail_anchor)
		center += direction * star_radius() * 0.94
		phase = 0.21
	burst.visible = phase > 0.0 and phase < 1.0
	if not burst.visible:
		return
	var extent := Vector2(4.0, 2.2) * star_radius() if glint else orbit_axes() * 1.13
	burst.size = extent * 2.0
	burst.position = center - extent
	var tint := ice
	if closing > 0.0:
		tint = VisualColor.appearance_color(Colors.error) if ended_with_error else gold
	burst_material.set_shader_parameter("stretch", extent / minf(extent.x, extent.y))
	burst_material.set_shader_parameter("phase", phase)
	burst_material.set_shader_parameter("intensity", motion.release * 1.4 if glint else smoothstep(0.0, 0.12, phase) * 1.35)
	burst_material.set_shader_parameter("tint", gold if glint else tint)
	burst_material.set_shader_parameter("pearl", Color.WHITE if ThemeColor.is_dark_theme() else plasma)
	pass


func _draw() -> void:
	var enough_space := size.x >= 120.0 and size.y >= 120.0
	nebula.set_rendering(enough_space and completion < 0.995)
	dust.visible = enough_space
	captions.visible = enough_space
	stream.visible = false
	core.set_rendering(enough_space and completion < 0.78)
	if not enough_space:
		whale.rest()
		burst.hide()
		return
	camera_pan = camera_offset()
	var center := field_center()
	core.frame_camera(size, center - camera_pan, camera_pan, camera_scale(), orientation, eye_distance())
	var dark := ThemeColor.is_dark_theme()
	var base := ThemeColor.accent_theme_color()
	plasma = VisualColor.appearance_color(Color("489aff").lerp(base, 0.37))
	ice = VisualColor.appearance_color(Color("95faff").lerp(base, 0.18))
	gold = VisualColor.appearance_color(Color("ffcf83")) if dark else VisualColor.ink_color(Color("ea891b"), 0.0, 1.1, 0.61)
	var fade := smoothstep(0.0, 0.6, arrival) * (1.0 - smoothstep(0.72, 1.0, completion))
	var impact := maxf(absorb_flash, core_pulse * 0.5)
	var radius := star_radius() * (1.0 - charge_strength() * 0.108 + launch_kick() * 0.135 + 0.022 * sin(elapsed * 1.8) + impact * 0.055)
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
	core.place_star(radius, fade)
	var near_alpha := fade * (1.0 - smoothstep(0.41, 0.73, completion)) * (1.0 - 0.47 * motion.eclipse)
	core.update_foreground(elapsed, launch_kick(), near_alpha * (1.0 if dark else 0.65), ice, gold)
	core_material.set_shader_parameter("roll_angle", orientation.x.y * 0.72)
	core_material.set_shader_parameter("tilt", clampf(orientation.z.y * 0.52, -0.12, 0.16))
	core_material.set_shader_parameter("eclipse", motion.eclipse)
	core_material.set_shader_parameter("charge", charge_strength())
	core_material.set_shader_parameter("exposure", 1.0 - 0.24 * tool_focus() + 0.29 * motion.release)
	core.composite.set_shader_parameter("daylight", not dark)
	core.composite.set_shader_parameter("eclipse", motion.eclipse)
	core_material.set_shader_parameter("clock", elapsed)
	core_material.set_shader_parameter("energy", impact)
	core_material.set_shader_parameter("launch", launch_kick())
	core_material.set_shader_parameter("daylight", not dark)
	core_material.set_shader_parameter("plasma", tint)
	core_material.set_shader_parameter("hot", ice.lerp(gold, error))
	core_material.set_shader_parameter("shadow", Color("071531") if dark else Color("eaf8ff"))
	draw_halo(center, radius * 5.5, tint, (0.48 if dark else 0.16) * fade)
	sync_nebula(center, fade)
	draw_swimmer(center, fade)
	sync_dust(center, fade)
	draw_sky(center, fade)
	draw_orbits(center, fade)
	draw_echo(center, radius, tint, fade)
	draw_tools(center, fade)
	sync_burst(center)
	pass


## The unperturbed orbit. The rendered position also includes the camera,
## transit, banking and the moving target selected by WhaleMotion.
static func whale_position(time: float, end_phase: float) -> Vector3:
	return WhaleMotion.orbit(time, end_phase)


func draw_swimmer(center: Vector2, fade: float) -> void:
	var point := motion.sample(motion.clock, completion, orientation)
	swimmer_point = point
	var lens := camera_scale()
	var pos := center + project(point, lens)
	var velocity := motion.heading
	var heading := Vector3(velocity.x * lens.x / core.unit, -velocity.y * lens.y / core.unit, velocity.z)
	var extent := orbit_axes()
	var presence := smoothstep(0.32, 1.76, elapsed) * (1.0 - smoothstep(0.24, 0.70, completion))
	var span := minf(extent.x, extent.y * 1.71) * (0.56 + 0.072 * motion.eclipse) / (1.0 - point.z / eye_distance())
	span *= lerpf(0.30, 1.0, presence)
	var opacity := fade * clampf(0.85 + point.z * 0.19 + motion.eclipse * 0.2 - tool_focus() * 0.09, 0.48, 1.0)
	var track := PackedVector2Array()
	for i in 45:
		var delay := i * 0.068
		var past := motion.sample(motion.clock - delay, completion - delay / COMPLETE_SECONDS, orientation)
		track.append(center + project(past, lens) - pos)
	whale.swim(point, pos, heading, span, motion, opacity, presence, track)
	pass


func draw_tools(center: Vector2, fade: float) -> void:
	planet_positions.clear()
	label_fade = fade
	var lens := camera_scale()
	for i in nodes.size():
		var point := node_world(i)
		planet_positions.append(center + project(point, lens))
		draw_link(nodes[i], center, point, fade)
		if nodes[i].state == ExecutionState.RUNNING:
			draw_impact(center, point, gold, (playing_seconds - CONTACT) / 0.68, fade)
		elif nodes[i].settle < 1.0:
			draw_impact(center, point, state_color(nodes[i]), nodes[i].settle, fade * 0.76)
		draw_beacon(i, planet_positions[i], point, fade)
	captions.queue_redraw()
	pass


func draw_captions() -> void:
	if planet_positions.size() == nodes.size() and is_visible_in_tree():
		draw_labels(field_center(), planet_positions, label_fade)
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
	var roll := -0.082 + 0.04 * sin(elapsed * 0.24) + (orbit - 1.0) * 0.028
	var pitch := 1.01 + 0.04 * sin(elapsed * 0.19 + orbit * 0.3)
	if orbit < 0.0:
		roll = 0.34 * cos(elapsed * 0.16)
		pitch = 1.21 + 0.16 * sin(elapsed * 0.33)
	return orientation * Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)


func orbital_point(angle: float, plane: Basis, radius: float) -> Vector3:
	return (plane.x * cos(angle) + plane.y * sin(angle)) * radius


## Move around the tilted normal, then vary pitch and bank. The orbital phase is
## unaffected by camera movement, including the dolly into an active call.
func camera_orientation(cue: Vector3) -> Basis:
	var travel := 0.46 * sin(elapsed * 0.124) + 0.074 * sin(elapsed * 0.31)
	var pitch := 0.087 * sin(elapsed * 0.295) + 0.046 * launch_kick()
	var roll := 0.073 * sin(elapsed * 0.23) - 0.068 * cue.x * launch_kick()
	var pole := Vector3(-0.068, -0.846, 0.529).normalized()
	return Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) * Basis(pole, travel)


func eye_distance() -> float:
	var travel := 0.032 * sin(elapsed * 0.42) + 0.065 * launch_kick() + 0.025 * tool_focus()
	return (1.0 - travel + 0.052 * completion) / PERSPECTIVE


func camera_scale() -> Vector2:
	return orbit_axes() * Vector2(0.92, 1.61) * (frame_fit / (PERSPECTIVE * eye_distance()))


func emission_progress() -> float:
	return smoothstep(0.125, CONTACT, playing_seconds)


func impact_phase() -> float:
	return clampf((playing_seconds - CONTACT) / IMPACT_SECONDS, 0.0, 1.0)


func charge_strength() -> float:
	if playing_call == null:
		return 0.0
	return smoothstep(0.0, 0.14, playing_seconds) * (1.0 - smoothstep(0.15, 0.32, playing_seconds))


func tool_focus() -> float:
	if playing_call == null:
		return 0.0
	var release := 1.0
	if result_hold_seconds > 0.0:
		release = smoothstep(0.04, RESULT_HOLD_SECONDS, result_hold_seconds)
	return smoothstep(0.14, 0.51, playing_seconds) * release


func launch_kick() -> float:
	if playing_call == null:
		return 0.0
	return smoothstep(0.10, 0.32, playing_seconds) * (1.0 - smoothstep(0.32, JET_SECONDS, playing_seconds))


func camera_offset() -> Vector2:
	var drift := Vector2(sin(elapsed * 0.22) * 0.024, sin(elapsed * 0.31) * 0.021)
	if playing_call != null:
		var recoil := maxf(playing_seconds - CONTACT, 0.0)
		drift += Vector2(sin(recoil * 45.0), sin(recoil * 36.0)) * 0.009 * exp(-recoil * 12.0)
	if playing_call != null and not nodes.is_empty():
		var point := node_world((spawn_sequence - 1) % MAX_NODES)
		drift -= Vector2(point.x, point.y * 1.6) * (0.116 * launch_kick() + 0.065 * tool_focus())
	# Intersect all pan intervals. For opposing planets that cannot both fit,
	# solve the pairwise framing inequalities before clamping the translation.
	frame_fit = 1.0
	var axes := orbit_axes()
	var lens := camera_scale()
	var half := field_half()
	var lower := PackedVector2Array()
	var upper := PackedVector2Array()
	var offsets := PackedVector2Array()
	var lo := -half
	var hi := half
	for i in nodes.size():
		var point := node_world(i)
		var inverse_zoom := 1.0 - point.z / eye_distance()
		var padding := beacon_radius(nodes[i], point.z) * 1.22 + 2.0
		var limit := (half - Vector2.ONE * padding) * inverse_zoom
		var origin := Vector2.DOWN * axes.y * 0.23 * inverse_zoom
		var offset := Vector2(point.x, point.y) * lens
		lo = lo.max(origin - limit - offset)
		hi = hi.min(origin + limit - offset)
		lower.append(origin - limit)
		upper.append(origin + limit)
		offsets.append(offset)
	if lo.x > hi.x or lo.y > hi.y:
		for i in nodes.size():
			for j in nodes.size():
				var gap := offsets[j] - offsets[i]
				var available := upper[j] - lower[i]
				if gap.x > 0.0:
					frame_fit = minf(frame_fit, available.x / gap.x)
				if gap.y > 0.0:
					frame_fit = minf(frame_fit, available.y / gap.y)
		lo = -half
		hi = half
		for i in nodes.size():
			lo = lo.max(lower[i] - offsets[i] * frame_fit)
			hi = hi.min(upper[i] - offsets[i] * frame_fit)
	return (axes * drift).clamp(lo, hi.max(lo))


func project(point: Vector3, scale_xy: Vector2) -> Vector2:
	var lens := 1.0 / (1.0 - point.z / eye_distance())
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
static func flight_point(destination: Vector3, t: float, returning: bool = false) -> Vector3:
	var bend := Vector3(destination.y, -destination.x, 0.69)
	if returning:
		bend = Vector3(-destination.y, destination.x, 0.28) * 0.85
	return destination * t + bend * (0.84 * t * (1.0 - t))


func draw_link(node: ConstellationNode, center: Vector2, destination: Vector3, fade: float) -> void:
	var lens := camera_scale()
	if project(destination, lens).length() < star_radius() * 0.75:
		return
	var color := state_color(node)
	var running := node.state == ExecutionState.RUNNING
	var launch := emission_progress() if running else 1.0
	if running and charge_strength() > 0.01:
		draw_charge(center, destination, color, fade)
	if launch < 0.005:
		return
	var points := PackedVector2Array()
	var alpha := fade * (1.0 - node.settle * 0.81)
	for i in range(CURVE_STEPS + 1):
		var t := i * launch / CURVE_STEPS
		points.append(center + project(flight_point(destination, t, not running), lens))
	draw_polyline(points, VisualColor.stroke(color, 0.64 * alpha), 1.15, true)
	if not running and node.settle >= 1.0:
		return
	var charge := launch_kick() if running else 1.0 - node.settle
	var head := comet_progress(node)
	draw_polyline(points, Color(color, 0.08 * alpha), 5.0, true)
	draw_filaments(center, destination, lens, launch, charge, color, alpha, not running)
	draw_comet(center, destination, lens, head, running, color, fade)
	pass


## Streamers collapse toward the magnetic pole before the main flare departs.
func draw_charge(center: Vector2, destination: Vector3, color: Color, fade: float) -> void:
	var v := project(destination, camera_scale()).normalized()
	var power := charge_strength()
	var radius := star_radius()
	var target := center + v * radius
	for i in 32:
		var angle := i * GOLDEN_ANGLE + playing_seconds * 4.2
		var reach := radius * (0.21 + 0.62 * fposmod(i * 0.618, 1.0))
		var f := 1.0 - smoothstep(0.02, 0.22, playing_seconds)
		var ray := Vector2.from_angle(angle)
		var point := target + ray * reach * (0.08 + f)
		var tail := target + ray.rotated(-0.12) * reach * (0.32 + f)
		draw_line(tail, point, Color(color, power * fade * 0.72), detail_scale(), true)
		if i % 4 == 0:
			draw_spark(point, color, 4.0 * detail_scale(), power * fade)
	draw_halo(target, radius * 1.35, color, power * fade)
	pass


## Two strands wind around the path. Their distance and brightness taper at both ends.
func draw_filaments(center: Vector2, destination: Vector3, lens: Vector2, launch: float, power: float, color: Color, fade: float, returning: bool) -> void:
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
			var pos := flight_point(destination, t, returning) + twist * radius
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
			var tip := center + project(flight_point(destination, t, returning) + offset, lens)
			var tail := center + project(flight_point(destination, maxf(t - 0.045 * power, 0.0), returning) + offset * 1.18, lens)
			var spark := fade * power * smoothstep(0.0, 0.05, lag) * (1.0 - lag)
			draw_line(tail, tip, VisualColor.stroke(color, spark * 0.72), 1.0 + 0.52 * direction.z, true)
			if i % 6 == 2:
				draw_spark(tip, color, 3.2 * detail_scale(), spark)
	pass


func draw_comet(center: Vector2, destination: Vector3, lens: Vector2, head: float, outbound: bool, color: Color, fade: float) -> void:
	var hot := color.lerp(Color.WHITE, 0.76) if ThemeColor.is_dark_theme() else color.darkened(0.23)
	var power := launch_kick() if outbound else 0.65
	var tip := flight_point(destination, head, not outbound)
	var size_factor := detail_scale() / (1.0 - tip.z / eye_distance())
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in 33:
		var age := i / 32.0
		var t := head + (-1.0 if outbound else 1.0) * age * 0.44
		if t < 0.0 or t > 1.0:
			break
		var pos := center + project(flight_point(destination, t, not outbound), lens)
		points.append(pos)
		colors.append(Color(hot.lerp(color, age), fade * pow(1.0 - age, 2.0)))
	if points.size() < 2:
		return
	var span := (5.5 + 12.0 * power) * size_factor
	if power > 0.06:
		stream.visible = true
		stream.width = span * 2.7
		var path := points.duplicate()
		path.reverse()
		stream.points = path
		stream.modulate.a = fade * smoothstep(0.05, 0.46, power)
		stream_material.set_shader_parameter("warm", color)
		stream_material.set_shader_parameter("pearl", hot)
		stream_material.set_shader_parameter("clock", elapsed)
		stream_material.set_shader_parameter("energy", power)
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
	var live := 1.0 - node.settle
	var radius := minf(star_radius() * 0.48, (30.0 + 9.0 * live) * detail_scale())
	return radius * (1.0 - node.settle * 0.35) / (1.0 - depth * lerpf(0.40, 0.56, node.settle))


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
		ToolFamily.WEB, ToolFamily.FETCH, ToolFamily.GENERIC:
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
		ToolFamily.WRITE, ToolFamily.EDIT:
			for i in 2:
				var points := PackedVector2Array()
				for j in 42:
					var fraction := j / 41.0
					var angle := t * TAU + i * PI + fraction * PI * 0.9
					points.append(pos + Vector2.from_angle(angle) * reach * (0.68 + 0.46 * fraction))
				draw_polyline(points, ink, 1.35, true)
				draw_spark(points[-1], color, 7.0, ink.a)
	pass


func draw_beacon(index: int, pos: Vector2, point: Vector3, fade: float) -> void:
	var depth := point.z
	var node := nodes[index]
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
	var center := focus_position(point, pos, radius, node.settle)
	core.place_planet(index, center, radius, node.family, node.sequence, elapsed, color, tool_focus() if running else 0.0, alpha, failed)
	if running:
		for i in 3:
			var angle := elapsed * 1.5 + i * TAU / 3.0
			draw_arc(pos, radius * 1.32, angle, angle + 1.25, 25, Color(color, alpha), 1.8, true)
	elif node.settle < 1.0:
		draw_arc(pos, radius * (1.0 + node.settle * 2.3), 0, TAU, 60, Color(color, alpha * (1.0 - node.settle)), 1.5, true)
	pass


## When the whale crosses the active planet, bring the planet forward along
## its viewing ray. Settled planets stay in orbit and can be occluded.
func focus_position(point: Vector3, pos: Vector2, radius: float, settle: float) -> Vector3:
	if settle >= 1.0 or not whale.visible:
		return point
	var gap := whale.position.distance_to(pos) - radius
	var approach := 1.0 - smoothstep(0.65 * whale.span, 0.92 * whale.span, gap)
	var front := swimmer_point.z + 0.68 * whale.swimmer.scale.x
	if approach <= 0.0 or front <= point.z:
		return point
	var eye := -camera_pan / camera_scale()
	var shift := (front - point.z) / (eye_distance() - point.z)
	return point.lerp(Vector3(eye.x, eye.y, eye_distance()), shift * approach * (1.0 - smoothstep(0.18, 1.0, settle)))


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
	captions.draw_string_outline(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, 4, Color(Colors.app_background, color.a))
	captions.draw_string(font, origin, text, HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)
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
	if "fetch" in normalized or "http" in normalized:
		return ToolFamily.FETCH
	if "web" in normalized:
		return ToolFamily.WEB
	if "read" in normalized or "list" in normalized or "glob" in normalized:
		return ToolFamily.READ
	if "edit" in normalized or "patch" in normalized:
		return ToolFamily.EDIT
	if "write" in normalized or "create" in normalized:
		return ToolFamily.WRITE
	if "search" in normalized or "find" in normalized or "grep" in normalized:
		return ToolFamily.SEARCH
	if "shell" in normalized or "bash" in normalized or "exec" in normalized or "terminal" in normalized:
		return ToolFamily.SHELL
	return ToolFamily.GENERIC


static func make_node(tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant], sequence: int) -> ConstellationNode:
	return ConstellationNode.new(tool_call_id, tool_name, sequence)
