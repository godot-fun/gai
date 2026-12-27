class_name TaiChiElementBackground
extends RefCounted

## Reuse the same transparent layer for the painted valley and eight elemental scenes.

const SHADER_PATH := "res://agent/views/visuals/tai_chi/TaiChiElementBackground.gdshader"

const INK_PATH := "res://agent/views/visuals/ink_landscape/"
## Indexed in trigram order. The carousel visits these in compass order.
const PAINTINGS := [
	"Isle.webp", "Lotus.webp", "Pagoda.webp", "SleepingRidge.webp",
	"Bamboo.webp", "Cliff.png", "SnowRidge.png", "Terraces.webp",
]

## Share one tile of independent samples. The GPU interpolates the four
## corners in one read, including in the large, rotating stellar cloud.
static var noise_tile: ImageTexture


static func grain_texture() -> ImageTexture:
	if noise_tile == null:
		const GRID_SIZE := 256
		var rng := RandomNumberGenerator.new()
		rng.seed = 771281
		var pixels := PackedByteArray()
		pixels.resize(GRID_SIZE * GRID_SIZE * 4)
		for i in GRID_SIZE * GRID_SIZE:
			pixels.encode_u32(i * 4, rng.randi())
		var image := Image.create_from_data(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RGBA8, pixels)
		noise_tile = ImageTexture.create_from_image(image)
	return noise_tile


var layer: ColorRect
var material: ShaderMaterial
var paintings: Dictionary[int, Texture2D] = {}
var current_painting := -1
var next_painting := -1
var horizon := 0.68


func create(parent: Control) -> void:
	layer = ColorRect.new()
	layer.name = "ElementBackground"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.color = Color.WHITE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.z_index = -3
	layer.visible = false
	material = ShaderMaterial.new()
	material.shader = load(SHADER_PATH) as Shader
	material.set_shader_parameter("noise_tile", grain_texture())
	layer.material = material
	parent.add_child(layer)
	load_plate("ranges", "Ranges.png")
	load_plate("temple", "Monastery.webp")
	load_plate("peach", "Peach.webp")
	load_plate("reeds", "Reeds.webp")
	pass


func load_plate(parameter: StringName, file: String) -> void:
	var texture := await ResourceHelper.async_load(INK_PATH + file) as Texture2D
	if is_instance_valid(layer) and texture != null:
		material.set_shader_parameter(parameter, texture)
	pass


## Keep only the visible painting and the next one. A delayed load may finish
## after a seek, reset or teardown, so check its slot again before binding it.
func prepare_painting(index: int) -> void:
	if paintings.has(index):
		return
	paintings[index] = null
	var texture := await ResourceHelper.async_load(INK_PATH + PAINTINGS[index]) as Texture2D
	if is_instance_valid(layer) and paintings.has(index):
		paintings[index] = texture
		if current_painting == index:
			material.set_shader_parameter("painting", texture)
		elif next_painting == index:
			material.set_shader_parameter("incoming", texture)
	pass


func show_painting(index: int) -> void:
	if current_painting == index:
		return
	current_painting = index
	material.set_shader_parameter("painting", paintings.get(index))
	var order := TaiChiHexagramCatalog.COMPASS_ORDER
	var slot := order.find(index)
	next_painting = order[slot + 1] if slot >= 0 and slot + 1 < order.size() else -1
	material.set_shader_parameter("incoming", paintings.get(next_painting))
	if index < 0:
		paintings.clear()
		return
	for previous in paintings.keys():
		if previous != index and previous != next_painting:
			paintings.erase(previous)
	prepare_painting(index)
	pass


func reset() -> void:
	if layer != null:
		layer.visible = false
		show_painting(-1)
	pass


func update(canvas_size: Vector2, time: float, lens: float, bagua: TaiChiBaguaFlow, carousel: TaiChiCarouselFlow,
		hexagrams: TaiChiHexagramFlow, divination: TaiChiDivinationFlow) -> void:
	if layer == null or material == null:
		return
	var order := TaiChiHexagramCatalog.COMPASS_ORDER
	var slot := carousel.painting_slot()
	var index: int = order[slot]
	var incoming: int = order[mini(slot + 1, order.size() - 1)]
	# Wait for the koi and the dial to settle before starting the first
	# upload. The island has 1.61 s of lead time and the bamboo has 3.6 s.
	var preload_scenery := carousel.elapsed >= carousel.INTRO_SECONDS * 0.5 and not carousel.finished()
	show_painting(index if preload_scenery else -1)
	if next_painting >= 0 and carousel.elapsed >= carousel.INTRO_SECONDS:
		prepare_painting(next_painting)
	layer.visible = time > 0.0 and minf(canvas_size.x, canvas_size.y) >= 180.0
	if not layer.visible:
		return
	var closing := divination.flight_progress()
	horizon = 0.68 + 0.08 * bagua.taiji_progress() * (1.0 - closing * 0.2) + 0.035 * sin(time * 0.15)
	material.set_shader_parameter("horizon", horizon)
	var dome := carousel.lotus_release() * 0.32 + 0.68 * smoothstep(0.0, 2.6, hexagrams.elapsed)
	var currents := (1.0 - carousel.taiji_opacity()) * (1.0 - smoothstep(0.0, 0.74, hexagrams.split_progress()))
	currents *= (1.0 - carousel.scenery_opacity()) * (1.0 - carousel.lotus_release())
	var halo := smoothstep(divination.PROMPT_SECONDS - 0.4, divination.PROMPT_SECONDS + 0.4, divination.elapsed)
	var bearing := divination.pointer_rotation() - PI * 0.5
	var side := minf(canvas_size.x, canvas_size.y)
	var radii := Vector2(TaiChiHexagramCatalog.hexagram_inner_ring_radius(side), TaiChiHexagramCatalog.hexagram_outer_ring_radius(side))
	material.set_shader_parameter("viewport_size", canvas_size)
	material.set_shader_parameter("lens", lens)
	material.set_shader_parameter("quote_y", TaiChiCarouselFlow.lake_quote_y(canvas_size))
	material.set_shader_parameter("quote_alpha", carousel.item_opacity())
	material.set_shader_parameter("wheel_radii", radii / side)
	material.set_shader_parameter("scroll_time", time)
	material.set_shader_parameter("spread", bagua.taiji_progress())
	material.set_shader_parameter("dial_reveal", bagua.frame_progress())
	var crossing := carousel.crossing_progress()
	var axis := TaiChiHexagramCatalog.compass_angle_from_trigram(index)
	axis += TAU / order.size() * smoothstep(0.14, 0.86, crossing)
	material.set_shader_parameter("active_axis", Vector2.from_angle(axis))
	material.set_shader_parameter("dome", dome)
	material.set_shader_parameter("weaving", hexagrams.progress())
	material.set_shader_parameter("spin", divination.spin_progress())
	material.set_shader_parameter("impact_time", divination.time_from_landing())
	material.set_shader_parameter("focus_point", divination.flight_position(side) / side)
	material.set_shader_parameter("ring_radius", TaiChiHexagramCatalog.hexagram_ring_radius(side) / side)
	material.set_shader_parameter("currents", currents)
	material.set_shader_parameter("bearing", Vector2.from_angle(bearing))
	material.set_shader_parameter("sweep", halo * (1.0 - smoothstep(0.0, 0.46, closing)))
	material.set_shader_parameter("closing", closing)
	material.set_shader_parameter("theme_tint", ThemeColor.accent_theme_color())
	material.set_shader_parameter("elapsed", carousel.carousel_time())
	material.set_shader_parameter("opacity", carousel.scenery_opacity())
	material.set_shader_parameter("item_phase", carousel.painting_phase())
	material.set_shader_parameter("crossing", crossing)
	material.set_shader_parameter("incoming_mode", carousel.background_effect(incoming))
	material.set_shader_parameter("incoming_color", carousel.background_color(incoming))
	material.set_shader_parameter("incoming_seed", carousel.background_seed(incoming))
	material.set_shader_parameter("accent_color", carousel.background_color(index))
	material.set_shader_parameter("dark_theme", 1.0 if ThemeColor.is_dark_theme() else 0.0)
	material.set_shader_parameter("effect_mode", carousel.background_effect(index))
	material.set_shader_parameter("seed", carousel.background_seed(index))
	pass
