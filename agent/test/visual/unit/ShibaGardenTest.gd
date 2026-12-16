extends RefCounted

const Garden := Shiba3D.Garden
const Mind := Shiba3D.Mind
const Fixtures := preload("ShibaInteractionTest.gd")


static func shiba_run_history_test() -> void:
	var first := Fixtures.create_dog()
	first.motion.patrol = first.motion.half_route()
	Mind.total_pats = 9
	first.on_agent_end(1, "")
	first.on_agent_end(1, "")
	first.free()
	assert(Mind.completed == 1 and Mind.home == 0.0)
	var next := Fixtures.mount_dog()
	next.on_agent_start(2)
	assert(next.garden.flowers == 1 and next.screen.position.x == Margin.ma_4)
	assert(next.mind.fondness > 0.4)
	next.mind.greet(Mind.last_visit + 86400.0)
	assert(next.mind.excitement > 0.6)
	next.on_agent_end(2, "Stop.")
	assert(Mind.completed == 1 and not next.garden.growing)
	next.free()
	Fixtures.reset_history()
	pass


static func shiba_garden_position_test() -> void:
	var garden := Garden.new()
	garden.show_flowers(16)
	var bounds := Vector2(1440, 720)
	var screen := Rect2(840, 72, 576, 576)
	garden.advance(0.5, screen, bounds)
	assert(garden.visible_count == Garden.MAX_FLOWERS and garden.alpha > 0.99)
	var planted := garden.plot
	screen.position.x -= 100.0
	garden.advance(0.1, screen, bounds)
	assert(garden.plot == planted and garden.alpha < 0.25)
	garden.advance(0.1, Rect2(12,12,86,86), Vector2(110,110))
	assert(garden.plot != planted and garden.visible_count <= 2)
	garden.show_flowers(0)
	garden.advance(0.1, screen, bounds)
	assert(is_zero_approx(garden.alpha))
	garden.free()
	pass


static func shiba_flower_clearance_test() -> void:
	var garden := Garden.new()
	for edge: int in [80, 128, 159, 160, 216, 576]:
		var bounds := Vector2.ONE*(edge + 2*Margin.ma_4)
		for count in range(1, Garden.MAX_FLOWERS+2):
			garden.show_flowers(count)
			garden.advance(0.45, Rect2(Vector2.ONE*Margin.ma_4, Vector2.ONE*edge), bounds)
			assert(garden.visible_count > 0 and garden.visible_count <= count and garden.alpha > 0.9)
			var flower := garden.flower_base(0)
			assert(flower.x - garden.unit*Garden.HALF_WIDTH >= 2.99)
			assert(garden.flower_base(garden.visible_count-1).x >= flower.x)
	garden.free()
	pass


static func shiba_seed_handoff_test() -> void:
	var dog := Fixtures.create_dog()
	dog.director.diffs[1] = 3
	dog.on_agent_end(1, "")
	var flew := false
	for i in 107:
		dog.advance_animation(1.0/30)
		if dog.garden.seed_layer.visible:
			flew = true
			assert(dog.letter.visible and is_zero_approx(dog.motion.frame.grip))
			assert(dog.garden.seal.is_finite() and is_zero_approx(dog.garden.growth))
		if dog.garden.growth > 0.0:
			assert(flew and not dog.garden.seed_layer.visible)
	assert(dog.garden.growth == 1.0 and dog.garden.flowers == 1)
	dog.on_agent_start(2)
	assert(not dog.garden.seed_layer.visible and not dog.garden.growing)
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_garden_lifecycle_test() -> void:
	for msg: String in ["", "Stop.", "connection failure"]:
		var dog := Fixtures.create_dog()
		dog.on_agent_end(1, msg)
		dog.advance_animation(0.8)
		assert(dog.garden.flowers == (1 if msg.is_empty() else 0))
		dog.on_agent_start(2)
		dog.on_turn_start(2)
		dog.on_agent_end(2, "")
		assert(dog.garden.flowers == (2 if msg.is_empty() else 1))
		dog.free()
	pass


static func shiba_garden_greeting_test() -> void:
	var dog := Fixtures.create_dog()
	dog.advance_animation(0.5)
	assert(is_zero_approx(dog.garden.alpha))
	dog.on_agent_end(1, "")
	dog.advance_animation(1.0)
	assert(dog.garden.growing and dog.garden.alpha > 0.99)
	dog.on_agent_start(2)
	dog.advance_animation(0.5)
	assert(not dog.garden.growing and dog.garden.alpha > 0.99)
	dog.advance_animation(2.5)
	assert(is_zero_approx(dog.garden.alpha))
	dog.free()
	Fixtures.reset_history()
	pass
