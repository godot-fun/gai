extends RefCounted

## Keep one clock per form so the incoming geometry is already alive during a handoff.
## A shuffled deck gives each form a turn before any of them repeat.
enum Form { AURORA, BUTTERFLY, LOTUS, KOI, MEDUSA, TREE, PLANET, PHOENIX, DRAGON, HORIZON }
enum Gesture { WHIRL, RUSH, HELIX, LEMNISCATE, SNOWFLAKE, ORRERY }
enum Visitor { NONE, WHALE, BUTTERFLIES, SHOAL, LANTERNS, CRANES, COMETS }

# Keep this ordering in step with the form and gesture IDs in AuroraCommon.
const PATCHES := [0, 10, 36, 24, 48, 48, 14, 48, 48, 23]
const MAX_PATCHES := 48

## Each return changes the relationships within a scene. The aurora has its own nova.
## Separate from the random decks so these choices never perturb the motion or timing.
const ENCOUNTERS := {
	Form.BUTTERFLY: [Visitor.BUTTERFLIES, Visitor.LANTERNS],
	Form.LOTUS: [Visitor.SHOAL, Visitor.BUTTERFLIES, Visitor.LANTERNS],
	Form.KOI: [Visitor.LANTERNS, Visitor.SHOAL],
	Form.MEDUSA: [Visitor.SHOAL, Visitor.WHALE],
	Form.TREE: [Visitor.BUTTERFLIES, Visitor.LANTERNS, Visitor.CRANES],
	Form.PLANET: [Visitor.COMETS, Visitor.WHALE],
	Form.PHOENIX: [Visitor.CRANES, Visitor.COMETS, Visitor.BUTTERFLIES],
	Form.DRAGON: [Visitor.LANTERNS, Visitor.CRANES, Visitor.COMETS],
	Form.HORIZON: [Visitor.WHALE, Visitor.LANTERNS, Visitor.CRANES],
}
const VISITOR_PATCHES := [0, 19, 36, 40, 36, 36, 21]

var first_form := -1
var cycle := 0
var visitor := Visitor.NONE
var arrival := 0.0

var elapsed := 0.0
var current := Vector4.ZERO
var incoming := Vector4.ZERO
var transition := 0.0
var gesture := 0
var hold := 0.0
var duration := 0.0
var deck: Array[int] = []
var gestures: Array[int] = []
var rng := RandomNumberGenerator.new()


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
	deck.clear()
	gestures.clear()
	first_form = -1
	cycle = 0
	visitor = Visitor.NONE
	arrival = 0.0
	elapsed = 0.0
	current = cue(Form.AURORA, 0.0, rng.randf())
	gesture = -1
	prepare_next()
	hold = 3.25
	pass


func refill(bag: Array[int], count: int, first: int) -> void:
	for kind in range(first, count):
		bag.append(kind)
	for i in range(bag.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := bag[i]
		bag[i] = bag[j]
		bag[j] = swap
	pass


func visitor_for(form: int) -> Visitor:
	if cycle == 0 or form == Form.AURORA:
		return Visitor.NONE
	var choices: Array = ENCOUNTERS[form]
	return choices[(cycle - 1) % choices.size()]


## Keep two schools of fish or two flights of butterflies from arriving back
## to back. Repair only the collision and leave the random clock untouched.
func spread_encounters() -> void:
	for i in range(1, deck.size()):
		var kind := visitor_for(deck[i])
		if visitor_for(deck[i - 1]) != kind:
			continue
		for j in range(deck.size() - 1, -1, -1):
			if visitor_for(deck[j]) == kind:
				continue
			if j > 0 and visitor_for(deck[j - 1]) == kind:
				continue
			if j + 1 < deck.size() and visitor_for(deck[j + 1]) == kind:
				continue
			var other := deck[j]
			deck[j] = deck[i]
			deck[i] = other
			break
	pass


func prepare_next() -> void:
	if deck.is_empty():
		refill(deck, Form.size(), 1)
		if cycle > 0:
			spread_encounters()
		if deck.back() == first_form:
			deck.reverse()
		first_form = deck.back()
		deck.push_front(Form.AURORA)
	if gestures.is_empty():
		refill(gestures, Gesture.size(), 0)
		if gestures.back() == gesture:
			gestures.push_front(gestures.pop_back())
	incoming = cue(deck.pop_back(), 0.0, rng.randf())
	gesture = gestures.pop_back()
	hold = rng.randf_range(4.0, 6.2)
	duration = rng.randf_range(2.65, 3.21) if gesture <= Gesture.RUSH else rng.randf_range(3.41, 4.09)
	transition = 0.0
	pass


## The incoming form's clock began at the start of the crossing. Guests join
## only after its last grain arrives, independent of the length of that crossing.
func arrive() -> void:
	current = incoming
	elapsed = duration
	arrival = elapsed
	current.y = elapsed
	var form := int(current.x)
	if form == Form.AURORA:
		cycle += 1
	visitor = visitor_for(form)
	prepare_next()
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
