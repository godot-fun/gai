extends RefCounted

## One indexed drawing per bank of the gorge. Coordinates are measured
## from the bottom corner, with Y up. Do the joinery once on a worker.
enum Ink { ROCK, TILE, TIMBER, LIGHT, FOIL, LANTERN, WATER, HAZE, LEAVES }
var vertices := PackedVector2Array()
var colors := PackedColorArray()
var coords := PackedVector2Array()
var indices := PackedInt32Array()
var random := RandomNumberGenerator.new()
var distance := 0.0


func build(east: bool) -> Array:
	random.seed = 2723 if east else 1721
	var x := 1.32 if east else 1.04
	var y := 0.89 if east else 0.70
	var other := 4.46 if east else 3.98
	distance = 0.62
	for k in range(9):
		var origin := Vector2(1.36 + k * 0.59, 0.26 + cos(k * 1.34) * 0.21)
		var size := random.randf_range(0.34, 0.71)
		if k == 4 and east:
			size *= 1.5
		hall(origin, size, 2 if k == 4 or k == 6 else 1)
	distance = 0.33
	bridge(Vector2(x + 0.48, y - 0.06), Vector2(other - 0.24, 0.43))
	cliff(Vector2(other, 0.405), 0.49)
	hall(Vector2(other, 0.42), 0.55, 3 if east else 2)
	distance = 0.08
	cliff(Vector2(x - 0.74, y - 0.18), 0.86)
	hall(Vector2(x - 0.79, y - 0.17), 0.79, 2 if east else 1)
	cliff(Vector2(x, y), 0.71)
	hall(Vector2(x, y), 1.0, 4 if east else 6)
	hall(Vector2(x + 0.49, y - 0.01), 0.43, 1)
	distance = 0.0
	pine(Vector2(x - 0.57, y - 0.16), 0.51, -1.0)
	pine(Vector2(other + 0.25, 0.375), 0.27, 1.0)
	for i in range(12):
		var mist := Vector2(random.randf_range(-0.12, 6.14), random.randf_range(-0.05, 0.36))
		glow(mist, Vector2(random.randf_range(0.61, 1.67), random.randf_range(0.08, 0.25)), 0.44, Ink.HAZE)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = coords
	data[Mesh.ARRAY_COLOR] = colors
	data[Mesh.ARRAY_INDEX] = indices
	return data


func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, paint: Ink, power: float) -> void:
	var base := vertices.size()
	vertices.append(a)
	vertices.append(b)
	vertices.append(c)
	vertices.append(d)
	var shade := Color(float(paint) / 255.0, power, distance, 1.0)
	for _index in range(4):
		colors.append(shade)
	coords.append(Vector2(0.0, 0.0))
	coords.append(Vector2(1.0, 0.0))
	coords.append(Vector2(1.0, 1.0))
	coords.append(Vector2(0.0, 1.0))
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 3)
	pass


func line(a: Vector2, b: Vector2, width: float, paint: Ink, power: float) -> void:
	var n := (b - a).normalized().orthogonal() * (0.5 * width)
	quad(a - n, b - n, b + n, a + n, paint, power)
	pass


func box(p: Vector2, r: Vector2, paint: Ink, power: float) -> void:
	var q := Vector2(r.x, -r.y)
	quad(p - r, p + q, p + r, p - q, paint, power)
	pass


func glow(p: Vector2, r: Vector2, power: float, paint: Ink = Ink.LANTERN) -> void:
	box(p, r, paint, power)
	pass


func cliff(p: Vector2, width: float) -> void:
	for i in range(33):
		var v := (i / 32.0 - 0.5) * 2.0
		var tip := p + Vector2(width * v, random.randf_range(-0.12, -0.02) - 0.06 * v * v)
		var foot := Vector2(tip.x + random.randf_range(-0.26, 0.26), -0.23)
		var h := Vector2(0.069, 0.016 * sin(i * 0.57))
		quad(foot - h, foot + h, tip + h, tip - h, Ink.ROCK, random.randf_range(0.17, 0.84))
		if i % 7 == 1:
			line(tip, foot, 0.011, Ink.FOIL, 0.29)
		if i == 26 or i == 29:
			box(Vector2(tip.x, tip.y * 0.5), Vector2(0.057, tip.y * 0.5), Ink.WATER, 0.73)
	for i in range(3):
		var w := width * (1.0 - i * 0.052)
		var level := p - Vector2(0.0, 0.047 * i)
		box(level - Vector2(0.0, 0.027), Vector2(w, 0.027), Ink.TIMBER, 0.64)
		line(level - Vector2(w, 0), level + Vector2(w, 0), 0.014, Ink.FOIL, 0.57)
	pass


## Sweep a tiled roof through two eaves. The outside corners rise again
## after the lowest point. Pendants hang from the last ridge tiles.
func roof(center: Vector2, size: float, top: bool) -> void:
	var tip := 0.319 if top else 0.16
	for hand: float in [-1.0, 1.0]:
		var start := center + Vector2(0, size * tip)
		var lip := center - Vector2(0, size * 0.042)
		for i in range(1, 19):
			var u := float(i) / 18.0
			var h := tip * (1.0 - u) * (1.0 - u) + 0.112 * pow(u, 5.8)
			var ridge := center + Vector2(0.526 * u * hand, h) * size
			var under := center + Vector2(0.526 * u * hand, -0.045 + 0.12 * pow(u, 4.7)) * size
			quad(lip, under, ridge, start, Ink.TILE, 0.51 + 0.22 * sin(i * 1.76))
			line(start, ridge, 0.020 * size + 0.003, Ink.FOIL, 0.87)
			line(lip, under, 0.014 * size, Ink.FOIL, 0.58)
			if i % 2 == 0:
				line(under, ridge, 0.009 * size, Ink.FOIL, 0.27)
			lip = under
			start = ridge
		var pendant := lip - Vector2(0.026 * hand, 0.095) * size
		line(lip, pendant, 0.012 * size, Ink.FOIL, 0.67)
		glow(pendant, Vector2(0.096, 0.13) * size, 0.88)
		line(start, start + Vector2(0.033 * hand, 0.052) * size, 0.018 * size, Ink.FOIL, 0.89)
	if top:
		var spire := center + Vector2(0.0, size * tip)
		line(spire, spire + Vector2(0.0, size * 0.258), 0.016 * size, Ink.FOIL, 0.92)
		for bead in range(5):
			var p := spire + Vector2(0, 0.046 * bead) * size
			box(p, Vector2(0.045 - bead * 0.0066, 0.011) * size, Ink.FOIL, 0.82)
		glow(spire + Vector2(0, 0.244) * size, Vector2.ONE * 0.153 * size, 0.8)
	pass


func hall(p: Vector2, size: float, levels: int) -> void:
	for i in range(levels):
		var scale := size * (1.0 - 0.068 * i)
		var deck := p + Vector2(0.0, float(i) * 0.254) * size
		var cap := deck + Vector2(0.0, 0.255 * size)
		box(deck.lerp(cap, 0.50), Vector2(0.307 * scale, 0.134 * size), Ink.TIMBER, 0.73)
		box(deck.lerp(cap, 0.53), Vector2(0.257 * scale, 0.074 * size), Ink.LIGHT, random.randf_range(0.47, 0.9))
		for k in range(-4, 5):
			var offset := Vector2(0.072 * k * scale, 0.0)
			line(deck + offset, cap + offset, 0.019 * scale, Ink.TIMBER, 0.91)
			if k % 2 == 0:
				line(deck + offset, cap + offset, 0.008 * scale, Ink.FOIL, 0.49)
		box(deck + Vector2(0, 0.036) * size, Vector2(0.389, 0.019) * scale, Ink.TIMBER, 0.77)
		for k in range(-5, 6):
			var post := deck + Vector2(k * 0.077, 0.032) * scale
			line(post, post + Vector2(0, 0.07) * scale, 0.013 * scale, Ink.FOIL, 0.46)
		box(deck + Vector2(0, 0.095) * scale, Vector2(0.398, 0.006) * scale, Ink.FOIL, 0.81)
		roof(cap, scale, i == levels - 1)
	pass


func bridge(a: Vector2, b: Vector2) -> void:
	var last := a
	for i in range(1, 39):
		var t := float(i) / 38.0
		var p := a.lerp(b, t) - Vector2(0.0, t * (1.0 - t) * 1.18)
		line(last, p, 0.053, Ink.TIMBER, 0.8)
		line(last, p, 0.009, Ink.FOIL, 0.74)
		var offset := Vector2(0.0, 0.126)
		line(last + offset, p + offset, 0.013, Ink.FOIL, 0.58)
		if i % 2 == 1:
			line(p, p + offset, 0.019, Ink.TIMBER, 0.76)
		if i % 6 == 1:
			glow(p + offset, Vector2.ONE * 0.149, 0.99)
		last = p
	pass


func pine(p: Vector2, size: float, hand: float) -> void:
	var last := p
	for i in range(1, 10):
		var t := float(i) / 9.0
		var v := p + Vector2(hand * (0.48 * t + 0.13 * sin(6.0 * t)), t) * size
		line(last, v, 0.07 * size * (1.0 - 0.79 * t), Ink.LEAVES, 0.83)
		if i > 2:
			var tip := v + Vector2(0.37 * (1 - i % 2 * 2) * (1.0 - 0.63 * t), 0.14) * size
			line(v, tip, 0.026 * size, Ink.LEAVES, 0.89)
			for j in range(12):
				var tuft := tip + Vector2(random.randf_range(-0.25,0.22), random.randf_range(-0.03,0.052)) * size
				line(tuft, tuft + Vector2(0.09, 0.03) * size, 0.068 * size, Ink.LEAVES, random.randf_range(0.38,0.79))
		last = v
	pass
