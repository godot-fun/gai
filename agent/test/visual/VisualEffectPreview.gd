extends Control

## Unified visual-effect preview. Drives [VisualLayer] by emitting real [AgentEvents]
## (same sequence as [AgentLoop]), with no direct effect-method calls.
##
## Effect buttons are grouped by function; each click creates a new agent session.
## Agent simulation payloads and playback live in [SimulateAgent].

## When reordering groups or effects within a group, update [enum Visuals.Type]
## in the same order so the toolbar matches this preview.
const EFFECT_GROUPS: Array[Dictionary] = [
	{
		"title": "Core",
		"effects": [
			{"type": Visuals.Type.JARVIS, "label": "Jarvis"},
			{"type": Visuals.Type.TRANSFORMER, "label": "Transformer"},
		],
	},
	{
		"title": "Tools",
		"effects": [
			{"type": Visuals.Type.REASONING_TREE, "label": "Reasoning Tree"},
			{"type": Visuals.Type.TOOL_CONSTELLATION, "label": "Tool Constellation"},
			{"type": Visuals.Type.EARTH_DISPATCH, "label": "Earth Dispatch"},
			{"type": Visuals.Type.QUANTUM_CIRCUIT, "label": "Quantum Circuit"},
			{"type": Visuals.Type.CIRCUIT_BOARD, "label": "Circuit Board"},
			{"type": Visuals.Type.ORRERY, "label": "Orrery"},
		],
	},
	{
		"title": "Context",
		"effects": [
			{"type": Visuals.Type.CONTEXT_MEMORY_RIVER, "label": "Context Memory River"},
			{"type": Visuals.Type.MATRIX_RAIN, "label": "Matrix Rain"},
			{"type": Visuals.Type.MATRIX_RAIN_3D, "label": "Matrix Rain 3D"},
			{"type": Visuals.Type.PIANO_RHYTHM, "label": "Piano Rhythm"},
			{"type": Visuals.Type.PROMPT_VORTEX, "label": "Prompt Vortex"},
			{"type": Visuals.Type.WARPED_TEXT_WALL, "label": "Warped Text Wall"},
			{"type": Visuals.Type.ASCII_CLOUD_BANNER, "label": "ASCII Cloud Banner"},
		],
	},
	{
		"title": "Space",
		"effects": [
			{"type": Visuals.Type.NEURAL_AURORA, "label": "Neural Aurora"},
			{"type": Visuals.Type.SEMANTIC_BLACK_HOLE, "label": "Semantic Black Hole"},
			{"type": Visuals.Type.EVENT_HORIZON, "label": "Event Horizon"},
			{"type": Visuals.Type.STELLAR_FIELD, "label": "Stellar Field"},
			{"type": Visuals.Type.GALAXY, "label": "Galaxy"},
			{"type": Visuals.Type.SOLAR_SYSTEM, "label": "Solar System"},
			{"type": Visuals.Type.SHELLS, "label": "Shells"},
			{"type": Visuals.Type.PILLARS, "label": "Pillars"},
		],
	},
	{
		"title": "Geometry",
		"effects": [
			{"type": Visuals.Type.PARTICLE_ASSEMBLY_ART, "label": "Particle Assembly Art"},
			{"type": Visuals.Type.BLACK_RUBIKS_CUBE, "label": "Black Rubik's Cube"},
			{"type": Visuals.Type.GEOMETRIC_GENESIS, "label": "Geometric Genesis"},
			{"type": Visuals.Type.CHROME_BLOB, "label": "Chrome Blob"},
			{"type": Visuals.Type.LIQUID_FREQUENCY, "label": "Liquid Frequency"},
		],
	},
	{
		"title": "Styles",
		"effects": [
			{"type": Visuals.Type.INK_LANDSCAPE, "label": "Ink Landscape"},
			{"type": Visuals.Type.HOLO_FOIL, "label": "Holo Foil"},
			{"type": Visuals.Type.SERVAL_LIFE_COAT, "label": "Gilded Silk"},
		],
	},
	{
		"title": "Nature",
		"effects": [
			{"type": Visuals.Type.AURORA_FJORD, "label": "Aurora Fjord"},
			{"type": Visuals.Type.SAND_DUNES, "label": "Sand Dunes"},
			{"type": Visuals.Type.NOISE_TERRAIN, "label": "Noise Terrain"},
		],
	},
	{
		"title": "Pixel",
		"effects": [
			{"type": Visuals.Type.PIXEL_CITY, "label": "Pixel City"},
			{"type": Visuals.Type.VERTICAL_LINE_GLYPH_DITHER, "label": "Vertical-Line Glyph Dither"},
		],
	},
	{
		"title": "Physics",
		"effects": [
			{"type": Visuals.Type.TAI_CHI, "label": "Tai Chi"},
			{"type": Visuals.Type.SOAP_BUBBLES, "label": "Soap Bubbles"},
			{"type": Visuals.Type.LAVA_LAMP, "label": "Lava Lamp"},
			{"type": Visuals.Type.MURMURATION, "label": "Murmuration"},
			{"type": Visuals.Type.PERLIN_LANDSCAPE, "label": "Perlin Landscape"},
		],
	},
	{
		"title": "Instruments",
		"effects": [
			{"type": Visuals.Type.GO_BOARD, "label": "Go Board"},
			{"type": Visuals.Type.ABACUS, "label": "Abacus"},
		],
	},
	{
		"title": "Screen",
		"effects": [
			{"type": Visuals.Type.FILTER_CAROUSEL, "label": "Filter Carousel"},
			{"type": Visuals.Type.ELECTRONIC_CONTOURS, "label": "Electronic Contours"},
			{"type": Visuals.Type.READING_LOUPE, "label": "Reading Loupe"},
			{"type": Visuals.Type.PHOSPHOR_SCOPE, "label": "Phosphor Scope"},
			{"type": Visuals.Type.HEAT_MIRAGE, "label": "Heat Mirage"},
			{"type": Visuals.Type.EINK_REFRESH, "label": "E-ink Refresh"},
			{"type": Visuals.Type.IMPOSSIBLE_ROOM, "label": "Impossible Room"},
			{"type": Visuals.Type.PHASE_WEAVE, "label": "Phase Weave"},
			{"type": Visuals.Type.TOPOLOGICAL_FOLD, "label": "Topological Fold"},
			{"type": Visuals.Type.INTERFACE_DELAMINATION, "label": "Interface Delamination"},
			{"type": Visuals.Type.ZERO_GRAVITY, "label": "Zero Gravity"},
			{"type": Visuals.Type.RECURSIVE_REALITY_COLLAPSE, "label": "Recursive Reality Collapse"},
		],
	},
	{
		"title": "Simulation",
		"effects": [
			{"type": Visuals.Type.RIPPLE_SURFACE, "label": "Ripple Surface"},
			{"type": Visuals.Type.TURING_BLOOM, "label": "Turing Bloom"},
			{"type": Visuals.Type.THERMAL_TRACE, "label": "Thermal Trace"},
			{"type": Visuals.Type.INK_FLUID, "label": "Ink Fluid"},
			{"type": Visuals.Type.GLASS_RAIN, "label": "Glass Rain"},
			{"type": Visuals.Type.CHLADNI_PLATE, "label": "Chladni Plate"},
			{"type": Visuals.Type.DATAMOSH, "label": "Datamosh"},
			{"type": Visuals.Type.DARKROOM, "label": "Darkroom"},
			{"type": Visuals.Type.PHYSARUM_NETWORK, "label": "Physarum Network"},
			{"type": Visuals.Type.FALLING_SAND, "label": "Falling Sand"},
			{"type": Visuals.Type.GAME_OF_LIFE, "label": "Game of Life"},
			{"type": Visuals.Type.DOOM_FIRE, "label": "Doom Fire"},
			{"type": Visuals.Type.CHROMA_FLUID_FIELD, "label": "Chroma Fluid Field"},
		],
	},
	{
		"title": "Energy",
		"effects": [
			{"type": Visuals.Type.WARP_SPEED, "label": "Warp Speed"},
			{"type": Visuals.Type.PIPES_3D, "label": "3D Pipes"},
			{"type": Visuals.Type.FRACTAL_ZOOM, "label": "Fractal Zoom"},
			{"type": Visuals.Type.TESLA_LIGHTNING, "label": "Tesla Lightning"},
			{"type": Visuals.Type.EMBER_SNAP, "label": "Ember Snap"},
		],
	},
	{
		"title": "Game",
		"effects": [
			{"type": Visuals.Type.RETRO_SHOOTER, "label": "Retro Shooter"},
			{"type": Visuals.Type.CAT_3D, "label": "3D Cat"},
			{"type": Visuals.Type.SHIBA_3D, "label": "3D Shiba Inu"},
		],
	},
]

@onready var title_label: Label = $UiLayer/Toolbar/Title
@onready var language_button: Button = $UiLayer/Scroll/Ui/Run/Controls/Language
@onready var hint_label: Label = $UiLayer/Scroll/Ui/Intro/Hint
@onready var status_label: Label = $UiLayer/Scroll/Ui/Run/Status
@onready var stop_button: Button = $UiLayer/Scroll/Ui/Run/Controls/Stop
@onready var theme_color_select: ThemeColorSelect = $UiLayer/Scroll/Ui/Run/Controls/ThemeColorSelect
@onready var theme_toggle: ThemeToggle = $UiLayer/Scroll/Ui/Run/Controls/ThemeToggle
@onready var payload_label: Label = $UiLayer/Scroll/Ui/Run/Payload/PayloadLabel
@onready var small_payload_button: Button = $UiLayer/Scroll/Ui/Run/Payload/SmallPayload
@onready var large_payload_button: Button = $UiLayer/Scroll/Ui/Run/Payload/LargePayload
@onready var effects_label: Label = $UiLayer/Scroll/Ui/Effects/Label
@onready var effect_groups: VBoxContainer = $UiLayer/Scroll/Ui/Effects/Groups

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
	theme_color_select.setup()
	theme_toggle.setup()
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
		add_effect_group(group)
	pass


## A category is one table row: a fixed title column on the left, then its effect buttons,
## which wrap inside the button area so every line keeps the same columns.
func add_effect_group(group: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", Margin.ma_2)
	effect_groups.add_child(row)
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
	button.pressed.connect(func() -> void: start_demo(visual_type as Visuals.Type, selected_turn_count(), selected_large_payload()))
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
	RenderingServer.set_default_clear_color(Colors.app_background)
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


func start_demo(visual_type: Visuals.Type, turn_count: int, large: bool) -> void:
	select_visual(visual_type)
	var session := AgentSessionManager.create_session()
	simulate_agent.active_session_ids.append(session.id)
	var generation := demo_generation
	var is_active := func() -> bool: return demo_generation == generation
	await simulate_agent.run_agent_events(self, session.id, turn_count, large, is_active, set_status, visual_label())
	var session_ids: Array[int] = [session.id]
	simulate_agent.delete_sessions(session_ids)
	pass


func select_visual(visual_type: Visuals.Type) -> void:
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
	var visual_name := str(Visuals.Type.find_key(visual_type))
	if visual_name.is_empty():
		return I18n.t("agent.toolbar.visual_none")
	return I18n.t("agent.toolbar.visual_" + visual_name.to_lower())
