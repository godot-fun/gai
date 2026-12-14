extends RefCounted

const Fixtures := preload("ShibaInteractionTest.gd")
const Visitor := Shiba3D.World.Visitor
const Action := Shiba3D.Action


static func shiba_climate_test() -> void:
	var world := Shiba3D.World.new()
	world.climate(21.96, 12)
	assert(world.season == 3 and world.night > 0.97)
	world.climate(8.5, 4)
	assert(world.night == 0.0 and world.season == 0)
	for hour in 24:
		world.climate(hour, 7)
		assert(world.night >= 0.0 and world.night <= 1.0 and world.season == 1)
	world.free()
	pass


static func shiba_environment_bounds_test() -> void:
	var dog := Fixtures.create_dog()
	var world := dog.environment
	world.automatic = false
	for edge in [80, 160, 576]:
		dog.size = Vector2(edge*1.6, edge + 2*Margin.ma_4)
		dog.fit_patrol(true)
		for visitor: Visitor in Visitor.values():
			if visitor == Visitor.NONE:
				continue
			world.play(visitor)
			var peak := 0.0
			for i in 110:
				dog.advance_animation(0.05)
				if world.visitor != Visitor.NONE:
					var bounds := Rect2(Vector2.ZERO,dog.size).grow(0.001-world.margin_pixels())
					assert(bounds.has_point(world.point))
					peak = maxf(peak, world.contact if visitor != Visitor.FIREFLIES else dog.actor.glow.z)
			assert(peak > 0.95)
			assert(world.visitor == Visitor.NONE and dog.actor.glow.is_zero_approx())
	dog.free()
	pass


static func shiba_environment_release_test() -> void:
	var dog := Fixtures.create_dog()
	var world := dog.environment
	world.rng.seed = 421
	dog.advance_animation(5.5)
	dog.advance_animation(0.31)
	assert(world.visitor != Visitor.NONE)
	dog.advance_animation(0.28)
	dog.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.19)
	assert(dog.motion.action == Action.SPEAK and world.visitor == Visitor.NONE)
	dog.free()
	pass


static func shiba_footprint_decay_test() -> void:
	var dog := Fixtures.create_dog()
	dog.advance_animation(6.05)
	for i in 139:
		dog.advance_animation(1.0/60)
	assert(not dog.environment.marks.is_empty())
	var old := dog.environment.marks.back() as Vector4
	dog.advance_animation(0.02)
	var anchored := false
	for mark in dog.environment.marks:
		if mark.x == old.x and mark.y == old.y and mark.w < old.w:
			anchored = true
	assert(anchored)
	dog.on_turn_start(1)
	dog.advance_animation(1.6)
	assert(dog.environment.marks.is_empty())
	dog.free()
	pass


static func shiba_seated_visitor_test() -> void:
	var dog := Fixtures.create_dog()
	dog.size = Vector2(232, 376)
	dog.environment.rng.seed = 46
	for i in 97:
		dog.advance_animation(1.0/30)
	assert(dog.motion.action == Action.SIT and is_zero_approx(dog.travel))
	assert(dog.environment.visitor != Visitor.NONE and dog.environment.opacity > 0.95)
	assert(dog.actor.idle.occupied and dog.environment.marks.is_empty())
	dog.on_tool_execution_start(1, "edit", EditTool.NAME, {})
	dog.advance_animation(0.19)
	assert(dog.motion.action == Action.DIG and dog.environment.visitor == Visitor.NONE)
	dog.free()
	pass
