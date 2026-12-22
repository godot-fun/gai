extends ColorRect

## A leaf of the handscroll. The layouts are specified in painted coordinates.
## Figures and weather use the same placements as the fragment shader.
enum {
	SPRING, SUMMER, AUTUMN, WINTER, BAMBOO, LOTUS, PLUM, TEMPLE, MOON_RIVER, DESERT, SHU, JADE,
	STUDY, HOME, REEDS, ORCHID, HARBOR, ISLE,
}
enum Vision { NONE, KUN, DEER, STARS, DRAGON }
enum Passage { MIST, PETAL, MIRROR, FROST, BRANCH, CLOUD, SUNSET, SMOKE, RINSE, MOON }

# Key bindings follow the original twelve, then the six new paintings.
# The recitals follow two different paths through the very same collection.
const PILGRIM := [
	SPRING, SUMMER, AUTUMN, WINTER, BAMBOO, STUDY, ORCHID, LOTUS, PLUM,
	TEMPLE, SHU, ISLE, MOON_RIVER, REEDS, HARBOR, HOME, DESERT, JADE,
]
const RHYME := [
	SPRING, LOTUS, WINTER, PLUM, TEMPLE, SHU, BAMBOO, STUDY, HOME,
	ISLE, ORCHID, SUMMER, MOON_RIVER, REEDS, HARBOR, AUTUMN, DESERT, JADE,
]

# A study of each solar term can be opened directly from the viewer.
const OBSERVATIONS := [
	SPRING, STUDY, SPRING, ORCHID, SPRING, BAMBOO,
	LOTUS, SUMMER, SUMMER, SUMMER, LOTUS, LOTUS,
	AUTUMN, REEDS, REEDS, MOON_RIVER, REEDS, AUTUMN,
	HOME, PLUM, HOME, WINTER, WINTER, PLUM,
]

const SECONDS := 36.0
const STREAM := [
	Vector2(0.797, 0.431), Vector2(0.777, 0.446), Vector2(0.749, 0.471), Vector2(0.791, 0.506),
	Vector2(0.735, 0.532), Vector2(0.633, 0.557), Vector2(0.587, 0.595), Vector2(0.644, 0.644),
	Vector2(0.538, 0.701), Vector2(0.464, 0.757), Vector2(0.571, 0.819), Vector2(0.721, 0.913),
	Vector2(0.684, 0.966), Vector2(0.608, 1.016),
]
const SCROLL := preload("Scroll.gdshader")
const Almanac := preload("Almanac.gd")
const Voyage := preload("Voyage.gd")
const Breeze := preload("Breeze.gd")
const Lettering := preload("Lettering.gd")
const FOLDER := "res://agent/views/visuals/ink_landscape/"
const CHANNELS := [&"ranges", &"shore", &"bough", &"titles"]
const NAMES := [
	"杏花春雨", "松風飛瀑", "霜林晚渡", "寒江獨釣", "竹林聽雨", "荷塘月色", "孤山梅影", "深山古寺", "春江花月",
	"大漠孤煙", "蜀道行旅", "萬里江山", "夜雨西窗", "雪夜歸人", "蘆汀宿雁", "曲水流觴", "漁火滿江", "雲海仙山",
]
# The last sheet contains the other three visions and the rice terraces.
const VISIONS := ["", "鯤遊雲海", "白鹿飲泉", "星河入夢", "臥龍出岫"]
const HARVEST_TITLE := "芒種水田"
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
	["Hills.png", "Study.webp", "Plantain.webp", "EveningTitles.png"],
	["SnowRidge.png", "Gate.webp", "Pine.png", "EveningTitles.png"],
	["Hills.png", "Reeds.webp", "Reeds.webp", "EveningTitles.png"],
	["Hills.png", "Orchid.webp", "Peach.webp", "EveningTitles.png"],
	["Hills.png", "Harbor.webp", "Reeds.webp", "OceanTitles.png"],
	["Ranges.png", "Isle.webp", "Pine.png", "OceanTitles.png"],
]

# Registration marks on the original paintings. The shader samples the
# shoreline twice, once above water and once along a reflected ray.
const SHORE_ANCHOR: Array[Vector2] = [
	Vector2(0.976, 0.744), Vector2(0.923, 0.924), Vector2(0.91, 0.928), Vector2(0.989, 0.844),
	Vector2(1.0, 0.942), Vector2(1.0, 0.92), Vector2(0.989, 0.844), Vector2(0.995, 0.99),
	Vector2(0.91, 0.928), Vector2(1.0, 1.0), Vector2(0.989, 0.991), Vector2(1.0, 0.835),
	Vector2.ONE, Vector2.ONE, Vector2(0.0, 0.88), Vector2.ONE, Vector2(0.0, 0.778), Vector2(0.42, 0.0),
]
const SHORE_LINE := [0.735, 0.785, 0.752, 0.783, 0.916, 0.624, 0.76, 1.0, 0.691, 1.0, 1.0, 0.759,
	1.0, 1.0, 0.815, 1.0, 0.681, 1.0]
const BOUGH_FOOT := [0.905, 0.891, 0.91, 0.91, 0.916, 0.917, 1.0, 0.891, 1.0, 1.0, 0.891, 0.891,
	1.0, 0.891, 0.889, 1.0, 0.883, 0.891]
const SUN: Array[Vector2] = [
	Vector2(0.432, 0.258), Vector2(0.347, 0.226), Vector2(0.412, 0.303), Vector2(0.54, 0.238),
	Vector2(0.542, 0.255), Vector2(0.664, 0.286), Vector2(0.312, 0.363), Vector2(0.301, 0.315),
	Vector2(0.592, 0.347), Vector2(0.31, 0.381), Vector2(0.389, 0.184), Vector2(0.64, 0.229),
	Vector2(0.361, 0.304), Vector2(0.276, 0.298), Vector2(0.663, 0.448),
	Vector2(0.36, 0.196), Vector2(0.641, 0.277), Vector2(0.277, 0.332),
]
const RADIUS := [0.036, 0.039, 0.065, 0.042, 0.041, 0.076, 0.06, 0.053, 0.086, 0.069, 0.039, 0.043,
	0.059, 0.054, 0.087, 0.051, 0.069, 0.072]
const TITLE: Array[Vector2] = [
	Vector2(0.066, 0.071), Vector2(0.527, 0.083), Vector2(0.331, 0.092), Vector2(0.901, 0.083),
	Vector2(0.521, 0.079), Vector2(0.892, 0.101), Vector2(0.073, 0.106), Vector2(0.092, 0.092),
	Vector2(0.89, 0.074), Vector2(0.536, 0.082), Vector2(0.105, 0.068), Vector2(0.799, 0.073),
	Vector2(0.845, 0.092), Vector2(0.068, 0.082), Vector2(0.901, 0.115),
	Vector2(0.286, 0.06), Vector2(0.887, 0.085), Vector2(0.088, 0.083),
]

# x/y describe the direction in which the incoming ink spreads. For the
# circular moon washes z/w carry the centre, in normalized screen space.
var seam := Vector4(-1.0, 0.0, 0.0, 0.0)
var wash := ShaderMaterial.new()
var panorama: Voyage
var almanac := Almanac.new()
var vision := Vision.NONE
var transition := Passage.MIST
var sweep := -20.0
var quiet := 0.0
var stillness := 0.0
var window_uv := Vector3.ZERO
var moon_pool := Vector2.ZERO
var strike := -99.0
var occlusion := 0.0
var clearing := 0.0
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


static func name_for(index: int, apparition: Vision, term: int, voyage: bool) -> String:
	if voyage:
		return Voyage.TITLE
	if apparition != Vision.NONE:
		return VISIONS[apparition]
	return HARVEST_TITLE if index == SUMMER and term == Almanac.GRAIN_IN_EAR else NAMES[index]


## The glyphs and the animated stroke paths must refer to the same title.
static func title_column(index: int, apparition: Vision, term: int, voyage: bool) -> int:
	if voyage:
		return 2
	if apparition == Vision.KUN or (index == SUMMER and term == Almanac.GRAIN_IN_EAR):
		return 3
	return apparition - Vision.DEER if apparition >= Vision.DEER else index % 4


static func load_plates(index: int, apparition: Vision = Vision.NONE, term: int = -1, voyage: bool = false) -> Array[Texture2D]:
	var plates: Array[Texture2D] = []
	var files: Array = PLATES[index].duplicate()
	if voyage:
		files = ["Ranges.png", Voyage.STATIONS[0], "Pine.png", "OceanTitles.png", Voyage.STATIONS[1], "Reeds.webp"]
	elif apparition == Vision.KUN:
		files[3] = "OceanTitles.png"
	elif apparition >= Vision.DEER or (index == SUMMER and term == Almanac.GRAIN_IN_EAR):
		files[3] = "DreamTitles.png"
	if apparition == Vision.DEER:
		files.append("Pine.png")
	if index == ISLE and apparition == Vision.DRAGON:
		files[1] = "SleepingRidge.webp"
	if index == SUMMER and term in [Almanac.GRAIN_BUDS, Almanac.GRAIN_IN_EAR]:
		files[0] = "Terraces.webp"
	for file: String in files:
		var slot := files.find(file)
		if slot < plates.size():
			plates.append(plates[slot])
			continue
		var plate := await ResourceHelper.async_load(FOLDER + file) as Texture2D
		if plate == null:
			return []
		plates.append(plate)
	return plates


static func duration(index: int) -> float:
	match index:
		SPRING, BAMBOO, STUDY:
			return 60.0
		MOON_RIVER:
			return 96.0
		HARBOR, ISLE, HOME:
			return 48.0
	return SECONDS


static func passage_for(previous: int, incoming: int) -> Passage:
	if previous == SPRING and incoming == LOTUS:
		return Passage.PETAL
	if (previous == AUTUMN or previous == LOTUS) and incoming == WINTER:
		return Passage.MIRROR
	if previous == WINTER and incoming == PLUM:
		return Passage.FROST
	if previous == PLUM and incoming == TEMPLE:
		return Passage.BRANCH
	if previous == TEMPLE and incoming == SHU:
		return Passage.CLOUD
	if previous == AUTUMN and incoming == DESERT:
		return Passage.SUNSET
	if previous == DESERT and incoming == JADE:
		return Passage.SMOKE
	if previous == JADE and incoming == SPRING:
		return Passage.RINSE
	if incoming in [LOTUS, MOON_RIVER]:
		return Passage.MOON
	return Passage.MIST


func update_almanac() -> void:
	wash.set_shader_parameter("term", almanac.term)
	wash.set_shader_parameter("climate", almanac.climate)
	wash.set_shader_parameter("phase", almanac.phase)
	wash.set_shader_parameter("vision", vision)
	pass


func heading() -> String:
	return name_for(season, vision, almanac.term, panorama != null)


func paint(index: int, plates: Array[Texture2D]) -> void:
	season = index
	for i in range(CHANNELS.size()):
		wash.set_shader_parameter(CHANNELS[i], plates[i])
	wash.set_shader_parameter("season", season)
	if vision == Vision.DEER and plates.size() > CHANNELS.size():
		wash.set_shader_parameter("grove", plates[CHANNELS.size()])
	if season == ORCHID:
		wash.set_shader_parameter("stream", PackedVector2Array(STREAM))
	wash.set_shader_parameter("title_column", title_column(season, vision, almanac.term, panorama != null))
	wash.set_shader_parameter("pen", Lettering.paths(heading()))
	wash.set_shader_parameter("voyage", panorama != null)
	if panorama != null:
		panorama.start(plates)
		wash.set_shader_parameter("next_tree", plates[5])
	wash.set_shader_parameter("shore_line", SHORE_LINE[season])
	wash.set_shader_parameter("shore_foot", SHORE_ANCHOR[season].y)
	wash.set_shader_parameter("bough_foot", BOUGH_FOOT[season])
	update_almanac()
	palette()
	fit(size)
	visible = true
	pass


## Both sheets must evaluate the very same edge, including after a resize.
func choose_seam(previous: int) -> Vector4:
	if season == LOTUS and previous == SPRING:
		return Vector4(0.0, 0.0, 0.374, 0.864)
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


func set_seam(value: Vector4, mode: Passage = Passage.MIST) -> void:
	transition = mode
	wash.set_shader_parameter("passage_kind", mode)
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
	match transition:
		Passage.MIRROR:
			return 1.0 - point.y
		Passage.FROST:
			return 1.0 - point.y + 0.12 * (point.x - 0.5)
		Passage.BRANCH:
			return 1.0 - point.x + 0.09 * sin(point.y * 7.1 + 0.3)
		Passage.CLOUD:
			return 1.0 - point.y + 0.083 * sin(point.x * 6.4)
		Passage.SUNSET:
			return 0.72 * point.x + 0.28 * point.y
		Passage.SMOKE:
			return absf(point.x - 0.763) / 0.763 + (point.y - 0.4) * 0.11
		Passage.RINSE:
			return 0.25 * point.x + 0.75 * point.y
	var axis := Vector2(seam.x, seam.y)
	return axis.dot(point) - minf(0.0, axis.x) - minf(0.0, axis.y)


func passage_front(progress: float) -> float:
	if transition == Passage.MIRROR:
		return smoothstep(0.37, 1.0, progress)
	if transition == Passage.PETAL:
		return smoothstep(0.24, 0.97, progress)
	return progress


static func ferry_course(travel: float) -> Vector2:
	return Vector2(0.582 - 0.263 * travel, 0.834 - 0.041 * travel)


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
	if season == SUMMER and almanac.term == Almanac.SUMMER_SOLSTICE:
		offset -= 0.076
	if season == MOON_RIVER:
		var rise := smoothstep(0.08, 0.72, time_of_day() / SECONDS)
		offset = (river - noon.y + sun_radius * 0.84) * (1.0 - rise) - 0.096 * rise
	sun = noon + Vector2(0.0, offset)
	if panorama != null:
		var progress := clampf(age / day_length, 0.0, 1.0)
		sun = Vector2(0.729 - 0.427 * progress, 0.335 - 0.152 * sin(PI * progress) + 0.038 * progress)
	wash.set_shader_parameter("sun", sun)
	pass


func read_air(wind: float) -> void:
	clock = wind + 3.72 * variant
	var t := time_of_day()
	weather = Breeze.weather(t, variant * 2.8)
	weather.z *= lerpf(0.72, 1.13, almanac.climate.y)
	weather.z = minf(weather.z, 1.0)
	if almanac.term == Almanac.CLEAR_BRIGHT and season == SPRING:
		weather.z = minf(1.0, weather.z * 1.34)
	quiet = 0.0
	stillness = 0.0
	sweep = -20.0
	clearing = 0.0
	occlusion = 0.0
	if season in [SPRING, AUTUMN, BAMBOO, STUDY, REEDS]:
		sweep = t - 11.3 - 0.87 * variant
	if season in [SPRING, BAMBOO, STUDY]:
		clearing = smoothstep(14.5, 22.7, t)
		weather.z = (0.15 + 0.85 * weather.z) * (1.0 - clearing)
	elif season == WINTER:
		quiet = smoothstep(8.4, 11.0, t) * (1.0 - smoothstep(18.5, 22.0, t))
		# Integrate the easing curves, so the clouds and boat slow to rest
		# together and resume from the exact position where they stopped.
		stillness = (held_time(t, 8.4, 11.0) - held_time(t, 18.5, 22.0)) * day_length / SECONDS
		clock -= stillness
	elif season == SHU or season == ISLE:
		occlusion = smoothstep(8.0, 14.9, t) * (1.0 - smoothstep(17.0, 23.2, t))
	breeze = gust(Vector2(0.5, 0.67))
	wash.set_shader_parameter("airflow", Vector4(sweep, quiet, occlusion, clearing))
	place_orb()
	if season in [MOON_RIVER, LOTUS]:
		moon_pool = Vector2(sun.x, 0.87 if season == MOON_RIVER else 0.762)
		strike = (t - (16.17 if season == MOON_RIVER else 13.47)) * day_length / SECONDS
		wash.set_shader_parameter("moon_pool", Vector3(moon_pool.x, moon_pool.y, strike))
	if panorama != null:
		panorama.frame(wash, age / day_length, maxf(0.1, size.x / maxf(1.0, size.y)))
	wash.set_shader_parameter("seconds", age)
	wash.set_shader_parameter("wind", clock)
	wash.set_shader_parameter("weather", weather)
	wash.set_shader_parameter("page_time", time_of_day())
	pass


static func held_time(t: float, a: float, b: float) -> float:
	var u := clampf((t - a) / (b - a), 0.0, 1.0)
	return (b - a) * u * u * u * (1.0 - 0.5 * u) + maxf(0.0, t - b)


func gust(uv: Vector2) -> float:
	return Breeze.at(clock, uv, sweep, quiet)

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
		STUDY:
			river = 0.61
			far_height = 0.48
			shore_size.y = lerpf(0.406, 0.756, wide)
			shore_size.x = minf(1.123, 1.5 * shore_size.y / aspect)
			var center := Vector2(0.474, 0.334).lerp(Vector2(0.302, 0.409), smoothstep(0.62, 1.62, aspect))
			var radius := minf(0.344, 0.323 * aspect)
			window_uv = Vector3(center.x, center.y, radius)
			wash.set_shader_parameter("window_uv", window_uv)
			bough_size = Vector2(1.23 * radius / aspect, 2.08 * radius)
			bough_start = center - Vector2(1.237 * radius / aspect, 0.937 * radius)
			title.x = lerpf(0.856, 0.899, wide) - 0.127 * smoothstep(2.19, 3.3, aspect)
		HOME:
			river = 1.0
			far_height = 0.801
			shore_size = Vector2(clampf(1.49 / aspect, 0.48, 1.441), minf(1.0, 1.02 * aspect))
			shore_start.x += 0.19 * portrait
			bough_size = Vector2(clampf(0.41 / aspect, 0.12, 0.41), minf(0.314, aspect * 0.32))
			bough_start.y = 1.055 - bough_size.y * BOUGH_FOOT[season]
			sun.x -= 0.058 * portrait
			sun.y -= 0.06 * portrait
		REEDS:
			river = 0.684
			near_line = 0.948
			far_height = 0.352
			shore_size.x = clampf(1.27 / aspect, 0.396, 1.069)
			shore_size.y = clampf(0.505 * shore_size.x * aspect, 0.375, 0.708)
			shore_start.x = 0.0
			bough_size = Vector2(0.52, 0.54)
		ORCHID:
			river = 1.0
			far_height = 0.435
			var gallery := smoothstep(1.89, 3.06, aspect)
			shore_size.x = clampf((1.782 + 0.239 * gallery) / aspect, 0.537, 1.659)
			shore_size.y = minf(1.0, 0.574 * aspect * shore_size.x)
			shore_start.x = 1.0 + maxf(0.0, shore_size.x - 1.0) * 0.397
			bough_size = Vector2(0.741 / aspect, 0.574)
			bough_start = Vector2(-0.022, -0.017)
			title.x = lerpf(0.163, 0.29, wide)
			sun.x = lerpf(0.56, 0.407, wide) + 0.21 * gallery
			sun.y = lerpf(0.305, 0.166, wide)
		HARBOR:
			river = 0.639
			far_height = 0.562
			shore_size.x = clampf(1.795 / aspect, 1.0, 2.055)
			shore_size.y = minf(0.758, shore_size.x * aspect * 0.394)
			shore_start.x = -0.187 * (shore_size.x - 1.0)
			sun.x += portrait * 0.047
			title.x = lerpf(0.129, 0.886, wide)
		ISLE:
			river = 1.0
			far_height = 0.91
			shore_size.y = lerpf(0.78, 1.03, wide)
			shore_size.x = minf(1.57, shore_size.y / aspect)
			shore_start = Vector2(lerpf(0.538, 0.657, wide), lerpf(0.18, 0.036, wide))
			bough_size = Vector2(clampf(0.674 / aspect, 0.165, 0.46), minf(0.395, aspect * 0.35))
			bough_start.y = 1.071 - bough_size.y * BOUGH_FOOT[season]
			sun.y = lerpf(0.178, 0.332, wide)
			if vision == Vision.DRAGON:
				shore_size = Vector2(clampf(2.32 / aspect, 1.0, 2.14), minf(0.86, 0.427 * aspect * maxf(1.0, 2.14 * portrait) + 0.076))
				shore_start = Vector2(0.583, 0.39 - shore_size.y * 0.27)
				anchor.x = 0.535
	if panorama != null:
		river = Voyage.HORIZON - 0.051
		far_height = 0.633
		sun_radius = 0.062 * minf(1.0, aspect * 1.34)
		title = Vector2(0.088, 0.073)
		wash.set_shader_parameter("shore_line", Voyage.HORIZON)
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
