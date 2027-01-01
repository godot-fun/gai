class_name FallsAboveTheClouds
extends VisualEffect

## A miniature alpine watershed. The surface, cliff faces, vegetation and
## waterfall share the same relief. The atmosphere integrates up to their
## visible depth, including where the waterfall enters the cloud sea.

const Pavilions := preload("res://agent/views/visuals/falls_above_the_clouds/Pavilions.gd")
const RedSail := preload("res://agent/views/visuals/falls_above_the_clouds/RedSail.gd")
const RELIEF := preload("res://agent/views/visuals/falls_above_the_clouds/Relief.gdshader")
const ROOFS := preload("res://agent/views/visuals/falls_above_the_clouds/Pavilions.gdshader")
const SPRAY := preload("res://agent/views/visuals/falls_above_the_clouds/Spray.gdshader")
const CASCADE := preload("res://agent/views/visuals/falls_above_the_clouds/Cascade.gdshader")
const LANTERNS := preload("res://agent/views/visuals/falls_above_the_clouds/Lanterns.gdshader")
const CLOUD_FIELD := preload("res://agent/views/visuals/falls_above_the_clouds/CloudField.gdshader")
const CLOUD_SEA := preload("res://agent/views/visuals/falls_above_the_clouds/CloudSea.gdshader")
const AIR := preload("res://agent/views/visuals/falls_above_the_clouds/Air.gdshader")
const HORIZON := preload("res://agent/views/visuals/falls_above_the_clouds/Horizon.gdshader")
const MIST := preload("res://agent/views/visuals/falls_above_the_clouds/Mist.gdshader")
const FOREST := preload("res://agent/views/visuals/falls_above_the_clouds/Forest.gdshader")
const MOUNTAIN := preload("res://agent/views/visuals/falls_above_the_clouds/Mountain.gdshader")
const LANDSCAPE_SHADER := preload("res://agent/views/visuals/falls_above_the_clouds/FallsAboveTheClouds.gdshader")

# Keep the peaks high in frame and leave an apron for the cloud bank
# beyond both rock faces, including the camera's widest orbit.
const FRAME_HEIGHT := 2.48
const BASE_WIDTH := 3.40
const MIN_ASPECT := 1.12
const MAX_ASPECT := 2.25
const MAX_WIDTH := 2400
const MAX_PIXELS := 3_200_000
const RESPONSE_DECAY := 0.72
const REASONING_DECAY := 0.48
const TOOL_DECAY := 0.62
const RESULT_DECAY := 0.78
const SWEEP_DURATION := 1.8
const ECHO_DURATION := 1.35
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 2.1
const PULSE_RISE_SPEED := 5.5
const PULSE_FALL_SPEED := 2.8

var canvas: ColorRect
var shader_material: ShaderMaterial
var elapsed := 0.0
var noise_phase := 0.0
var response_energy := 0.0
var reasoning_energy := 0.0
var tool_pulse := 0.0
var success_pulse := 0.0
var failure_pulse := 0.0
var target_response_energy := 0.0
var target_reasoning_energy := 0.0
var target_tool_pulse := 0.0
var target_success_pulse := 0.0
var target_failure_pulse := 0.0
var sweep_age := SWEEP_DURATION
var result_age := ECHO_DURATION
var result_sign := 1.0

var span := 1.0
var terrain: SubViewport
var camera: Camera3D
var boat: RedSail
var masonry := ShaderMaterial.new()
var spray := ShaderMaterial.new()
var falls := ShaderMaterial.new()
var lanterns := ShaderMaterial.new()
var air := ShaderMaterial.new()
var clouds := ShaderMaterial.new()
var mist := ShaderMaterial.new()
var needles := ShaderMaterial.new()
var surface := ShaderMaterial.new()
var layers: Array[ShaderMaterial] = [surface, needles, falls, spray, masonry, lanterns, air, mist, clouds]


func _ready() -> void:
	super._ready()
	terrain = SubViewport.new()
	terrain.name = "AlpineValley"
	terrain.own_world_3d = true
	terrain.transparent_bg = true
	terrain.gui_disable_input = true
	terrain.msaa_3d = Viewport.MSAA_4X
	terrain.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(terrain)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FRAME_HEIGHT
	# Keep depth reconstruction precise even for rays that miss the island.
	camera.far = 12.0
	terrain.add_child(camera)

	# Nested viewports bake the relief before the horizon. All three
	# fields are independent of the camera, wind and window dimensions.
	var lighting := ShaderMaterial.new()
	lighting.shader = HORIZON
	var horizon := bake_field(terrain, "Horizon", lighting, 1152)
	var elevation := ShaderMaterial.new()
	elevation.shader = RELIEF
	elevation.set_shader_parameter("sites", PackedVector4Array(Pavilions.SITES))
	var relief := bake_field(horizon, "Elevation", elevation, 1536).get_texture()
	lighting.set_shader_parameter("relief", relief)
	air.shader = AIR
	air.set_shader_parameter("horizon", horizon.get_texture())
	add_atmosphere("Air", air)
	var field := ShaderMaterial.new()
	field.shader = CLOUD_FIELD
	var cloud_field := bake_field(terrain, "CloudField", field, 1024).get_texture()
	clouds.shader = CLOUD_SEA
	clouds.set_shader_parameter("horizon", horizon.get_texture())
	clouds.set_shader_parameter("cloud_field", cloud_field)
	# Composite over transparent droplets as well as the depth-writing sheet.
	clouds.render_priority = 10
	add_atmosphere("CloudSea", clouds)
	mist.shader = MIST
	mist.set_shader_parameter("cloud_field", cloud_field)
	mist.set_shader_parameter("horizon", horizon.get_texture())
	mist.render_priority = 20
	add_atmosphere("MountainMist", mist)
	add_watershed(relief, horizon.get_texture())
	add_forest(relief, horizon.get_texture())
	add_waterfall(relief)
	add_village(relief)
	boat = RedSail.new()
	terrain.add_child(boat)

	canvas = ColorRect.new()
	canvas.name = "FallsAboveTheCloudsCanvas"
	# Preserve the inherited fade in COLOR.a. The shader supplies the silhouette.
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_preset(Control.PRESET_CENTER)
	shader_material = ShaderMaterial.new()
	shader_material.shader = LANDSCAPE_SHADER
	layers.append(shader_material)
	shader_material.set_shader_parameter("landscape", terrain.get_texture())
	canvas.material = shader_material
	add_child(canvas)
	on_resized()
	on_theme_changed()
	pass


func bake_field(parent: Node, field_name: String, material: ShaderMaterial, pixels: int) -> SubViewport:
	var field := SubViewport.new()
	field.name = field_name
	field.disable_3d = true
	field.transparent_bg = true
	field.gui_disable_input = true
	field.size = Vector2i(pixels, pixels)
	field.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(field)
	var generator := ColorRect.new()
	generator.material = material
	generator.size = field.size
	generator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.add_child(generator)
	return field


func add_atmosphere(layer_name: StringName, material: ShaderMaterial) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var volume := MeshInstance3D.new()
	volume.name = layer_name
	volume.mesh = quad
	volume.material_override = material
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(volume)
	pass


## One continuous grid carries the peaks and descending spurs. Four extra
## tiles on every side preserve the sample pitch and the waterfall lip.
func add_watershed(relief: ViewportTexture, horizon: ViewportTexture) -> void:
	const TILES := 24
	var grid := PlaneMesh.new()
	grid.subdivide_width = 23
	grid.subdivide_depth = 23
	surface.shader = MOUNTAIN
	surface.set_shader_parameter("horizon_map", horizon)
	surface.set_shader_parameter("relief", relief)
	surface.set_shader_parameter("tiles", TILES)
	add_batch(grid, TILES * TILES, surface)
	pass


func add_village(relief: ViewportTexture) -> void:
	masonry.shader = ROOFS
	masonry.set_shader_parameter("relief", relief)
	var temple := Pavilions.new()
	temple.material_override = masonry
	terrain.add_child(temple)
	lanterns.shader = LANTERNS
	lanterns.set_shader_parameter("relief", relief)
	add_batch(QuadMesh.new(), 256, lanterns)
	pass


func add_waterfall(relief: ViewportTexture) -> void:
	var sheet := PlaneMesh.new()
	sheet.subdivide_width = 255
	sheet.subdivide_depth = 31
	falls.shader = CASCADE
	falls.set_shader_parameter("relief", relief)
	var cascade := MeshInstance3D.new()
	cascade.name = "Waterfall"
	cascade.mesh = sheet
	cascade.material_override = falls
	cascade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cascade.custom_aabb = AABB(Vector3(0.15, -0.55, 0.15), Vector3(1.2, 0.60, 1.2))
	terrain.add_child(cascade)
	spray.shader = SPRAY
	spray.set_shader_parameter("relief", relief)
	add_batch(QuadMesh.new(), 580, spray)
	pass


func add_forest(relief: ViewportTexture, horizon: ViewportTexture) -> void:
	const ROWS := 180
	needles.shader = FOREST
	needles.set_shader_parameter("horizon_map", horizon)
	needles.set_shader_parameter("sites", PackedVector4Array(Pavilions.SITES))
	needles.set_shader_parameter("relief", relief)
	needles.set_shader_parameter("rows", ROWS)
	add_batch(QuadMesh.new(), ROWS * ROWS, needles)
	pass


## Instance IDs place the terrain patches and trees in the vertex shaders.
## Upload all identity transforms in one buffer instead of per-instance calls.
func add_batch(mesh: Mesh, count: int, material: ShaderMaterial) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	# Cover the full survey at the widest span, down to the hollow below the falls.
	batch.custom_aabb = AABB(Vector3(-2.6, -0.55, -2.6), Vector3(5.2, 1.85, 5.2))
	var transforms := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	var length := count * transforms.size()
	while transforms.size() < length:
		transforms.append_array(transforms.duplicate())
	transforms.resize(length)
	batch.buffer = transforms
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain.add_child(instance)
	pass


func on_resized() -> void:
	if canvas == null:
		return
	# Widen the valley itself on wide monitors. Sails, needles, mist and
	# the view retain their own proportions as the two banks move apart.
	var aspect := clampf(size.max(Vector2.ONE).aspect(), MIN_ASPECT, MAX_ASPECT)
	var height := minf(size.x / aspect, size.y)
	canvas.size = Vector2(height * aspect, height)
	canvas.position = (size - canvas.size) * 0.5
	span = aspect * FRAME_HEIGHT / BASE_WIDTH
	for layer in layers:
		layer.set_shader_parameter("span", span)
	shader_material.set_shader_parameter("frame", Vector2(aspect, 1.0) * FRAME_HEIGHT)
	# Supersample compact views and bucket allocations during a window drag.
	var target := clampf(1152.0, canvas.size.x, canvas.size.x * 2.0)
	var cap := mini(MAX_WIDTH, floori(sqrt(MAX_PIXELS * aspect)))
	var width := clampi(ceili(target / 48.0) * 48, 48, cap)
	var rows := mini(roundi(width / aspect), MAX_PIXELS / width)
	terrain.size = Vector2i(width, rows)
	update_shader_uniforms()
	pass


func on_theme_changed() -> void:
	shader_material.set_shader_parameter("paper", Colors.app_background)
	shader_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree() or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	sweep_age = minf(sweep_age + frame_delta, SWEEP_DURATION)
	result_age = minf(result_age + frame_delta, ECHO_DURATION)
	target_response_energy = move_toward(target_response_energy, 0.0, RESPONSE_DECAY * frame_delta)
	target_reasoning_energy = move_toward(target_reasoning_energy, 0.0, REASONING_DECAY * frame_delta)
	target_tool_pulse = move_toward(target_tool_pulse, 0.0, TOOL_DECAY * frame_delta)
	target_success_pulse = move_toward(target_success_pulse, 0.0, RESULT_DECAY * frame_delta)
	target_failure_pulse = move_toward(target_failure_pulse, 0.0, RESULT_DECAY * frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	noise_phase += frame_delta * (0.10 + response_energy * 0.34 + tool_pulse * 0.25)
	update_shader_uniforms()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	sweep_age = SWEEP_DURATION
	result_age = ECHO_DURATION
	result_sign = 1.0
	noise_phase = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	target_response_energy = 0.0
	target_reasoning_energy = 0.0
	target_tool_pulse = 0.0
	target_success_pulse = 0.0
	target_failure_pulse = 0.0
	update_shader_uniforms()
	pass


func on_turn_start(_session_id: int) -> void:
	target_reasoning_energy = maxf(target_reasoning_energy, 0.24)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 72.0, 0.06, 0.34)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse * 1.25, 1.0)
	else:
		target_response_energy = minf(target_response_energy + impulse, 1.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_success_pulse = maxf(target_success_pulse, 0.42)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	# Bursts share a front so it can reach the summit before the next scan.
	if sweep_age >= SWEEP_DURATION:
		sweep_age = 0.0
	target_tool_pulse = 1.0
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	# A failure takes precedence within one overlapping group of results.
	if result_age >= ECHO_DURATION or (result.is_error and result_sign > 0.0):
		result_age = 0.0
		result_sign = -1.0 if result.is_error else 1.0
	if result.is_error:
		target_failure_pulse = 1.0
	else:
		target_success_pulse = 1.0
	pass


static func smooth_energy(current: float, target: float, delta: float, rise_speed: float, fall_speed: float) -> float:
	var speed := rise_speed if target > current else fall_speed
	return lerpf(current, target, 1.0 - exp(-speed * delta))


func update_shader_uniforms() -> void:
	if shader_material == null:
		return
	var anchorage := Vector2(0.056 + 0.059 * sin(elapsed * 0.25), 0.829 + 0.042 * sin(elapsed * 0.25 + 0.8))
	boat.position = Vector3(anchorage.x * span, 0.001 * sin(elapsed * 2.5), anchorage.y).rotated(Vector3.UP, PI * 0.25)
	boat.rotation = Vector3(0.04 * cos(elapsed * 1.8), 0.48 + 0.15 * sin(elapsed * 0.53), 0.036 * sin(elapsed * 2.5))
	surface.set_shader_parameter("anchorage", anchorage)
	var wave := Vector3(sweep_age / SWEEP_DURATION, result_age / ECHO_DURATION, result_sign)
	surface.set_shader_parameter("survey_wave", wave)
	var yaw := PI * 0.25 + sin(elapsed * 0.16) * 0.17
	var pitch := 0.438 + sin(elapsed * 0.21) * 0.019
	var focus := Vector3(0.0, 0.050, 0.0)
	camera.look_at_from_position(focus + Vector3(sin(yaw), tan(pitch), cos(yaw)) * 5.0, focus)
	var activity := Vector4(reasoning_energy, response_energy, tool_pulse, success_pulse - failure_pulse)
	for layer in layers:
		layer.set_shader_parameter("elapsed", elapsed)
		layer.set_shader_parameter("flow", noise_phase)
		layer.set_shader_parameter("activity", activity)
	pass
