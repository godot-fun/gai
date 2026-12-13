extends Control

## Draw in stage coordinates so the lettering stays sharp over the 3D texture.
const Mood := preload("res://agent/views/visuals/cat_3d/CatActor.gd").Mood
const INK := Color("452b38")
const PAPER := Color("fff9e9")
const LABELS := {
	Mood.THINK: "thinking", Mood.PRESS: "running", Mood.WAIT: "running",
	Mood.NOD: "success", Mood.STARTLED: "failure", Mood.CELEBRATE: "done",
	Mood.SAD: "failed", Mood.CANCEL: "stopped",
}

var design_width: float
var mood := Mood.REST
var tool := ""
var clock := 0.0
var started := 0.0
var sleeping := false
var panel := StyleBoxFlat.new()


func _ready() -> void:
	panel.bg_color = PAPER
	panel.border_color = INK
	panel.anti_aliasing = true
	pass


func present(next: int, name_text: String, seconds: float, sleep_depth: float = 0.0) -> void:
	if LABELS.get(next) != LABELS.get(mood):
		started = seconds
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
			var pixels := maxi(1, roundi((20 + phase * 18) * ratio))
			var fade := sin(phase * PI)
			draw_string_outline(Fonts.bold(), pos, "Z", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, maxi(1, roundi(4 * ratio)), Color(INK, fade))
			draw_string(Fonts.bold(), pos, "Z", HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Color(PAPER, fade))
		return
	if not LABELS.has(mood):
		return
	var age := clock - started
	# Fit geometry and rasterize text at the actual pixel size in compact windows.
	var unit := size.x / design_width
	var rise := 10 * exp(-age * 12) * cos(age * 22)
	var center := Vector2(107 * unit, (127 + rise + 4 * sin(clock * 3)) * unit).round()
	draw_set_transform(center, 0)
	var height := (49.0 if not tool.is_empty() else 38.0) * unit
	var border := maxi(1, roundi(ControlSize.BORDER_LG * unit))
	panel.set_border_width_all(border)
	panel.set_corner_radius_all(roundi(31 * unit))
	for i in 2:
		var point := Vector2(77, 5) if i == 0 else Vector2(98, 22)
		point = point * unit + Vector2.DOWN * height
		var radius := (10.5 if i == 0 else 6.0) * unit
		draw_circle(point, radius + border, INK, true, -1, true)
		draw_circle(point, radius, PAPER, true, -1, true)
	draw_style_box(panel, Rect2(-99 * unit, -height, 198 * unit, height * 2))
	var y := -13 * unit if not tool.is_empty() else 0.0
	draw_icon(Vector2(-62 * unit, y), unit)
	var title := I18n.t("agent.visuals.cat_" + LABELS[mood])
	var font := Fonts.bold()
	var pixels := roundi(26 * unit)
	var width := 124 * unit
	while pixels > roundi(Typography.LABEL_LARGE * unit) and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	draw_string(font, Vector2(-34 * unit, y + pixels * 0.35).round(), title, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, INK)
	if not tool.is_empty():
		var detail := tool if tool.length() <= 24 else tool.left(23) + "…"
		var small := Fonts.medium()
		var detail_size := roundi(21 * unit)
		while detail.length() > 1 and small.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x > 166 * unit:
			detail = detail.left(detail.length() - 2) + "…"
		draw_string(small, (Vector2(-85, 29) * unit).round(), detail, HORIZONTAL_ALIGNMENT_CENTER, 170 * unit, detail_size, Color("705364"))
	pass


func draw_icon(p: Vector2, unit: float) -> void:
	var radius := 22 * unit
	var stroke := ControlSize.BORDER_XXL * unit
	match mood:
		Mood.THINK:
			draw_circle(p, radius, Color("7354b5"), true, -1, true)
			for i in 3:
				var offset := Vector2((i - 1) * 10, -5 * maxf(0, sin(clock * 7 - i)))
				draw_circle(p + offset * unit, 3.4 * unit, Color.WHITE, true, -1, true)
		Mood.PRESS, Mood.WAIT:
			draw_circle(p, 18 * unit, Color("b9dbee"), false, stroke, true)
			draw_arc(p, 18 * unit, clock * 5, clock * 5 + 4.4, 28, Color("206aaf"), stroke, true)
		Mood.NOD, Mood.CELEBRATE:
			draw_circle(p, radius, Color("098354"), true, -1, true)
			var check := PackedVector2Array([p + Vector2(-12, 0) * unit, p + Vector2(-4, 9) * unit, p + Vector2(12, -9) * unit])
			draw_polyline(check, Color.WHITE, 6.0 * unit, true)
		Mood.STARTLED, Mood.SAD:
			draw_circle(p, radius, Color("d73644"), true, -1, true)
			draw_line(p + Vector2.UP * 13 * unit, p + Vector2.DOWN * 4 * unit, Color.WHITE, stroke, true)
			draw_circle(p + Vector2.DOWN * 10 * unit, 3.4 * unit, Color.WHITE, true, -1, true)
		Mood.CANCEL:
			draw_circle(p, radius, INK, true, -1, true)
			draw_rect(Rect2(p - Vector2.ONE * 9 * unit, Vector2.ONE * 18 * unit), PAPER)
	pass
