extends Node2D

## Small bursts live in the dog's 3D space, so a far paw can kick dirt
## behind the body. Only the comic punctuation faces the viewer.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const INK := Color("632e22")
const GOLD := Color("ffda59")
const SOIL := [Color("ac6031"), Color("dd944c"), Color("824326")]
const SAND := [Color("ffdca5"), Color("f9bc77"), Color("ffe6b8")]

var dust := MultiMesh.new()
var paper := MeshInstance3D.new()
var ink := ShaderMaterial.new()
var action := Action.SIT
var age := 0.0
var strength := 0.0
var rebound := false
var mouth := Vector2.ZERO
var drift := 0.0


func _init(rig: Node3D) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12
	ball.rings = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	ball.material = material
	dust.transform_format = MultiMesh.TRANSFORM_3D
	dust.use_colors = true
	dust.mesh = ball
	dust.instance_count = 6
	dust.visible_instance_count = 0
	var burst := MultiMeshInstance3D.new()
	burst.multimesh = dust
	rig.add_child(burst)
	var page := PlaneMesh.new()
	page.size = Vector2(1.42, 1.40)
	ink.shader = preload("Paper.gdshader")
	page.material = ink
	paper.mesh = page
	paper.visible = false
	rig.add_child(paper)
	pass


func advance(motion: Motion, head: Node3D, camera: Camera3D) -> void:
	var redraw := action != motion.action
	action = motion.action
	age = motion.age
	rebound = motion.double_jump and age > Motion.REBOUND_START
	strength = smoothstep(0.15, 0.39, age)
	if action == Action.SLEEP:
		strength *= motion.frame.asleep
	elif action == Action.WAIT:
		mouth = camera.unproject_position(head.global_transform*Vector3(0, -0.31, 0.95))
		drift = clampf(5.5*camera.global_basis.x.dot(head.global_basis.z), -1.0, 1.0)
		strength *= (1.0-motion.attention)*smoothstep(-0.07, 0.3, camera.global_basis.z.dot(head.global_basis.z))
	paper.visible = action == Action.DIG and motion.work == Motion.Work.WRITE
	if paper.visible:
		dust.visible_instance_count = 0
		paper.position = Vector3(0, 0.006, 0.78 + 0.14*(1.0 - smoothstep(0.0, 0.25, age)))
		ink.set_shader_parameter("cycle", age/Motion.DIG_PERIOD)
	elif action in [Action.DIG, Action.RUN, Action.CHASE]:
		scatter()
	elif action == Action.JUMP:
		landing_dust(motion.frame.lift)
	elif dust.visible_instance_count > 0:
		dust.visible_instance_count = 0
	if redraw or action in [Action.SLEEP, Action.JUMP, Action.ROLL, Action.ALERT, Action.CHASE, Action.DELIVER, Action.WAIT]:
		queue_redraw()
	pass


## The particles share the moving rig. Subtract its lift so the dust
## from the first contact stays on the floor during the rebound.
func landing_dust(lift: float) -> void:
	var second := rebound and age >= Motion.REBOUND_TAKEOFF + Motion.REBOUND_FLIGHT
	var contact := Motion.REBOUND_TAKEOFF + Motion.REBOUND_FLIGHT if second else Motion.TAKEOFF + Motion.FLIGHT_SECONDS
	var t := (age-contact)/(0.19 if second else 0.26)
	dust.visible_instance_count = 6 if t > 0.0 and t < 1.0 else 0
	for i in dust.visible_instance_count:
		var j := i % 3
		var side := 1.0 if i < 3 else -1.0
		var u := 1.0 - (1.0-t)*(1.0-t)
		var radius := (0.105-0.023*j)*sin(PI*t)*(0.69 if second else 1.0)
		var pos := Vector3(side*(0.45+u*(0.34+0.19*j)), 0.04 + (0.34+0.21*j)*t*(1.0-t)-lift, 0.60-0.08*j)
		var basis := Basis(Vector3.BACK, side*t).scaled_local(Vector3(1.4, 0.76, 1.0)*maxf(0.001, radius))
		dust.set_instance_transform(i, Transform3D(basis, pos))
		dust.set_instance_color(i, SAND[j])
	pass


func scatter() -> void:
	var digging := action == Action.DIG
	var period := Motion.DIG_PERIOD if digging else Motion.RUN_PERIOD
	var start := 0.71 if digging else 0.82
	var colors := SOIL if digging else SAND
	var weight := strength
	if action == Action.CHASE:
		weight *= 1.0 - smoothstep(2.42, 2.88, age)
	dust.visible_instance_count = 6 if weight > 0.01 else 0
	for i in dust.visible_instance_count:
		var side := 1.0 if i < 3 else -1.0
		var j := i % 3
		var t := fposmod(age/period - start + (0.5 if i < 3 else 0.0) - 0.06*j, 1.0)
		var x := side*(0.39 + (0.39 + 0.085*j)*sin(PI*t))
		if digging:
			x = side*0.39 + t*(0.7 + 0.12*j)
		var y := 0.055 + (1.68 - 0.34*j)*t*(1.0-t)
		var z := 1.04 - (1.24 - 0.25*j)*t if digging else -0.61 - 0.73*t
		var radius := (0.088 - 0.018*j)*smoothstep(0.0, 0.16, t)*(1.0-smoothstep(0.66, 1.0, t))*weight
		var basis := Basis(Vector3.RIGHT, 9.0*t + j).scaled_local(Vector3(0.94, 0.79, 1.16)*maxf(0.001, radius))
		dust.set_instance_transform(i, Transform3D(basis, Vector3(x, y, z)))
		dust.set_instance_color(i, colors[j])
	pass


func _draw() -> void:
	var edge := get_viewport_rect().size.x
	match action:
		Action.WAIT:
			sigh(edge)
		Action.SLEEP:
			for i in 3:
				var t := fposmod(age/2.35 + i/3.0, 1.0)
				var pos := Vector2(0.44 + 0.37*t + 0.012*sin(TAU*t), 0.346 - 0.24*t)
				var size := 0.029*(0.6 + t)*smoothstep(0.0, 0.18, t)*(1.0-smoothstep(0.78, 1.0, t))
				size *= smoothstep(0.45, 0.9, age)*strength
				if size > 0.009:
					sleep_mark(pos*edge, size*edge, -0.23 + 0.36*sin(TAU*t))
		Action.ALERT:
			var a := smoothstep(0.03, 0.19, age)*(1.0-smoothstep(0.5, 0.72, age))
			if a > 0.02:
				var pos := Vector2(0.888, 0.187 + 0.04*(1.0-a))*edge
				var radius := edge*0.024*a
				var axis := Vector2(0.24, -1.0)*radius
				for color: Color in [INK, GOLD]:
					var width := radius*(1.0 if color == INK else 0.65)
					draw_line(pos, pos + axis*2.7, color, 2*width, true)
					draw_circle(pos + axis*2.7, width, color, true, -1, true)
					draw_circle(pos, width, color, true, -1, true)
					draw_circle(pos - axis*2.3, width, color, true, -1, true)
		Action.JUMP, Action.ROLL, Action.CHASE, Action.DELIVER:
			var cue := 0.26
			if rebound:
				cue = Motion.REBOUND_TAKEOFF
			elif action in [Action.ROLL, Action.DELIVER]:
				cue = 1.32
			elif action == Action.CHASE:
				cue = 2.56
			for i in (2 if rebound else 3):
				var t := clampf((age - cue - 0.07*i)/(0.36 if rebound else 0.52), 0.0, 1.0)
				var pos := Vector2(0.857, 0.234) if i == 0 else (Vector2(0.092, 0.344) if i == 1 else Vector2(0.928, 0.5))
				pos.y -= 0.122*t
				var radius := (0.062 - 0.009*i)*sin(PI*t)
				if rebound:
					pos = Vector2(1.0-pos.x, pos.y+0.09)
					radius *= 0.75
				if radius > 0.008:
					spark(pos*edge, radius*edge, t*0.42 - 0.24)
	pass


## One small, outlined breath, projected from the moving lower lip.
func sigh(edge: float) -> void:
	var t := clampf((age-1.19)/0.78, 0.0, 1.0)
	var radius := edge*0.036*strength*sin(PI*t)
	if radius < edge*0.006:
		return
	var center := mouth + edge*Vector2(drift*(0.035+0.21*t), 0.016 + 0.08*t)
	center.x = clampf(center.x, 0.09*edge, 0.91*edge)
	var trail := center.lerp(mouth, 0.55)
	for color: Color in [Color("48697b"), Color("e9f9ff")]:
		var rim := 0.18*radius if color == Color("48697b") else 0.0
		draw_circle(center + Vector2(-0.65,0.12)*radius, 0.69*radius+rim, color, true, -1, true)
		draw_circle(center + Vector2(0.67,0.11)*radius, 0.61*radius+rim, color, true, -1, true)
		draw_circle(center + Vector2(0,-0.16)*radius, radius+rim, color, true, -1, true)
		draw_circle(trail, 0.30*radius+rim, color, true, -1, true)
	pass


func sleep_mark(center: Vector2, size: float, tilt: float) -> void:
	var points := PackedVector2Array()
	for p: Vector2 in [Vector2(-0.86, -1.0), Vector2(0.86, -1.0), Vector2(-0.86, 1.0), Vector2(0.86, 1.0)]:
		points.append(center + p.rotated(tilt)*size)
	const COLORS := [Color("283856"), Color("83d6ff")]
	for i in 2:
		var radius := size*(0.39 if i == 0 else 0.21)
		for j in 3:
			draw_line(points[j], points[j+1], COLORS[i], radius*2.0, true)
		for point in points:
			draw_circle(point, radius, COLORS[i], true, -1, true)
	pass


func spark(center: Vector2, radius: float, tilt: float) -> void:
	for color: Color in [INK, GOLD]:
		var points := PackedVector2Array()
		for j in 8:
			var length := radius if j % 2 == 0 else radius*0.34
			if color == GOLD:
				length *= 0.68
			var ray := Vector2.from_angle(PI*j/4.0)*Vector2(0.76, 1.0)
			points.append(center + ray.rotated(tilt)*length)
		draw_colored_polygon(points, color)
	pass
