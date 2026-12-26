class_name SessionDragInk
extends ColorRect

## One temporary layer follows the insertion slot between sections. On drop it
## takes the sheet back from Godot's drag preview and lets the ink settle.
const PAPER := preload("res://agent/views/sidebar/ink_paper.gdshader")
const TRAIL := preload("res://agent/views/sidebar/ink_trail.gdshader")
const IMPRESSION := preload("res://agent/views/sidebar/ink_impression.gdshader")
const SETTLE_SECONDS := 0.14
const DRY_SECONDS := 1.16

var mark := ShaderMaterial.new()
var paper := ShaderMaterial.new()
var wash := ShaderMaterial.new()
var trail: ColorRect
var row: SessionRow
var sheet: ColorRect
var caption: Label
var padding := Vector2.ZERO
var release_corner := Vector2.ZERO
var grip := Vector2.ZERO
var last_pointer := Vector2.ZERO
var motion := Vector2.ZERO
var drift := Vector2.ZERO
var flow_seconds := 0.0
var elapsed := 0.0
var drying := false


func attach(source: SessionRow) -> void:
	row = source
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.shader = IMPRESSION
	paper.shader = PAPER
	wash.shader = TRAIL
	material = mark
	grip = row.get_local_mouse_position().clamp(Vector2.ZERO, row.size).round()
	last_pointer = row.get_global_mouse_position()
	AgentEvents.events.theme_changed.connect(apply_theme)
	AgentEvents.events.theme_color_changed.connect(apply_theme)
	apply_theme()
	for paint: ShaderMaterial in [mark, paper, wash]:
		paint.set_shader_parameter("radius", float(ControlSize.radius_lg))
		paint.set_shader_parameter("origin", grip.x / maxf(1.0, row.size.x))

	row.set_lifted(true)
	row.modulate.a = 0.62
	row.add_child(self)
	row.move_child(self, 0)
	pass


func apply_theme() -> void:
	SessionSidebarTheme.apply_palette([mark, paper, wash])
	paper.set_shader_parameter("surface", SessionSidebarTheme.surface())
	if is_instance_valid(caption):
		caption.add_theme_color_override("font_color", Colors.primary_text)
	pass


func build_preview(backdrop: Control) -> Control:
	# The wake belongs below the row veils and glyphs, even when the preview
	# itself crosses the selected row or moves outside the sidebar.
	trail = ColorRect.new()
	trail.hide()
	trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	trail.material = wash
	wash.set_shader_parameter("rect_size", row.size)
	backdrop.add_child(trail)

	var preview := Control.new()
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.z_index = 2
	preview.size = row.size
	padding = Vector2.ONE * ceilf(row.size.y * 0.48)
	sheet = ColorRect.new()
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.position = -grip - padding
	sheet.size = row.size + 2.0 * padding
	sheet.material = paper
	paper.set_shader_parameter("rect_size", row.size)
	paper.set_shader_parameter("padding", padding.x)
	paper.set_shader_parameter("label_end", Margin.ma_3 + row.title_button.text_width())
	preview.add_child(sheet)

	caption = Label.new()
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.text = row.title_button.text
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.position = padding + Vector2.RIGHT * Margin.ma_3
	caption.size = row.size - Vector2.RIGHT * (2.0 * Margin.ma_3)
	SessionSidebarTheme.copy_font(caption, row.title_button)
	caption.add_theme_color_override("font_color", Colors.primary_text)
	sheet.add_child(caption)
	return preview


func _process(delta: float) -> void:
	elapsed += delta
	if drying:
		if elapsed >= DRY_SECONDS:
			dismiss()
			return
		if is_instance_valid(sheet) and sheet.visible:
			settle_sheet()
		mark.set_shader_parameter("dry", maxf(0.0, inverse_lerp(SETTLE_SECONDS, DRY_SECONDS, elapsed)))
		return

	mark.set_shader_parameter("seconds", elapsed)
	if not is_instance_valid(sheet):
		return
	sheet.position.y = -grip.y - padding.y - roundf(Margin.ma_1 * smoothstep(0.0, SETTLE_SECONDS, elapsed))

	# Measure in row heights so the same gesture has the same weight at every scale.
	var pointer := get_global_mouse_position()
	var speed := (pointer - last_pointer) / maxf(0.001, size.y * delta * 7.0)
	last_pointer = pointer
	motion = motion.lerp(speed, 1.0 - exp(-14.0 * delta)).limit_length()
	paper.set_shader_parameter("motion", motion)
	paper.set_shader_parameter("seconds", elapsed)

	# The end of the stroke remembers the previous direction through a turn.
	drift = drift.lerp(motion, 1.0 - exp(-10.0 * delta))
	flow_seconds += delta * (0.54 + 1.6 * motion.length())
	update_trail()
	pass


## Clip the moving patch to the sidebar. Its center stays in card coordinates.
func update_trail() -> void:
	# A gentle pull should still draw a stroke distinct from the paper's shadow.
	var speed := maxf(motion.length(), drift.length())
	var reach := 0.14 + 1.06 * sqrt(speed)
	var card := Rect2(sheet.global_position + padding, row.size)
	var bounds := card.grow(ceilf(reach * card.size.y)).intersection(trail.get_parent_control().get_global_rect())
	trail.visible = bounds.has_area() and speed > 0.01
	if not trail.visible:
		return
	trail.global_position = bounds.position
	trail.size = bounds.size
	wash.set_shader_parameter("center", card.get_center() - bounds.position)
	wash.set_shader_parameter("reach", reach)
	wash.set_shader_parameter("motion", motion)
	wash.set_shader_parameter("drift", drift)
	wash.set_shader_parameter("seconds", flow_seconds)
	pass


func finish(landed: bool) -> void:
	row.modulate.a = 1.0
	if not landed:
		dismiss()
		return
	drying = true
	elapsed = 0.0
	mark.set_shader_parameter("origin", clampf(row.get_local_mouse_position().x / maxf(1.0, row.size.x), 0.0, 1.0))
	refresh_impression_bounds()
	row.draw.connect(refresh_impression_bounds)
	mark.set_shader_parameter("dry", 0.0)
	if is_instance_valid(sheet):
		var fade := trail.create_tween()
		fade.tween_property(trail, "modulate:a", 0.0, SETTLE_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fade.tween_callback(trail.queue_free)
		release_corner = sheet.global_position + padding
		sheet.reparent(self)
		sheet.z_index = 2
	else:
		row.set_lifted(false)
	pass


## The title can change while the ink is drying. Follow row redraws so a new
## title stays clear without measuring its text on every animation frame.
func refresh_impression_bounds() -> void:
	var label_end := row.size.x if row.is_renaming() else Margin.ma_3 + row.title_button.text_width()
	mark.set_shader_parameter("label_end", label_end)
	mark.set_shader_parameter("action", float(ControlSize.sm + Margin.ma_2))
	pass


## The slot may reflow on this very frame. Aim for its current position without
## moving the real controls or changing their hit targets.
func settle_sheet() -> void:
	if caption.visible:
		var t := minf(1.0, elapsed / SETTLE_SECONDS)
		var remaining := pow(1.0 - t, 2.5)
		sheet.position = ((release_corner - global_position) * remaining).round() - padding
		paper.set_shader_parameter("motion", motion * remaining)
		paper.set_shader_parameter("contact", smoothstep(0.0, 1.0, t))
		if t >= 1.0:
			caption.hide()
			sheet.z_index = 0
			sheet.show_behind_parent = true
			row.set_lifted(false)
	sheet.modulate.a = 1.0 - smoothstep(SETTLE_SECONDS, SETTLE_SECONDS * 2.5, elapsed)
	if sheet.modulate.a <= 0.0:
		sheet.hide()
	pass


func dismiss() -> void:
	set_process(false)
	if is_instance_valid(trail):
		trail.hide()
		trail.queue_free()
	# A workspace change can cancel the row before Godot retires its preview.
	if is_instance_valid(sheet):
		sheet.hide()
	row.set_lifted(false)
	hide()
	queue_free()
	pass
