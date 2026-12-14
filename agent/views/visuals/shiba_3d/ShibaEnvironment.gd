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
	side = direction
	eyes = Vector2.ZERO
	neck = Vector2.ZERO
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
			var push := smoothstep(1.74, 3.41, t)
			var bounce := maxf(0.0, t-1.75)
			var arc := absf(sin(7.9*bounce))*exp(-1.55*bounce)
			offset = Vector2(0.75 - 0.417*roll + 0.44*push, 0.292 - 0.24*arc)
			contact = Idle.pulse(t, 1.28, 1.62, 1.77, 2.19)
		Visitor.FIREFLIES:
			offset = Vector2(0.30 + 0.19*cos(2.46*t), -0.135 + 0.15*sin(2.2*t))
	offset.x *= side
	point = rect.get_center() + offset*edge
	if t < 1.45:
		point += (origin-rect.get_center())*(1.0-smoothstep(0.0, 1.45, t))
	point = bound_point(point, margin_pixels())
	var aim := ((point-rect.get_center())/edge*2.65).limit_length()
	eyes = eyes.lerp(aim, 1.0-exp(-30.0*delta))
	neck = neck.lerp(eyes, 1.0-exp(-6.6*delta))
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
	match visitor:
		Visitor.LEAF:
			var toss := Idle.pulse(age, 2.33, 2.57, 2.87, 3.24)
			frame.look.z += 0.32*sin((age-2.32)*19.1)*toss
			frame.shut = maxf(frame.shut, toss)
		Visitor.BUTTERFLY:
			frame.look.x -= 0.19*contact
			frame.ears += 0.31*contact
			frame.shut = maxf(frame.shut, Idle.blink_curve(age-2.59))
		Visitor.BALL:
			frame.head += Vector3(0.0, -0.48, 0.075)*contact
			frame.look.x += 0.38*contact
			frame.tilt.x += 0.14*contact
			frame.ears += 0.22*contact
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
				anchor += Vector2(0.056*side, -0.044)*edge
			Visitor.BALL:
				anchor += Vector2(0.07*side*edge, 0.0)
				anchor.y = minf(viewport.position.y + 0.795*edge, anchor.y+edge*0.055)
		point = point.lerp(bound_point(anchor, margin_pixels()), contact)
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
			draw_set_transform(point, 0.22*sin(t*4.8))
			var span := 0.67 + 0.33*cos(t*22.0)
			for axis in [-1, 1]:
				for i in 2:
					var center := Vector2(axis*span*(0.59-0.13*i), -0.31 + i*0.71)
					draw_circle(center*radius, radius*(0.66-0.18*i), Color(CREAM,opacity), true,-1,true)
					draw_circle(center*radius, radius*(0.58-0.18*i), Color(INK,opacity), true,-1,true)
					draw_circle(center*radius, radius*(0.5-0.18*i), Color(MINT if i == 0 else Color("63b8fb"), opacity), true,-1,true)
					draw_circle((center+Vector2(0.10*axis,-0.10))*radius, 0.154*radius, Color(CREAM,opacity), true,-1,true)
				draw_line(Vector2.ZERO, Vector2(0.29*axis, -0.78)*radius, Color(INK,opacity), maxf(1.0,0.072*radius), true)
			draw_line(Vector2(0, -0.49)*radius, Vector2(0, 0.56)*radius, Color(INK,opacity), 0.18*radius, true)
		Visitor.BALL:
			draw_set_transform(Vector2(point.x, viewport.position.y + edge*0.864), 0.0, Vector2(1.2, 0.23))
			draw_circle(Vector2.ZERO, radius, Color(INK, 0.33*opacity), true,-1,true)
			draw_set_transform(point, side*(8.0*maxf(0.0,t-1.72)-minf(t,1.72)*4.1))
			draw_circle(Vector2.ZERO, 1.22*radius, Color(CREAM,opacity),true,-1,true)
			draw_circle(Vector2.ZERO, 1.12*radius, Color(INK,opacity),true,-1,true)
			draw_circle(Vector2.ZERO, 0.99*radius, Color(PEACH,opacity),true,-1,true)
			draw_arc(Vector2(-0.89,0)*radius, 1.12*radius, -0.93, 0.93, 24, Color(HONEY,opacity), 0.31*radius, true)
			draw_set_transform(point)
			draw_circle(Vector2(-0.40,-0.40)*radius, 0.197*radius, Color(CREAM,opacity), true,-1,true)
		Visitor.FIREFLIES:
			for i in 3:
				var drift := Vector2(cos(1.8*t + 2*i), sin(2.05*t + i))*edge*0.12*i
				var pos := bound_point(point + drift, margin_pixels())
				var size := radius*(0.68-0.125*i)*(0.9+0.1*cos(9.0*t+i))
				for j in 6:
					draw_circle(pos, size*(1.9-0.27*j), Color(HONEY, (0.037+0.021*j)*opacity), true,-1,true)
				draw_circle(pos, size*0.34, Color(CREAM,opacity),true,-1,true)
	pass
