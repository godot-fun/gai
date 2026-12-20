class_name SessionSection
extends VBoxContainer

## A group stays droppable through its header, the spaces between rows, and its empty state.
## The visual order also includes the landing spot of a drag that has not been committed yet.

@export var pinned := false

@onready var header: MarginContainer = $Header
@onready var heading: HBoxContainer = $Header/Content
@onready var caption: Label = $Header/Content/Caption
@onready var count: Label = $Header/Content/Count
@onready var rule: HSeparator = $Header/Content/Rule
@onready var body: PanelContainer = $Body
@onready var rows: VBoxContainer = $Body/Rows
@onready var empty_target: Label = $Body/Empty


func setup(drag: SessionRowDrag) -> void:
	# Rows stays under the cursor as the first row replaces the hint. Hiding the actual drop
	# target during can_drop_data would lose a mouse release without another motion event.
	for host: Control in [self, header, body, rows]:
		drag.bind_list(host, pinned)
	rows.child_order_changed.connect(sync_count)
	sync_count()
	pass


func sync_count() -> void:
	# The rows also leave their parent during scene teardown, after the hint has been freed.
	if not is_inside_tree():
		return
	var total := rows.get_child_count()
	count.text = str(total)
	count.visible = total > 0
	empty_target.visible = total == 0
	pass


func apply_locale() -> void:
	caption.text = I18n.t("agent.sidebar.pinned") if pinned else I18n.t("agent.sidebar.chats")
	empty_target.text = I18n.t("agent.sidebar.pinned_placeholder") if pinned else I18n.t("agent.sidebar.chats_placeholder")
	pass


func apply_theme() -> void:
	add_theme_constant_override("separation", Margin.ma_1)
	body.add_theme_stylebox_override("panel", StyleBoxCache.empty)
	rows.add_theme_constant_override("separation", ControlSize.border_sm)
	header.custom_minimum_size.y = ControlSize.sm
	header.add_theme_constant_override("margin_left", Margin.ma_3)
	header.add_theme_constant_override("margin_right", Margin.ma_3)
	heading.add_theme_constant_override("separation", Margin.ma_2)
	caption.add_theme_font_override("font", Fonts.semibold())
	caption.add_theme_font_size_override("font_size", Typography.label_medium)
	caption.add_theme_color_override("font_color", Colors.secondary_text)
	count.custom_minimum_size = ControlSize.square(ControlSize.xs)
	count.add_theme_font_override("font", Fonts.code())
	count.add_theme_font_size_override("font_size", Typography.label_small)
	count.add_theme_color_override("font_color", Colors.secondary_text)
	count.add_theme_stylebox_override("normal", StyleBoxHelper.create_style_box_flat(
			Color(Colors.secondary_text, 0.12), ControlSize.radius_md, Margin.ma_1))
	var line := StyleBoxLine.new()
	line.color = Color(Colors.outline_variant, 0.6)
	line.thickness = ControlSize.border_xs
	rule.add_theme_stylebox_override("separator", line)

	empty_target.custom_minimum_size.y = ControlSize.lg
	empty_target.add_theme_stylebox_override("normal", StyleBoxHelper.create_style_box_flat(
			Color(Colors.secondary_text, 0.04), ControlSize.radius_lg, Margin.ma_3, Margin.ma_1,
			Color(Colors.outline_variant, 0.55), ControlSize.border_xs))
	empty_target.add_theme_font_size_override("font_size", Typography.label_medium)
	empty_target.add_theme_color_override("font_color", Colors.secondary_text)
	pass
