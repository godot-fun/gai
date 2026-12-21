class_name EventHorizonCamera
extends RefCounted

## A pin-hole camera with an off-axis lens shift. The raymarch shaders build their
## rays from exactly these basis vectors, and the gravity bed projects/unprojects
## through the same math — so page elements are pulled to the hole that is drawn.
## Ported from `gl/CameraRig.ts`.

const DEG := PI / 180.0
## critical impact parameter of a Schwarzschild hole, in units of r_s
const B_CRIT := 1.5 * sqrt(3.0)

## Fraction of one primary orbit spent in the steep descent.
const FALL_DURATION := 0.24
## One period of all foreground speeds and the gas textures.
const FLIGHT_WRAP := 256.0

var pos := Vector3(0.0, 0.0, 30.0)
var target := Vector3.ZERO
var fwd := Vector3(0.0, 0.0, -1.0)
var right := Vector3(1.0, 0.0, 0.0)
var up := Vector3(0.0, 1.0, 0.0)
var tan_x := 0.5
var tan_y := 0.3
var shift_x := 0.0
var shift_y := 0.0
var width := 1.0
var height := 1.0
var bank := 0.0
var approach := 0.0
var rush := 0.0
var swing := 0.0
var lift := 0.0
## Observer travel in foreground columns and its rate in columns per second.
var flight := Vector2.ZERO


func set_viewport(w: float, h: float) -> void:
	width = maxf(1.0, w)
	height = maxf(1.0, h)
	pass


func set_lens(lens_tan_y: float, lens_shift_x := 0.0, lens_shift_y := 0.0) -> void:
	tan_y = lens_tan_y
	tan_x = lens_tan_y * (width / height)
	shift_x = lens_shift_x
	shift_y = lens_shift_y
	pass


## A fast descent followed by a slower, rising turn. The observer and
## the primary body share one clock so a skipped frame cannot desync them.
func follow_infall(clock: float, period: float, gain: float) -> void:
	if gain <= 0.0:
		approach = 0.0
		rush = 0.0
		swing = 0.0
		lift = 0.0
		flight = Vector2.ZERO
		return
	var turns := clock / period - 0.09
	var phase := fposmod(turns, 1.0)
	var orbit_index := floori(turns)
	var hand := 1.0 if orbit_index % 2 == 0 else -1.0
	# Advance by the golden angle between passes. Only change the depth
	# and direction at rest, where the displacement and velocity vanish.
	var weight := gain * (0.9 + 0.1 * cos(orbit_index * 2.39996323 + 0.9))
	var coast := smoothstep(0.0, 0.45, phase)
	var t := clampf((phase - 0.32) / FALL_DURATION, 0.0, 1.0)
	var fall := smoothstep(0.0, 1.0, t)
	var recovery := pow(1.0 - smoothstep(0.57, 1.0, phase), 1.34)
	approach = weight * (0.18 * coast + 0.82 * fall) * recovery
	rush = weight * 4.0 * t * (1.0 - t)
	swing = hand * approach * (1.0 - 1.85 * smoothstep(0.49, 0.83, phase))
	lift = weight * smoothstep(0.54, 0.74, phase) * (1.0 - smoothstep(0.74, 1.0, phase))
	# Mix uniform travel with the descent. Subtract the linear phase
	# to make the offset periodic. The derivative sets the shutter length.
	var travel := clock / period + 0.74 * (fall - phase)
	var speed := lerpf(1.0, 6.0 * t * (1.0 - t) / FALL_DURATION, 0.74) / period
	flight = Vector2(fposmod(travel, FLIGHT_WRAP), speed)
	pass


func orbit(orbit_distance: float, elev: float, azim: float, roll := 0.0) -> void:
	var ce := cos(elev)
	pos = Vector3(
		target.x + orbit_distance * sin(azim) * ce,
		target.y + orbit_distance * sin(elev),
		target.z + orbit_distance * cos(azim) * ce
	)
	update_basis(roll)
	pass


func aim(look_pos: Vector3, look_target: Vector3, roll := 0.0) -> void:
	pos = look_pos
	target = look_target
	update_basis(roll)
	pass


func update_basis(roll := 0.0) -> void:
	bank = roll
	fwd = (target - pos).normalized()
	var world_up := Vector3(0.0, 0.0, -1.0) if absf(fwd.y) > 0.995 else Vector3(0.0, 1.0, 0.0)
	right = fwd.cross(world_up).normalized()
	up = right.cross(fwd).normalized()
	if roll != 0.0:
		var c := cos(roll)
		var s := sin(roll)
		var rx := right.x * c + up.x * s
		var ry := right.y * c + up.y * s
		var rz := right.z * c + up.z * s
		up = Vector3(up.x * c - right.x * s, up.y * c - right.y * s, up.z * c - right.z * s)
		right = Vector3(rx, ry, rz)
	pass


func distance() -> float:
	return pos.distance_to(target)


## World to stage px. The returned dictionary carries screen, depth and whether the
## point is in front of the camera.
func project(point: Vector3) -> Dictionary:
	var d := point - pos
	var vz := d.dot(fwd)
	var vx := d.dot(right)
	var vy := d.dot(up)
	var depth := maxf(vz, 1e-3)
	var nx := vx / (depth * tan_x) + shift_x
	var ny := vy / (depth * tan_y) + shift_y
	return {
		"screen": Vector2((nx + 1.0) * 0.5 * width, (1.0 - ny) * 0.5 * height),
		"depth": vz,
		"front": vz > 1e-3,
	}


## Allocation-free variant of [method project] for per-frame inner loops:
## returns (screen.x, screen.y, view depth). A non-positive depth means behind the camera.
func project_fast(x: float, y: float, z: float) -> Vector3:
	var dx := x - pos.x
	var dy := y - pos.y
	var dz := z - pos.z
	var vz := dx * fwd.x + dy * fwd.y + dz * fwd.z
	var vx := dx * right.x + dy * right.y + dz * right.z
	var vy := dx * up.x + dy * up.y + dz * up.z
	var depth := maxf(vz, 1e-3)
	var nx := vx / (depth * tan_x) + shift_x
	var ny := vy / (depth * tan_y) + shift_y
	return Vector3((nx + 1.0) * 0.5 * width, (1.0 - ny) * 0.5 * height, vz)


## Stage px to the plane through the target facing the camera (the sky plane).
func unproject_to_sky_plane(px: float, py: float) -> Vector3:
	var nx := (px / width) * 2.0 - 1.0 - shift_x
	var ny := 1.0 - (py / height) * 2.0 - shift_y
	var d := fwd + right * (nx * tan_x) + up * (ny * tan_y)
	return pos + d * distance()


## Stage px to the disk plane y = 0. Returns null when the ray misses it.
func unproject_to_disk(px: float, py: float) -> Variant:
	var nx := (px / width) * 2.0 - 1.0 - shift_x
	var ny := 1.0 - (py / height) * 2.0 - shift_y
	var d := fwd + right * (nx * tan_x) + up * (ny * tan_y)
	if absf(d.y) < 1e-4:
		return null
	var t := -pos.y / d.y
	if t <= 0.0:
		return null
	return pos + d * t


## World units per stage pixel at a given view depth.
func world_per_px(depth: float) -> float:
	return (2.0 * depth * tan_y) / height


## Stage px of the target (the black hole).
func target_screen() -> Vector2:
	return Vector2((shift_x + 1.0) * 0.5 * width, (1.0 - shift_y) * 0.5 * height)


## The ray integrator starts with unit velocity at finite distance D. Its conserved
## energy is E² = 1 - h²/D³. Solve h/E = B_CRIT for the critical ray.
func critical_impact() -> float:
	var d := maxf(distance(), 1.0)
	return 1.0 / sqrt(1.0 / (B_CRIT * B_CRIT) + 1.0 / (d * d * d))


## Use the same cone for projected debris and the shader's photon ring.
func shadow_radius_px() -> float:
	var s := minf(0.9999, critical_impact() / maxf(distance(), 1.0))
	var t := s / sqrt(1.0 - s * s)
	return (t / tan_y) * 0.5 * height


static func smooth_step(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Composition for the observatory. Landscape keeps the hole right of centre so the
## page reads on the left; portrait lifts it into the upper third and widens the
## lens so the whole disk survives the narrow frame instead of being cropped.
static func observatory_framing(aspect: float) -> Dictionary:
	var land_tan := tan(17.0 * DEG)
	var land_shift_x := 0.3
	var land_shift_y := 0.03
	var land_dist := 29.0
	var portrait_tan := minf(tan(28.0 * DEG) / maxf(aspect, 0.3), 1.25)
	var portrait_shift_x := 0.0
	var portrait_shift_y := 0.3
	var portrait_dist := 22.0
	var t := smooth_step(0.72, 1.3, aspect)
	return {
		"tan_y": lerpf(portrait_tan, land_tan, t),
		"shift_x": lerpf(portrait_shift_x, land_shift_x, t),
		"shift_y": lerpf(portrait_shift_y, land_shift_y, t),
		"dist": lerpf(portrait_dist, land_dist, t),
	}


static func universe_tan_y(aspect: float) -> float:
	var land := tan(23.0 * DEG)
	var portrait := minf(tan(31.0 * DEG) / maxf(aspect, 0.3), 1.3)
	var t := smooth_step(0.72, 1.3, aspect)
	return lerpf(portrait, land, t)
