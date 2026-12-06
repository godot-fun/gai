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
## Radius the framing fits; the reference's 2.55.
const FIT_RADIUS := 2.55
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
	pass


func zoom_by(amount: float) -> void:
	zoom_target = clampf(zoom_target * exp(amount), ZOOM_MIN, ZOOM_MAX)
	pass


func update(camera: Camera3D, engine: LiquidFrequencyEngine, delta: float, view_size: Vector2,
		cinematic: bool, entered: bool) -> void:
	var dt := clampf(delta, 0.0, 1.0 / 20.0)
	var c := engine.climax
	var t := engine.time

	azimuth += dt * (0.12 + engine.energy * 0.08 if cinematic else 0.045 + engine.energy * 0.04) + azimuth_velocity
	elevation += elevation_velocity
	var inertia := exp(-dt * 5.0)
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
	var fit_distance := maxf(FIT_RADIUS / tan_h, FIT_RADIUS / (tan_h * aspect)) * zoom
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
	update_pointer_ray(camera, engine, aspect)
	# The rim light must sit behind the subject, so it points the way the camera looks (-Z).
	engine.env_rim_dir = -camera.transform.basis.z
	engine.camera_position = camera.transform.origin
	pass


## Cursor ray, for the magnetic disturbance: hit a proxy sphere around the sculpture, and if the ray
## misses, use the closest point on the ray to the centre.
func update_pointer_ray(camera: Camera3D, engine: LiquidFrequencyEngine, aspect: float) -> void:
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
	mouse.world = origin + direction * tt
	pass


static func approach(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)
	pass
