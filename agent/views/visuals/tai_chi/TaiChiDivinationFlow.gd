class_name TaiChiDivinationFlow
extends RefCounted

## Final one-spin divination stage. The Fuxi circle remains still while a fine
## seven-star pointer rotates around the center and selects one hexagram.

const StarTrails := preload("res://agent/views/visuals/tai_chi/TaiChiStarTrails.gd")
const Brush := preload("res://agent/views/visuals/tai_chi/TaiChiBrush.gd")

## Normalized radii and transverse offsets of the four bowl stars and three
## handle stars. The last star lies exactly on the pointer bearing.
const DIPPER := [
	Vector2(0.203, 0.022), Vector2(0.202, -0.044), Vector2(0.251, -0.053),
	Vector2(0.263, 0.003), Vector2(0.305, 0.021), Vector2(0.344, 0.032), Vector2(0.388, 0.0),
]
const PROMPT_SECONDS := 4.5
const SPIN_SECONDS := 8.0
const LANDING_SECONDS := PROMPT_SECONDS + SPIN_SECONDS
const FLY_SECONDS := 2.3
const RESULT_OFFSET := Vector2(0.0, -0.17)
const RESULT_REVEAL_SECONDS := 0.8
const RESULT_HOLD_SECONDS := 3.0
const TOTAL_SECONDS := LANDING_SECONDS + FLY_SECONDS + RESULT_REVEAL_SECONDS + RESULT_HOLD_SECONDS

var brush := Brush.new()
var elapsed: float = 0.0
var active: bool = false
var selected_value: int = TaiChiHexagramCatalog.HEXAGRAM_COUNT - 1
var target_rotation: float = 0.0


func reset() -> void:
	elapsed = 0.0
	active = false
	selected_value = TaiChiHexagramCatalog.HEXAGRAM_COUNT - 1
	target_rotation = 0.0
	pass


func begin(forced_value: int = -1) -> void:
	elapsed = 0.0
	active = true
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var last_value := TaiChiHexagramCatalog.HEXAGRAM_COUNT - 1
	selected_value = clampi(forced_value, 0, last_value) if forced_value >= 0 else rng.randi_range(0, last_value)
	var selected_position := TaiChiHexagramCatalog.fuxi_position_from_value(selected_value)
	var landing_offset := float(selected_position) / float(TaiChiHexagramCatalog.HEXAGRAM_COUNT) * TAU
	target_rotation = TAU * float(rng.randi_range(5, 7)) + landing_offset
	pass


func advance(delta: float) -> bool:
	if not active or elapsed >= TOTAL_SECONDS:
		return false
	var previous := elapsed
	elapsed = minf(TOTAL_SECONDS, elapsed + delta)
	# Keep the completion timer running without rebuilding 384 stationary lines.
	return previous < TOTAL_SECONDS - RESULT_HOLD_SECONDS


func prompt_progress() -> float:
	return smoothstep(1.35, 2.05, elapsed) \
		* (1.0 - smoothstep(PROMPT_SECONDS - 1.29, PROMPT_SECONDS - 0.53, elapsed))


func spin_progress() -> float:
	return clampf((elapsed - PROMPT_SECONDS) / SPIN_SECONDS, 0.0, 1.0)


## Zero is the instant the handle reaches the selected Fuxi bearing. Freeze
## this clock once all motion has stopped, including on a resize in the hold.
func time_from_landing() -> float:
	return minf(elapsed - LANDING_SECONDS, FLY_SECONDS + RESULT_REVEAL_SECONDS)


func flight_progress() -> float:
	return smoothstep(0.08, FLY_SECONDS, time_from_landing())


func selected_direction() -> Vector2:
	var slot := TaiChiHexagramCatalog.fuxi_position_from_value(selected_value)
	return Vector2.from_angle(-PI * 0.5 + TAU * slot / TaiChiHexagramCatalog.HEXAGRAM_COUNT)


## The light, loose stars and lifted symbol all use this one trajectory.
## Bow away from the center line even if the selected slot is at a pole.
func flight_position(side: float) -> Vector2:
	return flight_position_at(side, flight_progress())


func flight_position_at(side: float, flight: float) -> Vector2:
	var direction := selected_direction()
	var source := direction * TaiChiHexagramCatalog.hexagram_ring_radius(side)
	var arc := direction.orthogonal() * sin(flight * PI) * side * 0.102
	return source.lerp(RESULT_OFFSET * side, ease(flight, -1.29)) + arc


func result_progress() -> float:
	return smoothstep(FLY_SECONDS, FLY_SECONDS + RESULT_REVEAL_SECONDS, time_from_landing())


func animation_finished() -> bool:
	return elapsed >= TOTAL_SECONDS


func pointer_rotation() -> float:
	var t := spin_progress()
	# Cubic ease-out is strictly monotonic: the needle only moves forward and
	# continuously loses speed until it reaches the selected hexagram.
	var deceleration := 1.0 - pow(1.0 - t, 3.0)
	return target_rotation * deceleration


func highlighted_position() -> int:
	var step := TAU / float(TaiChiHexagramCatalog.HEXAGRAM_COUNT)
	return posmod(int(round(pointer_rotation() / step)), TaiChiHexagramCatalog.HEXAGRAM_COUNT)


func highlighted_value() -> int:
	return TaiChiHexagramCatalog.value_from_fuxi_position(highlighted_position())


func draw(canvas: Control) -> void:
	if not active:
		return
	var center := canvas.size * 0.5
	var short_side := minf(canvas.size.x, canvas.size.y)
	draw_echo(canvas, short_side)
	draw_wheel(canvas, center, short_side)
	draw_constellations(canvas, center, short_side)
	draw_needle(canvas, center, short_side)
	if elapsed < 1.35:
		TaiChiHexagramFlow.draw_panorama_caption(canvas, center, short_side, 1.0 - smoothstep(0.85, 1.35, elapsed))
	elif elapsed < PROMPT_SECONDS:
		draw_prompt(canvas, center)
	elif elapsed < LANDING_SECONDS:
		draw_spinning_label(canvas, center)
	else:
		draw_selected_hexagram(canvas, center, short_side)
	if result_progress() > 0.0:
		draw_result(canvas, center)
	pass


## Preserve each Fuxi bearing. More solid lines place the corresponding
## star farther out, making a unique profile for each octant of the chart.
static func star_position(slot: int) -> Vector2:
	var value := TaiChiHexagramCatalog.value_from_fuxi_position(slot)
	var solid := 0
	for bit in 6:
		solid += (value >> bit) & 1
	var radius := 0.251 + 0.019 * solid + 0.008 * sin(slot * 9.18)
	return Vector2.from_angle(-PI * 0.5 + TAU * slot / TaiChiHexagramCatalog.HEXAGRAM_COUNT) * radius


func draw_constellations(canvas: Control, center: Vector2, side: float) -> void:
	var hit := time_from_landing()
	var fade := (1.0 - smoothstep(-0.13, 0.045, hit)) * smoothstep(195.0, 379.0, side)
	if fade <= 0.0:
		return
	var sweep := pointer_rotation() - PI * 0.5
	var following := smoothstep(0.0, 0.05, spin_progress())
	var tint := TaiChiGlowDrawing.gold()
	var target := selected_direction().angle()
	var rim := TaiChiHexagramCatalog.hexagram_ring_radius(1.0)
	var last := Vector2.ZERO
	var last_ready := 0.0
	var collect := smoothstep(-1.73, -0.31, hit)
	for slot in TaiChiHexagramCatalog.HEXAGRAM_COUNT:
		var vector := star_position(slot)
		var phase := (elapsed - 0.087 * (slot % 8) - 0.04 * sin(slot * 8.32) - 0.04) / 1.32
		var behind := angle_difference(vector.angle(), sweep)
		var shine := (1.0 - smoothstep(0.0, 0.7, absf(behind - 0.24))) * following
		var flicker := 0.5 + 0.5 * cos(elapsed * 2.16 + slot * 7.25)
		var opacity := fade * smoothstep(0.0, 0.16, phase)
		var pos := center + vector * side
		if phase < 1.14:
			pos = StarTrails.incoming(canvas, vector, slot, phase, side, opacity, false)
		elif hit > -1.66:
			pos = center + side * StarTrails.gather(vector, target, rim, hit, slot)
			var path := PackedVector2Array()
			for j in 10:
				path.append(center + side * StarTrails.gather(vector, target, rim, hit - 0.022 * j, slot))
			StarTrails.trail(canvas, path, tint, maxf(1.0, side * 0.0015), opacity * (0.72 - collect * 0.34), false)
		var gap := absf(pos.y - center.y) / side
		opacity *= 1.0 - prompt_progress() * (1.0 - smoothstep(0.084, 0.143, gap))
		var entering := 1.0 - smoothstep(0.79, 1.13, phase)
		var radius := clampf(side * 0.00173, 0.81, 2.43) * (1.0 + shine * 1.1 + flicker * 0.29 + 0.69 * entering)
		var ready := opacity * smoothstep(0.74, 1.03, phase)
		if slot % 8 != 0:
			var line_alpha := minf(ready, last_ready) * (0.29 + shine * 0.32) * (1.0 - smoothstep(-1.78, -1.48, hit))
			canvas.draw_line(last, pos, Color(tint, line_alpha), 1.04, true)
		last = pos
		last_ready = ready
		var light := opacity * (0.66 + 0.21 * flicker + 0.13 * shine)
		var hue := tint.lerp(TaiChiGlowDrawing.rice_paper(), maxf(entering, collect))
		TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 7.4, Color(tint, light * (0.39 + 0.27 * entering)))
		TaiChiGlowDrawing.draw_halo(canvas, pos, radius * 2.93, Color(hue, light * 1.81))
	pass


func draw_wheel(canvas: Control, center: Vector2, short_side: float) -> void:
	var radius := TaiChiHexagramCatalog.hexagram_ring_radius(short_side)
	var width := TaiChiHexagramCatalog.wheel_symbol_width(short_side)
	var line_gap := TaiChiHexagramCatalog.wheel_line_gap(short_side)
	var flight := flight_progress()
	var pointer := pointer_rotation()
	var step := TAU / TaiChiHexagramCatalog.HEXAGRAM_COUNT
	var spin := smoothstep(PROMPT_SECONDS - 0.2, PROMPT_SECONDS + 0.3, elapsed)
	var focus_width := step * lerpf(1.85, 0.92, spin_progress())
	var selected_position := TaiChiHexagramCatalog.fuxi_position_from_value(selected_value)
	canvas.draw_arc(center, TaiChiHexagramCatalog.hexagram_inner_ring_radius(short_side), 0.0, TAU, 192,
		TaiChiGlowDrawing.outer_ring_color(0.14), 1.2, true)
	canvas.draw_arc(center, TaiChiHexagramCatalog.hexagram_outer_ring_radius(short_side), 0.0, TAU, 192,
		TaiChiGlowDrawing.outer_ring_color(0.08), 1.0, true)
	for position in TaiChiHexagramCatalog.HEXAGRAM_COUNT:
		if time_from_landing() >= 0.0 and position == selected_position:
			continue
		var angle := -PI * 0.5 + TAU * float(position) / float(TaiChiHexagramCatalog.HEXAGRAM_COUNT)
		var point := center + Vector2.from_angle(angle) * radius
		var distance := absf(angle_difference(pointer, position * step))
		var focus := spin * (1.0 - smoothstep(0.0, focus_width, distance))
		var alpha := lerpf(TaiChiTrigramDrawing.BASE_ALPHA, TaiChiTrigramDrawing.HIGHLIGHT_ALPHA, focus) * lerpf(1.0, 0.2, flight)
		var scale := lerpf(1.0, TaiChiHexagramCatalog.HEXAGRAM_HIGHLIGHT_SCALE, focus)
		var value := TaiChiHexagramCatalog.value_from_fuxi_position(position)
		TaiChiTrigramDrawing.draw_symbol(canvas, point, value, TaiChiHexagramCatalog.HEXAGRAM_LINE_COUNT,
			width * scale, line_gap * scale,
			minf(2.0, line_gap * 0.6) * scale, alpha, angle + PI * 0.5)
	pass


## Assemble the seven stars one after another. Draw each connection towards
## the newly arrived point. The four bowl stars close before the handle.
func dipper_phase(slot: int) -> float:
	return (elapsed - (PROMPT_SECONDS - 2.39) - 0.126 * slot) / 1.32


func draw_needle(canvas: Control, center: Vector2, side: float) -> void:
	var hit := time_from_landing()
	var fade := 1.0 - smoothstep(0.0, 0.51, hit)
	if dipper_phase(0) <= 0.0 or fade <= 0.0:
		return
	var angle := -PI * 0.5 + pointer_rotation()
	var gold := TaiChiGlowDrawing.gold()
	var white := TaiChiGlowDrawing.rice_paper()
	var alpha := smoothstep(0.57, 1.0, dipper_phase(0)) * fade
	var hub := side * 0.176
	canvas.draw_arc(center, hub, 0.0, TAU, 144, Color(gold, alpha * 0.49), 1.0, true)
	for slot in 8:
		var start := slot * PI / 4.0 - PI / 8.0
		canvas.draw_arc(center, hub * 0.94, start + 0.05, start + PI / 4.0 - 0.05, 18,
			TaiChiGlowDrawing.inner_ring_color(alpha * 0.25), 1.0, true)
	var stars := PackedVector2Array()
	for i in DIPPER.size():
		var point: Vector2 = DIPPER[i].rotated(angle)
		var phase := dipper_phase(i)
		var pos := center + point * side
		if phase < 1.14:
			pos = StarTrails.incoming(canvas, point, i, phase, side, fade * smoothstep(0.0, 0.16, phase), true)
		stars.append(pos)
	draw_sweep(canvas, center, side, stars, alpha)
	for i in range(1, 8):
		var source := stars[i - 1] if i < 7 else stars[3]
		var target := stars[i] if i < 7 else stars[0]
		var extend := smoothstep(0.83, 1.07, dipper_phase(i if i < 7 else 3))
		if extend <= 0.0:
			continue
		var end := source.lerp(target, extend)
		var width := clampf(side * 0.00228, 1.13, 2.55)
		canvas.draw_line(source, end, Color(gold, alpha * 0.27), width * 3.7, true)
		canvas.draw_line(source, end, Color(white.lerp(gold, 0.37), alpha * 0.96), width, true)
	var lock := smoothstep(-2.3, -0.16, hit)
	for i in stars.size():
		var phase := dipper_phase(i)
		if phase <= 0.0:
			continue
		var pulse := 1.0 - smoothstep(0.0, 0.26, absf(phase - 0.99))
		var radius := clampf(side * 0.0057, 1.69, 6.6) * (1.0 + pulse * 0.89)
		if i == 6:
			radius *= 1.26 + lock * 0.37
		StarTrails.beacon(canvas, stars[i], radius, smoothstep(0.0, 0.21, phase) * fade)
	var tip := stars[-1]
	var direction := Vector2.from_angle(angle)
	var tangent := direction.orthogonal()
	var arrow := fade * smoothstep(0.99, 1.19, dipper_phase(6))
	for signum: float in [-1.0, 1.0]:
		canvas.draw_line(tip + (direction - tangent * signum) * side * 0.013, tip + direction * side * 0.027,
			Color(white, arrow), 1.8, true)
	pass


func draw_sweep(canvas: Control, center: Vector2, side: float, stars: PackedVector2Array, alpha: float) -> void:
	var sweep := minf(pointer_rotation(), 2.47 * pow(1.0 - spin_progress(), 2.0))
	if sweep < 0.002:
		return
	for i in stars.size():
		var path := PackedVector2Array()
		var radius := stars[i] - center
		for sample in 41:
			var u := sample / 40.0
			path.append(center + radius.rotated(-sweep * u))
		var tip := i == 6
		var width := maxf(1.2, side * (0.0036 if tip else 0.00176))
		StarTrails.trail(canvas, path, TaiChiGlowDrawing.gold(), width, alpha * (0.93 if tip else 0.59), true)
	pass


func draw_prompt(canvas: Control, center: Vector2) -> void:
	var alpha := prompt_progress()
	var side := minf(canvas.size.x, canvas.size.y)
	TaiChiGlowDrawing.draw_light_centered_text(canvas, "八卦定运势，运势生大业。", center - Vector2(0.0, side * 0.04),
		clampi(int(side * 0.05), 11, 56), alpha * 0.88)
	var lines := ["The eight trigrams determine good fortune and misfortune.", "Good fortune and misfortune create the great field of action."]
	TaiChiGlowDrawing.draw_subtitle(canvas, lines, center + Vector2.DOWN * side * 0.042,
		clampi(int(side * 0.019), 9, 17), alpha * 0.76, side * 0.74)
	pass


func draw_spinning_label(canvas: Control, center: Vector2) -> void:
	var side := minf(canvas.size.x, canvas.size.y)
	var entry := TaiChiHexagramCatalog.entry_from_value(highlighted_value())
	var t := elapsed - PROMPT_SECONDS
	var alpha := smoothstep(0.0, 0.34, t) * (1.0 - smoothstep(-0.66, -0.21, time_from_landing()))
	if alpha <= 0.0:
		return
	var size := side * 0.091
	var color := TaiChiGlowDrawing.rice_paper().lerp(TaiChiGlowDrawing.gold(), 0.34)
	brush.wet_strokes.clear()
	for i in 2:
		var origin := center + Vector2(size * (-1.04 + 1.08 * i), -size * 0.74)
		brush.draw_glyph(canvas, Brush.QUESTION[i], origin, size,
			smoothstep(0.47 * i, 0.65 + 0.47 * i, t), Color(color, alpha))
	TaiChiGlowDrawing.draw_light_centered_text(canvas, "第 %d 卦 · %s" % [entry.number, entry.full_name],
		center + Vector2(0.0, side * 0.065), clampi(int(side * 0.021), 7, 23),
		alpha * 0.83 * smoothstep(0.56, 0.77, spin_progress()))
	pass


func draw_selected_hexagram(canvas: Control, center: Vector2, short_side: float) -> void:
	var flight := flight_progress()
	var selected_angle := selected_direction().angle()
	var target := center + RESULT_OFFSET * short_side
	var position := center + flight_position(short_side)
	var initial := TaiChiHexagramCatalog.HEXAGRAM_HIGHLIGHT_SCALE
	var width := lerpf(TaiChiHexagramCatalog.wheel_symbol_width(short_side) * initial, minf(150.0, short_side * 0.16), flight)
	var line_gap := lerpf(TaiChiHexagramCatalog.wheel_line_gap(short_side) * initial, minf(19.0, short_side * 0.021), flight)
	var line_width := lerpf(minf(2.0 * initial, line_gap * 0.6), minf(5.0, short_side * 0.009), flight)
	draw_medallion(canvas, target, short_side, flight)
	draw_inlays(canvas, center, short_side)
	TaiChiTrigramDrawing.draw_symbol(canvas, position, selected_value, 6, width, line_gap, line_width,
		lerpf(TaiChiTrigramDrawing.HIGHLIGHT_ALPHA, 0.87, flight), lerp_angle(selected_angle + PI * 0.5, 0.0, flight))
	pass


## The star field collapses into two arcs. Six inlaid beads on each side
## echo the actual result, reading from the uppermost line down.
func draw_medallion(canvas: Control, target: Vector2, side: float, flight: float) -> void:
	var reveal := smoothstep(0.55, 0.99, flight)
	if reveal <= 0.0:
		return
	var tint := TaiChiGlowDrawing.gold()
	var radius := side * 0.112
	var stroke := maxf(0.8, side * 0.0011)
	for signum: float in [-1.0, 1.0]:
		var start := -PI * 0.5 + signum * 0.062
		var finish := start + signum * 2.51 * reveal
		canvas.draw_arc(target, radius, start, finish, 58, Color(tint, 0.69 * reveal), stroke, true)
		canvas.draw_arc(target, radius * 0.956, start, finish, 58, Color(tint, 0.31 * reveal), stroke, true)
		TaiChiGlowDrawing.draw_star(canvas, target + Vector2.from_angle(finish) * radius,
			maxf(0.86, side * 0.0024), reveal * 0.79)
	TaiChiGlowDrawing.draw_star(canvas, target - Vector2.DOWN * radius, stroke * 2.55, reveal)
	pass


## The seven waypoints reappear as a distant constellation above the
## returning lake. Reserve the space above the dial in a tall window.
func draw_echo(canvas: Control, side: float) -> void:
	var ratio := canvas.size.x / canvas.size.y
	var wide := smoothstep(1.30, 1.63, ratio)
	var tall := 1.0 - smoothstep(0.53, 0.71, ratio)
	var reveal := smoothstep(1.85, 2.96, time_from_landing()) * maxf(wide, tall)
	if reveal <= 0.0:
		return
	var anchor := canvas.size * (Vector2(0.765, 0.128) if wide > 0.0 else Vector2(0.69, 0.187))
	var gain := side * (1.21 if wide > 0.0 else 1.67)
	var tint := TaiChiGlowDrawing.gold()
	var points := PackedVector2Array()
	for i in DIPPER.size():
		var offset: Vector2 = DIPPER[i] - Vector2(0.29, 0.0)
		var pos := anchor + offset.rotated(-0.34) * gain
		var alpha := reveal * smoothstep(0.066 * i, 0.54 + 0.066 * i, reveal)
		if i > 0:
			canvas.draw_line(points[-1], pos, Color(tint, alpha * 0.44), 1.0, true)
		if i == 3:
			canvas.draw_line(pos, points[0], Color(tint, alpha * 0.44), 1.0, true)
		points.append(pos)
		TaiChiGlowDrawing.draw_star(canvas, pos, maxf(1.5, gain * (0.0031 if i == 6 else 0.0023)), alpha * 0.89)
	pass


## Twelve threads start in the wake of the selected symbol and rotate into
## the six pairs of inlays. Bit zero remains the top line on either side.
func draw_inlays(canvas: Control, center: Vector2, side: float) -> void:
	var flight := flight_progress()
	if flight <= 0.0 or side < 370.0:
		return
	var tint := TaiChiGlowDrawing.gold()
	var stroke := maxf(0.8, side * 0.0011)
	var reveal := smoothstep(0.07, 0.36, flight)
	var base := selected_direction().angle()
	var pos := center + flight_position(side)
	var gap := minf(19.0, side * 0.021)
	for row in 6:
		var solid := (selected_value & (1 << row)) != 0
		var y := (row - 2.5) * gap
		var rest := smoothstep(0.43 + row * 0.041, 0.773 + row * 0.041, flight)
		var radius := side * lerpf(0.041, 0.112, flight)
		var x := sqrt(maxf(0.0, side * side * 0.112 * 0.112 - y * y))
		for signum: float in [-1.0, 1.0]:
			var target := Vector2(x * signum, y)
			var angle := (base + row * 0.58 + flight * 5.21) + (PI if signum < 0.0 else 0.0)
			var theta := angle + rest * angle_difference(angle + (1.0 - flight) * 5.21, target.angle())
			var point := pos + Vector2.from_angle(theta) * radius
			if rest < 1.0:
				var path := PackedVector2Array()
				for i in 16:
					var past := maxf(0.0, flight - i * 0.0073)
					var turn := theta - i * 0.041 * (1.0 - rest)
					path.append(center + flight_position_at(side, past) + Vector2.from_angle(turn) * radius)
				StarTrails.trail(canvas, path, tint, stroke * 1.3, reveal * (1.0 - rest) * 0.83, false)
				TaiChiGlowDrawing.draw_halo(canvas, point, stroke * 23.0, Color(tint, 0.78 * reveal))
			var bead := (2.34 + 1.3 * sin(PI * rest)) * stroke
			canvas.draw_circle(point, bead, Color(tint, reveal), solid, -1.0 if solid else stroke, true)
	pass


func draw_stamp(canvas: Control, point: Vector2, size: float, seal: float) -> void:
	var kick := sin(seal * PI)
	var scarlet := Color("e54a28") if ThemeColor.is_dark_theme() else Color("b52d12")
	TaiChiGlowDrawing.draw_halo(canvas, point, size * 1.71, Color(scarlet, 0.44 * kick))
	if seal > 0.0 and seal < 1.0:
		for i in 26:
			var axis := Vector2.from_angle(i * 2.4)
			var reach := size * (0.35 + seal * (0.46 + 0.5 * sin(i * 5.76)))
			var ink := Color(scarlet if i % 3 != 0 else TaiChiGlowDrawing.gold(), kick * 0.84)
			canvas.draw_line(point + axis * reach, point + axis * (reach + size * 0.077), ink, 1.26, true)
	var stamp := size * (1.0 + 0.67 * pow(1.0 - seal, 2.0))
	TaiChiGlowDrawing.draw_seal(canvas, point, stamp, seal, selected_value)
	pass


func draw_result(canvas: Control, center: Vector2) -> void:
	var side := minf(canvas.size.x, canvas.size.y)
	# Move the source passages below the wheel if a narrow viewport has room.
	var portrait := side < 560.0 and canvas.size.y >= side + 216.0 and side >= 300.0
	var short_side := side if portrait else maxf(side, 560.0)
	var scale := side / short_side
	canvas.draw_set_transform(center * (1.0 - scale), 0.0, Vector2.ONE * scale)
	var alpha := result_progress()
	var heading := smoothstep(0.0, 0.57, alpha)
	var reading := smoothstep(0.13, 0.79, alpha)
	var source := smoothstep(0.41, 1.0, alpha)
	var entry := TaiChiHexagramCatalog.entry_from_value(selected_value)
	var seal := smoothstep(0.55, 1.0, alpha)
	draw_stamp(canvas, center + Vector2(0.151, -0.132) * short_side, short_side * 0.052, seal)
	var title_y := center.y - short_side * 0.035
	TaiChiGlowDrawing.draw_light_centered_text(canvas, "%s  第 %d 卦 · %s" % [entry.symbol, entry.number, entry.full_name],
		Vector2(center.x, title_y), clampi(int(short_side * 0.038), 16, 42), heading * 0.97)
	TaiChiGlowDrawing.draw_light_centered_text(canvas, str(entry.theme), Vector2(center.x, title_y + short_side * 0.06),
		clampi(int(short_side * 0.025), 12, 28), heading * 0.89)
	draw_wrapped_text(canvas, str(entry.interpretation), Vector2(center.x, title_y + short_side * 0.115),
		clampi(int(short_side * 0.018), 10, 19), reading * 0.84, short_side * 0.7)
	if portrait:
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "宜：" + entry.advice, center + Vector2.DOWN * side * 0.195, 11, reading * 0.82)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "忌：" + entry.avoid, center + Vector2.DOWN * side * 0.25, 11, reading * 0.82)
		var origin := center + Vector2.DOWN * (side * 0.5 + 10.0)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "原典 · 上%s%s，下%s%s" % [entry.upper_name, entry.upper_element, entry.lower_name, entry.lower_element], origin, 12, source * 0.83)
		draw_wrapped_text(canvas, "卦辞：" + entry.judgment, origin + Vector2.DOWN * 22.0, 11, source * 0.77, side * 0.92)
		draw_wrapped_text(canvas, "象曰：" + entry.image, origin + Vector2.DOWN * 58.0, 11, source * 0.77, side * 0.92)
		canvas.draw_set_transform(Vector2.ZERO)
		return
	TaiChiGlowDrawing.draw_light_centered_text(canvas, "宜：%s    忌：%s" % [entry.advice, entry.avoid],
		Vector2(center.x, title_y + short_side * 0.172), clampi(int(short_side * 0.017), 9, 18), reading * 0.8)
	TaiChiGlowDrawing.draw_light_centered_text(canvas, "原典 · 上%s%s，下%s%s" % [entry.upper_name, entry.upper_element,
		entry.lower_name, entry.lower_element], Vector2(center.x, title_y + short_side * 0.222),
		clampi(int(short_side * 0.016), 9, 17), source * 0.78)
	draw_wrapped_text(canvas, "卦辞：" + str(entry.judgment), Vector2(center.x, title_y + short_side * 0.265),
		clampi(int(short_side * 0.015), 9, 16), source * 0.73, short_side * 0.55)
	draw_wrapped_text(canvas, "象曰：" + str(entry.image), Vector2(center.x, title_y + short_side * 0.326),
		clampi(int(short_side * 0.015), 9, 16), source * 0.73, short_side * 0.46)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


func draw_wrapped_text(canvas: Control, text: String, pos: Vector2, font_size: int, alpha: float, max_width: float) -> void:
	# The catalog passages use full-width Chinese characters. Balance the rows
	# so a final punctuation mark never occupies a line of its own.
	var cell := Fonts.light().get_string_size("卦", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var columns := maxi(1, floori(max_width / cell))
	var start := 0
	while start < text.length():
		var remaining := text.length() - start
		var rows := ceili(float(remaining) / columns)
		var count := ceili(float(remaining) / rows)
		if count > 1 and start + count < text.length() and "，。；：、！？".contains(text[start + count]):
			count += 1 if count < columns else -1
		TaiChiGlowDrawing.draw_light_centered_text(canvas, text.substr(start, count), pos, font_size, alpha)
		start += count
		pos.y += font_size * 1.4
	pass
