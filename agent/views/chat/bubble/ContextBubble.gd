class_name ContextBubble
extends BubbleContainer

## Context chat bubble for the system prompt, the skill index, memory, AGENTS.md, and the
## compaction summary — expand/collapse with Markdown preview. Session / toolbar toggles live in
## SystemPromptToggle, SkillToggle, MemoryToggle, and AgentPromptToggle.

var markdown_label: MarkdownRichTextLabel

const PREVIEW_LINES: int = 8
var expanded: bool = false
var expand_button: Button


static func needs_expand(body: String) -> bool:
	return StringUtils.is_not_blank(body) and StringUtils.first_lines(body, PREVIEW_LINES) != body


func panel_color() -> Color:
	return Colors.blue_grey_surface


func apply(session_id: int, entry: ChatEntry) -> void:
	apply_panel_style(panel_color())

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", Margin.ma_2)
	add_child(vbox)

	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", Margin.ma_2)

	var title_label: Label = Label.new()
	title_label.text = entry.title
	title_label.add_theme_color_override("font_color", Colors.secondary_text)
	title_label.add_theme_font_size_override("font_size", Typography.label_medium)
	header.add_child(title_label)

	expand_button = Button.new()
	style_expand_button(expand_button)
	expand_button.pressed.connect(on_expand_pressed.bind(entry))
	header.add_child(expand_button)

	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(spacer)

	var delete_button: Button = Button.new()
	delete_button.name = "DeleteButton"
	delete_button.text = I18n.t("common.delete")
	style_header_button(delete_button, Colors.info_surface, I18n.t("agent.chat.delete_context_tooltip"), ControlSize.xl)
	delete_button.pressed.connect(on_delete_pressed.bind(session_id, entry))
	header.add_child(delete_button)

	vbox.add_child(header)

	markdown_label = MarkdownHelper.create_rich_text_label(
		Colors.secondary_text,
		StringUtils.EMPTY,
		AgentSetting.get_markdown_enabled()
	)
	vbox.add_child(markdown_label)
	refresh(entry)
	pass


static func on_delete_pressed(session_id: int, entry: ChatEntry) -> void:
	AgentSessionManager.delete_chat_from_entry(session_id, entry)
	pass


func on_expand_pressed(entry: ChatEntry) -> void:
	expanded = not expanded
	refresh(entry)
	pass


func refresh(entry: ChatEntry) -> void:
	if not is_instance_valid(markdown_label) or entry == null:
		return
	var can_expand: bool = needs_expand(entry.body)
	var display: String = entry.body if expanded or not can_expand else StringUtils.first_lines(entry.body, PREVIEW_LINES)
	markdown_label.visible = StringUtils.is_not_blank(entry.body)
	MarkdownHelper.update_rich_text_label_text(markdown_label, display, AgentSetting.get_markdown_enabled())

	if is_instance_valid(expand_button):
		expand_button.visible = can_expand
		if can_expand:
			if expanded:
				expand_button.text = I18n.t("common.collapse")
				expand_button.tooltip_text = I18n.t("agent.chat.collapse_tooltip")
			else:
				var hidden_lines: int = BubblePreview.hidden_line_count(entry.body, PREVIEW_LINES)
				expand_button.text = StringUtils.format(
					I18n.t("agent.chat.expand_lines"),
					hidden_lines,
					"" if hidden_lines == 1 else "s"
				)
				expand_button.tooltip_text = I18n.t("agent.chat.expand_tooltip")
	pass


static func style_expand_button(button: Button) -> void:
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, ControlSize.xs)
	button.add_theme_font_size_override("font_size", Typography.label_small)
	var theme_color := ThemeColor.accent_theme_color()
	ButtonStyle.apply_font_colors(button, theme_color, ThemeColor.promote(theme_color, Weights.w_2), ThemeColor.demote(theme_color, Weights.w_2))

	# Pressed looks exactly like hover here, so the two states share one box.
	apply_cached_button_style(button, &"agent.chat.context.expand", create_expand_normal_style,
		create_expand_hover_style, create_expand_hover_style)
	pass


static func create_expand_normal_style() -> StyleBoxFlat:
	return StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, 0, Margin.ma_1, Margin.ma_0)


static func create_expand_hover_style() -> StyleBoxFlat:
	var style := StyleBoxHelper.duplicate_with_bg_color(create_expand_normal_style(), ThemeColor.alpha_theme_color(0.12))
	style.set_corner_radius_all(ControlSize.radius_sm)
	return style
