class_name LiquidFrequencyClimax
extends RefCounted

## Climax / "explode and rebirth" state machine, ported from the reference's `climax.ts`.
##
##   pre      twist → inner energy charge → anticipation squeeze (or collapse)
##   BURST    one frame: shards get their impulse, flash, shock ring
##   scatter  liquid is gone, fragments fly free
##   gather   central gravity pulls fragments home in a spiral
##   reform   liquid regrows from the centre with an elastic overshoot
##
## The reference fires this on a detected musical drop. The agent has no audio, so a run that
## finishes — or a deliberate double-click — is the drop: the sculpture bursts, the fragments are
## pulled back in, the metal regrows, and only then does the overlay fade.

enum Phase { IDLE, PRE, SCATTER, GATHER, REFORM }

## A detected drop: burst almost immediately. Kept for parity with the reference's timings.
const DROP_PRE := 0.16
const DROP_SCATTER := 2.4
const DROP_GATHER := 2.7
const DROP_REFORM := 1.2
## A run finishing: long enough to read as a deliberate sequence before the overlay fades.
const RUN_PRE := 0.9
const RUN_SCATTER := 2.2
const RUN_GATHER := 2.4
const RUN_REFORM := 1.2

var phase: Phase = Phase.IDLE
var elapsed: float = 0.0
var pre: float = RUN_PRE
var scatter: float = RUN_SCATTER
var gather_seconds: float = RUN_GATHER
var reform: float = RUN_REFORM
var burst: bool = false
var reseed: bool = false
var count: int = 0

var twist: float = 0.0
var charge: float = 0.0
var explode: float = 0.0
var liquid: float = 1.0
var flash: float = 0.0
var shock: float = -1.0
var gather: float = 0.0
var heat: float = 0.0
var collapse: float = 0.0

var burst_done := false
var reseed_done := false


func is_active() -> bool:
	return phase != Phase.IDLE
	pass


## Normalised progress through the whole sequence, for anything that wants to watch it.
func progress() -> float:
	if phase == Phase.IDLE:
		return 0.0
	return minf(1.0, elapsed / maxf(pre + scatter + gather_seconds + reform, 0.001))
	pass


func trigger(p_pre: float, p_scatter: float, p_gather: float, p_reform: float) -> bool:
	if phase != Phase.IDLE:
		return false
	pre = p_pre
	scatter = p_scatter
	gather_seconds = p_gather
	reform = p_reform
	phase = Phase.PRE
	elapsed = 0.0
	burst_done = false
	reseed_done = false
	count += 1
	return true
	pass


func update(delta: float) -> void:
	burst = false
	reseed = false
	flash *= exp(-delta * 3.4)
	if shock >= 0.0:
		shock += delta / 1.5
		if shock > 1.0:
			shock = -1.0

	if phase == Phase.IDLE:
		var k := 1.0 - exp(-delta * 3.0)
		twist -= twist * k
		charge -= charge * k
		explode -= explode * k
		gather -= gather * k
		heat -= heat * k
		collapse -= collapse * k
		liquid += (1.0 - liquid) * k
		return

	elapsed += delta
	var b := pre
	var s := b + scatter
	var g := s + gather_seconds
	var r := g + reform
	var t := elapsed

	if t < b:
		phase = Phase.PRE
		var k := t / pre
		twist = pow(smooth_step(0.0, 1.0, k), 1.4)
		charge = smooth_step(0.2, 1.0, k)
		collapse = k * k
		heat = charge * 0.6
		liquid = 1.0 + 0.08 * charge - 0.2 * smooth_step(0.82, 1.0, k)
		explode = 0.0
		gather = 0.0
		return

	if not burst_done:
		burst_done = true
		burst = true
		flash = 1.0
		shock = 0.0

	if t < s:
		phase = Phase.SCATTER
		var lt := t - b
		liquid = exp(-lt * 20.0)
		explode = 1.0
		gather = 0.0
		twist *= exp(-delta * 2.0)
		charge *= exp(-delta * 5.0)
		collapse *= exp(-delta * 10.0)
		heat = exp(-lt * 2.4)
		return

	if t < g:
		phase = Phase.GATHER
		if not reseed_done:
			reseed_done = true
			reseed = true
		var k := (t - s) / gather_seconds
		gather = k
		explode = 1.0
		liquid = smooth_step(0.5, 1.0, k) * 0.5
		heat = maxf(heat * exp(-delta * 1.5), 0.18 * sin(k * PI))
		twist *= exp(-delta * 2.0)
		charge *= exp(-delta * 4.0)
		return

	if t < r:
		phase = Phase.REFORM
		var k := (t - g) / reform
		gather = 1.0
		explode = 1.0 - smooth_step(0.0, 0.8, k)
		liquid = 0.5 + 0.5 * elastic(k)
		heat *= exp(-delta * 3.0)
		return

	phase = Phase.IDLE
	liquid = 1.0
	pass


static func smooth_step(edge_a: float, edge_b: float, x: float) -> float:
	var t := clampf((x - edge_a) / (edge_b - edge_a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
	pass


static func elastic(x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x >= 1.0:
		return 1.0
	return pow(2.0, -9.0 * x) * sin((x * 10.0 - 0.75) * (TAU / 3.0)) + 1.0
	pass
