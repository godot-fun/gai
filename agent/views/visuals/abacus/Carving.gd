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
enum Finish { BRASS, RAIL, BEAM, INLAY, RUBY, PIN, WIRE }

var surface := SurfaceTool.new()
var vertices := 0


func frame_mesh() -> ArrayMesh:
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rod in range(-4, 5):
		spindle(Vector3(rod, 0, 0), WIRE, INNER, Finish.WIRE)
		for side: float in [-1.0, 1.0]:
			spindle(Vector3(rod, BEAM + side * BEAM_HALF, 0), 0.085, 0.052, Finish.BRASS)
			spindle(Vector3(rod, side * INNER, 0), 0.087, 0.05, Finish.BRASS)
			stud(Vector3(rod, side * RAIL, 0.261), 0.053, Finish.PIN)
	bar(Vector3(0, BEAM, 0), Vector3(4.54, BEAM_HALF, 0.24), Finish.BEAM)
	for side: float in [-1.0, 1.0]:
		bar(Vector3(0, side * RAIL, 0), Vector3(4.91, 0.20, 0.26), Finish.RAIL)
		bar(Vector3(side * POST, 0, 0), Vector3(INNER + 0.01, 0.20, 0.26), Finish.RAIL, PI / 2.0)
		bar(Vector3(side * POST, BEAM, 0), Vector3(0.255, 0.275, 0.29), Finish.BRASS)
		bar(Vector3(side * POST, BEAM, 0.297), Vector3(0.155, 0.155, 0.045), Finish.INLAY, PI / 4.0)
		stud(Vector3(side * POST, BEAM, 0.348), 0.087, Finish.PIN)
		for end: float in [-1.0, 1.0]:
			# A stepped L-shaped brass shoe protects each mortise.
			var joint := Vector3(side * POST, end * RAIL, 0.0)
			bar(joint - Vector3(side * 0.25, 0, 0), Vector3(0.49, 0.218, 0.282), Finish.BRASS)
			bar(joint - Vector3(0, end * 0.31, 0), Vector3(0.24, 0.51, 0.281), Finish.BRASS)
			bar(joint + Vector3(0, 0, 0.29), Vector3(0.217, 0.217, 0.041), Finish.INLAY, PI / 4.0)
			stud(joint + Vector3(0, 0, 0.33), 0.13, Finish.PIN)
			stud(joint + Vector3(0, 0, 0.39), 0.088, Finish.RUBY)
			stud(joint - Vector3(side * 0.56, 0, -0.282), 0.047, Finish.PIN)
			stud(joint - Vector3(0, end * 0.61, -0.282), 0.047, Finish.PIN)
	return surface.commit()


## Sweeping around Y leaves a real bore and two small ferrules around the rod.
func bead_mesh() -> ArrayMesh:
	surface = SurfaceTool.new()
	vertices = 0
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
			vertices += 1
			surface.add_vertex(center + Vector3(axis.x * point.x, point.y, axis.y * point.x * depth))
			if row > 0:
				var a := first + row * segments + i
				var b := first + row * segments + (i + 1) % segments
				quad(a - segments, b - segments, b, a)
	pass


## Cross section through the moulding. Chamfers catch light independently of
## the flat enamel, even on the sides of the instrument during its entrance.
func bar(center: Vector3, half: Vector3, finish: Finish, angle: float = 0.0) -> void:
	var axes := Basis(Vector3.BACK, angle)
	var bevel := minf(0.045, half.z * 0.45)
	var first := vertices
	surface.set_color(Color(float(finish) / 255.0, 0.0, 0.0))
	for layer in range(4):
		var inset := bevel if layer == 0 or layer == 3 else 0.0
		var z := half.z if layer == 0 or layer == 3 else half.z - bevel
		z *= -1.0 if layer < 2 else 1.0
		for corner in range(4):
			var sign_x := -1.0 if corner == 0 or corner == 3 else 1.0
			var sign_y := -1.0 if corner < 2 else 1.0
			var pos := Vector3((half.x - inset) * sign_x, (half.y - inset) * sign_y, z)
			var normal := Vector3(sign_x * 0.10, sign_y, signf(z) * 0.22).normalized()
			if inset > 0.0:
				normal = Vector3(0, 0, signf(z))
			surface.set_normal(axes * normal)
			surface.set_uv(Vector2(pos.x, pos.y))
			vertices += 1
			surface.add_vertex(center + axes * pos)
			if layer > 0:
				var a := first + layer * 4 + corner
				var b := first + layer * 4 + (corner + 1) % 4
				quad(a - 4, a, b, b - 4)
	quad(first, first + 1, first + 2, first + 3)
	quad(first + 12, first + 15, first + 14, first + 13)
	pass


func quad(a: int, b: int, c: int, d: int) -> void:
	surface.add_index(a)
	surface.add_index(b)
	surface.add_index(c)
	surface.add_index(a)
	surface.add_index(c)
	surface.add_index(d)
	pass
