extends ColorRect

## One leaf of the handscroll. Plates are loaded before insertion so switching
## seasons never exposes a half-loaded scene. UV placements are also used by
## the airborne petals to start at a real twig, including after a resize.
enum { SPRING, SUMMER, AUTUMN, WINTER }

const SECONDS := 36.0
const SCROLL := preload("Scroll.gdshader")
const FOLDER := "res://agent/views/visuals/ink_landscape/"
const CHANNELS := [&"ranges", &"shore", &"bough", &"titles"]
const PLATES := [
	["Hills.png", "WillowBridge.webp", "Apricot.webp", "Titles.png"],
	["Ranges.png", "Cliff.png", "Pine.png", "Titles.png"],
	["Hills.png", "Pagoda.webp", "Maple.webp", "Titles.png"],
	["SnowRidge.png", "SnowHut.png", "Maple.webp", "Titles.png"],
]
# The plate anchors are the points on each shore that meet the water.
const SHORE_ANCHOR: Array[Vector2] = [Vector2(0.976, 0.744), Vector2(0.923, 0.924), Vector2(0.91, 0.928), Vector2(0.989, 0.844)]
const WATERLINE: Array[float] = [0.735, 0.773, 0.752, 0.77]
const BOUGH_FOOT: Array[float] = [0.905, 0.891, 0.91, 0.91]
const SUN: Array[Vector2] = [Vector2(0.414, 0.225), Vector2(0.389, 0.214), Vector2(0.408, 0.272), Vector2(0.52, 0.248)]
const TITLE: Array[Vector2] = [Vector2(0.066, 0.071), Vector2(0.635, 0.096), Vector2(0.331, 0.092), Vector2(0.901, 0.083)]

var wash := ShaderMaterial.new()
var age := 0.0
var season := SUMMER
var branches := Rect2()
var sun: Vector2 = SUN[SUMMER]
var sun_radius := 0.047


func _init() -> void:
	wash.shader = SCROLL
	material = wash
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	pass


static func load_plates(index: int) -> Array[Texture2D]:
	var plates: Array[Texture2D] = []
	for file: String in PLATES[index]:
		var plate := await ResourceHelper.async_load(FOLDER + file) as Texture2D
		if plate == null:
			return []
		plates.append(plate)
	return plates


func paint(index: int, plates: Array[Texture2D]) -> void:
	season = index
	for i in range(CHANNELS.size()):
		wash.set_shader_parameter(CHANNELS[i], plates[i])
	wash.set_shader_parameter("season", season)
	wash.set_shader_parameter("shore_line", WATERLINE[season])
	wash.set_shader_parameter("shore_foot", SHORE_ANCHOR[season].y)
	wash.set_shader_parameter("bough_foot", BOUGH_FOOT[season])
	palette()
	fit(size)
	visible = true
	pass


func palette() -> void:
	wash.set_shader_parameter("night", ThemeColor.is_dark_theme())
	wash.set_shader_parameter("paper_colour", Colors.app_background)
	pass


func fit(canvas: Vector2) -> void:
	var extent := canvas.max(Vector2.ONE)
	var aspect := extent.x / extent.y
	var wide := smoothstep(0.59, 1.76, aspect)
	var far_height := lerpf(0.418, 0.56, wide)
	var shore_size := Vector2(clampf(0.917 / aspect, 0.27, 0.73), 0.738)
	var bough_size := Vector2(clampf(0.627 / aspect, 0.193, 0.418), minf(0.418, 0.306 * aspect))
	sun = SUN[season]
	sun_radius = (0.058 if season == AUTUMN else 0.047) * minf(1.0, aspect * 1.34)
	var title: Vector2 = TITLE[season]
	var anchor: Vector2 = SHORE_ANCHOR[season]
	match season:
		SPRING:
			far_height = lerpf(0.374, 0.485, wide)
			shore_size.x = clampf(0.86 / aspect, 0.225, 0.83)
			shore_size.y = minf(0.595, shore_size.x * aspect * 0.67)
			anchor.x -= 0.105 * (1.0 - wide)
			bough_size = Vector2(clampf(0.66 / aspect, 0.195, 0.454), minf(0.44, 0.315 * aspect))
		SUMMER:
			shore_size.y = lerpf(0.535, 0.738, smoothstep(0.51, 1.22, aspect))
			title.x -= 0.041 * (1.0 - wide)
		AUTUMN:
			far_height = lerpf(0.351, 0.437, wide)
			shore_size.x = clampf(1.02 / aspect, 0.295, 0.85)
			shore_size.y = minf(0.70, 0.14 + shore_size.x * aspect * 0.66)
			bough_size.x = clampf(0.543 / aspect, 0.167, 0.451)
			bough_size.y = minf(0.96, bough_size.x * 1.55 * aspect)
			# Keep a strip of sky between the sun and the lowest maple tips.
			var edge := 0.95 * bough_size.x + sun_radius / aspect + 0.028
			sun.x = lerpf(sun.x, maxf(sun.x, edge), smoothstep(0.64, 0.94, aspect))
		WINTER:
			far_height = lerpf(0.539, 0.702, wide)
			shore_size.x = clampf(0.766 / aspect, 0.22, 0.78)
			shore_size.y = minf(0.53, shore_size.x * aspect * 0.68)
			bough_size.x = clampf(0.51 / aspect, 0.149, 0.49)
			bough_size.y = minf(0.764, bough_size.x * 1.5 * aspect)
	# Autumn's branch overhangs from above. The reeds at the bottom of that
	# same plate are anchored separately to the water, and reappear in winter.
	var shore_origin := Vector2(1.0, WATERLINE[season]) - anchor * shore_size
	var bough_y := -0.009 if season == AUTUMN else 0.897 - bough_size.y * BOUGH_FOOT[season]
	branches = Rect2(Vector2(0.0, bough_y), bough_size)
	wash.set_shader_parameter("sun", sun)
	wash.set_shader_parameter("sun_radius", sun_radius)
	wash.set_shader_parameter("title_at", title)
	wash.set_shader_parameter("extent", extent)
	wash.set_shader_parameter("far_height", far_height)
	wash.set_shader_parameter("shore_rect", Vector4(shore_origin.x, shore_origin.y, shore_size.x, shore_size.y))
	wash.set_shader_parameter("bough_rect", Vector4(0.0, bough_y, bough_size.x, bough_size.y))
	pass


func twig(uv: Vector2) -> Vector2:
	var point := branches.position + branches.size * uv
	if season == AUTUMN:
		point.x = 1.0 - point.x
	return point
