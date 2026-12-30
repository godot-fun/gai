@abstract
class_name VisualEffect
extends Control

## [VisualControl] shares one effect across all running sessions. Use session_id to identify
## the source of each event.
##
## Only [VisualControl] and [VisualEffect] may subscribe to AgentEvents. Effect subclasses and
## their child nodes must never connect to AgentEvents directly. Override only the on_* hooks
## provided here. Ignore all other events, including session_selected and chat_input_height_changed.
##
## Switching chats must leave the animation running. Size the effect from its own rect and
## keep its layout and clipping stable when the chat input grows or shrinks.
##
## Effects draw above the UI by default. Keep unused areas transparent and let input pass through.
## Let [VisualControl] size the root. Preserve inherited alpha in the final draw so
## [method set_visual_visible] can fade the effect. Neon and ink colors live on [VisualColor].

var fade_tween: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	AgentEvents.events.theme_changed.connect(on_theme_changed)
	AgentEvents.events.theme_color_changed.connect(on_theme_color_changed)
	resized.connect(on_resized)
	pass


func on_theme_changed() -> void:
	pass


func on_theme_color_changed() -> void:
	pass


func on_resized() -> void:
	pass


## [VisualControl] calls this before mounting the effect to choose its draw order.
## Return [code]false[/code] to draw behind the UI. Foreground effects use the default.
## Effects that sample the UI must stay in front and handle blending in their own
## shader using [code]hint_screen_texture[/code]. No separate blend layer is needed.
func is_overlay() -> bool:
	return true


func fade_in_seconds() -> float:
	return 0.3


func fade_out_seconds() -> float:
	return 0.4


func set_visual_visible(should_show: bool, animated: bool) -> void:
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	if should_show:
		visible = true
		modulate.a = 0.0 if animated else 1.0
		if animated:
			fade_tween = create_tween()
			fade_tween.tween_property(self, "modulate:a", 1.0, fade_in_seconds())
		return
	if not animated:
		visible = false
		modulate.a = 1.0
		return
	fade_tween = create_tween()
	fade_tween.tween_property(self, "modulate:a", 0.0, fade_out_seconds())
	fade_tween.tween_callback(func() -> void:
		visible = false
		modulate.a = 1.0
	)
	pass


func draw_centered_text(pos: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, pos - Vector2(width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	pass


## Regular polygon in local draw space. [param rotation] is the first vertex angle in radians.
static func polygon_points(center: Vector2, radius: float, sides: int, base_rotation: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(sides):
		points.append(center + Vector2.from_angle(base_rotation + float(index) * TAU / float(sides)) * radius)
	return points


## Combine two normalized contributions without exceeding full intensity.
static func combine_energy(current: float, incoming: float) -> float:
	var safe_current := clampf(current, 0.0, 1.0)
	var safe_incoming := clampf(incoming, 0.0, 1.0)
	return 1.0 - (1.0 - safe_current) * (1.0 - safe_incoming)


## Map a streamed text chunk to a bounded animation impulse.
static func stream_energy_for_length(length: int, gain: float = 0.0018, minimum: float = 0.004, maximum: float = 0.045) -> float:
	return clampf(float(length) * gain, minimum, maximum)


## Stable screen UV for a tool name, kept clear of the toolbar and window edges.
static func tool_anchor(tool_name: String) -> Vector2:
	var hash_value := absi(tool_name.hash())
	var x := 0.18 + float(hash_value % 1000) / 1000.0 * 0.64
	var y := 0.26 + float((hash_value / 1000) % 1000) / 1000.0 * 0.5
	return Vector2(x, y)


func on_agent_start(_session_id: int) -> void:
	pass


## AgentLoop distinguishes its three cancellation points by the number of dots.
## Only these markers indicate a user stop. Other messages are diagnostics.
static func is_user_stop(message: String) -> bool:
	return message.strip_edges() in ["Stop.", "Stop..", "Stop..."]


## Drop state for one stopped session while other sessions keep the effect alive.
func on_session_detached(_session_id: int) -> void:
	pass


## May also fire when a queued item is withdrawn or consumed.
func on_session_queue_changed(_session_id: int) -> void:
	pass


## Runs the effect's optional completion animation before [VisualControl] fades it out.
func on_agent_end(_session_id: int, _error_message: String) -> void:
	pass


func on_turn_start(_session_id: int) -> void:
	pass


func on_turn_end(_session_id: int) -> void:
	pass


func on_message_update(_session_id: int, _chunk: String, _stream_kind: String) -> void:
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	pass
