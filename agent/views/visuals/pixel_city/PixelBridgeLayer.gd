class_name PixelBridgeLayer
extends Node2D

## One shared datum for wheels, steelwork, rails and the road surface.
const PARALLAX_FACTOR := 0.65
const BAY_WIDTH_RATIO := 108
const TRACK_OFFSET := -6

var bays: Array[PixelBridgeBay] = []
var pixel := 4.0


func update_visual(view_size: Vector2, new_pixel: float, camera_x: float, _elapsed: float) -> void:
	pixel = new_pixel
	var road := road_level(view_size, pixel)
	position = Vector2(0.0, road * pixel)
	var height := ceili(view_size.y / pixel) - road
	var width := pixel * BAY_WIDTH_RATIO
	var scroll := camera_x * PARALLAX_FACTOR
	var first := floori(scroll / width) - 1
	var offset := fposmod(scroll, width)
	var count := ceili(view_size.x / width) + 2
	while bays.size() < count:
		var bay := PixelBridgeBay.new()
		add_child(bay)
		bays.append(bay)
	while bays.size() > count:
		var last: PixelBridgeBay = bays.pop_back()
		last.queue_free()
	for index in bays.size():
		var bay := bays[index]
		bay.position.x = float(index - 1) * width - offset
		bay.scale = Vector2.ONE * pixel
		bay.configure(first + index, height, ThemeColor.is_dark_theme())
	pass


static func road_level(view_size: Vector2, grid_pixel: float) -> int:
	return roundi(view_size.y * PixelCity.BRIDGE_TOP_RATIO / grid_pixel)


func deck_height() -> float:
	return pixel * 4.0
