extends Node3D

## A miniature circuit inside the hollow top wafer. One draw per family of
## repeated structures, irrespective of the number of devices in that family.
const Trip := preload("DieFlight.gd")
const Geometry := preload("BoardMesh.gd")
const Finish := Geometry.Finish
const COPPER := Color("ed8746")
const CHROME := Color("adc6dd")
const SILICON := Color("213358")
const OXIDE := Color("455782")
const LEVELS := [45.0, 88.0, 131.0, 174.0]
const CELL := 52.0

static var batches: Array[MultiMesh] = []
var surface := ShaderMaterial.new()


func _init(flight: Trip) -> void:
	surface.shader = preload("transistors.gdshader")
	if batches.is_empty():
		build(flight)
	for mesh in batches:
		var group := MultiMeshInstance3D.new()
		group.multimesh = mesh
		group.material_override = surface
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(group)
	visible = false
	pass


func update(flight: Trip, color: Color) -> void:
	visible = flight.time > -0.50 and flight.time < Trip.BREACH + 0.62
	if not visible:
		return
	transform = flight.frame
	surface.set_shader_parameter("to_die", transform.affine_inverse())
	surface.set_shader_parameter("spark", flight.leader)
	surface.set_shader_parameter("pulse", color)
	surface.set_shader_parameter("clock", flight.time)
	surface.set_shader_parameter("boost", smoothstep(Trip.ARRIVE - 0.22, Trip.ARRIVE + 0.38, flight.time))
	pass


func batch(shape: Geometry, placements: Array[Transform3D]) -> void:
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.mesh = shape.mesh()
	group.instance_count = placements.size()
	for i in placements.size():
		group.set_instance_transform(i, placements[i])
	batches.append(group)
	pass


## Index nearby path samples per wiring pitch. The widest span plus
## camera clearance fits in one pitch, so a 3 x 3 neighborhood suffices.
func footprint(trip: Trip, low: float, high: float) -> Dictionary[Vector2i, PackedVector2Array]:
	var result: Dictionary[Vector2i, PackedVector2Array] = {}
	for step in ceili(trip.length / 4.0):
		var p := trip.sample(step * 4.0)
		if p.y <= low - 17.0 or p.y >= high + 12.0:
			continue
		var q := Vector2(p.x, p.z)
		var cell := Vector2i((q / CELL).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				var key := cell + Vector2i(x, y)
				if not result.has(key):
					result[key] = PackedVector2Array()
				result[key].append(q)
	return result


func occupied(p: Vector2, half: Vector2, path: Dictionary[Vector2i, PackedVector2Array]) -> bool:
	if p.length_squared() < 68.0 * 68.0:
		return true
	var cell := Vector2i((p / CELL).floor())
	if path.has(cell):
		for q in path[cell]:
			if absf(p.x - q.x) < half.x + 16.0 and absf(p.y - q.y) < half.y + 16.0:
				return true
	return false


func build(trip: Trip) -> void:
	var gates: Array[Transform3D] = []
	var buses: Array[Transform3D] = []
	var columns: Array[Transform3D] = []
	var floor_path := footprint(trip, 0, 22)
	for i in range(-15, 21):
		for j in range(-22, 18):
			var p := Vector2(i * 26 + 13, j * 22 + 11)
			if occupied(p, Vector2(12, 10), floor_path):
				continue
			var height := 0.83 + 0.22 * (posmod(i * 7 + j, 4) / 3.0)
			var orientation := Basis.from_scale(Vector3(1, height, 1))
			if posmod(i + 1, 6) < 3:
				# Keep the contacts inside their pitches on alternating banks.
				orientation = Basis(Vector3.UP, PI * 0.5).scaled(Vector3(1.17, height, 0.83))
			gates.append(Transform3D(orientation, Geometry.xyz(p, 0)))
	for k in LEVELS.size():
		var top: float = LEVELS[k]
		var bottom: float = LEVELS[k - 1] + 4.0 if k > 0 else 0.0
		var along_x := k % 2 == 0
		var axis := Vector2.RIGHT if along_x else Vector2.DOWN
		var half := Vector2(26, 3) if along_x else Vector2(3, 26)
		var mask := footprint(trip, top, top + 4.0)
		var post_mask := footprint(trip, bottom, top)
		var facing := Basis(Vector3.UP, 0.0 if along_x else -PI * 0.5)
		for i in range(-9, 11):
			for j in range(-11, 10):
				var p := Vector2(i, j) * CELL
				for lane: float in [-8.0, 0.0, 8.0]:
					var center := p + axis * 26 + axis.orthogonal() * lane
					if center.length_squared() > 98 * 98 and not occupied(center, half, mask):
						buses.append(Transform3D(facing, Geometry.xyz(center, top)))
				if p.length_squared() < 92 * 92 or occupied(p, Vector2(6, 6), post_mask):
					continue
				var scale_y := (top - bottom) / 40.0
				columns.append(Transform3D(Basis.from_scale(Vector3(1, scale_y, 1)), Geometry.xyz(p, bottom)))
	batch(transistor(), gates)
	batch(bus_span(), buses)
	batch(contact(), columns)
	batch(chamber(), [Transform3D.IDENTITY])
	pass


## Three parallel fins bridge raised source and drain contacts. A perpendicular
## gate folds across all three channels, with a thin luminous oxide seam.
func transistor() -> Geometry:
	var g := Geometry.new()
	g.box(Vector2.ZERO, Vector2(24, 20), 0, 2.3, SILICON, Finish.RESIN, 0, 1, 0.4)
	for z: float in [-5.0, 0.0, 5.0]:
		g.box(Vector2(0, z), Vector2(20, 2.1), 2.3, 6.8, OXIDE, Finish.DIE)
		g.box(Vector2(0, z), Vector2(20, 1.6), 9.1, 0.65, Geometry.ICE, Finish.LED)
	g.box(Vector2.ZERO, Vector2(6, 17.8), 2.3, 14.0, CHROME, Finish.METAL, 0, 0.6, 0.55)
	g.box(Vector2.ZERO, Vector2(4.7, 18.2), 4.0, 14.0, SILICON, Finish.GRILLE)
	g.box(Vector2.ZERO, Vector2(5.2, 17.8), 18, 1.2, COPPER, Finish.METAL)
	g.box(Vector2.ZERO, Vector2(2.2, 13.2), 19.2, 0.42, Geometry.ICE, Finish.VIA)
	for side: int in [-1, 1]:
		var p := Vector2(side * 8.1, 0)
		g.box(p, Vector2(4.4, 14), 3, 10, COPPER, Finish.METAL, 0, 0.55, 0.5)
		g.box(p, Vector2(4.6, 14.2), 11, 0.55, Geometry.WHITE, Finish.COIL)
		for z: float in [-4.2, 0.0, 4.2]:
			g.box(p + Vector2(0, z), Vector2(2.8, 2.8), 13, 1.35, CHROME, Finish.METAL)
	return g


func bus_span() -> Geometry:
	var g := Geometry.new()
	g.box(Vector2.ZERO, Vector2(52, 5.4), 0, 4, COPPER, Finish.METAL, 0, 0, 0.42)
	g.box(Vector2.ZERO, Vector2(52, 5.6), 1.15, 1.2, SILICON, Finish.RESIN)
	g.box(Vector2.ZERO, Vector2(52, 5.68), 1.40, 0.55, Geometry.WHITE, Finish.COIL)
	g.box(Vector2.ZERO, Vector2(52, 1.9), 4.0, 0.18, Geometry.ICE, Finish.VIA)
	g.box(Vector2.ZERO, Vector2(52, 2.3), -0.35, 0.25, Geometry.ICE, Finish.VIA)
	return g


func contact() -> Geometry:
	var g := Geometry.new()
	g.cylinder(Vector2.ZERO, 4.0, 0, 40, COPPER, Finish.METAL, 12)
	g.cylinder(Vector2.ZERO, 4.1, 10, 20, SILICON, Finish.GRILLE, 12)
	for y: float in [0, 36.0]:
		g.cylinder(Vector2.ZERO, 5.6, y, 4.0, CHROME, Finish.METAL, 12, 0.6)
	for y: float in [8, 30.0]:
		g.cylinder(Vector2.ZERO, 4.35, y, 2.0, Geometry.WHITE, Finish.LED, 12)
	return g


## A common shaft connects the two scales. Its inner lining and cut seams stay
## visible during the dive and the reverse move out through the same opening.
func chamber() -> Geometry:
	var g := Geometry.new()
	g.box(Vector2.ZERO, Vector2(1350, 1350), -2, 2, SILICON, Finish.MASK)
	for side in 4:
		var axis := Vector2.from_angle(side * PI / 2)
		g.box(axis * 350, Vector2(530, 1250), 186, 1, SILICON, Finish.MASK, side * PI / 2)
		g.box(axis * 600, Vector2(5, 1220), 0, 186, OXIDE, Finish.RESIN, side * PI / 2)
	g.cylinder(Vector2.ZERO, 63, 0, 5, SILICON, Finish.METAL, 64, 1.4)
	g.cylinder(Vector2.ZERO, 31, 5, 5, COPPER, Finish.METAL, 48, 1.6)
	g.cylinder(Vector2.ZERO, 26, 10, 1.25, SILICON, Finish.DIE, 48)
	for r: float in [12, 21, 32, 48, 56]:
		g.ring(Vector2.ZERO, r, 1.15, 11.4 if r < 30 else 5.3, Geometry.ICE, Finish.LED, 64)
	for i in 64:
		var a := i * TAU / 64
		var axis := Vector2.from_angle(a)
		var next := Vector2.from_angle((i + 1) * TAU / 64)
		var p := axis * 79
		var q := next * 79
		g.quad(Geometry.xyz(p, 140), Geometry.xyz(q, 140), Geometry.xyz(q, 286), Geometry.xyz(p, 286), Geometry.xyz(-axis, 0), SILICON, Vector2(Finish.GRILLE, 0))
		g.box(axis * 39.5, Vector2(12, 2.0), 5.2, 1.7, COPPER, Finish.METAL, a)
		g.box(axis * 75, Vector2(6, 4), 141, 143, COPPER, Finish.METAL, a)
		g.box(axis * 71.9, Vector2(0.5, 1.5), 148, 128, Geometry.ICE, Finish.VIA, a)
		if i % 2 == 0:
			g.box(axis * 67, Vector2(18, 7), 137, 11, CHROME, Finish.METAL, a, 1, 0.8)
			g.box(axis * 65, Vector2(15, 3), 148, 1, Geometry.WHITE, Finish.COIL, a)
	for y: float in [148, 180, 212, 244, 277]:
		g.ring(Vector2.ZERO, 85, 20, y, COPPER, Finish.METAL, 64)
		g.ring(Vector2.ZERO, 69, 4.0, y + 0.4, Geometry.ICE, Finish.LED, 64)
	g.ring(Vector2.ZERO, 86, 16.0, 286.5, CHROME, Finish.METAL, 64)
	g.ring(Vector2.ZERO, 76, 4.5, 287, Geometry.ICE, Finish.LED, 64)
	return g
