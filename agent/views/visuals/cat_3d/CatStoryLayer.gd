extends Node2D

## Foreground props use the same projected anchors as the head and raised paw.
const Stories := preload("res://agent/views/visuals/cat_3d/CatStories.gd")
const INK := Color("573548")
const CREAM := Color("fff6ce")
const GOLD := Color("ffd854")
var story: Stories
var contacts := [Vector2.ZERO, Vector2.ZERO]
var monitor := Vector2.ZERO
var pin := Vector2.ZERO
var point := Vector2.ZERO
var trail := PackedVector2Array()
var previous := Stories.Beat.NONE


func present(next: Stories, anchor: Vector2, unit: float) -> void:
	visible = next.weight > 0.0 and (next.beat != Stories.Beat.BREAK or next.time > 3.42)
	if not visible:
		trail.clear()
		return
	story = next
	scale = Vector2.ONE * unit
	modulate.a = story.weight
	pin = anchor
	point = story.spot.lerp(pin, story.landing)
	if story.beat == Stories.Beat.FISH:
		point += (monitor - Vector2(145, 326)) * (1.0 - story.landing)
	if previous != story.beat:
		trail.clear()
	previous = story.beat
	if story.beat == Stories.Beat.FIREFLY:
		trail.append(point)
		if trail.size() > 16:
			trail.remove_at(0)
	queue_redraw()
	pass


func shape(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, INK, 1.85, true)
	pass


func sparkle(p: Vector2, r: float, color: Color) -> void:
	var stars := PackedVector2Array()
	for i in 8:
		stars.append(p + Vector2.RIGHT.rotated(i * PI / 4.0) * r * (1.0 if i % 2 == 0 else 0.28))
	draw_colored_polygon(stars, color)
	pass


func _draw() -> void:
	if not visible or story == null:
		return
	var t := story.time
	match story.beat:
		Stories.Beat.BREAK:
			for i in 2:
				var phase := (t - (3.44 if i == 0 else 3.77)) / 0.38
				if phase > 0.0 and phase < 1.0:
					var p: Vector2 = contacts[i] + Vector2(-53 if i == 0 else 48, -16 - 38 * phase)
					sparkle(p, 14 * sin(PI * phase), INK)
					sparkle(p, 11 * sin(PI * phase), GOLD)
					sparkle(p, 5 * sin(PI * phase), CREAM)
		Stories.Beat.NOTE:
			var tilt := lerpf(0.65 * sin(t * 4.1), -0.21 + 0.24 * story.flick, story.landing)
			if story.flick > 0.0:
				for i in 3:
					var ray := Vector2.UP.rotated(-0.92 + 0.92 * i)
					draw_line(point + ray * 24, point + ray * (24 + 12 * story.flick), GOLD, 3.0, true)
			draw_set_transform(point, tilt, Vector2(1, 1.0 - 0.41 * absf(sin(t * 5.1)) * (1.0 - story.landing)))
			shape([Vector2(-18,-13), Vector2(10,-13), Vector2(18,-5), Vector2(18,13), Vector2(-18,13)], CREAM)
			shape([Vector2(10,-13), Vector2(10,-5), Vector2(18,-5)], GOLD)
			draw_line(Vector2(-11,-6), Vector2(4,-6), Color("eb8554"), 3.0, true)
			for y in [1, 7]:
				draw_line(Vector2(-11,y), Vector2(10 if y == 1 else 5,y), Color("64719c"), 2.4, true)
		Stories.Beat.FIREFLY:
			for i in range(0, trail.size(), 3):
				sparkle(trail[i], 1.5 + i * 0.29, Color(GOLD, 0.14 + 0.035 * i))
			var r := 7.5 + 1.5 * sin(t * 10)
			for i in 5:
				draw_circle(point, r + 4.0 * i, Color(GOLD, 0.12), true, -1, true)
			for side in [-1, 1]:
				draw_circle(point + Vector2(7 * side, -6 - 3 * sin(t * 32)), 5, Color("bafaff"), true, -1, true)
			draw_circle(point, r, GOLD, true, -1, true)
			sparkle(point, 10, CREAM)
		Stories.Beat.BUTTERFLY:
			var flap := 0.66 + 0.32 * cos(t * 17.0 - 9.0 * clampf(t - 1.85, 0.0, 0.95))
			for side in [-1, 1]:
				draw_set_transform(point, 0.15 * sin(5 * t), Vector2(side * flap, 1))
				shape([Vector2.ZERO, Vector2(13,-8), Vector2(17,1), Vector2(10,7)], Color("fb8fa9"))
				shape([Vector2.ZERO, Vector2(4,-16), Vector2(18,-22), Vector2(22,-15), Vector2(17,-6)], Color("bc9aff"))
				draw_circle(Vector2(14,-14), 3.4, CREAM)
				draw_line(Vector2(0,-5), Vector2(5,-12), INK, 1.6, true)
			draw_set_transform(point)
			draw_line(Vector2(0,-8), Vector2(0,3), INK, 4.0, true)
			if story.sneeze > 0.1:
				draw_set_transform(pin)
				for i in 5:
					var ray := Vector2.RIGHT.rotated(-1.28 + i * 0.51)
					draw_line(ray * 18, ray * (20 + 21 * story.sneeze), CREAM, 3.0, true)
		Stories.Beat.FISH:
			var splash := Stories.pulse(t, 0.19, 0.48, 0.57, 0.88) + Stories.pulse(t, 3.48, 3.66, 3.73, 4.14)
			if splash > 0.0:
				draw_set_transform(monitor, 0, Vector2(1.0, 0.27))
				draw_arc(Vector2.ZERO, 19 + 29 * splash, 0, TAU, 32, Color("94fafa", splash), 4.0, true)
				draw_set_transform(Vector2.ZERO)
			var jump := Stories.pulse(t, 0.26, 0.55, 3.42, 3.8)
			var side := 1.0 - 2.0 * smoothstep(1.97, 2.13, t)
			for i in 5:
				var u := fmod(t * 0.91 + i * 0.21, 1.0)
				draw_arc(monitor + Vector2(sin(8 * u + i) * 23, -94 * u), 3 + i, 0, TAU, 16, Color("93f7ff", 1.0 - u), 2.0, true)
			if jump > 0.0 and absf(side) > 0.05:
				draw_set_transform(point, -0.4 * cos(t * 3.8), Vector2(side * jump, jump))
				shape([Vector2(-9,0), Vector2(-28,-12), Vector2(-24,0), Vector2(-28,12)], GOLD)
				shape([Vector2(-14,0), Vector2(-3,-13), Vector2(13,-10), Vector2(21,0), Vector2(11,10), Vector2(-4,12)], Color("64e5d7"))
				shape([Vector2(-8,1), Vector2(4,2), Vector2(-3,10)], Color("39b2cd"))
				draw_circle(Vector2(11,-3), 3, INK)
				draw_circle(Vector2(12,-4), 1, CREAM)
	pass
