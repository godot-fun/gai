extends Control

## F6 preview. Drag the rail or step a frame with comma / period.
## 1–0 and Shift + 1–0 select the first 20. B, G, F select the final three.
## Space pauses, arrows select, L loops, T swaps theme, H hides controls.
const Reel = ParticleAssemblyArt.Score.Reel
const SampleRun = preload("SampleRun.gd")
const TITLES := [
	["Golden Thread", "一根金线"], ["Through the Pigment", "破色"], ["Turning Time", "解锁时刻"],
	["On the Wire", "踏弦"], ["Draw the Blade", "拔剑"], ["The Archer", "射箭"],
	["Spacewalk", "太空行走"], ["Marionette", "提线木偶"], ["Two Drops", "双滴相撞"],
	["Pigment", "颜料穿透"], ["Burst", "气球破裂"], ["Powder", "双色粉末"],
	["Syrup", "糖浆拉丝"], ["Brocade", "织锦"], ["The Lock", "机械锁"],
	["Glassblowing", "玻璃吹制"], ["Potter’s Wheel", "陶轮拉坯"], ["Laser Engraving", "激光雕刻"],
	["Movable Type", "活字压印"], ["The Escapement", "机械表装配"], ["Unbound", "解开书线"],
	["Light Loom", "织光机"], ["A Book of Light", "开卷生光"],
]
var captions := Translation.new()
var art := ParticleAssemblyArt.new()
var sample := SampleRun.new()
var selected := Reel.Act.THREAD
var cursor := 0.0
var paused := false
var repeat := false
var dragging := false
var chrome := true
var original_theme := ThemeColor.current_theme


func _ready() -> void:
	# These titles are specific to this standalone gallery. The preview
	# never changes the saved locale or loads the rest of the application.
	captions.locale = TranslationServer.get_locale()
	var language := 1 if I18n.get_locale().begins_with(I18n.ZH) else 0
	for i in range(TITLES.size()):
		captions.add_message("theatre.preview.%d" % i, TITLES[i][language])
	TranslationServer.add_translation(captions)
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.set_visual_visible(true, false)
	art.set_process(false)
	art.score.record = sample.record
	art.director.duration = INF
	show_frame()
	pass


func _exit_tree() -> void:
	TranslationServer.remove_translation(captions)
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func _process(delta: float) -> void:
	if paused or dragging or art.preparing:
		return
	cursor += delta
	if cursor >= Reel.duration(selected):
		cursor -= Reel.duration(selected)
		if not repeat:
			selected = ((selected + 1) % Reel.LENGTHS.size()) as Reel.Act
	show_frame()
	pass


func show_frame() -> void:
	var weave_time := cursor
	match selected:
		Reel.Act.THREAD:
			weave_time -= Reel.LOOM
		Reel.Act.LIBRARY:
			weave_time -= Reel.OVERTURE + Reel.LOOM
		Reel.Act.LANTERN:
			weave_time += Reel.TAUT - Reel.LOOM - Reel.LAST_PICK
	sample.seek(weave_time)
	art.score.seek(selected, cursor)
	# Leave the ambient field at the same position and velocity on a loop.
	var period := Reel.duration(selected) / TAU
	art.elapsed = period * sin(cursor / period)
	art.morph = 1.0
	art.form_hold = cursor
	art.update_shader_field()
	queue_redraw()
	pass


func jump(index: int) -> void:
	selected = posmod(index, Reel.LENGTHS.size()) as Reel.Act
	cursor = 0.0
	paused = false
	dragging = false
	show_frame()
	pass


func rail() -> Rect2:
	var width := minf(640.0, size.x * 0.74)
	var bottom := size.y - minf(Margin.ma_7, size.y * 0.085)
	return Rect2((size.x - width) * 0.5, bottom, width, ControlSize.border_md)


func seek_at(x: float) -> void:
	var bar := rail()
	cursor = Reel.duration(selected) * clampf((x - bar.position.x) / maxf(1.0, bar.size.x), 0.0, 1.0)
	show_frame()
	pass


func marker(index: int) -> Vector2:
	var bar := rail()
	return bar.position + Vector2(bar.size.x * (index + 0.5) / Reel.LENGTHS.size(), Margin.ma_4)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and dragging:
		seek_at(event.position.x)
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed:
			dragging = false
			return
		if not chrome:
			return
		if rail().grow(Margin.ma_2).has_point(event.position):
			dragging = true
			seek_at(event.position.x)
			return
		for i in range(Reel.LENGTHS.size()):
			if marker(i).distance_to(event.position) < minf(Margin.ma_2, rail().size.x * 0.49 / Reel.LENGTHS.size()):
				jump(i)
				return
		if event.position.distance_to(rail().position - Vector2(Margin.ma_5, 0.0)) < Margin.ma_3:
			paused = not paused
			queue_redraw()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE:
			gdf.shutdown()
		KEY_SPACE:
			paused = not paused
		KEY_H:
			chrome = not chrome
		KEY_COMMA, KEY_PERIOD:
			paused = true
			var step := 1.0 / 60.0 if event.keycode == KEY_PERIOD else -1.0 / 60.0
			cursor = clampf(cursor + step, 0.0, Reel.duration(selected))
			show_frame()
		KEY_B:
			jump(Reel.Act.BINDING)
		KEY_G:
			jump(Reel.Act.LANTERN)
		KEY_F:
			jump(Reel.Act.LIBRARY)
		KEY_L:
			repeat = not repeat
		KEY_LEFT, KEY_RIGHT:
			jump(selected + (1 if event.keycode == KEY_RIGHT else -1))
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			art.on_visual_theme_changed()
		_:
			if event.keycode >= KEY_0 and event.keycode <= KEY_9:
				jump(posmod(event.keycode - KEY_1, 10) + (10 if event.shift_pressed else 0))
	queue_redraw()
	pass


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Colors.app_background)
	if not chrome:
		return
	var bar := rail()
	var point := bar.position + Vector2(bar.size.x * cursor / Reel.duration(selected), 0.0)
	var ink := Colors.primary_text
	var hint := Colors.secondary_text
	if size.x > 388.0 and size.y > 220.0:
		var line := Vector2(Margin.ma_6, Margin.ma_8)
		var name_text := "%02d   %s" % [selected + 1, I18n.t("theatre.preview.%d" % selected)]
		draw_string(Fonts.medium(), line, name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.title_medium, ink)
		var stamp := "%05.2f / %05.2f" % [cursor, Reel.duration(selected)]
		draw_string(Fonts.code(), line, stamp, HORIZONTAL_ALIGNMENT_RIGHT, size.x - line.x * 2.0, Typography.label_medium, hint)
	draw_rect(bar, Color(hint, 0.41))
	draw_line(bar.position, point, ink, bar.size.y, true)
	draw_circle(point, Margin.ma_1, ink, true, -1.0, true)
	var box := bar.position - Vector2(Margin.ma_5, 0.0)
	var extent := float(Margin.ma_1)
	if paused:
		draw_colored_polygon(PackedVector2Array([box + Vector2(-1, -1) * extent, box + Vector2(1, 0) * extent, box + Vector2(-1, 1) * extent]), ink)
	else:
		for side: float in [-1.0, 1.0]:
			var p := box + Vector2(side * ControlSize.radius_xs, 0.0)
			draw_line(p - Vector2.DOWN * extent, p + Vector2.DOWN * extent, ink, ControlSize.border_md, true)
	for i in range(Reel.LENGTHS.size()):
		var r := minf(ControlSize.radius_xs, bar.size.x / (Reel.LENGTHS.size() * 5.0))
		draw_circle(marker(i), r * (1.74 if i == selected else 1.0), ink if i == selected else hint, true, -1.0, true)
	if repeat:
		draw_arc(marker(selected), Margin.ma_2, 0.0, TAU, 24, ink, ControlSize.border_sm, true)
	pass
