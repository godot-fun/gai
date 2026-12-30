class_name SandDunes
extends VisualEffect

## An eclipse above the dunes. Streaming text feeds the wind and a tool launch
## leaves a short meteor trail. The terrain and its sun shadows are baked once.
const DUNES_SHADER: Shader = preload("res://agent/views/visuals/sand_dunes/SandDunes.gdshader")
const TERRAIN_SHADER: Shader = preload("res://agent/views/visuals/sand_dunes/Terrain.gdshader")
const SUNLIGHT_SHADER: Shader = preload("res://agent/views/visuals/sand_dunes/Sunlight.gdshader")
const SandWhale := preload("res://agent/views/visuals/sand_dunes/SandWhale.gd")
const TIDE_SECONDS := 36.0
const GUST_RESPONSE := 3.0
const ACTIVITY_DECAY := 1.4
const WIND_BOOST := 0.8
const HISTORY_RATE := 4.0
const HISTORY_SAMPLES := 16
const POINTER_EASE := 2.45
const START_TIME := 0.0
const OVERLAY_OPACITY := 0.76
const METEOR_SECONDS := 1.65

var whale: SandWhale
var canvas: ColorRect
var shader_material: ShaderMaterial
var pointer_target := Vector2.ZERO
var pointer := Vector2.ZERO
var elapsed := START_TIME
var gust := 0.0
var activity := 0.0
var wind_offset := 0.0
var wind_time := 0.0
var gust_history := PackedFloat32Array()
var meteor_age := METEOR_SECONDS


func _init() -> void:
	gust_history.resize(HISTORY_SAMPLES)
	pass


func _ready() -> void:
	super._ready()
	canvas = ColorRect.new()
	canvas.name = "SandDunesCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = DUNES_SHADER
	shader_material.set_shader_parameter("overlay_opacity", OVERLAY_OPACITY)
	var light_material := ShaderMaterial.new()
	light_material.shader = SUNLIGHT_SHADER
	var lighting := bake_field(self, "Sunlight", light_material)
	var terrain_material := ShaderMaterial.new()
	terrain_material.shader = TERRAIN_SHADER
	var terrain := bake_field(lighting, "SandHeight", terrain_material)
	light_material.set_shader_parameter("terrain", terrain.get_texture())
	shader_material.set_shader_parameter("terrain", terrain.get_texture())
	shader_material.set_shader_parameter("lighting", lighting.get_texture())
	whale = SandWhale.new()
	add_child(whale)
	whale.setup_starfall(terrain.get_texture())
	shader_material.set_shader_parameter("starfall", whale.stars.get_texture())
	shader_material.set_shader_parameter("whale_map", whale.get_texture())
	canvas.material = shader_material
	add_child(canvas)
	on_theme_changed()
	update_shader_size()
	update_animation()
	pass


## Nested viewports draw child first so the shadow pass sees the height data.
func bake_field(parent: Node, field_name: String, field_material: ShaderMaterial) -> SubViewport:
	var field := SubViewport.new()
	field.name = field_name
	field.disable_3d = true
	# The light map uses alpha for ambient visibility.
	field.transparent_bg = true
	field.size = Vector2i(2048, 1536)
	field.render_target_update_mode = SubViewport.UPDATE_ONCE
	parent.add_child(field)
	var quad := ColorRect.new()
	quad.material = field_material
	quad.size = field.size
	field.add_child(quad)
	return field


func on_theme_changed() -> void:
	if shader_material != null:
		shader_material.set_shader_parameter("paper", Colors.app_background)
		shader_material.set_shader_parameter("light_theme", not ThemeColor.is_dark_theme())
	pass


func on_resized() -> void:
	update_shader_size()
	if whale != null and whale.stars != null:
		update_animation()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var step := minf(delta, 0.1)
	advance_wind(step)
	meteor_age = minf(METEOR_SECONDS, meteor_age + step)
	pointer = pointer.lerp(pointer_target, 1.0 - exp(-POINTER_EASE * step))
	update_animation()
	pass


## Integrate the gust as activity falls linearly, then let it decay freely.
## Using the area under the response keeps grains on the same trajectory at
## different frame rates, including the frame when activity reaches zero.
func advance_wind(step: float) -> void:
	var active_step := minf(step, activity / ACTIVITY_DECAY)
	var remaining := maxf(0.0, activity - ACTIVITY_DECAY * step)
	var previous := gust
	if active_step > 0.0:
		var lag := ACTIVITY_DECAY / GUST_RESPONSE
		gust = remaining + lag + (previous - activity - lag) * exp(-GUST_RESPONSE * active_step)
	gust *= exp(-GUST_RESPONSE * (step - active_step))
	var area := 0.5 * (activity + remaining) * active_step
	wind_offset += WIND_BOOST * (area + (previous - gust) / GUST_RESPONSE)
	activity = remaining
	elapsed += step
	var clock := elapsed + wind_offset + 0.27 * sin(1.23 * elapsed) + 0.091 * sin(2.07 * elapsed)
	record_wind(wind_time, clock, previous)
	wind_time = clock
	pass


## Sample by distance in the moving air. Each parcel keeps its launch
## strength even when a later message changes the speed of the wind.
func record_wind(before: float, after: float, previous: float) -> void:
	var start := before * HISTORY_RATE
	var end := after * HISTORY_RATE
	for tick in range(floori(start) + 1, floori(end) + 1):
		for i in range(HISTORY_SAMPLES - 1, 0, -1):
			gust_history[i] = gust_history[i - 1]
		gust_history[0] = lerpf(previous, gust, (tick - start) / (end - start))
	pass


## Wrap while the sky is clear. Only the migration repeats. Wind history,
## orbit and camera motion continue through the quiet part of each cycle.
func update_animation() -> void:
	var phase := fposmod(elapsed + 4.0, TIDE_SECONDS) - 4.0
	var tide := smoothstep(-1.0, 6.5, phase) * (1.0 - smoothstep(17.5, 25.5, phase))
	whale.pose(phase, elapsed, pointer, maxf(size.x, 1.0) / maxf(size.y, 1.0))
	shader_material.set_shader_parameter("phase", phase)
	shader_material.set_shader_parameter("tide", tide)
	shader_material.set_shader_parameter("pointer", pointer)
	shader_material.set_shader_parameter("elapsed", elapsed)
	var speed := 1.0 + WIND_BOOST * gust + 0.27 * 1.23 * cos(1.23 * elapsed) + 0.091 * 2.07 * cos(2.07 * elapsed)
	shader_material.set_shader_parameter("wind_time", wind_time)
	shader_material.set_shader_parameter("wind_speed", speed)
	shader_material.set_shader_parameter("gust_history", gust_history)
	shader_material.set_shader_parameter("gust_grid", Vector2(HISTORY_RATE, fposmod(wind_time * HISTORY_RATE, 1.0)))
	shader_material.set_shader_parameter("gust", gust)
	shader_material.set_shader_parameter("meteor", meteor_age / METEOR_SECONDS)
	pass


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventMouseMotion:
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var local_position: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
	pointer_target = (local_position / size).clampf(0.0, 1.0) - Vector2(0.5, 0.5)
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = START_TIME
	pointer = Vector2.ZERO
	pointer_target = Vector2.ZERO
	activity = 0.0
	gust = 0.0
	wind_offset = 0.0
	wind_time = 0.0
	gust_history.fill(0.0)
	meteor_age = METEOR_SECONDS
	if shader_material != null:
		update_animation()
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if not chunk.is_empty():
		activity = 1.0
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if meteor_age >= METEOR_SECONDS:
		meteor_age = 0.0
	pass


func update_shader_size() -> void:
	if shader_material != null:
		shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	pass
