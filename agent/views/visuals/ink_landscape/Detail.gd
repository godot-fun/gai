extends "Brush.gd"

## A small scene anchored on the live page, in normalized page coordinates.
## Each subject owns a set of paintings, so empty scenes submit no geometry.
const InkPage := preload("InkPage.gd")

var page: InkPage
var extent := Vector2.ONE
var unit := 1.0
var time := 0.0
var night := false
var scenes: Array[int] = []


func follow(sheet: InkPage, opacity: float) -> void:
	page = sheet
	time = page.age
	extent = page.size
	self_modulate.a = opacity
	visible = opacity > 0.002 and extent.x >= 200.0 and extent.y >= 150.0 and page.season in scenes
	if visible:
		night = ThemeColor.is_dark_theme()
		unit = minf(extent.x / 1120.0, extent.y / 795.0)
		queue_redraw()
	pass


func gust_at(uv: Vector2) -> float:
	return InkPage.Breeze.at(page.clock, uv)


func mark(origin: Vector2, size: float, colour: Color, angle: float = 0.0) -> void:
	draw_set_transform(origin, angle)
	draw_dab(Vector2.ZERO, Vector2(size, size * 0.237), colour)
	draw_set_transform(Vector2.ZERO)
	pass
