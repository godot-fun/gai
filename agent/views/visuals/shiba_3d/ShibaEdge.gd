extends RefCounted

## One actor and one orthographic camera. Roll the view while hanging, so
## the paws can stay on a real window edge without folding the roll rig.
const Director := preload("ShibaDirector.gd")
const Motion := Director.Motion
const Action := Motion.Action
const Emotion := Motion.Emotion
const Trip := Director.Trip
enum Kind { NONE, SIDE, TOP, CLIMB }
const ENTRIES: Array[Kind] = [Kind.SIDE, Kind.TOP, Kind.CLIMB]
const HOLD: Array[float] = [0.0, 1.80, 1.88, 1.54]
const FLIGHT: Array[float] = [0.0, 0.54, 0.72, 0.52]
const SETTLE := 0.44
const INTERRUPT := 0.19
const TOP_TURN := 0.36
const MIN_EDGE := 80

var kind := Kind.NONE
var side := 1.0
var age := 0.0
var caught := INF
var gaze := Vector2.ZERO
var neck := Vector2.ZERO
var slip := false
var departure := 0.0
var release := 0.0
var rest := 0.0
var still := Motion.Pose.new()
var pose := Motion.Pose.new()
var frame := Motion.Pose.new()


## Alternate the slip on successive upside-down visits. Aborted tasks
## leave the family's visit counter untouched.
func arrive(visit: int, right: bool) -> void:
	var entry := ENTRIES[visit % ENTRIES.size()]
	start(entry, right, entry == Kind.TOP and visit % 2 == 1)
	pass


func start(entry: Kind, right: bool, lose_grip: bool = false) -> void:
	kind = entry
	side = 1.0 if right else -1.0
	age = 0.0
	caught = INF
	gaze = Vector2.ZERO
	neck = Vector2.ZERO
	slip = lose_grip
	departure = 0.0
	release = 0.0
	rest = 0.0
	pass


func airborne() -> bool:
	return kind != Kind.NONE and departure < 1.0


func roll() -> float:
	if kind == Kind.SIDE:
		return -side*PI*0.5*(1.0 - smoothstep(0.06, 0.89, departure))
	if kind == Kind.TOP and departure < TOP_TURN:
		return PI
	return 0.0


## Watch in head coordinates. A still cursor that the puppy happens to
## move under must never trigger the retreat, or count as a pat.
func observe(offset: Vector2, moved: bool, delta: float, profile: Motion.Profile) -> void:
	if departure > 0.0:
		return
	var aim := offset.limit_length() if offset.is_finite() else Vector2.ZERO
	gaze = gaze.lerp(aim, 1.0 - exp(-31.0*delta))
	neck = neck.lerp(gaze, 1.0 - exp(-profile.neck_rate*delta))
	if kind == Kind.SIDE and moved and age > 0.54 and offset.length_squared() < 0.85 and is_inf(caught):
		caught = age
	pass


## Freeze the grip where the interruption found it. Only the release
## accelerates, so a short tool call cannot replay the whole greeting.
## Return whether the display transform needs refreshing this frame.
func advance(delta: float, d: Director) -> bool:
	if kind == Kind.NONE:
		# Finish the walk at normal scale. Changing stride length with
		# a planted foot would make the last steps slide along the floor.
		var settle := d.running and d.navigation.trip == Trip.NONE and d.motion.action in [Action.LIE, Action.SLEEP]
		if settle and rest == 0.0:
			side = 1.0 if Director.Navigation.position(d.motion) >= 0.5 else -1.0
		var previous := rest
		rest = move_toward(rest, 1.0 if settle else 0.0, delta*(0.83 if settle else 2.9))
		return previous != rest
	if release > 0.0 or not d.running or d.motion.action not in [Action.STAND, Action.THINK, Action.SIT] or d.notice_until > d.time:
		if age == 0.0:
			kind = Kind.NONE
			return true
		release += delta/INTERRUPT
		departure += delta/INTERRUPT
		if release >= 1.0:
			kind = Kind.NONE
		return true
	var hold := HOLD[kind] if is_inf(caught) else maxf(HOLD[kind], caught + 1.05)
	if age < hold:
		var beat := minf(delta, hold-age)
		age += beat
		delta -= beat
	var gripping := airborne()
	departure += delta/FLIGHT[kind]
	if gripping and not airborne():
		# The two paws were occupied. Give each family member its usual
		# greeting once the feet touch down, unless work cut in first.
		d.greet((departure-1.0)*FLIGHT[kind])
	if departure >= 1.0 + SETTLE/FLIGHT[kind]:
		kind = Kind.NONE
	return true


func hiding() -> float:
	if is_inf(caught):
		return 0.0
	var t := age - caught
	return smoothstep(0.045, 0.24, t) - smoothstep(0.39, 0.84, t)


func sliding() -> float:
	if kind != Kind.TOP or not slip:
		return 0.0
	return smoothstep(1.06, 1.23, age) - smoothstep(1.33, 1.64, age)


## Distance from the top of the unrolled square to the ledge, in units
## of the displayed square. The same value drives placement and contact.
func reach() -> float:
	var t := age
	if kind == Kind.SIDE:
		var peek := 0.19*smoothstep(0.0, 0.32, t) + 0.25*smoothstep(0.29, 0.71, t)
		peek += 0.20*smoothstep(0.73, 1.13, t) - 0.026*smoothstep(1.2, 1.79, t)
		return lerpf(peek, 0.11, hiding())
	var initial_reach := 0.22*smoothstep(0.0, 0.28, t)
	if kind == Kind.TOP:
		return initial_reach + 0.40*smoothstep(0.32, 0.95, t) + 0.09*sliding()
	var pull := 0.33*smoothstep(0.3, 0.88, t) - 0.065*smoothstep(0.93, 1.12, t)
	return initial_reach + pull + 0.16*smoothstep(1.12, 1.43, t) - 0.04*smoothstep(1.43, 1.54, t)


func place(route: Rect2, canvas: Vector2) -> Rect2:
	var edge := route.size.x
	var point := route.position
	if kind == Kind.NONE:
		if rest <= 0.0:
			return route
		var scale := smoothstep(0.0, 1.0, rest)
		var small := minf(edge, maxf(MIN_EDGE, edge*0.58))
		var corner := Vector2(point.x + (edge-small if side > 0.0 else 0.0), canvas.y-small-Margin.ma_4)
		return Rect2(point.lerp(corner, scale).round(), Vector2.ONE*roundf(lerpf(edge, small, scale)))
	var progress := smoothstep(0.0, 1.0, departure)
	if kind == Kind.TOP:
		# Pull back through the top before re-entering feet first. The
		# camera can turn upright while the entire actor is out of view.
		var pull := reach()*(1.0 - smoothstep(0.0, TOP_TURN, departure))
		var drop := clampf(inverse_lerp(TOP_TURN, 1.0, departure), 0.0, 1.0)
		point.y = lerpf((pull-1.0)*edge, point.y, drop*drop*(2.0-drop))
	else:
		if kind == Kind.SIDE:
			var x := canvas.x-reach()*edge if side > 0.0 else (reach()-1.0)*edge
			point.x = lerpf(x, point.x, progress)
		else:
			point.y = lerpf(canvas.y-reach()*edge, point.y, progress)
		# The high ear sweeps close to the top at the diagonal of the
		# turn. Short windows have less room for the same jump arc.
		point.y -= minf(0.12*edge, route.position.y+0.008*edge)*sin(PI*progress)
	return Rect2(point.round(), route.size)


func compose(base: Motion.Pose, m: Motion, camera: Camera3D) -> Motion.Pose:
	if kind == Kind.NONE:
		return nest(base, m) if rest > 0.0 else base
	pose.mix_from(still, still, 1.0)
	var t := age
	var hanging := kind == Kind.TOP
	var peeking := kind == Kind.SIDE
	var scan := smoothstep(0.41, 0.68, t) - 1.9*smoothstep(0.92, 1.31, t) + 0.94*smoothstep(1.5, 1.81, t)
	var aim := side*scan*(1.0-neck.length())
	var sway := sin(5.4*t - 2.0) if hanging else 0.0
	var hide := hiding()
	var entry_weight := 1.0 - smoothstep(0.29, 0.71, t)
	var strain := sliding() + hide
	pose.yaw = -Motion.VIEW_YAW
	pose.emote(Emotion.CURIOUS)
	var surprise := 0.0 if is_inf(caught) else 1.0 - smoothstep(0.1, 0.35, t-caught)
	pose.emote(Emotion.SURPRISED, maxf(sliding(), surprise))
	pose.glance = Vector2(0.063*aim, 0.042) + Vector2(gaze.x, -gaze.y)*0.081
	pose.head = Vector3(0.13*sway + 0.064*neck.x, -0.04 + 0.029*sin(t*8.0), 0.0)
	pose.look = Vector3(-0.05 + 0.16*neck.y, -0.23 + 0.16*aim + 0.24*neck.x, 0.125*sway)
	pose.body.x = 0.054*sway
	pose.ear_bias = -0.09*aim + 0.08*sway
	pose.wag = 0.48
	if peeking:
		pose.look.z = side*(0.52 - 0.71*smoothstep(0.52, 1.16, t) + 0.11*hide)
		pose.ear_bias += side*(0.19*entry_weight - 0.17*sin(35.0*t)*smoothstep(0.12, 0.24, t)*entry_weight)
	else:
		pose.head.y -= 0.59*entry_weight
		pose.body.y -= 0.20*entry_weight
		pose.ears = 0.55*entry_weight - (0.115 if hanging else 0.0)
		pose.look.z += 0.10*aim
		pose.shut = 0.72*entry_weight
		if hanging:
			pose.lick = Vector2(-0.41*sway, 0.83*(smoothstep(0.71, 0.89, t) - smoothstep(1.05, 1.19, t)))
		else:
			var heave := smoothstep(0.89, 1.12, t) - smoothstep(1.12, 1.34, t)
			pose.shut += 0.99*heave
			pose.compression = heave
			pose.head.y -= 0.12*heave
			pose.look.x -= 0.16*smoothstep(1.14, 1.5, t)
	pose.ears += 0.18*strain
	grip(camera, reach(), hide)
	return land(base)


## Solve the height of each wrist on the camera's upright axis. The paw
## reaches the rim ahead of the chest, then curls over it under load.
func grip(camera: Camera3D, height: float, hide: float) -> void:
	var angle := roll()
	var up := camera.basis*Vector3(sin(angle), cos(angle), 0.0)
	var peeking := kind == Kind.SIDE
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		var delay := 0.105 if sign_x == side else 0.0
		var plant := smoothstep(0.61, 0.86, age-delay) if peeking else smoothstep(0.06, 0.24, age-delay)
		var hooked := plant*(1.0-hide)
		var depth := 1.09
		var rim := clampf(height+0.13-0.16*hooked, 0.18, 0.75)
		var y := (up.dot(camera.position)+(0.5-rim)*camera.size-up.z*depth)/up.y
		var slip_back := sliding() if sign_x == side else 0.0
		var target := Vector3((0.68 + 0.032*hooked - 0.086*slip_back)*sign_x, y, depth)
		pose.paws[i] = (target-Motion.seated_paw(i))*(hooked if peeking else 1.0)
		pose.toes[i] = (0.50-0.26*slip_back)*hooked
		pose.paw_load[i] = hooked*(0.69 + 0.31*pose.compression - 0.52*slip_back)
	pass


func land(base: Motion.Pose) -> Motion.Pose:
	var flight := smoothstep(TOP_TURN if kind == Kind.TOP else 0.0, 1.0, departure)
	var tuck := sin(PI*flight)
	for i in 2:
		var plant := smoothstep(0.08 + 0.10*i, 0.73 + 0.10*i, flight)
		pose.paws[i] = pose.paws[i]*(1.0-plant) + Vector3(0.0, 0.19, 0.11)*tuck
		pose.paws[i+2] = Vector3(0.0, 0.13, -0.16)*tuck
		pose.toes[i] *= 1.0-plant
		pose.paw_load[i] *= 1.0-plant
	pose.ears += 0.28*tuck
	pose.tilt.x -= 0.21*tuck
	pose.head.y += 0.115*tuck
	pose.look.z *= 1.0-flight
	var after := maxf(0.0, (departure-1.0)*FLIGHT[kind])
	var impact := smoothstep(0.77, 1.0, flight)*(1.0-smoothstep(0.03, 0.19, after))
	var shake := sin(37.0*after)*smoothstep(0.03, 0.12, after)
	pose.compression += 0.95*impact
	pose.body.y -= 0.069*impact
	pose.head.y -= 0.18*impact
	pose.shut += 0.96*impact
	pose.ear_bias += 0.24*shake
	pose.look.z += 0.19*shake
	pose.tilt.z += 0.11*shake
	var weight := 1.0 - smoothstep(0.0, SETTLE, after)
	weight *= 1.0 - smoothstep(0.14, 1.0, release)
	frame.mix_from(base, pose, weight)
	return frame


func nest(base: Motion.Pose, m: Motion) -> Motion.Pose:
	var weight := smoothstep(0.0, 1.0, rest)*base.down
	if weight <= 0.0:
		return base
	frame.mix_from(base, base, 1.0)
	# A glance lifts just the near eyelid. Sustained attention wakes the
	# whole face and releases the chin from the tail for normal petting.
	if m.action == Action.SLEEP and m.attention > 0.0:
		var peek := weight*(smoothstep(0.01, 0.32, m.attention)-smoothstep(0.64, 1.0, m.attention))
		frame.shut *= 1.0 - peek
		frame.asleep = maxf(frame.asleep, peek)
		frame.face.eye_open = frame.face.eye_open.lerp(Vector2(0, 0.92) if side > 0.0 else Vector2(0.92, 0), peek)
	var curled := weight*frame.asleep
	frame.yaw = lerp_angle(base.yaw, -(0.82 + 0.22*frame.asleep)*side - Motion.VIEW_YAW, weight)
	var inward := (0.46 + 0.32*m.attention + 0.26*frame.asleep)*side
	frame.look.y = lerpf(base.look.y, -0.23 + inward + 0.20*m.neck_pointer.x*m.attention, weight)
	frame.paws[0] += Vector3(0.072, 0.0, -0.31)*curled
	frame.paws[1] += Vector3(-0.072, 0.0, -0.34)*curled
	frame.head += Vector3(0.15*side, -0.044, -0.18)*curled
	frame.look.z -= 0.145*side*curled
	frame.tail_wrap = side*curled
	frame.ear_bias += 0.15*curled*exp(-39.0*pow(fposmod(m.age, 5.1)-2.55, 2))
	return frame
