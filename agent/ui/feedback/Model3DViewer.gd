## Orbit viewer for a runtime-loaded 3D model: drag to rotate, right / middle drag (or Shift + drag)
## to pan, wheel to zoom, double click to frame the model again. Until the user moves the camera, the
## viewer keeps the model framed as it resizes — the fit distance depends on the viewport aspect, and
## the view often gets its real size only after the model arrives (a preview window, an editor tab).
class_name Model3DViewer
extends SubViewportContainer

const ROTATE_SPEED: float = 0.01
const PAN_SPEED: float = 0.002
const ZOOM_STEP: float = 0.9
const MIN_DISTANCE: float = 0.01
const MAX_DISTANCE: float = 10000.0
## Stop just short of the poles so [method Camera3D.look_at] keeps a usable up vector.
const PITCH_LIMIT: float = 1.45
## Distance multiplier on top of the tight fit, so the model does not touch the viewport edges.
const FRAME_MARGIN: float = 1.1
const DEFAULT_YAW: float = 0.6
const DEFAULT_PITCH: float = 0.35
## Orbit distance before the first model is framed, and the fallback when there is nothing to fit.
const DEFAULT_DISTANCE: float = 4.0
## Fallback aspect when the viewport has no size yet (a tab restored before its first layout).
const DEFAULT_ASPECT: float = 16.0 / 9.0
## Smallest denominator that keeps [method compute_fit_distance] finite for a degenerate viewport.
const MIN_TAN: float = 0.1

const CAMERA_FOV: float = 45.0
## The near plane follows the orbit distance and the far plane always stays behind the model, so
## neither extreme zoom clips the scene.
const NEAR_RATIO: float = 0.01
const MIN_NEAR: float = 0.001

## Neutral studio rig. The model is content, so its lighting stays out of the light / dark theme —
## only the empty background ([member Colors.app_background]) follows the theme.
const SKY_TOP_COLOR := Color(0.62, 0.66, 0.72)
const SKY_HORIZON_COLOR := Color(0.76, 0.78, 0.82)
const SKY_GROUND_HORIZON_COLOR := Color(0.56, 0.58, 0.62)
const SKY_GROUND_BOTTOM_COLOR := Color(0.22, 0.23, 0.26)
## Sky radiance feeds both the ambient term and the reflections PBR metals need.
const AMBIENT_ENERGY: float = 0.8
const KEY_LIGHT_ENERGY: float = 1.1
const KEY_LIGHT_ROTATION := Vector3(-50.0, -35.0, 0.0)
const FILL_LIGHT_ENERGY: float = 0.45
const FILL_LIGHT_ROTATION := Vector3(-20.0, 140.0, 0.0)

var viewport: SubViewport
var world_environment: WorldEnvironment
var environment: Environment
var camera: Camera3D
var model_holder: Node3D
var model: Node3D
var target: Vector3 = Vector3.ZERO
var yaw: float = DEFAULT_YAW
var pitch: float = DEFAULT_PITCH
var distance: float = DEFAULT_DISTANCE
## Bounding radius of the shown model, used to keep the far clip plane behind it at any zoom.
var model_radius: float = 0.0
var rotating: bool = false
var panning: bool = false
## Set once the user rotates, pans, or zooms: their framing wins over the automatic re-fit on resize,
## and a double click or a new model hands the framing back.
var user_adjusted: bool = false
## Set when a model arrived while the view was off screen; the frame waits for the tree so the
## model's world transform is final.
var pending_frame: bool = false


func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	stretch = true
	focus_mode = Control.FOCUS_ALL
	build_world()
	apply_theme()
	pass


func _ready() -> void:
	# The camera can only look at the target once it is inside the tree, and the editor re-adds a
	# view every time its tab comes back, so both the update and the connect have to be repeatable.
	update_camera()
	if pending_frame:
		pending_frame = false
		frame_model()
	if not AgentEvents.events.theme_changed.is_connected(apply_theme):
		AgentEvents.events.theme_changed.connect(apply_theme)
	pass


func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button != null:
		on_mouse_button(button)
		return
	var motion := event as InputEventMouseMotion
	if motion != null and (rotating or panning):
		on_mouse_motion(motion)
	pass


func build_world() -> void:
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	viewport.size_changed.connect(on_viewport_resized)

	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	# The sky is hidden behind the theme background color but still feeds ambient light and the
	# reflections metallic PBR materials need; without it those materials render black.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = SKY_TOP_COLOR
	sky_material.sky_horizon_color = SKY_HORIZON_COLOR
	sky_material.ground_horizon_color = SKY_GROUND_HORIZON_COLOR
	sky_material.ground_bottom_color = SKY_GROUND_BOTTOM_COLOR
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = AMBIENT_ENERGY
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	world_environment = WorldEnvironment.new()
	world_environment.environment = environment
	viewport.add_child(world_environment)

	add_lights()
	model_holder = Node3D.new()
	viewport.add_child(model_holder)
	camera = Camera3D.new()
	camera.fov = CAMERA_FOV
	viewport.add_child(camera)
	camera.current = true
	pass


func add_lights() -> void:
	var key := DirectionalLight3D.new()
	key.light_energy = KEY_LIGHT_ENERGY
	key.rotation_degrees = KEY_LIGHT_ROTATION
	viewport.add_child(key)
	# No shadow: the scene has no receiver, so a shadow map would only cost frames.
	var fill := DirectionalLight3D.new()
	fill.light_energy = FILL_LIGHT_ENERGY
	fill.rotation_degrees = FILL_LIGHT_ROTATION
	viewport.add_child(fill)
	pass


func apply_theme() -> void:
	if environment == null:
		return
	environment.background_color = Colors.app_background
	pass


## Shows [param scene] and frames it. Any previously shown model is dropped.
func show_model(scene: Node3D) -> void:
	clear_model()
	if scene == null or model_holder == null:
		return
	model = scene
	model_holder.add_child(model)
	request_frame()
	pass


## Frames the model now, or on the next tree entry when the view is currently off screen.
func request_frame() -> void:
	if is_inside_tree():
		frame_model()
		return
	pending_frame = true
	pass


func clear_model() -> void:
	if model == null:
		return
	if model.get_parent() != null:
		model.get_parent().remove_child(model)
	model.queue_free()
	model = null
	pass


func has_model() -> bool:
	return model != null


## Keeps an untouched model framed while the view changes size. A framing the user chose is kept, since
## resizing a window must not undo their zoom or orbit.
func on_viewport_resized() -> void:
	if model == null or user_adjusted:
		return
	frame_model()
	pass


## Centers the model and backs the camera off far enough to fit its bounding box.
func frame_model() -> void:
	var bounds := model_bounds()
	target = bounds.get_center() if not bounds.size.is_zero_approx() else Vector3.ZERO
	model_radius = bounds.size.length() * 0.5
	yaw = DEFAULT_YAW
	pitch = DEFAULT_PITCH
	distance = clampf(compute_fit_distance(bounds) * FRAME_MARGIN, MIN_DISTANCE, MAX_DISTANCE)
	user_adjusted = false
	update_camera()
	pass


## Closest distance at which all eight corners of [param bounds] stay inside the view for the current
## yaw / pitch. Fitting the box instead of its bounding sphere keeps a long, flat model from floating
## in the middle of an oversized empty frame.
func compute_fit_distance(bounds: AABB) -> float:
	var tan_vertical := tan(deg_to_rad(camera.fov * 0.5))
	if bounds.size.is_zero_approx() or tan_vertical <= 0.0:
		return DEFAULT_DISTANCE
	var axes := view_axes()
	var right := axes[0]
	var up := axes[1]
	var back := axes[2]
	var aspect := DEFAULT_ASPECT
	if viewport.size.y > 0.0:
		aspect = viewport.size.x / viewport.size.y
	var tan_horizontal := maxf(tan_vertical * aspect, MIN_TAN)
	var required := 0.0
	for index in 8:
		var corner := bounds.position + bounds.size * Vector3(index & 1, (index >> 1) & 1, (index >> 2) & 1)
		var offset := corner - bounds.get_center()
		var depth := offset.dot(back)
		required = maxf(required, depth + absf(offset.dot(right)) / tan_horizontal)
		required = maxf(required, depth + absf(offset.dot(up)) / tan_vertical)
	return required


## Camera right / up / back axes for the current yaw and pitch; back points from the target to the camera.
func view_axes() -> Array[Vector3]:
	var back := Vector3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
	var right := (-back).cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.0 else Vector3.RIGHT
	var up := right.cross(-back).normalized()
	var axes: Array[Vector3] = [right, up, back]
	return axes


## World-space bounds of every visible mesh below the model; empty when it holds no mesh.
func model_bounds() -> AABB:
	if model == null:
		return AABB()
	var bounds := AABB()
	var found := false
	for node in model.find_children("*", "GeometryInstance3D", true, false):
		var geometry := node as GeometryInstance3D
		if geometry == null or not geometry.visible:
			continue
		var box := geometry.global_transform * geometry.get_aabb()
		if not found:
			bounds = box
			found = true
			continue
		bounds = bounds.merge(box)
	return bounds if found else AABB()


func update_camera() -> void:
	if camera == null:
		return
	camera.position = target + view_axes()[2] * distance
	# Clip planes follow the orbit: the defaults (0.05 / 4000) drop a model zoomed far out, and a
	# fixed wide range would spend depth precision on empty space.
	camera.near = maxf(distance * NEAR_RATIO, MIN_NEAR)
	camera.far = maxf(distance + model_radius * 2.0, distance * 2.0)
	if camera.is_inside_tree():
		camera.look_at(target, Vector3.UP)
	pass


func zoom_by(factor: float) -> void:
	distance = clampf(distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	user_adjusted = true
	update_camera()
	pass


func reset_view() -> void:
	frame_model()
	pass


func on_mouse_button(button: InputEventMouseButton) -> void:
	if not button.pressed:
		rotating = false
		panning = false
		return
	match button.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			zoom_by(ZOOM_STEP)
			accept_event()
		MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.0 / ZOOM_STEP)
			accept_event()
		MOUSE_BUTTON_LEFT:
			if button.double_click:
				reset_view()
				accept_event()
				return
			rotating = true
			accept_event()
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			panning = true
			accept_event()
		_:
			pass
	pass


func on_mouse_motion(motion: InputEventMouseMotion) -> void:
	if rotating:
		if motion.shift_pressed:
			pan_camera(motion.relative)
		else:
			yaw -= motion.relative.x * ROTATE_SPEED
			pitch = clampf(pitch + motion.relative.y * ROTATE_SPEED, -PITCH_LIMIT, PITCH_LIMIT)
			update_camera()
		user_adjusted = true
	elif panning:
		pan_camera(motion.relative)
		user_adjusted = true
	accept_event()
	pass


func pan_camera(relative: Vector2) -> void:
	var step := distance * PAN_SPEED
	target -= camera.global_transform.basis.x * relative.x * step
	target += camera.global_transform.basis.y * relative.y * step
	update_camera()
	pass
