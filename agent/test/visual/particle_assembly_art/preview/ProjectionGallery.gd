extends Control

## F6 gallery for the production effect. Drag the sculpture to orbit, press
## 1–7 or the arrows to select it, Space to pause and T to compare themes.
## No sessions, settings writes or synthetic agent messages are required.
var art := ParticleAssemblyArt.new()
var pieces := ParticleAssemblyArt.PROJECTIONS.keys()
var selected := 0
var paused := false
var original_theme := ThemeColor.current_theme


func _ready() -> void:
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.set_visual_visible(true, false)
	art.set_targets(ParticleAssemblyArt.Form.DUST, pieces.front())
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func _process(_delta: float) -> void:
	# Only the gallery controls the playlist. Geometry, camera timing and
	# mouse input remain the same as in the live overlay.
	art.director.duration = INF
	if paused:
		if art.view != null and art.view.dragging:
			art.update_shader_field()
	elif art.view != null and art.view.time >= art.view.duration() and not art.view.dragging:
		select_piece(selected + 1)
	pass


func select_piece(index: int) -> void:
	selected = posmod(index, pieces.size())
	paused = false
	art.set_process(true)
	art.request_form(pieces[selected])
	queue_redraw()
	pass


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for i in range(pieces.size()):
			if marker(i).distance_to(event.position) < gap() * 0.5:
				select_piece(i)
				get_viewport().set_input_as_handled()
				return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE:
			gdf.shutdown()
		KEY_LEFT, KEY_RIGHT:
			select_piece(selected + (1 if event.keycode == KEY_RIGHT else -1))
		KEY_SPACE:
			paused = not paused
			art.set_process(not paused)
			queue_redraw()
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			art.on_visual_theme_changed()
			queue_redraw()
		_:
			if event.keycode >= KEY_1 and event.keycode < KEY_1 + pieces.size():
				select_piece(event.keycode - KEY_1)
	pass


func gap() -> float:
	return minf(ControlSize.sm, size.x / (pieces.size() + 1.0))


func marker(index: int) -> Vector2:
	return Vector2(size.x * 0.5 + gap() * (index - (pieces.size() - 1) * 0.5), size.y - minf(Margin.ma_6, size.y * 0.06))


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Colors.app_background)
	for i in range(pieces.size()):
		var p := marker(i)
		if i == selected:
			var ink := Colors.primary_text
			if paused:
				for side: float in [-1.0, 1.0]:
					var offset := Vector2(side * ControlSize.radius_xs, 0.0)
					draw_line(p + offset + Vector2.UP * Margin.ma_1, p + offset + Vector2.DOWN * Margin.ma_1, ink, ControlSize.border_sm, true)
			else:
				draw_circle(p, Margin.ma_1, ink, true, -1.0, true)
		else:
			draw_circle(p, ControlSize.radius_xs, Colors.secondary_text, true, -1.0, true)
	pass
