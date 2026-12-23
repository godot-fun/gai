class_name PixelSkyBackground
extends Node2D

const SKY: Shader = preload("PixelSky.gdshader")

var sky := ShaderMaterial.new()
var area := Vector2.ZERO
var height := 0.0


func _init() -> void:
	sky.shader = SKY
	material = sky
	pass


func update_visual(view_size: Vector2, pixel: float, elapsed: float, night: bool, rain: float, light_source: Vector2) -> void:
	if area != view_size:
		area = view_size
		height = PixelCity.shoreline(area, pixel)
		queue_redraw()
	sky.set_shader_parameter("grid", area / pixel)
	sky.set_shader_parameter("night", night)
	sky.set_shader_parameter("rain", rain)
	sky.set_shader_parameter("clock", elapsed)
	sky.set_shader_parameter("light_cell", light_source / pixel)
	pass


func _draw() -> void:
	draw_rect(Rect2(0.0, 0.0, area.x, height), Color.WHITE)
	pass
