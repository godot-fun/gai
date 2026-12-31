extends RefCounted

## A dragon braces in a high S, strikes with its head and forelegs, then
## unfurls into the chase. The second dragon answers a beat later. All
## stations use analytic delays so the tail follows even on a slow frame.
const DialMotion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const COIL: Array[Vector3] = [
	Vector3(-7.38, 1.82, 1.47), Vector3(-8.36, 1.37, 0.95),
	Vector3(-8.49, 0.18, 0.16), Vector3(-7.26, -0.41, -0.78),
	Vector3(-6.29, 0.29, -1.37), Vector3(-5.71, -0.87, -0.79),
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
	Vector3(-5.62, -1.96, -0.93), Vector3(-6.49, -3.13, -0.71),
	Vector3(-5.68, -4.21, 0.06), Vector3(-4.11, -4.04, 0.68),
	Vector3(-2.75, -3.42, 0.39), Vector3(-1.32, -3.42, -0.23),
	Vector3(0.59, -4.18, -0.69), Vector3(2.36, -3.97, -0.87),
	Vector3(3.61, -3.37, -0.37)
]

var hand: float
var time := 0.0
var lead := 0.0
var arc := 0.0
var orbit_blend := 0.0
var attack := 0.0
var brace := 0.0
var recoil := 0.0
var roar := 0.0
var rush := 0.0
var dive := 0.0
var near_side := 1.0
var size := 1.0
var tilt := Basis.IDENTITY
var flying := false


func _init(side: float) -> void:
	hand = side
	pass


func direct(motion: DialMotion, pursuit: float, turn: float, end: float) -> void:
	var t := motion.contact
	var release := 1.0 - smoothstep(0.0, 0.52, end)
	flying = not motion.opening and motion.age < motion.RELEASE and release > 0.0
	time = t
	tilt = Basis(Vector3.BACK, turn)
	lead = 0.0 if hand > 0.0 else 0.167
	var entering := smoothstep(0.128, 0.742, t)
	var strength := release if flying else 0.0
	arc = strength * smoothstep(0.17, 0.66, t) * (1.0 - smoothstep(2.68, 3.52, t))
	orbit_blend = pursuit * lerpf(1.0, entering, strength)
	attack = smoothstep(-1.053 + lead, -0.523 + lead, t) * strength * (1.0 - entering)
	brace = smoothstep(-1.36 + lead, -0.98 + lead, t) * (1.0 - entering) * strength
	recoil = motion.recoil * strength
	roar = smoothstep(-0.83 + lead, -0.37 + lead, t) * (1.0 - smoothstep(0.13, 0.57, t)) * strength
	rush = smoothstep(-1.05 + lead, -0.748 + lead, t) * (1.0 - smoothstep(-0.681 + lead, -0.286 + lead, t)) * strength
	dive = pass_at(0.0)
	near_side = 1.0 - 0.96 * smoothstep(0.08, 0.72, -dive)
	pass


## As one dragon banks toward the lens, the other threads behind the brass.
## Delay the change of depth down the spine, including the second sweep.
func pass_at(distance: float) -> float:
	var age := time - 0.056 * distance
	var first := exp(-pow((age - 0.95) * 3.43, 2.0))
	var second := exp(-pow((age - 2.43) * 3.09, 2.0))
	return hand * (first - second) * arc


func kick_at(d: float) -> float:
	var age := time - 0.043 * d
	return smoothstep(0.013, 0.196 + lead * 0.24, age) * (1.0 - smoothstep(0.195, 0.61, age))


## The skull comes forward first, the neck follows and the tail cracks
## sideways. Z controls both occlusion and the perspective of each scale.
func thrust(index: int, resting: Vector3) -> Vector3:
	var d := float(index)
	var pulse := time - 0.039 * d
	var wind := smoothstep(-1.36 + lead, -0.98 + lead, pulse)
	var lunge := smoothstep(-1.053 + lead, -0.523 + lead, pulse)
	var strike := smoothstep(-0.24, -0.018, pulse)
	var answer := kick_at(d)
	var head := exp(-0.348 * d)
	var tail := smoothstep(4.0, 11.0, d)
	var wave := sin(6.28 * time - d * 1.18 + hand)
	var point := COIL[index].lerp(STRIKE[index], lunge)
	point.x += head * (0.54 * strike - 1.87 * answer - 0.37 * (1.0 - lunge))
	point.y += head * ((0.66 + 0.083 * hand) * sin(PI * lunge) - 0.46 * strike + 1.08 * answer)
	point.z += head * (0.31 * strike - 2.71 * answer - 0.38 * lunge)
	point.x += 0.45 * wave * smoothstep(1.0, 5.4, d)
	point.y += (0.13 + 0.54 * tail) * cos(pulse * 7.42 - 0.83 * d + hand)
	point.z += 0.45 * sin(pulse * 6.77 - 1.17 * d) * (1.0 - head)
	point *= size
	point.x *= hand
	point.y *= hand
	return resting.lerp(tilt * point, wind * (1.0 - smoothstep(0.74, 1.26, time)))


func aim(resting: Vector3) -> Vector3:
	var rear := Vector3(0.85 * hand, 0.31 * hand, 0.54).normalized()
	var look := -0.319 + 0.316 * hand + 0.59 * recoil + 0.15 * rush
	var muzzle := Vector3(hand * cos(look), hand * sin(look), 0.17 + 0.18 * rush + 0.14 * recoil).normalized()
	var target := rear.slerp(muzzle, smoothstep(-1.053 + lead, -0.523 + lead, time))
	return resting.slerp(tilt * target, brace).normalized()

## A moving bend changes radius and depth independently. Keep the lead
## angle continuous through the transition between portrait and landscape.
func orbit_angle(angle: float, d: float) -> float:
	var t := time - 0.069 * d
	var overtaking := 0.161 * hand * sin(t * 3.05 - 1.0)
	return angle - 0.257 * d + arc * (overtaking + 0.078 * sin(4.45 * t - 0.84 * d))


func on_orbit(index: int, angle: float, phase: float, orbit: Vector2, reach: float, zoom: float) -> Vector3:
	var d := float(index)
	var a := orbit_angle(angle, d)
	var outward := Vector2(-cos(a), sin(a))
	var wave := sin(phase * 2.53 - d * 1.14)
	var flex := smoothstep(0.0, 4.0, d)
	var inset := 0.11 * (1.0 - flex) + (0.18 + 0.29 * flex) * wave
	var bank := pass_at(d)
	var swell := arc * sin(phase * 4.43 - d * 1.17 + hand) * (0.19 + 0.22 * flex)
	var radius := orbit + Vector2.ONE * (inset + swell - absf(bank) * 1.04)
	var where := outward * radius * hand * reach
	var depth := 0.96 * sin(a - 1.13) * hand + 0.41 * cos(d * 1.36 - phase * 2.67)
	return Vector3(where.x, where.y, depth * zoom + 3.32 * bank)


func heading(angle: float, focus: float, orbit: Vector2) -> Vector3:
	var a := orbit_angle(angle, 0.0)
	var tangent := Vector2(orbit.x * sin(a), orbit.y * cos(a)).normalized()
	var inward := Vector2(cos(a), -sin(a))
	var direction := (tangent + inward * (0.24 + 0.19 * focus + 0.41 * arc * cos(time * 5.6 + hand))) * hand
	return Vector3(direction.x, direction.y, 0.28 + arc * 0.37 * sin(5.45 * time - 2.1 * hand)).normalized()
