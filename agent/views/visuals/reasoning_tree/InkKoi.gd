extends "TreeMesh.gd"

## A koi in profile. Local X is arc length from the mouth towards the tail.
## Each fin is a membrane between two cubic edges, not a sprite.
enum Part { BODY, TAIL, DORSAL, FIN, BARBEL, DROPLET, SPLASH }

var rng := RandomNumberGenerator.new()


func build() -> void:
	rng.seed = 0x4B4F49
	# Forked caudal fin, upper and lower lobes.
	for side: float in [1.0, -1.0]:
		var flip := Vector2(1.0, side)
		membrane(Part.TAIL, [
			Vector2(71, 3) * flip, Vector2(95, 5) * flip, Vector2(103, 34) * flip, Vector2(151, 27) * flip,
			Vector2(72, -1) * flip, Vector2(92, -1) * flip, Vector2(104, 1) * flip, Vector2(116, 0) * flip,
		], 1.0)
	membrane(Part.DORSAL, [
		Vector2(23, 12), Vector2(41, 27), Vector2(49, 16), Vector2(76, 12),
		Vector2(23, 12), Vector2(46, 9), Vector2(62, 3), Vector2(75, 4),
	], 0.4)
	membrane(Part.FIN, [
		Vector2(53, -6), Vector2(66, -13), Vector2(72, -22), Vector2(98, -19),
		Vector2(52, -6), Vector2(65, -5), Vector2(82, -10), Vector2(98, -19),
	], 0.6)
	body()
	membrane(Part.FIN, [
		Vector2(22, -3), Vector2(38, 0), Vector2(51, -10), Vector2(68, -26),
		Vector2(22, -3), Vector2(26, -22), Vector2(56, -28), Vector2(68, -26),
	], 0.81)
	for side: float in [-1.0, 1.0]:
		membrane(Part.BARBEL, [
			Vector2(2, -2), Vector2(-5, -9), Vector2(2, -18), Vector2(19, -16 + side * 6),
			Vector2(1, -2), Vector2(-7, -9), Vector2(4, -20), Vector2(19, -16 + side * 6),
		], 0.61)
	# Droplets released by the trailing edges share their initial velocity.
	for i in range(106):
		var data := Vector4(rng.randf_range(0.07, 1.0), rng.randf_range(-90, 32), rng.randf_range(-76, 76), rng.randf_range(0.9, 3.3))
		spray(Part.DROPLET, data)
	# On entry the water fans out first, followed by the thinner wake of the tail.
	for i in range(68):
		var speed := rng.randf_range(114.0, 328.0)
		var delay := rng.randf_range(0.0, 0.21)
		var spread := rng.randf_range(-152, 179)
		spray(Part.SPLASH, Vector4(delay, spread, speed, rng.randf_range(1.2, 4.4)))
	pass


func spray(part: Part, data: Vector4) -> void:
	var color := Color(float(part) / 255.0, 0.0, rng.randf(), 1.0)
	quad(points.size())
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		push(Vector2.ZERO, corner, color, data)
	pass


func body() -> void:
	const SECTIONS := 56
	for i in range(SECTIONS + 1):
		var t := 0.5 - 0.5 * cos(PI * float(i) / SECTIONS)
		var r := 15.5 * pow(maxf(0.0, sin(PI * pow(t, 0.68))), 0.65) * (1.0 - 0.36 * t) + 1.4
		var center := Vector2(82.0 * t, 1.6 * sin(t * PI))
		var color := Color(float(Part.BODY) / 255.0, 1.0, 0.0, 1.0)
		if i < SECTIONS:
			quad(points.size())
		var pad := 1.0 + 1.25 / r
		for side: float in [-1.0, 1.0]:
			push(center + Vector2(0.0, side * r * pad), Vector2(side * pad, t), color, Vector4.ZERO)
	pass


func membrane(part: Part, edges: Array[Vector2], flex: float) -> void:
	const SECTIONS := 23
	var color := Color(float(part) / 255.0, flex, rng.randf(), 1.0)
	for i in range(SECTIONS + 1):
		var t := float(i) / SECTIONS
		var a := edges[0].bezier_interpolate(edges[1], edges[2], edges[3], t)
		var b := edges[4].bezier_interpolate(edges[5], edges[6], edges[7], t)
		if i < SECTIONS:
			quad(points.size())
		push(a, Vector2(-1, t), color, Vector4.ZERO)
		push(b, Vector2(1, t), color, Vector4.ZERO)
	pass
