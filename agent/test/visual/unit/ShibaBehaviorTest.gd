extends RefCounted

const Behavior := preload("res://agent/views/visuals/shiba_3d/ShibaBehavior.gd")
const Act := Behavior.Act
const Action := Shiba3D.Action
const Fixtures := preload("ShibaInteractionTest.gd")


static func shiba_character_support_test() -> void:
	var dog := Fixtures.create_dog()
	dog.actor.idle.automatic = false
	dog.director.running = false
	var behavior := dog.actor.behavior
	behavior.automatic = false
	for act: Act in Act.values():
		var sleeping := act in [Act.DREAM, Act.PEEK]
		dog.motion.play(Action.SLEEP if sleeping else Action.SIT, true)
		dog.motion.advance(1.0)
		behavior.play(act)
		for i in ceili(Behavior.LENGTH[act]*60):
			dog.advance_animation(1.0/60)
			var planted := 0
			for pad in dog.actor.contacts:
				assert(pad.y >= -0.013)
				if pad.y < 0.015:
					planted += 1
			assert(planted >= 2)
			if act == Act.SCRATCH and behavior.scratch > 0.99:
				var local := dog.actor.head.transform.affine_inverse()*dog.actor.paws[3].position
				assert(local.x > 0.91 and local.y > 0.08 and dog.actor.lower_legs[3].visible)
			if act == Act.PEEK and i == 45:
				assert(dog.actor.face.eye_open.y > 0.80 and dog.actor.face.eye_open.x < 0.05)
			assert(dog.actor.head.position.is_finite())
	dog.free()
	pass


static func shiba_mood_and_interruption_test() -> void:
	var dog := Fixtures.create_dog()
	var mind := dog.mind
	dog.actor.behavior.cooldown = 10.0
	dog.actor.idle.next_at = INF
	dog.advance_animation(2.2)
	dog.advance_animation(0.6)
	for i in 3:
		mind.pet()
	dog.advance_animation(0.04)
	assert(dog.actor.behavior.act == Act.CUDDLE and mind.affection > 0.9)
	dog.on_tool_execution_start(1, "a", ReadTool.NAME, {})
	dog.advance_animation(0.22)
	assert(dog.actor.behavior.act == Act.NONE and dog.motion.action == Action.WALK)
	dog.on_tool_execution_end(1, "a", ReadTool.NAME, AgentToolResult.error("failure"))
	assert(mind.confidence < 0.4)
	dog.on_tool_execution_start(1, "b", ReadTool.NAME, {})
	dog.on_tool_execution_end(1, "b", ReadTool.NAME, AgentToolResult.ok("ok"))
	assert(mind.confidence > 0.5 and mind.excitement > 0.6)
	dog.free()
	pass


static func shiba_rare_sequence_test() -> void:
	var behavior := Behavior.new()
	behavior.reset(849)
	var mind := Behavior.Mind.new()
	var seen := {}
	for i in 30:
		var next := behavior.choose(mind)
		assert(next != behavior.previous)
		seen[next] = true
		behavior.play(next)
		behavior.play(Act.NONE)
	assert(seen.size() == Behavior.AWAKE.size())
	pass


## Rehearse the preview on a slow device and check that its manual cues
## release control again without invoking tools or running a real session.
static func shiba_life_tour_test() -> void:
	var dog := Fixtures.mount_dog(null, true)
	var completed := Shiba3D.Mind.completed
	var home := Shiba3D.Mind.home
	var tour := preload("../shiba_3d/ShibaLifeTour.gd").new()
	var actions := {}
	var visitors := {}
	while tour.time < tour.DURATION:
		tour.advance(dog, 1.0/20)
		actions[dog.actor.behavior.act] = true
		visitors[dog.environment.visitor] = true
	assert(actions.size() == Act.size() and visitors.size() == Shiba3D.World.Visitor.size())
	assert(dog.director.ending == Action.DELIVER and dog.director.delivered_files == 1)
	assert(dog.garden.flowers == 4)
	tour.stop(dog)
	assert(Shiba3D.Mind.completed == completed and Shiba3D.Mind.home == home)
	assert(not dog.director.running and dog.director.focus == null and dog.director.delivered_files == 0)
	assert(dog.actor.idle.automatic and dog.actor.behavior.automatic and dog.environment.automatic)
	assert(dog.garden.flowers == 0 and dog.director.ending == Action.SIT)
	dog.free()
	pass
