extends TextureRect

## The nocturne is drawn between the keyboard and the bottom of the score.
## Render the whale in its own small orthographic world, then light the sky
## around its actual silhouette. The final stage reflects the whole score.
const WHALE := preload("whale.gdshader")
const SKY := preload("sky.gdshader")
const HORIZON := 0.785
const SURFACE := HORIZON + 0.063
const SPLASH_COUNT := 8
const DROPLETS := 49
const WHALE_FRAME := Vector2(1.24, 0.84)
const WHALE_LIMIT := 1440.0
const PARTS := 5
const SAMPLE_GRID := Vector2i(168, 114)
const NOISE_SIDE := 256

var ocean := SubViewport.new()
var animal := MultiMeshInstance3D.new()
var lens := Camera3D.new()
var skin := ShaderMaterial.new()
var wake := MultiMeshInstance2D.new()
var threads := ShaderMaterial.new()
var spray := MultiMeshInstance2D.new()
var droplets := ShaderMaterial.new()
var splashes := PackedVector4Array()
var splash_cursor := 0
var splash_until := 0.0
var shoal := MultiMeshInstance2D.new()
var plankton := ShaderMaterial.new()
var sky := ShaderMaterial.new()
var length := 1.0
var in_app := false
var center := Vector2.ZERO
var moon := Vector2.ZERO
var current := 0.0
var stage_paint: ShaderMaterial
var paints: Array[ShaderMaterial] = [sky, skin, plankton, threads, droplets]


func _init(composite: ShaderMaterial) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage_paint = composite
	skin.shader = WHALE
	sky.shader = SKY
	ocean.name = "Humpback"
	ocean.transparent_bg = true
	ocean.gui_disable_input = true
	ocean.own_world_3d = true
	ocean.msaa_3d = Viewport.MSAA_2X
	ocean.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	ocean.positional_shadow_atlas_size = 0
	add_child(ocean)
	lens.projection = Camera3D.PROJECTION_ORTHOGONAL
	lens.size = WHALE_FRAME.y
	lens.position.z = 1.5
	lens.far = 3.0
	ocean.add_child(lens)
	animal.multimesh = build_whale()
	animal.material_override = skin
	animal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean.add_child(animal)
	texture = ocean.get_texture()
	material = sky
	threads.shader = preload("fluke_wake.gdshader")
	wake.multimesh = build_quads(2, 127)
	wake.material = threads
	wake.show_behind_parent = true
	add_child(wake)
	droplets.shader = preload("splash.gdshader")
	droplets.set_shader_parameter(&"surface_y", SURFACE)
	droplets.set_shader_parameter(&"droplets", DROPLETS)
	spray.multimesh = build_quads(SPLASH_COUNT * DROPLETS)
	spray.material = droplets
	add_child(spray)
	reset()
	plankton.shader = preload("shoal.gdshader")
	plankton.set_shader_parameter(&"silhouette", texture)
	shoal.multimesh = sample_grid()
	shoal.material = plankton
	add_child(shoal)
	paints.append(stage_paint)
	var noise := make_grain()
	for paint in paints:
		paint.set_shader_parameter(&"grain", noise)
	threads.set_shader_parameter(&"horizon", HORIZON)
	for paint in [sky, plankton]:
		paint.set_shader_parameter(&"whale_frame", WHALE_FRAME)
		paint.set_shader_parameter(&"horizon", HORIZON)
	pass


## Every patch is a closed ring sweep. Its vertex program shapes one trunk,
## two long pectorals and two flukes using the same swimming spine.
func build_whale() -> MultiMesh:
	var grid := QuadMesh.new()
	grid.subdivide_width = 111
	grid.subdivide_depth = 55
	var whale := MultiMesh.new()
	whale.transform_format = MultiMesh.TRANSFORM_3D
	whale.mesh = grid
	whale.instance_count = PARTS
	for index in PARTS:
		whale.set_instance_transform(index, Transform3D.IDENTITY)
	whale.custom_aabb = AABB(Vector3(-0.7, -0.55, -0.6), Vector3(1.4, 1.1, 1.2))
	return whale


func build_quads(count: int, subdivisions: int = 0) -> MultiMesh:
	var strip := QuadMesh.new()
	strip.subdivide_width = subdivisions
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.mesh = strip
	mesh.instance_count = count
	for i in mesh.instance_count:
		mesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
	return mesh


func sample_grid() -> MultiMesh:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.use_custom_data = true
	mesh.mesh = QuadMesh.new()
	mesh.instance_count = SAMPLE_GRID.x * SAMPLE_GRID.y
	var rng := RandomNumberGenerator.new()
	rng.seed = 5193
	for i in mesh.instance_count:
		var x := (i % SAMPLE_GRID.x + rng.randf()) / SAMPLE_GRID.x
		var y := (i / SAMPLE_GRID.x + rng.randf()) / SAMPLE_GRID.y
		mesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
		mesh.set_instance_custom_data(i, Color(x, y, rng.randf(), rng.randf()))
	return mesh


## A tiny repeatable, mipmapped noise tile keeps the marbling, mist and
## water continuous during a pause, window resize or instant replay.
func make_grain() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8156
	var values := PackedInt32Array()
	values.resize(NOISE_SIDE * NOISE_SIDE / 4)
	for i in values.size():
		values[i] = rng.randi()
	var tile := Image.create_from_data(NOISE_SIDE, NOISE_SIDE, false, Image.FORMAT_R8, values.to_byte_array())
	tile.generate_mipmaps()
	return ImageTexture.create_from_image(tile)


func place(origin: Vector2, extent: Vector2, viewport_height: float, embedded: bool) -> void:
	position = origin
	size = extent
	in_app = embedded
	length = minf(extent.x * (0.404 if in_app else 0.455), extent.y * 1.09)
	var resolution := minf(WHALE_LIMIT / WHALE_FRAME.x, maxf(96.0, length * 1.22))
	ocean.size = Vector2i((WHALE_FRAME * resolution).ceil())
	shoal.multimesh.custom_aabb = AABB(Vector3(0.0, 0.0, -1.0), Vector3(size.x, size.y, 2.0))
	wake.multimesh.custom_aabb = shoal.multimesh.custom_aabb
	spray.multimesh.custom_aabb = shoal.multimesh.custom_aabb
	droplets.set_shader_parameter(&"span", extent)
	for paint in [sky, plankton, threads]:
		paint.set_shader_parameter(&"span", extent)
	stage_paint.set_shader_parameter(&"sea_level", (origin.y + extent.y * HORIZON) / maxf(viewport_height, 1.0))
	stage_paint.set_shader_parameter(&"span", extent)
	pass


func sync_palette(accent: Color, gold: Color) -> void:
	var ink := VisualColor.appearance_color(accent, 0.055, 0.88)
	for paint in paints:
		paint.set_shader_parameter(&"daylight", ThemeColor.is_light_theme())
		paint.set_shader_parameter(&"lagoon", Vector3(ink.r, ink.g, ink.b))
		paint.set_shader_parameter(&"amber", Vector3(gold.r, gold.g, gold.b))
	pass


func set_finale(ink: Color) -> void:
	for paint in paints:
		paint.set_shader_parameter(&"finale", Vector3(ink.r, ink.g, ink.b))
	pass


func reset() -> void:
	splash_cursor = 0
	splash_until = 0.0
	splashes.resize(SPLASH_COUNT)
	splashes.fill(Vector4.ZERO)
	droplets.set_shader_parameter(&"splashes", splashes)
	spray.visible = false
	pass


func breach(x: float, now: float, weight: float, phase: float) -> void:
	splashes[splash_cursor] = Vector4(x, now, weight, phase)
	splash_cursor = (splash_cursor + 1) % SPLASH_COUNT
	splash_until = now + 1.28
	droplets.set_shader_parameter(&"splashes", splashes)
	pass


func advance(now: float, motion: float, swell: float, resolve: float, strikes: PackedVector4Array) -> void:
	visible = resolve < 1.0
	shoal.visible = now < 1.68 or resolve > 0.0
	spray.visible = now < splash_until and resolve < 0.39
	if not visible:
		stage_paint.set_shader_parameter(&"resolve", 1.0)
		return
	var emerge := smoothstep(0.0, 2.95, now)
	var drift := 0.5 + 0.5 * sin(motion * 0.34 - 1.23)
	current = length * (0.87 + 0.095 * emerge + 0.035 * swell)
	# Leave the beginning of each chat line clear. Pan the composition
	# toward the treble keys without moving the keys or the impact lanes.
	var pan := 0.067 if in_app else 0.0
	center.x = size.x * (0.535 + 0.085 * drift + 0.025 * emerge + pan)
	center.y = size.y * (0.501 + 0.037 * cos(motion * 0.77) + 0.087 * (1.0 - emerge) - 0.06 * resolve)
	moon = size * Vector2(0.787 + 0.71 * pan + 0.012 * sin(motion * 0.25), 0.396 + 0.09 * (1.0 - emerge))
	var pose := Vector3(center.x, center.y, current)
	for paint in [sky, plankton, threads]:
		paint.set_shader_parameter(&"whale", pose)
	sky.set_shader_parameter(&"moon", moon)
	skin.set_shader_parameter(&"projection", Vector2(center.x, current) / size.x)
	stage_paint.set_shader_parameter(&"moon_x", moon.x / size.x)
	for paint in paints:
		paint.set_shader_parameter(&"clock", now)
		paint.set_shader_parameter(&"motion", motion)
		paint.set_shader_parameter(&"swell", swell)
		paint.set_shader_parameter(&"resolve", resolve)
		paint.set_shader_parameter(&"strikes", strikes)
	pass
