class_name AgentChatInput
extends RefCounted

## Floating chat input with symmetric horizontal clearance and a fixed bottom margin:
## collapse/expand, styling, and send button.

## Expanded panel height when empty or one line (wrap grows upward from bottom).
## Cap auto-grow so long paste does not cover most of the chat area.
const EXPANDED_HEIGHT_MAX_RATIO: float = 0.55
## Bottom-up reveal duration when the queue list appears after expand settles.
const QUEUE_FADE_SECONDS: float = 0.25
## Keep the pending-message panel quieter and shorter than the composer below it.
const QUEUE_WIDTH_RATIO: float = 0.5

var input_bar: Control
var input_wrap: PanelContainer
var input_inner: Control
var input_field: CodeEdit
var send_button: Button
var actions_bar: HBoxContainer
var model_selector := ChatModelSelector.new()
var compaction_button := CompactionButton.new()
var send_effect: SendButtonEffect
var queue_panel: PanelContainer
var queue_scroll: ScrollContainer
var queue_rows: VBoxContainer
var moving_border: MovingAccentBorder
var chat_input_attachment := ChatInputAttachment.new()
var chat_completion := ChatInputCompletion.new()

var expanded: bool = false
var force_expanded: bool = false
var layout_tween: Tween
var queue_tween: Tween

## Ring offsets currently applied, in the inner bottom-right anchor space (see [method get_compaction_offsets]).
var compaction_offsets: Rect2 = Rect2()
var compaction_start_offsets: Rect2 = Rect2()
var compaction_target_offsets: Rect2 = Rect2()
var current_chat_input_height: float = 0.0


# ---------------------------------------------------------------------------
# Setup & public API
# ---------------------------------------------------------------------------

func setup(p_input_bar: Control, p_input_wrap: PanelContainer, p_input_inner: Control, p_input_field: CodeEdit, p_send_button: Button) -> void:
	input_bar = p_input_bar
	input_wrap = p_input_wrap
	input_inner = p_input_inner
	input_field = p_input_field
	send_button = p_send_button
	send_effect = SendButtonEffect.new()
	send_effect.setup(send_button)
	setup_queue_controls()
	setup_actions_bar()
	model_selector.setup(actions_bar)
	send_button.reparent(actions_bar)
	send_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	input_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)

	# Engine updates TextEdit minimum height from wrapped lines; outer wrap reads it in get_wrap_height().
	input_field.scroll_fit_content_height = true

	send_button.pressed.connect(on_input_action_pressed)
	input_field.gui_input.connect(on_field_gui_input)
	input_field.minimum_size_changed.connect(relayout_if_height_changed)
	input_field.text_changed.connect(on_field_text_changed)
	input_field.focus_entered.connect(on_field_focus_entered)
	input_field.focus_exited.connect(on_field_focus_exited)
	input_wrap.gui_input.connect(on_wrap_gui_input)
	input_bar.resized.connect(layout_bar)
	input_bar.get_window().window_input.connect(on_global_input)
	chat_input_attachment.setup(input_bar, input_field, prepare_file_drop, focus_input_field, restore_caret)
	chat_completion.setup(input_field)
	AgentEvents.events.theme_changed.connect(on_ui_theme_changed)
	AgentEvents.events.theme_color_changed.connect(on_ui_theme_changed)
	AgentEvents.events.locale_changed.connect(on_locale_changed)
	AgentEvents.events.session_selected.connect(on_session_selected)
	AgentEvents.events.session_queue_changed.connect(on_session_queue_changed)
	AgentEvents.events.chat_input_prefill.connect(on_chat_input_prefill)
	setup_moving_border()
	setup_compaction_button()
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.session_stop.connect(on_session_stop)
	AgentEvents.events.compaction_start.connect(on_compaction_changed)
	AgentEvents.events.compaction_end.connect(on_compaction_changed.unbind(1))
	apply_locale()
	apply_theme()
	refresh_from_active_session()
	pass


func setup_queue_controls() -> void:
	queue_panel = PanelContainer.new()
	queue_panel.name = "PendingMessages"
	queue_panel.z_index = 3
	queue_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	input_bar.add_child(queue_panel)
	queue_scroll = ScrollContainer.new()
	queue_scroll.name = "QueueScroll"
	queue_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	queue_panel.add_child(queue_scroll)
	queue_rows = VBoxContainer.new()
	queue_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	queue_rows.add_theme_constant_override("separation", Margin.ma_0)
	queue_scroll.add_child(queue_rows)
	pass


## Bottom row of the composer: expanded it holds the context ring, model, effort and send.
## Collapsed it keeps only the send button; the ring leaves the row and wraps the send rim.
func setup_actions_bar() -> void:
	actions_bar = HBoxContainer.new()
	actions_bar.name = "ComposerActions"
	actions_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	actions_bar.layout_mode = 1
	actions_bar.alignment = BoxContainer.ALIGNMENT_END
	actions_bar.add_theme_constant_override("separation", Margin.ma_2)
	input_inner.add_child(actions_bar)
	pass


## Collapsed, and while the expand tween is running, the ring rides on the inner bottom-right
## anchor. Settled expanded, it sits in [member actions_bar] left of the model controls.
func setup_compaction_button() -> void:
	compaction_button.name = "CompactionRing"
	compaction_button.z_index = 1
	input_inner.add_child(compaction_button)
	input_inner.move_child(compaction_button, actions_bar.get_index())
	pin_compaction_to_inner()
	compaction_button.setup()
	pass


func pin_compaction_to_inner() -> void:
	compaction_button.layout_mode = 1
	compaction_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	compaction_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	compaction_button.grow_vertical = Control.GROW_DIRECTION_BOTH
	compaction_button.custom_minimum_size = Vector2.ZERO
	compaction_button.size_flags_horizontal = Control.SIZE_FILL
	compaction_button.size_flags_vertical = Control.SIZE_FILL
	pass


func on_ui_theme_changed() -> void:
	apply_theme()
	refresh_from_active_session()
	refresh_moving_border()
	pass


## Locale copy owned by the composer: the placeholder and the collapsed tooltip.
func on_locale_changed() -> void:
	apply_locale()
	on_ui_theme_changed()
	pass


func apply_locale() -> void:
	input_field.placeholder_text = I18n.t("agent.input.placeholder")
	input_wrap.tooltip_text = "" if expanded else I18n.t("agent.input.click_to_ask")
	pass


func setup_moving_border() -> void:
	input_bar.clip_contents = false
	moving_border = MovingAccentBorder.new()
	moving_border.name = "MovingAccentBorder"
	moving_border.z_index = -1
	input_bar.add_child(moving_border)
	input_bar.move_child(moving_border, 0)
	send_button.z_index = 2
	send_button.mouse_filter = Control.MOUSE_FILTER_STOP
	layout_moving_border()
	refresh_moving_border()
	pass


func layout_moving_border() -> void:
	if moving_border == null:
		return
	var pad := Margin.ma_1
	moving_border.offset_left = input_wrap.offset_left - pad
	moving_border.offset_top = input_wrap.offset_top - pad
	moving_border.offset_right = input_wrap.offset_right + pad
	moving_border.offset_bottom = input_wrap.offset_bottom + pad
	moving_border.sync_geometry_uniforms()
	pass


func refresh_moving_border() -> void:
	if moving_border == null:
		return
	moving_border.visible = expanded
	if expanded:
		moving_border.set_corner_radius(ControlSize.radius_xxl)
		moving_border.set_highlight_strength(1.0 if input_field.has_focus() else 0.72)
	pass


func on_session_selected(_session_id: int, previous_session_id: int) -> void:
	var previous_session := AgentSessionStore.load_session(previous_session_id)
	if previous_session != null:
		previous_session.draft_text = input_field.text
	refresh_from_active_session()
	pass


func on_session_queue_changed(session_id: int) -> void:
	if AgentSessionManager.is_active(session_id):
		refresh_queue()
	pass


func on_agent_start(session_id: int) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	refresh_from_active_session()
	send_effect.begin_run()
	pass


func on_session_stop(session_id: int, error_message: String) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	var had_pilot := send_effect.mode == SendButtonEffect.Mode.RUNNING
	refresh_from_active_session()
	send_effect.finish_run(error_message, had_pilot and not expanded and get_pending_queue_count() == 0)
	pass


func on_compaction_changed(session_id: int) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	refresh_send_button()
	pass


## A deleted / reverted bubble hands its body back here so it can be edited and resent.
func on_chat_input_prefill(text: String) -> void:
	if StringUtils.is_blank(text):
		return
	input_field.text = text
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session != null:
		session.draft_text = text
	force_expanded = false
	expand_if_collapsed()
	refresh_send_button()
	# Setting .text does not emit text_changed, so ask for the (possibly capped) height by hand.
	relayout_if_height_changed()
	focus_input_field.call_deferred()
	pass


func refresh_from_active_session() -> void:
	var session: AgentSession = AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	var running: bool = RuntimeManager.is_running(AgentSessionManager.active_session_id)
	var no_history: bool = session != null and not AgentSessionManager.has_chat_history(session)
	input_field.text = session.draft_text if session != null else ""
	chat_completion.cancel()
	refresh_state(running, no_history)
	model_selector.refresh()
	layout_compaction_button()
	refresh_queue()
	relayout_if_height_changed()
	pass


func apply_theme() -> void:
	ChatInputTheme.apply_wrap(input_wrap, expanded)
	ChatInputTheme.apply_field(input_field)
	ChatInputTheme.apply_completion(input_field)
	ChatInputTheme.apply_send_button(send_button)
	send_effect.apply_theme()
	refresh_send_button()
	model_selector.apply_theme()
	apply_queue_theme()
	pass


func get_pending_queue_count() -> int:
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null:
		return 0
	return session.pending_messages.size()


## Read live runtime state for both the icon and the action. Only an expanded, empty
## composer can stop a run. A new draft always remains sendable during a run.
static func send_mode(is_expanded: bool, has_text: bool, running: bool, compacting: bool) -> SendButtonEffect.Mode:
	if not is_expanded and (running or compacting):
		return SendButtonEffect.Mode.RUNNING
	if has_text:
		return SendButtonEffect.Mode.READY
	if is_expanded and running and not compacting:
		return SendButtonEffect.Mode.STOP
	return SendButtonEffect.Mode.IDLE


func refresh_send_button() -> void:
	var id := AgentSessionManager.active_session_id
	var compacting := CompactionManager.is_compacting(id)
	var mode := send_mode(expanded, not get_trimmed_text().is_empty(), RuntimeManager.is_running(id), compacting)
	send_effect.show_mode(mode, id)
	match mode:
		SendButtonEffect.Mode.RUNNING:
			send_button.tooltip_text = I18n.t("agent.tokens.compacting") if compacting else I18n.t(ToolVisualDisplay.RUNNING)
		SendButtonEffect.Mode.STOP:
			send_button.tooltip_text = I18n.t("common.stop")
		SendButtonEffect.Mode.IDLE:
			send_button.tooltip_text = I18n.t("agent.input.click_to_ask")
		SendButtonEffect.Mode.READY:
			send_button.tooltip_text = I18n.t("agent.input.send")
	ChatInputTheme.apply_queue_badge(send_effect.queue_badge, not expanded, get_pending_queue_count())
	pass


func refresh_state(running: bool, no_history: bool = false) -> void:
	force_expanded = no_history and not running
	ChatInputTheme.apply_field(input_field)
	input_field.editable = true
	if force_expanded:
		set_expanded(true, false)
		focus_input_field.call_deferred()
	elif input_field.text.strip_edges().length() > 0 or input_field.has_focus():
		set_expanded(true, false)
	elif can_collapse():
		set_expanded(false, true)
	else:
		layout_bar()
	pass


func get_trimmed_text() -> String:
	return input_field.text.strip_edges()


func clear_text() -> void:
	input_field.text = ""
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session != null:
		session.draft_text = ""
	# Setting .text does not emit text_changed, so re-measure by hand. Deferred: a send collapses
	# right after this, and that tween should still start from the current (capped) height.
	relayout_if_height_changed.call_deferred()
	pass


## Queue list only after expand has fully settled; collapsed FAB shows the count badge alone.
func sync_queue_panel_visibility() -> void:
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	var should_show := expanded and layout_tween == null and session != null and not session.pending_messages.is_empty()
	if should_show:
		show_queue_panel()
	else:
		hide_queue_panel()
	pass


func hide_queue_panel(notify_height: bool = true) -> void:
	if queue_tween != null:
		queue_tween.kill()
		queue_tween = null
	queue_panel.visible = false
	queue_panel.modulate.a = 1.0
	queue_panel.scale = Vector2.ONE
	if notify_height:
		emit_chat_input_height()
	pass


func show_queue_panel() -> void:
	var already_shown := queue_panel.visible and queue_panel.modulate.a > 0.01
	queue_panel.visible = true
	layout_queue_panel()
	emit_chat_input_height()
	if already_shown:
		if queue_tween == null:
			queue_panel.modulate.a = 1.0
			queue_panel.scale = Vector2.ONE
		return
	if queue_tween != null:
		queue_tween.kill()
		queue_tween = null
	queue_panel.modulate.a = 0.0
	queue_panel.pivot_offset = Vector2(0.0, queue_panel.size.y)
	queue_panel.scale = Vector2(1.0, 0.0)
	if not input_bar.is_inside_tree():
		queue_panel.modulate.a = 1.0
		queue_panel.scale = Vector2.ONE
		return
	queue_tween = input_bar.create_tween().set_parallel(true)
	queue_tween.set_trans(Tween.TRANS_CUBIC)
	queue_tween.set_ease(Tween.EASE_OUT)
	queue_tween.tween_property(queue_panel, "modulate:a", 1.0, QUEUE_FADE_SECONDS)
	queue_tween.tween_property(queue_panel, "scale:y", 1.0, QUEUE_FADE_SECONDS)
	queue_tween.finished.connect(on_queue_tween_finished, CONNECT_ONE_SHOT)
	pass


func on_queue_tween_finished() -> void:
	queue_tween = null
	queue_panel.modulate.a = 1.0
	queue_panel.scale = Vector2.ONE
	pass


func refresh_queue() -> void:
	for child in queue_rows.get_children():
		queue_rows.remove_child(child)
		child.queue_free()
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null or session.pending_messages.is_empty():
		sync_queue_panel_visibility()
		refresh_send_button()
		layout_queue_panel()
		return

	queue_scroll.custom_minimum_size.y = mini(
		session.pending_messages.size() + 1, 5) * ControlSize.lg
	var header := ChatInputQueueRow.new()
	header.setup(
		StringUtils.format(I18n.t("agent.input.queued"), session.pending_messages.size()),
		I18n.t("agent.input.continue_queue"),
		ChatInputTheme.make_resume_icon(ControlSize.icon_md, ThemeColor.accent_theme_color()), true)
	if not RuntimeManager.is_running(session.id):
		header.action_pressed.connect(RuntimeManager.try_run_next_message.bind(session.id))
	else:
		header.action_button.visible = false
	queue_rows.add_child(header)
	var delete_icon := ChatInputTheme.make_trash_icon(ControlSize.icon_md, ThemeColor.accent_theme_color())
	for queued: String in session.pending_messages:
		var row := ChatInputQueueRow.new()
		row.setup(queued.replace(FileUtils.NEWLINE_LF, " "), I18n.t("agent.input.delete_queued"), delete_icon, false)
		row.action_pressed.connect(AgentSessionManager.delete_pending_message.bind(session.id, queued))
		queue_rows.add_child(row)
	apply_queue_theme()
	sync_queue_panel_visibility()
	refresh_send_button()
	layout_queue_panel.call_deferred()
	pass


func apply_queue_theme() -> void:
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
	queue_panel.add_theme_stylebox_override("panel", style)
	ChatInputTheme.apply_queue_scroll(queue_scroll)
	pass


func layout_queue_panel() -> void:
	if not queue_panel.visible:
		return
	var wrap_width := get_wrap_width(true)
	var width := wrap_width * QUEUE_WIDTH_RATIO
	var content_height := minf(queue_scroll.get_combined_minimum_size().y + Margin.ma_2, ControlSize.image_sm)
	var right := input_bar.size.x - composer_inset()
	queue_panel.position = Vector2(right - width, input_wrap.offset_top - content_height - Margin.ma_5)
	queue_panel.size = Vector2(width, content_height)
	emit_chat_input_height()
	pass


func collapse_after_send() -> void:
	input_field.release_focus()
	force_expanded = false
	set_expanded(false, true)
	pass


func on_global_input(event: InputEvent) -> void:
	if not expanded or chat_input_attachment.is_drop_focus_guarded() or model_selector.is_popup_visible():
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if not mouse.pressed or mouse.button_index != MOUSE_BUTTON_LEFT:
			return
		# Window input coordinates are not guaranteed to use the same canvas transform as
		# Control.global_rect (for example with viewport stretch/scaling). Query the mouse
		# through the control so both values are in canvas coordinates.
		if is_point_inside(input_wrap.get_global_mouse_position()):
			return
		input_field.release_focus()
		try_collapse()
	pass


# ---------------------------------------------------------------------------
# Event handlers
# ---------------------------------------------------------------------------

func on_input_action_pressed() -> void:
	var session: AgentSession = AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null:
		return
	var text := get_trimmed_text()
	var mode := send_mode(expanded, not text.is_empty(), RuntimeManager.is_running(session.id), CompactionManager.is_compacting(session.id))
	if mode == SendButtonEffect.Mode.STOP:
		RuntimeManager.request_stop(session.id)
		return
	if text.is_empty():
		expand_if_collapsed()
		focus_input_field.call_deferred()
		return
	if not ChatInputDependencyGuard.ensure_git_installed(session):
		return
	if AgentSessionManager.add_pending_message(session.id, text):
		send_effect.launch()
		clear_text()
		collapse_after_send()
	pass


## Re-layout when line count changes (typing, paste, delete). Skip during expand tween.
## While the panel is capped the field keeps the stylebox-only minimum height, so
## minimum_size_changed never fires and a big delete (or clear) would never shrink the panel.
func on_field_text_changed() -> void:
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session != null:
		session.draft_text = input_field.text
	refresh_send_button()
	await chat_completion.async_refresh()
	relayout_if_height_changed()
	# The open list re-filters once this signal returns, so fit again with the new row count.
	relayout_if_height_changed.call_deferred()
	pass


func relayout_if_height_changed() -> void:
	if not expanded:
		return
	# Let expand/collapse tweens finish; killing here often freezes the panel at ~collapsed height.
	if layout_tween != null:
		return
	if absf(wrap_offset_height() - get_wrap_height(true)) < 1.0:
		return
	layout_bar()
	pass


func on_field_gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event as InputEventKey
		if not key.pressed or key.echo:
			return
		# Escape and Enter open or close the completion list further down, so re-fit once they ran.
		relayout_if_height_changed.call_deferred()
		if key.is_action_pressed("ui_paste"):
			# The composer owns paste: it inserts files, pixels, or plain text itself, so the field
			# must not run its own paste on top.
			chat_input_attachment.paste_clipboard()
			input_field.accept_event()
			input_field.get_viewport().set_input_as_handled()
			return
		var is_enter: bool = key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER
		if not is_enter:
			is_enter = key.physical_keycode == KEY_ENTER or key.physical_keycode == KEY_KP_ENTER
		if not is_enter:
			return
		# An open `/skill` or `@file` list owns Enter: let CodeEdit confirm the highlighted option.
		if not key.shift_pressed and input_field.get_code_completion_selected_index() >= 0:
			return
		if key.shift_pressed:
			input_field.insert_text_at_caret(FileUtils.NEWLINE_LF)
			input_field.accept_event()
			input_field.get_viewport().set_input_as_handled()
			return
		on_input_action_pressed()
		input_field.accept_event()
		input_field.get_viewport().set_input_as_handled()
	pass


func prepare_file_drop() -> void:
	if layout_tween != null:
		layout_tween.kill()
		layout_tween = null
	set_expanded(true, false)
	pass


func focus_input_field() -> void:
	if not input_field.editable or not input_field.is_inside_tree():
		return
	input_field.visible = true
	var window: Window = input_field.get_window()
	if window != null:
		window.grab_focus()
	input_field.grab_click_focus()
	if not input_field.has_focus():
		input_field.grab_focus()
	restore_caret()
	pass


func on_field_focus_entered() -> void:
	if not expanded:
		set_expanded(true, true)
	elif layout_tween == null:
		layout_bar()
	refresh_moving_border()
	restore_caret()
	pass


func on_field_focus_exited() -> void:
	if chat_input_attachment.is_drop_focus_guarded() or model_selector.is_popup_visible():
		return
	# A blurred field cannot draw the list, so drop it instead of keeping the panel tall.
	chat_completion.cancel()
	refresh_moving_border()
	try_collapse.call_deferred()
	pass


func on_wrap_gui_input(event: InputEvent) -> void:
	if expanded:
		return
	if event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			expand()
			input_wrap.get_viewport().set_input_as_handled()
	pass


# ---------------------------------------------------------------------------
# Expand / collapse
# ---------------------------------------------------------------------------

func expand_if_collapsed() -> void:
	if not expanded:
		expand()
	pass


func restore_caret() -> void:
	if not input_field.editable:
		return
	ChatInputTheme.apply_field(input_field)
	var line: int = maxi(0, input_field.get_line_count() - 1)
	var col: int = input_field.get_line(line).length()
	input_field.set_caret_line(line)
	input_field.set_caret_column(col)
	input_field.queue_redraw()
	pass


func expand() -> void:
	set_expanded(true, true)
	if input_field.editable:
		focus_input_field.call_deferred()
	pass


func try_collapse() -> void:
	if send_button.is_hovered():
		return
	if not can_collapse():
		return
	set_expanded(false, true)
	pass


func can_collapse() -> bool:
	if force_expanded or model_selector.is_popup_visible():
		return false
	# Clicking the context ring blurs the field; stay open while that compaction is running.
	if CompactionManager.is_compacting(AgentSessionManager.active_session_id):
		return false
	if input_field.text.strip_edges().length() > 0:
		return false
	return not input_field.has_focus()


# ---------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------

func is_point_inside(global_pos: Vector2) -> bool:
	return input_wrap.get_global_rect().has_point(global_pos) or (queue_panel.visible and queue_panel.get_global_rect().has_point(global_pos))


func wrap_offset_height() -> float:
	return input_wrap.offset_bottom - input_wrap.offset_top


func prepare_field_for_expand_measure() -> void:
	input_field.visible = true
	input_field.scroll_fit_content_height = true
	pass


## Side inset grows with the chat area, so the send button stays off the right edge.
func composer_inset() -> float:
	var bar_width: float = maxf(input_bar.size.x, 1.0)
	return clampf(bar_width * 0.18, float(ControlSize.md) * 2.0, float(ControlSize.md) * 8.0)


func get_wrap_width(is_expanded: bool) -> float:
	var bar_width: float = maxf(input_bar.size.x, 1.0)
	if not is_expanded:
		# The collapsed control remains a fixed circle, only its right edge moves inward.
		return minf(ControlSize.xl, maxf(1.0, bar_width - composer_inset()))
	# Expanded input uses the same inset on both sides, so its horizontal margins stay symmetric.
	return maxf(1.0, bar_width - composer_inset() * 2.0)


func get_expanded_height_max() -> float:
	var expanded_height_min := float(ControlSize.lg * 2)
	var host: Control = input_bar.get_parent() as Control
	if host == null:
		return expanded_height_min * 3.0
	return maxf(expanded_height_min, host.size.y * EXPANDED_HEIGHT_MAX_RATIO)


## Fit-content height of the field. The TextEdit only reports its stylebox-only height while
## scroll_fit_content_height is off, so measure with it temporarily enabled. Two calls in a row
## return the same value, which is what keeps layout_bar() / get_wrap_height() idempotent.
func measure_field_content_height() -> float:
	var was_fit: bool = input_field.scroll_fit_content_height
	if not was_fit:
		input_field.scroll_fit_content_height = true
	var content_h: float = float(input_field.get_minimum_size().y)
	if not was_fit:
		input_field.scroll_fit_content_height = false
	return content_h


## Collapsed: fixed circle. Expanded: follow TextEdit min height, clamped; scroll inside when capped.
## Depends only on the text content, never on the previous fit flag, so repeated calls agree.
func get_wrap_height(is_expanded: bool) -> float:
	var expanded_height_min := float(ControlSize.lg * 2)
	if not is_expanded:
		return ControlSize.xl
	# An empty editor is always the compact expanded height. Do not ask TextEdit for its minimum here:
	# during startup/theme changes it can briefly return the allocated viewport height instead of one
	# text line, making the input flash at nearly full-screen height before the next layout pass.
	if input_field.text.is_empty():
		input_field.scroll_fit_content_height = true
		return expanded_height_min
	# Margin.ma_1 top + bottom on the wrap stylebox is padding, so it is not usable field height.
	var min_inner: float = maxf(0.0, expanded_height_min - Margin.ma_2)
	var max_inner: float = get_expanded_height_max() - Margin.ma_2
	var content_h: float = measure_field_content_height()
	var at_cap: bool = content_h > max_inner
	# At max height, stop growing the panel and let TextEdit scroll vertically. Fit content must be
	# off there, otherwise the field clamps its own height to the pasted line count and overflows.
	var want_fit: bool = not at_cap
	if input_field.scroll_fit_content_height != want_fit:
		input_field.scroll_fit_content_height = want_fit
	var inner_h: float = minf(maxf(content_h, min_inner), max_inner)
	return maxf(maxf(expanded_height_min, inner_h + Margin.ma_2), get_completion_popup_height())


## The `/skill` and `@file` list is drawn inside the field rect, so an open list needs a taller field.
func get_completion_popup_height() -> float:
	if not chat_completion.is_popup_open():
		return 0.0
	return chat_completion.get_popup_height()


func layout_wrap(width: float, height: float) -> void:
	var right := input_bar.size.x - composer_inset()
	input_wrap.offset_left = right - width
	input_wrap.offset_right = right
	input_wrap.offset_top = input_bar.size.y - Margin.ma_4 - height
	input_wrap.offset_bottom = input_bar.size.y - Margin.ma_4
	input_inner.custom_minimum_size.y = maxf(0.0, height - Margin.ma_2)
	pass


func layout_bar() -> void:
	layout_wrap(get_wrap_width(expanded), get_wrap_height(expanded))
	input_field.visible = expanded
	if not expanded:
		input_field.scroll_fit_content_height = true
	apply_locale()
	layout_actions_bar()
	layout_send_button()
	model_selector.layout(expanded)
	layout_compaction_button()
	sync_queue_panel_visibility()
	layout_queue_panel()
	ChatInputTheme.apply_wrap(input_wrap, expanded)
	layout_moving_border()
	refresh_moving_border()
	emit_chat_input_height()
	pass


func layout_actions_bar() -> void:
	if actions_bar == null:
		return
	actions_bar.layout_mode = 1
	actions_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	actions_bar.offset_left = Margin.ma_1
	actions_bar.offset_right = -Margin.ma_1
	actions_bar.offset_top = -Margin.ma_1 - ControlSize.md
	actions_bar.offset_bottom = -Margin.ma_1
	actions_bar.add_theme_constant_override("separation", Margin.ma_2)
	pass


func layout_send_button() -> void:
	send_button.visible = true
	send_button.custom_minimum_size = Vector2(ControlSize.md, ControlSize.md)
	send_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	send_button.z_index = 2
	refresh_send_button()
	pass


## Offsets of the context ring relative to the composer's inner bottom-right anchor.
## Collapsed: concentric with the send button, its inner edge flush on the button's rim so the ring
## still fits inside the round bubble. Expanded: the destination slot left of the model controls,
## used only while the expand tween is carrying the ring there.
func get_compaction_offsets(is_expanded: bool) -> Rect2:
	if is_expanded:
		var ring_size: float = float(ControlSize.sm)
		var bottom: float = Margin.ma_1 + (ControlSize.md - ControlSize.sm) * 0.5
		var from_right: float = Margin.ma_1 + expanded_trailing_width() + Margin.ma_2
		return Rect2(-from_right - ring_size, -bottom - ring_size, ring_size, ring_size)
	# Ring inner edge sits flush on the painted disc of the send button, not on its control rect.
	# The big collapsed ring draws with [constant ControlSize.border_lg], hence the half-stroke here.
	var disc_radius: float = float(ControlSize.md) * SendButtonEffect.DISC_RADIUS
	var ring_size: float = (disc_radius + float(ControlSize.border_lg) * 0.5) * 2.0 + float(Margin.ma_1) * 2.0
	var center_inset: float = Margin.ma_1 + ControlSize.md * 0.5
	var right: float = ring_size * 0.5 - center_inset
	return Rect2(right - ring_size, right - ring_size, ring_size, ring_size)
	pass


## Width of the settled expanded row to the right of the context ring: model, effort, send, and the gaps between them.
func expanded_trailing_width() -> float:
	var send_width: float = float(ControlSize.md) if send_button == null else send_button.get_combined_minimum_size().x
	var effort_width: float = 0.0 if model_selector.reasoning_effort_button == null else model_selector.reasoning_effort_button.get_combined_minimum_size().x
	var model_width: float = 0.0 if model_selector.model_button == null else model_selector.model_button.get_combined_minimum_size().x
	return send_width + effort_width + model_width + Margin.ma_2 * 2.0


func apply_compaction_offsets(offsets: Rect2) -> void:
	compaction_offsets = offsets
	compaction_button.offset_left = offsets.position.x
	compaction_button.offset_top = offsets.position.y
	compaction_button.offset_right = offsets.position.x + offsets.size.x
	compaction_button.offset_bottom = offsets.position.y + offsets.size.y
	pass


func offsets_from_global_rect(rect: Rect2) -> Rect2:
	var inner := input_inner.get_global_rect()
	return Rect2(rect.position.x - inner.end.x, rect.position.y - inner.end.y, rect.size.x, rect.size.y)


func seat_compaction_in_bar() -> void:
	if actions_bar == null:
		return
	if compaction_button.get_parent() != actions_bar:
		compaction_button.reparent(actions_bar)
	actions_bar.move_child(compaction_button, 0)
	compaction_button.custom_minimum_size = Vector2(ControlSize.sm, ControlSize.sm)
	compaction_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	compaction_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pass


func seat_compaction_on_inner() -> void:
	if input_inner == null:
		return
	if compaction_button.get_parent() != input_inner:
		compaction_button.reparent(input_inner)
	if actions_bar != null:
		input_inner.move_child(compaction_button, actions_bar.get_index())
	pin_compaction_to_inner()
	pass


## Lift the ring out of the actions row so the expand tween can carry it in inner-anchor space.
func release_compaction_for_tween() -> void:
	if input_inner == null:
		return
	var offsets := compaction_offsets
	if compaction_button.get_parent() == actions_bar and input_inner.is_inside_tree():
		offsets = offsets_from_global_rect(compaction_button.get_global_rect())
	elif not offsets.has_area():
		offsets = get_compaction_offsets(expanded)
	seat_compaction_on_inner()
	apply_compaction_offsets(offsets)
	pass


func layout_compaction_button() -> void:
	# A running expand/collapse tween owns the ring's offsets until it lands.
	if layout_tween != null:
		return
	if expanded and actions_bar != null:
		seat_compaction_in_bar()
	else:
		seat_compaction_on_inner()
		apply_compaction_offsets(get_compaction_offsets(false))
	compaction_button.self_modulate.a = 1.0
	compaction_button.set_passive(not expanded)
	pass


func apply_compaction_tween_step(value: float) -> void:
	apply_compaction_offsets(Rect2(
		compaction_start_offsets.position.lerp(compaction_target_offsets.position, value),
		compaction_start_offsets.size.lerp(compaction_target_offsets.size, value)
	))
	# Fade through the overlap, then reveal the usage ring on the rim.
	# Use the actual distance so reversing a fold cannot flash the ring.
	var distance := compaction_offsets.get_center().distance_to(get_compaction_offsets(false).get_center())
	var seated := 1.0 - smoothstep(0.0, Margin.ma_2, distance)
	var separate := smoothstep(ControlSize.md, ControlSize.xl * 1.5, distance)
	compaction_button.self_modulate.a = maxf(seated, separate)
	pass


func set_expanded(is_expanded: bool, animate: bool) -> void:
	# Starting a run can refresh the composer while the send is still folding it.
	# Keep the current geometry for that refresh, and cancel stale tweens on a reversal.
	if layout_tween != null:
		if expanded == is_expanded and animate:
			refresh_send_button()
			return
		layout_tween.kill()
		layout_tween = null
	if expanded == is_expanded:
		layout_bar()
		return
	expanded = is_expanded
	refresh_moving_border()
	if is_expanded:
		send_effect.clear_ending()
		# A multiline hint would wrap to hundreds of pixels in the opening bubble.
		# Keep the caret available immediately. layout_bar restores the hint at full width.
		input_field.placeholder_text = ""
		prepare_field_for_expand_measure()
	else:
		input_field.visible = false
	if not animate or not input_bar.is_inside_tree():
		layout_bar()
		return
	# Lift the ring before hiding the selectors, otherwise the row reflows under it first.
	release_compaction_for_tween()
	layout_actions_bar()
	layout_send_button()
	model_selector.layout(is_expanded)
	# Flip badge ↔ icon immediately. Queue list stays hidden until expand tween finishes.
	refresh_send_button()
	# Collapse: hide list immediately. Expand: keep hidden until tween finishes, then fade in.
	# The tween below reports the visible height on every step. Emitting here would announce the
	# fully collapsed height before the first step and make the chat scrollbar jump.
	hide_queue_panel(false)
	layout_tween = input_bar.create_tween()
	layout_tween.set_trans(Tween.TRANS_CUBIC)
	layout_tween.set_ease(Tween.EASE_OUT)

	var start_height := wrap_offset_height()
	if start_height <= 1.0:
		start_height = get_wrap_height(not is_expanded)
	var target_height := get_wrap_height(is_expanded)
	var start_width := input_wrap.offset_right - input_wrap.offset_left
	var target_width := get_wrap_width(is_expanded)
	# The ring travels between the send button's rim and its slot beside the model controls.
	compaction_start_offsets = compaction_offsets if compaction_offsets.has_area() else get_compaction_offsets(not is_expanded)
	compaction_target_offsets = get_compaction_offsets(is_expanded)
	apply_compaction_offsets(compaction_start_offsets)
	# Only the settled, expanded control can accept a compaction click.
	compaction_button.set_passive(true)
	var start_chat_input_height := current_chat_input_height
	var target_chat_input_height := (target_height + Margin.ma_4 + Margin.ma_2 if is_expanded else float(Margin.ma_2))

	layout_tween.tween_method(func(value: float) -> void:
		var height := lerpf(start_height, target_height, value)
		layout_wrap(lerpf(start_width, target_width, value), height)
		update_wrap_radius(height)
		apply_compaction_tween_step(value)
		emit_chat_input_height(lerpf(start_chat_input_height, target_chat_input_height, value))
	, 0.0, 1.0, 0.22)
	layout_tween.finished.connect(on_input_tween_finished, CONNECT_ONE_SHOT)
	pass


func update_wrap_radius(height: float) -> void:
	# Derive the radius from the current height so a reversal continues from the same outline.
	var open := smoothstep(ControlSize.xl, ControlSize.lg * 2.0, height)
	var radius := roundi(lerpf(int(ControlSize.xl / 2), ControlSize.radius_xxl, open))
	var panel := input_wrap.get_theme_stylebox("panel") as StyleBoxFlat
	if panel != null and panel.corner_radius_top_left != radius:
		panel.set_corner_radius_all(radius)
	if moving_border != null and moving_border.visible:
		moving_border.set_corner_radius(radius)
		layout_moving_border()
	pass


func on_input_tween_finished() -> void:
	layout_tween = null
	layout_bar()
	if expanded:
		sync_expanded_height_after_layout.call_deferred()
		if input_field.editable:
			focus_input_field()
	pass


func sync_expanded_height_after_layout() -> void:
	if not expanded:
		return
	prepare_field_for_expand_measure()
	var target_h: float = get_wrap_height(true)
	if absf(wrap_offset_height() - target_h) > 1.0:
		layout_bar()
	pass


# ---------------------------------------------------------------------------
# Chat history avoidance
# ---------------------------------------------------------------------------

## Bottom padding needed to let the final reply scroll completely above the floating composer.
## The pending-message queue deliberately stays floating so it does not move chat history.
func get_chat_input_height() -> float:
	if not expanded and layout_tween == null:
		return Margin.ma_2
	return maxf(float(Margin.ma_2), input_bar.size.y - input_wrap.offset_top + Margin.ma_2)


func emit_chat_input_height(height: float = -1.0) -> void:
	current_chat_input_height = get_chat_input_height() if height < 0.0 else height
	AgentEvents.events.chat_input_height_changed.emit(current_chat_input_height)
	pass
