extends RefCounted

## Affect is local to the character. Only the outcome of work or contact
## matters, never the prompt, file names, content or pointer coordinates.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action

## Only these values survive replacement of the overlay within this process.
static var completed := 0
static var home := 1.0
static var total_pats := 0
static var last_visit := -1.0

var energy := 0.83
var curiosity := 0.62
var excitement := 0.0
var focus := 0.0
var confidence := 0.5
var affection := 0.0
var sleepy := 0.0
var fondness := 0.0
var night := 0.0
var pats := 0
var since_pat := INF


func set_familiarity(runs: int, contacts: int) -> void:
	fondness = 1.0 - exp(-0.015*runs - 0.064*contacts)
	pass


func greet(now: float) -> void:
	set_familiarity(completed, total_pats)
	if last_visit >= 0.0:
		var reunion := smoothstep(3600.0, 72000.0, now - last_visit)
		excitement = maxf(excitement, reunion*(0.43 + 0.45*fondness))
	last_visit = now
	pass


static func complete(x: float) -> void:
	completed += 1
	home = 1.0 if x >= 0.5 else 0.0
	pass


func pet() -> void:
	pats = pats + 1 if since_pat < 9.0 else 1
	since_pat = 0.0
	affection = minf(1.0, affection + 0.42)
	excitement = minf(1.0, excitement + 0.23)
	pass


func result(failed: bool, recovered: bool) -> void:
	confidence = clampf(confidence + (-0.21 if failed else 0.26 if recovered else 0.085), 0.0, 1.0)
	excitement = clampf(excitement + (-0.22 if failed else 0.64 if recovered else 0.13), 0.0, 1.0)
	pass


func advance(delta: float, motion: Motion, busy: bool) -> void:
	since_pat += delta
	var active := motion.action in [Action.RUN, Action.CHASE, Action.DIG, Action.JUMP]
	var asleep := motion.action == Action.SLEEP
	focus = move_toward(focus, 1.0 if busy else 0.0, delta*1.2)
	var rate := 0.036 if asleep else -0.014 if active else 0.007
	energy = clampf(energy + delta*rate, 0.0, 1.0)
	excitement = move_toward(excitement, 0.0, delta*0.034)
	affection = move_toward(affection, 0.0, delta*0.009)
	confidence = move_toward(confidence, 0.5, delta*0.0018)
	curiosity = clampf(0.18 + 0.50*energy + 0.21*confidence + 0.12*affection - 0.53*focus, 0.0, 1.0)
	sleepy = clampf(0.72*(1.0-energy) + 0.42*night - 0.33*excitement, 0.0, 1.0)
	pass
