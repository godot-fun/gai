extends Control

## Draw in stage coordinates so the lettering stays sharp over the 3D texture.
const Mood := preload("res://agent/views/visuals/cat_3d/CatActor.gd").Mood
const INK := Color("452b38")
const PAPER := Color("fff9e9")
const LABELS := {
	Mood.THINK: ToolVisualDisplay.THINKING, Mood.PRESS: ToolVisualDisplay.RUNNING, Mood.WAIT: ToolVisualDisplay.RUNNING,
	Mood.NOD: ToolVisualDisplay.COMPLETE, Mood.STARTLED: ToolVisualDisplay.FAILED,
	Mood.CELEBRATE: ToolVisualDisplay.TASK_COMPLETE, Mood.SAD: ToolVisualDisplay.TASK_FAILED, Mood.CANCEL: ToolVisualDisplay.STOPPED,
}

var design_width: float
var mood := Mood.REST
var tool := ""
var clock := 0.0
var started := 0.0
var title_at := -1.0
var detail_at := -1.0
var anchor := Vector2(345, 165)
var clearance := 0.0
var panel_rect := Rect2()
var detail_weight := 0.0
var sleeping := false
var panel := StyleBoxFlat.new()


func _ready() -> void:
	panel.bg_color = PAPER
	panel.border_color = INK
	panel.anti_aliasing = true
	panel.shadow_color = Color(INK, 0.23)
	pass


func present(next: Mood, name_text: String, seconds: float, sleep_depth: float = 0.0) -> void:
	# Paint exactly one label per row, even on consecutive tool changes.
	if LABELS.get(next) != LABELS.get(mood):
		title_at = seconds
		if not LABELS.has(mood):
			started = seconds
	if name_text != tool:
		detail_at = seconds
	var weight := 0.0 if name_text.is_empty() else smoothstep(230.0, 320.0, size.x)
	detail_weight = lerpf(detail_weight, weight, 1.0 - exp(-18.0 * (seconds - clock)))
	mood = next
	tool = name_text
	clock = seconds
	sleeping = mood == Mood.REST and sleep_depth > 0.8
	visible = sleeping or LABELS.has(mood)
	if visible:
		queue_redraw()
	pass


func _draw() -> void:
	if sleeping:
		var ratio := size.x / design_width
		for i in 3:
			var phase := fmod(clock * 0.32 + i / 3.0, 1.0)
			var pos := Vector2(227 - phase * 66, 194 - phase * 108) * ratio
			var sleep_font_size := maxi(1, roundi((20 + phase * 18) * ratio))
			var fade := sin(phase * PI)
			draw_string_outline(Fonts.bold(), pos, "Z", HORIZONTAL_ALIGNMENT_LEFT, -1, sleep_font_size, maxi(1, roundi(4 * ratio)), Color(INK, fade))
			draw_string(Fonts.bold(), pos, "Z", HORIZONTAL_ALIGNMENT_LEFT, -1, sleep_font_size, Color(PAPER, fade))
		return
	if not LABELS.has(mood):
		return
	var age := clock - started
	# Fit geometry and rasterize text at the actual pixel size in compact windows.
	var unit := size.x / design_width
	var rise := 10 * exp(-age * 12) * cos(age * 22)
	var center := Vector2((107 - 4 * clearance) * unit, (112 - 44 * clearance + rise + 2 * sin(clock * 3)) * unit).round()
	draw_set_transform(center, 0)
	var height := (38.0 + 11.0 * detail_weight) * unit
	var border := maxi(1, roundi(ControlSize.BORDER_LG * unit))
	panel.set_border_width_all(border)
	panel.shadow_size = maxi(1, roundi(3 * unit))
	panel.shadow_offset = Vector2(0, 3 * unit)
	var corner := 39.0 if mood == Mood.THINK else (19.0 if mood in [Mood.STARTLED, Mood.SAD] else 31.0)
	panel.set_corner_radius_all(roundi(corner * unit))
	for i in 2:
		var point := Vector2(77, 5) if i == 0 else Vector2(98, 22)
		point.x -= (18 + 9 * i) * clearance
		point += (anchor - Vector2(345, 165)).limit_length(72.0) * (0.06 if i == 0 else 0.17)
		point = point * unit + Vector2.DOWN * height
		var radius := (10.5 if i == 0 else 6.0) * unit
		draw_circle(point, radius + border, INK, true, -1, true)
		draw_circle(point, radius, PAPER, true, -1, true)
	var half_width := (91.0 + 8.0 * detail_weight) * unit
	var extent := Vector2(half_width, height)
	panel_rect = Rect2(center - extent, 2 * extent)
	draw_style_box(panel, Rect2(-extent, 2 * extent))
	if mood == Mood.CELEBRATE:
		var star := Vector2(half_width - 10 * unit, -height + 4 * unit)
		var points := PackedVector2Array()
		for i in 8:
			points.append(star + Vector2.UP.rotated(i * PI / 4.0) * (14 if i % 2 == 0 else 4) * unit)
		draw_colored_polygon(points, Color("ffb432"))
	var y := -13.0 * detail_weight * unit
	var pulse := 1.0 + 0.08 * sin(PI * clampf((clock - title_at) / 0.19, 0.0, 1.0))
	draw_icon(Vector2(-62 * unit, y), unit * pulse, mood, 1.0)
	var title := I18n.t(LABELS[mood])
	var font := Fonts.bold()
	var pixels := maxi(9, roundi(lerpf(28.0, 26.0, smoothstep(0.4, 0.8, unit)) * unit))
	var width := 124 * unit
	while pixels > roundi(Typography.LABEL_LARGE * unit) and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	draw_string(font, Vector2(-34 * unit, y + pixels * 0.35).round(), title, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, INK)
	if not tool.is_empty() and detail_weight > 0.56:
		var shift := 3.0 * (1.0 - smoothstep(0.0, 0.11, clock - detail_at))
		var detail := tool if tool.length() <= 24 else tool.left(23) + "…"
		var small := Fonts.medium()
		var detail_size := maxi(9, roundi(21 * unit))
		while detail.length() > 1 and small.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x > 166 * unit:
			detail = detail.left(detail.length() - 2) + "…"
		draw_string(small, (Vector2(-85, 29 + shift) * unit).round(), detail, HORIZONTAL_ALIGNMENT_CENTER, 170 * unit, detail_size, Color("705364", smoothstep(0.56, 1.0, detail_weight)))
	pass


func draw_icon(p: Vector2, unit: float, state: int, alpha: float) -> void:
	var radius := 22 * unit
	var stroke := ControlSize.BORDER_XXL * unit
	var white := Color(Color.WHITE, alpha)
	match state:
		Mood.THINK:
			draw_circle(p, radius, Color("7354b5", alpha), true, -1, true)
			for i in 3:
				var offset := Vector2((i - 1) * 10, -5 * maxf(0, sin(clock * 7 - i)))
				draw_circle(p + offset * unit, 3.4 * unit, white, true, -1, true)
		Mood.PRESS, Mood.WAIT:
			draw_circle(p, 18 * unit, Color("b9dbee", alpha), false, stroke, true)
			draw_arc(p, 18 * unit, clock * 5, clock * 5 + 4.4, 28, Color("206aaf", alpha), stroke, true)
		Mood.NOD, Mood.CELEBRATE:
			draw_circle(p, radius, Color("098354", alpha), true, -1, true)
			var check := PackedVector2Array([p + Vector2(-12, 0) * unit, p + Vector2(-4, 9) * unit, p + Vector2(12, -9) * unit])
			draw_polyline(check, white, 6.0 * unit, true)
		Mood.STARTLED, Mood.SAD:
			draw_circle(p, radius, Color("d73644", alpha), true, -1, true)
			draw_line(p + Vector2.UP * 13 * unit, p + Vector2.DOWN * 4 * unit, white, stroke, true)
			draw_circle(p + Vector2.DOWN * 10 * unit, 3.4 * unit, white, true, -1, true)
		Mood.CANCEL:
			draw_circle(p, radius, Color(INK, alpha), true, -1, true)
			draw_rect(Rect2(p - Vector2.ONE * 9 * unit, Vector2.ONE * 18 * unit), Color(PAPER, alpha))
	pass
