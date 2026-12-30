class_name SoapBubbles
extends VisualEffect

## Soap bubbles (肥皂泡): bubbles float over the interface with live thin-film colors. Streamed
## answers blow new bubbles up from the bottom and stir the films; each tool call inflates a
## bubble at its own spot that pops when the tool succeeds. Gravity drains the cap toward
## a mobile lower meniscus. Blurred reflections fade over the underlying text. A failed tool tints every film
## red and bursts them all; the end of the run pops whatever is left, one after another.
## Depth planes can cross freely. Gentle contacts between mature free films on
## the same plane may coalesce, while tool bubbles keep their identity.
## Impacts excite short-lived standing waves in the surface and its reflections.
## A drained cap is the weak spot. The retracting film releases droplets
## as it passes each point on the rim.
## Translating bubbles entrain air behind them, even before the films touch.
## Drainage and compression concentrate surfactant locally. The resulting
## surface tension gradient draws liquid back toward the depleted region.
## A sufficiently heavy lower meniscus can shed one hanging drop.
## Air cushions the approach to a wall. Each contact between neighbours
## drains independently as the films press together or slide past one another.
## A moving pointer punctures free films at the rim. The first drops carry
## some of the stroke, and nearby films recoil as the tear reaches them.
## A few incoming drops can wet an intact neighbour and sink into its rim.
## A close pass excites a small capillary wave without moving the centre.
## An occasional seed and falling petals share the passing air and pointer wake.
## The seed follows the air around a nearby film. The tips trace its
## curve and spring free. A grazing petal rolls along the rim and excites
## only the small surface waves.
## A tear sends a brief puff to nearby drifters. A turning petal pushes
## air ahead and briefly carries the canopy in its wake.
## The lighter tips bend first, then the suspended seed swings back.
## Uneven flow across a wake banks the petal and shifts the timing of its roll.
## Air above a rising cap lifts a petal. Its edge can part a few passing
## fibres, which spring back independently of the canopy's overall lean.

const Breeze = preload("res://agent/views/visuals/soap_bubbles/Breeze.gd")
const BUBBLE_SHADER: Shader = preload("res://agent/views/visuals/soap_bubbles/SoapBubbles.gdshader")
const DROP_SHADER: Shader = preload("res://agent/views/visuals/soap_bubbles/Droplet.gdshader")
enum Depth { FAR, MIDDLE, NEAR }

const START_BUBBLES := 6
const MAX_BUBBLES := 12 # Match BUBBLE_COUNT in the film shader.
const DEPTH_SCALE := [0.64, 0.88, 1.0]
const DEPTH_SPEED := [0.50, 0.83, 1.12]
const DEPTH_WIND := [0.36, 0.76, 1.0]
const MERGE_RADIUS_LIMIT := 0.142
const MERGE_SPEED_LIMIT := 0.088
const MERGE_DURATION := 0.39
const CONTACT_LIMIT := MAX_BUBBLES - 1 + 2 # Neighbours and at most two walls.
const MAX_COMPRESSION := 0.30
const CONTACT_STIFFNESS := 105.0
const CONTACT_DAMPING := 8.0
const WALL_RANGE := 0.34 # Air cushion in radii.
const WALL_FILM := 0.018
const WALL_COMPRESSION := 0.09
const MIN_WAVE_STRENGTH := 0.005
const WAKE_DECAY := 4.8
const TRAIL_LENGTH := 3.2 # Behind the surface, in source radii.
const MAX_DRAFT := 0.034 # Viewport heights per second.
const SEED_AIR_REACH := 1.56 # In film radii, plus the canopy.
const PETAL_AIR_REACH := 2.10 # In film radii, plus the petal.
const MAX_UPDRAFT := 0.074 # Combined lift from nearby caps, in viewport heights per second.
const PETAL_GIVE := 0.40 # Logical pixels of give at the rim.
const MAX_AIR_SPIN := 0.16 # Radians per second from wake shear alone.
const DRAFT_RESPONSE := 3.4
const RETURN_SPEED := 0.31 # Film radii per second at maximum tension gradient.
const DRIP_THRESHOLD := 0.096 # Equivalent radius of a fully drained film.
const DRIP_FORMATION := 0.70
const DRIP_FLIGHT := 0.46
const DRIP_ABSORPTION := 0.075
const SPIN_DRAG := 2.6
const MAX_SPIN := 1.25
const STREAM_RADIUS_MIN := 0.046
const STREAM_RADIUS_MAX := 0.12
const SMALL_RADIUS_MAX := 0.079
const TOOL_RADIUS := 0.085
const TOOL_START_RADIUS := 0.02
const INFLATE_PER_SECOND := 0.12
const LIFETIME_MIN := 9.0
const LIFETIME_MAX := 16.0
const POP_PER_SECOND := 2.4
const END_POP_STAGGER := 0.10
const MAX_STEP := 1.0 / 60.0
const RISE_SPEED := 0.09
const WANDER := 0.014
const DAMPING_PER_SECOND := 0.6
const GUST_SPEED := 0.12
const SPAWN_GAIN := 6.0
const SPAWN_INTERVAL := 0.33
const REFILL_INTERVAL := 1.1
const TURBULENCE_GAIN := 5.0
const TURBULENCE_DECAY_PER_SECOND := 0.25
const RUN_TURBULENCE := 0.2
const END_SETTLE_MSEC := 1800
const DEFAULT_ASPECT := 16.0 / 9.0
const FILM_EXTENT := 1.10
const DROP_EXTENT := 1.35
const DROP_COUNT := 15
const TEAR_DURATION := 0.48
const BURST_DRAG := 2.8
const RECOIL_WIDTH := 0.038 # Seconds over which a neighbouring film unloads.
const RECOIL_DELAY_SCALE := 0.62 # The air starts moving ahead of the liquid rim.
const MAX_DROP_CARRY := 8.0 # Logical pixels of extra drift on a fast swipe.
const GRAZE_INTERVAL := 0.16 # Seconds between near misses on the same film.
const SPRAY_TRACK_LIMIT := 8
const SPRAY_PER_BURST := 2
const SPRAY_FLIGHT := 0.19 # Stop testing small drops as they fade.
const SPRAY_ABSORPTION := 0.055


## Geometry of the original pair in units of the final radius. No references
## to retired bubbles survive the transition.
class Fusion extends RefCounted:
	var separation: Vector2
	var radii: Vector2
	var fraction: float
	var seed: float
	var drainage: float
	var original_drainage: float
	var original_shed: float
	var original_age: float
	var incoming_axis: Vector2
	var original_flow: Vector2
	var incoming_transport: Vector4
	var progress := 0.0

	func blend_at(opening: float) -> float:
		return smoothstep(0.0, 1.0, lerpf(progress, 1.0, maxf(0.0, opening)))

	## Project the two moving lobes onto the four walls. Using the final
	## radius too early would kick a pair away from the ceiling on joining.
	func wall_extents() -> Vector4:
		var t := blend_at(0.0)
		var offset := Vector4(separation.x, -separation.x, separation.y, -separation.y) * (1.0 - t)
		var r := radii.lerp(Vector2.ONE, t * t)
		return (Vector4.ONE * r.x + offset * fraction).max(Vector4.ONE * r.y - offset * (1.0 - fraction))

	## Smooth minimum of the two signed gaps, each in its own lobe's radii.
	func bridge_gap(a: float, b: float, width: float) -> float:
		var overlap := maxf(0.0, width - absf(a - b))
		return minf(a, b) - overlap * overlap / maxf(0.000001, 4.0 * width)

	## With both gaps varying linearly, the smooth minimum inside the
	## bridge is a quadratic. Solve for its first zero moving outwards.
	func bridge_offset(a: float, b: float, speed_a: float, speed_b: float, width: float) -> float:
		if absf(a - b) >= width:
			return 0.0
		var gap := bridge_gap(a, b, width)
		if gap >= 0.0:
			return 0.0
		var slope := lerpf(speed_a, speed_b, 0.5 + 0.5 * (a - b) / width)
		var diff := speed_a - speed_b
		var det := slope * slope + gap * diff * diff / width
		return -2.0 * gap / maxf(0.0000001, slope + sqrt(maxf(0.0, det)))

	func covers(point: Vector2, margin: float) -> bool:
		var t := blend_at(0.0)
		var d := separation * (1.0 - t)
		var r := radii.lerp(Vector2.ONE, t * t)
		var a := (point + d * fraction).length() / r.x - 1.0
		var b := (point - d * (1.0 - fraction)).length() / r.y - 1.0
		return bridge_gap(a, b, 1.36 * t * (1.0 - t)) * minf(r.x, r.y) <= margin

	## Gradient of the same smooth union used for hit testing. At the neck
	## the tangent may differ greatly from that of the final sphere.
	func rim_normal(point: Vector2) -> Vector2:
		var t := blend_at(0.0)
		var d := separation * (1.0 - t)
		var r := radii.lerp(Vector2.ONE, t * t)
		var a := point + d * fraction
		var b := a - d
		var width := maxf(0.0001, 1.36 * t * (1.0 - t))
		var blend := clampf(0.5 + 0.5 * (a.length() / r.x - b.length() / r.y) / width, 0.0, 1.0)
		return (a.normalized() / r.x).lerp(b.normalized() / r.y, blend)

	## The smooth union can extend beyond both circles late in a merge.
	## Solve for the actual two ends before mapping a tear to the sphere.
	func axial_limits(t: float) -> Vector2:
		var span := separation.length() * (1.0 - t)
		var r := radii.lerp(Vector2.ONE, t * t)
		var width := 1.36 * t * (1.0 - t)
		return Vector2(-axial_tip(-span, r, width), axial_tip(span, r, width))

	func axial_tip(span: float, r: Vector2, width: float) -> float:
		var x := maxf(r.x, span + r.y)
		return x + bridge_offset(x / r.x - 1.0, (x - span) / r.y - 1.0, 1.0 / r.x, 1.0 / r.y, width)

	## Only merged films need a contour search. Follow the same smooth union
	## as fusion_surface, then map the hit back through fusion_tear_normal.
	func pointer_entry(start: Vector2, travel: Vector2) -> Vector2:
		var t := blend_at(0.0)
		var d := separation * (1.0 - t)
		var r := radii.lerp(Vector2.ONE, t * t)
		var width := 1.36 * t * (1.0 - t)
		var along := 0.0
		for i in 20:
			var q := start + travel * along
			var left := q + d * fraction
			var right := left - d
			var ra := left.length()
			var rb := right.length()
			var a := ra / r.x - 1.0
			var b := rb / r.y - 1.0
			var gap := bridge_gap(a, b, width)
			if i == 0 and gap <= 0.0:
				return Vector2.INF
			if gap < 0.0000003 and i > 0:
				var span := d.length()
				if span < 0.0001:
					return Vector2(along, q.angle())
				var axis := d / span
				var limits := axial_limits(t)
				var x := 2.0 * inverse_lerp(limits.x, limits.y, q.dot(axis) + span * fraction) - 1.0
				var turn := acos(clampf(x, -1.0, 1.0))
				return Vector2(along, axis.angle() + (turn if axis.cross(q) >= 0.0 else -turn))
			if along >= 1.0:
				break
			# Each distance is convex along the stroke. Its tangent gives a
			# safe step to that lobe, independent of their size ratio. Shorten
			# it where the rounded bridge projects beyond the two circles.
			var speed_a := -left.dot(travel) / (ra * r.x)
			var speed_b := -right.dot(travel) / (rb * r.y)
			var step := minf(a / maxf(speed_a, 0.0000001), b / maxf(speed_b, 0.0000001))
			step = minf(step, 1.0 - along)
			var correction := bridge_offset(a - step * speed_a, b - step * speed_b, speed_a, speed_b, width)
			along += step - correction
		return Vector2.INF

	## Only needed if a burst interrupts a merge. Map the circular rim onto
	## the joined outline at the instant this drop leaves the moving bridge.
	func rim_at(direction: Vector2, opening: float) -> Vector2:
		var t := blend_at(opening)
		var distance := separation.length() * (1.0 - t)
		if distance < 0.0001:
			return direction
		var axis := separation.normalized()
		var a := lerpf(radii.x, 1.0, t * t)
		var b := lerpf(radii.y, 1.0, t * t)
		var limits := axial_limits(t)
		var x := lerpf(limits.x, limits.y, 0.5 + 0.5 * direction.dot(axis))
		var ax2 := x * x
		var bx2 := (x - distance) * (x - distance)
		var height2 := maxf(0.0, maxf(a * a - ax2, b * b - bx2))
		# The bridge starts at the existing contact chord, as in fusion_surface.
		var width := 1.36 * t * (1.0 - t)
		# The two circles give the exact height except on the rounded bridge.
		# Refine height squared against fusion_surface using its derivative.
		for _iteration in 3:
			var ra := sqrt(ax2 + height2) / a
			var rb := sqrt(bx2 + height2) / b
			if absf(ra - rb) >= width:
				break
			var weight := 0.5 + 0.5 * (ra - rb) / width
			var gap := 1.0 - lerpf(ra, rb, weight) + width * weight * (1.0 - weight)
			if gap < 0.0000001:
				break
			height2 += 2.0 * gap / lerpf(1.0 / (a * a * ra), 1.0 / (b * b * rb), weight)
		var side := Vector2(-axis.y, axis.x)
		return axis * (x - distance * fraction) + side * signf(direction.dot(side)) * sqrt(height2)


## Geometry and flight parameters are sampled once, only when a film breaks.
## The shader clips a spherical cap. Its intersection with the silhouette
## determines the release time of each drop, even for an off-centre puncture.
class Rupture extends RefCounted:
	const POLE := Vector2(0.92387953, 0.38268343) # Projected radius and depth.
	var angle: float
	var projection: Vector2 # Projected radius and depth of the puncture.
	var duration: float
	var bias: float
	var sites := PackedVector4Array() # Relative position, release, radius fraction.
	var flights := PackedVector4Array() # Launch speed, drag time, terminal fall speed.
	var absorbed := 0 # One bit per spent drop. Keep its original launch data intact.

	func _init(bubble: Bubble, source_angle: float, at_rim: bool = false, carry: Vector2 = Vector2.ZERO) -> void:
		var drain := bubble.drainage()
		angle = source_angle if at_rim else lerp_angle(source_angle, bubble.cap_angle(), smoothstep(0.18, 0.68, drain))
		duration = TEAR_DURATION * clampf(sqrt(bubble.radius / TOOL_RADIUS) * (1.0 - 0.23 * drain), 0.58, 1.0)
		var pole := Vector2.from_angle(angle)
		projection = Vector2.RIGHT if at_rim else POLE
		var down := Vector2(bubble.pool_tilt, 1.0).normalized()
		# The front travels faster through the thin crown than through the wet foot.
		bias = -0.38 * drain * pole.dot(down)
		var count := mini(DROP_COUNT, 6 + roundi(bubble.radius * 72.0))
		sites.resize(count)
		flights.resize(count)
		var gravity := minf(1.8 * DEPTH_SCALE[bubble.depth] / maxf(bubble.radius, 0.001), 28.0)
		var s := bubble.strain
		var shape := Transform2D(Vector2(1.0 - s.x, -s.y), Vector2(-s.y, 1.0 + s.x), Vector2.ZERO)
		# Rotate the sampling pattern to put one bead at the pointer. Anchor
		# the wet-foot bias there too, so gravity cannot move the first bead.
		var start := down.angle_to(pole) if at_rim else -PI
		var offset := 0.38 * drain * sin(start)
		for index in count - 1:
			var seed := fposmod(bubble.noise_seed + index * 0.618034, 1.0)
			var jitter := fposmod(bubble.noise_seed * 7.0 + index * 0.754878, 1.0)
			var sample := index + 0.06 + 0.88 * jitter
			if at_rim:
				sample = 0.0 if index == 0 else sample - 0.5
			var arc := start + TAU * sample / (count - 1)
			var direction := down.rotated(arc + offset - 0.38 * drain * sin(arc))
			var wet := 0.5 + 0.5 * drain * direction.dot(down)
			var grain := fposmod(bubble.noise_seed * 13.7 + index * 0.414214, 1.0)
			var size := (0.009 + 0.016 * grain) * (0.52 + wet)
			var release := 0.0 if at_rim and index == 0 else arrival(projection.x * direction.dot(pole))
			var origin := bubble.fusion.rim_at(direction, progress(release)) if bubble.fusion != null else direction
			var rim := shape * origin
			sites[index] = Vector4(rim.x, rim.y, release, size)
			# Retraction adds a tangential kick away from the puncture.
			var tangent := direction * direction.dot(pole) - pole
			var launch := direction * (3.7 + 2.9 * seed) + tangent * (1.2 + wet)
			launch += Vector2(-direction.y, direction.x) * bubble.spin
			var drag_time := 0.052 + 3.7 * size
			# With linear drag, extra launch speed times drag time is the
			# maximum displacement. Fade it out before the rear film opens.
			if carry != Vector2.ZERO:
				launch += carry * ((1.0 - smoothstep(0.04, 0.37, progress(release))) / drag_time)
			flights[index] = Vector4(launch.x, launch.y, drag_time, gravity * drag_time)
		# The last ring contracts to a single, heavier bead on the rear face.
		var end := shape * (-pole * projection.x)
		sites[count - 1] = Vector4(end.x, end.y, arrival(-0.985), 0.025 + 0.016 * drain)
		flights[count - 1] = Vector4(-pole.x * 1.6, -pole.y * 1.6, 0.21, gravity * 0.21)
		pass

	func progress(pop: float) -> float:
		var t := clampf(pop / duration, 0.0, 1.0)
		return t + bias * t * (1.0 - t)

	## Invert progress at a given great-circle distance from the puncture.
	func arrival(cosine: float) -> float:
		var fraction := acos(clampf(cosine, -1.0, 1.0)) / PI
		var a := 1.0 + bias
		return duration * 2.0 * fraction / (a + sqrt(a * a - 4.0 * bias * fraction))

	## Closed form for linear air resistance and gravity, in bubble radii.
	func displacement(index: int, seconds: float) -> Vector2:
		var flight := flights[index]
		var travel := flight.z * (1.0 - exp(-seconds / flight.z))
		return Vector2(flight.x, flight.y) * travel + Vector2.DOWN * flight.w * (seconds - travel)

	## Match the visible radius and opacity at the instant the bead lands.
	static func drop_profile(site: Vector4, elapsed: float, pixels: float) -> Vector2:
		var t := elapsed / (1.0 - site.z)
		var radius := clampf(pixels * site.w, 0.75, 3.4) * (1.0 - t * 0.45)
		return Vector2(radius, 1.0 - smoothstep(0.22, 1.0, t))

	## At rupture, approximate the short flight by a chord. Include the
	## receiver's drift while the rim is still retracting. Leave the heavier
	## terminal bead alone, and follow only the best candidate for this film.
	func incoming_drop(relative: Vector2, drift: Vector2, radius: float, reach: float, taken: int) -> int:
		var nearest := INF
		var chosen := -1
		for i in sites.size() - 1:
			if taken & (1 << i):
				continue
			var site := sites[i]
			var to_film := relative - drift * (site.z / POP_PER_SECOND) - Vector2(site.x, site.y) * radius
			var path := displacement(i, SPRAY_FLIGHT) * radius + drift * SPRAY_FLIGHT
			var along := to_film.dot(path)
			if along <= 0.0:
				continue
			var end := path * minf(1.0, along / path.length_squared())
			var miss := to_film.distance_to(end)
			var score := miss + 0.03 * site.z
			if miss < reach + 0.011 and score < nearest:
				nearest = score
				chosen = i
		return chosen


## One liquid film shared by two neighbours. No references back to either
## bubble. Squeeze flow slows as thickness h falls (dh/dt proportional to
## -h³), so integrate 1/h² - 1 and let sliding draw fresh liquid in.
class ContactFilm extends RefCounted:
	const CRITICAL := 0.42 # Relative to the initial thickness.
	var depletion := 0.0
	var rebound_only := false

	func thickness() -> float:
		return 1.0 / sqrt(1.0 + depletion)

	func advance(delta: float, radius: float, compression: float, closing: float, slip: float, drainage: float) -> void:
		var pressure := smoothstep(0.0, 0.05 * radius, compression)
		var sliding := smoothstep(0.005, 0.052, slip)
		var opening := smoothstep(0.0, 0.038, -closing)
		var mobility := clampf(TOOL_RADIUS / radius, 0.62, 1.5) * (0.8 + 0.5 * drainage)
		var outflow := 58.0 * mobility * (0.12 + 0.88 * pressure + clampf(4.0 * closing, 0.0, 0.26))
		outflow *= (1.0 - opening) * (1.0 - 0.92 * sliding)
		var refill := 6.0 * sliding + 8.0 * opening
		if refill > 0.0001:
			depletion = lerpf(depletion, outflow / refill, 1.0 - exp(-refill * delta))
		else:
			depletion += outflow * delta
		depletion = minf(depletion, 8.0)
		pass


class Bubble extends RefCounted:
	## Center in viewport-height units: x in [0, aspect], y in [0, 1].
	var position: Vector2
	var velocity: Vector2 = Vector2.ZERO
	var radius: float
	var target_radius: float
	var depth := Depth.MIDDLE
	var entering := false
	var interfaces: Dictionary[int, ContactFilm] = {}
	var fusion: Fusion
	var merge_cooldown := 0.0
	var noise_seed: float
	var age: float = 0.0
	var lifetime: float
	var pop: float = -1.0
	var pop_delay: float = -1.0
	var rupture: Rupture
	var error: float = 0.0
	var key: String = ""
	var session_id := 0
	var anchor := Vector2.ZERO
	var wake := Vector2.ZERO # Direct pointer impulse.
	var graze_after := 0.0
	var recoils := PackedVector4Array() # Normal.xy, impulse, time since arrival (negative while waiting).
	var trail_head := Vector2.ZERO
	var trail_tail := Vector2.ZERO
	var air_target := Vector3.ZERO # Entrained velocity.xy and angular speed.z.
	var draft := Vector2.ZERO
	var film_axis := Vector2.RIGHT
	var spin := 0.0
	var surfactant := Vector2.ZERO # First moment, pointing toward low tension.
	var return_flow := Vector2.ZERO
	var return_uv := Vector2.ZERO # Distance travelled in film coordinates.
	var pool_tilt := 0.0
	var pool_speed := 0.0
	var last_speed_x := 0.0
	var shed := 0.0 # Fraction of drainage carried away by a bead.
	var foot_blocked := false
	var strain := Vector2.ZERO
	var strain_speed := Vector2.ZERO
	# The four entries are orders 3..6. Each has two spatial components so
	# multiple impacts can add without rotating or restarting an existing wave.
	var wave_cos := Vector4.ZERO
	var wave_sin := Vector4.ZERO
	var wave_cos_speed := Vector4.ZERO
	var wave_sin_speed := Vector4.ZERO
	var waves_active := false

	## Radius cubed is proportional to volume. The common sphere factor cancels.
	func volume() -> float:
		return radius * radius * radius

	func travel_velocity() -> Vector2:
		return velocity + wake + draft

	func can_brush(height: float) -> bool:
		return (depth == Depth.NEAR and radius * height > 16.0 and not entering and key.is_empty()
				and pop < 0.0 and pop_delay < 0.0 and fusion == null)

	## Signed clearances in radii, ordered left, right, top, bottom.
	func wall_gaps(aspect: float) -> Vector4:
		var distances := Vector4(position.x, aspect - position.x, position.y, 1.0 - position.y)
		return distances / radius - (Vector4.ONE if fusion == null else fusion.wall_extents())

	func contact_with(other: Bubble) -> ContactFilm:
		return interfaces.get(other.get_instance_id())

	func release_contact(other: Bubble) -> void:
		if not interfaces.is_empty() and interfaces.erase(other.get_instance_id()):
			other.interfaces.erase(get_instance_id())
		pass

	## Sample the widening wake in the source's moving frame. Air farther
	## downstream remembers the old heading after a turn. Entrainment draws
	## the flanks inward, then diverts them around the body at close range.
	func airflow_at(offset: Vector2, gap: float, other_radius: float) -> Vector3:
		if gap <= 0.0 or gap >= radius * TRAIL_LENGTH:
			return Vector3.ZERO
		var distance := gap / radius
		var wind := trail_head.lerp(trail_tail, smoothstep(0.12, 2.65, distance))
		var speed_squared := wind.length_squared()
		if wind.dot(offset) >= 0.0 or speed_squared < 0.008 ** 2:
			return Vector3.ZERO
		var speed := sqrt(speed_squared)
		var forward := wind / speed
		var behind := -forward.dot(offset) / radius
		var width := radius * (0.85 + 0.29 * behind) + 0.44 * other_radius
		var side := Vector2(-forward.y, forward.x)
		var lateral := side.dot(offset) / width
		if absf(lateral) >= 1.0:
			return Vector3.ZERO
		var profile := 1.0 - lateral * lateral
		var gain := profile * smoothstep(0.35, 1.3, behind)
		gain *= (1.0 - smoothstep(0.65, TRAIL_LENGTH, distance)) * smoothstep(0.0, 0.26, distance)
		gain *= smoothstep(0.008, 0.035, speed) * minf(1.0, radius / TOOL_RADIUS)
		gain *= 0.58 * speed * radius * radius / (radius * radius + other_radius * other_radius)
		var bypass := 1.0 - smoothstep(0.18, 1.05, distance)
		var axial := 1.0 - 0.88 * bypass
		var flow := (forward * axial + side * lateral * (2.4 * bypass - 0.95)) * gain * profile
		# Partial coupling to the curl of the axial profile (1 - lateral²)².
		var shear := 0.8 * gain * axial * lateral / width
		return Vector3(flow.x, flow.y, shear)

	## Sample only independent motion for the next wake. Re-emitting the
	## induced air velocity would let a train of bubbles accelerate itself.
	func advance_air(delta: float) -> void:
		trail_head = trail_head.lerp(velocity + wake, 1.0 - exp(-5.5 * delta))
		trail_tail = trail_tail.lerp(trail_head, 1.0 - exp(-1.8 * delta))
		advect_film(delta, clampf(air_target.z, -MAX_AIR_SPIN, MAX_AIR_SPIN))
		if air_target == Vector3.ZERO and draft == Vector2.ZERO:
			return
		var target := Vector2(air_target.x, air_target.y).limit_length(MAX_DRAFT)
		if not key.is_empty():
			target *= 0.14
		var blend := 1.0 - exp(-DRAFT_RESPONSE * delta)
		position += target * delta + (draft - target) * (blend / DRAFT_RESPONSE)
		draft = draft.lerp(target, blend)
		if target == Vector2.ZERO and draft.length_squared() < 0.0000000001:
			draft = Vector2.ZERO
		air_target = Vector3.ZERO
		pass

	func can_merge() -> bool:
		if not key.is_empty() or pop >= 0.0 or pop_delay >= 0.0 or fusion != null:
			return false
		return merge_cooldown <= 0.0 and age >= 0.55 and lifetime - age >= 0.9 and radius == target_radius

	## Free films thin toward rupture. Active tools settle into a replenished state.
	func drainage() -> float:
		if not key.is_empty():
			return 0.64 * (1.0 - exp(-age * 0.32))
		var progress := clampf(age / lifetime, 0.0, 1.0)
		return progress * (1.6 - 0.6 * progress)

	## The thinnest patch follows the liquid's tilt with a seed-specific offset.
	func cap_angle() -> float:
		return -PI * 0.5 - atan(pool_tilt) + (noise_seed - 0.5) * 0.96

	func has_film() -> bool:
		return rupture == null or pop < rupture.duration

	## Freeze the small ambient deformation at rupture so the film and the
	## emerging spray share exactly the same outline on the transition frame.
	func visible_strain(seconds: float) -> Vector2:
		if rupture != null:
			return strain
		var phase := seconds * (1.8 + 0.65 * noise_seed) + noise_seed * TAU
		return strain + Vector2(sin(phase), cos(phase * 0.67)) * 0.003

	## Undo the ellipse deformation from the vertex shader for both hit tests.
	func to_film_space(seconds: float) -> Transform2D:
		var s := visible_strain(seconds)
		var scale := 1.0 / (radius * (1.0 - s.length_squared()))
		return Transform2D(Vector2(1.0 + s.x, s.y) * scale, Vector2(s.y, 1.0 - s.x) * scale, Vector2.ZERO)

	func rim_offset(axis: Vector2, seconds: float) -> Vector2:
		var s := visible_strain(seconds)
		return Vector2((1.0 - s.x) * axis.x - s.y * axis.y, (1.0 + s.x) * axis.y - s.y * axis.x) * radius

	func covers(point: Vector2, seconds: float, pixel: float) -> bool:
		# Allow the antialiased edge and subpixel motion of the resting rim.
		var margin := 0.006 + pixel / radius
		var local := to_film_space(seconds) * (point - position)
		if fusion == null:
			return local.length_squared() <= (1.0 + margin) ** 2
		return fusion.covers(local, margin)

	## Return the entry fraction along the swept segment and its angle on the
	## undeformed rim. A pointer resting inside must leave before rearming.
	func pointer_entry(origin: Vector2, travel: Vector2, seconds: float) -> Vector2:
		var inverse := to_film_space(seconds)
		var start := inverse * (origin - position)
		var move := inverse * travel
		if fusion != null:
			return fusion.pointer_entry(start, move)
		var along := entry_fraction(start, move)
		if not is_finite(along):
			return Vector2.INF
		return Vector2(along, (start + move * along).angle())

	## First crossing of a unit circle. Accept roundoff at tangency without
	## widening the hit area by a visible fraction of a pixel.
	static func entry_fraction(start: Vector2, move: Vector2) -> float:
		var outside := start.length_squared() - 1.0
		var toward := -start.dot(move)
		if outside <= 0.0 or toward <= 0.0:
			return INF
		var length_squared := move.length_squared()
		var det := toward * toward - outside * length_squared
		if det < 0.0:
			var cross := start.cross(move)
			if cross * cross > length_squared * 1.000002:
				return INF
		# Rationalise the near root to avoid cancellation at slow speeds.
		var along := outside / (toward + sqrt(maxf(0.0, det)))
		return along if along <= 1.0 else INF

	## Only shear along the actual rim carries liquid. The ellipse transform
	## is symmetric, so its inverse also transforms the surface gradient.
	func spray_carry(point: Vector2, pointer_velocity: Vector2, seconds: float, height: float) -> Vector2:
		var inverse := to_film_space(seconds)
		var local := inverse * (point - position)
		var normal := inverse * (local if fusion == null else fusion.rim_normal(local))
		var tangent := normal.orthogonal().normalized()
		# The cloud already follows the bubble. A slow or head-on touch
		# should not acquire a sideways kick from the film's own drift.
		var along := pointer_velocity.dot(tangent)
		var slip := along - travel_velocity().dot(tangent)
		var shear := signf(along) * smoothstep(0.15, 1.75, minf(absf(along), signf(along) * slip))
		var limit := minf(0.135, MAX_DROP_CARRY / (radius * height))
		return tangent * (shear * limit * DEPTH_WIND[depth])

	func can_drip(height: float) -> bool:
		if radius < DRIP_THRESHOLD or depth == Depth.FAR or foot_blocked or shed > 0.0:
			return false
		if radius * height < 44.0 or position.y + radius >= 0.97:
			return false
		if not key.is_empty() or pop >= 0.0 or pop_delay >= 0.0 or fusion != null or radius != target_radius:
			return false
		# Liquid supplied by the film scales with its area. Allow enough
		# time to finish pinching off before the dry cap breaks.
		return lifetime - age > DRIP_FORMATION + 0.25 and drainage() * radius * radius >= DRIP_THRESHOLD ** 2

	## Air drag stops circulation, but the transported film stays in its new
	## orientation. Leave gravity, reflections and the tool marker in world space.
	func advect_film(delta: float, air_spin: float = 0.0) -> void:
		if spin == 0.0 and air_spin == 0.0:
			return
		var decay := exp(-SPIN_DRAG * delta)
		var angle := air_spin * delta + (spin - air_spin) * (1.0 - decay) / SPIN_DRAG
		film_axis = film_axis.rotated(angle).normalized()
		surfactant = surfactant.rotated(angle)
		return_flow = return_flow.rotated(angle)
		spin = lerpf(air_spin, spin, decay)
		if air_spin == 0.0 and absf(spin) < 0.001:
			spin = 0.0
		pass

	## Keep just the dipole of the surface concentration. Drainage and air
	## shear supply it, diffusion and return flow flatten it. The two response
	## times let the film keep moving briefly after a squeeze is released.
	func advance_marangoni(delta: float) -> void:
		var runoff: float
		if key.is_empty():
			# Time derivative of the free film's drainage curve.
			runoff = (1.6 - 1.2 * minf(1.0, age / lifetime)) / lifetime
		else:
			# Tools replenish their foot even after the net drainage settles.
			runoff = lerpf(0.04, 0.64 * 0.32, exp(-age * 0.32))
		var supply := Vector2(pool_tilt, 1.0) * (9.0 * runoff) + (wake + draft - velocity) * 3.2
		surfactant = surfactant.lerp(supply + return_flow, 1.0 - exp(-1.1 * delta)).limit_length(1.0)
		return_flow = return_flow.lerp(-surfactant, 1.0 - exp(-4.2 * delta))
		var local := Vector2(film_axis.dot(return_flow), film_axis.cross(return_flow))
		return_uv = (return_uv + local * (RETURN_SPEED * delta)).posmod(TAU)
		pass

	## Liquid lags lateral acceleration, then settles back under gravity.
	func settle_pool(delta: float) -> void:
		var speed_x := travel_velocity().x
		pool_speed -= clampf(speed_x - last_speed_x, -0.2, 0.2) * 9.0
		last_speed_x = speed_x
		pool_speed -= (pool_tilt * 60.0 + pool_speed * 6.0) * delta
		pool_tilt = clampf(pool_tilt + pool_speed * delta, -0.2, 0.2)
		pass

	func receive_burst(normal: Vector2, impulse: float) -> void:
		velocity += normal * (0.045 * impulse)
		squeeze(-normal, 1.3 * impulse)
		pass

	## Integrate a short pressure pulse by differences of its cumulative
	## curve. Simultaneous bursts share the strength of one full impact.
	func advance_recoils(delta: float) -> void:
		var scale := 1.0
		if recoils.size() > 1:
			var total := 0.0
			for pulse in recoils:
				total += pulse.z
			scale /= maxf(1.0, total)
		for i in range(recoils.size() - 1, -1, -1):
			var pulse := recoils[i]
			# Keep the reduced share after an earlier pulse has finished.
			pulse.z *= scale
			var previous := pulse.w
			pulse.w += delta
			if pulse.w > 0.0:
				var released := smoothstep(0.0, RECOIL_WIDTH, pulse.w) - smoothstep(0.0, RECOIL_WIDTH, previous)
				receive_burst(Vector2(pulse.x, pulse.y), pulse.z * released)
			if pulse.w >= RECOIL_WIDTH:
				recoils.remove_at(i)
			else:
				recoils[i] = pulse
		pass

	## The normal points from the centre toward the disturbance. The elliptical
	## squeeze is symmetric, but odd surface modes distinguish opposite impacts.
	func squeeze(normal: Vector2, strength: float) -> void:
		var axis := Vector2(normal.x * normal.x - normal.y * normal.y, 2.0 * normal.x * normal.y)
		strain_speed = (strain_speed + axis * strength).limit_length(1.9)
		if fusion != null or pop >= 0.0 or normal.is_zero_approx():
			return
		surfactant = (surfactant + normal * (0.42 * strength)).limit_length(1.0)
		ripple(normal, strength)
		pass

	## A light brush can excite orders 3..6 without changing the pointer
	## ellipse, the liquid distribution or the motion of the bubble.
	func ripple(normal: Vector2, strength: float) -> void:
		if not waves_active and strength < MIN_WAVE_STRENGTH:
			return
		# Project the impulse into the same angular basis as the shader.
		var turn := Transform2D(normal, Vector2(-normal.y, normal.x), Vector2.ZERO)
		var third := turn * (turn * normal)
		var fourth := turn * third
		var fifth := turn * fourth
		var sixth := turn * fifth
		var kick := Vector4(0.64, 0.56, 0.43, 0.30) * strength
		wave_cos_speed += Vector4(third.x, fourth.x, fifth.x, sixth.x) * kick
		wave_sin_speed += Vector4(third.y, fourth.y, fifth.y, sixth.y) * kick
		# Bound energy by limiting only the incoming speed. The surface stays continuous.
		var available := maxf(0.0, 1.0 - wave_cos.length_squared() - wave_sin.length_squared())
		var speed := wave_cos_speed.length_squared() + wave_sin_speed.length_squared()
		if speed > available:
			var limit := sqrt(available / speed)
			wave_cos_speed *= limit
			wave_sin_speed *= limit
		waves_active = true
		pass

	## Exact damped step of the main elliptical mode. Surface tension
	## restores smaller films faster. Air pressure gently flattens the
	## leading pole, and a change of direction leaves a short recoil.
	func relax(delta: float, wind: Vector2 = Vector2.ZERO) -> void:
		var pressure := Vector2(wind.x * wind.x - wind.y * wind.y, 2.0 * wind.x * wind.y)
		var rest := (pressure * (radius / TOOL_RADIUS)).limit_length(0.016)
		var ratio := TOOL_RADIUS / maxf(radius, 0.001)
		var rate := clampf(19.2 * ratio * sqrt(ratio), 10.5, 30.0)
		var drag := clampf(4.5 * ratio, 3.6, 7.0)
		var decay := exp(-drag * delta)
		var c := cos(rate * delta) * decay
		var s := sin(rate * delta) * decay / rate
		var offset := strain - rest
		strain = rest + (c + drag * s) * offset + s * strain_speed
		strain_speed = (c - drag * s) * strain_speed - (rate * rate + drag * drag) * s * offset
		if strain.length_squared() > 0.07 ** 2:
			var normal := strain.normalized()
			strain = normal * 0.07
			strain_speed -= normal * maxf(0.0, normal.dot(strain_speed))
		if waves_active:
			advance_waves(delta)
		pass

	## Rotate displacement and frequency-normalised speed together. This is an
	## exact damped step at fixed radius, even when frame times vary. Larger
	## films oscillate more slowly and fine creases dissipate first.
	func advance_waves(delta: float) -> void:
		var scale := TOOL_RADIUS / maxf(radius, 0.001)
		var phase := Vector4(1.0, 1.45, 1.97, 2.54) * (delta * clampf(23.0 * scale * sqrt(scale), 16.0, 28.0))
		var decay := Vector4(exp(-2.9 * delta), exp(-3.9 * delta), exp(-5.3 * delta), exp(-7.0 * delta))
		var c := Vector4(cos(phase.x), cos(phase.y), cos(phase.z), cos(phase.w)) * decay
		var s := Vector4(sin(phase.x), sin(phase.y), sin(phase.z), sin(phase.w)) * decay
		var previous_cos := wave_cos
		var previous_sin := wave_sin
		wave_cos = c * wave_cos + s * wave_cos_speed
		wave_sin = c * wave_sin + s * wave_sin_speed
		wave_cos_speed = c * wave_cos_speed - s * previous_cos
		wave_sin_speed = c * wave_sin_speed - s * previous_sin
		var energy := wave_cos.length_squared() + wave_sin.length_squared()
		energy += wave_cos_speed.length_squared() + wave_sin_speed.length_squared()
		if energy < MIN_WAVE_STRENGTH * MIN_WAVE_STRENGTH:
			stop_waves()
		pass

	func stop_waves() -> void:
		wave_cos = Vector4.ZERO
		wave_sin = Vector4.ZERO
		wave_cos_speed = Vector4.ZERO
		wave_sin_speed = Vector4.ZERO
		waves_active = false
		pass


## One slowly growing pendant per overlay. It follows the strained pole
## until the neck breaks, then travels independently in viewport units.
class Drip extends RefCounted:
	var source: Bubble
	var source_id: int
	var receiver: Bubble
	var landing: Vector2
	var depth: Depth
	var center: Vector2
	var radius: float
	var axis := Vector2.DOWN
	var neck := Vector2.ZERO # Length and waist in drop radii.
	var velocity := Vector2.ZERO
	var elapsed := 0.0
	var opacity := 0.0

	func _init(bubble: Bubble) -> void:
		source = bubble
		source_id = bubble.get_instance_id()
		depth = bubble.depth
		pass

	func grow(delta: float, seconds: float, height: float) -> void:
		var previous := center
		var tracking := elapsed > 0.0
		elapsed = clampf(elapsed + (-2.0 if source.foot_blocked else 1.0) * delta, 0.0, DRIP_FORMATION)
		var t := elapsed / DRIP_FORMATION
		var fill := smoothstep(0.0, 0.78, t)
		source.shed = source.drainage() * fill * 0.76
		axis = Vector2(source.pool_tilt, 1.0).normalized()
		var stretch := -0.5 + 1.3 * fill + 1.1 * t * t * t
		radius = minf(0.041 * source.radius, 4.5 / height) * (0.66 + 0.34 * fill)
		center = source.position + source.rim_offset(axis, seconds) + axis * (stretch * radius)
		neck = Vector2(maxf(0.0, stretch + 0.28), 1.0 - smoothstep(0.58, 1.0, t))
		opacity = smoothstep(0.0, 0.46, t) * 0.85
		velocity = source.travel_velocity()
		if tracking and delta > 0.0:
			# The tilt and the stretching neck both contribute to launch speed.
			var slip := (center - previous) / delta - velocity
			velocity += slip.limit_length(0.085)
		pass

	func release() -> void:
		source = null
		neck = Vector2.ZERO
		elapsed = 0.0
		pass

	func fade() -> float:
		if receiver != null:
			return smoothstep(0.0, DRIP_ABSORPTION, elapsed)
		return smoothstep(0.22, DRIP_FLIGHT, elapsed) if source == null else 0.0

	## Closed-form gravity with linear air drag. Keep the initial sideways
	## momentum, including the motion of the liquid as the neck stretches.
	func fall(delta: float) -> void:
		var terminal := Vector2.DOWN * 0.54
		var decay := exp(-6.0 * delta)
		center += terminal * delta + (velocity - terminal) * ((1.0 - decay) / 6.0)
		velocity = terminal + (velocity - terminal) * decay
		elapsed += delta
		pass

	## A small drop joins the first approaching film on its own plane.
	## The local squeeze excites the same waves as a gentle contact.
	func absorb_into(bubble: Bubble) -> bool:
		if bubble.depth != depth or bubble.pop >= 0.0 or bubble.get_instance_id() == source_id:
			return false
		var offset := center - bubble.position
		var reach := bubble.radius + radius
		if offset.length_squared() > reach * reach:
			return false
		var normal := offset.normalized()
		var speed := normal.dot(bubble.travel_velocity() - velocity)
		if speed <= 0.0:
			return false
		opacity *= 1.0 - fade()
		bubble.squeeze(normal, minf(0.22, speed * 0.42) * opacity)
		receiver = bubble
		landing = offset
		elapsed = 0.0
		return true

	func soak(delta: float) -> void:
		elapsed += delta
		var inside := landing.normalized() * (receiver.radius - 0.7 * radius)
		center = receiver.position + landing.lerp(inside, fade())
		pass


## A possible meeting between one spray bead and a moving film. Before
## contact, sweep in film space. After contact, carry the bead on the
## deforming rim until the liquid has spread out.
class SprayContact extends RefCounted:
	var source: Bubble
	var receiver: Bubble
	var index: int
	var previous := Vector2.INF
	var axis := Vector2.ZERO
	var age := -1.0
	var radius := 0.0
	var opacity := 0.0

	func _init(from: Bubble, to: Bubble, drop: int) -> void:
		source = from
		receiver = to
		index = drop
		pass

	## Return true once the trajectory can be retired.
	func advance(delta: float, seconds: float, height: float) -> bool:
		if receiver.pop >= 0.0 or receiver.fusion != null or receiver.depth != source.depth or not receiver.key.is_empty():
			return true
		if age >= 0.0:
			age += delta
			return age >= SPRAY_ABSORPTION
		var burst := source.rupture
		var site := burst.sites[index]
		var elapsed := source.pop - site.z
		var flight := elapsed / POP_PER_SECOND
		if flight > SPRAY_FLIGHT or source.pop > 0.85 or receiver.pop_delay >= 0.0:
			return true
		if flight <= 0.0:
			return false
		var step := minf(delta, flight)
		var inverse := receiver.to_film_space(seconds)
		var relative := source.position - receiver.position + Vector2(site.x, site.y) * source.radius
		var point := inverse * (relative + burst.displacement(index, flight) * source.radius)
		if not previous.is_finite():
			# At launch or after a resize, reconstruct a short segment in
			# the current layout, never a sweep from the old window.
			var start := relative - (source.velocity - receiver.travel_velocity()) * step
			if flight > step:
				start += burst.displacement(index, flight - step) * source.radius
			previous = inverse * start
		var move := point - previous
		var profile := Rupture.drop_profile(site, elapsed, source.radius * height)
		radius = profile.x
		var reach := 1.0 + radius / (receiver.radius * height)
		var fraction := Bubble.entry_fraction(previous / reach, move / reach)
		# A drop released directly against a neighbour can start touching.
		if flight <= step and previous.length_squared() <= reach * reach and previous.dot(move) < 0.0:
			fraction = 0.0
		if not is_finite(fraction):
			previous = point
			return false
		axis = (previous + move * fraction).normalized()
		var closing := maxf(0.0, -move.dot(axis) * receiver.radius / step)
		opacity = profile.y * DEPTH_SCALE[source.depth]
		receiver.squeeze((inverse * axis).normalized(), minf(0.12, closing * 0.34) * smoothstep(0.0, 1.8, radius) * opacity)
		burst.absorbed |= 1 << index
		age = step * (1.0 - fraction)
		return false

	## Position.xy, radius and opacity in the same coordinate system as the spray.
	func bead_at(seconds: float, height: float) -> Vector4:
		var t := clampf(age / SPRAY_ABSORPTION, 0.0, 1.0)
		var fade := smoothstep(0.0, 1.0, t)
		var center := (receiver.position + receiver.rim_offset(axis, seconds)) * height
		# Keep moving inward at contact, then slow as the bead spreads.
		center += axis * radius * (1.0 - 1.7 * t * (2.0 - t))
		return Vector4(center.x, center.y, radius * (1.0 - fade * 0.65), opacity * (1.0 - fade))


var breeze := Breeze.new()
var films: Node2D
var film := ShaderMaterial.new()
var states := PackedVector4Array()
var motions := PackedVector4Array()
var punctures := PackedVector4Array()
var waves := PackedVector4Array()
var currents := PackedVector4Array()
var transports := PackedVector4Array()
var pools := PackedVector4Array()
var joins := PackedVector4Array()
var contacts := PackedVector4Array()
var seams := PackedVector4Array()
var contact_counts := PackedInt32Array()
var last_pointer := Vector2.INF
var pointer_inside := true
var spray: BackBufferCopy
var spray_contacts: Array[SprayContact] = []
var drip: Drip
var bead: Node2D
var bead_material := ShaderMaterial.new()
var flow_time := 0.0
var previous_aspect := 0.0
var bubbles: Array[Bubble] = []
var turbulence: float = 0.0
var turbulence_floor: float = 0.0
var spawn_budget: float = 0.0
var spawn_wait := 0.0
var refill_wait := REFILL_INTERVAL
var bubble_time: float = 0.0
var spawning: bool = false
var rng := RandomNumberGenerator.new()


func is_overlay() -> bool:
	return true


func _ready() -> void:
	super._ready()
	clip_contents = true
	states.resize(MAX_BUBBLES)
	motions.resize(MAX_BUBBLES)
	punctures.resize(MAX_BUBBLES)
	waves.resize(MAX_BUBBLES * 2)
	currents.resize(MAX_BUBBLES)
	transports.resize(MAX_BUBBLES * 2)
	pools.resize(MAX_BUBBLES)
	joins.resize(MAX_BUBBLES)
	contacts.resize(MAX_BUBBLES * CONTACT_LIMIT)
	seams.resize(MAX_BUBBLES * CONTACT_LIMIT)
	contact_counts.resize(MAX_BUBBLES)
	visibility_changed.connect(reset_pointer)
	films = Node2D.new()
	film.shader = BUBBLE_SHADER
	film.set_shader_parameter("extent", FILM_EXTENT)
	films.material = film
	films.draw.connect(draw_films)
	add_child(films)
	spray = BackBufferCopy.new()
	spray.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	var droplet := ShaderMaterial.new()
	droplet.shader = DROP_SHADER
	droplet.set_shader_parameter("extent", DROP_EXTENT)
	spray.material = droplet
	spray.draw.connect(draw_spray)
	add_child(spray)
	bead = Node2D.new()
	bead_material.shader = DROP_SHADER
	bead_material.set_shader_parameter("extent", DROP_EXTENT)
	bead_material.set_shader_parameter("pendant", true)
	bead.material = bead_material
	bead.draw.connect(draw_bead)
	spray.add_child(bead)
	breeze.mount(self)
	update_theme_presentation()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_theme_color_changed() -> void:
	update_theme_presentation()
	pass


func fade_in_seconds() -> float:
	return 0.2


func fade_out_seconds() -> float:
	return 0.4


func on_agent_start(_session_id: int) -> void:
	reset_pointer()
	spray_contacts.clear()
	bubbles.clear()
	drip = null
	previous_aspect = current_aspect()
	breeze.start(rng.state, previous_aspect)
	spawning = true
	turbulence_floor = RUN_TURBULENCE
	turbulence = RUN_TURBULENCE
	spawn_budget = 0.0
	spawn_wait = 0.0
	refill_wait = REFILL_INTERVAL
	# A large and a small bubble on each plane. Stagger their heights so the
	# smaller films are already available to touch during the opening fade.
	for index in START_BUBBLES:
		var layer := Depth.NEAR - index % DEPTH_SCALE.size()
		var large := index < DEPTH_SCALE.size()
		var radius := rng.randf_range(0.078, STREAM_RADIUS_MAX) if large else rng.randf_range(STREAM_RADIUS_MIN, SMALL_RADIUS_MAX)
		var lift := 0.0 if index == 0 else index * 0.125 + rng.randf_range(-0.025, 0.025)
		spawn_rising(radius, layer, lift)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	spawning = false
	breeze.stop()
	spawn_budget = 0.0
	turbulence_floor = 0.0
	var tint := 1.0 if StringUtils.is_not_blank(error_message) and not is_user_stop(error_message) else 0.0
	var delay := 0.0
	for bubble: Bubble in bubbles:
		if bubble.pop >= 0.0:
			continue
		bubble.error = maxf(bubble.error, tint)
		bubble.pop_delay = delay
		delay += END_POP_STAGGER
	if not is_inside_tree():
		return
	var start_msec := Time.get_ticks_msec()
	while not spawning and Time.get_ticks_msec() - start_msec < END_SETTLE_MSEC and not bubbles.is_empty():
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	var gust := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.4, 0.1)).normalized() * GUST_SPEED
	breeze.gust(gust)
	for bubble: Bubble in bubbles:
		bubble.velocity = (bubble.velocity + gust * rng.randf_range(0.6, 1.2) * DEPTH_WIND[bubble.depth]).limit_length(0.21)
		bubble.squeeze(-gust.normalized(), 0.8 * DEPTH_WIND[bubble.depth])
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length())
	turbulence = minf(turbulence + energy * TURBULENCE_GAIN, 1.0)
	if stream_kind != OpenAiClient.STREAM_KIND_REASONING and spawning:
		spawn_budget = minf(spawn_budget + energy * SPAWN_GAIN, 2.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	turbulence = minf(turbulence + 0.3, 1.0)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var anchor := tool_anchor(tool_name)
	var bubble := add_bubble(Vector2(anchor.x * current_aspect(), anchor.y), TOOL_START_RADIUS, TOOL_RADIUS)
	bubble.session_id = session_id
	bubble.key = tool_call_id
	bubble.anchor = anchor
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		for bubble: Bubble in bubbles:
			bubble.error = 1.0
			start_pop(bubble)
		return
	var bubble := find_bubble(tool_call_id, session_id)
	if bubble != null:
		start_pop(bubble)
	pass


func on_session_detached(session_id: int) -> void:
	for bubble: Bubble in bubbles:
		if not bubble.key.is_empty() and bubble.session_id == session_id:
			start_pop(bubble)
	pass


## Reuse a fading slot first, then the oldest unclaimed film. Preserve live tool feedback.
func add_bubble(pos: Vector2, radius: float, target_radius: float) -> Bubble:
	if bubbles.size() >= MAX_BUBBLES:
		var slot := 0
		for index in bubbles.size():
			var candidate := bubbles[index]
			var current := bubbles[slot]
			if candidate.pop > current.pop:
				slot = index
			elif current.pop < 0.0 and candidate.key.is_empty() and not current.key.is_empty():
				slot = index
		release_contacts(bubbles[slot])
		bubbles.remove_at(slot)
	var bubble := Bubble.new()
	bubble.position = pos
	bubble.radius = radius
	bubble.target_radius = target_radius
	bubble.noise_seed = rng.randf()
	bubble.lifetime = rng.randf_range(LIFETIME_MIN, LIFETIME_MAX)
	bubbles.append(bubble)
	return bubble


## Blows a bubble up from the bottom edge; returns null when every slot is busy.
func spawn_rising(radius: float, layer: int = -1, lift: float = 0.0) -> Bubble:
	if bubbles.size() >= MAX_BUBBLES:
		return null
	if layer < 0:
		var roll := rng.randf()
		layer = Depth.MIDDLE if roll < 0.5 else (Depth.FAR if roll < 0.77 else Depth.NEAR)
	radius *= DEPTH_SCALE[layer]
	var aspect := current_aspect()
	# Sample the least crowded entry point to avoid a pile-up during fast streams.
	var entry := Vector2(0.0, 1.0 + radius * 0.6 - lift)
	var best_gap := -INF
	for _attempt in 5:
		var x := rng.randf_range(0.1, 0.9) * aspect
		var gap := INF
		for other: Bubble in bubbles:
			if other.pop < 0.0:
				var clearance := Vector2(x, entry.y).distance_to(other.position) - other.target_radius
				gap = minf(gap, clearance if other.depth == layer else clearance + 0.45 * radius)
		if gap > best_gap:
			entry.x = x
			best_gap = gap
		if gap > radius * 1.5:
			break
	var bubble := add_bubble(entry, radius * 0.6, radius)
	bubble.entering = entry.y + radius * (1.0 + WALL_FILM) > 1.0
	bubble.depth = layer as Depth
	bubble.velocity = Vector2(rng.randf_range(-0.03, 0.03), -RISE_SPEED * rng.randf_range(0.85, 1.25)) * DEPTH_SPEED[layer]
	return bubble


func find_bubble(key: String, session_id: int = -1) -> Bubble:
	for bubble: Bubble in bubbles:
		if bubble.key == key and bubble.pop < 0.0 and (session_id == -1 or session_id == bubble.session_id):
			return bubble
	return null


func start_pop(bubble: Bubble, touch_angle: float = INF, carry: Vector2 = Vector2.ZERO) -> void:
	if bubble.pop >= 0.0:
		return
	var stir := spawning and bubble.error == 0.0 and bubble.can_brush(size.y)
	bubble.pop = 0.0
	bubble.recoils.clear()
	release_contacts(bubble)
	bubble.strain = bubble.visible_strain(bubble_time)
	var touched := is_finite(touch_angle)
	bubble.rupture = Rupture.new(bubble, touch_angle if touched else rng.randf() * TAU, touched, carry)
	bubble.velocity = bubble.travel_velocity()
	bubble.wake = Vector2.ZERO
	bubble.draft = Vector2.ZERO
	bubble.air_target = Vector3.ZERO
	if stir:
		send_air_pulse(bubble)
	# Use the tear's own travel time, including the slower wet foot.
	var pole := Vector2.from_angle(touch_angle) if touched else Vector2.ZERO
	var limit := mini(SPRAY_TRACK_LIMIT, spray_contacts.size() + SPRAY_PER_BURST)
	var taken := 0
	for other: Bubble in bubbles:
		if other == bubble or other.pop >= 0.0 or other.depth != bubble.depth:
			continue
		var offset := other.position - bubble.position
		var gap := offset.length() - other.radius - bubble.radius
		if gap >= bubble.radius * 1.6:
			continue
		var normal := offset.normalized()
		var impulse := 1.0 - smoothstep(0.0, bubble.radius * 1.6, gap)
		if not touched:
			other.receive_burst(normal, impulse)
		elif other.fusion == null and impulse > 0.008 and normal != Vector2.ZERO:
			var direction := (bubble.to_film_space(bubble_time) * normal).normalized()
			var delay := RECOIL_DELAY_SCALE * bubble.rupture.arrival(direction.dot(pole)) / POP_PER_SECOND
			impulse *= DEPTH_SCALE[other.depth] * (0.93 if other.key.is_empty() else 0.32)
			other.recoils.append(Vector4(normal.x, normal.y, impulse, -delay))
			if spray_contacts.size() >= limit or bubble.depth == Depth.FAR or bubble.fusion != null:
				continue
			if not other.key.is_empty() or other.pop_delay >= 0.0 or gap > 0.95 * bubble.radius:
				continue
			var index := bubble.rupture.incoming_drop(offset, bubble.velocity - other.travel_velocity(), bubble.radius, other.radius, taken)
			if index >= 0:
				spray_contacts.append(SprayContact.new(bubble, other, index))
				taken |= 1 << index
	pass


## Sample only on rupture. The near side feels the tear before the far
## side. Keep no reference to a burst film once its impulse is scheduled.
func send_air_pulse(bubble: Bubble) -> void:
	var tear := bubble.rupture
	var pole := Vector2.from_angle(tear.angle) * tear.projection.x
	var inverse := bubble.to_film_space(bubble_time)
	for piece: Breeze.Drifter in breeze.pieces:
		if not piece.airborne() or piece.pulses.size() >= Breeze.MAX_PULSES:
			continue
		var offset := piece.center - bubble.position
		var extent := piece.visible_radius(size)
		var reach := bubble.radius * 2.3 + extent
		if offset.length_squared() >= reach * reach:
			continue
		var local := inverse * offset
		var distance := local.length()
		if distance < 0.78:
			continue
		var gap := maxf(0.0, (distance - 1.0) * bubble.radius - extent)
		var delay := RECOIL_DELAY_SCALE * tear.arrival(local.dot(pole) / distance) / POP_PER_SECOND
		delay += 0.009 + 0.20 * gap
		# A drifter leaving the neighbourhood before the front arrives
		# should not be pulled back into the burst.
		var drift := (1.0 - exp(-BURST_DRAG * delay)) / BURST_DRAG
		var predicted := offset + piece.travel_velocity() * delay - bubble.velocity * drift
		var arrival := (inverse * predicted).length()
		if arrival < 0.75:
			continue
		gap = maxf(gap, (arrival - 1.0) * bubble.radius - extent)
		var strength := 1.0 - smoothstep(0.06, 1.20, gap / bubble.radius)
		strength *= piece.exposure() * minf(1.0, bubble.radius / TOOL_RADIUS)
		if strength < 0.04:
			continue
		var impulse := predicted.normalized() * strength
		piece.pulses.append(Vector3(impulse.x, impulse.y, -delay))
	pass


func current_aspect() -> float:
	return size.x / size.y if size.x > 0.0 and size.y > 0.0 else DEFAULT_ASPECT


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	var available := pointer_inside and get_window().has_focus() and Input.get_mouse_button_mask() == 0 and not get_viewport().gui_is_dragging()
	observe_pointer(get_local_mouse_position() if available else Vector2.INF, delta)
	step_bubbles(delta)
	apply_shader_state()
	pass


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_EXIT:
			pointer_inside = false
			reset_pointer()
		NOTIFICATION_WM_MOUSE_ENTER:
			pointer_inside = true
			reset_pointer()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_IN:
			reset_pointer()
	pass


func reset_pointer() -> void:
	last_pointer = Vector2.INF
	pass


## Match the stable back-to-front draw order. A single touch at a stack of
## overlapping rims should puncture only the visible one.
func covered_by_film(index: int, point: Vector2) -> bool:
	var layer := bubbles[index].depth
	for i in bubbles.size():
		var other := bubbles[i]
		if other.depth < layer or (other.depth == layer and i <= index) or not other.has_film():
			continue
		if other.covers(point, bubble_time, 1.0 / size.y):
			return true
	return false


## Excite the existing surface modes only as the stroke passes its closest
## point on the ellipse. A half-open segment counts a shared endpoint once.
func graze_film(index: int, origin: Vector2, travel: Vector2, speed: float, across: float) -> void:
	var bubble := bubbles[index]
	if bubble.depth == Depth.FAR or bubble.fusion != null or bubble_time < bubble.graze_after:
		return
	var pixels := bubble.radius * size.y
	var band := clampf(0.12 * pixels, 4.0, 12.0)
	if absf(absf(across) - bubble.radius) * size.y > band + 0.08 * pixels:
		return
	var inverse := bubble.to_film_space(bubble_time)
	var start := inverse * (origin - bubble.position)
	var move := inverse * travel
	var t := -start.dot(move) / move.length_squared()
	if t < 0.0 or t >= 1.0:
		return
	var closest := start + move * t
	var gap := (closest.length() - 1.0) * pixels
	if gap <= 0.0 or gap >= band or covered_by_film(index, origin + travel * t):
		return
	var strength: float = smoothstep(0.38, 1.55, speed) * (1.0 - smoothstep(0.0, band, gap)) * DEPTH_WIND[bubble.depth]
	if strength < 0.04:
		return
	bubble.squeeze((inverse * closest).normalized(), 0.22 * strength * minf(1.0, 120.0 / pixels))
	bubble.graze_after = bubble_time + GRAZE_INTERVAL
	pass


## Passive sampling only. Never register a GUI target or consume input events.
func observe_pointer(local: Vector2, delta: float) -> void:
	if not spawning or delta <= 0.0 or delta > 0.1 or not Rect2(Vector2.ZERO, size).has_point(local):
		reset_pointer()
		return
	var start := last_pointer
	last_pointer = local
	if not start.is_finite() or start == local:
		return
	var travel := (local - start) / size.y
	var distance := travel.length()
	# Reject cursor warps. Slow movement can puncture a rim without a gust.
	if distance > 0.45:
		return
	var speed := distance / delta
	var strength := smoothstep(0.18, 1.45, speed)
	var forward := travel / distance
	var side := forward.orthogonal()
	var origin := start / size.y
	# Integrate along the swept path. A fast pass can cross a small bubble between frames.
	var samples := ceili(distance / 0.035)
	var stride := distance / samples
	if strength > 0.0:
		breeze.sweep(origin, forward, distance, strength, samples, stride)
	for i in bubbles.size():
		var bubble := bubbles[i]
		if bubble.pop >= 0.0:
			continue
		var relative := bubble.position - origin
		var along := relative.dot(forward)
		var across := relative.dot(side)
		var reach := bubble.radius + 0.085
		var in_wind := along >= -reach and along <= distance + reach and absf(across) < reach
		# A joining pair's outer lobe can still protrude past the wind field.
		if not in_wind and bubble.fusion == null:
			continue
		if bubble.key.is_empty() and bubble.pop_delay < 0.0:
			var hit := bubble.pointer_entry(origin, travel, bubble_time)
			if hit.is_finite():
				var point := origin + travel * hit.x
				if not covered_by_film(i, point):
					start_pop(bubble, hit.y, bubble.spray_carry(point, travel / delta, bubble_time, size.y))
					continue
			elif in_wind and speed > 0.38:
				graze_film(i, origin, travel, speed, across)
		if not in_wind or strength <= 0.0:
			continue
		var lateral := across / reach
		var impulse: float = Breeze.stroke_impulse(along, lateral, reach, samples, stride, strength) * DEPTH_WIND[bubble.depth]
		if impulse > 0.0:
			var wind := forward * 0.085 + side * lateral * 0.12
			bubble.wake = (bubble.wake + wind * impulse).limit_length(0.15)
			bubble.spin = clampf(bubble.spin - 2.4 * lateral * impulse, -MAX_SPIN, MAX_SPIN)
			bubble.squeeze(-wind.normalized(), impulse * 0.85)
	pass


## Preserve horizontal screen coordinates when the window changes shape.
func on_resized() -> void:
	reset_pointer()
	# The pixel cap can change the projected size even at a fixed aspect.
	# Drop old arrival predictions and contact geometry but let the drift settle.
	breeze.parachute.canopy.clear()
	breeze.parachute.brush.clear()
	for piece: Breeze.Drifter in breeze.pieces:
		piece.film_id = 0
		piece.updraft = Vector2.ZERO
		piece.pulses.clear()
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var aspect := current_aspect()
	if previous_aspect > 0.0 and not is_equal_approx(aspect, previous_aspect):
		breeze.resize(aspect / previous_aspect)
		for bubble: Bubble in bubbles:
			bubble.position.x *= aspect / previous_aspect
		if drip != null:
			drip.center.x *= aspect / previous_aspect
		for contact: SprayContact in spray_contacts:
			contact.previous = Vector2.INF
	previous_aspect = aspect
	pass


## Bound catch-up after a stall, but keep the same motion at 30 and 60 Hz.
func step_bubbles(delta: float) -> void:
	var aspect := current_aspect()
	var remaining := minf(delta, 0.25)
	while remaining > 0.000001:
		var step := minf(remaining, MAX_STEP)
		advance(step, aspect)
		remaining -= step
	pass


func advance(delta: float, aspect: float) -> void:
	advance_emission(delta)
	bubble_time += delta
	turbulence = move_toward(turbulence, turbulence_floor, TURBULENCE_DECAY_PER_SECOND * delta)
	# Integrate speed so a burst of tokens never jumps the film to a new phase.
	flow_time += delta * (0.55 + turbulence)
	advance_breeze(delta, aspect)
	for index in range(bubbles.size() - 1, -1, -1):
		var bubble := bubbles[index]
		bubble.age += delta
		if bubble.pop_delay >= 0.0:
			bubble.pop_delay -= delta
			if bubble.pop_delay <= 0.0:
				start_pop(bubble)
		elif bubble.key.is_empty() and bubble.age >= bubble.lifetime:
			start_pop(bubble)
		if bubble.pop >= 0.0:
			# The collapsing film and spray retain their common drift.
			var decay := exp(-BURST_DRAG * delta)
			bubble.position += bubble.velocity * ((1.0 - decay) / BURST_DRAG)
			bubble.velocity *= decay
			bubble.pop += POP_PER_SECOND * delta
			if bubble.pop >= 1.0:
				bubbles.remove_at(index)
			continue
		advance_fusion(bubble, delta)
		advance_motion(bubble, delta, aspect)
	separate_bubbles(delta)
	for bubble: Bubble in bubbles:
		if bubble.pop < 0.0:
			keep_inside(bubble, aspect, delta)
			if drip == null and bubble.can_drip(size.y):
				drip = Drip.new(bubble)
	# Use the settled ellipse, including any wall or pair correction this step.
	var has_seed := breeze.parachute.airborne()
	if has_seed:
		support_canopy(delta)
	if breeze.petal.airborne():
		brush_petal(breeze.petal, delta)
	if breeze.companion.airborne():
		brush_petal(breeze.companion, delta)
	if has_seed:
		breeze.brush_fibres(delta, size, spawning)
	if drip != null:
		advance_drip(delta)
	if not spray_contacts.is_empty():
		for i in range(spray_contacts.size() - 1, -1, -1):
			var contact := spray_contacts[i]
			if not bubbles.has(contact.receiver) or not bubbles.has(contact.source) or contact.advance(delta, bubble_time, maxf(size.y, 1.0)):
				spray_contacts.remove_at(i)
	pass


## Sample the wake and the air displaced ahead of the rim in the same pass.
## The seed never takes a bubble slot or feeds momentum back into the solver.
func advance_breeze(delta: float, aspect: float) -> void:
	var seed := breeze.parachute
	var diversion := Vector2.ZERO
	var extent := seed.visible_radius(size) if seed.airborne() else 0.0
	for piece: Breeze.Drifter in breeze.pieces:
		if not piece.airborne():
			continue
		var draft := Vector2.ZERO
		var shear := 0.0
		var lift := Vector2.ZERO
		var free_petal := not piece.is_seed and spawning and piece.film_id == 0
		var span := piece.visible_radius(size) if free_petal else 0.0
		for bubble: Bubble in bubbles:
			if bubble.depth != Depth.NEAR or bubble.pop >= 0.0:
				continue
			var offset := piece.center - bubble.position
			var distance := offset.length()
			var gap := distance - bubble.radius - piece.radius
			if gap > 0.0 and gap < bubble.radius * TRAIL_LENGTH:
				var air := bubble.airflow_at(offset, gap, piece.radius)
				draft += Vector2(air.x, air.y)
				if air.z != 0.0 and not piece.is_seed and spawning and bubble.error == 0.0 and bubble.can_brush(size.y):
					shear += air.z
			if (piece.is_seed and distance < SEED_AIR_REACH * bubble.radius + extent
					and distance > 0.87 * bubble.radius and bubble.can_brush(size.y)):
				diversion += divert_seed(bubble, offset, distance, extent)
			elif (free_petal and offset.y < 0.0 and distance > bubble.radius
					and distance < PETAL_AIR_REACH * bubble.radius + span and bubble.error == 0.0
					and bubble.can_brush(size.y) and bubble.interfaces.is_empty()):
				lift += petal_updraft(piece, bubble, offset, distance, span)
		piece.updraft = lift.limit_length(MAX_UPDRAFT)
		piece.draft = draft.limit_length(MAX_DRAFT)
		piece.wake_shear = shear
	breeze.advance(delta, aspect, turbulence)
	if seed.airborne():
		var carried := Vector2.ZERO
		if spawning and extent > 0.0:
			carried = breeze.petal_air(breeze.petal, size, extent) + breeze.petal_air(breeze.companion, size, extent)
		seed.follow_air(delta, diversion, carried.limit_length(0.041))
		seed.flex_canopy(delta)
	pass


## The air in front of a rising cap slows a falling petal before its edge
## touches. Fade through head-on crossings on other depth planes, and let
## film sliding take over once the gap closes.
func petal_updraft(petal: Breeze.Drifter, bubble: Bubble, offset: Vector2, distance: float, extent: float) -> Vector2:
	var motion := bubble.travel_velocity()
	var normal := offset / distance
	var speed := motion.dot(normal)
	if motion.y >= -0.01 or speed <= 0.012:
		return Vector2.ZERO
	var relative := petal.travel_velocity() - motion
	var closing := -normal.dot(relative)
	if closing <= 0.013:
		return Vector2.ZERO
	var radius := bubble.radius
	var miss := absf(offset.cross(relative)) / (radius * relative.length())
	var face := petal.projected_face()
	var clearance := distance - radius
	var gap := (clearance - (0.44 + 0.43 * face) * extent) / radius
	var gain := smoothstep(0.18, 0.72, miss) * smoothstep(0.012, 0.09, speed)
	gain *= smoothstep(0.01, 0.04, -motion.y) * smoothstep(0.013, 0.045, closing)
	gain *= smoothstep(0.0, 0.59 * extent, clearance) * (1.0 - smoothstep(0.05, PETAL_AIR_REACH - 1.0, gap))
	gain *= smoothstep(0.01, 0.42, -normal.y) * minf(1.0, radius / 0.060)
	gain *= petal.exposure() * (0.12 + 0.88 * face)
	# Divert the flow around the shoulders without pulling the petal down.
	var radial := speed * normal
	var flow := 0.87 * radial - 0.32 * (motion - radial)
	flow.y = minf(0.0, flow.y)
	return flow.limit_length(MAX_UPDRAFT) * gain


## Leave central crossings on separate depth planes. On an oblique approach,
## cushion the inward drift and carry the canopy a little faster along the flank.
func divert_seed(bubble: Bubble, offset: Vector2, distance: float, extent: float) -> Vector2:
	var seed := breeze.parachute
	var relative := seed.velocity + seed.push + seed.pulse_velocity - bubble.travel_velocity()
	var speed := relative.length()
	if speed < 0.018:
		return Vector2.ZERO
	var radius := bubble.radius + 0.65 * extent
	var miss := absf(offset.cross(relative)) / (speed * radius)
	if miss <= 0.36:
		return Vector2.ZERO
	var normal := offset / distance
	var outward := relative.dot(normal)
	var reach := SEED_AIR_REACH * bubble.radius + extent
	var weight := smoothstep(0.36, 0.74, miss) * (1.0 - smoothstep(radius, reach, distance))
	weight *= smoothstep(0.87, 1.07, distance / bubble.radius) * (1.0 - smoothstep(0.12, 0.58, outward / speed))
	var along := relative - outward * normal
	return (normal * maxf(0.0, -outward) * 1.04 + along * 0.21) * weight


## A grazing canopy can rest against one free rim. Estimate the contact
## patch from the projected crown, then let the shader resolve individual tips.
func support_canopy(delta: float) -> void:
	var seed := breeze.parachute
	var contact := seed.canopy
	var exposure := seed.exposure()
	if not spawning or exposure <= 0.0 or bubbles.is_empty():
		contact.relax(delta)
		return
	var extent := seed.visible_radius(size)
	var selected := 0
	var target := Vector4.ZERO
	var axes := Vector4.ZERO
	for bubble: Bubble in bubbles:
		if bubble.depth != Depth.NEAR:
			continue
		var offset := seed.center - bubble.position
		var radius := bubble.radius
		var reach := FILM_EXTENT * radius + 1.48 * extent
		var square := offset.length_squared()
		if square >= reach * reach or square <= radius * radius:
			continue
		# Release the first rim before picking up a second, even across a pop.
		if contact.film_id != 0 and contact.film_id != bubble.get_instance_id():
			continue
		if not bubble.can_brush(size.y) or bubble.error > 0.0 or not bubble.interfaces.is_empty():
			continue
		var relative := seed.velocity + seed.push + seed.pulse_velocity - bubble.travel_velocity()
		var speed := relative.length()
		if speed <= 0.013:
			continue
		var miss := absf(offset.cross(relative)) / (speed * (radius + 0.65 * extent))
		if miss <= 0.49:
			continue
		var side := Vector2.from_angle(seed.rotation + seed.tilt.angle)
		var down := Vector2(-side.y, side.x)
		var inverse := bubble.to_film_space(bubble_time)
		var origin := inverse * offset
		var x_axis := (inverse * side) * extent
		var y_axis := (inverse * down) * extent
		var hub := origin - 0.14 * y_axis
		var clearance := (hub.length() - 1.0) * radius / extent
		if clearance <= 0.16:
			continue
		# The inverse strain is symmetric. Its transpose takes the radial
		# direction back to the normal of the displayed film.
		var crown := seed.crown_center()
		var mid := origin + x_axis * crown.x + y_axis * crown.y
		var normal := (inverse * mid).normalized()
		var radial := Vector2(normal.dot(side), normal.dot(down))
		var span := (radial * Breeze.CROWN_RADII).length()
		var overlap := span - (mid.length() - 1.0) * radius / extent
		var gain := smoothstep(-0.28, 0.0, overlap) * (1.0 - smoothstep(0.29, 0.83, overlap))
		gain *= smoothstep(0.16, 0.54, clearance) * smoothstep(0.09, 0.40, (sqrt(square) - radius) / extent)
		gain *= smoothstep(0.49, 0.73, miss) * smoothstep(0.013, 0.027, speed) * exposure
		if gain <= maxf(0.002, target.w):
			continue
		var slip := clampf(relative.cross(normal) / 0.15, -1.0, 1.0)
		selected = bubble.get_instance_id()
		target = Vector4(origin.x, origin.y, slip, gain)
		axes = Vector4(x_axis.x, x_axis.y, y_axis.x, y_axis.y)
		if contact.film_id != 0:
			break
	if selected != 0:
		contact.settle(delta, selected, target, axes)
	else:
		contact.relax(delta)
	pass


## A petal can slide on just one free rim. Remember its identity rather than
## a slot, since a tool, a merge or a pop can replace a bubble mid-slide.
func brush_petal(petal: Breeze.Drifter, delta: float) -> void:
	var sliding := petal.film_id != 0
	var elapsed := petal.age - petal.brushed_at
	if not sliding and (elapsed < 0.72 or petal.age < 0.45 or petal.lifetime - petal.age < 1.25):
		return
	var extent := petal.visible_radius(size)
	var velocity := petal.travel_velocity()
	for bubble: Bubble in bubbles:
		if bubble.depth != Depth.NEAR or (sliding and petal.film_id != bubble.get_instance_id()):
			continue
		var offset := petal.center - bubble.position
		var reach := 1.08 * bubble.radius + 1.25 * extent
		var distance_squared := offset.length_squared()
		if distance_squared > reach * reach or distance_squared < 0.91 * bubble.radius * bubble.radius:
			continue
		if not bubble.can_brush(size.y) or not bubble.interfaces.is_empty():
			continue
		var relative := velocity - bubble.travel_velocity()
		var speed := relative.length()
		if not sliding:
			if speed < 0.03 or speed > 0.42 or offset.dot(relative) > 0.0:
				continue
			if absf(offset.cross(relative)) < 0.82 * bubble.radius * speed:
				continue
		var inverse := bubble.to_film_space(bubble_time)
		var edge := petal.closest_edge(offset, extent, inverse)
		var local := inverse * (offset + edge)
		var gap := (local.length() - 1.0) * bubble.radius
		var normal := (inverse * local).normalized()
		var closing := -relative.dot(normal)
		if not sliding:
			# A late change of direction must not catch a petal already
			# crossing the film at a different depth or snap it to the edge.
			var entry := minf(Breeze.MAX_SLIDE_SPEED, closing + 0.06) * delta + PETAL_GIVE / size.y
			if gap > 0.48 / size.y or gap < -entry or closing < 0.025:
				continue
			var power := smoothstep(0.012, 0.12, closing)
			var turn := clampf(edge.cross(normal) / extent - 0.66 * normal.cross(relative) / speed, -1.0, 1.0)
			petal.film_id = bubble.get_instance_id()
			petal.brushed_at = petal.age
			petal.tilt.speed = (3.0 + 5.9 * power) * turn
			petal.roll_kick = 2.25 * power * turn
			bubble.ripple(local.normalized(), (0.044 + 0.18 * power) * minf(1.0, 113.0 / (size.y * bubble.radius)))
			elapsed = 0.0
		var duration := clampf(0.145 + 1.55 * bubble.radius, 0.19, 0.32)
		var detach := elapsed + delta >= duration or gap * size.y > 1.1 or closing < -0.02
		petal.slide_along(delta, offset.normalized(), normal, relative, -gap - PETAL_GIVE / size.y, detach)
		return
	petal.film_id = 0
	pass


## Avoid emitting a bead into a neighbouring film. A contact at the
## bottom draws liquid back into the rim and can close the neck again.
func advance_drip(delta: float) -> void:
	var source := drip.source
	if drip.receiver != null:
		drip.soak(delta)
		if drip.elapsed >= DRIP_ABSORPTION or drip.receiver.pop >= 0.0 or not bubbles.has(drip.receiver):
			drip = null
	elif source == null:
		drip.fall(delta)
		if drip.elapsed >= DRIP_FLIGHT:
			drip = null
			return
		for bubble: Bubble in bubbles:
			if drip.absorb_into(bubble):
				return
	elif source.pop >= 0.0 or source.fusion != null or not bubbles.has(source):
		drip.release()
	else:
		drip.grow(delta, bubble_time, maxf(size.y, 1.0))
		if drip.elapsed >= DRIP_FORMATION - 0.000001:
			source.squeeze(drip.axis, 0.24)
			drip.release()
		elif drip.elapsed <= 0.0:
			drip = null
	pass


## Pace streamed bubbles. Refill a depleted group one at a time even during
## a long pause between chunks, without building up a queue of replacements.
func advance_emission(delta: float) -> void:
	if not spawning:
		return
	spawn_wait = maxf(0.0, spawn_wait - delta)
	refill_wait = REFILL_INTERVAL if bubbles.size() >= START_BUBBLES else refill_wait - delta
	if bubbles.size() >= MAX_BUBBLES:
		spawn_budget = 0.0
	elif spawn_wait <= 0.0 and (spawn_budget >= 1.0 or refill_wait <= 0.0):
		var streamed := spawn_budget >= 1.0
		if streamed:
			spawn_budget -= 1.0
		refill_wait = REFILL_INTERVAL
		spawn_wait = SPAWN_INTERVAL
		# Spend the extra slots on small films to keep the text area clear.
		var crowded := smoothstep(START_BUBBLES, MAX_BUBBLES - 1, bubbles.size())
		var largest := lerpf(STREAM_RADIUS_MAX, SMALL_RADIUS_MAX, crowded) if streamed else SMALL_RADIUS_MAX
		spawn_rising(rng.randf_range(STREAM_RADIUS_MIN, largest))
	pass


func advance_motion(bubble: Bubble, delta: float, aspect: float) -> void:
	bubble.foot_blocked = false
	# Split the pulse around the motion step so a late arrival does not
	# deform the film for an entire frame on a slower display.
	if not bubble.recoils.is_empty():
		bubble.advance_recoils(delta * 0.5)
	var phase := bubble_time - 0.5 * delta + bubble.noise_seed * 40.0
	var drift := Vector2(sin(phase * 0.7), cos(phase * 0.53)) * WANDER * (1.0 + turbulence)
	# Match the contact solver's midpoint so approach speeds agree across frame rates.
	var initial := bubble.velocity
	var drag := DAMPING_PER_SECOND if bubble.key.is_empty() else 1.1
	var response := delta / (1.0 + 0.5 * drag * delta)
	if bubble.key.is_empty():
		var lift := 0.48 + bubble.noise_seed * 0.32
		drift *= DEPTH_SPEED[bubble.depth]
		var rise: float = RISE_SPEED * lift * sqrt(TOOL_RADIUS / bubble.target_radius) * DEPTH_SPEED[bubble.depth]
		bubble.velocity += (drift - (initial + Vector2(0.0, rise)) * drag) * response
	else:
		# Keep long-running tools near their original screen anchor without pinning them.
		var home := Vector2(bubble.anchor.x * aspect, bubble.anchor.y)
		bubble.velocity += (drift + (home - bubble.position) * 0.85 - initial * drag) * response
	var decay := exp(-WAKE_DECAY * delta)
	bubble.advance_air(delta)
	bubble.position += (initial + bubble.velocity) * (0.5 * delta) + bubble.wake * ((1.0 - decay) / WAKE_DECAY)
	bubble.wake *= decay
	bubble.radius = move_toward(bubble.radius, bubble.target_radius, INFLATE_PER_SECOND * delta)
	bubble.relax(delta, bubble.velocity - bubble.wake - bubble.draft)
	bubble.settle_pool(delta)
	bubble.advance_marangoni(delta)
	if not bubble.recoils.is_empty():
		bubble.advance_recoils(delta * 0.5)
	pass


func release_contacts(bubble: Bubble) -> void:
	if bubble.interfaces.is_empty():
		return
	for other: Bubble in bubbles:
		bubble.release_contact(other)
	pass


## Use the approach speed before applying the spring impulse. A fast impact
## stays ineligible for the whole contact, even once the spring slows it.
func advance_contact(first: Bubble, second: Bubble, delta: float, depth: float, closing: float, sliding: float, speed_squared: float) -> bool:
	var layer := first.contact_with(second)
	if layer == null:
		layer = ContactFilm.new()
		first.interfaces[second.get_instance_id()] = layer
		second.interfaces[first.get_instance_id()] = layer
	if speed_squared > MERGE_SPEED_LIMIT * MERGE_SPEED_LIMIT:
		layer.rebound_only = true
	var radius := 2.0 * first.radius * second.radius / (first.radius + second.radius)
	layer.advance(delta, radius, depth, closing, sliding, (first.drainage() + second.drainage()) * 0.5)
	if not spawning or layer.rebound_only or layer.thickness() > ContactFilm.CRITICAL:
		return false
	if closing < -0.02 or sliding > 0.04 or not first.can_merge() or not second.can_merge():
		return false
	return first.volume() + second.volume() <= MERGE_RADIUS_LIMIT ** 3


## Keep the centre of volume and carry momentum and film age across the join.
func merge_pair(first: Bubble, second: Bubble) -> void:
	var a := first.volume()
	var b := second.volume()
	var radius := pow(a + b, 1.0 / 3.0)
	var join := Fusion.new()
	join.fraction = b / (a + b)
	join.separation = (second.position - first.position) / radius
	join.radii = Vector2(first.radius, second.radius) / radius
	join.seed = second.noise_seed
	join.drainage = second.drainage()
	join.original_age = first.age
	join.incoming_axis = second.film_axis
	join.original_flow = first.return_flow
	join.incoming_transport = Vector4(second.return_flow.x, second.return_flow.y, second.return_uv.x, second.return_uv.y)
	join.original_drainage = first.drainage()
	join.original_shed = first.shed
	first.fusion = join
	first.recoils.clear()
	second.recoils.clear()
	first.stop_waves()
	first.position = first.position.lerp(second.position, join.fraction)
	first.velocity = first.velocity.lerp(second.velocity, join.fraction)
	first.wake = first.wake.lerp(second.wake, join.fraction)
	first.draft = first.draft.lerp(second.draft, join.fraction)
	first.air_target = first.air_target.lerp(second.air_target, join.fraction)
	first.trail_head = first.trail_head.lerp(second.trail_head, join.fraction)
	first.trail_tail = first.trail_tail.lerp(second.trail_tail, join.fraction)
	first.pool_tilt = lerpf(first.pool_tilt, second.pool_tilt, join.fraction)
	first.spin = lerpf(first.spin, second.spin, join.fraction)
	# Surfactant lives on the interface, so mix its distribution by area.
	var area_share := second.radius ** 2 / (first.radius ** 2 + second.radius ** 2)
	first.surfactant = first.surfactant.lerp(second.surfactant, area_share)
	first.return_flow = first.return_flow.lerp(second.return_flow, area_share)
	first.shed = lerpf(first.shed, second.shed, area_share)
	first.last_speed_x = first.travel_velocity().x
	var progress := lerpf(first.age / first.lifetime, second.age / second.lifetime, join.fraction)
	first.lifetime = lerpf(first.lifetime, second.lifetime, join.fraction)
	first.age = first.lifetime * progress
	first.radius = radius
	first.target_radius = radius
	first.entering = first.entering or second.entering
	release_contacts(first)
	release_contacts(second)
	first.merge_cooldown = 1.4
	bubbles.erase(second)
	pass


func advance_fusion(bubble: Bubble, delta: float) -> void:
	bubble.merge_cooldown = maxf(0.0, bubble.merge_cooldown - delta)
	if bubble.fusion != null:
		bubble.fusion.progress += delta / MERGE_DURATION
		if bubble.fusion.progress >= 1.0:
			# Equal lobes recoil symmetrically, cancelling the odd orders.
			var axis := bubble.fusion.separation.normalized()
			var fraction := bubble.fusion.fraction
			bubble.fusion = null
			bubble.squeeze(axis, 1.35 * (1.0 - fraction))
			bubble.squeeze(-axis, 1.35 * fraction)
	pass


## A damped spring lets two films flatten briefly before separating. Bound the
## compression when tools spawn together or the window suddenly becomes narrow.
func separate_bubbles(delta: float = MAX_STEP) -> void:
	var merging_a: Bubble
	var merging_b: Bubble
	for a in bubbles.size():
		var first := bubbles[a]
		if first.pop >= 0.0:
			continue
		for b in range(a + 1, bubbles.size()):
			var second := bubbles[b]
			if second.pop >= 0.0 or first.depth != second.depth:
				if not first.interfaces.is_empty():
					first.release_contact(second)
				continue
			var offset := second.position - first.position
			var reach := first.radius + second.radius
			var distance := offset.length()
			if distance >= reach:
				if not first.interfaces.is_empty():
					first.release_contact(second)
				# Piggyback on the contact pass. Apply the combined air velocities
				# next step, after every source has been sampled.
				var gap := distance - reach
				if gap < TRAIL_LENGTH * maxf(first.radius, second.radius):
					first.air_target += second.airflow_at(-offset, gap, first.radius)
					second.air_target += first.airflow_at(offset, gap, second.radius)
				continue
			var normal := offset / distance if distance > 0.0001 else Vector2.from_angle(first.noise_seed * TAU)
			if normal.y > 0.78:
				first.foot_blocked = true
			elif normal.y < -0.78:
				second.foot_blocked = true
			var depth := reach - distance
			var limit := minf(first.radius, second.radius) * MAX_COMPRESSION
			var excess := maxf(0.0, depth - limit)
			# The smaller bubble yields more, keeping the centre of volume fixed.
			var share := second.volume() / (first.volume() + second.volume())
			var relative := first.travel_velocity() - second.travel_velocity()
			var closing := relative.dot(normal)
			# Motion already advanced the centres. Only count time after the
			# first touch, then sample the damped spring at the midpoint.
			var dt := minf(delta, depth / closing) if closing > 0.0 else delta
			var half_step := 0.5 * dt
			var compression := minf(limit, depth - closing * half_step)
			var pressure := maxf(0.0, CONTACT_STIFFNESS * compression + CONTACT_DAMPING * closing)
			var impulse := pressure * dt / (1.0 + half_step * (CONTACT_DAMPING + CONTACT_STIFFNESS * half_step))
			var correction := excess + impulse * half_step
			first.position -= normal * correction * share
			second.position += normal * correction * (1.0 - share)
			# Tangential slip shears the two facing surfaces in opposite directions.
			# Their points of contact are opposite poles, so the spins have the same sign.
			var tangent := normal.cross(relative)
			var slip := tangent + first.spin * first.radius + second.spin * second.radius
			var shear := -slip * smoothstep(0.0, 0.3 * limit, compression) * (1.0 - exp(-9.0 * dt))
			var sliding := lerpf(absf(slip + 0.5 * shear), absf(tangent), 0.3)
			var mid_depth := maxf(0.0, compression - 0.25 * impulse * dt)
			var mid_speed := closing - 0.5 * impulse
			var ready_to_join := advance_contact(first, second, dt, mid_depth, mid_speed, sliding, relative.length_squared())
			if ready_to_join and merging_a == null:
				merging_a = first
				merging_b = second
			first.spin = clampf(first.spin + shear * share / first.radius, -MAX_SPIN, MAX_SPIN)
			second.spin = clampf(second.spin + shear * (1.0 - share) / second.radius, -MAX_SPIN, MAX_SPIN)
			first.velocity -= normal * impulse * share
			second.velocity += normal * impulse * (1.0 - share)
			if closing > 0.0:
				var impact := minf(1.9, impulse * 7.0)
				first.squeeze(normal, impact)
				second.squeeze(-normal, impact)
	if merging_a != null:
		# Retain the larger film and avoid removing elements mid-loop.
		if merging_a.radius >= merging_b.radius:
			merge_pair(merging_a, merging_b)
		else:
			merge_pair(merging_b, merging_a)
	pass


## The normal points toward the wall. Squeeze out the air before contact,
## then let the compressed film push back. Attenuate the pointer and wake
## separately so a fading gust cannot turn into a permanent rebound.
func cushion_wall(bubble: Bubble, normal: Vector2, gap: float, delta: float) -> void:
	var radius := bubble.radius
	var pressure := 1.0 - smoothstep(0.0, WALL_RANGE, gap)
	var near := 1.0 - smoothstep(-0.035, 0.09, gap)
	var travel := bubble.travel_velocity()
	var approach := travel.dot(normal)
	var depth := maxf(0.0, WALL_FILM - gap)
	var spring := 190.0 * radius * minf(depth, WALL_COMPRESSION) * delta
	if approach > 0.0:
		var drag := 1.0 - exp(-(3.7 * pressure + 10.5 * near) * delta)
		if depth >= WALL_COMPRESSION:
			drag = 1.0
		var drift := maxf(0.0, bubble.velocity.dot(normal))
		var wind := maxf(0.0, bubble.wake.dot(normal))
		var draft := maxf(0.0, bubble.draft.dot(normal))
		var fraction := approach * drag / (drift + wind + draft)
		bubble.velocity -= normal * (drift * fraction)
		bubble.wake -= normal * (wind * fraction)
		bubble.draft -= normal * (draft * fraction)
		# Steady lift against the ceiling should not keep exciting waves.
		if approach > 0.003:
			bubble.squeeze(normal, minf(1.9, (approach * drag + minf(spring, approach)) * 7.0))
	elif near > 0.0:
		# Air refilling the narrow gap damps release too, particularly when
		# an inflating or merging film expands into the wall.
		var retreat := minf(0.0, maxf(approach, bubble.velocity.dot(normal)))
		bubble.velocity -= normal * (retreat * (1.0 - exp(-15.0 * near * delta)))
	bubble.velocity -= normal * spring
	if depth > WALL_COMPRESSION:
		bubble.position -= normal * ((depth - WALL_COMPRESSION) * radius)
	# Weak tangential traction turns the film without pinning the centre.
	var tangent := Vector2(-normal.y, normal.x)
	var slip := travel.dot(tangent) + bubble.spin * radius
	var shear := slip * (1.0 - exp(-(0.65 * pressure + 3.8 * near) * delta))
	bubble.spin = clampf(bubble.spin - shear / radius, -MAX_SPIN, MAX_SPIN)
	bubble.velocity -= tangent * (shear * 0.055)
	pass


func keep_inside(bubble: Bubble, aspect: float, delta: float = MAX_STEP) -> void:
	var gaps := bubble.wall_gaps(aspect)
	if bubble.entering:
		# Leave the inlet open until the whole rising bubble is on screen.
		bubble.entering = gaps.w < WALL_FILM
		bubble.position.y = minf(bubble.position.y, 1.0 + bubble.target_radius * 0.6)
		bubble.velocity.y = minf(0.0, bubble.velocity.y)
	if gaps.z < WALL_RANGE:
		cushion_wall(bubble, Vector2.UP, gaps.z, delta)
	elif not bubble.entering and gaps.w < WALL_RANGE:
		cushion_wall(bubble, Vector2.DOWN, gaps.w, delta)
	if gaps.x + gaps.y <= 0.0:
		# An extremely narrow window cannot fit the bubble between both walls.
		bubble.position.x += (gaps.y - gaps.x) * 0.5 * bubble.radius
		bubble.velocity.x = 0.0
		bubble.wake.x = 0.0
		bubble.draft.x = 0.0
	elif minf(gaps.x, gaps.y) < WALL_RANGE:
		cushion_wall(bubble, Vector2.LEFT if gaps.x < gaps.y else Vector2.RIGHT, minf(gaps.x, gaps.y), delta)
	pass


## Build both sides from the same final positions, after collision and wall corrections.
## Each quad needs only its own neighbours, including all sides of a three-way junction.
func rebuild_contacts() -> bool:
	contact_counts.fill(0)
	var touching := false
	var aspect := current_aspect()
	for a in bubbles.size():
		var first := bubbles[a]
		if first.pop >= 0.0:
			continue
		var pos := first.position
		var gaps := first.wall_gaps(aspect)
		if gaps.x + gaps.y > 0.0 and minf(gaps.x, gaps.y) < WALL_RANGE:
			if gaps.x < gaps.y:
				add_wall(a, Vector2.LEFT, pos.x, gaps.x)
			else:
				add_wall(a, Vector2.RIGHT, aspect - pos.x, gaps.y)
			touching = true
		if gaps.z < WALL_RANGE:
			add_wall(a, Vector2.UP, pos.y, gaps.z)
			touching = true
		elif not first.entering and gaps.w < WALL_RANGE:
			add_wall(a, Vector2.DOWN, 1.0 - pos.y, gaps.w)
			touching = true
		for b in range(a + 1, bubbles.size()):
			var second := bubbles[b]
			if second.pop >= 0.0 or first.depth != second.depth:
				continue
			var offset := second.position - first.position
			var reach := first.radius + second.radius
			if offset.length_squared() >= reach * reach:
				continue
			var distance := offset.length()
			if distance <= 0.00001:
				continue
			var normal := offset / distance
			var layer := first.contact_with(second)
			var drained := 0.0 if layer == null else minf(1.0, (1.0 - layer.thickness()) / (1.0 - ContactFilm.CRITICAL))
			# Both sides meet at the same two ends of the common chord.
			var x := (distance * distance + first.radius ** 2 - second.radius ** 2) / (2.0 * distance)
			var half_chord := sqrt(maxf(0.00000001, first.radius ** 2 - x * x))
			var along := Vector2(-normal.y, normal.x) / half_chord
			add_contact(a, normal, distance, first.radius, second.radius, along, drained)
			add_contact(b, -normal, distance, second.radius, first.radius, along, drained)
			touching = true
	return touching


## Clip the compressed pole just inside the viewport. A wall has no shared
## liquid film, so only a soft grazing reflection follows its footprint.
func add_wall(index: int, normal: Vector2, distance: float, gap: float) -> void:
	var slot := index * CONTACT_LIMIT + contact_counts[index]
	var plane := distance / bubbles[index].radius - WALL_FILM
	contacts[slot] = Vector4(normal.x, normal.y, 0.0, -plane)
	seams[slot] = Vector4(0.0, 0.0, 0.0, 0.56 * smoothstep(-0.02, 0.065, WALL_FILM - gap))
	contact_counts[index] += 1
	pass


## Equalise (distance² - radius²) / radius on the shared film. In local units
## the boundary is n·q + curvature·|q|² + bias = 0. Equal radii give a plane.
func add_contact(index: int, normal: Vector2, distance: float, radius: float, other: float, along: Vector2, drained: float) -> void:
	var curvature := (other - radius) / (2.0 * distance)
	var bias := (other * curvature - distance * 0.5) / radius
	# Use the same distance scale on each side for symmetric antialiasing.
	var scale_factor := (radius + other) / (2.0 * other)
	var slot := index * CONTACT_LIMIT + contact_counts[index]
	contacts[slot] = Vector4(normal.x, normal.y, curvature, bias) * scale_factor
	var strength := smoothstep(0.0, 0.014 * minf(radius, other), radius + other - distance)
	seams[slot] = Vector4(along.x * radius, along.y * radius, drained * strength, strength)
	contact_counts[index] += 1
	pass


## Batch the visible film rectangles. The spray can travel beyond the films
## without expanding the expensive screen-reading region.
func apply_shader_state() -> void:
	if films == null:
		return
	var has_spray := false
	var has_film := false
	for index in bubbles.size():
		var bubble := bubbles[index]
		has_spray = has_spray or bubble.pop >= 0.0
		if not bubble.has_film():
			continue
		has_film = true
		var opening := bubble.rupture.progress(bubble.pop) if bubble.rupture != null else -1.0
		var join := bubble.fusion
		var limits := Vector2.ZERO
		var drain := bubble.drainage()
		var shed := bubble.shed
		var flow := bubble.return_flow
		if join != null:
			var t := join.blend_at(opening)
			if bubble.rupture != null:
				limits = join.axial_limits(t)
			drain = lerpf(join.original_drainage, drain, t)
			shed = lerpf(join.original_shed, shed, t)
			flow = join.original_flow.lerp(flow, t)
			transports[index * 2 + 1] = join.incoming_transport
			joins[index] = Vector4(join.separation.x, join.separation.y, join.fraction, t)
			pools[index] = Vector4(bubble.pool_tilt, lerpf(join.original_age, bubble.age, t), join.seed, join.drainage)
		else:
			joins[index] = Vector4(0.0, 0.0, 0.0, -1.0)
			pools[index] = Vector4(bubble.pool_tilt, bubble.age, 0.0, 0.0)
		if bubble.rupture != null:
			punctures[index] = Vector4(bubble.rupture.angle, bubble.rupture.projection.y, limits.x, limits.y)
		# Tools always replenish their rim and use the marker instead.
		var foot := maxf(0.0, drain - shed) if bubble.key.is_empty() else -1.0
		var incoming := join.incoming_axis if join != null else Vector2.RIGHT
		var strain := bubble.visible_strain(bubble_time)
		transports[index * 2] = Vector4(flow.x, flow.y, bubble.return_uv.x, bubble.return_uv.y)
		currents[index] = Vector4(bubble.film_axis.x, bubble.film_axis.y, incoming.x, incoming.y)
		states[index] = Vector4(bubble.noise_seed, drain, opening, bubble.error)
		motions[index] = Vector4(strain.x, strain.y, bubble.cap_angle(), foot)
		waves[index * 2] = bubble.wave_cos
		waves[index * 2 + 1] = bubble.wave_sin
	films.visible = has_film
	if has_film:
		if has_spray:
			film.set_shader_parameter("punctures", punctures)
		if rebuild_contacts():
			film.set_shader_parameter("contacts", contacts)
			film.set_shader_parameter("seams", seams)
		film.set_shader_parameter("clock", Vector2(flow_time, bubble_time))
		film.set_shader_parameter("states", states)
		film.set_shader_parameter("motions", motions)
		film.set_shader_parameter("waves", waves)
		film.set_shader_parameter("currents", currents)
		film.set_shader_parameter("transports", transports)
		film.set_shader_parameter("pools", pools)
		film.set_shader_parameter("joins", joins)
		films.queue_redraw()
	bead.visible = drip != null
	if drip != null:
		bead.position = drip.center * size.y
		bead.rotation = Vector2.DOWN.angle_to(drip.axis)
		bead_material.set_shader_parameter("neck", drip.neck)
		bead.queue_redraw()
	spray.visible = has_spray or drip != null
	if spray.visible:
		spray.queue_redraw()
	breeze.present(size, has_film)
	pass


## Stable back-to-front order without changing bubble identity or eviction order.
func draw_films() -> void:
	for layer in DEPTH_SCALE.size():
		for index in bubbles.size():
			var bubble := bubbles[index]
			if bubble.depth != layer or not bubble.has_film():
				continue
			var bounds := Vector2.ONE * FILM_EXTENT
			var join := joins[index]
			if join.w >= 0.0:
				bounds += Vector2(join.x, join.y).abs() * maxf(join.z, 1.0 - join.z) * (1.0 - join.w)
			var extent := bounds * bubble.radius * size.y
			var rect := Rect2(bubble.position * size.y - extent, extent * 2.0)
			# RGB addresses the film, contact count and depth. Alpha is free for fades.
			films.draw_rect(rect, Color8(index, contact_counts[index], layer))
	pass


func draw_bead() -> void:
	if drip == null:
		return
	var fade := drip.fade()
	var radius := drip.radius * size.y * (1.0 - 0.26 * fade)
	var tint := VisualColor.appearance_color(Color("99dcff"))
	var offset := Vector2(DROP_EXTENT, DROP_EXTENT + drip.neck.x)
	bead.draw_rect(Rect2(-offset * radius, (offset + Vector2.ONE * DROP_EXTENT) * radius), Color(tint, drip.opacity * (1.0 - fade)))
	pass


func draw_spray() -> void:
	var base := VisualColor.appearance_color(Color("99dcff"))
	var bounds := Rect2()
	var capture := not films.visible
	if capture and drip != null:
		var extent := Vector2.ONE * (DROP_EXTENT + drip.neck.x) * drip.radius * size.y
		bounds = Rect2(drip.center * size.y - extent, extent * 2.0)
	for bubble: Bubble in bubbles:
		var rupture := bubble.rupture
		if rupture == null:
			continue
		var radius := bubble.radius * size.y
		var tint := base.lerp(Colors.error, bubble.error)
		for index in rupture.sites.size():
			var site := rupture.sites[index]
			var elapsed := bubble.pop - site.z
			if elapsed <= 0.0 or rupture.absorbed & (1 << index):
				continue
			var offset := Vector2(site.x, site.y) + rupture.displacement(index, elapsed / POP_PER_SECOND)
			var center := bubble.position * size.y + offset * radius
			var profile := Rupture.drop_profile(site, elapsed, radius)
			var extent := Vector2.ONE * profile.x * DROP_EXTENT
			var alpha: float = profile.y * DEPTH_SCALE[bubble.depth]
			var rect := Rect2(center - extent, extent * 2.0)
			spray.draw_rect(rect, Color(tint, alpha))
			if capture:
				bounds = bounds.merge(rect) if bounds.has_area() else rect
	# A wet rim is always on a visible film, which already captured the screen.
	for contact: SprayContact in spray_contacts:
		if contact.age < 0.0 or contact.receiver.pop >= 0.0:
			continue
		var wet := contact.bead_at(bubble_time, size.y)
		var extent := Vector2.ONE * wet.z * DROP_EXTENT
		spray.draw_rect(Rect2(Vector2(wet.x, wet.y) - extent, extent * 2.0), Color(base, wet.w))
	# Films already captured the screen. During the spray-only tail, copy only
	# the occupied area plus the two-pixel margin for text protection.
	if capture and bounds.has_area():
		spray.rect = bounds.grow(4.0)
		spray.copy_mode = BackBufferCopy.COPY_MODE_RECT
	else:
		spray.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	pass


func update_theme_presentation() -> void:
	film.set_shader_parameter("error_color", Colors.error)
	film.set_shader_parameter("light_mode", not ThemeColor.is_dark_theme())
	pass
