extends Node2D

## The swimmer belongs to the same 3D world as the sun and planets. Only its
## thin trailing ribbons are drawn here at the projected fluke positions.
const Stage := preload("OrbitalStage.gd")
const Motion := preload("WhaleMotion.gd")
const SECTIONS := 96
const SIDES := 60
const PROFILE := [
	# Upper contour, lower contour, half-beam from the rostrum to the tail stock.
	Vector3(0.016, 0.014, 0.001), Vector3(0.069, -0.079, 0.099),
	Vector3(0.092, -0.107, 0.11), Vector3(0.109, -0.116, 0.114),
	Vector3(0.111, -0.108, 0.106), Vector3(0.096, -0.085, 0.090),
	Vector3(0.074, -0.061, 0.067), Vector3(0.055, -0.041, 0.048),
	Vector3(0.043, -0.024, 0.031), Vector3(0.036, -0.012, 0.019),
	Vector3(0.028, 0.010, 0.011),
]

enum Part { BODY, FLIPPER, FLUKE, DORSAL }

static var shared_mesh: ArrayMesh

var stage: Stage
var swimmer := MeshInstance3D.new()
var skin := ShaderMaterial.new()
var tail_anchor := Vector2.ZERO
var wake := PackedVector2Array()
var span := 0.0
var time := 0.0
var energy := 0.0
var visibility := 0.0
var projected_axis := Vector2.RIGHT


func attach(system: Stage) -> void:
	stage = system
	skin.shader = preload("StarWhale.gdshader")
	if shared_mesh == null:
		shared_mesh = bake_whale()
	swimmer.mesh = shared_mesh
	swimmer.material_override = skin
	swimmer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	swimmer.extra_cull_margin = 0.3
	stage.world.add_child(swimmer)
	rest()
	pass


func rest() -> void:
	visible = false
	swimmer.visible = false
	stage.composite.set_shader_parameter("swimmer_size", Vector2.ZERO)
	stage.composite.set_shader_parameter("veil", 0.0)
	pass


## Closed cross-sections give the whale a continuous back and a deeper throat.
static func surface(part: Part, u: float, a: float, side: float) -> Vector3:
	var c := cos(a)
	var s := sin(a)
	var arch := sqrt(maxf(0.0, 1.0 - u * u))
	match part:
		Part.BODY:
			var t := u * (PROFILE.size() - 1)
			var i := mini(floori(t), PROFILE.size() - 2)
			var profile: Vector3 = PROFILE[i].cubic_interpolate(PROFILE[i + 1], PROFILE[maxi(0, i - 1)], PROFILE[mini(i + 2, PROFILE.size() - 1)], t - i)
			var y := lerpf(profile.y, profile.x, 0.5 + 0.5 * s)
			return Vector3(0.49 - u * 0.89 + 0.052 * sin(u * PI * 3.0) * (1.0 - smoothstep(0.06, 0.32, u)), y, c * profile.z)
		Part.FLIPPER:
			var chord := (0.049 + 0.012 * sin(PI * u)) * arch
			var scallop := 0.003 * sin(u * 52.0) * maxf(c, 0.0) * arch
			return Vector3(0.179 - 0.22 * u - 0.075 * u * u + c * chord + scallop, -0.03 - 0.096 * sin(u * 2.1) + s * 0.018 * arch, side * (0.071 + 0.245 * u))
		Part.FLUKE:
			var chord := (0.032 + 0.047 * sin(PI * pow(u, 0.76))) * arch
			return Vector3(-0.398 - 0.146 * u * u + c * chord, 0.016 + 0.017 * s * arch + 0.034 * u * u, side * u * 0.237)
		_:
			return Vector3(-0.108 - u * 0.080 + c * 0.066 * pow(1.0 - u, 1.55), 0.044 + u * 0.063, s * 0.016 * arch)


## Sample each vertex once. Reuse its neighbors for the tangent plane, including
## the wrapped seam and the last non-degenerate cross-section at each fin tip.
static func bake_whale() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var coords := PackedVector2Array()
	var parts := PackedVector2Array()
	var triangles := PackedInt32Array()
	for part: Part in [Part.BODY, Part.FLIPPER, Part.FLUKE, Part.DORSAL]:
		var rows := SECTIONS if part == Part.BODY else 32
		var columns := SIDES if part == Part.BODY else 20
		var pairs := 2 if part == Part.FLIPPER or part == Part.FLUKE else 1
		var stride := columns + 1
		for half in pairs:
			var first := vertices.size()
			var side := 1.0 if half == 0 else -1.0
			var sign_normal := -1.0 if part == Part.DORSAL else side
			for i in range(rows + 1):
				var u := float(i) / rows
				for j in stride:
					var v := float(j) / columns
					vertices.append(surface(part, u, TAU * v + PI * 0.5, side))
					coords.append(Vector2(u, v))
					parts.append(Vector2(float(part), side))
			for i in range(rows + 1):
				var row := first + i * stride
				var section := row if i < rows else row - stride
				for j in stride:
					var k := row + j
					var du := vertices[k + stride if i < rows else k] - vertices[k - stride if i > 0 else k]
					var dv := vertices[section + (j + 1) % columns] - vertices[section + (j + columns - 1) % columns]
					normals.append(dv.cross(du).normalized() * sign_normal)
					if i < rows and j < columns:
						triangles.append(k)
						triangles.append(k + 1)
						triangles.append(k + stride)
						triangles.append(k + 1)
						triangles.append(k + stride + 1)
						triangles.append(k + stride)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_TEX_UV2] = parts
	arrays[Mesh.ARRAY_INDEX] = triangles
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func swim(point: Vector3, pos: Vector2, heading: Vector3, length_px: float, motion: Motion, fade: float, presence: float, track: PackedVector2Array) -> void:
	if presence <= 0.001 or fade <= 0.001 or heading.length_squared() < 0.0000001:
		rest()
		return
	visible = true
	swimmer.visible = true
	position = pos
	var direction := heading.normalized()
	projected_axis = Vector2(direction.x, -direction.y).normalized()
	var up := Vector3.UP if absf(direction.y) < 0.9999 else Vector3.BACK
	var facing := Basis.looking_at(direction, up) * Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, motion.bank)
	var swimmer_basis := stage.camera.basis * facing
	var scale_factor := stage.world_span(length_px, point.z)
	swimmer.transform = Transform3D(swimmer_basis.scaled(Vector3.ONE * scale_factor), stage.world_position(point))
	skin.set_shader_parameter("clock", motion.stroke)
	skin.set_shader_parameter("pulse", motion.surge)
	skin.set_shader_parameter("daylight", not ThemeColor.is_dark_theme())
	skin.set_shader_parameter("presence", presence)
	skin.set_shader_parameter("eclipse", motion.eclipse)
	skin.set_shader_parameter("glance", motion.interest)
	stage.composite.set_shader_parameter("swimmer_uv", pos / stage.size)
	stage.composite.set_shader_parameter("swimmer_size", Vector2.ONE * length_px / stage.size)
	stage.composite.set_shader_parameter("veil", 1.0 - fade * smoothstep(0.0, 0.32, presence))
	wake = track
	span = length_px
	time = motion.stroke
	energy = motion.surge
	visibility = fade * presence
	var ripple := sin(time * 2.75 - 5.6)
	var tail := Vector3(-0.40 + 0.028 * ripple * ripple, 0.018 + ripple * 0.14, 0.040 * sin(time * 1.22 - 3.0))
	var pixel := stage.camera.unproject_position(swimmer.to_global(tail))
	tail_anchor = pixel * stage.size / Vector2(stage.world.size) - pos
	queue_redraw()
	pass


## Soften the distant orbital markings where the whale passes in front of them.
func background_visibility(pos: Vector2) -> float:
	if not visible or span <= 0.0:
		return 1.0
	var offset := (pos - position) / span
	var x := offset.dot(projected_axis)
	var y := offset.dot(projected_axis.orthogonal())
	var d := Vector2(x * 1.85, y * 5.1).length_squared()
	return 1.0 - visibility * (1.0 - smoothstep(0.42, 1.32, d))


## Braid the wake around the historical centerline. Sample the same tail wave
## as the vertex shader so the two ribbons join the flukes during a bank.
func _draw() -> void:
	if wake.size() < 12:
		return
	var cool := VisualColor.appearance_color(Color("6ee8ff"))
	var warm := VisualColor.appearance_color(Color("ffce81"))
	var violet := VisualColor.appearance_color(Color("9982ff"))
	var anchor := tail_anchor
	for j in 7:
		var line := PackedVector2Array()
		var colors := PackedColorArray()
		var tint := warm if j == 0 else cool.lerp(violet, j / 7.0)
		var angle := j * 2.39996
		for i in range(10, wake.size()):
			var u := (i - 10.0) / (wake.size() - 11.0)
			var side := (wake[i] - wake[i - 1]).orthogonal().normalized()
			var curve := anchor.lerp(wake[i], smoothstep(0.0, 0.55, u))
			var oscillation := 0.055 * sin(time * 2.75 - u * 6.8 + angle) + 0.026 * cos(u * 13.2 + angle)
			var p := curve + span * side * oscillation * smoothstep(0.0, 0.38, u)
			line.append(p)
			var alpha := visibility * pow(1.0 - u, 1.6) * (0.42 + energy * 0.27)
			colors.append(Color(tint, alpha))
			if (i + j) % 2 == 0:
				var sparkle := 0.55 + 0.45 * sin(time * 2.4 + i * 1.35 + angle)
				var point := p + side * span * 0.095 * sin(i * 7.3 + angle) * u
				draw_circle(point, 0.48 + sparkle * 1.18, Color(tint, visibility * sparkle * (1.0 - u)), true, -1, true)
		draw_polyline_colors(line, colors, 1.05, true)
	pass
