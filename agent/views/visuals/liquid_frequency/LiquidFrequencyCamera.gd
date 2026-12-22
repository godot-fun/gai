class_name LiquidFrequencyCamera
extends RefCounted

## Cinematic orbit camera, ported from the reference's `CameraRig.tsx`: a slow auto-orbit, drag to
## rotate with inertia, wheel to zoom, beat shake, climax dolly. The distance is fitted to the
## aspect ratio, so a portrait window still keeps the whole sculpture in shot.
##
## Dragging is the only thing the overlay listens for besides the wheel, and only inside its own
## rect, so the chat underneath keeps working while the pointer spins the camera. Moving the pointer
## also feeds the magnetic field that pulls a bump out of the liquid.

const FOV := 30.0
const NEAR := 0.1
const FAR := 100.0
## Frame the compact mercury body closer than the wide orbital system.
const FIT_RADIUS := 2.23
## Accommodate the elongated tips at the apex without pulsing the zoom.
const MERCURY_FIT_RADIUS := 1.95
## One screen pixel of drag, in radians. One window width is roughly a half turn.
const DRAG_RADIANS_X := 0.0009
const DRAG_RADIANS_Y := 0.0007
const ZOOM_MIN := 0.55
const ZOOM_MAX := 2.2
const ELEVATION_MIN := -0.7
const ELEVATION_MAX := 1.05
const PROXY_RADIUS := 1.1
const IDLE_SECONDS := 2.5

var azimuth: float = 0.7
var elevation: float = 0.14
var azimuth_velocity: float = 0.0
var elevation_velocity: float = 0.0
var zoom: float = 1.0
var zoom_target: float = 1.0
var dragging: bool = false
var drag_x: float = 0.0
var drag_y: float = 0.0
var down_x: float = 0.0
var down_y: float = 0.0
var last_input_at: float = -10.0
var pull: float = 0.0
var look_y: float = 0.0
var distance: float = 8.5


func configure(camera: Camera3D) -> void:
	camera.fov = FOV
	camera.near = NEAR
	camera.far = FAR
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.6, 8.5))
	pass


func drag_start(local_position: Vector2) -> void:
	dragging = true
	drag_x = local_position.x
	drag_y = local_position.y
	down_x = local_position.x
	down_y = local_position.y
	pass


func drag_move(local_position: Vector2) -> void:
	var dx := local_position.x - drag_x
	var dy := local_position.y - drag_y
	drag_x = local_position.x
	drag_y = local_position.y
	azimuth_velocity -= dx * DRAG_RADIANS_X
	elevation_velocity += dy * DRAG_RADIANS_Y
	pass


func drag_end() -> void:
	dragging = false
	pass


## True when the pointer travelled less than a few pixels, i.e. a click rather than a spin.
func is_tap(local_position: Vector2) -> bool:
	return Vector2(local_position.x - down_x, local_position.y - down_y).length() < 12.0


func zoom_by(amount: float) -> void:
	zoom_target = clampf(zoom_target * exp(amount), ZOOM_MIN, ZOOM_MAX)
	pass


func update(camera: Camera3D, engine: LiquidFrequencyEngine, delta: float, view_size: Vector2, cinematic: bool, entered: bool) -> void:
	var dt := clampf(delta, 0.0, 1.0 / 20.0)
	var c := engine.climax
	var t := engine.time

	# Integrate the decaying drag impulse over the frame, calibrated at 60 Hz.
	var inertia := exp(-dt * 5.0)
	var travel := (1.0 - inertia) / (1.0 - exp(-5.0 / 60.0))
	azimuth += dt * (0.12 + engine.energy * 0.08 if cinematic else 0.045 + engine.energy * 0.04) + azimuth_velocity * travel
	elevation += elevation_velocity * travel
	azimuth_velocity *= inertia
	elevation_velocity *= inertia
	var idle := t - last_input_at > IDLE_SECONDS
	var elevation_base := 0.12 + 0.14 * sin(t * 0.13) if cinematic else 0.13
	if idle and not dragging:
		elevation += (elevation_base - elevation) * approach(0.6, dt)
	elevation = clampf(elevation, ELEVATION_MIN, ELEVATION_MAX)
	if cinematic and idle:
		zoom_target += (1.0 - zoom_target) * approach(0.4, dt)
	zoom += (zoom_target - zoom) * approach(4.0, dt)

	var aspect := view_size.x / maxf(1.0, view_size.y)
	var tan_h := tan(deg_to_rad(camera.fov) * 0.5)
	var radius := lerpf(FIT_RADIUS, MERCURY_FIT_RADIUS, engine.mode_w[LiquidFrequencyEngine.MODE_MERCURY_OCEAN])
	radius += 0.26 * engine.mode_w[LiquidFrequencyEngine.MODE_SINGULARITY]
	var fit_distance := radius * zoom / (tan_h * minf(aspect, 1.0))
	pull += (c.explode * (1.0 - c.gather * 0.7) - pull) * approach(1.2, dt)
	fit_distance *= 1.0 - 0.12 * c.charge + 0.12 * c.flash + 0.32 * pull
	if cinematic:
		fit_distance *= 1.0 + 0.05 * sin(t * 0.21)
	var portrait := view_size.y > view_size.x
	if not entered and portrait:
		fit_distance *= 0.82
	var look_target := 0.0
	if not entered and portrait:
		look_target = -0.32 * fit_distance * tan_h
	look_y += (look_target - look_y) * approach(2.2, dt)
	distance = fit_distance

	var ce := cos(elevation)
	var position := Vector3(sin(azimuth) * ce, sin(elevation), cos(azimuth) * ce) * fit_distance
	var shake := engine.shake * 0.022
	if shake > 0.0005:
		position += Vector3(sin(t * 47.3), sin(t * 53.1 + 1.3), sin(t * 41.7 + 2.1)) * shake
	position.y += look_y

	var target := Vector3(0.0, look_y, 0.0)
	var forward := (target - position).normalized()
	camera.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), position)
	update_pointer_ray(camera, engine, aspect, dt)
	# The rim light must sit behind the subject, so it points the way the camera looks (-Z).
	engine.env_rim_dir = -camera.transform.basis.z
	pass


## Cursor ray, for the magnetic disturbance: hit a proxy sphere around the sculpture, and if the ray
## misses, use the closest point on the ray to the centre.
func update_pointer_ray(camera: Camera3D, engine: LiquidFrequencyEngine, aspect: float, delta: float = 0.0) -> void:
	var basis := camera.transform.basis
	var tan_h := tan(deg_to_rad(camera.fov) * 0.5)
	var mouse := engine.mouse
	var direction := (-basis.z + basis.x * mouse.x * tan_h * aspect + basis.y * mouse.y * tan_h).normalized()
	var origin := camera.transform.origin
	mouse.ray_o = origin
	mouse.ray_d = direction
	var b := origin.dot(direction)
	var cc := origin.length_squared() - PROXY_RADIUS * PROXY_RADIUS
	var h := b * b - cc
	var tt := -b - sqrt(h) if h > 0.0 else -b
	var hit := origin + direction * tt
	# A deliberate tap lands immediately. Continuous motion pulls the liquid
	# towards the cursor while the wake follows on a slower time scale.
	if delta <= 0.0 or mouse.strength < 0.005 or mouse.world.is_zero_approx():
		mouse.world = hit
		mouse.wake = hit
	else:
		mouse.world = mouse.world.lerp(hit, approach(25.0, delta))
		mouse.wake = mouse.wake.lerp(mouse.world, approach(6.0, delta))
	pass


static func approach(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
