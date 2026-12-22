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
	return page.gust(uv)


func mark(origin: Vector2, size: float, colour: Color, angle: float = 0.0) -> void:
	draw_set_transform(origin, angle)
	draw_dab(Vector2.ZERO, Vector2(size, size * 0.237), colour)
	draw_set_transform(Vector2.ZERO)
	pass


## A short Catmull-Rom path. Each pair of knots has its own duration, so a
## traveller can loiter at the gate or a cup turn slowly inside an eddy.
static func follow_path(knots: Array, fraction: float) -> Vector2:
	var x := clampf(fraction, 0.0, 1.0) * (knots.size() - 1)
	var i := mini(floori(x), knots.size() - 2)
	var origin: Vector2 = knots[i]
	return origin.cubic_interpolate(knots[i + 1], knots[maxi(0, i - 1)], knots[mini(knots.size() - 1, i + 2)], x - i)


func lantern_glow(at: Vector2, radius: float, power: float, hue: Color = Color(1.0, 0.473, 0.094)) -> void:
	if power <= 0.001:
		return
	draw_dab(at, Vector2.ONE * radius * 3.86, Color(hue, power * 0.062))
	draw_dab(at, Vector2.ONE * radius * 2.09, Color(hue, power * 0.163))
	draw_dab(at, Vector2.ONE * radius, Color(hue, power * 0.476))
	draw_dot(at, radius * 0.216, Color("ffda7f", power))
	draw_dot(at, radius * 0.108, Color("fff8d5", power * 0.93))
	pass


func ripples(at: Vector2, size: float, age: float, power: float = 1.0, rings: int = 2) -> void:
	for i in range(rings):
		var u := age - 0.18 * i
		if u < 0.0 or u > 1.0:
			continue
		var r := size * (1.0 - pow(1.0 - u, 1.83))
		var tint := Color("ffe7b9") if night else Color("3c646f")
		tint.a = power * 0.65 * (1.0 - u) * (1.0 - 0.22 * i)
		var half_width := Vector2(r, 0.0)
		var bow := Vector2(0.0, 0.39 * r)
		stroke(at - half_width, at + bow, at + half_width, 1.24 * unit, tint)
		stroke(at + half_width, at - bow, at - half_width, 1.03 * unit, Color(tint, tint.a * 0.8))
	pass
