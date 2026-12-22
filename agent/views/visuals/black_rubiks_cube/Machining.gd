extends RefCounted

## All the pieces of one rigid body share a single mesh and draw call. Local UV
## coordinates follow each cut so the tool marks rotate with the stock.
const STEEL := Color("929eac")
const NICKEL := Color("d3dbe0")
const GUNMETAL := Color("4a5563")
const IRON := Color("2c323c")
const RECESS := Color("12161f")
const BRASS := Color("d49b55")
const BRONZE := Color("945427")
const PAINT := Color("c65020")

static var screw_head: Array = []

var frame := Transform3D.IDENTITY
var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var grain := PackedVector2Array()
var indices := PackedInt32Array()


func surface_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = grain
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


func mesh(material: ShaderMaterial) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface_arrays())
	if material != null:
		result.surface_set_material(0, material)
	return result


## Stitch two matching closed contours, winding clockwise from outside.
## Split the normals at the shoulders to catch a thin highlight on each cut.
func band(center: Vector3, a: PackedVector2Array, z0: float, b: PackedVector2Array, z1: float, finish: Color, round_wall: bool = false, turned: bool = true) -> void:
	var origin := frame * center
	var count := a.size()
	var first := vertices.size()
	var flat := z0 == z1
	var normal := frame.basis.z * signf((a[1] - a[0]).cross(b[0] - a[0]))
	# Encode the cutting direction separately from the finish. Circular
	# lands, side cuts and flat stock have different specular lobes.
	var coating := finish
	coating.a = (0.5 if turned else 1.0) if flat else 0.0
	for i: int in count:
		var j := (i + 1) % count
		var left := vertices.size()
		var right := first + 2 * j
		var v0 := frame.basis * Vector3(a[i].x, a[i].y, z0)
		var v1 := frame.basis * Vector3(b[i].x, b[i].y, z1)
		vertices.append(origin + v0)
		vertices.append(origin + v1)
		grain.append(a[i])
		grain.append(b[i])
		if not flat:
			if round_wall:
				var slope := Vector2(z1 - z0, a[i].length() - b[i].length()).normalized()
				var unit := a[i].normalized() * slope.x
				normal = frame.basis * Vector3(unit.x, unit.y, slope.y)
			else:
				# Split only a sharp edge. Both planar lands and circular walls
				# use the following station's two vertices directly.
				right = left + 2
				var v2 := frame.basis * Vector3(a[j].x, a[j].y, z0)
				normal = (v2 - v0).cross(v1 - v0).normalized()
				vertices.append(origin + v2)
				vertices.append(origin + frame.basis * Vector3(b[j].x, b[j].y, z1))
				grain.append(a[j])
				grain.append(b[j])
				normals.append(normal)
				normals.append(normal)
				colors.append(coating)
				colors.append(coating)
		normals.append(normal)
		normals.append(normal)
		colors.append(coating)
		colors.append(coating)
		indices.append_array(PackedInt32Array([left, left + 1, right, right, left + 1, right + 1]))
	pass


## Close a non-convex strip using matching stations on its two rails. A fan
## from one end would bridge the hollow side of a curved counterweight.
func close_strip(path: PackedVector2Array, z: float, front: bool, finish: Color) -> void:
	var first := vertices.size()
	var axis := frame.basis.z if front else -frame.basis.z
	for point: Vector2 in path:
		vertices.append(frame * Vector3(point.x, point.y, z))
		normals.append(axis)
		colors.append(finish)
		grain.append(point)
	for i: int in range((path.size() >> 1) - 1):
		var a := first + i
		var b := first + path.size() - 1 - i
		var pair := PackedInt32Array([a, b, a + 1, a + 1, b, b - 1])
		if not front:
			pair.reverse()
		indices.append_array(pair)
	pass


## Four contours describe a forging with a milled pocket. The web is
## below both flanges so it casts and receives shadows as the link tilts.
func recessed_strip(wall: PackedVector2Array, rim_path: PackedVector2Array, opening: PackedVector2Array, bed: PackedVector2Array, back: float, top: float, depth: float, finish: Color, web: Color) -> void:
	var lip := minf(0.015, depth * 0.48)
	band(Vector3.ZERO, wall, back, wall, top - lip, finish)
	band(Vector3.ZERO, wall, top - lip, rim_path, top, finish.lightened(0.16))
	band(Vector3.ZERO, rim_path, top, opening, top, finish, false, false)
	band(Vector3.ZERO, opening, top, bed, top - depth, finish.darkened(0.23))
	close_strip(bed, top - depth, true, web)
	close_strip(wall, back, false, finish.darkened(0.25))
	pass


## Offset both adjacent edge lines and intersect them at the mitre. A
## radial shrink leaves almost no chamfer along an involute tooth flank.
static func inset_at(outline: PackedVector2Array, i: int, distance: float) -> Vector2:
	var point := outline[i]
	var previous := outline[i - 1].direction_to(point)
	var next := point.direction_to(outline[(i + 1) % outline.size()])
	var bisector := (previous + next).orthogonal()
	return point - bisector * (distance / (1.0 + previous.dot(next)))


## Use the shoulder's polar angle for both lands to keep their triangles
## ordered even where the flanks are nearly radial.
func rim(center: Vector3, outline: PackedVector2Array, bore: float, height: float, bevel: float, finish: Color, round_wall: bool = false) -> void:
	var inside := PackedVector2Array()
	var shoulder := PackedVector2Array()
	var h := height * 0.5
	bevel = minf(bevel, h * 0.84)
	for i: int in outline.size():
		var point := outline[i]
		var edge := point - point.normalized() * bevel if round_wall else inset_at(outline, i, bevel)
		inside.append(edge.normalized() * bore)
		shoulder.append(edge)
	var heel := -h if round_wall else -h + bevel
	if not round_wall:
		band(center, shoulder, -h, outline, heel, finish)
	band(center, outline, heel, outline, h - bevel, finish, round_wall)
	band(center, outline, h - bevel, shoulder, h, finish.lightened(0.12), round_wall)
	band(center, shoulder, h, inside, h, finish)
	band(center, inside, h, inside, -h, finish.darkened(0.30), round_wall)
	band(center, inside, -h, outline if round_wall else shoulder, -h, finish.darkened(0.26))
	pass


func ring(center: Vector3, radius: float, bore: float, height: float, finish: Color, sides: int = 40, bevel: float = 0.012) -> void:
	var path := PackedVector2Array()
	for i: int in sides:
		path.append(Vector2.from_angle(TAU * i / sides) * radius)
	rim(center, path, bore, height, minf(bevel, (radius - bore) * 0.45), finish, sides >= 12)
	pass


## Parallel-sided stock with clipped corners. The zero-depth end of each
## chamfer is kept separate so the edges reflect like a milled part.
func block(center: Vector3, size: Vector3, finish: Color, cut: float = 0.04, angle: float = 0.0) -> void:
	var half := Vector2(size.x, size.y) * 0.5
	var bevel := minf(0.018, minf(half.x, minf(half.y, size.z)) * 0.24)
	var corner := minf(cut, minf(half.x, half.y) * 0.68)
	var wall := PackedVector2Array()
	var top := PackedVector2Array()
	for side: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		for i: int in 2:
			var x_cut := (i == 1) == (side.x == side.y)
			var delta := Vector2(corner, 0.0) if x_cut else Vector2(0.0, corner)
			wall.append(((half - delta) * side).rotated(angle))
			top.append(((half - delta * maxf(0.75, 1.0 - 0.55 * bevel / corner) - Vector2.ONE * bevel) * side).rotated(angle))
	var h := 0.5 * size.z
	band(center, wall, -h, wall, h - bevel, finish)
	band(center, wall, h - bevel, top, h, finish.lightened(0.16))
	for sign_z: int in [-1, 1]:
		var profile := top if sign_z == 1 else wall
		var first := vertices.size()
		for point: Vector2 in profile:
			vertices.append(frame * (center + Vector3(point.x, point.y, sign_z * h)))
			normals.append(frame.basis.z * sign_z)
			colors.append(finish)
			grain.append(point.rotated(-angle))
		for i: int in range(1, profile.size() - 1):
			indices.append_array(PackedInt32Array([first, first + i + 1, first + i] if sign_z == 1 else [first, first + i, first + i + 1]))
	pass


## Initialise the common die before issuing independent machining jobs.
static func prepare_screw_head() -> void:
	if screw_head.is_empty():
		var tool := new()
		tool.cut_screw_head()
		screw_head = tool.surface_arrays()
		screw_head.make_read_only()
	pass


## Stamp the same unit head into each rigid part. Transform its local
## machining coordinates with the radius, but leave the normals unit length.
func screw(point: Vector3, radius: float = 0.063) -> void:
	prepare_screw_head()
	var first := vertices.size()
	var points: PackedVector3Array = screw_head[Mesh.ARRAY_VERTEX]
	var directions: PackedVector3Array = screw_head[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = screw_head[Mesh.ARRAY_TEX_UV]
	vertices.append_array(Transform3D(frame.basis.scaled(Vector3.ONE * radius), frame * point) * points)
	normals.append_array(Transform3D(frame.basis, Vector3.ZERO) * directions)
	grain.append_array(Transform2D.IDENTITY.scaled(Vector2.ONE * radius) * uv)
	colors.append_array(screw_head[Mesh.ARRAY_COLOR])
	for index: int in screw_head[Mesh.ARRAY_INDEX]:
		indices.append(first + index)
	pass


## Round shoulder, conical lip and a recessed hex drive. Pair each edge of
## the hexagon with matching segments of the outer circle to seal the opening.
func cut_screw_head() -> void:
	const PER_FLAT := 5
	const SIDES := PER_FLAT * 6
	var edge := PackedVector2Array()
	var land := PackedVector2Array()
	var socket := PackedVector2Array()
	var bottom := PackedVector2Array()
	for i: int in SIDES:
		var theta := TAU * i / SIDES
		var unit := Vector2.from_angle(theta)
		var distance := cos(fposmod(theta, PI / 3.0) - PI / 6.0)
		edge.append(unit)
		land.append(unit * 0.853)
		socket.append(unit * (0.449 / distance))
		bottom.append(unit * (0.38 / distance))
	var top := 0.29
	band(Vector3.ZERO, edge, -top, edge, top * 0.46, GUNMETAL, true)
	band(Vector3.ZERO, edge, top * 0.46, land, top, NICKEL, true)
	band(Vector3.ZERO, land, top, socket, top, STEEL)
	band(Vector3.ZERO, socket, top, bottom, top * 0.7, GUNMETAL)
	band(Vector3.ZERO, bottom, top * 0.7, bottom, 0.0, IRON)
	var first := vertices.size()
	for i: int in 6:
		var p := bottom[i * PER_FLAT]
		vertices.append(Vector3(p.x, p.y, 0))
		colors.append(RECESS)
		grain.append(p)
		normals.append(frame.basis.z)
	for i: int in range(1, 5):
		indices.append_array(PackedInt32Array([first, first + i + 1, first + i]))
	pass


## Bend a tube along a planar path. Fillet each elbow before sweeping the
## section, so the reflected strip can run continuously through the bend.
func pipe(path: PackedVector2Array, z: float, radius: float, bend: float, finish: Color) -> void:
	var points := PackedVector2Array([path[0]])
	for i: int in range(1, path.size() - 1):
		var enter := path[i].direction_to(path[i - 1])
		var leave := path[i].direction_to(path[i + 1])
		var center := path[i] + (enter + leave) * bend
		for j: int in 13:
			points.append(center - leave.slerp(enter, j / 12.0) * bend)
	points.append(path[path.size() - 1])
	const SIDES := 20
	var first := vertices.size()
	for i: int in points.size():
		var tangent := points[maxi(i - 1, 0)].direction_to(points[mini(i + 1, points.size() - 1)])
		var normal := Vector3(-tangent.y, tangent.x, 0.0)
		var axis := Vector3(points[i].x, points[i].y, z)
		for j: int in SIDES:
			var theta := TAU * j / SIDES
			var n := normal * cos(theta) + Vector3.BACK * sin(theta)
			vertices.append(frame * (axis + n * radius))
			normals.append(frame.basis * n)
			colors.append(finish)
			grain.append(points[i])
			if i + 1 < points.size():
				var a := first + i * SIDES + j
				var b := first + i * SIDES + (j + 1) % SIDES
				indices.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	pass


## Sweep each edge of a trapezoidal cutter about Y, advancing one pitch
## per turn. Its flanks lean along the helix as well as across the shaft.
## Mirror the axial coordinates and winding for the opposite hand.
func thread(profile: PackedVector2Array, pitch: float, turns: int, side: int, finish: Color) -> void:
	const STEPS := 28
	var length := turns * STEPS
	for i: int in range(profile.size() - 1):
		var edge := profile[i + 1] - profile[i]
		var first := vertices.size()
		var color := finish if is_zero_approx(edge.x) else finish.darkened(0.14)
		for j: int in range(length + 1):
			var angle := -TAU * (j % STEPS) / STEPS
			var radial := Vector3(cos(angle), 0.0, sin(angle))
			var tangent := Vector3(-radial.z, 0.0, radial.x)
			var offset := pitch * (0.15 + float(j) / STEPS)
			for end: int in 2:
				var p := profile[i + end]
				var height := side * (offset + p.y)
				var cross_axis := Vector3.UP * side + tangent * (pitch / (TAU * p.x))
				var normal := (radial * edge.y - cross_axis * edge.x).normalized()
				vertices.append(radial * p.x + Vector3.UP * height)
				normals.append(normal)
				grain.append(Vector2(height, angle * p.x))
				colors.append(color)
			if j < length:
				var a := first + 2 * j
				var quad := PackedInt32Array([a, a + 1, a + 2, a + 2, a + 1, a + 3])
				if side < 0:
					quad.reverse()
				indices.append_array(quad)
	pass


## A unit-length spring can compress along the piston guide.
func helix(radius: float, turns: float, wire: float, finish: Color, sides: int = 12, segments: int = 36) -> void:
	var steps := ceili(absf(turns) * segments)
	var first := vertices.size()
	for i: int in range(steps + 1):
		var t := float(i) / steps
		var phi := TAU * turns * t
		var radial := Vector3(cos(phi), 0.0, sin(phi))
		var tangent := Vector3(-sin(phi), 0.0, cos(phi))
		var cross_axis := (Vector3.UP * (TAU * turns * radius) - tangent).normalized()
		var center := Vector3.UP * t + radial * radius
		for j: int in sides:
			var theta := TAU * j / sides
			var normal := radial * cos(theta) + cross_axis * sin(theta)
			vertices.append(center + normal * wire)
			normals.append(normal)
			grain.append(Vector2(t, theta))
			colors.append(finish)
			if i < steps:
				var a := first + i * sides + j
				var b := first + i * sides + (j + 1) % sides
				indices.append_array(PackedInt32Array([a, a + sides, b, b, a + sides, b + sides]))
	pass


## Involute flanks sampled from the base circle to the addendum. The small
## allowance at the pitch circle keeps the two sides clear during meshing.
static func gear_outline(teeth: int, modulus: float, internal: bool = false) -> PackedVector2Array:
	var pitch := modulus * teeth * 0.5
	var hand := -1.0 if internal else 1.0
	var root := pitch - hand * modulus * 1.25
	var tip := pitch + hand * modulus
	var pressure := deg_to_rad(20.0)
	var base := pitch * cos(pressure)
	var half_width := (PI * 0.5 - 0.052) / teeth + hand * (tan(pressure) - pressure)
	var flank := PackedVector2Array()
	for i: int in 4:
		var radius := lerpf(maxf(base, root + hand * 0.12 * modulus), tip, float(i) / 3.0)
		var angle := acos(clampf(base / radius, 0.0, 1.0))
		flank.append(Vector2(radius, half_width - hand * (tan(angle) - angle)))
	var result := PackedVector2Array()
	for tooth: int in teeth:
		var middle := TAU * (tooth + (0.5 if internal else 0.0)) / teeth
		var fillet := (flank[0].y if internal else half_width) + 0.16 / teeth
		result.append(Vector2.from_angle(middle - fillet) * root)
		for sample: Vector2 in flank:
			result.append(Vector2.from_angle(middle - sample.y) * sample.x)
		for index: int in range(flank.size() - 1, -1, -1):
			result.append(Vector2.from_angle(middle + flank[index].y) * flank[index].x)
		result.append(Vector2.from_angle(middle + fillet) * root)
	# An internal tooth thickens towards the outside. Reverse its winding
	# so the same shoulder cutter offsets into the metal, away from the bore.
	if internal:
		result.reverse()
	return result
