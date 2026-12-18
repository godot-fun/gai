extends RefCounted

## The first component controls the speed of flow, the second controls
## warmth, the third controls how strongly the object concentrates light.
enum Mood { CALM, CURIOUS, FOCUSED, BUSY, UNCERTAIN, SATISFIED }
const EXPRESSIONS := [
	Vector3(0.81, -0.05, 0.06), Vector3(1.05, -0.16, 0.32),
	Vector3(1.18, -0.09, 0.66), Vector3(1.36, 0.14, 0.84),
	Vector3(0.86, 0.39, 0.38), Vector3(0.92, 0.31, 0.51),
]
const MEMORY := 5
var rng := RandomNumberGenerator.new()
var remaining: Array[int] = []
var history: Array[int] = []
var duration := 5.4
var mood := Mood.CALM
var expression: Vector3 = EXPRESSIONS[Mood.CALM]
var uncertain_time := 0.0
var direction := 1.0
var rounds := 0


func reset(session_id: int) -> void:
	rng.seed = hash(session_id) ^ Time.get_ticks_usec()
	remaining.clear()
	history.clear()
	rounds = 0
	uncertain_time = 0.0
	mood = Mood.CALM
	expression = EXPRESSIONS[mood]
	pass


func begin(form: int, pace: float) -> void:
	duration = clampf(rng.randf_range(4.65, 7.32) * pace, 3.4, 9.8)
	direction = -1.0 if rng.randf() < 0.5 else 1.0
	if history.is_empty() or history.back() != form:
		history.append(form)
		if history.size() > MEMORY:
			history.pop_front()
	pass


func express(state: Mood, delta: float) -> void:
	uncertain_time = maxf(0.0, uncertain_time - delta)
	mood = state
	expression = expression.lerp(EXPRESSIONS[state], 1.0 - exp(-delta * 3.8))
	pass


## Choose without replacement. Related shapes get the strongest weight,
## with room for a surprise and a penalty for recently visited subjects.
func choose(current: int, cycle: Array, related: Array, rare: Array, projections: Dictionary = {}) -> int:
	if not cycle.has(current):
		return cycle.front()
	if remaining.is_empty():
		for form: int in cycle:
			if form != cycle.front():
				remaining.append(form)
		rounds += 1
		if current != cycle.front():
			return cycle.front()
	remaining.erase(current)
	var total := 0.0
	var pick: int = cycle.front()
	# Evenly distribute the longer camera shots over the shuffle bag. Each
	# sculpture still appears exactly once, including the first one after CORE.
	var left := 0
	for candidate in remaining:
		if projections.has(candidate):
			left += 1
	var shots := 0
	for candidate: int in cycle:
		if projections.has(candidate):
			shots += 1
	var next_shot := left > 0 and remaining.size() * shots <= left * (cycle.size() - 1)
	for candidate in remaining:
		if projections.has(candidate) != next_shot:
			continue
		var weight := 8.0 if related.has(candidate) else 1.0
		if rare.has(candidate):
			weight *= 0.43
		if history.has(candidate):
			weight *= 0.06
		total += weight
		if rng.randf() * total < weight:
			pick = candidate
	remaining.erase(pick)
	return pick


func reasoning(current: int, choices: Array) -> int:
	var eligible: Array[int] = []
	for form: int in choices:
		if form != current and not history.has(form):
			eligible.append(form)
	if eligible.is_empty():
		for form: int in choices:
			if form != current and history.find(form) < history.size() - 2:
				eligible.append(form)
	return choices.front() if eligible.is_empty() else eligible[rng.randi_range(0, eligible.size() - 1)]
