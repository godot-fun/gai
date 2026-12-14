extends RefCounted

const Motion := Shiba3D.Motion
const Action := Motion.Action
const Dynamics := preload("res://agent/views/visuals/shiba_3d/ShibaDynamics.gd")


static func shiba_spring_settle_test() -> void:
	for fps in [30, 60, 120]:
		var soft := Dynamics.new()
		var p := Motion.Pose.new()
		soft.advance(p, 1.0/fps)
		p.yaw = TAU - 0.29
		p.head.y = -0.15
		soft.advance(p, 1.0/fps)
		assert(soft.lag.z > 0.08 and soft.squash > 0.0)
		var lag := soft.lag
		soft.advance(p, 0.0)
		assert(soft.lag == lag)
		for i in fps:
			soft.advance(p, 1.0/fps)
		assert(soft.lag.length() < 0.00001)
		p.head.y = 0.33
		soft.advance(p, 1.0)
		assert(soft.lag == Vector3.ZERO)
	pass


static func shiba_pad_load_test() -> void:
	var actor := Shiba3D.Actor.new()
	var p := Motion.Pose.new()
	p.stand = 1.0
	p.compression = 1.0
	for i in 5:
		actor.pose(0.1, 0.0, p, 1.0/60)
	for i in Motion.PAWS:
		assert(absf(actor.contacts[i].y) < 0.001)
		assert(actor.paws[i].scale.y < Motion.standing_paw(i).y)
	p.paws[1].y = 0.22
	actor.pose(0.2, 0.0, p, 1.0/60)
	assert(is_equal_approx(actor.contacts[1].y, 0.22))
	actor.free()
	pass


static func shiba_relaxed_posture_test() -> void:
	for style in 3:
		var motion := Motion.new()
		motion.rest_style = style
		var actor := Shiba3D.Actor.new()
		for next in [Action.SIT, Action.LIE, Action.SLEEP, Action.THINK]:
			motion.play(next)
			for i in 125:
				motion.advance(1.0/60)
				actor.pose(motion.age, 0.0, motion.frame, 1.0/60)
				var planted := 0
				for pad in actor.contacts:
					assert(pad.y > -0.017)
					if pad.y < 0.012:
						planted += 1
				assert(planted >= 1)
		assert(motion.frame.paws[1].is_zero_approx())
		actor.free()
	pass
