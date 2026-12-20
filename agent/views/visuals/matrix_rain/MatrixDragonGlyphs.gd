extends RefCounted

## Coordinates are in a 1280 × 720 design space. Body points follow a normalized
## longitudinal coordinate. The face and paws use local, articulated frames.
enum Joint { BODY, SKULL, MANE, WHISKER, FORE, HIND, FAR_FORE, FAR_HIND, PEARL, JAW, TAIL, CLOUD_LOW, CLOUD_HIGH, CLOUD_FAR }
enum Tone { JADE, AZURE, GOLD, IVORY, FLAME, INK, EYE, LIGHT, MIST }

const STRIDE := 16
var data := PackedFloat32Array()
var rng := RandomNumberGenerator.new()
var joint := Joint.BODY


func build(quad: Mesh) -> MultiMesh:
	rng.seed = 81019
	cloud(Joint.CLOUD_HIGH)
	cloud(Joint.CLOUD_FAR)
	limb(Joint.FAR_FORE)
	limb(Joint.FAR_HIND)
	body()
	limb(Joint.HIND)
	limb(Joint.FORE)
	crown()
	face()
	pearl()
	cloud(Joint.CLOUD_LOW)
	write_seal(data, rng)
	var result := MultiMesh.new()
	result.transform_format = MultiMesh.TRANSFORM_2D
	result.use_custom_data = true
	result.use_colors = true
	result.mesh = quad
	result.instance_count = floori(float(data.size()) / STRIDE)
	result.buffer = data
	result.custom_aabb = AABB(Vector3(-4096, -4096, -1), Vector3(16384, 16384, 2))
	return result


## Color channels store the destination in 语. Custom data stores position, size,
## joint, palette index and intensity. The vertex shader decodes the same fields.
func point(x: float, y: float, diameter: float, tone: Tone, intensity: float) -> void:
	var code := float(joint * 10 + tone) + clampf(intensity, 0.01, 0.999)
	data.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0,
		0.0, 0.0, 0.0, 1.0, x, y, diameter, code]))
	pass


## Tapered brush stroke sampled as glyphs. Control points are x,y pairs.
func stroke(path: Array, start: float, end: float, tone: Tone, strength: float = 1.0) -> void:
	var a := Vector2(path[0], path[1])
	var b := Vector2(path[2], path[3])
	var c := Vector2(path[4], path[5])
	var d := Vector2(path[6], path[7])
	var length := (a.distance_to(d) + a.distance_to(b) + b.distance_to(c) + c.distance_to(d)) * 0.5
	var count := maxi(2, ceili(length / maxf(2.0, (start + end) * 0.19)))
	for i in range(count + 1):
		var t := float(i) / count
		var pos := a.bezier_interpolate(b, c, d, t)
		point(pos.x, pos.y, lerpf(start, end, t), tone, strength)
	pass


func fill(coords: Array, tone: Tone, step: float, strength: float) -> void:
	var polygon := PackedVector2Array()
	for i in range(0, coords.size(), 2):
		polygon.append(Vector2(coords[i], coords[i + 1]))
	var bounds := Rect2(polygon[0], Vector2.ZERO)
	for pos in polygon:
		bounds = bounds.expand(pos)
	for row in ceili(bounds.size.y / step):
		for col in ceili(bounds.size.x / step):
			var p := bounds.position + Vector2(col + 0.25 + (row & 1) * 0.45, row + 0.5) * step
			if Geometry2D.is_point_in_polygon(p, polygon):
				point(p.x, p.y, step * 1.62, tone, strength * rng.randf_range(0.68, 1.14))
	pass


## Three curling cloud banks at different depths. The filaments use the same
## alphabet as the scales, with open centers so the chat shows through.
func cloud(anchor: Joint) -> void:
	joint = anchor
	for band in 3:
		var k := band * 5
		var shade := 0.58 - band * 0.15
		stroke([-170,22+k, -110,25+k, -55,37+k, -70,1+k], 2.4, 6, Tone.MIST, shade)
		stroke([-70,1+k, -80,-26+k, -41,-41+k, -30,-16+k], 6, 5, Tone.MIST, shade)
		stroke([-30,-16+k, -19,-80+k, 79,-62+k, 52,-9+k], 5, 7, Tone.MIST, shade)
		stroke([52,-9+k, 84,-42+k, 118,-19+k, 98,1+k], 6, 4, Tone.MIST, shade)
		stroke([98,1+k, 75,18+k, 136,19+k, 238,15+k], 4, 2, Tone.MIST, shade)
	stroke([-80,45,-8,46,87,44,42,29], 2, 5, Tone.MIST, 0.47)
	stroke([42,29,-57,22,-14,-44,22,-24], 5, 6, Tone.MIST, 0.61)
	stroke([22,-24,47,-6,8,11,10,-9], 6, 2.2, Tone.MIST, 0.54)
	stroke([75,34,115,28,127,43,171,37], 4, 2, Tone.MIST, 0.46)
	pass


func body() -> void:
	joint = Joint.BODY
	for i in 234:
		var u := i / 233.0
		var radius := 40.0 * (1.0 - 0.92 * pow(u, 2.15)) * (1.0 + 0.095 * sin(u * TAU * 2.0))
		var rows := ceili(radius / 6.0)
		for j in range(-rows, rows + 1):
			var v := float(j) / rows
			var along := u + 0.003 * (1.0 - v * v) + 0.0025 * (j & 1)
			var tone := Tone.JADE if v < 0.12 else Tone.AZURE
			var strength := 0.59 + 0.21 * cos(v * 3.0) + rng.randf_range(-0.20, 0.12)
			if v >= 0.50:
				tone = Tone.GOLD
				strength = 0.45 if i % 3 == 0 else 0.85
			if j == -rows or j == rows:
				strength = 0.99
				tone = Tone.IVORY if i % 4 == 0 else Tone.GOLD
			point(along, v * radius, 9.8 - 2.3 * u, tone, strength)
		# Flame-shaped dorsal spines and the narrow gold lateral line.
		point(u, radius * 0.39, 6.5, Tone.GOLD, 0.90)
		if i % 3 == 0:
			var height := (0.4 + 0.60 * rng.randf()) * (radius * 0.76 + 6.0)
			for k in 9:
				var t := k / 9.0
				var x := u + t * t * 0.019
				point(x, -radius - height * t, 9.5 - 6.5 * t, Tone.GOLD if i % 9 == 0 else Tone.JADE, 0.90 - 0.42 * t)
	joint = Joint.TAIL
	# A tapering spine with swept flame tongues.
	for ray in range(-4, 5):
		var dy := ray * 1.7
		stroke([0,dy, 71,dy*2, 71,93+dy, 158,34], 6.0, 1.3, Tone.GOLD if ray % 3 == 0 else Tone.JADE, 0.82)
	for i in 14:
		var x := i * 5.6
		var y := 0.52 * x
		var h := -47.0 * sin(i * 0.74) - 21.0
		stroke([x,y, x+16,y+h, x+41,y+h*0.45, x+62,y+h*1.08], 10.0, 1.7, Tone.GOLD if i % 4 == 0 else Tone.JADE, 0.87)
	pass


func limb(anchor: Joint) -> void:
	joint = anchor
	var rear := anchor == Joint.HIND or anchor == Joint.FAR_HIND
	var far := anchor == Joint.FAR_HIND or anchor == Joint.FAR_FORE
	var outward := 1.0 if rear else -1.0
	var bend := -outward * (20.0 if far else 34.0)
	var wrist := outward * (47.0 if far else 58.0)
	var drop := 105.0 if far else 134.0
	var shade := 0.44 if far else 0.86
	for strand in range(-3, 4):
		var dx := strand * 5.6
		var tone := Tone.GOLD if strand == -3 or strand == 3 else Tone.JADE
		stroke([dx, 0, dx * 1.3, 22, bend + dx, 38, bend + dx, 62], 9.5, 7.6, tone, shade)
		stroke([bend + dx, 62, bend + dx, 93, wrist * 0.68 + dx, drop - 30, wrist + dx * 0.58, drop], 8.7, 7.0, tone, shade)
	for i in 6:
		var x := bend - outward * i * 5
		stroke([bend,55+i*4, x,69+i*3, x - outward * 20,71, x - outward * 36,75+i*6], 7.5, 1.8, Tone.JADE if i % 2 else Tone.GOLD, shade)
	for finger in 4:
		var angle := -0.50 + finger * 0.57
		var tip := Vector2(wrist + outward * cos(angle) * 51.0, drop + sin(angle) * 51.0)
		stroke([wrist, drop, wrist + outward * 12, drop + 3, tip.x, tip.y - 18, tip.x, tip.y], 13.0, 7.6, Tone.GOLD, shade)
		stroke([tip.x, tip.y, tip.x + outward * 4, tip.y + 5, tip.x - outward * 5, tip.y + 16, tip.x - outward * 11, tip.y + 17], 7.8, 2.0, Tone.IVORY, shade)
	pass


func crown() -> void:
	joint = Joint.MANE
	# Long torn pennants of the mane stream from crown to shoulder.
	for i in 38:
		var p := i / 37.0
		var y := lerpf(-61.0, 71.0, p)
		var lift := lerpf(-95.0, 75.0, p) + sin(25.0 * p) * 26.0
		var reach := rng.randf_range(105, 178) - absf(y) * 0.36
		var tone := Tone.GOLD if i % 5 == 0 else (Tone.JADE if i % 3 else Tone.AZURE)
		stroke([14, y * 0.7, 72, y + lift * 0.50, reach - 45, y + lift * 0.15, reach, y + lift * 0.68], 12.0, 2.0, tone, rng.randf_range(0.48, 0.93))
	joint = Joint.SKULL
	# Two asymmetrical antlers, with lighter tips and branching tines.
	for side in 2:
		var dx := side * 42
		var dy := side * 13
		var light := 0.83 if side == 0 else 1.0
		for j in range(-1, 2):
			var x := dx + j * 3
			stroke([x - 23, -36, x - 14, -98, x + 54, -112 + dy, x + 89, -181 + dy], 10.5, 2.4, Tone.GOLD, light)
		stroke([dx, -76, dx + 28, -111, dx + 6, -126, dx + 26, -152 + dy], 9, 2, Tone.IVORY, light)
		stroke([dx + 48, -101 + dy, dx + 74, -123 + dy, dx + 64, -151 + dy, dx + 77, -167 + dy], 7, 1.8, Tone.GOLD, light)
		stroke([dx + 65, -119 + dy, dx + 102, -135 + dy, dx + 129, -120 + dy, dx + 135, -158 + dy], 7, 1.6, Tone.IVORY, light)
	fill([26,-15, 51,-50, 112,-62, 81,-24, 52,-7], Tone.AZURE, 6, 0.94)
	stroke([26,-15, 49,-58, 80,-42, 112,-62], 10, 2, Tone.GOLD)
	stroke([39,-6, 75,-14, 73,-35, 105,-55], 8, 2, Tone.JADE)
	pass


func face() -> void:
	joint = Joint.SKULL
	fill([-65,-23, -38,-57, 11,-55, 50,-25, 63,15, 32,57, -15,51, -58,23], Tone.JADE, 6.4, 0.86)
	fill([-142,14, -132,-9, -107,-6, -77,-2, -38,-35, -18,20, -80,34, -131,42], Tone.JADE, 6.0, 0.91)
	stroke([-143,16, -133,-32, -108,8, -86,-9], 10, 8, Tone.GOLD)
	stroke([-86,-9, -65,-32, -64,-52, -23,-58], 8, 10, Tone.IVORY)
	stroke([-142,15, -139,63, -71,16, -23,26], 9.5, 6.5, Tone.GOLD)
	stroke([-136,10, -127,-6, -108,2, -116,17], 10, 8, Tone.INK)
	stroke([-136,9, -130,-3, -114,-1, -113,5], 5.0, 2, Tone.IVORY)
	for i in 5:
		var y := i * 7
		stroke([-24,18 + y, 17,-5 + y, 30,40 + y, 71,-3 + y], 7, 2.5, Tone.GOLD if i % 2 == 0 else Tone.AZURE, 0.87)
	# Eye under a sweeping brow, with the pupil facing the pearl.
	stroke([-66,-9, -49,-12, -29,-25, -5,-20], 23, 17, Tone.INK)
	stroke([-59,-10, -45,-4, -29,-9, -15,-21], 12, 5, Tone.FLAME)
	point(-41,-12, 34.0, Tone.EYE, 1.0)
	stroke([-63,-18, -42,-12, -8,-57, 22,-48], 11, 2, Tone.IVORY)
	stroke([-61,-21, -42,-22, -41,-50, -2,-58], 8, 2, Tone.GOLD)
	stroke([-55,-1, -35,11, -18,-13, 5,-11], 5.0, 1.5, Tone.IVORY)
	for tooth in 7:
		var x := -120 + tooth * 12
		var y := 37 - tooth * 2
		var length := 21 if tooth == 0 else 10
		stroke([x,y, x,y+7, x+2,y+length, x+5,y+length], 7, 1.7, Tone.IVORY)
	joint = Joint.JAW
	fill([-120,78, -102,72, -39,44, 14,30, -17,60, -79,87, -110,91], Tone.AZURE, 5.5, 0.94)
	stroke([-118,80, -94,75, -51,42, -14,37], 8, 3, Tone.FLAME)
	stroke([-117,86, -93,100, -64,77, 0,56], 9.5, 5, Tone.GOLD)
	stroke([-111,80, -109,67, -112,68, -108,59], 7, 2, Tone.IVORY)
	stroke([-97,75, -96,68, -99,67, -94,62], 5, 2, Tone.IVORY)
	for i in 13:
		var x := -115 + i * 6
		stroke([x,81 - i, x + 4,124, x + 47,102, x + 55 + i * 4,142 + sin(i) * 24], 7, 1.5, Tone.IVORY if i % 4 == 0 else Tone.JADE, 0.74)
	joint = Joint.WHISKER
	stroke([-126,20, -210,-2, -180,-136, -256,-89], 6.0, 2.0, Tone.GOLD)
	stroke([-256,-89, -287,-61, -233,-38, -240,-67], 2.7, 1.5, Tone.IVORY)
	stroke([-106,26, -163,34, -210,180, -120,163], 7.0, 3.6, Tone.GOLD)
	stroke([-120,163, -42,135, -16,235, -102,212], 3.6, 1.4, Tone.IVORY)
	pass


func pearl() -> void:
	joint = Joint.PEARL
	for i in 34:
		var p := Vector2.from_angle(i * TAU / 34.0) * 25.0
		point(p.x, p.y, 7.0, Tone.GOLD, 0.88)
	point(0.0, 0.0, 78.0, Tone.LIGHT, 1.0)
	pass


## Reserve characters from the scales, mane, tail and clouds for the reply.
## The face, pearl and claws keep their detail as the dragon flies past.
static func write_seal(data: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
	var image := GlyphAtlas.build(Fonts.bold(), "语", 1, 62, 53, 81)
	var points := PackedVector2Array()
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).a > 0.45:
				points.append((Vector2(x, y) + Vector2(0.5, 0.5)) / float(image.get_width()))
	var count := floori(float(data.size()) / STRIDE)
	var order: Array[int] = []
	for i in count:
		var code := floori(data[i * STRIDE + 15])
		var anchor := code / 10
		if anchor == Joint.BODY or anchor == Joint.MANE or anchor >= Joint.TAIL:
			order.append(i)
	for i in mini(points.size(), order.size()):
		var pick := rng.randi_range(i, order.size() - 1)
		var j: int = order[pick]
		order[pick] = order[i]
		var point := points[i]
		data[j * STRIDE + 8] = point.x
		data[j * STRIDE + 9] = point.y
		var split := 0.31 if point.y < 0.56 else 0.37
		data[j * STRIDE + 10] = 0.5 if point.x < split else 1.0
	pass
