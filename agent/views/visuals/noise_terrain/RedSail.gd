extends MeshInstance3D

## A small battened sail gives the relief a scale reference. Build hull,
## battens, masts and curved cloth into one vertex-colored mesh.
const WOOD := Color("331d24")
const TRIM := Color("ffbc66")
const LANTERN := Color("fff2b6")
var builder := SurfaceTool.new()


func _init() -> void:
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(12):
		var a := i / 6.0 - 1.0
		var b := (i + 1) / 6.0 - 1.0
		for side in [-1.0, 1.0]:
			var start := rail(a, side)
			var end := rail(b, side)
			panel(start, end, Vector3(b * 0.79, -0.07, 0.0), Vector3(a * 0.79, -0.07, 0.0), WOOD)
			panel(start, end, end + Vector3.UP * 0.035, start + Vector3.UP * 0.035, TRIM)
		panel(rail(a, -1.0), rail(b, -1.0), rail(b, 1.0), rail(a, 1.0), Color("874332"))
	add_sail(-0.27, 1.0)
	add_sail(0.49, 0.61)
	for x in [-0.70, 0.76]:
		panel(Vector3(x, 0.21, 0.12), Vector3(x + 0.07, 0.21, 0.12), Vector3(x + 0.07, 0.33, 0.12), Vector3(x, 0.33, 0.12), LANTERN)
	mesh = builder.commit()
	builder = null
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scale = Vector3.ONE * 0.081
	pass


func rail(t: float, side: float) -> Vector3:
	return Vector3(t, 0.12 + 0.19 * pow(t, 4.0), side * 0.21 * (1.0 - t * t))


func add_sail(x: float, extent: float) -> void:
	var foot := Vector3(x, 0.123, 0.0)
	var peak := foot + Vector3.UP * 1.96 * extent
	var bar := Vector3.RIGHT * 0.035
	panel(foot, foot + bar, peak + bar, peak, WOOD)
	panel(peak, peak - Vector3.UP * 0.13, peak + Vector3(0.38, -0.12, 0.0), peak + Vector3(0.13, -0.055, 0.0), Color("ff5121"))
	for i in range(7):
		var v := i / 7.0
		var red := Color("bb2013").lerp(Color("ff6927"), v)
		for j in range(5):
			var u := j / 5.0
			var a := foot + cloth(u, v) * extent
			var b := foot + cloth(u + 0.2, v) * extent
			var c := foot + cloth(u + 0.2, v + 1.0 / 7.0) * extent
			var d := foot + cloth(u, v + 1.0 / 7.0) * extent
			panel(a, b, b.lerp(c, 0.13), a.lerp(d, 0.13), WOOD)
			panel(a.lerp(d, 0.13), b.lerp(c, 0.13), c, d, red.lerp(TRIM, 0.42 * u * u))
	pass


func cloth(u: float, v: float) -> Vector3:
	var arc := sin(PI * v)
	return Vector3(-0.18 + (u - 0.5) * (0.78 - 0.34 * v + 0.28 * arc) - 0.10 * arc,
		0.23 + v * 1.53 + (u - 0.5) * (0.24 - 0.49 * v), 0.18 * sin(PI * u) + u * 0.07)


func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	builder.set_color(tint)
	for point: Vector3 in [a, b, c, a, c, d]:
		builder.add_vertex(point)
	pass
