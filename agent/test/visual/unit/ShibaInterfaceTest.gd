extends RefCounted

const Fixtures := preload("ShibaInteractionTest.gd")
const Action := Shiba3D.Action
const Phase := Shiba3D.Hunt.Phase
const Place := Shiba3D.Desk.Place
const Touch := Shiba3D.Companion.Touch
const STEP := 1.0/60.0


static func ready_dog() -> Shiba3D:
	var dog := Fixtures.create_dog()
	dog.environment.automatic = false
	dog.actor.behavior.automatic = false
	dog.actor.idle.reset(421)
	dog.actor.idle.next_at = INF
	dog.actor.idle.blink_at = INF
	dog.director.activity(Action.SIT)
	dog.advance_animation(1.55)
	dog.advance_animation(0.48)
	return dog


static func tick(dog: Shiba3D, frames: int) -> void:
	for i in frames:
		dog.advance_animation(STEP)
	pass


static func shiba_on_rim_test() -> void:
	var dog := ready_dog()
	var desk := dog.desk
	var route := dog.patrol_rect
	var stage := dog.stage.size
	desk.ledge = Rect2(84, 514, 822, 136)
	desk.caret = Vector2(164, 567)
	for i in 44:
		desk.typed()
		dog.advance_animation(STEP)
	assert(desk.place == Place.RIM and desk.weight == 1.0 and desk.gaze.x < -0.7)
	assert(not dog.actor.ground.visible and dog.patrol_rect == route)
	assert(absf(dog.screen.position.y + dog.screen.size.y*desk.RIM-desk.ledge.position.y) < 1.0)
	var chin := dog.actor.head.position.y
	var looking := desk.resting.glance.x
	for i in 2:
		var paw := dog.environment.project(dog.actor.paws[i].global_position, dog.camera)
		assert(absf(paw.y-desk.ledge.position.y) < dog.screen.size.y*0.049)
	desk.caret = Vector2(765, 601)
	tick(dog, 3)
	assert(desk.gaze.x > desk.neck.x)
	tick(dog, 52)
	assert(dog.actor.head.position.y > chin+0.14 and desk.resting.glance.x > looking)
	desk.typed()
	desk.ledge.position.y -= 78
	tick(dog, 28)
	assert(desk.side < 0.0 and dog.screen.get_rect().end.x < desk.caret.x)
	assert(dog.actor.head.position.y < chin+0.05 and dog.stage.size == stage)
	tick(dog, 208)
	assert(desk.place == Place.NONE and dog.screen.get_rect() == route and dog.actor.ground.visible)
	dog.free()
	pass


static func shiba_yield_modes_test() -> void:
	var dog := ready_dog()
	var point := dog.screen.get_rect().get_center()
	for i in 72:
		dog.make_room(point, 1.4, true)
		dog.advance_animation(STEP)
	assert(dog.desk.duck > 0.95 and dog.desk.place == Place.NONE)
	assert(dog.screen.modulate.a < 0.2 and dog.navigation.trip == Shiba3D.Trip.NONE)
	tick(dog, 62)
	assert(not dog.desk.active())
	for i in 3:
		dog.make_room(point, 1.1)
		tick(dog, 9)
		if i < 2:
			assert(dog.desk.place == Place.NONE)
	tick(dog, 44)
	assert(dog.desk.place == Place.CORNER and dog.desk.weight == 1.0)
	assert(not dog.screen.get_rect().has_point(point))
	assert(dog.screen.size.x < dog.patrol_rect.size.x*0.5 and dog.screen.modulate.a > 0.9)
	tick(dog, 61)
	assert(absf(dog.desk.frame.look.z - dog.motion.frame.look.z) > 0.13)
	tick(dog, 69)
	assert(not dog.desk.active() and dog.screen.get_rect() == dog.patrol_rect)
	dog.free()
	pass


static func shiba_compact_editor_and_priority_test() -> void:
	var dog := ready_dog()
	var desk := dog.desk
	desk.ledge = Rect2(67, 488, 175, 95)
	desk.typed()
	tick(dog, 36)
	assert(not desk.active())
	desk.ledge.size.x = 844
	desk.caret = Vector2(179, 507)
	desk.typed()
	tick(dog, 38)
	dog.on_message_update(1, "Hello", OpenAiClient.STREAM_KIND_CONTENT)
	tick(dog, 12)
	assert(desk.weight == 1.0 and desk.frame.speech > 0.0 and dog.bubble.cue == "reply")
	dog.on_tool_execution_start(1, "edit", WriteTool.NAME, {})
	tick(dog, 18)
	assert(not desk.active() and dog.motion.action == Action.DIG and dog.bubble.cue == "write")
	assert(dog.actor.ground.visible and dog.screen.get_rect() == dog.patrol_rect)
	dog.free()
	pass


static func shiba_holds_caption_test() -> void:
	var words := Translation.new()
	words.locale = TranslationServer.get_locale()
	words.add_message("agent.visuals.shiba.progress", "%d / %d")
	words.add_message("agent.visuals.shiba.wait", "Waiting")
	TranslationServer.add_translation(words)
	var dog := ready_dog()
	dog.report_until = dog.elapsed+1.5
	tick(dog, 26)
	var badge := dog.bubble
	assert(badge.holding and badge.grip == 1.0 and badge.title == "1 / 0")
	assert(is_zero_approx(badge.tail.y) and badge.bounds.get_center().y > 0.6*dog.screen.size.y)
	for i in 2:
		assert(dog.actor.paws[i].position.y > 0.42)
		assert(is_zero_approx(dog.motion.frame.paws[i].y))
	dog.on_tool_execution_start(1, "read", ReadTool.NAME, {})
	tick(dog, 18)
	assert(not badge.holding and badge.grip == 0.0 and dog.director.focus != null)
	assert(badge.bounds.end.y < dog.face.y*dog.screen.size.y)
	dog.size = Vector2(118, 270)
	dog.advance_animation(STEP)
	assert(badge.title.is_empty() and not badge.holding)
	dog.free()
	TranslationServer.remove_translation(words)
	pass


## Use absolute points so a moving dog does not manufacture a second gesture.
static func sweep(dog: Shiba3D, seconds: float, side: float = -1.0, fps: int = 60) -> void:
	var center := dog.screen.get_rect().get_center()
	for i in roundi(seconds*fps):
		var point := center + dog.screen.size*Vector2(side*(0.417+0.30*i/fps), 0.26)
		dog.observe_pointer(point.round()-dog.screen.position, 1.0/fps)
		dog.advance_animation(1.0/fps)
	pass


static func shiba_pounce_test() -> void:
	for side: float in [-1.0, 1.0]:
		var dog := ready_dog()
		if side > 0.0:
			dog.motion.patrol = dog.motion.half_route()
			dog.place_on_route(-dog.motion.travel)
		var origin := dog.screen.position
		sweep(dog, 1.12, side, 30 if side > 0.0 else 120)
		assert(dog.hunt.phase == Phase.POUNCE and dog.hunt.frame.lift > 0.13)
		assert((dog.screen.position.x-origin.x)*side > 25.0)
		dog.size.x -= 219.0
		tick(dog, 35)
		assert(Rect2(Vector2.ZERO, dog.size).encloses(dog.screen.get_rect()))
		assert(dog.hunt.target.sniff > 0.8 and dog.hunt.target.lift == 0.0)
		var landing := dog.screen.position
		tick(dog, 90)
		assert(dog.hunt.phase == Phase.NONE and dog.screen.position == landing)
		assert(dog.hunt.cooldown > 0.0 and not dog.motion.interacting)
		dog.free()
	pass


static func shiba_sweep_interruption_test() -> void:
	var dog := ready_dog()
	var origin := dog.screen.position
	for i in 2:
		sweep(dog, 0.56)
		assert(dog.hunt.phase == Phase.STALK)
		if i == 0:
			dog.observe_pointer(Vector2(-0.44, 0.51)*dog.screen.size, STEP)
			tick(dog, 15)
			assert(dog.hunt.phase == Phase.LOST and dog.screen.position == origin)
			tick(dog, 193)
		else:
			dog.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
			tick(dog, 2)
			assert(dog.hunt.phase == Phase.NONE and dog.motion.action == Action.SPEAK)
	dog.free()
	pass


static func shiba_no_false_pounce_test() -> void:
	var dog := ready_dog()
	var parked := Vector2(-0.12, 0.75)*dog.screen.size
	for i in 90:
		dog.observe_pointer(parked, STEP)
		dog.advance_animation(STEP)
	assert(dog.hunt.phase == Phase.NONE)
	for i in 30:
		dog.observe_pointer(parked+Vector2(140.0*cos(i*0.7), 0), STEP)
		dog.advance_animation(STEP)
		assert(dog.hunt.phase == Phase.NONE)
	dog.on_tool_execution_start(1, "write", WriteTool.NAME, {})
	sweep(dog, 1.05)
	assert(dog.motion.action == Action.DIG and not dog.motion.interacting)
	assert(dog.hunt.phase == Phase.NONE)
	dog.free()
	pass


static func shiba_flick_rates_test() -> void:
	for fps: int in [24, 60, 144]:
		var dog := ready_dog()
		var dt := 1.0/fps
		for i in ceili(0.73*fps):
			var t := dt*i
			var x := 0.08-0.27*minf(t, 0.55)-0.31*smoothstep(0.55, 0.61, t)
			dog.observe_pointer((Vector2(x, 0.71)*dog.screen.size).round(), dt)
			dog.advance_animation(dt)
		assert(dog.hunt.phase == Phase.LOST and dog.accents.puzzled < 0.0)
		dog.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		tick(dog, 1)
		assert(dog.hunt.phase == Phase.NONE and is_zero_approx(dog.accents.puzzled))
		dog.free()
	pass


static func shiba_pair_pounce_test() -> void:
	var solo := ready_dog()
	tick(solo, 99)
	sweep(solo, 1.08)
	var destination := solo.hunt.destination
	solo.free()

	var dog := ready_dog()
	dog.show_pair(Shiba3D.Pair.Act.NOSE)
	tick(dog, 99)
	assert(dog.pair.act == Shiba3D.Pair.Act.NOSE)
	sweep(dog, 1.08)
	assert(dog.hunt.phase == Phase.POUNCE and is_equal_approx(dog.hunt.destination, destination))
	for frame in ceili(Shiba3D.Hunt.FINISH/STEP):
		if dog.pair != null:
			assert(dog.pair.act == Shiba3D.Pair.Act.LEAVE)
			assert(not dog.screen.get_rect().intersects(dog.pair.partner.get_rect()))
		dog.advance_animation(STEP)
	assert(dog.pair == null and dog.hunt.phase == Phase.NONE)
	dog.free()
	pass


static func shiba_pair_perch_test() -> void:
	var dog := preload("ShibaEdgeTest.gd").enter(3, false)
	dog.size = Vector2(1024, 720)
	tick(dog, 335)
	assert(dog.pair.act == Shiba3D.Pair.Act.NOSE)
	dog.desk.ledge = Rect2(66, 570, 810, 66)
	dog.desk.caret = Vector2(425, 602)
	dog.desk.typed()
	for frame in 160:
		if frame == 48:
			assert(dog.desk.place == Place.RIM)
			dog.desk.clear()
		dog.advance_animation(STEP)
		if dog.pair != null:
			assert(dog.pair.act == Shiba3D.Pair.Act.LEAVE)
			assert(not dog.screen.get_rect().intersects(dog.pair.partner.get_rect()))
	assert(dog.pair == null and dog.desk.place == Place.NONE)
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_touch_zones_test() -> void:
	var dog := ready_dog()
	var c := dog.companion
	var ear := Shiba3D.Companion.project(dog.actor.ears[1], dog.camera)
	var chest := Shiba3D.Companion.project(dog.actor.chest, dog.camera)
	assert(Shiba3D.Companion.region(ear, dog.actor, dog.camera, true) == Touch.EAR)
	assert(Shiba3D.Companion.region(dog.face+Vector2(0, 0.16), dog.actor, dog.camera, true) == Touch.CHIN)
	assert(Shiba3D.Companion.region(dog.face+Vector2(0.164, 0.05), dog.actor, dog.camera, true) == Touch.CHEEK)
	assert(Shiba3D.Companion.region(chest+Vector2(0, 0.06), dog.actor, dog.camera, true) == Touch.BELLY)
	assert(Shiba3D.Companion.region(chest+Vector2(0.11, 0.05), dog.actor, dog.camera, true) == Touch.HAUNCH)
	for touch: Touch in [Touch.EAR, Touch.CHEEK, Touch.CHIN, Touch.BELLY, Touch.TAIL]:
		c.respond(c.Reply.NUZZLE)
		c.touch = touch
		c.since_stroke = 0.0
		tick(dog, 13)
		match touch:
			Touch.EAR: assert(c.frame.ear_bias > 0.39)
			Touch.CHEEK: assert(dog.actor.muzzle.position.x < -0.024)
			Touch.CHIN: assert(c.frame.look.x < -0.31)
			Touch.BELLY: assert(c.frame.roll > 0.95 and c.frame.paws[3].y > 0.0)
			Touch.TAIL:
				tick(dog, 20)
				assert(c.frame.look.y > 0.68)
	assert(dog.motion.frame.roll == 0.0 and dog.motion.frame.cheek == 0.0)
	dog.free()
	pass
