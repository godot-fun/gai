class_name UserBubble
extends BubbleContainer

## User message bubble with a moving accent border shared with the chat input.
## Delete drops this turn and everything after it — chat only, code is left alone.
## Revert does the same and restores the workspace snapshot taken before the turn (only shown when
## the entry has one). Both hand the message body back to the chat input for re-editing.
## The body follows the shared Markdown toolbar setting, matching agent replies.

var markdown_label: MarkdownRichTextLabel

const BORDER_HIGHLIGHT_STRENGTH: float = 1.0

func apply(session_id: int, entry: ChatEntry) -> void:
	add_theme_stylebox_override("panel", message_panel_style(panel_color()))

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var title_label: Label = Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", Colors.secondary_text)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	header.add_child(title_label)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)

	var copy_button := Button.new()
	copy_button.name = "CopyButton"
	copy_button.text = I18n.t("common.copy")
	style_header_button(copy_button, ThemeColor.card_surface, I18n.t("agent.chat.copy_tooltip"), ControlSize.lg)
	copy_button.pressed.connect(on_copy_pressed.bind(entry))
	header.add_child(copy_button)

	# Revert is only offered when this turn has a workspace snapshot (older chats have none).
	var checkpoint: String = entry.details.get(ChatEntry.DETAIL_CHECKPOINT, "")
	if StringUtils.is_not_blank(checkpoint):
		var revert_button: Button = Button.new()
		revert_button.name = "RevertButton"
		revert_button.text = I18n.t("git.revert")
		style_header_button(revert_button, ThemeColor.card_surface, I18n.t("git.revert_user_message"), ControlSize.xxl)
		revert_button.pressed.connect(on_revert_pressed.bind(session_id, entry))
		header.add_child(revert_button)

	var delete_from_here_button: Button = Button.new()
	delete_from_here_button.name = "DeleteFromHereButton"
	delete_from_here_button.text = I18n.t("common.delete")
	style_header_button(delete_from_here_button, ThemeColor.card_surface, I18n.t("agent.chat.delete_message_tooltip"), ControlSize.xl)
	delete_from_here_button.pressed.connect(on_delete_from_here_pressed.bind(session_id, entry))
	header.add_child(delete_from_here_button)

	vbox.add_child(header)

	markdown_label = MarkdownHelper.create_rich_text_label(
		Colors.primary_text,
		StringUtils.EMPTY,
		AgentSetting.get_markdown_enabled()
	)
	vbox.add_child(markdown_label)
	refresh(entry)

	# Node2D keeps the glow outside PanelContainer's automatic Control layout.
	var overlay := Node2D.new()
	add_child(overlay)
	var border := MovingAccentBorder.new()
	border.name = "MovingAccentBorder"
	border.set_corner_radius(ControlSize.radius_lg)
	border.set_highlight_strength(BORDER_HIGHLIGHT_STRENGTH)
	overlay.add_child(border)
	resized.connect(fit_border.bind(border))
	fit_border(border)
	pass


func fit_border(border: MovingAccentBorder) -> void:
	var padding := Vector2.ONE * Margin.ma_1
	border.position = -padding
	border.size = size + padding * 2.0
	pass


func panel_color() -> Color:
	return ThemeColor.inset_surface


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	markdown_label.visible = StringUtils.is_not_blank(entry.body)
	MarkdownHelper.update_rich_text_label_text(markdown_label, entry.body, AgentSetting.get_markdown_enabled())
	pass


static func on_copy_pressed(entry: ChatEntry) -> void:
	if entry == null or StringUtils.is_blank(entry.body):
		return
	ClipboardHelper.copy_text(entry.body)
	Alert.alert(I18n.t("common.copied"), Colors.success)
	pass


## Both actions drop the message — the body goes back to the chat input for re-editing
## (via AgentEvents.events.chat_input_prefill, see AgentChatInput).
static func on_delete_from_here_pressed(session_id: int, entry: ChatEntry) -> void:
	AgentEvents.events.chat_input_prefill.emit(entry.body)
	Alert.alert(I18n.t("agent.chat.message_moved_to_input"), Colors.success)
	AgentSessionManager.delete_chat_from_entry(session_id, entry)
	pass


## Delete plus a workspace revert to the snapshot taken before this turn.
static func on_revert_pressed(session_id: int, entry: ChatEntry) -> void:
	AgentEvents.events.chat_input_prefill.emit(entry.body)
	var sha: String = entry.details.get(ChatEntry.DETAIL_CHECKPOINT, "")
	var restore_error := await GitCheckpointManager.async_restore(session_id, sha)
	if restore_error != OK:
		Alert.alert(I18n.t("git.restore_failed"), Colors.error)
		return
	AgentSessionManager.delete_chat_from_entry(session_id, entry)
	Alert.alert(I18n.t("git.restored"), Colors.success)
	pass
