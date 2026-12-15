extends "TreeMesh.gd"

## Three overlapping ink washes on the far side of the pond. One pair of
## vertices per column carries the height and the incident light of that crag.
## Heights are measured up from the same shoreline as the tree and reflection.

enum Mark { ROCK, INK, ROOF, GILT, WINDOW, FALL, MIST, LANTERN, CRANE }
const STRIDE := 2
const HALF_WIDTH := 800
const COLUMNS := 2 * HALF_WIDTH / STRIDE + 1

var rng := RandomNumberGenerator.new()
var ranges: Array[PackedFloat32Array] = []


func build() -> void:
	rng.seed = 0x56414C4C4559
	ridge([
		Vector2(-800, 280), Vector2(-740, 306), Vector2(-698, 343), Vector2(-674, 266),
		Vector2(-623, 229), Vector2(-579, 186), Vector2(-541, 247), Vector2(-510, 259),
		Vector2(-470, 142), Vector2(-390, 177), Vector2(-330, 118), Vector2(-255, 155),
		Vector2(-144, 106), Vector2(-73, 145), Vector2(30, 83), Vector2(163, 128),
		Vector2(244, 163), Vector2(311, 122), Vector2(386, 205), Vector2(467, 236),
		Vector2(536, 136), Vector2(597, 250), Vector2(645, 226), Vector2(690, 363),
		Vector2(730, 318), Vector2(800, 279),
	], 0.0, 26.0)
	stand([-718, -690, -538, -468, -442, -210, 204, 378, 582, 610, 724], 0.0, 14.0)
	ridge([
		Vector2(-800, 230), Vector2(-726, 197), Vector2(-665, 171), Vector2(-627, 221),
		Vector2(-589, 135), Vector2(-553, 143), Vector2(-471, 79), Vector2(-414, 132),
		Vector2(-383, 151), Vector2(-359, 129), Vector2(-322, 64), Vector2(-226, 92),
		Vector2(-150, 53), Vector2(-50, 89), Vector2(32, 38), Vector2(135, 80),
		Vector2(205, 97), Vector2(314, 53), Vector2(355, 114), Vector2(423, 74),
		Vector2(496, 147), Vector2(558, 104), Vector2(639, 234), Vector2(668, 217),
		Vector2(698, 268), Vector2(736, 205), Vector2(800, 198),
	], 0.52, 18.0)
	stand([-726, -627, -620, -550, -410, -400, -354, -318, 168, 196, 318, 440, 479, 496, 694, 708], 0.52, 19.0)
	ridge([
		Vector2(-800, 176), Vector2(-751, 141), Vector2(-715, 82), Vector2(-669, 93),
		Vector2(-637, 82), Vector2(-607, 34), Vector2(-558, 37), Vector2(-519, 13),
		Vector2(-492, 31), Vector2(-401, 0), Vector2(-325, 5), Vector2(-244, -16),
		Vector2(93, -14), Vector2(203, 10), Vector2(298, -7), Vector2(368, 13),
		Vector2(413, 8), Vector2(486, 50), Vector2(531, 41), Vector2(610, 89),
		Vector2(622, 151), Vector2(663, 158), Vector2(691, 133), Vector2(727, 179),
		Vector2(800, 208),
	], 1.0, 12.0)
	stand([-750, -718, -704, -620, -594, -564, -558, -504, 438, 518, 568, 614, 668, 682, 724], 1.0, 34.0)
	waterfall(summit(646))
	pavilion(summit(-668))
	for i in range(3):
		crane(i)
	pass


func ridge(knots: Array[Vector2], depth: float, roughness: float) -> void:
	var heights := PackedFloat32Array()
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi_range(1, 5000)
	noise.frequency = 0.034
	noise.fractal_octaves = 4
	var span := 0
	for i in range(COLUMNS):
		var x := float(i * STRIDE - HALF_WIDTH)
		while x > knots[span + 1].x:
			span += 1
		var t := inverse_lerp(knots[span].x, knots[span + 1].x, x)
		var h := lerpf(knots[span].y, knots[span + 1].y, lerpf(t, smoothstep(0.0, 1.0, t), 0.40))
		var fissure := noise.get_noise_1d(x) - 0.11 * rng.randf()
		heights.append(maxf(0.0, h + roughness * fissure * smoothstep(0.0, 73.0, h)))
	ranges.append(heights)
	for i in range(COLUMNS):
		var x := float(i * STRIDE - HALF_WIDTH)
		var h := heights[i]
		var slope := (heights[maxi(0, i - 3)] - heights[mini(i + 3, COLUMNS - 1)]) / (6.0 * STRIDE)
		var key := (heights[maxi(0, i - 14)] - heights[mini(i + 14, COLUMNS - 1)]) / (28.0 * STRIDE)
		var data := Vector4(h, slope, key, depth)
		var color := Color(float(Mark.ROCK) / 255.0, depth, 0.0, 1.0)
		if i < COLUMNS - 1:
			quad(points.size())
		push(Vector2(x, -h - 1.5), Vector2(x, -1.5), color, data)
		push(Vector2(x, 0.0), Vector2(x, h), color, data)
	pass


## Silhouettes are drawn between the washes so the next slope naturally hides
## their feet. A dedicated seed keeps the rock profiles stable across edits.
func stand(xs: Array[int], depth: float, height: float) -> void:
	var saved := rng.state
	for x in xs:
		pine(summit(x), height * rng.randf_range(0.57, 1.12), depth, signf(-x))
	rng.state = saved
	pass


func summit(x: int) -> Vector2:
	return Vector2(x, -ranges[-1][(x + HALF_WIDTH) / STRIDE])


func pine(foot: Vector2, height: float, depth: float, side: float) -> void:
	var elbow := foot + Vector2(-0.10 * side, -0.31) * height
	var fork := foot + Vector2(0.16 * side, -0.67) * height
	var tip := foot + Vector2(0.08 * side, -1.0) * height
	brush(foot + Vector2.DOWN * 2.0, elbow, 0.063 * height, Mark.INK, depth)
	brush(elbow, fork, 0.052 * height, Mark.INK, depth)
	brush(fork, tip, 0.033 * height, Mark.INK, depth)
	for i in range(6):
		var t := float(i) / 5.0
		var origin := elbow.lerp(tip, t)
		var reach := height * (0.63 - 0.46 * t)
		var dir := side if i % 2 == 0 else -side
		var end := origin + Vector2(dir * reach * rng.randf_range(0.40, 0.89), -0.08 * height)
		brush(origin, end, 0.031 * height, Mark.INK, depth)
		for j in range(11):
			var p := end + Vector2(rng.randf_range(-0.24, 0.24), rng.randf_range(-0.093, 0.014)) * height
			var q := p + Vector2(reach * 0.29, -height * rng.randf_range(0.02, 0.084))
			brush(p, q, height * rng.randf_range(0.052, 0.108), Mark.INK, depth, 0.68)
	pass


## Three stacked roofs with swept corners. Light leaks from the windows,
## through the railings, and from the small bells underneath the eaves.
func pavilion(ground: Vector2) -> void:
	var foot := ground + Vector2.DOWN * 2.0
	brush(foot + Vector2(-31, 0), foot + Vector2(31, 0), 6.0, Mark.INK)
	for level in range(3):
		var half := 21.0 - level * 3.0
		var across := Vector2.RIGHT * (half + 6.0)
		brush(foot - across, foot + across, 2.0, Mark.GILT, 1.0, 0.76)
		brush(foot + Vector2(0, 0), foot + Vector2(0, -21), half * 2.0, Mark.INK)
		for j in range(-3, 4):
			var p := foot + Vector2(j * (half - 1.8) / 3.0, -3.0)
			brush(p, p + Vector2.UP * 14.0, 1.5, Mark.GILT, 1.0, 0.78)
			if j < 3:
				var window := p + Vector2(half / 6.0, -3.0)
				brush(window, window + Vector2.UP * 8.3, half * 0.17, Mark.WINDOW, 1.0, rng.randf_range(0.59, 1.0))
		vapor(foot + Vector2.UP * 10.0, Vector2(half * 2.4, 21.0), Mark.LANTERN, 0.29)
		brush(foot - across + Vector2.UP * 4.0, foot + across + Vector2.UP * 4.0, 1.8, Mark.INK)
		var base := foot + Vector2.UP * 17.0
		var width := half * 1.84
		var rise := 17.0 if level == 2 else 12.0
		for side: float in [-1.0, 1.0]:
			var prev := base
			for j in range(1, 17):
				var u := float(j) / 16.0
				var p := base + Vector2(side * width * u, -8.0 * pow(u, 5.0))
				var thick := 1.25 + rise * pow(1.0 - u, 1.77)
				brush(prev, p, thick * 2.0, Mark.ROOF)
				brush(prev, p, 1.34, Mark.GILT)
				prev = p
			brush(prev, prev + Vector2(0, 7.0), 0.68, Mark.GILT, 1.0, 0.72)
			brush(prev + Vector2.UP, prev + Vector2(side * 3.4, -5.0), 1.12, Mark.GILT)
			brush(prev + Vector2(0, 7), prev + Vector2(0, 9.8), 2.03, Mark.WINDOW)
		foot.y -= 24.0
	var peak := foot + Vector2.UP * 9.0
	brush(peak, peak + Vector2.UP * 19.0, 1.37, Mark.GILT)
	for i in range(4):
		var mid := peak + Vector2.UP * i * 3.5
		brush(mid + Vector2.LEFT * (3.0 - 0.39 * i), mid + Vector2.RIGHT * (3.0 - 0.39 * i), 1.62, Mark.GILT)
	brush(peak + Vector2.UP * 17, peak + Vector2.UP * 20, 2.6, Mark.WINDOW)
	pass


## A fine line is a ribbon with a one-pixel antialiasing margin on both sides.
func brush(a: Vector2, b: Vector2, width: float, style: Mark, depth: float = 1.0, alpha: float = 1.0) -> void:
	var radius := width * 0.5
	var color := Color(float(style) / 255.0, depth, rng.randf(), alpha)
	var data := Vector4(radius, 0.0, 0.0, depth)
	var n := (b - a).normalized().orthogonal()
	if style == Mark.ROOF:
		n = Vector2.UP
		a += n * radius
		b += n * radius
	var pad := radius + 1.0
	quad(points.size())
	push(a - n * pad, Vector2(-pad, 0), color, data)
	push(a + n * pad, Vector2(pad, 0), color, data)
	push(b - n * pad, Vector2(-pad, 1), color, data)
	push(b + n * pad, Vector2(pad, 1), color, data)
	pass


## Parabolic spray. Squaring the vertical time coordinate produces an
## accelerating fall and automatically stretches the streaks near the pool.
func waterfall(origin: Vector2) -> void:
	for j in range(19):
		var x := rng.randfn(0.0, 4.3)
		var radius := rng.randf_range(0.41, 1.86) if j > 1 else 4.8
		var drift := rng.randf_range(7.0, 16.0)
		var alpha := rng.randf_range(0.095, 0.34) if j > 1 else 0.091
		var color := Color(float(Mark.FALL) / 255.0, 1.0, rng.randf(), alpha)
		var start := origin + Vector2(x, rng.randf_range(-1.7, 3.6))
		for i in range(19):
			var t := float(i) / 18.0
			var position := start.lerp(Vector2(start.x, -11.0), t * t)
			position.x -= drift * t * (2.0 - t) + 3.0 * t * sin(t * 9.0 + x) + 9.0 * t * t * t
			var r := radius * (0.92 + 1.42 * t * t)
			var data := Vector4(r, 0.0, 0.0, 1.0)
			if i < 18:
				quad(points.size())
			push(position - Vector2(r + 1.0, 0.0), Vector2(-r - 1.0, t), color, data)
			push(position + Vector2(r + 1.0, 0.0), Vector2(r + 1.0, t), color, data)
	for j in range(9):
		var size := rng.randf_range(11.0, 34.0)
		var center := Vector2(origin.x + rng.randfn(-18.0, 13.0), -20.0)
		vapor(center, Vector2(size, size), Mark.MIST, 0.31)
	pass


func vapor(center: Vector2, extent: Vector2, style: Mark, alpha: float) -> void:
	var color := Color(float(style) / 255.0, 1.0, rng.randf(), alpha)
	quad(points.size())
	for uv: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		push(center + uv * extent, uv, color, Vector4(0, 0, 0, 1))
	pass


## Three cranes share the landscape surface. Their wings live in a separate
## plane from the body, with distance from the shoulder encoded in local Y.
func crane(index: int) -> void:
	for side: float in [-1.0, 1.0]:
		for i in range(9):
			var t := i / 8.0
			var wrist := Vector2(5.0 - 14.0 * t, -19)
			var tip := Vector2(7.0 - 29.0 * t, -43.0 + 18.0 * pow(t, 2.3))
			quill(index, Vector2(2, 0), wrist, tip, 2.8, 0.82 - 0.08 * t, side)
		quill(index, Vector2(4, 0), Vector2(12, -21), Vector2(-2, -35), 4.1, 1.0, side)
		for i in range(7):
			var t := i / 6.0
			quill(index, Vector2(4, -1), Vector2(-10, -12.0 * t), Vector2(-19, -26.0 * t - 1.0), 2.64, 0.16, side)
		if side < 0.0:
			# Trailing legs, mantle, outstretched neck and pointed bill.
			for j in range(2):
				quill(index, Vector2(-6, 0), Vector2(-17, 2), Vector2(-36 + j * 4, 5 + j * 2), 0.63, 0.27)
			quill(index, Vector2(-22, 3), Vector2(0, -3), Vector2(12, -1), 5.6, 0.90)
			quill(index, Vector2(3, 0), Vector2(17, -5), Vector2(30, -4), 1.95, 1.0)
			quill(index, Vector2(23, -4), Vector2(29, -6), Vector2(33, -5), 2.52, 0.10)
			quill(index, Vector2(26, -7), Vector2(29, -8), Vector2(32, -7), 1.23, 0.0)
			quill(index, Vector2(29, -5), Vector2(36, -5), Vector2(43, -6), 0.91, 0.5)
	pass


func quill(index: int, a: Vector2, b: Vector2, c: Vector2, width: float, tint: float, wing: float = 0.0) -> void:
	var color := Color(float(Mark.CRANE) / 255.0, tint, 0.0, 1.0)
	for i in range(9):
		var t := float(i) / 8.0
		var p := a.lerp(b, t).lerp(b.lerp(c, t), t)
		var normal := (b - a).lerp(c - b, t).normalized().orthogonal()
		var radius := width * (0.11 + 0.89 * pow(maxf(0.0, sin(PI * t)), 0.53))
		var data := Vector4(radius, wing, index, 0.0)
		var pad := radius + 1.0
		if i < 8:
			quad(points.size())
		push(p - normal * pad, Vector2(-pad, t), color, data)
		push(p + normal * pad, Vector2(pad, t), color, data)
	pass
