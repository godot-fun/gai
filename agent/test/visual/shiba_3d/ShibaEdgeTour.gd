extends RefCounted

## H in the preview. Shorten the quiet pauses and rehearse the same
## pointer and work events as the overlay, without creating any sessions.
const Edge := Shiba3D.Edge
const Act := preload("res://agent/views/visuals/shiba_3d/ShibaBehavior.gd").Act
const SESSION := -31209
const TOP := 3.80
const CLIMB := 7.20
const CORNER := 10.12
const SLEEP := 12.06
const WAKE := 15.55
const DURATION := 17.1

var time := 0.0
var last := -1.0


func enter(dog: Shiba3D, entry: Edge.Kind, right: bool) -> void:
	dog.on_agent_start(SESSION)
	dog.on_turn_start(SESSION)
	dog.navigation.rate = 0.0
	dog.motion.patrol = 0.0 if right else dog.motion.half_route()
	dog.motion.start_patrol = dog.motion.patrol
	dog.place_on_route(dog.motion.route(dog.motion.patrol).x)
	dog.edge_act.start(entry, right, true)
	pass


func advance(dog: Shiba3D, delta: float) -> void:
	time += delta
	if last < 0.0:
		dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
		dog.actor.idle.reset(421)
		dog.actor.idle.automatic = false
		dog.actor.behavior.automatic = false
		dog.environment.automatic = false
		dog.environment.clear()
		dog.navigation.rng.seed = 251
		enter(dog, Edge.Kind.SIDE, true)
	if last < TOP and time >= TOP:
		enter(dog, Edge.Kind.TOP, false)
	if last < CLIMB and time >= CLIMB:
		enter(dog, Edge.Kind.CLIMB, true)
	if last < CORNER and time >= CORNER:
		dog.director.quiet = Shiba3D.Director.LIE_AFTER
	if last < SLEEP and time >= SLEEP:
		dog.director.quiet = Shiba3D.Director.SLEEP_AFTER
	if last < SLEEP+0.82 and time >= SLEEP+0.82:
		dog.actor.behavior.play(Act.DREAM)
	if last < WAKE and time >= WAKE:
		dog.on_tool_execution_start(SESSION, "read", ReadTool.NAME, {})
	var point := Vector2.INF
	if time >= 0.84 and time < 1.46:
		point = dog.face - Vector2(0.59*(1.0-smoothstep(0.85, 1.4, time)), 0.0)
	elif time >= TOP+0.51 and time < TOP+1.77:
		point = dog.face + Vector2(0.33*sin(4.9*(time-TOP)), 0.12)
	elif time >= 14.35 and time < 14.66:
		point = dog.face - Vector2(0.15*(1.0-smoothstep(14.35, 14.58, time)), 0.0)
	dog.observe_pointer(point*dog.screen.size, delta)
	dog.advance_animation(delta)
	dog.modulate.a = smoothstep(0.0, 0.22, minf(absf(time-TOP), absf(time-CLIMB)))
	last = time
	pass


func stop(dog: Shiba3D) -> void:
	dog.director.stop()
	dog.navigation.rate = 0.0
	dog.actor.behavior.play(Act.NONE)
	dog.actor.behavior.automatic = true
	dog.actor.idle.automatic = true
	dog.environment.automatic = true
	dog.edge_act.start(Edge.Kind.NONE, false)
	dog.modulate.a = 1.0
	dog.fit_patrol(true)
	dog.set_process(dog.screen.visible)
	pass
