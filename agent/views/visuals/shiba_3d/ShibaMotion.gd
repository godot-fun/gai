extends RefCounted

## Motion in the dog's own coordinates. +Z is the nose, +Y is up, and the
## first pair of paw targets is the front pair. Blend targets before solving
## the legs so that a planted foot stays on the ground during a transition.
enum Action { SIT, WALK, RUN, JUMP, ROLL, DIG, CHASE, LIE, SLEEP, THINK, SPEAK, NOD, ALERT, SAD, STAND, DELIVER, WAIT }
enum Work { NONE, READ, PHOTO, SEARCH, WEB, WRITE, ERASE, COMMAND, TOOL }

const Expressions := preload("ShibaExpression.gd")
const Profile := preload("ShibaProfile.gd")
const Member := Profile.Member
const Emotion := Expressions.Emotion
const JUMP_SECONDS := 1.18
const TAKEOFF := 0.28
const FLIGHT_SECONDS := 0.62
const JUMP_HEIGHT := 0.58
const REBOUND_START := 1.03
const REBOUND_TAKEOFF := 1.10
const REBOUND_FLIGHT := 0.39
const CHEER_SECONDS := 1.70
const WAIT_SECONDS := 2.22
const ROLL_SECONDS := 1.86
const CHASE_SECONDS := 3.15
const DELIVERY_SECONDS := 3.36
const SET_DOWN := 2.21
const GREETING_SECONDS := 1.08
const WALK_RATE := 1.05
const WALK_PERIOD := 0.86
const RUN_DELAY := Vector4(0.0, 0.08, 0.50, 0.59)
const RUN_RATE := 2.04
const PATROL_ACCEL := 9.0
const TURN_RADIUS := 1.03
const RUN_PERIOD := 0.48
const DIG_PERIOD := 0.52
const PAWS := 4
const MIN_PAW_GAP := 0.46
const FRONT_PAD := 0.145
const REAR_PAD := 0.131
const SIDE_YAW := 1.15
const VIEW_YAW := -0.59
const TAIL_SWEEP := 1.0
const MAX_TURN_SPEED := 5.8


class Pose:
	var stand := 0.0
	## Straight, weight-bearing forelegs at 0, free elbows at 1.
	var stride := 0.0
	var down := 0.0
	var asleep := 0.0
	var yaw := 0.0
	var roll := 0.0
	var roll_pivot := 0.89
	var lift := 0.0
	var body := Vector3.ZERO
	var compression := 0.0
	var tilt := Vector3.ZERO
	var head := Vector3.ZERO
	var look := Vector3.ZERO
	var tail := Vector3.ZERO
	## Relative to the torso's radii and axes, before the tail swings.
	var tail_offset := Vector3.ZERO
	## Unwinding and lowering are independent. An open tail can still stand tall.
	var tail_open := 0.0
	var tail_drop := 0.0
	## Signed side of the flank the tuft wraps around when curled up.
	var tail_wrap := 0.0
	var ears := 0.0
	var ear_bias := 0.0
	var wag := 0.0
	var pant := 0.0
	var shut := 0.0
	var worry := 0.0
	var wave := 0.0
	var wave_turn := 0.0
	var sniff := 0.0
	var cheek := 0.0
	var offer := Vector2.ZERO
	var lick := Vector2.ZERO
	var attentive := 0.0
	var speech := 0.0
	var grip := 0.0
	var glance := Vector2.ZERO
	var face := Expressions.Face.new()
	## Offsets from the current stance, in rig units regardless of stand.
	var paws: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var paw_load := Vector2.ZERO
	var toes := Vector4.ZERO

	func emote(emotion: Emotion, weight: float = 1.0) -> void:
		face.mix_from(face, Expressions.presets[emotion], weight)
		pass

	func mix_from(a: Pose, b: Pose, weight: float, tail_weight: float = -1.0) -> void:
		if tail_weight < 0.0:
			tail_weight = weight
		stand = lerpf(a.stand, b.stand, weight)
		stride = lerpf(a.stride, b.stride, weight)
		down = lerpf(a.down, b.down, weight)
		asleep = lerpf(a.asleep, b.asleep, weight)
		yaw = lerp_angle(a.yaw, b.yaw, weight)
		roll = lerp_angle(a.roll, b.roll, weight)
		roll_pivot = lerpf(a.roll_pivot, b.roll_pivot, weight)
		lift = lerpf(a.lift, b.lift, weight)
		body = a.body.lerp(b.body, weight)
		compression = lerpf(a.compression, b.compression, weight)
		tilt = a.tilt.lerp(b.tilt, weight)
		head = a.head.lerp(b.head, weight)
		look = a.look.lerp(b.look, weight)
		tail = a.tail.lerp(b.tail, weight)
		tail_offset = a.tail_offset.lerp(b.tail_offset, weight)
		tail_open = lerpf(a.tail_open, b.tail_open, tail_weight)
		tail_drop = lerpf(a.tail_drop, b.tail_drop, tail_weight)
		tail_wrap = lerpf(a.tail_wrap, b.tail_wrap, tail_weight)
		ears = lerpf(a.ears, b.ears, weight)
		ear_bias = lerpf(a.ear_bias, b.ear_bias, weight)
		wag = lerpf(a.wag, b.wag, weight)
		pant = lerpf(a.pant, b.pant, weight)
		shut = lerpf(a.shut, b.shut, weight)
		worry = lerpf(a.worry, b.worry, weight)
		wave = lerpf(a.wave, b.wave, weight)
		wave_turn = lerpf(a.wave_turn, b.wave_turn, weight)
		sniff = lerpf(a.sniff, b.sniff, weight)
		cheek = lerpf(a.cheek, b.cheek, weight)
		offer = a.offer.lerp(b.offer, weight)
		lick = a.lick.lerp(b.lick, weight)
		attentive = lerpf(a.attentive, b.attentive, weight)
		speech = lerpf(a.speech, b.speech, weight)
		grip = lerpf(a.grip, b.grip, weight)
		glance = a.glance.lerp(b.glance, weight)
		face.mix_from(a.face, b.face, weight)
		paw_load = a.paw_load.lerp(b.paw_load, weight)
		toes = a.toes.lerp(b.toes, weight)
		for i in PAWS:
			paws[i] = a.paws[i].lerp(b.paws[i], weight)
		pass

	## Loosen the curl beside the haunch. Vary both the length of the
	## pause and how far each sweep settles toward the floor.
	func rest_tail(time: float) -> void:
		var sweep := 0.5 - 0.5*cos(0.79*time + 0.74*sin(0.58*time))
		var relax := smoothstep(-0.86, 0.93, sin(1.93*time - 0.69))
		tail_open = smoothstep(0.37, 0.96, sweep)
		tail_drop = (0.40 + 0.46*relax)*smoothstep(0.50, 1.0, sweep)
		pass


var profile := Profile.new()
## Patrol phase runs through two turns and a straight stretch each way.
## Travel is the full horizontal span in orthographic units.
var patrol := 0.0
var first_stride := false
var start_patrol := 0.0
var coast := 0.0
var landing_paw := -1
var travel := 0.0
var dig_right := false
var standing_reply := false
var double_jump := false
var action := Action.SIT
var age := 0.0
var frame := Pose.new()
var source := Pose.new()
var target := Pose.new()
var neutral := Pose.new()
var seat_origin: Pose
var seat_turn := 0.0
var transition := 0.0
var leaving_chase := false
var exit_turn := 0.0
var work := Work.NONE:
	set(value):
		if work != value:
			page_time = 0.0
			work = value
var page_time := 0.0
var work_look := Vector3.ZERO
var greeting_age := INF
var thought_delay := 0.0
var answer_strength := 0.0
var attention := 0.0
var eye_attention := 0.0
var interacting := false
var pointer := Vector2.ZERO
var neck_pointer := Vector2.ZERO
var voice := 0.0
var streamed := false
var syllable := 0.0
var phrase_age := INF
var question := false
var emphatic := false
var intonation := Vector2.ZERO
var rest_style := 0


func reset_speech() -> void:
	voice = 0.0
	streamed = false
	answer_strength = 0.0
	syllable = 0.0
	phrase_age = INF
	intonation = Vector2.ZERO
	pass


## Reduce the stream immediately. Several chunks arriving in one frame
## feed one bounded pulse, and a gap lets the mouth close by itself.
func speak(chunk: String) -> void:
	# Only the first content chunk gets a look back. A quiet model can
	# leave the dog sitting before the first word of the turn arrives.
	if not streamed:
		if action == Action.THINK:
			answer_strength = smoothstep(0.08, 0.46, age - thought_delay)
		elif action in [Action.SIT, Action.WAIT] or (action == Action.WALK and work == Work.NONE):
			answer_strength = 0.72
	streamed = true
	voice = minf(1.0, voice + minf(0.93, 0.46 + chunk.length()*0.06))
	var end := chunk.right(8).strip_edges()
	if not StringUtils.is_sentence_end(end):
		return
	var asks := end.contains("?") or end.contains("？")
	var exclaims := end.contains("!") or end.contains("！")
	# Let the current nod settle through short sentences and split punctuation.
	if phrase_age < 1.2 and not ((asks and not question) or (exclaims and not emphatic)):
		return
	phrase_age = 0.0
	question = asks
	emphatic = exclaims
	pass


func play(next: Action, restart: bool = false) -> void:
	if next == action and not restart:
		return
	if next != Action.SPEAK:
		answer_strength = 0.0
	if next == Action.THINK:
		# Start looking away just as the waving paw comes down.
		thought_delay = maxf(0.0, 0.83 - greeting_age)
	double_jump = false
	first_stride = next in [Action.WALK, Action.RUN] and (frame.stand < 0.001 or action == Action.STAND)
	start_patrol = patrol
	landing_paw = -1
	if action == Action.RUN and frame.stand > 0.5 and next in [Action.NOD, Action.ALERT, Action.STAND]:
		landing_paw = 2 if fposmod(age/run_period(), 1.0) < 0.5 else 0
	elif action == Action.WALK and frame.stand > 0.5 and next == Action.STAND:
		landing_paw = 0
	leaving_chase = action == Action.CHASE and committed()
	transition = 0.24
	if next == Action.SLEEP or next == Action.LIE:
		transition = 0.72
	elif next == Action.JUMP and frame.stand < 0.001:
		transition = 0.20
	elif next == Action.STAND and frame.stand < 0.001:
		transition = 0.34
	elif leaving_chase:
		transition = 0.52
	elif action == Action.SLEEP or action == Action.LIE:
		transition = 0.56 if next in [Action.WALK, Action.RUN] else 0.38
	elif frame.stand > 0.0 and next in [Action.SIT, Action.THINK, Action.SPEAK, Action.WAIT, Action.SAD]:
		var swivel := smoothstep(0.24, 1.35, absf(angle_difference(frame.yaw, 0.0)))
		transition = maxf(transition, (0.44 + 0.14*swivel)*frame.stand)
	elif landing_paw >= 0 and frame.lift == 0.0:
		transition = 0.31
	elif next == Action.ALERT:
		transition = 0.2
	if next == Action.DIG:
		dig_right = sin(frame.yaw + VIEW_YAW) > 0.0
	if next in [Action.NOD, Action.ALERT]:
		standing_reply = frame.stand > 0.5 and frame.down < 0.5
	source = frame
	frame = Pose.new()
	frame.mix_from(source, source, 1.0)
	action = next
	age = 0.0
	pass


## A completed answer gets a second, smaller hop. A fixed tool call
## uses the single jump so work can resume on the original schedule.
func cheer() -> void:
	play(Action.JUMP, true)
	double_jump = true
	pass


func jump_duration() -> float:
	return CHEER_SECONDS if double_jump else JUMP_SECONDS


## One-shots finish on all four feet. Let an airborne dog land and a rolling
## dog right itself before a new event takes control.
func committed() -> bool:
	match action:
		Action.JUMP:
			return age < jump_duration()
		Action.ROLL:
			return age < ROLL_SECONDS
		Action.CHASE:
			return age < CHASE_SECONDS
	return false


func advance(delta: float, heading: float = -SIDE_YAW) -> void:
	age += delta
	if work in [Work.READ, Work.PHOTO]:
		page_time += delta
	# A new request can arrive halfway through the previous celebration.
	# Acknowledge it right away in the bubble, then wave after landing.
	if greeting_age > 0.0 or action not in [Action.JUMP, Action.ROLL]:
		greeting_age += delta
	phrase_age += delta
	syllable += delta*(12.0 + 10.0*voice)
	voice *= exp(-delta*4.8)
	target.mix_from(neutral, neutral, 1.0)
	match action:
		Action.SIT:
			target.rest_tail(age)
			if source.stand > 0.5:
				target.yaw = clampf(angle_difference(0.0, source.yaw)*0.6, -0.09, 0.42)
				target.look.y = -target.yaw*0.7
		Action.STAND:
			target.stand = 1.0
			if source.stride > 0.0:
				target.yaw = source.yaw
				var brake := exp(-86.0*pow(age-0.206, 2)) - 0.21*exp(-94.0*pow(age-0.45, 2))
				target.compression = 0.58*brake
				target.body = Vector3(0, -0.089, 0.085)*brake
				target.tilt.x = 0.125*brake
				target.head = Vector3(0, -0.12, 0.074)*brake
				target.ears = 0.32*brake
				target.tail.z = 0.16*brake
			target.wag = 0.45
			target.tail_open = 0.35 + 0.24*sin(2.5*age)
		Action.WALK, Action.RUN:
			gait(age, action == Action.RUN, heading)
			target.emote(Emotion.FOCUSED, 0.78 if action == Action.RUN else 1.0)
		Action.JUMP:
			jump(age)
		Action.ROLL:
			roll_over(age)
		Action.DIG:
			dig(age)
			target.emote(Emotion.FOCUSED)
		Action.CHASE:
			chase(age)
		Action.LIE, Action.SLEEP:
			lie_down(age, action == Action.SLEEP)
			target.emote(Emotion.SLEEPY)
		Action.THINK:
			think(age - thought_delay)
		Action.SPEAK:
			reply(delta)
		Action.WAIT:
			wait_for_reply(age)
		Action.DELIVER:
			deliver(age)
		Action.NOD:
			acknowledge(age)
		Action.ALERT:
			startle(age)
		Action.SAD:
			disappointed(age)
	if rest_style != 0 and action in [Action.SIT, Action.LIE, Action.SLEEP]:
		relax()
	if action == Action.WALK:
		inspect_work(delta)
	else:
		work_look = Vector3.ZERO
	if greeting_age < GREETING_SECONDS:
		greet(greeting_age)
	if action == Action.SPEAK:
		# A greeting or an exclamation can brighten the eyes during a
		# pause, but only the stream should open the mouth.
		target.face.jaw = 0.0
	if maxf(eye_attention, attention) > 0.0 and action in [Action.SIT, Action.WAIT, Action.SPEAK, Action.THINK, Action.WALK, Action.RUN, Action.LIE, Action.SLEEP, Action.DIG]:
		look_back()
	target.tail.y += TAIL_SWEEP*target.stand
	blend_pose(delta)
	pass


## The chin dips after the shoulders. Open the eyes again on the upbeat
## so the smile survives the transition back to work.
func acknowledge(t: float) -> void:
	var dip := exp(-74.0*pow(t-0.265, 2))
	var rise := exp(-123.0*pow(t-0.45, 2))
	var smile := 1.0 - 0.74*smoothstep(0.30, 0.51, t)
	target.attentive = 1.0
	target.emote(Emotion.HAPPY, smile)
	target.face.sparkle = 0.84
	target.face.blush = 0.62
	target.look = Vector3(0.42*dip - 0.14*rise, 0.26*rise, 0.12*rise)
	target.head = Vector3(0.0, -0.126*dip + 0.076*rise, 0.057*dip)
	target.compression = 0.54*dip - 0.35*rise
	if standing_reply:
		target.stand = 1.0
		target.yaw = lerp_angle(source.yaw, 0.0, 0.25)
		target.look.y = -0.42 if sin(target.yaw + VIEW_YAW) > 0.0 else 0.14
		target.body.y = -0.064*dip + 0.035*rise
	target.ears = 0.32*exp(-94.0*pow(t-0.33, 2)) - 0.12*rise
	target.wag = 0.44 + 0.91*rise
	target.tail_open = 0.86 - 0.38*smoothstep(0.38, 0.7, t)
	pass


## A recoverable tool failure first startles the dog, then it looks
## back towards the work with one ear still up.
func startle(t: float) -> void:
	var recoil := exp(-66.0*pow(t-0.21, 2))
	var puzzle := smoothstep(0.28, 0.59, t)
	target.attentive = 1.0
	if standing_reply:
		target.stand = 1.0
		target.yaw = lerp_angle(source.yaw, 0.0, 0.35)
		target.body.y = 0.05*recoil - 0.056*puzzle
	target.emote(Emotion.SURPRISED)
	target.emote(Emotion.CONFUSED, puzzle)
	target.glance = Vector2(-0.05, -0.04)*smoothstep(0.29, 0.43, t)
	target.body.z = -0.10*recoil
	target.compression = -0.52*recoil + 0.24*puzzle
	target.head = Vector3(0.06*puzzle, 0.115*recoil - 0.08*puzzle, -0.18*recoil)
	var turn := clampf(angle_difference(target.yaw, -VIEW_YAW-0.23), -0.68, 0.68)
	target.look = Vector3(-0.16*recoil + 0.19*puzzle, turn*(0.86 - 0.24*puzzle), -0.11*recoil + 0.30*puzzle)
	target.ears = -0.13*recoil + 0.47*puzzle
	target.ear_bias = 0.35*puzzle
	target.worry = 0.83
	target.tail_open = 1.0
	pass


## A terminal error has a longer downbeat. The ears fold one at a time,
## the tail sinks last, and only the eyes look up before the fade.
func disappointed(t: float) -> void:
	var catch := exp(-89.0*pow(t-0.18, 2))
	var sink := smoothstep(0.21, 0.62, t)
	var sag := exp(-85.0*pow(t-0.58, 2))
	var glance_up := smoothstep(0.60, 0.81, t)
	var near := smoothstep(0.22, 0.49, t)
	var far := smoothstep(0.32, 0.65, t)
	target.attentive = 1.0
	target.emote(Emotion.SURPRISED)
	target.emote(Emotion.SAD, smoothstep(0.15, 0.42, t))
	target.face.mouth_tilt = 0.022*sin(32.0*t)*sag
	target.glance = Vector2(0.037*glance_up, 0.117*glance_up - 0.041*sink)
	target.shut = 0.83*exp(-252.0*pow(t-0.42, 2))
	target.head = Vector3(-0.048*sink, 0.051*catch - 0.205*sink - 0.042*sag, -0.075*catch + 0.056*sink)
	target.look = Vector3(-0.08*catch + 0.40*sink - 0.12*glance_up, 0.14*sink, -0.17*sink)
	target.compression = 0.79*sink
	target.ears = 0.72*(near + far) - 0.12*catch
	target.ear_bias = 0.72*(near - far) + 0.08*sag
	target.tail.y = 0.06
	target.tail_open = 1.0
	target.tail_drop = smoothstep(0.28, 0.78, t)
	target.worry = 1.0
	pass


## Between chasing the tail and lying down, tap twice, look aside and
## let out a long breath. A hover can perk the dog up mid-sigh.
func wait_for_reply(t: float) -> void:
	var bored := 1.0 - attention
	var tap := exp(-102.0*pow(t-0.33, 2)) + 0.72*exp(-122.0*pow(t-0.68, 2))
	var aside := smoothstep(0.08, 0.35, t)*(1.0 - smoothstep(0.83, 1.19, t))
	var inhale := exp(-17.0*pow(t-1.01, 2))
	var sigh := smoothstep(1.05, 1.55, t)
	var exhale := smoothstep(1.04, 1.31, t)*(1.0 - smoothstep(1.54, 1.94, t))
	target.yaw = source.yaw
	target.wave = 0.25*tap*bored
	target.body.x = -0.051*bored
	target.compression = (0.2 - 0.66*inhale + 0.68*sigh)*bored
	target.head = Vector3(-0.084, -0.05 + 0.095*inhale - 0.173*sigh, 0.074*sigh)*bored
	target.look = Vector3(0.08 - 0.20*inhale + 0.22*sigh, 0.14 + 0.25*aside, -0.22 + 0.09*inhale)*bored
	target.glance = Vector2(0.083*aside, 0.043*aside - 0.045*sigh)
	target.face.eye_open = Vector2(0.61, 0.50) - Vector2.ONE*0.23*sigh
	target.face.eye_curve = -0.23
	target.face.brow_height = Vector2(0.034, -0.048)
	target.face.brow_slope = Vector2(-0.36, 0.1)
	target.face.smile = -0.24
	target.face.mouth_width = 0.78 - 0.28*exhale
	target.face.jaw = 0.79*exhale*bored
	target.shut = 0.97*exhale
	target.ears = 0.28 + 0.39*sigh
	target.ear_bias = -0.21*aside*bored
	target.tail_open = 0.85
	target.tail_drop = 0.56 + 0.41*sigh
	target.worry = 0.67*bored
	pass


## Look back at the reader without turning the planted feet. A sleeping
## dog only raises its chin and opens its eyes until the pointer leaves.
func look_back() -> void:
	var moving := action in [Action.WALK, Action.RUN, Action.DIG]
	var busy := moving or action == Action.SPEAK or greeting_age < GREETING_SECONDS
	var weight := attention*(0.35 if busy else 0.78)
	target.attentive = maxf(target.attentive, attention)
	target.emote(Emotion.CURIOUS, attention*(0.34 if busy else 1.0))
	target.asleep *= 1.0 - attention
	target.shut *= 1.0 - attention
	target.ears = lerpf(target.ears, -0.1, weight)
	target.wag += 0.42*attention
	var turn := wrapf(-target.yaw - VIEW_YAW - 0.23, -PI, PI)
	var look := Vector3(neck_pointer.y*0.17, clampf(turn, -0.88, 0.68) + neck_pointer.x*0.21, -0.15 + 0.10*neck_pointer.x)
	if not busy:
		match profile.member:
			Member.BLACK:
				weight *= 0.58
				target.face.eye_open *= 1.0 - 0.17*attention
				target.face.brow_height.y += 0.075*attention
			Member.CREAM:
				look.z *= 0.46
				target.face.blush = maxf(target.face.blush, 0.38*attention)
			Member.PUPPY:
				look.z *= 1.85
				target.wag += 0.43*attention
	target.look = target.look.lerp(look, weight)
	target.glance = target.glance.lerp(pointer*Vector2(0.077,-0.055), maxf(eye_attention, attention))
	pass


## Acknowledge incoming mail with the near paw. During a tool call the
## feet keep their current contacts and only the head and ears respond.
func greet(t: float) -> void:
	if action not in [Action.THINK, Action.SPEAK, Action.SIT, Action.STAND, Action.WALK, Action.RUN, Action.DIG]:
		return
	var perk := smoothstep(0.0, 0.18, t)*(1.0 - smoothstep(0.59, GREETING_SECONDS, t))
	var nod := sin(TAU*smoothstep(0.05, 0.72, t))
	target.emote(Emotion.EXCITED, 0.78*perk)
	target.ears -= 0.15*perk
	target.wag += 0.72*perk
	if target.stand > 0.0:
		target.look.z += 0.14*perk
		target.look.x -= 0.14*perk
		return
	var wave := smoothstep(0.09, 0.41, t)*(1.0 - smoothstep(0.69, 1.01, t))
	# The elbow leads a pair of waves. Let the wrist follow through
	# before the paw returns to its original print.
	var arc := smoothstep(0.24, 0.42, t)*(1.0-smoothstep(0.74, 0.93, t))
	var beat := (t-0.32)*18.6
	var swing := sin(beat)*arc
	target.wave = wave*(1.0 - 0.07*exp(-108.0*pow(t-0.55, 2)))
	target.wave_turn = 0.29*sin(beat-0.72)*arc
	target.paws[1] += Vector3(0.106*swing, 0.057*arc-0.038*swing*swing, 0.03*arc)
	target.body.x -= 0.045*target.wave
	target.head += Vector3(-0.055, 0.042 - 0.046*nod, 0.0)*perk
	target.look = target.look.lerp(Vector3(0.15*nod, 0.34, 0.14 - 0.11*nod), perk)
	target.look.z -= 0.036*swing
	target.ear_bias += 0.10*sin(beat-1.07)*arc
	target.glance *= 1.0 - perk
	target.attentive = maxf(target.attentive, perk)
	target.tail_open = lerpf(target.tail_open, 0.91, perk)
	# Share the same greeting window and planted paw. Only the
	# expression and follow-through differ between family members.
	match profile.member:
		Member.BLACK:
			var glance := perk*(1.0-smoothstep(0.26, 0.69, t))
			target.glance.x -= 0.083*glance
			target.look.y -= 0.39*glance
			target.face.eye_open *= 1.0-0.27*glance
			target.face.brow_height.y += 0.075*glance
			target.wave_turn *= 0.55
			target.wag *= 1.0-0.78*glance
		Member.CREAM:
			var smile := smoothstep(0.12, 0.35, t)*(1.0-smoothstep(0.54, 0.89, t))
			target.emote(Emotion.HAPPY, smile)
			target.look.z -= 0.28*smile
			target.ears += 0.32*smile
			target.wave_turn *= 0.60
		Member.PUPPY:
			target.look.z += 0.24*perk
			target.head.y += 0.071*swing
			target.wag += 0.49*perk
			target.ear_bias += 0.17*swing
	pass


## Weights for looking up, studying a detail, then holding a head tilt.
## The eyes reach each point first. During a long stream, revisit the
## points more quietly, with uneven pauses and no repeated opening squint.
static func thought_poses(t: float, eyes: bool) -> Vector3:
	var clock := t + (0.09 if eyes else 0.0)
	var blend_time := 0.11 if eyes else 0.40
	var up := smoothstep(0.11, 0.11 + blend_time, clock)
	var study := smoothstep(0.84, 0.84 + blend_time, clock)
	var tilt := smoothstep(1.79, 1.79 + blend_time, clock)
	if clock <= 3.1:
		return Vector3(up - study, study - tilt, tilt)
	var wait := clock - 3.1
	var phase := fposmod(wait + 0.38*sin(wait*1.34), 7.6)
	up = smoothstep(0.12, 0.12 + blend_time, phase) - smoothstep(1.62, 1.62 + blend_time, phase)
	study = smoothstep(3.27, 3.27 + blend_time, phase) - smoothstep(4.36, 4.36 + blend_time, phase)
	var rest := 1.0 - 0.49*smoothstep(0.0, 0.55, wait)
	return Vector3(0.65*up, 0.71*study, rest*(1.0 - up - study))


func think(t: float) -> void:
	var gaze := thought_poses(t, true)
	var pose := thought_poses(t, false)
	var gather := smoothstep(0.0, 0.31, t)
	var squint := smoothstep(0.94, 1.21, t) - smoothstep(1.28, 1.61, t)
	target.attentive = 1.0
	target.glance = Vector2(-0.066, 0.042)*gaze.x + Vector2(0.034, -0.022)*gaze.y + Vector2(0.060, 0.042)*gaze.z
	target.emote(Emotion.CURIOUS, 0.63*pose.x + 0.36*pose.z)
	target.emote(Emotion.THINKING, 0.26*gather + 0.22*pose.y + 0.49*squint)
	target.face.eye_open.x += 0.18*pose.x
	target.face.brow_height.x -= 0.055*pose.y
	target.face.mouth_width *= 1.0 - 0.26*gather
	target.face.smile -= 0.43*gather + 0.05*pose.y
	target.face.mouth_tilt -= 0.047*pose.z + 0.026*pose.y
	target.look = Vector3(-0.13, -0.14, -0.23)*pose.x + Vector3(0.16, 0.11, -0.065)*pose.y + Vector3(-0.15, 0.35, 0.28)*pose.z
	target.head = Vector3(-0.041, 0.033, 0.024)*pose.x + Vector3(0.013, -0.073, 0.053)*pose.y + Vector3(0.062, 0.037, 0.03)*pose.z
	# Let the nearer ear move with the gaze, then settle with the head.
	target.ears = -0.12*pose.x + 0.23*pose.y + 0.12*pose.z
	target.ear_bias = 0.18*gaze.x - 0.29*gaze.z
	target.tail_open = 0.27 + 0.19*pose.x + 0.065*sin(2.7*t - 0.6)
	target.wag = 0.15*pose.x
	pass


## A short lift when the answer arrives, then a small nod. Leave the
## syllables to the stream and yield to a question or exclamation.
func meet_eyes(t: float, strength: float) -> void:
	var perk := (smoothstep(0.0, 0.15, t) - smoothstep(0.23, 0.43, t))*strength
	var settle := (smoothstep(0.25, 0.39, t) - smoothstep(0.40, 0.70, t))*strength
	var warm := (smoothstep(0.07, 0.34, t) - smoothstep(0.77, 1.52, t))*strength
	target.face.eye_size += 0.205*perk
	target.face.sparkle = lerpf(target.face.sparkle, 1.0, perk)
	target.face.brow_height += Vector2(0.088, 0.06)*perk
	target.face.blush = maxf(target.face.blush, 0.41*warm)
	target.face.smile += 0.29*warm
	target.ears -= 0.186*perk
	target.ear_bias += 0.15*settle
	target.look.y += 0.155*warm
	target.look.x -= 0.07*perk
	target.head.y += 0.082*perk - 0.053*settle
	target.wag += 0.82*strength*(smoothstep(0.15, 0.39, t) - smoothstep(0.69, 1.36, t))
	pass


func reply(delta: float) -> void:
	# Standalone motion previews have no stream to drive the mouth.
	var beat := 0.5 - 0.5*cos(syllable if streamed else 12.0*age)
	# The jaw follows syllables. The neck moves on a slower phrase rhythm.
	var sway := 0.016*(1.0 - cos(3.2*age + 0.30*sin(1.7*age)))
	var stress := smoothstep(0.0, 0.39, phrase_age)*(1.0 - smoothstep(0.46, 1.06, phrase_age))
	if question or emphatic:
		stress = smoothstep(0.0, 0.24, phrase_age)*(1.0 - smoothstep(0.38, 0.96, phrase_age))
	var lift := stress if emphatic else 0.0
	var tilt := stress if question else 0.0
	target.speech = (0.32 + 0.68*beat)*(smoothstep(0.09, 0.56, voice) if streamed else 1.0)
	# A question and an exclamation can arrive in consecutive chunks.
	# Carry the last inflection through the restart of the phrase clock.
	intonation = intonation.move_toward(Vector2(tilt, lift), 6.5*delta)
	target.face.brow_height = Vector2(0.042, 0.024)*stress
	target.face.sparkle = 0.56
	target.face.mouth_width = 1.09
	target.emote(Emotion.CONFUSED, intonation.x)
	target.emote(Emotion.EXCITED, intonation.y)
	target.attentive = 1.0
	target.look = Vector3(sway + 0.078*stress - 0.16*tilt - 0.13*lift, 0.21 + 0.11*tilt, -0.065*cos(2.2*age) - 0.27*tilt)
	target.head.y = 0.042*lift - 0.025*stress
	target.ears = -0.15*tilt + 0.09*stress
	target.tail.y = 0.14
	target.wag = 0.26 + 0.66*voice + 0.35*lift
	target.tail_open = 0.62 + 0.19*sin(3.0*age - 0.3) + 0.15*lift
	target.tail_drop = 0.19 + 0.10*sin(6.0*age)
	if answer_strength > 0.0 and age < 1.52:
		meet_eyes(age, answer_strength*(1.0-stress))
	pass


## Read left to right, dart back to the margin and continue on the next
## line. Stopping to study the page must not rewind it under the eyes.
func scan_page() -> float:
	var line := fposmod(page_time, 0.93)
	return smoothstep(0.0, 0.71, line) - smoothstep(0.71, 0.93, line)


## Keep the same walking foot solver while the nose follows a scent,
## eyes scan a page, or the dog studies a picture. A different tool can
## take over mid-stride, so the neck has its own short transition.
func inspect_work(delta: float) -> void:
	var aim := Vector3.ZERO
	match work:
		Work.SEARCH:
			var sniff := sin(12.0*age + 0.6*sin(4.8*age))
			aim = Vector3(0.50 + 0.084*sniff, 0.17*sin(4.8*age), 0.02)
			target.sniff = (0.5+0.5*sniff)*smoothstep(0.0,0.25,age)
		Work.READ:
			var scan := scan_page()
			aim = Vector3(0.29 + 0.035*scan, 0.32*scan - 0.16, -0.06)
			target.face.brow_slope *= 0.65
			target.face.eye_open += Vector2.ONE*0.14
		Work.PHOTO:
			var tilt := sin(2.7*page_time)
			aim = Vector3(0.31 + 0.064*tilt, 0.13*sin(2.1*page_time), 0.26*tilt)
			target.emote(Emotion.CURIOUS, 0.82*smoothstep(0.0,0.30,page_time))
		Work.WEB:
			aim = Vector3(-0.12 + 0.07*sin(3.0*age), 0.20*cos(3.1*age), 0.07)
	work_look = work_look.lerp(aim, 1.0 - exp(-14.0*delta))
	target.look += work_look
	target.head.y -= 0.34*work_look.x
	target.glance = Vector2(0.31*work_look.y, -0.10*work_look.x)
	if work in [Work.READ, Work.PHOTO]:
		target.glance.y -= 0.036*smoothstep(0.0,0.23,page_time)
	target.pant *= 1.0 - smoothstep(0.0, 0.15, work_look.x)
	pass


## Retrieve the change report, then look up to hand it over. The envelope
## attaches to the muzzle at the bottom of the bow.
func deliver(t: float) -> void:
	var reach := smoothstep(0.22, 0.78, t)
	var rise := smoothstep(0.86, 1.45, t)
	var bow := reach - rise
	var proud := exp(-35.0*pow(t-1.43, 2))
	var wink := smoothstep(1.38, 1.62, t)*(1.0 - smoothstep(1.81, 2.1, t))
	target.emote(Emotion.WINK, wink)
	target.face.blush = maxf(target.face.blush, 0.46*rise)
	target.face.sparkle = maxf(target.face.sparkle, 0.86*rise)
	target.glance.y = -0.064*smoothstep(0.0, 0.18, t)*(1.0 - smoothstep(0.49, 0.78, t))
	target.grip = smoothstep(0.71, 0.83, t)
	target.stand = 1.0
	target.stride = bow
	target.yaw = 0.19
	target.body.y = -0.12*bow
	target.compression = 0.45*bow - 0.32*proud
	target.tilt.x = 0.32*bow
	# Draw the chin back as the lower edge leaves the floor, then offer
	# the envelope forward once it hangs vertically.
	var tuck := 0.23*smoothstep(0.83,1.20,t) - 0.11*smoothstep(1.30,1.56,t)
	target.head = Vector3(0, -0.548*bow + 0.09*proud, 0.09*reach - tuck + 0.021*wink)
	target.look = Vector3(0.865*bow - 0.079*proud, -0.23*bow + 0.12*rise, -0.08*rise - 0.16*wink)
	target.ears = 0.28*bow - 0.08*proud
	target.ear_bias = 0.20*wink
	target.shut = smoothstep(0.86, 1.0, bow) + 0.95*proud
	target.wag = 0.48 + 0.63*rise
	target.tail.y = -0.64*rise
	target.tail_open = 0.64 + 0.32*sin(5.5*t)
	target.tail_drop = 0.11*bow
	# Take two small steps toward the reader while carrying the report.
	var approach := smoothstep(1.22, 2.03, t)
	var step := sin(TAU*approach)
	target.body.x += 0.064*step
	target.head.y += 0.049*step*step
	for i in PAWS:
		var beat := maxf(0.0, step if i in [0, 3] else -step)
		target.paws[i].y += 0.123*beat*beat
		target.paws[i].z += 0.105*beat
	if t > SET_DOWN:
		offer_letter(t-SET_DOWN)
	pass


## Tip the lower edge away first, set the envelope down, nudge it
## forward with the nose, and transfer weight to the haunches.
func offer_letter(t: float) -> void:
	var lower := smoothstep(0.0, 0.36, t)
	var raise_chin := smoothstep(0.58, 1.06, t)
	var bow := lower - raise_chin
	var nudge := smoothstep(0.38, 0.59, t) - smoothstep(0.63, 0.87, t)
	var sit := smoothstep(0.51, 1.04, t)
	target.stand = 1.0 - sit
	target.stride = bow*(1.0-sit)
	target.grip = 1.0 - smoothstep(0.28, 0.42, t)
	target.head += Vector3(0.0, -0.51*bow + 0.073*raise_chin, 0.14*nudge - 0.067*bow)
	# Draw the muzzle back while the bottom corners sweep outward.
	target.head.z -= 0.165*sin(PI*lower)
	target.body.y -= 0.10*bow
	target.tilt.x += 0.31*bow
	target.look += Vector3(0.82*bow - 0.115*raise_chin, -0.14*bow, 0.21*raise_chin)
	target.ears += 0.29*bow - 0.14*raise_chin
	target.wag += 0.56*raise_chin
	target.tail.y *= 1.0-sit
	target.glance.y += -0.053*bow + 0.052*raise_chin
	target.face.blush += 0.29*raise_chin
	target.face.smile += 0.36*raise_chin
	target.face.eye_size += 0.14*raise_chin
	for i in [2, 3]:
		var fold := smoothstep(0.51+0.08*(i-2), 0.93+0.08*(i-2), t)
		target.paws[i] = (seated_paw(i)-standing_paw(i))*(fold-sit)
		target.paws[i].y = 0.098*sin(PI*fold)
	pass


## Blend in paw space before solving the knees. Ground contact often
## ends sooner than a turn or the corresponding tail follow-through.
func blend_pose(delta: float) -> void:
	var weight := smoothstep(0.0, transition, age) if transition > 0.0 else 1.0
	# The next heading can change while a crossfade is in progress. Limit
	# the independent turns of the spine and head when unwinding a chase.
	var yaw := frame.yaw
	var neck := frame.look.y
	var tail := frame.tail.y
	# The tuft finishes the gesture after the hips settle. Tuck it early
	# before rolling onto the back or turning the muzzle toward the tail.
	var unfurl := 0.43 if action in [Action.ROLL, Action.CHASE, Action.ALERT] else 0.56
	if action == Action.SAD:
		unfurl = 0.68
	var tail_weight := smoothstep(0.0, maxf(transition, unfurl), age)
	frame.mix_from(source, target, weight, tail_weight)
	if action in [Action.THINK, Action.SPEAK] and age < transition:
		frame.glance = source.glance.lerp(target.glance, smoothstep(0.0, 0.10, age))
	if leaving_chase and age < transition:
		# Keep following the same arc even if a moving heading crosses PI.
		var aim := target.yaw - source.yaw
		if age <= delta:
			exit_turn = wrapf(aim, -0.5*PI, 1.5*PI)
		else:
			exit_turn += angle_difference(exit_turn, aim)
		frame.yaw = source.yaw + weight*exit_turn
	if action != Action.CHASE:
		var step := delta*MAX_TURN_SPEED
		frame.yaw = rotate_toward(yaw, frame.yaw, step)
		frame.look.y = move_toward(neck, frame.look.y, step)
		# Let the tail follow the rising hips. On an interrupted chase,
		# free the muzzle before the head turns back over the shoulder.
		if source.stand < 0.001 and action in [Action.WALK, Action.RUN, Action.DIG, Action.JUMP]:
			frame.tail.y = lerpf(source.tail.y, target.tail.y, smoothstep(0.0, 0.38, age))
		elif source.stand > 0.5 and target.stand < 0.001:
			var settle := 0.26 if leaving_chase else 0.40
			frame.tail.y = lerpf(source.tail.y, target.tail.y, smoothstep(0.0, settle, age))
		frame.tail.y = move_toward(tail, frame.tail.y, step)
	settle_feet(weight)
	if first_stride and travel > 0.0 and age < 0.30:
		push_off()
	if landing_paw >= 0:
		land_from_run()
	pass


## Stop at the end of the braking arc. During support, keep the loaded
## pair at its original floor points until the other pair has arrived.
func land_from_run() -> void:
	var grounded := source.lift == 0.0
	var transfer := 0.13 + 0.042*smoothstep(0.1, 0.24, source.paws[landing_paw].y)
	var end := transfer + 0.18 if grounded else transition
	if age >= end:
		return
	frame.lift = source.lift*(1.0 - smoothstep(0.0, 0.105, age))
	var shift := Vector3.RIGHT*(route(start_patrol).x - route(patrol).x)
	for i in PAWS:
		var first := (i < 2) == (landing_paw < 2)
		var foot := standing_paw(i)
		var origin := source.paws[i]
		var start := 0.0
		var duration := (0.105 if first else 0.175) + 0.018*(i % 2)
		if grounded:
			var fixed := shift + (foot + origin).rotated(Vector3.UP, source.yaw + VIEW_YAW)
			origin = fixed.rotated(Vector3.UP, -frame.yaw - VIEW_YAW) - foot
			start = 0.0 if first else transfer - 0.004
			duration = transfer + 0.016*(i % 2) if first else end
		var plant := smoothstep(start, duration, age)
		var destination := foot.rotated(Vector3.UP, target.yaw + VIEW_YAW) + Vector3.RIGHT*coast
		var local := destination.rotated(Vector3.UP, -frame.yaw - VIEW_YAW) - foot
		frame.paws[i] = origin.lerp(local, plant)
		if grounded:
			# A short vertical approach avoids dragging the pad on touchdown.
			var stride := smoothstep(start + 0.009, duration - 0.014, age)
			frame.paws[i].x = lerpf(origin.x, local.x, stride)
			frame.paws[i].z = lerpf(origin.z, local.z, stride)
		var reach := origin - local
		var arc := minf(0.095, 0.32*Vector2(reach.x, reach.z).length())
		if grounded:
			arc *= 1.0 - smoothstep(0.06, 0.21, origin.y)
		frame.paws[i].y += arc*sin(PI*plant)
		frame.toes[i] = lerpf(source.toes[i], 0.0, plant)
	pass


## The first stride has no preceding swing. Support starts at the actual
## seated or standing paw position, not the patrol's mid-stance prediction.
func push_off() -> void:
	var shift := Vector3.RIGHT*(route(start_patrol).x - route(patrol).x)
	for i in 2:
		if action == Action.WALK and i == 0:
			continue
		var standing := standing_paw(i)
		var paw := standing + source.paws[i]
		var fixed := shift + paw.rotated(Vector3.UP, source.yaw + VIEW_YAW)
		var local := fixed.rotated(Vector3.UP, -frame.yaw - VIEW_YAW)
		var correction := local - standing
		correction.y = 0.0
		var release := smoothstep(0.12, 0.30, age)
		var next := correction.limit_length(0.42)
		if action == Action.WALK:
			var width := standing_paw(1).x - standing_paw(0).x
			next.x = maxf(next.x, frame.paws[0].x + MIN_PAW_GAP - width)
		next.y = frame.paws[i].y
		frame.paws[i] = next.lerp(frame.paws[i], release)
	pass


func settle_feet(weight: float) -> void:
	if source.stand < 0.001 and target.stand > 0.99 and target.down == 0.0 and age < transition:
		# Push up on the front paws while bringing the hocks back under the hips.
		for i in [2, 3]:
			frame.paws[i].y += 0.31*weight*(1.0 - weight)
	if target.stand > 0.0 or source.down > 0.0 or age >= transition:
		seat_origin = null
	elif seat_origin != null or source.stand > 0.5:
		sit_down()
	var settle := action in [Action.LIE, Action.SLEEP] and source.stand > 0.5
	if (settle or (action == Action.JUMP and source.lift > 0.0)) and age < transition:
		var plant := smoothstep(0.0, 0.18 if settle else 0.145, age)
		frame.lift = lerpf(source.lift, target.lift, plant)
		frame.toes = source.toes.lerp(target.toes, plant)
		for i in PAWS:
			frame.paws[i] = source.paws[i].lerp(target.paws[i], plant)
	pass


## Returning to thought or speech after a tool uses the same support as
## sitting. Let the shoulders take the weight before the hips roll back.
func sit_down() -> void:
	if seat_origin == null:
		seat_origin = source
		# Only compensate one step of a spin. The rest follows the rig.
		var turn := exit_turn if leaving_chase else angle_difference(source.yaw, target.yaw)
		seat_turn = clampf(turn, -1.35, 1.35)
	# A new speech chunk can replace THINK with SPEAK partway down.
	# Recover the same foot phase from hip height, not the new action age.
	var weight := clampf(1.0 - frame.stand/seat_origin.stand, 0.0, 1.0)
	var t := acos(1.0 - 2.0*weight)/PI
	if seat_origin == source:
		var shift := sin(TAU*weight)
		var seat_load := sin(PI*weight)
		frame.tilt.x -= 0.085*seat_load
		frame.body.z += 0.068*shift
		frame.head += Vector3(0, -0.062*seat_load, 0.048*shift)
		frame.compression += 0.32*seat_load
		if profile.member == Member.PUPPY:
			# The haunches settle first. The chin catches up a beat later.
			var settle := sin(TAU*smoothstep(0.46, 1.0, t))
			frame.body.y -= 0.046*settle
			frame.head.y -= 0.074*sin(TAU*smoothstep(0.55, 1.0, t))
			frame.compression += 0.22*settle
	if transition > 0.24:
		# A reply can start speaking before the hind feet have landed.
		var talk := smoothstep(0.0, 0.24, age)
		frame.speech = lerpf(source.speech, target.speech, talk)
		frame.face.mix_from(source.face, target.face, talk)
	var remaining := 1.0 - smoothstep(0.0, 0.22, t)
	frame.lift = seat_origin.lift*remaining
	# Finish the last stride before starting a second step.
	var brake := 0.22*seat_origin.stride
	t = maxf(0.0, (t-brake)/(1.0-brake))
	# A greeting queued during a jump may lift a forepaw only once the
	# first hind paw has planted. The eyes and ears can respond right away.
	frame.wave = minf(frame.wave, smoothstep(0.64, 0.98, t))
	for i in PAWS:
		var front := i < 2
		var lead := i % 2 == (1 if seat_turn >= 0.0 else 0)
		# Both forefeet are down while support changes sides at the rear.
		var span := Vector2(0.0, 0.41) if lead else Vector2(0.55, 0.96)
		if not front:
			span = Vector2(0.06, 0.55) if lead else Vector2(0.41, 0.96)
			if is_zero_approx(seat_turn):
				span = Vector2(0.07, 0.64) if lead else Vector2(0.17, 0.77)
		var step := smoothstep(span.x + 0.032, span.y - 0.032, t)
		var arc := sin(PI*smoothstep(span.x, span.y, t))
		var seated := seated_paw(i)
		var stance := standing_paw(i)
		var origin := seated.lerp(stance, seat_origin.stand)
		# Rotate each paw during its own swing, holding both endpoints on
		# the floor as the body turns. A straight sit needs no front step.
		var bearing := (step-weight)*seat_turn
		var point := origin.lerp(seated, step).rotated(Vector3.UP, bearing)
		var lift := minf(0.105, 0.22*absf(seat_turn) + 0.4*seat_origin.paws[i].length()) if front else 0.087
		point.y += lift*arc
		frame.paws[i] = point - seated.lerp(stance, frame.stand) + seat_origin.paws[i]*remaining
		frame.toes[i] = seat_origin.toes[i]*remaining + lift*arc*(1.0-2.0*step)
	pass


static func seated_paw(i: int) -> Vector3:
	# Front pads stay planted as the hips rise or fold.
	return standing_paw(i) if i < 2 else Vector3(-0.56 if i == 2 else 0.56, REAR_PAD, 0.078)


static func standing_paw(i: int) -> Vector3:
	var side := -1.0 if i % 2 == 0 else 1.0
	return Vector3(0.31*side, FRONT_PAD, 0.53) if i < 2 else Vector3(0.35*side, REAR_PAD, -0.66)


static func route_heading(phase: float) -> float:
	var tangent := sin(phase)
	return -SIDE_YAW*tangent*(1.5 - 0.5*tangent*tangent)


func half_route() -> float:
	return PI + maxf(0.0, travel/TURN_RADIUS - 2.0)


## Sample the root's X offset from the right edge and its yaw. Extend the
## middle of the cosine at peak speed so wider windows add strides without
## stretching them. The feet sample past and future phases across both ends.
func route(phase: float) -> Vector2:
	var half := half_route()
	var along := fposmod(phase, 2.0*half)
	var returning := along >= half
	if returning:
		along -= half
	var straight := clampf(along - PI*0.5, 0.0, half - PI)
	var angle := along - straight
	var distance := minf(TURN_RADIUS, travel*0.5)*(1.0 - cos(angle) + straight)
	var heading := route_heading(angle)
	return Vector2(distance - travel, -heading) if returning else Vector2(-distance, heading)


## Pick one floor point at mid-stance. Invert the predicted translation
## and turn so the same paw stays there until the next recovery stroke.
func floor_offset(index: int, phase: float) -> Vector3:
	var paw := standing_paw(index)
	var here := route(patrol)
	var plant := route(phase)
	var offset := Vector3.RIGHT*(plant.x - here.x)
	offset += paw.rotated(Vector3.UP, plant.y)
	var local := offset.rotated(Vector3.UP, -here.y) - paw
	return local if action == Action.RUN else local.limit_length(0.33)


func track_step(index: int, phase: float, contact: float, duration: float) -> void:
	var unit := fposmod(phase, 1.0)
	var mid := patrol + (0.5*contact - unit)*duration
	var base := floor_offset(index, mid)
	if unit > contact:
		base = base.lerp(floor_offset(index, mid + duration), smoothstep(contact, 1.0, unit))
	base = base.limit_length(0.33)
	base.y = target.paws[index].y
	target.paws[index] = base
	pass


## Solve lift and toe rotation first. The caller uses the swing phase to
## select the next contact on a path or recover above a stationary spot.
func step_paw(index: int, phase: float, contact: float, height: float) -> float:
	var cycle := fposmod(phase, 1.0)
	var swing := maxf(0.0, (cycle - contact)/(1.0 - contact))
	var arc := sin(PI*swing)
	target.paws[index] = Vector3.UP*(height*arc*arc)
	target.toes[index] = arc*arc*(0.38 - 1.05*swing)
	return swing


func run_period() -> float:
	return RUN_PERIOD*profile.step_time


func gait(t: float, running: bool, heading: float) -> void:
	target.stand = 1.0
	target.stride = 1.0
	target.yaw = heading - VIEW_YAW
	target.wag = 0.6
	# A shorter step covers proportionally less ground at the same
	# patrol speed. Use that period for both the swing and the support.
	var period := run_period() if running else WALK_PERIOD*profile.step_time
	var cycle := t / period
	var a := cycle*TAU
	if running:
		# A gallop has staggered fore and hind contacts, then suspension.
		for i in PAWS:
			var phase := cycle - RUN_DELAY[i]
			var contact := 0.25 if i < 2 else 0.24
			var swing := step_paw(i, phase, contact, 0.29 if i < 2 else 0.25)
			if travel > 0.0:
				track_step(i, phase, contact, period*RUN_RATE)
			var stride := 0.34 if travel > 0.0 else 0.54
			if first_stride and i < 2 and travel > 0.0:
				stride *= smoothstep(0.20, 0.55, t)
			var arc := sin(PI*swing)
			target.paws[i].z += stride*arc*arc*(swing if i < 2 else swing - 1.0)
		var suspension := maxf(0.0, (fposmod(cycle, 0.50) - 0.33)/0.17)
		# Keep spine and skull on smooth arcs through the short aerial beats.
		var spring := -cos(2.0*a - 2.1)
		target.lift = 0.041*4.0*suspension*(1.0-suspension)
		target.body.y = 0.078*spring - target.lift
		target.tilt.x = 0.18*sin(a + 0.35)
		target.head.y = -0.095 - 0.085*sin(a) + 0.029*spring - target.lift
		target.head.z = 0.075*cos(a)
		target.tail.z = -0.076*cos(a)
		target.tail_open = 1.0
		target.tail_drop = 0.49 + 0.065*cos(a - 0.9)
		target.look = Vector3(0.055*sin(a), -0.12, 0.025*cos(a))
		target.ears = 0.24 + 0.18*cos(a)
		target.pant = 0.94
	else:
		# Four beats, hind paw followed by the front paw on the same side.
		for i in PAWS:
			var phase := cycle + 0.5*(i % 2) + (0.22 if i >= 2 else 0.0)
			var swing := step_paw(i, phase, 0.63, 0.17)
			if travel > 0.0:
				track_step(i, phase, 0.63, period*WALK_RATE)
			else:
				target.paws[i].z = target.paws[i].y*(1.4*swing - 0.32 if i < 2 else 1.4*swing - 1.08)
		target.body = Vector3(-0.066*sin(a), 0.033*cos(a*2.0), 0.0)
		target.tilt = Vector3(0.042*cos(2.0*a), -0.082*sin(a), 0.046*sin(a))
		target.tail_open = 0.46 + 0.11*sin(a - 0.85)
		target.head = Vector3(-0.024*sin(a - 0.32), -0.032 + 0.027*cos(a*2.0-0.9), 0.02*sin(a))
		target.look = Vector3(0.031*cos(2.0*a-0.79), 0.08*sin(a), 0.054*sin(a-0.6))
		target.pant = 0.36
	if profile.member == Member.PUPPY:
		var bob := -cos(2.0*a-2.1) if running else cos(2.0*a)
		target.body.y += 0.022*bob
		target.head.y += 0.034*bob
		target.tilt.z += 0.058*sin(a)
		target.look.z += 0.049*sin(a-0.46)
	if travel > 0.0:
		separate_feet()
		# Nose and inside shoulder lead the planted feet through the turn.
		var turn := route(patrol + 0.22).y - heading
		target.look.y += 0.62*turn
		target.tilt.z -= 0.24*turn
		target.ear_bias += 0.26*turn
		target.tail.z += 0.20*turn
	if first_stride:
		var gather := exp(-98.0*pow(t-0.135, 2))
		target.body += Vector3(0.0, -0.092, -0.074)*gather
		target.head += Vector3(0.0, -0.125, 0.042)*gather
		target.compression += 0.65*gather
		target.ears += 0.21*gather
	target.look.y -= 0.46*smoothstep(-0.7, 0.7, heading)
	pass


## Settle only after the original four-foot transfer has finished. Lift
## the moving pad over its neighbour before laying it on the other wrist.
func relax() -> void:
	var t := age - transition
	var weight := smoothstep(0.05, 0.86, t)
	var side := 1.0 if rest_style == 1 else -1.0
	if action == Action.SIT:
		var foot := 3 if side > 0 else 2
		target.body.x += 0.065*side*weight
		target.look.z += 0.091*side*weight
		target.head.x += 0.077*side*weight
		target.paws[foot] += Vector3(0.088*side*weight, 0.072*sin(PI*weight), 0.205*weight)
		target.toes[foot] -= 0.16*weight
		return
	if source.down > 0.99:
		weight = 1.0
	if rest_style == 1:
		target.paws[0].x += 0.33*weight
		target.paws[0].z -= 0.075*weight
		target.paws[1] += Vector3(-0.56*weight, 0.22*weight + 0.19*sin(PI*weight), 0.18*weight)
		target.head.x -= 0.097*weight
		target.look.z += 0.115*weight
	else:
		target.tilt.z -= 0.27*weight
		target.body += Vector3(0.09, 0.033, 0.0)*weight
		target.head += Vector3(0.174, -0.091*(1.0-target.asleep), 0.048)*weight
		target.look.z -= 0.25*weight
		target.paws[0].z -= 0.36*weight
		target.paws[1].z += 0.10*weight
		target.paws[2].z += 0.20*weight
		target.tail_offset.x += 0.11*weight
	pass


## Two paws approaching one another share the same correction.
func separate_feet() -> void:
	for i in [0, 2]:
		var left := target.paws[i]
		var right := target.paws[i+1]
		var width := standing_paw(i + 1).x - standing_paw(i).x
		var overlap := MIN_PAW_GAP - width - right.x + left.x
		var split := 0.5*maxf(0.0, overlap)
		if action == Action.RUN and absf(overlap) < 0.04:
			split = pow(overlap + 0.04, 2)/0.32
		target.paws[i].x -= split
		target.paws[i+1].x += split
	pass


## Round the ends of each parabola into the takeoff and landing poses.
static func flight_phase(t: float, launch: float, duration: float) -> float:
	var flight := clampf((t-launch)/duration, 0.0, 1.0)
	var edge := minf(flight, 1.0 - flight)
	if edge < 0.18:
		var blend := edge/0.18
		var soft := edge*blend*(2.0 - blend)
		flight = soft if flight < 0.5 else 1.0 - soft
	return flight


## The first landing supplies the crouch for the second hop. Scale its
## height with flight time squared to keep both arcs under one gravity.
func jump(t: float) -> void:
	target.stand = 1.0
	# Straighten the forelegs as the shoulders recover from landing.
	target.stride = 1.0 - smoothstep(jump_duration() - 0.20, jump_duration(), t)
	target.yaw = lerp_angle(source.yaw, 0.0, smoothstep(TAKEOFF, 0.87, t))
	var flight := flight_phase(t, TAKEOFF, FLIGHT_SECONDS)
	var hop := flight_phase(t, REBOUND_TAKEOFF, REBOUND_FLIGHT) if double_jump else 0.0
	var ratio := REBOUND_FLIGHT/FLIGHT_SECONDS
	var tuck := sin(PI*flight) + ratio*sin(PI*hop)
	target.lift = 4.0*JUMP_HEIGHT*(flight*(1.0-flight) + ratio*ratio*hop*(1.0-hop))
	var takeoff_load := exp(-100.0*pow(t-0.17, 2))
	var land := exp(-125.0*pow(t-0.965, 2))
	var squat := takeoff_load + 0.87*land
	var nod := exp(-77.0*pow(t-0.19, 2)) + 0.82*exp(-86.0*pow(t-0.99, 2))
	var release := smoothstep(0.20, 0.30, t)*(1.0 - smoothstep(0.30, 0.49, t))
	var follow := smoothstep(0.7, 0.88, t)*(1.0 - smoothstep(0.88, 0.98, t))
	var flick := exp(-125.0*pow(t-0.32, 2)) + exp(-119.0*pow(t-1.0, 2))
	if double_jump and t > REBOUND_START:
		var settle := exp(-196.0*pow(t-1.54, 2))
		squat += 0.60*settle
		nod += 0.53*exp(-166.0*pow(t-1.565, 2))
		flick += 0.8*exp(-218.0*pow(t-1.58, 2))
		release += 0.68*smoothstep(REBOUND_START, 1.13, t)*(1.0 - smoothstep(1.13, 1.26, t))
		follow += 0.61*smoothstep(1.36, 1.48, t)*(1.0 - smoothstep(1.48, 1.56, t))
	target.compression = squat - 0.53*release - 0.23*tuck
	target.body = Vector3(0.0, -0.255*squat, -0.088*takeoff_load + 0.046*land)
	target.tilt.x = 0.13*takeoff_load - 0.26*(sin(TAU*flight) + ratio*sin(TAU*hop))
	target.head.y = -0.29*nod - 0.18*tuck
	target.head.z = -0.066*takeoff_load + 0.067*land
	target.look = Vector3(-0.17*tuck + 0.21*nod, 0.20*tuck, 0.12*sin(PI*flight) - 0.19*sin(PI*hop))
	target.ears = 0.41*nod + 0.31*tuck + 0.26*flick
	target.ear_bias = 0.105*(release-follow)
	var joy := smoothstep(0.06, 0.34, t)
	target.emote(Emotion.EXCITED, joy)
	target.emote(Emotion.HAPPY, smoothstep(0.45, 0.93, sin(PI*flight)))
	target.shut = 0.84*takeoff_load + 0.63*land
	target.pant = 0.82*sin(PI*flight)
	target.face.jaw *= 1.0 - 0.85*squat
	target.wag = 0.75 + 0.52*joy
	var float_tail := smoothstep(0.18, 0.55, t)*(1.0 - smoothstep(0.66, 1.13, t))
	target.tail_open = 0.38 + 0.62*float_tail
	target.tail_drop = 0.40*float_tail
	for i in PAWS:
		var front := i < 2
		var side := -1.0 if i % 2 == 0 else 1.0
		target.paws[i] = Vector3(0.12*side, 0.26 if front else 0.19, 0.32 if front else -0.16)*tuck
		if front:
			target.paws[i].y += 0.07*side*sin(PI*hop)
			# Keep the current support under the shoulders until the spring releases.
			var start := source.paws[i]
			start.y = 0.0
			target.paws[i] += start*(1.0 - smoothstep(0.19, 0.40, t))
		var stagger := release if front else follow
		target.paws[i].y += 0.135*stagger
		target.paws[i].z += (0.12 if front else -0.09)*stagger
		target.toes[i] = (-0.92 if front else 0.57)*tuck + (-0.27 if front else 0.24)*stagger
	pass


func roll_over(t: float) -> void:
	target.stand = 1.0
	var tuck := smoothstep(0.0, 0.39, t) * (1.0 - smoothstep(1.45, ROLL_SECONDS, t))
	target.stride = tuck
	target.emote(Emotion.HAPPY, tuck)
	var turn := smoothstep(0.24, 1.59, t)
	# Toss the head on getting up. The loose ear tips catch up later.
	var up := smoothstep(1.50, 1.80, t)
	var shake := smoothstep(1.44, 1.6, t)*(1.0-smoothstep(1.68, ROLL_SECONDS, t))
	var phase := 23.0*(t-1.47)
	target.roll = TAU*turn + 0.21*sin(TAU*turn)
	target.yaw = 0.17*tuck
	target.body.y = -0.24*tuck
	target.head = Vector3(0.0, -0.45, -0.13)*tuck
	target.look = Vector3(0.05, -0.15, 0.095*sin(target.roll))*tuck
	target.look += Vector3(-0.07*up, 0.25*up, 0.13*up + 0.22*shake*sin(phase))
	target.tail = Vector3(0.12, 0.16, -0.31)*tuck
	target.ears = 0.7*tuck
	target.ear_bias = -0.21*shake*sin(phase-1.1)
	target.shut = tuck
	target.pant = 0.76*up
	target.face.blush += 0.54*up
	target.face.sparkle += 0.72*up
	target.face.eye_size += 0.10*up
	target.tail_open = 0.72*up
	target.wag = 1.17*up
	var back := 0.5 - 0.5*cos(target.roll)
	target.body.y += 0.32*back
	target.tail_offset = Vector3(0.0, -0.40, 0.05)*back
	for i in PAWS:
		var front := i < 2
		var kick_phase := 16.0*t - (0.0 if front else 1.45)
		var kick := (1.0 if i % 2 else -1.0)*sin(kick_phase)*back
		var reach := 0.235*tuck + 0.33*back if front else 0.15*back
		target.paws[i] = Vector3(0.0, 0.09*back + 0.1*kick, reach + 0.07*kick)
		target.toes[i] = -1.05*back if front else -0.35*back + 0.33*kick
	pass


func dig(t: float) -> void:
	var cycle := t/DIG_PERIOD
	var beat := -cos(TAU*cycle*2.0)
	target.stand = 1.0
	target.stride = 1.0
	target.yaw = (SIDE_YAW if dig_right else -SIDE_YAW) - VIEW_YAW
	target.body = Vector3(0.045*sin(TAU*cycle), -0.05 + 0.035*beat, -0.07)
	target.tilt = Vector3(0.43, 0.0, -0.09*sin(TAU*cycle))
	target.head = Vector3(0.025*sin(TAU*cycle), -0.196 + 0.045*beat, 0.02)
	target.look = Vector3(0.54 + 0.018*beat, -0.51 if dig_right else 0.05, 0.045*sin(TAU*cycle))
	target.tail.z = 0.07
	target.tail_open = 0.50 + 0.19*sin(TAU*cycle*0.5 - 1.35)
	target.ears = 0.24 - 0.11*beat
	target.wag = 1.0
	for i in 2:
		var phase := fposmod(cycle + i*0.5, 1.0)
		var reach := smoothstep(0.0, 0.57, phase) - smoothstep(0.57, 1.0, phase)
		var arc := sin(PI*minf(1.0, phase/0.565))
		var lift := arc*arc
		target.paws[i] = Vector3((-0.08 if i == 0 else 0.08), 0.234*lift, -0.33 + 0.95*reach)
		target.toes[i] = lift*(0.38 - 0.22*reach)
	pass


## Integral of a smoothstep velocity ramp with a constant-speed middle.
func chase_progress(t: float) -> float:
	var unit := clampf((t - 0.28)/2.6, 0.0, 1.0)
	var edge := minf(unit, 1.0 - unit)
	var ramp := 0.18
	var x := edge/ramp
	var arc := ramp*x*x*x*(1.0 - 0.5*x) if edge < ramp else edge - ramp*0.5
	arc /= 1.0 - ramp
	return arc if unit < 0.5 else 1.0 - arc


func chase(t: float) -> void:
	var curl := smoothstep(0.0, 0.52, t)*(1.0 - smoothstep(2.52, CHASE_SECONDS, t))
	var turn := chase_progress(t)*TAU*2.0
	target.stand = 1.0
	target.stride = curl
	target.yaw = turn
	# Bring the whole spine back by the extra cheek radius. Keep the
	# distance to the returning tail without zooming the camera mid-turn.
	var tuck := 1.25*(profile.cheeks.x-1.0)
	target.body = Vector3(-0.16, 0.048*sin(6.0*turn), -0.04-tuck)*curl
	target.tilt.z = -0.21*curl
	# Keep the cheeks ahead of the wagging coil. The muzzle sweeps
	# back toward its outer edge as the spine bends into the turn.
	target.head = Vector3(0.213, -0.064 - 0.029*cos(6.0*turn), 0.055-tuck)*curl
	target.look = Vector3(0.22, 1.97 + 0.12*sin(2.0*turn), -0.21)*curl
	target.tail = Vector3(0.0, -1.46, 0.02)*curl
	target.tail_offset = Vector3(0.16, 0.11, 0.0)*curl
	target.ears = 0.33*curl
	target.wag = 0.94
	target.pant = curl
	# The forefeet straddle the middle of the first support arc.
	var contact := 0.45
	var stagger := 0.065
	var cycle := turn*3.0/TAU + 0.5*(contact + stagger)
	for i in PAWS:
		var phase := fposmod(cycle + (0.5 if i >= 2 else 0.0) - stagger*(i % 2), 1.0)
		step_paw(i, phase, contact, 0.165*curl)
		var paw := standing_paw(i)
		var arc := (0.5*contact - phase + smoothstep(contact, 1.0, phase))*TAU/3.0
		var next := paw.rotated(Vector3.UP, arc)
		next.z *= 1.0 - 0.88*target.paws[i].y
		target.paws[i] += (next - paw)*curl
		target.toes[i] *= curl
	pass


func lie_down(t: float, sleeping: bool) -> void:
	target.stand = 1.0
	target.stride = 1.0
	target.down = 1.0
	var heading := wrapf(source.yaw + VIEW_YAW, -PI, PI)
	target.yaw = clampf(heading, -1.05, 0.62) - VIEW_YAW
	target.asleep = 1.0 if sleeping else 0.0
	var phase := t*1.85 + 0.33*sin(t*0.97)
	var breath := sin(phase)
	target.body.y = 0.01 + 0.014*breath
	target.head.y = 0.01 + (0.005 if sleeping else 0.014)*sin(phase - 0.38)
	target.look = Vector3(0.18, 0.08, -0.1) if sleeping else Vector3(-0.05, 0.13, 0.18)
	target.look.y -= 0.46*smoothstep(-0.3, 0.6, heading)
	target.ears = 0.41 if sleeping else 0.16
	target.tail.y = -0.50
	target.tail.z = -0.075*target.asleep
	target.tail_open = 1.0
	target.tail_drop = 1.0 if sleeping else 0.79 + 0.05*sin(2.25*t)
	target.tail_offset.y = 0.155
	target.shut = target.asleep
	pass
