extends RefCounted

## Choose the complete itinerary before moving the camera. The flight and the
## event handlers never draw from this generator, so a lap can be replayed from
## its seed regardless of rendering speed or the number of tool events.
enum Event { NONE, ECLIPSE, ALIGNMENT, FLARE, STORM, AURORA, METEORS, PLUMES, RELAY, OCCULTATION, CLOUDS }
enum Chase { FLANK, WAKE, SUNWARD }

const MERCURY := 0
const VENUS := 1
const EARTH := 2
const MARS := 3
const JUPITER := 4
const SATURN := 5
const URANUS := 6
const NEPTUNE := 7
const SUN := 8
const SUBJECTS := [SUN, MERCURY, VENUS, EARTH, MARS, JUPITER, SATURN, URANUS, NEPTUNE]
const OUTER := [JUPITER, SATURN, URANUS, NEPTUNE]
const CHASE_HOSTS := [SUN, MERCURY, VENUS]
const SWING_HOSTS := [VENUS, NEPTUNE, EARTH, JUPITER]
const LOCAL_EVENTS := {MERCURY: Event.ALIGNMENT, SUN: Event.FLARE, JUPITER: Event.STORM, EARTH: Event.AURORA}
const ENCOUNTERS := {
	MARS: Event.METEORS, SATURN: Event.PLUMES, NEPTUNE: Event.RELAY, URANUS: Event.OCCULTATION, VENUS: Event.CLOUDS,
}
const OBSERVATION_TIME := {
	Event.ALIGNMENT: 12.5, Event.FLARE: 10.9, Event.STORM: 10.5, Event.AURORA: 11.7,
	Event.METEORS: 10.2, Event.RELAY: 13.6, Event.OCCULTATION: 11.9, Event.CLOUDS: 13.4,
}
const OPENERS := [SUN, EARTH, JUPITER, MERCURY, SATURN, VENUS, NEPTUNE, MARS, URANUS]


class View:
	var timing := Vector4.ONE
	var side := 1.0
	var angle := 0.0
	var latitude := 0.0
	var roll := 0.0
	var lens := 1.0
	var arc := 1.0
	var rise := 1.0
	var bank := 0.0
	var bend := 0.0
	var lift := 1.0
	var satellite := -1
	var periapsis := 0.0
	var eccentricity := 0.0
	var tilt := 0.0


var order: Array[int] = []
var views: Array[View] = []
var key := -1
var successor := -1
var visited_jovian := 0
var comet_host := -1
var chase := Chase.FLANK
var chase_side := 1.0
var chase_lead := 0.0
var chase_time := 9.8
var belt_bias := 0.0
var ring_sweep := 1.25
var events := 0
var seen_events := 0


func _init() -> void:
	order.assign(SUBJECTS)
	for id in SUBJECTS.size():
		views.append(View.new())
	pass


## A random walk can maroon the camera at one end of the system. Deal each
## world exactly once, with Mars leading through the belt towards an outer orbit.
func compose(value: int, first: int = -1) -> void:
	key = value
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	if first < 0:
		first = OPENERS[rng.randi_range(0, OPENERS.size() - 1)]
	order.erase(first)
	order.erase(MARS)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swapped := order[i]
		order[i] = order[j]
		order[j] = swapped
	if first == MARS:
		if order.front() not in OUTER:
			var outer: int = OUTER[rng.randi_range(0, OUTER.size() - 1)]
			order[order.find(outer)] = order.front()
			order[0] = outer
	else:
		var exits := OUTER.duplicate()
		exits.erase(first)
		order.insert(order.find(exits[rng.randi_range(0, exits.size() - 1)]), MARS)
	order.push_front(first)
	for id in views.size():
		var view := views[id]
		view.timing = Vector4(rng.randf_range(1.27, 1.49), rng.randf_range(0.77, 1.08),
				rng.randf_range(0.93, 1.12), rng.randf_range(1.0, 1.14))
		if id == URANUS:
			view.timing.x *= 1.21
		view.side = -1.0 if rng.randf() < 0.5 else 1.0
		view.angle = rng.randf_range(-0.32, 0.32)
		view.latitude = rng.randf_range(-0.23, 0.23)
		view.roll = rng.randf_range(-0.48, 0.48)
		view.lens = rng.randf_range(0.91, 1.16)
		view.arc = rng.randf_range(0.81, 1.21)
		view.rise = rng.randf_range(0.91, 1.42)
		view.bank = rng.randf_range(-0.42, 0.42)
		view.bend = rng.randf_range(-0.23, 0.23)
		view.lift = rng.randf_range(0.94, 1.34)
	var chasers := CHASE_HOSTS.duplicate()
	chasers.erase(order.back())
	comet_host = first if first in chasers else chasers[rng.randi_range(0, chasers.size() - 1)]
	chase_side = views[comet_host].side
	chase_lead = rng.randf_range(-0.6, 0.65)
	chase_time = rng.randf_range(8.9, 11.1)
	belt_bias = rng.randf_range(-0.25, 0.32)
	ring_sweep = rng.randf_range(1.02, 1.52)

	var hosts := [EARTH, JUPITER]
	hosts.erase(order.back())
	var host: int = first if first in hosts else hosts[rng.randi_range(0, hosts.size() - 1)]
	var swing := SWING_HOSTS.duplicate()
	swing.erase(order.back())
	swing.erase(comet_host)
	for id: int in hosts:
		if id == host or rng.randf() < 0.29:
			views[id].satellite = 0 if id == EARTH else rng.randi_range(0, 3)
			set_assist(id, rng)
			swing.erase(id)
	if not swing.is_empty():
		set_assist(first if first in swing else swing[rng.randi_range(0, swing.size() - 1)], rng)
	if views[JUPITER].satellite >= 0:
		visited_jovian = 1 << views[JUPITER].satellite
	successor = rng.randi()
	chase = rng.randi_range(Chase.FLANK, Chase.SUNWARD) as Chase
	deal_events(rng)
	pass


## A conjunction belongs to the outward view from Mercury. Totality has a
## separate window on the way to the Moon, so it can follow a polar flight.
func deal_events(rng: RandomNumberGenerator) -> void:
	var pool: Array[Event] = [Event.FLARE, Event.ALIGNMENT, Event.STORM, Event.AURORA]
	if order.back() != EARTH:
		pool.append(Event.ECLIPSE)
	var roll := rng.randf()
	var count := 2 if roll < 0.51 else 3
	if roll > 0.93:
		count = 4 if roll < 0.99 else pool.size()
	# A short run can see a surprise before it reaches the outer system.
	if rng.randf() < 0.62:
		for id in order.slice(0, 3):
			if LOCAL_EVENTS.has(id):
				var event: Event = LOCAL_EVENTS[id]
				if id == EARTH and Event.ECLIPSE in pool and rng.randf() < 0.5:
					event = Event.ECLIPSE
				feature(event)
				pool.erase(event)
				count -= 1
				break
	for i in count:
		var index := rng.randi_range(0, pool.size() - 1)
		feature(pool[index])
		pool.remove_at(index)
	# Draw the new encounters last. Previously saved five-event journeys
	# keep their timing, and short itineraries have room for a longer detour.
	if roll < 0.99:
		var visits := ENCOUNTERS.values()
		var extra := rng.randf()
		var slots := 1 if extra < 0.34 or roll > 0.93 else (2 if extra < 0.85 else 3)
		# Leave some quiet openings, but give short flights a chance
		# to catch an encounter before the first long transfer.
		var first: int = order.front()
		if ENCOUNTERS.has(first) and rng.randf() < 0.36:
			feature(ENCOUNTERS[first])
			visits.erase(ENCOUNTERS[first])
			slots -= 1
		for i in slots:
			var index := rng.randi_range(0, visits.size() - 1)
			feature(visits[index])
			visits.remove_at(index)
	pass


func feature(event: Event) -> void:
	if event == Event.NONE:
		return
	if event == Event.ECLIPSE:
		if order.back() == EARTH:
			return
		var style := views[EARTH]
		if style.periapsis == 0.0:
			var rng := RandomNumberGenerator.new()
			rng.seed = key
			set_assist(EARTH, rng)
		style.satellite = 0
		style.side = 1.0
	events |= 1 << event
	pass


func has_event(event: Event) -> bool:
	return (events & (1 << event)) != 0


func event_for(id: int) -> Event:
	var event: Event = LOCAL_EVENTS.get(id, ENCOUNTERS.get(id, Event.NONE))
	return event if has_event(event) else Event.NONE


func repeated_legs(previous: Array[int]) -> int:
	var count := 0
	for i in range(1, order.size()):
		var index := previous.find(order[i])
		if index > 0 and previous[index - 1] == order[i - 1]:
			count += 1
	return count


func set_assist(id: int, rng: RandomNumberGenerator) -> void:
	var view := views[id]
	view.periapsis = rng.randf_range(1.11, 1.28)
	view.eccentricity = rng.randf_range(1.94, 2.44)
	view.tilt = rng.randf_range(-0.38, 0.38)
	pass
