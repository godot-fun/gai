extends MeshInstance2D

## Two wingtip vortices sampled at a fixed cadence, independent of display
## refresh. Keep control points in normalized space so resizing can't stretch
## one end of a filament while leaving the other at the old window position.
const Trail := preload("res://agent/views/visuals/murmuration/MurmurationTrail.gd")
const Swift := preload("res://agent/views/visuals/murmuration/MurmurationSwift.gd")
const THREADS := preload("res://agent/views/visuals/murmuration/MurmurationWake.gdshader")
const HISTORY := 32
const INTERVAL := 1.0 / 48.0
const STRANDS := 9
const MOTES := 680
const GUSTS := 7

var threads := ShaderMaterial.new()
var history := Trail.new(HISTORY, INTERVAL)
var gusts := PackedVector4Array()


func _init(source: Mesh = null) -> void:
	name = "Slipstream" if source != null else "WingtipVortices"
	threads.shader = THREADS
	threads.set_shader_parameter("draft", source != null)
	material = threads
	visible = false
	gusts.resize(GUSTS)
	if source != null:
		mesh = source
		return
	var vertices := PackedVector2Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for strip in 2 * STRANDS:
		for row in range(HISTORY + 1):
			var n := vertices.size()
			for edge in [-1.0, 1.0]:
				vertices.append(Vector2(row, strip))
				uv.append(Vector2(edge, float(row) / HISTORY))
			if row < HISTORY:
				indices.append_array(PackedInt32Array([n, n + 1, n + 2, n + 2, n + 1, n + 3]))
	# The same strip history also drives the airborne flecks shedding from
	# both outer primaries. One more quad on each side catches the tip light.
	for side in 2:
		for i in range(MOTES + 1):
			var n := vertices.size()
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				vertices.append(Vector2(i, 2 * STRANDS + side))
				uv.append(corner)
			indices.append_array(PackedInt32Array([n, n + 1, n + 2, n + 2, n + 3, n]))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_TEX_UV] = uv
	data[Mesh.ARRAY_INDEX] = indices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	mesh = ribbon
	pass


func reset() -> void:
	visible = false
	history.reset()
	gusts.fill(Vector4.ZERO)
	pass


func layout(extent: Vector2, unit: float, pixel_ratio: float) -> void:
	(mesh as ArrayMesh).custom_aabb = AABB(Vector3.ZERO, Vector3(extent.x, extent.y, 1.0))
	threads.set_shader_parameter("resolution", Vector4(extent.x, extent.y, unit, pixel_ratio))
	pass


func record(time: float, pair: Vector4, energy: float) -> void:
	history.record(time, pair, energy)
	visible = history.active
	if not visible:
		return
	threads.set_shader_parameter("path", history.points)
	threads.set_shader_parameter("pressure", history.strengths)
	threads.set_shader_parameter("clock", Vector2(time, history.fraction / INTERVAL))
	pass


func follow_pointer(time: float, extent: Vector2, breeze: Vector3, moving: bool) -> void:
	if not moving:
		if visible:
			reset()
		return
	var pos := Vector2(breeze.x, breeze.y) / extent
	var energy := smoothstep(0.12, 0.95, breeze.z)
	record(time, Vector4(pos.x, pos.y, pos.x, pos.y), energy)
	pass


func follow(time: float, extent: Vector2, lead: Swift) -> void:
	if lead.visible:
		var a := lead.wingtip(-1.0) / extent
		var b := lead.wingtip(1.0) / extent
		var span := lead.size.x * lead.scale.x / minf(extent.x, extent.y)
		record(time, Vector4(a.x, a.y, b.x, b.y), lead.modulate.a * smoothstep(0.03, 0.24, span))
	elif visible:
		record(time, history.points[0], 0.0)
	if not visible:
		return
	# The two rolls share a centreline. Pass a few samples to the rest of
	# the flock, with a softer, wider radius as the wake dissipates.
	for i in GUSTS:
		var j := i * 4
		var sample := history.sample(j)
		var a := Vector2(sample.x, sample.y) * extent
		var b := Vector2(sample.z, sample.w) * extent
		var pos := (a + b) * 0.5
		var weight := history.pressure(j)
		gusts[i] = Vector4(pos.x, pos.y, a.distance_to(b) * 0.5, weight * (1.0 - float(i) / GUSTS))
	pass
