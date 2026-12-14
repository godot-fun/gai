## Shared behavior and chrome for transient application windows.
##
## Subclasses own their content and may override the color methods or [method on_close_requested].
## Close overrides must call [code]super()[/code] so focused edits are committed and the window is freed.
## Windows stay non-exclusive on purpose; see [method _init].
class_name CommonWindow
extends Window

## Full-window content host used by subclasses instead of adding controls directly to the window.
var container: PanelContainer


func _init() -> void:
	# Never `exclusive`: Godot drops a window's close request while it owns an exclusive embedded child
	# (`Window::_event_callback`), so the main window stopped closing whenever an app window was open.
	# Dropping the flag costs the engine's input blocking, which is why `dismiss_on_focus_out` closes
	# most windows on an outside click instead.
	exclusive = false
	transient = true
	visible = false
	container = PanelContainer.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# container.offset_left = -ControlSize.border_xs
	# container.offset_top = -ControlSize.border_xs
	# container.offset_right = ControlSize.border_xs
	# container.offset_bottom = ControlSize.border_xs
	container.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	add_child(container)
	close_requested.connect(on_close_requested)
	window_input.connect(on_window_input)
	AgentEvents.events.ui_cancel.connect(on_ui_cancel)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	pass


## Paint the shared window frame; subclasses should call [code]super()[/code] before styling content.
func apply_theme() -> void:
	if theme == null:
		theme = Theme.new()
		theme.default_font = Fonts.regular()
		theme.default_font_size = Typography.body_medium
	apply_window_theme(self, window_background_color(), window_title_color())
	pass


func window_background_color() -> Color:
	return ThemeColor.accent_surface


func window_title_color() -> Color:
	return ThemeColor.title_color

## Center the window at a size given as percentages of the screen, then apply embedded-window font
## oversampling. Use [method present_center_and_fit] when the content, not the percentage, should
## decide the height.
func present_center_percent(width_percent: int = 70, height_percent: int = 80) -> void:
	size = size_from_viewport_percent(width_percent, height_percent)
	popup_centered()
	oversampling_override = DisplayScale.compute_ui_scale()
	pass


## Center and fit: the width stays a percentage of the viewport so path fields and wrapped text have
## room, while the height comes from [member container] instead of the shared percentage — a dialog with
## three lines of text no longer floats inside an empty box, and scaled fonts or a hint that wraps to
## more lines grow the window rather than pushing the footer buttons out of view.
##
## Async, because containers only settle once the window has a viewport of its final width. The window
## is made visible off-screen for that measurement pass: nothing is drawn out there, and the centered
## popup below never flashes a wrong size ([method Window.popup] would clamp the position back on screen).
## The window must already be in the tree.
func present_center_and_fit(width_percent: int = 70) -> void:
	var viewport := gdf.gdf_node.get_tree().root.get_visible_rect().size
	var width := int(viewport.x * clampf(width_percent, 1.0, 100.0) / 100.0)
	size = Vector2i(width, int(viewport.y * 0.95))
	position = Vector2i(-size.x * 2, -size.y * 2)
	visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	# [member Window.size] is the client area: the embedded title bar is painted in the frame's expand
	# margins, outside it, so the content height is exactly the height to set. A minimum wider than the
	# percentage (an unwrapped path, a long word) widens the window instead of clipping it.
	var content_min := container.get_combined_minimum_size()
	var fitted := Vector2i(
		clampi(maxi(width, ceili(content_min.x)), ControlSize.md, int(viewport.x * 0.95)),
		mini(ceili(content_min.y), int(viewport.y * 0.95)),
	)
	min_size = fitted
	size = fitted
	popup_centered()
	oversampling_override = DisplayScale.compute_ui_scale()
	pass


## Size against the viewport and show near the root viewport's right edge (vertically centered), inset by [constant Margin.ma_6].
func present_right(width_percent: int = 70, height_percent: int = 80) -> void:
	size = size_from_viewport_percent(width_percent, height_percent)
	var viewport_size := gdf.gdf_node.get_tree().root.get_visible_rect().size
	var x := int(viewport_size.x - size.x - Margin.ma_6)
	var y := int((viewport_size.y - size.y) * 0.5)
	popup(Rect2i(x, y, size.x, size.y))
	oversampling_override = DisplayScale.compute_ui_scale()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and visible and dismiss_on_focus_out():
		on_close_requested.call_deferred()
	pass


## When [code]true[/code], losing window focus dismisses through [method on_close_requested] (see [PopupWindow]).
## Override to [code]false[/code] when the window owns embedded popups or file pickers that steal focus.
func dismiss_on_focus_out() -> bool:
	return true


func on_close_requested() -> void:
	var focus_owner := gui_get_focus_owner()
	if focus_owner is Control and is_ancestor_of(focus_owner):
		# A SpinBox keeps typed text in its inner LineEdit until it is submitted or loses focus.
		var focused_node: Node = focus_owner
		while focused_node != self:
			if focused_node is SpinBox:
				(focused_node as SpinBox).apply()
				break
			focused_node = focused_node.get_parent()
		(focus_owner as Control).release_focus()
	queue_free()
	pass


func on_window_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close_requested.emit()
		set_input_as_handled()
	pass


## Close only the frontmost visible CommonWindow when the framework broadcasts ui_cancel.
func on_ui_cancel() -> void:
	close_requested.emit()
	pass


####################################################################################################
# Static methods



## Apply the common embedded-window frame to a [Window]. Use this for built-in windows such as
## [FileDialog], which cannot inherit [CommonWindow] but should share its title and frame chrome.
static func apply_window_theme(window: Window, background: Color, title_color: Color, border_color: Color = Colors.outline_variant) -> void:
	# The outline is the outermost pixel of the frame, so it is drawn over the application canvas
	# instead of over the frame fill below it: opaque while focused, dimmed through [Weights] while not.
	window.add_theme_stylebox_override("embedded_border", make_embedded_border(window, background, border_color))
	window.add_theme_stylebox_override("embedded_unfocused_border", make_embedded_border(window, background, Color(border_color, Weights.w_8)))
	window.add_theme_color_override("title_color", title_color)
	window.add_theme_font_override("title_font", Fonts.semibold())
	window.add_theme_font_size_override("title_font_size", Typography.title_medium)
	window.add_theme_constant_override("title_height", ControlSize.md)
	window.add_theme_constant_override("close_h_offset", ControlSize.icon_sm + ControlSize.border_sm)
	window.add_theme_constant_override("close_v_offset", roundi((ControlSize.md + ControlSize.icon_sm) * 0.5))
	window.add_theme_icon_override("close", tint_theme_icon(window, "close", title_color))
	window.add_theme_icon_override("close_pressed", tint_theme_icon(window, "close_pressed", Colors.error))
	pass



static func make_embedded_border(window: Window, background: Color, border_color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = window.get_theme_stylebox("embedded_border").duplicate() as StyleBoxFlat
	style.bg_color = background
	style.set_corner_radius_all(ControlSize.radius_md)
	style.border_color = border_color
	style.set_border_width_all(ControlSize.border_xs)
	style.content_margin_left = Margin.ma_5 * 0.5
	style.content_margin_top = Margin.ma_7
	style.content_margin_right = Margin.ma_5 * 0.5
	style.content_margin_bottom = Margin.ma_2
	style.expand_margin_left = Margin.ma_2
	style.expand_margin_top = ControlSize.md
	style.expand_margin_right = Margin.ma_2
	style.expand_margin_bottom = Margin.ma_3 * 0.5
	return style



static func tint_theme_icon(window: Window, icon_name: String, color: Color) -> ImageTexture:
	var image := window.get_theme_icon(icon_name).get_image()
	image.resize(ControlSize.icon_sm, ControlSize.icon_sm, Image.INTERPOLATE_LANCZOS)
	for y: int in image.get_height():
		for x: int in image.get_width():
			var alpha := image.get_pixel(x, y).a
			image.set_pixel(x, y, Color(color, alpha))
	return ImageTexture.create_from_image(image)



## Size against the root viewport; percentages clamp to 1–100.
static func size_from_viewport_percent(width_percent: int, height_percent: int) -> Vector2i:
	var viewport := gdf.gdf_node.get_tree().root.get_visible_rect().size
	return Vector2i(
		int(viewport.x * clampf(width_percent, 1.0, 100.0) / 100.0),
		int(viewport.y * clampf(height_percent, 1.0, 100.0) / 100.0),
	)
