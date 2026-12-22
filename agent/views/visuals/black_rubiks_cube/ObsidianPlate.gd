extends RefCounted

const Cut := preload("res://agent/views/visuals/black_rubiks_cube/Machining.gd")

## Cross-section of the raised obsidian tile from the outer wall to the glass.
## Each row gives the inset, height and angle of the outward normal in degrees.
const PROFILE := [
	# The thin titanium retainer is seated inside the rounded shell.
	Vector3(-0.017, -0.0110, 90.0),
	Vector3(-0.017, 0.0030, 88.0),
	Vector3(-0.015, 0.0065, 44.0),
	Vector3(-0.012, 0.0080, 12.0),
	Vector3(-0.008, 0.0080, -8.0),
	Vector3(-0.005, 0.0055, -36.0),
	Vector3(0.000, 0.0055, 20.0),
	Vector3(0.000, 0.0090, 90.0),
	Vector3(0.002, 0.0120, 44.0),
	Vector3(0.008, 0.0165, 28.0),
	Vector3(0.012, 0.0175, 0.0),
	Vector3(0.016, 0.0170, -24.0),
	Vector3(0.020, 0.0130, -28.0),
	Vector3(0.023, 0.0130, 22.0),
	Vector3(0.032, 0.0185, 22.0),
	Vector3(0.043, 0.0210, 6.0),
	Vector3(0.058, 0.0217, 0.0),
]
const HALF := 0.436
const RADIUS := 0.092
const SEGMENTS := 8
const LEAVES := 9
const LEAF_VERTICES := 8
const PIN_RADIUS := 0.158
const MIN_APERTURE := 0.041
const MAX_APERTURE := 0.095
const FASTENER_CENTER := Vector2(0.329, 0.329)
const FASTENER_RADIUS := 0.036


## Native generation runs once for the whole set. The shader takes several
## cuts of this tileable stone field at different depths and orientations.
static func flow_image() -> Image:
	var field := FastNoiseLite.new()
	field.seed = 6831
	field.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	field.fractal_octaves = 3
	field.frequency = 0.041
	field.fractal_gain = 0.43
	var image := field.get_seamless_image(384, 384)
	image.generate_mipmaps()
	return image


## Only the outward surface is exposed. Build nested rounded rectangles instead
## of flattening a closed box, preserving the actual normals of both bevels.
static func build() -> ArrayMesh:
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	for sample: Vector3 in PROFILE:
		var tilt := deg_to_rad(sample.z)
		for corner: int in 4:
			var start := corner * PI * 0.5
			var center := Vector2.from_angle(start + PI * 0.25).sign() * (HALF - RADIUS)
			for step: int in range(SEGMENTS + 1):
				var outward := Vector2.from_angle(start + step * PI * 0.5 / SEGMENTS)
				var point := center + outward * (RADIUS - sample.x)
				positions.append(Vector3(point.x, point.y, sample.y))
				normals.append(Vector3(outward.x * sin(tilt), outward.y * sin(tilt), cos(tilt)))
	var plate := Cut.new()
	plate.vertices = positions
	plate.normals = normals
	plate.indices = ring_indices(positions.size(), 4 * (SEGMENTS + 1))
	plate.colors.resize(positions.size())
	plate.colors.fill(Color.WHITE)
	plate.grain.resize(positions.size())
	var outer := positions.size() - 4 * (SEGMENTS + 1)
	var flat := positions[outer]
	var corner := PackedVector2Array([Vector2.ZERO, Vector2(flat.x, 0)])
	for i: int in range(SEGMENTS + 1):
		var v := positions[outer + i]
		corner.append(Vector2(v.x, v.y))
	corner.append(Vector2(0, flat.x))
	for index: int in 4:
		plate.frame = Transform3D(Basis(Vector3.BACK, index * PI * 0.5), Vector3.ZERO)
		if index % 2 == 0:
			countersink(plate, corner, flat.z)
		else:
			var first := plate.vertices.size()
			for p: Vector2 in corner:
				plate.vertices.append(plate.frame * Vector3(p.x, p.y, flat.z))
				plate.normals.append(Vector3.BACK)
				plate.colors.append(Color.WHITE)
				plate.grain.append(p)
			for i: int in range(1, corner.size() - 1):
				plate.indices.append_array(PackedInt32Array([first, first + i + 1, first + i]))
	return plate.mesh(null)


## Subdivide long straight edges by angle about the hole, keeping every
## original corner vertex. The resulting annulus has a round opening and
## joins the bevel without a second draw call for each of the 108 bolts.
static func countersink(plate: Cut, corner: PackedVector2Array, top: float) -> void:
	var outline := PackedVector2Array()
	var edge := PackedVector2Array()
	var throat := PackedVector2Array()
	var seat := PackedVector2Array()
	for i: int in corner.size():
		var p := corner[i] - FASTENER_CENTER
		var q := corner[(i + 1) % corner.size()] - FASTENER_CENTER
		var angle := p.angle_to(q)
		var steps := ceili(angle * 16.0 / PI)
		for j: int in steps:
			var axis := p.normalized().rotated(angle * j / steps)
			var along := p.cross(axis) / (p - q).cross(axis)
			outline.append(p.lerp(q, along))
			edge.append(axis * 0.047)
			throat.append(axis * 0.041)
			seat.append(axis * 0.032)
	var center := Vector3(FASTENER_CENTER.x, FASTENER_CENTER.y, 0.0)
	plate.band(center, outline, top, edge, top, Color.WHITE)
	plate.band(center, edge, top, throat, 0.015, Cut.STEEL, true)
	plate.band(center, throat, 0.015, throat, 0.009, Cut.IRON, true)
	plate.band(center, throat, 0.009, seat, 0.009, Cut.RECESS)
	plate.screw(center + Vector3.BACK * 0.0113, FASTENER_RADIUS)
	pass


## Turn the concentric ridges of the bezel on a lathe. Radius decreases
## towards the lens, with the crown standing proud of the polished face.
static func build_bezel() -> ArrayMesh:
	# Six samples per flute on the outer crown.
	const STEPS := 324
	const SECTION := [
		Vector3(0.338, 0.020, 88.0),
		Vector3(0.335, 0.026, 58.0),
		Vector3(0.327, 0.040, 39.0),
		Vector3(0.321, 0.042, 0.0),
		Vector3(0.316, 0.041, -30.0),
		Vector3(0.311, 0.038, 0.0),
		Vector3(0.308, 0.040, 43.0),
		Vector3(0.303, 0.049, 44.0),
		Vector3(0.299, 0.052, 0.0),
		Vector3(0.293, 0.052, 0.0),
		Vector3(0.288, 0.048, -48.0),
		Vector3(0.286, 0.042, -73.0),
		Vector3(0.285, 0.024, -88.0),
		Vector3(0.284, 0.023, -16.0),
		Vector3(0.172, 0.023, 0.0),
		Vector3(0.170, 0.024, 35.0),
		Vector3(0.169, 0.042, 88.0),
		Vector3(0.167, 0.043, 0.0),
		Vector3(0.150, 0.043, 0.0),
		Vector3(0.143, 0.046, 32.0),
		Vector3(0.140, 0.046, 0.0),
		Vector3(0.136, 0.041, -47.0),
		Vector3(0.136, 0.028, -90.0),
	]
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for profile: Vector3 in SECTION:
		var tilt := deg_to_rad(profile.z)
		for index: int in STEPS:
			var spoke := Vector2.from_angle(TAU * index / STEPS)
			vertices.append(Vector3(spoke.x * profile.x, spoke.y * profile.x, profile.y))
			normals.append(Vector3(spoke.x * sin(tilt), spoke.y * sin(tilt), cos(tilt)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = ring_indices(vertices.size(), STEPS)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The pivot has a fixed radius. A leaf edge is tangent to the opening,
## so the angle at the centre follows from the resulting right triangle.
static func iris_corner(aperture: float) -> Vector2:
	const HALF_PITCH := PI / LEAVES
	var angle := HALF_PITCH - acos(aperture / PIN_RADIUS)
	return Vector2.from_angle(angle) * (aperture / cos(HALF_PITCH))


## Each iris leaf runs between two adjacent tangents. Its two long edges
## share their XY coordinates with the neighbouring leaves, but the leading
## edge sits higher, casting a fine shadow on the next leaf.
static func build_iris() -> ArrayMesh:
	const PITCH := TAU / LEAVES
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var pins := PackedVector2Array()
	var indices := PackedInt32Array()
	for i: int in LEAVES:
		var start := vertices.size()
		var pin := Vector2.from_angle(PITCH * i)
		for row: int in 2:
			var p := iris_corner(MIN_APERTURE).rotated(PITCH * i) if row == 0 else pin * PIN_RADIUS
			for col: int in 2:
				var point := p.rotated(float(col) * PITCH)
				vertices.append(Vector3(point.x, point.y, 0.035 - 0.003 * col))
				normals.append(Vector3.BACK)
				uv.append(Vector2(col, row))
				pins.append(pin.rotated(float(col) * PITCH))
		indices.append_array(PackedInt32Array([start, start + 1, start + 2, start + 2, start + 1, start + 3]))
		# Close the vertical step between leaves. Without this wall the
		# objective shows through hairline gaps at grazing angles.
		var wall := vertices.size()
		var axis := vertices[start].direction_to(vertices[start + 2])
		for level: int in 2:
			for row: int in 2:
				var p := vertices[start + row * 2]
				vertices.append(p - Vector3.BACK * 0.003 * level)
				normals.append(Vector3(axis.y, -axis.x, 0))
				uv.append(Vector2(0, row))
				pins.append(pin)
		indices.append_array(PackedInt32Array([wall, wall + 1, wall + 2, wall + 2, wall + 1, wall + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = pins
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Stitch corresponding samples of adjacent contours, leaving the inside open.
static func ring_indices(count: int, steps: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for start: int in range(0, count - steps, steps):
		for i: int in steps:
			var a := start + i
			var b := start + (i + 1) % steps
			indices.append_array(PackedInt32Array([a, a + steps, b, b, a + steps, b + steps]))
	return indices
