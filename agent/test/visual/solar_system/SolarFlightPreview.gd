extends ColorRect

## F6 for a clean view. Space pauses, N changes the route, 1–9 pick a world.
## C follows the comet, M cycles the six moons, G starts a gravity assist.
## B and R take the camera into the asteroid belt and Saturn's rings.
## E total eclipse, L alignment, F flare, J Jupiter storm, A aurora.
## T fireball over Mars, I Enceladus' ice jets, P deep-space probe.
## U sunlight through Uranus' rings, D dawn above Venus, V all ten events.
## While paused, press an event key twice to see a second moment on that pass.
const Director := SolarSystem.SolarDirector
const Event := Director.Route.Event
const SKY_KEYS := {
	KEY_E: Event.ECLIPSE, KEY_L: Event.ALIGNMENT, KEY_F: Event.FLARE, KEY_J: Event.STORM, KEY_A: Event.AURORA,
	KEY_T: Event.METEORS, KEY_I: Event.PLUMES, KEY_P: Event.RELAY, KEY_U: Event.OCCULTATION, KEY_D: Event.CLOUDS,
}
const HIGHLIGHTS := {
	Event.ECLIPSE: 0.69, Event.PLUMES: 0.61, Event.RELAY: 0.426, Event.METEORS: 0.54,
	Event.OCCULTATION: 0.35, Event.CLOUDS: 0.438,
}
const LATER := {
	Event.ECLIPSE: 0.782, Event.ALIGNMENT: 0.625, Event.FLARE: 0.63, Event.STORM: 0.654, Event.AURORA: 0.598,
	Event.PLUMES: 0.74, Event.RELAY: 0.565, Event.METEORS: 0.582, Event.OCCULTATION: 0.575, Event.CLOUDS: 0.55,
}

## A non-negative seed repeats a specific itinerary from the start of the preview.
@export var route_seed := -1
@export var all_events := false
var next_moon := 0

@onready var effect: SolarSystem = $SolarSystem


func _ready() -> void:
	effect.on_agent_start(1)
	if route_seed >= 0:
		effect.director.cruise(-1, route_seed)
	if all_events:
		include_all_events()
	effect.set_visual_visible(true, true)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.get_modifiers_mask() != 0:
		return
	if SKY_KEYS.has(key.keycode):
		observe(SKY_KEYS[key.keycode])
		get_viewport().set_input_as_handled()
		return
	match key.keycode:
		KEY_SPACE:
			effect.set_process(not effect.is_processing())
			effect.starfield_background.set_process(effect.is_processing())
		KEY_N, KEY_V:
			effect.director.cruise()
			if key.keycode == KEY_V:
				include_all_events()
			if not effect.is_processing():
				skip_to_approach()
				effect.step_system(0.0)
		KEY_C:
			seek(Director.SUN, Director.Shot.COMET)
		KEY_M:
			if next_moon == 5:
				observe(Event.PLUMES)
			else:
				var host := Director.EARTH if next_moon == 0 else Director.JUPITER
				seek(host, Director.Shot.MOON, next_moon - 1)
			next_moon = (next_moon + 1) % 6
		KEY_G:
			seek(Director.NEPTUNE, Director.Shot.ASSIST)
		KEY_B:
			seek(Director.MARS, Director.Shot.BELT)
		KEY_R:
			seek(Director.SATURN, Director.Shot.RINGS)
		_:
			if key.keycode < KEY_1 or key.keycode > KEY_9:
				return
			seek(Director.SUBJECTS[key.keycode - KEY_1], Director.Shot.TRACK)
	get_viewport().set_input_as_handled()
	pass


## Keep the uninterrupted all-events screening local to this preview.
## An eclipse needs an onward leg from Earth to the Moon.
func include_all_events() -> void:
	var director := effect.director
	if director.pending.order.back() == Director.EARTH:
		director.cruise(Director.EARTH, director.pending.key)
	for event: Event in SKY_KEYS.values():
		director.pending.feature(event)
	pass


func skip_to_approach() -> void:
	var director := effect.director
	if director.shot == Director.Shot.RETURN:
		director.advance(director.return_duration - director.return_time, false, false)
	director.advance(director.remaining, false, false)
	pass


## Allow a paused preview to inspect the decisive moment without waiting
## for a full circuit. During playback retain the lead-in to the observation.
func observe(event: Event) -> void:
	var director := effect.director
	var cue: float = HIGHLIGHTS.get(event, 0.50)
	if not effect.is_processing() and director.shot == director.take and director.observing(event) and is_equal_approx(director.phase, cue):
		advance_to(LATER[event])
		return
	var eclipse := event == Event.ECLIPSE
	var hosts := Director.Route.LOCAL_EVENTS if event in Director.Route.LOCAL_EVENTS.values() else Director.Route.ENCOUNTERS
	var id: int = Director.EARTH if eclipse else hosts.find_key(event)
	var stage := Director.Shot.ECLIPSE if eclipse else Director.Shot.SKIM
	seek(id, Director.Shot.PLUMES if event == Event.PLUMES else stage, -1, event)
	var lead := 0.267 if eclipse else 0.14
	advance_to(lead if effect.is_processing() else cue)
	pass


func advance_to(target: float) -> void:
	var director := effect.director
	while director.phase < target - 0.00001:
		effect.step_system(minf(1.0 / 30.0, director.duration * (target - director.phase)))
	pass


## Run the same approach offscreen in small steps. Skipping straight to a
## timestamp would miss the belt's orientation and the target's spin correction.
func seek(id: int, stage: Director.Shot, jovian: int = -1, event: Event = Event.NONE) -> void:
	var director := effect.director
	director.cruise(id)
	if event != Event.NONE:
		director.pending.feature(event)
	if jovian >= 0:
		director.pending.views[id].satellite = jovian
		director.pending.visited_jovian = 1 << jovian
	skip_to_approach()
	while director.subject == id and director.shot != stage and director.shot != Director.Shot.RETURN:
		effect.step_system(minf(1.0 / 15.0, director.duration - director.elapsed))
	pass
