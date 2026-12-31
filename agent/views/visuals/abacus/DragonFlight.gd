extends RefCounted

## A dragon braces in a high S, strikes with its head and forelegs, then
## unfurls into the chase. The second dragon answers a beat later. All
## stations use analytic delays so the tail follows even on a slow frame.
const DialMotion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const COIL: Array[Vector3] = [
	Vector3(-7.15, 1.82, 1.29), Vector3(-8.36, 1.37, 0.95),
	Vector3(-8.49, 0.18, 0.16), Vector3(-7.43, 0.24, -0.64),
	Vector3(-6.28, -0.23, -0.89), Vector3(-5.97, -1.35, -0.46),
	Vector3(-6.58, -1.91, 0.41), Vector3(-7.47, -2.54, 0.94),
	Vector3(-7.18, -3.52, 0.71), Vector3(-5.76, -4.06, -0.11),
	Vector3(-4.38, -3.62, -0.72), Vector3(-2.61, -3.38, -0.41),
	Vector3(-0.72, -3.96, -0.85), Vector3(0.74, -4.36, -0.61),
	Vector3(2.19, -3.61, 0.39)
]
const STRIKE: Array[Vector3] = [
	Vector3(-5.06, 1.53, 4.99), Vector3(-6.83, 2.03, 4.26),
	Vector3(-8.27, 1.86, 2.85), Vector3(-8.64, 0.41, 1.35),
	Vector3(-7.58, -0.79, 0.33), Vector3(-6.20, -1.02, -0.47),
	Vector3(-5.83, -2.09, -0.93), Vector3(-6.33, -3.13, -0.71),
	Vector3(-5.68, -4.21, 0.06), Vector3(-4.11, -4.04, 0.68),
	Vector3(-2.75, -3.42, 0.39), Vector3(-1.32, -3.42, -0.23),
	Vector3(0.59, -4.18, -0.69), Vector3(2.36, -3.97, -0.87),
	Vector3(3.61, -3.37, -0.37)
]

## In the answering gesture the two muzzles scoop upwards from a
## lower loop. The shoulders clear the tail in depth during the crossing.
const RETURN_STRIKE: Array[Vector3] = [
	Vector3(-5.02, -1.48, 4.95), Vector3(-6.89, -1.83, 4.23),
	Vector3(-8.26, -1.15, 3.09), Vector3(-8.48, 0.41, 1.86),
	Vector3(-7.28, 1.02, 0.51), Vector3(-5.89, 1.33, -0.66),
	Vector3(-5.66, 2.54, -1.23), Vector3(-6.79, 3.28, -0.94),
	Vector3(-6.38, 4.17, 0.05), Vector3(-4.87, 4.23, 0.46),
	Vector3(-3.51, 3.69, 0.26), Vector3(-2.11, 3.53, -0.16),
	Vector3(-0.51, 4.13, -0.80), Vector3(1.11, 4.23, -0.47),
	Vector3(2.78, 3.47, 0.24)
]

var hand: float
var polarity := 1.0
var departure := 1.0
var stance := 1.0
var inverting := false
var time := 0.0
var lead := 0.0
var arc := 0.0
var orbit_blend := 0.0
var orbit_phase := 0.0
var attack := 0.0
var brace := 0.0
var recoil := 0.0
var roar := 0.0
var rush := 0.0
var pounce := 0.0
var cue := 0.0
var shot_weight := 1.0
var dive := 0.0
var breach := 0.0
var tandem := 0.0
var facing := 0.0
var size := 1.0
var tilt := Basis.IDENTITY
var brow := Basis.IDENTITY
var strength := 0.0


func _init(side: float) -> void:
	hand = side
	pass


func direct(motion: DialMotion, pursuit: float, turn: float, end: float) -> void:
	var t := motion.contact
	var release := 1.0 - smoothstep(0.0, 0.52, end)
	strength = release if not motion.opening and motion.age < DialMotion.RELEASE else 0.0
	time = t
	cue = motion.cue
	shot_weight = motion.shot_weight
	tilt = Basis(Vector3.BACK, turn)
	brow = Basis(Vector3.BACK, turn * 0.13)
	polarity = motion.polarity
	departure = motion.departure
	inverting = departure != polarity
	# Change the resting S while all 15 stations are on the chase.
	stance = departure if time < 1.0 else polarity
	# Synchronize the travelling bend with the turn itself. A tool can
	# start on any frame of the resting swim, even during a tail reversal.
	orbit_phase = motion.age
	if not motion.opening:
		orbit_phase = t - DialMotion.READY + (5.4 if polarity > 0.0 else 15.5)
	lead = 0.0 if hand * polarity > 0.0 else 0.167
	var entering := smoothstep(0.128, 0.742, t)
	arc = strength * smoothstep(0.17, 0.66, t) * (1.0 - smoothstep(2.68, 3.52, t))
	orbit_blend = pursuit * lerpf(1.0, entering, strength)
	attack = smoothstep(-1.053 + lead, -0.523 + lead, t) * strength * (1.0 - entering)
	brace = smoothstep(-1.36 + lead, -0.98 + lead, t) * (1.0 - entering) * strength
	recoil = motion.recoil * strength
	roar = smoothstep(-0.83 + lead, -0.37 + lead, t) * (1.0 - smoothstep(0.13, 0.57, t)) * strength * shot_weight
	rush = smoothstep(-1.05 + lead, -0.748 + lead, t) * (1.0 - smoothstep(-0.681 + lead, -0.286 + lead, t)) * strength * shot_weight
	# The attacking skull turns through the lens before both jaws lock
	# onto the axle. The later dragon meets us as we pull back.
	pounce = lunge_at(0.0) * strength
	dive = pass_at(0.0)
	breach = breakthrough(0.0)
	tandem = emerge(0.0)
	facing = 1.0 - (1.0 - breach) * (1.0 - tandem)
	pass


## The inverted S has more distance to unwind. Start the sweep at the
## tail as the crest hits, keeping the skull still until the recoil.
func uncoil(d: float, pursuit: float) -> float:
	if not inverting or strength == 0.0 or time <= 0.0 or time >= 0.87:
		return orbit_blend
	var arc_delay := 0.125 * smoothstep(1.0, 8.0, d)
	var progress := smoothstep(0.128 - arc_delay, 0.742 + arc_delay, time)
	return pursuit * lerpf(1.0, progress, strength)


## As one dragon banks toward the lens, the other threads behind the brass.
## Delay the change of depth down the spine, including the second sweep.
func pass_at(distance: float) -> float:
	var age := time - 0.056 * distance
	var first := exp(-pow((age - 0.95) * 3.43, 2.0))
	var second := exp(-pow((age - 2.43) * 3.09, 2.0))
	return hand * polarity * (first - second) * arc * shot_weight


## Each face comes out of the suspended glass before turning into the
## close pass. The extra depth travels back along the neck and shoulders.
func breakthrough(distance: float) -> float:
	var age := cue - 0.038 * distance
	var start := 0.478 if lead == 0.0 else 1.957
	var hit := 0.788 if lead == 0.0 else 2.278
	var rise := DialMotion.ease_arc((age - start) / (hit - start))
	var leave := DialMotion.ease_arc((age - hit - 0.033) / 0.204)
	return rise * (1.0 - leave) * strength * shot_weight * exp(-0.39 * distance)


## Both heads punch through the same aperture before one peels off.
## The answering dragon banks back into the ring, leaving a clear path
## for the leader. The delayed shoulders carry the weight of the dive.
func emerge(distance: float) -> float:
	var age := cue - distance * 0.034 - lead * 0.143
	if age <= 0.158 or age >= 0.804:
		return 0.0
	var rise := DialMotion.ease_arc((age - 0.158) / 0.269)
	var leave := DialMotion.ease_arc((age - 0.461) / (0.343 if lead == 0.0 else 0.238))
	return rise * (1.0 - leave) * strength * shot_weight * exp(-0.314 * distance)


func breach_point(point: Vector3, distance: float) -> Vector3:
	var thrust_out := emerge(distance)
	var tight := 1.0 - 0.356 * thrust_out
	var depth := lerpf(point.z, 5.195 + 0.159 * hand * polarity, thrust_out)
	# Hand the momentum to the orbital pass without pulling the first
	# skull backward between the twin entry and its close-up.
	if lead == 0.0:
		var t := cue - 0.034 * distance
		var lift := smoothstep(0.493, 0.648, t) * (1.0 - smoothstep(0.648, 0.784, t))
		depth += 1.63 * lift * strength * shot_weight * exp(-0.39 * distance)
	return Vector3(point.x * tight, point.y * tight, depth)


func through_glass(nose: Vector3) -> Vector3:
	var tilt_down := -0.243 + 0.069 * hand
	var across := 0.096 * polarity + 0.127 * sin(6.2 * cue + hand)
	var bearing := Vector3(across, tilt_down, 1.0)
	var twin := Vector3(0.131 * hand - 0.076 * polarity, -0.19 - 0.102 * polarity * hand, 1.0)
	var direction := brow * bearing.lerp(twin, tandem).normalized()
	return nose.slerp(direction, 0.91 * facing).normalized()


func lunge_at(d: float) -> float:
	var age := cue - d * 0.043
	# Turn the second jaw through the picture after the lens opens
	# out. Both sets of brows pass through level on the same beat.
	var rise := smoothstep(-1.13 + lead * 2.24, -0.814 + lead * 2.05, age)
	var fall := smoothstep(-0.486 + lead * 0.589, -0.246 + lead * 0.45, age)
	return rise * shot_weight * (1.0 - fall)


func kick_at(d: float) -> float:
	var age := time - 0.043 * d
	return smoothstep(0.013, 0.196 + lead * 0.24, age) * (1.0 - smoothstep(0.195, 0.61, age))


## Follow the pressure from shoulder to ribcage after each swipe.
## Distance here is measured on the resampled spine, in rod pitches.
func brush_at(d: float) -> float:
	if strength == 0.0 or cue > 0.38:
		return 0.0
	var phase := cue + 0.872 - 0.069 * d - 1.814 * lead
	var pulse := smoothstep(-0.185, 0.059, phase) * (1.0 - smoothstep(0.06, 0.331, phase))
	return pulse * strength * shot_weight * smoothstep(0.45, 2.29, d) * (1.0 - smoothstep(4.71, 7.62, d))


## The skull comes forward first, the neck follows and the tail cracks
## sideways. Z controls both occlusion and the perspective of each scale.
func thrust(index: int, resting: Vector3) -> Vector3:
	var d := float(index)
	var pulse := time - 0.039 * d
	var wind := smoothstep(-1.36 + lead, -0.98 + lead, pulse + 0.017 * d)
	var push := time - 0.0095 * d if inverting else pulse
	var lunge := smoothstep(-1.053 + lead, -0.523 + lead, push)
	var strike := smoothstep(-0.24, -0.018, pulse)
	var answer := kick_at(d)
	var head := exp(-0.348 * d)
	var tail := smoothstep(4.0, 11.0, d)
	var wave := sin(6.28 * time - d * 1.18 + hand)
	var goal := RETURN_STRIKE[index] if inverting else STRIKE[index]
	var point := COIL[index].lerp(goal, lunge)
	point.x += head * (0.54 * strike - 1.87 * answer - 0.135 * (1.0 - lunge))
	point.y += departure * polarity * head * ((0.66 + 0.083 * hand) * sin(PI * lunge) - 0.46 * strike + 1.08 * answer)
	point.z += head * (0.31 * strike - 2.71 * answer - 0.38 * lunge)
	# The acceleration travels back through the shoulders. The chest
	# gains depth a fraction later, instead of scaling up the entire coil.
	var leap := lunge_at(d)
	point.x += 0.74 * head * leap
	point.y -= 0.59 * departure * polarity * head * leap
	point.y += head * leap * hand * departure * (0.43 + 1.21 * smoothstep(-0.77, -0.492, time) * float(hand * polarity < 0.0))
	point.z += (2.24 * leap + 0.37 * strike * (1.0 - answer)) * exp(-0.57 * d)
	point.x += 0.34 * wave * smoothstep(1.0, 5.4, d)
	point.y += (0.13 + 0.43 * tail) * cos(pulse * 7.42 - 0.83 * d + hand)
	# The shoulder rolls through after the palm. Its lift runs down the
	# spine as the head turns away, peeling scales past the edge of frame.
	var shoulder := cue + 0.84 - 0.107 * d - 1.82 * lead
	var brush := smoothstep(-0.216, 0.052, shoulder) * (1.0 - smoothstep(0.061, 0.39, shoulder))
	brush *= shot_weight * smoothstep(0.0, 0.94, d) * (1.0 - smoothstep(3.0, 6.0, d))
	point.z += 1.43 * brush
	point.y -= 0.636 * brush * departure * polarity
	point.z += 0.45 * sin(pulse * 6.77 - 1.17 * d) * (1.0 - head)
	if inverting:
		# The last loop passes behind the chest as the tail sweeps from
		# floor to crown. Keep enough depth at the inflection to avoid
		# folding the spine back on itself as it crosses the horizon.
		var roll := sin(PI * lunge)
		point.z -= roll * (1.59 * smoothstep(4.96, 6.2, d) - 1.36 * smoothstep(6.0, 10.2, d))
		point.x -= roll * 0.39 * smoothstep(3.0, 7.8, d)
	point *= size
	point.x *= hand
	point.y *= hand * departure
	return resting.lerp(tilt * point, wind * strength * (1.0 - smoothstep(0.74, 1.26, time)))


func heading_to_axle(resting: Vector3) -> Vector3:
	var rear := Vector3(0.85 * hand, 0.31 * hand * departure, 0.54).normalized()
	var look := 0.316 * hand + polarity * (-0.319 + 0.59 * recoil + 0.15 * rush)
	var muzzle := Vector3(hand * cos(look), hand * sin(look), 0.17 + 0.18 * rush + 0.14 * recoil).normalized()
	var target := rear.slerp(muzzle, smoothstep(-1.053 + lead, -0.523 + lead, time))
	return resting.slerp(tilt * target, brace).normalized()


func confront(heading_axis: Vector3) -> Vector3:
	var yaw := 0.046 + 0.083 * sin((time + 0.744 - lead * 1.88) * 9.24)
	var stare := brow * Vector3(yaw * hand, -0.356, 1.0).normalized()
	return heading_axis.slerp(stare, pounce).normalized()


## A moving bend changes radius and depth independently. Keep the lead
## angle continuous through the transition between portrait and landscape.
func orbit_angle(angle: float, d: float) -> float:
	var t := time - 0.042 * d
	var overtaking := 0.226 * hand * sin(t * 3.05 - 1.0)
	return angle + polarity * (-0.257 * d + arc * (overtaking + 0.047 * sin(4.45 * t - 0.78 * d)))


func on_orbit(index: int, angle: float, phase: float, orbit: Vector2, reach: float, zoom: float) -> Vector3:
	var d := float(index)
	var a := orbit_angle(angle, d)
	var outward := Vector2(-cos(a), sin(a))
	var wave := sin(phase * 2.53 - d * 1.14)
	var flex := smoothstep(0.0, 4.0, d)
	var inset := 0.11 * (1.0 - flex) + (0.18 + 0.29 * flex) * wave
	var bank := pass_at(d)
	var swell := arc * sin(phase * 4.43 - d * 1.17 + hand) * (0.19 + 0.22 * flex)
	# When the skull clears the rim there is still a full wave of
	# flexion travelling down the back. Give the far dragon room to
	# lift its muzzle outside the brass before the two trade places.
	var bend := sin(1.38 * d - 4.66 * time + 0.86 * hand - 0.63)
	var serpentine := smoothstep(0.45, 3.3, d) * arc * (1.0 - 0.39 * smoothstep(5.75, 9.75, d))
	var ridge := (0.59 + 0.46 * absf(bank)) * bend - 0.19
	var lift := 0.12 * smoothstep(0.1, 0.93, -bank)
	var offset := lerpf(inset + swell, ridge, serpentine) - 1.04 * maxf(0.0, bank)
	offset += lift - 0.58 * serpentine * maxf(0.0, -bank) - 0.205 * arc
	var radius := orbit + Vector2.ONE * offset
	var where := outward * radius * hand * reach
	var depth := 0.96 * sin(a - 1.13) * hand + 0.41 * cos(d * 1.36 - phase * 2.67)
	# The shoulder follows the head into the lens. Attenuate the
	# extra depth down the spine so the far tail stays behind the dial.
	var lift_off := 1.23 * pow(maxf(0.0, bank), 2.0) * exp(-0.22 * d)
	depth = depth * zoom + 2.91 * bank + 0.49 * serpentine * cos(1.13 * d - time * 4.39)
	var near := maxf(0.0, bank)
	var crest := near * near * smoothstep(0.0, 1.9, d)
	depth += 1.931 * crest
	depth += 1.074 * breakthrough(d)
	return Vector3(where.x, where.y, depth + lift_off)


func heading(angle: float, focus: float, orbit: Vector2) -> Vector3:
	var a := orbit_angle(angle, 0.0)
	var tangent := Vector2(orbit.x * sin(a), orbit.y * cos(a)).normalized() * polarity
	var inward := Vector2(cos(a), -sin(a))
	var turn := 0.24 + 0.19 * focus + 0.24 * arc * cos(time * 5.6 + hand)
	var direction := (tangent + inward * (turn - 0.42 * maxf(0.0, dive))) * hand
	var glance := pow(maxf(0.0, dive), 2.1) * (0.84 + 0.22 * hand)
	var z := 0.28 + arc * 0.37 * sin(5.45 * time - 2.1 * hand) + glance
	return Vector3(direction.x, direction.y, z).normalized()
