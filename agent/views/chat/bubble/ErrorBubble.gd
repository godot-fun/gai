class_name ErrorBubble
extends BubbleContainer

## Error bubble with optional resume action for the agent chat history.

var markdown_label: MarkdownRichTextLabel
var resume_button: Button

const MAX_LINES: int = 28

func panel_color() -> Color:
	return Colors.surface


func apply(session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var title_label: Label = Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", Colors.secondary_text)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	vbox.add_child(title_label)

	markdown_label = MarkdownHelper.create_rich_text_label(
			Colors.error,
			StringUtils.EMPTY,
			AgentSetting.get_markdown_enabled()
	)
	vbox.add_child(markdown_label)
	refresh(entry)

	if is_resumable(entry.body):
		resume_button = Button.new()
		resume_button.text = I18n.t("common.resume")
		resume_button.tooltip_text = I18n.t("agent.chat.resume_tooltip")
		resume_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		resume_button.disabled = RuntimeManager.is_running(session_id)
		style_resume_button(resume_button)
		resume_button.pressed.connect(on_resume_pressed.bind(session_id, entry))
		vbox.add_child(resume_button)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	var display: String = StringUtils.first_lines(entry.body, MAX_LINES)
	MarkdownHelper.update_rich_text_label_text(markdown_label, display, AgentSetting.get_markdown_enabled())
	pass


static func refresh_resume_buttons(chat_list: VBoxContainer, running: bool) -> void:
	for child in chat_list.get_children():
		if not child is ErrorBubble:
			continue
		var error_bubble := child as ErrorBubble
		if is_instance_valid(error_bubble.resume_button):
			error_bubble.resume_button.disabled = running
	pass


static func is_resumable(message: String) -> bool:
	return message != "session is busy"


static func on_resume_pressed(session_id: int, entry: ChatEntry) -> void:
	if RuntimeManager.is_running(session_id):
		Alert.alert(I18n.t("agent.chat.session_busy"), Colors.error)
		return
	AgentSessionManager.delete_chat_from_entry(session_id, entry)
	RuntimeManager.resume_agent(session_id)
	pass


static func style_resume_button(button: Button) -> void:
	button.custom_minimum_size = Vector2(0, ControlSize.md)
	button.add_theme_font_size_override("font_size", Typography.label_large)

	var theme_color := ThemeColor.accent_theme_color()
	ButtonStyle.apply_font_colors(button, theme_color, ThemeColor.promote(theme_color, Weights.w_2), ThemeColor.demote(theme_color, Weights.w_2))

	apply_cached_button_style(button, &"agent.chat.error.resume", create_resume_normal_style,
		create_resume_hover_style, create_resume_pressed_style)
	pass


static func create_resume_normal_style() -> StyleBoxFlat:
	return StyleBoxHelper.create_style_box_flat(ThemeColor.alpha_theme_color(0.08), 5,
		Margin.ma_3, Margin.ma_1, ThemeColor.alpha_theme_color(0.35), ControlSize.border_xs)


static func create_resume_hover_style() -> StyleBoxFlat:
	return StyleBoxHelper.duplicate_with_bg_color(create_resume_normal_style(),
		ThemeColor.alpha_theme_color(0.16), ThemeColor.alpha_theme_color(0.55))


static func create_resume_pressed_style() -> StyleBoxFlat:
	return StyleBoxHelper.duplicate_with_bg_color(create_resume_normal_style(), ThemeColor.alpha_theme_color(0.22))


static func create_resume_disabled_style() -> StyleBoxFlat:
	return StyleBoxHelper.duplicate_with_bg_color(create_resume_normal_style(),
		ThemeColor.alpha_theme_color(0.04), ThemeColor.alpha_theme_color(0.12))
