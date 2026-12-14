extends RefCounted

const Motion := Shiba3D.Motion
const Action := Motion.Action
const Idle := Shiba3D.Idle
const Gesture := Idle.Gesture
const MotionTest := preload("ShibaMotionTest.gd")


static func shiba_reflex_test() -> void:
	var idle := Idle.new()
	var pose := Motion.Pose.new()
	idle.blink_at = 0.0
	idle.twice = true
	for start: float in [0.0, Idle.DOUBLE_GAP]:
		idle.clock = start + 0.08
		idle.compose(pose, 0.0)
		assert(is_equal_approx(idle.blink, 1.0))
		idle.clock = start + 0.23
		idle.compose(pose, 0.0)
		assert(is_zero_approx(idle.blink))
	assert(Idle.blink_curve(0.04) > Idle.blink_curve(0.18))
	idle.flick_at = 0.0
	for ear in 2:
		idle.flick_ear = ear
		idle.clock = 0.09
		idle.compose(pose, 0.0)
		assert(idle.ears[ear] > 0.99 and is_zero_approx(idle.ears[1-ear]))
		idle.clock = 0.25
		idle.compose(pose, 0.0)
		assert(idle.ears[ear] < 0.0)
	pass


## Re-rendering the same frame must never redraw the next random interval.
static func shiba_idle_schedule_test() -> void:
	var motion := Motion.new()
	motion.advance(1.0)
	var a := Idle.new()
	var b := Idle.new()
	a.reset(421)
	b.reset(421)
	var counts := {}
	var intervals := {}
	var previous := Gesture.NONE
	for i in 3600:
		var before := a.blink_at
		a.advance(0.05, motion, 0.0)
		a.compose(motion.frame, 0.0)
		b.advance(0.05, motion, 0.0)
		assert(a.gesture == b.gesture and a.blink_at == b.blink_at and a.flick_at == b.flick_at)
		if before != a.blink_at:
			assert(a.blink_at - before > 2.0 and a.blink_at - before < 6.2)
			intervals[roundi(10.0*(a.blink_at - before))] = true
		if a.gesture != Gesture.NONE and a.gesture != previous:
			assert(a.gesture != a.previous)
			assert(a.blink_at - a.clock > 0.27)
			counts[a.gesture] = true
		previous = a.gesture
	assert(intervals.size() >= 8 and counts.size() >= 6)
	assert(counts.has(Gesture.YAWN) and not counts.has(Gesture.STRETCH))
	pass


## The first lie-down can prompt a yawn early. Getting up and lying
## down again must still respect the same cooldown as a seated yawn.
static func shiba_yawn_cooldown_test() -> void:
	var motion := Motion.new()
	var idle := Idle.new()
	idle.reset(421)
	idle.blink_at = INF
	for i in 2:
		motion.play(Action.LIE)
		idle.advance(0.0, motion, 0.0)
		motion.advance(2.5)
		idle.advance(2.5, motion, 0.0)
		assert(idle.gesture == (Gesture.YAWN if i == 0 else Gesture.NONE))
		motion.play(Action.SIT)
		motion.advance(0.4)
		idle.advance(0.4, motion, 0.0)
		assert(idle.gesture == Gesture.NONE)
	pass


static func shiba_idle_gaze_test() -> void:
	var pose := Motion.Pose.new()
	var idle := Idle.new()
	for direction: float in [-1.0, 1.0]:
		idle.play(Gesture.LISTEN, direction)
		idle.clock += 0.09
		var eyes := idle.compose(pose, 0.0)
		assert(eyes.glance.x*direction > 0.07 and eyes.look.is_zero_approx())
		idle.clock += 0.62
		var turned := idle.compose(pose, 0.0)
		assert(turned.look.y*direction > 0.25 and turned.tail_open > 0.85)
		assert(pose.glance.is_zero_approx() and pose.look.is_zero_approx())
		assert(is_zero_approx(pose.tail_open))
	pass


static func shiba_idle_interrupt_test() -> void:
	var motion := Motion.new()
	var actor := Shiba3D.Actor.new()
	motion.advance(1.0)
	actor.idle.play(Gesture.LICK)
	actor.idle.advance(0.26, motion, 0.0)
	actor.pose(0.26, 0.0, motion.frame)
	assert(actor.tongue.visible and actor.tongue.position.z > 1.0)
	motion.play(Action.SPEAK)
	for i in 12:
		motion.advance(1.0/60)
		actor.idle.advance(1.0/60, motion, 0.0)
		actor.pose(0.26 + motion.age, 0.0, motion.frame)
	assert(not actor.tongue.visible and actor.idle.gesture == Gesture.NONE)
	assert(motion.frame.speech > 0.5)
	for action: Action in [Action.THINK, Action.RUN, Action.DELIVER, Action.SAD, Action.SLEEP]:
		motion.play(action)
		motion.advance(2.0)
		actor.idle.advance(12.0, motion, 0.0)
		assert(actor.idle.gesture == Gesture.NONE)
	motion.attention = 1.0
	motion.advance(0.7)
	actor.idle.advance(0.7, motion, 0.0)
	assert(actor.idle.gesture == Gesture.STRETCH)
	actor.idle.advance(3.0, motion, 0.0)
	assert(actor.idle.gesture == Gesture.NONE)
	actor.free()
	pass


## Front paws extend during the bow. The rear pads, cheeks and actual
## deformed tail must still respect the ground throughout the gesture.
static func shiba_idle_support_test() -> void:
	var motion := Motion.new()
	var actor := Shiba3D.Actor.new()
	var surface := actor.muzzle.mesh.generate_triangle_mesh()
	for gesture: Gesture in Gesture.values():
		var prone := gesture in [Gesture.STRETCH, Gesture.YAWN]
		motion.play(Action.LIE if prone else Action.SIT, true)
		motion.advance(1.0)
		for direction: float in [-1.0, 1.0]:
			actor.idle.play(gesture, direction)
			for i in 16:
				actor.idle.clock = actor.idle.started + Idle.DURATION[gesture]*i/16.0
				actor.pose(actor.idle.clock, 0.0, motion.frame, 1.0/30)
				for j in Motion.PAWS:
					var paw := actor.paws[j]
					if j == 1 and gesture == Gesture.RUB:
						assert(actor.bottom(Vector3.UP, paw.transform, paw.mesh) >= -0.003)
						if actor.idle.rub > 0.98:
							assert(paw.position.y > 0.5)
							var local := (actor.head.transform*actor.muzzle.transform).affine_inverse()*paw.transform
							assert(not surface.intersect_segment(local*Vector3(0,-0.65,0), local*Vector3(0,-1.2,0)).is_empty())
					else:
						assert(absf((paw.transform*Vector3.DOWN).y) < 0.001)
				var cheek := actor.head.transform*actor.muzzle.transform
				assert(actor.bottom(Vector3.UP, cheek, actor.muzzle.mesh) > 0.0)
				for point in actor.tail.transform*MotionTest.tail_vertices(actor):
					assert(point.y >= 0.0)
	actor.free()
	pass


static func shiba_tail_spring_test() -> void:
	var tail := Shiba3D.Actor.Tail.new()
	for fps: int in [30, 60, 120]:
		tail.follow_turn(PI-0.04, 0.4)
		var target := -PI+0.04
		tail.follow_turn(target, 1.0/fps)
		assert(tail.lag > -0.08 and tail.lag < -0.04)
		var rebound := 0.0
		for i in fps:
			tail.follow_turn(target, 1.0/fps)
			rebound = maxf(rebound, tail.lag)
		assert(rebound > 0.003 and rebound < 0.015)
		assert(absf(tail.lag) < 0.0001)
	tail.free()
	pass
