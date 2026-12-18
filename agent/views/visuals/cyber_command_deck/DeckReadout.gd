extends RefCounted

const PICKUP_START := 0.064
const PICKUP_END := 0.42


## All slots have the same geometry. Measure translated labels once per
## layout so a long action or a change in outcome never moves another column.
var bounds := Vector2.ZERO
var locale := ""
var full := false
var small := false
var title_px := 0
var label_px := 0
var detail_px := 0
var title_width := 0
var status_width := 0.0
var timer_width := 0.0
var statuses := PackedStringArray()
var status_offsets := PackedFloat32Array()


func fit(size: Vector2) -> void:
	var language := TranslationServer.get_locale()
	if bounds == size and locale == language:
		return
	bounds = size
	locale = language
	full = size.y >= 64.0 and size.x >= 116.0
	small = size.y < 39.0 or size.x < 89.0
	title_px = clampi(roundi(minf(size.y * 0.195, size.x * 0.108)), Typography.LABEL_MEDIUM, Typography.DISPLAY_MEDIUM)
	label_px = clampi(roundi(minf(size.y * 0.133, size.x * 0.079)), Typography.LABEL_SMALL, Typography.HEADLINE_LARGE)
	detail_px = clampi(roundi(minf(size.y * 0.148, size.x * 0.084)), Typography.LABEL_SMALL, Typography.HEADLINE_LARGE)
	timer_width = measure("999 ms", Fonts.code(), label_px)
	status_width = 0.0
	statuses.clear()
	for state in range(CyberCommandDeck.PodState.EXECUTING, CyberCommandDeck.PodState.STOPPED + 1):
		var text := CyberCommandDeck.pod_status(state)
		text = text.capitalize()
		statuses.append(text)
		status_width = maxf(status_width, measure(text, Fonts.semibold(), label_px))
	status_offsets.clear()
	for text in statuses:
		status_offsets.append(roundf((status_width - measure(text, Fonts.semibold(), label_px)) * 0.5))
	var room := size.x - 1.39 * label_px - roundf(title_px * 0.58)
	if small or room - status_width < maxf(size.x * 0.49, 5.2 * Typography.LABEL_MEDIUM):
		status_width = 0.0
	title_width = floori(room - status_width)
	if status_width > 0.0:
		var ems := 7.7 if status_width > label_px * 4.0 else 4.0
		title_px = clampi(floori(title_width / ems), maxi(Typography.LABEL_MEDIUM, roundi(title_px * 0.84)), title_px)
	pass


## The action, subject and time occupy separate baselines. The compact
## variant spends its second line on the subject and keeps the status glyph.
func draw_info(deck: CyberCommandDeck, pod: CyberCommandDeck.ToolPod, rect: Rect2, tint: Color, progress: float) -> void:
	var h := rect.size.y
	var w := rect.size.x
	var live := pod.state <= CyberCommandDeck.PodState.EXECUTING
	var state := CyberCommandDeck.PodState.EXECUTING if live else pod.state
	var ink := Color(tint, 1.0)
	var title_color := Colors.primary_text.lerp(ink, 0.12 if live else 0.047)
	var subject := pod.info.context()
	var header_y := 0.306
	if full:
		header_y = 0.352 if subject.is_empty() else 0.25
	var y := rect.position.y + roundf(h * (0.5 if small else header_y))
	y += roundf(h * 0.051 * (1.0 - progress))
	var title := pod.fitted_title(Fonts.semibold(), title_px, title_width, true)
	line(deck, Vector2(rect.position.x, y), title, Fonts.semibold(), title_px, Color(title_color, tint.a))
	var alpha := tint.a * smoothstep(0.79, 1.0, progress)
	var state_color := Color(ink.lerp(Colors.primary_text, 0.14), alpha)
	var index := state - CyberCommandDeck.PodState.EXECUTING
	var status_x := rect.end.x - status_width
	if status_width > 0.0:
		# Center the icon and text together in a fixed slot, even for "失败".
		if full and progress > 0.84:
			var local := Vector2(status_x, y) - deck.layout.rects[pod.slot].position
			var half := (status_width + 1.39 * label_px) * 0.5
			deck.projection.indicators[pod.slot] = Vector4(local.x + status_width - half, local.y, half + 0.44 * label_px, 0.807 * label_px)
		status_x += status_offsets[index]
	deck.draw_indicator(Vector2(status_x - 0.78 * label_px, y), pod, label_px * 0.417, state_color)
	if status_width > 0.0:
		var status := statuses[index]
		line(deck, Vector2(status_x, y), status, Fonts.semibold(), label_px, state_color)
	if small:
		return
	var info_color := Color(Colors.secondary_text.lerp(Colors.primary_text, 0.43), alpha)
	if full or not subject.is_empty():
		var row := rect.position.y + roundf(h * (0.509 if full else 0.695))
		var face := Fonts.medium() if not pod.info.subject_key.is_empty() else Fonts.code()
		var value := pod.info.detail.fit(subject, face, detail_px, floori(w), true)
		line(deck, Vector2(rect.position.x, row), value, face, detail_px, info_color)
	if full or subject.is_empty():
		draw_time(deck, pod, rect, Color(ink, alpha))
	pass


func draw_time(deck: CyberCommandDeck, pod: CyberCommandDeck.ToolPod, rect: Rect2, tint: Color) -> void:
	var px := label_px
	var y := rect.position.y + roundf(rect.size.y * (0.801 if full else 0.70))
	var face := Fonts.code()
	var timer := time_text(pod.duration, pod.pending_state == CyberCommandDeck.PodState.NONE)
	var end := rect.end.x - measure(timer, face, px)
	var start := rect.position.x + measure(pod.number, face, px)
	if end < start + px:
		return
	var ink := tint.lerp(Colors.primary_text, 0.24)
	line(deck, Vector2(rect.position.x, y), pod.number, face, px, Color(ink, tint.a * 0.84))
	line(deck, Vector2(end, y), timer, face, px, Color(Colors.secondary_text.lerp(Colors.primary_text, 0.67), tint.a))
	var cap := minf(end, rect.end.x - timer_width)
	if full and cap - start > px * 3.65:
		var origin := deck.layout.rects[pod.slot].position.x
		var left := start + px * 0.71
		var right := cap - px * 0.71
		var note := draw_result(deck, pod, Vector2((left + right) * 0.5, y), right - left, tint.a)
		deck.projection.set_trace(pod.slot, left - origin, right - origin, note)
	pass


## Let the return pulse clear before replacing the waveform. Keep the file
## name, column widths and timer stationary throughout the transition.
func draw_result(deck: CyberCommandDeck, pod: CyberCommandDeck.ToolPod, at: Vector2, width: float, opacity: float) -> bool:
	var alpha := opacity * smoothstep(0.18, 0.35, pod.age)
	if pod.state == CyberCommandDeck.PodState.FAILED and not pod.info.problem_key.is_empty():
		var reason := I18n.t(pod.info.problem_key)
		var span := measure(reason, Fonts.medium(), label_px)
		if span > width:
			return false
		line(deck, at - Vector2.RIGHT * (span * 0.5), reason, Fonts.medium(), label_px, Color(CyberCommandDeck.display_color(pod.state), alpha))
		return true
	if pod.state != CyberCommandDeck.PodState.COMPLETE:
		return false
	var plus := pod.info.added
	var minus := pod.info.removed
	if plus.is_empty() and minus.is_empty():
		return false
	var face := Fonts.code()
	var removed := measure(minus, face, label_px)
	var gap := label_px * 0.74 if not plus.is_empty() and not minus.is_empty() else 0.0
	var span := measure(plus, face, label_px) + gap + removed
	if span > width:
		return false
	line(deck, at - Vector2.RIGHT * (span * 0.5), plus, face, label_px, Color(Colors.success, alpha))
	line(deck, at + Vector2.RIGHT * (span * 0.5 - removed), minus, face, label_px, Color(Colors.error, alpha))
	return true


static func time_text(seconds: float, ticking: bool = false) -> String:
	if not ticking and seconds < 1.0:
		return "%d ms" % mini(999, roundi(seconds * 1000.0)) if seconds >= 0.001 else "<1 ms"
	if seconds < 59.95:
		return "%.1f s" % seconds
	if seconds < 60.0:
		return "1:00"
	var n := int(seconds)
	return "%d:%02d:%02d" % [n / 3600, n / 60 % 60, n % 60] if n >= 3600 else "%d:%02d" % [n / 60, n % 60]


static func measure(text: String, font: Font, px: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func line(deck: CyberCommandDeck, center: Vector2, text: String, font: Font, px: int, color: Color) -> void:
	if not text.is_empty():
		var pos := center.round() + Vector2.DOWN * CyberCommandDeck.baseline(font, px)
		deck.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	pass


## The line retracts behind the badge, including when a new tool reopens it.
static func dock_distance(folded: float) -> float:
	return 1.0 - smoothstep(PICKUP_END, 1.0, folded)


## Carry the icon out of its glass recess to the same port that opened
## the panel. Hand it over to the wire without changing position or size.
static func badge_center(deck: CyberCommandDeck, slot: int, start: Vector2, folded: float, radius: float) -> Vector2:
	var layout := deck.layout
	var path := layout.paths[slot]
	var distance := dock_distance(folded)
	var point := CyberCommandDeck.polyline_point(path, distance, layout.travel[slot])
	var bound := Vector2.ONE * (radius + 1.0)
	var pickup := smoothstep(PICKUP_START, PICKUP_END, folded)
	return start.lerp(point, pickup).clamp(bound, deck.size - bound)


static func icon_color(pod: CyberCommandDeck.ToolPod, tint: Color) -> Color:
	var active := pod.state <= CyberCommandDeck.PodState.EXECUTING
	var strength := 0.54 if active else lerpf(0.54, 0.31, smoothstep(0.0, 0.23, pod.age))
	return tint.lerp(Colors.primary_text, strength)


## In tiny windows the status symbol takes precedence over the tool glyph.
static func draw_docked(deck: CyberCommandDeck, pod: CyberCommandDeck.ToolPod, folded: float, tint: Color, icon: Vector2, icon_size: int) -> void:
	var layout := deck.layout
	var path := layout.paths[pod.slot]
	var distance := dock_distance(folded)
	var pickup := smoothstep(PICKUP_START, PICKUP_END, folded)
	var radius := clampf(0.10 * layout.radius, 5.5, 44.0)
	var r := lerpf(float(icon_size), radius, pickup) if icon_size > 0 else radius
	var point := badge_center(deck, pod.slot, icon, folded, r)
	var alpha := tint.a if icon_size > 0 else tint.a * smoothstep(0.14, 0.33, folded)
	if alpha <= 0.0:
		return
	if deck.phase == CyberCommandDeck.DeckPhase.ENDING:
		var start := 0.139 + float(3 - pod.slot / 2) * 0.029
		var t := smoothstep(start, start + 0.36, deck.scan_wave)
		if t > 0.0 and distance < 0.025:
			draw_final_trail(deck, path[0], t, r, Color(tint, alpha))
		alpha *= 1.0 - smoothstep(start, start + 0.16, deck.scan_wave)
		if alpha <= 0.0:
			return
	var color := Color(tint, alpha)
	var symbol := Color(icon_color(pod, color).lerp(color, pickup), alpha)
	var base := Color(CyberCommandDeck.palette_fill, alpha)
	var flare := 0.23 + sin(distance * PI) * 0.53 + sin(pickup * PI) * 0.71
	var lift := smoothstep(PICKUP_START, 0.19, folded) if icon_size > 0 else 1.0
	deck.projection.add_badge(pod, point, r, Color(color, lift * alpha), flare)
	if radius < 12.0:
		var swap := smoothstep(0.0, 0.68, pickup) if icon_size > 0 else 1.0
		if swap < 1.0:
			deck.draw_icon(pod, point, icon_size, Color(symbol, alpha * (1.0 - swap)), r)
		if swap > 0.0:
			deck.draw_indicator(point, pod, r * 0.44, Color(tint, alpha * swap))
		return
	var edge := roundi(radius * 1.04)
	if pickup < 1.0 and icon_size > 0:
		deck.draw_icon(pod, point, icon_size, symbol, lerpf(icon_size, edge, pickup))
	else:
		deck.draw_icon(pod, point, edge, color)
	var seal_scale := smoothstep(0.19, PICKUP_END, folded)
	if seal_scale <= 0.0:
		return
	var side := -1.0 if point.x < layout.center.x else 1.0
	var seal := point + Vector2(0.71 * side, 0.61) * r
	deck.draw_circle(seal, r * 0.39 * seal_scale, base, true, -1.0, true)
	deck.draw_circle(seal, r * 0.34 * seal_scale, color, true, -1.0, true)
	deck.draw_indicator(seal, pod, r * 0.18 * seal_scale, base)
	pass


## Collapse the badges into curved streaks before the center releases its wave.
static func draw_final_trail(deck: CyberCommandDeck, start: Vector2, time: float, r: float, ink: Color) -> void:
	var center := deck.layout.center
	if time >= 1.0:
		return
	var offset := start - center
	var trail := PackedVector2Array()
	var shades := PackedColorArray()
	var opacity := smoothstep(0.0, 0.069, time) * (1.0 - smoothstep(0.68, 1.0, time)) * ink.a
	var tint := ink.lerp(CyberCommandDeck.display_color(deck.outcome), time)
	var target := maxf(0.45, deck.projection.camera.scale_factor * 1.017)
	for i in 17:
		var k := float(i) / 16.0
		var p := time * (1.0 - k * 0.48)
		var arm := lerpf(offset.length(), deck.layout.radius * target, p)
		var direction := offset.normalized().rotated(1.47 * p)
		trail.append(center + direction * arm)
		shades.append(Color(tint, opacity * (1.0 - k)))
	deck.draw_polyline_colors(trail, shades, 1.93 * deck.layout.line_scale, true)
	deck.draw_glow(trail[0], r * 2.2, Color(tint, opacity))
	deck.draw_circle(trail[0], r * 0.20, Color(Colors.primary_text, opacity), true, -1.0, true)
	pass
