class_name Agent
extends Control

## Agent main app — multi-session chat UI.

const TITLE: String = "GAI"
const SUBTITLE: String = "GAI Code Agent"

@onready var toolbar_panel: PanelContainer = $Root/Toolbar
@onready var toolbar_row: HBoxContainer = $Root/Toolbar/ToolbarRow
@onready var toolbar_logo: Label = $Root/Toolbar/ToolbarRow/Logo
@onready var body_split: HSplitContainer = $Root/Body
@onready var sidebar_panel: PanelContainer = $Root/Body/Sidebar
@onready var chat_area_panel: Panel = $Root/Body/ChatArea
@onready var pinned_header: Label = $Root/Body/Sidebar/SidebarVBox/SessionListScroll/SessionList/PinnedHeader
@onready var pinned_list: VBoxContainer = $Root/Body/Sidebar/SidebarVBox/SessionListScroll/SessionList/PinnedList
@onready var pinned_placeholder: Label = $Root/Body/Sidebar/SidebarVBox/SessionListScroll/SessionList/PinnedPlaceholder
@onready var pinned_separator: HSeparator = $Root/Body/Sidebar/SidebarVBox/SessionListScroll/SessionList/PinnedSeparator
@onready var unpinned_header: Label = $Root/Body/Sidebar/SidebarVBox/SessionListScroll/SessionList/UnpinnedHeader
@onready var unpinned_list: VBoxContainer = $Root/Body/Sidebar/SidebarVBox/SessionListScroll/SessionList/UnpinnedList
@onready var session_list_scroll: ScrollContainer = $Root/Body/Sidebar/SidebarVBox/SessionListScroll
@onready var new_session_button: Button = $Root/Body/Sidebar/SidebarVBox/NewSessionButton
@onready var chat_scroll_node: ScrollContainer = $Root/Body/ChatArea/ChatScroll
@onready var chat_lists_container: MarginContainer = $Root/Body/ChatArea/ChatScroll/ChatListsContainer
@onready var token_usage_wrap: PanelContainer = $Root/Toolbar/ToolbarRow/TokenUsageWrap
@onready var memory_toggle_button: Button = $Root/Toolbar/ToolbarRow/MemoryToggleWrap/MemoryToggleButton
@onready var visuals_button_node: Button = $Root/Toolbar/ToolbarRow/VisualsButtonWrap/VisualsButton
@onready var agent_prompt_toggle_button: Button = $Root/Toolbar/ToolbarRow/AgentPromptToggleWrap/AgentPromptToggleButton
@onready var system_prompt_toggle_button: Button = $Root/Toolbar/ToolbarRow/SystemPromptToggleWrap/SystemPromptToggleButton
@onready var skill_toggle_button: Button = $Root/Toolbar/ToolbarRow/SkillToggleWrap/SkillToggleButton
@onready var input_bar: Control = $Root/Body/ChatArea/InputBar
@onready var input_wrap: PanelContainer = $Root/Body/ChatArea/InputBar/InputWrap
@onready var input_inner: Control = $Root/Body/ChatArea/InputBar/InputWrap/InputInner
@onready var input_field: CodeEdit = $Root/Body/ChatArea/InputBar/InputWrap/InputInner/InputField
@onready var send_button: Button = $Root/Body/ChatArea/InputBar/InputWrap/InputInner/SendButton
@onready var workspace_button_node: Button = $Root/Toolbar/ToolbarRow/WorkspaceButton
@onready var workflow_button_node: Button = $Root/Toolbar/ToolbarRow/WorkflowButton
@onready var editor_button_node: Button = $Root/Toolbar/ToolbarRow/EditorButtonWrap/EditorButton
@onready var editor_select_button_node: Button = $Root/Toolbar/ToolbarRow/EditorButtonWrap/EditorSelectButton
@onready var note_button_node: Button = $Root/Toolbar/ToolbarRow/NoteButton
@onready var browser_button_node: Button = $Root/Toolbar/ToolbarRow/BrowserButton
@onready var search_button_node: Button = $Root/Toolbar/ToolbarRow/SearchButtonWrap/SearchButton
@onready var log_button_node: Button = $Root/Toolbar/ToolbarRow/LogButtonWrap/LogButton
@onready var theme_color_select_node: Button = $Root/Toolbar/ToolbarRow/ThemeColorSelectWrap/ThemeColorSelect
@onready var theme_toggle_button: Button = $Root/Toolbar/ToolbarRow/ThemeToggleWrap/ThemeToggleButton
@onready var setting_button_node: Button = $Root/Toolbar/ToolbarRow/AgentSettingWrap/SettingButton
@onready var agent_setting_wrap: MarginContainer = $Root/Toolbar/ToolbarRow/AgentSettingWrap

var agent_toolbar: AgentToolbar = AgentToolbar.new()
var workspace_button: WorkspaceButton = WorkspaceButton.new()
var workflow_button: WorkflowButton = WorkflowButton.new()
var editor_button: EditorButton = EditorButton.new()
var note_button: NoteButton = NoteButton.new()
var browser_button: BrowserButton = BrowserButton.new()
var search_button: SearchButton = SearchButton.new()
var log_button: LogButton = LogButton.new()
var agent_chat_input: AgentChatInput = AgentChatInput.new()
var theme_toggle: ThemeToggle = ThemeToggle.new()
var theme_color_select: ThemeColorSelect = ThemeColorSelect.new()
var visuals_button: VisualsButton = VisualsButton.new()
var skill_toggle: SkillToggle = SkillToggle.new()
var agent_prompt_toggle: AgentPromptToggle = AgentPromptToggle.new()
var system_prompt_toggle: SystemPromptToggle = SystemPromptToggle.new()
var compaction_button: CompactionButton = CompactionButton.new()
var memory_toggle: MemoryToggle = MemoryToggle.new()
var setting_button: SettingButton = SettingButton.new()
var agent_session_sidebar: AgentSessionSidebar = AgentSessionSidebar.new()
var agent_chat_view: AgentChatView = AgentChatView.new()
var agent_notification: AgentNotification = AgentNotification.new()
var trace_log: TraceLog = TraceLog.new()
var sense_input: SenseInput = SenseInput.new()
var window_state: WindowState = WindowState.new()


func _ready() -> void:
	DataMigrationManager.bootstrap()
	I18nHelper.init_i18n()
	DisplayScale.apply_ui_scale()
	AgentLayout.refresh()
	apply_layout()
	apply_theme()
	window_state.setup(get_window())
	get_window().window_input.connect(on_window_input)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.ui_scale_changed.connect(on_ui_scale_changed)
	
	agent_toolbar.setup(toolbar_panel, toolbar_logo, workspace_button_node)
	trace_log.setup()
	agent_notification.setup()
	agent_session_sidebar.setup(pinned_header, pinned_list, pinned_separator,
			unpinned_header, unpinned_list, session_list_scroll, new_session_button, sidebar_panel,
			pinned_placeholder)
	compaction_button.setup(token_usage_wrap)
	memory_toggle.setup(memory_toggle_button)
	visuals_button.setup(visuals_button_node)
	skill_toggle.setup(skill_toggle_button)
	agent_prompt_toggle.setup(agent_prompt_toggle_button)
	system_prompt_toggle.setup(system_prompt_toggle_button)
	agent_chat_view.setup(chat_scroll_node, chat_lists_container)

	agent_chat_input.setup(input_bar, input_wrap, input_inner, input_field, send_button)
	theme_color_select.setup(theme_color_select_node)
	theme_toggle.setup(theme_toggle_button)
	setting_button.setup(setting_button_node)
	workspace_button.setup(workspace_button_node)
	workflow_button.setup(workflow_button_node)
	editor_button.setup(editor_button_node, editor_select_button_node, workspace_button_node)
	note_button.setup(note_button_node)
	browser_button.setup(browser_button_node)
	search_button.setup(search_button_node)
	log_button.setup(log_button_node)
	sense_input.setup()
	gdf.callable_deferred(apply_theme)
	# session
	agent_session_sidebar.reload_sessions()
	WebServer.async_start()
	pass


func _exit_tree() -> void:
	sense_input.shutdown()
	pass


## Broadcast the root window's ui_cancel action; interested UI components own the response.
func on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		AgentEvents.events.ui_cancel.emit()
	pass


func on_ui_scale_changed(_scale: float) -> void:
	AgentLayout.refresh()
	apply_layout()
	pass


func apply_layout() -> void:
	toolbar_panel.custom_minimum_size.y = AgentLayout.toolbar_height
	body_split.split_offset = AgentLayout.sidebar_default_width
	sidebar_panel.custom_minimum_size.x = AgentLayout.sidebar_min_width
	toolbar_row.add_theme_constant_override("separation", Margin.ma_4)
	agent_setting_wrap.add_theme_constant_override("margin_right", Margin.ma_3)
	chat_lists_container.add_theme_constant_override("margin_left", Margin.ma_5)
	chat_lists_container.add_theme_constant_override("margin_right", Margin.ma_5)
	chat_lists_container.add_theme_constant_override("margin_top", Margin.ma_3)
	chat_lists_container.add_theme_constant_override("margin_bottom", Margin.ma_2)
	pass


func apply_theme() -> void:
	var app_theme := Theme.new()
	app_theme.default_font = Fonts.regular()
	app_theme.default_font_size = Typography.body_medium
	theme = app_theme
	apply_window_icon()
	
	chat_area_panel.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Colors.app_background))
	chat_area_panel.queue_redraw()
	add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(Colors.app_background))
	if OSUtils.is_windows():
		NativeOS.apply_title_bar_dark_mode(DisplayServer.MAIN_WINDOW_ID, ThemeColor.is_dark_theme())
		gdf.callable_deferred(apply_main_window_chrome)
	pass


## Boot starts borderless (see project.godot) so the splash phase has no title bar.
func apply_main_window_chrome() -> void:
	var app_title := str(ProjectSettings.get_setting("application/config/name", TITLE))
	DisplayServer.window_set_title(app_title, DisplayServer.MAIN_WINDOW_ID)
	get_window().borderless = false
	pass


func apply_window_icon() -> void:
	var icon := LogoHelper.load_logo_image_for_size(ControlSize.image_md)
	if icon == null:
		return
	DisplayServer.window_set_icon(icon, DisplayServer.MAIN_WINDOW_ID)
	pass
