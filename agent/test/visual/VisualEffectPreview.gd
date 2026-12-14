extends Control

## Unified visual-effect preview. Drives [VisualControl] by emitting real [AgentEvents]
## (same sequence as [AgentLoop]), with no direct effect-method calls.
##
## Effect buttons are grouped by function; each click creates a new agent session.
## Agent simulation payloads and playback live in [SimulateAgent].

const EFFECT_GROUPS: Array[Dictionary] = [
	{
		"title": "Core",
		"effects": [
			{"type": VisualControl.Type.JARVIS, "label": "Jarvis"},
			{"type": VisualControl.Type.TRANSFORMER, "label": "Transformer"},
		],
	},
	{
		"title": "Tools",
		"effects": [
			{"type": VisualControl.Type.REASONING_TREE, "label": "Reasoning Tree"},
			{"type": VisualControl.Type.TOOL_CONSTELLATION, "label": "Tool Constellation"},
			{"type": VisualControl.Type.CYBER_COMMAND_DECK, "label": "Cyber Command Deck"},
			{"type": VisualControl.Type.QUANTUM_CIRCUIT, "label": "Quantum Circuit"},
			{"type": VisualControl.Type.CIRCUIT_BOARD, "label": "Circuit Board"},
			{"type": VisualControl.Type.ORRERY, "label": "Orrery"},
		],
	},
	{
		"title": "Context",
		"effects": [
			{"type": VisualControl.Type.CONTEXT_MEMORY_RIVER, "label": "Context Memory River"},
			{"type": VisualControl.Type.MATRIX_RAIN, "label": "Matrix Rain"},
			{"type": VisualControl.Type.MATRIX_RAIN_3D, "label": "Matrix Rain 3D"},
			{"type": VisualControl.Type.PIANO_RHYTHM, "label": "Piano Rhythm"},
			{"type": VisualControl.Type.PROMPT_VORTEX, "label": "Prompt Vortex"},
			{"type": VisualControl.Type.WARPED_TEXT_WALL, "label": "Warped Text Wall"},
			{"type": VisualControl.Type.ASCII_CLOUD_BANNER, "label": "ASCII Cloud Banner"},
		],
	},
	{
		"title": "Space",
		"effects": [
			{"type": VisualControl.Type.PARTICLE_ASSEMBLY_ART, "label": "Particle Assembly Art"},
			{"type": VisualControl.Type.NEURAL_AURORA, "label": "Neural Aurora"},
			{"type": VisualControl.Type.SEMANTIC_BLACK_HOLE, "label": "Semantic Black Hole"},
			{"type": VisualControl.Type.EVENT_HORIZON, "label": "Event Horizon"},
			{"type": VisualControl.Type.STELLAR_FIELD, "label": "Stellar Field"},
			{"type": VisualControl.Type.GALAXY, "label": "Galaxy"},
			{"type": VisualControl.Type.SOLAR_SYSTEM, "label": "Solar System"},
			{"type": VisualControl.Type.SHELLS, "label": "Shells"},
			{"type": VisualControl.Type.PILLARS, "label": "Pillars"},
			{"type": VisualControl.Type.BLACK_RUBIKS_CUBE, "label": "Black Rubik's Cube"},
		],
	},
	{
		"title": "Geometry",
		"effects": [
			{"type": VisualControl.Type.GEOMETRIC_GENESIS, "label": "Geometric Genesis"},
			{"type": VisualControl.Type.CHROME_BLOB, "label": "Chrome Blob"},
			{"type": VisualControl.Type.LIQUID_FREQUENCY, "label": "Liquid Frequency"},
		],
	},
	{
		"title": "Styles",
		"effects": [
			{"type": VisualControl.Type.INK_LANDSCAPE, "label": "Ink Landscape"},
			{"type": VisualControl.Type.PIXEL_CITY, "label": "Pixel City"},
			{"type": VisualControl.Type.KINTSUGI, "label": "Kintsugi"},
			{"type": VisualControl.Type.HOLO_FOIL, "label": "Holo Foil"},
			{"type": VisualControl.Type.STAINED_GLASS, "label": "Stained Glass"},
			{"type": VisualControl.Type.SERVAL_LIFE_COAT, "label": "Serval Life Coat"},
			{"type": VisualControl.Type.VERTICAL_LINE_GLYPH_DITHER, "label": "Vertical-Line Glyph Dither"},
		],
	},
	{
		"title": "Physics",
		"effects": [
			{"type": VisualControl.Type.TAI_CHI, "label": "Tai Chi"},
			{"type": VisualControl.Type.FERROFLUID, "label": "Ferrofluid"},
			{"type": VisualControl.Type.SOAP_BUBBLES, "label": "Soap Bubbles"},
			{"type": VisualControl.Type.LAVA_LAMP, "label": "Lava Lamp"},
			{"type": VisualControl.Type.MURMURATION, "label": "Murmuration"},
			{"type": VisualControl.Type.SAND_DUNES, "label": "Sand Dunes"},
			{"type": VisualControl.Type.NOISE_TERRAIN, "label": "Noise Terrain"},
			{"type": VisualControl.Type.PERLIN_LANDSCAPE, "label": "Perlin Landscape"},
		],
	},
	{
		"title": "Instruments",
		"effects": [
			{"type": VisualControl.Type.GO_BOARD, "label": "Go Board"},
			{"type": VisualControl.Type.ABACUS, "label": "Abacus"},
		],
	},
	{
		"title": "Screen",
		"effects": [
			{"type": VisualControl.Type.FILTER_CAROUSEL, "label": "Filter Carousel"},
			{"type": VisualControl.Type.ELECTRONIC_CONTOURS, "label": "Electronic Contours"},
			{"type": VisualControl.Type.READING_LOUPE, "label": "Reading Loupe"},
			{"type": VisualControl.Type.PHOSPHOR_SCOPE, "label": "Phosphor Scope"},
			{"type": VisualControl.Type.HEAT_MIRAGE, "label": "Heat Mirage"},
			{"type": VisualControl.Type.EINK_REFRESH, "label": "E-ink Refresh"},
			{"type": VisualControl.Type.IMPOSSIBLE_ROOM, "label": "Impossible Room"},
			{"type": VisualControl.Type.PHASE_WEAVE, "label": "Phase Weave"},
			{"type": VisualControl.Type.TOPOLOGICAL_FOLD, "label": "Topological Fold"},
			{"type": VisualControl.Type.INTERFACE_DELAMINATION, "label": "Interface Delamination"},
			{"type": VisualControl.Type.ZERO_GRAVITY, "label": "Zero Gravity"},
			{"type": VisualControl.Type.RECURSIVE_REALITY_COLLAPSE, "label": "Recursive Reality Collapse"},
		],
	},
	{
		"title": "Simulation",
		"effects": [
			{"type": VisualControl.Type.RIPPLE_SURFACE, "label": "Ripple Surface"},
			{"type": VisualControl.Type.TURING_BLOOM, "label": "Turing Bloom"},
			{"type": VisualControl.Type.THERMAL_TRACE, "label": "Thermal Trace"},
			{"type": VisualControl.Type.INK_FLUID, "label": "Ink Fluid"},
			{"type": VisualControl.Type.GLASS_RAIN, "label": "Glass Rain"},
			{"type": VisualControl.Type.CHLADNI_PLATE, "label": "Chladni Plate"},
			{"type": VisualControl.Type.DATAMOSH, "label": "Datamosh"},
			{"type": VisualControl.Type.DARKROOM, "label": "Darkroom"},
			{"type": VisualControl.Type.PHYSARUM_NETWORK, "label": "Physarum Network"},
			{"type": VisualControl.Type.FALLING_SAND, "label": "Falling Sand"},
			{"type": VisualControl.Type.GAME_OF_LIFE, "label": "Game of Life"},
			{"type": VisualControl.Type.DOOM_FIRE, "label": "Doom Fire"},
			{"type": VisualControl.Type.CHROMA_FLUID_FIELD, "label": "Chroma Fluid Field"},
		],
	},
	{
		"title": "Energy",
		"effects": [
			{"type": VisualControl.Type.WARP_SPEED, "label": "Warp Speed"},
			{"type": VisualControl.Type.PIPES_3D, "label": "3D Pipes"},
			{"type": VisualControl.Type.FRACTAL_ZOOM, "label": "Fractal Zoom"},
			{"type": VisualControl.Type.TESLA_LIGHTNING, "label": "Tesla Lightning"},
			{"type": VisualControl.Type.EMBER_SNAP, "label": "Ember Snap"},
		],
	},
	{
		"title": "Game",
		"effects": [
			{"type": VisualControl.Type.RETRO_SHOOTER, "label": "Retro Shooter"},
			{"type": VisualControl.Type.CAT_3D, "label": "3D Cat"},
			{"type": VisualControl.Type.SHIBA_3D, "label": "3D Shiba Inu"},
		],
	},
]

@onready var background: ColorRect = $Background
@onready var visual_control: VisualControl = $VisualOverlay/VisualControl
@onready var title_label: Label = $UiLayer/Toolbar/Title
@onready var language_button: Button = $UiLayer/Scroll/Ui/Run/Controls/Language
@onready var hint_label: Label = $UiLayer/Scroll/Ui/Intro/Hint
@onready var status_label: Label = $UiLayer/Scroll/Ui/Run/Status
@onready var stop_button: Button = $UiLayer/Scroll/Ui/Run/Controls/Stop
@onready var theme_color_select_node: Button = $UiLayer/Scroll/Ui/Run/Controls/ThemeColorSelect
@onready var theme_toggle_button: Button = $UiLayer/Scroll/Ui/Run/Controls/ThemeToggle
@onready var payload_label: Label = $UiLayer/Scroll/Ui/Run/Payload/PayloadLabel
@onready var small_payload_button: Button = $UiLayer/Scroll/Ui/Run/Payload/SmallPayload
@onready var large_payload_button: Button = $UiLayer/Scroll/Ui/Run/Payload/LargePayload
@onready var effects_label: Label = $UiLayer/Scroll/Ui/Effects/Label
@onready var effect_groups: VBoxContainer = $UiLayer/Scroll/Ui/Effects/Groups
@onready var bottom_nature_group: VBoxContainer = $UiLayer/BottomNature
var theme_toggle: ThemeToggle = ThemeToggle.new()
var theme_color_select: ThemeColorSelect = ThemeColorSelect.new()

var demo_generation: int = 0
var simulate_agent := SimulateAgent.new()
var play_buttons: Array[Button] = []
var section_labels: Array[Label] = []


func _ready() -> void:
	TransformerController.complete_animation_on_agent_end = true
	TaiChi.complete_animation_on_agent_end = true
	I18nHelper.init_i18n()
	# Tokens start at their 100% design values; read the user's scale before any control is styled.
	DisplayScale.apply_ui_scale()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	AgentSessionManager.load_from_disk()
	theme_color_select.setup(theme_color_select_node)
	theme_toggle.setup(theme_toggle_button)
	setup_payload_buttons()
	build_effect_buttons()
	stop_button.pressed.connect(on_stop_pressed)
	language_button.pressed.connect(on_language_pressed)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.locale_changed.connect(apply_locale)
	apply_locale()
	apply_theme()
	set_status("Pick an effect button to create an agent and stream simulated AgentEvents.")
	pass


func _exit_tree() -> void:
	TransformerController.complete_animation_on_agent_end = false
	TaiChi.complete_animation_on_agent_end = false
	pass


func setup_payload_buttons() -> void:
	var payload_group := ButtonGroup.new()
	small_payload_button.button_group = payload_group
	large_payload_button.button_group = payload_group
	small_payload_button.button_pressed = true
	small_payload_button.toggled.connect(on_payload_toggled)
	large_payload_button.toggled.connect(on_payload_toggled)
	pass


func on_payload_toggled(pressed: bool) -> void:
	if not pressed:
		return
	apply_theme()
	pass


func build_effect_buttons() -> void:
	for group: Dictionary in EFFECT_GROUPS:
		add_effect_group(effect_groups, group)
	for group: Dictionary in nature_effect_groups():
		add_effect_group(bottom_nature_group, group)
	pass


## NatureVisuals owns the theme-aware membership; the preview only supplies visible labels.
## Night holds the dark-background visuals and Day the light-background ones.
func nature_effect_groups() -> Array[Dictionary]:
	return [
		{"title": "Night", "effects": nature_effect_specs(NatureVisuals.DARK_TYPES)},
		{"title": "Day", "effects": nature_effect_specs(NatureVisuals.LIGHT_TYPES)},
	]


func nature_effect_specs(types: Array[VisualControl.Type]) -> Array[Dictionary]:
	var effects: Array[Dictionary] = []
	for visual_type: VisualControl.Type in types:
		effects.append({"type": visual_type})
	return effects


## A category is one table row: a fixed title column on the left, then its effect buttons,
## which wrap inside the button area so every line keeps the same columns.
func add_effect_group(target_group: VBoxContainer, group: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", Margin.ma_2)
	target_group.add_child(row)
	var heading := Label.new()
	heading.text = "%s：" % str(group["title"])
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Keep the title the height of one button row so it centers on the first line, not the block.
	heading.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	section_labels.append(heading)
	row.add_child(heading)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", Margin.ma_2)
	flow.add_theme_constant_override("v_separation", Margin.ma_4)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(flow)
	for spec: Dictionary in group["effects"]:
		var button := make_effect_button(int(spec["type"]))
		flow.add_child(button)
		play_buttons.append(button)
	pass


func make_effect_button(visual_type: int) -> Button:
	var button := Button.new()
	button.set_meta("visual_type", visual_type)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: start_demo(visual_type as VisualControl.Type, selected_turn_count(), selected_large_payload()))
	return button


func apply_locale() -> void:
	language_button.text = "English" if I18n.get_locale() == I18n.ZH else "中文"
	language_button.tooltip_text = "Switch effect language"
	for button: Button in play_buttons:
		button.text = visual_type_label(int(button.get_meta("visual_type")))
	apply_theme()
	pass


func on_language_pressed() -> void:
	var locale := I18n.EN if I18n.get_locale() == I18n.ZH else I18n.ZH
	var config: I18nHelper.LocaleConfig = I18nHelper.LOCALE_PATHS[locale]
	I18n.set_locale(config.locale_path)
	pass


func selected_large_payload() -> bool:
	return large_payload_button.button_pressed


func selected_turn_count() -> int:
	return SimulateAgent.LARGE_TURNS if selected_large_payload() else SimulateAgent.SMALL_TURNS


func apply_theme() -> void:
	background.color = Colors.app_background
	title_label.add_theme_font_override("font", Fonts.semibold())
	title_label.add_theme_font_size_override("font_size", Typography.title_large)
	title_label.add_theme_color_override("font_color", Colors.primary_text)
	for label: Label in [hint_label, status_label, payload_label, effects_label]:
		label.add_theme_font_override("font", Fonts.regular())
		label.add_theme_font_size_override("font_size", Typography.body_medium)
		label.add_theme_color_override("font_color", Colors.secondary_text)
	payload_label.add_theme_color_override("font_color", Colors.primary_text)
	for label: Label in section_labels:
		label.add_theme_font_override("font", Fonts.medium())
		label.add_theme_font_size_override("font_size", Typography.label_large)
		label.add_theme_color_override("font_color", Colors.primary_text)
	style_toolbar_button(stop_button)
	style_toolbar_button(language_button)
	for button: Button in play_buttons:
		style_toolbar_button(button)
	for button: Button in [small_payload_button, large_payload_button]:
		style_payload_button(button)
	align_effect_columns()
	pass


## Table alignment: one shared title column and one shared button width, so titles end at the
## same x and every button column lines up across categories.
func align_effect_columns() -> void:
	var font := Fonts.medium()
	var font_size := Typography.label_large
	var title_column := 0.0
	for label: Label in section_labels:
		title_column = maxf(title_column, text_width(font, font_size, label.text))
	var button_column := 0.0
	var button_height := 0.0
	for button: Button in play_buttons:
		var padding: Vector2 = button.get_theme_stylebox("normal").get_minimum_size()
		button_column = maxf(button_column, text_width(font, font_size, button.text) + padding.x)
		button_height = maxf(button_height, font.get_height(font_size) + padding.y)
	for button: Button in play_buttons:
		button.custom_minimum_size.x = button_column
	for label: Label in section_labels:
		label.custom_minimum_size = Vector2(title_column, button_height)
	pass


func text_width(font: Font, font_size: int, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func style_toolbar_button(button: Button) -> void:
	button.add_theme_font_override("font", Fonts.medium())
	button.add_theme_font_size_override("font_size", Typography.label_large)
	var normal := StyleBoxHelper.create_style_box_flat(Colors.control_surface, ControlSize.radius_md, Margin.ma_2, Margin.ma_1, Colors.outline, ControlSize.border_xs)
	ButtonStyle.apply_style(button, normal,
		StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.promote(Colors.control_surface, Weights.w_2)),
		StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.demote(Colors.control_surface, Weights.w_2)))
	ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.primary_text, ThemeColor.accent_theme_color())
	pass


func style_payload_button(button: Button) -> void:
	button.add_theme_font_override("font", Fonts.medium())
	button.add_theme_font_size_override("font_size", Typography.label_large)
	var normal := StyleBoxHelper.create_style_box_flat(Colors.control_surface, ControlSize.radius_md, Margin.ma_2, Margin.ma_1, Colors.outline, ControlSize.border_xs)
	var selected := StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.promote(Colors.control_surface, Weights.w_2), ThemeColor.accent_theme_color())
	if button.button_pressed:
		ButtonStyle.apply_style(button, selected, selected, selected)
		ButtonStyle.apply_font_colors(button, ThemeColor.accent_theme_color(), ThemeColor.accent_theme_color(), ThemeColor.accent_theme_color())
	else:
		ButtonStyle.apply_style(button, normal,
			StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.promote(Colors.control_surface, Weights.w_2)),
			StyleBoxHelper.duplicate_with_bg_color(normal, ThemeColor.demote(Colors.control_surface, Weights.w_2)))
		ButtonStyle.apply_font_colors(button, Colors.secondary_text, Colors.primary_text, ThemeColor.accent_theme_color())
	pass


func set_status(text: String) -> void:
	status_label.text = text
	pass


func on_stop_pressed() -> void:
	stop_demo("Stopped.", true)
	pass


func start_demo(visual_type: VisualControl.Type, turn_count: int, large: bool) -> void:
	select_visual(visual_type)
	var session := AgentSessionManager.create_session()
	simulate_agent.active_session_ids.append(session.id)
	var generation := demo_generation
	var is_active := func() -> bool: return demo_generation == generation
	await simulate_agent.run_agent_events(self, session.id, turn_count, large, is_active, set_status, visual_label())
	var session_ids: Array[int] = [session.id]
	simulate_agent.delete_sessions(session_ids)
	pass


func select_visual(visual_type: VisualControl.Type) -> void:
	if AgentSetting.get_visual_type() != visual_type:
		AgentSetting.set_visual_type(visual_type as int)
	pass


func stop_demo(status_text: String, as_error: bool = false) -> void:
	demo_generation += 1
	var session_ids := simulate_agent.active_session_ids.duplicate()
	# The preview owns these synthetic runtimes, so remove them before publishing the
	# terminal event. Emitting agent_end here lets RuntimeManager persist asynchronously and
	# makes session_stop timing depend on persistence instead of the preview's stop button.
	simulate_agent.delete_sessions(session_ids)
	if as_error:
		for session_id: int in session_ids:
			if session_id != 0:
				AgentEvents.events.session_stop.emit(session_id, "Stop.")
	if StringUtils.is_not_blank(status_text):
		set_status(status_text)
	pass


func visual_label() -> String:
	var visual_type := AgentSetting.get_visual_type()
	return visual_type_label(visual_type)


func visual_type_label(visual_type: int) -> String:
	var visual_name := str(VisualControl.Type.find_key(visual_type))
	if visual_name.is_empty():
		return I18n.t("agent.toolbar.visual_none")
	return I18n.t("agent.toolbar.visual_" + visual_name.to_lower())
