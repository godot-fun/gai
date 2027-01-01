extends MeshInstance3D

## Two states of one folded letter. The rail opens into a pair of wings
## and the bow unfolds a beak. Each face also has a reflected copy.
const FOLDS := preload("Paper.gdshader")
var folds := ShaderMaterial.new()
var lift := 0.0


func _init() -> void:
	name = "Letter"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	folds.shader = FOLDS
	material_override = folds
	custom_aabb = AABB(Vector3(-2.5, -10.0, -2.5), Vector3(5.0, 20.0, 5.0))
	var sheet := SurfaceTool.new()
	sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
	sheet.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for mirror: float in [-1.0, 1.0]:
		for end: float in [-1.0, 1.0]:
			for side: float in [-1.0, 1.0]:
				quarter(sheet, end, side, mirror)
	mesh = sheet.commit()
	pass


static func quarter(sheet: SurfaceTool, end: float, side: float, mirror: float) -> void:
	var tip := Vector3(end * 0.76, 0.32, 0.0)
	var keel := Vector3(end * 0.415, 0.0, side * 0.064)
	var rail := Vector3(0.0, 0.227, side * 0.256)
	var foot := Vector3(0.0, 0.0, side * 0.115)
	var peak := Vector3(0.0, 0.57, 0.0)
	var inner := Vector3(end * 0.415, 0.0, 0.0)

	var belly := Vector3(0.0, -0.125, 0.0)
	var shoulder := Vector3(end * 0.446, 0.055, side * 0.046)
	var back := Vector3(0.0, 0.32, 0.0)
	var joint := Vector3(end * 0.18, 0.137, side * 0.064)
	var wing := Vector3(-0.43, 0.044, side * 1.52)
	var point := Vector3(1.02, 0.87, 0.0) if end > 0.0 else Vector3(-1.27, 0.51, 0.0)
	fold(sheet, [foot, keel, rail], [belly, shoulder, wing], mirror, 0)
	fold(sheet, [tip, rail, keel], [point, joint, shoulder], mirror, 1)
	fold(sheet, [foot, keel, peak], [belly, shoulder, back], mirror, 2)
	fold(sheet, [peak, keel, inner], [back, shoulder, joint], mirror, 3)
	# These creases are closed into the rail and bow until lift-off.
	fold(sheet, [rail, rail, keel], [wing, joint, shoulder], mirror, 4)
	if end > 0.0:
		var beak := Vector3(1.36, 0.57, 0.0)
		var cheek := Vector3(0.92, 0.695, side * 0.046)
		fold(sheet, [tip, tip, tip], [point, cheek, beak], mirror, 5)
	pass


static func fold(sheet: SurfaceTool, boat: Array[Vector3], crane: Array[Vector3], mirror: float, face: int) -> void:
	for i in 3:
		var p := crane[i]
		sheet.set_custom(0, Color(p.x, p.y, p.z, float(absf(p.z) > 1.0)))
		sheet.set_color(Color(float(i == 0), float(i == 1), float(i == 2)))
		sheet.set_uv(Vector2(face, mirror))
		sheet.add_vertex(boat[i])
	pass


## The bird banks once across the stream and heads for the eclipse.
## Its final angle is measured from the moving eye, like the sky shader.
func sail(clock: float, flow: float, flight: float, eye: Vector2, destination: Vector2) -> Vector3:
	var x := 0.63 * sin(clock * 0.54 + 0.43)
	var distance := 6.32 + sin(clock * 0.83) * 0.62 + flow
	var yaw := 0.47 + 0.21 * sin(clock * 0.59)
	var spread := smoothstep(0.025, 0.29, flight)
	var t := smoothstep(0.20, 0.90, flight)
	var beat := (flight - 0.26) * 22.0
	var tilt := Vector2(0.034 * cos(clock * 2.0), 0.094 * sin(clock * 2.71))
	distance += 25.0 * pow(t, 2.35)
	var target := eye + distance * destination
	x = lerpf(x, target.x, t) + 1.61 * sin(TAU * t) * sin(PI * t)
	lift = smoothstep(0.075, 0.35, flight) * 0.93 + (0.10 - 0.1 * cos(beat)) * spread
	lift = lerpf(lift, target.y, smoothstep(0.28, 0.82, flight))
	yaw = lerpf(yaw, 0.49, spread) + 1.08 * t + 0.46 * sin(PI * t)
	tilt = tilt.lerp(Vector2(0.125 - 0.21 * t, -0.29 * sin(t * TAU)), spread)
	position = Vector3(x, 0.0, -distance)
	rotation.y = yaw
	folds.set_shader_parameter("tilt", tilt)
	folds.set_shader_parameter("wing_angle", 0.40 + 0.61 * cos(beat))
	return Vector3(x, distance, yaw)
