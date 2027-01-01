extends Node2D

## Small, backlit foreground silhouette. The animal stands on the ridge.
## Its head, halter, reins and the traveller's scarf move in the same wind.
const SIZE := Vector2i(224, 128)
const SCALE := 4
const INK := Color(0.0, 0.0, 0.0)
const FOLD := Color(0.082, 0.085, 0.0)
const CLOTH := Color(0.11, 0.51, 0.0)
const LIGHT := Color(0.19, 0.0, 1.0)
const RUST := Color(0.48, 0.0, 0.0)
const GOLD := Color(0.94, 0.0, 0.0)

var breeze := 0.0
var time := 0.0
var lift := 0.0
var grip := Vector2.ZERO
var shaft := Vector2.UP
var hook := Vector2.ZERO
var lantern := Vector2.ZERO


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


## As the palace fades, the traveller raises the staff to look for it.
## The response trails the change of focus. The lantern hangs from a
## fixed-length chain, with its position shared by the light and the drawing.
func pose(seconds: float, wind: float, inversion: Vector2) -> Vector3:
	time = seconds
	breeze = wind
	var phase := inversion.x - 0.24
	var wave := 0.5 + 0.5 * cos(phase)
	lift = smoothstep(0.52, 0.944, wave * wave * wave * wave * inversion.y)
	var lean := lerpf(-0.081, 0.016, lift) + 0.012 * sin(time * 2.18) * lift
	shaft = Vector2.UP.rotated(lean)
	grip = Vector2(176.0 + 4.5 * lift, 66.0 - 16.0 * lift)
	hook = grip + shaft * 23.0 + Vector2(10.0, -1.4).rotated(lean)
	var sway := 0.17 * sin(time * 2.57) + 0.105 * sin(4.12 * time + 0.23 * breeze)
	sway -= 0.37 * sin(phase * 3.2) * lift * (1.0 - lift)
	lantern = hook + Vector2(0.0, 12.0).rotated(-sway)
	queue_redraw()
	(get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	return Vector3(lantern.x / SIZE.x, lantern.y / SIZE.y, lift)


func _draw() -> void:
	var nod := sin(time * 0.96) + 0.46 * sin(time * 2.61) + 1.39 * pow(maxf(0.0, sin(time * 0.82)), 4.0)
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


## Cubic outlines keep the features legible at the silhouette's small
## screen size. Each segment starts at the previous end point.
func profile(points: PackedVector2Array, dye: Color = INK) -> void:
	var shape := PackedVector2Array()
	shape.append(points[0])
	for i in range(0, points.size() - 1, 3):
		for j in range(1, 7):
			shape.append(points[i].bezier_interpolate(points[i + 1], points[i + 2], points[i + 3], j / 6.0))
	draw_colored_polygon(shape, dye)
	pass


func camel(bridle: Vector2) -> void:
	# Far legs, hock and knee.
	draw_polyline([Vector2(39, 61), Vector2(46, 76), Vector2(39, 87), Vector2(48, 111), Vector2(50, 116)], INK, 3.4)
	draw_polyline([Vector2(81, 62), Vector2(77, 87), Vector2(73, 109), Vector2(74, 113)], INK, 3.5)
	profile([Vector2(28,55), Vector2(43,54), Vector2(51,60), Vector2(41,72),
		Vector2(37,77), Vector2(31,81), Vector2(29,86), Vector2(28,94), Vector2(29,105), Vector2(32,114),
		Vector2(32,117), Vector2(29,119), Vector2(27,115), Vector2(27,106), Vector2(24,97), Vector2(24,86),
		Vector2(26,77), Vector2(31,73), Vector2(28,65)])
	profile([Vector2(75,56), Vector2(85,52), Vector2(93,59), Vector2(91,68),
		Vector2(90,79), Vector2(96,82), Vector2(93,91), Vector2(92,97), Vector2(91,108), Vector2(95,111),
		Vector2(94,113), Vector2(91,113), Vector2(89,110), Vector2(87,103), Vector2(90,92), Vector2(88,86),
		Vector2(87,80), Vector2(78,68), Vector2(76,65)])
	draw_circle(Vector2(39,87), 2.59, INK)
	draw_circle(Vector2(77,87), 2.38, INK)
	for foot: Vector2 in [Vector2(32, 117), Vector2(51, 115), Vector2(76, 112), Vector2(95, 111)]:
		draw_line(foot - Vector2(3.5, 1), foot + Vector2(3.7, 0), INK, 3.8)
	var tail := 3.0 * sin(time * 1.7) + 1.4 * sin(time * 3.0)
	var tuft := Vector2(18 + tail, 82)
	# Sweep the strand as a stroked curve. Its width stays constant as the
	# tip reverses direction, even at maximum deflection.
	var strand := PackedVector2Array()
	for i in 14:
		strand.append(Vector2(35,48).bezier_interpolate(Vector2(22,52), Vector2(25,72), tuft, i / 13.0))
	draw_polyline(strand, INK, 1.98)
	profile([tuft - Vector2(0,2), tuft + Vector2(-1,2), tuft + Vector2(-5,5), tuft + Vector2(-1,9),
		tuft + Vector2(3,5), tuft + Vector2(2,2), tuft + Vector2(0.9,-2)])
	# Shoulder, belly and single hump.
	profile([Vector2(27,60), Vector2(25,48), Vector2(35,45), Vector2(43,40),
		Vector2(49,35), Vector2(51,27), Vector2(59,27), Vector2(69,27), Vector2(72,42), Vector2(80,43),
		Vector2(89,43), Vector2(92,53), Vector2(91,61), Vector2(89,72), Vector2(81,68), Vector2(72,68),
		Vector2(65,67), Vector2(58,74), Vector2(43,70), Vector2(33,68), Vector2(29,66), Vector2(27,61)])
	# The throat and the back of the neck bend with the halter.
	profile([Vector2(78,43), Vector2(89,42), Vector2(93,59), Vector2(99,54),
		Vector2(105,49), bridle + Vector2(-18,4), bridle + Vector2(-13,-6),
		bridle + Vector2(-10,-12), bridle + Vector2(-1,-8), bridle + Vector2(-3,1),
		bridle + Vector2(-9,12), Vector2(116,67), Vector2(102,70),
		Vector2(94,73), Vector2(86,67), Vector2(80,63)])
	draw_polyline([Vector2(87,52), Vector2(95,60), Vector2(101,59), bridle + Vector2(-11,3)], FOLD, 2.4)
	draw_polyline([Vector2(95,56), Vector2(100,57), bridle + Vector2(-12,-4)], RUST, 0.87)
	draw_polyline([Vector2(38,66), Vector2(28,86), Vector2(29,104)], FOLD, 1.3)
	draw_polyline([Vector2(86,71), Vector2(92,86), Vector2(91,103)], FOLD, 1.2)
	for i in 5:
		var t := i * 0.25
		var point := Vector2(90 + 19 * t, 57 + 9 * sin(t * PI))
		draw_circle(point, 1.3, RUST if i % 2 == 0 else CLOTH)
		draw_line(point, point + Vector2(-1,3.1), RUST, 0.94)
	draw_set_transform(bridle)
	profile([Vector2(-13,-5), Vector2(-18,-10), Vector2(-16,-14), Vector2(-11,-11),
		Vector2(-6,-13), Vector2(-3,-9), Vector2(3,-8), Vector2(10,-7), Vector2(13,-4), Vector2(11,0),
		Vector2(10,4), Vector2(6,1), Vector2(4,2), Vector2(-1,4), Vector2(-7,2), Vector2(-10,-1)])
	draw_line(Vector2(6,0), Vector2(11,-0.5), FOLD, 0.97)
	draw_circle(Vector2(8,-4), 0.88, RUST)
	draw_line(Vector2(3, -7), Vector2(1, 2), RUST, 1.4)
	draw_line(Vector2(-10,-10), Vector2(-6,-2), CLOTH, 1.25)
	draw_line(Vector2(-10, -5), Vector2(3, 0), RUST, 0.8)
	draw_circle(Vector2(-3,-5), 0.86, GOLD)
	draw_circle(Vector2(0,0), 1.6, RUST)
	draw_line(Vector2(0,0), Vector2(-1.1 + sin(time * 2.4),6), RUST, 0.85)
	draw_set_transform(Vector2.ZERO)
	saddle()
	pass


func saddle() -> void:
	draw_line(Vector2(42, 44), Vector2(47, 24), INK, 2.5)
	draw_line(Vector2(73, 41), Vector2(72, 26), INK, 2.5)
	draw_colored_polygon([Vector2(39, 42), Vector2(47, 31), Vector2(68, 32), Vector2(77, 43),
		Vector2(73, 64), Vector2(59, 68), Vector2(40, 63)], FOLD)
	draw_colored_polygon([Vector2(41, 43), Vector2(59, 45), Vector2(56, 64), Vector2(39, 61)], INK)
	draw_polyline([Vector2(39, 62), Vector2(59, 66), Vector2(74, 61)], RUST, 1.8)
	draw_line(Vector2(70, 35), Vector2(65, 66), RUST, 1.2)
	draw_line(Vector2(75, 44), Vector2(59, 45), RUST, 1.0)
	draw_line(Vector2(45, 36), Vector2(69, 35), CLOTH, 4.1)
	draw_line(Vector2(42, 37), Vector2(71, 36), RUST, 0.85)
	draw_line(Vector2(37, 43), Vector2(61, 45), RUST, 1.42)
	draw_line(Vector2(49, 44), Vector2(47, 61), FOLD, 1.44)
	draw_line(Vector2(41, 47), Vector2(57, 48), FOLD, 1.44)
	var knot := Vector2(48, 52)
	draw_circle(knot, 2.0, CLOTH)
	draw_circle(knot, 1.05, RUST)
	for i in 7:
		var hem := Vector2(41 + i * 5, 62.0 + sin(i * 0.484) * 3.0)
		draw_circle(hem, 1.23, RUST if i % 2 == 0 else CLOTH)
		draw_line(hem, hem + Vector2(-1.5 + sin(time * 2.51 + i),5), FOLD, 1.04)
	draw_line(Vector2(46, 30), Vector2(63, 29), INK, 6.0)
	draw_line(Vector2(51, 28), Vector2(62, 28), FOLD, 1.8)
	draw_line(Vector2(55, 26), Vector2(55, 31), RUST, 1.0)
	pass


## Solve the two arm segments with the elbow below the shoulder.
func holding_arm() -> void:
	var shoulder := Vector2(164, 61)
	var direction := (grip - shoulder).normalized()
	var distance := grip.distance_to(shoulder)
	var along := (distance * distance + 13.0 * 13.0 - 10.0 * 10.0) / (2.0 * distance)
	var bend := sqrt(maxf(0.0, 13.0 * 13.0 - along * along))
	var elbow := shoulder + direction * along + Vector2(-direction.y, direction.x) * bend
	draw_polyline([shoulder, elbow, grip], INK, 4.5)
	draw_line(shoulder, elbow, INK, 6.0)
	draw_line(shoulder, elbow, FOLD, 1.7)
	draw_circle(grip, 2.46, INK)
	draw_line(grip - shaft * 1.5, grip + shaft * 1.5, RUST, 1.2)
	pass


func traveller(hand: Vector2) -> void:
	var top := grip + shaft * 23.0
	draw_line(top, grip - shaft * 52.0, INK, 2.2)
	draw_line(top - shaft * 1.6, hook, INK, 1.9)
	draw_circle(top, 2.6, RUST)
	draw_line(hook, lantern, INK, 1.07)
	draw_line(lantern, lantern + Vector2(-1.2, 9.0), RUST, 1.34)
	draw_colored_polygon([lantern + Vector2(0,-6),lantern + Vector2(4,-2),lantern + Vector2(2,4),
		lantern + Vector2(-2,4),lantern + Vector2(-4,-2)], INK)
	draw_line(lantern + Vector2(0,-2.5), lantern + Vector2(0,2.9), LIGHT, 4.52)
	draw_line(Vector2(164, 91), Vector2(168, 117), INK, 4.5)
	draw_line(Vector2(156, 93), Vector2(152, 115), INK, 4.2)
	draw_polyline([hand, Vector2(154, 71), Vector2(159, 59)], INK, 4.0)
	holding_arm()
	var flick := 2.92 * sin(3.1*time + breeze*0.5)
	profile([Vector2(152,60), Vector2(160,54), Vector2(167,55), Vector2(167,64),
		Vector2(168,78), Vector2(165,82), Vector2(172,103), Vector2(170,113), Vector2(158,105), Vector2(152,110),
		Vector2(148,112), Vector2(143 + flick,104), Vector2(136 + flick,104),
		Vector2(152 + flick,85), Vector2(146,79), Vector2(151,63)])
	profile([Vector2(152,61), Vector2(156,61), Vector2(160,63), Vector2(157,70),
		Vector2(152,84), Vector2(154,95), Vector2(149,103),
		Vector2(145,101), Vector2(141 + flick,98), Vector2(136 + flick,100),
		Vector2(147 + flick,86), Vector2(146,73), Vector2(151,63)], FOLD)
	profile([Vector2(163,64), Vector2(161,80), Vector2(168,87), Vector2(169,99),
		Vector2(167,103), Vector2(163,103), Vector2(162,107),
		Vector2(161,97), Vector2(155,89), Vector2(162,67)], CLOTH)
	draw_line(Vector2(151+flick,87),Vector2(143+flick,100), RUST, 0.98)
	draw_line(Vector2(154,71), Vector2(165,75), RUST, 1.4)
	draw_line(Vector2(166,76), Vector2(168,95), RUST, 1.01)
	draw_set_transform(Vector2(160, 57), -0.207 * lift)
	draw_circle(Vector2(0,-5), 6.0, INK)
	draw_circle(Vector2(-3,-7), 5.44, INK)
	draw_colored_polygon([Vector2(4,-8), Vector2(8,-4), Vector2(5,-3), Vector2(4,0), Vector2(2,-4)], INK)
	draw_arc(Vector2(0,-5), 6.41, 3.9, 5.64, 9, FOLD, 1.6)
	draw_line(Vector2(2,-9), Vector2(7,-4), FOLD, 1.46)
	draw_line(Vector2(-6,-6), Vector2(7,-8), RUST, 2.0)
	draw_set_transform(Vector2.ZERO)
	draw_line(Vector2(153, 59), Vector2(166, 57), GOLD, 1.4)
	var scarf := PackedVector2Array()
	for i in 32:
		var t := i / 31.0
		var flutter := sin(t*8.3 - time*3.9 - breeze) + 0.46*sin(t*17.0 - time*6.4 - 0.47*breeze)
		scarf.append(Vector2(159.0 - 34.0 * t, 58.0 - (6.6 + 2.8 * lift) * t + (4.6 + 0.84 * lift) * t * flutter))
	draw_polyline(scarf, RUST, 3.35)
	draw_polyline(scarf, GOLD, 0.8)
	pass
