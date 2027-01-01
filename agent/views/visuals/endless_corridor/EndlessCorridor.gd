class_name EndlessCorridor
extends VisualEffect

## Starwhale Passage. The arches part over a reflecting pool to let the
## pod through. Only the final compositing pass sees the live UI.
const Arcade := preload("Arcade.gd")
const PaperBoat := preload("PaperBoat.gd")
const SkyWhale := preload("SkyWhale.gd")
const DeepSea := preload("DeepSea.gd")
const MASONRY := preload("Masonry.gdshader")
const WATER := preload("EndlessCorridor.gdshader")
const LIGHTS := preload("Lights.gdshader")
const BAYS := 13
const LANTERNS := 8 * 4
const EMBERS := 540
const TRAIL := 110
const WAKE := 490
const PIXEL_BUDGET := 2560.0 * 1440.0
const CRUISE := 0.52
const SIGNAL_SECONDS := 1.95
const RIPPLE_SECONDS := 2.4
const FLIGHT_SECONDS := 2.35
const DIVE_AT := 8.45
const ECLIPSE := Vector2(0.0, 0.083)
## The gallery repeats every 4.8 m. The noise and the 20 m firefly field
## both repeat after 100 m, independently of the much shorter mesh.
const WATER_PERIOD := 100.0

static var gallery_mesh: ArrayMesh
static var grain: ImageTexture

var hall: SubViewport
var letter: SubViewport
var camera: Camera3D
var boat: PaperBoat
var whales: SkyWhale
var sea: DeepSea
var tide := Vector3(-1.0, 0.0, 0.0)
var gate := Vector4.ZERO
var crossed := false
var surfacing := 0.0
var masonry := ShaderMaterial.new()
var water := ShaderMaterial.new()
var lights := ShaderMaterial.new()
var sparks := MultiMesh.new()
var materials: Array[ShaderMaterial] = []
var surface: ColorRect
var calls: Dictionary[int, Dictionary] = {}
var aim := Vector2.ZERO
var pointer := Vector2.ZERO
var aspect := 1.0
var focal := 0.85
var horizon := Vector2.ZERO
var splash := Vector3(0.0, 0.0, RIPPLE_SECONDS)
var clock := 0.0
var travel := 0.0
var distance_along := 0.0
var speed := CRUISE
var thought := 0.0
var writing := 0.0
var activity := Vector3.ZERO
var drift := 0.0
var flight := 0.0
var wave := 1.0
var failed := false
var finishing := false
var stopping := false
var passage := -0.7
var westward := false


func _ready() -> void:
	super._ready()
	hall = create_stage("Gallery")
	camera = Camera3D.new()
	# Reserve a full bay for travel and clip inside the last half-slab.
	# Otherwise a new strip of reflected masonry pops in at each wrap.
	camera.far = Arcade.SPAN * (BAYS - 1.75)
	hall.add_child(camera)
	masonry.shader = MASONRY
	water.shader = WATER
	# A small transparent atlas keeps the folded sheet and its reflection
	# distinct from the refracted background, even across a bright flare.
	letter = create_stage("Folds")
	letter.add_child(Camera3D.new())
	boat = PaperBoat.new()
	letter.add_child(boat)
	whales = SkyWhale.new()
	hall.add_child(whales)
	if gallery_mesh == null:
		gallery_mesh = Arcade.new().build()
	sea = DeepSea.new(whales.multimesh.mesh, gallery_mesh)
	add_child(sea)
	lights.shader = LIGHTS
	materials = [masonry, water, boat.folds, lights, whales.skin]
	build_gallery()
	build_lights()
	surface = ColorRect.new()
	surface.name = "ReflectingPool"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.material = water
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	water.set_shader_parameter("gallery", hall.get_texture())
	water.set_shader_parameter("letter", letter.get_texture())
	water.set_shader_parameter("ocean", sea.get_texture())
	masonry.set_shader_parameter("pier", Vector2(Arcade.WIDTH, Arcade.SPRING))
	water.set_shader_parameter("pool_width", Arcade.POOL)
	water.set_shader_parameter("disk_center", ECLIPSE)
	water.set_shader_parameter("last_arch", Vector2(Arcade.SPRING, camera.far))
	visibility_changed.connect(on_resized)
	on_theme_changed()
	on_resized()
	pass


func create_stage(stage_name: String) -> SubViewport:
	var stage := SubViewport.new()
	stage.name = stage_name
	stage.own_world_3d = true
	stage.gui_disable_input = true
	stage.transparent_bg = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	return stage


func build_gallery() -> void:
	if grain == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.086
		noise.fractal_octaves = 3
		var image := noise.get_seamless_image(192, 192)
		image.generate_mipmaps()
		grain = ImageTexture.create_from_image(image)
	for material: ShaderMaterial in materials + sea.materials:
		material.set_shader_parameter("grain", grain)
		material.set_shader_parameter("span", Arcade.SPAN)
		material.set_shader_parameter("lamp", Arcade.LAMP)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = gallery_mesh
	batch.instance_count = BAYS * 2
	for i in BAYS:
		var position_3d := Vector3.FORWARD * (Arcade.SPAN * i)
		batch.set_instance_transform(i * 2, Transform3D(Basis.IDENTITY, position_3d))
		batch.set_instance_transform(i * 2 + 1, Transform3D(Basis.FLIP_Y, position_3d))
	var arcade := MultiMeshInstance3D.new()
	arcade.multimesh = batch
	arcade.material_override = masonry
	arcade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(arcade)
	pass


## A single batch of camera-facing lights travels with the arcade. The
## shader projects them by instance ID and the depth buffer hides them.
func build_lights() -> void:
	lights.set_shader_parameter("lantern_count", LANTERNS)
	lights.set_shader_parameter("ember_count", EMBERS)
	lights.set_shader_parameter("wake_start", LANTERNS + EMBERS + TRAIL)
	sparks.transform_format = MultiMesh.TRANSFORM_3D
	sparks.mesh = QuadMesh.new()
	sparks.instance_count = LANTERNS + EMBERS + TRAIL + WAKE
	for index in sparks.instance_count:
		sparks.set_instance_transform(index, Transform3D.IDENTITY)
	sparks.custom_aabb = whales.multimesh.custom_aabb
	var glow := MultiMeshInstance3D.new()
	glow.multimesh = sparks
	glow.material_override = lights
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hall.add_child(glow)
	pass


func on_resized() -> void:
	if sea == null:
		return
	var live := is_visible_in_tree() and size.x >= 2.0 and size.y >= 2.0
	set_process(live)
	set_process_input(live)
	if not live:
		hall.render_target_update_mode = SubViewport.UPDATE_DISABLED
		hall.size = Vector2i(2, 2)
		letter.render_target_update_mode = SubViewport.UPDATE_DISABLED
		letter.size = Vector2i(2, 2)
		sea.render_target_update_mode = SubViewport.UPDATE_DISABLED
		sea.size = Vector2i(2, 2)
		return
	hall.render_target_update_mode = SubViewport.UPDATE_ALWAYS if can_process() else SubViewport.UPDATE_ONCE
	letter.render_target_update_mode = hall.render_target_update_mode
	var extent := size * get_global_transform_with_canvas().get_scale().abs()
	var ratio := minf(1.0, sqrt(PIXEL_BUDGET / maxf(1.0, extent.x * extent.y)))
	hall.size = Vector2i(extent * ratio).maxi(2)
	aspect = float(hall.size.x) / hall.size.y
	focal = clampf(aspect * 0.68, 0.42, 0.85)
	var side := clampi(ceili(hall.size.y * focal * 0.66), 128, 768)
	letter.size = Vector2i(side, side * 2)
	camera.fov = rad_to_deg(2.0 * atan(0.5 / focal))
	sync_view()
	pass


func on_theme_changed() -> void:
	water.set_shader_parameter("paper", Colors.app_background)
	for material: ShaderMaterial in materials + sea.materials:
		material.set_shader_parameter("day", ThemeColor.is_light_theme())
	on_theme_color_changed()
	pass


func on_theme_color_changed() -> void:
	var color := VisualColor.neon_color(ThemeColor.accent_theme_color())
	for material: ShaderMaterial in materials + sea.materials:
		material.set_shader_parameter("accent", color)
	if is_visible_in_tree() and not can_process():
		sync_view()
	pass


func fade_in_seconds() -> float:
	return 0.78


func fade_out_seconds() -> float:
	if stopping:
		return 0.22
	return FLIGHT_SECONDS + surfacing if finishing and not failed else 1.05


## VisualLayer can reuse the visible effect during its fade. Continue
## from the current opacity instead of flashing back to full exposure.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	if should_show and visible and modulate.a < 1.0 and not animated:
		var opacity := modulate.a
		super.set_visual_visible(true, true)
		fade_tween.custom_step(opacity * fade_in_seconds())
		return
	if not should_show and animated and finishing and not stopping and not failed:
		# Keep the folds legible through the first wingbeat.
		if fade_tween != null and fade_tween.is_valid():
			fade_tween.kill()
		fade_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if surfacing > 0.0:
			fade_tween.tween_interval(surfacing)
		fade_tween.tween_property(self, "modulate:a", 0.0, FLIGHT_SECONDS)
		fade_tween.tween_callback(func() -> void:
			visible = false
			modulate.a = 1.0
		)
		return
	super.set_visual_visible(should_show, animated)
	pass


func on_agent_start(_session_id: int) -> void:
	calls.clear()
	finishing = false
	stopping = false
	surfacing = 0.0
	if not is_visible_in_tree():
		if sea != null:
			sea.reset()
		crossed = false
		clock = 0.0
		passage = -0.7
		westward = false
		travel = 0.65
		distance_along = travel
		speed = 1.28
		thought = 0.0
		writing = 0.0
		activity = Vector3.ZERO
		drift = 0.0
		flight = 0.0
		splash.z = RIPPLE_SECONDS
		aim = Vector2.ZERO
		pointer = Vector2.ZERO
	signal_arches(false)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	calls.clear()
	finishing = true
	stopping = is_user_stop(error_message)
	if stopping:
		failed = false
		wave = 1.0
	else:
		signal_arches(StringUtils.is_not_blank(error_message))
		if not failed and sea != null:
			surfacing = sea.surface_early()
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length(), 0.027, 0.08, 0.64)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		thought = combine_energy(thought, energy)
	else:
		writing = combine_energy(writing, energy)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	signal_arches(false)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not calls.has(session_id):
		calls[session_id] = {}
	calls[session_id][tool_call_id] = true
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if calls.has(session_id):
		calls[session_id].erase(tool_call_id)
		if calls[session_id].is_empty():
			calls.erase(session_id)
	signal_arches(result != null and result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	calls.erase(session_id)
	pass


func signal_arches(error: bool) -> void:
	# A message and its session can finish a few frames apart. Let the
	# existing crest pass the foreground lamps before starting another.
	if wave < 0.64 and failed == error:
		return
	wave = 0.0
	failed = error
	pass


func _input(event: InputEvent) -> void:
	if not event is InputEventMouse or finishing:
		return
	var point := make_canvas_position_local((event as InputEventMouse).position)
	if not Rect2(Vector2.ZERO, size).has_point(point):
		return
	if event is InputEventMouseMotion:
		aim = point / size * 2.0 - Vector2.ONE
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		touch_scene(point / size)
	pass


func toggle_dive() -> void:
	if finishing:
		return
	if sea.age < 0.0:
		crossed = true
		sea.enter(westward)
	else:
		sea.surface_early()
	pass


## Cast the mouse ray at the eclipse or pool without consuming the click.
## Links and text selection still receive the original input.
func touch_scene(uv: Vector2) -> void:
	var scale_ray := Vector2(aspect, -1.0) / focal
	var ray := (uv - horizon) * scale_ray
	if tide.x >= 0.0:
		if tide.y < 1.0:
			var offset := ray - Vector2(gate.x, gate.y)
			if offset.length() < gate.z:
				sea.disturb(Vector2(0.5, 0.5) + offset / scale_ray * gate.w)
				return
		elif tide.z <= 0.0 or below_waterline(uv):
			sea.disturb(uv)
			return
	elif sea.age < 0.0 and ray.distance_to(ECLIPSE) < 0.067:
		if passage < 0.0:
			passage = 0.0
		else:
			toggle_dive()
		signal_arches(false)
		return
	if ray.y >= -0.001:
		return
	var depth := -camera.position.y / ray.y
	var x := camera.position.x + ray.x * depth
	if depth < 24.0 and absf(x) < Arcade.POOL:
		splash = Vector3(x, depth, 0.0)
	pass


## Follow the two main swells in breach(), ignoring the fine foam along the rim.
func below_waterline(uv: Vector2) -> bool:
	var x := uv.x * aspect
	var swell := 0.044 * sin(4.1 * x - 2.3 * tide.x) + 0.022 * cos(9.7 * x + 2.7 * tide.x)
	return uv.y >= lerpf(-0.206, 1.206, tide.z) + swell


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		aim = Vector2.ZERO
	elif (what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED) and is_node_ready():
		on_resized()
	pass


func _process(delta: float) -> void:
	advance(minf(delta, 0.1))
	sync_view()
	pass


func advance(delta: float) -> void:
	clock += delta
	passage += delta
	if passage >= SkyWhale.CROSSING:
		passage -= SkyWhale.INTERVAL
		westward = not westward
		crossed = false
	var airborne := delta
	if sea != null:
		airborne = sea.advance(delta)
		if passage >= DIVE_AT and not crossed and not finishing and sea.age < 0.0:
			toggle_dive()
			sea.advance(minf(delta, passage - DIVE_AT))
	pointer = pointer.lerp(aim, 1.0 - exp(-delta * 2.4))
	# Filter chunk bursts before lighting the scene. Use midpoint samples
	# for the camera and boat so their paths agree at different frame rates.
	var previous := activity
	var incoming := Vector3(thought, writing, 0.0 if calls.is_empty() else 1.0)
	thought *= exp(-delta * 1.4)
	writing *= exp(-delta * 1.65)
	incoming.x = 0.5 * (incoming.x + thought)
	incoming.y = 0.5 * (incoming.y + writing)
	activity = activity.lerp(incoming, 1.0 - exp(-delta * 4.2))
	var mean := (previous + activity) * 0.5
	wave = minf(1.0, wave + delta / (0.88 if finishing else SIGNAL_SECONDS))
	var release := finishing and not stopping and not failed
	drift = lerpf(drift, 1.35 * mean.y, 1.0 - exp(-delta * 1.4))
	var previous_flight := flight
	flight = minf(1.0, flight + airborne / FLIGHT_SECONDS) if release else maxf(0.0, flight - delta * 1.6)
	if previous_flight < 0.13 and flight >= 0.13 and boat != null:
		splash = Vector3(boat.position.x, -boat.position.z, 0.0)
	var target := CRUISE + mean.y * 0.92 + mean.x * 0.28 + mean.z * 0.4
	if finishing:
		target = 0.0
	var previous_speed := speed
	speed = lerpf(speed, target, 1.0 - exp(-delta * 2.0))
	var distance := 0.5 * (previous_speed + speed) * delta
	travel = fposmod(travel + distance, Arcade.SPAN)
	distance_along = fposmod(distance_along + distance, WATER_PERIOD)
	if splash.z < RIPPLE_SECONDS:
		splash.y -= distance
		splash.z = minf(RIPPLE_SECONDS, splash.z + delta)
	pass


## A lens shift keeps the pillars vertical. The water shader reconstructs
## the same camera rays so that ripples stay on the pool as the eye moves.
func sync_view() -> void:
	var mode := SubViewport.UPDATE_ALWAYS if can_process() else SubViewport.UPDATE_ONCE
	tide = sea.update_view(hall.size, pointer, mode)
	water.set_shader_parameter("tide", tide)
	water.set_shader_parameter("visitor", sea.visitor)
	# A camera on the far side of the gate needs no gallery draw.
	var immersed := tide.y >= 1.0 and tide.z <= 0.0
	hall.render_target_update_mode = SubViewport.UPDATE_DISABLED if immersed else mode
	letter.render_target_update_mode = hall.render_target_update_mode
	if tide.x >= 0.0:
		sea.skin.set_shader_parameter("clock", clock)
		sea.skin.set_shader_parameter("fault", failed)
		sea.skin.set_shader_parameter("signal_phase", wave)
		for material: ShaderMaterial in sea.materials:
			material.set_shader_parameter("activity", activity)
	if immersed:
		water.set_shader_parameter("lens", Vector4(0.0, 0.0, focal, aspect))
		return
	var eye := Vector2(0.31 * sin(clock * 0.29) + pointer.x * 0.74, 1.64 + 0.075 * sin(clock * 0.53) - pointer.y * 0.23)
	var opening := smoothstep(0.0, 3.35, passage) * (1.0 - smoothstep(9.28, SkyWhale.CROSSING, passage))
	# Follow the pod from sky to reflection as it crosses the pool.
	var mirror := smoothstep(3.85, 7.65, passage) * (1.0 - smoothstep(8.9, SkyWhale.CROSSING, passage))
	eye.y += 0.27 * opening
	horizon = Vector2(0.525 + eye.x * 0.029, 0.61 - pointer.y * 0.031 - 0.025 * opening - 0.122 * mirror)
	if tide.x >= 0.0 and tide.y < 1.0:
		# The opening, its reflection and the mouse share a single lens.
		var centre := (Vector2(0.5, 0.5) - horizon) * Vector2(aspect, -1.0) / focal
		var origin := ECLIPSE.lerp(centre, smoothstep(0.21, 0.68, tide.y))
		var radius := 0.045 * exp(3.62 * tide.y) + smoothstep(0.76, 1.0, tide.y) * aspect / focal
		# Fit the view to the shorter side to keep the rim inside the sea texture.
		var sample_radius := 0.38 * minf(1.0, aspect)
		gate = Vector4(origin.x, origin.y, radius, maxf(1.0, sample_radius / (radius * focal)))
		water.set_shader_parameter("gate", gate)
	whales.swim(passage, westward, aspect, focal)
	var count := sparks.instance_count if whales.visible else sparks.instance_count - WAKE
	if sparks.visible_instance_count != count:
		sparks.visible_instance_count = count
	if whales.visible:
		lights.set_shader_parameter("leader", whales.leader)
		lights.set_shader_parameter("swim_time", passage)
	lights.set_shader_parameter("opening", opening)
	masonry.set_shader_parameter("opening", opening)
	water.set_shader_parameter("opening", opening)
	# Scroll the instanced masonry in its shader. Keeping the boat in
	# camera space avoids rounding its folded edges whenever a bay wraps.
	camera.position = Vector3(eye.x, eye.y, 0.0)
	var vessel := boat.sail(clock, drift + 0.77 * opening, flight, eye, ECLIPSE)
	var takeoff := Vector2(flight, boat.lift)
	boat.folds.set_shader_parameter("eye", eye)
	boat.folds.set_shader_parameter("takeoff", takeoff)
	for material: ShaderMaterial in [water, lights]:
		material.set_shader_parameter("takeoff", takeoff)
		material.set_shader_parameter("distance_along", distance_along)
		material.set_shader_parameter("boat", vessel)
	water.set_shader_parameter("lens", Vector4(eye.x, eye.y, focal, aspect))
	water.set_shader_parameter("splash", Vector3(splash.x, splash.y, splash.z / RIPPLE_SECONDS))
	for material: ShaderMaterial in materials:
		material.set_shader_parameter("horizon", horizon)
		material.set_shader_parameter("clock", clock)
		material.set_shader_parameter("travel", travel)
		material.set_shader_parameter("activity", activity)
		material.set_shader_parameter("signal_phase", wave)
		material.set_shader_parameter("fault", failed)
	pass
