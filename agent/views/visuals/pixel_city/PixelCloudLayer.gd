class_name PixelCloudLayer
extends Node2D

const STRATA: Shader = preload("PixelClouds.gdshader")

var clouds := ShaderMaterial.new()
var area := Vector2.ZERO
var wisps: Array[PixelCloud] = []


func _init() -> void:
	clouds.shader = STRATA
	material = clouds
	for i in 8:
		var cloud := PixelCloud.new()
		cloud.index = i
		add_child(cloud)
		wisps.append(cloud)
	pass


func update_visual(view_size: Vector2, pixel: float, camera_x: float, elapsed: float, daylight: float, rain: float) -> void:
	if area != view_size:
		area = view_size
		queue_redraw()
	var grid := area / pixel
	var scroll := camera_x / pixel
	clouds.set_shader_parameter("grid", grid)
	clouds.set_shader_parameter("night", daylight < 0.5)
	clouds.set_shader_parameter("wind", elapsed * 0.88 + scroll * 0.05)
	clouds.set_shader_parameter("rain", rain)
	clouds.set_shader_parameter("ridge_x", scroll * 0.055)
	for cloud in wisps:
		cloud.update_visual(grid, pixel, elapsed, daylight, scroll)
	pass


func _draw() -> void:
	draw_rect(Rect2(0, 0, area.x, area.y * PixelCity.RIVER_TOP_RATIO), Color.WHITE)
	pass
