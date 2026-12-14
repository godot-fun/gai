extends RefCounted

const Motion := Shiba3D.Motion
const Action := Motion.Action
const Director := Shiba3D.Director
const Interaction := preload("ShibaInteractionTest.gd")
const Geometry := preload("ShibaMotionTest.gd")


static func shiba_thought_poses_test() -> void:
	var motion := Motion.new()
	motion.play(Action.THINK)
	motion.advance(0.105)
	assert(motion.frame.glance.x < -0.04 and motion.frame.look.is_zero_approx())
	motion.advance(0.48)
	assert(motion.frame.look.z < -0.18 and motion.frame.face.eye_open.x > 0.8)
	motion.advance(0.66)
	assert(motion.frame.head.y < -0.05 and motion.frame.face.eye_open.x < 0.25)
	motion.advance(1.1)
	assert(motion.frame.look.z > 0.22 and motion.frame.face.eye_open.x > 0.7)
	assert(motion.frame.glance.x > 0.04 and motion.frame.ear_bias < -0.20)
	pass


## Reasoning chunks may keep a thought alive for many seconds. The initial
## squint happens once, and the quieter poses must meet at each loop seam.
static func shiba_sustained_thought_test() -> void:
	var director := Director.new()
	var motion := director.motion
	director.start()
	director.turn_start()
	var squints := 0
	var narrowed := false
	var left := false
	var right := false
	for i in 60*21:
		if i % 23 == 0:
			director.message("…", true)
		var before := motion.frame.look
		director.advance(1.0/60, Motion.VIEW_YAW)
		assert(motion.action == Action.THINK and is_zero_approx(motion.frame.speech))
		if i < 60:
			continue
		var p := motion.frame
		if p.face.eye_open.x < 0.3 and not narrowed:
			squints += 1
		narrowed = p.face.eye_open.x < 0.3
		if i > 60*5:
			assert(p.look.distance_to(before) < 0.08 and is_zero_approx(p.face.jaw))
			left = left or p.glance.x < -0.03
			right = right or p.glance.x > 0.025
	assert(squints == 1 and left and right)
	director.advance(2.1, Motion.VIEW_YAW)
	assert(motion.action == Action.SIT)
	pass


## Count launches from actual pad clearance. A compression of the body
## alone must not register as a hop or sink the loaded paw underground.
static func shiba_celebration_arcs_test() -> void:
	var actor := Shiba3D.Actor.new()
	for fps: int in [30, 60, 120]:
		var motion := Motion.new()
		motion.cheer()
		var heights: Array[float] = []
		var flying := false
		var compressed := false
		for i in ceili(Motion.CHEER_SECONDS*fps) + 1:
			var delta := 1.0/fps
			motion.advance(delta)
			actor.pose(motion.age, 0.0, motion.frame, delta)
			var low := INF
			for paw in actor.paws:
				low = minf(low, actor.bottom(Vector3.UP, actor.rig.transform*paw.transform, paw.mesh))
			assert(low > -0.001)
			if low > 0.004:
				if not flying:
					heights.append(0.0)
				heights[-1] = maxf(heights[-1], motion.frame.lift)
			else:
				if heights.size() == 1 and motion.frame.compression > 0.7:
					compressed = true
			flying = low > 0.004
		assert(not flying and not motion.committed() and compressed)
		assert(heights.size() == 2 and heights[0] > 0.56)
		assert(heights[1] > 0.21 and heights[1] < 0.25)
		assert(motion.frame.face.stars > 0.9 and motion.frame.face.eye_open == Vector2.ONE)
		motion.play(Action.JUMP, true)
		motion.advance(Motion.JUMP_SECONDS)
		assert(not motion.double_jump and not motion.committed() and is_zero_approx(motion.frame.lift))
	actor.free()
	pass


## A new session can skip a bonus hop but never interrupt either flight.
static func shiba_queued_during_cheer_test() -> void:
	for first: bool in [true, false]:
		var dog := Interaction.create_dog()
		dog.advance_animation(1.28)
		dog.on_message_complete(1, null)
		dog.advance_animation(0.21)
		assert(dog.smug > 0.5)
		dog.on_agent_end(1, "")
		dog.advance_animation(0.59 if first else 1.29)
		assert(dog.motion.double_jump and dog.motion.frame.lift > 0.2)
		assert(is_zero_approx(dog.smug) and dog.bubble.cue == "done")
		dog.on_agent_start(2)
		dog.on_turn_start(2)
		assert(dog.motion.action == Action.JUMP and dog.motion.double_jump != first)
		var deadline := Motion.JUMP_SECONDS if first else Motion.CHEER_SECONDS
		dog.advance_animation(deadline - dog.motion.age - 0.01)
		assert(dog.motion.action == Action.JUMP and is_zero_approx(dog.motion.frame.lift))
		dog.advance_animation(0.02)
		assert(dog.motion.action == Action.THINK and dog.bubble.cue == "hello")
		dog.advance_animation(0.43)
		assert(dog.motion.frame.wave > 0.9 and dog.accents.dust.visible_instance_count == 0)
		dog.free()
	pass


static func shiba_tool_feedback_test() -> void:
	var motion := Motion.new()
	motion.play(Action.ALERT)
	motion.advance(0.21)
	assert(motion.frame.head.z < -0.15 and motion.frame.face.jaw > 0.9)
	motion.advance(0.43)
	assert(motion.frame.face.jaw < 0.1 and motion.frame.ear_bias > 0.3)
	assert(motion.frame.look.z > 0.24 and motion.frame.glance.y < 0.0)
	motion.play(Action.NOD)
	motion.advance(0.26)
	assert(motion.frame.head.y < -0.1 and motion.frame.look.x > 0.36)
	assert(motion.frame.face.eye_open.x < 0.1)
	motion.advance(0.21)
	assert(motion.frame.look.x < 0.0 and motion.frame.head.y > 0.05)
	assert(motion.frame.face.eye_open.x > 0.6 and motion.frame.wag > 1.0)
	pass


## The near ear drops first, the gaze returns last. Keep the trailing
## tuft and the compressed torso above the ground through the entire hold.
static func shiba_disappointment_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	motion.play(Action.SAD)
	for i in 72:
		motion.advance(1.0/60)
		actor.pose(motion.age, 0.0, motion.frame, 1.0/60)
		assert(absf(actor.chest.position.y-actor.chest.scale.y) < 0.001)
		for point in actor.tail.transform*Geometry.tail_vertices(actor):
			assert(point.y >= 0.0)
		match i:
			11:
				assert(motion.frame.ears < 0.0 and actor.face.jaw > 0.5)
			23:
				assert(absf(actor.ears[1].rotation.z) > absf(actor.ears[0].rotation.z) + 0.5)
			35:
				assert(motion.frame.head.y < -0.20 and motion.frame.glance.y < 0.0)
			53:
				assert(motion.frame.ears > 1.2 and motion.frame.tail_drop > 0.95)
				assert(motion.frame.glance.y > 0.05 and actor.face.smile < 0.0)
	actor.free()
	pass


static func shiba_waiting_taps_test() -> void:
	var dog := Interaction.create_dog()
	dog.advance_animation(Director.LIE_AFTER - Motion.WAIT_SECONDS + 0.001)
	assert(dog.motion.action == Action.WAIT)
	var raised := false
	var taps := 0
	for i in 102:
		dog.advance_animation(1.0/60)
		assert(dog.bubble.cue == "wait" and dog.actor.idle.gesture == Shiba3D.Idle.Gesture.NONE)
		if dog.letter.visible:
			var size := Shiba3D.Letter.SIZE
			var corner := dog.letter.transform*Vector3(0.5*size.x, -size.y, 0)
			assert(Vector2(corner.x, corner.z).length() < dog.camera.size*0.47)
		var lifted := dog.actor.paws[1].position.y > Motion.FRONT_PAD + 0.05
		if lifted and not raised:
			taps += 1
		raised = lifted
		for j in [0, 2, 3]:
			assert(dog.actor.paws[j].position.is_equal_approx(Motion.seated_paw(j)))
		if i == 86:
			assert(dog.motion.frame.shut > 0.9 and dog.actor.face.jaw > 0.7)
	assert(taps == 2 and dog.motion.frame.head.y < -0.18)
	dog.observe_pointer(Vector2.ZERO, 0.01)
	dog.observe_pointer(dog.face*dog.screen.size, 0.4)
	dog.advance_animation(0.4)
	assert(dog.bubble.cue == "progress" and dog.actor.face.eye_open == Vector2.ONE)
	assert(is_zero_approx(dog.accents.strength) and is_zero_approx(dog.motion.frame.wave))
	dog.on_message_update(1, "OK!", OpenAiClient.STREAM_KIND_CONTENT)
	assert(dog.motion.action == Action.SPEAK)
	dog.observe_pointer(Vector2.ZERO, 0.3)
	dog.advance_animation(0.3)
	assert(dog.motion.frame.speech > 0.0 and is_zero_approx(dog.motion.frame.compression))
	dog.free()
	pass
