extends RefCounted

## Deterministic rehearsal of the six layers, using the real actor, props,
## gait and event bridge. No runtimes, requests, tool invocations or saves.
const Behavior := preload("res://agent/views/visuals/shiba_3d/ShibaBehavior.gd")
const Act := Behavior.Act
const Visitor := Shiba3D.World.Visitor
const Action := Shiba3D.Action
const SESSION := -31208
const DURATION := 66.8
const FLOWERS := 3
var time := 0.0
var previous := -1.0


func crossed(at: float) -> bool:
	return previous < at and time >= at


func advance(dog: Shiba3D, delta: float) -> void:
	time += delta
	if crossed(0.0):
		dog.navigation.rng.seed = 421
		dog.navigation.visits = 0
		dog.navigation.previous = 1.0
		dog.director.explore_next = true
		dog.navigation.rate = 0.0
		dog.actor.idle.reset(421)
		dog.actor.behavior.reset(732)
		dog.actor.behavior.automatic = false
		dog.environment.automatic = false
		dog.environment.clear()
		dog.on_agent_start(SESSION)
		dog.on_turn_start(SESSION)
		dog.mind.set_familiarity(FLOWERS, 0)
		dog.garden.show_flowers(FLOWERS)
		dog.motion.patrol = 0.0
		dog.place_on_route(0.0)
		dog.refresh_at = INF
		dog.actor.apply_light(0.0,0.42,false)
		dog.environment.season = 2
	if crossed(2.64):
		dog.director.quiet = 5.31
	if crossed(3.19):
		dog.environment.play(Visitor.LEAF)
	if crossed(10.0):
		dog.on_tool_execution_start(SESSION, "run", BashTool.NAME, {})
	if crossed(13.05):
		dog.on_tool_execution_end(SESSION, "run", BashTool.NAME, AgentToolResult.ok("ok"))
	if crossed(13.83):
		dog.director.stop()
		dog.actor.idle.automatic = false
		dog.motion.play(Action.SIT)
	if crossed(14.64):
		dog.actor.behavior.play(Act.SHAKE)
	if crossed(16.48):
		dog.actor.behavior.play(Act.SNEEZE)
	if crossed(18.59):
		dog.actor.behavior.play(Act.SCRATCH)
	if crossed(21.15):
		dog.actor.behavior.play(Act.BOW)
	if crossed(23.57):
		dog.actor.behavior.play(Act.REFUSE)
	if crossed(25.64):
		dog.actor.behavior.play(Act.CUDDLE)
	if crossed(27.95):
		dog.motion.rest_style = 1
		dog.motion.play(Action.LIE)
	if crossed(29.85):
		dog.motion.play(Action.SLEEP)
	if crossed(30.77):
		dog.actor.behavior.play(Act.PEEK)
	if crossed(33.02):
		dog.actor.behavior.play(Act.DREAM)
	if crossed(36.10):
		dog.motion.rest_style = 0
		dog.motion.play(Action.SIT)
	if crossed(36.93):
		dog.environment.season = 0
		dog.environment.play(Visitor.BUTTERFLY)
	if crossed(41.47):
		dog.environment.season = 3
		var x := Shiba3D.Navigation.position(dog.motion)
		dog.environment.play(Visitor.BALL, -1.0 if x > 0.5 else 1.0)
	if crossed(45.74):
		dog.environment.season = 1
		dog.environment.play(Visitor.FIREFLIES)
	if time > 44.0 and time < 52.0:
		dog.actor.apply_light(smoothstep(44.0,46.2,time)-smoothstep(50.0,51.8,time),0.0,false)
	if crossed(51.24):
		dog.on_agent_start(SESSION)
		dog.on_turn_start(SESSION)
		dog.garden.show_flowers(FLOWERS)
	if crossed(52.50):
		dog.on_tool_execution_start(SESSION, "find", GrepTool.NAME, {})
	if crossed(54.51):
		dog.on_tool_execution_end(SESSION, "find", GrepTool.NAME, AgentToolResult.ok("ok"))
	if crossed(55.22):
		dog.on_tool_execution_start(SESSION,"note",ReadTool.NAME,{})
	if crossed(56.74):
		dog.on_tool_execution_end(SESSION,"note",ReadTool.NAME, AgentToolResult.ok("ok"))
	if crossed(56.91):
		dog.on_tool_execution_start(SESSION,"picture",ReadImageTool.NAME,{})
	if crossed(57.92):
		dog.on_tool_execution_end(SESSION,"picture",ReadImageTool.NAME, AgentToolResult.ok("ok"))
	if crossed(58.08):
		dog.on_tool_execution_start(SESSION,"edit",EditTool.NAME,{})
	if crossed(59.61):
		dog.on_tool_execution_end(SESSION,"edit",EditTool.NAME,AgentToolResult.error("retry"))
	if crossed(60.48):
		dog.on_tool_execution_start(SESSION,"again",EditTool.NAME,{})
	if crossed(61.62):
		dog.on_tool_execution_end(SESSION,"again",EditTool.NAME,AgentToolResult.ok("fixed"))
	if crossed(62.96):
		var diff := ChatEntry.new(ChatEntry.KIND_GIT_DIFF, ChatEntry.TITLE_GIT_DIFF, "demo.gd\t2\t0")
		dog.on_chat_entry_add(SESSION,diff)
		dog.on_agent_end(SESSION,"")
	previous = time
	dog.advance_animation(delta)
	pass


func stop(dog: Shiba3D) -> void:
	dog.environment.clear()
	dog.environment.automatic = true
	dog.actor.behavior.play(Act.NONE)
	dog.actor.behavior.automatic = true
	dog.actor.idle.automatic = true
	dog.garden.show_flowers(0)
	dog.mind.set_familiarity(0, 0)
	dog.refresh_climate()
	dog.motion.rest_style = 0
	dog.director.stop()
	dog.set_process(dog.screen.visible)
	pass
