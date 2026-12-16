extends RefCounted

## Each result follows its own route back to a socket when the reply begins.
## In tiny windows the status symbol takes precedence over the tool glyph.
static func draw_docked(deck: CyberCommandDeck, pod: CyberCommandDeck.ToolPod, folded: float, tint: Color) -> void:
	var layout := deck.layout
	var path := layout.paths[pod.slot]
	var distance := 1.0 - smoothstep(0.27, 1.0, folded)
	var point := CyberCommandDeck.polyline_point(path, distance, layout.travel[pod.slot])
	var r := clampf(0.10 * layout.radius, 5.5, 44.0)
	var bound := Vector2.ONE * (r + 1.0)
	point = point.clamp(bound, deck.size - bound)
	var alpha := tint.a * smoothstep(0.10, 0.34, folded)
	if alpha <= 0.0:
		return
	if deck.phase == CyberCommandDeck.DeckPhase.ENDING:
		var t := smoothstep(0.055, 0.55, deck.scan_wave)
		if t > 0.0:
			draw_final_trail(deck, point, t, r, Color(tint, alpha))
			alpha *= 1.0 - smoothstep(0.0, 0.33, t)
			if alpha <= 0.0:
				return
	var color := Color(tint, alpha)
	var base := Color(CyberCommandDeck.palette_fill, alpha)
	var flare := sin(distance * PI) * 0.64 + 0.22
	deck.draw_glow(point, r * 2.12, Color(tint, alpha * flare))
	var edges := VisualEffect.polygon_points(point, r, 6, 0.0)
	deck.draw_colored_polygon(edges, base.lerp(color, 0.09))
	edges.append(edges[0])
	deck.draw_polyline(edges, Color(tint, alpha * 0.86), 1.28, true)
	if r < 12.0:
		deck.draw_indicator(point, pod, r * 0.44, color)
		return
	deck.draw_icon(pod, point, roundi(r * 1.04), color)
	var side := -1.0 if point.x < layout.center.x else 1.0
	var seal := point + Vector2(0.71 * side, 0.61) * r
	deck.draw_circle(seal, r * 0.39, base, true, -1.0, true)
	deck.draw_circle(seal, r * 0.34, color, true, -1.0, true)
	deck.draw_indicator(seal, pod, r * 0.18, base)
	pass


## Collapse the badges into curved streaks before the center releases its wave.
static func draw_final_trail(deck: CyberCommandDeck, start: Vector2, time: float, r: float, ink: Color) -> void:
	var center := deck.layout.center
	var offset := start - center
	var trail := PackedVector2Array()
	var shades := PackedColorArray()
	var opacity := smoothstep(0.0, 0.16, time) * sqrt(ink.a)
	var tint := ink.lerp(CyberCommandDeck.display_color(deck.outcome), time)
	for i in 13:
		var k := float(i) / 12.0
		var p := time * (1.0 - k * 0.63)
		trail.append(center + offset.rotated(0.93 * p) * (1.0 - 0.89 * p))
		shades.append(Color(tint, opacity * (1.0 - k)))
	deck.draw_polyline_colors(trail, shades, 1.95 * deck.layout.line_scale, true)
	deck.draw_glow(trail[0], r * 1.91, Color(tint, opacity))
	deck.draw_circle(trail[0], r * 0.21, Color(Colors.primary_text, opacity), true, -1.0, true)
	pass
