extends RefCounted

const Motion := Shiba3D.Motion
const Emotion := Motion.Emotion
const Idle := Shiba3D.Idle
const Gesture := Idle.Gesture


static func shiba_stage_test() -> void:
	var dog := VisualControl.create_effect(VisualControl.Type.SHIBA_3D) as Shiba3D
	assert(dog != null)
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	dog.set_anchors_preset(Control.PRESET_TOP_LEFT)
	dog.size = Vector2(1024, 768)
	dog.on_agent_start(1)
	dog.set_visual_visible(true, false)
	assert(dog.is_processing() and dog.stage.transparent_bg and dog.stage.own_world_3d)
	assert(dog.screen.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(dog.screen.size == Vector2(576, 576))
	assert(dog.stage.size == Vector2i(1152, 1152))
	assert(dog.screen.scale == Vector2.ONE and dog.actor.scale == Vector3.ONE)
	assert(dog.screen.position.x + dog.screen.size.x == dog.size.x - Margin.ma_4)
	var origin := dog.screen.position
	dog.size = Vector2(640, 480)
	assert(dog.screen.position == origin)
	dog.set_visual_visible(false, false)
	dog.set_visual_visible(true, false)
	var available := 480 - 2 * Margin.ma_4
	assert(dog.screen.size == Vector2.ONE * available)
	assert(dog.stage.size == Vector2i.ONE * (2 * available))
	assert(is_zero_approx(dog.smug))
	dog.on_message_complete(1, null)
	dog.advance_animation(0.15)
	assert(dog.smug > 0.0 and dog.smug < 1.0)
	dog.advance_animation(0.20)
	assert(is_equal_approx(dog.smug, 1.0))
	dog.advance_animation(Shiba3D.EXPRESSION_SECONDS)
	assert(is_zero_approx(dog.smug))
	dog.on_message_complete(1, null)
	dog.advance_animation(0.35)
	dog.on_turn_start(1)
	dog.advance_animation(0.35)
	assert(is_zero_approx(dog.smug))
	dog.set_visual_visible(false, false)
	assert(not dog.is_processing() and not dog.visible)
	dog.size = Vector2.ONE * (79 + 2 * Margin.ma_4)
	dog.set_visual_visible(true, false)
	assert(not dog.screen.visible and not dog.is_processing())
	dog.set_visual_visible(false, false)
	dog.size = Vector2.ONE * (80 + 2 * Margin.ma_4)
	dog.set_visual_visible(true, false)
	assert(dog.screen.visible and dog.stage.size == Vector2i(160, 160))
	dog.free()
	pass


static func shiba_expression_test() -> void:
	var actor := Shiba3D.Actor.new()
	var face: ShaderMaterial = actor.materials[Shiba3D.Actor.Part.HEAD]
	assert(is_zero_approx(face.get_shader_parameter("smug")))
	actor.idle.blink_at = 0.0
	actor.idle.clock = 0.08
	actor.pose(0.08, 0.0)
	assert(is_equal_approx(face.get_shader_parameter("blink"), 1.0))
	actor.idle.play(Gesture.PANT)
	actor.idle.clock += 2.5*PI/13.0
	actor.pose(actor.idle.clock, 0.0)
	assert(is_equal_approx(face.get_shader_parameter("pant"), 1.0))
	actor.pose(actor.idle.clock, 1.0)
	assert(is_zero_approx(face.get_shader_parameter("pant")))
	assert(is_equal_approx(face.get_shader_parameter("smug"), 1.0))
	actor.free()
	pass


## A blink or completion overlay must not change the underlying wink
## or another actor's preset. The same pose is reused after both.
static func shiba_face_layers_test() -> void:
	var actor := Shiba3D.Actor.new()
	var coat := actor.materials[Shiba3D.Actor.Part.HEAD]
	var pose := Motion.Pose.new()
	pose.attentive = 1.0
	pose.emote(Emotion.WINK)
	actor.idle.blink_at = 0.0
	actor.idle.clock = 0.08
	actor.pose(0.08, 0.0, pose)
	assert(is_equal_approx(coat.get_shader_parameter("blink"), 1.0))
	actor.idle.clock = 0.58
	actor.pose(0.42, 1.0, pose)
	assert(is_equal_approx(coat.get_shader_parameter("smug"), 1.0))
	actor.pose(0.42, 0.0, pose)
	assert(coat.get_shader_parameter("eye_open") == Vector2(1, 0))
	assert(is_zero_approx(coat.get_shader_parameter("blink")))
	assert(actor.face.brow_height.x > actor.face.brow_height.y)
	pose.face.eye_open = Vector2.ZERO
	var other := Motion.Pose.new()
	other.emote(Emotion.WINK)
	assert(other.face.eye_open == Vector2(1, 0))
	actor.free()
	pass


static func shiba_interrupted_expression_test() -> void:
	var motion := Motion.new()
	motion.play(Motion.Action.THINK)
	motion.advance(0.4)
	assert(motion.frame.face.eye_open.x < motion.frame.face.eye_open.y)
	assert(motion.frame.face.brow_height.x < motion.frame.face.brow_height.y)
	motion.play(Motion.Action.NOD)
	motion.advance(motion.transition*0.5)
	var eyes := motion.frame.face.eye_open
	var mouth := motion.frame.face.jaw
	assert(eyes.y > 0.0 and eyes.y < 0.9 and mouth > 0.0 and mouth < 0.9)
	motion.play(Motion.Action.SAD)
	motion.advance(0.0)
	assert(motion.frame.face.eye_open.is_equal_approx(eyes))
	assert(is_equal_approx(motion.frame.face.jaw, mouth))
	motion.advance(0.8)
	assert(motion.frame.face.smile < 0.0 and motion.frame.glance.y > 0.0)
	assert(is_zero_approx(motion.frame.face.jaw))
	motion.play(Motion.Action.SIT)
	motion.advance(0.4)
	assert(motion.frame.face.eye_open == Vector2.ONE)
	assert(motion.frame.face.brow_height.is_zero_approx())
	assert(is_zero_approx(motion.frame.face.blush))
	pass


static func shiba_delivery_expression_test() -> void:
	var motion := Motion.new()
	motion.play(Motion.Action.DELIVER)
	motion.advance(1.68)
	assert(is_equal_approx(motion.frame.grip, 1.0))
	assert(motion.frame.face.eye_open == Vector2(1, 0))
	assert(is_zero_approx(motion.frame.face.jaw))
	motion.advance(Motion.DELIVERY_SECONDS - motion.age)
	assert(motion.frame.face.eye_open == Vector2.ONE)
	pass


static func shiba_idle_motion_test() -> void:
	var actor := Shiba3D.Actor.new()
	actor.idle.play(Gesture.LISTEN)
	actor.idle.clock = 0.17
	actor.pose(0.17, 0.0)
	assert(actor.ears[1].rotation.z < -0.65)
	assert(is_equal_approx(actor.ears[0].rotation.z, actor.profile.ear_tilt))
	actor.idle.clock = 0.75
	actor.pose(0.75, 0.0)
	var tilt := actor.head.transform
	var ear := actor.ears[1].transform
	var base := actor.chest.position.y - actor.chest.scale.y
	assert(actor.head.rotation.z > 0.2)
	var previous := actor.head.quaternion
	for i in range(1, 721):
		actor.idle.clock = 0.75 + i / 60.0
		actor.pose(actor.idle.clock, 0.0)
		assert(is_equal_approx(actor.chest.position.y - actor.chest.scale.y, base))
		assert(actor.head.quaternion.angle_to(previous) < 0.03)
		previous = actor.head.quaternion
	actor.idle.clock = 0.75
	actor.pose(0.75, 0.0)
	assert(actor.head.transform.is_equal_approx(tilt))
	assert(actor.ears[1].transform.is_equal_approx(ear))
	actor.free()
	pass


## Read the material inputs, including the foot raised after the leg solver
## runs. Turning the preview must rotate the contacts exactly once.
static func shiba_shadow_contacts_test() -> void:
	var actor := Shiba3D.Actor.new()
	var pose := Motion.Pose.new()
	pose.wave = 1.0
	pose.yaw = 0.83
	actor.rotation.y = -1.3
	actor.pose(0.5, 0.0, pose)
	var pads: PackedVector3Array = actor.shadow.get_shader_parameter("pads")
	assert(pads.size() == Motion.PAWS)
	for i in Motion.PAWS:
		var paw := actor.paws[i]
		var support := actor.rig.transform*paw.transform
		var low := actor.bottom(Vector3.UP, support, paw.mesh)
		assert(absf(pads[i].y-low) < 0.02)
		if i == 1:
			assert(pads[i].y > 0.26)
		else:
			assert(is_zero_approx(pads[i].y))
			assert(pads[i].is_equal_approx(support*Vector3.DOWN))
	actor.free()
	pass


static func shiba_shadow_transfer_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	motion.cheer()
	motion.advance(Motion.TAKEOFF + 0.5*Motion.FLIGHT_SECONDS)
	actor.pose(motion.age, 0.0, motion.frame)
	assert(is_equal_approx(actor.shadow.get_shader_parameter("airborne"), 1.0))
	var pads: PackedVector3Array = actor.shadow.get_shader_parameter("pads")
	for pad in pads:
		assert(pad.y > 0.26)
	motion.advance(Motion.CHEER_SECONDS-motion.age)
	actor.pose(motion.age, 0.0, motion.frame)
	assert(is_zero_approx(actor.shadow.get_shader_parameter("airborne")))
	pads = actor.shadow.get_shader_parameter("pads")
	for pad in pads:
		assert(is_zero_approx(pad.y))
	motion.play(Motion.Action.ROLL)
	motion.advance(0.915)
	actor.pose(motion.age, 0.0, motion.frame)
	pads = actor.shadow.get_shader_parameter("pads")
	for pad in pads:
		assert(pad.y > 0.9)
	var chin: Vector3 = actor.shadow.get_shader_parameter("chin")
	var belly: Vector3 = actor.shadow.get_shader_parameter("belly")
	assert(minf(chin.y, belly.y) < 0.18)
	var coat := actor.materials[Shiba3D.Actor.Part.BODY]
	var body_to_head: Transform3D = coat.get_shader_parameter("body_to_head")
	var head := actor.head.transform*actor.muzzle.transform
	assert((head*body_to_head).is_equal_approx(actor.chest.transform))
	actor.free()
	pass
