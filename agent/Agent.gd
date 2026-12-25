class_name Agent
extends Control

## Agent main app — multi-session chat UI.

const TITLE: String = "GAI"
const SUBTITLE: String = "GAI Code Agent"

@onready var agent_toolbar: AgentToolbar = $Root/Toolbar
@onready var body_split: HSplitContainer = $Root/Body
@onready var agent_session_sidebar: AgentSessionSidebar = $Root/Body/Sidebar
@onready var chat_area_panel: Panel = $Root/Body/ChatArea
@onready var chat_scroll_node: ScrollContainer = $Root/Body/ChatArea/ChatScroll
@onready var chat_lists_container: MarginContainer = $Root/Body/ChatArea/ChatScroll/ChatListsContainer
@onready var input_bar: Control = $Root/Body/ChatArea/InputBar
@onready var input_wrap: PanelContainer = $Root/Body/ChatArea/InputBar/InputWrap
@onready var input_inner: Control = $Root/Body/ChatArea/InputBar/InputWrap/InputInner
@onready var input_field: CodeEdit = $Root/Body/ChatArea/InputBar/InputWrap/InputInner/InputField
@onready var send_button: Button = $Root/Body/ChatArea/InputBar/InputWrap/InputInner/SendButton

@onready var agent_chat_input := AgentChatInput.new()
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

	agent_toolbar.setup()
	trace_log.setup()
	agent_notification.setup()
	agent_session_sidebar.setup()
	agent_chat_view.setup(chat_scroll_node, chat_lists_container)

	agent_chat_input.setup(input_bar, input_wrap, input_inner, input_field, send_button)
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
	body_split.split_offset = AgentLayout.sidebar_default_width
	agent_session_sidebar.custom_minimum_size.x = AgentLayout.sidebar_min_width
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
	LogoHelper.apply_window_icon()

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
