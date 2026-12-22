extends ColorRect

## A leaf of the handscroll. The layouts are specified in painted coordinates.
## Figures and weather use the same placements as the fragment shader.
enum { SPRING, SUMMER, AUTUMN, WINTER, BAMBOO, LOTUS, PLUM, TEMPLE, MOON_RIVER, DESERT, SHU, JADE }

const SECONDS := 36.0
const SCROLL := preload("Scroll.gdshader")
const Breeze := preload("Breeze.gd")
const Lettering := preload("Lettering.gd")
const FOLDER := "res://agent/views/visuals/ink_landscape/"
const CHANNELS := [&"ranges", &"shore", &"bough", &"titles"]
const NAMES := ["杏花春雨", "松風飛瀑", "霜林晚渡", "寒江獨釣", "竹林聽雨", "荷塘月色", "孤山梅影", "深山古寺", "春江花月", "大漠孤煙", "蜀道行旅", "萬里江山"]
const PLATES := [
	["Hills.png", "WillowBridge.webp", "Apricot.webp", "Titles.png"],
	["Ranges.png", "Cliff.png", "Pine.png", "Titles.png"],
	["Hills.png", "Pagoda.webp", "Maple.webp", "Titles.png"],
	["SnowRidge.png", "SnowHut.png", "Maple.webp", "Titles.png"],
	["Hills.png", "Pavilion.webp", "Bamboo.webp", "GardenTitles.png"],
	["Hills.png", "Hills.png", "Lotus.webp", "GardenTitles.png"],
	["SnowRidge.png", "SnowHut.png", "Plum.webp", "GardenTitles.png"],
	["Ranges.png", "Monastery.webp", "Pine.png", "GardenTitles.png"],
	["Hills.png", "Pagoda.webp", "Peach.webp", "RoadTitles.png"],
	["Dunes.webp", "Dunes.webp", "Dunes.webp", "RoadTitles.png"],
	["Ranges.png", "PlankRoad.webp", "PlankRoad.webp", "RoadTitles.png"],
	["Ranges.png", "JadeRange.webp", "JadeRange.webp", "RoadTitles.png"],
]

# Registration marks on the original paintings. The shader samples the
# shoreline twice, once above water and once along a reflected ray.
const SHORE_ANCHOR: Array[Vector2] = [
	Vector2(0.976, 0.744), Vector2(0.923, 0.924), Vector2(0.91, 0.928), Vector2(0.989, 0.844),
	Vector2(1.0, 0.942), Vector2(1.0, 0.92), Vector2(0.989, 0.844), Vector2(0.995, 0.99),
	Vector2(0.91, 0.928), Vector2(1.0, 1.0), Vector2(0.989, 0.991), Vector2(1.0, 0.835),
]
const SHORE_LINE := [0.735, 0.785, 0.752, 0.783, 0.916, 0.624, 0.76, 1.0, 0.691, 1.0, 1.0, 0.759]
const BOUGH_FOOT := [0.905, 0.891, 0.91, 0.91, 0.916, 0.917, 1.0, 0.891, 1.0, 1.0, 0.891, 0.891]
const SUN: Array[Vector2] = [
	Vector2(0.432, 0.258), Vector2(0.347, 0.226), Vector2(0.412, 0.303), Vector2(0.54, 0.238),
	Vector2(0.542, 0.255), Vector2(0.664, 0.286), Vector2(0.312, 0.363), Vector2(0.301, 0.315),
	Vector2(0.592, 0.347), Vector2(0.31, 0.381), Vector2(0.389, 0.184), Vector2(0.64, 0.229),
]
const RADIUS := [0.036, 0.039, 0.065, 0.042, 0.041, 0.076, 0.06, 0.053, 0.086, 0.069, 0.039, 0.043]
const TITLE: Array[Vector2] = [
	Vector2(0.066, 0.071), Vector2(0.527, 0.083), Vector2(0.331, 0.092), Vector2(0.901, 0.083),
	Vector2(0.521, 0.079), Vector2(0.892, 0.101), Vector2(0.073, 0.106), Vector2(0.092, 0.092),
	Vector2(0.89, 0.074), Vector2(0.536, 0.082), Vector2(0.105, 0.068), Vector2(0.799, 0.073),
]

# x/y describe the direction in which the incoming ink spreads. For the
# circular moon washes z/w carry the centre, in normalized screen space.
var seam := Vector4(-1.0, 0.0, 0.0, 0.0)
var wash := ShaderMaterial.new()
var age := 0.0
var day_length := SECONDS
var season := SUMMER
var branches := Rect2()
var bank := Rect2()
var sun: Vector2 = SUN[SUMMER]
var noon: Vector2 = SUN[SUMMER]
var sun_radius := 0.047
var weather := Vector3.ZERO
var clock := 0.0
var breeze := 0.0
var stamp_at := Vector2.ZERO
var variant := 0.0
var river := 0.685
var near_line := 0.897


func _init() -> void:
	wash.shader = SCROLL
	material = wash
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	pass


static func load_plates(index: int) -> Array[Texture2D]:
	var plates: Array[Texture2D] = []
	for file: String in PLATES[index]:
		var slot: int = PLATES[index].find(file)
		if slot < plates.size():
			plates.append(plates[slot])
			continue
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
	wash.set_shader_parameter("pen", Lettering.paths(NAMES[season]))
	wash.set_shader_parameter("shore_line", SHORE_LINE[season])
	wash.set_shader_parameter("shore_foot", SHORE_ANCHOR[season].y)
	wash.set_shader_parameter("bough_foot", BOUGH_FOOT[season])
	palette()
	fit(size)
	visible = true
	pass


## Both sheets must evaluate the very same edge, including after a resize.
func choose_seam(previous: int) -> Vector4:
	if season == WINTER or season == PLUM:
		return Vector4(-0.21, 0.79, 0.0, 0.0)
	elif previous == WINTER or previous == PLUM:
		return Vector4(0.34, -0.66, 0.0, 0.0)
	elif season == AUTUMN:
		return Vector4(-0.61, 0.39, 0.0, 0.0)
	elif season == MOON_RIVER or season == LOTUS:
		return Vector4(0.0, 0.0, sun.x, sun.y)
	elif season == JADE or season == DESERT:
		return Vector4(0.95, -0.05, 0.0, 0.0)
	return Vector4(-1.0, 0.0, 0.0, 0.0)


func set_seam(value: Vector4) -> void:
	seam = value
	wash.set_shader_parameter("seam", seam)
	pass


## Distance in the direction of a passage. Match passing_mist for subjects
## outside the shader, with no small-scale noise on individual raindrops.
func distance_across(point: Vector2, aspect: float) -> float:
	if seam.z > 0.0:
		var center := Vector2(seam.z, seam.w)
		var bound := center.max(Vector2.ONE - center)
		var scale_by := Vector2(aspect, 1.0)
		return ((point - center) * scale_by).length() / (bound * scale_by).length()
	var axis := Vector2(seam.x, seam.y)
	return axis.dot(point) - minf(0.0, axis.x) - minf(0.0, axis.y)


func palette() -> void:
	wash.set_shader_parameter("night", ThemeColor.is_dark_theme())
	wash.set_shader_parameter("paper_colour", Colors.app_background)
	place_orb()
	pass


func has_vessel() -> bool:
	return season <= WINTER or season == MOON_RIVER or season == JADE


func time_of_day() -> float:
	return age * SECONDS / maxf(0.1, day_length)


func place_orb() -> void:
	var dusk := 0.083 if season == AUTUMN or season == DESERT else 0.046
	var offset := weather.x * 0.042 + dusk * weather.y
	if ThemeColor.is_dark_theme():
		offset = weather.x * 0.022 - 0.040 * weather.y
	elif season == LOTUS or season == MOON_RIVER:
		offset *= 0.28
	sun = noon + Vector2(0.0, offset)
	wash.set_shader_parameter("sun", sun)
	pass


func read_air(wind: float) -> void:
	clock = wind + 3.72 * variant
	weather = Breeze.weather(time_of_day(), variant * 6.5)
	breeze = Breeze.at(clock, Vector2(0.5, 0.67))
	place_orb()
	wash.set_shader_parameter("wind", clock)
	wash.set_shader_parameter("weather", weather)
	wash.set_shader_parameter("page_time", time_of_day())
	pass


func fit(canvas: Vector2) -> void:
	var extent := canvas.max(Vector2.ONE)
	var aspect := extent.x / extent.y
	var wide := smoothstep(0.59, 1.76, aspect)
	var portrait := 1.0 - smoothstep(0.48, 1.33, aspect)
	var far_height := lerpf(0.412, 0.56, wide)
	var shore_size := Vector2(clampf(0.917 / aspect, 0.27, 0.73), 0.738)
	var bough_size := Vector2(clampf(0.627 / aspect, 0.193, 0.418), minf(0.418, 0.306 * aspect))
	sun = SUN[season]
	sun_radius = RADIUS[season] * minf(1.0, aspect * 1.34)
	var title: Vector2 = TITLE[season]
	var anchor: Vector2 = SHORE_ANCHOR[season]
	river = 0.685
	near_line = 0.897
	var shore_start := Vector2(1.0, SHORE_LINE[season])
	var bough_start := Vector2.ZERO
	match season:
		SPRING:
			far_height = lerpf(0.374, 0.485, wide)
			shore_size.x = clampf(0.901 / aspect, 0.225, 0.83)
			shore_size.y = minf(0.625, shore_size.x * aspect * 0.67)
			anchor.x -= 0.105 * (1.0 - wide)
			bough_size = Vector2(clampf(0.66 / aspect, 0.195, 0.454), minf(0.44, 0.315 * aspect))
		SUMMER:
			# Give the mountains their whole height. Push the pine and
			# fisherman downstage to make the thread of waterfall look large.
			far_height = lerpf(0.48, 0.645, wide)
			shore_size.x = clampf(1.093 / aspect, 0.28, 0.765)
			shore_size.y = lerpf(0.597, 0.883, smoothstep(0.51, 1.22, aspect))
			title.x -= 0.04 * (1.0 - wide)
		AUTUMN:
			far_height = lerpf(0.351, 0.437, wide)
			shore_size.x = clampf(1.02 / aspect, 0.295, 0.85)
			shore_size.y = minf(0.70, 0.14 + shore_size.x * aspect * 0.66)
			bough_size.x = clampf(0.543 / aspect, 0.167, 0.451)
			bough_size.y = minf(0.96, bough_size.x * 1.55 * aspect)
			bough_start.y = -0.009
			var edge := 0.95 * bough_size.x + sun_radius / aspect + 0.028
			sun.x = lerpf(sun.x, maxf(sun.x, edge), smoothstep(0.64, 0.94, aspect))
		WINTER:
			river = 0.704
			far_height = lerpf(0.536, 0.693, wide)
			shore_size.x = clampf(0.766 / aspect, 0.22, 0.78)
			shore_size.y = minf(0.53, shore_size.x * aspect * 0.68)
			bough_size.x = clampf(0.416 / aspect, 0.13, 0.39)
			bough_size.y = minf(0.734, bough_size.x * 1.5 * aspect)
		BAMBOO:
			river = 0.941
			far_height = 0.54
			shore_size = Vector2(clampf(1.49 / aspect, 0.54, 1.10), lerpf(0.69, 1.0, wide))
			# A portrait uses a closer view of the garden. Keep the tiled
			# roof broad and reserve the sky above it for the bamboo tips.
			shore_size += Vector2(0.547, -0.134) * portrait
			shore_start.x = shore_size.x - 0.192 * portrait
			bough_size = Vector2(clampf(0.756 / aspect, 0.25, 0.59) + 0.47 * portrait, 1.085)
			bough_start = Vector2(1.0 - bough_size.x * 0.986, -0.014)
			title.x = lerpf(0.19, 0.51, wide) - 0.087 * portrait
			title.y = lerpf(0.045, 0.079, wide)
		LOTUS:
			river = 0.543
			near_line = 0.857
			far_height = 0.304
			shore_size = Vector2(0.8, 0.31)
			bough_size.x = clampf(1.04 / aspect, 0.33, 0.831)
			bough_size.y = clampf(bough_size.x * aspect * 0.69, 0.414, 0.798)
			bough_start = Vector2(-0.015, near_line - bough_size.y * BOUGH_FOOT[season])
		PLUM:
			river = 0.75
			far_height = 0.398
			shore_size.x = clampf(0.48 / aspect, 0.15, 0.46)
			shore_size.y = minf(0.317, 0.34 * aspect)
			bough_size.x = clampf(0.966 / aspect, 0.334, 0.83)
			bough_size.y = clampf(bough_size.x * aspect, 0.53, 1.02)
			bough_start = Vector2(1.0 - bough_size.x * 0.988, 0.02)
		TEMPLE, SHU:
			river = 1.0
			far_height = lerpf(0.435, 0.725, wide)
			shore_size = Vector2(clampf(1.214 / aspect, 0.47, 1.09), 1.08)
			anchor.y = 0.937
			# Narrow scrolls show a section of the mountain face. Preserve
			# the gate, the bell tower and the central flights of steps.
			shore_size.x += (0.676 if season == TEMPLE else 0.464) * portrait
			anchor.x -= (0.167 if season == TEMPLE else 0.176) * portrait
			bough_size = Vector2(clampf(0.54 / aspect, 0.17, 0.46), minf(0.395, aspect * 0.35))
			near_line = 1.047
			bough_start.y = near_line - bough_size.y * BOUGH_FOOT[season]
		MOON_RIVER:
			river = 0.598
			far_height = 0.416
			shore_size.x = clampf(0.634 / aspect, 0.224, 0.51)
			shore_size.y = minf(0.417, shore_size.x * aspect * 0.78)
			bough_size.x = clampf(0.875 / aspect, 0.283, 0.753)
			bough_size.y = minf(0.655, bough_size.x * aspect * 0.65)
			bough_start = Vector2(-0.006, -0.019)
			sun.y += 0.102 * (1.0 - wide)
		DESERT:
			river = 1.0
			shore_size = Vector2(maxf(1.0, minf(1.58, 2.14 / aspect)), lerpf(0.665, 1.0, wide))
			shore_size += Vector2(0.914, -0.065) * portrait
			shore_start.x = 1.0 + (shore_size.x - 1.0) * 0.24
			sun.y += 0.121 * (1.0 - wide)
		JADE:
			river = 0.72
			far_height = 0.69
			shore_size = Vector2(clampf(2.49 / aspect, 1.235, 2.24) + 0.423 * portrait, lerpf(0.62, 0.842, wide))
			shore_start.x = shore_size.x
			title.x += 0.094 * (1.0 - wide)
			sun.y -= 0.087 * (1.0 - wide)
	if season <= WINTER and season != AUTUMN:
		bough_start.y = near_line - bough_size.y * BOUGH_FOOT[season]
	bank = Rect2(shore_start - anchor * shore_size, shore_size)
	branches = Rect2(bough_start, bough_size)
	stamp_at = title
	noon = sun
	place_orb()
	wash.set_shader_parameter("sun_radius", sun_radius)
	wash.set_shader_parameter("title_at", title)
	wash.set_shader_parameter("extent", extent)
	wash.set_shader_parameter("far_height", far_height)
	wash.set_shader_parameter("far_bank", river)
	wash.set_shader_parameter("near_line", near_line)
	wash.set_shader_parameter("shore_rect", Vector4(bank.position.x, bank.position.y, bank.size.x, bank.size.y))
	wash.set_shader_parameter("bough_rect", Vector4(branches.position.x, branches.position.y, branches.size.x, branches.size.y))
	pass


func twig(uv: Vector2) -> Vector2:
	var point := branches.position + branches.size * uv
	if season == AUTUMN:
		point.x = 1.0 - point.x
	return point


func shore_point(uv: Vector2) -> Vector2:
	var point := bank.position + bank.size * uv
	if season == JADE:
		point.x -= (bank.size.x - 1.0) * smoothstep(0.0, SECONDS, time_of_day())
	if season == AUTUMN or season == PLUM:
		point.x = 1.0 - point.x
	return point
