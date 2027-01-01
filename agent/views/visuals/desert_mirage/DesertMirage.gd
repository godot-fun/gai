class_name DesertMirage
extends VisualEffect

## The entire sky, including the city, feeds both branches of the mirage.
## Only the last pass can read the desktop. Text never enters the optical paths.

const ROCK_SHADER := preload("res://agent/views/visuals/desert_mirage/Escarpment.gdshader")
const SKY_SHADER := preload("res://agent/views/visuals/desert_mirage/Horizon.gdshader")
const SCATTER_SHADER := preload("res://agent/views/visuals/desert_mirage/Scatter.gdshader")
const GRAIN_SHADER := preload("res://agent/views/visuals/desert_mirage/DustDevil.gdshader")
const RAY_SHADER := preload("res://agent/views/visuals/desert_mirage/Optics.gdshader")
const FILM_SHADER := preload("res://agent/views/visuals/desert_mirage/Film.gdshader")
const MIRAGE_SHADER := preload("res://agent/views/visuals/desert_mirage/DesertMirage.gdshader")
const MirageCity := preload("res://agent/views/visuals/desert_mirage/MirageCity.gd")
const Windship := preload("res://agent/views/visuals/desert_mirage/Windship.gd")
const Wayfarer := preload("res://agent/views/visuals/desert_mirage/Wayfarer.gd")
const ORBIT_SECONDS := 64.0
const FRONT_SECONDS := 1.65
const SHUTTER_SECONDS := 1.0 / 120.0
const SKY_SCALE := 1.5
const SKY_LIMIT := 8192.0
const CLOSE_SECONDS := 1.05
const FRONT_COUNT := 3
const GRAINS_PER_FRONT := 3072
const RESPONSE_RATE := 5.2
const LIFT_RATE := 2.35
const HEAT_DECAY := 0.53
const WIND_DECAY := 0.65
const LIGHT_DECAY := 0.62
const IDLE_EPSILON := 0.001

static var noise_tile: ImageTexture

var screen_rect: ColorRect
var mirage_material: ShaderMaterial
var sky_material: ShaderMaterial
var scatter_material: ShaderMaterial
var ray_material: ShaderMaterial
var film_material: ShaderMaterial
var negative: SubViewport
var horizon: SubViewport
var dust: MultiMeshInstance2D
var grains: ShaderMaterial
var layers: Array[ShaderMaterial] = []
var traveller: Wayfarer
var ship: Windship
var running := false
var reveal := 0.0
var elapsed := 0.0
var solar_time := 0.0
var flow_phase := 0.0
var rise_phase := 0.0
var inversion_phase := 0.0
var suspension := 0.0
var mirage_strength := 0.0
var flow_strength := 0.0
var target_mirage := 0.0
var target_flow := 0.0
var field_energy := 0.0
var radiance := 0.0
var fronts := PackedVector4Array()


func _ready() -> void:
	super._ready()
	# Viewport nesting orders the passes. Each camera sees the newly rendered
	# sky, and only the composite on the parent viewport can see the UI.
	negative = render_target("Negative", self)
	negative.transparent_bg = true
	horizon = render_target("Horizon", negative)
	sky_material = shader_surface(SKY_SHADER)
	var elevation := MirageCity.bake(horizon)
	sky_material.set_shader_parameter("stone", bake_terrain())
	ship = Windship.new()
	sky_material.set_shader_parameter("fleet", ship.setup(horizon))
	scatter_material = shader_surface(SCATTER_SHADER)
	ray_material = shader_surface(RAY_SHADER)
	film_material = shader_surface(FILM_SHADER)
	mirage_material = shader_surface(MIRAGE_SHADER)
	layers = [sky_material, scatter_material, ray_material, film_material, mirage_material]
	for layer in layers:
		layer.set_shader_parameter("turbulence", turbulence_texture())
	add_pass(horizon, sky_material)
	add_grains()
	add_pass(horizon, scatter_material)
	for layer: ShaderMaterial in [sky_material, ray_material]:
		layer.set_shader_parameter("city", elevation)
		layer.set_shader_parameter("city_span", Vector2(MirageCity.EXTENT) * 0.001)
	ray_material.set_shader_parameter("horizon", horizon.get_texture())
	traveller = Wayfarer.new()
	ray_material.set_shader_parameter("wayfarer", traveller.setup(negative))
	add_pass(negative, ray_material)
	add_pass(negative, film_material)
	mirage_material.set_shader_parameter("photograph", negative.get_texture())
	screen_rect = ColorRect.new()
	screen_rect.name = "DesertMirageSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.material = mirage_material
	add_child(screen_rect)
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(sync_processing)
	sync_processing()
	on_resized()
	on_theme_changed()
	apply_shader_state()
	pass


func render_target(label: String, parent: Node) -> SubViewport:
	var view := SubViewport.new()
	view.name = label
	view.disable_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(view)
	return view


static func shader_surface(shader: Shader) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = shader
	return surface


func add_pass(target: SubViewport, surface: ShaderMaterial) -> void:
	var rect := ColorRect.new()
	rect.material = surface
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


## Render before light scattering. The lower image and every local fold
## see the same moving sand. Only active groups issue any instances.
func add_grains() -> void:
	grains = ShaderMaterial.new()
	grains.shader = GRAIN_SHADER
	grains.set_shader_parameter("grains_per_front", GRAINS_PER_FRONT)
	var cloud := MultiMesh.new()
	cloud.transform_format = MultiMesh.TRANSFORM_2D
	cloud.mesh = QuadMesh.new()
	cloud.instance_count = FRONT_COUNT * GRAINS_PER_FRONT
	cloud.visible_instance_count = 0
	for i in cloud.instance_count:
		cloud.set_instance_transform_2d(i, Transform2D.IDENTITY)
	dust = MultiMeshInstance2D.new()
	dust.name = "DustDevils"
	dust.multimesh = cloud
	dust.material = grains
	horizon.add_child(dust)
	pass


func bake_terrain() -> ViewportTexture:
	var plate := SubViewport.new()
	plate.name = "Escarpment"
	plate.size = Vector2i(4096, 384)
	plate.disable_3d = true
	plate.transparent_bg = true
	plate.render_target_update_mode = SubViewport.UPDATE_ONCE
	horizon.add_child(plate)
	var surface := ShaderMaterial.new()
	surface.shader = ROCK_SHADER
	surface.set_shader_parameter("turbulence", turbulence_texture())
	var mountains := ColorRect.new()
	mountains.size = plate.size
	mountains.material = surface
	plate.add_child(mountains)
	RenderingServer.frame_post_draw.connect(mountains.queue_free, CONNECT_ONE_SHOT)
	return plate.get_texture()


func sync_processing() -> void:
	set_process(is_visible_in_tree())
	refresh_sky()
	pass


func refresh_sky() -> void:
	if horizon != null:
		var mode := SubViewport.UPDATE_ONCE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
		horizon.render_target_update_mode = mode
		negative.render_target_update_mode = mode
	pass


## A shared, tileable table of independent samples for all scales of convection.
static func turbulence_texture() -> ImageTexture:
	if noise_tile == null:
		var rng := RandomNumberGenerator.new()
		rng.seed = 24781
		var data := PackedByteArray()
		data.resize(128 * 128 * 4)
		for i in range(0, data.size(), 4):
			data.encode_u32(i, rng.randi())
		noise_tile = ImageTexture.create_from_image(Image.create_from_data(128, 128, false, Image.FORMAT_RGBA8, data))
	return noise_tile


## Supersample before refraction. Thin windows and stars stay resolved
## when an oblique ray or a dolly stretches them across several pixels.
## The camera and all layer bounds remain in the original world units.
func on_resized() -> void:
	if mirage_material == null:
		return
	var extent := size.max(Vector2.ONE)
	var unit := minf(extent.y, extent.x * 0.92)
	var center := lerpf(0.52, 0.60, smoothstep(0.67, 1.6, extent.aspect()))
	var origin := Vector2(roundf(center * extent.x), roundf(0.635 * extent.y))
	var margin := ceili(0.096 * unit)
	negative.size = Vector2i(extent.ceil()).max(Vector2i(2, 2))
	var span := Vector2(ceilf(extent.x) + 2 * margin, origin.y + margin)
	var scale_factor := clampf(SKY_LIMIT / maxf(span.x, span.y), 1.0, SKY_SCALE)
	horizon.size = Vector2i((span * scale_factor).ceil()).max(Vector2i(2, 2))
	var bounds := Vector4(-origin.x - margin, span.y, span.x, span.y) / unit
	scatter_material.set_shader_parameter("sky_scale", scale_factor)
	grains.set_shader_parameter("surface_size", Vector2(horizon.size))
	grains.set_shader_parameter("sky_bounds", bounds)
	dust.multimesh.custom_aabb = AABB(Vector3.ZERO, Vector3(horizon.size.x, horizon.size.y, 1.0))
	for layer in layers:
		layer.set_shader_parameter("sky_bounds", bounds)
	for layer: ShaderMaterial in [ray_material, film_material, mirage_material]:
		layer.set_shader_parameter("resolution", extent)
		layer.set_shader_parameter("projection", Vector3(origin.x, origin.y, unit))
	refresh_sky()
	pass


func on_theme_changed() -> void:
	mirage_material.set_shader_parameter("paper", Colors.app_background)
	for layer in layers:
		layer.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	on_theme_color_changed()
	pass


func on_theme_color_changed() -> void:
	var accent := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	sky_material.set_shader_parameter("accent", accent)
	ray_material.set_shader_parameter("accent", accent)
	refresh_sky()
	pass


func fade_in_seconds() -> float:
	return 0.62


func fade_out_seconds() -> float:
	return 0.55


func on_agent_start(_session_id: int) -> void:
	running = true
	if not visible:
		reveal = 0.0
		elapsed = 0.0
		solar_time = 0.0
		flow_phase = 0.0
		rise_phase = 0.0
		inversion_phase = 0.0
		mirage_strength = 0.0
		flow_strength = 0.0
		radiance = 0.0
		suspension = 0.0
	fronts.clear()
	target_mirage = 0.32
	target_flow = 0.15
	field_energy = 0.65
	apply_shader_state()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	running = false
	if is_user_stop(error_message):
		return
	var failed := StringUtils.is_not_blank(error_message)
	launch_front(-0.07, 1.0, failed)
	if is_inside_tree():
		await get_tree().create_timer(CLOSE_SECONDS).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	target_mirage = combine_energy(target_mirage, 0.30)
	field_energy = combine_energy(field_energy, 0.45)
	pass


func on_turn_end(_session_id: int) -> void:
	target_mirage *= 0.5
	target_flow *= 0.5
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length(), 0.012, 0.075, 0.24)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_mirage = combine_energy(target_mirage, energy)
	else:
		target_flow = combine_energy(target_flow, energy)
	field_energy = combine_energy(field_energy, energy * 0.55)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	field_energy = combine_energy(field_energy, 0.38)
	target_mirage *= 0.4
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	field_energy = combine_energy(field_energy, 0.24)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	launch_front(tool_anchor(tool_name).x - 0.5, 0.78, false)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	launch_front(tool_anchor(tool_name).x - 0.5, 1.0 if result.is_error else 0.52, result.is_error)
	pass


## A result adds a second front without moving or restarting the first one.
func launch_front(origin: float, strength: float, failed: bool) -> void:
	if fronts.size() == FRONT_COUNT:
		fronts.remove_at(0)
	fronts.append(Vector4(origin, 0.0, strength, float(failed)))
	field_energy = combine_energy(field_energy, strength)
	pass


func _process(delta: float) -> void:
	if mirage_is_idle():
		return
	step_mirage_field(delta)
	apply_shader_state()
	pass


## Integrate exponential follow against a linearly decaying target. When
## the pulse runs out halfway through a frame, only the free tail remains.
static func follow_pulse(current: float, target: float, decay: float, rate: float, dt: float) -> float:
	var active := minf(dt, target / decay)
	var lag := decay / rate
	var end := target - decay * active + lag + (current - target - lag) * exp(-rate * active)
	return maxf(0.0, end * exp(-rate * (dt - active)))


## Integrate a filtered, linearly decaying source over a frame. The two
## phases carry the air upwards and across the image at independent speeds.
static func pulse_area(start: float, end: float, target: float, decay: float, dt: float) -> float:
	var active := minf(dt, target / decay)
	return active * (target - 0.5 * decay * active) + (start - end) / RESPONSE_RATE


## Integrating the same velocity over a whole step and a short shutter
## interval keeps optical motion blur independent of the display rate.
static func air_travel(dt: float, heat: float, wind: float) -> Vector2:
	return Vector2(0.36 * dt + 1.55 * wind, 0.78 * dt + 0.86 * heat + 0.22 * wind)


func step_mirage_field(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.1)
	# Distortion responds first. A second, slower response lifts the city.
	# Decompose the two filters so the result does not depend on frame rate.
	var previous_heat := mirage_strength
	var ratio := LIFT_RATE / RESPONSE_RATE
	var slow := lerpf(suspension, mirage_strength, ratio)
	slow = follow_pulse(slow, target_mirage, HEAT_DECAY, LIFT_RATE, dt)
	mirage_strength = follow_pulse(mirage_strength, target_mirage, HEAT_DECAY, RESPONSE_RATE, dt)
	suspension = clampf((slow - ratio * mirage_strength) / (1.0 - ratio), 0.0, 1.0)
	radiance = follow_pulse(radiance, field_energy, LIGHT_DECAY, RESPONSE_RATE, dt)
	var previous_wind := flow_strength
	flow_strength = follow_pulse(flow_strength, target_flow, WIND_DECAY, RESPONSE_RATE, dt)
	var rise := pulse_area(previous_heat, mirage_strength, target_mirage, HEAT_DECAY, dt)
	var drift := pulse_area(previous_wind, flow_strength, target_flow, WIND_DECAY, dt)
	target_mirage = move_toward(target_mirage, 0.0, dt * HEAT_DECAY)
	target_flow = move_toward(target_flow, 0.0, dt * WIND_DECAY)
	field_energy = move_toward(field_energy, 0.0, dt * LIGHT_DECAY)
	if running:
		reveal = minf(1.0, reveal + dt / 1.04)
	else:
		reveal = maxf(0.0, reveal - dt / (CLOSE_SECONDS + fade_out_seconds()))
	if not mirage_is_idle():
		elapsed += dt
		solar_time = fposmod(solar_time + dt, ORBIT_SECONDS)
		var travel := air_travel(dt, rise, drift)
		flow_phase += travel.x
		rise_phase += travel.y
		inversion_phase += dt + 0.12 * rise + 0.08 * drift
	for i in range(fronts.size() - 1, -1, -1):
		var front := fronts[i]
		front.y += dt / FRONT_SECONDS
		if front.y >= 1.0:
			fronts.remove_at(i)
		else:
			fronts[i] = front
	pass


func mirage_is_idle() -> bool:
	if running or reveal > 0.0 or not fronts.is_empty():
		return false
	var targets := maxf(maxf(target_flow, target_mirage), maxf(field_energy, suspension))
	return maxf(targets, maxf(maxf(flow_strength, mirage_strength), radiance)) < IDLE_EPSILON


## The sun and moon move independently of the wind. A run always opens at
## golden hour. The orbital wrap is continuous, including the light velocity.
static func sun_and_moon(seconds: float) -> Vector4:
	var angle := TAU * seconds / ORBIT_SECONDS
	var x := sin(angle)
	var y := cos(angle)
	return Vector4(-0.097 + 0.10 * x, -0.020 + 0.177 * y, -0.187 - 0.077 * x, -0.064 - 0.262 * y)


## Slow, irregular inversions sweep across the skyline. Drive their
## passage from the integrated heat and wind, separately from the orbit.
static func inversion_state(time: float) -> Vector2:
	var phase := 0.574 * time - PI + 0.33 * sin(time * 0.378 + 0.45) + 0.147 * sin(time * 0.758 - 1.35)
	var depth := 0.862 + 0.138 * cos(0.48 * time - 2.5)
	return Vector2(fposmod(phase, TAU), depth)


## Camera offsets are in units of the distant image plane. Perspective
## makes the near ridge travel faster. No transform is applied to the UI.
static func camera_path(seconds: float) -> Vector3:
	var travel := 1.0 - exp(-0.31 * seconds)
	var zoom := 1.0 + 0.063 * travel + 0.044 * (1.0 - cos(0.35 * seconds)) + 0.036 * (1.0 - cos(0.147 * seconds))
	var pan := 0.041 * sin(0.214 * seconds) + 0.01 * sin(0.405 * seconds)
	var rise := 0.089 * (1.0 - 1.0 / zoom) + 0.008 * sin(0.278 * seconds)
	return Vector3(pan, rise, zoom)


func apply_shader_state() -> void:
	if mirage_material == null:
		return
	var inversion := inversion_state(inversion_phase)
	ray_material.set_shader_parameter("lantern", traveller.pose(elapsed, flow_phase, inversion))
	ship.pose(elapsed, flow_phase, flow_strength)
	var midnight := solar_time - ORBIT_SECONDS * 0.5
	sky_material.set_shader_parameter("midnight", midnight)
	ray_material.set_shader_parameter("midnight", midnight)
	var orbit := sun_and_moon(solar_time)
	var speed := air_travel(1.0, mirage_strength, flow_strength)
	var shutter := Vector4(1.0, -speed.x, speed.y, 1.0 / FRONT_SECONDS) * SHUTTER_SECONDS
	ray_material.set_shader_parameter("shutter", shutter)
	var camera := camera_path(elapsed)
	var night := 1.0 - smoothstep(-0.16, 0.054, orbit.y)
	for layer in layers:
		layer.set_shader_parameter("orbit", orbit)
		layer.set_shader_parameter("night", night)
		layer.set_shader_parameter("clock", Vector3(elapsed, -flow_phase, reveal))
		layer.set_shader_parameter("rise", rise_phase)
		layer.set_shader_parameter("duct", inversion)
		layer.set_shader_parameter("camera", camera)
		layer.set_shader_parameter("activity", Vector3(mirage_strength, flow_strength, radiance))
		layer.set_shader_parameter("suspension", suspension)
	refresh_sky()
	dust.multimesh.visible_instance_count = fronts.size() * GRAINS_PER_FRONT
	ray_material.set_shader_parameter("front_count", fronts.size())
	if not fronts.is_empty():
		ray_material.set_shader_parameter("fronts", fronts)
		grains.set_shader_parameter("fronts", fronts)
	pass
