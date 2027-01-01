extends RefCounted

## Each opening is a tilted rectangle in front of the same pinhole camera.
## Store inverse projections once per frame so the shader only needs three
## dot products per plane, and the inscriptions can use the forward maps.
const COUNT := 16
const STRIDE := 3
const CORNERS := [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]

var planes := PackedVector4Array()
var projections: Array[Basis] = []
var focus := Vector2.ZERO
var radius := 0.0
var count := 0
var travel := 0.0


func _init() -> void:
	planes.resize(STRIDE * COUNT)
	projections.resize(COUNT)
	pass


func configure(extent: Vector2, depth: float, phase: float, energy: float, closure: float, wave: Vector2, eye: Vector2 = Vector2.ZERO) -> void:
	var wide := smoothstep(0.85, 1.85, extent.x / maxf(1.0, extent.y))
	var span := minf(extent.x * 0.89, extent.y)
	var anchor := Vector2(0.5 + 0.132 * wide, 0.551)
	var sway := Vector2(0.036 * cos(phase * 0.47), 0.027 * sin(phase * 0.59))
	focus = anchor * extent + span * sway
	var opening := smoothstep(0.0, 3.25, depth) * (1.0 - smoothstep(0.12, 0.86, closure))
	radius = span * (0.251 + 0.036 * wide) * opening
	radius *= 1.0 + 0.035 * sin(phase * 1.24) + 0.045 * energy - 0.036 * wave.y
	var pitch := -0.25 + 0.15 * cos(phase * 0.61) - eye.y * 0.038
	var yaw := 0.34 + 0.17 * sin(phase * 0.45) + eye.x * 0.040
	var view := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var bank := -0.24 + 0.158 * sin(phase * 0.62) + closure * closure * 1.6
	var twist := 0.326 + 0.067 * sin(phase * 0.74) + 0.073 * energy + 0.13 * closure
	travel = phase * 0.345 + closure * closure * 1.43
	var fraction := fposmod(travel, 1.0)
	count = 0
	for index in COUNT:
		# Use continuous depth for every attribute. As the next sheet
		# enters in slot zero, its predecessor continues in slot one.
		var layer := float(index - 1) + fraction
		var taper := maxf(0.0, layer + 1.2 - depth)
		var scale := radius * pow(0.738, layer) * exp(-0.49 * taper)
		scale *= 1.0 + 0.045 * sin(phase * 1.7 - layer * 1.28)
		if scale < 1.2:
			break
		var lag := layer + 1.4 - 11.4 * wave.x
		var beat := wave.y * exp(-0.27 * lag * lag)
		scale *= 1.0 - 0.095 * beat
		var angle := bank + layer * twist + 0.077 * sin(phase * 1.54 - layer * 0.86) + 0.155 * beat
		var pose := view * Basis(Vector3.BACK, angle)
		var aspect := 1.08 + (wide * 0.29 - 0.11) * exp(-layer * 0.21)
		var offset := Vector2(-0.17 + 0.112 * sin(phase * 0.77 - layer * 0.43), 0.06 * cos(phase * 1.11 - layer * 0.65))
		# Nearby glass shifts with the eye. The vanishing point stays still.
		offset += eye * (0.032 / (1.0 + 0.40 * maxf(0.0, layer)))
		var perspective := 0.18 / (1.0 + 0.21 * maxf(0.0, layer))
		var x := Vector3(pose.x.x, pose.x.y, -pose.x.z * perspective) * aspect
		var y := Vector3(pose.y.x, pose.y.y, -pose.y.z * perspective)
		var plane := Basis(x, y, Vector3(offset.x, offset.y, 1.0))
		if layer < 3.0:
			scale = fit_pane(plane, extent, scale)
		plane = plane.scaled(Vector3(scale, scale, 1.0))
		projections[index] = plane
		var rows := plane.inverse().transposed()
		planes[index * STRIDE] = Vector4(rows.x.x, rows.x.y, rows.x.z, scale)
		planes[index * STRIDE + 1] = Vector4(rows.y.x, rows.y.y, rows.y.z, aspect)
		planes[index * STRIDE + 2] = Vector4(rows.z.x, rows.z.y, rows.z.z, layer)
		count += 1
	pass


## The projected corners bound the whole convex pane. Ease into the
## available space so a grazing corner keeps turning at the window edge.
func fit_pane(plane: Basis, extent: Vector2, desired: float) -> float:
	var padding := minf(extent.x, extent.y) * 0.057
	var factor := 0.0
	for corner: Vector3 in CORNERS:
		var p := plane * corner
		var width := focus.x if p.x < 0.0 else extent.x - focus.x
		var height := focus.y if p.y < 0.0 else extent.y - focus.y
		var coverage := maxf(absf(p.x) / (width - padding), absf(p.y) / (height - padding))
		factor = maxf(factor, desired * coverage / p.z)
	var shoulder := maxf(0.0, 0.10 - absf(factor - 1.0))
	return desired / (maxf(1.0, factor) + 2.5 * shoulder * shoulder)


func project(index: int, point: Vector2) -> Vector2:
	var projected := projections[index] * Vector3(point.x, point.y, 1.0)
	return focus + Vector2(projected.x, projected.y) / projected.z
