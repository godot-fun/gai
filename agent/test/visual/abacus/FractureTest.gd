extends RefCounted

const Fracture := preload("res://agent/views/visuals/abacus/Fracture.gd")
const Prisms := preload("res://agent/views/visuals/abacus/Prisms.gd")


## Every inner cut borders two islands. Every outside edge belongs to
## exactly one. Check the triangles that will be submitted to the GPU as
## well as the topology, including the very short edges at the hub.
func the_pieces_tile_the_glass_without_gaps_test() -> void:
	for bounds: Vector2 in [Vector2(16, 9), Vector2(9, 16), Vector2(11, 10), Vector2(21, 9)]:
		for side: float in [1.0, -1.0]:
			var sheet := Fracture.new()
			sheet.cut(bounds, side)
			assert(sheet.points.size() - sheet.seams.size() + sheet.pieces.size() == 1)
			var seen := PackedByteArray()
			seen.resize(2 * sheet.seams.size())
			var area := 0.0
			for face in sheet.pieces:
				var outline := sheet.polygon(face)
				var triangles := Fracture.triangulate(outline)
				assert(not triangles.is_empty() and triangles.size() % 3 == 0)
				for i in range(0, triangles.size(), 3):
					var a := outline[triangles[i]]
					var b := outline[triangles[i + 1]]
					var c := outline[triangles[i + 2]]
					area += absf((b - a).cross(c - a)) * 0.5
				for i in range(face.size()):
					var step := face[i]
					assert(seen[step] == 0)
					assert(sheet.point(step ^ 1) == outline[(i + 1) % face.size()])
					seen[step] = 1
			assert(absf(area / (sheet.field.x * sheet.field.y) - 1.0) < 0.00001)
			for i in range(sheet.seams.size()):
				var expected := 1 if sheet.seams[i].power == 0.0 else 2
				assert(seen[2 * i] + seen[2 * i + 1] == expected)
	pass


## Before the wave arrives, a crack can only grow from the axle or
## from an existing junction. No other point may start a fresh strike.
func the_first_cracks_radiate_from_the_dial_test() -> void:
	for side: float in [1.0, -1.0]:
		var sheet := Fracture.new()
		sheet.cut(Vector2(16, 9), side)
		var spokes := 0
		var lit := 0
		var arrival: Dictionary[int, float] = {}
		for edge in sheet.seams:
			assert(edge.finish >= edge.start and edge.start >= 0.0)
			if sheet.points[edge.a] == Vector2.ZERO:
				spokes += 1
			if absf(edge.power) > sheet.REBOUND:
				arrival[edge.b] = minf(edge.finish, arrival.get(edge.b, INF))
		for edge in sheet.seams:
			if absf(edge.power) <= sheet.REBOUND:
				continue
			if sheet.points[edge.a] == Vector2.ZERO:
				assert(edge.start < 0.04)
				lit += 1
			else:
				assert(arrival.has(edge.a) and arrival[edge.a] <= edge.start + 0.000001)
		assert(spokes == sheet.SPOKES and lit == ceili(spokes * 0.5))
	pass


## Replay and seek must regenerate the same directions and launch seeds.
func cuts_and_chips_are_reproducible_on_replay_test() -> void:
	var field := Vector2(16.0 / 9.0, 1.0)
	var arrays := Prisms.new().build(field, -1.0)
	var replay := Prisms.new().build(field, -1.0)
	for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_INDEX]:
		assert(arrays[channel] == replay[channel])
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var cuts: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
	var pivots: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	assert(cuts.size() == 4 * vertices.size() and pivots.size() == cuts.size())
	var chips := 0
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in range(vertices.size()):
		if uv[i] == Vector2(3, 1):
			assert(pivots[4 * i + 3] < 0.0 and pivots[4 * i + 3] > -0.023)
			chips += 1
	assert(chips == Prisms.CHIPS)
	pass
