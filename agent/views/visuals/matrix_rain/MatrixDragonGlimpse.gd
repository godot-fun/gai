extends RefCounted

## Short sightings anchored to one cloud. All timing is sampled from the flight
## clock so a dropped frame or a change of window size cannot restart a gesture.
const Path := preload("res://agent/views/visuals/matrix_rain/MatrixDragonPath.gd")
const GLANCE := 1.0
const CREST := 2.0
var turn := 0.0
var sweep := 0.0
var reach := 0.0
var rise := 0.0
var zoom := 0.0
var wave := 0.0
var tilt := 0.0
var detail := Vector4.ZERO
var immersion := Vector4.ZERO
var bank := Vector4.ZERO
var eddies := Vector4.ZERO


func choose(rng: RandomNumberGenerator) -> void:
	turn = rng.randf_range(0.425, 0.54)
	sweep = rng.randf_range(0.34, 0.52) * (-1.0 if rng.randf() < 0.5 else 1.0)
	reach = rng.randf_range(110.0, 156.0)
	rise = rng.randf_range(58.0, 106.0)
	zoom = rng.randf_range(1.16, 1.32)
	wave = rng.randf_range(0.0, TAU)
	pass


## The eye lands on a second point before the skull follows. A short blink
## breaks the stare. On the way back the chin tucks into the original cloud.
func peek(spine: PackedVector4Array, view: Vector2, anchor: Vector2, unit: float,
		facing: float, phase: float, duration: float, departure: float) -> void:
	var out := smoothstep(0.065, 0.33, phase)
	var back := smoothstep(0.695, 0.95, phase)
	var lift := out * (1.0 - back) * (1.0 - departure)
	var still := smoothstep(0.22, 0.35, phase) * (1.0 - smoothstep(0.68, 0.805, phase))
	var change := (phase - turn) * duration
	var gaze := signf(sweep) * (1.0 - 2.0 * smoothstep(-0.075, 0.065, change))
	var follow := smoothstep(0.01, 0.64, change)
	var pitch := sweep * (1.0 - 1.93 * follow)
	var breath := sin(phase * 11.0 + wave)
	tilt = facing * (lerpf(0.12 - 0.56 * back, pitch, still) + 0.027 * breath)
	var yaw := 0.13 + 0.48 * smoothstep(-0.22, 0.38, change) - 0.33 * smoothstep(0.61, 0.75, phase)
	var blink := 1.0 - smoothstep(0.012, 0.106, absf(change + 0.13))
	detail = Vector4(GLANCE, yaw, gaze * still, blink)
	var center := anchor * view
	var x := (reach + 14.0 * breath - 25.0 * follow) * lift
	var y := -rise if anchor.y > 0.46 else rise * 0.65
	var scale := unit * lerpf(0.77, zoom + 0.025 * breath, lift)
	var head := center + Vector2(-facing * x, (y - 21.0 * pitch + 5.0 * breath) * lift + 43.0 * back) * unit
	# The nose turns inwards. Give the whiskers room for the whole sweep,
	# including the last curl as the dragon dips its chin and retreats.
	var room := 320.0 * scale
	head.x = clampf(head.x, room, view.x - room)
	head.y = clampf(head.y, 262.0 * scale, view.y - 257.0 * scale)
	spine.fill(Vector4(head.x, head.y, 0.0, scale))
	immersion = Vector4(lerpf(-290.0, 124.0, lift), 1.0, 102.0, 0.0)
	var cloud := smoothstep(0.0, 0.19, phase) * (1.0 - smoothstep(0.84, 1.0, phase))
	bank = Vector4(center.x, center.y, cloud, 0.25 + 0.64 * sin(lift * PI))
	var temple := head + Vector2(88.0 * facing, -38.0).rotated(tilt) * scale
	var chin := head + Vector2(36.0 * facing, 74.0).rotated(tilt) * scale
	eddies = Vector4(temple.x, temple.y, chin.x, chin.y)
	pass


static func point_at(spine: PackedVector4Array, index: float) -> Vector4:
	var i := floori(index)
	return spine[i].lerp(spine[i + 1], index - i)


## Integrate a rolling tangent along the actual bones. As the crest travels
## toward the tail, new scales cross the surface and both ends dive in depth.
func roll(spine: PackedVector4Array, step: float, view: Vector2, anchor: Vector2,
		unit: float, facing: float, phase: float, departure: float) -> void:
	var center := anchor * view
	var direction := -1.0 if anchor.y < turn else 1.0
	var lift := smoothstep(0.09, 0.36, phase) * (1.0 - smoothstep(0.64, 0.93, phase)) * (1.0 - departure)
	var angle := wave + phase * (9.2 + sweep * 2.6)
	var swell := sin(angle)
	var mid := lerpf(284.0, 945.0, phase)
	var width := lerpf(-148.0, 293.0 + 35.0 * swell, lift)
	immersion = Vector4(mid, 1.0, 144.0, width)
	tilt = 0.0
	detail = Vector4(CREST, angle, lift, 0.0)
	var cloud := smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.77, 1.0, phase))
	bank = Vector4(center.x, center.y, cloud, 0.24 + 0.50 * lift)
	var shift := (0.5 - phase) * reach * 2.45
	var arch := (rise + 72.0 + 36.0 * swell) * lift
	var crest := center + Vector2(shift * facing, (50.0 - arch) * direction) * unit
	var depth := Path.FOCAL / lerpf(0.86, zoom + 0.13 + 0.06 * swell, lift)
	var p := Vector3.ZERO
	var bend := 1.06 * cos(angle)
	spine[0] = Vector4.ZERO
	for i in range(1, spine.size()):
		var s := (i - 0.5) * step - mid
		var pitch := sin(s * 0.0072 + bend) * 1.03 + 0.20 * swell
		var yaw := 0.55 * sin(clampf(s * 0.006, -PI * 0.5, PI * 0.5)) + 0.18 * swell
		var flat := cos(yaw)
		p += Vector3(facing * cos(pitch) * flat, direction * sin(pitch) * flat, sin(yaw)) * step
		spine[i] = Vector4(p.x, p.y, p.z, 0.0)
	# Recenter on a fractional bone to avoid a one-joint jump as scales pass.
	var origin := point_at(spine, mid / step)
	var lower := -Vector2.INF
	var upper := Vector2.INF
	for i in spine.size():
		var delta := spine[i] - origin
		var scale := unit * Path.FOCAL / (depth + delta.z)
		var point := Vector2(delta.x, delta.y) * scale
		spine[i] = Vector4(point.x, point.y, scale, 0.0)
		# Frame the projecting fins, progressively releasing the constraint
		# beyond the two mist lines instead of snapping from joint to joint.
		var behind := maxf(0.0, absf(i * step - mid) - width - 115.0)
		var margin := Vector2.ONE * ((132.0 - 0.046 * i * step) * scale - behind * behind * unit / 140.0)
		lower = lower.max(margin - point)
		upper = upper.min(view - margin - point)
	crest = crest.clamp(lower, upper)
	for i in spine.size():
		spine[i].x += crest.x
		spine[i].y += crest.y
	var flank := maxf(0.0, width) * 0.94
	var front := point_at(spine, (mid - flank) / step)
	var rear := point_at(spine, (mid + flank) / step)
	eddies = Vector4(front.x, front.y, rear.x, rear.y)
	pass
