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
var panel := StyleBoxFlat.new()


func _ready() -> void:
	panel.bg_color = PAPER
	panel.border_color = INK
	panel.anti_aliasing = true
	pass


func present(next: int, name_text: String, seconds: float) -> void:
	if LABELS.get(next) != LABELS.get(mood):
		started = seconds
	mood = next
	tool = name_text
	clock = seconds
	visible = LABELS.has(mood)
	if visible:
		queue_redraw()
	pass


func _draw() -> void:
	if not LABELS.has(mood):
		return
	var age := clock - started
	# Fit geometry and rasterize text at the actual pixel size in compact windows.
	var unit := size.x / design_width
	var rise := 8 * exp(-age * 12) * cos(age * 22)
	var center := Vector2(82 * unit, (98 + rise + 3 * sin(clock * 3)) * unit).round()
	draw_set_transform(center, 0)
	var height := (38.0 if not tool.is_empty() else 29.0) * unit
	var border := maxi(1, roundi(ControlSize.BORDER_MD * unit))
	panel.set_border_width_all(border)
	panel.set_corner_radius_all(roundi(24 * unit))
	for i in 2:
		var point := Vector2(59, 4) if i == 0 else Vector2(75, 17)
		point = point * unit + Vector2.DOWN * height
		var radius := (8.0 if i == 0 else 4.5) * unit
		draw_circle(point, radius + border, INK, true, -1, true)
		draw_circle(point, radius, PAPER, true, -1, true)
	draw_style_box(panel, Rect2(-76 * unit, -height, 152 * unit, height * 2))
	var y := -10 * unit if not tool.is_empty() else 0.0
	draw_icon(Vector2(-48 * unit, y), unit)
	var title := I18n.t("agent.visuals.cat_" + LABELS[mood])
	var font := Fonts.bold()
	var pixels := roundi(20 * unit)
	var width := 95 * unit
	while pixels > roundi(Typography.LABEL_SMALL * unit) and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x > width:
		pixels -= 1
	draw_string(font, Vector2(-26 * unit, y + pixels * 0.35).round(), title, HORIZONTAL_ALIGNMENT_CENTER, width, pixels, INK)
	if not tool.is_empty():
		var detail := tool if tool.length() <= 24 else tool.left(23) + "…"
		var small := Fonts.medium()
		var detail_size := roundi(Typography.BODY_LARGE * unit)
		while detail.length() > 1 and small.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, detail_size).x > 128 * unit:
			detail = detail.left(detail.length() - 2) + "…"
		draw_string(small, (Vector2(-65, 22) * unit).round(), detail, HORIZONTAL_ALIGNMENT_CENTER, 130 * unit, detail_size, Color("705364"))
	pass


func draw_icon(p: Vector2, unit: float) -> void:
	var radius := 17 * unit
	var stroke := ControlSize.BORDER_XL * unit
	match mood:
		Mood.THINK:
			draw_circle(p, radius, Color("7354b5"), true, -1, true)
			for i in 3:
				var offset := Vector2((i - 1) * 8, -4 * maxf(0, sin(clock * 7 - i)))
				draw_circle(p + offset * unit, 2.6 * unit, Color.WHITE, true, -1, true)
		Mood.PRESS, Mood.WAIT:
			draw_circle(p, 14 * unit, Color("b9dbee"), false, stroke, true)
			draw_arc(p, 14 * unit, clock * 5, clock * 5 + 4.4, 28, Color("206aaf"), stroke, true)
		Mood.NOD, Mood.CELEBRATE:
			draw_circle(p, radius, Color("098354"), true, -1, true)
			var check := PackedVector2Array([p + Vector2(-9, 0) * unit, p + Vector2(-3, 7) * unit, p + Vector2(9, -7) * unit])
			draw_polyline(check, Color.WHITE, 4.5 * unit, true)
		Mood.STARTLED, Mood.SAD:
			draw_circle(p, radius, Color("d73644"), true, -1, true)
			draw_line(p + Vector2.UP * 10 * unit, p + Vector2.DOWN * 3 * unit, Color.WHITE, stroke, true)
			draw_circle(p + Vector2.DOWN * 8 * unit, 2.6 * unit, Color.WHITE, true, -1, true)
		Mood.CANCEL:
			draw_circle(p, radius, INK, true, -1, true)
			draw_rect(Rect2(p - Vector2.ONE * 7 * unit, Vector2.ONE * 14 * unit), PAPER)
	pass
