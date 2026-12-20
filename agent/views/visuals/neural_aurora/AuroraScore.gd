extends RefCounted

## A shot owns its space, actors, camera, atmosphere and clock. The two shots in
## flight keep their original parameters through the handoff, including on seek.
enum Form {
	AURORA, BUTTERFLY, LOTUS, KOI, MEDUSA, TREE, PLANET, PHOENIX, DRAGON, HORIZON,
	PEACOCK, STAG, MANTA, LILIUM, NAUTILUS,
	CLOCK, ROSETTE, RIFT, BINARY,
	PAGODA, CITY, BEACON, ISLES, ARCADES, DUNES, TUNDRA, GROVE, REEF,
	AIRSHIP, GALLEON, TRAIN, FRACTAL, MURMURATION,
}
enum Echo { NONE, MOONGLASS, UNDERCURRENT, CABIN, ORBIT, GEM, IMPRINT }
enum Passage { DUST, IRIS, TIDAL, PRISMS, PAPER, VEINS, LANTERNS, ECLIPSE_GATE, LOUVRES }
enum Gesture { WHIRL, RUSH, HELIX, LEMNISCATE, SNOWFLAKE, ORRERY, WAVE, FOLD, CASCADE, FLIGHT }
enum Visitor { NONE, WHALE, BUTTERFLIES, SHOAL, LANTERNS, CRANES, COMETS }
enum Firmament { MOON, GIANT, ECLIPSE, SISTERS, STREAM, NEBULA, DAWN, RAINBOW }
enum Weather { FIREWORKS, METEORS, PETALS, STORM, SNOW, FIREFLIES, FLOCK, FOUNTAIN }

# Keep the numeric IDs in step with AuroraCommon. Standalone landscapes and
# constellations have their own geometry, outside the original surface batch.
const PATCHES := [
	0, 10, 36, 24, 48, 48, 14, 48, 48, 23,
	0, 0, 0, 0, 0, 0, 0, 0, 0,
	0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
]
const MAX_PATCHES := 48
const VISITOR_PATCHES := [0, 19, 36, 40, 36, 36, 21]
const TERRAIN_COUNT := 6
const PALETTE_COUNT := 12
const MEMORY := 512
const ARCHIVE_SIZE := 72
const PATH_STYLES := 8
const PATH_ORDERS := 8
const STAGINGS := 8

## Except for the inhabitants of the grove and reef, each first visit is a solo.
const ENCOUNTERS := {
	Form.BUTTERFLY: [Visitor.BUTTERFLIES, Visitor.LANTERNS, Visitor.CRANES],
	Form.LOTUS: [Visitor.SHOAL, Visitor.BUTTERFLIES, Visitor.LANTERNS],
	Form.KOI: [Visitor.LANTERNS, Visitor.SHOAL, Visitor.COMETS],
	Form.MEDUSA: [Visitor.SHOAL, Visitor.WHALE, Visitor.COMETS],
	Form.TREE: [Visitor.BUTTERFLIES, Visitor.LANTERNS, Visitor.CRANES],
	Form.PLANET: [Visitor.COMETS, Visitor.WHALE, Visitor.CRANES],
	Form.PHOENIX: [Visitor.CRANES, Visitor.COMETS, Visitor.BUTTERFLIES],
	Form.DRAGON: [Visitor.LANTERNS, Visitor.CRANES, Visitor.COMETS],
	Form.HORIZON: [Visitor.WHALE, Visitor.LANTERNS, Visitor.CRANES],
	Form.STAG: [Visitor.BUTTERFLIES, Visitor.LANTERNS, Visitor.CRANES],
	Form.MANTA: [Visitor.SHOAL, Visitor.COMETS, Visitor.WHALE],
	Form.LILIUM: [Visitor.BUTTERFLIES, Visitor.LANTERNS, Visitor.COMETS],
	Form.NAUTILUS: [Visitor.SHOAL, Visitor.WHALE, Visitor.COMETS],
	Form.PAGODA: [Visitor.LANTERNS, Visitor.CRANES, Visitor.COMETS],
	Form.CITY: [Visitor.COMETS, Visitor.WHALE, Visitor.LANTERNS],
	Form.BEACON: [Visitor.WHALE, Visitor.COMETS, Visitor.CRANES],
	Form.ISLES: [Visitor.CRANES, Visitor.WHALE, Visitor.LANTERNS],
	Form.ARCADES: [Visitor.LANTERNS, Visitor.WHALE, Visitor.CRANES],
	Form.DUNES: [Visitor.COMETS, Visitor.CRANES, Visitor.LANTERNS],
	Form.TUNDRA: [Visitor.WHALE, Visitor.CRANES, Visitor.COMETS],
	Form.GROVE: [Visitor.BUTTERFLIES, Visitor.LANTERNS, Visitor.CRANES],
	Form.REEF: [Visitor.WHALE, Visitor.SHOAL, Visitor.COMETS],
	Form.AIRSHIP: [Visitor.CRANES, Visitor.WHALE, Visitor.COMETS],
	Form.GALLEON: [Visitor.LANTERNS, Visitor.COMETS, Visitor.WHALE],
	Form.TRAIN: [Visitor.CRANES, Visitor.COMETS, Visitor.LANTERNS],
}

## The same actors can return at a different scale in a world already
## visited. Aquatic animals keep a water column, the two moons keep their
## own horizons and the train never appears ahead of its first departure.
const SETTINGS := {
	Form.AURORA: [Form.TUNDRA, Form.CITY, Form.ISLES],
	Form.BUTTERFLY: [Form.GROVE, Form.PAGODA, Form.TUNDRA, Form.ISLES],
	Form.LOTUS: [Form.PAGODA, Form.TUNDRA, Form.BEACON, Form.GROVE],
	Form.KOI: [Form.REEF, Form.PAGODA, Form.ISLES],
	Form.MEDUSA: [Form.REEF, Form.CITY, Form.ISLES],
	Form.TREE: [Form.TUNDRA, Form.DUNES, Form.ISLES, Form.PAGODA],
	Form.PHOENIX: [Form.DUNES, Form.PAGODA, Form.ARCADES, Form.CITY, Form.TUNDRA],
	Form.DRAGON: [Form.PAGODA, Form.CITY, Form.ISLES, Form.BEACON, Form.DUNES],
	Form.PEACOCK: [Form.GROVE, Form.ISLES, Form.PAGODA],
	Form.MANTA: [Form.REEF, Form.ISLES, Form.CITY, Form.BEACON],
	Form.LILIUM: [Form.GROVE, Form.PAGODA, Form.TUNDRA],
	Form.NAUTILUS: [Form.REEF, Form.ISLES, Form.BEACON],
	Form.CLOCK: [Form.CITY, Form.ARCADES, Form.DUNES],
	Form.ROSETTE: [Form.ARCADES, Form.TUNDRA, Form.CITY],
	Form.BINARY: [Form.DUNES, Form.CITY, Form.TUNDRA, Form.ISLES],
	Form.GALLEON: [Form.PAGODA, Form.CITY, Form.BEACON, Form.TUNDRA, Form.ARCADES],
	Form.AIRSHIP: [Form.PAGODA, Form.ARCADES, Form.DUNES, Form.GROVE, Form.TUNDRA],
	Form.TRAIN: [Form.CITY, Form.TUNDRA, Form.ISLES, Form.BEACON, Form.DUNES, Form.PAGODA, Form.GROVE, Form.REEF],
}


## Late arrivals enter at the next crossing, even halfway through a deck.
## The train's first reveal begins only after thirty minutes of active thought.
const PREMIERES := {
	Form.CITY: 43.0, Form.STAG: 92.0, Form.ISLES: 175.0,
	Form.CLOCK: 284.0, Form.DUNES: 397.0, Form.NAUTILUS: 545.0,
	Form.GALLEON: 675.0, Form.GROVE: 810.0, Form.BINARY: 978.0,
	Form.ARCADES: 1132.0, Form.TUNDRA: 1280.0, Form.REEF: 1450.0,
	Form.RIFT: 1620.0, Form.TRAIN: 1800.0, Form.FRACTAL: 1867.0, Form.MURMURATION: 1995.0,
}


class Shot:
	var form: int
	var visit: int
	var staging: int
	var setting: int
	var sky: int
	var terrain: int
	var weather: int
	var palette: int
	var camera: int
	var variant: int
	var visitor := Visitor.NONE
	var hold := 0.0
	var arrival := 0.0
	var seed_value := 0.0

	## Excludes time, camera, colour and random seeds. A different guest or
	## a different lens alone never makes a repeated composition eligible.
	func signature() -> int:
		return (form * Firmament.size() + sky) * Weather.size() + weather

	func whale_pair() -> bool:
		return visitor == Visitor.WHALE and (form == Form.REEF or (form == Form.HORIZON and staging in [2, 4, 6]))

	func visitor_count() -> int:
		return VISITOR_PATCHES[visitor] * (2 if whale_pair() else 1)


var cycle := 0
var serial := 0
var visitor := Visitor.NONE
var arrival := 0.0
var elapsed := 0.0
var current := Vector4.ZERO
var incoming := Vector4.ZERO
var shot := Shot.new()
var next_shot := Shot.new()
var transition := 0.0
var gesture := 0
var alternate := false
var passage := Passage.DUST
var passage_rng := RandomNumberGenerator.new()
var passages: Array[int] = []
var next_portal := 0
var echo := Echo.NONE
var recollection: Shot
var archive: Array[Shot] = []
var echo_rng := RandomNumberGenerator.new()
var next_echo := 0.0
var last_echo: Dictionary[int, int] = {}
var recent_echoes: Array[int] = []
var path_id := -1
var paths: Dictionary[int, Array] = {}
var motion_rng := RandomNumberGenerator.new()
var location_rng := RandomNumberGenerator.new()
var camera_rng := RandomNumberGenerator.new()
var stagings: Dictionary[int, Array] = {}
var camera_sides: Dictionary[int, int] = {}
var hold := 0.0
var duration := 0.0
var deck: Array[int] = []
var gestures: Array[int] = []
var rng := RandomNumberGenerator.new()
var guests: Dictionary[int, Array] = {}
var history: Array[int] = []
var used: Dictionary[int, bool] = {}
var last_visit: Dictionary[int, Shot] = {}
var last_gesture: Dictionary[int, bool] = {}
var recent_forms: Array[int] = []
var recent_skies: Array[int] = []
var recent_weather: Array[int] = []
var first_form := -1
var next_crossing := 0.0
var unlocked: Array[int] = []
var premieres: Array[int] = []


## Components are the form, elapsed seconds, a stable variation and the surface count.
static func cue(form: int, time: float, variation: float) -> Vector4:
	return Vector4(form, time, variation, PATCHES[form])


## The lens, particle batches, comet and caption share this position. The far
## star field stays in world space, giving the smaller forms room to drift.
static func anchor(form: Vector4) -> Vector2:
	var t := form.y
	match int(form.x):
		Form.BUTTERFLY:
			return Vector2(0.052 * sin(t * 1.05), 0.024 * cos(t * 2.65))
		Form.PHOENIX:
			return Vector2(0.071 * sin(t * 0.91), 0.052 - 0.102 * smoothstep(1.32, 6.28, t) + 0.019 * sin(t * 2.36 + form.z * 4.46))
		Form.TREE:
			return Vector2(0.0, 0.144)
		Form.HORIZON:
			return Vector2(0.0, 0.042 - 0.184 * smoothstep(1.7, 6.82, t))
		Form.MEDUSA:
			return Vector2(0.135 * sin(t * 0.79 + form.z * TAU), -0.077 + 0.034 * cos(t * 2.33))
		Form.LOTUS:
			return Vector2(0.029 * sin(t * 0.91), 0.009 * sin(t * 1.78))
	return Vector2.ZERO


func begin(seed_value: int) -> void:
	rng.seed = seed_value
	motion_rng.seed = seed_value ^ 0x43C76D5
	passage_rng.seed = seed_value ^ 0x73CD5E3
	passage = Passage.DUST
	passages.clear()
	echo_rng.seed = seed_value ^ 0x2D518B7
	next_echo = echo_rng.randf_range(69.0, 112.0)
	echo = Echo.NONE
	recollection = null
	archive.clear()
	last_echo.clear()
	recent_echoes.clear()
	next_portal = passage_rng.randi_range(1, 3)
	location_rng.seed = seed_value ^ 0x2B95DD3
	camera_rng.seed = seed_value ^ 0x7E354B7
	stagings.clear()
	camera_sides.clear()
	paths.clear()
	path_id = -1
	deck.clear()
	gestures.clear()
	last_gesture.clear()
	history.clear()
	used.clear()
	guests.clear()
	last_visit.clear()
	recent_forms.clear()
	recent_skies.clear()
	recent_weather.clear()
	unlocked.clear()
	premieres.clear()
	for form in range(1, Form.size()):
		if PREMIERES.has(form):
			continue
		unlocked.append(form)
	premieres.assign(PREMIERES.keys())
	cycle = 0
	serial = 0
	first_form = -1
	visitor = Visitor.NONE
	arrival = 0.0
	elapsed = 0.0
	next_crossing = 0.0
	gesture = -1
	shot = compose(Form.AURORA, 0.0)
	shot.hold = 3.25
	start_shot()
	pass


func shuffle(bag: Array[int]) -> void:
	for i in range(bag.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := bag[i]
		bag[i] = bag[j]
		bag[j] = swap
	pass


func family(form: int) -> int:
	if form <= Form.HORIZON:
		return 0
	if form <= Form.NAUTILUS:
		return 1
	if form <= Form.BINARY or form >= Form.FRACTAL:
		return 2
	return 3


## A shuffle bag bounds the time between visits. Choose the next cut using
## the actual last few shots so that runs of similar silhouettes stay short.
func pick_form() -> int:
	# Deal before admitting the debut. On an opening crossing this keeps
	# the new arrival out of the current deck until the next shuffle.
	if deck.is_empty():
		deck.assign(unlocked)
		shuffle(deck)
		deck.push_front(Form.AURORA)
	if not premieres.is_empty() and next_crossing >= PREMIERES[premieres.front()]:
		var debut: int = premieres.pop_front()
		unlocked.append(debut)
		if shot.form == Form.AURORA:
			first_form = debut
		return debut
	if deck.size() == 1:
		return deck.pop_back()
	var best := 1
	var lowest := INF
	for i in range(1, deck.size()):
		var candidate := deck[i]
		var cost := rng.randf()
		if family(candidate) == family(shot.form):
			cost += 0.72
		if recent_forms.has(candidate) or (shot.form == Form.AURORA and candidate == first_form):
			cost += 4.0
		if serial == 0 and candidate <= Form.HORIZON:
			cost += 2.0
		if cost < lowest:
			best = i
			lowest = cost
	var choice: int = deck.pop_at(best)
	if shot.form == Form.AURORA:
		first_form = choice
	return choice


func pick_guest(form: int, previous: Shot) -> Visitor:
	if previous == null:
		if form == Form.REEF:
			return Visitor.SHOAL if visitor == Visitor.WHALE else Visitor.WHALE
		if form == Form.GROVE:
			return Visitor.LANTERNS if visitor == Visitor.BUTTERFLIES else Visitor.BUTTERFLIES
		return Visitor.NONE
	if not ENCOUNTERS.has(form):
		return Visitor.NONE
	if not guests.has(form):
		guests[form] = ENCOUNTERS[form].duplicate()
		# Make the first whale over the sailboat easy to find in the preview.
		if form == Form.HORIZON and visitor != Visitor.WHALE:
			guests[form].pop_front()
			guests[form].append(Visitor.WHALE)
			return Visitor.WHALE
	var bag := guests[form]
	# Prefer guests that have waited the longest. A little jitter allows
	# different pairings after the first three visits without starving one.
	var best := -1
	var rank := INF
	for i in bag.size():
		if bag[i] == visitor or bag[i] == previous.visitor:
			continue
		var value := float(i) + rng.randf() * 1.85
		if value < rank:
			best = i
			rank = value
	var choice: Visitor = bag.pop_at(best)
	bag.append(choice)
	return choice


func pick_setting(form: int, previous: Shot) -> int:
	if previous == null or not SETTINGS.has(form):
		return form
	var solo_chance := 0.18 if form >= Form.AIRSHIP else 0.49
	if previous.setting != form and location_rng.randf() < solo_chance:
		return form
	var options: Array[int] = []
	for place: int in SETTINGS[form]:
		if unlocked.has(place) and place != previous.setting and place != shot.setting:
			options.append(place)
	return form if options.is_empty() else options[location_rng.randi_range(0, options.size() - 1)]


## Draw without repetition across the last 512 plans, including both sides
## of deck boundaries. Walk the finite product on collisions so this remains
## bounded even if a random source keeps returning the same value.
func choose_sky(plan: Shot, previous: Shot) -> void:
	var count := Firmament.size() * Weather.size()
	var index := rng.randi_range(0, count - 1)
	# Odd strides visit the entire 8 × 8 product. Prefer new skies and weather
	# on both the timeline and the last appearance of this particular subject.
	var stride := 1 + 2 * (int(plan.seed_value * 31.0) % 32)
	var best := -1
	var lowest := 100
	for attempt in count:
		plan.sky = index % Firmament.size()
		@warning_ignore("integer_division")
		plan.weather = index / Firmament.size()
		if not used.has(plan.signature()):
			var cost := 0
			if previous != null:
				if plan.sky == previous.sky:
					cost += 3
				if plan.weather == previous.weather:
					cost += 1
			if recent_skies.has(plan.sky):
				cost += 6 if recent_skies.back() == plan.sky else 2
			if recent_weather.has(plan.weather):
				cost += 6 if recent_weather.back() == plan.weather else 2
			if cost < lowest:
				best = index
				lowest = cost
			if cost == 0:
				break
		index = (index + stride) % count
	assert(best >= 0)
	plan.sky = best % Firmament.size()
	@warning_ignore("integer_division")
	plan.weather = best / Firmament.size()
	recent_skies.append(plan.sky)
	recent_weather.append(plan.weather)
	if recent_skies.size() > 2:
		recent_skies.pop_front()
		recent_weather.pop_front()
	pass


## A solo, a pair, a travelling close-up or a wider setting. The staging
## changes even when a subject returns to an otherwise empty sky.
func pick_staging(form: int, previous: Shot) -> int:
	if previous == null:
		stagings[form] = range(1, STAGINGS)
		return 0
	var bag := stagings[form]
	if bag.is_empty():
		bag.assign(range(STAGINGS))
	var choice := camera_rng.randi_range(0, bag.size() - 1)
	if bag[choice] == previous.staging:
		choice = (choice + 1) % bag.size()
	return bag.pop_at(choice)


func compose(form: int, travel: float) -> Shot:
	var plan := Shot.new()
	var previous: Shot = last_visit.get(form)
	plan.form = form
	plan.visit = 0 if previous == null else previous.visit + 1
	plan.staging = pick_staging(form, previous)
	plan.setting = pick_setting(form, previous)
	plan.visitor = pick_guest(form, previous)
	plan.arrival = travel
	plan.seed_value = rng.randf()
	plan.hold = rng.randf_range(3.62, 7.46)
	if form >= Form.PAGODA:
		plan.hold += rng.randf_range(0.76, 2.45)
	if form == Form.TRAIN or form == Form.FRACTAL:
		plan.hold = 11.0
	elif form == Form.MURMURATION:
		plan.hold = 12.0
	# When a pose finally returns, see it from the opposite side. Store one
	# bit per pose instead of retaining a second archive of old shots.
	var pose := form * STAGINGS + plan.staging
	plan.camera = rng.randi_range(0, 5)
	if camera_sides.get(pose, -1) == plan.camera % 2:
		plan.camera ^= 1
	camera_sides[pose] = plan.camera % 2
	plan.variant = rng.randi_range(0, 5)
	plan.palette = rng.randi_range(0, PALETTE_COUNT - 1)
	var opening := serial == 0 and form == Form.AURORA
	if not opening and plan.palette == shot.palette:
		plan.palette = (plan.palette + 1) % PALETTE_COUNT
	if previous != null and plan.variant == previous.variant:
		plan.variant = (plan.variant + 1) % 6
	plan.terrain = rng.randi_range(0, TERRAIN_COUNT - 1)
	if previous != null and previous.terrain == plan.terrain:
		plan.terrain = (plan.terrain + 1) % TERRAIN_COUNT
	choose_sky(plan, previous)
	if history.size() >= MEMORY:
		used.erase(history.pop_front())
	history.append(plan.signature())
	used[plan.signature()] = true
	last_visit[form] = plan
	recent_forms.append(form)
	if recent_forms.size() > 6:
		recent_forms.pop_front()
	return plan


## Each particle gesture travels through all 64 combinations of geometry
## and symmetry before the same pairing can reappear. A separate stream
## keeps path choices independent of the subjects on either side.
func pick_path() -> int:
	if not paths.has(gesture) or paths[gesture].is_empty():
		paths[gesture] = range(PATH_STYLES * PATH_ORDERS)
	var bag := paths[gesture]
	var index := motion_rng.randi_range(0, bag.size() - 1)
	for offset in bag.size():
		if bag[index] % PATH_STYLES != path_id % PATH_STYLES:
			break
		index = (index + 1) % bag.size()
	return bag.pop_at(index)


## Each door is a spatial handoff between two living views. Its clock is
## independent of the gesture order. Occasionally the next shot opens another.
func pick_passage() -> Passage:
	if serial != next_portal:
		return Passage.DUST
	if passages.is_empty():
		passages.assign(range(1, Passage.size()))
	var index := passage_rng.randi_range(0, passages.size() - 1)
	if passages[index] == passage:
		index = (index + 1) % passages.size()
	next_portal += passage_rng.randi_range(2, 5) if passage_rng.randf() > 0.12 else 1
	return passages.pop_at(index)


## A recent picture can surface inside another one. The archive contains
## only immutable visual plans. No frame buffers or session data are stored.
func remember() -> void:
	recollection = null
	echo = Echo.NONE
	var now := next_crossing - shot.hold
	if (now < next_echo and shot.form != Form.MURMURATION) or archive.size() < 7:
		return
	var travelling := shot.form != shot.setting
	if travelling and shot.form not in [Form.TRAIN, Form.AIRSHIP, Form.GALLEON]:
		return
	var roles: Array[int] = []
	match shot.form:
		Form.MURMURATION:
			roles.append(Echo.IMPRINT)
		Form.CITY, Form.PAGODA, Form.BEACON, Form.TUNDRA, Form.ARCADES:
			roles.assign([Echo.MOONGLASS, Echo.UNDERCURRENT])
		Form.DUNES, Form.ISLES:
			roles.assign([Echo.MOONGLASS, Echo.GEM])
		Form.TRAIN, Form.AIRSHIP, Form.GALLEON:
			roles.append(Echo.CABIN)
			if not travelling:
				roles.append(Echo.UNDERCURRENT)
		Form.PLANET:
			roles.append(Echo.ORBIT)
		Form.STAG, Form.HORIZON:
			roles.append(Echo.UNDERCURRENT)
		Form.REEF, Form.GROVE, Form.MANTA, Form.NAUTILUS, Form.DRAGON, Form.MEDUSA:
			roles.append(Echo.GEM)
		_:
			return
	# Preserve the first solo performance of each long-awaited arrival.
	if shot.visit == 0 and PREMIERES.has(shot.form) and shot.form != Form.MURMURATION:
		return
	var pick := echo_rng.randi_range(0, archive.size() - 6)
	for step in archive.size() - 5:
		var old := archive[pick]
		var distinct := old.form != shot.form and old.form != int(last_echo.get(shot.form, -1))
		if distinct and old.form < Form.PAGODA and old.setting == old.form and not recent_echoes.has(old.form):
			recollection = old
			break
		pick = (pick + 1) % (archive.size() - 5)
	if recollection == null:
		return
	last_echo[shot.form] = recollection.form
	recent_echoes.append(recollection.form)
	if recent_echoes.size() > 5:
		recent_echoes.pop_front()
	echo = roles[echo_rng.randi_range(0, roles.size() - 1)] as Echo
	next_echo = now + echo_rng.randf_range(19.0, 48.0) * (0.74 if now > 1800.0 else 1.0)
	pass


func start_shot() -> void:
	visitor = shot.visitor
	elapsed = shot.arrival
	arrival = elapsed
	current = cue(shot.form, elapsed, shot.seed_value)
	hold = shot.hold
	transition = 0.0
	next_crossing += arrival + hold
	remember()
	if gestures.is_empty():
		for kind in Gesture.size():
			gestures.append(kind)
		shuffle(gestures)
		if gestures.back() == gesture:
			gestures.push_front(gestures.pop_back())
	gesture = gestures.pop_back()
	path_id = pick_path()
	alternate = not last_gesture.get(gesture, rng.randf() > 0.5)
	if rng.randf() < 0.19:
		alternate = not alternate
	last_gesture[gesture] = alternate
	duration = rng.randf_range(1.95, 3.12) if gesture <= Gesture.RUSH else rng.randf_range(2.53, 4.04)
	passage = pick_passage()
	if passage != Passage.DUST:
		var swift := passage in [Passage.PRISMS, Passage.LOUVRES, Passage.PAPER]
		duration = passage_rng.randf_range(1.48, 2.63) if swift else passage_rng.randf_range(3.27, 5.31)
	next_shot = compose(pick_form(), duration)
	incoming = cue(next_shot.form, 0.0, next_shot.seed_value)
	pass


func arrive() -> void:
	serial += 1
	if archive.size() >= ARCHIVE_SIZE:
		archive.pop_front()
	archive.append(shot)
	shot = next_shot
	if shot.form == Form.AURORA:
		cycle += 1
	start_shot()
	pass


## Carry fractional seconds across boundaries, including slow frames. The new form
## keeps the exact local time it had in the previous frame's incoming slot.
func advance(delta: float) -> void:
	if duration <= 0.0:
		return
	var remaining := delta
	while remaining > 0.0:
		var step := minf(remaining, hold + duration)
		elapsed += step
		current.y = elapsed
		remaining -= step
		hold -= step
		incoming.y = maxf(-hold, 0.0)
		transition = maxf(0.0, -hold / duration)
		if hold + duration <= 0.000000001:
			arrive()
	pass
