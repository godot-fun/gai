extends Node2D

## One live prop at a time. The Director owns the session identity and can
## interrupt the prop on a new tool, error, detach or terminal action.
const Director := preload("ShibaDirector.gd")
const Motion := Director.Motion
const Action := Director.Action
const Work := Director.Work
const Actor := preload("ShibaActor.gd")
const World := preload("ShibaEnvironment.gd")
const Idle := Actor.Idle
enum Cue { NONE, SCENT, FOUND, STAMP, SPEED }

var cue := Cue.NONE
var strength := 0.0
var age := 0.0
var edge := 0.0
var anchor := Vector2.ZERO
var side := -1.0
var origin := Vector2.ZERO
var bounds := Vector2.ZERO
var frame := Motion.Pose.new()


func compose(base: Motion.Pose, d: Director) -> Motion.Pose:
	var motion := d.motion
	var t := motion.age
	if d.focus == null and motion.action not in [Action.NOD, Action.ALERT, Action.WAIT]:
		return base
	frame.mix_from(base, base, 1.0)
	var w := 1.0 - maxf(motion.attention, motion.eye_attention)
	if motion.action == Action.ALERT and d.attempts.get(d.response_session, 0) > 1:
		var puzzle := smoothstep(0.13, 0.36, t)*w
		frame.look.z -= 0.59*puzzle
		frame.ear_bias -= 0.67*puzzle
		frame.face.eye_open.x *= 1.0-0.72*puzzle
	elif motion.action == Action.WAIT:
		frame.glance += Vector2(0.067,-0.062)*Idle.pulse(t, 0.0, 0.17, 0.51, 0.78)*w
		frame.look.x += 0.19*Idle.pulse(t, 0.04, 0.25, 0.52, 0.89)*w
	elif motion.action == Action.NOD:
		if d.last_work in [Work.SEARCH, Work.WEB]:
			frame.emote(Motion.Emotion.EXCITED, 0.82*Idle.pulse(t,0.00,0.17,0.32,0.58)*w)
		elif d.last_work == Work.WRITE and motion.standing_reply:
			var tap := Idle.pulse(t,0.0,0.14,0.17,0.29)*w
			frame.paws[1].y += 0.18*tap
			frame.paws[1].z += 0.19*tap
	elif d.focus != null:
		w *= smoothstep(0.0, 0.32, t)
		if d.focus.retry:
			frame.ear_bias += 0.18*w
			frame.face.brow_slope += Vector2.ONE*0.26*w
			frame.face.smile -= 0.22*w
		if motion.action == Action.STAND:
			var inspect := Idle.pulse(t, 0.18, 0.50, d.navigation.duration-0.32, d.navigation.duration)*w
			if d.focus.work == Work.READ:
				var scan := sin(t*6.75)
				frame.head.y -= 0.22*inspect
				frame.look.x += 0.44*inspect
				frame.glance = frame.glance.lerp(Vector2(0.069*scan, -0.05), inspect)
				frame.paws[1] += Vector3(0,0.18,0.39)*inspect
			elif d.focus.work == Work.COMMAND:
				frame.pant = inspect
				frame.head.y += 0.029*sin(13.0*t)*inspect
				frame.tail_drop += 0.19*inspect
			elif d.focus.work in [Work.SEARCH,Work.WEB]:
				var dig := sin(9.0*t)
				frame.head.y -= 0.32*inspect
				frame.look.x += 0.48*inspect
				frame.paws[1] += Vector3(0,0.14*(1.0+dig),0.25+0.22*cos(9.0*t))*inspect
	return frame


func present(d: Director, actor: Actor, camera: Camera3D, world: World) -> void:
	var previous := cue
	cue = Cue.NONE
	var motion := d.motion
	age = motion.age
	edge = world.edge
	bounds = world.area
	side = -1.0 if sin(actor.rig.global_rotation.y) < 0.0 else 1.0
	strength = smoothstep(0.0, 0.27, age)
	if motion.action == Action.NOD:
		if d.last_work == Work.WRITE:
			cue = Cue.STAMP
			anchor = world.project(actor.paws[1].global_position, camera)
			strength = Idle.pulse(age, 0.12, 0.24, 0.41, 0.58)
		elif d.last_work in [Work.SEARCH, Work.WEB]:
			cue = Cue.FOUND
			anchor = world.project(actor.nose.global_position, camera)
			strength = Idle.pulse(age, 0.0, 0.16, 0.36, 0.58)
	elif d.focus != null:
		if motion.action == Action.RUN:
			cue = Cue.SPEED
			strength *= smoothstep(0.3, Motion.RUN_RATE, d.navigation.rate)
			anchor = world.project(actor.chest.global_position, camera)
		elif d.focus.work in [Work.SEARCH, Work.WEB]:
			cue = Cue.SCENT
			anchor = world.project(actor.nose.global_position, camera)
			origin = world.viewport.position
	if previous != cue:
		z_index = 2 if cue in [Cue.STAMP, Cue.FOUND] else 0
	if cue != Cue.NONE or previous != Cue.NONE:
		queue_redraw()
	pass


func glint(at: Vector2, radius: float) -> void:
	if radius < 0.5 or not Rect2(Vector2.ZERO,bounds).grow(-radius-2.0).has_point(at):
		return
	var points := PackedVector2Array()
	for i in 8:
		points.append(at + Vector2.from_angle(i*TAU/8.0)*radius*(1.0 if i%2 == 0 else 0.38))
	draw_colored_polygon(points, Color(World.HONEY,strength))
	points.append(points[0])
	draw_polyline(points, Color(World.CREAM, strength), maxf(1.0, radius*0.16), true)
	pass


func _draw() -> void:
	if strength < 0.01:
		return
	match cue:
		Cue.SCENT:
			for i in 3:
				var phase := fposmod(age*0.87 + i/3.0, 1.0)
				var at := anchor + edge*Vector2(side*(0.08 + 0.28*phase), 0.0)
				at.y = lerpf(anchor.y + edge*0.05, origin.y + edge*0.838, smoothstep(0.0,0.76,phase))
				glint(at, maxf(2.2,edge*0.024)*sin(PI*phase))
		Cue.FOUND:
			glint(anchor + Vector2(0.153*side,-0.16*age)*edge, maxf(5.0,edge*0.069)*strength)
		Cue.STAMP:
			var radius := maxf(6.0, edge*0.068)*strength
			var pos := anchor + edge*Vector2(0.109*side, -0.14*age)
			draw_circle(pos, radius, Color(World.CREAM,strength), true,-1,true)
			draw_arc(pos, radius*0.86, 0,TAU,32,Color(World.PEACH,strength),maxf(1.0,radius*0.12),true)
			draw_circle(pos+Vector2.DOWN*radius*0.219,radius*0.326,Color(World.PEACH,strength),true,-1,true)
			for i in 3:
				var offset := Vector2((i-1)*0.39, -0.38+0.13*abs(i-1))
				draw_circle(pos + offset*radius,radius*0.157,Color(World.PEACH,strength),true,-1,true)
		Cue.SPEED:
			for i in 3:
				var phase := fposmod(age*1.73+i*0.32,1.0)
				var at := anchor + Vector2(-side*(0.29+0.21*phase),0.075*(i-1))*edge
				var tint := Color(World.FOOT,strength*0.66*sin(PI*phase))
				var line_end := at-Vector2.RIGHT*side*edge*0.113
				if Rect2(Vector2.ZERO,bounds).grow(-4.0).has_point(line_end):
					draw_line(at,line_end,tint,maxf(1.1,0.008*edge),true)
	pass
