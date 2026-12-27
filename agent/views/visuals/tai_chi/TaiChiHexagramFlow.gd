class_name TaiChiHexagramFlow
extends RefCounted

## Combines two trigram rings over eight rounds. The outer ring remains fixed;
## the inner ring rotates one position after each round. Eight sector frames show
## the current pairings, then the eight resulting hexagrams fly to their slots.

const StarTrails := preload("res://agent/views/visuals/tai_chi/TaiChiStarTrails.gd")
const SETTLE_SECONDS := 1.0
const SPLIT_SECONDS := 1.0
const ROUND_SECONDS := 1.0
const ROUND_COUNT := TaiChiHexagramCatalog.TRIGRAM_COUNT
const FINAL_SECONDS := 0.8
const TRANSITION_SECONDS := SETTLE_SECONDS + SPLIT_SECONDS + ROUND_SECONDS * ROUND_COUNT + FINAL_SECONDS
const ROUND_START_SECONDS := SETTLE_SECONDS + SPLIT_SECONDS
const FINAL_START_SECONDS := ROUND_START_SECONDS + ROUND_SECONDS * ROUND_COUNT
const PAIR_END := 0.24
const FLIGHT_START := 0.18
const FLIGHT_END := 0.68
const ROTATION_START := 0.72
const INNER_FRAME_RADIUS_RATIO := TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO * 0.63
const SECTOR_OUTER_RADIUS_RATIO := 0.295
const OUTER_LINE_GAP := 11.0
const OUTER_LINE_WIDTH := 4.0
const INNER_LINE_GAP := 9.0
const INNER_LINE_WIDTH := 3.5

var elapsed: float = 0.0
var active: bool = false
var source_rotation: float = 0.0


func reset() -> void:
	elapsed = 0.0
	active = false
	source_rotation = 0.0
	pass


func begin(rotation: float = 0.0) -> void:
	elapsed = 0.0
	active = true
	source_rotation = rotation
	pass


func advance(delta: float) -> bool:
	if not active or elapsed >= TRANSITION_SECONDS:
		return false
	elapsed = minf(TRANSITION_SECONDS, elapsed + delta)
	return true


func progress() -> float:
	return clampf(elapsed / TRANSITION_SECONDS, 0.0, 1.0)


func split_progress() -> float:
	return smoothstep(0.0, 1.0, clampf((elapsed - SETTLE_SECONDS) / SPLIT_SECONDS, 0.0, 1.0))


func panorama_progress() -> float:
	return smoothstep(0.0, 1.0, clampf((elapsed - FINAL_START_SECONDS) / FINAL_SECONDS, 0.0, 1.0))


func ring_rotation() -> float:
	# The eight identical sectors need only settle to the nearest bearing.
	var step := TAU / ROUND_COUNT
	var settle := smoothstep(0.0, SETTLE_SECONDS, elapsed)
	return lerpf(source_rotation, snappedf(source_rotation, step), settle)


func active_round() -> int:
	return clampi(int(floor(maxf(0.0, elapsed - ROUND_START_SECONDS) / ROUND_SECONDS)), 0, ROUND_COUNT - 1)


func round_phase() -> float:
	if elapsed < ROUND_START_SECONDS:
		return 0.0
	if elapsed >= FINAL_START_SECONDS:
		return 1.0
	return fmod(elapsed - ROUND_START_SECONDS, ROUND_SECONDS) / ROUND_SECONDS


func completed_rounds() -> int:
	return clampi(int(floor(maxf(0.0, elapsed - ROUND_START_SECONDS) / ROUND_SECONDS)), 0, ROUND_COUNT)


func inner_rotation_steps() -> float:
	var completed := float(completed_rounds())
	if completed >= float(ROUND_COUNT) or elapsed < ROUND_START_SECONDS:
		return completed
	var turn := smoothstep(ROTATION_START, 1.0, round_phase())
	return completed + turn


func lower_index_for_slot(slot: int, round_index: int) -> int:
	return TaiChiHexagramCatalog.COMPASS_ORDER[posmod(slot - round_index, ROUND_COUNT)]


func hexagram_value(upper_index: int, lower_index: int) -> int:
	var upper: int = TaiChiHexagramCatalog.TRIGRAM_VALUES[upper_index]
	var lower: int = TaiChiHexagramCatalog.TRIGRAM_VALUES[lower_index]
	# TaiChiTrigramDrawing renders bit zero as the top line.
	return upper | (lower << 3)


func fuxi_circle_position(value: int) -> int:
	return TaiChiHexagramCatalog.fuxi_position_from_value(value)


func hexagram_progress(index: int) -> float:
	var round_index := index % ROUND_COUNT
	if round_index < completed_rounds():
		return 1.0
	if round_index > active_round() or elapsed < ROUND_START_SECONDS:
		return 0.0
	return smoothstep(FLIGHT_START, FLIGHT_END, round_phase())


func draw(canvas: Control, bagua: TaiChiBaguaFlow) -> void:
	if not active:
		return
	var center := canvas.size * 0.5
	var short_side := minf(canvas.size.x, canvas.size.y)
	bagua.draw_frame(canvas, center, short_side, ring_rotation(), 1.0 - split_progress(), panorama_progress())
	draw_stellar_arrivals(canvas, center, short_side)
	draw_sector_frames(canvas, center, short_side)
	draw_trigram_layers(canvas, bagua, center, short_side)
	draw_hexagrams(canvas, center, short_side)
	draw_caption(canvas, center)
	pass


func draw_sector_frames(canvas: Control, center: Vector2, short_side: float) -> void:
	if elapsed < ROUND_START_SECONDS or elapsed >= FINAL_START_SECONDS:
		return
	var phase := round_phase()
	var appear := smoothstep(0.0, PAIR_END, phase)
	var disappear := 1.0 - smoothstep(FLIGHT_END, ROTATION_START, phase)
	var alpha := appear * disappear * 0.2
	var inner_radius := short_side * INNER_FRAME_RADIUS_RATIO
	# Keep the sector rim inside the trigram-label radius. At 0.305 it grazes
	# the labels during the split, especially at the cardinal directions.
	var outer_radius := short_side * SECTOR_OUTER_RADIUS_RATIO
	var half_angle := TAU / 19.0
	for slot in ROUND_COUNT:
		var angle := slot_angle(slot)
		var left_angle := angle - half_angle
		var right_angle := angle + half_angle
		var frame_color := TaiChiGlowDrawing.inner_ring_color(alpha)
		canvas.draw_line(center + Vector2.from_angle(left_angle) * inner_radius,
			center + Vector2.from_angle(left_angle) * outer_radius, frame_color, 1.2, true)
		canvas.draw_line(center + Vector2.from_angle(right_angle) * inner_radius,
			center + Vector2.from_angle(right_angle) * outer_radius, frame_color, 1.2, true)
		canvas.draw_arc(center, inner_radius, left_angle, right_angle, 12,
			TaiChiGlowDrawing.inner_ring_color(alpha * 0.7), 1.0, true)
		canvas.draw_arc(center, outer_radius, left_angle, right_angle, 12,
			frame_color, 1.2, true)
	pass


func draw_trigram_layers(canvas: Control, bagua: TaiChiBaguaFlow, center: Vector2, short_side: float) -> void:
	var split := split_progress()
	var final_fade := 1.0 - panorama_progress()
	var source_radius := short_side * TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO
	var outer_radius := lerpf(source_radius, short_side * 0.275, split)
	var inner_radius := lerpf(source_radius, short_side * 0.225, split)
	var source_width := TaiChiHexagramCatalog.orbit_trigram_width(short_side)
	var outer_width := lerpf(source_width, minf(70.0, short_side * 0.078), split)
	var inner_width := lerpf(source_width, minf(56.0, short_side * 0.062), split)
	var scale := TaiChiHexagramCatalog.orbit_scale(short_side)
	var outer_line_gap := lerpf(TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_GAP, OUTER_LINE_GAP, split) * scale
	var inner_line_gap := lerpf(TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_GAP, INNER_LINE_GAP, split) * scale
	var outer_line_width := lerpf(TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_WIDTH, OUTER_LINE_WIDTH, split) * scale
	var inner_line_width := lerpf(TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_WIDTH, INNER_LINE_WIDTH, split) * scale
	for slot in ROUND_COUNT:
		var angle := slot_angle(slot)
		var upper_index: int = TaiChiHexagramCatalog.COMPASS_ORDER[slot]
		var outer_position := center + Vector2.from_angle(angle) * outer_radius
		bagua.draw_trigram(canvas, outer_position, angle + PI * 0.5,
			TaiChiHexagramCatalog.TRIGRAM_VALUES[upper_index], outer_width,
			outer_line_gap, outer_line_width, final_fade * TaiChiTrigramDrawing.BASE_ALPHA)
		var source_label_gap := TaiChiHexagramCatalog.fitted_label_gap(short_side)
		var target_label_gap := minf(58.0, short_side * 0.065)
		var label_gap := lerpf(source_label_gap, target_label_gap, split)
		var label_position := center + Vector2.from_angle(angle) * (outer_radius + label_gap)
		var source_font_size := TaiChiHexagramCatalog.orbit_label_font_size(short_side)
		var target_font_size := clampi(int(short_side * 0.026), 17, 27)
		var font_size := int(round(lerpf(float(source_font_size), float(target_font_size), split)))
		TaiChiGlowDrawing.draw_light_centered_text(canvas, TaiChiHexagramCatalog.TRIGRAM_NAMES[upper_index], label_position,
			font_size, final_fade * lerpf(TaiChiTrigramDrawing.LABEL_BASE_ALPHA, 0.54, split))
	if split <= 0.0:
		return
	var steps := inner_rotation_steps()
	for source_slot in ROUND_COUNT:
		var angle := slot_angle_float(float(source_slot) + steps)
		var lower_index: int = TaiChiHexagramCatalog.COMPASS_ORDER[source_slot]
		var inner_position := center + Vector2.from_angle(angle) * inner_radius
		bagua.draw_trigram(canvas, inner_position, angle + PI * 0.5,
			TaiChiHexagramCatalog.TRIGRAM_VALUES[lower_index], inner_width,
			inner_line_gap, inner_line_width,
			split * final_fade * TaiChiTrigramDrawing.BASE_ALPHA)
	pass


func destination_slot(slot: int, round_index: int) -> int:
	var upper: int = TaiChiHexagramCatalog.COMPASS_ORDER[slot]
	return fuxi_circle_position(hexagram_value(upper, lower_index_for_slot(slot, round_index)))


## Each round has two converging paths. An incoming star from outside the
## wheel and an outgoing six-line figure meet on the same Fuxi division.
func draw_stellar_arrivals(canvas: Control, center: Vector2, side: float) -> void:
	if elapsed < ROUND_START_SECONDS or elapsed >= FINAL_START_SECONDS:
		return
	var round_index := active_round()
	var phase := round_phase() / FLIGHT_END
	var flash := smoothstep(0.79, 0.997, phase) * (1.0 - smoothstep(1.0, 1.44, phase))
	for slot in ROUND_COUNT:
		var division := destination_slot(slot, round_index)
		var axis := Vector2.from_angle(-PI * 0.5 + TAU * division / TaiChiHexagramCatalog.HEXAGRAM_COUNT)
		var rim := axis * TaiChiHexagramCatalog.hexagram_ring_radius(1.0)
		var opacity := smoothstep(0.0, 0.27, phase) * (1.0 - smoothstep(0.91, 1.21, phase))
		var pos := StarTrails.incoming(canvas, rim, division, phase, side, opacity, false)
		var hue := Color(TaiChiCarouselFlow.BACKGROUND_COLORS[TaiChiHexagramCatalog.COMPASS_ORDER[slot]])
		hue = hue.lerp(TaiChiGlowDrawing.gold(), 0.48)
		TaiChiGlowDrawing.draw_halo(canvas, pos, side * 0.046, Color(hue, opacity * 0.87))
		TaiChiGlowDrawing.draw_star(canvas, pos, maxf(1.3, side * 0.0036), opacity)
		if flash > 0.0:
			var origin := center + rim * side
			TaiChiGlowDrawing.draw_halo(canvas, origin, side * 0.079, Color(hue, flash * 0.74))
			var radius := TaiChiHexagramCatalog.hexagram_outer_ring_radius(side) + side * 0.006
			var reach := 0.016 + 0.073 * smoothstep(0.76, 1.44, phase)
			canvas.draw_arc(center, radius, axis.angle() - reach, axis.angle() + reach, 24, Color(hue, flash), 1.92, true)
			TaiChiGlowDrawing.draw_star(canvas, center + axis * radius, maxf(1.3, side * 0.0047), flash)
	pass


func draw_hexagrams(canvas: Control, center: Vector2, short_side: float) -> void:
	for slot in ROUND_COUNT:
		for round_index in ROUND_COUNT:
			var index := slot * ROUND_COUNT + round_index
			var reveal := hexagram_progress(index)
			if reveal <= 0.0:
				continue
			draw_hexagram(canvas, center, short_side, slot, round_index, reveal)
	pass


func draw_hexagram(canvas: Control, center: Vector2, short_side: float, slot: int, round_index: int, reveal: float) -> void:
	var target_radius := TaiChiHexagramCatalog.hexagram_ring_radius(short_side)
	var width := TaiChiHexagramCatalog.wheel_symbol_width(short_side)
	var line_gap := TaiChiHexagramCatalog.wheel_line_gap(short_side)
	var source_angle := slot_angle(slot)
	var target_index := destination_slot(slot, round_index)
	var value := TaiChiHexagramCatalog.value_from_fuxi_position(target_index)
	var target_angle := -PI * 0.5 + TAU * float(target_index) / float(TaiChiHexagramCatalog.HEXAGRAM_COUNT)
	var flight := ease(reveal, -1.5)
	var angle := lerp_angle(source_angle, target_angle, flight)
	var radius := lerpf(short_side * 0.25, target_radius, flight)
	var position := center + Vector2.from_angle(angle) * radius
	if reveal < 1.0:
		var trail := PackedVector2Array()
		var tint := Color(TaiChiCarouselFlow.BACKGROUND_COLORS[TaiChiHexagramCatalog.COMPASS_ORDER[slot]])
		tint = tint.lerp(TaiChiGlowDrawing.rice_paper(), 0.53)
		var strength := sin(PI * reveal)
		for sample in 16:
			var u := float(sample) / 15.0
			var past := ease(maxf(0.0, reveal - u * 0.19), -1.5)
			var bearing := lerp_angle(source_angle, target_angle, past)
			var distance := lerpf(short_side * 0.25, target_radius, past)
			trail.append(center + Vector2.from_angle(bearing) * distance)
		StarTrails.trail(canvas, trail, tint, maxf(1.35, short_side * 0.0021), strength * 0.84, true)
		TaiChiGlowDrawing.draw_star(canvas, position, maxf(1.25, width * 0.09), strength * 0.85)
	TaiChiTrigramDrawing.draw_symbol(canvas, position, value, TaiChiHexagramCatalog.HEXAGRAM_LINE_COUNT,
		width * lerpf(0.72, 1.0, reveal), line_gap, minf(2.0, line_gap * 0.6), reveal * TaiChiTrigramDrawing.BASE_ALPHA,
		angle + PI * 0.5)
	pass


func slot_angle(slot: int) -> float:
	return slot_angle_float(float(slot))


func slot_angle_float(slot: float) -> float:
	return -PI * 0.5 + TAU * slot / float(ROUND_COUNT)


func draw_caption(canvas: Control, center: Vector2) -> void:
	var short_side := minf(canvas.size.x, canvas.size.y)
	var split := split_progress()
	var panorama := panorama_progress()
	var explanation_alpha := split * (1.0 - smoothstep(0.0, 0.5, panorama))
	if explanation_alpha > 0.0:
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "八卦相荡", center - Vector2(0.0, short_side * 0.025),
			clampi(int(short_side * 0.06), 14, 64), explanation_alpha * 0.82)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "八上卦 × 八下卦", center + Vector2(0.0, short_side * 0.055),
			clampi(int(short_side * 0.022), 9, 23), explanation_alpha * 0.55)
	panorama = smoothstep(0.5, 1.0, panorama)
	draw_panorama_caption(canvas, center, short_side, panorama)
	pass


static func draw_panorama_caption(canvas: Control, center: Vector2, short_side: float, panorama: float) -> void:
	if panorama > 0.0:
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "六十四卦", center - Vector2(0.0, short_side * 0.025),
			clampi(int(short_side * 0.064), 14, 70), panorama * 0.88)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "变动不居，周流六虚", center + Vector2(0.0, short_side * 0.058),
			clampi(int(short_side * 0.023), 9, 25), panorama * 0.58)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, "（变化之象，周流不息）", center + Vector2(0.0, short_side * 0.092),
			clampi(int(short_side * 0.016), 8, 17), panorama * 0.4)
	pass
