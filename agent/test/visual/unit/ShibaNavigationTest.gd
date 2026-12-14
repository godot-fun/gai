extends RefCounted

const Fixtures := preload("ShibaInteractionTest.gd")
const Motion := Shiba3D.Motion
const Navigation := Shiba3D.Navigation
const Action := Motion.Action
const Trip := Navigation.Trip
const Phase := Navigation.Phase


static func shiba_inverse_route_test() -> void:
	var motion := Motion.new()
	for distance: float in [0.1, 1.8, 2.06, 4.4, 20.0]:
		motion.travel = distance
		for i in 101:
			var x := i/100.0
			for right: bool in [false, true]:
				motion.patrol = Navigation.phase_at(motion, x, right)
				assert(absf(Navigation.position(motion)-x) < 0.00001)
				assert(motion.route(motion.patrol).y*(1 if right else -1) >= -0.00001)
	pass


static func shiba_queued_route_test() -> void:
	var dog := Fixtures.create_dog()
	dog.navigation.begin(dog.motion, Trip.WORK, 0.35)
	dog.motion.play(Action.RUN)
	dog.advance_patrol(2.0)
	var position := dog.screen.position
	dog.on_agent_end(1, "")
	dog.on_agent_start(2)
	dog.set_visual_visible(true, false)
	assert(dog.screen.position == position and dog.navigation.trip == Trip.NONE)
	assert(dog.navigation.visits == 1 and is_equal_approx(dog.navigation.previous, 0.35))
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_look_then_explore_test() -> void:
	var dog := Fixtures.create_dog()
	dog.navigation.rng.seed = 27
	for i in 335:
		dog.advance_animation(1.0/60)
	assert(dog.navigation.phase == Phase.NOTICE and dog.navigation.trip == Trip.EXPLORE)
	var pose := dog.navigation.compose(dog.motion.frame, dog.motion)
	assert(pose.glance.x < -0.03 and dog.motion.action == Action.SIT)
	for i in 260:
		dog.advance_animation(1.0/60)
	assert(dog.navigation.phase == Phase.INSPECT and dog.motion.action == Action.STAND)
	assert(dog.screen.position.x <= Margin.ma_4 + 1.0)
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	assert(dog.motion.action == Action.SPEAK and dog.navigation.trip == Trip.NONE)
	dog.free()
	pass


static func shiba_protect_input_test() -> void:
	var dog := Fixtures.create_dog()
	dog.advance_animation(2.5)
	dog.reserve_space(dog.screen.get_rect().get_center(), 5.0)
	for i in 156:
		dog.advance_animation(1.0/60)
	assert(dog.navigation.trip == Trip.YIELD and not dog.navigation.blocked(Navigation.position(dog.motion)))
	dog.on_tool_execution_start(1, "read", ReadTool.NAME, {})
	assert(dog.director.focus != null and dog.navigation.trip == Trip.WORK)
	for i in 240:
		dog.advance_animation(1.0/60)
	assert(not dog.navigation.avoid.is_finite())
	dog.free()
	pass


## With no room to walk away, scrolling over the sticker should still
## reveal the text. Preserve the run's own fade and ignore distant input.
static func shiba_scroll_clearance_test() -> void:
	var dog := Fixtures.create_dog()
	dog.size = Vector2(256, 480)
	dog.fit_patrol(true)
	dog.set_process(true)
	dog.modulate.a = 0.7
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.position = Vector2(12, 12)
	dog._input(wheel)
	dog.advance_animation(0.2)
	assert(dog.travel == 0.0 and dog.screen.modulate.a == 1.0)
	wheel.position = dog.screen.position + dog.bubble.bounds.get_center()
	dog._input(wheel)
	dog.advance_animation(0.12)
	assert(dog.screen.modulate.a < 0.2 and is_equal_approx(dog.modulate.a, 0.7))
	for layer: CanvasItem in [dog.environment, dog.garden, dog.story]:
		assert(layer.modulate.a == dog.screen.modulate.a)
	dog.advance_animation(0.52)
	assert(dog.screen.modulate.a == 1.0 and is_equal_approx(dog.modulate.a, 0.7))
	dog.free()
	pass


static func shiba_work_stops_test() -> void:
	var dog := Fixtures.create_dog()
	dog.size = Vector2(1610, 720)
	dog.fit_patrol(true)
	dog.navigation.rng.seed = 816
	dog.on_tool_execution_start(1, "run", BashTool.NAME, {})
	var last := dog.screen.position.x
	var rests := 0
	var interior := false
	for i in 30*60:
		dog.advance_animation(1.0/60)
		assert(absf(dog.screen.position.x - last) <= 6.5)
		last = dog.screen.position.x
		assert(dog.bubble.cue == "command")
		if dog.navigation.phase == Phase.INSPECT and dog.navigation.age > 0.4:
			rests += 1
			var x := Navigation.position(dog.motion)
			assert(absf(x - dog.navigation.goal) < 0.012)
			interior = interior or (x > 0.05 and x < 0.95)
			assert(is_zero_approx(dog.navigation.rate))
	assert(rests > 60 and interior)
	dog.free()
	pass


static func shiba_stalled_stride_test() -> void:
	var dog := Fixtures.create_dog()
	for goal: float in [0.34, 1.0, 0.0, 0.65]:
		dog.navigation.begin(dog.motion, Trip.WORK, goal)
		dog.motion.play(Action.RUN)
		dog.advance_patrol(0.09)
		dog.advance_patrol(2.0)
		assert(absf(Navigation.position(dog.motion) - goal) < 0.0001)
		assert(is_zero_approx(dog.navigation.rate) and dog.navigation.phase == Phase.INSPECT)
	dog.free()
	pass


static func shiba_crowded_route_test() -> void:
	var dog := Fixtures.create_dog()
	dog.advance_animation(2.5)
	dog.navigation.reserve(0.5, 0.68, 4.0)
	var home := dog.screen.position
	for i in 120:
		dog.advance_animation(1.0/60)
		assert(dog.navigation.trip == Trip.NONE and home == dog.screen.position)
	dog.on_tool_execution_start(1, "read", ReadTool.NAME, {})
	dog.advance_animation(0.15)
	assert(dog.navigation.phase == Phase.INSPECT)
	dog.navigation.avoid = Vector2.INF
	dog.on_tool_execution_start(1, "run", BashTool.NAME, {})
	assert(dog.motion.action == Action.RUN and dog.navigation.phase == Phase.TRAVEL)
	dog.free()
	pass


static func shiba_collapsed_canvas_test() -> void:
	var dog := Fixtures.create_dog()
	dog.size = Vector2(64, 52)
	dog.set_visual_visible(true, false)
	assert(not dog.is_processing() and not dog.screen.visible and not dog.environment.visible)
	dog.size = Vector2(1234, 720)
	assert(dog.is_processing() and dog.screen.visible and dog.story.visible and dog.garden.visible)
	assert(dog.stage.size.x == Shiba3D.DISPLAY_EDGE*Shiba3D.SUPERSAMPLING)
	dog.on_tool_execution_start(1, "read", ReadTool.NAME, {})
	dog.advance_animation(0.28)
	assert(dog.motion.action == Action.WALK and dog.screen.position.x < dog.size.x - dog.screen.size.x - Margin.ma_4)
	dog.free()
	pass
