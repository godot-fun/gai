class_name PixelCityLayer
extends Node2D

## The two rows travel in world space. Recycle only the block leaving the frame,
## keeping the cached facades of its neighbours intact when the camera advances.
const CLUSTER_SIZE := 6
const NEAR_PARALLAX := 0.24

var parallax_factor := NEAR_PARALLAX
var distant := false
var buildings: Array[PixelBuilding] = []
var first_index := 0
var foreground: PixelCityLayer
var layout_size := Vector2.ZERO
var layout_pixel := 0.0
var layout_day := -1.0
var layout_energy := -1.0


func update_visual(view_size: Vector2, pixel: float, camera_x: float, elapsed: float, daylight: float, energy: float, _rain: float) -> void:
	var grid := view_size / pixel
	var stride := 10 if distant else 20
	var scroll := camera_x * parallax_factor / pixel
	var start := floori(scroll / stride) - 1
	var rebuild := start != first_index or view_size != layout_size or layout_pixel != pixel
	if rebuild or layout_day != daylight or layout_energy != energy:
		layout_size = view_size
		layout_pixel = pixel
		layout_day = daylight
		layout_energy = energy
		sync_pool(start, ceili(grid.x / stride) + 3)
		layout_district(grid, stride)
	for building in buildings:
		building.track_camera(scroll * pixel, elapsed)
	pass


func layout_district(grid: Vector2, stride: int) -> void:
	var shore := PixelCity.shoreline(layout_size, layout_pixel)
	for index in buildings.size():
		var building := buildings[index]
		var world := first_index + index
		var x := block_edge(world, stride)
		var gap := 1 + (2 if posmod(world, CLUSTER_SIZE) == 5 else 0)
		var width := block_edge(world + 1, stride) - x - gap
		var center := (x + 0.5 * width) / grid.x
		var height := roundi(grid.y * height_ratio(world, center))
		building.block_x = x * layout_pixel
		building.position.y = shore
		var profile := building.profile if building.world_index == world else PixelBuildingProfile.new(world, distant)
		building.foreground = foreground
		building.configure(profile, layout_pixel, width * layout_pixel, height * layout_pixel, layout_day, layout_energy, 0.43 if distant else 1.0)
	pass


func sync_pool(start: int, count: int) -> void:
	while buildings.size() < count:
		var building := PixelBuilding.new()
		add_child(building)
		buildings.append(building)
	while buildings.size() > count:
		var last: PixelBuilding = buildings.pop_back()
		last.queue_free()
	if absi(first_index - start) < count:
		while first_index < start:
			buildings.push_back(buildings.pop_front())
			first_index += 1
		while first_index > start:
			buildings.push_front(buildings.pop_back())
			first_index -= 1
	first_index = start
	pass


func block_edge(index: int, stride: int) -> int:
	var variation := 2.0 if distant else 4.0
	return index * stride + roundi((PixelCity.stable_random(index, 25) * 2.0 - 1.0) * variation)


## Leave a low stretch at the mouth of the river. Two groups of glass towers
## frame it, with room for the lattice tower and the wheel along the quay.
func height_ratio(world: int, center: float) -> float:
	var phase := fposmod(center, 1.0)
	var rhythm := cluster_height_mix(world, distant)
	var local := PixelCity.stable_random(world, 89)
	if distant:
		return 0.081 + 0.103 * rhythm + 0.080 * local + 0.048 * cos(phase * TAU)
	var west := 1.0 - smoothstep(0.0, 0.126, absf(phase - 0.123))
	var center_west := 1.0 - smoothstep(0.0, 0.088, absf(phase - 0.362))
	var east := 1.0 - smoothstep(0.0, 0.148, absf(phase - 0.851))
	var peaks := maxf(west, maxf(east, center_west * 0.61))
	return 0.047 + rhythm * 0.061 + local * 0.074 + peaks * (0.126 + 0.136 * local)


func body_occlusion_rectangles() -> Array[Rect2]:
	var rectangles: Array[Rect2] = []
	for building in buildings:
		for body: Rect2 in building.body_rects():
			rectangles.append(Rect2(building.position + body.position, body.size))
	return rectangles


static func cluster_height_mix(world: int, is_distant: bool) -> float:
	var cluster := floori(float(world) / CLUSTER_SIZE)
	var local := posmod(world, CLUSTER_SIZE)
	var salt := 40 if is_distant else 0
	var base := PixelCity.stable_random(cluster, 131 + salt)
	var peak := 1.0 - absf(local - 2.5) / 3.5
	var variation := PixelCity.stable_random(world, 137 + salt) - 0.5
	return clampf(base * 0.68 + peak * 0.24 + variation * 0.20, 0.0, 1.0)
