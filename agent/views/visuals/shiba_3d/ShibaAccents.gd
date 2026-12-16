extends Node2D

## Small bursts live in the dog's 3D space, so a far paw can kick dirt
## behind the body. Only the comic punctuation faces the viewer.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Companion := preload("ShibaCompanion.gd")
const Hunt := preload("ShibaHunt.gd")
const Actor := Companion.Actor
const Reply := Companion.Reply
const INK := Color("632e22")
const GOLD := Color("ffda59")
const SOIL := [Color("ac6031"), Color("dd944c"), Color("824326")]
const SAND := [Color("ffdca5"), Color("f9bc77"), Color("ffe6b8")]
## Round the tips but retain a sharp inner corner between the rays.
const SPARK_RAY := [
	Vector2(0.886, -0.07), Vector2(0.945, -0.047), Vector2(0.961, 0.0),
	Vector2(0.945, 0.047), Vector2(0.886, 0.07), Vector2(0.24, 0.24),
]

var dust := MultiMesh.new()
var paper := MeshInstance3D.new()
var reading := MeshInstance3D.new()
var ink := ShaderMaterial.new()
var print_ink := ShaderMaterial.new()
var action := Action.SIT
var age := 0.0
var strength := 0.0
var rebound := false
var mouth := Vector2.ZERO
var drift := 0.0
var reply := Reply.NONE
var reply_age := 0.0
var contact := Vector2.ZERO
var paw_side := 1.0
var puzzled := 0.0


func _init(rig: Node3D) -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 12
	ball.rings = 6
	var ball_material := StandardMaterial3D.new()
	ball_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball_material.vertex_color_use_as_albedo = true
	ball.material = ball_material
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
	var note := PlaneMesh.new()
	note.size = Vector2(1.01, 0.72)
	note.subdivide_width = 12
	note.subdivide_depth = 6
	print_ink.shader = ink.shader
	print_ink.set_shader_parameter("reading", true)
	note.material = print_ink
	reading.mesh = note
	reading.visible = false
	rig.add_child(reading)
	pass


## These meshes belong to the actor's rig, outside the 2D accent layer.
func clear_props() -> void:
	paper.visible = false
	reading.visible = false
	dust.visible_instance_count = 0
	pass


func advance(motion: Motion, actor: Actor, camera: Camera3D, companion: Companion, hunt: Hunt) -> void:
	var head := actor.head
	var redraw := action != motion.action or puzzled != 0.0 or hunt.phase == Hunt.Phase.LOST
	puzzled = hunt.side*Actor.Idle.pulse(hunt.age, 0.04, 0.22, 0.58, 0.93) if hunt.phase == Hunt.Phase.LOST else 0.0
	var previous := reply
	reply = companion.reply if companion.release >= 1.0 else Reply.NONE
	if reply in [Reply.NUZZLE, Reply.FIVE, Reply.OFFER, Reply.BOOP]:
		redraw = redraw or reply_age < 1.05 or reply == Reply.OFFER
		reply_age = companion.age
		if reply == Reply.OFFER:
			paw_side = companion.side
			contact = Companion.project(actor.paws[companion.paw], camera)
		elif reply in [Reply.FIVE, Reply.BOOP]:
			contact = companion.contact
		elif previous != reply:
			var face := Companion.project(head, camera)
			contact = Vector2(clampf(face.x + 0.36, 0.814, 0.866), clampf(face.y - 0.16, 0.25, 0.346))
	redraw = redraw or previous != reply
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
	reading.visible = motion.work in [Motion.Work.READ, Motion.Work.PHOTO] and action in [Action.WALK, Action.STAND]
	if reading.visible:
		show_page(motion)
	if paper.visible:
		dust.visible_instance_count = 0
		paper.position = Vector3(0, 0.006, 0.78 + 0.14*(1.0 - smoothstep(0.0, 0.25, age)))
		ink.set_shader_parameter("cycle", age/Motion.DIG_PERIOD)
	elif action in [Action.DIG, Action.RUN, Action.CHASE]:
		scatter(motion)
	elif action == Action.JUMP:
		var second := rebound and age >= Motion.REBOUND_TAKEOFF + Motion.REBOUND_FLIGHT
		var landing_time := Motion.REBOUND_TAKEOFF + Motion.REBOUND_FLIGHT if second else Motion.TAKEOFF + Motion.FLIGHT_SECONDS
		landing_dust(motion.frame.lift, age-landing_time, second)
	elif hunt.phase == Hunt.Phase.POUNCE and hunt.age >= Hunt.LAND:
		landing_dust(0.0, hunt.age-Hunt.LAND)
	elif dust.visible_instance_count > 0:
		dust.visible_instance_count = 0
	if redraw or action in [Action.SLEEP, Action.JUMP, Action.ROLL, Action.ALERT, Action.CHASE, Action.DELIVER, Action.WAIT]:
		queue_redraw()
	pass


## One bent sheet for both the notebook and the photo. Its travel follows
## the same uninterrupted clock as the eyes across a stop or a turn.
func show_page(motion: Motion) -> void:
	var t := motion.page_time
	var reveal := smoothstep(0.0, 0.28, t)
	var study := 1.0 - motion.frame.stride
	var yaw := wrapf(motion.frame.yaw + Motion.VIEW_YAW, -PI, PI)
	var photo := motion.work == Motion.Work.PHOTO
	var turn := 0.105*sin(2.7*t) if photo else 0.035*sin(4.1*t)
	reading.rotation = Vector3(0.93 - 0.28*study, -0.68*yaw, turn - 0.18*(1.0-reveal))
	reading.scale = Vector3.ONE*maxf(0.01, 0.89*reveal + 0.04*sin(PI*reveal))
	# The near edge settles on the floor while the dog leans in.
	var bottom := 0.36*absf(reading.basis.z.y) + 0.505*absf(reading.basis.x.y)
	var carry := (0.088 + 0.022*sin(5.0*t))*(1.0-study)
	reading.position = Vector3(0.0, bottom+0.034+carry, 1.25)
	print_ink.set_shader_parameter("photo", photo)
	print_ink.set_shader_parameter("cycle", t/0.93)
	pass


## The particles share the moving rig. Subtract its lift so the dust
## from the first contact stays on the floor during the rebound.
func landing_dust(lift: float, since_landing: float, second: bool = false) -> void:
	var t := since_landing/(0.19 if second else 0.26)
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


func scatter(motion: Motion) -> void:
	var digging := action == Action.DIG
	var period := Motion.DIG_PERIOD if digging else motion.run_period()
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
	if not is_zero_approx(puzzled):
		question(edge)
	if reply == Reply.NUZZLE:
		heart(edge)
	elif reply == Reply.OFFER:
		invite(edge)
	elif reply == Reply.BOOP:
		var t := clampf(reply_age/0.32, 0.0, 1.0)
		var size := edge*0.028*sin(PI*t)
		if size > 1.0:
			for side in [-1, 1]:
				spark((contact + Vector2(side*0.098, 0.038)*sqrt(t))*edge, size, 0.57*t)
	elif reply == Reply.FIVE:
		high_five(edge)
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


## A curved question mark on the side where the pointer disappeared.
func question(edge: float) -> void:
	var radius := 0.042*edge*absf(puzzled)
	if radius < 1.0:
		return
	var center := edge*Vector2(0.5+0.4*signf(puzzled), 0.204-0.054*absf(puzzled))
	var hook := PackedVector2Array()
	for i in 16:
		var angle := lerpf(-2.95, 1.22, i/15.0)
		hook.append(center+radius*Vector2.from_angle(angle))
	hook.append(center+radius*Vector2(0.08, 1.45))
	for color: Color in [INK, GOLD]:
		var width := radius*(0.49 if color == INK else 0.30)
		draw_polyline(hook, color, width*2, true)
		draw_circle(hook[0], width, color, true, -1, true)
		draw_circle(hook[-1], width, color, true, -1, true)
		draw_circle(center+radius*Vector2(0.08, 2.66), width*1.14, color, true, -1, true)
	pass


## One little heart drifts up beside the ear, leaving the face and the
## progress sticker clear. Keep the same white border as the 3D silhouette.
func heart(edge: float) -> void:
	paint_heart(self, contact*edge, edge, clampf((reply_age-0.09)/0.91, 0.0, 1.0))
	pass


static func paint_heart(canvas: CanvasItem, origin: Vector2, edge: float, t: float) -> void:
	var size := 0.055*smoothstep(0.0, 0.2, t)*(1.0-smoothstep(0.71, 1.0, t))
	if size < 0.009:
		return
	var center := origin + Vector2(0.018*sin(PI*t), -0.14*t)*edge
	var radius := edge*size*(1.0+0.19*sin(TAU*t*1.9))
	canvas.draw_set_transform(center, 0.21-0.31*t, Vector2.ONE*radius)
	var points := PackedVector2Array()
	for i in 48:
		var a := TAU*i/48.0
		var x := sin(a)
		points.append(Vector2(x*x*x, 0.0625*(-13*cos(a)+5*cos(2*a)+2*cos(3*a)+cos(4*a))-0.12))
	canvas.draw_colored_polygon(points, INK)
	canvas.draw_set_transform(center, 0.21-0.31*t, Vector2.ONE*radius*0.86)
	canvas.draw_colored_polygon(points, Color("ff6572"))
	canvas.draw_circle(Vector2(-0.52,-0.51), 0.16, Color("fff4dd"))
	canvas.draw_set_transform(Vector2.ZERO)
	pass


## A short fan of marks follows the actual pad while a high five is
## possible. Leave the pad itself clear for the second contact.
func invite(edge: float) -> void:
	var pulse := Companion.Idle.pulse(reply_age, 0.32, 0.49, 1.22, 1.51)
	if pulse <= 0.01:
		return
	var beat := 0.5 + 0.5*cos(10.0*(reply_age-0.51))
	for i in 3:
		var ray := Vector2.from_angle(-0.83 + i*0.54)*Vector2(paw_side, 1.0)
		var a := contact + ray*(0.094+0.009*beat)
		var b := a + ray*pulse*(0.028+0.017*beat)*(1.2 if i == 1 else 0.83)
		if not Rect2(0.032,0.032,0.936,0.936).has_point(b):
			continue
		for color: Color in [INK, GOLD]:
			var radius := edge*pulse*(0.010 if color == INK else 0.006)
			draw_line(a*edge, b*edge, color, 2.0*radius, true)
			draw_circle(a*edge, radius, color, true, -1, true)
			draw_circle(b*edge, radius, color, true, -1, true)
	pass


func high_five(edge: float) -> void:
	for i in 5:
		var t := clampf((reply_age-i*0.024)/0.44, 0.0, 1.0)
		var radius := (0.035 if i%2 == 0 else 0.023)*sin(PI*t)
		if radius < 0.008:
			continue
		var ray := Vector2.from_angle(TAU*i/5.0-1.34)
		var pos := contact + (0.04+0.097*sqrt(t))*ray
		pos = pos.clamp(Vector2.ONE*0.062, Vector2.ONE*0.938)
		spark(pos*edge, radius*edge, 0.68*t - 0.36)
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
		var size := Vector2(0.76, 1.0)*radius*(1.0 if color == INK else 0.65)
		for j in 4:
			for point: Vector2 in SPARK_RAY:
				var ray := point.rotated(PI*j/2.0)
				points.append(center + (ray*size).rotated(tilt))
		draw_colored_polygon(points, color)
	pass
