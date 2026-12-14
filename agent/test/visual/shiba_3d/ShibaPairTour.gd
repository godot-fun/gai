extends RefCounted

## Rehearse a single visit through the same entrance, gesture and exit
## as a live run. Keep the lead in view briefly after the guest is gone.
const Pair := Shiba3D.Pair
const Act := Pair.Act
const SESSION := -31412

var solo := 0.0


func start(dog: Shiba3D, game: Act) -> void:
	dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
	dog.actor.idle.reset(421)
	dog.actor.behavior.automatic = false
	dog.environment.automatic = false
	dog.environment.clear()
	dog.on_agent_start(SESSION)
	dog.director.activity(Shiba3D.Action.SIT)
	dog.motion.greeting_age = INF
	dog.director.hello_until = 0.0
	dog.navigation.rate = 0.0
	var scale := dog.motion.profile.display_scale
	var room := (dog.size.x-2*Margin.ma_4)/((1.0+Pair.ratio(dog.motion.profile.member))*(1.0+Pair.BALL_SPACE))
	dog.display_edge = mini(floori(room), roundi(dog.display_edge*scale))
	dog.fit_patrol(true)
	dog.motion.patrol = 0.0
	dog.motion.start_patrol = 0.0
	dog.place_on_route(0.0)
	dog.show_pair(game)
	if dog.pair != null:
		dog.pair.partner.actor.idle.reset(187)
	pass


func advance(dog: Shiba3D, delta: float) -> bool:
	dog.advance_animation(delta)
	if dog.pair == null:
		solo += delta
	return solo >= 0.7


func stop(dog: Shiba3D) -> void:
	dog.hide_pair()
	dog.director.stop()
	dog.navigation.rate = 0.0
	dog.actor.behavior.automatic = true
	dog.environment.automatic = true
	dog.edge_act.start(Shiba3D.Edge.Kind.NONE, false)
	dog.size_stage(true)
	pass
