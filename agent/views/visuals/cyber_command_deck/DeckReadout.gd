extends RefCounted

const PICKUP_START := 0.064
const PICKUP_END := 0.42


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


## In tiny windows the status symbol takes precedence over the tool glyph.
static func draw_docked(deck: CyberCommandDeck, pod: CyberCommandDeck.ToolPod, folded: float, tint: Color, icon: Vector2, icon_size: int) -> void:
	var layout := deck.layout
	var distance := dock_distance(folded)
	var pickup := smoothstep(PICKUP_START, PICKUP_END, folded)
	var radius := clampf(0.10 * layout.radius, 5.5, 44.0)
	var r := lerpf(icon_size * 0.89, radius, pickup) if icon_size > 0 else radius
	var point := badge_center(deck, pod.slot, icon, folded, r)
	var alpha := tint.a if icon_size > 0 else tint.a * smoothstep(0.14, 0.33, folded)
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
	var flare := 0.23 + sin(distance * PI) * 0.53 + sin(pickup * PI) * 0.71
	var lift := smoothstep(PICKUP_START, 0.19, folded) if icon_size > 0 else 1.0
	var shell := Color(base, lift * alpha)
	var light := Color(color, lift * alpha)
	deck.draw_glow(point, r * 2.38, Color(tint, light.a * flare))
	var edges := VisualEffect.polygon_points(point, r, 6, (1.0 - pickup) * 0.35)
	var face := shell.lerp(light, 0.072)
	var rim := shell.lerp(light, 0.23)
	deck.draw_polygon(edges, PackedColorArray([face, shell, face, face, rim, rim]))
	edges.append(edges[0])
	deck.draw_polyline(edges, Color(tint, light.a * 0.86), clampf(0.06 * r, 1.08, 2.1), true)
	if radius < 12.0:
		var swap := smoothstep(0.0, 0.68, pickup) if icon_size > 0 else 1.0
		if swap < 1.0:
			deck.draw_icon(pod, point, icon_size, Color(tint, alpha * (1.0 - swap)), r * 1.12)
		if swap > 0.0:
			deck.draw_indicator(point, pod, r * 0.44, Color(tint, alpha * swap))
		return
	var edge := roundi(radius * 1.04)
	if pickup < 1.0 and icon_size > 0:
		deck.draw_icon(pod, point, icon_size, color, lerpf(icon_size, edge, pickup))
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
