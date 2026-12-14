extends RefCounted

const Companion := Shiba3D.Companion
const Reply := Companion.Reply
const Motion := Shiba3D.Motion
const Action := Motion.Action
const STEP := 1.0/60.0


static func seated(edge: int = 576) -> Shiba3D:
	var dog := preload("ShibaInteractionTest.gd").create_dog()
	dog.size = Vector2.ONE*(edge + 2*Margin.ma_4)
	dog.set_visual_visible(true, false)
	dog.set_process(false)
	dog.actor.idle.reset(421)
	dog.actor.idle.next_at = INF
	dog.actor.idle.blink_at = INF
	dog.advance_animation(2.2)
	dog.advance_animation(0.4)
	dog.observe_pointer(Vector2.ZERO, STEP)
	return dog


static func point(dog: Shiba3D, uv: Vector2, delta: float = STEP) -> void:
	dog.observe_pointer((uv*dog.screen.size).round(), delta)
	dog.advance_animation(delta)
	pass


static func stroke(dog: Shiba3D, fps: int = 60, speed: float = 6.3) -> void:
	var center := dog.face
	for i in ceili((PI/speed + 0.58)*fps):
		point(dog, center + Vector2(-0.135*cos(speed*i/fps), -0.106), 1.0/fps)
		assert(dog.bubble.cue != "progress")
	pass


## The actual pixel path, including rounding on a small desktop icon.
static func shiba_stroke_test() -> void:
	for edge: int in [80, 152, 160, 576]:
		for fps: int in [30, 120]:
			var dog := seated(edge)
			stroke(dog, fps, 3.7 if fps == 30 else 12.0)
			assert(dog.companion.reply == Reply.NUZZLE and dog.accents.reply == Reply.NUZZLE)
			assert(dog.actor.face.blush > 0.85 and dog.actor.face.eye_open.x < 0.05)
			assert(dog.companion.frame.wag > dog.motion.frame.wag + 0.8)
			assert(is_zero_approx(dog.motion.frame.face.blush))
			for i in Motion.PAWS:
				assert(dog.actor.paws[i].position.is_equal_approx(Motion.seated_paw(i)))
			point(dog, Vector2.ZERO, 1.2)
			assert(dog.companion.reply == Reply.NONE and dog.actor.face.blush > 0.15)
			dog.free()
	pass


static func shiba_pass_and_dwell_test() -> void:
	var dog := seated()
	var center := dog.face
	point(dog, center + Vector2.RIGHT*0.35, 0.05)
	assert(dog.motion.frame.glance.x > 0.01 and is_zero_approx(dog.hover))
	for i in 61:
		point(dog, center + Vector2(0.35-0.012*i, -0.104))
		assert(dog.companion.reply == Reply.NONE and is_zero_approx(dog.report_until))
	for i in 40:
		point(dog, center + Vector2(0.011*sin(i*2.1), -0.09))
	assert(dog.bubble.cue == "progress" and dog.companion.reply == Reply.NONE)
	for i in 160:
		point(dog, center)
	assert(is_zero_approx(dog.motion.attention) and is_zero_approx(dog.companion.warmth))
	dog.free()
	pass


static func shiba_nose_test() -> void:
	var dog := seated()
	var nose := Companion.project(dog.actor.nose, dog.camera)
	for i in 17:
		point(dog, nose)
	assert(dog.companion.reply == Reply.BOOP and dog.actor.face.jaw > 0.8)
	assert(dog.companion.frame.head.z < -0.10)
	for i in 18:
		point(dog, nose)
	assert(dog.actor.tongue.visible and dog.actor.tongue.position.z > 1.0)
	for i in 120:
		point(dog, nose)
		assert(dog.bubble.cue != "progress")
	assert(not dog.actor.tongue.visible and dog.companion.reply == Reply.NONE)
	dog.free()
	pass


static func lift(dog: Shiba3D, index: int) -> void:
	var rest := Companion.project(dog.actor.paws[index], dog.camera)
	for i in 42:
		point(dog, rest)
		for j in Motion.PAWS:
			if j != index:
				assert(dog.actor.paws[j].position.is_equal_approx(Motion.seated_paw(j)))
	assert(dog.companion.reply == Reply.OFFER and dog.companion.paw == index)
	assert(dog.actor.paws[index].position.y > 0.65)
	pass


static func shiba_high_five_test() -> void:
	for i in 2:
		var dog := seated(80 if i == 0 else 576)
		lift(dog, i)
		var pad := Companion.project(dog.actor.paws[i], dog.camera)
		point(dog, pad)
		assert(dog.accents.reply == Reply.FIVE and dog.companion.contact.distance_to(pad) < 0.001)
		for j in 14:
			point(dog, pad)
		assert(dog.actor.face.smile > 1.4 and dog.actor.face.blush > 0.5)
		point(dog, Vector2.ZERO, 1.04)
		assert(dog.companion.reply == Reply.NONE)
		assert(dog.actor.paws[i].position.is_equal_approx(Motion.seated_paw(i)))
		dog.free()
	pass


static func shiba_offered_paw_timeout_test() -> void:
	var dog := seated()
	var pad := Companion.project(dog.actor.paws[1], dog.camera)
	lift(dog, 1)
	for i in 112:
		point(dog, pad)
		assert(dog.companion.reply != Reply.FIVE)
	assert(dog.companion.reply == Reply.NONE and is_zero_approx(dog.companion.warmth))
	assert(dog.actor.paws[1].position.is_equal_approx(Motion.seated_paw(1)))
	dog.free()
	pass


## No stale invitation may pop a paw off the floor after a real Agent event.
static func shiba_interrupted_paw_test() -> void:
	for next: Action in [Action.DIG, Action.SPEAK, Action.JUMP, Action.SAD, Action.LIE]:
		var dog := seated()
		lift(dog, 1)
		match next:
			Action.DIG: dog.on_tool_execution_start(1, "a", EditTool.NAME, {})
			Action.SPEAK: dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
			Action.JUMP: dog.on_agent_end(1, "")
			Action.SAD: dog.on_agent_end(1, "error")
			Action.LIE: dog.on_agent_end(1, "stop")
		assert(dog.motion.action == next)
		var paw := dog.actor.paws[1]
		for i in 14:
			var before := paw.global_position
			dog.advance_animation(STEP)
			assert(before.distance_to(paw.global_position) < 0.16)
		assert(dog.companion.reply == Reply.NONE and dog.accents.reply == Reply.NONE)
		dog.free()
	pass


static func shiba_busy_stroke_test() -> void:
	var dog := seated()
	dog.on_tool_execution_start(1, "a", EditTool.NAME, {})
	dog.advance_animation(0.9)
	stroke(dog)
	assert(dog.companion.reply == Reply.PERK and dog.actor.face.blush > 0.4)
	assert(dog.motion.action == Action.DIG and dog.motion.age > 1.9)
	assert(dog.bubble.cue == "write" and dog.accents.paper.visible)
	assert(dog.companion.frame.paws == dog.motion.frame.paws)
	dog.on_tool_execution_end(1, "a", EditTool.NAME, AgentToolResult.error("failed"))
	dog.advance_animation(0.24)
	assert(dog.bubble.cue == "oops" and dog.companion.reply == Reply.NONE)
	dog.free()
	pass


## The hand reverses with the runner at both ends of the canvas. Tracking
## the same spot on its head must not trigger a rub or cancel the readout.
static func shiba_following_patrol_test() -> void:
	var dog := preload("ShibaInteractionTest.gd").create_dog()
	dog.on_tool_execution_start(1, "run", BashTool.NAME, {})
	dog.advance_animation(1.48)
	assert(dog.travel > 0.0)
	for i in 246:
		point(dog, dog.face + Vector2(0.008*sin(0.06*i), -0.056))
		assert(dog.companion.reply == Reply.NONE)
		if i >= 30 and i <= 100:
			assert(dog.bubble.cue == "progress")
	assert(dog.bubble.cue == "command" and is_zero_approx(dog.companion.warmth))
	dog.free()
	pass


static func shiba_return_test() -> void:
	var dog := seated()
	stroke(dog)
	point(dog, Vector2.ZERO, 2.26)
	var cheek := dog.face + Vector2(0.16, 0.08)
	for i in 43:
		point(dog, Vector2(0.89, 0.81).lerp(cheek, smoothstep(0.0, 34.0, float(i))))
	assert(dog.companion.reply == Reply.WELCOME and dog.motion.action == Action.SIT)
	assert(dog.actor.face.eye_open.y < 0.05 and dog.actor.face.eye_open.x > 0.9)
	assert(dog.director.quiet > Shiba3D.Director.CHASE_AFTER)
	for i in 49:
		point(dog, cheek)
	for i in 25:
		point(dog, cheek.lerp(Vector2(0.89, 0.81), float(i)/24.0))
	assert(dog.companion.reply == Reply.NONE and dog.motion.action == Action.SIT)
	point(dog, Vector2.ZERO, Companion.MEMORY+1.0)
	dog.advance_animation(0.9)
	assert(dog.motion.action == Action.SLEEP and is_zero_approx(dog.companion.warmth))
	point(dog, dog.face, 0.5)
	assert(dog.companion.reply == Reply.NONE and dog.bubble.cue == "progress")
	dog.free()
	pass


## After a real contact, wait peacefully until it's time to lie down.
## A stationary pointer isn't another visit and a new turn resets the pause.
static func shiba_shared_pause_test() -> void:
	var dog := seated()
	stroke(dog)
	var hand := dog.face + Vector2(0.10, -0.07)
	for i in 330:
		point(dog, hand)
		assert(dog.motion.action == Action.SIT)
	assert(is_zero_approx(dog.motion.attention))
	point(dog, hand + Vector2.RIGHT*0.02)
	assert(dog.companion.reply == Reply.NONE and is_zero_approx(dog.companion.away))
	point(dog, Vector2.ZERO, 1.2)
	assert(dog.motion.action == Action.SIT and dog.director.quiet > 10.0)
	point(dog, Vector2.ZERO, 2.0)
	assert(dog.motion.action == Action.LIE)
	dog.on_turn_start(1)
	dog.advance_animation(Shiba3D.Director.CHASE_AFTER)
	assert(dog.motion.action == Action.CHASE)
	dog.free()
	pass


static func shiba_sleep_contact_test() -> void:
	var dog := seated()
	dog.advance_animation(Shiba3D.Director.SLEEP_AFTER)
	dog.advance_animation(0.9)
	stroke(dog)
	assert(dog.companion.reply == Reply.NUZZLE and dog.motion.action == Action.SLEEP)
	assert(dog.motion.frame.asleep < 0.01 and dog.actor.face.blush > 0.8)
	for i in 110:
		point(dog, Vector2.ZERO)
		if dog.motion.interacting:
			assert(is_zero_approx(dog.accents.strength))
	assert(dog.motion.frame.asleep == 1.0 and dog.actor.face.eye_open.x < 0.25)
	dog.free()
	pass


static func shiba_companion_lifecycle_test() -> void:
	var dog := seated()
	stroke(dog)
	dog.on_agent_end(1, "stop")
	assert(is_zero_approx(dog.companion.warmth))
	dog.on_agent_start(2)
	dog.on_turn_start(2)
	assert(dog.companion.reply == Reply.NONE and not dog.motion.interacting)
	assert(is_zero_approx(dog.motion.attention) and is_zero_approx(dog.hover))
	dog.advance_animation(2.06)
	dog.advance_animation(0.4)
	# The dog appearing under a parked cursor isn't a nose touch.
	var parked := Companion.project(dog.actor.nose, dog.camera)
	for i in 36:
		point(dog, parked)
	assert(dog.companion.reply == Reply.NONE and is_zero_approx(dog.report_until))
	dog.free()
	pass


## Route the same mouse path through the actual overlay. A GUI drag and an
## inactive application must not count as petting or leave a stale stroke.
static func shiba_passive_overlay_test() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1024, 720)
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	var button := Button.new()
	button.size = view.size
	view.add_child(button)
	var dog := preload("ShibaInteractionTest.gd").create_dog(view)
	dog._process(1.32)
	var move := InputEventMouseMotion.new()
	var start := dog.screen.position + dog.face*dog.screen.size
	for phase in 3:
		if phase == 0:
			dog.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		elif phase == 1:
			dog.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
			button.force_drag("text", null)
			assert(view.gui_is_dragging())
		else:
			view.gui_cancel_drag()
		for i in 65:
			move.position = start + Vector2(-78.0*cos(i*0.105), -61.0)
			view.push_input(move, true)
			dog._process(STEP)
		assert(dog.companion.reply == (Reply.NUZZLE if phase == 2 else Reply.NONE))
		if phase == 1:
			assert(dog.screen.modulate.a < 0.2 and dog.navigation.trip == Shiba3D.Trip.NONE)
		else:
			assert(is_equal_approx(dog.screen.modulate.a, 1.0))
	var click := InputEventMouseButton.new()
	click.position = move.position
	click.button_index = MOUSE_BUTTON_LEFT
	for down: bool in [true, false]:
		click.pressed = down
		view.push_input(click, true)
		assert(button.button_pressed == down)
	view.free()
	pass
