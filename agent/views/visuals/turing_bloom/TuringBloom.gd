class_name TuringBloom
extends SimulationEffect

## A Gray-Scott culture grows on the folded surface of each petal. The large
## flowers last for the run. Tools open smaller buds and release their pollen
## when they finish. Only the composite touches the application canvas.
const FIELD_SHADER := preload("res://agent/views/visuals/turing_bloom/TuringBloomField.gdshader")
const DISPLAY_SHADER := preload("res://agent/views/visuals/turing_bloom/TuringBloom.gdshader")
const PETALS := preload("res://agent/views/visuals/turing_bloom/Petals.gdshader")
const FILAMENTS := preload("res://agent/views/visuals/turing_bloom/Filaments.gdshader")
const SILKS := preload("res://agent/views/visuals/turing_bloom/Silks.gdshader")
const RADIANCE := preload("res://agent/views/visuals/turing_bloom/Radiance.gdshader")
const POLLEN := preload("res://agent/views/visuals/turing_bloom/Pollen.gdshader")
const FIELD_SIZE := Vector2i(384, 384)
const PASS_COUNT := 6
const MAZE_REGIME := Vector2(0.039, 0.058)
const CORAL_REGIME := Vector2(0.0545, 0.062)
const DISSOLVE_REGIME := Vector2(0.014, 0.082)
const IDLE_GROWTH := 0.55
const SEED_COST := 0.14
const MAX_CANVAS_PIXELS := 2560 * 1440
const TOOL_RELEASE := 1.85
const END_DURATION := 1.58
const GARDEN := [
	# Center in screen UV, radius in short sides, opening delay.
	Vector4(0.904, 0.228, 0.116, 0.58),
	Vector4(0.146, 0.525, 0.201, 0.31),
	Vector4(0.739, 0.67, 0.303, 0.0),
]
const NARROW := [
	Vector4(0.818, 0.18, 0.103, 0.58),
	Vector4(0.217, 0.391, 0.174, 0.31),
	Vector4(0.653, 0.687, 0.268, 0.0),
]
# Negative space between the three perennial flowers, in wide and tall layouts.
const BUD_SITES := [
	Vector4(0.448, 0.699, 0.241, 0.72),
	Vector4(0.586, 0.358, 0.621, 0.325),
	Vector4(0.306, 0.803, 0.362, 0.194),
]
# Three permanent blooms and three tool sites, matching Bloom.gdshaderinc.
const FLOWERS := 6


class Bud extends RefCounted:
	var session: int
	var key: String
	var site: int
	var anchor: Vector2
	var age := 0.0
	var released := -1.0
	var failed := false


var pattern_mix := 0.0
var target_pattern_mix := 0.0
var dissolve := 0.0
var target_dissolve := 0.0
var stream_drive := 0.0
var seed_budget := 0.0
var pulse_age := 0.0
var vitality := 0.0
var step_size := 1.0
var pointer_uv := Vector2.INF
var breeze_strength := 0.0
var buds: Array[Bud] = []
var garden: SubViewport
var radiance := ShaderMaterial.new()
var batches: Array[MultiMeshInstance2D] = []
var blooms := PackedVector4Array()
var traits := PackedVector4Array()


func field_shader() -> Shader:
	return FIELD_SHADER


func display_shader() -> Shader:
	return DISPLAY_SHADER


func pass_kinds() -> PackedInt32Array:
	var kinds := PackedInt32Array()
	kinds.resize(PASS_COUNT)
	return kinds


func compute_field_size() -> Vector2i:
	return FIELD_SIZE


## The field is a material texture. A window resize only changes its projection.
func on_viewport_size_changed() -> void:
	pass


func _ready() -> void:
	super._ready()
	blooms.resize(FLOWERS)
	traits.resize(FLOWERS)
	garden = SubViewport.new()
	garden.name = "Flowers"
	garden.disable_3d = true
	garden.gui_disable_input = true
	garden.transparent_bg = true
	garden.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(garden)
	add_batch("Silks", SILKS, 36, Vector2i(88, 1))
	add_batch("Petals", PETALS, 30, Vector2i(48, 32))
	add_batch("Stamens", FILAMENTS, 164, Vector2i(18, 1))
	add_batch("Pollen", POLLEN, 392, Vector2i.ONE)
	radiance.shader = RADIANCE
	var glow := ColorRect.new()
	glow.name = "Radiance"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.material = radiance
	garden.add_child(glow)
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display_material.set_shader_parameter("garden", garden.get_texture())
	visibility_changed.connect(on_visibility_changed)
	on_visibility_changed()
	update_theme_presentation()
	pass


## The vertex shaders place and bend the same unit grid for each instance.
func add_batch(label: String, shader: Shader, count: int, segments: Vector2i) -> void:
	var grid := QuadMesh.new()
	grid.subdivide_width = segments.x - 1
	grid.subdivide_depth = segments.y - 1
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.mesh = grid
	mesh.instance_count = FLOWERS * count
	for i in mesh.instance_count:
		mesh.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var surface := ShaderMaterial.new()
	surface.shader = shader
	surface.set_shader_parameter("field_tex", chain.get_texture())
	var batch := MultiMeshInstance2D.new()
	batch.name = label
	batch.material = surface
	batch.multimesh = mesh
	garden.add_child(batch)
	batches.append(batch)
	pass


## VisualLayer retains a hidden effect until the next session. Release the
## large color and glow buffers as soon as the fade is over.
func on_visibility_changed() -> void:
	set_process(is_visible_in_tree())
	if is_visible_in_tree():
		on_resized()
	else:
		chain.set_running(false)
		garden.render_target_update_mode = SubViewport.UPDATE_DISABLED
		garden.size = Vector2i(2, 2)
	pass


func on_resized() -> void:
	if garden == null or not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		return
	var scale_factor := minf(1.35, sqrt(float(MAX_CANVAS_PIXELS) / (size.x * size.y)))
	garden.size = Vector2i(size * scale_factor).maxi(2)
	for batch in batches:
		batch.multimesh.custom_aabb = AABB(Vector3.ZERO, Vector3(garden.size.x, garden.size.y, 1.0))
	pass


func on_agent_start(session_id: int) -> void:
	super.on_agent_start(session_id)
	buds.clear()
	pattern_mix = 0.0
	target_pattern_mix = 0.0
	dissolve = 0.0
	target_dissolve = 0.0
	stream_drive = 0.0
	seed_budget = 0.0
	pulse_age = 0.0
	vitality = 0.0
	pointer_uv = Vector2.INF
	breeze_strength = 0.0
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	target_dissolve = 1.0
	seed_budget = 0.0
	if is_user_stop(error_message):
		activity_floor = 0.0
		return
	pulse_age = 0.0
	await super.on_agent_end(session_id, error_message)
	pass


func on_turn_start(_session_id: int) -> void:
	pulse_age = 0.0
	queue_impulse(Vector2(randf_range(0.2, 0.8), randf_range(0.3, 0.7)), 0.024, 1.0)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length())
	stream_drive = combine_energy(stream_drive, energy * 5.0)
	seed_budget = minf(seed_budget + energy, 3.0 * SEED_COST)
	target_pattern_mix = 0.0 if stream_kind == OpenAiClient.STREAM_KIND_REASONING else 1.0
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pulse_age = 0.0
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var available := range(BUD_SITES.size())
	for current in buds:
		if current.session == session_id and current.key == tool_call_id:
			return
		available.erase(current.site)
	if available.is_empty():
		# Reuse the oldest fading blossom before evicting a live one.
		var oldest := buds[0]
		for current in buds:
			if current.released > oldest.released:
				oldest = current
		available.append(oldest.site)
		buds.erase(oldest)
	var bud := Bud.new()
	bud.session = session_id
	bud.key = tool_call_id
	bud.anchor = tool_anchor(tool_name)
	bud.site = available[absi(tool_name.hash()) % available.size()]
	buds.append(bud)
	queue_impulse(bud.anchor, 0.024, 1.0)
	stream_drive = combine_energy(stream_drive, 0.5)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	for bud in buds:
		if bud.session == session_id and bud.key == tool_call_id and bud.released < 0.0:
			bud.released = 0.0
			bud.failed = result.is_error
			break
	if result.is_error:
		failure_tint = 1.0
	else:
		queue_impulse(tool_anchor(tool_name), 0.038, 1.0)
		pulse_age = 0.0
	pass


func on_session_detached(session_id: int) -> void:
	for bud in buds:
		if bud.session == session_id and bud.released < 0.0:
			bud.released = 0.0
	pass


func step_field(delta: float) -> void:
	pattern_mix = lerpf(pattern_mix, target_pattern_mix, 1.0 - exp(-delta * 2.1))
	dissolve = move_toward(dissolve, target_dissolve, delta / END_DURATION)
	stream_drive = move_toward(stream_drive, 0.0, 0.38 * delta)
	vitality = lerpf(vitality, stream_drive, 1.0 - exp(-delta * 7.0))
	pulse_age += delta
	if is_inside_tree() and size.x > 0.0 and size.y > 0.0:
		follow_pointer(get_local_mouse_position() / size, delta)
	# Keep chemistry independent of refresh rate without taking unstable steps.
	step_size = minf(1.0, current_growth() * delta * 48.0)
	if seed_budget >= SEED_COST:
		seed_budget -= SEED_COST
		queue_impulse(Vector2(randf_range(0.15, 0.85), randf_range(0.15, 0.85)), 0.016, 1.0)
	for i in range(buds.size() - 1, -1, -1):
		var bud := buds[i]
		bud.age += delta
		if bud.released >= 0.0:
			bud.released += delta
			if bud.released >= TOOL_RELEASE:
				buds.remove_at(i)
	pass


## The lag behind a moving pointer measures the gust. Reading its position
## here leaves all mouse events available to the underlying controls.
func follow_pointer(uv: Vector2, delta: float) -> void:
	if not pointer_uv.is_finite():
		pointer_uv = uv
	var distance := ((uv - pointer_uv) * size).length() / maxf(1.0, minf(size.x, size.y))
	var speed := smoothstep(0.002, 0.078, distance)
	var rate := 12.0 if speed > breeze_strength else 3.8
	breeze_strength = lerpf(breeze_strength, speed, 1.0 - exp(-delta * rate))
	pointer_uv = pointer_uv.lerp(uv, 1.0 - exp(-delta * 16.0))
	pass


func current_regime() -> Vector2:
	return regime_for(pattern_mix, dissolve)


func current_growth() -> float:
	return lerpf(IDLE_GROWTH, 1.0, stream_drive)


func place_flowers() -> void:
	var frame := Vector2(garden.size)
	var unit := minf(frame.x, frame.y)
	var wide := smoothstep(0.96, 1.68, frame.aspect())
	for i in GARDEN.size():
		var spec: Vector4 = NARROW[i].lerp(GARDEN[i], wide)
		var pos := Vector2(spec.x, spec.y) * frame
		blooms[i] = Vector4(pos.x, pos.y, spec.z * unit, field_time - spec.w)
	traits[0] = Vector4(2.71, -1.32, 0.94, 0.0)
	traits[1] = Vector4(5.51, 0.79, 0.71, 0.0)
	traits[2] = Vector4(0.8, -0.57, 0.42, 0.0)
	for i in buds.size():
		var bud := buds[i]
		var site: Vector4 = BUD_SITES[bud.site]
		var pos := Vector2(site.z, site.w).lerp(Vector2(site.x, site.y), wide) * frame
		var release := maxf(0.0, bud.released / TOOL_RELEASE)
		blooms[i + GARDEN.size()] = Vector4(pos.x, pos.y, unit * lerpf(0.091, 0.112, wide), bud.age * 2.15)
		traits[i + GARDEN.size()] = Vector4(bud.anchor.y * 12.0, (0.5 - pos.x / frame.x) * 3.1, 0.43, -release if bud.failed else release)
	pass


## Use the actual control transforms, including CanvasLayer and UI scaling.
## Bounds are the center and half-size in this effect's local coordinates.
func control_bounds(control: Control) -> Vector4:
	if control == null:
		return Vector4.ZERO
	var transform_to_local := get_global_transform_with_canvas().affine_inverse() * control.get_global_transform_with_canvas()
	var rect := transform_to_local * Rect2(Vector2.ZERO, control.size)
	var center := rect.get_center()
	return Vector4(center.x, center.y, rect.size.x * 0.5, rect.size.y * 0.5)


func apply_field_state() -> void:
	chain.set_param("regime", current_regime())
	chain.set_param("growth", step_size)
	place_flowers()
	var cursor := pointer_uv * Vector2(garden.size) if pointer_uv.is_finite() else Vector2.ZERO
	var breeze := Vector4(cursor.x, cursor.y, minf(garden.size.x, garden.size.y) * 0.17, breeze_strength)
	var focus := get_viewport().gui_get_focus_owner()
	var editor := focus if focus is TextEdit or focus is LineEdit else null
	display_material.set_shader_parameter("ui_size", size)
	display_material.set_shader_parameter("editor_bounds", control_bounds(editor))
	display_material.set_shader_parameter("button_bounds", control_bounds(get_viewport().gui_get_hovered_control() as BaseButton))
	for batch in batches:
		var surface := batch.material as ShaderMaterial
		var count := batch.multimesh.instance_count / FLOWERS * (GARDEN.size() + buds.size())
		if count != batch.multimesh.visible_instance_count:
			batch.multimesh.visible_instance_count = count
		surface.set_shader_parameter("blooms", blooms)
		surface.set_shader_parameter("traits", traits)
		surface.set_shader_parameter("breeze", breeze)
		surface.set_shader_parameter("field_time", field_time)
		surface.set_shader_parameter("pattern_mix", pattern_mix)
		surface.set_shader_parameter("drive", vitality)
		surface.set_shader_parameter("pulse_age", pulse_age)
		surface.set_shader_parameter("dissolve", dissolve)
	garden.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func update_theme_presentation() -> void:
	if display_material == null:
		return
	var accent := ThemeColor.accent_theme_color()
	var tint := VisualColor.appearance_color(accent, 0.0, 0.9, 1.0)
	radiance.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	display_material.set_shader_parameter("paper", Colors.app_background)
	display_material.set_shader_parameter("tissue_color", tint)
	display_material.set_shader_parameter("error_color", Colors.error)
	display_material.set_shader_parameter("light_mode", float(ThemeColor.is_light_theme()))
	for batch in batches:
		var surface := batch.material as ShaderMaterial
		surface.set_shader_parameter("tissue_color", tint)
		surface.set_shader_parameter("error_color", Colors.error)
		surface.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	pass


static func regime_for(mix_value: float, dissolve_value: float) -> Vector2:
	var living := MAZE_REGIME.lerp(CORAL_REGIME, clampf(mix_value, 0.0, 1.0))
	return living.lerp(DISSOLVE_REGIME, clampf(dissolve_value, 0.0, 1.0))
