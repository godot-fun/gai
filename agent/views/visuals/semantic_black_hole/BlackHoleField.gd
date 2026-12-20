extends TextureRect

## A private canvas keeps the lens and bloom independent of the chat behind it.
## Its coordinates and all orbital distances use the short side of the canvas as one unit.
const DIR := "res://agent/views/visuals/semantic_black_hole/"
const DISK := preload(DIR + "SemanticBlackHole.gdshader")
const LIGHT := preload(DIR + "BlackHoleLight.gdshader")
const MATTER := preload(DIR + "SemanticMatter.gdshader")
const COMPOSITE := preload(DIR + "BlackHoleComposite.gdshader")
const GRAIN_COUNT := 24576 + 3 * 512 # Dust and three concurrent return paths.
const CHARACTERS := "空星云光引力场语意流影时序弦∞λΣΔΩπθφαβημψ0123456789{}[]<>@#$=+/ABCDEF"
const MAX_PIXELS := 3840 * 2160
const MAX_EDGE := 8192
const PARKED_SIZE := Vector2i(2, 2)
const RAYS := 512
const HALF_TURN_STEPS := 128
const CRITICAL_IMPACT := 2.598076211 # 3 sqrt(3) / 2, in Schwarzschild radii

static var ray_table: ImageTexture
static var grains: ImageTexture
static var glyphs: ImageTexture
static var batch: MultiMesh

var stage := SubViewport.new()
var disk := ShaderMaterial.new()
var light := ShaderMaterial.new()
var matter := ShaderMaterial.new()
var particles := MultiMeshInstance2D.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.size = PARKED_SIZE
	stage.disable_3d = true
	stage.gui_disable_input = true
	stage.transparent_bg = true
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	if ray_table == null:
		ray_table = ImageTexture.create_from_image(trace_rays())
		grains = ImageTexture.create_from_image(noise_tile())
		glyphs = ImageTexture.create_from_image(GlyphAtlas.build(Fonts.medium(), CHARACTERS, 16, 40, 32, 6503))
	disk.shader = DISK
	disk.set_shader_parameter("rays", ray_table)
	disk.set_shader_parameter("grains", grains)
	add_layer(disk)
	add_matter()
	light.shader = LIGHT
	light.set_shader_parameter("grains", grains)
	add_layer(light)
	var overlay := ShaderMaterial.new()
	overlay.shader = COMPOSITE
	material = overlay
	texture = stage.get_texture()
	resized.connect(update_stage)
	visibility_changed.connect(update_stage)
	sync_palette()
	update_stage()
	pass


func add_layer(shader: ShaderMaterial) -> void:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = shader
	stage.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


## All orbits are evaluated from the instance ID in the vertex shader. No per-frame
## particle allocations or uploads, even during a burst of streaming events.
func add_matter() -> void:
	if batch == null:
		batch = MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_2D
		batch.mesh = QuadMesh.new()
		batch.instance_count = GRAIN_COUNT
		for i in GRAIN_COUNT:
			batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
	particles.multimesh = batch
	matter.shader = MATTER
	matter.set_shader_parameter("glyphs", glyphs)
	particles.material = matter
	stage.add_child(particles)
	pass


func update_stage() -> void:
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		stage.size = PARKED_SIZE
		return
	var scale_limit := minf(sqrt(MAX_PIXELS / (size.x * size.y)), MAX_EDGE / maxf(size.x, size.y))
	stage.size = Vector2i((size * minf(1.0, scale_limit)).round()).maxi(2)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	set_uniform(&"extent", size / minf(size.x, size.y))
	particles.position = Vector2(stage.size) * 0.5
	matter.set_shader_parameter("span", float(mini(stage.size.x, stage.size.y)))
	pass


func sync_palette() -> void:
	set_uniform(&"accent_color", VisualColor.neon_color(ThemeColor.accent_theme_color()))
	set_uniform(&"success_color", VisualColor.neon_color(Colors.success))
	set_uniform(&"error_color", VisualColor.neon_color(Colors.error))
	light.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	pass


func set_uniform(key: StringName, value: Variant) -> void:
	disk.set_shader_parameter(key, value)
	light.set_shader_parameter(key, value)
	matter.set_shader_parameter(key, value)
	pass


## Integrate the null orbit u'' + u = 1.5 u² once, where u is inverse distance.
## Each column is a ray from infinity, each row a swept angle. The nonlinear spacing
## concentrates rays at the shadow edge, where a small offset can add an entire orbit.
static func trace_rays() -> Image:
	var steps := HALF_TURN_STEPS * 3
	var samples := PackedFloat32Array()
	samples.resize(RAYS * (steps + 1))
	var step := PI / HALF_TURN_STEPS
	for column in RAYS:
		var d := 2.0 * (column + 0.5) / RAYS - 1.0
		var impact := CRITICAL_IMPACT * maxf(0.01, 1.0 + d * absf(d) / (1.0 - d * d))
		var previous := -sin(step) / impact
		var u := 0.0
		for row in range(1, steps + 1):
			var next := 2.0 * u - previous + step * step * u * (1.5 * u - 1.0)
			previous = u
			u = clampf(next, 0.0, 1.0)
			samples[row * RAYS + column] = u
			if u <= 0.0:
				break
	return Image.create_from_data(RAYS, steps + 1, false, Image.FORMAT_RF, samples.to_byte_array())


## Independent channels for gas, filament and spark detail. Filtering the tile's
## mip levels keeps the compressed second image of the disk stable at small sizes.
static func noise_tile() -> Image:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6629
	var data := PackedInt32Array()
	data.resize(64 * 64)
	for i in data.size():
		data[i] = rng.randi()
	var tile := Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, data.to_byte_array())
	tile.generate_mipmaps()
	return tile
