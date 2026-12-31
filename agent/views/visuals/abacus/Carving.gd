extends RefCounted

## One pitch between rods is the unit for the whole instrument. The frame faces +Z.
## Build the fixed joinery as a single surface. The seven beads per rod share a lathe.
const BEAM := 0.86
const BEAM_HALF := 0.21
const INNER := 2.74
const PITCH := 0.42
const POST := 4.70
const RAIL := 2.94
const WIRE := 0.043
const SEGMENTS := 48
enum Finish { BRASS, RAIL, BEAM, INLAY, RUBY, PIN, WIRE, SHOE }

var surface := SurfaceTool.new()
var vertices := 0
var mount := Vector2.ZERO


func frame_arrays() -> Array:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rod in range(-4, 5):
		mount = Vector2(rod, BEAM)
		spindle(Vector3(rod, 0, 0), WIRE, INNER, Finish.WIRE)
		for side: float in [-1.0, 1.0]:
			mount.y = BEAM
			spindle(Vector3(rod, BEAM + side * BEAM_HALF, 0), 0.085, 0.052, Finish.BRASS)
			mount.y = side * RAIL
			spindle(Vector3(rod, side * INNER, 0), 0.087, 0.05, Finish.BRASS)
			if absi(rod) < 4:
				stud(Vector3(rod, side * RAIL, 0.262), 0.042, Finish.PIN)
	mount = Vector2(0, BEAM)
	rail(Vector3(0, BEAM, 0), Vector3(4.54, BEAM_HALF, 0.24), Finish.BEAM)
	for side: float in [-1.0, 1.0]:
		mount = Vector2(0.0, side * RAIL)
		rail(Vector3(0, side * RAIL, 0), Vector3(4.91, 0.20, 0.26), Finish.RAIL)
		mount = Vector2(side * POST, 0.0)
		bar(Vector3(side * POST, 0, 0), Vector3(INNER + 0.01, 0.20, 0.26), Finish.RAIL, PI / 2.0)
		mount.y = BEAM
		bar(Vector3(side * POST, BEAM, 0), Vector3(0.255, 0.275, 0.29), Finish.SHOE)
		bar(Vector3(side * POST, BEAM, 0.297), Vector3(0.155, 0.155, 0.045), Finish.INLAY, PI / 4.0)
		stud(Vector3(side * POST, BEAM, 0.348), 0.087, Finish.PIN)
		for end: float in [-1.0, 1.0]:
			# A stepped L-shaped brass shoe protects each mortise.
			mount.y = end * RAIL
			var joint := Vector3(side * POST, end * RAIL, 0.0)
			bar(joint - Vector3(side * 0.25, 0, 0), Vector3(0.49, 0.218, 0.282), Finish.SHOE)
			bar(joint - Vector3(0, end * 0.31, 0), Vector3(0.24, 0.51, 0.281), Finish.SHOE)
			bar(joint + Vector3(0, 0, 0.29), Vector3(0.217, 0.217, 0.041), Finish.INLAY, PI / 4.0)
			stud(joint + Vector3(0, 0, 0.33), 0.13, Finish.PIN)
			stud(joint + Vector3(0, 0, 0.39), 0.092, Finish.RUBY)
			for k in range(8):
				var setting := Vector2.from_angle(TAU * k / 8.0) * 0.126
				stud(joint + Vector3(setting.x, setting.y, 0.343), 0.021, Finish.PIN)
			stud(joint - Vector3(side * 0.56, 0, -0.282), 0.047, Finish.PIN)
			stud(joint - Vector3(0, end * 0.61, -0.282), 0.047, Finish.PIN)
	return surface.commit_to_arrays()


## Sweeping around Y leaves a real bore and two small ferrules around the rod.
func bead_mesh() -> ArrayMesh:
	surface = SurfaceTool.new()
	vertices = 0
	mount = Vector2.ZERO
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := PackedVector2Array([
		Vector2(0.05, -0.201), Vector2(0.095, -0.204), Vector2(0.124, -0.195),
		Vector2(0.134, -0.179), Vector2(0.215, -0.168), Vector2(0.286, -0.147),
		Vector2(0.358, -0.116), Vector2(0.404, -0.077), Vector2(0.427, -0.039),
		Vector2(0.432, -0.013), Vector2(0.430, 0.0)
	])
	for index in range(profile.size() - 2, -1, -1):
		profile.append(profile[index] * Vector2(1.0, -1.0))
	lathe(Vector3.ZERO, profile, SEGMENTS, Finish.BRASS)
	return surface.commit()


func spindle(center: Vector3, radius: float, half_length: float, finish: Finish) -> void:
	lathe(center, PackedVector2Array([Vector2(radius, -half_length), Vector2(radius, half_length)]), 16, finish)
	pass


func stud(center: Vector3, radius: float, finish: Finish) -> void:
	var profile := PackedVector2Array()
	for i in range(9):
		var angle := -PI / 2.0 + float(i) * PI / 8.0
		profile.append(Vector2(cos(angle), sin(angle)) * radius)
	lathe(center, profile, 16, finish, 0.64)
	pass


func lathe(center: Vector3, profile: PackedVector2Array, segments: int, finish: Finish, depth: float = 1.0) -> void:
	surface.set_color(Color(float(finish) / 255.0, 0.0, 0.0))
	var first := vertices
	for row in range(profile.size()):
		var point := profile[row]
		var tangent := profile[mini(row + 1, profile.size() - 1)] - profile[maxi(row - 1, 0)]
		for i in range(segments):
			var axis := Vector2.from_angle(TAU * float(i) / float(segments))
			surface.set_normal(Vector3(axis.x * tangent.y, -tangent.x, axis.y * tangent.y / depth).normalized())
			surface.set_uv(Vector2(point.x, point.y))
			surface.set_uv2(Vector2(center.x, center.y + point.y) if finish == Finish.WIRE else mount)
			vertices += 1
			surface.add_vertex(center + Vector3(axis.x * point.x, point.y, axis.y * point.x * depth))
			if row > 0:
				var a := first + row * segments + i
				var b := first + row * segments + (i + 1) % segments
				quad(a - segments, b - segments, b, a)
	pass


## Cross sections remain circular when the front, back and two bevels
## roll from a straight rail into the three rings of the orrery.
func rail(center: Vector3, half: Vector3, finish: Finish) -> void:
	const STEPS := 144
	const SIDES := 20
	var first := vertices
	var radius := 0.049
	surface.set_color(Color(float(finish) / 255.0, 0.0, 0.0))
	for step in range(STEPS + 1):
		var x := half.x * (2.0 * step / STEPS - 1.0)
		var ring := vertices
		for i in range(SIDES):
			var corner := i / 5
			var angle := (corner + float(i % 5) / 4.0) * PI * 0.5
			var dir := Vector2.from_angle(angle)
			var y := (1.0 if corner == 0 or corner == 3 else -1.0) * (half.y - radius) + radius * dir.x
			var z := (1.0 if corner < 2 else -1.0) * (half.z - radius) + radius * dir.y
			surface.set_normal(Vector3(0, dir.x, dir.y))
			surface.set_uv(Vector2(x, y))
			surface.set_uv2(Vector2(x, center.y))
			surface.add_vertex(center + Vector3(x, y, z))
			vertices += 1
		if step > 0:
			for i in range(SIDES):
				var a := ring + i
				var b := ring + (i + 1) % SIDES
				quad(a - SIDES, a, b, b - SIDES)
	var last := vertices - SIDES
	for i in range(1, SIDES - 1):
		surface.add_index(first)
		surface.add_index(first + i)
		surface.add_index(first + i + 1)
		surface.add_index(last)
		surface.add_index(last + i + 1)
		surface.add_index(last + i)
	pass


## Sweep a rounded rectangle through the two quarter-round mouldings. The
## caps, gilded bevels and edge share positions and tangent normals.
func bar(center: Vector3, half: Vector3, finish: Finish, angle: float = 0.0) -> void:
	const STEPS := 4
	const PERIMETER := 4 * (STEPS + 1)
	var axes := Basis(Vector3.BACK, angle)
	var radius := minf(half.x, half.y) * 0.32
	var bevel := minf(0.044, half.z * 0.47)
	var first := vertices
	surface.set_color(Color(float(finish) / 255.0, 0.0, 0.0))
	for layer in range(2 * (STEPS + 1)):
		var front := layer > STEPS
		var phi := (PI * 0.5) * float(layer - STEPS - int(front)) / STEPS
		var z := (half.z - bevel) * (1.0 if front else -1.0) + bevel * sin(phi)
		var roundness := radius - bevel * (1.0 - cos(phi))
		var ring := vertices
		for corner in range(4):
			var sign_x := -1.0 if corner == 0 or corner == 3 else 1.0
			var sign_y := -1.0 if corner < 2 else 1.0
			var arc_center := Vector2((half.x - radius) * sign_x, (half.y - radius) * sign_y)
			# UV2 holds the attachment point. Pins and shoes move rigidly
			# with their rail while the longer mouldings telescope.
			var socket := mount
			if finish == Finish.RAIL:
				socket.y = sign_x * RAIL
			for i in range(STEPS + 1):
				var dir := Vector2.from_angle(PI + 0.5 * PI * (corner + float(i) / STEPS))
				var xy := arc_center + dir * roundness
				surface.set_normal(axes * Vector3(dir.x * cos(phi), dir.y * cos(phi), sin(phi)))
				surface.set_uv(xy)
				surface.set_uv2(socket)
				surface.add_vertex(center + axes * Vector3(xy.x, xy.y, z))
				vertices += 1
		if layer > 0:
			for i in range(PERIMETER):
				var a := ring + i
				var b := ring + (i + 1) % PERIMETER
				quad(a - PERIMETER, a, b, b - PERIMETER)
	var last := vertices - PERIMETER
	for i in range(1, PERIMETER - 1):
		surface.add_index(first)
		surface.add_index(first + i)
		surface.add_index(first + i + 1)
		surface.add_index(last)
		surface.add_index(last + i + 1)
		surface.add_index(last + i)
	pass


func quad(a: int, b: int, c: int, d: int) -> void:
	surface.add_index(a)
	surface.add_index(b)
	surface.add_index(c)
	surface.add_index(a)
	surface.add_index(c)
	surface.add_index(d)
	pass
