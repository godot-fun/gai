extends RefCounted

## Visible time only. A dedicated random stream keeps the blink and typing sequences stable.
enum Beat { NONE, BREAK, NOTE, FIREFLY, BUTTERFLY, FISH }
const LENGTH := [0.0, 4.65, 4.3, 4.5, 4.45, 4.3]
# VisualControl recreates the actor for each run. Remember only timing and
# the last prop in this process, never session IDs or user content.
static var next_rare_ms := 0
static var recent_rare := Beat.NONE
static var recent_prop := Beat.NONE
var live := false
var rng := RandomNumberGenerator.new()
var beat := Beat.NONE
var previous := Beat.NONE
var last_rare := Beat.NONE
var clock := 0.0
var time := 0.0
var due := 0.0
var rare_due := 0.0
var effort := 0.0
var break_due := 0.0
var last_start := -100.0
var weight := 0.0
var interrupted := false
var gaze := Vector2.ZERO
var rub := 0.0
var comb := 0.0
var swat := 0.0
var sneeze := 0.0
var flick := 0.0
var taps := Vector2.ZERO
var surprise := 0.0
var spot := Vector2.ZERO
var landing := 0.0
var finish_rub := false


func _init() -> void:
	due = rng.randf_range(8.0, 19.0)
	pass


func begin_session() -> void:
	interrupted = true
	live = true
	previous = recent_prop
	last_rare = recent_rare
	rare_due = clock + maxf(0.0, (next_rare_ms - Time.get_ticks_msec()) * 0.001)
	pass


func start(next: Beat) -> void:
	beat = next
	previous = next
	last_start = clock
	time = 0.0
	interrupted = false
	due = clock + rng.randf_range(46.0, 82.0)
	if next == Beat.BREAK:
		break_due = clock + 95.0
		effort = 0.0
	elif next in [Beat.BUTTERFLY, Beat.FISH]:
		rare_due = clock + 180.0
		last_rare = next
		if live:
			recent_rare = next
			next_rare_ms = Time.get_ticks_msec() + 180000
	if live and next != Beat.BREAK:
		recent_prop = next
	pass


func choose() -> Beat:
	if clock >= rare_due and rng.randf() < 0.16:
		if last_rare == Beat.NONE:
			return Beat.FISH if rng.randf() < 0.5 else Beat.BUTTERFLY
		return Beat.FISH if last_rare == Beat.BUTTERFLY else Beat.BUTTERFLY
	if previous == Beat.NOTE:
		return Beat.FIREFLY
	if previous == Beat.FIREFLY:
		return Beat.NOTE
	return Beat.NOTE if rng.randf() < 0.5 else Beat.FIREFLY


static func pulse(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))


## Only start in a clear window. Never finish an interrupted story over a new tool.
func advance(delta: float, working: bool, available: bool, clear_window: bool, closing: float) -> void:
	clock += delta
	effort = minf(40.0, effort + delta) if working else maxf(0.0, effort - delta * 0.28)
	rub = pulse(closing, 0.78, 1.15, 1.53, 1.92) if finish_rub else 0.0
	comb = 0.0
	swat = 0.0
	flick = 0.0
	sneeze = 0.0
	surprise = 0.0
	taps = Vector2.ZERO
	landing = 0.0
	if beat == Beat.NONE and available and clear_window:
		if effort >= 32.0 and clock >= break_due and clock - last_start >= 18.0:
			start(Beat.BREAK)
		elif clock >= due:
			start(choose())
	if beat == Beat.NONE:
		return
	interrupted = interrupted or not available
	if interrupted:
		weight = move_toward(weight, 0.0, delta * 7.0)
	else:
		time += delta
		weight = pulse(time, 0.0, 0.32, LENGTH[beat] - 0.48, LENGTH[beat])
	if weight <= 0.0 and (interrupted or time >= LENGTH[beat]):
		beat = Beat.NONE
		return
	var t := time
	match beat:
		Beat.BREAK:
			rub = maxf(rub, weight * pulse(t, 0.18, 0.67, 1.35, 1.84))
			comb = weight * pulse(t, 1.56, 2.08, 2.76, 3.24)
			flick = pulse(t, 2.62, 2.85, 2.93, 3.21) * weight
			taps = weight * Vector2(pulse(t, 3.33, 3.47, 3.54, 3.72), pulse(t, 3.65, 3.8, 3.88, 4.09))
			gaze = Vector2(-0.3, -0.34 - 0.5 * smoothstep(2.9, 3.35, t))
			return
		Beat.NOTE:
			spot = Vector2(536 - 166 * smoothstep(0.0, 1.89, t) + 42 * sin(t * 5.0), 18 + 103 * smoothstep(0.0, 2.0, t))
			landing = smoothstep(1.12, 1.86, t) * (1.0 - smoothstep(2.53, 3.18, t))
			flick = weight * pulse(t, 2.27, 2.5, 2.59, 2.87)
			if t > 2.53:
				var u := smoothstep(2.53, 4.22, t)
				spot = Vector2(372 - 292 * u + 29 * sin(u * TAU), 76 - 34 * sin(u * PI) + 229 * u * u)
		Beat.FIREFLY:
			spot = Vector2(520 - 121 * sin(t * 1.5) + 26 * sin(t * 5.0), 116 + 66 * cos(t * 2.8))
			spot.x = minf(spot.x, 564.0 - 15.0 * sin(t * 5.0))
			landing = pulse(t, 1.24, 2.04, 2.68, 3.47)
			swat = weight * pulse(t, 1.42, 2.02, 2.74, 3.39)
			surprise = weight * pulse(t, 2.72, 2.86, 3.01, 3.39)
		Beat.BUTTERFLY:
			spot = Vector2(523 - 157 * smoothstep(0.12, 1.76, t) + 35 * sin(t * 4.0), 77 + 34 * sin(t * 3.0))
			landing = pulse(t, 1.03, 1.91, 2.78, 3.37)
			sneeze = weight * pulse(t, 2.71, 2.88, 2.94, 3.19)
			surprise = weight * pulse(t, 2.23, 2.68, 2.79, 3.18)
			if t > 2.78:
				var u := smoothstep(2.78, 4.37, t)
				spot = Vector2(375 + 178 * u, 192 - 142 * sqrt(u) + 19 * sin(u * TAU))
		Beat.FISH:
			var u := clampf((t - 0.35) / 3.3, 0.0, 1.0)
			spot = Vector2(145 + 344 * sin(PI * u), 326 - 59 * sin(PI * u) - 18 * absf(sin(TAU * u)))
			swat = weight * pulse(t, 1.26, 1.96, 2.12, 2.64)
			landing = pulse(t, 1.55, 1.95, 2.09, 2.44)
			surprise = weight * pulse(t, 0.28, 0.57, 1.33, 1.88)
			flick = weight * pulse(t, 3.48, 3.64, 3.74, 4.05)
	gaze = ((spot - Vector2(350, 188)) / Vector2(157, -118)).limit_length(1.0)
	if beat == Beat.BUTTERFLY:
		gaze = gaze.lerp(Vector2(0, -0.78), landing)
	elif beat == Beat.FIREFLY:
		gaze = gaze.lerp(Vector2(0.86, -0.48), landing)
	pass
