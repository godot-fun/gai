## Reusable video surface and transport controls. Fullscreen leaves the host window untouched.
class_name VideoViewer
extends Container

const HIDE_DELAY := 2.5
const FADE_DURATION := 0.2

var player := VideoStreamPlayer.new()
var aspect := AspectRatioContainer.new()
var toolbar := PanelContainer.new()
var row := HBoxContainer.new()
var play_button := Button.new()
var time_label := Label.new()
var progress_slider := HSlider.new()
var volume_button := Button.new()
var volume_slider := HSlider.new()
var fullscreen_button := Button.new()

var dragging := false
# The pause imposed by the slider must not replace the user's previous choice.
var resume_after_drag := false
var ended := false
var fullscreen_window: Window
var fullscreen: bool:
	get:
		return fullscreen_window != null

var idle_seconds := 0.0
# Restore the last nonzero level when unmuting.
var audible_volume := 1.0
var displayed_second := -1
var icons: Dictionary[String, Texture2D] = {}


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	sort_children.connect(layout_player)
	aspect.mouse_filter = MOUSE_FILTER_STOP
	aspect.gui_input.connect(on_video_input)
	add_child(aspect)
	player.expand = true
	player.mouse_filter = MOUSE_FILTER_IGNORE
	player.finished.connect(on_finished)
	aspect.add_child(player)

	toolbar.mouse_filter = MOUSE_FILTER_STOP
	add_child(toolbar)
	var controls := VBoxContainer.new()
	controls.add_theme_constant_override("separation", 0)
	toolbar.add_child(controls)
	progress_slider.step = 0.001
	progress_slider.scrollable = false
	progress_slider.drag_started.connect(on_drag_started)
	progress_slider.value_changed.connect(seek)
	progress_slider.drag_ended.connect(on_drag_ended)
	controls.add_child(progress_slider)
	controls.add_child(row)
	row.add_child(play_button)
	play_button.pressed.connect(toggle_playback)
	row.add_child(time_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(spacer)
	row.add_child(volume_button)
	volume_button.pressed.connect(toggle_mute)
	volume_slider.max_value = 1.0
	volume_slider.step = 0.01
	volume_slider.value = 1.0
	volume_slider.value_changed.connect(set_volume)
	row.add_child(volume_slider)
	row.add_child(fullscreen_button)
	fullscreen_button.pressed.connect(toggle_fullscreen)
	for path: String in [Icons.MDI_PLAY_ARROW, Icons.MDI_PAUSE, Icons.MDI_REPLAY, Icons.MDI_VOLUME_UP, Icons.MDI_VOLUME_OFF, Icons.MDI_FULLSCREEN, Icons.MDI_FULLSCREEN_EXIT]:
		icons[path] = ImageHelper.tint_svg(path, Color.WHITE, ButtonStyle.ICON_RASTER_SCALE)
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	AgentEvents.events.ui_scale_changed.connect(on_scale_changed)
	AgentEvents.events.locale_changed.connect(refresh_controls)
	apply_theme()
	set_process(false)
	pass


func _ready() -> void:
	# VideoStreamPlayer starts autoplay when it enters the tree.
	refresh_controls()
	pass


func _get_minimum_size() -> Vector2:
	return toolbar.get_combined_minimum_size()


## The controls float over the same video area in both windowed and fullscreen playback.
func layout_player() -> void:
	fit_child_in_rect(aspect, Rect2(Vector2.ZERO, size))
	var bounds := fullscreen_window.get_visible_rect().size if fullscreen else size
	var minimum := toolbar.get_combined_minimum_size()
	var inset := maxf(0.0, minf(Margin.ma_4, minf((bounds.x - minimum.x) * 0.5, bounds.y - minimum.y)))
	toolbar.position = Vector2(inset, bounds.y - minimum.y - inset)
	toolbar.size = Vector2(bounds.x - 2.0 * inset, minimum.y)
	pass


func style_toolbar() -> void:
	var background := Color(ThemeColor.card_surface, 0.86)
	toolbar.add_theme_stylebox_override("panel", StyleBoxHelper.create_style_box_flat(background, ControlSize.radius_lg, Margin.ma_3, Margin.ma_1))
	queue_sort()
	pass


func apply_theme() -> void:
	style_toolbar()
	row.add_theme_constant_override("separation", Margin.ma_2)
	for button: Button in [play_button, volume_button, fullscreen_button]:
		ButtonStyle.apply_icon_button(button, ControlSize.md)
		ButtonStyle.apply_icon_colors(button, Colors.primary_text, ThemeColor.accent_theme_color(), ThemeColor.title_color)
	for slider: HSlider in [progress_slider, volume_slider]:
		RangeStyle.apply_slider(slider)
		slider.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	volume_slider.custom_minimum_size.x = ControlSize.xl * 2
	time_label.add_theme_font_override("font", Fonts.medium())
	time_label.add_theme_font_size_override("font_size", Typography.body_medium)
	time_label.add_theme_color_override("font_color", Colors.primary_text)
	refresh_controls()
	pass


func on_scale_changed(_scale: float) -> void:
	apply_theme()
	pass


## Assign a prepared stream. The host owns asynchronous loading and error reporting.
func show_video(stream: VideoStream) -> bool:
	clear_video()
	if stream == null:
		return false
	player.stream = stream
	if player.get_video_texture() == null:
		clear_video()
		return false
	progress_slider.max_value = maxf(0.0, player.get_stream_length())
	update_aspect()
	if is_inside_tree():
		player.play()
	else:
		player.autoplay = true
	set_process(true)
	refresh_controls()
	return true


## Close the overlay before detaching the stream so the shared surface loses
## its reference and the toolbar returns to this viewer. Keep volume across opens.
func clear_video() -> void:
	set_fullscreen(false)
	set_process(false)
	dragging = false
	resume_after_drag = false
	ended = false
	player.autoplay = false
	player.paused = false
	player.stream = null
	progress_slider.set_value_no_signal(0.0)
	progress_slider.max_value = 0.0
	refresh_controls()
	pass


func has_video() -> bool:
	return player.stream != null


## Scrubbing pauses the player temporarily. A cached tab needs the state from before the drag.
func is_playback_paused() -> bool:
	return not resume_after_drag if dragging else player.paused


## Restore pause before seeking. Theora has no editable timeline in this viewer.
func restore_playback(seconds: float, paused: bool, finished: bool) -> void:
	player.paused = paused or finished
	if progress_slider.editable:
		seek(seconds)
	# A finished tab shows the final frame with the replay action, even after reopening the decoder.
	ended = finished
	refresh_controls()
	pass


func update_aspect() -> void:
	var texture := player.get_video_texture()
	if texture != null and texture.get_height() > 0:
		var ratio := float(texture.get_width()) / texture.get_height()
		if not is_equal_approx(aspect.ratio, ratio):
			aspect.ratio = ratio
	pass


func _process(delta: float) -> void:
	# RenderingDevice creates the output texture on the render thread.
	update_aspect()
	if toolbar.visible:
		update_overlay(delta)
	if not dragging and not ended and not player.paused:
		progress_slider.set_value_no_signal(player.stream_position)
		if floori(progress_slider.value) != displayed_second:
			refresh_time()
	pass


## Hosts decide which viewer has focus. Playback shortcuts are the same in every viewport.
func handle_shortcut(event: InputEvent) -> bool:
	if not event is InputEventKey or not event.pressed or event.echo:
		return false
	if event.keycode == KEY_F11:
		toggle_fullscreen()
	elif fullscreen and event.is_action_pressed("ui_cancel"):
		set_fullscreen(false)
	elif event.keycode == KEY_SPACE and not (event.ctrl_pressed or event.meta_pressed or event.alt_pressed):
		toggle_playback()
	else:
		return false
	return true


## The extra window receives its own input. A shortcut can close it immediately.
func on_fullscreen_input(event: InputEvent) -> void:
	# Escape may detach the window before the event is marked handled.
	var window := fullscreen_window
	if handle_shortcut(event):
		window.set_input_as_handled()
		return
	# Recomputing hover after hiding a control can send a stationary mouse event.
	if event is InputEventMouseMotion and event.relative.is_zero_approx():
		return
	if event is InputEventMouseMotion or event is InputEventScreenDrag or event.is_pressed():
		show_controls()
	pass


# Floating controls and idle timeout
func show_controls() -> void:
	if idle_seconds == 0.0 and toolbar.visible:
		return
	idle_seconds = 0.0
	toolbar.modulate.a = 1.0
	toolbar.show()
	pass


func update_overlay(delta: float) -> void:
	var interacting := toolbar.get_global_rect().has_point(toolbar.get_viewport().get_mouse_position()) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if dragging or player.paused or ended or interacting:
		show_controls()
		return
	idle_seconds += delta
	if idle_seconds > HIDE_DELAY:
		toolbar.modulate.a = maxf(0.0, 1.0 - (idle_seconds - HIDE_DELAY) / FADE_DURATION)
		if toolbar.modulate.a <= 0.0:
			toolbar.hide()
	pass


# Transport and timeline
func toggle_playback() -> void:
	if not has_video() or dragging:
		return
	if player.is_playing() and not ended:
		player.paused = not player.paused
	else:
		ended = false
		player.paused = false
		player.play()
		progress_slider.set_value_no_signal(0.0)
	refresh_controls()
	pass


func on_finished() -> void:
	ended = true
	progress_slider.set_value_no_signal(progress_slider.max_value)
	refresh_controls()
	pass


## Freeze the clock while scrubbing. The decoder coalesces seeks and presents the target frame while paused.
func on_drag_started() -> void:
	dragging = true
	resume_after_drag = player.is_playing() and not player.paused
	player.paused = true
	pass


## Restart a stopped player in pause mode so scrubbing after EOF can show a frame.
func seek(seconds: float) -> void:
	if not progress_slider.editable:
		return
	if not player.is_playing():
		player.paused = true
		player.play()
	if ended:
		ended = false
		refresh_controls()
	var target := clampf(seconds, 0.0, progress_slider.max_value)
	progress_slider.set_value_no_signal(target)
	player.stream_position = target
	refresh_time()
	pass


func on_drag_ended(_changed: bool) -> void:
	dragging = false
	player.paused = not resume_after_drag
	resume_after_drag = false
	refresh_controls()
	pass


# Volume and mute
func set_volume(value: float) -> void:
	player.volume = clampf(value, 0.0, 1.0)
	volume_slider.set_value_no_signal(player.volume)
	if player.volume > 0.0:
		audible_volume = player.volume
	refresh_volume()
	pass


func toggle_mute() -> void:
	set_volume(audible_volume if is_zero_approx(player.volume) else 0.0)
	pass


# Fullscreen window and pointer input
func toggle_fullscreen() -> void:
	set_fullscreen(not fullscreen)
	pass


## Share the live texture so the decoder and audio clock never leave the scene tree.
func open_fullscreen() -> void:
	var window := Window.new()
	fullscreen_window = window
	window.visible = false
	window.force_native = DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS) and not OSUtils.is_headless()
	window.transient = true
	window.borderless = true
	window.close_requested.connect(set_fullscreen.bind(false))
	window.window_input.connect(on_fullscreen_input)
	window.size_changed.connect(queue_sort)
	add_child(window)
	if window.force_native:
		# On Windows, switching this child to MODE_FULLSCREEN can leave the desktop showing
		# only the clear color. Use an opaque borderless window covering the entire monitor.
		var screen := get_window().current_screen
		window.current_screen = screen
		window.position = DisplayServer.screen_get_position(screen)
		window.size = DisplayServer.screen_get_size(screen)
	else:
		window.position = Vector2i.ZERO
		window.size = Vector2i(get_viewport().get_visible_rect().size)
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.color = Color.BLACK
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	window.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var surface := TextureRect.new()
	surface.name = "VideoSurface"
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	surface.texture = player.get_video_texture()
	surface.gui_input.connect(on_video_input)
	window.add_child(surface)
	surface.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	toolbar.reparent(window, false)
	window.show()
	if window.force_native and not OSUtils.is_windows():
		window.mode = Window.MODE_FULLSCREEN
	pass


## Reparent before freeing the window. Both presentations share one set of controls.
func close_fullscreen() -> void:
	toolbar.reparent(self, false)
	fullscreen_window.hide()
	fullscreen_window.queue_free()
	fullscreen_window = null
	pass


func set_fullscreen(value: bool) -> void:
	if value == fullscreen:
		return
	if value:
		open_fullscreen()
	else:
		close_fullscreen()
	queue_sort()
	refresh_fullscreen_button()
	show_controls()
	pass


func refresh_fullscreen_button() -> void:
	fullscreen_button.icon = icons[Icons.MDI_FULLSCREEN_EXIT if fullscreen else Icons.MDI_FULLSCREEN]
	fullscreen_button.tooltip_text = I18n.t("video_preview.exit_fullscreen" if fullscreen else "video_preview.fullscreen")
	pass


func on_video_input(event: InputEvent) -> void:
	if not fullscreen and (event is InputEventScreenDrag or (event is InputEventMouseMotion and not event.relative.is_zero_approx())):
		show_controls()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		toggle_playback()
		if event.double_click:
			toggle_fullscreen()
		accept_event()
	pass


# Control labels and button state
func refresh_time() -> void:
	displayed_second = floori(progress_slider.value)
	time_label.text = "%s / %s" % [VideoHelper.format_time(progress_slider.value), VideoHelper.format_time(progress_slider.max_value)]
	pass


func refresh_volume() -> void:
	var muted := is_zero_approx(player.volume)
	volume_button.icon = icons[Icons.MDI_VOLUME_OFF if muted else Icons.MDI_VOLUME_UP]
	volume_button.tooltip_text = I18n.t("video_preview.unmute" if muted else "video_preview.mute")
	volume_slider.tooltip_text = "%s %d%%" % [I18n.t("video_preview.volume"), roundi(player.volume * 100)]
	pass


func refresh_controls() -> void:
	play_button.disabled = not has_video()
	progress_slider.editable = has_video() and progress_slider.max_value > 0.0 and not player.stream.is_class("VideoStreamTheora")
	progress_slider.tooltip_text = I18n.t("video_preview.seek")
	if ended:
		play_button.icon = icons[Icons.MDI_REPLAY]
		play_button.tooltip_text = I18n.t("video_preview.replay")
	elif player.is_playing() and not player.paused:
		play_button.icon = icons[Icons.MDI_PAUSE]
		play_button.tooltip_text = I18n.t("video_preview.pause")
	else:
		play_button.icon = icons[Icons.MDI_PLAY_ARROW]
		play_button.tooltip_text = I18n.t("video_preview.play")
	refresh_time()
	refresh_volume()
	refresh_fullscreen_button()
	show_controls()
	pass
