class_name AgentChatInput
extends RefCounted

## Floating chat input with symmetric horizontal clearance and a fixed bottom margin:
## collapse/expand, styling, and send button.

## Expanded panel height when empty or one line (wrap grows upward from bottom).
## Cap auto-grow so long paste does not cover most of the chat area.
const EXPANDED_HEIGHT_MAX_RATIO: float = 0.55
## Symmetric side inset: keep the input visually centered and clear of right-aligned actions.
## Bottom-up reveal duration when the queue list appears after expand settles.
const QUEUE_FADE_SECONDS: float = 0.25
## Keep the pending-message panel quieter and shorter than the composer below it.
const QUEUE_WIDTH_RATIO: float = 0.5
## The send button's effect shaders paint the visible disc at 0.47 of its quad, inside the control
## rect. The collapsed ring hugs that painted rim, so keep this in sync with SendButton*.gdshader.
const SEND_BUTTON_DISC_RATIO: float = 0.47
const SEND_BUTTON_ACTIVE_SHADER := preload("res://agent/views/input/SendButtonActive.gdshader")
const SEND_BUTTON_EFFECT_SHADER := preload("res://agent/views/input/SendButtonEffect.gdshader")
const SEND_BUTTON_STOP_SHADER := preload("res://agent/views/input/SendButtonStop.gdshader")
enum SendEffectState { READY, ACTIVE, STOP }
var input_bar: Control
var input_wrap: PanelContainer
var input_inner: Control
var input_field: CodeEdit
var send_button: Button
var model_selector: ChatModelSelector = ChatModelSelector.new()
var compaction_button: CompactionButton = CompactionButton.new()
var send_effect: ColorRect
var queue_badge: Label
var queue_panel: PanelContainer
var queue_scroll: ScrollContainer
var queue_rows: VBoxContainer
var moving_border: MovingAccentBorder
var chat_input_attachment: ChatInputAttachment = ChatInputAttachment.new()
var chat_completion: ChatInputCompletion = ChatInputCompletion.new()

var expanded: bool = false
var force_expanded: bool = false
var layout_tween: Tween = null
var queue_tween: Tween = null
var send_effect_tween: Tween = null
var send_effect_hover: float = 0.0
var send_effect_state: int = -1

var tween_start_h: float = 0.0
var tween_target_h: float = 0.0
var tween_start_left: float = 0.0
var tween_target_left: float = 0.0
## Ring offsets currently applied, in the inner bottom-right anchor space (see [method get_compaction_offsets]).
var compaction_offsets: Rect2 = Rect2()
var compaction_start_offsets: Rect2 = Rect2()
var compaction_target_offsets: Rect2 = Rect2()
var tween_bar_size: Vector2 = Vector2.ZERO
var tween_expand_target: bool = false
var current_chat_input_height: float = 0.0


# ---------------------------------------------------------------------------
# Setup & public API
# ---------------------------------------------------------------------------

func setup(
	p_input_bar: Control,
	p_input_wrap: PanelContainer,
	p_input_inner: Control,
	p_input_field: CodeEdit,
	p_send_button: Button
) -> void:
	input_bar = p_input_bar
	input_wrap = p_input_wrap
	input_inner = p_input_inner
	input_field = p_input_field
	send_button = p_send_button
	setup_send_effect()
	setup_queue_badge()
	setup_queue_controls()
	model_selector.setup(input_inner)

	input_wrap.set_anchor(SIDE_LEFT, 0.0)
	input_wrap.set_anchor(SIDE_TOP, 0.0)
	input_wrap.set_anchor(SIDE_RIGHT, 0.0)
	input_wrap.set_anchor(SIDE_BOTTOM, 0.0)

	# Engine updates TextEdit minimum height from wrapped lines; outer wrap reads it in get_wrap_height().
	input_field.scroll_fit_content_height = true

	send_button.pressed.connect(on_input_action_pressed)
	send_button.mouse_entered.connect(on_send_button_mouse_entered)
	send_button.mouse_exited.connect(on_send_button_mouse_exited)
	input_field.gui_input.connect(on_field_gui_input)
	input_field.minimum_size_changed.connect(on_field_minimum_size_changed)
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
	AgentEvents.events.model_settings_changed.connect(on_model_settings_changed)
	setup_moving_border()
	setup_compaction_button()
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.session_stop.connect(on_session_stop)
	AgentEvents.events.compaction_start.connect(on_compaction_start)
	AgentEvents.events.compaction_end.connect(on_compaction_end)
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


func setup_queue_badge() -> void:
	queue_badge = Label.new()
	queue_badge.name = "QueueBadge"
	queue_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_badge.z_index = 1
	queue_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	queue_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	queue_badge.offset_left = ControlSize.radius_xs
	queue_badge.offset_top = -Margin.ma_5
	queue_badge.offset_right = Margin.ma_5
	queue_badge.offset_bottom = -ControlSize.radius_xs
	send_button.add_child(queue_badge)
	pass


func setup_send_effect() -> void:
	send_effect = ColorRect.new()
	send_effect.name = "SendButtonEffect"
	send_effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	send_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = SEND_BUTTON_EFFECT_SHADER
	send_effect.material = material
	send_button.add_child(send_effect)
	pass


## The context ring rides on the composer's inner bottom-right anchor, like the send button:
## collapsed it hugs the send button's rim, expanded it sits left of the model controls.
func setup_compaction_button() -> void:
	compaction_button.name = "CompactionRing"
	compaction_button.z_index = 1
	input_inner.add_child(compaction_button)
	compaction_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	compaction_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	compaction_button.grow_vertical = Control.GROW_DIRECTION_BOTH
	compaction_button.setup()
	pass


## A longer model name widens the selectors, so the ring's slot shifts left with them.
func on_model_settings_changed() -> void:
	layout_compaction_button()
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
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		moving_border.set_anchor(side, 0.0)
	send_button.z_index = 2
	send_button.mouse_filter = Control.MOUSE_FILTER_STOP
	layout_moving_border()
	refresh_moving_border()
	pass


func layout_moving_border() -> void:
	if moving_border == null:
		return
	set_moving_border_bounds(
		input_wrap.offset_left,
		input_wrap.offset_top,
		input_wrap.offset_right,
		input_wrap.offset_bottom
	)
	pass


func set_moving_border_bounds(target_left: float, target_top: float, target_right: float, target_bottom: float) -> void:
	var pad: int = Margin.ma_1
	moving_border.offset_left = target_left - pad
	moving_border.offset_top = target_top - pad
	moving_border.offset_right = target_right + pad
	moving_border.offset_bottom = target_bottom + pad
	moving_border.sync_geometry_uniforms()
	pass


func refresh_moving_border() -> void:
	if moving_border == null:
		return
	if expanded:
		moving_border.set_corner_radius(ControlSize.radius_xxl)
	else:
		moving_border.use_capsule_shape()
	var highlight_strength: float = 0.45
	if input_field.has_focus():
		highlight_strength = 1.0
	elif expanded:
		highlight_strength = 0.72
	moving_border.set_highlight_strength(highlight_strength)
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
	pass


func on_session_stop(session_id: int, error_message: String) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	refresh_from_active_session()
	pass


func on_compaction_start(session_id: int) -> void:
	if not AgentSessionManager.is_active(session_id):
		return
	refresh_send_button()
	pass


func on_compaction_end(session_id: int, _success: bool, _error_code: String) -> void:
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
	# Setting .text does not emit text_changed, so ask for the (possibly capped) height by hand.
	relayout_if_height_changed()
	focus_input_field.call_deferred()
	pass


func refresh_from_active_session() -> void:
	var session: AgentSession = AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	var running: bool = RuntimeManager.is_running(AgentSessionManager.active_session_id)
	var no_history: bool = session != null and not AgentSessionManager.has_chat_history(session.id)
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
	refresh_send_button()
	model_selector.apply_theme()
	apply_queue_theme()
	pass


func get_pending_queue_count() -> int:
	var session := AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null:
		return 0
	return session.pending_messages.size()


## Collapsed state shows runtime activity with an optional pending-message badge.
func refresh_send_button() -> void:
	var session_id := AgentSessionManager.active_session_id
	var running := RuntimeManager.is_running(session_id)
	var compacting := CompactionManager.is_compacting(session_id)
	var show_activity := not expanded and (running or compacting)
	var stop_action := is_stop_action()
	var effect_state: int = SendEffectState.ACTIVE if show_activity else (
		SendEffectState.STOP if stop_action else SendEffectState.READY)
	set_send_effect_state(effect_state)
	ChatInputTheme.apply_send_button(send_button, stop_action, show_activity, compacting)
	ChatInputTheme.apply_queue_badge(queue_badge, not expanded, get_pending_queue_count())
	pass


func on_send_button_mouse_entered() -> void:
	match send_effect_state:
		SendEffectState.READY:
			play_send_launch()
		SendEffectState.ACTIVE:
			play_active_containment()
		SendEffectState.STOP:
			play_stop_containment()
	pass


func on_send_button_mouse_exited() -> void:
	var material := send_effect.material as ShaderMaterial
	if send_effect_state == SendEffectState.READY:
		material.set_shader_parameter("launch_progress", 0.0)
	elif send_effect_state == SendEffectState.ACTIVE:
		if send_effect_tween != null:
			send_effect_tween.kill()
			send_effect_tween = null
		material.set_shader_parameter("containment_progress", 0.0)
		return
	elif send_effect_state == SendEffectState.STOP:
		material.set_shader_parameter("containment_progress", 0.0)
	else:
		return
	var tween := create_send_effect_tween()
	tween.tween_method(set_send_effect_hover, send_effect_hover, 0.0, 0.18).set_trans(
		Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	pass


func create_send_effect_tween() -> Tween:
	if send_effect_tween != null:
		send_effect_tween.kill()
	send_effect_tween = input_bar.create_tween()
	send_effect_tween.set_parallel()
	return send_effect_tween


func set_send_effect_hover(value: float) -> void:
	send_effect_hover = value
	if send_effect_state != SendEffectState.ACTIVE:
		(send_effect.material as ShaderMaterial).set_shader_parameter("hover_strength", value)
	pass


func set_send_effect_state(state: int) -> void:
	var material := send_effect.material as ShaderMaterial
	if send_effect_state != state:
		if send_effect_tween != null:
			send_effect_tween.kill()
			send_effect_tween = null
		send_effect_state = state
		match state:
			SendEffectState.READY:
				send_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				material.shader = SEND_BUTTON_EFFECT_SHADER
			SendEffectState.ACTIVE:
				send_effect.set_anchors_preset(Control.PRESET_CENTER)
				send_effect.offset_left = -ControlSize.md * 0.5
				send_effect.offset_top = -ControlSize.md * 0.5
				send_effect.offset_right = ControlSize.md * 0.5
				send_effect.offset_bottom = ControlSize.md * 0.5
				material.shader = SEND_BUTTON_ACTIVE_SHADER
			SendEffectState.STOP:
				send_effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				material.shader = SEND_BUTTON_STOP_SHADER
	match state:
		SendEffectState.READY:
			material.set_shader_parameter("accent_color", ThemeColor.accent_theme_color())
			material.set_shader_parameter("hover_strength", send_effect_hover)
		SendEffectState.STOP:
			material.set_shader_parameter("error_color", Colors.error)
			material.set_shader_parameter("hover_strength", send_effect_hover)
	pass


func play_send_launch() -> void:
	var material := send_effect.material as ShaderMaterial
	material.set_shader_parameter("launch_progress", 0.0)
	var tween := create_send_effect_tween()
	tween.tween_method(set_send_effect_hover, send_effect_hover, 1.0, 0.18).set_trans(
		Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(value: float) -> void:
		material.set_shader_parameter("launch_progress", value), 0.0, 1.0, 0.55).set_trans(
		Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	pass


func play_stop_containment() -> void:
	var material := send_effect.material as ShaderMaterial
	material.set_shader_parameter("containment_progress", 0.0)
	var tween := create_send_effect_tween()
	tween.tween_method(set_send_effect_hover, send_effect_hover, 1.0, 0.18).set_trans(
		Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(func(value: float) -> void:
		material.set_shader_parameter("containment_progress", value), 0.0, 1.0, 0.48).set_trans(
		Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	pass


func play_active_containment() -> void:
	var material := send_effect.material as ShaderMaterial
	material.set_shader_parameter("containment_progress", 0.0)
	var tween := create_send_effect_tween()
	tween.tween_method(func(value: float) -> void:
		material.set_shader_parameter("containment_progress", value), 0.0, 1.0, 0.48).set_trans(
		Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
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
	var right := input_bar.size.x - ControlSize.md * 5.0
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

func is_stop_action() -> bool:
	return (expanded
		and RuntimeManager.is_running(AgentSessionManager.active_session_id)
		and not CompactionManager.is_compacting(AgentSessionManager.active_session_id)
		and get_trimmed_text().is_empty())


func on_input_action_pressed() -> void:
	var session: AgentSession = AgentSessionStore.load_session(AgentSessionManager.active_session_id)
	if session == null:
		return
	if is_stop_action():
		RuntimeManager.request_stop(session.id)
		return
	var text: String = get_trimmed_text()
	if text.is_empty():
		expand_if_collapsed()
		focus_input_field.call_deferred()
		return
	if not ChatInputDependencyGuard.ensure_git_installed(session):
		return
	if AgentSessionManager.add_pending_message(session.id, text):
		clear_text()
		collapse_after_send()
	pass


## Re-layout when line count changes (typing, paste, delete). Skip during expand tween.
func on_field_minimum_size_changed() -> void:
	relayout_if_height_changed()
	pass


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
	else:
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


func get_wrap_width(is_expanded: bool) -> float:
	var bar_width: float = maxf(input_bar.size.x, 1.0)
	if not is_expanded:
		# The collapsed control remains a fixed circle, only its right edge moves inward.
		return minf(ControlSize.xl, maxf(1.0, bar_width - ControlSize.md * 5.0))
	# Expanded input uses the same inset on both sides, so its horizontal margins stay symmetric.
	return maxf(1.0, bar_width - ControlSize.md * 10.0)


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


func layout_bar() -> void:
	var bar_size: Vector2 = input_bar.size
	var wrap_w: float = get_wrap_width(expanded)
	var wrap_h: float = get_wrap_height(expanded)
	var wrap_right: float = bar_size.x - ControlSize.md * 5.0
	input_wrap.offset_left = wrap_right - wrap_w
	input_wrap.offset_right = wrap_right
	input_wrap.offset_top = bar_size.y - Margin.ma_4 - wrap_h
	input_wrap.offset_bottom = bar_size.y - Margin.ma_4
	input_inner.custom_minimum_size = Vector2(0, maxf(0.0, wrap_h - Margin.ma_2))
	input_field.visible = expanded
	if not expanded:
		input_field.scroll_fit_content_height = true
	apply_locale()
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


func layout_send_button() -> void:
	send_button.visible = true
	# Always pin bottom-right. Switching to CENTER when collapsed moves the button because the
	# wrap right edge stays fixed while the center of a shrinking circle drifts left.
	# Inset = (xl - 2 * wrap content margin - md) / 2 so the collapsed FAB stays centered.
	send_button.grow_horizontal = Control.GROW_DIRECTION_BOTH
	send_button.grow_vertical = Control.GROW_DIRECTION_BOTH
	send_button.custom_minimum_size = Vector2(ControlSize.md, ControlSize.md)
	send_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	var inset: float = Margin.ma_1
	send_button.offset_left = -ControlSize.md - inset
	send_button.offset_top = -ControlSize.md - inset
	send_button.offset_right = -inset
	send_button.offset_bottom = -inset
	send_button.z_index = 2
	refresh_send_button()
	pass


## Offsets of the context ring relative to the composer's inner bottom-right anchor.
## Collapsed: concentric with the send button, its inner edge flush on the button's rim so the ring
## still fits inside the round bubble. Expanded: a [constant ControlSize.sm] ring centred on the
## model selectors' row, immediately left of them.
func get_compaction_offsets(is_expanded: bool) -> Rect2:
	if is_expanded:
		var ring_size: float = float(ControlSize.sm)
		var bottom: float = Margin.ma_1 + (ControlSize.md - ControlSize.sm) * 0.5
		return Rect2(-model_selector.get_leading_right_offset() - ring_size, -bottom - ring_size, ring_size, ring_size)
	# Ring inner edge sits flush on the painted disc of the send button, not on its control rect.
	# The big collapsed ring draws with [constant ControlSize.border_lg], hence the half-stroke here.
	var disc_radius: float = float(ControlSize.md) * SEND_BUTTON_DISC_RATIO
	var ring_size: float = (disc_radius + float(ControlSize.border_lg) * 0.5) * 2.0 + float(Margin.ma_1) * 2.0
	var center_inset: float = Margin.ma_1 + ControlSize.md * 0.5
	var right: float = ring_size * 0.5 - center_inset
	return Rect2(right - ring_size, right - ring_size, ring_size, ring_size)
	pass


func apply_compaction_offsets(offsets: Rect2) -> void:
	compaction_offsets = offsets
	compaction_button.offset_left = offsets.position.x
	compaction_button.offset_top = offsets.position.y
	compaction_button.offset_right = offsets.position.x + offsets.size.x
	compaction_button.offset_bottom = offsets.position.y + offsets.size.y
	pass


func layout_compaction_button() -> void:
	# A running expand/collapse tween owns the ring's offsets until it lands.
	if layout_tween != null:
		return
	apply_compaction_offsets(get_compaction_offsets(expanded))
	compaction_button.set_passive(not expanded)
	pass


func apply_compaction_tween_step(value: float) -> void:
	apply_compaction_offsets(Rect2(
		compaction_start_offsets.position.lerp(compaction_target_offsets.position, value),
		compaction_start_offsets.size.lerp(compaction_target_offsets.size, value)
	))
	pass


func set_expanded(is_expanded: bool, animate: bool) -> void:
	if expanded == is_expanded:
		layout_bar()
		return
	expanded = is_expanded
	if is_expanded:
		prepare_field_for_expand_measure()
	else:
		input_field.visible = false
	if not animate or not input_bar.is_inside_tree():
		layout_bar()
		return
	# Flip badge ↔ icon immediately. Queue list stays hidden until expand tween finishes.
	refresh_send_button()
	if layout_tween != null:
		layout_tween.kill()
		layout_tween = null
	# Collapse: hide list immediately. Expand: keep hidden until tween finishes, then fade in.
	# The tween below reports the visible height on every step. Emitting here would announce the
	# fully collapsed height before the first step and make the chat scrollbar jump.
	hide_queue_panel(false)
	layout_tween = input_bar.create_tween()
	layout_tween.set_trans(Tween.TRANS_CUBIC)
	layout_tween.set_ease(Tween.EASE_OUT)

	tween_start_h = wrap_offset_height()
	if tween_start_h <= 1.0:
		tween_start_h = get_wrap_height(not is_expanded)
	tween_target_h = get_wrap_height(is_expanded)
	tween_bar_size = input_bar.size
	tween_start_left = input_wrap.offset_left
	# The ring travels between the send button's rim and its slot beside the model controls.
	compaction_start_offsets = compaction_offsets if compaction_offsets.has_area() else get_compaction_offsets(not is_expanded)
	compaction_target_offsets = get_compaction_offsets(is_expanded)
	compaction_button.set_passive(not is_expanded)
	var wrap_right: float = tween_bar_size.x - ControlSize.md * 5.0
	tween_target_left = wrap_right - get_wrap_width(is_expanded)
	tween_expand_target = is_expanded
	var start_chat_input_height := current_chat_input_height
	var target_chat_input_height := (tween_target_h + Margin.ma_4 + Margin.ma_2 if is_expanded else float(Margin.ma_2))

	layout_tween.tween_method(apply_input_tween_step.bind(start_chat_input_height, target_chat_input_height), 0.0, 1.0, 0.22)
	layout_tween.finished.connect(on_input_tween_finished, CONNECT_ONE_SHOT)
	pass


func apply_input_tween_step(value: float, start_chat_input_height: float, target_chat_input_height: float) -> void:
	var height: float = lerpf(tween_start_h, tween_target_h, value)
	# Keep the right edge fixed throughout the tween; only the left edge and height are animated.
	var wrap_right: float = tween_bar_size.x - ControlSize.md * 5.0
	input_wrap.offset_left = lerpf(tween_start_left, tween_target_left, value)
	input_wrap.offset_right = wrap_right
	input_wrap.offset_top = tween_bar_size.y - Margin.ma_4 - height
	input_wrap.offset_bottom = tween_bar_size.y - Margin.ma_4
	input_inner.custom_minimum_size.y = maxf(0.0, height - Margin.ma_2)
	# Send button stays pinned via fixed BOTTOM_RIGHT offsets; no per-frame re-layout.
	apply_compaction_tween_step(value)
	if moving_border != null:
		if tween_expand_target:
			moving_border.set_corner_radius(ControlSize.radius_xxl)
		else:
			moving_border.use_capsule_shape()
		set_moving_border_bounds(
			lerpf(tween_start_left, tween_target_left, value),
			tween_bar_size.y - Margin.ma_4 - height,
			wrap_right,
			tween_bar_size.y - Margin.ma_4
		)
	emit_chat_input_height(lerpf(start_chat_input_height, target_chat_input_height, value))
	pass


func on_input_tween_finished() -> void:
	layout_tween = null
	layout_bar()
	if tween_expand_target:
		sync_expanded_height_after_layout.call_deferred()
	if tween_expand_target and input_field.editable:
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
