extends RefCounted

const Fixtures := preload("ShibaInteractionTest.gd")
const Edge := Shiba3D.Edge
const Kind := Edge.Kind
const Motion := Shiba3D.Motion
const Action := Motion.Action
const Director := Shiba3D.Director
const Navigation := Shiba3D.Navigation
const Trip := Navigation.Trip
const Mind := Shiba3D.Mind


## Match VisualControl's order. A direct, unanimated preview keeps its
## normal greeting and does not spend a visit or enter from offscreen.
static func enter(visit: int, right: bool, visit_seed: int = 0) -> Shiba3D:
	Fixtures.reset_history()
	Mind.completed = visit
	Mind.home = 1.0 if right else 0.0
	var dog := Shiba3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	dog.set_anchors_preset(Control.PRESET_TOP_LEFT)
	dog.size = Vector2(1160, 800)
	dog.on_agent_start(1)
	# Seed 0 invites a guest. Seed 2 keeps the leader solo.
	dog.navigation.rng.seed = visit_seed
	dog.set_visual_visible(true, true)
	dog.on_turn_start(1)
	dog.set_process(false)
	dog.actor.idle.reset(23)
	dog.environment.automatic = false
	return dog


static func project(dog: Shiba3D, part: Node3D) -> Vector2:
	var uv := dog.camera.unproject_position(part.global_position)/Vector2(dog.stage.size)
	return dog.screen.position + dog.screen.size*uv


static func shiba_visit_edges_test() -> void:
	for visit in 6:
		var right := visit % 2 == 0
		var dog := enter(visit, right)
		var kind := dog.edge_act.kind
		var stage := dog.stage.size
		var route := dog.motion.patrol
		assert(kind == [Kind.SIDE, Kind.TOP, Kind.CLIMB][visit%3])
		assert(dog.actor.profile.member == Shiba3D.Profile.for_visit(visit))
		assert(dog.clip_contents and dog.screen.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(not dog.screen.get_rect().intersects(Rect2(Vector2.ZERO, dog.size)))
		dog.advance_animation(0.22)
		if kind != Kind.SIDE:
			var canvas := Rect2(Vector2.ZERO, dog.size)
			assert(canvas.has_point(project(dog, dog.actor.paws[0 if right else 1])))
			assert(not canvas.has_point(project(dog, dog.actor.paws[1 if right else 0])))
		dog.advance_animation(0.14)
		if kind != Kind.SIDE:
			for i in 2:
				var paw := project(dog, dog.actor.paws[i])
				assert(paw.y > 0.0 and paw.y < dog.size.y)
			var nose := project(dog, dog.actor.nose)
			assert(nose.y < 0.0 if kind == Kind.TOP else nose.y > dog.size.y)
		dog.advance_animation(0.89)
		assert(not dog.actor.ground.visible and not dog.bubble.visible and not dog.accents.visible)
		if kind == Kind.TOP:
			assert(is_equal_approx(dog.edge_act.sliding(), 1.0 if visit == 1 else 0.0))
		for bounds: Vector2 in [Vector2(720, 510), Vector2(168, 390), Vector2(1160, 800)]:
			dog.size = bounds
			dog.advance_animation(0.016)
			for i in 2:
				var paw := project(dog, dog.actor.paws[i])
				var distance := bounds.x-paw.x if right else paw.x
				if kind != Kind.SIDE:
					distance = paw.y if kind == Kind.TOP else bounds.y-paw.y
				assert(absf(distance - 0.03*dog.screen.size.x) < 1.0)
			assert(dog.stage.size == stage)
		dog.advance_animation(2.0)
		assert(dog.edge_act.kind == Kind.NONE and dog.actor.ground.visible and dog.accents.visible)
		assert(is_zero_approx(dog.camera.rotation.z) and dog.screen.get_rect() == dog.patrol_rect)
		assert(is_equal_approx(dog.motion.patrol, route) and Mind.completed == visit)
		dog.free()
	Fixtures.reset_history()
	pass


static func shiba_shy_peek_test() -> void:
	for right: bool in [false, true]:
		var dog := enter(3, right)
		dog.advance_animation(1.04)
		var cursor := dog.screen.position + dog.face*dog.screen.size
		for i in 6:
			dog.observe_pointer(cursor-dog.screen.position, 0.016)
			dog.advance_animation(0.016)
		assert(is_inf(dog.edge_act.caught))
		dog.observe_pointer(cursor-dog.screen.position + Vector2(7, 2), 0.016)
		var caught := dog.edge_act.caught
		assert(is_finite(caught))
		dog.advance_animation(0.29)
		var canvas := Rect2(Vector2.ZERO, dog.size)
		assert(canvas.intersection(dog.screen.get_rect()).size.x < 0.15*dog.screen.size.x)
		dog.advance_animation(0.62)
		assert(canvas.intersection(dog.screen.get_rect()).size.x > 0.54*dog.screen.size.x)
		dog.observe_pointer(dog.face*dog.screen.size, 0.016)
		assert(dog.edge_act.caught == caught and Mind.total_pats == 0 and dog.report_until == 0.0)
		dog.advance_animation(1.26)
		assert(dog.screen.get_rect() == dog.patrol_rect and dog.edge_act.kind == Kind.NONE)
		dog.free()
	Fixtures.reset_history()
	pass


static func shiba_free_paw_greeting_test() -> void:
	for visit in 4:
		var dog := enter(visit, true)
		var kind := dog.edge_act.kind
		dog.advance_animation(Edge.HOLD[kind] + Edge.FLIGHT[kind] + 0.02)
		assert(dog.actor.ground.visible and dog.bubble.cue == "hello")
		dog.advance_animation(0.44)
		assert(dog.motion.frame.wave > 0.8 and dog.actor.paws[1].position.y > 0.5)
		assert(dog.actor.paws[0].position.is_equal_approx(Motion.seated_paw(0)))
		dog.advance_animation(0.73)
		assert(dog.bubble.cue != "hello" and is_zero_approx(dog.motion.frame.wave))
		dog.free()
	Fixtures.reset_history()
	pass


static func shiba_edge_preemption_test() -> void:
	for visit in 3:
		for t: float in [0.0, 0.25, 1.15, Edge.HOLD[visit+1]+0.26]:
			var dog := enter(visit, true)
			dog.advance_animation(t)
			dog.on_tool_execution_start(1, "read", ReadTool.NAME, {})
			assert(dog.motion.action == Action.WALK and dog.director.focus != null)
			for tick in 13:
				dog.advance_animation(1.0/60)
			assert(dog.bubble.cue == "read" and dog.accents.reading.visible)
			assert(dog.edge_act.kind == Kind.NONE and dog.actor.ground.visible)
			assert(dog.screen.get_rect() == dog.patrol_rect and is_zero_approx(dog.camera.rotation.z))
			dog.free()
	Fixtures.reset_history()
	pass


static func shiba_corner_nap_test() -> void:
	for right: bool in [false, true]:
		var dog := Fixtures.create_dog()
		dog.size = Vector2(1450, 840)
		dog.fit_patrol(false)
		var stage := dog.stage.size
		var edge := dog.screen.size.x
		dog.navigation.rng.seed = 734
		dog.motion.patrol = Navigation.phase_at(dog.motion, 0.72 if right else 0.28, right)
		dog.place_on_route(dog.motion.route(dog.motion.patrol).x)
		dog.director.quiet = Director.LIE_AFTER
		dog.advance_animation(0.01)
		assert(dog.navigation.trip == Trip.REST and dog.navigation.goal == (1.0 if right else 0.0))
		for i in 240:
			dog.advance_animation(1.0/30)
			if dog.navigation.trip == Trip.REST:
				assert(dog.screen.get_rect() == dog.patrol_rect)
		assert(dog.motion.action == Action.SLEEP and dog.navigation.trip == Trip.NONE)
		assert(dog.screen.size.x < 0.65*edge and dog.stage.size == stage)
		assert(dog.screen.get_rect().end.y == dog.size.y - Margin.ma_4)
		assert(absf(Navigation.position(dog.motion) - (1.0 if right else 0.0)) < 0.01)
		var tail := dog.actor.tail
		var tuft := tail.global_transform*tail.spine[tail.STEPS]
		assert(tuft.y > 0.1 and tuft.distance_to(dog.actor.nose.global_position) < 0.74)
		dog.observe_pointer(Vector2.ZERO, 0.02)
		dog.observe_pointer(dog.face*dog.screen.size, 0.23)
		dog.advance_animation(0.23)
		var eyes := dog.actor.face.eye_open
		assert(absf(eyes.x-eyes.y) > 0.68 and dog.edge_act.rest == 1.0)
		dog.observe_pointer(Vector2.INF, 0.27)
		dog.advance_animation(0.42)
		assert(dog.motion.frame.asleep == 1.0 and not dog.bubble.visible)
		dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
		dog.advance_animation(0.42)
		assert(dog.motion.action == Action.SPEAK and dog.bubble.cue == "reply")
		assert(dog.screen.get_rect() == dog.patrol_rect and dog.screen.size.x == edge)
		dog.free()
	pass


static func shiba_reserved_corner_test() -> void:
	var dog := Fixtures.create_dog()
	dog.navigation.reserve(0.96, 0.26, 6.0)
	assert(dog.navigation.choose(dog.motion, Trip.REST) == 0.0)
	dog.navigation.reserve(0.50, 0.65, 6.0)
	assert(dog.navigation.choose(dog.motion, Trip.REST) == Navigation.position(dog.motion))
	dog.free()
	pass


static func shiba_tail_pillow_test() -> void:
	var dog := Fixtures.create_dog()
	dog.actor.behavior.automatic = false
	dog.actor.idle.automatic = false
	dog.motion.greeting_age = INF
	dog.director.quiet = Director.SLEEP_AFTER
	for member: Motion.Member in Motion.Member.values():
		dog.motion.profile = Shiba3D.Profile.new(member)
		dog.actor.apply_profile(dog.motion.profile)
		for side: float in [-1.0, 1.0]:
			dog.edge_act.side = side
			dog.edge_act.rest = 1.0
			for style in 3:
				dog.motion.rest_style = style
				dog.motion.play(Action.SLEEP, true)
				dog.advance_animation(1.8)
				var tail := dog.actor.tail
				var tip := tail.global_transform*tail.spine[tail.STEPS]
				var nose := dog.actor.nose.global_position
				assert(tip.z > nose.z and nose.y > tip.y and tip.distance_to(nose) < 0.38)
				for point in tail.spine:
					assert((tail.global_transform*point).y > 0.17)
	dog.free()
	pass
