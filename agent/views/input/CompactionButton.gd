class_name CompactionButton
extends Control

## Context-length ring for the active session, drawn on the chat composer.
##
## Collapsed composer: the ring sits flush on the outside of the send button's rim and is display
## only ([member passive]) so the bubble keeps its own click-to-expand.
## Expanded composer: the ring sits left of the model selectors; clicking it compacts the context.
##
## Shows [member OpenAiUsage.prompt_tokens] from the last API call (input context size, not session total).
## The ring never uses the accent color: the send button next to it already owns the accent (and the
## accent is user-selectable, so a fixed hue would collide again). Below [constant THRESHOLD_WARN]
## the arc is neutral text gray over an [member Colors.outline_variant] track, then it escalates
## against [method AgentSession.get_usage_ratio], the same ratio automatic compaction compares with
## its threshold:
##
## ```
## 50% ── yellow ──► 75% ── orange ──► 90% ── red
## ```

const THRESHOLD_WARN: float = 0.50
const THRESHOLD_CAUTION: float = 0.75
const THRESHOLD_CRITICAL: float = 0.90
const SPINNER_ARC: float = PI * 1.35

var usage_ratio: float = 0.0
var usage_color: Color
var compacting: bool = false
var spinner_angle: float = 0.0
var spinner_tween: Tween = null
var hovered: bool = false
## Display only: the collapsed ring wraps the send button and must not take its clicks or hover.
var passive: bool = false


func setup() -> void:
	focus_mode = Control.FOCUS_NONE
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_theme)
	AgentEvents.events.session_selected.connect(refresh)
	AgentEvents.events.message_complete.connect(on_message_complete)
	AgentEvents.events.compaction_start.connect(on_compaction_start)
	AgentEvents.events.compaction_end.connect(on_compaction_end)
	apply_theme()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		hovered = true
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		hovered = false
		queue_redraw()
	pass


func _gui_input(event: InputEvent) -> void:
	if passive or not event is InputEventMouseButton:
		return
	var mouse := event as InputEventMouseButton
	if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
		return
	accept_event()
	if compacting:
		return
	await compact_active_session()
	pass


## A manual compaction is the only outcome announced to the user; automatic ones stay silent so a
## threshold crossing mid-run does not interrupt it.
func compact_active_session() -> void:
	var error_code := await CompactionManager.async_compact_session(AgentSessionManager.active_session_id)
	if error_code.is_empty():
		Alert.alert(I18n.t("agent.tokens.compact_success"), Colors.success)
	elif error_code == CompactionManager.ERROR_RUNNING:
		Alert.alert(I18n.t("agent.tokens.compact_running"), Colors.warning)
	elif error_code == CompactionManager.ERROR_EMPTY:
		Alert.alert(I18n.t("agent.tokens.compact_empty"), Colors.warning)
	else:
		Alert.alert(I18n.t("agent.tokens.compact_failed"), Colors.error)
	pass


## The collapsed ring only displays; the composer turns interaction on when it expands.
func set_passive(value: bool) -> void:
	if passive == value:
		return
	passive = value
	apply_interaction()
	sync_spinner()
	queue_redraw()
	pass


func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = ring_radius()
	var width: float = ring_width()
	if hovered and not compacting and not passive:
		draw_circle(center, radius + width * 0.5, hover_fill_color())
	draw_arc(center, radius, 0.0, TAU, 48, track_color(), width, true)
	if compacting and not passive:
		draw_arc(center, radius, spinner_angle, spinner_angle + SPINNER_ARC, 32, neutral_arc_color(), width, true)
		return
	if usage_ratio <= 0.0:
		return
	var start_angle: float = -PI * 0.5
	var end_angle: float = start_angle + TAU * usage_ratio
	draw_arc(center, radius, start_angle, end_angle, maxi(2, int(48.0 * usage_ratio)), usage_color, width, true)
	var cap_radius: float = width * 0.5
	draw_circle(center + Vector2.UP * radius, cap_radius, usage_color)
	draw_circle(center + Vector2(cos(end_angle), sin(end_angle)) * radius, cap_radius, usage_color)
	pass


func ring_radius() -> float:
	return minf(size.x, size.y) * 0.5 - float(Margin.ma_1)


## Stroke follows the ring's own diameter: the collapsed ring wraps the whole send button and carries
## a heavier rim, while the small expanded badge stays slim.
func ring_width() -> float:
	var weight := smoothstep(ControlSize.sm, ControlSize.lg, minf(size.x, size.y))
	return lerpf(ControlSize.border_md, ControlSize.border_lg, weight)


## Empty part of the ring: visible on the bubble surface without competing with the send button.
func track_color() -> Color:
	return Colors.outline_variant


## Below the warning threshold, and while compacting: a neutral gray that no accent can be mistaken for.
func neutral_arc_color() -> Color:
	return Colors.secondary_text


func hover_fill_color() -> Color:
	return Colors.hover(ThemeColor.demote(Colors.surface, Weights.w_3))


func on_message_complete(session_id: int, usage: OpenAiUsage) -> void:
	# A cancelled stream still emits message_complete, but its usage block is empty. Do not
	# replace the last completed request's token count with zero when the user stops a run.
	# [AgentSessionManager] stores the usage on the session before this handler runs, so the
	# refresh repaints with the request that just completed.
	if session_id == AgentSessionManager.active_session_id and usage != null and usage.has_data():
		refresh()
	pass


func refresh(_session_id: int = 0, _previous_session_id: int = 0) -> void:
	if not is_inside_tree():
		return
	apply_compacting(CompactionManager.is_compacting(AgentSessionManager.active_session_id))
	# Repaint even without a session: a theme switch recolors the track alone.
	queue_redraw()
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null:
		return
	# The arc shows the same share automatic compaction compares with its threshold, so the ring and the
	# trigger can never disagree.
	usage_ratio = session.get_usage_ratio()
	usage_color = text_color_for_ratio(usage_ratio)
	pass


func _get_tooltip(_at_position: Vector2) -> String:
	if passive:
		return ""
	if compacting:
		return I18n.t("agent.tokens.compacting")
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null:
		return ""
	var usage_tooltip := StringUtils.format(
		I18n.t("agent.tokens.tooltip"),
		int(round(usage_ratio * 100.0)),
		format_count(session.get_prompt_tokens()),
		format_count(session.usage.completion_tokens),
		format_count(session.usage.total_tokens)
	)
	if session.usage.has_cache_usage():
		usage_tooltip += "\n\n" + format_cache_usage(session.usage)
	var cost := PriceHelper.format_cost(session.model, session.usage)
	if not cost.is_empty():
		usage_tooltip += "\n\n" + StringUtils.format(I18n.t("agent.tokens.request_cost"), cost)
	var total_cost := PriceHelper.format_cost(session.model, session.total_usage)
	if not total_cost.is_empty():
		usage_tooltip += ("\n\n" if cost.is_empty() else "\n") + StringUtils.format(I18n.t("agent.tokens.total_cost"), total_cost)
	return usage_tooltip + "\n\n" + I18n.t("agent.tokens.compact_hint")


## Mouse filter and cursor follow the passive / compacting state.
func apply_interaction() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE if passive else Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW if passive or compacting else Control.CURSOR_POINTING_HAND
	if passive:
		hovered = false
	pass


## Spinner, cursor and tooltip follow [member compacting] from here, so every caller stays in sync.
func apply_compacting(value: bool) -> void:
	if compacting == value:
		return
	compacting = value
	apply_interaction()
	sync_spinner()
	queue_redraw()
	pass


## The collapsed button already shows activity. Its outer ring keeps showing token usage.
func sync_spinner() -> void:
	if compacting and not passive:
		start_spinner()
	else:
		stop_spinner()
	pass


func on_compaction_start(session_id: int) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	apply_compacting(true)
	pass


func on_compaction_end(session_id: int, _success: bool) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	apply_compacting(false)
	refresh()
	pass


func start_spinner() -> void:
	if spinner_tween != null:
		spinner_tween.kill()
	spinner_angle = 0.0
	if not is_inside_tree():
		queue_redraw()
		return
	spinner_tween = create_tween().set_loops()
	spinner_tween.tween_method(set_spinner_angle, 0.0, TAU, 0.8)
	pass


func stop_spinner() -> void:
	if spinner_tween != null:
		spinner_tween.kill()
		spinner_tween = null
	spinner_angle = 0.0
	queue_redraw()
	pass


func set_spinner_angle(angle: float) -> void:
	spinner_angle = angle
	queue_redraw()
	pass


func apply_theme() -> void:
	apply_interaction()
	refresh()
	pass


static func format_cache_usage(usage: OpenAiUsage) -> String:
	var rate := "%.2f" % (usage.get_cache_hit_rate() * 100.0)
	return StringUtils.format(I18n.t("agent.tokens.cache_usage"), rate, usage.prompt_cache_hit_tokens, usage.prompt_cache_miss_tokens)


## Compact badge text: 999 → "999", 1500 → "1.5k", 12000 → "12k", 2M+ → "2M".
static func format_count(n: int) -> String:
	if n >= 1_000_000:
		return StringUtils.format("{}M", n / 1_000_000)
	if n >= 10_000:
		return StringUtils.format("{}k", n / 1000)
	if n >= 1000:
		return StringUtils.format("{}k", snappedf(float(n) / 1000.0, 0.1))
	return str(n)


func text_color_for_ratio(ratio: float) -> Color:
	if ratio >= THRESHOLD_CRITICAL:
		return Colors.error
	if ratio >= THRESHOLD_CAUTION:
		return Colors.warning
	if ratio >= THRESHOLD_WARN:
		return Color(0.94, 0.84, 0.35) if ThemeColor.is_dark_theme() else Color("#CA8A04")
	return Colors.secondary_text
