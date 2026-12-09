## Full-session chat search. Lists matching chat entries and jumps to the selected bubble.
class_name SearchWindow
extends CommonWindow

const MAX_RESULTS := 100
const MAX_SNIPPET_LENGTH := 260
## Typing pause before the scan runs — it walks every entry of every session, so per-keystroke is too heavy.
const SEARCH_DEBOUNCE_MILLIS := 1000
const QUERY_ICON_PATH := "res://agent/asset/image/ui/search.svg"
const GLOBAL_ICON_PATH := "res://agent/asset/image/ui/public.svg"
const GROUP_NAME: StringName = &"search_window"

static var query: String = ""

var query_input: PrefixLineEdit
var global_search_button: Button
var status_label: Label
var results_scroll: ScrollContainer
var results_list: VBoxContainer
var debounce_timer: Timer


func _init() -> void:
	super()
	add_to_group(GROUP_NAME)
	gdf.events.locale_changed.connect(apply_locale)
	build_window()
	apply_locale()
	pass


func build_window() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", Margin.ma_3)
	margin.add_theme_constant_override("margin_right", Margin.ma_3)
	margin.add_theme_constant_override("margin_top", Margin.ma_2)
	margin.add_theme_constant_override("margin_bottom", Margin.ma_3)
	container.add_child(margin)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", Margin.ma_2)
	margin.add_child(content)
	var query_row := HBoxContainer.new()
	query_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	query_row.add_theme_constant_override("separation", Margin.ma_1)
	content.add_child(query_row)
	query_input = PrefixLineEdit.new()
	query_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	query_input.apply_prefix(QUERY_ICON_PATH)
	query_input.line_edit.keep_editing_on_text_submit = true
	query_input.line_edit.text = query
	query_input.line_edit.text_changed.connect(on_query_changed)
	query_input.line_edit.text_submitted.connect(on_query_submitted)
	query_row.add_child(query_input)
	global_search_button = Button.new()
	global_search_button.toggle_mode = true
	global_search_button.button_pressed = SearchSetting.get_global()
	global_search_button.focus_mode = Control.FOCUS_NONE
	global_search_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	global_search_button.toggled.connect(on_global_search_toggled)
	query_row.add_child(global_search_button)
	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", Typography.label_small)
	content.add_child(status_label)
	results_scroll = ScrollContainer.new()
	results_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	results_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	results_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	content.add_child(results_scroll)
	var results_pad := MarginContainer.new()
	results_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_pad.add_theme_constant_override("margin_right", Margin.ma_1)
	results_scroll.add_child(results_pad)
	results_list = VBoxContainer.new()
	results_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results_list.add_theme_constant_override("separation", Margin.ma_1)
	results_pad.add_child(results_list)
	debounce_timer = Timer.new()
	debounce_timer.one_shot = true
	debounce_timer.wait_time = SEARCH_DEBOUNCE_MILLIS / float(TimeUtils.MILLIS_PER_SECOND)
	debounce_timer.timeout.connect(on_debounce_timeout)
	add_child(debounce_timer)
	pass


func apply_theme() -> void:
	super()
	style_content()
	status_label.add_theme_color_override("font_color", Colors.secondary_text)
	style_results_scroll()
	query_input.apply_theme_style()
	style_global_search_button()
	pass


## Match [AgentSettingWindow]: [CommonWindow] paints the frame; [member container] is the inset reading surface.
func style_content() -> void:
	container.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(ThemeColor.inset_surface))
	pass


## The global switch is a bare globe beside the query field: no card, no outline, no fill in any state.
## On/off rides on the icon color alone — muted [member Colors.secondary_text] while off, the accent
## while on — and a [member BaseButton.toggle_mode] button keeps the "pressed" state for as long as it
## stays on, so the engine already picks [code]icon_pressed_color[/code] without extra bookkeeping.
## The wording lives in the tooltip because the button has neither a label nor visible chrome.
func style_global_search_button() -> void:
	var accent := ThemeColor.accent_theme_color()
	global_search_button.text = ""
	global_search_button.flat = true
	global_search_button.custom_minimum_size = ControlSize.square(ControlSize.lg)
	global_search_button.icon = ImageHelper.tint_svg(GLOBAL_ICON_PATH, Color.WHITE, ButtonStyle.ICON_RASTER_SCALE)
	global_search_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	global_search_button.expand_icon = false
	global_search_button.add_theme_constant_override("icon_max_width", ControlSize.icon_lg)
	global_search_button.add_theme_constant_override("icon_max_height", ControlSize.icon_lg)
	ButtonStyle.apply_icon_colors(global_search_button, Colors.secondary_text, Colors.primary_text, accent)
	# Every state box stays empty: the button is only a hit area around the glyph, so no chrome may
	# leak in from the default theme on hover, press, focus, or when disabled.
	var chrome := StyleBoxHelper.create_style_box_flat(Color.TRANSPARENT)
	ButtonStyle.apply_style(global_search_button, chrome, chrome.duplicate(), chrome.duplicate(), chrome.duplicate(),
		chrome.duplicate(), chrome.duplicate())
	pass


## The button carries no text, so its tooltip names the switch as well as explaining what it does.
func global_search_tooltip() -> String:
	return I18n.t("agent.search.global") + " — " + I18n.t("agent.search.global_help")


func dismiss_on_focus_out() -> bool:
	return false

func style_results_scroll() -> void:
	results_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	ScrollBarStyle.apply_custom(results_scroll.get_v_scroll_bar(), ScrollBarStyle.Thickness.MD, ThemeColor.body_color,
		ThemeColor.promote(ThemeColor.theme_color, Weights.w_7), ThemeColor.promote(ThemeColor.theme_color, Weights.w_4), true)
	for child: Node in results_list.get_children():
		if child is Button:
			style_result_button(child as Button)
	pass


## Outline uses the shared opaque token, like the settings cards: a translucent border color stacks on
## itself where the corner arcs meet, so only the four corners stayed visible.
func style_result_button(result: Button) -> void:
	result.text = ""
	ButtonStyle.apply_font_colors(result, Colors.primary_text, Colors.primary_text, Colors.primary_text)
	var normal := StyleBoxHelper.create_style_box_flat(ThemeColor.card_surface, ControlSize.radius_md, Margin.ma_2, Margin.ma_1,
		Colors.outline_variant, ControlSize.border_xs)
	apply_result_text_inset(result, normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = ThemeColor.selected_surface
	hover.border_color = ThemeColor.accent_theme_color()
	ButtonStyle.apply_style(result, normal, hover, hover.duplicate())
	result.add_theme_stylebox_override("hover_pressed", normal.duplicate())
	style_result_labels(result)
	pass


## A [Button] does not lay out children added by hand, so inset the text block by the content margins the
## card style already declares — otherwise the first glyphs sit on the rounded outline and get clipped.
func apply_result_text_inset(result: Button, style: StyleBoxFlat) -> void:
	var text_block := result.get_node_or_null("ResultText") as Control
	if text_block == null:
		return
	text_block.offset_left = style.get_margin(SIDE_LEFT)
	text_block.offset_top = style.get_margin(SIDE_TOP)
	text_block.offset_right = -style.get_margin(SIDE_RIGHT)
	text_block.offset_bottom = -style.get_margin(SIDE_BOTTOM)
	pass


func style_result_labels(result: Button) -> void:
	var title_label := result.get_node_or_null("ResultText/Title") as Label
	var snippet_label := result.get_node_or_null("ResultText/Snippet") as Label
	if title_label != null:
		title_label.add_theme_font_override("font", Fonts.regular())
		title_label.add_theme_font_size_override("font_size", Typography.title_medium)
		title_label.add_theme_color_override("font_color", Colors.primary_text)
	if snippet_label != null:
		snippet_label.add_theme_font_override("font", Fonts.light())
		snippet_label.add_theme_font_size_override("font_size", Typography.label_large)
		snippet_label.add_theme_color_override("font_color", Colors.secondary_text)
	pass


func apply_locale() -> void:
	title = I18n.t("agent.search.title")
	query_input.line_edit.placeholder_text = I18n.t("agent.search.placeholder")
	global_search_button.tooltip_text = global_search_tooltip()
	if not query_input.line_edit.editable:
		status_label.text = I18n.t("agent.search.loading")
	elif StringUtils.is_blank(query_input.line_edit.text):
		status_label.text = I18n.t("agent.search.hint")
	apply_theme()
	pass


## Restarts the pause on every keystroke, so a typing burst costs one scan instead of one per character.
func on_query_changed(raw_query: String) -> void:
	query = raw_query
	if StringUtils.is_blank(raw_query):
		debounce_timer.stop()
		search(raw_query)
		return
	debounce_timer.start()
	pass


func on_query_submitted(raw_query: String) -> void:
	debounce_timer.stop()
	search(raw_query)
	pass


func on_debounce_timeout() -> void:
	search(query_input.line_edit.text)
	pass


func on_global_search_toggled(pressed: bool) -> void:
	SearchSetting.set_global(pressed)
	if StringUtils.is_not_blank(query_input.line_edit.text):
		debounce_timer.stop()
		search(query_input.line_edit.text)
	pass


func search(raw_query: String) -> void:
	var needle := raw_query.strip_edges().to_lower()
	if needle.is_empty():
		clear_results()
		status_label.text = I18n.t("agent.search.hint")
		return
	var session_ids: Array[int] = []
	if global_search_button.button_pressed:
		var session_indexes := AgentSessionManager.session_indexes
		session_ids = session_indexes.collect_session_ids()
	else:
		session_ids.append(AgentSessionManager.active_session_id)
	if session_ids.is_empty() or session_ids[0] <= 0:
		clear_results()
		status_label.text = I18n.t("agent.search.empty")
		return
	var active_index := session_ids.find(AgentSessionManager.active_session_id)
	if global_search_button.button_pressed and active_index > 0:
		var active_session_id: int = session_ids[active_index]
		session_ids.remove_at(active_index)
		session_ids.push_front(active_session_id)
	var restore_query_focus := query_input.line_edit.has_focus()
	query_input.line_edit.editable = false
	status_label.text = I18n.t("agent.search.loading")
	if global_search_button.button_pressed:
		await AgentSessionStore.async_load_sessions()
	query_input.line_edit.editable = true
	if restore_query_focus and visible:
		query_input.line_edit.grab_focus()
	clear_results()
	var match_count := 0
	for session_id: int in session_ids:
		if match_count >= MAX_RESULTS:
			break
		var session := AgentSessionStore.load_session(session_id)
		if session == null:
			continue
		for entry_index: int in session.chat_entries.size():
			var entry: ChatEntry = session.chat_entries[entry_index]
			if needle not in entry.body.to_lower():
				continue
			append_result(session.id, entry_index, entry, needle)
			match_count += 1
			if match_count >= MAX_RESULTS:
				break
	var result_key := "agent.search.limited_results" if match_count >= MAX_RESULTS else "agent.search.results"
	status_label.text = StringUtils.format(I18n.t(result_key), match_count)
	pass


func append_result(session_id: int, entry_index: int, entry: ChatEntry, needle: String) -> void:
	var result := Button.new()
	result.custom_minimum_size = Vector2(0, ControlSize.xl)
	var column := VBoxContainer.new()
	column.name = "ResultText"
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", Margin.ma_0)
	result.add_child(column)
	var title_label := Label.new()
	title_label.name = "Title"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.text = StringUtils.format("{}  -  {}", AgentSessionManager.get_title(session_id), entry.title)
	column.add_child(title_label)
	var snippet_label := Label.new()
	snippet_label.name = "Snippet"
	snippet_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	snippet_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	snippet_label.text = make_snippet(entry.body, needle)
	column.add_child(snippet_label)
	style_result_button(result)
	result.pressed.connect(on_result_pressed.bind(session_id, entry_index))
	results_list.add_child(result)
	pass


func make_snippet(body: String, needle: String) -> String:
	var one_line := body.replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	var match_index := one_line.to_lower().find(needle)
	var start := maxi(0, match_index - 48)
	return one_line.substr(start, MAX_SNIPPET_LENGTH)


func on_result_pressed(session_id: int, entry_index: int) -> void:
	if not AgentSessionManager.is_active(session_id):
		AgentSessionManager.select_session(session_id)
	AgentEvents.events.chat_search_result_selected.emit(session_id, entry_index)
	pass


func clear_results() -> void:
	for child: Node in results_list.get_children():
		child.queue_free()
	pass


####################################################################################################
# Static methods



static func is_open() -> bool:
	return gdf.is_ready() and not gdf.gdf_node.get_tree().get_nodes_in_group(GROUP_NAME).is_empty()


static func show_search() -> void:
	if is_open():
		return
	var window := SearchWindow.new()
	gdf.gdf_node.add_child(window)
	window.present_right(50, 70)
	if StringUtils.is_not_blank(window.query_input.line_edit.text):
		window.debounce_timer.stop()
		window.search(window.query_input.line_edit.text)
	pass
