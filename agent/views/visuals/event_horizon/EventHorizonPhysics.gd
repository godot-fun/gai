class_name EventHorizonPhysics
extends RefCounted

## The force field everything falls through, plus the thin-lens model used for matter
## behind the hole. World units: Schwarzschild radius r_s = 1, black hole at origin.
## Ported from `systems/Physics.ts` (GravityField + LensModel).

const GM := 420.0


static func smooth(a: float, b: float, x: float) -> float:
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Thin-lens imaging of matter behind the hole. A point at depth dz behind the hole's
## plane, seen from distance D, has Einstein radius sqrt(2 r_s dz / (D (D + dz))),
## floored just outside the shadow where the strong-field images actually sit.
class LensModel extends RefCounted:
	var distance := 29.0
	var k_px := 1000.0
	var floor_px := 100.0
	## > 0: behind the hole (value = shadow-mask strength), <= 0: in front
	var sm := -1.0

	func configure(camera: EventHorizonCamera, shadow_px: float) -> void:
		distance = camera.distance()
		k_px = (camera.height * 0.5) / camera.tan_y
		floor_px = shadow_px * 1.03
		pass

	## Einstein radius in px for a point at view depth; also sets [member sm].
	func theta(depth: float) -> float:
		var dz := depth - distance
		if dz <= 0.0:
			sm = -1.0
			return 0.0
		sm = maxf(0.001, EventHorizonPhysics.smooth(0.0, 0.8, dz))
		var te := sqrt((2.0 * dz) / (distance * (distance + dz))) * k_px
		return maxf(te, floor_px) * EventHorizonPhysics.smooth(0.0, 1.5, dz)


class GravityField extends RefCounted:
	var g := 0.0
	var flow_f := 0.0
	var drag := 0.2
	var inflow := 0.15
	var settle := 0.0
	var consume := 0.0
	var ax := 0.0
	var ay := 0.0
	var az := 0.0
	## rotation axes: view axis = -(towards camera), disk axis = -y (clockwise)
	var vax := 0.0
	var vay := 0.0
	var vaz := -1.0

	func set_frame(params: EventHorizonParams, camera: EventHorizonCamera) -> void:
		g = EventHorizonPhysics.GM * params.gravity
		# Some swirl reads as an accretion flow, too much keeps matter in orbit forever
		# instead of taking it into the hole.
		flow_f = 0.25 * params.swirl
		drag = params.drag
		# inward drift of the accretion flow: slow at first, then decisive
		inflow = 0.24 + params.consume * 1.45
		settle = 0.9 * params.swirl
		consume = params.consume
		var d := maxf(camera.distance(), 1.0)
		vax = -(camera.pos.x - camera.target.x) / d
		vay = -(camera.pos.y - camera.target.y) / d
		vaz = -(camera.pos.z - camera.target.z) / d
		pass

	## Computes acceleration into ax/ay/az for a point with a mass coupling.
	func accel(x: float, y: float, z: float, vx: float, vy: float, vz: float, coupling: float) -> void:
		var r2 := x * x + y * y + z * z
		var r := sqrt(r2) + 1e-6
		# Paczynski-Wiita potential reproduces the ISCO at 3 r_s and the plunge inside
		var rr := maxf(r - 1.0, 0.3)
		var inv := g / (rr * rr + 0.04) / r
		var acc_x := -x * inv
		var acc_y := -y * inv
		var acc_z := -z * inv
		var plunge := 1.0 - EventHorizonPhysics.smooth(1.7, 3.0, r)

		# swirl axis blends from the view axis (far) to the disk axis (near)
		var w := EventHorizonPhysics.smooth(3.5, 15.0, r)
		var axis_x := vax * w
		var axis_y := vay * w - (1.0 - w)
		var axis_z := vaz * w
		var al := sqrt(axis_x * axis_x + axis_y * axis_y + axis_z * axis_z)
		if al <= 0.0:
			al = 1.0
		axis_x /= al
		axis_y /= al
		axis_z /= al

		# tangential direction axis x p
		var tx := axis_y * z - axis_z * y
		var ty := axis_z * x - axis_x * z
		var tz := axis_x * y - axis_y * x
		var tl := sqrt(tx * tx + ty * ty + tz * tz)
		var vc := minf(30.0, sqrt(g * r) / rr)
		if tl > 1e-4:
			var k := (flow_f * (1.0 - plunge * 0.75) * vc * minf(1.0, tl / 1.5)) / tl
			tx *= k
			ty *= k
			tz *= k
		else:
			tx = 0.0
			ty = 0.0
			tz = 0.0
		# inward drift of the flow
		var vin := (inflow + plunge * 1.1) * vc
		var ux := tx - (x / r) * vin
		var uy := ty - (y / r) * vin
		var uz := tz - (z / r) * vin
		var k2 := drag * coupling
		acc_x -= k2 * (vx - ux)
		acc_y -= k2 * (vy - uy)
		acc_z -= k2 * (vz - uz)

		# settle into the plane perpendicular to the swirl axis
		var s := settle * (1.0 - w * 0.75)
		if s > 0.0:
			var h := x * axis_x + y * axis_y + z * axis_z
			var hv := vx * axis_x + vy * axis_y + vz * axis_z
			var f := h * s * 1.4 + hv * s * 1.1
			acc_x -= axis_x * f
			acc_y -= axis_y * f
			acc_z -= axis_z * f
		if consume > 0.0:
			var c := (consume * 14.0) / r
			acc_x -= x * c
			acc_y -= y * c
			acc_z -= z * c
		ax = acc_x
		ay = acc_y
		az = acc_z
		pass
