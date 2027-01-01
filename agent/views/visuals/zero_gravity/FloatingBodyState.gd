extends "res://agent/views/visuals/zero_gravity/PlatePhysics.gd".Body

## One live UI slot and the pose of its detached face. Lift controls the
## transition out of the layout. Depth remains free to change throughout flight.
const FOCAL_LENGTH := 1.55
const RELEASE_SECONDS := 0.94
const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]

var control: Control
var rect := Rect2()
var clip := Rect2()
var scroll: ScrollContainer
var is_sidebar := false
var is_button := false
var fully_visible := true
var participation := 1.0
var target_participation := 1.0
var clearance := 1.0

var body_seed: float
var motion_scale: float
var launched := false
var age := 0.0
var lift := 0.0
var offset := Vector2.ZERO
var tilt := Vector2.ZERO
var tumble_time := 0.0
var flight_scale := 1.0
var projection_offset := Vector2.ZERO
var parallax := Vector2.ZERO

var return_center := Vector2.ZERO
var return_velocity := Vector2.ZERO
var return_angle := 0.0
var return_spin := 0.0
var return_lift := 0.0
var return_delay := 0.0
var return_end := 1.0


func _init(p_control: Control, p_mass: float, p_seed: float, p_is_sidebar: bool = false, p_motion_scale: float = 1.0) -> void:
	control = p_control
	mass = p_mass
	body_seed = p_seed
	is_sidebar = p_is_sidebar
	motion_scale = p_motion_scale
	pass


func release_delay(distance: float) -> float:
	var ripple := distance * 0.28 + body_seed * 0.32
	if is_button or is_sidebar:
		return 0.04 + ripple
	return 0.34 + ripple + clampf(mass * 0.20, 0.12, 0.42)


func launch(order: int, speed: float) -> void:
	center = rect.get_center()
	launched = true
	age = 0.0
	rotation = 0.0
	lift = 0.0
	tumble_time = 0.0
	impact = 0.0
	# Distribute neighbouring controls through the volume before releasing
	# them. Adjacent rows can then slide over one another as they lift.
	var phase := order * 2.39996 + 0.92 * body_seed
	depth = 0.5 + 0.405 * sin(phase)
	depth_velocity = 0.122 * cos(phase)
	var angle := TAU * body_seed + phase
	var direction := Vector2.from_angle(angle)
	if is_sidebar:
		direction.x = absf(direction.x) + 0.85
		direction.y *= 0.82
	elif not is_button:
		# Give wide messages room to leave the transcript and cross the divider.
		direction.x = 0.68 if order % 3 == 1 else -1.0
		direction.y *= 0.80
	velocity = direction.normalized() * speed * lerpf(0.50, 1.03, body_seed) * motion_scale / pow(mass, 0.36)
	var spin := -1.0 if order % 2 == 1 else 1.0
	var degrees := lerpf(3.0, 10.0, body_seed)
	if is_sidebar:
		degrees = lerpf(8.0, 25.0, body_seed)
	elif is_button:
		spin = -1.0 if sin(angle) > 0.0 else 1.0
		degrees = lerpf(12.0, 35.0, body_seed)
	elif control is ToolBubble:
		degrees = lerpf(5.0, 15.0, body_seed)
	angular_velocity = spin * deg_to_rad(degrees)
	pass


## Smoothly turn at the near and far limits instead of bouncing off an invisible
## pane. A drifting card can move between the foreground and background.
func advance_depth(delta: float, strength: float, vanishing_point: Vector2) -> void:
	var push := maxf(0.0, 0.21 - depth) - maxf(0.0, depth - 0.79)
	var eddy := 0.016 * sin(tumble_time * 0.59 + TAU * body_seed) * strength
	depth_velocity = clampf(depth_velocity + (push * 1.24 + eddy) * delta, -0.16, 0.16)
	depth = clampf(depth + depth_velocity * delta, 0.0, 1.0)
	parallax = (center - vanishing_point) * depth_velocity * 0.40
	pass


## Rotate a plane around X and Y, then apply perspective. The shader inverts
## this mapping. Keep the centre of the projected bounds on the rigid body.
func projected_bounds(scale: float) -> Rect2:
	var sx := sin(tilt.x)
	var cx := cos(tilt.x)
	var sy := sin(tilt.y)
	var cy := cos(tilt.y)
	var half_size := rect.size * 0.5
	var perspective := scale / (FOCAL_LENGTH * rect.size.length())
	var low := Vector2.INF
	var high := -Vector2.INF
	for corner: Vector2 in CORNERS:
		var q := corner * half_size
		var p := Vector2(cy * q.x + sy * sx * q.y, cx * q.y)
		var z := -sy * q.x + cy * sx * q.y
		p *= scale / (1.0 - z * perspective)
		low = low.min(p)
		high = high.max(p)
	return Rect2(low, high - low)


## Only foreshorten a large card when its current orientation needs the room.
## A horizontal message no longer has to fit vertically at every instant.
func update_projection(area: Rect2) -> void:
	var phase := TAU * body_seed
	var pitch := 0.51 * sin(tumble_time * 0.55 + phase) + 0.14 * sin(tumble_time * 0.93 - phase)
	var yaw := 0.52 * sin(tumble_time * 0.43 + phase * 2.7) + 0.12 * cos(tumble_time * 0.74 + phase)
	tilt = Vector2(pitch, yaw) * lift
	var target := 0.58 / (1.0 - 0.53 * depth) if is_button or is_sidebar else 0.60 / (1.0 - 0.38 * depth)
	flight_scale = lerpf(1.0, target, lift)
	var bounds := projected_bounds(flight_scale)
	if area.has_area():
		var axis := Vector2.from_angle(rotation).abs()
		var span := axis * bounds.size.x + Vector2(axis.y, axis.x) * bounds.size.y
		var room := (area.size - Vector2.ONE * 8.0 * lift).max(Vector2.ONE)
		var fit := minf(room.x / span.x, room.y / span.y)
		if fit < 1.0:
			flight_scale *= fit
			bounds = projected_bounds(flight_scale)
	projection_offset = -bounds.get_center().rotated(rotation)
	update_shape(bounds.size)
	pass


## Limit tip velocity for long messages without limiting the angle of a turn.
func limit_motion(max_speed: float) -> void:
	velocity = velocity.limit_length(max_speed)
	var spin_cap := clampf(255.0 / maxf(1.0, rect.size.x), 0.28, 1.18)
	angular_velocity = clampf(angular_velocity, -spin_cap, spin_cap)
	pass


func begin_return(view_size: Vector2) -> float:
	return_center = center
	return_velocity = (velocity + parallax) * lift
	return_angle = wrapf(rotation, -PI, PI)
	return_spin = angular_velocity * lift
	return_lift = lift
	var lightness := 1.0 - smoothstep(0.54, 1.65, mass)
	var travel := smoothstep(0.24, 0.80, center.distance_to(rect.get_center()) / maxf(view_size.length(), 1.0))
	travel = maxf(travel, smoothstep(PI * 0.42, PI, absf(return_angle)))
	var delay := 0.10 * lightness + 0.07 * body_seed
	return_delay = delay * (1.0 - travel)
	return_end = lerpf(0.80 + delay + 0.03 * depth, 1.0, travel)
	return travel


## Ease into the live slot with zero speed and acceleration. The residual
## momentum term has unit slope at departure and dies away before touchdown.
func return_to_slot(progress: float, duration: float, area: Rect2, delta: float) -> void:
	var previous_center := center
	var previous_angle := rotation
	var u := clampf((progress - return_delay) / (return_end - return_delay), 0.0, 1.0)
	var t := minf(1.0, progress / return_end)
	var coast := duration * return_end * t * (1.0 - t) ** 3 * (1.0 + 3.0 * t)
	var home := rect.get_center()
	center = return_center.lerp(home, glide(minf(1.0, u / 0.96))) + return_velocity * coast
	rotation = return_angle * (1.0 - glide(minf(1.0, u / 0.89))) + return_spin * coast
	lift = return_lift * (1.0 - ease_in_out(maxf(0.0, (u - 0.36) / 0.64)))
	tumble_time += delta * lift
	impact = move_toward(impact, 0.0, delta * 2.6)
	update_projection(area)
	if area.has_area() and area.encloses(rect) and u < 1.0:
		var bounds := face_extent.min(area.size * 0.5)
		center = center.clamp(area.position + bounds, area.end - bounds)
	offset = center - home
	if u >= 1.0:
		velocity = Vector2.ZERO
		angular_velocity = 0.0
	elif delta > 0.00001:
		# A new session can interrupt the approach. Resume in the current
		# direction instead of jumping back to the pre-landing trajectory.
		velocity = (center - previous_center) / delta - parallax
		angular_velocity = wrapf(rotation - previous_angle, -PI, PI) / delta
	pass


## Flatten the peak speed of long trips and half-turns while keeping both
## ends of the quintic ease at rest.
static func glide(t: float) -> float:
	return ease_in_out(t + 0.40 * t * (1.0 - t) * (1.0 - 2.0 * t))


static func ease_in_out(t: float) -> float:
	return t * t * t * (10.0 + t * (6.0 * t - 15.0))
