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
	assert(is_equal_approx(actor.ears[0].rotation.z, actor.EAR_TILT))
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
