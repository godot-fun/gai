extends RefCounted

## The light follows the material coordinates of the sheet. Pointer and tool
## positions stay in screen coordinates so their wakes never move on resize.

const Wind := preload("LatticeWind.gd")
const MAX_PULSES := 6
const PULSE_SECONDS := 1.6
const RELEASE_SECONDS := 1.05
const CYCLE := 22.0
const FOLLOW := 4.8
const DECAY := 1.55
const CENTER := Vector2(0.5, 0.5)

static var wind := Wind.new(CYCLE)

var elapsed := 0.0
var flow := 0.0
var momentum := 0.0
var energy := 0.0
var reasoning := 0.0
var crest := 1.0
var release := 0.0
var finishing := false
var completed := false
var pointer := CENTER
var wake := CENTER
var pointer_opacity := 0.0
var pointer_inside := false
## xy is the source, z is normalized age, w is signed strength (negative on failure).
var pulses := PackedVector4Array()


func _init() -> void:
	pulses.resize(MAX_PULSES)
	pass


func feed(length: int, thinking: bool) -> void:
	if length <= 0 or finishing:
		return
	var strength := minf(0.56, 0.024 + float(length) * 0.006)
	momentum = minf(1.0, momentum + strength * (0.54 if thinking else 1.0))
	reasoning = minf(1.0, reasoning + strength) if thinking else reasoning * 0.72
	pass


func sweep() -> void:
	if finishing:
		return
	if crest >= 1.0:
		crest = 0.0
	momentum = maxf(momentum, 0.44)
	pass


func ripple(center: Vector2, strength: float) -> void:
	# A batch of the same tool can arrive in a single frame. Keep one wave
	# per origin in that instant, with failures taking precedence.
	for index in MAX_PULSES:
		var active := pulses[index]
		if active.w != 0.0 and active.z < 0.055 and center.is_equal_approx(Vector2(active.x, active.y)):
			if active.w > 0.0 and (strength < 0.0 or strength > active.w):
				active.w = strength
				pulses[index] = active
			return
	for index in range(MAX_PULSES - 1, 0, -1):
		pulses[index] = pulses[index - 1]
	pulses[0] = Vector4(center.x, center.y, 0.0, strength)
	pass


func finish(failed: bool, cancelled: bool) -> void:
	finishing = true
	completed = not (cancelled or failed)
	momentum = 0.0
	if cancelled:
		pulses.fill(Vector4.ZERO)
	elif failed:
		ripple(CENTER, -1.0)
	elif crest >= 0.96:
		crest = 0.0
	pass


## Two exponential followers give a short, continuous wake even on fast moves.
func follow_pointer(delta: float, target: Vector2, inside: bool) -> void:
	if inside:
		if not pointer_inside and pointer_opacity < 0.01:
			pointer = target
			wake = target
		pointer = pointer.lerp(target, 1.0 - exp(-delta * 21.0))
	wake = wake.lerp(pointer, 1.0 - exp(-delta * 6.0))
	pointer_inside = inside
	pointer_opacity = lerpf(pointer_opacity, 1.0 if inside else 0.0, 1.0 - exp(-delta * (7.0 if inside else 5.0)))
	pass


## Weights for the long wave, crossing, knot and blossom. The fan is
## the halfway point on the return from the blossom to the long wave.
func shape_weights() -> Vector4:
	var phase := fposmod(flow, CYCLE)
	var crossing := smoothstep(2.65, 4.85, phase)
	var knot := smoothstep(7.2, 9.5, phase)
	var petals := smoothstep(12.3, 14.7, phase)
	var tide := smoothstep(18.6, CYCLE, phase)
	return Vector4(1.0 - crossing + tide, crossing - knot, knot - petals, petals - tide)


## The inner folds open a little after the tips. The strip has already
## returned to the tide when this phase wraps at the end of the cycle.
func bloom_progress() -> float:
	return smoothstep(13.25, 16.55, fposmod(flow, CYCLE))


func advance(delta: float) -> void:
	elapsed += delta
	# Integrate both the decaying input and its low-pass response exactly.
	# The sheet travels the same distance at different render rates.
	var previous := energy
	var decay := exp(-delta * DECAY)
	var follow := exp(-delta * FOLLOW)
	energy = previous * follow + momentum * FOLLOW * (decay - follow) / (FOLLOW - DECAY)
	var boost := momentum * (1.0 - decay) / DECAY - (energy - previous) / FOLLOW
	flow += 0.46 * (delta + boost)
	momentum *= decay
	reasoning *= exp(-delta * 0.8)
	crest = minf(1.0, crest + delta / (0.86 if finishing else 2.5))
	if finishing:
		release = minf(1.0, release + delta / RELEASE_SECONDS)
	for index in MAX_PULSES:
		var wave := pulses[index]
		if wave.w != 0.0:
			wave.z += delta / PULSE_SECONDS
			pulses[index] = wave if wave.z < 1.0 else Vector4.ZERO
	pass
