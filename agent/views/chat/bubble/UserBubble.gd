class_name UserBubble
extends BubbleContainer

## User message bubble with a moving accent border shared with the chat input.
## Delete drops this turn and everything after it — chat only, code is left alone.
## Revert does the same and restores the workspace snapshot taken before the turn (only shown when
## the entry has one). Both hand the message body back to the chat input for re-editing.
## The body follows the shared Markdown toolbar setting, matching agent replies.

var inset_panel: PanelContainer
var markdown_label: MarkdownRichTextLabel

const BORDER_HIGHLIGHT_STRENGTH: float = 1.0

func apply(session_id: int, entry: ChatEntry) -> void:
	# The outer panel only hosts the overflow-capable border overlay; the inner panel draws the card.
	add_theme_stylebox_override("panel", StyleBoxCache.empty)
	clip_contents = false

	# Keep the overlay layout outside PanelContainer's child sorting so the animated border
	# can extend beyond the inset panel.
	var host := Control.new()
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.clip_contents = false
	add_child(host)

	inset_panel = PanelContainer.new()
	inset_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	inset_panel.set_offsets_preset(Control.PRESET_FULL_RECT)
	inset_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var panel_color_value := panel_color()
	var panel_style_key := StringName(StringUtils.format("agent.chat.bubble.panel:{}", panel_color_value.to_html(true)))
	inset_panel.add_theme_stylebox_override("panel",
		StyleBoxCache.get_shared(panel_style_key, create_panel_style.bind(panel_color_value)) as StyleBoxFlat)
	host.add_child(inset_panel)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	inset_panel.add_child(vbox)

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

	var moving_border := MovingAccentBorder.new()
	moving_border.name = "MovingAccentBorder"
	moving_border.z_index = 10
	moving_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	moving_border.set_corner_radius(ControlSize.radius_lg)
	moving_border.set_highlight_strength(BORDER_HIGHLIGHT_STRENGTH)
	host.add_child(moving_border)

	inset_panel.minimum_size_changed.connect(sync_layout.bind(host, inset_panel, moving_border))
	inset_panel.resized.connect(sync_layout.bind(host, inset_panel, moving_border))
	host.resized.connect(sync_layout.bind(host, inset_panel, moving_border))

	sync_layout.call_deferred(host, inset_panel, moving_border)
	pass


func panel_color() -> Color:
	return ThemeColor.inset_surface


func flash_panel() -> PanelContainer:
	return inset_panel


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	markdown_label.visible = StringUtils.is_not_blank(entry.body)
	MarkdownHelper.update_rich_text_label_text(markdown_label, entry.body, AgentSetting.get_markdown_enabled())
	pass


static func on_copy_pressed(entry: ChatEntry) -> void:
	if entry == null or StringUtils.is_blank(entry.body):
		return
	MarkdownHelper.copy_to_clipboard(entry.body)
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

static func sync_layout(host: Control, panel: PanelContainer, moving_border: MovingAccentBorder) -> void:
	if not is_instance_valid(host) or not is_instance_valid(panel) or not is_instance_valid(moving_border):
		return
	host.custom_minimum_size = panel.get_combined_minimum_size()
	var pad: int = Margin.ma_1
	var panel_size: Vector2 = panel.size
	if panel_size.x < 1.0 or panel_size.y < 1.0:
		panel_size = panel.get_combined_minimum_size()
	moving_border.set("layout_mode", 0)
	moving_border.position = panel.position - Vector2(pad, pad)
	moving_border.size = panel_size + Vector2(pad * 2.0, pad * 2.0)
	moving_border.sync_geometry_uniforms()
	pass
