extends RefCounted

const Profile := Shiba3D.Profile
const Member := Profile.Member
const Coat := Profile.Coat
const Motion := Shiba3D.Motion
const Action := Motion.Action
const Gesture := Shiba3D.Idle.Gesture
const Fixtures := preload("ShibaInteractionTest.gd")
const Gait := preload("ShibaMotionTest.gd")


static func shiba_family_rotation_test() -> void:
	Fixtures.reset_history()
	for member: Member in [Member.RED, Member.BLACK, Member.CREAM, Member.PUPPY, Member.RED]:
		var dog := Fixtures.mount_dog()
		var profile := dog.motion.profile
		assert(profile.member == member and dog.actor.profile == profile)
		dog.on_agent_start(1)
		dog.on_turn_start(1)
		dog.on_agent_end(1, "")
		# A follow-up received before the fade reuses the same actor.
		dog.on_agent_start(2)
		assert(dog.actor.profile == profile and dog.motion.profile == profile)
		dog.on_agent_end(2, "Stop.")
		dog.free()
	assert(Shiba3D.Mind.completed == 5)
	var preview := Fixtures.mount_dog(null, true)
	assert(preview.actor.profile.member == Member.RED)
	preview.free()
	Fixtures.reset_history()
	pass


static func shiba_puppy_coats_test() -> void:
	var puppy := Profile.new(Member.PUPPY)
	var actor := Shiba3D.Actor.new(puppy)
	var head := actor.muzzle.mesh
	for color: Coat in Coat.values():
		puppy.coat_color = color
		actor.apply_profile(puppy)
		assert(actor.muzzle.mesh == head and actor.profile.member == Member.PUPPY)
		for material: ShaderMaterial in actor.coats:
			assert(material.get_shader_parameter("puppy"))
			assert(material.get_shader_parameter("black_tan") == (color == Coat.BLACK))
			assert(material.get_shader_parameter("cream_coat") == (color == Coat.CREAM))
			assert(material.get_shader_parameter("sesame_coat") == (color == Coat.SESAME))
			if material.next_pass != null:
				assert(material.next_pass.get_shader_parameter("dark_coat") == (color == Coat.BLACK))
	actor.free()
	var previous := Profile.last_puppy_coat
	for adult: Coat in [Coat.RED, Coat.BLACK, Coat.CREAM]:
		for i in 12:
			var last := Profile.last_puppy_coat
			puppy.choose_puppy_coat(adult)
			assert(puppy.coat_color != adult and puppy.coat_color != last)
			assert(Profile.last_puppy_coat == puppy.coat_color)
	Profile.last_puppy_coat = previous
	pass


static func shiba_family_materials_test() -> void:
	var actor := Shiba3D.Actor.new()
	var other := Shiba3D.Actor.new()
	var muzzle := actor.muzzle.mesh
	for member: Member in [Member.CREAM, Member.PUPPY, Member.BLACK, Member.RED]:
		actor.apply_profile(Profile.new(member))
		actor.pose(0.0, 0.0)
		assert(actor.muzzle.mesh == muzzle and actor.ears[0].scale.is_equal_approx(actor.profile.ears))
		for piece in [actor.muzzle, actor.chest, actor.ears[0], actor.upper_legs[2], actor.upper_legs[3], actor.tail.get_child(0)]:
			var coat := piece.material_override as ShaderMaterial
			var dark := member in [Member.BLACK, Member.PUPPY]
			assert(coat.get_shader_parameter("black_tan") == dark)
			assert(coat.get_shader_parameter("cream_coat") == (member == Member.CREAM))
			assert(coat.get_shader_parameter("puppy") == (member == Member.PUPPY))
			assert(coat.next_pass.get_shader_parameter("dark_coat") == dark)
		assert(not other.materials[other.Part.HEAD].get_shader_parameter("black_tan"))
		assert(other.face.eye_size == 1.0)
		if member == Member.PUPPY:
			assert(actor.ears[0].scale.y < other.ears[0].scale.y and actor.muzzle.scale.x > other.muzzle.scale.x)
			assert(actor.head.position.y < other.head.position.y and actor.face.eye_size > other.face.eye_size)
			assert(actor.tail.scale.x < 1.0 and actor.paws[0].scale.x > other.paws[0].scale.x)
		elif member == Member.CREAM:
			assert(actor.chest.scale.x > other.chest.scale.x and actor.face.eye_size < other.face.eye_size)
		for i in Motion.PAWS:
			assert(actor.paws[i].position.is_equal_approx(Motion.seated_paw(i)))
	actor.free()
	other.free()
	pass


static func shiba_family_greeting_test() -> void:
	for member: Member in Member.values():
		var motion := Motion.new()
		motion.profile = Profile.new(member)
		motion.greeting_age = 0.0
		motion.advance(0.35)
		var idle := Shiba3D.Idle.new()
		var gesture := idle.choose_seated(member)
		assert(motion.frame.wave > 0.8)
		match member:
			Member.BLACK:
				assert(motion.frame.glance.x < -0.05 and gesture == Gesture.GLANCE)
			Member.CREAM:
				assert(motion.frame.face.eye_open.x < 0.05 and gesture == Gesture.YAWN)
			Member.PUPPY:
				assert(motion.frame.look.z > 0.25 and gesture == Gesture.LISTEN)
		motion.advance(Motion.GREETING_SECONDS)
		assert(is_zero_approx(motion.frame.wave) and motion.frame.glance.is_zero_approx())
		assert(motion.frame.face.eye_open == Vector2.ONE)
	pass


static func shiba_puppy_patrol_test() -> void:
	Fixtures.reset_history()
	Shiba3D.Mind.completed = 3
	var dog := Fixtures.mount_dog()
	assert(dog.motion.profile.member == Member.PUPPY)
	assert(dog.display_edge == roundi(0.58*Shiba3D.DISPLAY_EDGE))
	assert(dog.stage.size == Vector2i.ONE*dog.display_edge*Shiba3D.SUPERSAMPLING)
	assert(dog.screen.position.x + dog.screen.size.x == dog.size.x - Margin.ma_4)
	assert(dog.motion.run_period() < Motion.RUN_PERIOD)
	for action: Action in [Action.WALK, Action.RUN]:
		dog.motion.play(action, true)
		Gait.check_floor_travel(dog, 60)
	dog.size = Vector2(400, Shiba3D.MIN_EDGE + 2*Margin.ma_4)
	dog.set_visual_visible(true, false)
	assert(dog.screen.visible and dog.display_edge == Shiba3D.MIN_EDGE)
	dog.size.y -= 1.0
	dog.advance_patrol(0.0)
	assert(not dog.screen.visible)
	dog.free()
	Fixtures.reset_history()
	pass


## Check the sculpted wrist, not just the paw target. A thicker wrist
## must clear the floor even when the dog folds into a deep crouch.
static func shiba_family_wrist_clearance_test() -> void:
	for member: Member in [Member.CREAM, Member.PUPPY]:
		var motion := Motion.new()
		motion.profile = Profile.new(member)
		var actor := Shiba3D.Actor.new(motion.profile)
		for action: Action in [Action.JUMP, Action.DIG, Action.LIE, Action.DELIVER]:
			motion.play(Action.SIT, true)
			motion.advance(0.9)
			motion.play(action, true)
			for i in (102 if action == Action.DELIVER else 36):
				motion.advance(1.0/30)
				actor.pose(motion.age, 0.0, motion.frame, 1.0/30)
				for leg in actor.lower_legs:
					if leg.visible:
						var low := actor.bottom(Vector3.UP, actor.rig.transform*leg.transform, leg.mesh)
						assert(low >= -0.003)
		actor.free()
	pass
