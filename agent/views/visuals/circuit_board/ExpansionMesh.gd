extends "BoardMesh.gd"

## The card is built in local XZ and mounted on its +Z edge. The left rotor has a
## through-vent in the backplate. No solid cooler or PCB covers that opening.
const Flight := preload("ExpansionFlight.gd")
const ALLOY := Color("505e71")
const DARK := Color("191f2c")
const GRAPHITE := Color("303745")
const COPPER := Color("e68038")
const PCB := Color("0e343b")
const BLADES := 9
const SEGMENTS := 96
const BACKPLATE_Y := -52.0
const CORNER := 59.0
const EDGE := 78.0
const CONNECTOR := Vector2(57, -47.8)
const MOUNT := Vector2(207, -28)


func graphics_card() -> void:
	# Fin stacks over the GPU and VRAM, with a copper heat pipe beneath them.
	var core := Vector2(72, 0)
	var plate := outline(core, Vector2(288, 151), 8, 0)
	solid(plate, BACKPLATE_Y, 3, GRAPHITE, Finish.METAL, 1)
	# Close the rear face so the plate reads from both sides.
	var start := vertices.size()
	for p in plate:
		point(xyz(p, BACKPLATE_Y), Vector3.DOWN, GRAPHITE, Vector2(Finish.METAL, 0))
	for j in range(1, plate.size() - 1):
		indices.append_array(PackedInt32Array([start, start + j + 1, start + j]))
	backplate()
	box(core, Vector2(292, 148), -49, 2.4, PCB, Finish.RESIN, 0, 6)
	box(core, Vector2(275, 123), -46.6, 3, COPPER, Finish.METAL, 0, 6)
	for i in 83:
		var u := -62 + i * 3.3
		box(Vector2(u, 0), Vector2(1.15, 142), -43.6, 28, ALLOY if i % 5 else STEEL, Finish.METAL, 0, 0, 0.4)
	for side: int in [-1, 1]:
		for j in 3:
			var y := -39 + j * 6
			box(Vector2(74, side * 71.5), Vector2(281, 4.8), y, 4.3, COPPER, Finish.METAL, 0, 2, 1.75)
		# Long faceted rails close the shroud along the edge of the card.
		box(Vector2(0, side * (EDGE - 4)), Vector2(442, 8), -51, 42, DARK, Finish.GRILLE, 0, 3, 1.4)
		box(Vector2(0, side * 75), Vector2(449, 11), -17, 21, GRAPHITE, Finish.METAL, 0, 4, 2.5)
		box(Vector2(0, side * 80.6), Vector2(422, 0.9), -13, 2.4, ICE, Finish.LED)
		for i in 24:
			var u := -191.0 + i * 16.6
			box(Vector2(u, side * 78.1), Vector2(10.2, 0.6), -43, 19, ALLOY, Finish.METAL, 0, 0.25, 0.2)
			box(Vector2(u, side * 78.5), Vector2(7.7, 0.3), -41, 15, BLACK, Finish.SHADOW)
		for i in range(-3, 4):
			box(Vector2(i * 63, side * 74), Vector2(53, 5), 4, 1.4, STEEL, Finish.METAL, 0, 1.6, 0.5)
			box(Vector2(i * 63, side * 74), Vector2(38, 2), 5.4, 0.6, WHITE if i % 2 else GOLD, Finish.LED if i % 2 else Finish.METAL)
		end_cap(side)
	for i in 3:
		var p := Vector2((i - 1) * Flight.FAN_PITCH, 0)
		fan_well(p, i == 0)
		for sx: int in [-1, 1]:
			for sz: int in [-1, 1]:
				var q := p + Vector2(sx, sz) * CORNER
				var a := Vector2(sx, sz).angle()
				box(q, Vector2(22, 35), 4, 2.6, ALLOY, Finish.METAL, a, 5, 1.0)
				box(q, Vector2(15, 28), 6.6, 0.65, DARK, Finish.RESIN, a, 3, 0.4)
				for lane in 3:
					var slash := q + Vector2(sx, sz).normalized() * (lane - 1) * 4.4
					box(slash, Vector2(1.9, 19), 7.25, 0.8, GOLD if lane else ICE, Finish.METAL if lane else Finish.LED, a + 0.36)
		for j in 4:
			var angle := (j + 0.5) * PI * 0.5
			var bolt := p + Vector2.from_angle(angle) * 70.5
			cylinder(bolt, 2.6, 4, 1.6, STEEL, Finish.METAL, 12, 0.45)
			cylinder(bolt, 1.4, 5.6, 0.18, DARK, Finish.SHADOW, 6)
	pass


## The cooling fins exhaust at one end. The opposite end sits at the board
## edge and carries the I/O shield.
func end_cap(side: int) -> void:
	box(Vector2(side * 218, 0), Vector2(13, 147), -51, 55, GRAPHITE, Finish.METAL, 0, 4, 1.8)
	if side < 0:
		box(Vector2(-225, 0), Vector2(2, 133), -45, 38, BLACK, Finish.SHADOW)
		for i in 22:
			var z := (i - 10.5) * 5.8
			box(Vector2(-226.3, z), Vector2(1.7, 1.6), -44, 36, STEEL, Finish.METAL, 0, 0.5)
		for j in 2:
			box(Vector2(-227.4, 0), Vector2(1.1, 136), -40 + 26 * j, 2.1, COPPER, Finish.METAL)
		return
	box(Vector2(224.5, 0), Vector2(2, 142), -50, 42, STEEL, Finish.METAL)
	for i in 16:
		box(Vector2(225.6, -60 + i * 8), Vector2(0.6, 5.3), -45, 16, BLACK, Finish.SHADOW)
	for i in 4:
		var port := Vector2(226, -45 + i * 30)
		box(port, Vector2(6, 24), -26, 12, STEEL, Finish.METAL, 0, 1.4, 0.7)
		box(port + Vector2(3, 0), Vector2(1, 19), -24, 8, BLACK, Finish.SHADOW)
		box(port + Vector2(3.8, 0), Vector2(1, 16), -21, 1, GOLD, Finish.METAL)
	pass


## Face the retaining frame and slits outwards. The mesh builder caps
## the +Y end of each solid, so turn this group over as a single unit.
func backplate() -> void:
	var first := vertices.size()
	var center := Vector2(47, 0)
	box(center, Vector2(85, 85), 0, 0.5, DARK, Finish.GRILLE, 0, 7)
	for i in 4:
		var angle := i * PI / 2
		var arm := Vector2.ONE.rotated(angle)
		var p := center + arm * 35
		box(center + arm * 21, Vector2(56, 11), 0.5, 1.5, ALLOY, Finish.METAL, arm.angle(), 2, 0.6)
		cylinder(p, 7, 0.5, 2.3, STEEL, Finish.METAL, 12, 0.55)
		cylinder(p, 3.7, 2.8, 0.3, DARK, Finish.RESIN, 6)
	box(center, Vector2(42, 42), 0.5, 1.9, GRAPHITE, Finish.METAL, 0, 5, 0.9)
	box(center, Vector2(25, 25), 2.4, 0.4, DARK, Finish.GRILLE, 0, 3)
	for side: int in [-1, 1]:
		for i in 9:
			box(Vector2(152, side * (10 + 6.2 * i)), Vector2(81 - i * 3.5, 2.4), 0, 0.35, BLACK, Finish.SHADOW, -0.18 * side, 0.7)
		for i in 4:
			var p := Vector2(-51 + i * 83, side * 65)
			cylinder(p, 3.6, 0, 1, STEEL, Finish.METAL, 16)
			cylinder(p, 1.7, 1, 0.3, BLACK, Finish.SHADOW, 6)
	for i in 3:
		box(Vector2(-40 + i * 8, 0), Vector2(4, 92 - i * 12), 0, 0.5, ICE if i == 0 else GOLD, Finish.LED if i == 0 else Finish.METAL, 0.27, 1)
	for i in range(first, vertices.size()):
		vertices[i] = vertices[i] * Vector3(1, -1, -1) + Vector3.UP * BACKPLATE_Y
		normals[i] *= Vector3(1, -1, -1)
	pass


func fan_well(center: Vector2, open: bool) -> void:
	for i in SEGMENTS:
		var a := Vector2.from_angle(i * TAU / SEGMENTS)
		var b := Vector2.from_angle((i + 1) * TAU / SEGMENTS)
		var p := center + a * (72.0 / maxf(absf(a.x), absf(a.y)))
		var q := center + b * (72.0 / maxf(absf(b.x), absf(b.y)))
		var u := center + a * 64.8
		var v := center + b * 64.8
		var color := GRAPHITE if i % 24 < 12 else ALLOY
		quad(xyz(p, 4), xyz(q, 4), xyz(v, 4), xyz(u, 4), Vector3.UP, color, Vector2(Finish.METAL, 0))
		var bottom := BACKPLATE_Y if open else -15.0
		quad(xyz(u, 4), xyz(v, 4), xyz(v, bottom), xyz(u, bottom), xyz(-a, 0), ALLOY, Vector2(Finish.GRILLE, 1 if open else 0))
		if open:
			quad(xyz(u, bottom), xyz(v, bottom), xyz(q, bottom), xyz(p, bottom), Vector3.DOWN, GRAPHITE, Vector2(Finish.METAL, 0))
		if i % 3 == 0:
			box(center + a * 68.6, Vector2(2.9, 1.45), 4, 0.55, STEEL, Finish.METAL, a.angle())
	for r: float in [65.4, 67.5]:
		ring(center, r, 0.6, 4.1, STEEL, Finish.METAL, SEGMENTS)
	ring(center, 66.9, 1.7, 4.25, ICE, Finish.HALO, SEGMENTS)
	ring(center, 64.7, 2.0, -9.5, GRAPHITE, Finish.METAL, SEGMENTS)
	if open:
		for h: float in [-50, -36, -21]:
			ring(center, 65.3, 2.4, h, COPPER if h == -36 else ICE, Finish.METAL if h == -36 else Finish.HALO, SEGMENTS)
		for angle: float in [-0.46, -1.87, 3.09]:
			box(center + Vector2.from_angle(angle) * 40, Vector2(54, 6), -19, 5, GRAPHITE, Finish.METAL, angle, 2, 1)
	cylinder(center, 16, -22, 15, DARK, Finish.RESIN, 40)
	pass


## Twisted blades with a swept leading edge. A section through r = 46 leaves
## the azimuth zero ray halfway between two vanes, at every rotation speed.
func blade_point(i: int, span: float, chord: float) -> Vector3:
	var radius := lerpf(16.0, 62.4, span)
	var sweep := (radius - Flight.GATE_RADIUS) * (0.003 + 0.0045 * span)
	var a := (i + 0.5) * TAU / BLADES + sweep + (chord - 0.5) * lerpf(0.48, 0.33, span)
	var pitch := (chord - 0.5) * (10.0 - span * 3.0) + sin(chord * PI) * 1.6
	return Vector3(cos(a) * radius, pitch - 2.0, sin(a) * radius)


func blade_normal(i: int, span: float, chord: float) -> Vector3:
	var p := blade_point(i, span, chord)
	var along := blade_point(i, span + 0.005, chord) - p
	var across := blade_point(i, span, chord + 0.005) - p
	return across.cross(along).normalized()


func rotor() -> void:
	# In the slow pass, a single blade edge spans the entire screen.
	const SPAN_STEPS := 24
	const CHORD_STEPS := 8
	for i in BLADES:
		for j in SPAN_STEPS:
			var u := float(j) / SPAN_STEPS
			var v := float(j + 1) / SPAN_STEPS
			for k in CHORD_STEPS:
				var left := float(k) / CHORD_STEPS
				var right := float(k + 1) / CHORD_STEPS
				var a := blade_point(i, u, left)
				var b := blade_point(i, v, left)
				var c := blade_point(i, v, right)
				var d := blade_point(i, u, right)
				var normal := (d - a).cross(b - a).normalized()
				point(a, blade_normal(i, u, left), GRAPHITE, Vector2(Finish.BLADE, left))
				point(b, blade_normal(i, v, left), GRAPHITE, Vector2(Finish.BLADE, left))
				point(c, blade_normal(i, v, right), GRAPHITE, Vector2(Finish.BLADE, right))
				point(d, blade_normal(i, u, right), GRAPHITE, Vector2(Finish.BLADE, right))
				var start := vertices.size() - 4
				indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
				if j == SPAN_STEPS - 1 and i % 3 == 0:
					var lift := Vector3.UP * 0.15
					quad(b + lift, c + lift, d + lift, a + lift, normal, ICE, Vector2(Finish.LED, 0))
				var depth := Vector3.DOWN * 0.88
				# The orbit sees the underside at macro scale. Preserve the
				# chord coordinates for the brushed surface and edge inlays.
				var back := vertices.size()
				for offset in range(3, -1, -1):
					var front := start + offset
					point(vertices[front] + depth, -normals[front], GRAPHITE, uv[front])
				indices.append_array(PackedInt32Array([back, back + 1, back + 2, back, back + 2, back + 3]))
				if k == CHORD_STEPS - 1:
					quad(d, c, c + depth, d + depth, normal, STEEL, Vector2(Finish.METAL, 0))
				if k == 0:
					quad(a, b, b + depth, a + depth, normal, ALLOY, Vector2(Finish.METAL, 0))
				if j == SPAN_STEPS - 1:
					quad(b, c, c + depth, b + depth, normal, ICE if i % 3 == 0 else STEEL, Vector2(Finish.LED if i % 3 == 0 else Finish.METAL, 0))
	cylinder(Vector2.ZERO, 19.3, -10, 13, DARK, Finish.METAL, 64, 1.6)
	cylinder(Vector2.ZERO, 17.5, 3, 1.5, STEEL, Finish.METAL, 64, 0.55)
	cylinder(Vector2.ZERO, 16.7, 4.5, 0.6, GRAPHITE, Finish.GRILLE, 64)
	ring(Vector2.ZERO, 15.5, 0.72, 5.25, GOLD, Finish.METAL, 64)
	for i in 3:
		box(Vector2((i - 1) * 5.4, 0), Vector2(3.1, 14.0 - 3.0 * absf(i - 1)), 5.2, 0.6, WHITE if i else ICE, Finish.LED if i == 0 else Finish.METAL, 0.32, 0.5, 0.28)
	pass


## Upright DIMMs. The gold fingers, keyed connector, end latches, chips and
## diffuser are separate solid features, shared by all four slots.
func memory_module() -> void:
	box(Vector2.ZERO, Vector2(24, 341), 0.1, 1.8, BLACK, Finish.SHADOW, 0, 5)
	box(Vector2.ZERO, Vector2(21, 331), 1.9, 8, GRAPHITE, Finish.METAL, 0, 3, 1)
	box(Vector2.ZERO, Vector2(11, 311), 9.9, 0.9, BLACK, Finish.SHADOW, 0, 1)
	box(Vector2.ZERO, Vector2(3.8, 304), 6, 71, PCB, Finish.MASK, 0, 1)
	for side: int in [-1, 1]:
		var lock := Vector2(0, side * 162)
		box(lock, Vector2(19, 15), 8, 22, ALLOY, Finish.METAL, 0, 3, 1)
		box(lock + Vector2(0, 3 * side), Vector2(14, 18), 29, 5, STEEL, Finish.METAL, 0, 2, 0.9)
		box(lock, Vector2(13, 8), 34, 1, GOLD, Finish.METAL, 0, 0.5)
		for i in 66:
			if i == 30 or i == 31:
				continue
			box(Vector2(side * 2.15, (i - 32.5) * 4.5), Vector2(0.7, 2.65), 10, 7.4, GOLD, Finish.METAL)
		for i in 8:
			var z := (i - 3.5) * 35.0
			var p := Vector2(3.6 * side, z)
			box(p, Vector2(3.6, 32.0), 19, 29.5, DARK, Finish.RESIN, 0, 0.8, 0.6)
			box(p + Vector2(1.97 * side, 0), Vector2(0.55, 27), 22, 24, GRAPHITE, Finish.GRILLE)
			for j in 4:
				var pin := Vector2(2.6 * side, z + (j - 1.5) * 6.0)
				box(pin, Vector2(1.6, 3.8), 49, 2.7, STEEL, Finish.METAL, 0.0, 0.3)
			box(Vector2(6.8 * side, z - 11), Vector2(0.84, 3), 25, 3.2, ALLOY, Finish.METAL)
		# A segmented shoulder and short fins leave the memory dies exposed.
		box(Vector2(side * 4.5, 0), Vector2(6.5, 307), 52, 19, ALLOY, Finish.METAL, 0, 2, 1)
		box(Vector2(side * 8.0, 0), Vector2(1.1, 303), 54, 2, COPPER, Finish.METAL)
		box(Vector2(side * 8.6, 0), Vector2(0.4, 296), 54.7, 1.0, WHITE, Finish.DIFFUSER)
		for i in 15:
			var z := (i - 7) * 20.0
			box(Vector2(side * 7.85, z), Vector2(2.3, 13), 57.5, 17.5, GRAPHITE, Finish.METAL, 0, 0.95, 0.9)
			box(Vector2(side * 9.16, z), Vector2(0.43, 8.0), 60, 6, DARK, Finish.RESIN)
			box(Vector2(side * 9.4, z), Vector2(0.3, 4.8), 62.2, 1.6, WHITE, Finish.DIFFUSER)
		for tip: int in [-1, 1]:
			box(Vector2(side * 5, tip * 145), Vector2(7, 14), 17, 49, ALLOY, Finish.METAL, 0, 1, 0.85)
			box(Vector2(side * 8.6, tip * 144), Vector2(1.3, 4.5), 27, 24, GOLD, Finish.METAL)
	box(Vector2.ZERO, Vector2(17, 308), 69, 7, GRAPHITE, Finish.METAL, 0, 3, 1.3)
	box(Vector2.ZERO, Vector2(17.3, 304), 71, 2.5, WHITE, Finish.DIFFUSER, 0, 3, 0.7)
	box(Vector2.ZERO, Vector2(14, 301), 76, 8, WHITE, Finish.DIFFUSER, 0, 4, 3.0)
	for tip: int in [-1, 1]:
		box(Vector2(0, tip * 148), Vector2(18, 14), 74, 11, STEEL, Finish.METAL, 0, 3, 1.7)
	pass


## Aligned with the bottom rail, the short end brackets brace the cooler
## while the keyed gold fingers plug directly into the long PCIe socket.
func riser() -> void:
	var contact := Flight.CARD * Vector3(CONNECTOR.x, CONNECTOR.y, EDGE)
	var center := Vector2(contact.x, contact.z)
	var seat := contact.y
	box(center, Vector2(249, 21), 0, 2, BLACK, Finish.SHADOW, 0, 3)
	box(center, Vector2(245, 18), 2, 8, GRAPHITE, Finish.METAL, 0, 2, 0.9)
	box(center, Vector2(235, 8), 10, 1, DARK, Finish.SHADOW)
	box(center, Vector2(228, 2.4), 9, seat - 9, PCB, Finish.MASK)
	for side: int in [-1, 1]:
		box(center + Vector2(0, side * 6.2), Vector2(233, 3.4), 10, 2, STEEL, Finish.METAL, 0, 1, 0.6)
		var latch := center + Vector2(side * 121, 0)
		box(latch, Vector2(12, 16), 5, 12, ALLOY, Finish.METAL, 0, 2, 1)
		box(latch + Vector2(side * 2, 0), Vector2(13, 12), 17, 3.5, GRAPHITE, Finish.METAL, 0, 2, 1)
		box(latch + Vector2(side * 2, 0), Vector2(2.4, 10), 20.5, 0.4, ICE, Finish.LED)
		for i in 56:
			if i == 46 or i == 47:
				continue
			var pin := center + Vector2((i - 27.5) * 4, side * 1.36)
			box(pin, Vector2(2.85, 0.45), 10, 8.6, GOLD, Finish.METAL)
			box(pin, Vector2(0.8, 0.38), 18.6, seat - 18.6, COPPER, Finish.METAL)
		var top := Flight.CARD * Vector3(side * MOUNT.x, MOUNT.y, EDGE)
		var base := Vector2(top.x, top.z)
		box(base, Vector2(25, 41), 0, 3, ALLOY, Finish.METAL, 0, 3, 0.8)
		box(base, Vector2(18, 28), 3, top.y - 8, GRAPHITE, Finish.METAL, 0, 2, 0.8)
		box(base, Vector2(18.4, 28.4), top.y - 10, 2, ICE, Finish.LED, 0, 2)
		box(base, Vector2(19, 33), top.y - 5, 5, STEEL, Finish.METAL, 0, 2, 0.7)
		for edge: int in [-1, 1]:
			var bolt := base + Vector2(0, edge * 17)
			cylinder(bolt, 3, 3, 1.2, STEEL, Finish.METAL, 12, 0.45)
			cylinder(bolt, 1.4, 4.2, 0.25, BLACK, Finish.SHADOW, 6)
	pass
