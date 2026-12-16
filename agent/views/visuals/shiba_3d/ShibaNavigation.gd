extends RefCounted

## Destinations live in fractions of the usable strip, from left to right.
## Reuse the gait's curved route at both ends, including its foot predictions.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
enum Trip { NONE, EXPLORE, WORK, YIELD, REST }
enum Phase { NOTICE, TRAVEL, INSPECT }

var rng := RandomNumberGenerator.new()
var trip := Trip.NONE
var phase := Phase.NOTICE
var age := 0.0
var duration := 0.0
var goal := 0.0
var direction := -1.0
var previous := 1.0
var visits := 0
var avoid := Vector2.INF
var avoid_left := 0.0
var rate := 0.0
var frame := Motion.Pose.new()


func cancel() -> void:
	trip = Trip.NONE
	phase = Phase.NOTICE
	age = 0.0
	pass


func reset() -> void:
	cancel()
	avoid = Vector2.INF
	avoid_left = 0.0
	pass


static func position(motion: Motion) -> float:
	return 1.0 + motion.route(motion.patrol).x / motion.travel if motion.travel > 0.0 else 0.5


## Invert the cosine ends and the straight middle analytically. Mirroring
## phase at rest changes direction without translating the planted paws.
static func phase_at(motion: Motion, x: float, right: bool) -> float:
	var half := motion.half_route()
	var radius := minf(Motion.TURN_RADIUS, motion.travel*0.5)
	if radius <= 0.0:
		return 0.0
	var distance := (1.0 - clampf(x, 0.0, 1.0))*motion.travel/radius
	var phase_x := PI*0.5 + distance - 1.0
	if distance < 1.0:
		phase_x = acos(1.0 - distance)
	elif distance > 1.0 + half - PI:
		phase_x = half - acos(clampf(1.0 - motion.travel/radius + distance, -1.0, 1.0))
	return 2.0*half - phase_x if right else phase_x


func advance(delta: float, motion: Motion) -> void:
	avoid_left = maxf(0.0, avoid_left - delta)
	if avoid_left == 0.0:
		avoid = Vector2.INF
	if motion.travel < Motion.TURN_RADIUS:
		cancel()
	if trip != Trip.NONE:
		age += delta
	pass


## Keep only an exclusion interval, never text, key codes or a pointer trail.
func reserve(center: float, radius: float, seconds: float) -> void:
	avoid = Vector2(center - radius, center + radius)
	avoid_left = seconds
	pass


func blocked(x: float) -> bool:
	return x > avoid.x and x < avoid.y


func safe_side(x: float) -> Vector2:
	if not avoid.is_finite():
		return Vector2(0, 1)
	var left := x <= avoid.x or (blocked(x) and avoid.x > 1.0 - avoid.y)
	var room := Vector2(0, avoid.x) if left else Vector2(avoid.y, 1)
	return room.clamp(Vector2.ZERO, Vector2.ONE)


func choose(motion: Motion, kind: Trip) -> float:
	var x := position(motion)
	var room := safe_side(x)
	if avoid.x <= 0.0 and avoid.y >= 1.0:
		return x
	if kind == Trip.REST:
		return room.x if room.y < 1.0 or (room.x == 0.0 and x < 0.5) else room.y
	if kind == Trip.YIELD or blocked(x):
		return room.x if room.x == 0.0 else room.y
	# A quick retry can arrive while the previous run is still coasting.
	# Continue to the clear end of that lane instead of braking a second time.
	if rate > 0.0 and kind == Trip.WORK:
		return room.y if motion.patrol >= motion.half_route() else room.x
	var best := x
	var score := -INF
	var edge := visits % 3 == 0
	for i in 8:
		var point := rng.randf_range(room.x, room.y)
		if i == 0 and edge:
			point = room.x if x >= 0.5 else room.y
		var gap := absf(x-point)
		var length := gap*motion.travel
		var novelty := absf(previous-point)
		var value := minf(length, 2.8) + 0.52*novelty + rng.randf_range(0, 0.36)
		if i == 0 and edge and length > 0.9:
			value += 2.0
		if rate > 0.0 and (point > x) != (motion.patrol >= motion.half_route()):
			continue
		if value > score:
			score = value
			best = point
	return best


func begin(motion: Motion, kind: Trip, target: float = -1.0, notice: float = 0.0) -> void:
	goal = choose(motion, kind) if target < 0.0 else clampf(target, 0.0, 1.0)
	var x := position(motion)
	direction = 1.0 if goal > x else -1.0
	trip = kind
	phase = Phase.NOTICE
	age = 0.0
	duration = notice
	if absf(goal-x)*motion.travel < 0.18:
		arrive()
	elif notice <= 0.0:
		depart(motion)
	pass


func depart(motion: Motion) -> void:
	if rate == 0.0:
		motion.patrol = fposmod(phase_at(motion, position(motion), direction > 0.0), 2.0*motion.half_route())
		motion.start_patrol = motion.patrol
	phase = Phase.TRAVEL
	age = 0.0
	pass


func arrive() -> void:
	previous = goal
	visits += 1
	phase = Phase.INSPECT
	age = 0.0
	duration = rng.randf_range(1.12, 2.05)
	if goal < 0.02 or goal > 0.98:
		duration += 0.38
	pass


## Brake before the target. Limit the integrated stride too, so even a
## stalled frame cannot cross a destination or wrap around an endpoint.
func check_arrival(motion: Motion, delta: float) -> float:
	if phase == Phase.NOTICE or (phase == Phase.INSPECT and rate == 0.0):
		return INF
	var x := position(motion)
	var stop := phase_at(motion, goal, direction > 0.0)
	var remaining := maxf(0.0, stop - motion.patrol)
	if phase == Phase.INSPECT:
		return remaining
	var braking := rate*rate/(2.0*Motion.PATROL_ACCEL)
	var conflict := motion.travel > 0.0 and blocked(x + direction*0.28/motion.travel) and not blocked(x)
	if conflict:
		remaining = minf(remaining, braking)
		goal = 1.0 + motion.route(motion.patrol + remaining).x/motion.travel
	if remaining <= braking + rate*delta*0.5 or (goal-x)*direction <= 0.0:
		arrive()
	return remaining


## Integrate the stride along the route. Coasting uses the same braking
## distance for the root and for the feet that must stay planted.
func step(motion: Motion, delta: float) -> bool:
	motion.coast = 0.0
	if motion.travel <= 0.0:
		rate = 0.0
		return false
	var limit := check_arrival(motion, delta)
	var requested := 0.0
	if phase != Phase.INSPECT:
		match motion.action:
			Action.WALK:
				requested = Motion.WALK_RATE
			Action.RUN:
				requested = Motion.RUN_RATE
	if rate == 0.0 and requested == 0.0:
		return false
	var initial := rate
	rate = move_toward(rate, requested, Motion.PATROL_ACCEL*delta)
	var ramp := absf(rate - initial)/Motion.PATROL_ACCEL
	var distance := delta*rate + 0.5*ramp*(initial - rate)
	if distance >= limit:
		distance = limit
		rate = 0.0
		if phase == Phase.TRAVEL:
			arrive()
	motion.patrol = fposmod(motion.patrol + distance, 2.0*motion.half_route())
	if requested == 0.0 and rate > 0.0:
		var remaining := rate*rate/(2.0*Motion.PATROL_ACCEL)
		motion.coast = motion.route(motion.patrol + remaining).x - motion.route(motion.patrol).x
	return true


func action(motion: Motion, gait: Action) -> Action:
	if phase == Phase.NOTICE and age >= duration:
		depart(motion)
	if phase == Phase.NOTICE:
		return Action.SIT
	if phase == Phase.INSPECT:
		return Action.STAND
	return gait


## Shift attention in sequence. The gaze leads the raised ear and the
## shoulders. A stop at the edge earns a longer peek and a look back.
func compose(base: Motion.Pose, motion: Motion) -> Motion.Pose:
	if trip == Trip.NONE or motion.interacting or motion.greeting_age < Motion.GREETING_SECONDS:
		return base
	var t := age
	var weight := 1.0 - maxf(motion.attention, motion.eye_attention)
	if phase == Phase.TRAVEL:
		if trip != Trip.EXPLORE:
			return base
		frame.mix_from(base, base, 1.0)
		var sniff := smoothstep(0.41, 0.88, t) - smoothstep(1.38, 1.94, t)
		frame.emote(Motion.Emotion.CURIOUS, 0.7*weight)
		frame.look.x += (0.40 + 0.043*sin(t*17.0))*sniff*weight
		frame.head.y -= 0.19*sniff*weight
		frame.glance.y -= 0.05*sniff*weight
		return frame
	frame.mix_from(base, base, 1.0)
	var notice := phase == Phase.NOTICE
	var edge := goal < 0.02 or goal > 0.98
	var gaze_weight := smoothstep(0.0, 0.11, t)
	var release := 1.0 - smoothstep(duration - 0.31, duration, t)
	var lean := (smoothstep(0.14, 0.49, t) if notice else smoothstep(0.20, 0.57, t))*release*weight
	var glance := smoothstep(duration*0.54, duration*0.71, t) if not notice else 0.0
	var aim := lerpf(direction, -0.29*direction, glance)
	var look := clampf(aim*0.8 - (base.yaw + Motion.VIEW_YAW + 0.23), -0.98, 0.87)
	var down := 0.11 if notice or edge else 0.39 + 0.07*sin(t*17.0)
	frame.glance = frame.glance.lerp(Vector2(0.078*aim, -0.045 + 0.079*glance), gaze_weight*release*weight)
	frame.ear_bias -= 0.29*direction*smoothstep(0.05, 0.22, t)*release*weight
	frame.look = frame.look.lerp(Vector3(down - 0.24*glance, look, 0.21*aim), lean)
	frame.head += Vector3(0.118*direction, -0.39*down, 0.07)*lean
	frame.body.x += 0.05*direction*lean
	frame.emote(Motion.Emotion.CURIOUS, lean)
	frame.wag += 0.53*lean
	return frame
