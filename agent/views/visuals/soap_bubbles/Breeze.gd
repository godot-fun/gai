extends RefCounted

## An occasional crosswind carries one dandelion seed and up to two petals.
## Independent randomness keeps the existing bubble and tool trajectories intact.
const SHADER: Shader = preload("res://agent/views/visuals/soap_bubbles/Breeze.gdshader")
const FIBRES := 76
const CROWN_RADII := Vector2(0.92, 0.43) # Projected canopy in seed radii.
const REACH := 0.095
const FADE_OUT := 0.42
const MAX_SLIDE_SPEED := 0.25 # Limit normal correction in viewport heights per second.
const MAX_PULSES := 3 # Per flying piece, including tears still on the way.
const PULSE_WIDTH := 0.068
const PULSE_DRAG := 5.2
# Samples of petal()'s zero contour in (shifted x, sheet y). The rim curves
# most sharply around the lobes and notch. Undo the shift once per petal.
const PETAL_OUTLINE := [
	Vector2(0.912, -0.401), Vector2(0.891, -0.169), Vector2(0.813, 0.040), Vector2(0.677, 0.263),
	Vector2(0.500, 0.488), Vector2(0.352, 0.656), Vector2(0.177, 0.849), Vector2(0.000, 1.000),
	Vector2(-0.162, 0.857), Vector2(-0.332, 0.650), Vector2(-0.514, 0.415), Vector2(-0.649, 0.210),
	Vector2(-0.760, -0.012), Vector2(-0.825, -0.240), Vector2(-0.808, -0.525), Vector2(-0.724, -0.663),
	Vector2(-0.602, -0.751), Vector2(-0.442, -0.880), Vector2(-0.327, -0.902), Vector2(-0.047, -0.881),
	Vector2(0.277, -1.037), Vector2(0.610, -0.969), Vector2(0.805, -0.755), Vector2(0.893, -0.546)
]


## Exact damped rotation over a step with a constant target. Retain
## momentum through a reversal and stop integrating once at rest.
class AngularMotion extends RefCounted:
	var angle := 0.0
	var speed := 0.0

	func at_rest() -> bool:
		return angle == 0.0 and speed == 0.0

	func reset() -> void:
		angle = 0.0
		speed = 0.0
		pass

	func advance(delta: float, target: float, rate: float, drag: float, limit: float) -> void:
		var decay := exp(-drag * delta)
		var c := cos(rate * delta) * decay
		var s := sin(rate * delta) * decay / rate
		var offset := angle - target
		angle = clampf(target + (c + drag * s) * offset + s * speed, -limit, limit)
		speed = (c - drag * s) * speed - (rate * rate + drag * drag) * s * offset
		if absf(angle) < 0.00001 and absf(speed) < 0.0001:
			reset()
		pass


## One supporting film at a time. The seed keeps flying independently.
## Keep the last local shape for a short release if that film disappears.
class CanopyContact extends RefCounted:
	var film_id := 0
	var support := Vector4.ZERO # Origin in film coordinates, signed slip, load.
	var ellipse := Vector4.ZERO # Columns mapping the canopy axes into that film.

	func clear() -> void:
		film_id = 0
		support = Vector4.ZERO
		ellipse = Vector4.ZERO
		pass

	func relax(delta: float) -> void:
		if film_id == 0:
			return
		support.w *= exp(-26.0 * delta)
		if support.w < 0.002:
			clear()
		pass

	func settle(delta: float, id: int, target: Vector4, axes: Vector4) -> void:
		if film_id != 0:
			target.z = lerpf(support.z, target.z, 1.0 - exp(-18.0 * delta))
		target.w = lerpf(support.w, target.w, 1.0 - exp(-29.0 * delta))
		film_id = id
		support = target
		ellipse = axes
		pass


## One grazing edge at a time. The attachment patch stays in the canopy's
## frame while both components of its displacement spring back on release.
class FibreBrush extends RefCounted:
	var source: Drifter
	var state := Vector4.ZERO # local point.xy, elastic displacement.zw
	var horizontal := AngularMotion.new()
	var vertical := AngularMotion.new()

	func clear() -> void:
		source = null
		state = Vector4.ZERO
		horizontal.reset()
		vertical.reset()
		pass

	func advance(delta: float, owner: Drifter, target: Vector4) -> void:
		if owner == null and source == null:
			return
		var point := Vector2(state.x, state.y)
		if owner != null:
			var hit := Vector2(target.x, target.y)
			point = hit if source == null else point.lerp(hit, 1.0 - exp(-32.0 * delta))
			source = owner
		horizontal.advance(delta, target.z, 16.0, 13.0, 0.35)
		vertical.advance(delta, target.w, 16.0, 13.0, 0.35)
		if owner == null and horizontal.at_rest() and vertical.at_rest():
			clear()
			return
		state = Vector4(point.x, point.y, horizontal.angle, vertical.angle)
		pass


class Drifter extends RefCounted:
	var is_seed: bool
	var sprite: MeshInstance2D
	var center := Vector2.ZERO
	var velocity := Vector2.ZERO
	var push := Vector2.ZERO
	var draft := Vector2.ZERO
	var updraft := Vector2.ZERO
	var age := 0.0
	var lifetime := 0.0
	var radius := 0.0
	var phase := 0.0
	var rotation := 0.0
	var roll := 0.0
	var pitch := 0.0
	var tint := 0.0
	var spin := 0.0
	# Local air or the residual glide after release. Keep pointer impulses separate.
	var deflection := Vector2.ZERO
	var pulses := PackedVector3Array() # Outward impulse.xy and seconds since arrival.
	var pulse_velocity := Vector2.ZERO
	var tilt := AngularMotion.new()
	# A second motion relative to the whole piece, for the hanging
	# seed or the extra roll induced by a passing wake.
	var swing := AngularMotion.new()
	var canopy: CanopyContact
	var brush: FibreBrush
	var canopy_bend := Vector2.ZERO
	var carried_flow := Vector2.ZERO
	var wake_shear := 0.0
	var roll_kick := 0.0
	var roll_rate := 0.0
	var film_id := 0
	var brushed_at := -INF
	var outline := PackedVector3Array()
	var outline_tint := -1.0

	func _init(dandelion: bool) -> void:
		is_seed = dandelion
		if is_seed:
			canopy = CanopyContact.new()
			brush = FibreBrush.new()
		pass

	func airborne() -> bool:
		return age >= 0.0 and age < lifetime

	func exposure() -> float:
		return smoothstep(0.05, 0.55, age) * smoothstep(0.0, 1.6, lifetime - age)

	func travel_velocity() -> Vector2:
		return velocity + push + deflection + pulse_velocity

	## The projected face is largest broadside. Leave a little area for
	## the curl in the sheet even when it rolls edge-on.
	func projected_face() -> float:
		return lerpf(0.14, 1.0, absf(cos(roll) * cos(pitch)))

	func radius_pixels(height: float) -> float:
		return clampf(radius * height, 6.0, 54.0 if is_seed else 37.0)

	func visible_radius(size: Vector2) -> float:
		return radius_pixels(minf(size.y, 1.5 * size.x)) / maxf(1.0, size.y)

	func crown_center() -> Vector2:
		return Vector2(0.0, -0.66) + 0.10 * canopy_bend

	func clear_response() -> void:
		updraft = Vector2.ZERO
		deflection = Vector2.ZERO
		pulses.clear()
		pulse_velocity = Vector2.ZERO
		tilt.reset()
		swing.reset()
		if is_seed:
			canopy.clear()
			brush.clear()
		canopy_bend = Vector2.ZERO
		carried_flow = Vector2.ZERO
		wake_shear = 0.0
		roll_kick = 0.0
		roll_rate = 0.0
		film_id = 0
		brushed_at = -INF
		pass

	func release(rng: RandomNumberGenerator, origin: Vector2, delay: float, wind: float) -> void:
		clear_response()
		center = origin
		age = -delay
		lifetime = rng.randf_range(10.5, 13.0) if is_seed else 11.0
		radius = rng.randf_range(0.034, 0.044) if is_seed else rng.randf_range(0.019, 0.029)
		phase = rng.randf() * TAU
		spin = rng.randf_range(0.82, 1.18) * (1.0 if rng.randf() < 0.5 else -1.0)
		tint = rng.randf()
		rotation = wind * 2.7 if is_seed else rng.randf_range(-PI, PI)
		roll = phase
		pitch = 0.32
		push = Vector2.ZERO
		draft = Vector2.ZERO
		velocity = Vector2(wind, 0.025) if is_seed else Vector2(0.37 * wind, 0.11)
		pass

	## The parachute leads the hanging seed. A petal slips sideways when
	## broadside to the air and descends faster while rolling edge-on.
	func advance(delta: float, air: Vector2, aspect: float) -> void:
		if age >= lifetime:
			return
		age += delta
		if age <= 0.0:
			return
		var dt := minf(age, delta)
		var sway := phase + age * absf(spin) * 1.68
		var target := air
		if is_seed:
			pitch = 0.33 + 0.10 * sin(sway * 0.83)
			roll += spin * dt * (0.33 + 0.16 * sin(sway))
			target += Vector2(0.016 * cos(sway), 0.029 + 0.038 * sin(sway))
			var lean := 2.65 * velocity.x + 0.20 * sin(sway + 0.7) + 1.8 * push.x
			rotation = lerpf(rotation, clampf(lean, -0.88, 0.88), 1.0 - exp(-3.3 * dt))
		else:
			var bank := sin(1.63 * sway)
			pitch = 0.47 * sin(sway + 0.3) + 0.16
			roll_rate = spin * (1.28 + 0.56 * bank + 3.2 * push.length())
			roll += roll_rate * dt
			rotation += dt * (0.36 * spin + 1.15 * bank + 4.0 * push.x)
			target.x = 0.37 * air.x + 0.082 * cos(1.63 * sway)
			target.y += 0.088 + 0.079 * absf(sin(roll)) - 0.025 * bank
			target += updraft
		var initial := velocity
		velocity = velocity.lerp(target + draft, 1.0 - exp(-dt * (4.0 if is_seed else 6.0)))
		var decay := exp(-3.5 * dt)
		center += (initial + velocity) * (0.5 * dt) + push * ((1.0 - decay) / 3.5)
		push *= decay
		if not pulses.is_empty() or pulse_velocity != Vector2.ZERO:
			advance_pulses(dt)
		if not is_seed:
			if deflection != Vector2.ZERO:
				drift_toward(dt, Vector2.ZERO, 5.2)
			if updraft != Vector2.ZERO or not tilt.at_rest():
				# Load the exposed face gradually, preserving the angular
				# velocity from a puff or a recent slide on the film.
				var side := Vector2.from_angle(rotation + tilt.angle)
				var lean := 1.46 * side.dot(updraft) * projected_face()
				tilt.advance(dt, lean, 13.0, 8.0, 0.46)
			if roll_kick != 0.0:
				var easing := exp(-6.2 * dt)
				roll += roll_kick * ((1.0 - easing) / 6.2)
				roll_kick = roll_kick * easing if absf(roll_kick) > 0.0001 else 0.0
			if dt > 0.0 and (wake_shear != 0.0 or not swing.at_rest()):
				bank_in_wake(dt)
		if age >= lifetime or center.x < -0.10 or center.x > aspect + 0.10 or center.y > 1.10:
			age = lifetime
			clear_response()
		pass

	## Integrate the smooth pressure pulse across this step, even when the
	## front arrives between frames. Opposing tears cancel before limiting.
	func advance_pulses(delta: float) -> void:
		var impulse := Vector2.ZERO
		for i in range(pulses.size() - 1, -1, -1):
			var gust := pulses[i]
			var before := gust.z
			gust.z += delta
			if gust.z > 0.0:
				var share := smoothstep(0.0, PULSE_WIDTH, gust.z) - smoothstep(0.0, PULSE_WIDTH, before)
				impulse += Vector2(gust.x, gust.y) * share
			if gust.z >= PULSE_WIDTH:
				pulses.remove_at(i)
			else:
				pulses[i] = gust
		if impulse == Vector2.ZERO and pulse_velocity == Vector2.ZERO:
			return
		# Half a drag step on each side of the impulse preserves the drift
		# of a short puff at both low and high refresh rates.
		var decay := exp(-PULSE_DRAG * delta * 0.5)
		var distance := (1.0 - decay) / PULSE_DRAG
		center += pulse_velocity * distance
		pulse_velocity *= decay
		if impulse != Vector2.ZERO:
			if not is_seed:
				impulse *= lerpf(0.62, 1.0, projected_face())
			var gain := 0.090 if is_seed else 0.054
			pulse_velocity = (pulse_velocity + impulse * gain).limit_length(1.18 * gain)
			var twist := impulse.dot(Vector2.from_angle(rotation + tilt.angle))
			tilt.speed = clampf(tilt.speed + twist * (6.7 if is_seed else 4.2), -9.0, 9.0)
			if not is_seed:
				roll_kick = clampf(roll_kick + 2.5 * twist, -3.0, 3.0)
		center += pulse_velocity * distance
		pulse_velocity *= decay
		if pulse_velocity.length_squared() < 0.00001 ** 2:
			pulse_velocity = Vector2.ZERO
		pass

	## Integrate the changing velocity over the step, including the tail
	## after leaving the air cushion or sliding off a film.
	func drift_toward(delta: float, target: Vector2, drag: float) -> void:
		var blend := 1.0 - exp(-drag * delta)
		center += target * delta + (deflection - target) * (blend / drag)
		deflection = deflection.lerp(target, blend)
		if deflection.length_squared() < 0.00001 ** 2:
			deflection = Vector2.ZERO
		pass

	## The near and far edges see different air speeds. Apply only the
	## change in bank so leaving the wake restores the petal's own spin.
	func bank_in_wake(delta: float) -> void:
		var target := 0.0
		if film_id == 0 and wake_shear != 0.0:
			var drive := 13.0 * wake_shear
			var area := exposure() * (0.5 + 0.5 * projected_face())
			target = 0.38 * area * drive / sqrt(1.0 + drive * drive)
		var previous := swing.angle
		swing.advance(delta, target, 7.0, 8.0, 0.40)
		var change := swing.angle - previous
		rotation += (0.23 / 0.38) * change
		roll += change
		roll_rate += change / delta
		pass

	## Bend in the canopy's own axes. The light tips yield quickly and
	## reopen more slowly. The weight below lags changes in air velocity.
	func flex_canopy(delta: float) -> void:
		var flow := deflection + pulse_velocity
		if (flow == Vector2.ZERO and canopy_bend == Vector2.ZERO
				and carried_flow == Vector2.ZERO and swing.at_rest()):
			return
		var side := Vector2.from_angle(rotation + tilt.angle)
		var local := Vector2(side.dot(flow), side.cross(flow))
		var bend := local.limit_length(0.11) / 0.11
		var rate := 24.0 if bend.length_squared() > canopy_bend.length_squared() else 12.5
		canopy_bend = canopy_bend.lerp(bend, 1.0 - exp(-rate * delta))
		if canopy_bend.length_squared() < 0.0000001:
			canopy_bend = Vector2.ZERO
		# Use the lag at mid-step so a coarse tick still catches a short gust.
		var blend := 1.0 - exp(-6.8 * delta)
		var lead := (flow - carried_flow).dot(side) * (1.0 - 0.5 * blend)
		carried_flow = carried_flow.lerp(flow, blend)
		if carried_flow.length_squared() < 0.00001 ** 2:
			carried_flow = Vector2.ZERO
		# Ease into strong impulses before the pendulum reaches its stop.
		var target := 0.18 * tanh((1.94 * lead + 0.067 * bend.x) / 0.18)
		swing.advance(delta, target, 14.0, 8.7, 0.20)
		pass

	func follow_air(delta: float, diversion: Vector2, carried: Vector2 = Vector2.ZERO) -> void:
		if (diversion == Vector2.ZERO and carried == Vector2.ZERO and deflection == Vector2.ZERO
				and tilt.at_rest()):
			return
		var weight := exposure()
		drift_toward(delta, (diversion + 0.60 * carried).limit_length(0.155) * weight, 16.0)
		var side := Vector2.from_angle(rotation)
		var lean := 2.7 * deflection.dot(side) + 1.1 * deflection.y
		var target := clampf(lean + 4.7 * weight * carried.dot(side), -0.34, 0.34)
		tilt.advance(delta, target, 10.0, 8.0, 0.46)
		pass

	## Support only the touching edge. The supporting lobe can change during
	## a roll, so carry the centre's tangential motion through release.
	func slide_along(delta: float, radial: Vector2, normal: Vector2, relative: Vector2, depth: float, detach: bool) -> void:
		var approach := maxf(0.0, -relative.dot(radial))
		var tangent := relative - relative.dot(radial) * radial
		var slip := tangent.normalized() * minf(0.038, approach * 0.26) * smoothstep(0.0, 0.055, age - brushed_at)
		center += normal * clampf(depth, 0.0, MAX_SLIDE_SPEED * delta) + slip * delta
		if detach:
			film_id = 0
			deflection = ((radial * approach + slip) * 0.62).limit_length(0.13)
		pass

	## The shader uses the same variation for the colour, twist and side bend.
	func shape_petal() -> void:
		outline_tint = tint
		outline.resize(PETAL_OUTLINE.size())
		var twist := 0.20 * (tint - 0.5) + 0.12
		for i in PETAL_OUTLINE.size():
			var point: Vector2 = PETAL_OUTLINE[i]
			var y := point.y
			var t := 0.5 - 0.5 * y
			var x := 0.94 * (point.x - 0.082 * sin(5.8 * t + tint) - 0.07 * t * t)
			var z := (0.47 + 0.11 * x) * x * x + 0.18 * y * y + twist * x * y
			outline[i] = Vector3(x, y, z)
		pass

	## Project the same sheet as Breeze.gdshader. Keep the depth of the
	## closest sample so a rolling edge can sweep across the fibres.
	func projected_edge(offset: Vector2, extent: float, inverse: Transform2D) -> Vector3:
		if outline_tint != tint:
			shape_petal()
		var u := Vector2.from_angle(rotation + tilt.angle) * extent
		var v := Vector2(-u.y, u.x)
		var cr := cos(roll)
		var sr := sin(roll)
		var x_axis := cr * u
		var z_axis := -sr * u
		var c := cos(pitch)
		var s := sin(pitch)
		var y_axis := c * v + s * z_axis
		z_axis = c * z_axis - s * v
		var best := INF
		var edge := Vector2.ZERO
		var sample := Vector3.ZERO
		for point: Vector3 in outline:
			var projected := x_axis * point.x + y_axis * point.y + z_axis * point.z
			var distance := (inverse * (offset + projected)).length_squared()
			if distance < best:
				best = distance
				edge = projected
				sample = point
		var depth := sr * sample.x + cr * (s * sample.y + c * sample.z)
		return Vector3(edge.x, edge.y, depth * extent)

	func closest_edge(offset: Vector2, extent: float, inverse: Transform2D) -> Vector2:
		var edge := projected_edge(offset, extent, inverse)
		return Vector2(edge.x, edge.y)


var parachute := Drifter.new(true)
var petal := Drifter.new(false)
var companion := Drifter.new(false)
var pieces: Array[Drifter] = [parachute, petal, companion]
var rng := RandomNumberGenerator.new()
var layer: BackBufferCopy
var wind := 0.0
var clock := 0.0
var next_pass := INF
var fade := 0.0
var last_flex := Vector3.ZERO
var last_brush := Vector4.ZERO
var showing_contact := false


func start(state: int, aspect: float) -> void:
	rng.seed = state
	for piece: Drifter in pieces:
		piece.clear_response()
		piece.age = 0.0
		piece.lifetime = 0.0
	fade = 1.0
	clock = 0.0
	begin_pass(aspect, true)
	pass


## Cancel delayed arrivals immediately. Let the existing ones fade in flight.
func stop() -> void:
	next_pass = INF
	for piece: Drifter in pieces:
		piece.film_id = 0
		piece.wake_shear = 0.0
		piece.updraft = Vector2.ZERO
		piece.pulses.clear()
		if not piece.airborne():
			piece.age = piece.lifetime
	pass


## Stagger entry and leave a quiet interval after the last piece clears.
func begin_pass(aspect: float, opening: bool) -> void:
	var heading := -1.0 if rng.randf() < 0.5 else 1.0
	wind = heading * clampf(0.088 * aspect, 0.064, 0.157)
	var choice := rng.randf()
	var seed_first := rng.randf() < (0.64 if opening else 0.52)
	var with_seed := opening or choice < 0.78
	var with_petals := opening or choice >= 0.24
	if with_seed:
		var entry := rng.randf_range(0.06, 0.12) * aspect if opening and seed_first else -0.066
		var x := entry if heading > 0.0 else aspect - entry
		var origin := Vector2(x, rng.randf_range(0.17, 0.48))
		var delay := 0.0 if seed_first or not with_petals else rng.randf_range(1.0, 2.3)
		parachute.release(rng, origin, delay, wind)
	if with_petals:
		var bank := rng.randf_range(0.53, 0.71) if seed_first else rng.randf_range(0.17, 0.49)
		var x := aspect * (bank if heading > 0.0 else 1.0 - bank)
		var y := rng.randf_range(0.05, 0.13) if opening and not seed_first else -0.042
		var delay := rng.randf_range(0.75, 1.85) if seed_first and with_seed else 0.0
		petal.release(rng, Vector2(x, y), delay, wind)
		if aspect > 1.2 and rng.randf() < 0.34:
			var trailing := Vector2(x - 0.13 * heading, -0.04)
			companion.release(rng, trailing, delay + rng.randf_range(0.55, 1.2), wind)
			companion.radius = petal.radius * 0.72
			companion.tint = lerpf(petal.tint, companion.tint, 0.4)
	next_pass = clock
	for piece: Drifter in pieces:
		next_pass = maxf(next_pass, clock + piece.lifetime - piece.age)
	next_pass += rng.randf_range(2.1, 4.8)
	pass


func advance(delta: float, aspect: float, turbulence: float) -> void:
	if fade <= 0.0:
		return
	if next_pass == INF:
		fade = move_toward(fade, 0.0, delta / FADE_OUT)
		if fade <= 0.0:
			for piece: Drifter in pieces:
				piece.age = piece.lifetime
				piece.clear_response()
			return
	clock += delta
	if clock >= next_pass:
		begin_pass(aspect, false)
	var strength := 1.0 + 0.20 * sin(1.35 * clock) + 0.12 * turbulence
	var air := Vector2(wind * strength, -0.025 * sin(clock * 1.04))
	for piece: Drifter in pieces:
		piece.advance(delta, air, aspect)
	pass


## The broad face carries air forward. Its turning edge displaces a
## smaller amount sideways, even when both pieces travel together.
func petal_air(source: Drifter, size: Vector2, canopy: float) -> Vector2:
	if not source.airborne():
		return Vector2.ZERO
	var extent := source.visible_radius(size)
	var reach := 2.70 * extent + 1.40 * canopy
	var trail_reach := 4.20 * extent + 1.55 * canopy
	var offset := parachute.center - source.center
	var distance_squared := offset.length_squared()
	if distance_squared >= trail_reach * trail_reach:
		return Vector2.ZERO
	var motion := source.travel_velocity()
	var area := source.projected_face() * minf(1.0, extent / 0.025) * source.exposure()
	var trail := Vector2.ZERO
	if source.film_id == 0 and offset.dot(motion) < 0.0:
		trail = trailing_air(offset, motion, extent, canopy, trail_reach) * area
	if distance_squared >= reach * reach:
		return trail
	var relative := motion - (parachute.velocity + parachute.push + parachute.pulse_velocity)
	var speed := relative.length()
	var direction := relative.normalized()
	var span := offset / reach
	var along := span.dot(direction)
	var lateral := span - along * direction
	var front := smoothstep(-0.58, 0.18, along) * smoothstep(0.008, 0.032, minf(speed, motion.length()))
	var air := (0.29 * motion + 0.42 * speed * lateral) * front
	var sweep := minf(0.085, extent * absf(source.roll_rate + source.roll_kick))
	air += span * (0.65 * sweep)
	return trail + air * (area * (1.0 - smoothstep(0.16, 1.0, span.length())))


## The back of a moving petal carries a narrow, widening trail. A weak
## inward component follows its centreline without pulling a seed in from afar.
func trailing_air(offset: Vector2, motion: Vector2, extent: float, canopy: float, reach: float) -> Vector2:
	var speed := motion.length()
	if speed <= 0.035:
		return Vector2.ZERO
	var forward := motion / speed
	var behind := -offset.dot(forward)
	if behind <= 0.40 * extent:
		return Vector2.ZERO
	var width := 1.1 * extent + 0.73 * canopy + 0.12 * behind
	var lateral := (offset + forward * behind) / width
	var across := lateral.length_squared()
	if across >= 1.0:
		return Vector2.ZERO
	var weight := smoothstep(0.40, 1.50, behind / extent) * (1.0 - smoothstep(0.38, 1.0, offset.length() / reach))
	weight *= (1.0 - smoothstep(0.0, 1.0, across)) * smoothstep(0.035, 0.085, speed)
	return (0.39 * motion - 0.13 * speed * lateral).limit_length(0.052) * weight


## Project the same rolled sheet used for film contacts into the canopy's
## ellipse. Ignore direct crossings and let the mesh pick the individual
## tips close enough to the moving edge.
func grazing_edge(leaf: Drifter, size: Vector2, span: float) -> Vector4:
	if not leaf.airborne() or leaf.film_id != 0:
		return Vector4.ZERO
	var offset := leaf.center - parachute.center
	var extent := leaf.visible_radius(size)
	var reach := 1.32 * extent + 1.90 * span
	if offset.length_squared() >= reach * reach:
		return Vector4.ZERO
	var motion := leaf.travel_velocity() - parachute.travel_velocity()
	var speed := motion.length()
	if speed < 0.026:
		return Vector4.ZERO
	var axes := Transform2D(parachute.rotation + parachute.tilt.angle, Vector2.ZERO)
	var crown := parachute.crown_center()
	offset -= (axes * crown) * span
	var miss := absf(offset.cross(motion)) / (speed * (0.58 * span + 0.63 * extent))
	if miss <= 0.39:
		return Vector4.ZERO
	var inverse := axes.inverse()
	var local := inverse * offset / span
	var distance := (local / CROWN_RADII).length()
	if distance <= 0.81:
		return Vector4.ZERO
	var edge := leaf.projected_edge(offset, extent, inverse.scaled(Vector2.ONE / CROWN_RADII))
	var near := inverse * (offset + Vector2(edge.x, edge.y)) / span
	var radius := (near / CROWN_RADII).length()
	var gain := smoothstep(0.37, 0.72, radius) * (1.0 - smoothstep(0.86, 1.32, radius))
	gain *= smoothstep(0.81, 1.22, distance) * smoothstep(0.39, 0.90, miss)
	gain *= parachute.exposure() * leaf.exposure() * smoothstep(0.026, 0.145, speed)
	gain *= 0.68 + 0.32 * leaf.projected_face()
	if gain < 0.004:
		return Vector4.ZERO
	# For a roll about the sheet's y-axis, dx/d(roll) = -z. Include that
	# velocity in the sweep, easing the direction through a reversal.
	var roll_speed := -edge.z * (leaf.roll_rate + leaf.roll_kick)
	var sweep := motion + Vector2.from_angle(leaf.rotation + leaf.tilt.angle) * roll_speed
	var direction := inverse * sweep / maxf(sweep.length(), 0.4 * speed)
	var point := crown + near
	var bend := (0.216 * direction - 0.079 * local.normalized()) * gain
	return Vector4(point.x, point.y, bend.x, bend.y)


## Use the settled poses after sliding. Never drag the tuft along with a
## petal or jump a live contact across the crown to the other petal.
func brush_fibres(delta: float, size: Vector2, active: bool) -> void:
	var brush := parachute.brush
	var owner: Drifter
	var target := Vector4.ZERO
	if active and parachute.canopy.support.w < 0.10 and (petal.airborne() or companion.airborne()):
		var span := parachute.visible_radius(size)
		var best := 0.0
		for i in range(1, pieces.size()):
			var leaf := pieces[i]
			if brush.source != null and brush.source != leaf:
				continue
			var hit := grazing_edge(leaf, size, span)
			var weight := hit.z * hit.z + hit.w * hit.w
			if weight > best:
				best = weight
				target = hit
				owner = leaf
	brush.advance(delta, owner, target)
	pass


func resize(scale_x: float) -> void:
	for piece: Drifter in pieces:
		piece.center.x *= scale_x
	pass


func gust(impulse: Vector2) -> void:
	for piece: Drifter in pieces:
		if piece.airborne():
			piece.push = (piece.push + impulse).limit_length(0.13)
	pass


## Reuse the same accepted stroke as the films, without becoming a GUI target.
func sweep(origin: Vector2, forward: Vector2, distance: float, strength: float, samples: int, stride: float) -> void:
	for piece: Drifter in pieces:
		if not piece.airborne():
			continue
		var offset := piece.center - origin
		var along := offset.dot(forward)
		var side := offset - forward * along
		var reach := REACH + piece.radius
		if along < -reach or along > distance + reach or side.length_squared() >= reach * reach:
			continue
		var impulse := stroke_impulse(along, side.length() / reach, reach, samples, stride, strength)
		piece.push = (piece.push + (forward + side / reach) * (0.13 * impulse)).limit_length(0.15)
	pass


## Integrate the same falloff over a swept pointer segment for films, seeds and petals.
static func stroke_impulse(along: float, lateral: float, reach: float, samples: int, stride: float, strength: float) -> float:
	var weight := 0.0
	for index in samples:
		var x := (along - (index + 0.5) * stride) / reach
		var falloff := maxf(0.0, 1.0 - x * x - lateral * lateral)
		weight += falloff * falloff
	return strength * weight * stride / reach


## Reuse the screen already captured by the films. If the very last
## bubble is gone, only the occupied area needs a copy for text protection.
func mount(parent: Control) -> void:
	last_flex = Vector3.ZERO
	last_brush = Vector4.ZERO
	showing_contact = false
	layer = BackBufferCopy.new()
	layer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	layer.visible = false
	parent.add_child(layer)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	var petal_mesh := make_mesh(false)
	for piece: Drifter in pieces:
		piece.sprite = MeshInstance2D.new()
		piece.sprite.mesh = make_mesh(true) if piece.is_seed else petal_mesh
		piece.sprite.material = material
		piece.sprite.visible = false
		layer.add_child(piece.sprite)
	pass


func present(size: Vector2, films_visible: bool) -> void:
	var bounds := Rect2()
	var height := minf(size.y, 1.5 * size.x)
	for piece: Drifter in pieces:
		var sprite := piece.sprite
		if not piece.airborne() or height < 1.0:
			sprite.visible = false
			continue
		var radius := piece.radius_pixels(height)
		var position := piece.center * size.y
		var extent := Vector2.ONE * (1.6 * radius)
		var box := Rect2(position - extent, 2.0 * extent).intersection(Rect2(Vector2.ZERO, size))
		if not box.has_area():
			sprite.visible = false
			continue
		# A quick stop must not let an arriving piece brighten on its way out.
		var entry_age := piece.age - (1.0 - fade) * FADE_OUT
		var envelope := smoothstep(0.0, 0.55, entry_age) * smoothstep(0.0, 1.6, piece.lifetime - piece.age)
		var alpha := 0.87 if piece.is_seed else (0.58 if piece == companion else 0.78)
		sprite.visible = true
		sprite.transform = Transform2D(piece.rotation + piece.tilt.angle, Vector2.ONE * radius, 0.0, position)
		sprite.modulate.a = envelope * fade * alpha
		sprite.set_instance_shader_parameter(&"pose", Vector4(piece.roll, piece.pitch, 1.0 / radius, piece.tint))
		if piece.is_seed:
			var bend := piece.canopy_bend
			var flex := Vector3(bend.x, bend.y, piece.swing.angle)
			if flex != last_flex:
				var pose := Vector4(bend.x, bend.y, sin(flex.z), cos(flex.z) - 1.0)
				sprite.set_instance_shader_parameter(&"flex", pose)
				last_flex = flex
			if piece.brush.state != last_brush:
				last_brush = piece.brush.state
				sprite.set_instance_shader_parameter(&"brush", last_brush)
			var contact := piece.canopy
			if contact.film_id != 0:
				sprite.set_instance_shader_parameter(&"ellipse", contact.ellipse)
				sprite.set_instance_shader_parameter(&"support", contact.support)
				showing_contact = true
			elif showing_contact:
				sprite.set_instance_shader_parameter(&"support", Vector4.ZERO)
				showing_contact = false
		bounds = bounds.merge(box) if bounds.has_area() else box
	layer.visible = bounds.has_area()
	if layer.visible and not films_visible:
		# Compatibility reads the copy rectangle in viewport pixels. Pad
		# after projection so scaled previews still cover the coarse taps.
		layer.rect = (layer.get_global_transform_with_canvas() * bounds).grow(24.0)
		layer.copy_mode = BackBufferCopy.COPY_MODE_RECT
	else:
		layer.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	pass


## Only two meshes are built. Each strip belongs to the petal surface, the
## seed and its beak, or one fibre of the pappus. The shader bends them in 3D.
static func make_mesh(dandelion: bool) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var tags := PackedVector2Array()
	var triangles := PackedInt32Array()
	var cols := 1 if dandelion else 18
	for strip in (FIBRES + 1 if dandelion else 1):
		var rows := 6 if strip > 0 else 20
		var jitter := fposmod(0.5 + strip * 0.618034, 1.0)
		var tag := Vector2(-1.0 if dandelion else -2.0, jitter)
		if strip > 0:
			tag.x = (strip + 0.52 * sin(strip * 7.1) + 0.44 * sin(strip * 2.47)) * TAU / FIBRES
		for j in rows + 1:
			for i in cols + 1:
				var k := vertices.size()
				vertices.push_back(Vector2(2.0 * i / cols - 1.0, 2.0 * j / rows - 1.0))
				tags.push_back(tag)
				if i > 0 and j > 0:
					triangles.append(k - cols - 2)
					triangles.append(k - cols - 1)
					triangles.append(k)
					triangles.append(k)
					triangles.append(k - 1)
					triangles.append(k - cols - 2)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = tags
	data[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh.custom_aabb = AABB(Vector3(-1.6, -1.6, -0.1), Vector3(3.2, 3.2, 0.2))
	return mesh
