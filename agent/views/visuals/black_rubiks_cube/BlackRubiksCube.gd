class_name BlackRubiksCube
extends VisualEffect

## Godot translation of statico/cool-web-fx's Three.js "Black Rubik's Cube".
## A mechanical puzzle with polished obsidian faceplates and six machined hubs.

const ObsidianPlate := preload("res://agent/views/visuals/black_rubiks_cube/ObsidianPlate.gd")
const Epicyclic := preload("res://agent/views/visuals/black_rubiks_cube/Epicyclic.gd")
const Gearbox := preload("res://agent/views/visuals/black_rubiks_cube/Gearbox.gd")
const LiveOptics := preload("res://agent/views/visuals/black_rubiks_cube/LiveOptics.gd")
const FaceLocks := preload("res://agent/views/visuals/black_rubiks_cube/FaceLocks.gd")
const Inertia := preload("res://agent/views/visuals/black_rubiks_cube/Inertia.gd")
const CARRIAGE_RATE := 0.885
const DEPLOY_RATE := 0.689
const RETURN_START := Gearbox.DURATION - Gearbox.ENGAGED
const DOCK_TURN := 1
const STAY_TURN := 7
const REVEAL_SEQUENCE := 18
const BRAKE_TIME := 0.28
const PARK_TIME := 0.64
const LOCK_RATE := 0.82
const ASSEMBLY_DURATION := Gearbox.DURATION
const CUBIE_SIZE := Gearbox.Parts.CUBIE_SIZE
const CUBIE_GAP := 1.0
const CORNER_RADIUS := 0.065
const CORNER_SEGMENTS := 3
const BASE_ROTATION := Vector3(0.47, 0.69, -0.045)
const POINTER_YAW_RANGE := 0.46
const POINTER_PITCH_RANGE := 0.23
const POINTER_DAMPING := 4.5
const DRIFT_RATE := Vector3(0.62, 0.43, 0.51)
const DRIFT_ANGLE := Vector3(0.055, 0.13, 0.045)
const PULSE_RATE := 1.45
const TURN_DURATION := 1.25
const TURN_PAUSE := 0.45
const LOCK_HOLD := (TURN_PAUSE - FaceLocks.SEAT_TIME - FaceLocks.RELEASE_TIME) / LOCK_RATE
const SPIN_START := 0.19
const SPIN_STOP := 0.746
const INDEXED := 0.81
const SPIN_RAMP := 0.36
const THRUST_FACE := 0.48
const TURN_SEQUENCE := 12
const LOCK_TURN := 5
const CAMERA_POSITION := Vector3(0.0, 0.0, 12.4)

## VisualControl creates a fresh effect for each run. Share immutable maps
## and stock meshes, keeping lighting, pivots and animated materials local.
static var finish_textures: Dictionary[int, ImageTexture] = {}
static var cubie_mesh: ArrayMesh
static var plate_mesh: ArrayMesh
static var flow_texture: ImageTexture
static var bezel_mesh: ArrayMesh
static var iris_mesh: ArrayMesh
static var reduction_mesh: ArrayMesh
static var bearing_set: MultiMesh
static var retainer_set: MultiMesh

var container: SubViewportContainer
var viewport: SubViewport
var camera: Camera3D
var optics := LiveOptics.new()
var plate_materials: Dictionary[Vector2i, ShaderMaterial] = {}
var pulse_elapsed := 1.0
var clutch_angle := 0.0
var studio_lights: Array[DirectionalLight3D] = []
var iris_material := ShaderMaterial.new()
var dial_material := ShaderMaterial.new()
var reduction := ShaderMaterial.new()
var machined: ShaderMaterial
var ball_metal: ShaderMaterial
var contact := ShaderMaterial.new()
var shadows: MeshInstance3D
var aperture := 0.0
var clearance := 0.0
var environment: Environment
var cube: Node3D
var gearbox: Gearbox
var locks: FaceLocks
var center_piece: MeshInstance3D
var assembly_time := ASSEMBLY_DURATION
var rotors: Array[MeshInstance3D] = []
var cages: Array[MultiMeshInstance3D] = []
var counter_pivot: Node3D
var counter_cubies: Array[MeshInstance3D] = []
var finishing := false
var fade_after_lock := false
var locked_seconds := 0.0
var park_time := -1.0
var park_rate := 1.0
var park_start := 0.0
var park_angle := 0.0
var park_pose := Vector3.ZERO
var park_speed := 0.0
var park_feed := 0.0
var brake_span := BRAKE_TIME
var park_dwell := FaceLocks.RELEASE_TIME
var turn_pivot: Node3D
var finishes: Array[StandardMaterial3D] = []
var cubies: Array[MeshInstance3D] = []
var cubie_coordinates: Dictionary[int, Vector3i] = {}
var turning_cubies: Array[MeshInstance3D] = []
var turn_axis := Vector3i.UP
var turn_layer: int = 0
var turn_direction: int = 1
var turn_elapsed: float = 0.0
var turn_index: int = 0
var turn_active: bool = false
var turn_cooldown: float = 0.7
var pointer_yaw: float = BASE_ROTATION.y
var pointer_pitch: float = BASE_ROTATION.x
var drift_time: float = 0.0


func _ready() -> void:
	super._ready()
	build_effect()
	visibility_changed.connect(on_visibility_changed)
	on_visibility_changed()
	pass


func on_visibility_changed() -> void:
	var active := is_visible_in_tree()
	if not active:
		optics.previous_gate = Vector3.ZERO
	gearbox.reflect_train(cube.transform, camera.position, active)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if active and environment.sky.sky_material == null and not RenderingServer.frame_pre_draw.is_connected(prepare_reflections):
		RenderingServer.frame_pre_draw.connect(prepare_reflections, CONNECT_ONE_SHOT)
	pass


## Compatibility allocates reflection textures as soon as a sky material
## is assigned. An overlay can open and close before its first draw.
func prepare_reflections() -> void:
	if is_visible_in_tree() and environment.sky.sky_material == null:
		var sky_material := ShaderMaterial.new()
		sky_material.shader = preload("res://agent/views/visuals/black_rubiks_cube/Studio.gdshader")
		environment.sky.sky_material = sky_material
	pass


func _process(delta: float) -> void:
	if is_visible_in_tree() and cube != null:
		var view := size.max(Vector2.ONE)
		var look := ((get_local_mouse_position() - view * 0.5) / view).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
		advance(minf(delta, 0.1), look)
		if fade_after_lock and park_time < 0.0 and is_zero_approx(locks.stroke):
			if locked_seconds >= LOCK_HOLD:
				fade_after_lock = false
				super.set_visual_visible(false, true)
			locked_seconds += minf(delta, 0.1)
	pass


## Wait for the physical stop, including the shear pins, before fading.
## The parent still owns the tween, so a queued session can cancel it.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	if not fade_after_lock or should_show:
		locked_seconds = 0.0
	fade_after_lock = not should_show and animated and finishing and is_visible_in_tree()
	if fade_after_lock and park_time == 0.0:
		# For a visible exit give the rails their full braking distance.
		# Retain this rate if another session takes over mid-stroke.
		park_rate = 0.84 if turn_active else 0.64
	elif not fade_after_lock:
		super.set_visual_visible(should_show, animated)
	pass


## All parts use one clock, including when the frame rate drops or the overlay fades.
func advance(step: float, look: Vector2) -> void:
	update_pointer_rotation(step, look)
	# Integrate clutch torque over the frame, including the end of a pulse.
	var impulse := 0.0
	if pulse_elapsed < 1.0:
		var end := minf(1.0, pulse_elapsed + step * PULSE_RATE)
		impulse = (cos(PI * pulse_elapsed) - cos(PI * end)) / (PI * PULSE_RATE)
		clutch_angle += 2.2 * impulse
		pulse_elapsed = end
		dial_material.set_shader_parameter("pulse", pulse_elapsed)
	advance_drive(step if finishing or park_time >= 0.0 else step + 0.54 * impulse)
	update_optics()
	optics.frame(self, step)
	update_surfaces()
	pass


## Aim one narrow reflector at the front hub when the key seats. The
## lighting mark travels over the actual reflection plane in world space.
func seating_card() -> Vector4:
	var t := locks.seating
	if is_zero_approx(t) or is_equal_approx(t, 1.0):
		return Vector4.ZERO
	var front := cube.basis.z
	var target := cube.transform * Vector3(lerpf(-0.91, 0.91, t), 0.0, 1.492)
	var ray := (target - camera.position).normalized().bounce(front)
	var center := target + 5.66 * ray
	var gain := smoothstep(0.0, 0.35, minf(t, 1.0 - t))
	return Vector4(center.x, center.y, center.z, gain)


func update_surfaces() -> void:
	locks.follow(self)
	gearbox.reflect_train(cube.transform, camera.position, is_visible_in_tree())
	# One stroke of the gearbox advances the carrier by one of its five
	# identical bays. Resetting the stroke therefore preserves every tooth.
	var shaft_angle := clutch_angle + drift_time * 0.45 + (turn_index - int(turn_active)) * PI * 0.5 - gearbox.angle * 0.25
	if turn_active:
		shaft_angle += absf(turn_pivot.rotation.dot(Vector3(turn_axis)))
	# One travelling light bank is reflected in the cover, the nickel
	# retainer and the gear teeth. Let a clutch stroke kick the flag.
	var shift := Vector2(sin(drift_time * 0.59) * 0.184, sin(drift_time * 0.81) * 0.138)
	shift += Vector2(0.057, -0.062) * sin(PI * pulse_elapsed)
	shift += Vector2(0.175, 0.083) * gearbox.spread * sin(0.5 * PI * (assembly_time - 2.0))
	if inspecting_lock():
		shift.x += 0.185 * sin(TAU * turn_cooldown / TURN_PAUSE)
	var card := seating_card()
	for surface: ShaderMaterial in [machined, ball_metal, dial_material, iris_material, reduction]:
		surface.set_shader_parameter("light_shift", shift)
		surface.set_shader_parameter("seating_card", card)
	for cage: MultiMeshInstance3D in cages:
		(cage.material_override as ShaderMaterial).set_shader_parameter("light_shift", shift)
	var lock_pose := Vector4(locks.withdrawal.x, locks.withdrawal.y, locks.release_key, locks.key_turn)
	for surface: ShaderMaterial in plate_materials.values():
		surface.set_shader_parameter("light_shift", shift)
		surface.set_shader_parameter("seating_card", card)
		surface.set_shader_parameter("ratchet", shaft_angle * 10.0 / TAU)
		surface.set_shader_parameter("lock_pose", lock_pose)
	var angles := Epicyclic.angles(shaft_angle)
	dial_material.set_shader_parameter("shaft_angle", shaft_angle)
	dial_material.set_shader_parameter("carrier", angles.y)
	reduction.set_shader_parameter("angles", angles)
	update_iris()
	pass


## Give the individual lock a separate dwell from the whole-case return.
func inspecting_lock() -> bool:
	return not turn_active and turn_index % TURN_SEQUENCE == LOCK_TURN and assembly_time >= ASSEMBLY_DURATION


func carriage_rate() -> float:
	if assembly_time < Gearbox.ENGAGED:
		return DEPLOY_RATE
	if assembly_time >= RETURN_START:
		match turn_index % REVEAL_SEQUENCE:
			DOCK_TURN: return 0.725
			STAY_TURN: return 0.571
	return CARRIAGE_RATE


func layer_rate() -> float:
	if turn_active and LiveOptics.detail_turn(turn_index):
		return 0.413
	if inspecting_lock():
		return 0.114
	if not turn_active and turn_index % REVEAL_SEQUENCE == DOCK_TURN:
		return 0.34
	if not turn_active and turn_index % TURN_SEQUENCE == LiveOptics.BEARING_TURN:
		return 0.525
	return 1.08 if turn_index % 3 == 0 else 0.88


## Spend even a partial frame at the next mechanism's speed. A frame may
## straddle a pause, a layer turn and the start of a carriage stroke.
func advance_drive(seconds: float) -> void:
	if park_time >= 0.0:
		var left := (PARK_TIME - park_time) / park_rate
		park_time = PARK_TIME if seconds >= left else park_time + seconds * park_rate
		park_mechanism()
		if seconds < left:
			return
		park_time = -1.0
		seconds -= left
	if finishing:
		# Stop with the bolt seated, even if interrupted during withdrawal.
		turn_cooldown = move_toward(turn_cooldown, park_dwell, LOCK_RATE * seconds)
		return
	while true:
		if assembly_time < ASSEMBLY_DURATION:
			# The crank completes both revolutions at production speed. The
			# governor then meters the return, including a partial last frame.
			var limit := RETURN_START if assembly_time < RETURN_START else ASSEMBLY_DURATION
			var rate := carriage_rate()
			if assembly_time < Gearbox.ENGAGED:
				limit = Gearbox.ENGAGED
			var left := (limit - assembly_time) / rate
			if seconds < left:
				set_assembly(assembly_time + seconds * rate)
				return
			set_assembly(limit)
			seconds -= left
		else:
			var speed := layer_rate()
			var remaining := TURN_DURATION - turn_elapsed if turn_active else maxf(0.0, turn_cooldown)
			if seconds * speed < remaining:
				step_layer_turn(seconds * speed)
				return
			step_layer_turn(remaining)
			seconds = maxf(0.0, seconds - remaining / speed)
	pass


func update_iris() -> void:
	var radius := ObsidianPlate.MIN_APERTURE + 0.027 * smoothstep(0.0, 0.25, clearance)
	radius += 0.04 * gearbox.speed_ratio + 0.013 * sin(PI * pulse_elapsed)
	radius = clampf(radius, ObsidianPlate.MIN_APERTURE, ObsidianPlate.MAX_APERTURE)
	if radius != aperture:
		aperture = radius
		iris_material.set_shader_parameter("corner", ObsidianPlate.iris_corner(radius))
	pass


## Normalised time keeps the reaction in phase with both the detailed
## slow turn and the faster ordinary move. Both end exactly at rest.
static func mount_roll(t: float) -> float:
	var load := Inertia.drive(t, SPIN_START, SPIN_STOP, SPIN_RAMP * (SPIN_STOP - SPIN_START))
	var catch := Inertia.impact((t - SPIN_STOP) / (1.0 - SPIN_STOP))
	var pawl := Inertia.impact((t - 0.857) / 0.143)
	return 0.054 * load * (1.0 - smoothstep(0.851, 0.990, t)) + 0.008 * catch - 0.004 * pawl


## The mount gives a little under an unbalanced turn, then returns to the
## pointer pose. Balanced counter-rotation produces no reaction at the mount.
func update_optics() -> void:
	optics.align_mount(self)
	cube.position = Vector3.UP * (0.055 * sin(drift_time * 1.15))
	if inspecting_lock():
		set_contact(0.84 * optics.close_weight)
	if turn_active and counter_cubies.is_empty():
		var t := turn_elapsed / TURN_DURATION
		var axis := Vector3(turn_axis)
		if turn_axis == Vector3i.UP:
			var lift := smoothstep(0.0, 0.48, minf(t, 1.0 - t))
			cube.rotation.x = lerpf(cube.rotation.x, 0.20, lift * 0.55)
		cube.rotate_object_local(axis, -turn_direction * mount_roll(t))
		# The carriage and its captive race account for part of the mass.
		# Equal and opposite strokes cancel this displacement as well.
		var kick := Inertia.impact((t - 0.93) / 0.07)
		cube.position -= (cube.basis * axis) * turn_layer * (0.214 * clearance - 0.009 * kick)
	elif gearbox.visible:
		var rearward := 0.124 * gearbox.extension + 0.042 * (gearbox.spindle.position.z - 1.0)
		cube.position -= cube.basis.z * rearward
	if clearance > 0.0:
		update_bearing_light()
	camera.position.z = LiveOptics.distance_for(self)
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	optics.release_camera()
	if not finishing:
		park_dwell = FaceLocks.park_dwell(self)
	if not turn_active and assembly_time >= ASSEMBLY_DURATION:
		park_pose = cube.rotation
	finishing = true
	if pulse_elapsed >= 1.0:
		pulse_elapsed = 0.0
	if park_time < 0.0 and (turn_active or assembly_time < ASSEMBLY_DURATION):
		park_time = 0.0
		park_rate = 1.0
		park_start = turn_elapsed if turn_active else assembly_time
		park_angle = gearbox.angle
		park_speed = gearbox.speed_ratio
		park_feed = (layer_rate() if turn_active else carriage_rate()) * (1.0 + 0.54 * sin(PI * pulse_elapsed))
		var distance := absf(park_angle - roundf(park_angle / TAU) * TAU)
		brake_span = lerpf(0.137, BRAKE_TIME, smoothstep(0.0, PI, distance))
		park_pose = cube.rotation
	pass


## A stopped drive catches the nearest full revolution before the jaws
## release. Once the gears separate the crank can index independently.
## A queued session may take over during this stroke without resetting it.
func park_mechanism() -> void:
	if turn_active:
		var u := park_time / PARK_TIME
		var entering := minf(2.6, park_feed * PARK_TIME / maxf(0.0001, park_rate * (TURN_DURATION - park_start)))
		var stroke := smoothstep(0.0, 1.0, u) + entering * u * (1.0 - u) * (1.0 - u)
		step_layer_turn(maxf(0.0, lerpf(park_start, TURN_DURATION, stroke) - turn_elapsed))
		return
	if assembly_time >= ASSEMBLY_DURATION:
		return
	var reach := minf(park_start, ASSEMBLY_DURATION - park_start)
	var stop := roundf(park_angle / TAU) * TAU
	var u := minf(1.0, park_time / brake_span)
	var speed := park_speed * park_feed * TAU * 2.0 / (park_rate * Gearbox.RUN_TIME * (1.0 - Gearbox.RAMP))
	var angle := lerpf(park_angle, stop, smoothstep(0.0, 1.0, u)) + brake_span * speed * u * (1.0 - u) * (1.0 - u)
	var release := brake_span if reach >= Gearbox.ENGAGED else 0.0
	var slide := lerpf(reach, Gearbox.ENGAGED, smoothstep(0.0, 1.0, u))
	if park_time >= release:
		var feed := 0.0 if release > 0.0 else park_feed / park_rate * signf(0.5 * ASSEMBLY_DURATION - park_start)
		slide = Inertia.retract(park_time - release, PARK_TIME - release, minf(reach, Gearbox.ENGAGED), feed, Gearbox.ENGAGED)
	set_assembly(slide if park_start < ASSEMBLY_DURATION * 0.5 else ASSEMBLY_DURATION - slide, angle)
	if not gearbox.visible and park_angle != 0.0:
		clutch_angle -= stop * 0.25
		park_angle = 0.0
	if slide <= 0.0:
		assembly_time = ASSEMBLY_DURATION
	pass


func fade_out_seconds() -> float:
	return 0.39


## On a quick restart the same mechanical stroke continues without a jump.
func on_agent_start(_session_id: int) -> void:
	finishing = false
	fade_after_lock = false
	if not visible and not turn_active:
		turn_cooldown = 0.56
	pass


func set_assembly(seconds: float, braking_angle: float = -1.0) -> void:
	assembly_time = clampf(seconds, 0.0, ASSEMBLY_DURATION)
	gearbox.sample(assembly_time, cubies, cubie_coordinates, braking_angle)
	var spread := gearbox.spread
	var view := smoothstep(0.0, 1.45, minf(assembly_time, ASSEMBLY_DURATION - assembly_time))
	var pan := smoothstep(1.0, 7.0, assembly_time)
	var reveal := Vector3(0.305 - 0.46 * pan, 0.48 - 0.84 * pan, -0.12 + 0.24 * pan)
	var bank := -1.0 if floori(turn_index / 6.0) % 2 == 0 else 1.0
	reveal.y -= bank * 0.26 * smoothstep(1.5, 3.96, minf(assembly_time, ASSEMBLY_DURATION - assembly_time))
	# Keep a smaller inspection arc while the mechanism is facing the viewer.
	var neutral := pointer_target_rotation(Vector2.ZERO, drift_time)
	reveal.x += (pointer_pitch - neutral.x) * 0.55
	reveal.y += (pointer_yaw - neutral.y) * 0.46
	var ramp := Gearbox.RAMP * Gearbox.RUN_TIME
	var twist := Inertia.drive(assembly_time, Gearbox.ENGAGED, RETURN_START, ramp)
	# Opposite throws cancel translation but form a small rocking couple.
	var couple := sin(gearbox.cranks[0].rotation.z) * gearbox.speed_ratio * gearbox.speed_ratio
	reveal.z -= 0.019 * twist + 0.0037 * couple
	var rest := Vector3(pointer_pitch, pointer_yaw, neutral.z)
	cube.rotation = rest.lerp(reveal, view)
	if braking_angle >= 0.0:
		cube.rotation = park_pose.lerp(rest, smoothstep(0.12, PARK_TIME, park_time))
		gearbox.speed_ratio = park_speed * (1.0 - smoothstep(0.0, brake_span, park_time))
	# Direct inspection also uses this entry point, outside the live loop.
	# Move the eye back as the case opens. All cuts keep their real size.
	camera.position.z = LiveOptics.distance_for(self)
	gearbox.reflect_train(cube.transform, camera.position, is_visible_in_tree())
	dial_material.set_shader_parameter("drive", gearbox.speed_ratio)
	var key := studio_lights[0]
	key.shadow_enabled = gearbox.visible
	key.shadow_opacity = 0.84 * spread
	set_contact(spread)
	update_iris()
	pass


## A parallel group of tool calls engages the clutch once. The actuator
## advances the iris and accelerates the gear train without skipping a tooth.
func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if pulse_elapsed >= 1.0:
		pulse_elapsed = 0.0
	if turn_index == 0 and not turn_active:
		turn_cooldown = minf(turn_cooldown, FaceLocks.RELEASE_TIME)
	pass


## Exact solution for a damped pointer following a sinusoidal target. The
## time-varying part must be integrated too, otherwise slow frames lead it.
static func filtered_drift(rate: float, seconds: float) -> float:
	var ratio := rate / POINTER_DAMPING
	return (sin(rate * seconds) - ratio * cos(rate * seconds)) / (1.0 + ratio * ratio)


func update_pointer_rotation(delta: float, look: Vector2) -> void:
	var start := drift_time
	drift_time += delta
	var base := pointer_target_rotation(look, 0.0)
	var decay := exp(-POINTER_DAMPING * delta)
	var pitch := filtered_drift(DRIFT_RATE.x, drift_time) - decay * filtered_drift(DRIFT_RATE.x, start)
	var yaw := filtered_drift(DRIFT_RATE.y, drift_time) - decay * filtered_drift(DRIFT_RATE.y, start)
	pointer_yaw = lerpf(base.y, pointer_yaw, decay) + yaw * DRIFT_ANGLE.y
	pointer_pitch = lerpf(base.x, pointer_pitch, decay) + pitch * DRIFT_ANGLE.x
	# Rebuild the rest basis. Decomposing last frame's torque into Euler
	# angles and scale would carry its roundoff into every subsequent turn.
	var rest := Vector3(pointer_pitch, pointer_yaw, base.z + sin(drift_time * DRIFT_RATE.z) * DRIFT_ANGLE.z)
	cube.basis = Basis.from_euler(rest, EULER_ORDER_ZXY)
	cube.position = Vector3.UP * (0.055 * sin(drift_time * 1.15))
	pass


## [param look] is the pointer offset from the overlay centre on a -0.5..0.5 scale.
static func pointer_target_rotation(look: Vector2, drift: float) -> Vector3:
	var yaw := BASE_ROTATION.y - look.x * 2.0 * POINTER_YAW_RANGE + sin(drift * DRIFT_RATE.y) * DRIFT_ANGLE.y
	var pitch := BASE_ROTATION.x - look.y * 2.0 * POINTER_PITCH_RANGE + sin(drift * DRIFT_RATE.x) * DRIFT_ANGLE.x
	return Vector3(pitch, yaw, BASE_ROTATION.z + sin(drift * DRIFT_RATE.z) * DRIFT_ANGLE.z)


func build_effect() -> void:
	container = SubViewportContainer.new()
	container.name = "BlackRubiksCubeViewport"
	container.stretch = true
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post_material := ShaderMaterial.new()
	post_material.shader = preload("res://agent/views/visuals/black_rubiks_cube/BlackRubiksPost.gdshader")
	container.material = post_material
	add_child(container)

	viewport = SubViewport.new()
	viewport.name = "StudioScene"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	on_resized()

	build_environment()
	build_camera()
	build_lights()
	build_cube()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 2.0
	contact.shader = preload("res://agent/views/visuals/black_rubiks_cube/Contact.gdshader")
	quad.material = contact
	shadows = MeshInstance3D.new()
	shadows.mesh = quad
	shadows.extra_cull_margin = Gearbox.Parts.EXTENT
	shadows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadows.visible = false
	viewport.add_child(shadows)
	optics.mount(viewport)
	pass


func set_contact(strength: float) -> void:
	shadows.visible = strength > 0.001
	if shadows.visible:
		contact.set_shader_parameter("strength", strength)
	pass


func build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.tonemap_exposure = 1.18
	environment.ssao_enabled = true
	environment.ssao_radius = 1.25
	environment.ssao_intensity = 1.35
	environment.ssao_power = 1.55
	# Three.js' RoomEnvironment is not a visible backdrop: PMREM only exposes its bright
	# studio panels to metallic reflections. A procedural equirectangular Sky provides the
	# same input while BG_CLEAR_COLOR keeps the SubViewport alpha transparent.
	var studio_sky := Sky.new()
	studio_sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.sky = studio_sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	pass


func on_resized() -> void:
	if container == null:
		return
	# Limit MSAA and the post pass to the central square, even on ultrawide displays.
	var side := maxf(1.0, floorf(minf(size.x, size.y)))
	fit_viewport(Vector2.ONE * side, 1440.0)
	pass


## MSAA covers the gear silhouettes, but alone it cannot resolve the
## highlights inside each tooth. On small overlays, resolve the 3D pass
## to a double-size target and filter four adjacent texels in the canvas.
func fit_viewport(area: Vector2, budget: float) -> void:
	var factor := 2.0 if area.x <= 480.0 else 1.0
	container.scale = Vector2.ONE / factor
	container.size = area * factor
	container.position = ((size - area) * 0.5).round()
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.scaling_3d_scale = clampf(budget / container.size.x, 1.0, 2.0)
	pass


func display_size() -> Vector2:
	return container.size * container.scale


func build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 32.0
	camera.near = 0.1
	camera.far = 100.0
	camera.transform = Transform3D(Basis.looking_at(-CAMERA_POSITION, Vector3.UP), CAMERA_POSITION)
	viewport.add_child(camera)
	pass


func build_lights() -> void:
	# Match the reference's product-lighting rig: a strong neutral key across the top,
	# a softer front fill, and a cool rear rim that separates the black silhouette.
	add_directional_light(Color.WHITE, 2.0, Vector3(4.6, 6.9, 9.0))
	var key := studio_lights[0]
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 26.0
	key.shadow_bias = 0.038
	key.shadow_normal_bias = 0.43
	key.shadow_blur = 3.5
	add_directional_light(Color.WHITE, 0.7, Vector3(-6.0, 1.0, 4.0))
	add_directional_light(Color("bcd2ff"), 1.6, Vector3(-4.0, 3.0, -6.0))
	pass


func add_directional_light(color: Color, energy: float, pos: Vector3) -> void:
	var light := DirectionalLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.shadow_enabled = false
	light.transform = Transform3D(Basis.looking_at(-pos.normalized(), Vector3.UP), pos)
	viewport.add_child(light)
	studio_lights.append(light)
	pass


## Run the expensive cuts and texture synthesis together on first use.
## Each worker writes only its own CPU buffers. Upload them after the join.
static func prepare_stock() -> void:
	const Parts := Gearbox.Parts
	const Cut := Parts.Cut
	if cubie_mesh != null:
		return
	Cut.prepare_screw_head()
	var train := Epicyclic.new()
	var maps: Array[Image] = [null, null, null, null]
	var blanks: Dictionary[StringName, Cut] = {}
	var jobs: Array[Callable] = [
		func() -> void: maps[3] = ObsidianPlate.flow_image(),
		train.cut_wheels,
	]
	for id: StringName in Parts.STOCK:
		if not Parts.cache.has(id):
			var stock := Cut.new()
			blanks[id] = stock
			jobs.append(Parts.cut_part.bind(id, stock))
	for i: int in 3:
		jobs.append(func() -> void: maps[i] = make_finish_image(i))
	var run := func(i: int) -> void: jobs[i].call()
	var batch := WorkerThreadPool.add_group_task(run, jobs.size(), 6, true, "Obsidian cube")
	cubie_mesh = make_rounded_box_mesh(CUBIE_SIZE, CORNER_RADIUS, CORNER_SEGMENTS)
	plate_mesh = ObsidianPlate.build()
	bezel_mesh = ObsidianPlate.build_bezel()
	iris_mesh = ObsidianPlate.build_iris()
	WorkerThreadPool.wait_for_group_task_completion(batch)
	for id: StringName in blanks:
		Parts.cache[id] = blanks[id].mesh(null)
	reduction_mesh = train.build()
	flow_texture = ImageTexture.create_from_image(maps[3])
	for i: int in 3:
		finish_textures[4 + i] = ImageTexture.create_from_image(maps[i])
	finish_textures.make_read_only()
	pass


func build_cube() -> void:
	var parts := Gearbox.Parts.new()
	prepare_stock()
	machined = parts.material
	ball_metal = parts.ball_metal
	reduction.shader = preload("res://agent/views/visuals/black_rubiks_cube/Epicyclic.gdshader")
	reduction.set_shader_parameter("axle", Epicyclic.AXLE)
	reduction.set_shader_parameter("pitch", TAU / Epicyclic.COUNT)
	dial_material.shader = preload("res://agent/views/visuals/black_rubiks_cube/Bezel.gdshader")
	dial_material.set_shader_parameter("axle", Epicyclic.AXLE)
	dial_material.set_shader_parameter("pitch", TAU / Epicyclic.COUNT)
	iris_material.shader = preload("res://agent/views/visuals/black_rubiks_cube/Iris.gdshader")
	iris_material.set_shader_parameter("pivot_radius", ObsidianPlate.PIN_RADIUS)
	iris_material.set_shader_parameter("pitch", TAU / ObsidianPlate.LEAVES)
	var finish_layout := make_finish_layout()
	cube = Node3D.new()
	cube.name = "Cube"
	cube.rotation_order = EULER_ORDER_ZXY
	cube.rotation = BASE_ROTATION
	viewport.add_child(cube)
	turn_pivot = Node3D.new()
	turn_pivot.name = "TurnPivot"
	cube.add_child(turn_pivot)
	counter_pivot = Node3D.new()
	counter_pivot.name = "CounterPivot"
	cube.add_child(counter_pivot)
	build_rotors(parts)
	gearbox = Gearbox.new(parts)
	cube.add_child(gearbox)
	gearbox.mount_mirror(viewport)
	locks = FaceLocks.new(machined)
	cube.add_child(locks)
	for batch: MultiMeshInstance3D in locks.get_children():
		optics.lock_batches.append(batch.multimesh)
	update_iris()

	var cubie_index := 0
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for z: int in range(-1, 2):
				var coordinate := Vector3i(x, y, z)
				var cubie := MeshInstance3D.new()
				if coordinate == Vector3i.ZERO:
					center_piece = cubie
				cubie.name = "Cubie_%d_%d_%d" % [x, y, z]
				cubie.mesh = cubie_mesh
				cubie.position = Vector3(x, y, z) * CUBIE_GAP
				var base_material := make_unique_material(coordinate, finish_layout[cubie_index])
				finishes.append(base_material)
				cubie.material_override = base_material
				cube.add_child(cubie)
				add_plates(cubie, coordinate, finish_layout[cubie_index], parts)
				cubies.append(cubie)
				cubie_coordinates[cubie.get_instance_id()] = coordinate
				cubie_index += 1
	locks.follow(self)
	pass


## Plates stay attached to their original faces through all subsequent permutations.
func add_plates(cubie: MeshInstance3D, coordinate: Vector3i, family: int, parts: Gearbox.Parts) -> void:
	if coordinate == Vector3i.ZERO:
		return
	var hub := coordinate.length_squared() == 1
	var key := Vector2i(family, int(hub))
	if not plate_materials.has(key):
		var surface := ShaderMaterial.new()
		surface.shader = preload("res://agent/views/visuals/black_rubiks_cube/Graphite.gdshader")
		surface.set_shader_parameter("finish", family)
		surface.set_shader_parameter("flow_map", flow_texture)
		surface.set_shader_parameter("hub", hub)
		surface.set_shader_parameter("lock_axle", FaceLocks.AXLE)
		surface.set_shader_parameter("pinion_radius", FaceLocks.PITCH_RADIUS)
		surface.set_shader_parameter("pinion_teeth", float(FaceLocks.PINION_TEETH))
		surface.set_shader_parameter("ball_count", float(Gearbox.Parts.BALLS))
		plate_materials[key] = surface
	var material := plate_materials[key]
	for normal: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		if Vector3(coordinate).dot(normal) < 0.5:
			continue
		var plate := MeshInstance3D.new()
		plate.mesh = plate_mesh
		# The underlying shell already casts this silhouette.
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plate.material_override = material
		plate.basis = Basis.looking_at(-normal, Vector3.BACK if normal.y != 0.0 else Vector3.UP)
		plate.position = normal * 0.473
		cubie.add_child(plate)
		locks.mount(cubie, plate, coordinate)
		if hub:
			var bezel := MeshInstance3D.new()
			bezel.mesh = bezel_mesh
			bezel.material_override = dial_material
			bezel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			plate.add_child(bezel)
			optics.dials.append(bezel)
			var blades := MeshInstance3D.new()
			blades.mesh = iris_mesh
			blades.material_override = iris_material
			blades.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bezel.add_child(blades)
			var pins := parts.part(&"AperturePins")
			pins.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bezel.add_child(pins)
			var train := MeshInstance3D.new()
			train.mesh = reduction_mesh
			train.material_override = reduction
			train.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bezel.add_child(train)
	pass


## Fixed family counts keep the cube visually balanced: glossy 6, satin 5, soft 5,
## rubber 3, brushed 3, grain 3 and perforated 2. The seeded shuffle is stable.
static func make_finish_layout() -> Array[int]:
	var layout: Array[int] = []
	var counts: Array[int] = [6, 5, 5, 3, 3, 3, 2]
	for family: int in counts.size():
		for count: int in counts[family]:
			layout.append(family)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	for index: int in range(layout.size() - 1, 0, -1):
		var swap_index := rng.randi_range(0, index)
		var value := layout[index]
		layout[index] = layout[swap_index]
		layout[swap_index] = value
	return layout


## Every cubie receives its own material resource. Family values establish the finish,
## while coordinate-seeded variation prevents repeated blocks from reflecting identically.
func make_unique_material(coordinate: Vector3i, family: int) -> StandardMaterial3D:
	var roughness_values: Array[float] = [0.19, 0.36, 0.56, 0.84, 0.42, 0.68, 0.90]
	var metallic_values: Array[float] = [0.58, 0.44, 0.30, 0.08, 0.65, 0.20, 0.12]
	var rng := RandomNumberGenerator.new()
	rng.seed = absi((coordinate.x + 2) * 73_856_093 ^ (coordinate.y + 2) * 19_349_663 ^ (coordinate.z + 2) * 83_492_791)
	var base_material := StandardMaterial3D.new()
	var black_level := clampf(0.090 + rng.randf_range(-0.014, 0.014), 0.070, 0.110)
	base_material.albedo_color = Color(black_level, black_level, black_level * rng.randf_range(1.0, 1.025), 1.0)
	base_material.roughness = clampf(roughness_values[family] + rng.randf_range(-0.035, 0.035), 0.12, 0.96)
	base_material.metallic = clampf(metallic_values[family] + rng.randf_range(-0.045, 0.045), 0.0, 0.80)
	if finish_textures.has(family):
		base_material.roughness_texture = finish_textures[family]
		base_material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		base_material.uv1_scale = Vector3.ONE * rng.randf_range(0.88, 1.18)
		base_material.uv1_offset = Vector3(rng.randf(), rng.randf(), 0.0)
	return base_material


## Brushed metal, powder-coated grain and regularly perforated stock.
static func make_finish_image(kind: int) -> Image:
	const SIDE := 128
	var pixels := PackedByteArray()
	pixels.resize(SIDE * SIDE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8100 + kind
	for y: int in SIDE:
		var shift := 4 if y % 16 >= 8 else 0
		var center_y := y % 8 - 4
		for x: int in SIDE:
			var grey := 0.7
			match kind:
				0:
					grey = 0.44 + 0.14 * sin(float(x) * 1.35) + rng.randf_range(-0.035, 0.035)
				1:
					grey = 0.48 + rng.randf() * 0.28
					if rng.randf() < 0.028:
						grey = 0.92
				2:
					var center_x := posmod(x - shift, 8) - 4
					grey = lerpf(0.49, 0.86, smoothstep(1.0, 7.0, center_x * center_x + center_y * center_y))
			pixels[y * SIDE + x] = roundi(clampf(grey, 0.04, 1.0) * 255.0)
	var image := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_L8, pixels)
	image.generate_mipmaps()
	return image


## Each joint occupies only the clearance between two layers. A middle turn opens both.
func build_rotors(parts: Gearbox.Parts) -> void:
	const Parts := Gearbox.Parts
	const BEARING := Vector4(Parts.RETAINER_FACE, Parts.RACE, Parts.BALL_RADIUS, TAU / Parts.BALLS)
	var rotor_mesh := CylinderMesh.new()
	rotor_mesh.top_radius = 1.195
	rotor_mesh.bottom_radius = 1.195
	# A fixed spindle runs into counterbores on the two neighbouring pieces.
	rotor_mesh.height = 0.404
	rotor_mesh.radial_segments = 128
	rotor_mesh.rings = 0
	var metal := ShaderMaterial.new()
	metal.shader = preload("res://agent/views/visuals/black_rubiks_cube/Rotor.gdshader")
	rotor_mesh.material = metal
	var deck_mesh := PlaneMesh.new()
	deck_mesh.size = Vector2.ONE * 2.84
	if bearing_set == null:
		bearing_set = bearing_cage()
		retainer_set = bearing_ring(parts.mesh(&"Retainer"), 0.0)
	for side: int in [-1, 1]:
		var rotor := MeshInstance3D.new()
		rotor.mesh = rotor_mesh
		rotor.visible = false
		turn_pivot.add_child(rotor)
		rotors.append(rotor)
		for end: int in [-1, 1]:
			var deck := MeshInstance3D.new()
			var material := ShaderMaterial.new()
			material.shader = preload("res://agent/views/visuals/black_rubiks_cube/Deck.gdshader")
			material.set_shader_parameter("upper", end > 0)
			material.set_shader_parameter("bearing", BEARING)
			deck.mesh = deck_mesh
			deck.material_override = material
			deck.position.y = end * THRUST_FACE
			var track := parts.part(&"Track")
			track.rotation.x = end * PI * 0.5
			deck.add_child(track)
			var bolts := parts.part(&"DeckBolts")
			bolts.rotation.x = track.rotation.x
			deck.add_child(bolts)
			var dogs := parts.part(&"IndexFork" if end > 0 else &"IndexComb")
			dogs.rotation.x = track.rotation.x
			deck.add_child(dogs)
			rotor.add_child(deck)
		var cage := MultiMeshInstance3D.new()
		cage.multimesh = bearing_set
		var chrome := ShaderMaterial.new()
		chrome.shader = preload("res://agent/views/visuals/black_rubiks_cube/Roller.gdshader")
		chrome.set_shader_parameter("race_radius", Gearbox.Parts.RACE)
		chrome.set_shader_parameter("ball_radius", Gearbox.Parts.BALL_RADIUS)
		chrome.set_shader_parameter("ball_pitch", TAU / Gearbox.Parts.BALLS)
		chrome.set_shader_parameter("teeth", float(Gearbox.Parts.TRACK_TEETH))
		chrome.set_shader_parameter("face_clearance", Gearbox.Parts.CAGE_HALF_WIDTH)
		cage.material_override = chrome
		var sleeve := MultiMeshInstance3D.new()
		sleeve.multimesh = retainer_set
		sleeve.material_override = parts.material
		cage.add_child(sleeve)
		rotor.add_child(cage)
		cages.append(cage)
	pass


## Both thrust bearings use the same machined ball set. The cage turns at
## the mean of the race speeds, while its individual balls stay spherical.
static func bearing_cage() -> MultiMesh:
	var ball := SphereMesh.new()
	ball.radius = Gearbox.Parts.BALL_RADIUS
	ball.height = ball.radius * 2.0
	ball.radial_segments = 40
	ball.rings = 20
	return bearing_ring(ball, Gearbox.Parts.RACE)


static func bearing_ring(mesh: Mesh, radius: float) -> MultiMesh:
	var ring := MultiMesh.new()
	ring.transform_format = MultiMesh.TRANSFORM_3D
	ring.mesh = mesh
	ring.instance_count = Gearbox.Parts.BALLS
	for i: int in ring.instance_count:
		ring.set_instance_transform(i, bearing_transform(i, radius))
	return ring


static func bearing_transform(index: int, radius: float) -> Transform3D:
	var basis := Basis(Vector3.UP, TAU * index / Gearbox.Parts.BALLS)
	return Transform3D(basis, basis.z * radius)


func set_clearance(lift: float) -> void:
	clearance = lift
	update_iris()
	set_contact(0.79 * smoothstep(0.0, 0.18, lift))
	var axis := Vector3(turn_axis)
	turn_pivot.position = axis * float(turn_layer) * lift
	counter_pivot.position = -turn_pivot.position
	if turn_layer == 0:
		for cubie: MeshInstance3D in cubies:
			var coord := Vector3(cubie_coordinates[cubie.get_instance_id()])
			cubie.position = coord * CUBIE_GAP + axis * coord.dot(axis) * lift
	if lift == 0.0 or not optics.automatic:
		update_bearing_light()
	for index: int in rotors.size():
		var side := index * 2 - 1
		var rotor := rotors[index]
		rotor.visible = lift > 0.001 and (turn_layer == 0 or turn_layer == side or not counter_cubies.is_empty())
		if rotor.visible:
			var pivot := rotor.get_parent() as Node3D
			rotor.position = axis * side * (CUBIE_GAP + lift) * 0.5 - pivot.position
			var height := lift + CUBIE_GAP - CUBIE_SIZE
			rotor.basis = Basis(Quaternion(Vector3.UP, axis))
			var angle := pivot.rotation.dot(axis)
			cages[index].basis = Basis(Vector3.UP, -0.5 * angle)
			var chrome := cages[index].material_override as ShaderMaterial
			var top_turns := (side > 0) == (turn_layer != 0)
			chrome.set_shader_parameter("top_angle", (0.5 if top_turns else -0.5) * angle)
			for i: int in 2:
				var deck := rotor.get_child(i) as MeshInstance3D
				var end := i * 2 - 1
				deck.position.y = end * THRUST_FACE * height
				var outer := end == side
				var moving := outer == (turn_layer != 0)
				deck.rotation.y = 0.0 if moving else -angle
				# As the bearing closes, retract the teeth into the deck.
				var track := deck.get_child(0) as MeshInstance3D
				var depth := absf(deck.position.y) - Gearbox.Parts.CAGE_HALF_WIDTH
				track.visible = depth > 0.0
				track.position.y = end * (Gearbox.Parts.TRACK_DEPTH - depth)
				var dogs := deck.get_child(2) as MeshInstance3D
				var compression := maxf(0.0, Gearbox.Parts.DOG_HEIGHT + Gearbox.Parts.DOG_STOP - 2.0 * THRUST_FACE * height)
				dogs.position.y = end * compression
				var material := deck.material_override as ShaderMaterial
				material.set_shader_parameter("relative_angle", -angle if moving else angle)
				material.set_shader_parameter("gap", height)
	pass


func update_bearing_light() -> void:
	var spin := cube.basis * Vector3(turn_axis)
	var positive := turn_layer >= 0 or not counter_cubies.is_empty()
	var negative := turn_layer <= 0 or not counter_cubies.is_empty()
	var joint := Vector4(clearance, spin.dot(cube.position), float(positive), float(negative))
	var frame := cube.basis * Basis(Quaternion(Vector3.UP, Vector3(turn_axis)))
	var angles := Vector3.ZERO
	angles[turn_layer + 1] = turn_pivot.rotation.dot(Vector3(turn_axis))
	if not counter_cubies.is_empty():
		angles[1 - turn_layer] = -angles[turn_layer + 1]
	for surface: ShaderMaterial in plate_materials.values():
		surface.set_shader_parameter("joint_axis", spin)
		surface.set_shader_parameter("joint", joint)
		surface.set_shader_parameter("shaft_origin", cube.position)
		surface.set_shader_parameter("to_shaft", frame.transposed())
		surface.set_shader_parameter("slab_angles", angles)
	pass


func step_layer_turn(delta: float) -> void:
	if not turn_active:
		turn_cooldown -= delta
		if turn_cooldown <= 0.0:
			begin_layer_turn()
		return
	pose_layer_turn(turn_elapsed + delta)
	if turn_elapsed >= TURN_DURATION:
		finish_layer_turn()
	pass


## Integral of a trapezoidal drive with smooth acceleration ramps. Make
## a short spring return to the detent while both dog sets are still clear.
static func turn_angle(t: float) -> float:
	const BACKLASH := 0.012
	var u := clampf((t - SPIN_START) / (SPIN_STOP - SPIN_START), 0.0, 1.0)
	var run := minf(u, 1.0 - u)
	var x := run / SPIN_RAMP
	var distance := SPIN_RAMP * x * x * x * (1.0 - 0.5 * x) if x < 1.0 else run - SPIN_RAMP * 0.5
	distance /= 1.0 - SPIN_RAMP
	var sweep := (distance if u < 0.5 else 1.0 - distance) * (PI * 0.5 + BACKLASH)
	return sweep - BACKLASH * (1.0 - Inertia.detent((t - SPIN_STOP) / (INDEXED - SPIN_STOP)))


## First unseat the dogs, then lift the carrier. The thrust bearing takes
## the last part of the load. Reverse the sequence once the brake is home.
static func thrust_stroke(t: float) -> float:
	var u := minf(t, 1.0 - t)
	var latch := 0.104 * smoothstep(0.0, 0.065, u)
	if t > 0.925:
		# A short damped return in the final fraction of the closing stroke.
		# The locating dogs stay meshed throughout this take-up.
		var stop := smoothstep(0.0, 0.021, u) * (1.0 - smoothstep(0.021, 0.036, u))
		latch = 0.085 * smoothstep(0.035, 0.069, u) + 0.019 * smoothstep(0.0, 0.069, u) + 0.011 * stop
	var push := 0.758 * smoothstep(0.037, 0.209, u)
	var bearing_load := 0.138 * Gearbox.stroke_fraction(0.164, 0.338, u)
	return latch + push + bearing_load


## A return stroke can use the same bearings without committing the turn.
func pose_layer_turn(seconds: float) -> void:
	turn_elapsed = clampf(seconds, 0.0, TURN_DURATION)
	var progress := turn_elapsed / TURN_DURATION
	var lift := 0.35 if turn_layer != 0 and counter_cubies.is_empty() else 0.268
	turn_pivot.rotation = Vector3(turn_axis) * (float(turn_direction) * turn_angle(progress))
	counter_pivot.rotation = -turn_pivot.rotation
	set_clearance(lift * thrust_stroke(progress))
	pass


func begin_layer_turn() -> void:
	optics.follow_return = not finishing
	var axes: Array[Vector3i] = [Vector3i.UP, Vector3i.RIGHT, Vector3i(0, 0, 1)]
	turn_axis = axes[turn_index % axes.size()]
	turn_layer = [1, -1, 0, -1, 0, 1, 0, 1, -1][turn_index % 9]
	turn_direction = 1 if turn_index % 2 == 0 else -1
	var paired := turn_layer != 0 and turn_index % 3 == 1
	for index: int in rotors.size():
		var pivot := counter_pivot if paired and index * 2 - 1 == -turn_layer else turn_pivot
		if rotors[index].get_parent() != pivot:
			rotors[index].reparent(pivot, false)
	turn_index += 1
	turn_elapsed = 0.0
	turn_active = true
	turning_cubies.clear()
	turn_pivot.rotation = Vector3.ZERO
	for cubie: MeshInstance3D in cubies:
		var coordinate: Vector3i = cubie_coordinates[cubie.get_instance_id()]
		var layer_coordinate := coordinate.x * turn_axis.x + coordinate.y * turn_axis.y + coordinate.z * turn_axis.z
		if layer_coordinate == turn_layer:
			cubie.reparent(turn_pivot, false)
			turning_cubies.append(cubie)
		elif paired and layer_coordinate == -turn_layer:
			cubie.reparent(counter_pivot, false)
			counter_cubies.append(cubie)
	pass


func finish_layer_turn() -> void:
	seat_layer(turning_cubies, turn_direction)
	seat_layer(counter_cubies, -turn_direction)
	turn_pivot.rotation = Vector3.ZERO
	counter_pivot.rotation = Vector3.ZERO
	set_clearance(0.0)
	turn_active = false
	turn_cooldown = TURN_PAUSE
	if turn_index % 6 == 1 and not finishing:
		assembly_time = 0.0
	pass


func seat_layer(pieces: Array[MeshInstance3D], direction: int) -> void:
	var quarter_turn := Basis(Vector3(turn_axis), direction * PI * 0.5)
	for cubie: MeshInstance3D in pieces:
		var coordinate := cubie_coordinates[cubie.get_instance_id()]
		var rotated := rotate_coordinate(coordinate, turn_axis, direction)
		cubie.reparent(cube, false)
		var orientation := quarter_turn * cubie.basis
		# Snap the signed permutation matrix so repeated turns never accumulate drift.
		cubie.basis = Basis(orientation.x.round(), orientation.y.round(), orientation.z.round())
		cubie.position = Vector3(rotated) * CUBIE_GAP
		cubie_coordinates[cubie.get_instance_id()] = rotated
	pieces.clear()
	pass


static func rotate_coordinate(coordinate: Vector3i, axis: Vector3i, direction: int) -> Vector3i:
	var result := coordinate
	if axis == Vector3i.RIGHT:
		result = Vector3i(coordinate.x, -coordinate.z, coordinate.y)
	elif axis == Vector3i.UP:
		result = Vector3i(coordinate.z, coordinate.y, -coordinate.x)
	else:
		result = Vector3i(-coordinate.y, coordinate.x, coordinate.z)
	if direction < 0:
		return rotate_coordinate(rotate_coordinate(rotate_coordinate(coordinate, axis, 1), axis, 1), axis, 1)
	return result


## Builds a shared bevelled cube by projecting subdivided box faces onto a rounded-box surface.
static func make_rounded_box_mesh(cube_size: float, radius: float, segments: int) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	append_rounded_face(vertices, normals, uvs, indices, Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.BACK, Vector3.LEFT, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.RIGHT, Vector3.BACK, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.LEFT, Vector3.FORWARD, Vector3.UP, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.UP, Vector3.RIGHT, Vector3.BACK, cube_size, radius, segments)
	append_rounded_face(vertices, normals, uvs, indices, Vector3.DOWN, Vector3.RIGHT, Vector3.FORWARD, cube_size, radius, segments)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func append_rounded_face(vertices: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array, direction: Vector3, axis_u: Vector3, axis_v: Vector3, cube_size: float, radius: float, segments: int) -> void:
	var start := vertices.size()
	var half := cube_size * 0.5
	var inner := half - radius
	var samples := rounded_axis_samples(half, inner, segments)
	var side_vertices := samples.size()
	for row: int in side_vertices:
		var v := samples[row]
		for column: int in side_vertices:
			var u := samples[column]
			var box_point := direction * half + axis_u * u + axis_v * v
			var core := Vector3(clampf(box_point.x, -inner, inner), clampf(box_point.y, -inner, inner), clampf(box_point.z, -inner, inner))
			var offset := box_point - core
			vertices.append(core + offset.normalized() * radius)
			normals.append(offset.normalized())
			uvs.append(Vector2(u / cube_size + 0.5, 0.5 - v / cube_size))
	for row: int in range(side_vertices - 1):
		for column: int in range(side_vertices - 1):
			var a := start + row * side_vertices + column
			var b := a + 1
			var c := a + side_vertices
			var d := c + 1
			# axis_u × axis_v points inward for every face because Godot treats clockwise
			# triangles as front-facing. The rounded shell is visible and its interior is culled.
			indices.append_array(PackedInt32Array([a, b, d, a, d, c]))
	pass


## Samples the bevel itself and explicitly includes both flat-face boundaries. Uniform samples
## across the whole face made the nominal 0.10 bevel almost twice as wide.
static func rounded_axis_samples(half: float, inner: float, segments: int) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	for index: int in range(segments + 1):
		samples.append(lerpf(-half, -inner, float(index) / float(segments)))
	samples.append(inner)
	for index: int in range(1, segments + 1):
		samples.append(lerpf(inner, half, float(index) / float(segments)))
	return samples
