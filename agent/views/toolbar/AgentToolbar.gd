class_name AgentToolbar
extends PanelContainer

## The workspace ends at the chat column whenever space permits. The open sky between
## actions and context switches absorbs the rest of the width, down to zero.

@onready var sky: ToolbarSky = $Sky
@onready var strip: ScrollContainer = $Strip
@onready var row: HBoxContainer = $Strip/ToolbarRow
@onready var identity: HBoxContainer = $Strip/ToolbarRow/Identity
@onready var logo_label: Label = $Strip/ToolbarRow/Identity/Logo
@onready var divider: ColorRect = $Strip/ToolbarRow/Identity/Divider
@onready var workspace_button: WorkspaceButton = $Strip/ToolbarRow/Identity/WorkspaceButton
@onready var actions: HBoxContainer = $Strip/ToolbarRow/Actions
@onready var editor_button: EditorButton = $Strip/ToolbarRow/Actions/EditorButtonWrap
@onready var workflow_button: Button = $Strip/ToolbarRow/Actions/WorkflowButton
@onready var note_button: Button = $Strip/ToolbarRow/Actions/NoteButton
@onready var browser_button: BrowserButton = $Strip/ToolbarRow/Actions/BrowserButton
@onready var search_button: Button = $Strip/ToolbarRow/Actions/SearchButton
@onready var spacer: Control = $Strip/ToolbarRow/ToolbarSpacer
@onready var context: PanelContainer = $Strip/ToolbarRow/Context
@onready var toggles: HBoxContainer = $Strip/ToolbarRow/Context/Toggles
@onready var memory_toggle: PromptToggle = $Strip/ToolbarRow/Context/Toggles/MemoryToggleButton
@onready var skill_toggle: PromptToggle = $Strip/ToolbarRow/Context/Toggles/SkillToggleButton
@onready var agent_prompt_toggle: PromptToggle = $Strip/ToolbarRow/Context/Toggles/AgentPromptToggleButton
@onready var system_prompt_toggle: PromptToggle = $Strip/ToolbarRow/Context/Toggles/SystemPromptToggleButton
@onready var utilities: HBoxContainer = $Strip/ToolbarRow/Utilities
@onready var log_button: Button = $Strip/ToolbarRow/Utilities/LogButton
@onready var visuals_button: VisualsButton = $Strip/ToolbarRow/Utilities/VisualsButton
@onready var theme_color_select: ThemeColorSelect = $Strip/ToolbarRow/Utilities/ThemeColorSelect
@onready var theme_toggle: ThemeToggle = $Strip/ToolbarRow/Utilities/ThemeToggleButton
@onready var setting_button: Button = $Strip/ToolbarRow/Utilities/SettingButton

@onready var caption_buttons: Array[Button] = [workflow_button, note_button, browser_button, log_button]
var captions: Array[String]
var caption_widths: Array[float] = []
var wide_width := 0.0
var spacing := -1.0


## Called by Agent after fonts, locale and display scale are available.
func setup() -> void:
	sky.setup(row, spacer)
	workspace_button.setup()
	editor_button.setup()
	browser_button.setup()
	visuals_button.setup()
	theme_color_select.setup()
	theme_toggle.setup()

	workflow_button.pressed.connect(WorkflowWindow.show_workflow)
	note_button.pressed.connect(NoteWindow.show_note)
	search_button.pressed.connect(SearchWindow.show_search)
	log_button.pressed.connect(LogWindow.show_log_window)
	setting_button.pressed.connect(AgentSettingWindow.show_setting)
	AgentEvents.events.search_shortcut_changed.connect(update_search_shortcut)
	update_search_shortcut()

	memory_toggle.setup(AgentSetting.get_memory_in_prompt_enabled(), AgentSetting.set_memory_in_prompt_enabled)
	skill_toggle.setup(AgentSetting.get_skill_in_prompt_enabled(), AgentSetting.set_skill_in_prompt_enabled)
	agent_prompt_toggle.setup(AgentSetting.get_agent_prompt_in_prompt_enabled(), AgentSetting.set_agent_prompt_in_prompt_enabled)
	system_prompt_toggle.setup(AgentSetting.get_system_prompt_in_prompt_enabled(), AgentSetting.set_system_prompt_in_prompt_enabled)

	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_actions)
	apply_theme()
	strip.resized.connect(fit_row)
	if NoteSetting.get_open_on_startup() and NoteSetting.has_note():
		SchedulerBus.schedule(NoteWindow.show_note, TimeUtils.MILLIS_PER_SECOND)
	pass


func update_search_shortcut() -> void:
	search_button.shortcut = ShortcutSetting.make_search_shortcut()
	search_button.tooltip_text = search_tooltip()
	pass


func search_tooltip() -> String:
	return I18n.t("agent.search.tooltip") + " (" + OS.get_keycode_string(ShortcutSetting.get_search_shortcut()) + ")"


func apply_theme() -> void:
	theme = SessionSidebarTheme.tooltip_theme()
	custom_minimum_size.y = AgentLayout.toolbar_height
	add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Colors.deep_surface))
	strip.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT, 0, Margin.ma_3))
	toggles.add_theme_constant_override("separation", Margin.ma_1)
	divider.color = Color(Colors.primary_text, 0.18)
	divider.custom_minimum_size = Vector2(ControlSize.border_xs, Typography.body_medium)
	var accent := AgentToolbarButton.ink()
	var group := StyleBoxHelper.create_style_box_flat(Color(accent, 0.055), ControlSize.radius_lg,
			Margin.ma_1, ControlSize.border_sm, Color(accent, 0.16), ControlSize.border_xs)
	context.add_theme_stylebox_override("panel", group)
	for button: Button in toggles.get_children():
		AgentToolbarButton.style_toggle(button)
	apply_logo_theme()
	sky.apply_theme()
	apply_actions()
	pass


func apply_actions() -> void:
	AgentToolbarButton.style_tool(workflow_button, I18n.t("agent.toolbar.open_workflow"), Icons.MDI_ACCOUNT_TREE)
	AgentToolbarButton.style_tool(note_button, I18n.t("note.tooltip"), Icons.MDI_STICKY_NOTE_2)
	AgentToolbarButton.style_tool(search_button, search_tooltip(), Icons.MDI_SEARCH)
	AgentToolbarButton.style_tool(log_button, I18n.t("agent.toolbar.view_log"), Icons.MDI_TERMINAL)
	AgentToolbarButton.style_tool(setting_button, I18n.t("agent.settings.tooltip"), Icons.MDI_SETTINGS)
	measure_labels()
	pass


func apply_logo_theme() -> void:
	var logo_font := FontVariation.new()
	logo_font.base_font = Fonts.bold()
	logo_font.spacing_glyph = Typography.letter_spacing_lg
	logo_label.text = Agent.TITLE
	logo_label.tooltip_text = Agent.SUBTITLE
	logo_label.add_theme_font_override("font", logo_font)
	logo_label.add_theme_font_size_override("font_size", Typography.title_medium)
	logo_label.add_theme_color_override("font_color", AgentToolbarButton.ink())
	pass


## Measure each caption in the actual font and locale. Each threshold includes
## enough room for a small patch of sky between the two sets of controls.
func measure_labels() -> void:
	captions = [I18n.t("agent.toolbar.workflow"), I18n.t("note.title"), I18n.t("browser.title"), I18n.t("common.log")]
	spacing = -1.0
	set_spacing(0.0)
	caption_widths.clear()
	for button: Button in caption_buttons:
		button.text = ""
	for index in caption_buttons.size():
		caption_buttons[index].text = captions[index]
		caption_widths.append(identity_width() + tools_width() + AgentLayout.toolbar_height + Margin.ma_3)
	set_spacing(1.0)
	wide_width = identity_width() + tools_width()
	fit_row()
	pass


func identity_width() -> int:
	return AgentLayout.chat_content_left - Margin.ma_3 - row.get_theme_constant("separation")


func tools_width() -> float:
	return row.get_minimum_size().x - identity.get_combined_minimum_size().x + 2 * Margin.ma_3


func fit_row() -> void:
	var width := strip.size.x
	set_spacing(clampf(inverse_lerp(caption_widths.back(), wide_width + 2 * AgentLayout.toolbar_height, width), 0.0, 1.0))
	var count := caption_widths.bsearch(width, false)
	for index in caption_buttons.size():
		caption_buttons[index].text = captions[index] if index < count else ""
	identity.custom_minimum_size.x = clampf(width - tools_width(), 0.0, identity_width())
	pass


func set_spacing(amount: float) -> void:
	if amount == spacing:
		return
	spacing = amount
	var group_gap := roundi(lerpf(Margin.ma_2, Margin.ma_3, amount))
	row.add_theme_constant_override("separation", group_gap)
	identity.add_theme_constant_override("separation", group_gap - Margin.ma_1)
	var gap := roundi(lerpf(Margin.ma_1, Margin.ma_3, amount))
	actions.add_theme_constant_override("separation", gap)
	utilities.add_theme_constant_override("separation", gap)
	for button: Button in toggles.get_children():
		button.custom_minimum_size.x = roundi(lerpf(ControlSize.md, ControlSize.lg, amount))
	pass
