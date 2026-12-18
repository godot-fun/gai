extends RefCounted

## The same articulated body carries the silk, blade, bow, safety line and
## puppet strings. Segment lengths are constant. Y increases towards the floor.
enum Move { WIRE, SWORD, BOW, DRIFT, PUPPET}
const CYCLE := 5.2
const CONTACT := 0.48
const WIRE_Y := 531.0
const THIGH := 90.0
const CALF := 88.0
const FOOT := 30.0
const ARM := 62.0
const FOREARM := 54.0
var hip := Vector2.ZERO
var shoulder := Vector2.ZERO
var neck := Vector2.ZERO
var face := 0.0
var knees := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var ankles := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var toes := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var elbows := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var wrists := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var palms := PackedVector2Array([Vector2.ZERO, Vector2.ZERO])
var anchor := Vector2.ZERO
var weight := 0.0
var lift := 0.0
var phase := 0.0
var tilt := 0.0
var prop := Vector4.ZERO
var trail := PackedVector4Array()


static func tip(start: Vector2, angle: float, length: float) -> Vector2:
	return start + Vector2.DOWN.rotated(-deg_to_rad(angle)) * length


static func curve(t: float, keys: Array) -> float:
	for i in range(2, keys.size(), 2):
		if t <= keys[i]:
			return lerpf(keys[i - 1], keys[i + 1], smoothstep(keys[i - 2], keys[i], t))
	return keys.back()


## Circle intersection. Choose the signed branch before the reach limit
## so that a wrist or knee won't suddenly invert near full extension.
static func hinge(a: Vector2, b: Vector2, upper: float, lower: float, sign_side: float) -> Vector2:
	var length := clampf(a.distance_to(b), absf(upper - lower) + 0.0001, upper + lower)
	var axis := a.direction_to(b)
	var along := (length * length + upper * upper - lower * lower) / (2.0 * length)
	return a + axis * along + Vector2(axis.y, -axis.x) * sqrt(maxf(0.0, upper * upper - along * along)) * sign_side


func leg(i: int, a: float, b: float, f: float) -> void:
	knees[i] = tip(hip, a, THIGH)
	ankles[i] = tip(knees[i], b, CALF)
	toes[i] = tip(ankles[i], f, FOOT)
	pass


func plant(i: int, point: Vector2, angle: float, side: float = 1.0) -> void:
	toes[i] = point
	ankles[i] = tip(point, angle, -FOOT)
	knees[i] = hinge(hip, ankles[i], THIGH, CALF, side)
	pass


func spine(body: float, head: float) -> void:
	tilt = body
	shoulder = tip(hip, 180.0 - body, 101.0)
	neck = tip(shoulder, 180.0 - body * 0.43, 15.0)
	face = deg_to_rad(head)
	pass


func arm_root(i: int) -> Vector2:
	return shoulder + (Vector2(-12.0, 0.0) if i == 0 else Vector2(13.0, 1.0))


func arm(i: int, a: float, b: float, f: float) -> void:
	elbows[i] = tip(arm_root(i), a, ARM)
	wrists[i] = tip(elbows[i], b, FOREARM)
	palms[i] = tip(wrists[i], f, 11.5)
	pass


func reach(i: int, palm: Vector2, hand_angle: float, side: float) -> void:
	var root := arm_root(i)
	var wrist := tip(palm, hand_angle, -11.5)
	var offset := wrist - root
	var length := clampf(offset.length(), absf(ARM - FOREARM) + 0.01, ARM + FOREARM)
	wrists[i] = root + (offset.normalized() if offset.length_squared() > 0.00001 else Vector2.DOWN) * length
	elbows[i] = hinge(root, wrists[i], ARM, FOREARM, side)
	palms[i] = tip(wrists[i], hand_angle, 11.5)
	pass


func dance(sec: float) -> void:
	var q := fposmod(sec, CYCLE) / CYCLE
	var g := minf(q / CONTACT, 1.0)
	var u := maxf((q - CONTACT) / (1.0 - CONTACT), 0.0)
	var on_wire := q <= CONTACT
	var camera := 512.0 * (smoothstep(0.0, 1.0, g) - 0.5)
	var dx := 208.0 * sin(deg_to_rad(24.0))
	phase = q
	lift = 4.0 * u * (1.0 - u)
	weight = curve(g, [0, 0, 0.17, 1, 0.41, 0.54, 0.63, 0.4, 0.81, 0.65, 1, 0]) if on_wire else 0.0
	anchor = Vector2(600.0 - camera, WIRE_Y + 58.0 * weight)
	hip.x = anchor.x + (lerpf(-dx, dx, g) if on_wire else lerpf(dx, 512.0 - dx, u))
	var resting := 208.0 * cos(deg_to_rad(24.0))
	if on_wire:
		var foot := curve(g, [0, 24, 0.28, 69, 0.55, 55, 0.82, 28, 1, -24])
		var compression := curve(g, [0, 0, 0.19, 43, 0.5, 18, 0.66, 17, 0.81, 29, 1, 0])
		var ankle := tip(anchor, foot, -FOOT)
		var height := sqrt(maxf(1.0, pow(THIGH + CALF, 2.0) - pow(ankle.x - hip.x, 2.0)))
		hip.y = maxf(anchor.y - resting + compression, ankle.y - height)
		plant(0, anchor, foot)
		leg(1, curve(g, [0, -42, 0.17, -23, 0.39, 6, 0.60, 45, 0.80, 71, 1, 72]),
			curve(g, [0, -88, 0.21, -89, 0.44, -76, 0.67, -31, 0.83, -8, 1, 25]),
			curve(g, [0, -98, 0.29, -75, 0.5, -45, 0.74, -5, 1, 35]))
	else:
		hip.y = WIRE_Y - resting - 93.0 * lift
		leg(0, curve(u, [0, -24, 0.47, -77, 0.72, -68, 1, -42]), curve(u, [0, -24, 0.44, -95, 0.76, -104, 1, -88]),
			curve(u, [0, -24, 0.44, -103, 0.76, -110, 1, -98]))
		leg(1, curve(u, [0, 72, 0.44, 88, 0.65, 80, 1, 24]), curve(u, [0, 25, 0.43, 82, 0.65, 73, 1, 24]),
			curve(u, [0, 35, 0.43, 85, 0.66, 74, 1, 24]))
	spine(curve(q, [0, 10, 0.10, 24, 0.23, 9, 0.36, -2, 0.48, 4, 0.73, 15, 0.91, 10, 1, 10]),
		curve(q, [0, 1, 0.1, 20, 0.29, -8, 0.5, -14, 0.75, -6, 1, 1]))
	var back := curve(q, [0, -98, 0.13, -76, 0.31, -148, 0.48, -121, 0.76, -88, 1, -98])
	arm(0, back, back - 13.0, back + 15.0)
	var front := curve(q, [0, 101, 0.13, 79, 0.29, 127, 0.45, 172, 0.72, 114, 1, 101])
	arm(1, curve(q, [0, 94, 0.12, 57, 0.3, 42, 0.47, 112, 0.74, 129, 1, 94]), front, front - 21.0)
	prop = Vector4.ZERO
	pass


func stance(shift: float, sink: float, lean: float) -> void:
	hip = Vector2(492.0 + shift, 400.0 + sink)
	spine(lean, -5.0 + lean * 0.43)
	plant(0, Vector2(382.0, 541.0), -66.0, 1.0)
	plant(1, Vector2(624.0, 541.0), 70.0, 1.0)
	anchor = toes[1]
	pass


func sword(t: float) -> void:
	var wind := smoothstep(0.1, 1.22, t)
	var swing := smoothstep(1.18, 1.95, t)
	var cut := smoothstep(1.51, 2.43, t)
	var settle := smoothstep(2.62, 4.34, t)
	stance(-17.0 * wind + 44.0 * swing - 11.0 * settle, 27.0 * wind - 26.0 * swing + 8.0 * cut, -12.0 * wind + 35.0 * swing - 17.0 * settle)
	var draw_from := hip + Vector2(-28.0, -5.0)
	reach(0, draw_from.lerp(shoulder + Vector2(-130.0, 14.0), swing), -68.0, -1.0)
	var hand := draw_from + Vector2(26.0 + 24.0 * wind, -21.0 - 15.0 * wind)
	hand = hand.lerp(shoulder + Vector2(39.0, -123.0), swing).lerp(shoulder + Vector2(136.0, 21.0), cut)
	# An outward draw clears the shoulder. A straight interpolation through
	# its centre would force the elbow through the inner IK singularity.
	hand.x += 69.0 * sin(PI * swing) * (1.0 - cut)
	hand += Vector2(-24.0, 44.0) * settle
	reach(1, hand, lerpf(136.0, 67.0, cut), -1.0)
	var blade := curve(t, [0, -217, 1.18, -217, 1.86, -138, 2.55, 17, 2.96, 9, 4.4, -27])
	prop = Vector4(deg_to_rad(blade), swing, cut, settle)
	lift = sin(PI * cut)
	pass


func bow(t: float) -> void:
	var draw := smoothstep(0.3, 1.96, t)
	var recoil := smoothstep(2.28, 2.48, t)
	var relax := smoothstep(3.5, 4.7, t)
	stance(-9.0 * draw + 6.0 * recoil, 12.0 - 11.0 * draw + 8.0 * recoil, 9.0 - 14.0 * draw + 8.0 * recoil)
	var angle := lerpf(56.0, 94.0, draw) - 27.0 * relax + sin(23.0 * t) * recoil * exp(-3.9 * maxf(0.0, t - 2.28)) * 4.0
	arm(1, angle, angle + 2.0, angle)
	var pinch := palms[1] - Vector2(68.0 + 110.0 * draw + 32.0 * recoil, 0.0)
	reach(0, pinch, 90.0, 1.0)
	var flight := maxf(0.0, t - 2.28)
	var string := lerpf(palms[0].x, palms[1].x - 68.0, smoothstep(0.0, 0.12, flight))
	string += sin(49.0 * flight) * 16.0 * exp(-5.2 * flight)
	prop = Vector4(string, flight, draw, relax)
	pass


func drift(t: float) -> void:
	var push := smoothstep(0.62, 1.53, t)
	var flight := maxf(0.0, t - 1.53)
	var roll := 15.0 - 17.0 * push + 12.0 * flight
	hip = Vector2(487.0 + 19.0 * push - 49.0 * flight, 395.0 - sin(t * 1.38) * 26.0 + 13.0 * flight)
	spine(roll, roll - 11.0)
	leg(0, -42.0 - roll, -73.0 - roll, -31.0 - roll)
	leg(1, 33.0 - roll, -24.0 - roll, 15.0 - roll)
	arm(0, -72.0 - roll, -49.0 - roll, -35.0 - roll)
	arm(1, 37.0 + 56.0 * push + 6.0 * flight, 147.0 - 54.0 * push + 18.0 * sin(flight), 90.0 + 13.0 * flight)
	lift = 1.0
	anchor = palms[1] + Vector2(70.0, 0.0)
	if flight > 0.0:
		# Continue from the actual contact point, independently of body rotation.
		var origin := tip(Vector2(506.0, 395.0 - sin(1.53 * 1.38) * 26.0), 182.0, 101.0)
		anchor = tip(origin + Vector2(13.0, 1.0), 93.0, 116.0) + Vector2(81.5, 0.0) + Vector2(105.0, -27.0) * flight
	prop = Vector4(anchor.x, anchor.y, flight * 0.82, push)
	pass


func puppet(t: float) -> void:
	var pull := smoothstep(0.1, 1.3, t)
	var age := maxf(t - 1.83, 0.0)
	var drop := smoothstep(0.0, 0.41, age)
	var catch := smoothstep(0.7, 2.53, age)
	var sway := 34.0 * sin(5.5 * age) * exp(-age * 1.23)
	hip = Vector2(570.0 + 41.0 * pull - 17.0 * drop + sway, 410.0 - 105.0 * pull + 55.0 * (drop - catch))
	spine(4.0 - 13.0 * pull + 39.0 * (drop - catch) + 0.47 * sway, 7.0 + 0.73 * sway + 23.0 * (drop - catch))
	leg(0, -32.0 * pull + sway, -14.0 - 30.0 * pull - 0.5 * sway, -21.0)
	leg(1, 12.0 + 47.0 * pull - sway, -5.0 + 5.0 * pull + 0.8 * sway, 22.0)
	arm(0, -45.0 - 95.0 * pull, -19.0 - 77.0 * pull - 0.6 * sway, -54.0)
	arm(1, 51.0 + 77.0 * pull - 103.0 * drop + 65.0 * catch, 11.0 + 123.0 * pull - 135.0 * drop + sway + 69.0 * catch, 35.0 + sway)
	anchor = wrists[1]
	prop = Vector4(drop, catch, age, sway)
	pass


func pose(move: Move, t: float) -> void:
	weight = 0.0
	phase = t / CYCLE
	lift = 0.0
	match move:
		Move.WIRE:
			dance(t)
		Move.SWORD:
			trail.resize(17)
			for i in range(16, -1, -1):
				sword(maxf(t - 0.047 * i, 0.0))
				trail[i] = pair(palms[1], palms[1] + Vector2.from_angle(prop.x) * 212.0)
		Move.BOW:
			bow(minf(t, 2.28))
			var release := Vector2(prop.x, palms[1].y)
			if t > 2.28:
				bow(t)
			var dt := maxf(0.0, t - 2.28)
			anchor = release + Vector2(693.0 * dt, 35.0 * dt * dt - 16.0 * dt)
		Move.DRIFT:
			drift(t)
		Move.PUPPET:
			puppet(t)
	pass


static func pair(a: Vector2, b: Vector2) -> Vector4:
	return Vector4(a.x, a.y, b.x, b.y)


func joints() -> PackedVector4Array:
	return PackedVector4Array([
		pair(hip, shoulder), Vector4(neck.x, neck.y, face, tilt),
		pair(knees[0], ankles[0]), pair(knees[1], ankles[1]), pair(toes[0], toes[1]),
		pair(elbows[0], wrists[0]), pair(elbows[1], wrists[1]), pair(palms[0], palms[1]),
		Vector4(anchor.x, anchor.y, weight, lift), Vector4(phase, 0, 0, 0), prop,
	])
