extends RefCounted

## Traces are sampled at earlier points on the actual path. The same instant
## has the same silhouette at 24 or 120 frames per second.
const SAMPLES := 16


static func trail(canvas: Control, path: PackedVector2Array, tint: Color, width: float, strength: float, bright: bool) -> void:
	if strength <= 0.005 or path.size() < 2 or path[0].distance_squared_to(path[-1]) < 1.0:
		return
	var colors := PackedColorArray()
	var mist := PackedColorArray()
	for j in path.size():
		var u := j / float(path.size() - 1)
		var alpha := strength * (1.0 - u) * (1.0 - u)
		colors.append(Color(tint, alpha))
		if bright:
			mist.append(Color(tint, alpha * 0.18))
	if bright:
		canvas.draw_polyline_colors(path, mist, width * 4.6, true)
	canvas.draw_polyline_colors(path, colors, width, true)
	pass


## At the very end there is just one gold point. Two streams approach it
## from opposite bearings with the most distant stars leading the turn.
static func gather(source: Vector2, bearing: float, radius: float, t: float, slot: int) -> Vector2:
	var gap := angle_difference(source.angle(), bearing)
	var distance := absf(gap) / PI
	var wait := 0.48 * (1.0 - distance) + 0.35 * (slot % 8) / 7.0
	var u := smoothstep(-1.66 + wait, 0.0, t)
	var turn := ease(u, -1.37)
	var bow := (0.051 + 0.062 * sin(slot * 5.83)) * sin(u * PI)
	return Vector2.from_angle(source.angle() + gap * turn) * (lerpf(source.length(), radius, u * u) - bow)


## Use a polar arc to keep the incoming stars clear of the central inscription.
static func approach(destination: Vector2, slot: int, phase: float, hero: bool) -> Vector2:
	var left := 1.0 - clampf(phase, 0.0, 1.0)
	var drift := left * left
	var gain := 0.64 + 0.18 * cos(slot * 9.72)
	var twist := -1.41 - 0.54 * sin(slot * 2.61)
	if hero:
		gain = 0.92
		twist = -3.02 + slot * 1.02
	var distance := destination.length() + gain * drift
	return Vector2.from_angle(destination.angle() + twist * drift) * distance


static func incoming(canvas: Control, target: Vector2, slot: int, phase: float, side: float, alpha: float, hero: bool) -> Vector2:
	var pos := canvas.size * 0.5 + side * approach(target, slot, phase, hero)
	if phase <= 0.0 or phase >= 1.14:
		return pos
	var path := PackedVector2Array()
	var lag := 0.28 if hero else 0.17
	for i in SAMPLES:
		var t := phase - lag * i / (SAMPLES - 1)
		if t <= 0.0:
			break
		path.append(canvas.size * 0.5 + side * approach(target, slot, t, hero))
	var color := TaiChiGlowDrawing.gold() if hero or slot % 2 == 0 else TaiChiGlowDrawing.rice_paper()
	trail(canvas, path, color, maxf(1.0, side * (0.0031 if hero else 0.00136)), alpha * 0.89, hero)
	return pos


static func beacon(canvas: Control, pos: Vector2, radius: float, alpha: float) -> void:
	var gold := TaiChiGlowDrawing.gold()
	var white := TaiChiGlowDrawing.rice_paper()
	var shade := Color("151024") if ThemeColor.is_dark_theme() else Color("fff1cf")
	TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 11.0, Color(shade, alpha * 0.91))
	TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 8.8, Color(gold, alpha * 0.72))
	TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 4.1, Color(gold, alpha))
	for i in 4:
		var axis := Vector2.from_angle(i * PI / 4.0)
		var ray := axis * radius * (5.3 if i % 2 == 0 else 2.47)
		var w := axis.orthogonal() * radius * 0.24
		var star := PackedVector2Array([pos - ray, pos - w, pos + ray, pos + w])
		canvas.draw_colored_polygon(star, Color(white, alpha * 0.83))
	canvas.draw_circle(pos, radius * 1.16, Color(gold, alpha), true, -1.0, true)
	canvas.draw_circle(pos, radius * 0.81, Color(white, alpha), true, -1.0, true)
	pass
