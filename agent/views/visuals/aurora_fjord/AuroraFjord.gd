class_name AuroraFjord
extends VisualEffect

## Text builds up the auroral curtain, reasoning draws mist through the valley and tools
## become stars. A tool's star falls across the sky when its result arrives.
const SKY := preload("res://agent/views/visuals/aurora_fjord/AuroraFjord.gdshader")
const MIST_FIELD := preload("res://agent/views/visuals/aurora_fjord/MistField.gdshader")
const WAVES := preload("res://agent/views/visuals/aurora_fjord/Waves.gdshader")
const LAKE := preload("res://agent/views/visuals/aurora_fjord/Lake.gdshader")
const OVERLAY := preload("res://agent/views/visuals/aurora_fjord/Overlay.gdshader")
const NOISE_GRID := preload("res://agent/views/visuals/aurora_fjord/NoiseGrid.gdshader")
const LUNAR_TERRAIN := preload("res://agent/views/visuals/aurora_fjord/LunarTerrain.gdshader")
const MOON := preload("res://agent/views/visuals/aurora_fjord/Moon.gdshader")
const ELEVATION := preload("res://agent/views/visuals/aurora_fjord/Elevation.gdshader")
const BOUNDS := preload("res://agent/views/visuals/aurora_fjord/HeightBounds.gdshader")
const MOUNTAINS := preload("res://agent/views/visuals/aurora_fjord/Mountains.gdshader")
const PINES := preload("res://agent/views/visuals/aurora_fjord/Pines.gdshader")
const BRANCHES := preload("res://agent/views/visuals/aurora_fjord/SpruceBranches.gdshader")
# Match the tree array in SpruceBranches.gdshader.
# Signed distance from the nearer edge (+west, -east), root height,
# tree height and lean. Farther trees are drawn first on each bank.
const SPRUCES := [
	Vector4(0.202, 0.099, 0.309, 0.039), Vector4(0.417, 0.031, 0.210, 0.074),
	Vector4(0.012, 0.144, 0.613, 0.023), Vector4(0.269, 0.076, 0.467, 0.042),
	Vector4(0.491, 0.001, 0.281, 0.047), Vector4(0.310, 0.058, 0.249, -0.066),
	Vector4(0.129, 0.124, 0.798, -0.048), Vector4(0.054, 0.107, 0.252, 0.061),
	Vector4(-0.156, 0.071, 0.276, 0.041), Vector4(-0.343, 0.012, 0.313, 0.048),
	Vector4(-0.184, 0.049, 0.449, -0.036), Vector4(-0.286, 0.033, 0.177, -0.021),
	Vector4(-0.042, 0.089, 0.700, 0.016), Vector4(-0.407, 0.002, 0.172, 0.021)
]
const BOUGHS := 134
const SPRAYS := 12
const ELEVATION_SIZE := Vector2i(2048, 768)
const SHORE_LINE := 0.685
const MAX_VIEW_WIDTH := 1920
const MAX_SCENE_PIXELS := 1920 * 1080
const MAX_WATER_ROWS := 720
const MAX_ANIMATED_PIXELS := 3_700_000
const ACTIVE_INTERVAL := 1.0 / 60.0
const BACKGROUND_INTERVAL := 1.0 / 24.0
const MAX_STARS := 8
const FLIGHT_SECONDS := 1.45
const RELEASE_SECONDS := 1.65


class ToolStar extends RefCounted:
	var session: int
	var key: String
	var origin: Vector2
	var flight := -1.0
	var failed := false


var sky := ShaderMaterial.new()
var lake := ShaderMaterial.new()
var overlay := ShaderMaterial.new()
var landscape: SubViewport
var scenery: SubViewport
var stars: Array[ToolStar] = []
var star_data := PackedVector4Array()
var render_delay := 0.0
var elapsed := 0.0
var wind := 0.0
var activity := 0.0
var radiance := 0.0
var mist := 0.0
var thinking := 0.0
var pulse := 0.0
var ember := 0.0
var breeze := 0.0


func _ready() -> void:
	super._ready()
	star_data.resize(MAX_STARS)
	sky.shader = SKY
	# Only the distant landscape enters the reflection. Text, near trees and snow
	# are composited afterwards and can never appear twice in the lake.
	lake.shader = LAKE
	overlay.shader = OVERLAY
	scenery = create_pass(self, "Scenery", lake)
	landscape = create_pass(scenery, "Landscape", sky)
	build_landforms()
	lake.set_shader_parameter("landscape", landscape.get_texture())
	for layer: ShaderMaterial in [sky, lake, overlay]:
		layer.set_shader_parameter("shore_line", SHORE_LINE)
	overlay.set_shader_parameter("scenery", scenery.get_texture())
	on_resized()
	var panorama := ColorRect.new()
	panorama.name = "AuroraFjord"
	panorama.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panorama.material = overlay
	add_child(panorama)
	panorama.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	on_theme_changed()
	pass


## The wave and mist fields, terrain, trees and moon use local coordinates.
## A single GPU draw of each field survives motion, theme changes and resizes.
func build_landforms() -> void:
	var spectrum := ShaderMaterial.new()
	spectrum.shader = WAVES
	var waves := static_pass(landscape, "Waves", spectrum, Vector2i(128, 128))
	lake.set_shader_parameter("waves", waves.get_texture())
	var mist_source := ShaderMaterial.new()
	mist_source.shader = MIST_FIELD
	var air := static_pass(landscape, "MistField", mist_source, Vector2i(256, 256))
	sky.set_shader_parameter("mist_field", air.get_texture())
	lake.set_shader_parameter("mist_field", air.get_texture())
	var peaks := ShaderMaterial.new()
	peaks.shader = MOUNTAINS
	var mountains := static_pass(landscape, "Mountains", peaks, Vector2i(3200, 832))
	var ranges := ShaderMaterial.new()
	ranges.shader = BOUNDS
	# Each row bounds four blocks of eight depth samples.
	var bounds := static_pass(mountains, "Bounds", ranges, Vector2i(ELEVATION_SIZE.x, 6))
	var relief := ShaderMaterial.new()
	relief.shader = ELEVATION
	var elevation := static_pass(bounds, "Elevation", relief, ELEVATION_SIZE)
	var trees := ShaderMaterial.new()
	trees.shader = PINES
	var pines := static_pass(landscape, "Pines", trees, Vector2i(960, 1152))
	# Resolve the illuminated hemisphere once. Only the soft atmospheric
	# scattering around it varies with weather and time.
	var lunar := ShaderMaterial.new()
	lunar.shader = MOON
	var moon := static_pass(landscape, "Moon", lunar, Vector2i(384, 384))
	var surface := ShaderMaterial.new()
	surface.shader = LUNAR_TERRAIN
	var terrain := static_pass(moon, "LunarTerrain", surface, Vector2i(640, 640))
	# Noise is the deepest child so all passes can read it on the first frame.
	var random_cells := ShaderMaterial.new()
	random_cells.shader = NOISE_GRID
	var grid := static_pass(elevation, "NoiseGrid", random_cells, Vector2i(512, 512))
	for layer: ShaderMaterial in [relief, peaks, trees, surface, mist_source, sky, lake, overlay]:
		layer.set_shader_parameter("noise_grid", grid.get_texture())
	lunar.set_shader_parameter("terrain", terrain.get_texture())
	sky.set_shader_parameter("lunar_surface", moon.get_texture())
	overlay.set_shader_parameter("lunar_surface", moon.get_texture())
	add_spruces(pines, grid.get_texture())
	ranges.set_shader_parameter("elevation", elevation.get_texture())
	peaks.set_shader_parameter("bounds", bounds.get_texture())
	peaks.set_shader_parameter("elevation", elevation.get_texture())
	sky.set_shader_parameter("mountains", mountains.get_texture())
	overlay.set_shader_parameter("mountains", mountains.get_texture())
	overlay.set_shader_parameter("pines", pines.get_texture())
	var surfaces: Array[SubViewport] = [mountains, pines, moon, waves, air]
	RenderingServer.frame_post_draw.connect(release_landform_sources.bind(grid, surfaces), CONNECT_ONE_SHOT)
	pass


## Keep only the finished surfaces after the first draw. This also releases
## both height fields, the ridge bounds and the instanced branches.
func release_landform_sources(grid: SubViewport, surfaces: Array[SubViewport]) -> void:
	# Keep the noise source alive when its temporary parent is freed.
	grid.reparent(landscape, false)
	for surface: SubViewport in [grid] + surfaces:
		surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for builder in surface.get_children():
			builder.queue_free()
	pass


## One instanced draw for both groves. The vertex shader projects the trunk,
## boughs and sprays of each spruce into the static shoreline pass.
func add_spruces(coast: SubViewport, grid: ViewportTexture) -> void:
	var needles := ShaderMaterial.new()
	needles.shader = BRANCHES
	needles.set_shader_parameter("noise_grid", grid)
	needles.set_shader_parameter("trees", PackedVector4Array(SPRUCES))
	needles.set_shader_parameter("branching", Vector2i(BOUGHS, SPRAYS))
	needles.set_shader_parameter("field_size", Vector2(coast.size))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = QuadMesh.new()
	batch.instance_count = SPRUCES.size() * (1 + BOUGHS * SPRAYS)
	# Upload identity transforms in one buffer. The shader places each quad by ID.
	var transforms := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0])
	var length := batch.instance_count * transforms.size()
	while transforms.size() < length:
		transforms.append_array(transforms.duplicate())
	transforms.resize(length)
	batch.buffer = transforms
	batch.custom_aabb = AABB(Vector3.ZERO, Vector3(coast.size.x, coast.size.y, 1.0))
	var grove := MultiMeshInstance2D.new()
	grove.name = "Spruces"
	grove.multimesh = batch
	grove.material = needles
	grove.z_index = -1
	coast.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	coast.add_child(grove)
	pass


func static_pass(parent: SubViewport, pass_name: String, shader_material: ShaderMaterial, dimensions: Vector2i) -> SubViewport:
	var target := create_pass(parent, pass_name, shader_material)
	target.size = dimensions
	target.render_target_update_mode = SubViewport.UPDATE_ONCE
	return target


## Godot renders children first. Single-layer passes cover every pixel without blending,
## so the previous frame needs no clear and remains usable between updates.
func create_pass(parent: Node, pass_name: String, shader_material: ShaderMaterial) -> SubViewport:
	var target := SubViewport.new()
	target.name = pass_name
	target.disable_3d = true
	target.gui_disable_input = true
	target.transparent_bg = true
	target.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(target)
	var canvas := ColorRect.new()
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.material = shader_material
	target.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return target


func on_resized() -> void:
	if landscape == null or size.x <= 0.0 or size.y <= 0.0:
		return
	render_delay = 0.0
	var aspect := size.x / size.y
	var water_rows := maxi(1, roundi(size.y * (1.0 - SHORE_LINE)))
	var water_span := water_rows / size.y
	var rows := mini(water_rows, MAX_WATER_ROWS)
	var width := animated_width(aspect, rows)
	landscape.size = Vector2i(width, maxi(2, roundi(width * SHORE_LINE / aspect)))
	scenery.size = landscape.size + Vector2i(0, rows)
	var split := float(landscape.size.y) / scenery.size.y
	# When the animated layers are smaller than the display, restore the
	# terrain, lunar relief and bright star cores at the output resolution.
	var detail := clampf(size.x / width - 1.0, 0.0, 0.8)
	for layer: ShaderMaterial in [sky, lake, overlay]:
		layer.set_shader_parameter("view_aspect", aspect)
		layer.set_shader_parameter("detail", detail)
	for layer: ShaderMaterial in [lake, overlay]:
		layer.set_shader_parameter("water_span", water_span)
		layer.set_shader_parameter("split", split)
	pass


## The landscape is drawn twice, water only once. Keep one sample per water
## row through 4K. Solve 2 * shore / aspect * width² + rows * width <= budget,
## allowing one extra row for rounding the two landscape heights.
func animated_width(aspect: float, water_rows: int) -> int:
	var width := mini(roundi(size.x), MAX_VIEW_WIDTH)
	width = mini(width, roundi(sqrt(MAX_SCENE_PIXELS * aspect)))
	var factor := 2.0 * SHORE_LINE / aspect
	var rows := water_rows + 1.0
	var limit := 2.0 * MAX_ANIMATED_PIXELS / (rows + sqrt(rows * rows + 4.0 * factor * MAX_ANIMATED_PIXELS))
	return maxi(2, mini(width, floori(limit)))


func on_theme_changed() -> void:
	render_delay = 0.0
	var dawn := ThemeColor.is_light_theme()
	overlay.set_shader_parameter("paper", Colors.app_background)
	for layer: ShaderMaterial in [sky, lake, overlay]:
		layer.set_shader_parameter("dawn", dawn)
	pass


func fade_in_seconds() -> float:
	return 0.85


func fade_out_seconds() -> float:
	return 1.05


func on_agent_start(_session_id: int) -> void:
	render_delay = 0.0
	stars.clear()
	activity = 0.0
	radiance = 0.0
	mist = 0.0
	thinking = 0.0
	pulse = 0.0
	ember = 0.0
	breeze = 0.0
	pass


func on_turn_start(_session_id: int) -> void:
	breeze = 1.0
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length())
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		thinking = minf(1.0, thinking + 5.0 * energy)
	else:
		activity = minf(1.0, activity + 1.5 * energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pulse = 1.0
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	add_star(session_id, tool_call_id, tool_name)
	pass


func add_star(session_id: int, key: String, tool_name: String) -> ToolStar:
	if stars.size() == MAX_STARS:
		stars.pop_front()
	var star := ToolStar.new()
	star.session = session_id
	star.key = key
	var anchor := tool_anchor("%d/%s/%s" % [session_id, key, tool_name])
	star.origin = Vector2(0.26 + anchor.x * 0.7, 0.36 * anchor.y)
	stars.append(star)
	return star


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	for star in stars:
		if star.session == session_id and star.key == tool_call_id and star.flight < 0.0:
			launch(star, result.is_error)
			return
	launch(add_star(session_id, tool_call_id, tool_name), result.is_error)
	pass


func launch(star: ToolStar, failed: bool) -> void:
	star.flight = 0.0
	star.failed = failed
	if failed:
		ember = 1.0
	pass


func on_session_detached(session_id: int) -> void:
	for star in stars:
		if star.session == session_id and star.flight < 0.0:
			launch(star, false)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if is_user_stop(error_message):
		return
	activity = 1.0
	if pulse < 0.08:
		pulse = 1.0
	thinking = 0.0
	if not error_message.is_empty():
		ember = 1.0
	for star in stars:
		if star.flight < 0.0:
			launch(star, not error_message.is_empty())
	if is_inside_tree():
		# VisualControl owns the fade and guards against a new run during this await.
		await get_tree().create_timer(RELEASE_SECONDS).timeout
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		render_delay = 0.0
		return
	advance(minf(delta, 0.1))
	if not frame_due(delta, get_window().has_focus()):
		return
	render_scenery()
	pass


## Throttle the two offscreen passes together. UI compositing still runs at the
## window's native refresh rate. Keep the fractional delay across frames so
## a 144 Hz display can still render 60 distinct frames per second.
func frame_due(delta: float, focused: bool) -> bool:
	var interval := ACTIVE_INTERVAL if focused else BACKGROUND_INTERVAL
	if render_delay > 0.0 and render_delay <= interval:
		render_delay -= delta
		if render_delay > 0.00001:
			return false
	# Drop missed frames after a stall instead of trying to catch up.
	render_delay = interval + render_delay if -interval < render_delay and render_delay < 0.0 else interval
	return true


func render_scenery() -> void:
	# Blend the two accumulated clocks so a gust changes the speed
	# without shifting the position of the plumes.
	var mist_time := lerpf(elapsed, wind, 0.19)
	sky.set_shader_parameter("mist_time", mist_time)
	lake.set_shader_parameter("mist_time", mist_time)
	overlay.set_shader_parameter("time_s", elapsed)
	overlay.set_shader_parameter("wind", wind)
	overlay.set_shader_parameter("mist", mist)
	lake.set_shader_parameter("time_s", elapsed)
	lake.set_shader_parameter("wind", wind)
	lake.set_shader_parameter("mist", mist)
	sky.set_shader_parameter("time_s", elapsed)
	sky.set_shader_parameter("wind", wind)
	sky.set_shader_parameter("radiance", radiance)
	sky.set_shader_parameter("mist", mist)
	sky.set_shader_parameter("pulse", pulse)
	sky.set_shader_parameter("ember", ember)
	sky.set_shader_parameter("star_count", stars.size())
	for i in range(stars.size()):
		var star := stars[i]
		star_data[i] = Vector4(star.origin.x, star.origin.y, star.flight, float(star.failed))
	if not stars.is_empty():
		sky.set_shader_parameter("tool_stars", star_data)
	# Keep events in sync during layout or minimization, without scheduling
	# any GPU work until there is a visible surface to draw into.
	if size.x > 0.0 and size.y > 0.0 and get_window().mode != Window.MODE_MINIMIZED:
		landscape.render_target_update_mode = SubViewport.UPDATE_ONCE
		scenery.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func advance(delta: float) -> void:
	elapsed += delta
	wind += delta * (0.85 + 0.54 * radiance + 0.44 * breeze)
	breeze = move_toward(breeze, 0.0, delta * 0.4)
	radiance = lerpf(radiance, activity, 1.0 - exp(-2.2 * delta))
	mist = lerpf(mist, thinking, 1.0 - exp(-1.5 * delta))
	activity = move_toward(activity, 0.0, delta * 0.055)
	thinking = move_toward(thinking, 0.0, delta * 0.24)
	pulse = move_toward(pulse, 0.0, delta / RELEASE_SECONDS)
	ember = move_toward(ember, 0.0, delta * 0.42)
	for i in range(stars.size() - 1, -1, -1):
		var star := stars[i]
		if star.flight >= 0.0:
			star.flight += delta / FLIGHT_SECONDS
			if star.flight >= 1.0:
				stars.remove_at(i)
	pass
