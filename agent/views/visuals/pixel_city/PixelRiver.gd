class_name PixelRiver
extends Node2D

var area := Vector2.ZERO
var top := 0.0


func update_visual(view_size: Vector2, pixel: float, camera_x: float, elapsed: float, rain: float, light_x: float) -> void:
	var water := material as ShaderMaterial
	var shoreline := PixelCity.shoreline(view_size, pixel)
	if view_size != area or not is_equal_approx(top, shoreline):
		area = view_size
		top = shoreline
		water.set_shader_parameter("grid", area / pixel)
		water.set_shader_parameter("shore", top / area.y)
		queue_redraw()
	water.set_shader_parameter("clock", elapsed)
	water.set_shader_parameter("night", should_draw_reflections())
	water.set_shader_parameter("rain", rain)
	water.set_shader_parameter("source_x", light_x / pixel)
	water.set_shader_parameter("drift", camera_x / pixel * 0.3)
	pass


func _draw() -> void:
	draw_rect(Rect2(0.0, top, area.x, area.y - top), Color.WHITE)
	pass


func should_draw_reflections() -> bool:
	return ThemeColor.is_dark_theme()
