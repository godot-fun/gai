extends RefCounted

## A single, interruptible reply to a deliberate pointer gesture. Coordinates
## are fractions of the displayed square, independent of DPI and supersampling.
const Actor := preload("ShibaActor.gd")
const Idle := Actor.Idle
const Motion := Actor.Motion
const Action := Motion.Action
const Emotion := Motion.Emotion
enum Reply { NONE, NUZZLE, BOOP, OFFER, FIVE, WELCOME, PERK }
enum Touch { NONE, FOREHEAD, CHEEK, CHIN, EAR, BACK, BELLY, TAIL, HAUNCH }
const LENGTH: Array[float] = [0.0, 1.04, 1.12, 1.92, 1.15, 1.09, 0.92]
const MEMORY := 24.0
const NOSE := 2

var reply := Reply.NONE
var touch := Touch.NONE
var age := 0.0
var release := 1.0
var frame := Motion.Pose.new()
var paw := 0
var contact := Vector2.ZERO
var side := 1.0
var lean := 0.0
var warmth := 0.0
var glow := 0.0
var away := 0.0
var cooldown := 0.0
var candidate := -1
var dwell := 0.0
var origin := Vector2.INF
var hand := Vector2.ZERO
var reach := 0.0
var outward := Vector2.ZERO
var tracing := 0.0
var since_stroke := INF
var withdrawing := false


static func available(motion: Motion) -> bool:
	return motion.action in [Action.SIT, Action.THINK, Action.WAIT, Action.LIE, Action.SLEEP]


static func busy(motion: Motion) -> bool:
	return motion.action in [Action.WALK, Action.RUN, Action.DIG, Action.SPEAK]


static func reserved(motion: Motion) -> bool:
	return motion.greeting_age < Motion.GREETING_SECONDS or motion.neutral.attentive != 0.0


func respond(next: Reply) -> void:
	reply = next
	if next != Reply.NUZZLE:
		touch = Touch.NONE
	age = 0.0
	release = 1.0
	withdrawing = false
	clear_trace()
	if next in [Reply.NUZZLE, Reply.BOOP, Reply.FIVE, Reply.PERK]:
		warmth = MEMORY
		away = 0.0
		cooldown = 1.8
	pass


func clear_trace() -> void:
	candidate = -1
	dwell = 0.0
	end_stroke()
	pass


func end_stroke() -> void:
	origin = Vector2.INF
	hand = Vector2.ZERO
	reach = 0.0
	outward = Vector2.ZERO
	tracing = 0.0
	pass


static func project(part: Node3D, camera: Camera3D) -> Vector2:
	return camera.unproject_position(part.global_position)/Vector2(camera.get_viewport().size)


## Use the actual projected ear bases, chest and curling tail. Classify
## the middle of the stroke so a return pass cannot switch cheeks.
static func region(uv: Vector2, actor: Actor, camera: Camera3D, seated: bool) -> Touch:
	var offset := uv-project(actor.head, camera)
	if offset.y < -0.15:
		for ear in actor.ears:
			var center := camera.unproject_position(ear.global_transform*(Vector3.UP*0.25))/Vector2(camera.get_viewport().size)
			if uv.distance_to(center) < 0.128:
				return Touch.EAR
	if (offset/Shiba3D.HEAD_RADIUS).length_squared() <= 1.0:
		if offset.y > 0.111 and absf(offset.x) < 0.14:
			return Touch.CHIN
		return Touch.CHEEK if offset.y > -0.015 and absf(offset.x) > 0.085 else Touch.FOREHEAD
	if not seated:
		return Touch.NONE
	var body := uv-project(actor.chest, camera)
	if (body/Vector2(0.184, 0.133)).length_squared() <= 1.0:
		if body.x < 0.041:
			return Touch.BELLY
		return Touch.HAUNCH if body.y > 0.023 else Touch.BACK
	var tail := actor.tail
	for bone in range(8, tail.STEPS+1, 8):
		var center := camera.unproject_position(tail.global_transform*tail.spine[bone])/Vector2(camera.get_viewport().size)
		if uv.distance_to(center) < 0.078:
			return Touch.TAIL
	return Touch.NONE


## Require real hand travel on the canvas AND a reversal relative to the
## head. Following the dog along its patrol route must still mean "progress".
func stroke(shift: Vector2, offset: Vector2, delta: float) -> bool:
	if shift.length() > maxf(0.075, 2.4*delta) or tracing > 1.7:
		end_stroke()
	if not origin.is_finite():
		origin = offset
		return false
	tracing += delta
	if shift.is_zero_approx():
		return false
	hand += shift
	reach = maxf(reach, hand.length())
	var path := offset-origin
	if reply == Reply.NUZZLE:
		return path.length() > 0.06 and reach > 0.045
	if path.length_squared() > outward.length_squared():
		outward = path
	if reach < 0.07 or outward.length() < 0.09 or tracing < 0.15:
		return false
	return (outward - path).dot(outward.normalized()) >= 0.055


## Observe both forepaws in their current pose. The second contact must be
## on the lifted pad, so parking on the resting paw is only an invitation.
func observe(delta: float, uv: Vector2, shift: Vector2, offset: Vector2, actor: Actor, camera: Camera3D, motion: Motion) -> void:
	if reserved(motion) or withdrawing or not (available(motion) or busy(motion)):
		clear_trace()
		return
	if reply == Reply.OFFER:
		var pad := project(actor.paws[paw], camera)
		if age >= 0.34 and age <= 1.52 and uv.distance_to(pad) < 0.064 and uv.distance_to(contact) > 0.085:
			contact = pad
			respond(Reply.FIVE)
		return
	var near := offset.is_finite()
	var seated := motion.action in [Action.SIT, Action.THINK] and motion.frame.stand < 0.1
	var touching := near
	if not near and uv.is_finite() and not shift.is_zero_approx() and Rect2(Vector2.ZERO, Vector2.ONE).has_point(uv):
		touching = region(uv, actor, camera, seated) != Touch.NONE
		offset = uv-project(actor.head, camera)
	if not touching and not shift.is_zero_approx():
		end_stroke()
	if reply == Reply.NUZZLE:
		if touching and stroke(shift, offset, delta):
			since_stroke = 0.0
			warmth = MEMORY
			clear_trace()
		return
	if reply not in [Reply.NONE, Reply.WELCOME] or cooldown > 0.0:
		return
	if touching and stroke(shift, offset, delta):
		var center := origin+0.5*outward
		touch = region(project(actor.head, camera)+center, actor, camera, seated)
		side = 1.0 if center.x >= 0.0 else -1.0
		since_stroke = 0.0
		respond(Reply.PERK if busy(motion) else Reply.NUZZLE)
		return
	if busy(motion):
		candidate = -1
		return
	if near and away >= 2.2 and warmth > 0.0 and not shift.is_zero_approx():
		away = 0.0
		side = 1.0 if motion.pointer.x >= 0.0 else -1.0
		respond(Reply.WELCOME)

	observe_contact(delta, uv, not shift.is_zero_approx(), near, actor, camera, motion)
	pass


func observe_contact(delta: float, uv: Vector2, moved: bool, near: bool, actor: Actor, camera: Camera3D, motion: Motion) -> void:
	var hit := -1
	if near and camera.global_basis.z.dot(actor.head.global_basis.z) > 0.45:
		var nose := project(actor.nose, camera)
		if uv.distance_to(nose) < (0.08 if candidate == NOSE else 0.041):
			hit = NOSE
	elif motion.action in [Action.SIT, Action.THINK] and motion.frame.stand < 0.01 and motion.frame.wave < 0.01 and actor.idle.rub < 0.01:
		var distance := 0.059
		for i in 2:
			var gap := uv.distance_to(project(actor.paws[i], camera))
			if gap < distance:
				hit = i
				distance = gap
	if hit != candidate:
		candidate = hit if moved else -1
		dwell = 0.0
		contact = uv
	if candidate < 0:
		return
	if contact.distance_to(uv) > 0.033:
		contact = uv
		dwell = 0.0
	dwell += delta
	if candidate == NOSE and dwell >= 0.18:
		side = 1.0 if motion.pointer.x >= 0.0 else -1.0
		respond(Reply.BOOP)
	elif candidate != NOSE and dwell >= 0.23:
		paw = candidate
		side = 1.0 if paw == 1 else -1.0
		respond(Reply.OFFER)
	pass


func advance(delta: float, motion: Motion, nearby: bool) -> void:
	warmth = maxf(0.0, warmth-delta)
	var target := smoothstep(MEMORY-6.0, MEMORY-1.0, warmth) if not reserved(motion) and available(motion) else 0.0
	glow = move_toward(glow, target, delta*4.0)
	cooldown = maxf(0.0, cooldown-delta)
	away = 0.0 if nearby or reply in [Reply.FIVE, Reply.OFFER] else away + delta
	age += delta
	since_stroke += delta
	lean = lerpf(lean, motion.pointer.x, 1.0-exp(-10.0*delta))
	if reply == Reply.NONE:
		return
	var allowed := busy(motion) if reply == Reply.PERK else available(motion)
	if reply in [Reply.OFFER, Reply.FIVE]:
		allowed = motion.action in [Action.SIT, Action.THINK]
	if not allowed or withdrawing or reserved(motion):
		# A tool, stream, or queue update can arrive while a paw is up.
		withdrawing = true
		release = move_toward(release, 0.0, 4.6*delta)
	var finished := since_stroke >= LENGTH[reply] if reply == Reply.NUZZLE else age >= LENGTH[reply]
	if finished or release <= 0.0:
		respond(Reply.NONE)
	pass


## The base pose belongs to the gait and transition solver. Never feed a
## lean or lifted pad back into that solver on the next frame.
func compose(motion: Motion) -> Motion.Pose:
	var base := motion.frame
	if reply == Reply.NONE and glow <= 0.0:
		return base
	frame.mix_from(base, base, 1.0)
	var weight := smoothstep(0.0, 1.0, release)
	var t := age
	if glow > 0.0:
		frame.face.blush = maxf(frame.face.blush, 0.29*glow)
		frame.wag += 0.29*glow
	match reply:
		Reply.NUZZLE:
			var pet := smoothstep(0.0, 0.24, t)*(1.0-smoothstep(0.46, LENGTH[reply], since_stroke))*weight
			var press := 0.5 - 0.5*cos(t*8.6)
			frame.emote(Emotion.HAPPY, pet)
			frame.face.jaw = lerpf(frame.face.jaw, 0.36 + 0.16*press, pet)
			frame.face.blush = lerpf(frame.face.blush, 0.93, pet)
			frame.head += Vector3(0.18*lean, -0.078*press, 0.086)*pet
			frame.look.z = lerpf(frame.look.z, -0.34*lean - 0.1*side, pet)
			frame.look.x -= 0.14*pet
			frame.ears = lerpf(frame.ears, 0.44+0.14*press, pet)
			frame.ear_bias = lerpf(frame.ear_bias, 0.24*lean, pet)
			frame.tail_drop *= 1.0-pet
			frame.wag += 0.96*pet
			pet_region(pet, press)
		Reply.BOOP:
			var flinch := Idle.pulse(t, 0.0, 0.093, 0.12, 0.32)*weight
			var smile := Idle.pulse(t, 0.22, 0.43, 0.66, 1.12)*weight
			frame.emote(Emotion.SURPRISED, flinch)
			frame.sniff = flinch
			frame.shut = maxf(frame.shut, 0.86*Idle.pulse(t, 0.08, 0.15, 0.17, 0.28)*weight)
			frame.head.z -= 0.146*flinch
			frame.ears += 0.43*flinch
			frame.look.z += 0.21*side*smile
			Idle.lick_nose(frame, t-0.15, side, weight)
			frame.face.smile += 0.42*smile
			frame.face.blush = lerpf(frame.face.blush, 0.74, smile)
			frame.wag += 0.73*smile
		Reply.OFFER, Reply.FIVE:
			high_five(t, weight)
		Reply.WELCOME:
			var greet := Idle.pulse(t, 0.0, 0.29, 0.63, 1.09)*weight
			frame.emote(Emotion.WINK, greet)
			frame.look.z = lerpf(frame.look.z, 0.19*side, greet)
			frame.head.y += 0.047*sin(TAU*t)*greet
			frame.wag += 0.91*greet
			frame.tail_drop *= 1.0-greet
		Reply.PERK:
			# Acknowledge a stroke during work without changing the stride,
			# the speaking mouth, or the current tool's status.
			var perk := Idle.pulse(t, 0.0, 0.18, 0.44, 0.92)*weight
			frame.ear_bias += 0.30*side*Idle.flick(t)*weight
			frame.look.z += 0.12*side*perk
			frame.face.blush = lerpf(frame.face.blush, 0.68, perk)
			frame.wag += 0.57*perk
	return frame


func pet_region(pet: float, press: float) -> void:
	match touch:
		Touch.FOREHEAD:
			frame.head.y += 0.125*pet
		Touch.CHEEK:
			frame.cheek = side*(0.024+0.038*press)*pet
			frame.look.z -= side*0.19*pet
		Touch.CHIN:
			frame.head.y += 0.13*pet
			frame.look.x -= 0.24*pet
			frame.face.jaw += 0.23*pet
		Touch.EAR:
			var fold := 0.44*Idle.flick(age*0.61)*release
			frame.ear_bias = side*(0.16*pet+fold)
			frame.ears = 0.26*pet+fold
		Touch.BACK:
			frame.body.y -= 0.11*pet
			frame.compression += 0.68*pet
			frame.wag += 0.61*pet
		Touch.BELLY:
			# Unfold the seated hips before rolling onto the flank. The
			# lower paws tuck in and the upper hind leg kicks independently.
			var kick := sin(24.0*age)
			frame.stand = lerpf(frame.stand, 1.0, pet)
			frame.stride = lerpf(frame.stride, 1.0, pet)
			frame.body.y -= 0.19*pet
			frame.head += Vector3(0.052, -0.35, -0.15)*pet
			frame.yaw = lerp_angle(frame.yaw, 0.25, pet)
			frame.look = frame.look.lerp(Vector3(0.39, 0.04, -0.16), pet)
			frame.roll = 1.27*pet
			frame.roll_pivot = 1.21
			frame.tail_offset.y -= 0.25*pet
			for i in Motion.PAWS:
				frame.paws[i].y += (0.21 if i % 2 == 0 else 0.09)*pet
				frame.toes[i] -= 0.53*pet
			frame.paws[3] += Vector3(0.0, 0.20+0.115*kick, 0.14+0.10*kick)*pet
			frame.toes[3] += 0.31*kick*pet
		Touch.TAIL, Touch.HAUNCH:
			var glance := smoothstep(0.12, 0.5, age)*pet
			frame.look.y += 0.83*side*glance
			frame.glance.x = 0.076*side*glance
			frame.emote(Emotion.CURIOUS, glance)
			if touch == Touch.HAUNCH:
				frame.lift = 0.136*Idle.pulse(age, 0.03, 0.17, 0.18, 0.33)*release
	pass


func high_five(t: float, weight: float) -> void:
	var met := reply == Reply.FIVE
	var lift := 1.0 - smoothstep(0.26, 0.72, t) if met else Idle.pulse(t, 0.04, 0.36, 1.52, 1.92)
	var bounce := Idle.pulse(t, 0.0, 0.1, 0.13, 0.27) if met else 0.0
	var delight := Idle.pulse(t, 0.0, 0.17, 0.68, 1.15)*weight if met else 0.0
	var ask := (Idle.pulse(t, 0.0, 0.22, 1.52, 1.92) if not met else 1.0-smoothstep(0.0, 0.16, t))*weight
	frame.offer[paw] = (lift - 0.19*bounce)*minf(weight, 1.0-frame.stand)
	frame.emote(Emotion.CURIOUS, ask)
	frame.emote(Emotion.HAPPY, delight)
	frame.body.x -= 0.058*side*lift*weight
	frame.head.x -= 0.085*side*lift*weight
	frame.head.y += 0.073*delight
	frame.look = frame.look.lerp(Vector3(0.19, 0.33 + 0.16*side, -0.18*side), ask)
	var eyes := ask if met else Idle.pulse(t, 0.0, 0.07, 1.52, 1.86)*weight
	frame.glance = frame.glance.lerp(Vector2(0.045*side, -0.065), eyes)
	frame.look.x -= 0.16*delight
	frame.wag += 0.58*ask + 1.31*delight
	frame.tail_drop *= 1.0-maxf(ask,delight)
	pass
