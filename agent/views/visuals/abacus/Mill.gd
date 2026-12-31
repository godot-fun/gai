extends RefCounted

## Solid stock for the moving parts of the instrument, milled in rod pitches.
## One surface per reusable part. UV coordinates stay in the local plane
## of each cut so the brushed finish turns with the metal.
const ADDENDUM := 0.84
enum Finish { GOLD, BRONZE, STEEL, BLUED, ENAMEL, IVORY, RUBY, JADE, INK, LUME, GARNET, EMERALD, CRYSTAL }

var base := Transform3D.IDENTITY
var points := PackedVector3Array()
var normals := PackedVector3Array()
var uv := PackedVector2Array()
var finishes := PackedVector2Array()
var indices := PackedInt32Array()


func take() -> Array:
	var data: Array = []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = points
	data[Mesh.ARRAY_NORMAL] = normals
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_TEX_UV2] = finishes
	data[Mesh.ARRAY_INDEX] = indices
	points = PackedVector3Array()
	normals = PackedVector3Array()
	uv = PackedVector2Array()
	finishes = PackedVector2Array()
	indices = PackedInt32Array()
	base = Transform3D.IDENTITY
	return data


func vertex(p: Vector3, n: Vector3, material: int, light: float) -> void:
	points.append(base * p)
	normals.append(base.basis * n)
	uv.append(Vector2(p.x, p.y))
	finishes.append(Vector2(material, light))
	pass


func quad(a: int, b: int, c: int, d: int) -> void:
	indices.append_array(PackedInt32Array([a, c, b, a, d, c]))
	pass


## Straight walls and a polished bevel. Each edge keeps its own normal,
## including the re-entrant corners at the roots of the gear teeth.
func cut(path: PackedVector2Array, z: float, depth: float, bevel: float, material: int, bore: float = 0.0) -> void:
	var count := path.size()
	var inset := PackedVector2Array()
	var hole := PackedVector2Array()
	var sides := PackedVector2Array()
	for i in range(count):
		var edge := path[(i + 1) % count] - path[i]
		sides.append(edge.orthogonal().normalized())
	for i in range(count):
		var miter := (sides[i - 1] + sides[i]) / maxf(0.42, 1.0 + sides[i - 1].dot(sides[i]))
		inset.append(path[i] - bevel * miter)
		if bore > 0.0:
			hole.append(path[i].normalized() * bore)
	var bottom := z - depth * 0.5
	var top := z + depth * 0.5
	for i in range(count):
		var j := (i + 1) % count
		var n := Vector3(sides[i].x, sides[i].y, 0.0)
		var a := Vector3(path[i].x, path[i].y, bottom)
		var b := Vector3(path[j].x, path[j].y, bottom)
		var c := Vector3(inset[i].x, inset[i].y, top)
		var d := Vector3(inset[j].x, inset[j].y, top)
		var rise := Vector3.BACK * (depth - bevel)
		var lip := (n + Vector3.BACK).normalized()
		var k := points.size()
		vertex(a, n, material, 0.34)
		vertex(b, n, material, 0.34)
		vertex(b + rise, n, material, 0.83)
		vertex(a + rise, n, material, 0.83)
		quad(k, k + 1, k + 2, k + 3)
		vertex(a + rise, lip, material, 1.0)
		vertex(b + rise, lip, material, 1.0)
		vertex(d, lip, material, 1.0)
		vertex(c, lip, material, 1.0)
		quad(k + 4, k + 5, k + 6, k + 7)
	# A matching ring of samples along a bore avoids triangulating a
	# polygon with a hole. It also gives every tooth its own top land.
	var first := points.size()
	for i in range(count):
		var p := inset[i]
		vertex(Vector3(p.x, p.y, top), Vector3.BACK, material, 0.94)
		vertex(Vector3(path[i].x, path[i].y, bottom), Vector3.FORWARD, material, 0.56)
		if bore > 0.0:
			var q := hole[i]
			var inward := -Vector3(q.x, q.y, 0.0).normalized()
			vertex(Vector3(q.x, q.y, top), Vector3.BACK, material, 0.88)
			vertex(Vector3(q.x, q.y, bottom), Vector3.FORWARD, material, 0.46)
			vertex(Vector3(q.x, q.y, top), inward, material, 0.63)
			vertex(Vector3(q.x, q.y, bottom), inward, material, 0.26)
	if bore > 0.0:
		for i in range(count):
			var a := first + 6 * i
			var b := first + 6 * ((i + 1) % count)
			quad(a, b, b + 2, a + 2)
			quad(b + 1, a + 1, a + 3, b + 3)
			quad(a + 4, b + 4, b + 5, a + 5)
	else:
		var tris := Geometry2D.triangulate_polygon(inset)
		for i in range(0, tris.size(), 3):
			var a := first + 2 * tris[i]
			var b := first + 2 * tris[i + 1]
			var c := first + 2 * tris[i + 2]
			indices.append_array(PackedInt32Array([a, c, b, a + 1, b + 1, c + 1]))
	pass


func plate(center: Vector3, size: Vector3, corner: float, material: int, angle: float = 0.0) -> void:
	var x := size.x * 0.5
	var y := size.y * 0.5
	# Keep enough of the short land for both adjacent bevel mitres.
	var r := minf(corner, minf(x, y) * 0.68)
	var path := PackedVector2Array([
		Vector2(-x + r, -y), Vector2(x - r, -y), Vector2(x, -y + r), Vector2(x, y - r),
		Vector2(x - r, y), Vector2(-x + r, y), Vector2(-x, y - r), Vector2(-x, -y + r)
	])
	var pose := Transform2D(angle, Vector2(center.x, center.y))
	cut(pose * path, center.z, size.z, minf(0.035, minf(r * 0.68, size.z * 0.37)), material)
	pass


## A turned section, including the underside and the wall of the bore.
func ring(center: Vector3, inner: float, outer: float, depth: float, material: int, steps: int = 48) -> void:
	var bevel := minf(0.043, minf(depth * 0.26, (outer - inner) * 0.27))
	var h := depth * 0.5
	var profile := PackedVector2Array([
		Vector2(inner, -h), Vector2(outer, -h), Vector2(outer, h - bevel),
		Vector2(outer - bevel, h), Vector2(inner + bevel, h), Vector2(inner, h - bevel), Vector2(inner, -h)
	])
	if inner == 0.0:
		profile.resize(5)
		profile[4] = Vector2(0, h)
	lathe(center, profile, material, steps)
	pass


func lathe(center: Vector3, profile: PackedVector2Array, material: int, steps: int) -> void:
	for j in range(1, profile.size()):
		var a := profile[j - 1]
		var b := profile[j]
		var n := (b - a).orthogonal().normalized()
		var first := points.size()
		for i in range(steps):
			var dir := Vector2.from_angle(TAU * i / steps)
			var radial := Vector3(dir.x, dir.y, 0.0)
			var normal := radial * n.x + Vector3.BACK * n.y
			vertex(center + a.x * radial + Vector3.BACK * a.y, normal, material, 0.72 + 0.2 * n.y)
			vertex(center + b.x * radial + Vector3.BACK * b.y, normal, material, 0.9 + 0.1 * n.y)
			var k := first + 2 * i
			var next := first + 2 * ((i + 1) % steps)
			if b.x > 0.0:
				indices.append_array(PackedInt32Array([k, k + 1, next + 1]))
			if a.x > 0.0:
				indices.append_array(PackedInt32Array([k, next + 1, next]))
	pass


## Local +X runs around the dial, -Y points outwards. The last and
## first radial faces use exactly the same angular samples at closure.
func arc(origin: Vector2, inner: float, outer: float, a: float, b: float, z: float, depth: float, material: int, steps: int) -> void:
	var path := PackedVector2Array()
	for i in range(steps + 1):
		path.append(origin + Vector2.UP.rotated(lerpf(a, b, float(i) / steps)) * outer)
	for i in range(steps, -1, -1):
		path.append(origin + Vector2.UP.rotated(lerpf(a, b, float(i) / steps)) * inner)
	# At the terminal corners a wide bevel can cross the next arc
	# sample. Keep the mitre shorter than the first inner chord.
	var limit := 0.84 * inner * absf(b - a) / steps
	var bevel := minf(0.038, minf((outer - inner) * 0.23, depth * 0.32))
	cut(path, z, depth, minf(limit, bevel), material)
	pass


## Rack profile with backlash. The pitch circles determine spacing.
## Above the base circle the flanks follow the involute of the cutter.
static func tooth_profile(count: int, pitch: float) -> PackedVector2Array:
	var module := 2.0 * pitch / count
	var root := pitch - 1.18 * module
	var tip := pitch + ADDENDUM * module
	var pressure := deg_to_rad(20.0)
	var radius := pitch * cos(pressure)
	var half := 0.46 * PI / count + tan(pressure) - pressure
	var flank := PackedVector2Array()
	for i in range(5):
		var r := lerpf(maxf(root + 0.09 * module, radius), tip, float(i) * 0.25)
		var phi := acos(clampf(radius / r, 0.0, 1.0))
		var angle := half - (tan(phi) - phi)
		flank.append(Vector2.from_angle(angle) * r)
	var path := PackedVector2Array()
	for i in range(count):
		var a := TAU * i / count
		var gap := minf(0.86 * PI / count, flank[0].angle() + 0.24 / count)
		path.append(Vector2.from_angle(a - gap) * root)
		for p in flank:
			path.append(Vector2(p.x, -p.y).rotated(a))
		for j in range(flank.size() - 1, -1, -1):
			path.append(flank[j].rotated(a))
		path.append(Vector2.from_angle(a + gap) * root)
	return path


func teeth(count: int, pitch: float, inner: float, z: float, depth: float, material: int) -> void:
	var profile := tooth_profile(count, pitch)
	cut(profile, z, depth, 0.21 * pitch / count, material, inner)
	pass
