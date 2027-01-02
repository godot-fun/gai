class_name ThermalTrace
extends VisualEffect

## Live thermography of the UI. A sharp contact layer records the changing
## pixels, while a second, slower layer carries their heat into the air.
const FIELD_SHADER := preload("ThermalTraceField.gdshader")
const TRANSPORT_SHADER := preload("ThermalTransport.gdshader")
const EXPOSURE_SHADER := preload("ThermalExposure.gdshader")
const RADIANCE_SHADER := preload("ThermalRadiance.gdshader")
const DISPLAY_SHADER := preload("ThermalTrace.gdshader")
## Matches the uniform array in ThermalTraceField.
const MAX_HOTSPOTS := 16
const MAX_GRID := 768
const COOL_DOWN := 1.24
const RESET_FRAMES := 2

var tools: Dictionary[int, Dictionary] = {}
var buffers: Array[SubViewport] = []
var meter: SubViewport
var field_buffer: SubViewport
var sensor: ShaderMaterial
var transport: ShaderMaterial
var radiance: ShaderMaterial
var display: ShaderMaterial
var hotspots := PackedVector4Array()
var hotspot_count := 0
var pointer := Vector2.INF
var previous_pointer := Vector2.INF
var contact := Vector2.ZERO
var contact_time := 1.0
var hover_allowed := true
var hovered_id := 0
var hover_heat := 0.0
var reset_frames := RESET_FRAMES
var seconds := 0.0
var strength := 0.0
var stream_drive := 0.0
var response := 0.0
var failure_tint := 0.0
var settling := false
var remaining := 0.0


## Render inside out. The sensor can read last frame's heat and emitted
## color before those two targets are overwritten. All feedback stays on GPU.
func _ready() -> void:
	super._ready()
	var plate := add_buffer(self, "Radiance")
	meter = add_buffer(plate, "Exposure")
	meter.size = Vector2i(2, 2)
	field_buffer = add_buffer(meter, "Heat")
	var changes := add_buffer(field_buffer, "Sense")
	sensor = add_surface(changes, FIELD_SHADER)
	sensor.set_shader_parameter("previous_frame_tex", get_viewport().get_texture())
	sensor.set_shader_parameter("plate_tex", plate.get_texture())
	sensor.set_shader_parameter("state_tex", field_buffer.get_texture())
	transport = add_surface(field_buffer, TRANSPORT_SHADER)
	transport.set_shader_parameter("deposits", changes.get_texture())
	var exposure := add_surface(meter, EXPOSURE_SHADER)
	exposure.set_shader_parameter("field_tex", field_buffer.get_texture())
	radiance = add_surface(plate, RADIANCE_SHADER)
	radiance.set_shader_parameter("meter_tex", meter.get_texture())
	radiance.set_shader_parameter("field_tex", field_buffer.get_texture())
	var snapshot := BackBufferCopy.new()
	snapshot.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(snapshot)
	display = add_surface(self, DISPLAY_SHADER)
	display.set_shader_parameter("plate_tex", plate.get_texture())
	on_resized()
	on_theme_changed()
	visibility_changed.connect(update_processing)
	update_processing()
	pass


func add_buffer(parent: Node, title: String) -> SubViewport:
	var buffer := SubViewport.new()
	buffer.name = title
	buffer.disable_3d = true
	buffer.use_hdr_2d = true
	buffer.transparent_bg = true
	buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(buffer)
	buffers.append(buffer)
	return buffer


func add_surface(parent: Node, shader: Shader) -> ShaderMaterial:
	var surface := ColorRect.new()
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	surface.material = shader_material
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return shader_material


func on_resized() -> void:
	# At half resolution the four sensor taps cover a complete 2×2 block.
	# Cap the simulation only. Text stays at native scale.
	var downscale := maxf(2.0, maxf(size.x, size.y) / MAX_GRID)
	var resolution := Vector2i((size / downscale).ceil()).maxi(16).mini(MAX_GRID)
	for buffer in buffers:
		if buffer != meter:
			buffer.size = resolution
	reset_frames = RESET_FRAMES
	clear_pointer()
	pass


func on_theme_changed() -> void:
	for shader: ShaderMaterial in [sensor, radiance, display]:
		shader.set_shader_parameter("daylight", ThemeColor.is_light_theme())
	reset_frames = RESET_FRAMES
	pass


func update_processing() -> void:
	var live := is_visible_in_tree() and strength > 0.0
	set_process(live)
	set_process_input(live and not settling)
	for buffer in buffers:
		buffer.render_target_update_mode = SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	if not live:
		clear_pointer()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		hover_allowed = false
		clear_pointer()
	elif what == NOTIFICATION_WM_MOUSE_ENTER or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		hover_allowed = true
	pass


func clear_pointer() -> void:
	pointer = Vector2.INF
	previous_pointer = Vector2.INF
	hovered_id = 0
	hover_heat = 0.0
	pass


func _input(event: InputEvent) -> void:
	if not event is InputEventMouse or size.x < 1.0 or size.y < 1.0:
		return
	var point := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	hover_allowed = Rect2(Vector2.ZERO, size).has_point(point)
	if not hover_allowed:
		clear_pointer()
		return
	pointer = point / size
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		add_hotspot(pointer, 0.014, 0.22)
	pass


## Query the GUI after input dispatch. The hovered control can change under a
## stationary cursor when the page scrolls or a session row is replaced.
func hovered_button() -> BaseButton:
	if settling or not hover_allowed or size.x <= 0.0 or size.y <= 0.0:
		return null
	var control := get_viewport().gui_get_hovered_control()
	while control != null and not control is BaseButton:
		control = control.get_parent_control()
	var button := control as BaseButton
	if button == null or button.disabled or not button.is_visible_in_tree():
		return null
	return button


## Clip to scroll containers in the same coordinate space as the heat field.
func button_rect(button: BaseButton) -> Rect2:
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var rect := (to_local * button.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, button.size)
	var parent := button.get_parent_control()
	while parent != null:
		if parent.clip_contents:
			var clip := (to_local * parent.get_global_transform_with_canvas()) * Rect2(Vector2.ZERO, parent.size)
			rect = rect.intersection(clip)
		parent = parent.get_parent_control()
	return rect.intersection(Rect2(Vector2.ZERO, size))


func update_hover(dt: float) -> void:
	var button := hovered_button()
	var rect := button_rect(button) if button != null else Rect2()
	var id := button.get_instance_id() if rect.has_area() else 0
	if id != hovered_id:
		hovered_id = id
		hover_heat = 0.0
	if hovered_id != 0:
		var center := rect.get_center() / size
		var half := rect.size * 0.5 / size
		sensor.set_shader_parameter("button_uv", Vector4(center.x, center.y, half.x, half.y))
		# Briefly crossing a row of buttons leaves a cooler print than resting on one.
		hover_heat = minf(1.0, hover_heat + dt * 10.0)
	sensor.set_shader_parameter("button_heat", hover_heat)
	pass


## Keep the trail faint in open space and let buttons supply their own heat.
func update_stroke(dt: float) -> void:
	var energy := 0.0
	if not settling and hovered_id == 0 and pointer.is_finite() and previous_pointer.is_finite() and pointer != previous_pointer:
		var distance := ((pointer - previous_pointer) * size).length() / maxf(size.y, 1.0)
		if distance < 0.35:
			var speed := smoothstep(0.0, 1.35, distance / maxf(dt, 0.001))
			energy = lerpf(0.025, 0.072, speed)
			sensor.set_shader_parameter("stroke_width", lerpf(0.004, 0.007, speed))
			sensor.set_shader_parameter("stroke", Vector4(previous_pointer.x, previous_pointer.y, pointer.x, pointer.y))
	sensor.set_shader_parameter("stroke_heat", energy)
	previous_pointer = pointer
	pass


func _process(delta: float) -> void:
	var dt := minf(delta, 0.067)
	seconds += dt
	stream_drive = move_toward(stream_drive, 0.0, 0.6 * dt)
	response *= exp(-2.25 * dt)
	failure_tint = move_toward(failure_tint, 0.0, 0.86 * dt)
	sensor.set_shader_parameter("previous_strength", strength * modulate.a)
	if settling:
		remaining = maxf(0.0, remaining - dt)
		strength = smoothstep(0.0, COOL_DOWN, remaining)
		if remaining == 0.0:
			update_processing()
	else:
		strength = move_toward(strength, 1.0, 5.0 * dt)
	display.set_shader_parameter("strength", strength)
	transport.set_shader_parameter("dt", dt)
	transport.set_shader_parameter("seconds", seconds)
	transport.set_shader_parameter("cooling", 2.35 if settling else 1.0)
	radiance.set_shader_parameter("seconds", seconds)
	radiance.set_shader_parameter("response", maxf(response, stream_drive))
	radiance.set_shader_parameter("failure", failure_tint)
	update_sensor(dt)
	pass


## Seed both history textures before consuming any queued event.
func update_sensor(dt: float) -> void:
	sensor.set_shader_parameter("seconds", seconds)
	sensor.set_shader_parameter("dt", dt)
	sensor.set_shader_parameter("sensitivity", 0.0 if settling else current_sensitivity())
	sensor.set_shader_parameter("reset", reset_frames > 0)
	if reset_frames == 0:
		warm_tools(dt)
	sensor.set_shader_parameter("hotspot_count", 0 if reset_frames > 0 else hotspot_count)
	sensor.set_shader_parameter("contact", Vector3(contact.x, contact.y, contact_time))
	contact_time = minf(1.0, contact_time + dt * 1.42)
	update_hover(dt)
	update_stroke(dt)
	if reset_frames > 0:
		reset_frames -= 1
	elif hotspot_count > 0:
		sensor.set_shader_parameter("hotspots", hotspots)
		hotspot_count = 0
	pass


func add_hotspot(pos: Vector2, radius: float, heat: float) -> void:
	if hotspot_count >= MAX_HOTSPOTS or radius <= 0.0:
		return
	if hotspots.is_empty():
		hotspots.resize(MAX_HOTSPOTS)
	hotspots[hotspot_count] = Vector4(pos.x, pos.y, radius, heat)
	hotspot_count += 1
	pass


func emit_contact(pos: Vector2, radius: float, heat_amount: float) -> void:
	add_hotspot(pos, radius, heat_amount)
	contact = pos
	contact_time = 0.0
	pass


## A running tool supplies heat per second, not per rendered frame. Independent
## session maps allow concurrent calls with the same ID to finish separately.
func warm_tools(dt: float) -> void:
	for session_id: int in tools:
		var calls: Dictionary = tools[session_id]
		for id: String in calls:
			if hotspot_count >= MAX_HOTSPOTS:
				return
			var source: Vector3 = calls[id]
			var wave := 0.5 + 0.5 * cos((seconds - source.z) * 5.3)
			add_hotspot(Vector2(source.x, source.y), lerpf(0.034, 0.014, wave), (0.6 + 2.4 * wave) * dt)
	pass


func on_session_detached(session_id: int) -> void:
	tools.erase(session_id)
	pass


func on_agent_start(_session_id: int) -> void:
	tools.clear()
	contact_time = 1.0
	hotspot_count = 0
	failure_tint = 0.0
	settling = false
	stream_drive = 0.0
	response = 0.0
	clear_pointer()
	# A new run may interrupt a fade. Carry over its field and ramp back
	# from the opacity actually shown, without a second acquisition scan.
	if is_visible_in_tree() and strength * modulate.a > 0.0:
		strength *= modulate.a
	else:
		reset_frames = RESET_FRAMES
		strength = 1.0
		seconds = 0.0
	if is_node_ready():
		update_processing()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	tools.clear()
	settling = true
	remaining = COOL_DOWN
	set_process_input(false)
	if is_user_stop(error_message):
		return
	if not error_message.strip_edges().is_empty():
		failure_tint = 1.0
		add_hotspot(Vector2(0.5, 0.5), 0.145, 1.2)
	if is_visible_in_tree():
		await get_tree().create_timer(COOL_DOWN - fade_out_seconds(), false).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	response = 1.0
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if not chunk.is_empty():
		stream_drive = combine_energy(stream_drive, stream_energy_for_length(chunk.length()) * 4.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	response = 0.72
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var anchor := tool_anchor(tool_name)
	if not tools.has(session_id):
		tools[session_id] = {}
	tools[session_id][tool_call_id] = Vector3(anchor.x, anchor.y, seconds)
	emit_contact(anchor, 0.041, 1.25)
	response = 0.85
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	if tools.has(session_id):
		tools[session_id].erase(tool_call_id)
		if tools[session_id].is_empty():
			tools.erase(session_id)
	if result.is_error:
		failure_tint = 1.0
		emit_contact(tool_anchor(tool_name), 0.082, 1.6)
	else:
		add_hotspot(tool_anchor(tool_name), 0.032, 0.88)
	pass


func current_sensitivity() -> float:
	return lerpf(3.5, 6.5, stream_drive)
