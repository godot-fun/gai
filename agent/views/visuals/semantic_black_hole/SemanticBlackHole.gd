class_name SemanticBlackHole
extends VisualEffect

## Directs an accretion disk fed by chat entries, thought and tool results.
## All geometry, including the annotation anchor, uses the effect's own bounds.
const BlackHoleField := preload("res://agent/views/visuals/semantic_black_hole/BlackHoleField.gd")
const COMPLETE_SECONDS := 2.3
const INFALL_SECONDS := 3.2
const SUCCESS_RETURN_SECONDS := 1.15
const SUCCESS_ABSORB_SECONDS := 0.22
const RETURN_FADE_SECONDS := 1.0 / 6.0
const COMPLETE_LABEL_SECONDS := 0.55
const FAILED_LABEL_SECONDS := 1.0
const ECHO_COUNT := 2

enum ToolBadgeState { CONNECTING, RETURNING, COMPLETE, FAILED }
const BADGE_TEXT := [ToolVisualDisplay.RUNNING, ToolVisualDisplay.RETURNING, ToolVisualDisplay.COMPLETE, ToolVisualDisplay.FAILED]


## Keep only the identity of each in-flight call. Results can arrive out of order,
## and two sessions may reuse the same call ID.
class Invocation:
	var session: int
	var id: String
	var tool: String
	var return_time := 0.0

	func _init(session_id: int, call_id: String, tool_name: String) -> void:
		session = session_id
		id = call_id
		tool = tool_name
		pass


var field: BlackHoleField
var age := 0.0
var orbit_time := 0.0
var gravity := 0.0
var target_gravity := 0.0
var disk_energy := 0.0
var target_disk_energy := 0.0
var reasoning_density := 0.0
var target_reasoning_density := 0.0
var context_density := 0.0
var infall_progress := 1.0
var jet_energy := 0.0
var jet_hold := 0.0
var completion := 0.0
var completing := false
var ended_with_error := false
var generation := 0

var active_calls: Array[Invocation] = []
var focus: Invocation
var echoes: Array[Invocation] = []
var echo_paths := PackedVector4Array()
var wormhole_open := 0.0
var wormhole_angle := 0.0
var success_return := 0.0
var success_return_progress := 0.0
var success_absorb_time := 0.0
var failure_shock := 0.0
var tool_badge: PanelContainer
var tool_name_label: Label
var tool_status_label: Label
var tool_badge_state: ToolBadgeState = ToolBadgeState.CONNECTING
var tool_badge_alpha := 0.0
var target_tool_badge_alpha := 0.0
var tool_badge_hold_seconds := 0.0


func _ready() -> void:
	super._ready()
	field = BlackHoleField.new()
	add_child(field)
	echo_paths.resize(ECHO_COUNT)
	tool_badge = PanelContainer.new()
	tool_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tool_badge.modulate.a = 0.0
	var labels := VBoxContainer.new()
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.add_theme_constant_override("separation", Margin.ma_0)
	tool_name_label = make_label(Fonts.semibold())
	tool_status_label = make_label(Fonts.medium())
	labels.add_child(tool_name_label)
	labels.add_child(tool_status_label)
	tool_badge.add_child(labels)
	add_child(tool_badge)
	if focus != null:
		refresh_tool_text()
	pass


func make_label(font: Font) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_override("font", font)
	return label


func on_theme_changed() -> void:
	field.sync_palette()
	apply_tool_badge_style()
	pass


func on_theme_color_changed() -> void:
	on_theme_changed()
	pass


func on_resized() -> void:
	# A paused preview still needs the new projection and tool anchor.
	if is_node_ready() and is_visible_in_tree():
		set_shader_parameters()
	layout_tool_label()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh_tool_text()
	pass


func fade_in_seconds() -> float:
	return 0.45


func fade_out_seconds() -> float:
	return 0.35


func on_agent_start(_session_id: int) -> void:
	# A queued run can reuse the same instance during the previous collapse or fade.
	generation += 1
	if completion > 0.16:
		reset_motion()
	completion = 0.0
	completing = false
	ended_with_error = false
	jet_energy = 0.0
	jet_hold = 0.0
	failure_shock = 0.0
	active_calls.clear()
	echoes.clear()
	clear_focus()
	target_gravity = 0.78
	target_disk_energy = 0.52
	target_reasoning_density = 0.18
	context_density = 0.35
	infall_progress = 0.0
	pass


func reset_motion() -> void:
	age = 0.0
	orbit_time = 0.0
	gravity = 0.0
	disk_energy = 0.0
	reasoning_density = 0.0
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var run := generation
	var stopped := is_user_stop(error_message)
	ended_with_error = not stopped and StringUtils.is_not_blank(error_message)
	active_calls.clear()
	if stopped:
		clear_focus()
		echoes.clear()
		return
	# Even an immediate reply gets the opening fade. Let any incoming results
	# land before shrinking their destination. A new run cancels both waits.
	while run == generation and is_inside_tree() and visible and (age < fade_in_seconds() or has_pending_result()):
		await get_tree().process_frame
	if run != generation:
		return
	if ended_with_error:
		failure_shock = 1.0
	completing = true
	target_tool_badge_alpha = 0.0
	while run == generation and is_inside_tree() and visible and completion < 1.0:
		await get_tree().process_frame
	pass


func has_pending_result() -> bool:
	return success_return > 0.0 or not echoes.is_empty() or (tool_badge_state == ToolBadgeState.FAILED and tool_badge_hold_seconds > 0.0)


func on_session_detached(session_id: int) -> void:
	for i in range(active_calls.size() - 1, -1, -1):
		if active_calls[i].session == session_id:
			active_calls.remove_at(i)
	for i in range(echoes.size() - 1, -1, -1):
		if echoes[i].session == session_id:
			echoes.remove_at(i)
	if focus != null and focus.session == session_id:
		clear_focus()
		resume_tool()
	pass


func on_turn_start(_session_id: int) -> void:
	target_gravity = 0.9
	target_disk_energy = 0.72
	pass


func on_turn_end(_session_id: int) -> void:
	target_reasoning_density = 0.24
	pass


func on_chat_entry_add(_session_id: int, entry: ChatEntry) -> void:
	# Only the length feeds the field. No prompt, result or reasoning text goes into the atlas.
	context_density = minf(context_density + sqrt(float(entry.body.length())) / 80.0, 1.0)
	if infall_progress >= 1.0:
		infall_progress = 0.0
	pass


func on_message_update(_session_id: int, _chunk: String, stream_kind: String) -> void:
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_density = 1.0
		target_disk_energy = 1.0
		target_gravity = 1.0
	else:
		jet_hold = 0.32
		target_reasoning_density = 0.32
		target_disk_energy = maxf(target_disk_energy, 0.78)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_reasoning_density = 0.2
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if focus != null and success_return > 0.0:
		focus.return_time = success_return_progress * SUCCESS_RETURN_SECONDS + success_absorb_time
		add_echo(focus)
	var call_info := Invocation.new(session_id, tool_call_id, tool_name)
	active_calls.append(call_info)
	show_tool(call_info)
	target_disk_energy = 1.0
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	var call_info := take_call(session_id, tool_call_id)
	if call_info == null:
		if focus != null:
			return
		# An effect can see the end of a call already in progress when it was shown.
		call_info = Invocation.new(session_id, tool_call_id, tool_name)
		show_tool(call_info)
	if result.is_error:
		failure_shock = 1.0
	if focus != call_info:
		if not result.is_error:
			add_echo(call_info)
		return
	if result.is_error:
		set_tool_badge_state(ToolBadgeState.FAILED)
		tool_badge_hold_seconds = FAILED_LABEL_SECONDS
	else:
		success_return = 1.0
		success_return_progress = 0.0
		success_absorb_time = 0.0
		set_tool_badge_state(ToolBadgeState.RETURNING)
	pass


func take_call(session_id: int, tool_call_id: String) -> Invocation:
	for i in active_calls.size():
		var call_info := active_calls[i]
		if call_info.session == session_id and call_info.id == tool_call_id:
			active_calls.remove_at(i)
			return call_info
	return null


func show_tool(call_info: Invocation) -> void:
	clear_focus()
	focus = call_info
	wormhole_angle = angle_for_tool(call_info.tool)
	target_tool_badge_alpha = 1.0
	set_tool_badge_state(ToolBadgeState.CONNECTING)
	pass


func clear_focus() -> void:
	focus = null
	tool_badge_state = ToolBadgeState.CONNECTING
	success_return = 0.0
	success_return_progress = 0.0
	success_absorb_time = 0.0
	wormhole_open = 0.0
	target_tool_badge_alpha = 0.0
	tool_badge_alpha = 0.0
	tool_badge_hold_seconds = 0.0
	if tool_badge != null:
		tool_badge.modulate.a = 0.0
	pass


func resume_tool() -> void:
	if not active_calls.is_empty():
		show_tool(active_calls.back())
	pass


func _process(delta: float) -> void:
	if visible:
		advance_motion(delta)
	pass


func advance_motion(delta: float) -> void:
	age += delta
	# Integrate the exponential followers exactly, so a change of speed never
	# changes the disk phase or makes a dropped frame reverse the flow.
	var previous_disk := disk_energy
	var previous_reasoning := reasoning_density
	gravity = follow(gravity, target_gravity, delta, 2.4)
	disk_energy = follow(disk_energy, target_disk_energy, delta, 3.0)
	reasoning_density = follow(reasoning_density, target_reasoning_density, delta, 3.8)
	orbit_time += delta * (0.54 + 0.50 * target_reasoning_density + 0.25 * target_disk_energy)
	orbit_time += 0.50 * (previous_reasoning - reasoning_density) / 3.8 + 0.25 * (previous_disk - disk_energy) / 3.0
	jet_energy = follow(jet_energy, 1.0, minf(delta, jet_hold), 6.2)
	jet_energy = follow(jet_energy, 0.0, maxf(0.0, delta - jet_hold), 2.4)
	jet_hold = maxf(0.0, jet_hold - delta)
	failure_shock = move_toward(failure_shock, 0.0, delta * 1.2)
	context_density = move_toward(context_density, 0.28, delta * 0.04)
	infall_progress = minf(1.0, infall_progress + delta / INFALL_SECONDS)
	advance_tool_badge(delta)
	advance_success_return(delta)
	advance_echoes(delta)
	if completing:
		var before := completion
		completion = minf(completion + delta / COMPLETE_SECONDS, 1.0)
		orbit_time += 1.05 * (before + completion) * delta
	if field != null and field.is_visible_in_tree():
		set_shader_parameters()
	pass


func advance_tool_badge(delta: float) -> void:
	if tool_badge_hold_seconds > 0.0:
		tool_badge_hold_seconds = maxf(0.0, tool_badge_hold_seconds - delta)
		if tool_badge_hold_seconds <= 0.0:
			target_tool_badge_alpha = 0.0
			resume_tool()
	var fade_speed := 9.0 if target_tool_badge_alpha > tool_badge_alpha else 6.0
	tool_badge_alpha = follow(tool_badge_alpha, target_tool_badge_alpha, delta, fade_speed)
	wormhole_open = follow(wormhole_open, target_tool_badge_alpha, delta, fade_speed * 1.4)
	if focus != null and target_tool_badge_alpha == 0.0 and tool_badge_alpha < 0.001:
		clear_focus()
	if tool_badge != null:
		tool_badge.modulate.a = tool_badge_alpha
	pass


func advance_success_return(delta: float) -> void:
	if success_return <= 0.0:
		return
	var travel := minf(delta, (1.0 - success_return_progress) * SUCCESS_RETURN_SECONDS)
	success_return_progress = minf(success_return_progress + travel / SUCCESS_RETURN_SECONDS, 1.0)
	# Brightness is independent of travel. Hold the packet on the photon ring, then fade.
	success_absorb_time += delta - travel
	success_return = 1.0 - clampf((success_absorb_time - SUCCESS_ABSORB_SECONDS) / RETURN_FADE_SECONDS, 0.0, 1.0)
	if success_return <= 0.0 and tool_badge_state == ToolBadgeState.RETURNING:
		set_tool_badge_state(ToolBadgeState.COMPLETE)
		tool_badge_hold_seconds = COMPLETE_LABEL_SECONDS
	pass


## The last two packets can finish on their own paths while a new call owns the caption.
func add_echo(call_info: Invocation) -> void:
	if echoes.size() == ECHO_COUNT:
		echoes.pop_front()
	echoes.append(call_info)
	pass


func advance_echoes(delta: float) -> void:
	for i in range(echoes.size() - 1, -1, -1):
		var call_info := echoes[i]
		call_info.return_time += delta
		if call_info.return_time >= SUCCESS_RETURN_SECONDS + SUCCESS_ABSORB_SECONDS + RETURN_FADE_SECONDS:
			echoes.remove_at(i)
	pass


func set_tool_badge_state(state: ToolBadgeState) -> void:
	tool_badge_state = state
	refresh_tool_text()
	pass


func refresh_tool_text() -> void:
	if focus == null:
		return
	if tool_name_label != null:
		tool_name_label.text = ToolVisualDisplay.upper_name(focus.tool)
	if tool_status_label != null:
		tool_status_label.text = I18n.t(BADGE_TEXT[tool_badge_state])
	apply_tool_badge_style()
	pass


func apply_tool_badge_style() -> void:
	if tool_badge == null:
		return
	var state_color := ThemeColor.accent_theme_color()
	match tool_badge_state:
		ToolBadgeState.RETURNING, ToolBadgeState.COMPLETE:
			state_color = Colors.success
		ToolBadgeState.FAILED:
			state_color = Colors.error
	if field != null:
		field.set_uniform(&"gate_color", VisualColor.neon_color(state_color))
	var style := StyleBoxHelper.create_style_box_flat(Color(Colors.app_background, 0.76), ControlSize.radius_md, Margin.ma_2, Margin.ma_1)
	style.shadow_color = Color(Colors.app_background, 0.57)
	style.shadow_size = Margin.ma_2
	tool_badge.add_theme_stylebox_override("panel", style)
	tool_name_label.add_theme_color_override("font_color", Colors.primary_text)
	tool_status_label.add_theme_color_override("font_color", VisualColor.appearance_color(state_color).lerp(Colors.primary_text, 0.14))
	layout_tool_label()
	pass


## The two clear quadrants stay free of the bright edges of the disk in portrait
## and landscape. Only the label flips sides when it would hit the window edge.
func gate_position(angle: float) -> Vector2:
	var span := maxf(1.0, minf(size.x, size.y))
	var direction := Vector2.from_angle(angle)
	var x := (0.22 + 0.19 * absf(direction.x)) * minf(1.52, size.x / span)
	var y := (0.23 + 0.14 * absf(direction.y) * smoothstep(220.0, 460.0, size.y)) * minf(1.64, size.y / span)
	return Vector2(x, y) * signf(direction.x)


func layout_tool_label() -> void:
	if tool_badge == null or focus == null or size.x < 2.0 or size.y < 2.0:
		return
	var span := minf(size.x, size.y)
	var anchor := size * 0.5 + gate_position(wormhole_angle) * span
	var name_min := mini(Typography.label_medium, maxi(Typography.LABEL_MEDIUM, roundi(span * 0.04)))
	var status_min := mini(Typography.label_small, maxi(Typography.LABEL_SMALL, roundi(span * 0.036)))
	var name_size := clampi(roundi(span * 0.022), name_min, Typography.title_large)
	var status_size := clampi(roundi(span * 0.015), status_min, Typography.title_medium)
	tool_name_label.add_theme_font_size_override("font_size", name_size)
	tool_status_label.add_theme_font_size_override("font_size", status_size)
	var width := Fonts.semibold().get_string_size(tool_name_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
	# Reserve the longest translated status so the badge never crosses the gate mid-call.
	for key: String in BADGE_TEXT:
		width = maxf(width, Fonts.medium().get_string_size(I18n.t(key), HORIZONTAL_ALIGNMENT_LEFT, -1, status_size).x)
	var gap := 0.061 * span + Margin.ma_1
	var pad := minf(Margin.ma_3, span * 0.04)
	var room := maxf(anchor.x, size.x - anchor.x) - gap - pad
	width = clampf(ceilf(width) + Margin.ma_5, 1.0, minf(room, ControlSize.image_md))
	var to_right := anchor.x + gap + width < size.x - pad if anchor.x > size.x * 0.5 else anchor.x - gap - width < pad
	var alignment := HORIZONTAL_ALIGNMENT_LEFT if to_right else HORIZONTAL_ALIGNMENT_RIGHT
	tool_name_label.horizontal_alignment = alignment
	tool_status_label.horizontal_alignment = alignment
	tool_badge.size = Vector2(width, tool_badge.get_combined_minimum_size().y)
	var x := anchor.x + gap if to_right else anchor.x - gap - width
	var y := anchor.y - tool_badge.size.y * 0.5
	# An inward-facing label sits above or below the diagonal return stream.
	if to_right == (anchor.x < size.x * 0.5):
		y += signf(anchor.y - size.y * 0.5) * tool_badge.size.y * 0.45
	tool_badge.position = Vector2(x, clampf(y, pad, size.y - tool_badge.size.y - pad)).round()
	pass


func set_shader_parameters() -> void:
	var portrait := smoothstep(1.0, 1.65, size.y / maxf(size.x, 1.0))
	var roll := -0.26 + 0.092 * sin(age * 0.17) - 0.08 * completion - 0.83 * portrait
	var tilt := 0.21 + 0.075 * sin(age * 0.23) - 0.04 * reasoning_density
	# Swing above the disk as it contracts. Both the lensed gas and the forward
	# projection of the sparks use this camera, so the far edge unfolds with them.
	var dive := smoothstep(0.04, 0.49, completion)
	tilt = lerpf(tilt, 1.12, dive)
	roll -= 0.27 * sin(PI * dive)
	var radius := (0.035 + 0.079 * gravity) * (1.0 + 0.015 * sin(age * 1.8))
	radius *= minf(1.0, 0.71 * maxf(size.x, size.y) / maxf(1.0, minf(size.x, size.y)))
	radius *= 1.0 - 0.985 * smoothstep(0.05, 0.59, completion)
	field.set_uniform(&"age", age)
	field.set_uniform(&"orbit_time", orbit_time)
	field.set_uniform(&"axis", Vector2.from_angle(roll))
	field.set_uniform(&"inclination", tilt)
	field.set_uniform(&"horizon", radius)
	field.set_uniform(&"disk_energy", disk_energy)
	field.set_uniform(&"reasoning_density", reasoning_density)
	field.set_uniform(&"jet_energy", jet_energy)
	field.set_uniform(&"failure_shock", failure_shock)
	field.set_uniform(&"context_density", context_density)
	field.matter.set_shader_parameter("infall_progress", infall_progress)
	field.set_uniform(&"completion", completion)
	field.set_uniform(&"error_completion", 1.0 if ended_with_error else 0.0)
	field.set_uniform(&"gate", gate_position(wormhole_angle))
	field.set_uniform(&"gate_open", wormhole_open)
	field.set_uniform(&"success_return", success_return)
	field.set_uniform(&"return_progress", success_return_progress)
	update_echo_paths()
	pass


func update_echo_paths() -> void:
	# Clear the shader array once after the last echo. Avoid an array upload on idle frames.
	if echoes.is_empty() and echo_paths[0].w == 0.0:
		return
	for i in ECHO_COUNT:
		if i < echoes.size():
			var call_info := echoes[i]
			var pos := gate_position(angle_for_tool(call_info.tool))
			var elapsed := call_info.return_time
			var power := 1.0 - clampf((elapsed - SUCCESS_RETURN_SECONDS - SUCCESS_ABSORB_SECONDS) / RETURN_FADE_SECONDS, 0.0, 1.0)
			echo_paths[i] = Vector4(pos.x, pos.y, minf(1.0, elapsed / SUCCESS_RETURN_SECONDS), power)
		else:
			echo_paths[i] = Vector4.ZERO
	field.matter.set_shader_parameter("echoes", echo_paths)
	field.light.set_shader_parameter("echoes", echo_paths)
	pass


static func follow(current: float, target: float, delta: float, speed: float) -> float:
	return lerpf(current, target, 1.0 - exp(-delta * speed))


static func angle_for_tool(tool_name: String) -> float:
	var key := tool_name.hash()
	return lerpf(0.33, 1.44, float(key % 1000) / 999.0) + (PI if key % 2 == 0 else 0.0)
