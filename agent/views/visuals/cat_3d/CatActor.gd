extends Node3D

## A jointed, procedural tabby. Shared unit meshes keep the stage asset-free.
const Stories := preload("res://agent/views/visuals/cat_3d/CatStories.gd")
const Sculpt := preload("res://agent/views/visuals/cat_3d/CatSculpt.gd")
const TOON := preload("res://agent/views/visuals/cat_3d/Toon.gdshader")
const INK := preload("res://agent/views/visuals/cat_3d/Ink.gdshader")
const ORANGE := Color("ffae46")
const MILK := Color("fff4da")
const DARK := Color("422835")
const PINK := Color("ff9387")
const RED := Color("ed4547")
const GOLD := Color("ffda49")
const NAVY := Color("384464")
enum Mood { REST, THINK, TYPE, PRESS, WAIT, NOD, STARTLED, CELEBRATE, SAD, CANCEL }

var ear_mesh := Sculpt.ear_mesh()
var story := Stories.new()
var sphere := SphereMesh.new()
var detail_mesh := SphereMesh.new()
var small_mesh := SphereMesh.new()


## Critically damped channels retain velocity across interruptions.
class Motion:
	var velocity := Vector3.ZERO

	func step(current: Vector3, target: Vector3, rate: float, delta: float, limit: float = INF) -> Vector3:
		var offset := current - target
		var drift := velocity + offset * rate
		var decay := exp(-rate * delta)
		velocity = (velocity - drift * rate * delta) * decay
		var value := target + (offset + drift * delta) * decay
		if is_finite(limit):
			velocity = velocity.limit_length(limit)
			return current.move_toward(value, limit * delta)
		return value

var neck := Motion.new()
var turn_motion := Motion.new()
var shoulders := [Motion.new(), Motion.new()]
var hands := [Motion.new(), Motion.new()]
var arms := [Motion.new(), Motion.new()]
var motion_until := -1.0
var gaze_goal := Vector2.ZERO
var burst_work := 0.0
var arm_paints: Array[ShaderMaterial] = []
var boxes: Dictionary[Vector3, ArrayMesh] = {}
var eye_paint: ShaderMaterial
var whiskers: Array[Node3D] = []
var lid_drop := 0.0
var jump_height := 0.0
var work_energy := 0.0
var release := 0.0
var wake_age := 1.0
var key_waves := Vector4(0, 0, 1, 1)
var striking := [false, false]
var pupil := 0.5
var whisker_angle := 0.0
var recovered := false
var delight := 0.0
var sparkle := 0.0
var paints: Dictionary[String, ShaderMaterial] = {}
var body: Node3D
var head: Node3D
var eyes: Array[Node3D] = []
var ears: Array[Node3D] = []
var paws: Array[Node3D] = []
var tail: Node3D
var lids: Array[Node3D] = []
var keys: Array[Node3D] = []
var smile: Node3D
var gasp: Node3D
var tongue: Node3D
var sparks: Array[Node3D] = []
var mouse: Node3D
var mouse_reach := 0.0
var play_mouse := 0.0
var recoil := 0.0
var cursor := Vector2.ZERO
var click := 0.0
var display: Node3D
enum Screen { IDLE, DOTS, DOCUMENT, CODE, SEARCH, TERMINAL, SUCCESS, FAILURE, IMAGE, AUDIO }
var monitor := ShaderMaterial.new()
var screen_mode := Screen.IDLE
var screen_age := 0.0
var screen_light := Vector3.ZERO
var focus := 0.0
var typing := 0.0
var joy := 0.0
var blush := 0.0
var face_paint: ShaderMaterial
var surprise := 0.0
var code_time := 0.0
var stream_drive := 1.0
var stroke_speed := 1.0
var key_targets := Vector2i(2, 6)
var last_stroke := -1
var previous_thought := -1
var celebration_strength := 1.0
var tail_wave := 0.0
var tail_watch := 0.0
var bell_watch := 0.0
var bell_contact := false
var typing_phase := 0.0
var confidence := 0.0
var attitude := 0.0
var last_mood := Mood.REST
var chin_rest := 0.0
var tuft: Node3D
var tail_paint: ShaderMaterial
var tail_bend := 0.0
var pointer := Vector2.INF
var curiosity := 0.0
var pointer_target := Vector2.ZERO
var attention_until := -5.0
var thought_style := -1
var work_style := 0
var next_style := 0.0
var inspect := 0.0
var cradle := 0.0
var solo := 0.0
var pace := 1.0
var peek := 0.0
var ear_tilt := 0.0
var head_velocity := Vector3.ZERO
var enter_press := 0.0
var sleep_depth := 0.0
var drowsy := 0.0
var yawn := 0.0
var brows: Array[Node3D] = []
var tail_pose := Vector3.ZERO
var puff_at := -10.0
var knead := 0.0
var lounge := 0.0
var wipe := 0.0
var dart := Vector2.ZERO
var next_dart := 0.6
var slow_blink := 0.0
var groom := 0.0
var stretch := 0.0
var cheek_rub := 0.0
var failure_streak := 0
var cover := 0.0
var search_target := Vector2.ZERO
var fatigue := 0.0
var follow_gaze := Vector2.ZERO
var smile_side := 1.0
var nod_style := 0
var retry_at := -10.0
var last_attention := -10.0
var impact_age := 1.0
var pointing := 0.0
var high_five := 0.0
var lip_paint: ShaderMaterial
var bend_lips := 1.0
var wave := 0.0


## Keep idle gestures independent of the agent state machine. A new task can
## interrupt even deep sleep without waiting for a gesture to finish.
func animate_idle(mood: Mood, age: float, delta: float) -> void:
	var idle := age if mood == Mood.REST else 0.0
	var blend := 1.0 - exp(-delta * 9.0)
	# Small idle beats fit between kneading, grooming and sleep.
	var watch := smoothstep(21.2, 21.72, idle) * (1.0 - smoothstep(22.7, 23.34, idle))
	# Notice the mouse, nudge it twice, then look back at the viewer.
	var notice := smoothstep(25.5, 25.92, idle) * (1.0 - smoothstep(27.6, 28.04, idle))
	play_mouse = lerpf(play_mouse, notice * (1.0 - curiosity), blend)
	var check_bell := smoothstep(40.0, 40.61, idle) * (1.0 - smoothstep(41.55, 42.1, idle))
	tail_watch = lerpf(tail_watch, watch * (1.0 - curiosity), blend)
	bell_watch = lerpf(bell_watch, check_bell * (1.0 - curiosity), blend)
	var wash_age := idle
	if mood == Mood.WAIT and screen_mode != Screen.CODE and age >= 35.0:
		wash_age = fmod(age - 35.0, 45.0) + 31.0
	var wash := smoothstep(31.0, 31.6, wash_age) * (1.0 - smoothstep(33.4, 34.0, wash_age))
	groom = lerpf(groom, wash, blend)
	var cycle := fposmod(wash_age - 31.6, 1.0)
	wipe = lerpf(wipe, wash * pow(sin(PI * cycle), 2.0), blend)
	var rest_age := fmod(idle, 90.0) if idle < 130.0 else 0.0
	var press := smoothstep(13.0, 13.7, rest_age) * (1.0 - smoothstep(17.0, 17.8, rest_age))
	knead = lerpf(knead, press * (1.0 - sleep_depth), blend)
	var waiting := fmod(age, 45.0) if mood == Mood.WAIT and screen_mode != Screen.CODE else 0.0
	# During longer waits, alternate a short rest with stretching first.
	if waiting > 0.0 and floori(age / 45.0) % 2 == 1:
		if waiting >= 10.0 and waiting < 18.0:
			waiting += 12.0
		elif waiting >= 22.0 and waiting < 30.0:
			waiting -= 12.0
	var settle := smoothstep(11.0, 12.1, waiting) * (1.0 - smoothstep(16.0, 17.0, waiting))
	lounge = lerpf(lounge, settle, 1.0 - exp(-delta * 5.5))
	var reach := smoothstep(49.0, 50.0, idle) * (1.0 - smoothstep(51.0, 52.0, idle))
	# Take a break only while waiting, never in the middle of typing.
	if mood == Mood.WAIT and screen_mode != Screen.CODE:
		var pause_age := waiting
		reach = smoothstep(23.0, 23.6, pause_age) * (1.0 - smoothstep(24.1, 24.8, pause_age))
	stretch = lerpf(stretch, reach, blend)
	var gape := smoothstep(68.0, 69.0, idle) * (1.0 - smoothstep(70.0, 71.0, idle))
	yawn = lerpf(yawn, maxf(gape, reach * 0.83), blend)
	var nod := pow(maxf(0.0, sin(idle * 1.4)), 4.0) * smoothstep(120.0, 135.0, idle)
	drowsy = lerpf(drowsy, smoothstep(65.0, 120.0, idle) * 0.48 + nod * 0.52, blend)
	sleep_depth = move_toward(sleep_depth, smoothstep(177.0, 180.0, idle), delta * 2.6)
	if sleep_depth > 0.95 and idle >= 179.0:
		wake_age = 0.0
	else:
		wake_age = minf(1.0, wake_age + delta)
	monitor.set_shader_parameter("sleep_depth", sleep_depth)
	pass
var paw_lift := 0.0
var bell: Node3D
enum Ending { NORMAL, QUICK, LONG, RELIEF, PROUD }
var ending := Ending.NORMAL
var wrists: Array[Node3D] = []
var desk: ShaderMaterial
var whisker_paints: Array[ShaderMaterial] = []
var chest: ShaderMaterial
var fang: MeshInstance3D
var mid_bend := 0.0
var insight_at := -10.0
var insight := 0.0
var review := 0.0
var turn_blink := -10.0
var relief := 0.0
var tool_kind := ""
var swing_speed := 0.0
var gaze := Vector2.ZERO
var glance := Vector2.ZERO
var random := RandomNumberGenerator.new()
var next_glance := 2.0
var next_blink := 2.7
var twitch_time := 1.6
var twitch_ear := 0
var droop := 0.0
var paw_contacts := Vector4.ZERO
var last_pad: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var key_materials: Array[ShaderMaterial] = []
var lit_materials: Array[ShaderMaterial] = []


func joint(parent: Node3D, pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = pos
	return pivot


## Bake bevels once per size. Keep unit coordinates for the wood and key shaders.
func rounded_box(radii: Vector3) -> ArrayMesh:
	if boxes.has(radii):
		return boxes[radii]
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 2
	box.subdivide_width = 3
	box.subdivide_height = 3
	box.subdivide_depth = 3
	var arrays := box.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var radius := minf(radii[radii.min_axis_index()] * 0.65, 0.085)
	for i in vertices.size():
		var v := vertices[i]
		var center := v.sign() * (radii - Vector3.ONE * radius)
		var normal := (v * 2.0 - v.sign()).normalized()
		vertices[i] = (center + normal * radius) / radii
		normals[i] = (normal * radii).normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	boxes[radii] = mesh
	return mesh


func part(parent: Node3D, pos: Vector3, radii: Vector3, color: Color, outline: bool = true, pattern: int = 0, box: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = sphere
	if box:
		node.mesh = rounded_box(radii)
	elif pattern in [4, 7, 10] or (pattern == 0 and radii.length() < 0.72):
		node.mesh = small_mesh if outline or pattern == 7 else detail_mesh
	var key := color.to_html() + str(outline) + str(pattern)
	if not paints.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = TOON
		paint.set_shader_parameter("pigment", color)
		paint.set_shader_parameter("pattern", pattern)
		if outline:
			var ink := ShaderMaterial.new()
			ink.shader = INK
			var inks := {ORANGE: Color("743627"), MILK: Color("86553c"), RED: Color("782337"), GOLD: Color("874821"), NAVY: Color("22253e")}
			ink.set_shader_parameter("ink_color", inks.get(color, Color("63392e")))
			ink.set_shader_parameter("tail", pattern == 3)
			ink.set_shader_parameter("ear_shell", pattern == 12)
			if pattern == 1:
				paint.set_shader_parameter("cheek_fur", true)
				ink.set_shader_parameter("cheek_fur", true)
			if pattern == 4:
				paint.set_shader_parameter("soft_pad", true)
				ink.set_shader_parameter("soft_pad", true)
			paint.next_pass = ink
		paints[key] = paint
		if pattern == 6:
			key_materials.append(paint)
		if pattern in [1, 2, 4, 5, 6, 7, 8, 12, 13]:
			lit_materials.append(paint)
	node.material_override = paints[key]
	parent.add_child(node)
	node.position = pos
	node.scale = radii
	return node



func _ready() -> void:
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 28
	sphere.rings = 16
	detail_mesh.radius = 1.0
	detail_mesh.height = 2.0
	detail_mesh.radial_segments = 10
	detail_mesh.rings = 5
	small_mesh.radius = 1.0
	small_mesh.height = 2.0
	small_mesh.radial_segments = 20
	small_mesh.rings = 12
	body = joint(self, Vector3(0.38, 0, 0))
	var bib := part(body, Vector3(0, 1.01, 0), Vector3(0.82, 0.95, 0.65), ORANGE, true, 2)
	bib.mesh = Sculpt.body_mesh(sphere)
	chest = bib.material_override as ShaderMaterial
	part(body, Vector3(0, 1.58, 0), Vector3(0.74, 0.18, 0.63), RED, true, 8)
	bell = joint(body, Vector3(0, 1.63, 0.66))
	part(bell, Vector3(0, -0.15, 0), Vector3.ONE * 0.145, GOLD, true, 10)
	part(bell, Vector3(0, -0.015, 0.015), Vector3(0.045, 0.073, 0.055), GOLD, false)
	part(bell, Vector3(0, -0.224, 0.127), Vector3(0.011, 0.057, 0.012), DARK, false)
	part(bell, Vector3(0, -0.17, 0.14), Vector3.ONE * 0.034, DARK, false)
	part(bell, Vector3(-0.055, -0.085, 0.116), Vector3(0.038, 0.021, 0.012), MILK, false)
	head = joint(body, Vector3(0, 2.35, 0))
	var face := part(head, Vector3.ZERO, Vector3(1.18, 0.88, 0.86), ORANGE, true, 1)
	face.mesh = Sculpt.head_mesh(sphere)
	face_paint = face.material_override as ShaderMaterial
	for side in [-1.0, 1.0]:
		build_side(side)
	build_face()
	tuft = joint(head, Vector3(-0.04, 0.83, 0.0))
	var lock := part(tuft, Vector3(0.045, 0.062, 0), Vector3(0.064, 0.137, 0.06), ORANGE)
	lock.rotation.z = -0.72
	var tip := part(tuft, Vector3(0.135, 0.132, 0), Vector3(0.088, 0.034, 0.04), ORANGE, false)
	tip.rotation.z = 0.16
	tail = part(body, Vector3(0.52, 0.48, -0.44), Vector3.ONE, ORANGE, true, 3)
	var tube := SphereMesh.new()
	tube.radius = 1.0
	tube.height = 2.0
	tube.radial_segments = 16
	tube.rings = 56
	tail.mesh = tube
	tail_paint = tail.material_override as ShaderMaterial
	build_desk()
	for i in 8:
		var star := joint(self, Vector3.ZERO)
		part(star, Vector3.ZERO, Vector3(0.04, 0.16, 0.04), GOLD, false)
		part(star, Vector3.ZERO, Vector3(0.12, 0.04, 0.04), GOLD, false)
		sparks.append(star)
	pose(Mood.REST, 0, 0, 0)
	pass


## Rounded Bézier strokes share one surface per expression, including the two
## mirrored lobes of the smile. Normals follow the curve in the face plane.
func face_stroke(mouth: bool) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paths := 2 if mouth else 1
	for path in paths:
		var side := -1.0 if path == 0 else 1.0
		var a := Vector2.ZERO if mouth else Vector2(-0.123, -0.022)
		var b := Vector2(side * 0.012, -0.088) if mouth else Vector2(-0.068, 0.061)
		var c := Vector2(side * 0.151, -0.084) if mouth else Vector2(0.068, 0.061)
		var d := Vector2(side * 0.165, 0.0) if mouth else Vector2(0.123, -0.022)
		for j in 17:
			var t := j / 16.0
			var p := a.bezier_interpolate(b, c, d, t)
			var normal := a.bezier_derivative(b, c, d, t).normalized().orthogonal()
			for k in 8:
				var angle := k * TAU / 8.0
				var n := Vector3(normal.x * cos(angle), normal.y * cos(angle), sin(angle))
				var width := 0.016 if mouth else 0.021
				var z := -0.006 - 0.24 * p.x * p.x if mouth else 0.0
				surface.set_normal(n)
				surface.add_vertex(Vector3(p.x, p.y, z) + n * width)
				if j > 0:
					var v := path * 136 + j * 8 + k
					var w := path * 136 + j * 8 + (k + 1) % 8
					for index in [v - 8, w - 8, v, v, w - 8, w]:
						surface.add_index(index)
	return surface.commit()


func build_side(side: float) -> void:
	var ear := joint(head, Vector3(side * 0.74, 0.5, 0))
	ears.append(ear)
	var shell := part(ear, Vector3.ZERO, Vector3.ONE, ORANGE, true, 12)
	shell.mesh = ear_mesh
	for j in 2:
		var fluff := part(ear, Vector3(side * (0.07 - j * 0.11), 0.095 + j * 0.026, 0.157), Vector3(0.055, 0.135, 0.047), MILK, false)
		fluff.rotation.z = side * (0.28 - j * 0.76)
	var brow := part(head, Vector3(side * 0.438, 0.252, 0.776), Vector3(0.105, 0.019, 0.019), Color("843b22"), false)
	brow.rotation.y = side * 0.31
	brows.append(brow)
	var eye := joint(head, Vector3(side * 0.445, 0.025, 0.803))
	eyes.append(eye)
	var lid := joint(head, eye.position + Vector3(0, 0, 0.025))
	lids.append(lid)
	lid.rotation.y = side * 0.29
	var stroke := part(lid, Vector3.ZERO, Vector3.ONE, DARK, false)
	stroke.mesh = face_stroke(false)
	eye.rotation.y = side * 0.29
	var iris := part(eye, Vector3.ZERO, Vector3(0.143, 0.197, 0.062), DARK, false, 7)
	eye_paint = iris.material_override as ShaderMaterial
	for j in 2:
		var whisker := part(head, Vector3(side * 1.082, -0.19 - j * 0.135, 0.602), Vector3(0.268, 0.015, 0.016), DARK, false, 14 if side < 0.0 else 15)
		whiskers.append(whisker)
		if j == 0:
			whisker_paints.append(whisker.material_override as ShaderMaterial)
	var paw := joint(body, Vector3(side * 0.52, 1.22, 0.34))
	paw.rotation = Vector3(-0.66, 0, side * 0.12)
	paws.append(paw)
	# Each sleeve has its own uniforms while sharing geometry and shader code.
	var arm := part(paw, Vector3.ZERO, Vector3.ONE, ORANGE, true, 8)
	arm.mesh = small_mesh
	var sleeve := (arm.material_override as ShaderMaterial).duplicate() as ShaderMaterial
	sleeve.next_pass = sleeve.next_pass.duplicate()
	arm.material_override = sleeve
	lit_materials.append(sleeve)
	arm_paints.append(sleeve)
	var wrist := joint(paw, Vector3(0, -0.62, 0))
	wrists.append(wrist)
	part(wrist, Vector3(0, -0.15, 0), Vector3(0.238, 0.24, 0.255), MILK, true, 4)
	part(body, Vector3(side * 0.55, 0.33, 0.28), Vector3(0.34, 0.29, 0.39), MILK)
	pass


func build_face() -> void:
	part(head, Vector3(0, -0.084, 0.865), Vector3(0.086, 0.064, 0.038), Color("a44543"), false, 9)
	part(head, Vector3(-0.022, -0.064, 0.899), Vector3(0.025, 0.011, 0.008), Color("ffd6bd"), false)
	smile = joint(head, Vector3(0, -0.153, 0.86))
	var lips := part(smile, Vector3.ZERO, Vector3.ONE, DARK, false)
	lip_paint = (lips.material_override as ShaderMaterial).duplicate() as ShaderMaterial
	lips.material_override = lip_paint
	lip_paint.set_shader_parameter("pattern", 11)
	lips.mesh = face_stroke(true)
	gasp = part(head, Vector3(0, -0.235, 0.84), Vector3(0.085, 0.105, 0.038), DARK, false)
	fang = part(gasp, Vector3(0.49, 0.43, 0.97), Vector3(0.19, 0.38, 0.14), MILK, false, 9)
	tongue = part(gasp, Vector3(0, -0.42, 0.92), Vector3(0.62, 0.34, 0.12), PINK, false)
	pass


## One clock drives the paw, the physical mouse and its on-screen pointer.
## Ignore brief tools. Keep the last mouse position when the paw lets go.
func animate_mouse(mood: Mood, age: float, delta: float) -> void:
	var reading := mood == Mood.WAIT and screen_mode in [Screen.DOCUMENT, Screen.IMAGE]
	var playing := mood == Mood.REST and play_mouse > 0.65 and age >= 26.0 and age < 27.48
	if not playing and not reading and mouse_reach == 0.0 and click < 0.001:
		return
	var active := reading and screen_age > 0.42 and screen_age < 4.65 and burst_work < 0.1
	mouse_reach = move_toward(mouse_reach, 1.0 if active or playing else 0.0, 2.85 * delta)
	var grip := smoothstep(0.0, 1.0, mouse_reach)
	var t := maxf(0.0, screen_age - 0.79)
	var beat := fmod(t, 1.44)
	var sweep := smoothstep(0.0, 0.63, beat) - smoothstep(0.83, 1.32, beat)
	if playing:
		var nudge := smoothstep(26.42, 26.63, age) - smoothstep(26.96, 27.24, age)
		cursor = cursor.lerp(Vector2(-0.16 + 0.51 * nudge, 0.14 * nudge), (1.0 - exp(-delta * 18.0)) * grip)
	elif active:
		var target := Vector2(-0.19 + 0.41 * sweep, -0.105 + 0.19 * smoothstep(0.17, 0.67, beat))
		if screen_mode == Screen.IMAGE:
			target = Vector2(0.26 * sin(t * 2.6), -0.16 * cos(t * 3.1))
		cursor = cursor.lerp(target, (1.0 - exp(-delta * 21.0)) * smoothstep(0.82, 1.0, grip))
	var push := smoothstep(0.59, 0.68, beat) - smoothstep(0.68, 0.84, beat)
	click = lerpf(click, push if active else 0.0, 1.0 - exp(-delta * 29.0))
	mouse.position = Vector3(1.64 + cursor.x * 0.22, 0.435 - 0.018 * click, 1.10 + cursor.y * 0.46)
	mouse.rotation.y = cursor.x * 0.52
	desk.set_shader_parameter("mouse_center", Vector2(mouse.position.x, mouse.position.z))
	if reading:
		monitor.set_shader_parameter("pointer", Vector4(cursor.x, cursor.y, smoothstep(0.72, 1.0, grip), click))
	pass


func build_desk() -> void:
	var table := part(self, Vector3(0, 0.26, 1.15), Vector3(2.2, 0.105, 0.64), Color("df9568"), true, 5, true)
	desk = table.material_override as ShaderMaterial
	mouse = joint(self, Vector3(1.64, 0.435, 1.10))
	desk.set_shader_parameter("mouse_center", Vector2(mouse.position.x, mouse.position.z))
	part(mouse, Vector3.ZERO, Vector3(0.188, 0.086, 0.264), NAVY)
	part(mouse, Vector3(0, 0.045, 0), Vector3(0.184, 0.094, 0.259), MILK, false)
	part(mouse, Vector3(0, 0.115, 0.108), Vector3(0.031, 0.039, 0.071), RED, false)
	part(self, Vector3(-1.49, 0.37, 0.9), Vector3(0.35, 0.025, 0.24), NAVY, false, 0, true)
	part(self, Vector3(0.38, 0.4, 1.24), Vector3(1.0, 0.055, 0.32), NAVY, true, 0, true)
	for i in 9:
		keys.append(part(self, Vector3(-0.49 + i * 0.216, 0.49, 1.24), Vector3(0.1, 0.052, 0.24), RED if i == 8 else (Color("f4b676") if i == 0 else MILK), false, 6, true))
	display = joint(self, Vector3(-1.49, 1.15, 0.86))
	display.rotation.y = 0.37
	part(display, Vector3(0, -0.55, -0.10), Vector3(0.1, 0.26, 0.1), NAVY, true, 0, true)
	part(display, Vector3.ZERO, Vector3(0.69, 0.51, 0.06), MILK, true, 13, true)
	var panel := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.22, 0.85)
	panel.mesh = quad
	panel.position.z = 0.09
	monitor.shader = preload("res://agent/views/visuals/cat_3d/Monitor.gdshader")
	panel.material_override = monitor
	display.add_child(panel)
	pass


static func monitor_mode(status: Mood, tool: String) -> Screen:
	match status:
		Mood.NOD, Mood.CELEBRATE: return Screen.SUCCESS
		Mood.STARTLED, Mood.SAD: return Screen.FAILURE
		Mood.THINK: return Screen.DOTS
		Mood.TYPE: return Screen.CODE
		Mood.PRESS, Mood.WAIT:
			match tool.to_lower().replace(" ", ""):
				"readimage", "image": return Screen.IMAGE
				"audio", "readaudio", "playaudio": return Screen.AUDIO
				"read", "readfile", "listdir", "webfetch": return Screen.DOCUMENT
				"write", "writefile", "edit", "editfile": return Screen.CODE
				"glob", "grep", "search", "websearch": return Screen.SEARCH
				"bash", "bashprocess", "shell", "terminal": return Screen.TERMINAL
			return Screen.DOTS
	return Screen.IDLE


func update_monitor(status: Mood, tool: String, delta: float) -> void:
	var kind := tool.to_lower().replace(" ", "")
	if kind != tool_kind:
		monitor.set_shader_parameter("editing", kind in ["edit", "editfile"])
		screen_age = 0.0
	tool_kind = kind
	var next := monitor_mode(status, tool)
	if next != screen_mode:
		monitor.set_shader_parameter("pointer", Vector4.ZERO)
		monitor.set_shader_parameter("transition", screen_mode != Screen.IDLE and next not in [Screen.SUCCESS, Screen.FAILURE])
		screen_mode = next
		screen_age = 0.0
		monitor.set_shader_parameter("mode", screen_mode)
	screen_age += delta
	monitor.set_shader_parameter("clock_sec", screen_age)
	# Blend from the last visible light even if a tool finishes between frames.
	var light := Vector3(0.008, 0.085, 0.19)
	match screen_mode:
		Screen.IDLE: light = Vector3.ZERO
		Screen.DOTS: light = Vector3(0.055, 0.045, 0.16) * (0.8 + 0.2 * sin(screen_age * 3.0))
		Screen.SUCCESS: light = Vector3(0.0, 0.24, 0.16) * exp(-screen_age * 1.6)
		Screen.FAILURE: light = Vector3(0.32, 0.035, 0.04) * exp(-screen_age * 1.6)
	if screen_mode in [Screen.DOCUMENT, Screen.CODE, Screen.TERMINAL, Screen.AUDIO]:
		light *= 0.93 + 0.07 * sin(screen_age * 4.2) + 0.22 * typing
	screen_light = screen_light.lerp(light, 1.0 - exp(-delta * 11.0))
	for paint in lit_materials:
		paint.set_shader_parameter("screen_light", screen_light)
	pass

## Sample movement only during a short glance, then leave the cursor alone.
func observe_pointer(pos: Vector2, inside: bool, time: float) -> void:
	if not inside:
		pointer = Vector2.INF
		attention_until = minf(attention_until, time)
		return
	if pointer.is_finite() and pos.distance_to(pointer) > 3.0 and time > attention_until + 3.5:
		last_attention = time
		attention_until = time + 1.55
	if not pointer.is_finite() or pos.distance_to(pointer) > 3.0:
		pointer = pos
	if time < attention_until:
		pointer_target = ((pos - Vector2(345, 165)) * Vector2(1, -1) / 155.0).limit_length()
	pass


## Count visible reactions once per burst. Let the expression linger across turns.
func animate_work(mood: Mood, age: float, delta: float) -> void:
	if mood == Mood.THINK:
		if mood != last_mood:
			previous_thought = thought_style
			thought_style = 0 if thought_style != 0 else 3
			next_style = 5.0
		if age >= next_style:
			var choice := 1 if age < 9.0 else 3
			if next_style > 9.0 or age >= 14.0:
				var options := [0, 1, 2, 3]
				options.erase(thought_style)
				options.erase(previous_thought)
				choice = options[random.randi_range(0, options.size() - 1)]
			previous_thought = thought_style
			thought_style = choice
			next_style = 9.0 if age < 9.0 else age + random.randf_range(4.1, 7.4)
	elif mood in [Mood.TYPE, Mood.WAIT] and (mood != last_mood or age >= next_style):
		next_style = age + random.randf_range(6.5, 9.0)
		work_style = (work_style + random.randi_range(1, 2)) % 3
	if mood != last_mood:
		if mood == Mood.STARTLED:
			failure_streak += 1
		elif mood in [Mood.NOD, Mood.SAD, Mood.CANCEL, Mood.CELEBRATE]:
			failure_streak = 0
		recovered = mood == Mood.NOD and confidence < 0.0
		if mood == Mood.STARTLED:
			confidence = maxf(-1.0, minf(confidence, 0.0) - 0.48)
		elif mood == Mood.NOD:
			nod_style = (nod_style + random.randi_range(1, 2)) % 3
			smile_side = -smile_side
			confidence = 0.85 if confidence < 0.0 else minf(1.0, confidence + 0.36)
		elif mood in [Mood.SAD, Mood.CANCEL]:
			confidence = 0.0
		last_mood = mood
	confidence = move_toward(confidence, 0.0, delta * 0.085)
	attitude = lerpf(attitude, confidence, 1.0 - exp(-delta * 5.0))
	var pondering := story.weight < 0.05 and mood == Mood.THINK and thought_style in [0, 1] and age > 1.55
	var work_blend := 1.0 - exp(-delta * 6.0)
	cradle = lerpf(cradle, 1.0 if pondering and thought_style == 1 else 0.0, work_blend)
	var check := story.weight < 0.05 and mood == Mood.THINK and thought_style == 2
	if mood == Mood.WAIT and screen_mode in [Screen.DOCUMENT, Screen.SEARCH, Screen.TERMINAL]:
		check = fmod(age, 18.0) > 1.1 and fmod(age, 18.0) < 3.8 and lounge < 0.1 and stretch < 0.1 and groom < 0.1
	inspect = lerpf(inspect, 1.0 if check else 0.0, work_blend)
	chin_rest = move_toward(chin_rest, 1.0 if pondering else 0.0, delta * (1.9 if pondering else 2.8))
	var look := groom < 0.1 and stretch < 0.1 and mood in [Mood.TYPE, Mood.WAIT] and absf(fmod(age, 13.0) - 5.45) < 0.45
	peek = lerpf(peek, 1.0 if look else 0.0, 1.0 - exp(-delta * 10.0))
	var writing := mood == Mood.TYPE or (mood == Mood.WAIT and screen_mode == Screen.CODE)
	# Keep momentum across short tool reactions. Exhale only on a real break.
	var busy := writing or mood in [Mood.WAIT, Mood.PRESS]
	var resting := mood in [Mood.REST, Mood.CELEBRATE]
	var rate := 0.24 if busy else (0.54 if resting else 0.075)
	work_energy = move_toward(work_energy, 1.0 if busy else 0.0, delta * rate)
	fatigue = move_toward(fatigue, 1.0 if busy or mood == Mood.THINK else 0.0, delta * (0.065 if resting else 0.009))
	var relax := work_energy * smoothstep(0.0, 0.32, age) if resting else 0.0
	release = lerpf(release, relax, work_blend)
	var drive := stream_drive if mood == Mood.TYPE else 1.0
	var stroke := floori(typing_phase / PI)
	if writing and stroke != last_stroke:
		last_stroke = stroke
		stroke_speed = random.randf_range(0.86, 1.12)
		# Select the next key while that paw is lifted, never drag a depressed cap.
		var hand := (stroke + 1) % 2
		key_targets[hand] = 2 + 4 * hand + random.randi_range(-1, 1)
	# Land on the home key before resuming random strokes across the row.
	if writing and mouse_reach > 0.0:
		key_targets.y = 6
	var pause := smoothstep(0.68, 0.96, sin(typing_phase * 0.16) + 0.16 * sin(typing_phase * 0.37))
	solo = lerpf(solo, 1.0 if writing and work_style == 1 else 0.0, work_blend)
	pace = lerpf(pace, (1.2 if writing and work_style == 2 else 1.0) * (stroke_speed * (0.71 + 0.34 * drive) if writing else 1.0) - 0.09 * fatigue, work_blend)
	var rhythm := (1.0 - pause) * (1.0 - peek) * smoothstep(0.05, 0.52, drive) * (1.0 - chin_rest) if writing else 0.48 * burst_work
	if mood == Mood.WAIT and tool_kind in ["edit", "editfile"]:
		rhythm *= smoothstep(0.22, 0.42, fmod(age, 1.32))
	typing = lerpf(typing, rhythm, 1.0 - exp(-delta * 14.0))
	typing_phase += delta * pace * (16.0 + 3.0 * sin(typing_phase * 0.23) + 2.0 * attitude) * (1.0 - 0.68 * peek)
	pass


## Keep fast gestures smooth even when the underlying state is idle.
func frame_rate(mood: Mood, age: float, time: float) -> float:
	if story.weight > 0.0:
		return 60.0
	if sleep_depth < 0.9 and (absf(time - next_blink) < 0.16 or absf(time - turn_blink) < 0.16):
		return 60.0
	if time < retry_at + 0.55 or time < insight_at + 0.55:
		return 60.0
	if mouse_reach > 0.0 and mouse_reach < 1.0:
		return 60.0
	if time < motion_until or mood in [Mood.STARTLED, Mood.PRESS] or (mood == Mood.CELEBRATE and age < 1.8):
		return 60.0
	if mood == Mood.WAIT and screen_mode in [Screen.DOCUMENT, Screen.SEARCH, Screen.TERMINAL]:
		var phase := fmod(age, 18.0)
		if absf(phase - 1.1) < 0.25 or absf(phase - 3.8) < 0.25:
			return 60.0
	if mood not in [Mood.REST, Mood.WAIT] or age < 0.35 or (wake_age > 0.0 and wake_age < 0.85):
		return 30.0
	if time >= twitch_time - 0.08 and time <= twitch_time + 0.34:
		return 30.0
	if sleep_depth > 0.98:
		return 12.0
	if absf(time - next_blink) < 0.19 or head_velocity.length_squared() > 0.22:
		return 30.0
	if maxf(maxf(groom, stretch), maxf(knead, yawn)) > 0.01 or typing > 0.05 or curiosity > 0.05:
		return 30.0
	return 20.0


func animate_attention(mood: Mood, age: float, time: float, delta: float) -> float:
	if time >= next_glance:
		glance = Vector2(random.randf_range(-0.85, 0.85), random.randf_range(-0.4, 0.55)) if glance == Vector2.ZERO else Vector2.ZERO
		next_glance = time + (random.randf_range(2.0, 4.5) if glance == Vector2.ZERO else random.randf_range(0.6, 1.4))
	if time > twitch_time + 0.32:
		twitch_time = time + random.randf_range(2.4, 6.0)
		twitch_ear = random.randi_range(0, 1)
	if time > next_blink + 0.17:
		next_blink = time + random.randf_range(2.2, 5.6)
	var target := Vector2.ZERO
	match mood:
		Mood.REST:
			target = glance.lerp(Vector2(1, 0.22), tail_watch)
			target = target.lerp(Vector2(0.07, -1), bell_watch)
		Mood.THINK: target = Vector2(0.55, 0.85) + glance * 0.3
		Mood.TYPE:
			var scan := smoothstep(0.0, 0.92, fmod(code_time * 2.65, 1.0))
			target = Vector2(-1.0 + 0.7 * scan, -0.35 - 0.6 * typing)
			target = target.lerp(Vector2(-0.92 + 0.28 * sin(time * 4.0), -0.41), review)
		Mood.PRESS: target = Vector2(-1, -0.55)
		Mood.WAIT:
			target = Vector2(-1, -0.55)
			match screen_mode:
				Screen.IMAGE:
					target += Vector2(0.37 + 0.25 * sin(age * 2.2), 0.16 * cos(age * 3.2))
					target = target.lerp(Vector2(-0.72 + cursor.x, -0.55 - cursor.y), mouse_reach)
				Screen.AUDIO:
					target.y += 0.13 * sin(age * 5.0)
				Screen.DOCUMENT:
					target += Vector2(0.58 * fmod(age * 1.4, 1.0), 0.23 - 0.13 * fmod(floorf(age * 1.4), 4.0))
					target = target.lerp(Vector2(-0.72 + cursor.x, -0.55 - cursor.y), mouse_reach)
				Screen.SEARCH:
					target += Vector2(0.29 + search_target.x, -search_target.y)
				Screen.CODE:
					target += Vector2(0.22, -0.39 * typing)
		Mood.NOD, Mood.CELEBRATE:
			target = Vector2(-1, -0.55) * (1.0 - smoothstep(0.11, 0.32, age))
		Mood.STARTLED: target = Vector2(-1.0, -0.6) * smoothstep(0.12, 0.36, age)
		Mood.SAD: target = Vector2(0, -0.8)
		Mood.CANCEL: target = Vector2(0, 0.18)
	if mood == Mood.THINK and thought_style == 3:
		target.x = 0.82 * sin(age * 3.2)
	target = target.lerp(Vector2(-0.84 + 0.15 * sin(time * 6.0), -0.55), inspect * (0.32 if mood == Mood.WAIT else 1.0))
	var weight := 0.0
	match mood:
		Mood.REST: weight = 0.75
		Mood.WAIT: weight = 0.35
		Mood.THINK: weight = 0.15
		Mood.TYPE: weight = 0.05
		Mood.CELEBRATE: weight = smoothstep(0.85, 1.18, age) * 0.7
	curiosity = lerpf(curiosity, weight * smoothstep(0.0, 0.11, time - last_attention) * smoothstep(0.0, 0.45, attention_until - time), 1.0 - exp(-delta * 9.0))
	target = target.lerp(Vector2(0.78 + 0.4 * cursor.x, -0.93), play_mouse)
	target = target.lerp(story.gaze, story.weight)
	target = target.lerp(pointer_target, curiosity)
	target = target.lerp(Vector2(0, 0.22) + pointer_target * curiosity, peek)
	if time >= next_dart:
		next_dart = time + random.randf_range(0.42, 1.18)
		dart = Vector2(random.randf_range(-0.11, 0.11), random.randf_range(-0.06, 0.06))
	if mood in [Mood.THINK, Mood.WAIT, Mood.TYPE]:
		target += dart * (1.0 - curiosity)
	gaze_goal = target.lerp(Vector2(-0.92, -0.65), burst_work)
	gaze = gaze.lerp(gaze_goal, 1.0 - exp(-delta * 23.0))
	var friendly := mood == Mood.REST and pointer.distance_to(Vector2(345, 165)) < 135.0
	var wink := 1.0 - smoothstep(0.08, 0.34, absf(attention_until - time - 0.61)) if friendly else 0.0
	slow_blink = lerpf(slow_blink, wink, 1.0 - exp(-delta * 20.0))
	return blink_curve(time - next_blink) * (1.0 - slow_blink)


## A damped pendulum follows changes in posture. Bound the integration after pauses.
func animate_bell(delta: float, impulse: float) -> void:
	swing_speed += impulse
	var remaining := minf(delta, 0.2)
	while remaining > 0.0:
		var step := minf(remaining, 0.008)
		swing_speed -= (bell.rotation.z * 145.0 + swing_speed * 6.5) * step
		bell.rotation.z += swing_speed * step
		remaining -= step
	pass


## Two equal links bend toward the outside of the chest. Clamp the wrist to
## the reachable sphere instead of stretching a limb when a target moves away.
func place_wrist(i: int, goal: Vector3) -> void:
	const LENGTH := 0.322
	var wrist := goal.limit_length(2.0 * LENGTH - 0.001)
	var axis := wrist.normalized()
	var pole := Vector3((i * 2.0 - 1.0) * 0.8, 0, -0.6)
	var elbow := wrist * 0.5 + pole.slide(axis).normalized() * sqrt(maxf(0.0, LENGTH * LENGTH - wrist.length_squared() * 0.25))
	var paint := arm_paints[i]
	var ink := paint.next_pass as ShaderMaterial
	var elbow_center := body.transform * paws[i].transform * elbow
	chest.set_shader_parameter("elbow_left" if i == 0 else "elbow_right", elbow_center)
	paint.set_shader_parameter("elbow", elbow)
	paint.set_shader_parameter("wrist", wrist)
	ink.set_shader_parameter("elbow", elbow)
	ink.set_shader_parameter("wrist", wrist)
	wrists[i].position = wrist
	pass


static func blink_curve(offset: float) -> float:
	return smoothstep(0.018, 0.078 if offset < 0.0 else 0.153, absf(offset))


## Reserve short gaps between the existing idle and extended wait gestures.
func animate_story(mood: Mood, age: float, delta: float) -> void:
	var quiet := mood == Mood.REST and (age < 12.5 or (age > 53.0 and age < 65.0))
	var waiting := mood == Mood.WAIT and screen_mode not in [Screen.CODE, Screen.AUDIO] and burst_work < 0.05
	var gap := fmod(age, 45.0)
	waiting = waiting and ((gap >= 5.9 and gap < 10.95) or (gap >= 29.9 and gap < 35.0))
	var thinking := mood == Mood.THINK
	var available := (quiet or waiting or thinking) and curiosity < 0.25 and sleep_depth < 0.05
	var clear_window := (thinking and age > 4.0) or (waiting and (gap < 6.25 or (gap >= 29.9 and gap < 30.25)))
	clear_window = clear_window or (quiet and ((age > 1.0 and age < 7.6) or (age > 53.0 and age < 60.0)))
	var working := mood in [Mood.THINK, Mood.TYPE, Mood.WAIT, Mood.PRESS]
	story.advance(delta, working, available, clear_window, age if mood == Mood.CELEBRATE else -1.0)
	pass


func pose(mood: Mood, time: float, age: float, delta: float) -> void:
	var happy := mood in [Mood.CELEBRATE, Mood.NOD]
	var sad := mood == Mood.SAD
	var shock := mood == Mood.STARTLED
	var thinking := mood == Mood.THINK
	var working := mood in [Mood.TYPE, Mood.PRESS, Mood.WAIT]
	if mood == Mood.STARTLED and last_mood != mood and time - puff_at > 3.0:
		puff_at = time
	if working and last_mood == Mood.THINK and chin_rest > 0.45:
		insight_at = time
	var idea_age := time - insight_at
	insight = sin(PI * clampf(idea_age / 0.28, 0.0, 1.0)) if working else 0.0
	var checking := mood == Mood.TYPE and stream_drive < 0.12 and age > 0.46
	review = lerpf(review, 1.0 if checking else 0.0, 1.0 - exp(-delta * 6.5))
	animate_story(mood, age, delta)
	animate_idle(mood, age, delta)
	animate_work(mood, age, delta)
	# Blend from the currently displayed pose, including interruptions mid-gesture.
	var blend := 1.0 - exp(-delta * 14.0)
	focus = lerpf(focus, 1.0 if working else 0.0, blend)
	var finish := smoothstep(0.75, 1.08, age) if mood == Mood.CELEBRATE else 0.0
	joy = lerpf(joy, 1.0 - finish if happy else 0.0, blend)
	var warmth := 0.0
	if mood == Mood.CELEBRATE:
		warmth = 1.0 - smoothstep(0.7, 1.45, age)
	elif mood == Mood.NOD:
		warmth = 0.75 * smoothstep(0.38, 0.62, confidence) * (1.0 - smoothstep(0.35, 0.65, age))
	blush = move_toward(blush, warmth, delta * 4.0)
	face_paint.set_shader_parameter("blush", blush)
	var startle := 1.0 - smoothstep(0.14, 0.39, age) if shock else 0.0
	surprise = lerpf(surprise, startle, 1.0 - exp(-delta * 25.0))
	var excitement := 0.0
	if mood == Mood.CELEBRATE:
		excitement = 1.0 - finish
		if ending == Ending.QUICK:
			excitement *= 0.22
		elif ending == Ending.RELIEF:
			excitement *= smoothstep(0.32, 0.58, age)
	elif mood == Mood.NOD:
		excitement = 0.86 if recovered else 0.64 * smoothstep(0.38, 0.62, confidence)
	delight = lerpf(delight, excitement, blend)
	sparkle = lerpf(sparkle, excitement * (1.0 - smoothstep(0.55, 1.22, age)), blend)
	var relieved := (mood == Mood.NOD and recovered) or (mood == Mood.CELEBRATE and ending == Ending.RELIEF)
	var exhale := smoothstep(0.09, 0.23, age) * (1.0 - smoothstep(0.38, 0.62, age))
	relief = lerpf(relief, exhale if relieved else 0.0, blend)
	# A retry already has the paw over the keys. Use a shorter, quieter tap.
	var retry_age := time - retry_at
	var retrying := mood == Mood.WAIT and retry_age >= 0.0 and retry_age < 0.46 and burst_work < 0.1
	var lift_target := 0.55 * pow(sin(maxf(0.0, age - 0.045) * 8.3), 2) if mood == Mood.PRESS else 0.0
	if retrying:
		lift_target = 0.25 * sin(PI * clampf(retry_age / 0.26, 0.0, 1.0))
	paw_lift = lerpf(paw_lift, lift_target, 1.0 - exp(-delta * 24.0))
	var strike := smoothstep(0.27, 0.37, age) if mood == Mood.PRESS else 0.0
	if retrying:
		strike = smoothstep(0.17, 0.27, retry_age) * (1.0 - smoothstep(0.32, 0.45, retry_age))
	enter_press = lerpf(enter_press, strike, 1.0 - exp(-delta * 28.0))
	code_time += delta * typing
	monitor.set_shader_parameter("code_time", code_time)
	var left_pad := Vector3.ZERO
	var right_pad := Vector3.ZERO
	var taps := Vector2.ZERO
	var enter_depth := 0.0
	var prep := sin(PI * clampf(age / 0.16, 0.0, 1.0)) if mood == Mood.CELEBRATE else 0.0
	var leap := smoothstep(0.12, 0.42, age) * (1.0 - smoothstep(0.56, 0.87, age)) if mood == Mood.CELEBRATE else 0.0
	if mood == Mood.CELEBRATE:
		match ending:
			Ending.QUICK: leap *= 0.17
			Ending.LONG: leap *= 0.64
			Ending.RELIEF: leap *= 0.36
			Ending.PROUD: leap *= 1.08
	leap *= celebration_strength
	var should_hide := mood == Mood.STARTLED and failure_streak >= 3
	cover = move_toward(cover, smoothstep(0.08, 0.31, age) * (1.0 - smoothstep(0.52, 0.83, age)) if should_hide else 0.0, delta * 5.0)
	var point := mood == Mood.WAIT and screen_mode == Screen.SEARCH and screen_age > 1.72 and screen_age < 3.05 and burst_work < 0.1 and maxf(groom, maxf(stretch, lounge)) < 0.1
	pointing = move_toward(pointing, 1.0 if point else 0.0, delta * 3.8)
	if screen_mode == Screen.SEARCH:
		# Eyes follow the lens before the forepaw reaches the highlighted row.
		var lock := smoothstep(1.4, 1.79, screen_age) * (1.0 - smoothstep(3.06, 3.52, screen_age))
		var scan := Vector2(sin(screen_age * 2.1) * 0.28, cos(screen_age * 3.0) * 0.16)
		search_target = scan.lerp(Vector2(-0.065, 0.095), lock)
		monitor.set_shader_parameter("search_target", search_target)
		monitor.set_shader_parameter("selection", pointing)
	var proud := mood == Mood.CELEBRATE and ending == Ending.PROUD and age > 0.82 and age < 1.45
	high_five = move_toward(high_five, 1.0 if proud else 0.0, delta * 5.0)
	var rub := smoothstep(0.11, 0.4, age) if mood == Mood.STARTLED and not should_hide and confidence < -0.55 else 0.0
	cheek_rub = move_toward(cheek_rub, rub, delta * 3.6)
	var hello := smoothstep(0.49, 0.86, age) * (1.0 - smoothstep(1.28, 1.75, age)) if mood == Mood.CELEBRATE else 0.0
	if ending == Ending.QUICK:
		hello *= 0.21
	elif ending == Ending.RELIEF:
		hello *= 0.68
	if story.finish_rub:
		hello *= 1.0 - smoothstep(0.48, 0.79, age)
	wave = move_toward(wave, hello, delta * 3.5)
	var blink := animate_attention(mood, age, time, delta)
	if mood == Mood.CELEBRATE and ending not in [Ending.QUICK, Ending.PROUD]:
		blink *= smoothstep(0.045, 0.175, absf(age - 1.59))
	if working and fatigue > 0.4:
		# A tired glance lingers on reopening, without delaying the next action.
		blink = lerpf(blink, blink * blink, fatigue * 0.48)
	blink *= 1.0 - relief
	var peek_blink := absf(fmod(age, 13.0) - 5.63)
	blink *= lerpf(1.0, smoothstep(0.02, 0.15, peek_blink), peek)
	if mood == Mood.CELEBRATE and ending == Ending.QUICK:
		blink *= lerpf(1.0, smoothstep(0.04, 0.22, absf(age - 1.48)), finish)
	if wake_age < 0.8:
		blink *= smoothstep(0.015, 0.093, absf(wake_age - 0.46)) * smoothstep(0.01, 0.08, absf(wake_age - 0.68))
	if mood == Mood.REST:
		blink *= 1.0 - release * (1.0 - smoothstep(0.02, 0.24, absf(age - 0.52)))
	var nap := sleep_depth
	var sleepy := lerpf(drowsy, 1.0, nap)
	gaze *= 1.0 - sleepy
	var follow := 1.0 - exp(-delta * 6.0)
	droop = lerpf(droop, 1.0 if sad else 0.0, follow)
	follow_gaze = follow_gaze.lerp(gaze, 1.0 - exp(-delta * 13.0))
	var landing := 0.0
	if mood == Mood.CELEBRATE and ending != Ending.QUICK:
		landing = smoothstep(0.71, 0.87, age) * (1.0 - smoothstep(0.87, 1.12, age))
	# The head, ears and tail absorb the landing at different speeds.
	var settle_back := 0.0
	if mood == Mood.CELEBRATE and ending != Ending.QUICK:
		settle_back = smoothstep(0.87, 1.01, age) * (1.0 - smoothstep(1.01, 1.24, age))
	recoil = lerpf(recoil, (landing - 0.62 * settle_back) * celebration_strength, 1.0 - exp(-delta * 23.0))
	var inhale := lerpf(sin(time * 2.9 - 0.46), sin(time * 1.65 - 0.46), nap)
	var squash := -0.009 * inhale * (1.0 - 0.6 * focus) + 0.048 * recoil + 0.028 * prep - 0.023 * leap + 0.018 * nap
	chest.set_shader_parameter("squash", squash)
	(chest.next_pass as ShaderMaterial).set_shader_parameter("squash", squash)
	animate_mouse(mood, age, delta)
	var hold := smoothstep(0.0, 1.0, mouse_reach)
	var previous := body.position
	body.position.x = lerpf(body.position.x, 0.38 + follow_gaze.x * 0.055 - 0.054 * wave - 0.18 * inspect + 0.13 * hold + 0.039 * knead * sin(time * 5.0), follow)
	jump_height = move_toward(jump_height, leap * 0.29 - 0.048 * prep, delta * 1.55)
	body.position.y = lerpf(sin(time * 2.9), sin(time * 1.65), nap) * 0.025 + jump_height - droop * 0.06 - 0.041 * release - 0.062 * relief - 0.044 * recoil
	var lean := smoothstep(0.0, 1.0, chin_rest)
	var bow := 0.0
	if mood == Mood.CELEBRATE and ending not in [Ending.QUICK, Ending.PROUD]:
		bow = smoothstep(1.39, 1.62, age) * (1.0 - smoothstep(1.66, 1.97, age))
	var neck_target := Vector3(-0.075 * review - 0.105 * groom - 0.11 * lean * (1.0 - cradle) - 0.23 * inspect - 0.10 * hold,
		2.35 - 0.072 * recoil - 0.046 * prep + 0.055 * insight - 0.083 * bow - 0.82 * nap - 0.25 * groom - 0.1 * lean - 0.17 * inspect - 0.57 * lounge, 0.69 * nap + 0.52 * lounge + 0.24 * inspect + 0.23 * groom)
	neck_target.y -= 0.32 * story.rub + 0.46 * story.comb + 0.12 * story.sneeze
	neck_target.x += 0.12 * story.rub - 0.22 * story.comb
	neck_target.z += 0.11 * story.comb
	head.position = neck.step(head.position, neck_target, 18.0, delta, 2.6)
	var balance := 0.027 * wave - 0.032 * groom + 0.013 * typing * sin(typing_phase) + 0.022 * inspect
	body.rotation.z = lerpf(body.rotation.z, balance, blend)
	body.rotation.x = lerpf(body.rotation.x, (0.044 + work_energy * 0.038) * focus - 0.086 * release + 0.025 * typing + 0.1 * (pace - 1.0) - 0.04 * surprise - 0.07 * joy * attitude, follow)
	animate_bell(delta, (previous.x - body.position.x) * 38.0 + (body.position.y - previous.y) * 9.0)
	var bell_pos := bell.transform * Vector3(0, -0.15, 0)
	chest.set_shader_parameter("bell_center", Vector2(bell_pos.x / 0.82, (bell_pos.y - 1.01) / 0.95))
	var turn := -0.22 * focus + follow_gaze.x * 0.115 + 0.035 * sin(time * 1.8)
	if happy:
		turn -= 0.23 * (1.0 - smoothstep(0.11, 0.32, age))
	var roll := 0.19 if thinking else 0.034 * sin(time * 2.3)
	# The face points along +Z, so positive X rotation looks down.
	var pitch := 0.23 if sad else -0.08 + focus * 0.15
	if mood == Mood.NOD:
		var nod := smoothstep(0.10, 0.23, age) * (1.0 - smoothstep(0.31, 0.56, age))
		var depth := 0.12 if nod_style == 1 else 0.22
		roll += 0.13 * nod * smile_side if nod_style == 2 else 0.0
		pitch += depth * nod * (1.0 - 0.6 * burst_work) - 0.1 * attitude + 0.12 * blush
		roll -= 0.14 * attitude
	elif mood == Mood.STARTLED:
		roll = 0.15 * sin(age * 24) * exp(-age * 5)
		var check := smoothstep(0.16, 0.46, age)
		turn -= 0.28 * check
		roll += 0.18 * check - 0.38 * cheek_rub
		pitch += 0.21 * check - 0.22 * exp(-age * 4)
	elif mood == Mood.CELEBRATE:
		if ending == Ending.PROUD:
			pitch -= 0.17 * joy
		elif ending == Ending.QUICK:
			pitch += 0.22 * sin(PI * clampf(age / 0.49, 0.0, 1.0))
		elif ending == Ending.LONG:
			pitch -= 0.19 * leap
	elif mood == Mood.WAIT:
		if screen_mode == Screen.IMAGE:
			roll += 0.16 * sin(age * 2.5)
		elif screen_mode == Screen.AUDIO:
			pitch += 0.07 * sin(age * 5.0)
		elif tool_kind == "glob":
			pitch -= 0.11
	elif mood == Mood.CANCEL:
		pitch -= 0.095 * smoothstep(0.0, 0.36, age)
		roll += 0.09
	elif mood == Mood.THINK:
		pitch -= 0.11 + 0.04 * sin(time * 3)
	roll = lerpf(roll, 0.26, lean) + groom * 0.14
	pitch += 0.17 * recoil + 0.12 * prep
	pitch += drowsy * 0.32 - 0.23 * (yawn + stretch) + lean * 0.16
	var target := Vector3(lerpf(pitch, 0.04, nap), turn, lerpf(roll, -0.09, nap))
	target = target.lerp(Vector3(0.12, -0.39, -0.09), inspect)
	target = target.lerp(Vector3(-0.01, 0.48, -0.22), tail_watch)
	target = target.lerp(Vector3(0.36, 0.08, 0.09), bell_watch)
	target = target.lerp(Vector3(0.27, 0.36, -0.15 + 0.19 * cursor.x), play_mouse)
	target.z += 0.13 * slow_blink - 0.12 * lounge + 0.085 * wave + 0.16 * finish - 0.22 * cradle
	target = target.lerp(Vector3(-0.16, 0.03, 0.12), peek)
	var retry := clampf((time - retry_at) / 0.38, 0.0, 1.0)
	if working:
		target.y += 0.095 * sin(retry * TAU) * sin(retry * PI)
	target.x += 0.21 * bow - 0.115 * insight
	target.y -= 0.13 * review
	target.z -= 0.092 * review
	target.x -= 0.09 * follow_gaze.y * curiosity
	target.y += 0.065 * follow_gaze.x * curiosity
	target.z += 0.047 * smile_side * joy * (1.0 - delight)
	# Exact critically damped spring, retaining velocity when a gesture is interrupted.
	if absf(head.rotation.y - target.y) > 0.38 and time - turn_blink > 1.8 and not shock and wake_age > 0.85:
		turn_blink = time + 0.065
	blink *= blink_curve(time - turn_blink)
	var follow_story := Vector3(-story.gaze.y * 0.23, story.gaze.x * 0.32, -story.gaze.x * 0.12)
	target = target.lerp(follow_story, story.weight)
	target += Vector3(0.28 * story.sneeze - 0.13 * story.surprise, -0.16 * story.comb, 0.33 * story.comb - 0.18 * story.rub + 0.19 * story.flick)
	head.rotation = turn_motion.step(head.rotation, target, 21.0, delta)
	head_velocity = turn_motion.velocity
	if neck.velocity.length() > 0.17 or head_velocity.length() > 0.8:
		motion_until = time + 0.13
	animate_face(mood, time, age, delta, blink, sleepy)
	for i in 2:
		var grip := hold if i == 1 else 0.0
		var previous_arm := paws[i].rotation
		var previous_origin := paws[i].position
		var side := i * 2.0 - 1.0
		var tap := side * sin(typing_phase + 0.12 * side) * typing
		if i == 0:
			tap *= 1.0 - solo
		else:
			tap *= 1.0 - smoothstep(0.0, 0.55, mouse_reach)
		tap -= story.taps[i]
		var clean := story.comb if i == 0 else story.rub
		var swipe := story.swat if i == 1 else 0.0
		var scrub := sin((story.time if mood != Mood.CELEBRATE else age) * 17.0) * clean
		var toss := leap
		if i == 0 and leap > 0.0:
			# The waving paw leads, the other paw trails the jump and folds first.
			toss *= 0.79 + 0.21 * smoothstep(0.16, 0.39, age) - 0.26 * smoothstep(0.52, 0.76, age)
		var lift := paw_lift if i == 1 else 0.0
		if story.beat == Stories.Beat.BREAK:
			var windup := story.time - 0.33 * i
			lift += 0.55 * story.weight * Stories.pulse(windup, 3.02, 3.24, 3.27, 3.46)
		var press := enter_press if i == 1 else 0.0
		var wash := groom if i == 0 else 0.0
		var pad_press := side * knead * sin(time * 5.0)
		var shoulder := wave if i == 1 else 0.0
		paws[i].position.z = 0.34 + 0.16 * press + 0.28 * wash
		paws[i].position.y = 1.22 - 0.055 * press + 0.16 * wash + 0.057 * pad_press + 0.054 * shoulder - 0.024 * release + 0.021 * tap
		paws[i].position.x = side * (0.52 + nap * 0.28) + press * 0.27 + (0.61 * (wash - wipe) if i == 0 else 0.0)
		if i == 1:
			paws[i].position += Vector3(0.18 + 0.057 * inspect, -0.14, 0.16) * grip
			paws[i].position.y += 0.48 * grip * (1.0 - grip)
			paws[i].position += Vector3(-0.15, 0.01, -0.15) * bell_watch
		var gesture := pointing if i == 0 else high_five
		paws[i].position += Vector3(-0.28 - side * 0.12, 0.47, 0.23) * cover + Vector3(0, 0.15, 0.12) * cradle
		paws[i].position += (Vector3(-0.21, 0.09, 0.08) if i == 0 else Vector3(-0.14, 0.09, 0.39)) * gesture
		var lift_offset := Vector3(-0.05, 0.25, 0.38) if i == 1 else Vector3(-0.21, 0.35, 0.34)
		paws[i].position += lift_offset * clean
		paws[i].position += Vector3(0.2, 0.16, 0.18) * swipe
		paws[i].position = shoulders[i].step(previous_origin, paws[i].position, 52.0 if press > 0.01 else 27.0, delta)
		paws[i].rotation.x = -0.66 - 0.20 * focus - tap * 0.15 - lift - toss * 1.44 - 0.15 * recoil + press * 0.14
		paws[i].rotation.z = side * (0.12 + toss * 0.68)
		paws[i].rotation.x -= stretch * 1.82 + wash * 1.55 + (wipe * 0.49 if i == 0 else 0.0) + 0.13 * pad_press
		paws[i].rotation.z += side * stretch * 0.66 + (-0.39 * wash + 0.51 * wipe if i == 0 else 0.0)
		if i == 0:
			paws[i].rotation.x = lerpf(paws[i].rotation.x, -2.19, lean)
			paws[i].rotation.z += 0.27 * lean
		else:
			paws[i].rotation.x = lerpf(paws[i].rotation.x, -2.19, cradle)
			paws[i].rotation.z -= 0.27 * cradle
			var rub_angle := -2.6 + 0.12 * sin(time * 22.0)
			paws[i].rotation.x = lerpf(paws[i].rotation.x, rub_angle, cheek_rub)
			paws[i].rotation.z = lerpf(paws[i].rotation.z, 0.39, cheek_rub)
			paws[i].rotation.x = lerpf(paws[i].rotation.x, -2.38, wave)
			paws[i].rotation.z = lerpf(paws[i].rotation.z, 0.82 + 0.14 * sin(time * 16.0), wave)
		paws[i].rotation.x = lerpf(paws[i].rotation.x, -2.47, cover)
		paws[i].rotation.z = lerpf(paws[i].rotation.z, 0.0, cover)
		paws[i].rotation.x = lerpf(paws[i].rotation.x, -1.12 if i == 0 else -2.34, gesture)
		paws[i].rotation.z = lerpf(paws[i].rotation.z, -1.18 if i == 0 else 0.32, gesture)
		if i == 1:
			paws[i].rotation.x = lerpf(paws[i].rotation.x, -1.88 + 0.084 * sin(age * 13.0), bell_watch)
			paws[i].rotation.z = lerpf(paws[i].rotation.z, -0.16, bell_watch)
		paws[i].rotation.z = lerpf(paws[i].rotation.z, 0.72, grip)
		paws[i].rotation.x = lerpf(paws[i].rotation.x, -2.53 if i == 1 else -2.78, clean) + 0.12 * scrub
		paws[i].rotation.z = lerpf(paws[i].rotation.z, 0.14 if i == 1 else -0.49, clean) + 0.14 * scrub
		paws[i].rotation.x = lerpf(paws[i].rotation.x, -2.42, swipe)
		paws[i].rotation.z = lerpf(paws[i].rotation.z, 0.40, swipe)
		# Carry the arm back from an interrupted gesture without snapping to the keys.
		paws[i].rotation = arms[i].step(previous_arm, paws[i].rotation, 70.0 if typing + lift + press > 0.04 else 34.0, delta, 5.9)
		var wrist := wrists[i]
		var wrist_goal := Vector3(0.23 * wash - 0.16 * tap + 0.11 * shoulder, 0, shoulder * 0.43 * sin(time * 16.0 + 0.4) - 0.24 * wash)
		wrist.rotation = hands[i].step(wrist.rotation, wrist_goal, 42.0, delta)
		var goal := Vector3(0, -0.62, 0)
		# Acquire the key continuously while the arm descends from the cheek.
		var alignment := smoothstep(-1.58, -1.04, paws[i].rotation.x)
		var reach := maxf(press, maxf(0.0, -tap)) * alignment
		if reach > 0.001:
			var key_x := lerpf(keys[key_targets[i]].position.x, keys[8].position.x, smoothstep(0.0, 0.13, press))
			var contact_point := Vector3(key_x, 0.625, 1.01)
			var local_goal := (body.transform * paws[i].transform).affine_inverse() * contact_point
			goal = goal.lerp(local_goal - wrist.basis * Vector3(0, -0.15, 0), reach)
		if grip > 0.0:
			var contact_point := mouse.position + Vector3(-0.034, 0.32 - 0.023 * click, -0.135)
			var local_goal := (body.transform * paws[i].transform).affine_inverse() * contact_point
			goal = goal.lerp(local_goal - wrist.basis * Vector3(0, -0.15, 0), grip)
		# A distant key must not pull the pad faster than the rotating arm.
		if reach > 0.0 and last_pad[i] != Vector3.ZERO and delta > 0.0:
			var shoulder_frame := body.transform * paws[i].transform
			var pad_offset := wrist.basis * Vector3(0, -0.15, 0)
			var previous_pad := shoulder_frame.affine_inverse() * last_pad[i]
			goal = (previous_pad - pad_offset).move_toward(goal, delta * 7.8)
		place_wrist(i, goal)
		if arms[i].velocity.length() > 1.15 or shoulders[i].velocity.length() > 0.49:
			motion_until = maxf(motion_until, time + 0.11)
		var pad := body.transform * paws[i].transform * wrist.transform * Vector3(0, -0.15, 0)
		last_pad[i] = pad
		if i == 0:
			left_pad = pad
		else:
			right_pad = pad
		# Only a pad low enough to overlap the front of the key can depress it.
		var over_keys := 1.0 - smoothstep(0.29, 0.44, absf(pad.z - keys[0].position.z))
		var contact := (1.0 - smoothstep(0.65, 0.78, pad.y)) * over_keys
		taps[i] = contact * maxf(smoothstep(0.35, 0.95, -tap), 0.32 * maxf(0.0, -pad_press))
		if i == 1:
			enter_depth = contact * press * (1.0 - smoothstep(0.13, 0.26, absf(pad.x - keys[8].position.x)))
		paw_contacts[i] = pad.x
		paw_contacts[i + 2] = pad.y
	impact_age += delta
	# Capture the impact position so a returning paw cannot drag the wave.
	for i in 2:
		var force := taps.x if i == 0 else maxf(taps.y, enter_depth)
		key_waves[i + 2] = minf(1.0, key_waves[i + 2] + delta)
		if force > 0.45 and not striking[i]:
			if i == 1 and enter_depth > 0.45:
				impact_age = 0.0
			striking[i] = true
			key_waves[i] = keys[8].position.x if i == 1 and enter_depth > 0.45 else paw_contacts[i]
			key_waves[i + 2] = 0.0
		elif force < 0.18:
			striking[i] = false
	var sweep_x := lerpf(-0.95, 1.72, smoothstep(0.18, 1.03, age)) if mood == Mood.CELEBRATE else -2.0
	# Weight neighboring keys by distance to the animated pads.
	for i in keys.size():
		var key := keys[i]
		var left := taps.x * (1.0 - smoothstep(0.06, 0.32, absf(key.position.x - paw_contacts.x)))
		var right := taps.y * (1.0 - smoothstep(0.06, 0.32, absf(key.position.x - paw_contacts.y)))
		var depth := enter_depth if i == 8 else maxf(left, right)
		key.position.y = 0.49 - 0.04 * depth
	for paint in key_materials:
		paint.set_shader_parameter("paw_contacts", paw_contacts)
		paint.set_shader_parameter("key_waves", key_waves)
		paint.set_shader_parameter("sweep_x", sweep_x)
	var expression := Vector3(joy, maxf(yawn, surprise), maxf(nap, cradle))
	var fur_offset := clampf(-head_velocity.z * 0.017, -0.04, 0.04)
	face_paint.set_shader_parameter("fur_sway", fur_offset)
	(face_paint.next_pass as ShaderMaterial).set_shader_parameter("fur_sway", fur_offset)
	face_paint.set_shader_parameter("expression", expression)
	(face_paint.next_pass as ShaderMaterial).set_shader_parameter("expression", expression)
	desk.set_shader_parameter("body_shadow", body.position)
	desk.set_shader_parameter("pad_left", left_pad)
	desk.set_shader_parameter("pad_right", right_pad)
	chest.set_shader_parameter("pad_left", left_pad)
	chest.set_shader_parameter("pad_right", right_pad)
	face_paint.set_shader_parameter("pad_left", left_pad)
	face_paint.set_shader_parameter("pad_right", right_pad)
	var hook := 1.0 if mood == Mood.THINK else 0.38 * joy - 0.32 * surprise
	var puff := 1.0 - smoothstep(0.1, 0.42, time - puff_at)
	tail_pose = tail_pose.lerp(Vector3(hook, maxf(nap, maxf(lounge, droop)), puff), blend)
	tail_paint.set_shader_parameter("tail_pose", tail_pose)
	(tail_paint.next_pass as ShaderMaterial).set_shader_parameter("tail_pose", tail_pose)
	var sway := (0.09 + 0.06 * work_energy) * sin(time * 2.1) * (1.0 - 0.85 * tail_pose.x) - 0.36 * droop + 0.08 * joy + 0.18 * attitude
	sway = lerpf(sway, 0.064, 0.86 * maxf(0.0, tail_pose.x))
	# Counterbalance the reach so the tail stays inside the transparent viewport.
	tail.position.x = 0.52 - 0.13 * hold
	tail.rotation.z = lerpf(tail.rotation.z, lerpf(sway + 0.075 * play_mouse, 0.08 + 0.018 * sin(time), nap), follow)
	tail.rotation.y = 0.22 * sin(time * 1.75) * (1.0 - 0.88 * nap)
	var flick := pow(maxf(0.0, sin(time * 2.6)), 6.0) * sin(time * 15.0)
	var touch_bell := bell_watch > 0.5 and right_pad.distance_to(body.transform * bell_pos) < 0.37
	if touch_bell and not bell_contact:
		swing_speed += 2.2
	bell_contact = touch_bell
	var echo := sin(age * 23.0) * (1.0 - smoothstep(0.18, 0.61, age)) if recovered and mood == Mood.NOD else 0.0
	tail_wave = lerpf(tail_wave, 0.078 * echo + 0.079 * tail_watch * sin(time * 12.0) + 0.078 * recoil + 0.034 * sin(time * 3.1) * (1.0 - focus) * (1.0 - nap), blend)
	tail_paint.set_shader_parameter("wave_offset", tail_wave)
	(tail_paint.next_pass as ShaderMaterial).set_shader_parameter("wave_offset", tail_wave)
	var bend := (0.055 * sin(time * 3.1) + flick * (0.14 - 0.09 * focus)) * (1.0 - 0.8 * tail_pose.x) + 0.28 * joy - 0.17 * surprise
	mid_bend = lerpf(mid_bend, (0.34 * bend - 0.4 * body.rotation.z - 0.043 * neck.velocity.x) * (1.0 - nap), 1.0 - exp(-delta * 10.0))
	tail_bend = lerpf(tail_bend, (0.46 * bend + 0.75 * mid_bend - 0.012 * head_velocity.z) * (1.0 - nap), 1.0 - exp(-delta * 7.5))
	tail_paint.set_shader_parameter("mid_bend", mid_bend)
	(tail_paint.next_pass as ShaderMaterial).set_shader_parameter("mid_bend", mid_bend)
	tail_paint.set_shader_parameter("tip_bend", tail_bend)
	(tail_paint.next_pass as ShaderMaterial).set_shader_parameter("tip_bend", tail_bend)
	var tilt := -0.54 * recoil + 0.1 * sin(time * 3.0) + 0.7 * surprise - 0.5 * (droop + nap) + 0.3 * joy
	tuft.rotation.z = lerpf(tuft.rotation.z, tilt - 0.06 * head_velocity.z, 1.0 - exp(-delta * 9.0))
	for i in sparks.size():
		sparks[i].visible = sparkle > 0.05 and (i % 4 == 0 or sparkle > 0.9 or (i % 2 == 0 and sparkle > 0.75))
		var a := i * TAU / sparks.size() + time * 0.4
		sparks[i].position = Vector3(0.3 + 1.91 * cos(a), 2.32 + 1.31 * sin(a), 0.95)
		sparks[i].scale = Vector3.ONE * (0.73 + 0.32 * sin(time * 8 + i)) * maxf(0.01, sparkle)
	pass


## Eyes lead the head. Ears settle next, then the whiskers follow the turn.
func animate_face(mood: Mood, time: float, age: float, delta: float, blink: float, sleepy: float) -> void:
	var puzzled := maxf(0.0, -attitude)
	var study := 1.0 if mood == Mood.THINK else 0.0
	var doubt := smoothstep(0.18, 0.48, age) if mood == Mood.STARTLED else 0.0
	var settle := 1.0 - exp(-delta * 12.0)
	lid_drop = lerpf(lid_drop, (0.31 * focus * (1.0 - insight) + 0.22 * study + 0.43 * doubt + 0.105 * fatigue) * (1.0 - peek), settle)
	pupil = lerpf(pupil, 0.51 + 0.09 * insight + 0.12 * peek + 0.08 * joy - 0.24 * surprise - 0.06 * focus, 1.0 - exp(-delta * 28.0))
	eye_paint.set_shader_parameter("lid_curve", -1.0 if maxf(sleepy, yawn) > 0.5 else 1.0)
	eye_paint.set_shader_parameter("reflection", Vector2(-head.rotation.y, head.rotation.x) * 0.31)
	eye_paint.set_shader_parameter("pupil", pupil)
	eye_paint.set_shader_parameter("concentration", focus * (1.0 - peek) * (1.0 - surprise))
	eye_paint.set_shader_parameter("look", gaze * 0.21)
	eye_paint.set_shader_parameter("lid_drop", lid_drop)
	eye_paint.set_shader_parameter("lower_lid", 0.26 * joy + 0.18 * inspect + 0.23 * doubt + 0.19 * lounge)
	var star := 1.0 - smoothstep(0.06, 0.21, absf(age - 1.19)) if mood == Mood.CELEBRATE and ending != Ending.QUICK else 0.0
	eye_paint.set_shader_parameter("star_eye", star)
	var lick := maxf(0.0, groom - wipe * 1.7) * smoothstep(1.72, 2.06, -paws[0].rotation.x)
	var gape := maxf(maxf(maxf(maxf(story.sneeze, surprise), yawn), 0.55 * relief), smoothstep(0.89, 1.0, delight) * 0.78)
	gape = maxf(gape, 0.56 * lick)
	gasp.visible = gape > 0.25
	gasp.scale.y = 0.105 * maxf(0.01, gape)
	gasp.scale.x = 0.085 + 0.025 * delight
	fang.visible = delight > 0.91 and gasp.visible
	tongue.visible = delight > 0.89 or lick > 0.52
	smile.visible = not gasp.visible or tongue.visible
	smile.scale.x = 1.0 + 0.14 * joy - 0.18 * focus - 0.21 * doubt
	bend_lips = lerpf(bend_lips, 1.0 - 1.85 * droop - 0.45 * focus - 0.52 * study - 1.21 * doubt - 0.52 * puzzled + 0.2 * joy, settle)
	lip_paint.set_shader_parameter("smile_bend", bend_lips)
	lip_paint.set_shader_parameter("smirk", 0.81 * attitude * smile_side * (1.0 - delight))
	smile.rotation.z = lerpf(smile.rotation.z, 0.12 * attitude - 0.09 * study, settle)
	var squint := clampf(0.32 * joy + 0.85 * delight + 0.88 * knead + 0.29 * lounge, 0.0, 1.0)
	ear_tilt = lerpf(ear_tilt, 0.62 * droop + 0.46 * surprise - 0.08 * joy - 0.18 * attitude + 0.32 * sleepy, settle)
	var sweep := -0.19 * maxf(cover, cradle) + 0.18 * yawn - 0.16 * sleepy + 0.13 * joy - 0.16 * droop - 0.12 * surprise + 0.05 * focus
	whisker_angle = lerpf(whisker_angle, sweep - 0.024 * head_velocity.x, 1.0 - exp(-delta * 8.0))
	for i in 2:
		var side := i * 2.0 - 1.0
		var brow_weight := maxf(doubt, maxf(0.86 * inspect, 0.62 * study))
		brows[i].scale.x = lerpf(brows[i].scale.x, 0.106 * brow_weight + 0.001, settle)
		brows[i].visible = brows[i].scale.x > 0.028
		brows[i].rotation.z = side * (0.33 * inspect - 0.42 * doubt) + 0.31 * study
		brows[i].position.y = 0.278 + 0.042 * side * study
		var openness := blink * (1.0 - squint) * (1.0 - maxf(sleepy, maxf(yawn, maxf(stretch, groom))))
		openness *= 1.0 - maxf(story.sneeze, maxf(story.comb, story.rub * (1.0 if i == 1 else 0.93)))
		openness *= 1.0 + 0.24 * story.surprise
		if mood == Mood.CELEBRATE and ending == Ending.PROUD and i == 1:
			openness *= smoothstep(0.053, 0.14, absf(age - 1.31))
		if wake_age < 0.4 and wake_age > 0.0:
			openness = blink * smoothstep(0.055 + 0.11 * i, 0.28 + 0.11 * i, wake_age)
		lids[i].rotation.z = PI if maxf(sleepy, yawn) > 0.5 else 0.0
		var close := 1.0 - smoothstep(0.08, 0.55, openness)
		lids[i].visible = openness < 0.14
		eyes[i].visible = not lids[i].visible
		eyes[i].position = Vector3(side * 0.445 + gaze.x * 0.026, 0.025 + gaze.y * 0.022, 0.803 - side * gaze.x * 0.009 + close * 0.023)
		eyes[i].scale.x = 1.0 - 0.1 * focus + 0.18 * surprise + 0.15 * peek
		eyes[i].scale.y = maxf(0.09, openness * (1.0 - 0.42 * droop - 0.27 * inspect - 0.25 * doubt * puzzled + 0.32 * surprise + side * (0.16 * puzzled + 0.12 * study + 0.08 * doubt)))
		eyes[i].rotation.z = side * (-0.23 * joy + 0.26 * droop) * (1.0 - close)
		lids[i].position = eyes[i].position + Vector3(0, 0, 0.005)
		var flick := sin(PI * clampf((time - twitch_time) / 0.32, 0, 1)) if i == twitch_ear else 0.0
		var bounce := sin(PI * clampf((age - i * 0.065) / 0.27, 0.0, 1.0)) if mood in [Mood.NOD, Mood.CELEBRATE] else 0.0
		var tilt := ear_tilt + 0.26 * recoil + 0.2 * play_mouse * i - 0.22 * insight + 0.23 * flick - 0.15 * bounce + i * (0.24 * study + 0.21 * doubt)
		tilt += 0.36 * story.flick + (0.39 * story.comb if i == 0 else -0.15 * story.swat)
		ears[i].rotation.z = lerpf(ears[i].rotation.z, -side * (0.32 + tilt) - 0.022 * head_velocity.z, 1.0 - exp(-delta * 22.0))
		var alert := sin(PI * clampf((wake_age - 0.08 * i) / 0.31, 0.0, 1.0))
		var listening := 0.27 if mood == Mood.WAIT and screen_mode == Screen.AUDIO and i == 0 else 0.0
		if mood == Mood.NOD and nod_style == 1 and i == 1:
			flick += sin(PI * clampf((age - 0.12) / 0.26, 0.0, 1.0))
		var listen := listening + 0.21 * flick + 0.1 * gaze.x + 0.04 * gaze_goal.x - side * (0.12 * focus + 0.25 * alert)
		ears[i].rotation.y = lerpf(ears[i].rotation.y, listen, settle)
		ears[i].rotation.x = lerpf(ears[i].rotation.x, 0.17 * focus - 0.13 * surprise - 0.32 * alert, settle)
		var flex := 1.6 * joy - 1.1 * droop - 1.6 * sleepy + 0.68 * focus - side * 0.54 * head_velocity.z
		whisker_paints[i].set_shader_parameter("whisker_flex", clampf(flex, -2.0, 2.0))
		for j in 2:
			var whisker := whiskers[i * 2 + j]
			whisker.rotation.z = side * (0.08 - j * (0.35 + 0.16 * surprise + 0.08 * yawn) + whisker_angle + 0.018 * sin(time * 3.1 + j + i))
			whisker.rotation.y = -side * 0.18 * focus - 0.03 * head_velocity.y
	pass
