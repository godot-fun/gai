extends RefCounted

## One continuous six-minute trip. Only three neighbouring shore plates
## are resident. The next plate enters the cache while still well offscreen.
const DURATION := 360.0
const TITLE := "千里江山"
const FOLDER := "res://agent/views/visuals/ink_landscape/"
const STATIONS := [
	"Terraces.webp", "WillowBridge.webp", "Reeds.webp", "Pagoda.webp", "Monastery.webp",
	"Isle.webp", "PlankRoad.webp", "Cliff.png", "JadeRange.webp", "Harbor.webp",
]
const SUBJECTS := ["水田", "柳橋", "蘆汀", "石壁", "古寺", "雲海", "棧道", "飛瀑", "青綠", "燈市"]
const ASPECTS := [2.597, 1.5, 2.0, 1.5, 1.0, 1.0, 1.0, 1.0, 3.0, 2.597]
const HEIGHTS := [0.59, 0.652, 0.497, 0.65, 0.734, 0.72, 0.705, 0.753, 0.78, 0.624]
const FEET := [0.858, 0.744, 0.885, 0.919, 0.965, 0.89, 0.979, 0.921, 0.835, 0.778]
const CHANNELS := [&"next_range", &"shore", &"next_shore"]
const FRAMES := [&"west", &"middle", &"east"]
const HORIZON := 0.709

var bank := -2
var current := -1
var cursor := 0.0
var distance := 0.0
var view_aspect := 1.0
var loading := false
var resident: Dictionary[int, Texture2D] = {}
var rejected: Dictionary[int, bool] = {}
var marks: Array[Rect2] = [Rect2(), Rect2(), Rect2()]


static func position_at(fraction: float) -> float:
	# Gentle changes of pace near the centre of each painting. The current
	# never halts or runs backwards at a station boundary.
	var u := clampf(fraction, 0.0, 1.0) * (STATIONS.size() - 1)
	return u - sin(TAU * u) * 0.057


static func width_at(index: int, aspect: float) -> float:
	var ratio: float = ASPECTS[index]
	var h: float = HEIGHTS[index]
	# Adjacent sheets touch just inside the feathered edge. Keep the
	# switching point outside the view even when both banks are narrow.
	return clampf(ratio * h / aspect, 0.568, 2.09)


static func center_at(index: int, aspect: float) -> float:
	var distance_to := 0.0
	for i in range(index):
		distance_to += 0.482 * (width_at(i, aspect) + width_at(i + 1, aspect))
	return distance_to


static func camera(position: float, aspect: float) -> float:
	var i := clampi(floori(position), 0, STATIONS.size() - 2)
	return lerpf(center_at(i, aspect), center_at(i + 1, aspect), position - i)


static func frame_for(index: int, position: float, aspect: float) -> Rect2:
	if index < 0 or index >= STATIONS.size():
		return Rect2(-9, -9, 1, 1)
	var width := width_at(index, aspect)
	var height: float = HEIGHTS[index] * lerpf(0.814, 1.0, smoothstep(0.43, 1.46, aspect))
	var left := 0.5 + center_at(index, aspect) - camera(position, aspect) - width * 0.5
	return Rect2(left, HORIZON - height * FEET[index], width, height)


func start(plates: Array[Texture2D]) -> void:
	resident[0] = plates[1]
	resident[1] = plates[4]
	pass


## Only swap a visible group after the middle texture is ready. During a
## seek or a print the requested location may change while the disk is busy.
func stream(material: ShaderMaterial) -> void:
	if loading:
		return
	loading = true
	while bank != current:
		var target := current
		var neighbours: Dictionary[int, Texture2D] = {}
		for i in [target, target - 1, target + 1]:
			if i < 0 or i >= STATIONS.size() or rejected.has(i):
				continue
			var tile := resident.get(i) as Texture2D
			if tile == null:
				tile = await ResourceHelper.async_load(FOLDER + STATIONS[i]) as Texture2D
			if current != target:
				break
			if tile == null:
				rejected[i] = true
			else:
				neighbours[i] = tile
		if target != current:
			continue
		# A seek out and back can cancel an entire group while it is in flight.
		# Only commit the finished group, so abandoned plates are released.
		resident = neighbours
		for i in range(3):
			material.set_shader_parameter(CHANNELS[i], resident.get(target + i - 1))
		bank = target
		material.set_shader_parameter("station", bank)
		# A threaded load can finish between frame() and the next draw.
		# Move all three rectangles along with their textures.
		update_marks(material)
	loading = false
	pass


func frame(material: ShaderMaterial, fraction: float, aspect: float) -> void:
	cursor = position_at(fraction)
	current = roundi(cursor)
	view_aspect = aspect
	distance = camera(cursor, aspect)
	material.set_shader_parameter("camera_x", distance)
	material.set_shader_parameter("distance_along", cursor)
	if current != bank:
		stream(material)
		if current == bank:
			return
	update_marks(material)
	pass


func update_marks(material: ShaderMaterial) -> void:
	for i in range(3):
		var rect := frame_for(bank + i - 1, cursor, view_aspect)
		marks[i] = rect
		material.set_shader_parameter(FRAMES[i], Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	pass


func point_at(index: int, uv: Vector2) -> Vector2:
	var i := index - bank + 1
	if i < 0 or i > 2:
		return Vector2(-9.0, -9.0)
	return marks[i].position + marks[i].size * uv
