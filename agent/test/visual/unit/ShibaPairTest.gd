extends RefCounted

const Fixtures := preload("ShibaInteractionTest.gd")
const Entry := preload("ShibaEdgeTest.gd")
const Pair := Shiba3D.Pair
const Act := Pair.Act
const Duet := Pair.Duet
const Action := Shiba3D.Action
const Member := Shiba3D.Member


static func advance(dog: Shiba3D, seconds: float) -> void:
	for tick in roundi(seconds*30):
		dog.advance_animation(1.0/30)
		if dog.pair != null:
			assert(not dog.screen.get_rect().intersects(dog.pair.partner.get_rect()))
	pass


static func shiba_pair_solo_draw_test() -> void:
	var dog := Entry.enter(0, true, 2)
	assert(dog.pair_after == INF)
	advance(dog, 4.5)
	assert(dog.pair == null)
	dog.size.x = 1600
	dog.on_turn_start(1)
	dog.set_visual_visible(true, false)
	dog.set_process(false)
	for tick in 300:
		dog.advance_animation(1.0/30)
		assert(dog.pair == null and dog.pair_after == INF)
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_lifetime_test() -> void:
	var dog := Entry.enter(0, true)
	assert(dog.pair_after == dog.elapsed + Pair.DELAY)
	advance(dog, 3.2)
	assert(dog.pair == null)
	advance(dog, 1.4)
	var guest := dog.pair.partner
	assert(guest.side < 0.0 and dog.pair.act == Act.ARRIVE)
	assert(guest.motion.profile.member == Member.PUPPY and guest.actor != dog.actor)
	assert(guest.actor.muzzle.mesh == dog.actor.muzzle.mesh and guest.actor.muzzle.material_override != dog.actor.muzzle.material_override)
	assert(guest.actor.tail != dog.actor.tail and guest.actor.shadow != dog.actor.shadow)
	assert(guest.mouse_filter == Control.MOUSE_FILTER_IGNORE and not guest.is_processing())
	assert(guest.stage.size.x < dog.stage.size.x and guest.stage.own_world_3d)
	dog.on_agent_start(2)
	dog.set_visual_visible(true, false)
	advance(dog, 0.1)
	assert(dog.pair.partner == guest and dog.pair.act == Act.ARRIVE and not dog.pair.occupied())
	dog.set_visual_visible(false, false)
	assert(dog.pair == null and not dog.is_processing() and not guest.is_visible_in_tree())
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_entrance_test() -> void:
	var dog := Entry.enter(1, true)
	dog.size = Vector2(1920, 800)
	dog.fit_patrol(false)
	dog.motion.patrol = dog.motion.half_route()*0.5
	dog.place_on_route(dog.motion.route(dog.motion.patrol).x)
	advance(dog, 3.3)
	var before := dog.screen.get_rect()
	for tick in 80:
		dog.advance_animation(1.0/60)
		assert(dog.screen.get_rect() == before)
		if dog.pair != null:
			assert(not before.intersects(dog.pair.partner.get_rect()))
	assert(dog.pair != null and dog.pair.act == Act.ARRIVE)
	dog.free()
	Fixtures.reset_history()
	pass


## The two views use different cameras, resolutions and body proportions.
## Measure the rendered noses and planted paws, in both directions.
static func shiba_pair_contact_test() -> void:
	for visit: int in [0, 3]:
		for right: bool in [false, true]:
			var dog := Entry.enter(visit, right)
			dog.size = Vector2(1440, 740)
			var contacts := 0
			var planted := Vector2.ZERO
			for tick in 360:
				dog.advance_animation(1.0/30)
				var pair := dog.pair
				if pair == null or pair.act != Act.NOSE or pair.age < 0.73 or pair.age > 1.45:
					continue
				var guest := pair.partner
				assert(not dog.screen.get_rect().intersects(guest.get_rect()))
				var gap := guest.project(guest.actor.nose) - Entry.project(dog, dog.actor.nose)
				var span := guest.size.x + dog.screen.size.x
				assert(absf(gap.y) < 0.05 and gap.x*pair.side > 0.039*span and gap.x*pair.side < 0.043*span)
				var paw := guest.project(guest.actor.paws[1])
				if contacts > 0:
					assert(paw.distance_to(planted) < 0.35)
				planted = paw
				contacts += 1
			assert(contacts > 18 and dog.pair == null)
			dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_imitation_test() -> void:
	var dog := Entry.enter(1, false)
	var matched := false
	var saluted := false
	for tick in 345:
		dog.advance_animation(1.0/30)
		var pair := dog.pair
		if pair == null or pair.act != Act.MIRROR:
			continue
		var a := pair.first.frame
		var b := pair.second.frame
		if pair.age > 0.78 and pair.age < 0.93:
			assert(a.look.z*b.look.z < -0.08)
			matched = true
		if pair.age > 1.82 and pair.age < 1.91:
			assert(a.paws[1].y > 0.48 and is_zero_approx(a.paws[0].y))
			assert(b.paws[0].y > 0.47 and b.paws[1].y > 0.47)
			saluted = true
	assert(matched and saluted and dog.pair == null)
	dog.free()
	Fixtures.reset_history()
	pass


## The whole rally must finish even on a wide display, without
## postponing the leader's normal nap.
static func shiba_pair_rally_test() -> void:
	var dog := Entry.enter(2, true)
	dog.size = Vector2(2560, 800)
	var launches := 0
	var phases := 0
	var previous := Vector2.ZERO
	for tick in 530:
		dog.advance_animation(1.0/30)
		var p := dog.pair
		if p == null or p.act != Act.BALL:
			continue
		assert(dog.environment.visitor == Shiba3D.World.Visitor.NONE)
		assert(p.ball.y <= p.partner.baseline - p.radius)
		if not previous.is_zero_approx():
			assert(p.ball.distance_to(previous) < p.radius*0.78)
			if p.age > Duet.PUSH+0.08 and p.age < Duet.CATCH-0.27:
				assert(p.ball.x < previous.x)
				launches += 1
			elif p.age > Duet.SEND+0.08 and p.age < Duet.RECEIVE-0.27:
				assert(p.ball.x > previous.x)
				launches += 1
		if p.age > Duet.CATCH+0.08 and p.age < Duet.SEND-0.25:
			var foot := p.partner.project(p.partner.actor.paws[Duet.near_paw(-p.side)])
			assert(foot.distance_to(p.ball) < p.radius*2.4 and foot.y < p.ball.y)
			phases += 1
		previous = p.ball
	assert(launches > 28 and phases > 13 and dog.pair == null)
	assert(dog.director.quiet > Shiba3D.Director.LIE_AFTER)
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_work_priority_test() -> void:
	var dog := Entry.enter(0, true)
	for tick in 360:
		dog.advance_animation(1.0/30)
		if dog.pair != null and dog.pair.act == Act.NOSE and dog.pair.age > 0.9:
			break
	var pair := dog.pair
	assert(pair.act == Act.NOSE)
	var guest := pair.partner
	var nose := guest.project(guest.actor.nose)
	dog.on_tool_execution_start(1, "file", ReadTool.NAME, {})
	assert(dog.motion.action == Action.WALK and dog.director.jobs.size() == 1)
	dog.advance_animation(1.0/60)
	assert(pair.act == Act.LEAVE and pair.release > 0.0 and dog.bubble.cue == "read")
	for tick in 20:
		var point := guest.project(guest.actor.nose)
		assert(point.distance_to(nose) < 0.07*guest.size.x)
		nose = point
		dog.advance_animation(1.0/60)
	advance(dog, Pair.Partner.MAX_RUN)
	assert(dog.pair == null and not Rect2(Vector2.ZERO, dog.size).intersects(guest.get_rect()))
	assert(dog.director.calls == 1 and dog.director.turns == 1 and guest.motion.work == Shiba3D.Motion.Work.NONE)
	dog.free()
	Fixtures.reset_history()
	pass


## Each appearance gets just one gesture, even if the leader stays
## on screen through a nap, a reply and another turn.
static func shiba_single_visit_test() -> void:
	for visit in 4:
		var right := visit % 2 == 0
		var dog := Entry.enter(visit, right)
		dog.size = Vector2(1280, 720)
		var canvas := Rect2(Vector2.ZERO, dog.size)
		var sequence: Array[Act] = []
		var guest: Pair.Partner = null
		var host := Rect2()
		var clipped := false
		var last := INF
		for tick in 390:
			dog.advance_animation(1.0/30)
			var pair := dog.pair
			if pair == null:
				continue
			if guest == null:
				guest = pair.partner
				host = dog.screen.get_rect()
				assert(guest.actor.profile.coat_color != dog.actor.profile.coat_color)
				assert(guest.inset < guest.size.x*0.1 and guest.side == (-1.0 if right else 1.0))
			assert(guest == pair.partner and guest.visible and pair.modulate.a == 1.0)
			assert(host == dog.screen.get_rect() and not host.intersects(guest.get_rect()))
			assert(dog.travel == dog.size.x-2*Margin.ma_4-dog.display_edge)
			if sequence.is_empty() or sequence.back() != pair.act:
				sequence.append(pair.act)
			if pair.act == Act.LEAVE:
				assert(guest.motion.action == Action.RUN and guest.inset <= last)
				clipped = clipped or (canvas.intersects(guest.get_rect()) and not canvas.encloses(guest.get_rect()))
				last = guest.inset
			elif pair.act in Pair.GAMES:
				assert(canvas.encloses(guest.get_rect()) and guest.motion.action == Action.STAND)
		assert(sequence == [Act.ARRIVE, Pair.GAMES[visit%Pair.GAMES.size()], Act.LEAVE])
		assert(clipped and not canvas.intersects(guest.get_rect()))
		assert(dog.pair == null and dog.pair_after == INF)
		advance(dog, 6.0)
		assert(dog.motion.action == Action.SLEEP and dog.pair == null)
		dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
		advance(dog, 0.7)
		assert(dog.bubble.cue == "reply" and dog.pair == null)
		dog.on_turn_start(1)
		advance(dog, 5.0)
		assert(dog.pair == null)
		dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_waits_for_space_and_idle_test() -> void:
	var dog := Entry.enter(0, true)
	dog.size = Vector2(650, 740)
	advance(dog, 4.1)
	assert(dog.pair == null and dog.screen.size.x == dog.display_edge)
	dog.on_tool_execution_start(1, "file", ReadTool.NAME, {})
	dog.size = Vector2(1320, 740)
	advance(dog, 4.0)
	assert(dog.pair == null and dog.director.focus != null)
	dog.on_tool_execution_end(1, "file", ReadTool.NAME, AgentToolResult.ok("ok"))
	advance(dog, 0.3)
	assert(dog.pair == null and dog.motion.action == Action.NOD)
	advance(dog, 1.6)
	assert(dog.pair != null and dog.pair.act == Act.ARRIVE)
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_short_lane_test() -> void:
	var dog := Entry.enter(2, true)
	dog.size = Vector2(952, 720)
	dog.fit_patrol(false)
	dog.motion.patrol = dog.motion.half_route()*0.5
	dog.place_on_route(dog.motion.route(dog.motion.patrol).x)
	var before := dog.patrol_rect
	advance(dog, 5.6)
	assert(dog.pair.act == Act.MIRROR and dog.pair.ball.is_zero_approx())
	assert(dog.screen.get_rect() == before and dog.pair.partner.size.x < 0.5*dog.display_edge)
	dog.size = Vector2(456, 630)
	advance(dog, 1.5)
	assert(dog.pair == null and dog.screen.visible)
	dog.size = Vector2(1200, 660)
	advance(dog, 2.0)
	assert(dog.pair == null and dog.screen.size.x == dog.display_edge)
	dog.free()
	Fixtures.reset_history()
	pass


## A work run toward the incoming guest takes the very same route as
## a solo run. Do not swap sides or reserve part of the screen.
static func shiba_pair_passing_test() -> void:
	for right: bool in [false, true]:
		var dog := Entry.enter(1, right)
		dog.size = Vector2(1320, 740)
		advance(dog, 4.8)
		assert(dog.pair.act == Act.ARRIVE)
		var guest := dog.pair.partner
		var goal := 0.0 if right else 1.0
		dog.on_tool_execution_start(1, "run", BashTool.NAME, {})
		dog.navigation.begin(dog.motion, Shiba3D.Trip.WORK, goal)
		for tick in 240:
			dog.advance_animation(1.0/30)
			if dog.pair != null:
				assert(dog.pair.act in [Act.ARRIVE, Act.LEAVE] and dog.pair.partner == guest)
				assert(not dog.pair.occupied())
				assert(not dog.screen.get_rect().intersects(guest.get_rect()))
			if dog.navigation.phase == Shiba3D.Navigation.Phase.INSPECT and dog.navigation.rate == 0.0:
				break
		assert(dog.pair == null and absf(Shiba3D.Navigation.position(dog.motion)-goal) < 0.001)
		assert(dog.travel == dog.size.x-2*Margin.ma_4-dog.display_edge)
		dog.free()
	Fixtures.reset_history()
	pass


## Reproduce a reply or tool starting while only the nose is on screen.
## A brief interruption may clear in time for the planned encounter.
static func shiba_pair_committed_entrance_test() -> void:
	for event: String in ["reply", "brief", "read", "write", "hover", "finish"]:
		var dog := Entry.enter(0, event != "hover")
		dog.size = Vector2(1440, 820)
		advance(dog, 3.7)
		var guest := dog.pair.partner
		var canvas := Rect2(Vector2.ZERO, dog.size)
		assert(guest.inset > 0.0 and guest.inset < guest.size.x)
		match event:
			"brief": dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
			"read": dog.on_tool_execution_start(1, "read", ReadTool.NAME, {})
			"write": dog.on_tool_execution_start(1, "write", WriteTool.NAME, {})
			"finish": dog.on_agent_end(1, "")
		var peak := 0.0
		var landed := false
		var met := false
		var frames := 0
		while dog.pair != null and frames < 600:
			if event == "reply" and frames % 6 == 0:
				dog.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
			if event == "hover":
				dog.motion.attention = 0.8
			dog.advance_animation(1.0/60)
			frames += 1
			assert(not dog.screen.get_rect().intersects(guest.get_rect()))
			if dog.pair == null:
				break
			if dog.pair.act == Act.ARRIVE and canvas.encloses(guest.get_rect()):
				peak = maxf(peak, guest.motion.frame.lift)
				landed = landed or (peak > 0.32 and guest.motion.action == Action.STAND)
			met = met or dog.pair.act == Act.NOSE
		assert(landed and met == (event == "brief"))
		assert(dog.pair == null and not canvas.intersects(guest.get_rect()))
		if event == "finish":
			assert(frames/60.0 < Shiba3D.Motion.CHEER_SECONDS + 0.18)
		dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_ball_interruption_test() -> void:
	var dog := Entry.enter(2, false)
	advance(dog, 6.6)
	assert(dog.pair.act == Act.BALL and not dog.pair.ball.is_zero_approx())
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	advance(dog, 0.1)
	assert(dog.pair.act == Act.LEAVE and dog.pair.ball.is_zero_approx())
	assert(dog.motion.action == Action.SPEAK)
	advance(dog, Pair.Partner.MAX_RUN)
	assert(dog.pair == null)
	dog.free()
	Fixtures.reset_history()
	pass


static func shiba_pair_clear_text_test() -> void:
	var dog := Entry.enter(0, true)
	advance(dog, 6.0)
	assert(dog.pair.act == Act.NOSE)
	var before := dog.screen.get_rect()
	var point := dog.pair.partner.get_rect().get_center()
	dog.make_room(point, 1.0)
	advance(dog, 0.2)
	assert(dog.pair.act == Act.LEAVE and dog.pair.modulate.a < 0.2)
	assert(dog.screen.modulate.a == 1.0 and dog.screen.get_rect() == before and not dog.desk.active())
	advance(dog, Pair.Partner.MAX_RUN)
	assert(dog.pair == null and dog.screen.get_rect() == before)
	dog.free()
	Fixtures.reset_history()
	pass


## A cancellation can come both during the gesture and mid-stride.
## Keep the original farewell duration even on a wide display.
static func shiba_pair_farewell_test() -> void:
	for departing: bool in [false, true]:
		var dog := Entry.enter(0, departing)
		dog.size = Vector2(1920, 1080)
		advance(dog, 9.4 if departing else 7.4)
		var pair := dog.pair
		assert(pair.act == (Act.LEAVE if departing else Act.NOSE))
		var guest := pair.partner
		var age := pair.age
		var inset := guest.inset
		dog.on_agent_end(1, "Stop.")
		assert(pair.act == Act.LEAVE and pair.age == (age if departing else 0.0))
		assert(dog.motion.action == Action.LIE and guest.inset == inset)
		advance(dog, 1.1)
		assert(dog.pair == null and not Rect2(Vector2.ZERO, dog.size).intersects(guest.get_rect()))
		dog.free()
	Fixtures.reset_history()
	pass
