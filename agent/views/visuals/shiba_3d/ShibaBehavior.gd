extends RefCounted

## Occasional whole-body gestures. Only one can own the body at a time.
## Interrupt over a short release without holding up the Director or speech.
const Idle := preload("ShibaIdle.gd")
const Mind := preload("ShibaMind.gd")
const Motion := Idle.Motion
const Action := Motion.Action
const Emotion := Motion.Emotion
enum Act { NONE, SHAKE, SNEEZE, SCRATCH, BOW, PEEK, DREAM, REFUSE, CUDDLE }
const LENGTH: Array[float] = [0.0, 1.57, 1.69, 2.22, 2.12, 1.95, 2.78, 1.84, 2.02]
const AWAKE := [Act.SHAKE, Act.SNEEZE, Act.SCRATCH, Act.BOW, Act.REFUSE, Act.CUDDLE]

var rng := RandomNumberGenerator.new()
var act := Act.NONE
var previous := Act.NONE
var choices: Array[Act] = []
var age := 0.0
var release := 1.0
var cooldown := 0.0
var nap_after := 0.0
var frame := Motion.Pose.new()
var scratch := 0.0
var kick := 0.0
var automatic := true


func _init() -> void:
	reset(rng.seed)
	pass


func reset(random_seed: int) -> void:
	rng.seed = random_seed
	cooldown = rng.randf_range(3.3, 4.6)
	nap_after = rng.randf_range(5.0, 9.0)
	choices.clear()
	previous = Act.NONE
	play(Act.NONE)
	pass


func play(next: Act) -> void:
	age = 0.0
	release = 1.0
	act = next
	if act != Act.NONE:
		previous = act
		cooldown = rng.randf_range(14.0, 31.0)
		nap_after = rng.randf_range(14.0, 29.0)
	pass


func choose(mind: Mind) -> Act:
	if choices.is_empty():
		choices.assign(AWAKE)
		choices.erase(previous)
	var preferred := Act.BOW if mind.curiosity > 0.65 else Act.REFUSE
	if mind.affection > 0.48:
		preferred = Act.CUDDLE
	elif mind.sleepy > 0.46:
		preferred = Act.SCRATCH
	if rng.randf() < 0.47 and choices.has(preferred):
		choices.erase(preferred)
		return preferred
	return choices.pop_at(rng.randi_range(0, choices.size()-1))


func advance(delta: float, motion: Motion, idle: Idle, mind: Mind, free: bool) -> void:
	age += delta
	cooldown = maxf(0.0, cooldown-delta)
	if motion.interacting:
		cooldown = maxf(cooldown, 1.6)
	var sleeping := motion.action == Action.SLEEP
	if sleeping:
		nap_after = maxf(0.0, nap_after-delta)
	var available := free and not motion.interacting and motion.greeting_age >= Motion.GREETING_SECONDS
	available = available and maxf(motion.eye_attention, motion.attention) < 0.1
	if act != Act.NONE:
		var allowed := sleeping if act in [Act.PEEK, Act.DREAM] else motion.action == Action.SIT
		if automatic and (not available or not allowed or release < 1.0):
			release = move_toward(release, 0.0, 5.2*delta)
		if age >= LENGTH[act] or release <= 0.0:
			play(Act.NONE)
			idle.next_at = maxf(idle.next_at, idle.clock + 1.9)
		return
	if not automatic or not available or not idle.automatic or idle.gesture != Idle.Gesture.NONE or motion.age < 0.59:
		return
	if sleeping and nap_after <= 0.0:
		play(Act.PEEK if previous == Act.DREAM or (previous != Act.PEEK and rng.randf() < 0.43) else Act.DREAM)
	elif motion.action == Action.SIT:
		if mind.pats >= 3 and mind.since_pat < 7.0 and previous != Act.CUDDLE:
			mind.pats = 0
			play(Act.CUDDLE)
		elif cooldown <= 0.0:
			play(choose(mind))
	pass


func compose(base: Motion.Pose, mind: Mind) -> Motion.Pose:
	scratch = 0.0
	kick = 0.0
	frame.mix_from(base, base, 1.0)
	var warm := (1.0-base.worry)*(1.0-base.asleep)*(1.0-base.grip)
	var friendly := (0.68*mind.affection + 0.18*mind.fondness)*warm
	var proud := maxf(0.0, mind.confidence-0.5)*warm
	frame.face.blush = maxf(frame.face.blush, 0.61*friendly)
	frame.wag += (0.35*mind.excitement + 0.21*friendly + 0.28*proud)*warm
	frame.head.y += 0.095*proud*(1.0-base.down)
	frame.look.x -= 0.12*proud
	frame.ears += 0.13*mind.sleepy*(1.0-mind.focus)*warm
	frame.face.brow_slope += Vector2.ONE*maxf(0.0, 0.5-mind.confidence)*mind.focus*0.29
	var w := smoothstep(0.0, 1.0, release)
	var t := age
	match act:
		Act.SHAKE:
			shake(t, w)
		Act.SNEEZE:
			sneeze(t, w)
		Act.SCRATCH:
			scratch_ear(t, w)
		Act.BOW:
			play_bow(t, w)
		Act.PEEK:
			var peek := Idle.pulse(t, 0.18, 0.55, 1.22, 1.84)*w
			frame.shut *= 1.0-peek
			frame.face.eye_open = frame.face.eye_open.lerp(Vector2(0.0, 0.86), peek)
			frame.glance.x += 0.069*peek
			frame.ear_bias -= 0.41*peek
			frame.look.z -= 0.11*peek
		Act.DREAM:
			dream(t, w)
		Act.REFUSE:
			var sit := Idle.pulse(t, 0.0, 0.46, 1.19, 1.84)*w
			frame.body.z -= 0.137*sit
			frame.head += Vector3(0.14, -0.08, -0.17)*sit
			frame.look += Vector3(-0.16, 0.64, 0.23)*sit
			frame.emote(Emotion.SMUG, sit)
			frame.glance.x -= 0.083*Idle.pulse(t, 0.43, 0.58, 1.27, 1.57)*w
			frame.ear_bias += 0.35*sit
		Act.CUDDLE:
			var nuzzle := Idle.pulse(t, 0.0, 0.55, 1.48, 2.02)*w
			var sway := sin(6.1*t)*nuzzle
			frame.head += Vector3(0.12*sway, 0.06*nuzzle, 0.14*nuzzle)
			frame.look += Vector3(-0.17*nuzzle, 0.16*nuzzle, 0.24*sway)
			frame.emote(Emotion.HAPPY, nuzzle)
			frame.ears += 0.44*nuzzle
			frame.wag += 1.02*nuzzle
	return frame


func shake(t: float, weight: float) -> void:
	var wind := Idle.pulse(t, 0.0, 0.21, 0.22, 0.44)*weight
	var beat := TAU*(3.9*t - 0.56*t*t)
	var toss := sin(beat)*Idle.pulse(t, 0.17, 0.39, 0.94, 1.32)*weight
	var twist := sin(beat-1.26)*Idle.pulse(t, 0.27, 0.49, 1.03, 1.44)*weight
	frame.look += Vector3(0.15*wind, 0.38*toss-0.20*wind, 0.33*toss)
	frame.head += Vector3(0.106*toss, -0.132*wind, 0.0)
	frame.tilt.z += 0.102*twist
	frame.body.x += 0.062*twist
	frame.ear_bias += 0.36*twist
	frame.shut = maxf(frame.shut, Idle.pulse(t, 0.08, 0.30, 1.10, 1.37)*weight)
	frame.tail.y += 0.4*sin(beat-2.4)*Idle.pulse(t, 0.32, 0.59, 1.11, 1.57)*weight
	pass


func sneeze(t: float, weight: float) -> void:
	var inhale := Idle.pulse(t, 0.04, 0.63, 0.69, 0.85)*weight
	var sneeze_now := exp(-95.0*pow(t-0.87, 2))*weight
	var bounce := exp(-46.0*pow(t-1.13, 2))*weight
	frame.look.x += -0.34*inhale + 0.65*sneeze_now - 0.14*bounce
	frame.head.y += 0.12*inhale - 0.39*sneeze_now + 0.047*bounce
	frame.head.z += -0.08*inhale + 0.16*sneeze_now + 0.023*inhale*sin(33.0*t)
	frame.compression += 0.91*sneeze_now - 0.38*inhale
	frame.ears += 0.69*exp(-65.0*pow(t-0.97, 2))*weight
	frame.face.jaw += 0.62*inhale + 1.12*sneeze_now
	frame.shut = maxf(frame.shut, Idle.pulse(t, 0.45, 0.72, 1.02, 1.26)*weight)
	frame.emote(Emotion.CONFUSED, Idle.pulse(t, 1.02, 1.22, 1.39, 1.69)*weight)
	pass


func scratch_ear(t: float, weight: float) -> void:
	var lean := Idle.pulse(t, 0.0, 0.49, 1.63, 2.22)*weight
	scratch = Idle.pulse(t, 0.18, 0.66, 1.46, 1.97)*weight
	kick = sin(27.0*(t-0.67))*Idle.pulse(t, 0.58, 0.77, 1.42, 1.62)
	frame.head += Vector3(-0.096, -0.245, -0.055)*lean
	frame.look += Vector3(-0.056, -0.29, -0.48 + 0.048*kick)*lean
	frame.body.x -= 0.073*lean
	frame.ear_bias += (0.33-0.091*kick)*scratch
	frame.emote(Emotion.HAPPY, scratch)
	frame.face.jaw *= 1.0 - 0.56*scratch
	pass


func play_bow(t: float, weight: float) -> void:
	var up := Idle.pulse(t, 0.0, 0.41, 1.66, 2.12)*weight
	var reach := Idle.pulse(t, 0.42, 0.84, 1.28, 1.65)*weight
	var bounce := 0.5-0.5*cos(16.0*t)
	frame.stand = lerpf(frame.stand, 1.0, up)
	frame.stride = lerpf(frame.stride, 1.0, up)
	frame.body += Vector3(0.038*sin(11*t), -0.107, -0.035)*reach
	frame.tilt.x += (0.48 + 0.07*bounce)*reach
	frame.head += Vector3(0.057*sin(11*t), -0.47-0.073*bounce, 0.23)*reach
	frame.look += Vector3(-0.115, 0.13, -0.19)*reach
	frame.wag += 1.17*up
	frame.tail.y += 0.94*up
	frame.tail_open = lerpf(frame.tail_open, 0.72, up)
	frame.tail_drop *= 1.0-up
	frame.emote(Emotion.EXCITED, 0.72*reach)
	frame.pant = 0.78*reach
	for i in Motion.PAWS:
		var step := reach if i < 2 else up
		if i < 2 or reach <= 0.0:
			frame.paws[i].y += 0.115*sin(PI*step)
		if i < 2:
			frame.paws[i].z += 0.66*reach
			frame.paws[i].x += (-0.15 if i == 0 else 0.15)*reach
	pass


func dream(t: float, weight: float) -> void:
	var burst := Idle.pulse(t, 0.16, 0.46, 1.03, 1.29) + 0.68*Idle.pulse(t, 1.52, 1.66, 1.87, 2.26)
	var pace := sin(17.0*t)*burst*weight
	frame.paws[0].z += 0.092*pace
	frame.paws[1].z -= 0.092*pace
	frame.toes[0] += 0.19*pace
	frame.toes[1] -= 0.19*pace
	frame.ear_bias += 0.19*pace
	frame.tail.y += 0.41*sin(t*9.0)*burst*weight
	frame.face.smile += 0.76*Idle.pulse(t, 1.08, 1.72, 2.24, 2.78)*weight
	pass
