extends Node2D

## Canvas-space visitors can approach from outside the supersampled square.
## Capture contact points from the real rig after posing, not from sprite bounds.
const Actor := preload("ShibaActor.gd")
const Motion := Actor.Motion
const Idle := Actor.Idle
const Navigation := preload("ShibaNavigation.gd")
const Action := Motion.Action
enum Visitor { NONE, LEAF, BUTTERFLY, BALL, FIREFLIES }
const LENGTH: Array[float] = [0.0, 3.84, 4.26, 4.10, 5.35]
const INK := Color("532532")
const CREAM := Color("fff9d7")
const HONEY := Color("ffda52")
const FOOT := Color("ffba70")
const MINT := Color("60f2ce")
const PEACH := Color("ff694d")
const MAX_MARKS := 8
const KICK := 1.75
const BALL_FLOOR := 0.792
const FIRST_FLIGHT := 0.62
const CONTACT_TIME := 0.056

var rng := RandomNumberGenerator.new()
var visitor := Visitor.NONE
var previous := Visitor.NONE
var age := 0.0
var cooldown := 0.0
var automatic := true
var side := -1.0
var origin := Vector2.ZERO
var viewport := Rect2()
var area := Vector2.ZERO
var edge := 0.0
var point := Vector2.ZERO
var contact := 0.0
var opacity := 0.0
var releasing := false
var light := Vector3.ZERO
var frame := Motion.Pose.new()
var eyes := Vector2.ZERO
var neck := Vector2.ZERO
var season := 0
var night := 0.0
var warmth := 0.0
var trail := Node2D.new()
var marks: Array[Vector4] = []
var grounded := Vector4.ONE
var last_step := Vector2.INF
var ball_start := Vector2.INF
var ball_spin := 0.0
var halo: GradientTexture2D
var bounce := 0.0
var impact := 0.0


func _init() -> void:
	add_child(trail)
	z_index = 2
	trail.z_index = -2
	trail.draw.connect(draw_trail)
	pass


func climate(hour: float, month: int) -> void:
	season = posmod(month - 3, 12)/3
	night = 1.0 - smoothstep(5.5, 8.0, hour) + smoothstep(18.0, 21.5, hour)
	warmth = exp(-0.44*pow(hour-17.6, 2)) + 0.55*exp(-0.52*pow(hour-7.9, 2))
	pass


func clear() -> void:
	visitor = Visitor.NONE
	opacity = 0.0
	light = Vector3.ZERO
	marks.clear()
	grounded = Vector4.ONE
	last_step = Vector2.INF
	trail.queue_redraw()
	queue_redraw()
	pass


func play(kind: Visitor, direction: float = -1.0) -> void:
	visitor = kind
	releasing = false
	previous = visitor
	age = 0.0
	contact = 0.0
	opacity = 0.0
	side = direction
	eyes = Vector2.ZERO
	neck = Vector2.ZERO
	ball_start = Vector2.INF
	ball_spin = 0.0
	bounce = 0.0
	impact = 0.0
	cooldown = rng.randf_range(19.0, 38.0)
	pass


func choose() -> Visitor:
	const SEASONAL := [Visitor.BUTTERFLY, Visitor.FIREFLIES, Visitor.LEAF, Visitor.BALL]
	var favorite: Visitor = Visitor.FIREFLIES if night > 0.6 else SEASONAL[season]
	if favorite != previous and rng.randf() < 0.52:
		return favorite
	var next: Visitor = rng.randi_range(1, Visitor.size()-1) as Visitor
	if next == previous:
		next = (int(next) % (Visitor.size()-1) + 1) as Visitor
	return next


func advance(delta: float, rect: Rect2, bounds: Vector2, motion: Motion, navigation: Navigation, allowed: bool) -> void:
	if area != bounds or edge != rect.size.x:
		marks.clear()
		last_step = Vector2.INF
		ball_start = Vector2.INF
		trail.queue_redraw()
	area = bounds
	viewport = rect
	edge = rect.size.x
	cooldown = maxf(0.0, cooldown - delta)
	if not marks.is_empty():
		for i in range(marks.size()-1, -1, -1):
			marks[i].w -= delta
			if marks[i].w <= 0.0:
				marks.remove_at(i)
		trail.queue_redraw()
	if automatic:
		var outing := navigation.trip == Navigation.Trip.EXPLORE
		# A narrow overlay has no walking route. Bring a visitor to the
		# seated dog from whichever side has room, after it has settled.
		var seated := motion.travel < Motion.TURN_RADIUS and motion.action == Action.SIT and motion.age > 0.65
		if not allowed or motion.interacting or motion.attention > 0.25 or (not outing and motion.action != Action.SIT):
			releasing = true
		elif visitor == Visitor.NONE and cooldown <= 0.0 and (seated or (outing and navigation.phase != Navigation.Phase.INSPECT)):
			var open_side := -1.0 if rect.get_center().x >= bounds.x*0.5 else 1.0
			play(choose(), open_side if seated else navigation.direction)
			# A long first frame belongs to the preceding idle, not the new visitor.
			delta = 0.0
	if visitor == Visitor.NONE:
		return
	if releasing:
		opacity = move_toward(opacity, 0.0, 6.0*delta)
		if opacity <= 0.0:
			visitor = Visitor.NONE
		queue_redraw()
		return
	if age == 0.0:
		origin = rect.get_center()
	age += delta
	queue_redraw()
	if age >= LENGTH[visitor] or edge <= 0.0:
		visitor = Visitor.NONE
		opacity = 0.0
		light = Vector3.ZERO
		return
	var t := age
	var end := LENGTH[visitor]
	opacity = Idle.pulse(t, 0.0, 0.34, end-0.53, end)
	contact = 0.0
	var offset := Vector2.ZERO
	match visitor:
		Visitor.LEAF:
			var fall := smoothstep(0.0, 2.04, t)
			contact = Idle.pulse(t, 1.36, 2.01, 2.61, 3.16)
			var gust := smoothstep(2.62, end, t)
			offset = Vector2(0.47*(1.0-fall) + 0.16*sin(4.8*t) + 0.46*gust, -0.48 + 0.28*fall - 0.28*gust)
		Visitor.BUTTERFLY:
			contact = Idle.pulse(t, 1.51, 2.23, 2.91, 3.38)
			offset = Vector2(0.46 + 0.16*cos(3.7*t) + 0.21*smoothstep(3.1, 4.22, t), -0.16 - 0.17*sin(4.1*t) - 0.21*smoothstep(3.11, 3.96, t))
		Visitor.BALL:
			var roll := smoothstep(0.0, 1.52, t)
			offset = Vector2(0.75 - 0.417*roll, BALL_FLOOR-0.5)
			contact = Idle.pulse(t, 1.28, 1.62, KICK, 1.96)
		Visitor.FIREFLIES:
			offset = Vector2(0.30 + 0.19*cos(2.46*t), -0.135 + 0.15*sin(2.2*t))
	offset.x *= side
	point = rect.get_center() + offset*edge
	if t < 1.45:
		point += (origin-rect.get_center())*(1.0-smoothstep(0.0, 1.45, t))
	point = bound_point(point, margin_pixels())
	if visitor == Visitor.BALL:
		advance_ball(t)
	var aim := ((point-rect.get_center())/edge*2.65).limit_length()
	eyes = eyes.lerp(aim, 1.0-exp(-30.0*delta))
	neck = neck.lerp(eyes, 1.0-exp(-6.6*delta))
	pass


## After the nose releases it, the ball moves in canvas space, independent
## of the dog's next stride. Each shorter flight has the same gravity.
func advance_ball(t: float) -> void:
	var radius := maxf(6.0, edge*0.055)
	if t < KICK:
		ball_spin = (point.x-origin.x)/radius
		return
	if not ball_start.is_finite():
		ball_start = point
	var age_after := t-KICK
	var run := clampf(age_after/1.86, 0.0, 1.0)
	var target := bound_point(ball_start + Vector2.RIGHT*side*edge*0.61, margin_pixels())
	point = ball_start.lerp(target, run*(2.0-run))
	ball_spin = (point.x-origin.x)/radius
	var local := age_after
	var duration := FIRST_FLIGHT
	bounce = 0.0
	impact = 1.0-smoothstep(0.0, CONTACT_TIME, local)
	for i in 4:
		# The incoming speed determines compression on both sides of
		# contact, even on the very last rebound when the ball settles.
		var squash := 1.0-smoothstep(0.0, CONTACT_TIME, absf(local-duration))
		impact = maxf(impact, duration/FIRST_FLIGHT*squash)
		if local <= duration:
			bounce = 2.12*local*(duration-local)
			break
		local -= duration
		duration *= 0.64
	var ground := viewport.position.y+edge*BALL_FLOOR
	point.y = lerpf(ball_start.y, ground, smoothstep(0.0,FIRST_FLIGHT,age_after)) - bounce*edge
	point = bound_point(point, margin_pixels())
	pass


func margin_pixels() -> float:
	return 1.55*maxf(6.0, edge*0.055) + 2.0


func bound_point(pos: Vector2, radius: float) -> Vector2:
	var margin := Vector2.ONE*radius
	return pos.clamp(margin, (area-margin).max(margin))


func compose(base: Motion.Pose) -> Motion.Pose:
	if visitor == Visitor.NONE or opacity <= 0.0:
		return base
	frame.mix_from(base, base, 1.0)
	var look := clampf(neck.x*0.89 - base.yaw - Motion.VIEW_YAW - 0.23, -0.92, 0.84)
	frame.glance = base.glance.lerp(eyes*Vector2(0.081, -0.058), opacity)
	frame.look = base.look.lerp(Vector3(0.33*neck.y, look, 0.152*neck.x), 0.87*opacity)
	frame.emote(Motion.Emotion.CURIOUS, 0.91*opacity)
	frame.ear_bias += 0.16*side*opacity
	frame.wag += 0.48*opacity
	# An input or a new task can interrupt even the deepest part of a bow.
	var touch := contact*opacity
	match visitor:
		Visitor.LEAF:
			var toss := opacity*Idle.pulse(age, 2.33, 2.57, 2.87, 3.24)
			frame.look.z += 0.32*sin((age-2.32)*19.1)*toss
			frame.shut = maxf(frame.shut, toss)
		Visitor.BUTTERFLY:
			frame.look.x -= 0.19*touch
			frame.ears += 0.31*touch
			frame.shut = maxf(frame.shut, opacity*Idle.blink_curve(age-2.59))
			frame.sniff = lerpf(base.sniff, 0.5 + 0.5*sin(17.0*age), touch)
			frame.ear_bias += 0.26*side*opacity*Idle.flick(age-2.02)
			frame.look.z -= 0.145*side*touch
			frame.face.blush += 0.54*touch
		Visitor.BALL:
			var push := opacity*Idle.pulse(age, 1.51, KICK, 1.82, 2.08)
			var follow := opacity*Idle.pulse(age, 1.72, 1.99, 2.06, 2.44)
			frame.head += Vector3(0.0, -0.48, 0.075)*touch
			frame.head += Vector3(0.0, 0.086*follow, 0.094*push)
			frame.look.x += 0.38*touch - 0.21*follow
			frame.tilt.x += 0.14*touch
			frame.ears += 0.22*touch
			frame.sniff = maxf(base.sniff, push)
			frame.compression += 0.48*touch - 0.22*follow
			frame.wag += 0.85*follow
			frame.emote(Motion.Emotion.EXCITED, 0.73*follow)
	return frame


func project(world: Vector3, camera: Camera3D) -> Vector2:
	return viewport.position + edge*camera.unproject_position(world)/Vector2(camera.get_viewport().size)


func present(actor: Actor, camera: Camera3D, motion: Motion, track: bool) -> void:
	if track and motion.action in [Action.WALK, Action.RUN]:
		for i in Motion.PAWS:
			var floor_y := actor.contacts[i].y
			if floor_y > 0.052:
				grounded[i] = 0.0
			elif grounded[i] < 0.5 and floor_y < 0.009:
				grounded[i] = 1.0
				var pad := project(actor.global_transform*actor.contacts[i], camera)
				if pad.distance_to(last_step) > edge*0.087:
					last_step = pad
					if marks.size() == MAX_MARKS:
						marks.pop_front()
					var direction := -1.0 if sin(actor.rig.global_rotation.y) < 0.0 else 1.0
					marks.append(Vector4(pad.x, pad.y, direction, 1.48))
					trail.queue_redraw()
	else:
		grounded = Vector4.ONE
	light = Vector3.ZERO
	if visitor == Visitor.NONE:
		return
	if contact > 0.0 and not releasing:
		var anchor := project(actor.nose.global_position, camera)
		match visitor:
			Visitor.LEAF:
				anchor = project(actor.head.global_transform*Vector3(0.0, 0.80, 0.23), camera)
			Visitor.BUTTERFLY:
				anchor += Vector2(0.078*side, -0.056)*edge
			Visitor.BALL:
				if age >= KICK:
					return
				anchor += Vector2(0.081*side*edge, 0.0)
				anchor.y = minf(viewport.position.y + BALL_FLOOR*edge, anchor.y+edge*0.055)
		point = point.lerp(bound_point(anchor, margin_pixels()), contact)
		if visitor == Visitor.BALL:
			ball_start = point
			ball_spin = (point.x-origin.x)/maxf(6.0,edge*0.055)
	if visitor == Visitor.FIREFLIES:
		var pos := (point-viewport.position)/edge
		light = Vector3(pos.x, pos.y, opacity*(0.83+0.17*sin(age*6.0)))
	pass


func draw_trail() -> void:
	for mark in marks:
		var tint := Color(Color("d7efff") if season == 3 else FOOT, 0.45*smoothstep(0.0, 0.98, mark.w))
		var radius := maxf(edge*0.015, 2.0)
		trail.draw_set_transform(Vector2(mark.x, mark.y), 0.0, Vector2(mark.z, 0.66))
		trail.draw_circle(Vector2(-0.37, 0)*radius, 0.71*radius, tint, true, -1, true)
		for i in 3:
			trail.draw_circle(Vector2(0.83-0.26*abs(i-1), 0.76*(i-1))*radius, 0.31*radius, tint, true, -1, true)
	pass


## Let just a handful of petals or flakes drift in front of a visitor.
## Keep them in world space, clear of the eyes and the progress bubble.
func weather() -> void:
	var snow := season == 3
	if edge < 128.0 or not ((snow and visitor == Visitor.BALL) or (season == 0 and visitor == Visitor.BUTTERFLY)):
		return
	for i in 6:
		var u := fposmod(age*0.29+i*0.21,1.0)
		var drift := 0.096*sin(3.1*age+i*2.73)
		var at := origin + Vector2(side*(0.33 + 0.12*i + drift), -0.44+0.78*u)*edge
		if not Rect2(Vector2.ZERO,area).grow(-edge*0.052).has_point(at):
			continue
		var alpha := opacity*sin(PI*u)*smoothstep(0.32,0.46,absf(at.x-viewport.get_center().x)/edge)
		var radius := maxf(1.8,edge*(0.008+0.002*(i%3)))
		if snow:
			draw_circle(at,radius,Color("e4faff",alpha*0.88),true,-1,true)
			draw_circle(at,radius*1.6,Color("b1d9ff",alpha*0.21),true,-1,true)
		else:
			draw_set_transform(at,age*2.8+i,Vector2(0.69,1.45))
			draw_circle(Vector2.ZERO,radius,Color("ffb7c9",alpha),true,-1,true)
			draw_set_transform(Vector2.ZERO)
	pass


func _draw() -> void:
	if opacity < 0.01:
		return
	weather()
	var radius := maxf(6.0, 0.055*edge)
	var t := age
	match visitor:
		Visitor.LEAF:
			var angle := lerpf(-0.91+0.77*sin(5.1*t), -0.22, contact)
			draw_set_transform(point, angle)
			var p := PackedVector2Array()
			for i in 25:
				var u := TAU*i/24.0
				p.append(Vector2(0.11 + 1.05*cos(u), 0.53*sin(u)*absf(sin(u))-0.10*cos(u))*radius)
			draw_colored_polygon(p, Color(PEACH, opacity))
			draw_colored_polygon(p.slice(12), Color(HONEY, opacity))
			draw_polyline(p, Color(CREAM, opacity), maxf(1.0,0.093*radius), true)
			draw_line(Vector2(-1.32,0.14)*radius, Vector2(0.72,-0.06)*radius, Color(INK, opacity), maxf(1.0,0.075*radius), true)
			for i in 2:
				var at := Vector2(-0.39+0.41*i,0.04-0.04*i)*radius
				draw_line(at, at + Vector2(0.27,0.24)*radius, Color(INK,opacity*0.74), maxf(1.0,0.04*radius), true)
		Visitor.BUTTERFLY:
			draw_butterfly(radius)
		Visitor.BALL:
			draw_ball(radius)
		Visitor.FIREFLIES:
			draw_fireflies(radius)
	pass


## Fold each pair of wings about the body. The near and far wings
## foreshorten differently as the butterfly banks, then settle at the nose.
func draw_butterfly(radius: float) -> void:
	var tilt := 0.28*sin(age*4.8) - 0.23*side*contact
	var beat := 0.5 + 0.5*cos(21.0*age - 3.2*contact)
	var flap := lerpf(0.21+0.94*beat, 0.35+0.22*beat, contact)
	var bank := 0.18*sin(3.74*age)
	var rim := Color(CREAM, opacity)
	var outline := Color(INK, opacity)
	for axis: float in [-1.0,1.0]:
		var angle := flap + bank*axis
		var span := maxf(0.20,cos(angle))
		var at := point+Vector2.UP*radius*0.13*sin(angle)
		var scale_wing := Vector2(axis*span,1.0)*radius
		draw_set_transform(at,tilt)
		var wing := PackedVector2Array([
			Vector2(0,-0.24), Vector2(0.34,-0.68), Vector2(0.83,-1.02),
			Vector2(1.08,-1.05), Vector2(1.18,-0.84), Vector2(1.12,-0.36),
			Vector2(0.87,-0.05), Vector2(0.61,0.09), Vector2(0.82,0.32),
			Vector2(0.81,0.61), Vector2(0.61,0.79), Vector2(0.36,0.75), Vector2(0,0.32)
		])
		var blue := Color("4a8eda",opacity)
		var jade := Color("58dfc9",opacity)
		var colors := PackedColorArray()
		for i in wing.size():
			colors.append(blue.lerp(jade, smoothstep(-0.43,1.0,-wing[i].y)))
			wing[i] *= scale_wing
		draw_polygon(wing,colors)
		wing.append(wing[0])
		draw_polyline(wing,rim,maxf(1.8,0.18*radius),true)
		draw_polyline(wing,outline,maxf(0.92,0.088*radius),true)
		draw_line(Vector2(0,0.21)*scale_wing,Vector2(0.61,0.09)*scale_wing,outline,0.077*radius,true)
		if span > 0.42 and radius >= 9.0:
			draw_circle(Vector2(0.82,-0.62)*scale_wing,0.147*span*radius,rim,true,-1,true)
			draw_circle(Vector2(0.88,-0.30)*scale_wing,0.066*span*radius,rim,true,-1,true)
			draw_circle(Vector2(0.51,0.43)*scale_wing,0.126*span*radius,Color(MINT,opacity),true,-1,true)
	draw_set_transform(point,tilt)
	for axis: float in [-1.0,1.0]:
		var tip := Vector2(0.27*axis,-0.87)*radius
		draw_line(Vector2(0,-0.39)*radius,tip,outline,maxf(0.84,0.066*radius),true)
		draw_circle(tip,0.081*radius,outline,true,-1,true)
	draw_line(Vector2(0,-0.38)*radius,Vector2(0,0.57)*radius,outline,0.176*radius,true)
	draw_circle(Vector2(0,-0.39)*radius,0.143*radius,outline,true,-1,true)
	draw_circle(Vector2(-0.047,-0.43)*radius,0.053*radius,rim,true,-1,true)
	pass


func draw_ball(radius: float) -> void:
	paint_ball(self, point, viewport.position.y + edge*0.864, radius, ball_spin, bounce, impact, opacity)
	pass


static func paint_ball(canvas: CanvasItem, center_point: Vector2, floor_y: float, radius: float, spin: float, height: float, squash_hit: float, alpha: float) -> void:
	var height_ratio := clampf(height/0.205,0.0,1.0)
	var ground := Vector2(center_point.x,floor_y)
	canvas.draw_set_transform(ground,0.0,Vector2(1.24+0.24*height_ratio,0.233))
	canvas.draw_circle(Vector2.ZERO,radius,Color(INK, (0.34-0.23*height_ratio)*alpha),true,-1,true)
	# Compress against the floor, keeping the lowest point fixed.
	var squash := 0.14*squash_hit
	var center := center_point+Vector2.DOWN*1.22*radius*squash
	canvas.draw_set_transform(center,0.0,Vector2(1.0+squash*0.7,1.0-squash))
	canvas.draw_circle(Vector2.ZERO,1.22*radius,Color(CREAM,alpha),true,-1,true)
	canvas.draw_circle(Vector2.ZERO,1.12*radius,Color(INK,alpha),true,-1,true)
	canvas.draw_circle(Vector2.ZERO,radius,Color("d33738",alpha),true,-1,true)
	canvas.draw_circle(Vector2(-0.06,-0.12)*radius,radius*0.87,Color(PEACH,alpha),true,-1,true)
	for i in 2:
		var angle := spin+i*PI
		canvas.draw_arc(Vector2.from_angle(angle)*radius*1.20,radius*0.87,angle+PI-0.866,angle+PI+0.866,24,Color(HONEY,alpha),0.185*radius,true)
	canvas.draw_circle(Vector2(-0.38,-0.47)*radius, 0.188*radius, Color(CREAM,alpha),true,-1,true)
	canvas.draw_circle(Vector2(-0.06,-0.68)*radius, 0.061*radius, Color(CREAM,alpha),true,-1,true)
	pass


func draw_fireflies(radius: float) -> void:
	if halo == null:
		halo = GradientTexture2D.new()
		halo.width = 80
		halo.height = 80
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(0.5,0.5)
		halo.fill_to = Vector2(1.0,0.5)
		halo.gradient = Gradient.new()
		halo.gradient.offsets = PackedFloat32Array([0.0,0.16,0.49,1.0])
		halo.gradient.colors = PackedColorArray([CREAM,Color(HONEY,0.47),Color(HONEY,0.12),Color(HONEY,0.0)])
	for i in 3:
		var drift := Vector2(cos(1.8*age + 2*i), sin(2.05*age + i))*edge*0.12*i
		var pos := bound_point(point+drift,margin_pixels())
		var pulse := 0.81+0.19*cos(6.1*age+2.16*i)
		var size := radius*(1.38-0.18*i)*pulse
		var half := Vector2.ONE*size
		draw_texture_rect(halo, Rect2(pos-half,2.0*half), false, Color(Color.WHITE,opacity))
		draw_circle(pos,size*0.142,Color(CREAM,opacity),true,-1,true)
		if radius > 8.0:
			var wing := Vector2(0.159,-0.079+0.052*sin(24*age+1.47*i))
			for axis: float in [-1,1]:
				draw_circle(pos+wing*Vector2(axis,1.0)*size,size*0.075,Color(CREAM,opacity*0.72),true,-1,true)
	pass
