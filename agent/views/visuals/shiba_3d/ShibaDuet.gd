extends RefCounted

## Two sets of local targets share one beat. Solve them before the legs
## and ears so both actors keep their own proportions and follow-through.
const Motion := preload("ShibaMotion.gd")
const Idle := preload("ShibaIdle.gd")
const Emotion := Motion.Emotion
enum Act { ARRIVE, NOSE, MIRROR, BALL, LEAVE }
const DURATION: Array[float] = [0.0, 2.66, 3.12, 4.44, 0.0]
const PUSH := 0.86
const CATCH := 1.70
const SEND := 2.63
const RECEIVE := 3.56

var frame := Motion.Pose.new()
var departing := Motion.Pose.new()
var target := Motion.Pose.new()
var still := Motion.Pose.new()


func settle(base: Motion.Pose, remaining: float) -> Motion.Pose:
	departing.mix_from(base, frame, smoothstep(0.0, 1.0, remaining))
	return departing


func watch(base: Motion.Pose, direction: float, eyes: float, neck: float) -> Motion.Pose:
	frame.mix_from(base, base, 1.0)
	frame.glance = base.glance.lerp(Vector2(0.078*direction, -0.026), eyes)
	frame.ear_bias -= 0.18*direction*eyes
	var aim := clampf(direction*0.97 - Motion.VIEW_YAW - base.yaw - 0.23, -0.92, 0.92)
	frame.look.y = lerpf(base.look.y, aim, neck)
	frame.look.z += 0.15*direction*neck
	frame.head.x += 0.067*direction*neck
	frame.emote(Emotion.CURIOUS, 0.65*eyes)
	return frame


func perform(base: Motion.Pose, act: Act, t: float, direction: float, ratio: float, second: bool) -> Motion.Pose:
	var w := Idle.pulse(t, 0.0, 0.49, DURATION[act]-0.52, DURATION[act])
	target.mix_from(still, still, 1.0)
	target.emote(Emotion.CURIOUS)
	target.wag = 0.68
	target.ear_bias = -0.07*direction
	target.glance = Vector2(0.064*direction, 0.0)
	match act:
		Act.NOSE:
			sniff(t, direction, ratio, second)
		Act.MIRROR:
			mirror(t, direction, second)
		Act.BALL:
			pass_ball(t, direction, ratio, second)
	frame.mix_from(base, target, w)
	return frame


## The taller dog bows while the short one stretches up. Stagger the
## two sniffs, then let one dog flinch and the other cock an ear.
func sniff(t: float, direction: float, ratio: float, second: bool) -> void:
	var bow := clampf((1.0-ratio)*2.38, 0.0, 1.0)
	var tiptoe := clampf((ratio-1.0)*1.55, 0.0, 1.0)
	var beat := t - (0.09 if second else 0.0)
	var breath := exp(-160.0*pow(beat-0.84, 2)) + exp(-155.0*pow(beat-1.25, 2))
	var recoil := Idle.pulse(t, 1.51, 1.75, 1.82, 2.18)
	target.stand = 1.0
	target.stride = 1.0
	target.yaw = direction*1.13 - Motion.VIEW_YAW
	target.tilt.x = 0.21*bow - 0.09*tiptoe
	target.body.y = -0.15*bow + 0.038*tiptoe
	target.head = Vector3(0, 0.14*tiptoe - 0.22*bow + 0.025*breath, 0.045 + 0.028*breath)
	target.look = Vector3(0.10+0.195*bow-0.24*tiptoe, -0.23+0.15*direction, -0.06*direction)
	target.sniff = breath
	target.ears = -0.115 + 0.21*recoil
	target.wag += 0.73*smoothstep(1.08, 1.69, t)
	target.glance.y = 0.025*(tiptoe-bow)
	if second:
		target.head.z -= 0.21*recoil
		target.look.z += 0.4*direction*recoil
		target.emote(Emotion.SURPRISED, recoil)
	else:
		target.head.y += 0.09*recoil
		target.look.y -= 0.28*direction*recoil
		target.shut = 0.94*recoil
		target.emote(Emotion.HAPPY, recoil)
	pass


## The puppy watches the first tilt, answers on the opposite side,
## then tries the salute with both paws and wobbles on its haunches.
func mirror(t: float, direction: float, second: bool) -> void:
	var beat := t - (0.39 if second else 0.0)
	var tilt := Idle.pulse(beat, 0.13, 0.49, 0.94, 1.41)
	var raise := Idle.pulse(beat, 0.90, 1.33, 1.86, 2.27)
	var wobble := sin(15.0*beat)*raise
	target.yaw = direction*0.22 - Motion.VIEW_YAW
	target.look = Vector3(-0.04, -0.23+0.18*direction, tilt*direction*(0.42 if second else 0.29))
	target.ear_bias += 0.14*tilt*direction
	target.glance *= 1.0 - raise
	target.emote(Emotion.EXCITED, 0.75*raise)
	target.wag += 0.48*raise
	if second:
		target.body += Vector3(0.056*wobble, 0.065*raise, -0.06*raise)
		target.head += Vector3(0.076*wobble, 0.082*raise, -0.045*raise)
		target.look.z -= 0.14*wobble
		target.tilt.z = -0.12*wobble
		target.shut = 0.87*exp(-93.0*pow(beat-2.18, 2))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if not second and side != direction:
			continue
		var lift := Idle.pulse(beat-0.074*i, 0.91, 1.32, 1.85, 2.26)
		target.paws[i] = Vector3((0.20+0.07*wobble)*side, 0.57+0.065*wobble*side, 0.315)*lift
		target.toes[i] = -1.28*lift
	pass


static func near_paw(direction: float) -> int:
	return 0 if direction > 0.0 else 1


func pass_ball(t: float, direction: float, ratio: float, second: bool) -> void:
	var hit := SEND if second else PUSH
	var catch := CATCH if second else RECEIVE
	var ready := Idle.pulse(t, hit-0.46, hit-0.12, hit+0.03, hit+0.50)
	var stop := Idle.pulse(t, catch-0.38, catch, hit-0.20 if second else catch+0.28, hit if second else catch+0.63)
	var lift := Idle.pulse(t, catch-0.54, catch-0.21, catch-0.18, catch+0.08)
	var wait := Idle.pulse(t, 1.60, 1.99, 2.20, 2.62)
	var lunge := maxf(ready, 0.61*stop)
	var paw := near_paw(direction)
	var small := smoothstep(1.0, 1.46, ratio)
	target.stand = 1.0
	target.stride = 1.0
	target.yaw = 0.89*direction - Motion.VIEW_YAW
	target.head = Vector3(0.0, -0.125 - 0.19*lunge + 0.19*small, 0.065*lunge)
	target.look = Vector3(0.42 + 0.10*lunge, -0.23+0.15*direction, 0.11*direction*wait)
	target.body += Vector3(0.0, -0.083*lunge, 0.095*lunge)
	target.tilt.x = 0.17*lunge
	var height := 0.40*lift + (0.29+0.24*small)*stop + 0.075*ready
	target.paws[paw] = Vector3(0.16*direction, height, 0.18+0.49*maxf(ready, stop))
	target.toes[paw] = 0.24*stop - 0.23*lift
	var across := smoothstep(PUSH, CATCH, t) - smoothstep(SEND, RECEIVE, t)
	var far := 1.0-across if second else across
	target.glance = Vector2(direction*lerpf(0.018, 0.085, far), lerpf(-0.083, -0.04, far))
	target.look.x -= 0.14*far
	target.wag += 0.57*lunge
	target.ears = 0.18*lunge
	if second:
		target.look.x -= 0.61*wait
		target.emote(Emotion.SMUG, wait)
	else:
		target.look.z -= 0.37*direction*wait
		target.emote(Emotion.HAPPY, smoothstep(RECEIVE, RECEIVE+0.36, t))
	pass
