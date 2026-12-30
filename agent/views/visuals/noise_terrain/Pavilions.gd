extends MeshInstance3D

## Roofs, eaves and latticework share a mesh. Each building carries its
## survey coordinate in UV, so the whole structure follows a single footing.
# Survey position, footprint radius, elevation of the stone terrace.
const SITES := [
	Vector4(0.335, 0.591, 0.057, 0.244),
	Vector4(0.247, 0.630, 0.031, 0.179),
	Vector4(0.433, 0.644, 0.033, 0.167),
]
const TILES := Color("233450")
const EAVES := Color("ff9834")
const TIMBER := Color("982718")
const LIGHT := Color("ffdd85")
const STONE := Color("30323e")
var builder := SurfaceTool.new()


func _init() -> void:
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(SITES.size()):
		var site: Vector4 = SITES[i]
		pavilion(Vector2(site.x, site.y), 4 if i == 0 else 1, site.z)
	mesh = builder.commit()
	builder = null
	custom_aabb = AABB(Vector3(-0.3, -0.1, -0.6), Vector3(1.6, 1.0, 1.6))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass


func pavilion(site: Vector2, floors: int, radius: float) -> void:
	builder.set_uv(site)
	var y := radius * 0.095
	tier(-radius * 1.56, y, radius * 0.64, radius * 0.64, STONE)
	tier(y, y + radius * 0.10, radius * 0.78, radius * 0.78, TIMBER)
	y += radius * 0.1
	for level in range(floors):
		var r := radius * pow(0.875, level)
		tier(y, y + r * 0.50, r * 0.48, r * 0.48, TIMBER)
		for side in range(6):
			var angle := TAU * side / 6.0
			var a := Vector3(cos(angle), 0, sin(angle)) * r * 0.495
			var b := a.rotated(Vector3.UP, TAU / 6.0)
			for pane in range(3):
				var start := a.lerp(b, (pane + 0.16) / 3.0)
				var end := a.lerp(b, (pane + 0.81) / 3.0)
				var bottom := Vector3.UP * (y + 0.09 * r)
				var top := Vector3.UP * (y + 0.38 * r)
				panel(start + bottom, end + bottom, end + top, start + top, LIGHT)
		y += r * 0.50
		roof(y, r)
		y += r * 0.43
	tier(y, y + radius * 0.53, radius * 0.26, 0.0, TILES)
	tier(y + radius * 0.32, y + radius * 1.01, radius * 0.055, 0.0, EAVES)
	pass


func roof(y: float, radius: float) -> void:
	for side in range(6):
		var angle := TAU * side / 6.0
		var a := Vector3(cos(angle), 0, sin(angle)) * radius
		var b := a.rotated(Vector3.UP, TAU / 6.0)
		for segment in range(6):
			var left := a.lerp(b, segment / 6.0)
			var right := a.lerp(b, (segment + 1) / 6.0)
			var tip_a := left + Vector3.UP * (y + radius * 0.17 * pow(absf(segment / 3.0 - 1.0), 3.0))
			var tip_b := right + Vector3.UP * (y + radius * 0.17 * pow(absf((segment + 1) / 3.0 - 1.0), 3.0))
			var mid := Vector3.UP * (y + radius * 0.13)
			var top := Vector3.UP * (y + radius * 0.45)
			var trim := Vector3.DOWN * radius * 0.058
			panel(tip_a, tip_b, tip_b + trim, tip_a + trim, EAVES)
			if segment == 0:
				var corner := tip_a * Vector3(0.91, 1.0, 0.91)
				var edge := Vector3.RIGHT * radius * 0.037
				var drop := Vector3.DOWN * radius * 0.14
				panel(corner - edge, corner + edge, corner + edge + drop, corner - edge + drop, LIGHT)
			panel(tip_a, tip_b, right * 0.63 + mid, left * 0.63 + mid, TILES)
			panel(left * 0.63 + mid, right * 0.63 + mid, right * 0.33 + top, left * 0.33 + top, TILES)
	pass


func tier(y0: float, y1: float, r0: float, r1: float, tint: Color) -> void:
	for side in range(6):
		var angle := TAU * side / 6.0
		var a := Vector3(cos(angle), 0, sin(angle))
		var b := a.rotated(Vector3.UP, TAU / 6.0)
		panel(a * r0 + Vector3.UP * y0, b * r0 + Vector3.UP * y0, b * r1 + Vector3.UP * y1, a * r1 + Vector3.UP * y1, tint)
	pass


func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var n := (b - a).cross(d - a).normalized()
	var diffuse := maxf(0.0, n.dot(Vector3(0.62, 0.71, -0.33)))
	builder.set_color(tint if tint == LIGHT else tint * (0.71 + 0.72 * diffuse))
	for point: Vector3 in [a, b, c, a, c, d]:
		builder.add_vertex(point)
	pass
