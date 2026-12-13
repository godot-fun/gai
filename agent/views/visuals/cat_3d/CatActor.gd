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
var sparks: Array[Node3D] = []
var display: Node3D
enum Screen { IDLE, DOTS, DOCUMENT, CODE, SEARCH, TERMINAL, SUCCESS, FAILURE }
var monitor := ShaderMaterial.new()
var screen_mode := Screen.IDLE
var screen_age := 0.0
var focus := 0.0
var typing := 0.0
var joy := 0.0
var surprise := 0.0
var typing_phase := 0.0
var enter_press := 0.0
var sleep_depth := 0.0
var drowsy := 0.0
var yawn := 0.0
var groom := 0.0
var stretch := 0.0


## Keep idle gestures independent of the agent state machine. A new task can
## interrupt even deep sleep without waiting for a gesture to finish.
func animate_idle(mood: Mood, age: float, delta: float) -> void:
	var idle := age if mood == Mood.REST else 0.0
	var blend := 1.0 - exp(-delta * 9.0)
	var wash := smoothstep(31.0, 31.6, idle) * (1.0 - smoothstep(33.4, 34.0, idle))
	groom = lerpf(groom, wash, blend)
	var reach := smoothstep(49.0, 50.0, idle) * (1.0 - smoothstep(51.0, 52.0, idle))
	stretch = lerpf(stretch, reach, blend)
	var gape := smoothstep(68.0, 69.0, idle) * (1.0 - smoothstep(70.0, 71.0, idle))
	yawn = lerpf(yawn, gape, blend)
	var nod := pow(maxf(0.0, sin(idle * 1.4)), 4.0) * smoothstep(120.0, 135.0, idle)
	drowsy = lerpf(drowsy, smoothstep(65.0, 120.0, idle) * 0.48 + nod * 0.52, blend)
	sleep_depth = move_toward(sleep_depth, smoothstep(177.0, 180.0, idle), delta * 2.6)
	monitor.set_shader_parameter("sleep_depth", sleep_depth)
	pass
var paw_lift := 0.0
var bell: Node3D
var swing_speed := 0.0
var gaze := Vector2.ZERO
var glance := Vector2.ZERO
var random := RandomNumberGenerator.new()
var next_glance := 2.0
var next_blink := 2.7
var twitch_time := 1.6
var twitch_ear := 0
var droop := 0.0
var paw_height := Vector2.ONE
var key_materials: Array[ShaderMaterial] = []
var lit_materials: Array[ShaderMaterial] = []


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
		if pattern == 6:
			key_materials.append(paint)
		elif pattern == 1 or pattern == 4:
			lit_materials.append(paint)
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
	bell = joint(body, Vector3(0, 1.63, 0.66))
	part(bell, Vector3(0, -0.15, 0), Vector3.ONE * 0.145, GOLD)
	part(bell, Vector3(0, -0.17, 0.14), Vector3.ONE * 0.034, DARK, false)
	part(bell, Vector3(-0.055, -0.085, 0.116), Vector3(0.038, 0.021, 0.012), MILK, false)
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
	part(paw, Vector3(0, -0.77, 0), Vector3(0.238, 0.24, 0.255), MILK, true, 4)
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
	part(self, Vector3(0, 0.26, 1.15), Vector3(2.2, 0.09, 0.64), Color("df9568"), true, 5, true)
	part(self, Vector3(-1.49, 0.37, 0.9), Vector3(0.35, 0.025, 0.24), NAVY, false, 0, true)
	part(self, Vector3(0.38, 0.4, 1.24), Vector3(1.0, 0.055, 0.32), NAVY, true, 0, true)
	for i in 9:
		keys.append(part(self, Vector3(-0.49 + i * 0.216, 0.49, 1.24), Vector3(0.095, 0.048, 0.24), RED if i == 8 else MILK, false, 6, true))
	display = joint(self, Vector3(-1.49, 1.15, 0.86))
	display.rotation.y = 0.37
	part(display, Vector3(0, -0.55, -0.10), Vector3(0.1, 0.26, 0.1), NAVY, true, 0, true)
	part(display, Vector3.ZERO, Vector3(0.69, 0.51, 0.06), MILK, true, 0, true)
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
				"read", "readfile", "readimage", "listdir", "webfetch": return Screen.DOCUMENT
				"write", "writefile", "edit", "editfile": return Screen.CODE
				"glob", "grep", "search", "websearch": return Screen.SEARCH
				"bash", "bashprocess", "shell", "terminal": return Screen.TERMINAL
			return Screen.DOTS
	return Screen.IDLE


func update_monitor(status: Mood, tool: String, delta: float) -> void:
	var next := monitor_mode(status, tool)
	if next != screen_mode:
		screen_mode = next
		screen_age = 0.0
		monitor.set_shader_parameter("mode", screen_mode)
	screen_age += delta
	monitor.set_shader_parameter("clock_sec", screen_age)
	pass

## Glances and blinks use the actor clock so tool events never restart them.
func animate_attention(mood: Mood, time: float, delta: float) -> float:
	if time >= next_glance:
		glance = Vector2(random.randf_range(-0.85, 0.85), random.randf_range(-0.4, 0.55)) if glance == Vector2.ZERO else Vector2.ZERO
		next_glance = time + (random.randf_range(2.0, 4.5) if glance == Vector2.ZERO else random.randf_range(0.6, 1.4))
	if time > twitch_time + 0.32:
		twitch_time = time + random.randf_range(2.4, 6.0)
		twitch_ear = random.randi_range(0, 1)
	if time > next_blink + 0.12:
		next_blink = time + random.randf_range(2.2, 5.6)
	var target := Vector2.ZERO
	match mood:
		Mood.REST: target = glance
		Mood.THINK: target = Vector2(0.55, 0.85)
		Mood.TYPE: target = Vector2(-0.25, -1) if fmod(time, 2.6) < 0.85 else Vector2(-1, -0.4)
		Mood.PRESS, Mood.WAIT: target = Vector2(-1, -0.55)
		Mood.SAD, Mood.CANCEL: target = Vector2(0, -0.8)
	gaze = gaze.lerp(target, 1.0 - exp(-delta * 23.0))
	return smoothstep(0.012, 0.115, absf(time - next_blink))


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


func pose(mood: Mood, time: float, age: float, delta: float) -> void:
	var happy := mood in [Mood.CELEBRATE, Mood.NOD]
	var sad := mood == Mood.SAD
	var shock := mood in [Mood.STARTLED, Mood.CANCEL]
	var thinking := mood in [Mood.THINK, Mood.CANCEL]
	var working := mood in [Mood.TYPE, Mood.PRESS, Mood.WAIT]
	animate_idle(mood, age, delta)
	# Blend from the currently displayed pose, including interruptions mid-gesture.
	var blend := 1.0 - exp(-delta * 14.0)
	focus = lerpf(focus, 1.0 if working else 0.0, blend)
	var writing := mood == Mood.TYPE or (mood == Mood.WAIT and screen_mode == Screen.CODE)
	var pause := smoothstep(0.79, 0.98, sin(time * 3.1))
	typing = lerpf(typing, 1.0 - pause if writing else 0.0, blend)
	joy = lerpf(joy, 1.0 if happy else 0.0, blend)
	surprise = lerpf(surprise, 1.0 if shock else 0.0, blend)
	typing_phase += delta * (18.0 + 3.0 * sin(time * 4.5))
	var lift_target := 0.52 * pow(sin(age * 7.4), 2) if mood == Mood.PRESS else 0.0
	paw_lift = lerpf(paw_lift, lift_target, 1.0 - exp(-delta * 24.0))
	var strike := smoothstep(0.27, 0.37, age) if mood == Mood.PRESS else 0.0
	enter_press = lerpf(enter_press, strike, 1.0 - exp(-delta * 28.0))
	keys[8].position.y = 0.49 - enter_press * 0.04
	var leap := sin(PI * clampf((age - 0.12) / 0.72, 0.0, 1.0)) if mood == Mood.CELEBRATE else 0.0
	var blink := animate_attention(mood, time, delta)
	var nap := sleep_depth
	var sleepy := lerpf(drowsy, 1.0, nap)
	gaze *= 1.0 - sleepy
	var follow := 1.0 - exp(-delta * 6.0)
	droop = lerpf(droop, 1.0 if sad else 0.0, follow)
	var previous := body.position
	body.position.x = lerpf(body.position.x, 0.38 + gaze.x * 0.055, follow)
	body.position.y = lerpf(sin(time * 2.9), sin(time * 1.65), nap) * 0.025 + leap * 0.29 - droop * 0.06
	head.position = Vector3(-0.105 * groom, 2.35 - 0.82 * nap - 0.12 * groom, 0.69 * nap)
	body.rotation.x = lerpf(body.rotation.x, 0.044 * focus - 0.04 * surprise, follow)
	animate_bell(delta, (previous.x - body.position.x) * 38.0 + (body.position.y - previous.y) * 9.0)
	head.rotation.y = lerpf(head.rotation.y, -0.22 * focus + gaze.x * 0.115 + 0.035 * sin(time * 1.8), 1.0 - exp(-delta * 9.0))
	var roll := 0.19 if thinking else 0.034 * sin(time * 2.3)
	# The face points along +Z, so positive X rotation looks down.
	var pitch := 0.23 if sad else -0.08 + focus * 0.15
	if mood == Mood.NOD:
		pitch += 0.26 * sin(age * 9)
	elif mood == Mood.STARTLED:
		roll = 0.15 * sin(age * 24) * exp(-age * 5)
		pitch -= 0.22 * exp(-age * 4)
	elif mood == Mood.THINK:
		pitch -= 0.11 + 0.04 * sin(time * 3)
	head.rotation.z = lerpf(head.rotation.z, lerpf(roll, -0.09, nap) + groom * 0.14, blend)
	pitch += drowsy * 0.32 - 0.23 * (yawn + stretch)
	head.rotation.x = lerpf(head.rotation.x, lerpf(pitch, 0.04, nap), blend)
	gasp.visible = maxf(surprise, yawn) > 0.25
	gasp.scale.y = 0.105 * maxf(0.01, maxf(surprise, yawn))
	smile.visible = not gasp.visible
	smile.scale.y = -1.0 if sad else 1.0
	for i in 2:
		var side := i * 2.0 - 1.0
		var openness := blink * (1.0 - joy) * (1.0 - maxf(sleepy, maxf(yawn, maxf(stretch, groom))))
		lids[i].rotation.z = PI if sleepy > 0.5 else 0.0
		lids[i].visible = openness < 0.25
		eyes[i].visible = not lids[i].visible
		eyes[i].position = Vector3(side * 0.445 + gaze.x * 0.049, 0.025 + gaze.y * 0.042, 0.803 - side * gaze.x * 0.015)
		eyes[i].scale.y = maxf(0.09, openness * (1.0 - 0.42 * droop + 0.32 * surprise))
		eyes[i].rotation.z = side * (-0.23 * joy + 0.26 * droop)
		var flick := sin(PI * clampf((time - twitch_time) / 0.32, 0, 1)) if i == twitch_ear else 0.0
		ears[i].rotation.z = -side * (0.32 + 0.65 * droop + 0.23 * flick - 0.14 * surprise - 0.08 * joy)
		ears[i].rotation.z -= side * 0.32 * sleepy
		var tap := side * sin(typing_phase) * typing
		var lift := paw_lift if i == 1 else 0.0
		var press := enter_press if i == 1 else 0.0
		var wash := groom if i == 0 else 0.0
		paws[i].position.x = side * (0.52 + nap * 0.28) + press * 0.27
		paws[i].rotation.x = -0.66 - 0.20 * focus - tap * 0.15 - lift - leap * 1.44 + press * 0.14
		paws[i].rotation.z = side * (0.12 + leap * 0.68)
		paws[i].rotation.x -= stretch * 1.82 + wash * (1.74 + 0.19 * sin(time * 8.0))
		paws[i].rotation.z += side * stretch * 0.66 + wash * 0.22
		keys[2 + i * 5].position.y = 0.49 - smoothstep(0.48, 0.95, -tap) * 0.038
		paw_height[i] = (body.transform * paws[i].transform * Vector3(0, -0.77, 0)).y
	for paint in key_materials:
		paint.set_shader_parameter("paw_height", paw_height)
	for paint in lit_materials:
		paint.set_shader_parameter("screen_light", focus)
	var sway := 0.09 * sin(time * 2.1) - 0.36 * droop + 0.08 * joy
	tail.rotation.z = lerpf(tail.rotation.z, lerpf(sway, 0.08 + 0.018 * sin(time), nap), follow)
	tail.rotation.y = 0.22 * sin(time * 1.75) * (1.0 - 0.88 * nap)
	for i in sparks.size():
		sparks[i].visible = joy > 0.05
		var a := i * TAU / sparks.size() + time * 0.4
		sparks[i].position = Vector3(0.3 + 1.91 * cos(a), 2.32 + 1.31 * sin(a), 0.95)
		sparks[i].scale = Vector3.ONE * (0.73 + 0.32 * sin(time * 8 + i)) * maxf(0.01, joy)
	pass
