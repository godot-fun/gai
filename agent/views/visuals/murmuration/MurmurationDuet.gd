extends RefCounted

## Two constellations pass above and below one another. Store the present and
## a slightly earlier pose together. This lets the GPU orient each small bird
## along the instantaneous motion of its own part of a beating wing.
const Swift := preload("res://agent/views/visuals/murmuration/MurmurationSwift.gd")
const MIDPOINT := 26.65
const STEP := 1.0 / 48.0
const STRIDE := 6
const STATIONS := 18
const SPACING := 0.0625

var weight := 0.0
var ascent := Vector2.ZERO
var poses := PackedVector4Array()
var trails := PackedVector4Array()
var frames: Array[Transform3D] = []


func _init() -> void:
	poses.resize(6 * STRIDE)
	frames.resize(4)
	trails.resize(2 * STATIONS)
	pass


func sample(clock: float, period: float, sky: Vector2, top: float, opening: int, gathering: float) -> void:
	var time := fmod(clock, period) - MIDPOINT
	var reveal := smoothstep(-4.71, -2.62, time) * (1.0 - smoothstep(2.52, 4.48, time))
	weight = reveal * (1.0 - smoothstep(0.0, 0.88, gathering))
	if weight <= 0.0:
		return
	var mirror := 1.0 if (floori(clock / period) + opening) % 2 == 0 else -1.0
	for i in 4:
		pose(i, time - (STEP if i >= 2 else 0.0), sky, top, mirror)
	# Reconstruct the last second of wingtip positions from the trajectory.
	# No history can stretch, lag or survive a seek or a change of viewport.
	for j in range(1, STATIONS):
		pose(2 + j * 2, time - j * SPACING, sky, top, mirror)
		pose(3 + j * 2, time - j * SPACING, sky, top, mirror)
	pass


func pose(i: int, time: float, sky: Vector2, top: float, mirror: float) -> void:
	var partner := i % 2
	var a := 0.78 * time + 0.21 + 0.081 * sin(1.12 * time)
	a += partner * (PI + 0.14 * sin(1.35 * time + 0.61))
	var portrait := 1.0 - smoothstep(0.75, 1.59, sky.x / sky.y)
	var rx := sky.x * (0.197 + 0.028 * portrait)
	var ry := sky.y * (0.187 + 0.034 * portrait)
	var azimuth := Vector2(mirror * rx * sin(a), -ry * cos(a)).angle()
	var unit := minf(sky.x, sky.y)
	var depth := cos(a - 0.64)
	var centre := Vector3(sky.x * 0.5 - mirror * rx * cos(a), top + sky.y * 0.50 - ry * sin(a), 0.36 * unit * depth)
	var phase := time * (4.1 + partner * 0.73) - 0.51 + partner * 1.67 + 0.24 * sin(2.9 * time)
	var cross := sin(a) * sin(a)
	var power := (0.42 + 0.28 * cos(1.56 * time + partner)) * (1.0 - 0.78 * cross)
	var steer := 0.43 + 0.40 * cross
	var cycle := Vector4(phase, power, steer * mirror, time)
	var bank := 0.18 + (0.81 - 0.57 * portrait) * cross + 0.13 * sin(2.33 * time + partner)
	var pitch := -0.29 * sin(a - 0.64) + 0.057 * cos(phase)
	var spread := minf(unit * 0.42, sky.x * (0.235 + 0.159 * cross * portrait))
	var wing := spread * (0.93 + 0.137 * depth) * (1.0 - 0.129 * cross * (1.0 - portrait))
	var body := Basis(Vector3.UP, -pitch) * Basis(Vector3.RIGHT, bank * mirror)
	var roll := Basis(Vector3.BACK, -azimuth) * body
	var frame := Transform3D(roll.scaled(Vector3(1.0, -1.0, 1.0) * wing), centre)
	var left := Swift.joint(-1.0, cycle)
	var right := Swift.joint(1.0, cycle)
	var station := i if i < 2 else i - 2
	centre = frame_centre(frame, cycle, left, right, sky, top, -1 if i == 2 or i == 3 else station)
	if i >= 4:
		return
	frame.origin = centre
	frames[i] = frame
	store_pose(i, frame, cycle, left, right)
	pass


## A final upstroke on successful completion. Retain the duet poses so a
## response can end at any point, including halfway through the crossing.
func ascend(age: float, sky: Vector2, top: float, opening: int) -> void:
	var side := 1.0 if opening % 2 == 0 else -1.0
	var unit := minf(sky.x, sky.y)
	var portrait := 1.0 - smoothstep(0.70, 1.67, sky.x / sky.y)
	for i in 2:
		var t := age - STEP * i
		var climb := maxf(0.0, t - 0.81)
		var lift := 0.722 - 0.35 * t - 3.30 * climb * climb
		var turn := 0.14 * t + 0.68 * climb * climb
		var centre := Vector2(sky.x * 0.5 + unit * side * (turn - 0.091), top + sky.y * lift)
		var angle := PI * 0.5 - side * (0.18 + 0.21 * sin(3.21 * t - 0.54))
		var phase := 7.83 * (t - 0.57)
		var power := 0.66 - 0.31 * smoothstep(0.0, 0.23, abs(t - 0.72))
		var cycle := Vector4(phase, power, side * 0.42, t)
		var bank := side * (0.44 * sin(4.3 * t - 2.13) + 0.16)
		var body := Basis(Vector3.UP, 0.19 - 0.17 * cos(phase)) * Basis(Vector3.RIGHT, bank)
		var tilt := Basis(Vector3.BACK, angle) * body
		var span := lerpf(0.597, 0.393, portrait) * (1.0 - 0.64 * smoothstep(0.81, 1.29, t))
		var frame := Transform3D(tilt.scaled(Vector3(1.0, -1.0, 1.0) * unit * span), Vector3(centre.x, centre.y, 0.19 * unit))
		store_pose(4 + i, frame, cycle, Swift.joint(-1.0, cycle), Swift.joint(1.0, cycle))
		if i == 0:
			ascent = centre
	pass


func store_pose(i: int, frame: Transform3D, cycle: Vector4, left: Vector4, right: Vector4) -> void:
	var start := STRIDE * i
	for axis in 3:
		var v := frame.basis[axis]
		poses[start + axis] = Vector4(v.x, v.y, v.z, frame.origin[axis])
	poses[start + 3] = cycle
	poses[start + 4] = left
	poses[start + 5] = right
	pass


## The outer feathers can sweep far outside an ellipse on a pitched turn.
## Follow their projected envelope before it reaches the toolbar or an edge.
func frame_centre(frame: Transform3D, cycle: Vector4, left: Vector4, right: Vector4, sky: Vector2, top: float, station: int) -> Vector3:
	var unit := minf(sky.x, sky.y)
	var bounds := Rect2()
	var pair := Vector4.ZERO
	for side: float in [-1.0, 1.0]:
		for serial: int in [0, 2, 5]:
			var tip := Swift.primary_tip(side, cycle, left if side < 0.0 else right, serial)
			var p := frame.basis * tip
			var projected := Vector2(p.x, p.y) / (1.0 - 0.41 * p.z / unit)
			bounds = bounds.expand(projected)
			if serial == 0:
				if side < 0.0:
					pair.x = projected.x
					pair.y = projected.y
				else:
					pair.z = projected.x
					pair.w = projected.y
	var margin := unit * 0.081
	var centre := frame.origin
	centre.x = soft_bound(centre.x, margin - bounds.position.x, sky.x - margin - bounds.end.x, margin)
	centre.y = top + soft_bound(centre.y - top, margin - bounds.position.y, sky.y - margin - bounds.end.y, margin)
	if station >= 0:
		trails[station] = pair + Vector4(centre.x, centre.y, centre.x, centre.y)
	return centre


func soft_bound(value: float, low: float, high: float, width: float) -> float:
	var first := clampf(0.5 + (low - value) / (2.0 * width), 0.0, 1.0)
	var last := clampf(0.5 + (value - high) / (2.0 * width), 0.0, 1.0)
	return clampf(value, low - width, high + width) + width * (first * first - last * last)


## The near boids fly around the two silhouettes rather than locking to
## individual feathers. Their separation and steering limits stay in effect.
func escort(tag: float, lane: Vector3, previous: bool) -> Vector3:
	var group := mini(1, floori(2.0 * tag))
	var u := tag * 2.0 - group
	var side := (u - 0.5) * 2.0
	var point := Vector3(0.10 - 0.54 * pow(side, 4.0) + 0.21 * lane.x, side, 0.25 * lane.y)
	if lane.z > 0.5:
		point = Vector3(-0.65 + u * 1.12, 0.15 * lane.x, 0.17 * lane.y)
	return frames[group + (2 if previous else 0)] * point
