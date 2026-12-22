extends "Detail.gd"

## Distant geese use only three brush marks. The cranes have separate coverts,
## primaries, a trailing pair of legs and a red crown. Their wing beats keep
## real time even if the viewer has sped up the painting.
const RUSHES := 32
const BELL := Vector2(0.661, 0.427)
const CANOPY := [Vector2(0.227, 0.51), Vector2(0.816, 0.378), Vector2(0.319, 0.726), Vector2(0.89, 0.543)]
const HERONS := [
	Vector2(1.08, 0.68), Vector2(0.918, 0.559), Vector2(0.747, 0.445), Vector2(0.618, 0.359),
	Vector2(0.452, 0.384), Vector2(0.302, 0.296), Vector2(0.136, 0.139), Vector2(-0.08, 0.114),
]


func _init() -> void:
	scenes.assign([InkPage.REEDS, InkPage.TEMPLE, InkPage.ISLE])
	pass


func _draw() -> void:
	var t := page.time_of_day()
	match page.season:
		InkPage.REEDS:
			wild_geese(t)
		InkPage.TEMPLE:
			belfry(t)
		InkPage.ISLE:
			if page.vision == InkPage.Vision.NONE:
				sacred_flight(t)
	pass


func wings_at(center: Vector2, radius: float, phase: float, roll: float, direction: float, alpha: float) -> void:
	var ice := night and center.y < extent.y * 0.37
	var tint := Color("e7e7d9" if ice else "10171a", alpha)
	var span := radius * (0.843 + 0.157 * sin(phase + 1.2))
	var right := Vector2.from_angle(roll) * span * direction
	var up := right.orthogonal() * direction
	var lift := sin(phase) * 0.784
	var elbow := 0.34 + 0.42 * sin(phase + 0.68)
	var left_hand := center - right * 0.82 + up * (lift + 0.16)
	var right_hand := center + right + up * (lift + 0.26)
	var width := maxf(0.79, radius * 0.253)
	stroke(center, center - right * 0.31 + up * elbow, left_hand, width, tint, 0.93)
	stroke(center, center + right * 0.46 + up * elbow, right_hand, width * 0.87, tint, 0.93)
	stroke(center + right * 0.37 + up * 0.065, center + right * 0.07 - up * 0.13, center - right * 0.25 - up * 0.167, width * 1.35, tint)
	pass


## Geese leave the water in three families. A shallow hop, the paddling
## marks below it, then long arcs transform into two uneven chevrons.
func wild_geese(t: float) -> void:
	for i in range(RUSHES):
		var group := floori(i / 11.0)
		var rank := i % 11
		var side := -1.0 if rank % 2 else 1.0
		var depth := fposmod(i * 0.61803399 + 0.172, 1.0)
		var when := 4.19 + group * 2.38 + 0.236 * rank + depth * 0.33
		var age := t - when
		var launch := Vector2(0.216 + depth * 0.24, 0.792 + 0.018 * group + 0.033 * sin(i * 8.42))
		var a := clampf(age / 19.7, 0.0, 1.0)
		var swim := launch + Vector2(0.021 * minf(age, 1.0), 0.0)
		if age < 0.0:
			if rank < 5:
				var root := extent * swim
				var hue := Color("131718", 0.68)
				draw_dab(root, Vector2(5.62, 2.14) * unit, hue)
				stroke(root, root + Vector2(4, -6) * unit, root + Vector2(7, -4) * unit, 1.94 * unit, hue)
				mark(root + Vector2(0, 3) * unit, 8.47 * unit, Color(hue, 0.33))
			continue
		if a >= 1.0:
			continue
		ripples(extent * launch, 21.0 * unit, age / 1.47, 0.55)
		var formation := Vector2(0.33 + 0.903 * a - 0.012 * rank, 0.53 - 0.427 * a + 0.061 * group + side * rank * 0.013)
		formation.y += 0.045 * sin(6.4 * a + group * 0.79)
		var rise := smoothstep(0.0, 0.313 + 0.061 * depth, a)
		var v := a * 13.1
		var uv := swim.lerp(formation, rise)
		uv += Vector2(0.056 * v, -0.092 * v - 0.011 * absf(sin(v * 4.2))) * (1.0 - rise)
		var glide := smoothstep(0.69, 0.98, sin(1.78 * time + i * 0.67)) * rise
		var phase := time * (6.7 + 1.53 * depth) + i * 4.35
		var lift := asin(clampf(sin(phase) * (1.0 - glide), -1.0, 1.0))
		var roll := -0.31 * (1.0 - rise) + 0.12 * sin(phase * 0.117) + side * 0.07
		var radius := unit * (12.21 + 3.32 * depth) * (1.0 - 0.67 * a)
		var power := (0.68 + depth * 0.3) * (1.0 - smoothstep(0.61, 1.0, a))
		uv.y -= 0.0027 * sin(phase)
		wings_at(uv * extent, radius, lift, roll, 1.0, power)
		if age < 3.16:
			wings_at(Vector2(uv.x, 2.0 * launch.y - uv.y + 0.009) * extent, radius * 0.79, -lift, -roll, 1.0, 0.29 * (1.0 - age / 3.16))
	pass


## Two birds leave the belfry first. A second flock wakes in the pines far
## below. The final laggard crosses the empty air after the canopy has settled.
static func flight_delay(index: int) -> float:
	if index < 3:
		return 7.1 + 0.203 * index
	if index == 16:
		return 16.35
	return 8.47 + 0.182 * (index - 3) + fposmod(index * 0.618, 1.0) * 0.84


func belfry(t: float) -> void:
	for i in range(17):
		var age := t - flight_delay(i)
		var depth := fposmod(i * 0.414 + 0.11, 1.0)
		var u := age / (10.7 + 4.5 * depth)
		if u < 0.0 or u > 1.0:
			continue
		var tree: Vector2 = CANOPY[i % CANOPY.size()] if i >= 3 and i < 16 else BELL
		var start := page.shore_point(tree)
		var finish := Vector2(-0.043, 0.173 + 0.089 * depth)
		var turn := start + Vector2(-0.071 - 0.073 * depth, -0.41 - 0.141 * sin(i * 7.58))
		var uv := start.bezier_interpolate(turn, Vector2(0.41, 0.44 - 0.23 * depth), finish, u)
		var beat := time * (8.36 + depth * 2.9) + i * 1.38
		uv.y += sin(beat * 0.13) * 0.009 + sin(beat) * 0.0017
		var roll := 0.18 * sin(beat * 0.13) + 0.33 * (1.0 - smoothstep(0.07, 0.44, u))
		var alpha := smoothstep(0.0, 0.38, age) * (1.0 - smoothstep(0.52, 0.93, u))
		wings_at(uv * extent, (6.84 + depth * 3.3) * unit * (1.0 - 0.5 * u), beat, roll, -1.0, 0.935 * alpha)
	for i in range(21):
		var age := t - 7.92 - i * 0.106
		if age < 0.0 or age > 4.0:
			continue
		var anchor: Vector2 = CANOPY[i % CANOPY.size()]
		var uv := page.shore_point(anchor) + Vector2(0.033 * sin(i * 3.85) - age * 0.016 + 0.011 * sin(age * 4.37 + i), age * 0.036)
		mark(uv * extent, 3.5 * unit, Color("c66b2c", 0.86 * (1.0 - age / 4.0)), 0.9 * sin(time * 3.9 + i))
	pass


func sacred_flight(t: float) -> void:
	for i in range(5):
		var u := (t - 1.1 - i * 1.17) / 26.0
		if u < 0.0 or u > 1.0:
			continue
		var uv := follow_path(HERONS, u)
		uv.y += 0.033 * sin(4.2 * u + 2.2 * i) + i * 0.012
		var layer := 0.407 + 0.111 * sin(uv.x * 6.4 + page.clock * 0.19) - page.occlusion * 0.114
		var opacity := 1.0 - smoothstep(layer - 0.033, layer + 0.153, uv.y + 0.051 * i - 0.144)
		if opacity < 0.01:
			continue
		var size := unit * (0.53 + 0.71 * sin(u * PI)) * (1.0 - i * 0.104)
		var lift := time * (2.63 + 0.058 * i) - i * 1.45
		var angle := 0.133 * sin(u * 14.0) - 0.101 * cos(lift * 0.29)
		crane(uv * extent, size, lift, angle, opacity * 0.98)
	draw_set_transform(Vector2.ZERO)
	pass


func crane(at: Vector2, size: float, phase: float, roll: float, opacity: float) -> void:
	draw_set_transform(at, roll, Vector2.ONE * size)
	var white := Color("fffceb", opacity)
	var tip := Color("181e27", opacity)
	var shadow := Color("76868c", opacity * 0.87)
	for side: float in [1.0, -1.0]:
		if side < 0.0:
			for leg: float in [-1.0, 1.0]:
				stroke(Vector2(3, 0), Vector2(17, leg * 0.82), Vector2(31, 2.14 + leg * 1.28), 1.76, tip)
			stroke(Vector2(8, 1), Vector2(-3, 0), Vector2(-20, -0.61), 9.19, shadow)
			stroke(Vector2(8, 0), Vector2(-3, -1), Vector2(-20, -1.61), 8.86, white)
			stroke(Vector2(-5, 0), Vector2(-16, -4.6), Vector2(-26, -3.8), 3.13, tip)
			draw_dot(Vector2(-23.4, -3.58), 2.41, tip)
			draw_dab(Vector2(-23.9, -5.3), Vector2(2.1, 1.44), Color("c82b1a", opacity))
			stroke(Vector2(-24, -3.55), Vector2(-28, -4), Vector2(-33, -4.9), 1.62, tip)
		var root := Vector2(-2.55, 0)
		var wrist := Vector2(-4.8 + 8.1 * side, -7.0 - 12.6 * sin(phase + 0.49))
		var end := Vector2(7.0 + 15.3 * side, -5.9 - 27.8 * sin(phase))
		var wing := shadow if side > 0.0 else white
		stroke(root, wrist, end, 11.1, shadow, 0.99)
		stroke(root, wrist - Vector2(1.1, 1.9), end, 9.8, wing, 0.98)
		for j in range(5):
			var feather := end + Vector2(j * 2.57, 0.81 * j)
			stroke(root.lerp(wrist, 0.77) + Vector2(j * 1.27, -0.53), wrist + Vector2(j * 1.51, 0.7), feather, 4.57, wing)
			stroke(wrist.lerp(feather, 0.51 - 0.067 * j), feather.lerp(wrist, 0.13), feather + Vector2(1, -0.8), 2.64, tip)
	pass
