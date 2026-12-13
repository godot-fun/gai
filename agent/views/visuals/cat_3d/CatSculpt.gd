extends RefCounted

## The lip rolls around a recessed ear bowl. Both ears share the indexed surface.
static func ear_mesh() -> ArrayMesh:
	const SIDES := 32
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Height, half-width, depth. Extra rings round off the tip.
	var profile := [Vector3(-0.30, 0.37, 0.24), Vector3(-0.14, 0.414, 0.26),
		Vector3(0.0, 0.365, 0.248), Vector3(0.14, 0.307, 0.213),
		Vector3(0.28, 0.239, 0.17), Vector3(0.39, 0.174, 0.13),
		Vector3(0.48, 0.116, 0.097), Vector3(0.526, 0.077, 0.073),
		Vector3(0.552, 0.039, 0.042), Vector3(0.56, 0.0, 0.0)]
	for row in profile.size():
		var ring: Vector3 = profile[row]
		var tip := row == profile.size() - 1
		for j in (1 if tip else SIDES):
			var angle := TAU * j / SIDES
			var bowl := smoothstep(0.58, 0.96, sin(angle)) * (1.0 - smoothstep(0.22, 0.51, ring.x))
			var z := ring.z * (sin(angle) - 0.36 * bowl) - 0.12 * ring.x * ring.x
			surface.add_vertex(Vector3(ring.y * cos(angle), ring.x, z))
	for row in range(profile.size() - 1):
		for j in SIDES:
			var a := row * SIDES + j
			var b := row * SIDES + (j + 1) % SIDES
			if row == profile.size() - 2:
				for index in [a, b, (row + 1) * SIDES]:
					surface.add_index(index)
			else:
				for index in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					surface.add_index(index)
	surface.generate_normals()
	return surface.commit()


## Shape the forehead, sockets and lower cheeks once. Both ink and paint use this surface.
static func head_mesh(sphere: SphereMesh) -> ArrayMesh:
	var source := sphere.duplicate() as SphereMesh
	source.rings = 54
	source.radial_segments = 56
	return sculpt_mesh(source, sculpt)


static func body_mesh(sphere: SphereMesh) -> ArrayMesh:
	var source := sphere.duplicate() as SphereMesh
	source.rings = 28
	return sculpt_mesh(source, torso)


## Fuller haunches, a narrower waist and round shoulder blades under the collar.
static func torso(p: Vector3) -> Vector3:
	var hip := exp(-9.0 * pow(p.y + 0.49, 2.0))
	var shoulder := exp(-17.0 * pow(p.y - 0.29, 2.0))
	var flank := smoothstep(0.25, 0.84, absf(p.x))
	p.x *= 0.934 + 0.18 * hip + 0.085 * shoulder * flank
	p.z *= 0.96 + 0.09 * hip + 0.07 * shoulder * flank
	p.z += 0.055 * smoothstep(0.25, 0.86, p.z) * exp(-8.0 * pow(p.y + 0.12, 2.0))
	return p


static func sculpt_mesh(source: SphereMesh, shape: Callable) -> ArrayMesh:
	var arrays := source.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in points.size():
		var p := points[i]
		var axis := Vector3.RIGHT if absf(p.y) > 0.96 else Vector3.UP
		var tangent := axis.cross(p).normalized()
		var bitangent := p.cross(tangent)
		var du: Vector3 = shape.call((p + tangent * 0.005).normalized()) - shape.call((p - tangent * 0.005).normalized())
		var dv: Vector3 = shape.call((p + bitangent * 0.005).normalized()) - shape.call((p - bitangent * 0.005).normalized())
		points[i] = shape.call(p)
		normals[i] = du.cross(dv).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func sculpt(p: Vector3) -> Vector3:
	var side := absf(p.x)
	var socket := Vector2(side - 0.38, p.y - 0.03).length_squared()
	var muzzle := Vector2(side - 0.12, p.y + 0.27).length_squared()
	p.z += smoothstep(0.52, 0.8, p.z) * (0.016 * exp(-muzzle * 46.0) - 0.014 * exp(-socket * 32.0))
	p.x *= 1.0 + 0.05 * smoothstep(0.38, 0.86, side) * exp(-12.0 * pow(p.y + 0.34, 2.0))
	p.y -= 0.034 * smoothstep(0.62, 1.0, p.y)
	return p
