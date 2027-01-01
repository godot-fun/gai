class_name InterfaceDelamination
extends VisualEffect

## Explode the interface along its drawing order. All four planes share one
## perspective camera and register at the original screen coordinates at rest.

const ContentLayers := preload("ContentLayers.gd")
const DELAMINATION_SHADER := preload("InterfaceDelamination.gdshader")
const RELEASE_SECONDS := 1.05
const STOP_SECONDS := 0.38
const MAX_LIFT_SPEED := 1.08
const CAMERA_DISTANCE := 4.4
const CORNERS := [Vector3(-0.5, -0.5, 1.0), Vector3(0.5, -0.5, 1.0), Vector3(0.5, 0.5, 1.0), Vector3(-0.5, 0.5, 1.0)]

var screen_rect: ColorRect
var snapshot: BackBufferCopy
var delamination_material: ShaderMaterial
var content: ContentLayers
var delamination_energy := 0.0
var layer_separation := 0.0
var separation_velocity := 0.0
var phase := 0.0
var sweep := 1.0
var pointer_uv := Vector2(0.5, 0.5)
var pointer_weight := 0.0
var tilt := Vector2.ZERO
var hold_time := 0.0
var dragging := false
var forwarding := false
var running := false
var release_time := 0.0
var release_duration := 0.0
var release_from := 0.0
var back_map := Basis.IDENTITY
var panel_map := Basis.IDENTITY
var text_map := Basis.IDENTITY
var icon_map := Basis.IDENTITY
var drag_map := Basis.IDENTITY


func _ready() -> void:
	super._ready()
	delamination_material = ShaderMaterial.new()
	delamination_material.shader = DELAMINATION_SHADER
	content = ContentLayers.new()
	add_child(content)
	content.bind(delamination_material)
	sync_palette()
	# An earlier screen-reading material may have captured the viewport
	# before the toolbar, transcript or composer finished drawing.
	snapshot = BackBufferCopy.new()
	snapshot.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(snapshot)
	screen_rect = ColorRect.new()
	screen_rect.name = "InterfaceDelaminationSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen_rect.material = delamination_material
	add_child(screen_rect)
	screen_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visibility_changed.connect(sync_visibility)
	apply_shader_state()
	pass


func sync_visibility() -> void:
	snapshot.visible = screen_rect.visible
	content.set_active(is_visible_in_tree() and screen_rect.visible)
	if not is_visible_in_tree():
		content.release_buffers()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	content.invalidate()
	delamination_material.set_shader_parameter("paper", Colors.app_background)
	delamination_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	delamination_material.set_shader_parameter("tint", VisualColor.appearance_color(accent, 0.0, 0.76))
	delamination_material.set_shader_parameter("secondary", VisualColor.appearance_color(accent, 0.19, 0.68))
	delamination_material.set_shader_parameter("pearl", VisualColor.appearance_color(accent, -0.10, 0.42, 0.64))
	pass


func fade_in_seconds() -> float:
	return 0.12


func fade_out_seconds() -> float:
	return 0.08


func on_agent_start(_session_id: int) -> void:
	# A queued run can catch the interface partway through its return.
	running = true
	release_time = 0.0
	dragging = false
	if layer_separation == 0.0:
		phase = 0.0
		sweep = 1.0
	pulse(0.78)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	begin_release(STOP_SECONDS if is_user_stop(error_message) else RELEASE_SECONDS)
	while release_time > 0.0 and layer_separation > 0.0 and is_visible_in_tree():
		if not is_processing() or not can_process() or is_zero_approx(Engine.time_scale):
			step_delamination(release_duration)
			apply_shader_state()
			break
		await get_tree().process_frame
	pass


func begin_release(duration: float) -> void:
	running = false
	dragging = false
	hold_time = 0.0
	release_duration = duration
	release_time = release_duration
	release_from = layer_separation
	separation_velocity = 0.0
	delamination_energy = 0.0
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if not chunk.is_empty():
		pulse(stream_energy_for_length(chunk.length(), 0.0015, 0.003, 0.038))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pulse(0.52)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	pulse(0.96)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	pulse(1.0 if result.is_error else 0.68)
	pass


## Prefer projected ink over a button face, just like the fragment shader.
## Lock the chosen plane while dragging, even across transparent areas.
func projection_at(uv: Vector2) -> Basis:
	var lettering := project_point(text_map, uv) * size
	if ContentLayers.contains(content.ink_areas, lettering) and not ContentLayers.contains(content.icon_areas, lettering):
		return text_map
	if ContentLayers.contains(content.icon_areas, project_point(icon_map, uv) * size):
		return icon_map
	return panel_map


func _input(event: InputEvent) -> void:
	if forwarding or not is_visible_in_tree() or not event is InputEventMouse or size.x <= 0.0 or size.y <= 0.0:
		return
	var canvas := get_global_transform_with_canvas()
	var local: Vector2 = canvas.affine_inverse() * event.position
	var held := dragging
	if running and event is InputEventMouseMotion:
		pointer_uv = (local / size).clamp(Vector2.ZERO, Vector2.ONE)
		pointer_weight = 1.0
		dragging = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed
	if not screen_rect.visible:
		return
	content.refresh()
	var mapping := drag_map if held else projection_at(local / size)
	if dragging and not held:
		drag_map = mapping
	# Changing the original event in place leaves the GUI hit test at its
	# old position. Forward one localized copy and consume the original.
	var mapped := project_point(mapping, local / size)
	var translated := event.duplicate() as InputEventMouse
	translated.position = canvas * (mapped * size)
	translated.global_position = translated.position
	if translated is InputEventMouseMotion:
		var previous: Vector2 = canvas.affine_inverse() * (event.position - event.relative)
		translated.relative = translated.position - canvas * (project_point(mapping, previous / size) * size)
	var viewport := get_viewport()
	forwarding = true
	viewport.push_input(translated, true)
	forwarding = false
	viewport.set_input_as_handled()
	pass


func _process(delta: float) -> void:
	if not visible or (dragging and running):
		return
	step_delamination(delta)
	apply_shader_state()
	pass


func pulse(strength: float) -> void:
	delamination_energy = combine_energy(delamination_energy, strength)
	if strength >= 0.5:
		hold_time = maxf(hold_time, 1.45 + strength * 0.82)
		if sweep >= 1.0:
			sweep = -1.0
	pass


## Integrate the spring in bounded substeps, including on slow frames. Closing
## follows a fixed envelope so stopping never waits for another energy pulse.
func step_delamination(delta: float) -> void:
	tilt = tilt.lerp((Vector2.ONE - 2.0 * pointer_uv) * pointer_weight, 1.0 - exp(-delta * 6.5))
	pointer_weight = move_toward(pointer_weight, 0.0, delta * 0.42)
	sweep = minf(1.0, sweep + delta * 1.34)
	if release_time > 0.0:
		phase = fposmod(phase + delta * 0.62, TAU)
		release_time = maxf(0.0, release_time - delta)
		layer_separation = release_from * smoothstep(0.0, release_duration, release_time)
		return
	var remaining := minf(delta, 0.5)
	while remaining > 0.0:
		var dt := minf(remaining, 1.0 / 120.0)
		remaining -= dt
		phase = fposmod(phase + dt * (0.62 + delamination_energy * 0.65), TAU)
		hold_time = maxf(0.0, hold_time - dt)
		var target := maxf(smoothstep(0.0, 0.62, hold_time), smoothstep(0.12, 0.85, delamination_energy))
		var acceleration := (target - layer_separation) * 40.0 - separation_velocity * 12.6
		# Limit the middle of the stroke so each release is visible before
		# the next one starts, without losing the soft landing at either end.
		separation_velocity = clampf(separation_velocity + acceleration * dt, -MAX_LIFT_SPEED, MAX_LIFT_SPEED)
		layer_separation = clampf(layer_separation + separation_velocity * dt, 0.0, 1.0)
		delamination_energy = maxf(0.0, delamination_energy * exp(-0.86 * dt) - 0.028 * dt)
	pass


## Each column maps a centered screen coordinate (u, v, 1) into homogeneous
## camera space. Fitting the union of the projected corners keeps even the
## farthest sheet inside the viewport, including on portrait displays.
func project_stack(opening: float, aspect: float) -> void:
	var pitch := maxf(0.25, 0.34 + 0.072 * cos(phase) + tilt.y * 0.17)
	var yaw := -maxf(0.32, 0.55 + 0.095 * sin(phase) + tilt.x * 0.26)
	var angles := Vector3(pitch, yaw, -0.116)
	var rotation := Basis.from_euler(angles * opening)
	var extent := Vector2(aspect, 1.0) / maxf(1.0, aspect)
	var span := minf(extent.x, extent.y)
	# Compensate for foreshortening when the pointer turns the stack
	# towards the viewer, especially across a wide window.
	var normal := Basis.from_euler(angles).z
	var travel := (Vector2(normal.x, normal.y) / extent).length() * span
	var depth := clampf(0.152 / travel, 0.42, 0.60) * span
	var x := rotation.x * extent.x
	# The text gap opens first. Each successive lift carries every plane
	# above it, keeping the untouched planes coincident until their turn.
	var text := smoothstep(0.0, 0.52, opening)
	var icons := smoothstep(0.24, 0.81, opening)
	var panels := smoothstep(0.56, 1.0, opening)
	var offsets := [panels + icons * 0.5, icons * 0.5, -icons * 0.5, -icons * 0.5 - text]
	var bend := sin(PI * icons) * 0.5
	var hinges := [sin(PI * panels) + bend, bend, -bend, -bend - sin(PI * text)]
	var maps: Array[Basis] = []
	var bounds := Rect2()
	for index in offsets.size():
		# Lift the bottom edge first. The hinge flattens at both ends of
		# the stroke, and the pitch is limited so the planes cannot cross.
		var hinge: float = hinges[index] * 0.19 * span / extent.y
		var y := (rotation.y * cos(hinge) + rotation.z * sin(hinge)) * extent.y
		var offset: Vector3 = rotation.z * (depth * offsets[index])
		offset.z += CAMERA_DISTANCE
		var projection := Basis(x, y, offset)
		maps.append(projection)
		for corner: Vector3 in CORNERS:
			var point := projection * corner
			bounds = bounds.expand(Vector2(point.x, point.y) / point.z)

	var scale := minf(extent.x / bounds.size.x, extent.y / bounds.size.y) * (1.0 - 0.075 * opening)
	var center := bounds.get_center()
	var camera := Basis(Vector3(extent.x / scale, 0.0, 0.0), Vector3(0.0, extent.y / scale, 0.0), Vector3(center.x, center.y, 1.0))
	back_map = maps[0].inverse() * camera
	panel_map = maps[1].inverse() * camera
	icon_map = maps[2].inverse() * camera
	text_map = maps[3].inverse() * camera
	pass


static func project_point(projection: Basis, uv: Vector2) -> Vector2:
	var point := projection * Vector3(uv.x - 0.5, uv.y - 0.5, 1.0)
	return Vector2(point.x, point.y) / point.z + Vector2(0.5, 0.5)


func apply_shader_state() -> void:
	var opening := smoothstep(0.025, 1.0, layer_separation)
	screen_rect.visible = opening > 0.0 and size.x > 0.0 and size.y > 0.0
	sync_visibility()
	if not screen_rect.visible:
		return
	project_stack(opening, size.x / size.y)
	delamination_material.set_shader_parameter("back_map", back_map)
	delamination_material.set_shader_parameter("panel_map", panel_map)
	delamination_material.set_shader_parameter("icon_map", icon_map)
	delamination_material.set_shader_parameter("text_map", text_map)
	delamination_material.set_shader_parameter("clear_color", RenderingServer.get_default_clear_color())
	delamination_material.set_shader_parameter("opening", opening)
	delamination_material.set_shader_parameter("sweep", sweep)
	pass
