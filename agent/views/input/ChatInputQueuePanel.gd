class_name ChatInputQueuePanel
extends PanelContainer

## Floating pending messages share the composer's right edge without moving chat history.
const FADE_SECONDS := 0.25
const WIDTH_RATIO := 0.5

var scroll := ScrollContainer.new()
var rows := VBoxContainer.new()
var reveal_tween: Tween


func _init() -> void:
	name = "PendingMessages"
	z_index = 3
	visible = false
	scroll.name = "QueueScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", Margin.ma_0)
	scroll.add_child(rows)
	pass


func message_count() -> int:
	# The first row is the queue header.
	return maxi(0, rows.get_child_count() - 1)


func refresh(session: AgentSession) -> void:
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	if session == null or session.pending_messages.is_empty():
		set_open(false)
		return

	var header := ChatInputQueueRow.new()
	header.setup(
		StringUtils.format(I18n.t("agent.input.queued"), session.pending_messages.size()),
		I18n.t("agent.input.continue_queue"), true)
	if not RuntimeManager.is_running(session.id):
		header.action_pressed.connect(RuntimeManager.try_run_next_message.bind(session.id))
	else:
		header.action_button.visible = false
	rows.add_child(header)
	for queued: String in session.pending_messages:
		var row := ChatInputQueueRow.new()
		row.setup(queued.replace(FileUtils.NEWLINE_LF, " "), I18n.t("agent.input.delete_queued"), false)
		row.action_pressed.connect(AgentSessionManager.delete_pending_message.bind(session.id, queued))
		rows.add_child(row)
	apply_row_styles()
	pass


func apply_theme() -> void:
	# Keep the queue visually quieter than the composer, without stacking another floating shadow.
	var style := ChatInputTheme.build_wrap_style(true)
	style.bg_color = ThemeColor.promote(Colors.info_surface, Weights.w_2)
	style.shadow_color = Color.TRANSPARENT
	style.shadow_size = 0
	style.shadow_offset = Vector2.ZERO
	style.content_margin_left = Margin.ma_0
	style.content_margin_top = Margin.ma_1
	style.content_margin_right = Margin.ma_0
	style.content_margin_bottom = Margin.ma_1
	add_theme_stylebox_override("panel", style)
	ChatInputTheme.apply_queue_scroll(scroll)
	apply_row_styles()
	pass


func apply_row_styles() -> void:
	if rows.get_child_count() == 0:
		return
	scroll.custom_minimum_size.y = mini(rows.get_child_count(), 5) * ControlSize.lg
	var accent := ThemeColor.accent_theme_color()
	var resume_icon := ChatInputTheme.make_resume_icon(ControlSize.icon_md, accent)
	var delete_icon := ChatInputTheme.make_trash_icon(ControlSize.icon_md, accent)
	for row: ChatInputQueueRow in rows.get_children():
		row.custom_minimum_size.y = ControlSize.lg
		row.action_button.icon = resume_icon if row.header else delete_icon
		ChatInputTheme.apply_queue_action_button(row.action_button)
		row.apply_theme()
	pass


func layout(wrap_rect: Rect2, open: bool) -> void:
	if not open or message_count() == 0:
		set_open(false)
		return
	var height := minf(scroll.get_combined_minimum_size().y + Margin.ma_2, ControlSize.image_sm)
	size = Vector2(wrap_rect.size.x * WIDTH_RATIO, height)
	position = Vector2(wrap_rect.end.x - size.x, wrap_rect.position.y - size.y - Margin.ma_5)
	pivot_offset = Vector2(0.0, size.y)
	set_open(true)
	pass


## Repeated layout passes must not restart a reveal. A fold interrupts it immediately.
func set_open(open: bool) -> void:
	if visible == open:
		return
	visible = open
	if reveal_tween != null:
		reveal_tween.kill()
		reveal_tween = null
	if not open or not is_inside_tree():
		modulate.a = 1.0
		scale = Vector2.ONE
		return
	modulate.a = 0.0
	scale.y = 0.0
	reveal_tween = create_tween().set_parallel(true)
	reveal_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	reveal_tween.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)
	reveal_tween.tween_property(self, "scale:y", 1.0, FADE_SECONDS)
	pass
