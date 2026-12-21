class_name SolarStarfield
extends Control

## Procedural dust and pinpoints share a seamless noise texture with the planets.
## [SolarSystem] drives parallax speed and colour with agent events.

const STAR_SHADER: Shader = preload("res://agent/views/visuals/solar_system/SolarStarfield.gdshader")
const LAYER_SPEEDS := Vector3(0.022, 0.052, 0.105)
const ACTIVITY_DECAY_PER_SECOND := 0.72
const COLOR_DECAY_PER_SECOND := 0.46
const FAILURE_DECAY_PER_SECOND := 1.8
const RESPONSE_RATE := 15.0
const OFFSET_PERIOD := 4096.0


var surface: ColorRect
var star_material: ShaderMaterial
var activity: float = 0.0
var color_energy: float = 0.18
var failure_energy: float = 0.0
var running_tools: int = 0
var running: bool = false
var elapsed: float = 0.0
var layer_offsets := Vector3.ZERO
var presentation_strength: float = 1.0
var framing := false
var result_pulse := 0.0
var light_response := Vector4.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	star_material = ShaderMaterial.new()
	star_material.shader = STAR_SHADER
	star_material.set_shader_parameter("dust", preload("res://agent/views/visuals/solar_system/noises/planet_terrestrial.tres"))
	surface = ColorRect.new()
	surface.name = "SolarStarfieldSurface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.material = star_material
	add_child(surface)
	sync_palette()
	apply_presentation_strength()
	apply_shader_state()
	pass


## Use the exact camera rays for the sky as well as the solar corona. A bank
## through the plane of the rings must rotate the whole Milky Way with it.
func set_projection(frame: Basis, ndc_scale: Vector2) -> void:
	if star_material != null:
		star_material.set_shader_parameter("camera_basis", frame)
		star_material.set_shader_parameter("ndc_scale", ndc_scale)
	pass


## Pass optical coordinates in viewport fractions so the halo stays registered when
## the 3D buffer is downscaled on a high-resolution panel.
func frame_planet(camera: Camera3D, center: Vector3, radius: float, focus: float, tint: Color) -> void:
	if star_material == null:
		return
	if not framing:
		star_material.set_shader_parameter("scene_coverage", camera.get_viewport().get_texture())
	framing = true
	var screen := camera.get_viewport().get_visible_rect().size
	var uv := camera.unproject_position(center) / screen
	var offset := camera.position - center
	var r := radius / (2.0 * tan(deg_to_rad(camera.fov) * 0.5) * sqrt(offset.length_squared() - radius * radius))
	var sunlight := -center.normalized()
	var light := camera.basis.transposed() * sunlight
	var direction := Vector2(light.x, -light.y)
	var visibility := smoothstep(0.0, 0.18, direction.length())
	direction = direction.normalized()
	star_material.set_shader_parameter("framing", Vector4(uv.x, uv.y, r, focus))
	star_material.set_shader_parameter("illumination", Vector4(direction.x, direction.y, sunlight.dot(offset.normalized()), visibility))
	star_material.set_shader_parameter("limb_color", tint)
	pass


func clear_frame() -> void:
	if framing:
		framing = false
		star_material.set_shader_parameter("framing", Vector4.ZERO)
	pass


func update_resolution() -> void:
	if star_material != null:
		star_material.set_shader_parameter("resolution", size.max(Vector2.ONE))
	pass


func start_run() -> void:
	running = true
	activity = 0.2
	color_energy = 0.28
	failure_energy = 0.0
	running_tools = 0
	result_pulse = 0.0
	# Queued sessions can start mid-flight. Preserve the sky position and twinkle phase.
	apply_shader_state()
	pass


func stop_run(error_message: String) -> void:
	running = false
	running_tools = 0
	if StringUtils.is_not_blank(error_message):
		failure_energy = 1.0
	apply_shader_state()
	pass


func turn_started() -> void:
	activity = maxf(activity, 0.28)
	pass


func push_message(chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := clampf(float(chunk.length()) * 0.004, 0.02, 0.22)
	activity = minf(1.0, activity + energy)
	if stream_kind != OpenAiClient.STREAM_KIND_REASONING:
		color_energy = minf(1.0, color_energy + energy * 0.8)
	pass


func complete_message() -> void:
	activity = maxf(activity, 0.42)
	color_energy = maxf(color_energy, 0.55)
	pass


func tool_started() -> void:
	running_tools += 1
	activity = 1.0
	color_energy = 1.0
	pass


func tool_ended(failed: bool) -> void:
	running_tools = maxi(0, running_tools - 1)
	result_pulse = -1.0 if failed else 1.0
	activity = maxf(activity, 0.62)
	if failed:
		failure_energy = 1.0
	pass


func set_presentation_strength(value: float) -> void:
	presentation_strength = clampf(value, 0.0, 1.0)
	apply_presentation_strength()
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	elapsed += safe_delta
	activity = move_toward(activity, 0.08 if running else 0.0, ACTIVITY_DECAY_PER_SECOND * safe_delta)
	color_energy = move_toward(color_energy, 0.18 if running else 0.0, COLOR_DECAY_PER_SECOND * safe_delta)
	failure_energy = move_toward(failure_energy, 0.0, FAILURE_DECAY_PER_SECOND * safe_delta)
	result_pulse = move_toward(result_pulse, 0.0, 1.52 * safe_delta)
	# Ease abrupt tool and stream events into the sky and the lit limb together.
	var target := Vector4(activity, color_energy, failure_energy, result_pulse)
	light_response = light_response.lerp(target, 1.0 - exp(-RESPONSE_RATE * safe_delta))
	var speed_boost := 0.75 + light_response.x * 0.75 + minf(float(running_tools), 2.0) * 0.20
	layer_offsets += LAYER_SPEEDS * speed_boost * safe_delta
	layer_offsets = Vector3(fmod(layer_offsets.x, OFFSET_PERIOD), fmod(layer_offsets.y, OFFSET_PERIOD), fmod(layer_offsets.z, OFFSET_PERIOD))
	apply_shader_state()
	pass


func apply_shader_state() -> void:
	if star_material == null:
		return
	star_material.set_shader_parameter("layer_offsets", layer_offsets)
	star_material.set_shader_parameter("effect_state", Vector4(light_response.x, light_response.y, light_response.z, elapsed))
	star_material.set_shader_parameter("result_pulse", light_response.w)
	pass


func apply_presentation_strength() -> void:
	if star_material == null:
		return
	star_material.set_shader_parameter("presentation_strength", presentation_strength)
	pass


func sync_palette() -> void:
	if star_material == null:
		return
	star_material.set_shader_parameter("accent_color", VisualColor.appearance_color(ThemeColor.accent_theme_color()))
	star_material.set_shader_parameter("base_color", Color(0.88, 0.92, 0.96) if ThemeColor.is_dark_theme() else Colors.primary_text)
	star_material.set_shader_parameter("error_color", Colors.error)
	star_material.set_shader_parameter("success_color", Colors.success)
	star_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	pass
