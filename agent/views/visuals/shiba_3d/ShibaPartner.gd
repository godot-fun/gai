extends TextureRect

## A visiting actor with its own stride. Distance is measured from the
## edge of the canvas to the front edge of this actor's display square.
const Actor := preload("ShibaActor.gd")
const Navigation := preload("ShibaNavigation.gd")
const Motion := Actor.Motion
const Action := Motion.Action
const FLOOR := 0.866
const RAMP := 0.34
const PIVOT := 0.16
const MAX_RUN := 2.65
const BOUND := 0.54

var motion := Motion.new()
var actor: Actor
var stage := SubViewport.new()
var camera := Camera3D.new()
var clock := 3.27
var side := 1.0
var inset := 0.0
var baseline := 0.0
var duration := 0.0


func _init(profile: Motion.Profile, resolution: int, meshes: Dictionary[int, Mesh]) -> void:
	motion.profile = profile
	actor = Actor.new(motion.profile, meshes)
	stage.size = Vector2i.ONE*resolution
	z_as_relative = false
	add_child(stage)
	pass


func _ready() -> void:
	actor.mount(stage, camera, self)
	actor.idle.occupied = true
	pass


## Start at speed outside the window. The return uses the same path
## backwards, with the acceleration at the meeting point in both cases.
func start_run(distance: float, outward: bool) -> void:
	duration = clampf(distance/(size.x*1.18) + RAMP*0.5, 0.82, MAX_RUN)
	motion.play(Action.RUN, true)
	if not outward:
		motion.advance(0.44, -side*Motion.SIDE_YAW)
	pass


## Integrate a short acceleration ramp analytically. Run at full speed
## through the window edge so the tail never slows to a stop on screen.
func run(delta: float, age: float, distance: float, outward: bool, area: Vector2, host: Rect2) -> void:
	var t := clampf(age-PIVOT if outward else duration-age, 0.0, duration)
	var speed := distance/(duration-RAMP*0.5)
	var covered := speed*(0.5*t*t/RAMP if t < RAMP else t-RAMP*0.5)
	# A moving leader can shorten the approach. Turn only on departure.
	var next := minf(inset, distance-covered) if outward else maxf(inset, distance-covered)
	place(area, host, next)
	var direction := side if outward else -side
	var pixels := size.x/camera.size
	# Extend the straight section beyond the clip edges. Otherwise the
	# regular patrol gait starts turning back as the guest runs out.
	motion.travel = (area.x+2.0*size.x)/pixels
	var along := (get_rect().get_center().x+size.x)/(area.x+2.0*size.x)
	motion.patrol = Navigation.phase_at(motion, along, direction > 0.0)
	var pace := clampf(speed*minf(1.0, t/RAMP)/(pixels*Motion.RUN_RATE), 0.72, 1.85)
	if outward:
		# Turn on the first planted step. Speeding up the turn with the
		# stride would whip the head around on a long run.
		pace = lerpf(1.0, pace, smoothstep(PIVOT, RAMP, t))
	motion.advance(delta*pace, direction*Motion.SIDE_YAW)
	if not outward and t < BOUND:
		bound(1.0-t/BOUND)
	pass


## The last stride is a bound. Fold the legs in flight, then reach
## forward with the front paws before the standing pose takes the load.
func bound(phase: float) -> void:
	var arc := 4.0*phase*(1.0-phase)
	var tuck := sin(PI*phase)
	var frame := motion.frame
	frame.lift += 0.39*arc
	frame.tilt.x -= 0.16*sin(TAU*phase)
	frame.head.y -= 0.09*tuck
	frame.ears += 0.25*tuck
	frame.emote(Motion.Emotion.HAPPY, tuck)
	for i in Motion.PAWS:
		var reach := 0.09+0.23*phase if i < 2 else -0.19
		frame.paws[i] = frame.paws[i].lerp(Vector3(0.0, 0.22, reach), tuck)
		frame.toes[i] = lerpf(frame.toes[i], -0.25, tuck)
	pass


func stand(delta: float, distance: float, area: Vector2, host: Rect2) -> void:
	place(area, host, distance)
	motion.play(Action.STAND)
	motion.advance(delta)
	pass


func room(area: Vector2, host: Rect2) -> float:
	return host.position.x if side < 0.0 else floorf(area.x)-host.end.x


## Keep the leader's route untouched. If it moves during a departure,
## only the visitor gives way, including on a same-frame resize.
func place(area: Vector2, host: Rect2, distance: float) -> void:
	inset = clampf(distance, 0.0, maxf(0.0, room(area, host)))
	var left := inset-size.x if side < 0.0 else ceilf(area.x)-inset
	baseline = host.position.y + FLOOR*host.size.y
	var top := clampf(baseline-size.y*FLOOR, Margin.ma_4, maxf(Margin.ma_4, area.y-size.y-Margin.ma_4))
	position = Vector2(left, top).round()
	camera.h_offset = (position.x-left)*camera.size/size.x
	pass


func project(part: Node3D) -> Vector2:
	return position + size*camera.unproject_position(part.global_position)/Vector2(stage.size)


func pose(delta: float, frame: Motion.Pose) -> void:
	clock += delta
	actor.idle.advance(delta, motion, 0.0)
	actor.pose(clock, 0.0, frame, delta)
	pass
