extends Node2D

## Small, backlit foreground silhouette. The animal stands on the ridge.
## Its head, halter, reins and the traveller's scarf move in the same wind.
const SIZE := Vector2i(224, 128)
const SCALE := 3
const INK := Color(0.0, 0.0, 0.0)
const FOLD := Color(0.09, 0.0, 0.0)
const RUST := Color(0.48, 0.0, 0.0)
const GOLD := Color(0.94, 0.0, 0.0)

var breeze := 0.0
var time := 0.0


func setup(parent: Node) -> ViewportTexture:
	var plate := SubViewport.new()
	plate.name = "Wayfarer"
	plate.size = SIZE * SCALE
	plate.disable_3d = true
	plate.transparent_bg = true
	plate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(plate)
	plate.add_child(self)
	scale = Vector2.ONE * SCALE
	return plate.get_texture()


func pose(seconds: float, wind: float) -> void:
	time = seconds
	breeze = wind
	queue_redraw()
	(get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func _draw() -> void:
	var nod := sin(time * 0.94) + 0.45 * sin(time * 2.7)
	var bridle := Vector2(120.0 + nod * 0.57, 34.0 + nod * 1.6)
	var hand := Vector2(148.0, 69.0 + sin(time * 1.9))
	camel(bridle)
	var slack := 12.0 + sin(time * 1.3) - nod
	var tether := PackedVector2Array()
	for i in 17:
		var t := i / 16.0
		tether.append(bridle.lerp(hand, t) + Vector2(-0.25, 1.0) * (slack * t * (1.0 - t) * 4.0))
	draw_polyline(tether, INK, 0.95)
	traveller(hand)
	pass


func camel(bridle: Vector2) -> void:
	# Far legs, hock and knee.
	draw_polyline([Vector2(39, 61), Vector2(46, 76), Vector2(39, 87), Vector2(48, 111), Vector2(50, 116)], INK, 3.4)
	draw_polyline([Vector2(81, 62), Vector2(77, 87), Vector2(73, 109), Vector2(74, 113)], INK, 3.5)
	draw_colored_polygon([Vector2(28, 55), Vector2(47, 59), Vector2(41, 71), Vector2(29, 86),
		Vector2(30, 109), Vector2(32, 115), Vector2(28, 117), Vector2(26, 110), Vector2(24, 86),
		Vector2(29, 73)], INK)
	draw_colored_polygon([Vector2(76, 57), Vector2(91, 61), Vector2(90, 72), Vector2(93, 87),
		Vector2(92, 107), Vector2(95, 112), Vector2(90, 112), Vector2(88, 105), Vector2(89, 87),
		Vector2(83, 74)], INK)
	for foot: Vector2 in [Vector2(32, 117), Vector2(51, 115), Vector2(76, 112), Vector2(95, 111)]:
		draw_line(foot - Vector2(4, 0), foot + Vector2(4, 0), INK, 3.5)
	var tail := 3.0 * sin(time * 1.7) + 1.4 * sin(time * 3.0)
	draw_polyline([Vector2(33, 50), Vector2(26, 55), Vector2(22, 70), Vector2(19 + tail, 81)], INK, 2.1)
	draw_line(Vector2(20 + tail, 77), Vector2(17 + tail, 87), INK, 3.2)
	# Shoulder, belly and single hump.
	draw_colored_polygon([Vector2(28, 62), Vector2(27, 55), Vector2(32, 47), Vector2(43, 41),
		Vector2(52, 31), Vector2(58, 28), Vector2(65, 29), Vector2(74, 38), Vector2(85, 45),
		Vector2(93, 58), Vector2(87, 69), Vector2(71, 67), Vector2(53, 71), Vector2(41, 69)], INK)
	draw_colored_polygon([Vector2(83, 46), Vector2(94, 56), Vector2(99, 56), Vector2(103, 48),
		bridle + Vector2(-13, -5), bridle + Vector2(-9, -9), bridle + Vector2(-2, -4),
		bridle + Vector2(-4, 4), Vector2(113, 54), Vector2(108, 66), Vector2(101, 70),
		Vector2(94, 70), Vector2(84, 64)], INK)
	draw_set_transform(bridle)
	draw_colored_polygon([Vector2(-13, -5), Vector2(-15, -12), Vector2(-10, -10), Vector2(-6, -11),
		Vector2(-2, -9), Vector2(7, -6), Vector2(11, -3), Vector2(10, 1), Vector2(2, 2),
		Vector2(-4, 1), Vector2(-9, -1)], INK)
	draw_line(Vector2(3, -7), Vector2(1, 2), RUST, 1.4)
	draw_line(Vector2(-10, -5), Vector2(3, 0), RUST, 0.8)
	draw_set_transform(Vector2.ZERO)
	# Saddle frame, panniers and woven blanket.
	draw_line(Vector2(42, 44), Vector2(47, 24), INK, 2.5)
	draw_line(Vector2(73, 41), Vector2(72, 26), INK, 2.5)
	draw_colored_polygon([Vector2(39, 42), Vector2(47, 31), Vector2(68, 32), Vector2(77, 43),
		Vector2(73, 64), Vector2(59, 68), Vector2(40, 63)], FOLD)
	draw_colored_polygon([Vector2(41, 43), Vector2(59, 45), Vector2(56, 64), Vector2(39, 61)], INK)
	draw_polyline([Vector2(39, 62), Vector2(59, 66), Vector2(74, 61)], RUST, 1.8)
	draw_line(Vector2(70, 35), Vector2(65, 66), RUST, 1.2)
	draw_line(Vector2(75, 44), Vector2(59, 45), RUST, 1.0)
	pass


func traveller(hand: Vector2) -> void:
	draw_line(Vector2(174, 49), Vector2(180, 118), INK, 2.0)
	draw_line(Vector2(164, 91), Vector2(168, 117), INK, 4.5)
	draw_line(Vector2(156, 93), Vector2(152, 115), INK, 4.2)
	draw_polyline([hand, Vector2(154, 71), Vector2(159, 59)], INK, 4.0)
	draw_polyline([Vector2(164, 61), Vector2(170, 73), Vector2(177, 66)], INK, 4.0)
	var flick := 2.4*sin(3.1*time + breeze*0.5)
	draw_colored_polygon([Vector2(153, 60), Vector2(162, 55), Vector2(168, 63), Vector2(167, 75),
		Vector2(172, 103), Vector2(166, 110), Vector2(155, 108), Vector2(151, 110),
		Vector2(139 + flick, 104), Vector2(148 + flick, 85)], INK)
	draw_colored_polygon([Vector2(152, 62), Vector2(161, 60), Vector2(154, 79), Vector2(149, 102),
		Vector2(138 + flick, 99), Vector2(146 + flick, 84)], FOLD)
	draw_circle(Vector2(160, 52), 6.0, INK)
	draw_line(Vector2(154, 51), Vector2(167, 49), RUST, 2.0)
	draw_line(Vector2(153, 59), Vector2(166, 57), GOLD, 1.4)
	var scarf := PackedVector2Array()
	for i in 23:
		var t := i / 22.0
		var flutter := sin(t*8.3 - time*3.9 - breeze) + 0.46*sin(t*17.0 - time*6.4)
		scarf.append(Vector2(159 - 36*t, 58.0 - 5.0*t + 3.6*t*flutter))
	draw_polyline(scarf, RUST, 2.6)
	draw_polyline(scarf, GOLD, 0.8)
	pass
