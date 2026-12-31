class_name HeatMirage
extends VisualEffect

## A sunlit city hangs above a layer of hot air. Reasoning lifts the inversion,
## answers carry it downwind and tool calls launch local pressure fronts.

const MIRAGE_SHADER := preload("res://agent/views/visuals/heat_mirage/HeatMirage.gdshader")
const MirageCity := preload("res://agent/views/visuals/heat_mirage/MirageCity.gd")
const Wayfarer := preload("res://agent/views/visuals/heat_mirage/Wayfarer.gd")
const FRONT_SECONDS := 1.65
const CLOSE_SECONDS := 1.05
const FRONT_COUNT := 3
const IDLE_EPSILON := 0.001

static var noise_tile: ImageTexture

var screen_rect: ColorRect
var mirage_material: ShaderMaterial
var traveller: Wayfarer
var running := false
var reveal := 0.0
var elapsed := 0.0
var flow_phase := 0.0
var mirage_strength := 0.0
var flow_strength := 0.0
var target_mirage := 0.0
var target_flow := 0.0
var field_energy := 0.0
var radiance := 0.0
var fronts := PackedVector4Array()


func _ready() -> void:
	super._ready()
	mirage_material = ShaderMaterial.new()
	mirage_material.shader = MIRAGE_SHADER
	mirage_material.set_shader_parameter("city", MirageCity.bake(self))
	traveller = Wayfarer.new()
	mirage_material.set_shader_parameter("wayfarer", traveller.setup(self))
	mirage_material.set_shader_parameter("turbulence", turbulence_texture())
	screen_rect = ColorRect.new()
	screen_rect.name = "HeatMirageSurface"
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


func sync_processing() -> void:
	set_process(is_visible_in_tree())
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


func on_resized() -> void:
	if mirage_material != null:
		mirage_material.set_shader_parameter("resolution", size.max(Vector2.ONE))
	pass


func on_theme_changed() -> void:
	mirage_material.set_shader_parameter("paper", Colors.app_background)
	mirage_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	on_theme_color_changed()
	pass


func on_theme_color_changed() -> void:
	mirage_material.set_shader_parameter("accent", VisualColor.appearance_color(ThemeColor.accent_theme_color()))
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
		flow_phase = 0.0
		mirage_strength = 0.0
		flow_strength = 0.0
		radiance = 0.0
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


func step_mirage_field(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.1)
	var follow := 1.0 - exp(-dt * 5.2)
	mirage_strength = lerpf(mirage_strength, target_mirage, follow)
	flow_strength = lerpf(flow_strength, target_flow, follow)
	radiance = lerpf(radiance, field_energy, follow)
	target_mirage = move_toward(target_mirage, 0.0, dt * 0.53)
	target_flow = move_toward(target_flow, 0.0, dt * 0.65)
	field_energy = move_toward(field_energy, 0.0, dt * 0.62)
	if running:
		reveal = minf(1.0, reveal + dt / 1.04)
	else:
		reveal = maxf(0.0, reveal - dt / (CLOSE_SECONDS + fade_out_seconds()))
	if not mirage_is_idle():
		elapsed += dt
		flow_phase += dt * (0.36 + 1.55 * flow_strength)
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
	var targets := maxf(maxf(target_flow, target_mirage), field_energy)
	return maxf(targets, maxf(maxf(flow_strength, mirage_strength), radiance)) < IDLE_EPSILON


func apply_shader_state() -> void:
	if mirage_material == null:
		return
	traveller.pose(elapsed, flow_phase)
	mirage_material.set_shader_parameter("clock", Vector3(elapsed, -flow_phase, reveal))
	mirage_material.set_shader_parameter("activity", Vector3(mirage_strength, flow_strength, radiance))
	mirage_material.set_shader_parameter("front_count", fronts.size())
	if not fronts.is_empty():
		mirage_material.set_shader_parameter("fronts", fronts)
	pass
