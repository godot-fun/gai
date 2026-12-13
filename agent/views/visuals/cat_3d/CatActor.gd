extends Node3D

## A jointed, procedural tabby. Shared unit meshes keep the stage asset-free.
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

var sphere := SphereMesh.new()
var cube := BoxMesh.new()
var ink := ShaderMaterial.new()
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
var dots: Array[Node3D] = []
var sparks: Array[Node3D] = []
var display: Node3D
var lines: Array[MeshInstance3D] = []
var focus := 0.0


func joint(parent: Node3D, pos: Vector3) -> Node3D:
	var pivot := Node3D.new()
	parent.add_child(pivot)
	pivot.position = pos
	return pivot


func part(parent: Node3D, pos: Vector3, radii: Vector3, color: Color, outline: bool = true, pattern: int = 0, box: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = cube if box else sphere
	var key := color.to_html() + str(outline) + str(pattern)
	if not paints.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = TOON
		paint.set_shader_parameter("pigment", color)
		paint.set_shader_parameter("pattern", pattern)
		if outline:
			paint.next_pass = ink
			if pattern == 3:
				var tail_ink := ink.duplicate() as ShaderMaterial
				tail_ink.set_shader_parameter("tail", true)
				paint.next_pass = tail_ink
		paints[key] = paint
	node.material_override = paints[key]
	parent.add_child(node)
	node.position = pos
	node.scale = radii
	return node


func _ready() -> void:
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 18
	cube.size = Vector3.ONE * 2
	ink.shader = INK
	body = joint(self, Vector3(0.38, 0, 0))
	part(body, Vector3(0, 1.01, 0), Vector3(0.82, 0.95, 0.65), ORANGE, true, 2)
	part(body, Vector3(0, 1.58, 0), Vector3(0.74, 0.18, 0.63), RED)
	part(body, Vector3(0, 1.48, 0.66), Vector3.ONE * 0.145, GOLD)
	part(body, Vector3(0, 1.46, 0.8), Vector3.ONE * 0.034, DARK, false)
	head = joint(body, Vector3(0, 2.35, 0))
	part(head, Vector3.ZERO, Vector3(1.18, 0.88, 0.86), ORANGE, true, 1)
	for side in [-1.0, 1.0]:
		build_side(side)
	build_face()
	tail = part(body, Vector3(0.52, 0.48, -0.44), Vector3.ONE, ORANGE, true, 3)
	var tube := SphereMesh.new()
	tube.radius = 1.0
	tube.height = 2.0
	tube.radial_segments = 16
	tube.rings = 56
	tail.mesh = tube
	build_desk()
	for i in 3:
		dots.append(part(self, Vector3(-1.58 + 0.24 * i, 3, 0), Vector3.ONE * 0.08, MILK))
	for i in 8:
		var star := joint(self, Vector3.ZERO)
		part(star, Vector3.ZERO, Vector3(0.04, 0.16, 0.04), GOLD, false)
		part(star, Vector3.ZERO, Vector3(0.12, 0.04, 0.04), GOLD, false)
		sparks.append(star)
	pose(Mood.REST, 0, 0, 0)
	pass


func build_side(side: float) -> void:
	var ear := joint(head, Vector3(side * 0.74, 0.5, 0))
	ears.append(ear)
	for inner in [false, true]:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.045
		cone.bottom_radius = 0.43
		cone.height = 0.85
		cone.radial_segments = 24
		var shell := part(ear, Vector3(0, 0.13, 0), Vector3(1, 1, 0.7), PINK if inner else ORANGE, not inner)
		shell.mesh = cone
		if inner:
			shell.position.z = 0.125
			shell.scale = Vector3(0.64, 0.69, 0.55)
			shell.position.y += 0.01
	var eye := joint(head, Vector3(side * 0.445, 0.025, 0.803))
	eyes.append(eye)
	var lid := joint(head, eye.position + Vector3(0, 0, 0.025))
	lids.append(lid)
	lid.rotation.y = side * 0.29
	for j in 5:
		var x := (j - 2) * 0.056
		var stroke := part(lid, Vector3(x, 0.04 - 4.4 * x * x, 0), Vector3(0.049, 0.02, 0.018), DARK, false)
		stroke.rotation.z = atan(-8.8 * x)
	eye.rotation.y = side * 0.29
	part(eye, Vector3.ZERO, Vector3(0.143, 0.197, 0.062), DARK, false)
	part(eye, Vector3(0, -0.103, 0.039), Vector3(0.09, 0.063, 0.021), Color("ac6240"), false)
	part(eye, Vector3(-0.044, 0.077, 0.058), Vector3.ONE * 0.042, Color.WHITE, false)
	part(eye, Vector3(0.052, -0.058, 0.062), Vector3.ONE * 0.018, Color.WHITE, false)
	var blush := part(head, Vector3(side * 0.69, -0.17, 0.688), Vector3(0.154, 0.065, 0.025), PINK, false)
	blush.rotation.y = side * 0.52
	for j in 2:
		var whisker := part(head, Vector3(side * 1.045, -0.19 - j * 0.135, 0.586), Vector3(0.24, 0.015, 0.016), DARK, false)
		whisker.rotation.z = side * (0.08 - j * 0.35)
	var paw := joint(body, Vector3(side * 0.52, 1.22, 0.34))
	paws.append(paw)
	part(paw, Vector3(0, -0.35, 0), Vector3(0.208, 0.46, 0.213), ORANGE)
	part(paw, Vector3(0, -0.77, 0), Vector3(0.238, 0.24, 0.255), MILK)
	part(body, Vector3(side * 0.55, 0.33, 0.28), Vector3(0.34, 0.29, 0.39), MILK)
	pass


func build_face() -> void:
	part(head, Vector3(0, -0.084, 0.865), Vector3(0.084, 0.055, 0.038), Color("a44543"), false)
	smile = joint(head, Vector3(0, -0.153, 0.86))
	for side in [-1.0, 1.0]:
		for j in 6:
			var angle := (j + 0.5) * PI / 6.0
			var lip := part(smile, Vector3(side * (1.0 - cos(angle)) * 0.081, -sin(angle) * 0.068, -0.013), Vector3(0.031, 0.016, 0.018), DARK, false)
			lip.rotation.z = side * (angle - PI / 2)
	gasp = part(head, Vector3(0, -0.235, 0.84), Vector3(0.085, 0.105, 0.038), DARK, false)
	pass


func build_desk() -> void:
	part(self, Vector3(0, 0.26, 1.15), Vector3(2.2, 0.09, 0.64), Color("df9568"), true, 0, true)
	part(self, Vector3(0.38, 0.4, 1.24), Vector3(1.0, 0.055, 0.32), NAVY, true, 0, true)
	for i in 9:
		keys.append(part(self, Vector3(-0.49 + i * 0.216, 0.49, 1.24), Vector3(0.095, 0.048, 0.24), RED if i == 8 else MILK, false, 0, true))
	display = joint(self, Vector3(-1.49, 1.15, 0.86))
	display.rotation.y = 0.37
	part(display, Vector3(0, -0.55, 0), Vector3(0.1, 0.26, 0.1), NAVY, true, 0, true)
	part(display, Vector3.ZERO, Vector3(0.69, 0.51, 0.06), MILK, true, 0, true)
	part(display, Vector3(0, 0, 0.07), Vector3(0.61, 0.425, 0.02), NAVY, false, 0, true)
	for i in 5:
		lines.append(part(display, Vector3(-0.2, 0.28 - i * 0.137, 0.1), Vector3(0.3, 0.027, 0.01), GOLD if i % 3 == 0 else Color("92f5dd"), false, 0, true))
	pass

func pose(mood: Mood, time: float, age: float, delta: float) -> void:
	var happy := mood in [Mood.CELEBRATE, Mood.NOD]
	var sad := mood == Mood.SAD
	var shock := mood in [Mood.STARTLED, Mood.CANCEL]
	var thinking := mood in [Mood.THINK, Mood.CANCEL]
	var working := mood in [Mood.TYPE, Mood.PRESS, Mood.WAIT]
	focus = move_toward(focus, 1.0 if working else 0.0, delta * 4)
	var leap := sin(PI * clampf((age - 0.12) / 0.72, 0.0, 1.0)) if mood == Mood.CELEBRATE else 0.0
	body.position.y = sin(time * 2.9) * 0.025 + leap * 0.29
	head.rotation.y = -0.32 * focus + 0.06 * sin(time * 1.8)
	head.rotation.z = 0.19 if thinking else 0.034 * sin(time * 2.3)
	head.rotation.x = -0.28 if sad else 0.09 - focus * 0.18
	if mood == Mood.NOD:
		head.rotation.x -= 0.25 * sin(age * 9)
	gasp.visible = shock
	smile.visible = not shock
	smile.scale.y = -1.0 if sad else 1.0
	var blink := smoothstep(0.0, 0.105, absf(fmod(time, 3.8) - 3.55))
	for i in 2:
		var side := i * 2.0 - 1.0
		lids[i].visible = happy or blink < 0.22
		eyes[i].visible = not lids[i].visible
		eyes[i].scale.y = maxf(0.09, blink * (1.32 if shock else 0.58 if sad else 1.0))
		eyes[i].rotation.z = side * (-0.23 if happy else 0.26 if sad else 0.0)
		ears[i].rotation.z = -side * (0.97 if sad else 0.32 + 0.18 * pow(maxf(0, sin(time * 4 + i)), 16))
		var tap := side * sin(time * 19) if mood == Mood.TYPE else 0.0
		var lift := 0.52 * sin(age * 7.4) if mood == Mood.PRESS and i == 1 else 0.0
		paws[i].rotation.x = -0.66 - 0.20 * focus - tap * 0.15 - lift - leap * 1.44
		paws[i].rotation.z = side * (0.12 + leap * 0.68)
		keys[2 + i * 5].position.y = 0.49 + minf(0, tap) * 0.042
	tail.rotation.z = 0.09 * sin(time * 2.1) - (0.36 if sad else 0.0)
	tail.rotation.y = 0.22 * sin(time * 1.75)
	for i in dots.size():
		dots[i].visible = thinking or mood == Mood.WAIT
		dots[i].position.y = 2.8 + 0.1 * sin(time * 5 - i)
	for i in sparks.size():
		sparks[i].visible = happy
		var a := i * TAU / sparks.size() + time * 0.4
		sparks[i].position = Vector3(0.3 + 1.91 * cos(a), 2.32 + 1.31 * sin(a), 0.95)
		sparks[i].scale = Vector3.ONE * (0.73 + 0.32 * sin(time * 8 + i))
	for i in lines.size():
		var width := 0.18 + 0.24 * absf(sin(i * 4.1 + (time * 3 if working else 0.0)))
		lines[i].scale.x = width
		lines[i].position.x = width - 0.48
	pass
