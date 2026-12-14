extends RefCounted

## The lead follows a moving pointer on open ground. Only a deliberate
## sweep outside the petting area can start a pounce. Never move the cursor.
const Motion := preload("ShibaMotion.gd")
const Navigation := preload("ShibaNavigation.gd")
const Idle := preload("ShibaIdle.gd")
const Action := Motion.Action
const Emotion := Motion.Emotion
enum Phase { NONE, STALK, POUNCE, LOST }

const TAKEOFF := 0.095
const LAND := 0.47
const FINISH := 1.86
var phase := Phase.NONE
var age := 0.0
var cooldown := 0.0
var side := 0.0
var distance := 0.0
var tracking := 0.0
var interval := 0.0
var aim := Vector2.ZERO
var interest := 0.0
var origin := 0.0
var destination := 0.0
var frame := Motion.Pose.new()
var target := Motion.Pose.new()
var previous := Motion.Pose.new()
var release := 0.0


func stop(delay: float = 0.0) -> void:
	if phase != Phase.NONE and delay > 0.0:
		previous.mix_from(frame, frame, 1.0)
		release = 1.0
	elif delay == 0.0:
		release = 0.0
	phase = Phase.NONE
	age = 0.0
	cooldown = delay
	interest = 0.0
	distance = 0.0
	tracking = 0.0
	interval = 0.0
	pass


func free_to_play(dog: Shiba3D) -> bool:
	var m := dog.motion
	return dog.accepts_pointer() and dog.can_reposition() and m.neutral.attentive == 0.0 \
		and dog.navigation.trip == Navigation.Trip.NONE and dog.navigation.rate == 0.0 and not dog.desk.active() \
		and dog.elapsed >= dog.clear_until \
		and m.action in [Action.SIT, Action.THINK, Action.WAIT] and dog.environment.visitor == dog.World.Visitor.NONE


func observe(dog: Shiba3D, uv: Vector2, shift: Vector2, delta: float) -> void:
	if not uv.is_finite():
		stop(cooldown)
		return
	if phase in [Phase.POUNCE, Phase.LOST] or cooldown > 0.0:
		return
	var offset := uv.x-0.5
	# Mouse events may be coalesced or a small icon may move less than
	# one pixel per frame. Time the displacement since the last sample.
	interval += delta
	var speed := shift.length()/maxf(0.001, interval)
	var fast := speed > 2.1 and shift.length()*dog.screen.size.x > 2.0
	if phase == Phase.STALK and fast:
		phase = Phase.LOST
		age = 0.0
		return
	var clear := absf(offset) > 0.40 and absf(offset) < 1.10 and uv.y > 0.46 and uv.y < 0.98
	if not clear or fast or dog.nearby or dog.cursor_idle > 0.19 or not free_to_play(dog):
		stop(0.44 if phase == Phase.STALK else 0.0)
		return
	if shift.is_zero_approx():
		return
	if signf(offset) != side:
		stop()
		side = signf(offset)
		return
	if speed > 0.96 and shift.length()*dog.screen.size.x > 1.5:
		# A flick can accelerate over several frames. Keep the existing
		# stalk for the next sample, but never use this speed to launch.
		interval = 0.0
		if phase == Phase.NONE:
			stop()
		return
	distance += shift.x
	tracking += interval
	interval = 0.0
	aim = uv
	if phase == Phase.NONE and tracking >= 0.15 and absf(distance) >= 0.058:
		phase = Phase.STALK
	if phase == Phase.STALK and age >= 0.61 and absf(distance) >= 0.18:
		phase = Phase.POUNCE
		age = 0.0
		# Freeze the landing mark at takeoff. Store a lane fraction so a
		# resize cannot throw the dog outside either end of its normal route.
		origin = Navigation.position(dog.motion)
		var span := minf(0.47, absf(offset)-0.265)*dog.screen.size.x
		destination = clampf(origin+side*span/maxf(1.0, dog.travel), 0.0, 1.0)
	pass


func advance(delta: float, dog: Shiba3D) -> void:
	cooldown = maxf(0.0, cooldown-delta)
	release = move_toward(release, 0.0, 6.4*delta)
	if phase == Phase.NONE:
		return
	if not free_to_play(dog):
		stop(0.8)
		return
	age += delta
	interest = move_toward(interest, 0.93, delta*7.6)
	match phase:
		Phase.STALK:
			if age > 1.45:
				stop(0.65)
		Phase.POUNCE:
			if age <= LAND + delta and dog.travel > 0.0:
				var m := dog.motion
				var x := lerpf(origin, destination, smoothstep(TAKEOFF, LAND, age))
				m.patrol = Navigation.phase_at(m, x, side > 0.0)
				dog.place_on_route(m.route(m.patrol).x)
			if age >= FINISH:
				stop(6.0)
		Phase.LOST:
			if age >= 1.06:
				stop(2.0)
	pass


## Eyes, ears and shoulders arrive in that order. Press the forepaws
## into the ground, stretch in flight and look between the empty paws.
func compose(base: Motion.Pose) -> Motion.Pose:
	if phase == Phase.NONE:
		if release > 0.0:
			frame.mix_from(base, previous, smoothstep(0.0, 1.0, release))
			return frame
		return base
	var waiting := phase == Phase.STALK
	var missed := phase == Phase.LOST
	var t := age if phase == Phase.POUNCE else 0.0
	var first := age if waiting else 1.0
	var lean := smoothstep(0.08, 0.47, first)
	var reach := Idle.pulse(t, 0.05, 0.29, 0.54, 0.98)
	var flight := clampf((t-TAKEOFF)/(LAND-TAKEOFF), 0.0, 1.0)
	var air := 4.0*flight*(1.0-flight)
	var land := Idle.pulse(t, 0.36, 0.51, 0.55, 0.82)
	var inspect := Idle.pulse(t, 0.50, 0.78, 0.99, 1.28)
	var wonder := Idle.pulse(age, 0.02, 0.22, 0.63, 1.06) if missed else Idle.pulse(t, 0.98, 1.25, 1.53, FINISH)
	var bow := lean*(1.0-smoothstep(0.02, 0.19, t))*(1.0-wonder if missed else 1.0)
	var sway := sin(21.0*first)*bow
	var weight := smoothstep(0.05, 0.29, first)*(1.0-smoothstep(1.42, FINISH, t))
	if missed:
		weight *= 1.0-smoothstep(0.65, 1.06, age)
	target.stand = lean
	target.stride = lean
	target.yaw = side*(0.96 + 0.17*reach - 0.33*wonder) - Motion.VIEW_YAW
	target.lift = 0.325*air
	target.body = Vector3(0.092*sway, -0.114*bow-0.24*land, 0.107*reach)
	target.compression = 0.49*bow + 0.83*land
	target.tilt = Vector3(0.34*bow-0.11*air+0.23*land, -0.15*sway, 0.0)
	target.head = Vector3(-0.023*sway, -0.37*bow-0.37*land-0.21*inspect+0.088*wonder, 0.10*bow+0.15*reach)
	target.look = Vector3(0.08+0.33*(aim.y-0.52)+0.30*inspect-0.24*wonder, -0.23+side*(0.20-0.36*inspect-0.43*wonder), -side*(0.25*wonder-0.09*inspect))
	target.glance = Vector2(side*(0.088-0.137*inspect-0.12*wonder), -0.067-0.026*inspect+0.11*wonder)
	target.ears = -0.19 + 0.45*air + 0.49*land + 0.25*wonder
	target.ear_bias = side*(0.24*wonder+0.18*Idle.pulse(first, 0.0, 0.11, 0.16, 0.35))
	target.tail = Vector3(0.0, 0.14*sway, 0.0)
	target.tail_open = 0.32*bow + 0.84*air
	target.wag = 0.4 + 1.05*bow
	target.sniff = inspect
	target.shut = 0.90*land
	target.emote(Emotion.FOCUSED)
	target.emote(Emotion.EXCITED, air)
	target.emote(Emotion.CURIOUS, inspect)
	target.emote(Emotion.CONFUSED, wonder)
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		target.paws[i] = Vector3(sign_x*0.043*reach, 0.09*air, 0.21*bow+0.45*reach+0.12*inspect)
		target.paws[i+2] = Vector3(0.0, 0.18*air, -0.28*air)
		target.paw_load[i] = 0.66*bow+land
		target.toes[i] = -0.63*air
		target.toes[i+2] = 0.49*air
	frame.mix_from(base, target, weight)
	if waiting:
		frame.glance = base.glance.lerp(target.glance, smoothstep(0.0, 0.081, first))
		frame.ear_bias = lerpf(base.ear_bias, target.ear_bias, smoothstep(0.036, 0.12, first))
	return frame
