extends RefCounted

## Each opening is a tilted rectangle in front of the same pinhole camera.
## Store inverse projections once per frame so the shader only needs three
## dot products per plane, and the inscriptions can use the forward maps.
const TimeLayers := preload("TimeLayers.gd")
const COUNT := 16
const STRIDE := 3
const CORNERS := [Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]

var planes := PackedVector4Array()
var projections: Array[Basis] = []
var facets := PackedVector4Array()
var timeline := TimeLayers.new(COUNT)
var age := 1.5
var bias := Vector2.ZERO
var peel := 1.0
var reveal := 1.0
var sink := -1.6
var first := 0
var field_radius := 0.0
var focus := Vector2.ZERO
var radius := 0.0
var count := 0
var travel := 0.0


func _init() -> void:
	planes.resize(STRIDE * COUNT)
	projections.resize(COUNT)
	facets.resize(COUNT)
	pass


func configure(extent: Vector2, depth: float, phase: float, energy: float, closure: float, wave: Vector2, eye: Vector2 = Vector2.ZERO) -> void:
	var wide := smoothstep(0.85, 1.85, extent.x / maxf(1.0, extent.y))
	var span := minf(extent.x * 0.89, extent.y)
	var anchor := Vector2(0.5 + 0.132 * wide, 0.551)
	var sway := Vector2(0.036 * cos(phase * 0.47), 0.027 * sin(phase * 0.59))
	focus = anchor * extent + span * (sway + bias)
	peel = smoothstep(0.135, 1.04, age)
	reveal = smoothstep(0.38, 1.46, age)
	var opening := maxf(1.0 - peel, smoothstep(0.0, 3.25, depth))
	field_radius = span * (0.251 + 0.036 * wide) * opening
	field_radius *= 1.0 + 0.035 * sin(phase * 1.24) + 0.045 * energy - 0.027 * wave.y
	# A brief outward recoil builds tension. The bank then reverses
	# while travel continues inward, preserving the recycled pane order.
	var infall := smoothstep(0.115, 0.61, closure)
	var recoil := sin(PI * smoothstep(0.05, 0.21, closure))
	field_radius *= 1.0 + 0.045 * recoil
	radius = field_radius * (1.0 - smoothstep(0.23, 0.77, closure))
	sink = -1.60 + 10.85 * smoothstep(0.11, 0.72, closure)
	travel = phase * 0.345 * reveal + infall * 0.84
	first = -1
	count = 0
	if radius < 0.01:
		return
	var fraction := fposmod(travel, 1.0)
	for index in COUNT:
		var layer := float(index - 1) + fraction
		var arrival := 1.0
		if index > 1:
			var start := 0.415 + float(index - 2) * 0.068
			arrival = smoothstep(start, start + 0.33, age)
			if arrival <= 0.0:
				break
		timeline.sample_plane(index, layer)
		var memory := timeline.states[index]
		var delayed := memory.x if timeline.now > 0.0 else phase
		var local_energy := memory.y if timeline.now > 0.0 else energy
		var beat := timeline.light[index].x
		var taper := maxf(0.0, layer + 1.2 - depth)
		var fall := 1.0 - smoothstep(0.0, 1.15, layer - sink)
		var scale := radius * pow(0.738, layer) * exp(-0.49 * taper)
		scale *= (1.0 + 0.045 * sin(delayed * 1.7 - layer * 1.28)) * (1.0 - 0.055 * beat - 0.23 * fall)
		scale *= arrival
		if scale < 1.2 and index > 1:
			break

		# Sheet one starts in exact registration with the live window. Its
		# moving hinge lifts the right edge before the inner panes emerge.
		var lift := peel if index == 1 else 1.0
		var bend := sin(PI * lift)
		var pitch := -0.25 + 0.15 * cos(delayed * 0.61) - eye.y * 0.038
		var yaw := 0.34 + 0.17 * sin(delayed * 0.45) + eye.x * 0.040
		var bank := -0.24 + 0.158 * sin(delayed * 0.62) + 0.083 * recoil - 1.63 * infall
		var twist := 0.326 + 0.067 * sin(delayed * 0.74) + 0.073 * local_energy + 0.10 * closure
		var angle := bank + layer * twist + 0.077 * sin(delayed * 1.54 - layer * 0.86) + 0.107 * beat - 0.39 * fall
		var view := Basis(Vector3.UP, yaw * lift + 0.32 * bend) * Basis(Vector3.RIGHT, pitch * lift - 0.13 * bend)
		var pose := view * Basis(Vector3.BACK, angle * lift - 0.091 * bend)
		var aspect := 1.08 + (wide * 0.29 - 0.11) * exp(-layer * 0.21)
		var offset := Vector2(-0.17 + 0.112 * sin(delayed * 0.77 - layer * 0.43), 0.06 * cos(delayed * 1.11 - layer * 0.65))
		offset += eye * (0.032 / (1.0 + 0.40 * maxf(0.0, layer)))
		if lift < 1.0:
			scale = lerpf(extent.y * 0.5, scale, lift)
			aspect = lerpf(extent.aspect(), aspect, lift)
			offset = ((extent * 0.5 - focus) / scale).lerp(offset, lift)
		var perspective := minf(0.18, 0.30 / aspect) / (1.0 + 0.21 * maxf(0.0, layer))
		var x := Vector3(pose.x.x, pose.x.y, -pose.x.z * perspective) * aspect
		var y := Vector3(pose.y.x, pose.y.y, -pose.y.z * perspective)
		var plane := Basis(x, y, Vector3(offset.x, offset.y, 1.0))
		if layer < 3.0:
			scale = fit_pane(plane, extent, scale, lift)
		var alpha := smoothstep(-0.27, 0.68, layer - sink)
		if index == 0:
			alpha *= smoothstep(-0.92, -0.05, layer) * smoothstep(0.90, 1.40, age)
		if alpha > 0.0001 and first < 0:
			first = index
		var normal := Vector3(pose.z.x, pose.z.y, -pose.z.z * perspective)
		store_projection(index, plane, scale, aspect, layer, -normal * 0.079 * lift, alpha)
		count += 1
	pass


## Only the origin of the rear plane changes when a slab is extruded.
## Store that displacement in the front plane's basis. The shader can
## intersect both faces with one inverse projection and a scale/offset.
func store_projection(index: int, plane: Basis, scale: float, aspect: float, layer: float, back: Vector3, alpha: float) -> void:
	var projection := plane.scaled(Vector3(scale, scale, 1.0))
	projections[index] = projection
	var inverse := projection.inverse()
	var rear := inverse * Vector3(back.x * scale, back.y * scale, back.z)
	facets[index] = Vector4(rear.x, rear.y, rear.z, alpha)
	var rows := inverse.transposed()
	planes[index * STRIDE] = Vector4(rows.x.x, rows.x.y, rows.x.z, scale)
	planes[index * STRIDE + 1] = Vector4(rows.y.x, rows.y.y, rows.y.z, aspect)
	planes[index * STRIDE + 2] = Vector4(rows.z.x, rows.z.y, rows.z.z, layer)
	pass


## The projected corners bound the whole convex pane. Ease into the
## available space so a grazing corner keeps turning at the window edge.
func fit_pane(plane: Basis, extent: Vector2, desired: float, lift: float = 1.0) -> float:
	var padding := minf(extent.x, extent.y) * 0.057 * lift
	var factor := 0.0
	for corner: Vector3 in CORNERS:
		var p := plane * corner
		var width := focus.x if p.x < 0.0 else extent.x - focus.x
		var height := focus.y if p.y < 0.0 else extent.y - focus.y
		var coverage := maxf(absf(p.x) / (width - padding), absf(p.y) / (height - padding))
		factor = maxf(factor, desired * coverage / p.z)
	var shoulder := maxf(0.0, 0.10 * lift - absf(factor - 1.0))
	return desired / (maxf(1.0, factor) + 2.5 * shoulder * shoulder)


func project(index: int, point: Vector2) -> Vector2:
	var projected := projections[index] * Vector3(point.x, point.y, 1.0)
	return focus + Vector2(projected.x, projected.y) / projected.z
