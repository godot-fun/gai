class_name NeuralAurora
extends VisualEffect

## One clock for live agent events and another for the evolving silhouettes.
## All rendering stays in AuroraField, including the tool label and the final release.
const AuroraField := preload("res://agent/views/visuals/neural_aurora/AuroraField.gd")
const AuroraScore := preload("res://agent/views/visuals/neural_aurora/AuroraScore.gd")
const COMPLETE_SECONDS := 2.0
const MIN_TOOL_PLAY_SECONDS := 1.05
const TOOL_RESULT_HOLD_SECONDS := 0.82
const FAILURE_REVEAL_SECONDS := 0.78
const OUTPUT_PULSE_INTERVAL := 0.84
const REVERSAL_RATE := 4.0

var field: AuroraField
var score := AuroraScore.new()
var tool_label: Label
var label_font := FontVariation.new()
var label_in_core := false
var label_opacity := 0.0
var age := 0.0
var flow_time := 0.0
var direction := 1.0
var target_direction := 1.0
var energy := 0.0
var target_energy := 0.0
var detail := 0.0
var target_detail := 0.0
var output_pulse := 0.0
var output_pulse_cooldown := 0.0
var tool_pulse := 0.0
var tool_angle := 0.0
var success_pulse := 0.0
var failure_pulse := 0.0
var failure_progress := 0.0

## The same call ID can occur in two sessions. Keep only a success/failure flag
## on the originating call so queued visuals never retain tool text or image payloads.
var pending_tool_calls: Array[Dictionary] = []
var playing_tool: Dictionary = {}
var tool_play_seconds := 0.0
var tool_result_hold_seconds := 0.0
var completion := 0.0
var completing := false
var generation := 0


func _ready() -> void:
	super._ready()
	field = AuroraField.new()
	add_child(field)
	sync_palette()
	label_font.base_font = Fonts.semibold()
	label_font.spacing_glyph = Typography.letter_spacing_xs
	tool_label = Label.new()
	tool_label.add_theme_font_override("font", label_font)
	tool_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tool_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tool_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tool_label.clip_text = true
	tool_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	field.caption.add_child(tool_label)
	pass


func fade_in_seconds() -> float:
	return 0.42


func fade_out_seconds() -> float:
	return 0.25


func sync_palette() -> void:
	var accent := VisualColor.neon_color(ThemeColor.accent_theme_color())
	field.sync_palette(accent, VisualColor.neon_color(Colors.success), VisualColor.neon_color(Colors.error), ThemeColor.is_light_theme())
	pass


func on_theme_changed() -> void:
	sync_palette()
	refresh_label()
	pass


func on_theme_color_changed() -> void:
	on_theme_changed()
	pass


func on_resized() -> void:
	refresh_label()
	pass


## Replace the miniature galaxy with a legible tool name. Long identifiers get a
## separate caption above the orbit instead of squeezing the type down to fit.
func refresh_label() -> void:
	if tool_label == null or not tool_label.is_inside_tree() or playing_tool.is_empty():
		return
	var span := minf(size.x, size.y)
	var pixels := clampi(roundi(span * 0.019), Typography.label_medium, Typography.title_large)
	tool_label.add_theme_font_size_override("font_size", pixels)
	var width := label_font.get_string_size(tool_label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, pixels).x + Margin.ma_2
	label_in_core = width < span * 0.19 and span > ControlSize.image_md
	var step_y := roundf(minf(1.52 * pixels, span * 0.046))
	var height := maxf(ControlSize.md, label_font.get_height(pixels))
	var available := clampf(size.x - Margin.ma_8, 2.0, AuroraField.MAX_EDGE)
	tool_label.size = Vector2(minf(width, available), height).ceil()
	var center := size * 0.5
	if not label_in_core:
		center.y = minf(Margin.ma_8 + height * 0.5, center.y)
		step_y = 0.0
	tool_label.add_theme_constant_override("outline_size", ControlSize.border_sm)
	tool_label.add_theme_color_override("font_outline_color", Colors.app_background)
	var color := ThemeColor.accent_theme_color()
	if tool_result_hold_seconds > 0.0:
		color = Colors.success if success_pulse > 0.0 else Colors.error
	tool_label.add_theme_color_override("font_color", VisualColor.appearance_color(color).lerp(Colors.primary_text, 0.33))
	field.draw_caption(tool_label.size, center, step_y)
	pass


func on_agent_start(session_id: int) -> void:
	# VisualControl can reuse this instance during a queued result, collapse or fade.
	generation += 1
	completing = false
	if completion >= 0.5:
		age = 0.0
		completion = 0.0
		energy = 0.0
		detail = 0.0
	if age == 0.0:
		# A new request in the same chat gets a new order. Early restarts keep moving.
		score.begin(session_id ^ Time.get_ticks_usec())
	clear_tools()
	output_pulse = 0.0
	output_pulse_cooldown = 0.0
	target_energy = 0.72
	target_detail = 0.18
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var run := generation
	var stopped := is_user_stop(error_message)
	var failed := not stopped and StringUtils.is_not_blank(error_message)
	if stopped:
		clear_tools()
	else:
		if not playing_tool.is_empty() and not playing_tool.has("failed"):
			playing_tool["failed"] = failed
		for call_info: Dictionary in pending_tool_calls:
			if not call_info.has("failed"):
				call_info["failed"] = failed
	if not is_inside_tree() or not visible:
		return
	while generation == run and visible and not playing_tool.is_empty():
		await get_tree().process_frame
	if generation != run or not visible:
		return
	if failed:
		failure_pulse = 1.0
		failure_progress = 0.0
	completing = true
	while generation == run and visible and completion < 1.0:
		await get_tree().process_frame
	pass


func on_session_detached(session_id: int) -> void:
	for i in range(pending_tool_calls.size() - 1, -1, -1):
		if pending_tool_calls[i]["session"] == session_id:
			pending_tool_calls.remove_at(i)
	if not playing_tool.is_empty() and playing_tool["session"] == session_id:
		reset_playing_tool()
		start_next_tool()
	pass


func on_turn_start(_session_id: int) -> void:
	target_direction *= -1.0
	target_energy = 0.82
	pass


func on_turn_end(_session_id: int) -> void:
	target_detail = minf(target_detail, 0.42)
	pass


func on_message_update(_session_id: int, _chunk: String, stream_kind: String) -> void:
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_energy = 1.0
		target_detail = 1.0
	else:
		if output_pulse_cooldown <= 0.0:
			output_pulse = 1.0
			output_pulse_cooldown = OUTPUT_PULSE_INTERVAL
		target_energy = maxf(target_energy, 0.78)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_detail = 0.38
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	pending_tool_calls.append({"session": session_id, "id": tool_call_id, "name": tool_name})
	start_next_tool()
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if not playing_tool.is_empty() and playing_tool["session"] == session_id and playing_tool["id"] == tool_call_id:
		playing_tool["failed"] = result.is_error
		return
	for call_info: Dictionary in pending_tool_calls:
		if call_info["session"] == session_id and call_info["id"] == tool_call_id:
			call_info["failed"] = result.is_error
			return
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	advance_flow(delta)
	advance_output_pulse(delta)
	advance_failure(delta)
	advance_tool_timeline(delta)
	if completing:
		completion = minf(completion + delta / COMPLETE_SECONDS, 1.0)
	else:
		completion = move_toward(completion, 0.0, delta)
	set_shader_parameters()
	pass


## Integrate the exponential velocity exactly, including the frame where it crosses
## zero. The arc length during a turn reversal stays the same at 30, 60 and 120 Hz.
func advance_flow(delta: float) -> void:
	score.advance(delta)
	age += delta
	energy = lerpf(energy, target_energy, 1.0 - exp(-delta * 2.5))
	detail = lerpf(detail, target_detail, 1.0 - exp(-delta * 3.5))
	var last_direction := direction
	direction = lerpf(direction, target_direction, 1.0 - exp(-delta * REVERSAL_RATE))
	flow_time += target_direction * delta + (last_direction - direction) / REVERSAL_RATE
	pass


func advance_output_pulse(delta: float) -> void:
	output_pulse_cooldown = maxf(0.0, output_pulse_cooldown - delta)
	output_pulse = output_pulse_cooldown / OUTPUT_PULSE_INTERVAL
	pass


func advance_failure(delta: float) -> void:
	if failure_pulse > 0.0:
		failure_progress = minf(failure_progress + delta / FAILURE_REVEAL_SECONDS, 1.0)
		if failure_progress >= 1.0:
			failure_pulse = 0.0
	pass


func advance_tool_timeline(delta: float) -> void:
	if tool_result_hold_seconds > 0.0:
		tool_result_hold_seconds = maxf(0.0, tool_result_hold_seconds - delta)
		if success_pulse > 0.0:
			success_pulse = tool_result_hold_seconds / TOOL_RESULT_HOLD_SECONDS
		label_opacity = smoothstep(0.0, 0.18, tool_result_hold_seconds)
		if tool_result_hold_seconds <= 0.0:
			reset_playing_tool()
			start_next_tool()
		return
	if playing_tool.is_empty():
		return
	tool_play_seconds += delta
	tool_pulse = clampf(tool_play_seconds / MIN_TOOL_PLAY_SECONDS, 0.01, 1.0)
	label_opacity = smoothstep(0.0, 0.17, tool_play_seconds) * smoothstep(0.21, 0.56, age)
	if tool_pulse >= 1.0 and playing_tool.has("failed"):
		complete_playing_tool(playing_tool["failed"])
	pass


func reset_playing_tool() -> void:
	playing_tool.clear()
	tool_play_seconds = 0.0
	tool_result_hold_seconds = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	failure_progress = 0.0
	label_opacity = 0.0
	pass


func clear_tools() -> void:
	pending_tool_calls.clear()
	reset_playing_tool()
	pass


func start_next_tool() -> void:
	if not playing_tool.is_empty() or pending_tool_calls.is_empty():
		return
	playing_tool = pending_tool_calls.pop_front()
	var tool_name := String(playing_tool["name"])
	tool_pulse = 0.01
	tool_angle = angle_for_text(tool_name)
	tool_label.text = ToolVisualDisplay.upper_name(tool_name).replace("\n", " ").replace("\r", " ")
	refresh_label()
	target_energy = 1.0
	pass


func complete_playing_tool(failed: bool) -> void:
	tool_pulse = 0.0
	if failed:
		failure_pulse = 1.0
		failure_progress = 0.0
	else:
		success_pulse = 1.0
	tool_result_hold_seconds = TOOL_RESULT_HOLD_SECONDS
	refresh_label()
	pass


func set_shader_parameters() -> void:
	field.set_score(score, completion)
	field.set_uniform(&"age", age)
	field.set_uniform(&"flow_time", flow_time)
	field.set_uniform(&"energy", energy)
	field.set_uniform(&"detail", detail)
	field.set_uniform(&"output_pulse", output_pulse)
	field.set_uniform(&"tool_pulse", tool_pulse)
	field.set_uniform(&"tool_angle", tool_angle)
	field.set_uniform(&"success_pulse", success_pulse)
	field.set_uniform(&"failure_progress", failure_progress)
	field.set_uniform(&"failure_pulse", failure_pulse)
	field.set_uniform(&"completion", completion)
	field.show_comet(maxf(tool_pulse, success_pulse))
	field.set_uniform(&"tool_presence", label_opacity if label_in_core else 0.0)
	field.overlay.set_shader_parameter("caption_opacity", label_opacity)
	pass


static func angle_for_text(text: String) -> float:
	return lerpf(-PI * 0.82, PI * 0.82, float(abs(text.hash()) % 1000) / 999.0)
