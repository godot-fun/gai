extends RefCounted

## Independent clocks for reflexes and one voluntary gesture at a time.
## The renderer samples these clocks without consuming random numbers.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Emotion := Motion.Emotion
enum Gesture { NONE, GLANCE, LISTEN, SHIFT, SNIFF, LICK, PANT, RUB, STRETCH, YAWN }
const DURATION: Array[float] = [0.0, 1.46, 1.94, 2.35, 1.62, 0.68, 1.64, 1.92, 2.18, 2.24]
const DOUBLE_GAP := 0.245

var rng := RandomNumberGenerator.new()
var clock := 0.0
var blink_at := 0.0
var twice := false
var flick_at := 0.0
var flick_ear := 0
var next_at := 0.0
var lick_after := 0.0
var first_seated_yawn := 0.0
var yawn_after := 0.0
var stretch_after := 0.0
var rub_after := 0.0
var choices: Array[Gesture] = []
var gesture := Gesture.NONE
var previous := Gesture.NONE
var started := 0.0
var side := 1.0
var release := 1.0
var last_action := Action.SIT
var waking := false
var noticed := false
var automatic := true
var occupied := false
var frame := Motion.Pose.new()
var blink := 0.0
var ears := Vector2.ZERO
var rub := 0.0
var stroke := 0.0


func _init() -> void:
	rng.randomize()
	reset(rng.seed)
	pass


func reset(random_seed: int) -> void:
	rng.seed = random_seed
	clock = 0.0
	blink_at = rng.randf_range(1.4, 3.8)
	twice = rng.randf() < 0.22
	flick_at = rng.randf_range(2.4, 6.1)
	flick_ear = rng.randi_range(0, 1)
	next_at = rng.randf_range(1.0, 2.6)
	lick_after = rng.randf_range(3.0, 9.0)
	first_seated_yawn = rng.randf_range(28.0, 42.0)
	yawn_after = 0.0
	stretch_after = 0.0
	rub_after = rng.randf_range(20.0, 40.0)
	choices.clear()
	gesture = Gesture.NONE
	previous = Gesture.NONE
	last_action = Action.SIT
	waking = false
	noticed = false
	pass


func play(next: Gesture, direction: float = 1.0) -> void:
	gesture = next
	started = clock
	side = direction
	release = 1.0
	if next == Gesture.LICK:
		lick_after = clock + rng.randf_range(15.0, 36.0)
	elif next == Gesture.YAWN:
		yawn_after = clock + rng.randf_range(35.0, 65.0)
	elif next == Gesture.STRETCH:
		stretch_after = clock + 9.0
	elif next == Gesture.RUB:
		rub_after = clock + rng.randf_range(35.0, 75.0)
	pass


func choose_seated(member: Motion.Member) -> Gesture:
	# Give the first quiet moment its own character. Subsequent choices
	# come from the usual bag, excluding the gesture just seen.
	if previous == Gesture.NONE:
		match member:
			Motion.Member.BLACK:
				return Gesture.GLANCE
			Motion.Member.CREAM:
				return Gesture.YAWN
			Motion.Member.PUPPY:
				return Gesture.LISTEN
	if clock >= maxf(first_seated_yawn, yawn_after):
		return Gesture.YAWN
	if clock >= rub_after:
		return Gesture.RUB
	# Draw without replacement so even a long wait has variety.
	if choices.is_empty():
		choices.assign([Gesture.GLANCE, Gesture.LISTEN, Gesture.SHIFT, Gesture.SNIFF, Gesture.PANT])
		choices.erase(previous)
	if clock >= lick_after and not choices.has(Gesture.LICK):
		choices.append(Gesture.LICK)
	return choices.pop_at(rng.randi_range(0, choices.size()-1))


## Skip expired reflexes after a stall. Never replay a queue of blinks.
func schedule_reflexes(motion: Motion) -> void:
	var blink_end := blink_at + 0.24 + (DOUBLE_GAP if twice else 0.0)
	if clock > blink_end:
		blink_at = clock + rng.randf_range(2.0, 5.6)
		twice = rng.randf() < 0.22
	if clock > flick_at + 0.42:
		flick_at = clock + rng.randf_range(3.8, 9.6)
		flick_ear = rng.randi_range(0, 1)
	var watching := motion.eye_attention > 0.32
	if watching and not noticed and motion.action in [Action.SIT, Action.WAIT, Action.THINK, Action.LIE, Action.SLEEP]:
		flick_at = clock + (0.14 if motion.action == Action.SLEEP else 0.04)
		flick_ear = 1 if motion.pointer.x >= 0.0 else 0
	noticed = watching
	pass


func advance(delta: float, motion: Motion, smug: float) -> void:
	clock += delta
	var action := motion.action
	var changed := action != last_action
	last_action = action
	if automatic:
		# Keep the first look back at the reader visible. Finish any
		# blink already in flight instead of opening the lids mid-blink.
		if changed and action == Action.SPEAK and motion.answer_strength > 0.0:
			var start := clock - motion.age
			if blink_at >= start:
				blink_at = maxf(blink_at, start + 0.44)
			elif blink_at + DOUBLE_GAP >= start:
				twice = false
		schedule_reflexes(motion)
		if motion.interacting:
			next_at = maxf(next_at, clock + 1.25)
		elif changed and action == Action.SIT:
			next_at = clock + rng.randf_range(0.65, 1.55)
		elif changed and action == Action.LIE:
			next_at = clock + rng.randf_range(1.05, 2.45)
	var awake := action == Action.SLEEP and motion.attention > 0.55
	var idle := not occupied and action in [Action.SIT, Action.LIE] and motion.greeting_age >= Motion.GREETING_SECONDS
	idle = idle and not motion.interacting and maxf(motion.eye_attention, motion.attention) < 0.05 and motion.neutral.attentive == 0.0 and smug < 0.01
	if gesture != Gesture.NONE:
		# Let an interrupted gesture settle without feeding its offsets
		# back into the gait solver or delaying an incoming Agent event.
		var allowed := idle or (awake and gesture == Gesture.STRETCH and not motion.interacting)
		if automatic and (changed or release < 1.0 or not allowed):
			# Blend straight from cheek to greeting without planting the paw in between.
			var greeting := gesture == Gesture.RUB and motion.greeting_age < Motion.GREETING_SECONDS
			release = move_toward(release, 0.0, (2.5 if greeting else 6.5)*delta)
		if clock - started >= DURATION[gesture] or release <= 0.0:
			previous = gesture
			gesture = Gesture.NONE
			if next_at <= clock:
				next_at = clock + rng.randf_range(2.1, 5.3)
	if automatic and gesture == Gesture.NONE:
		if awake and not waking and not motion.interacting and clock >= stretch_after:
			play(Gesture.STRETCH)
		elif idle and clock >= next_at and motion.age > motion.transition and blink_at - clock > 0.27:
			if action == Action.SIT:
				play(choose_seated(motion.profile.member), -1.0 if rng.randf() < 0.5 else 1.0)
			elif clock >= yawn_after:
				play(Gesture.YAWN)
	waking = awake
	pass


static func pulse(t: float, start: float, peak: float, end: float, stop: float) -> float:
	return smoothstep(start, peak, t)*(1.0 - smoothstep(end, stop, t))


static func blink_curve(t: float) -> float:
	return pulse(t, 0.0, 0.064, 0.094, 0.219)


## Fast contraction and a smaller rebound around the ear base.
static func flick(t: float) -> float:
	return pulse(t, 0.0, 0.084, 0.098, 0.21) - 0.27*pulse(t, 0.17, 0.25, 0.26, 0.41)


func compose(base: Motion.Pose, smug: float) -> Motion.Pose:
	var since := clock - blink_at
	blink = blink_curve(since)
	if twice:
		blink = maxf(blink, blink_curve(since - DOUBLE_GAP))
	ears = Vector2.ZERO
	rub = 0.0
	stroke = 0.0
	# Keep an intentional starry look or worried glance readable.
	var reflex := (1.0-base.grip)*(1.0-base.worry)*(1.0-base.face.stars)
	blink *= reflex
	ears[flick_ear] = flick(clock-flick_at)*reflex*(1.0-base.shut)
	if gesture == Gesture.NONE:
		return base
	frame.mix_from(base, base, 1.0)
	var t := clock - started
	var weight := smoothstep(0.0, 1.0, release)*(1.0-smug)
	var near := 1 if side > 0.0 else 0
	match gesture:
		Gesture.GLANCE, Gesture.LISTEN:
			var listen := gesture == Gesture.LISTEN
			var hold := 1.08 if listen else 0.69
			var eyes := pulse(t, 0.0, 0.084, hold, hold+0.19)*weight
			var turn := pulse(t, 0.12, 0.54, hold+0.12, hold+0.75)*weight
			frame.glance += Vector2(0.081*side, 0.031 if listen else -0.012)*eyes
			frame.look += Vector3(-0.078 if listen else 0.024, 0.29*side, (0.28 if listen else 0.07)*side)*turn
			ears[near] = flick(t-0.074)*weight
			if listen:
				frame.emote(Emotion.CURIOUS, turn)
				frame.tail_open = lerpf(frame.tail_open, 0.94, turn)
				frame.tail_drop *= 1.0-turn
				frame.wag += 0.54*pulse(t, 0.28, 0.66, 1.22, 1.92)*weight
		Gesture.SHIFT:
			var lean := pulse(t, 0.0, 0.65, 1.39, 2.27)*weight
			frame.body += Vector3(0.082*side, 0.0, -0.028)*lean
			frame.head += Vector3(0.132*side, -0.044, -0.034)*pulse(t, 0.09, 0.74, 1.46, 2.35)*weight
			frame.look.z -= 0.095*side*lean
			frame.tail.z += 0.12*side*lean
		Gesture.SNIFF:
			var lower := pulse(t, 0.0, 0.48, 1.03, 1.62)*weight
			var sniff := lower*sin(17.0*t)
			frame.sniff = 0.5*(lower+sniff)
			frame.head += Vector3(0.055*side, -0.14, 0.11)*lower
			frame.head.z += 0.025*sniff
			frame.look += Vector3(0.35, 0.18*side, -0.046*side)*lower
			frame.look.x += 0.046*sniff
			frame.glance.y -= 0.05*pulse(t, 0.0, 0.13, 0.94, 1.33)*weight
			frame.face.smile = lerpf(frame.face.smile, 0.26, lower)
		Gesture.LICK:
			lick_nose(frame, t, side, weight)
		Gesture.PANT:
			var pant := pulse(t, 0.0, 0.28, 1.22, 1.64)*weight
			frame.pant = maxf(base.pant, pant*(0.91 + 0.09*sin(13.0*t)))
			frame.look.x -= 0.069*pant
			frame.wag += 0.45*pant
		Gesture.RUB:
			# Lean onto the far foreleg before the near pad leaves the floor.
			var lean := pulse(t, 0.0, 0.36, 1.51, 1.92)*weight
			rub = pulse(t, 0.15, 0.59, 1.32, 1.78)*weight*(1.0-base.stand)*(1.0-base.wave)
			stroke = sin(TAU*(t-0.59)/0.37)*pulse(t, 0.51, 0.66, 1.24, 1.39)
			frame.body.x -= 0.067*lean
			frame.head += Vector3(-0.075, -0.136 + 0.022*stroke, 0.008)*lean
			frame.look.z -= (0.17 + 0.041*stroke)*lean
			frame.face.eye_open.y *= 1.0 - rub
			frame.face.blush = lerpf(frame.face.blush, 0.49, rub)
			ears[1] = 0.45*rub*(1.0+0.32*stroke)
		Gesture.STRETCH:
			stretch(t, weight*base.down)
		Gesture.YAWN:
			yawn(t, weight)
	return frame


static func lick_nose(pose: Motion.Pose, t: float, direction: float, weight: float) -> void:
	var lift := pulse(t, 0.075, 0.24, 0.33, 0.52)*weight
	pose.lick = Vector2(direction*lerpf(-0.45, 0.92, smoothstep(0.16, 0.47, t)), lift)
	pose.look.x -= 0.11*pulse(t, 0.0, 0.25, 0.34, 0.68)*weight
	pose.shut = maxf(pose.shut, 0.84*pulse(t, 0.12, 0.23, 0.28, 0.46)*weight)
	pass


func stretch(t: float, weight: float) -> void:
	var reach := pulse(t, 0.03, 0.7, 1.23, 2.02)*weight
	var arch := pulse(t, 0.22, 0.93, 1.29, 2.18)*weight
	for i in 2:
		frame.paws[i].z += 0.145*reach
	frame.body += Vector3(0.0, 0.17, -0.075)*arch
	frame.tilt.x += 0.29*arch
	frame.head += Vector3(0.0, -0.12, 0.034)*reach
	frame.look.x -= 0.115*reach
	frame.ears += 0.19*arch
	frame.tail_drop *= 1.0-0.75*arch
	frame.wag += 0.63*arch
	frame.shut = maxf(frame.shut, 0.92*pulse(t, 0.33, 0.76, 1.16, 1.76)*weight)
	pass


func yawn(t: float, weight: float) -> void:
	var inhale := pulse(t, 0.08, 0.94, 1.24, 2.13)*weight
	var gape := pulse(t, 0.32, 0.99, 1.29, 1.79)*weight
	frame.head += Vector3(0.0, 0.12, -0.096)*inhale
	frame.look.x -= 0.34*inhale
	frame.look.x += 0.083*pulse(t, 1.69, 1.94, 1.96, 2.24)*weight
	frame.ears += 0.34*gape
	frame.shut = maxf(frame.shut, pulse(t, 0.12, 0.69, 1.42, 2.08)*weight)
	frame.face.eye_curve = lerpf(frame.face.eye_curve, 1.15, inhale)
	frame.face.smile = lerpf(frame.face.smile, 0.22, inhale)
	frame.face.mouth_width = lerpf(frame.face.mouth_width, 0.92, inhale)
	frame.face.jaw = lerpf(frame.face.jaw, 1.52, gape)
	pass
