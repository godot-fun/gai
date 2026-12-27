class_name TaiChiBaguaFlow
extends RefCounted

## Pulls the eight trigrams out of the completed hierarchy and settles them into
## a circular compass. Each trigram leaves the row from left to right.

const TRANSITION_SECONDS := 5.8
## Two control points per trigram, expressed in short-side units. Give the
## departing row separate lanes so 兑/离 and 坎/艮 do not cross one another.
const FLIGHT_CURVES := [
	Vector4(-0.370, -0.440, -0.160, -0.375),
	Vector4(-0.270, -0.120, -0.485, -0.415),
	Vector4(-0.210, -0.055, -0.395, -0.185),
	Vector4(-0.135, -0.010, -0.265, -0.065),
	Vector4(0.005, -0.285, 0.090, -0.330),
	Vector4(0.115, -0.295, 0.215, -0.190),
	Vector4(0.245, -0.005, 0.230, -0.110),
	Vector4(0.460, 0.090, 0.310, 0.175),
]


## All drawings of a flying seal use the same position, radius and angle.
## Keep eight records so computing their swept paths allocates no nodes.
class Seal:
	var index: int
	var source: Vector2
	var target: Vector2
	var local: float
	var position: Vector2
	var rotation: float
	var radius: float
	var width: float
	var gap: float
	var weight: float
	var label: Vector2
	var font_size: int


var seals: Array[Seal] = []
var elapsed: float = 0.0
var active: bool = false


func _init() -> void:
	for index in TaiChiHexagramCatalog.TRIGRAM_COUNT:
		var seal := Seal.new()
		seal.index = index
		seals.append(seal)
	pass



func reset() -> void:
	elapsed = 0.0
	active = false
	pass


func begin() -> void:
	elapsed = 0.0
	active = true
	pass


func advance(delta: float) -> bool:
	if not active or elapsed >= TRANSITION_SECONDS:
		return false
	elapsed = minf(TRANSITION_SECONDS, elapsed + delta)
	return true


func progress() -> float:
	return smoothstep(0.0, 1.0, clampf(elapsed / TRANSITION_SECONDS, 0.0, 1.0))


func hierarchy_opacity() -> float:
	# Only the supporting hierarchy fades. The trigrams and taiji are redrawn by
	# this flow at their current positions, so their motion remains continuous.
	return 1.0 - smoothstep(0.003, 0.146, progress())


func trigram_progress(index: int) -> float:
	# Small start offsets preserve the original row's left-to-right reading order.
	var start := 0.04 + float(index) * 0.035
	return smoothstep(start, start + 0.48, progress())


func frame_progress() -> float:
	return smoothstep(0.58, 0.92, progress())


func taiji_progress() -> float:
	return smoothstep(0.12, 0.62, progress())


func taiji_center(canvas_size: Vector2, evolution: TaiChiEvolutionFlow) -> Vector2:
	# Begin at the exact final position of the hierarchy phase, then move the same
	# shader-backed taiji into the compass center—no replacement image is created.
	return evolution.symbol_center(canvas_size).lerp(canvas_size * 0.5, ease(taiji_progress(), -1.35))


func taiji_radius(canvas_size: Vector2, evolution: TaiChiEvolutionFlow) -> float:
	var source_radius := evolution.symbol_radius(canvas_size)
	var target_radius := minf(canvas_size.x, canvas_size.y) * 0.155
	return lerpf(source_radius, target_radius, ease(taiji_progress(), -1.35))


func position_seals(view: Vector2, evolution: TaiChiEvolutionFlow) -> void:
	var side := minf(view.x, view.y)
	var orbit := side * TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO
	var scale := TaiChiHexagramCatalog.orbit_scale(side)
	var destination_width := TaiChiHexagramCatalog.orbit_trigram_width(side)
	var label_gap := TaiChiHexagramCatalog.fitted_label_gap(side)
	var font_size := TaiChiHexagramCatalog.orbit_label_font_size(side)
	for seal in seals:
		var local := trigram_progress(seal.index)
		var angle := TaiChiHexagramCatalog.compass_angle_from_trigram(seal.index)
		seal.local = local
		seal.source = evolution.node_position(view, 3, seal.index)
		seal.target = view * 0.5 + Vector2.from_angle(angle) * orbit
		seal.position = flight_position(view, seal.source, seal.target, seal.index, local)
		var turn := angle + PI * 0.5
		if turn > PI:
			turn -= TAU
		seal.rotation = turn * local
		var pulse := sin(PI * local)
		var clearance := 1.0 - 0.25 * pulse
		seal.width = lerpf(evolution.symbol_width(view), destination_width, local) * clearance
		seal.gap = lerpf(evolution.line_gap(view), TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_GAP * scale, local) * clearance
		seal.weight = lerpf(evolution.line_width(view), TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_WIDTH * scale, local) * clearance
		var lift := smoothstep(0.0, 0.12, local)
		seal.radius = lerpf(evolution.socket_radius(view, 3), seal.width * (0.68 + 0.1 * pulse), lift)
		var offset := lerpf(evolution.name_offset(view), label_gap, local)
		seal.label = seal.position + Vector2.UP.rotated(seal.rotation) * offset
		seal.font_size = roundi(lerpf(evolution.name_size(view), font_size, local))
	pass


func draw(canvas: Control, evolution: TaiChiEvolutionFlow) -> void:
	if not active:
		return
	position_seals(canvas.size, evolution)
	for seal in seals:
		draw_comet(canvas, seal)
	for seal in seals:
		draw_moving_trigram(canvas, seal, evolution.elapsed + elapsed)
	draw_frame(canvas, canvas.size * 0.5, minf(canvas.size.x, canvas.size.y))
	pass


## Lay all the wakes down before printing any of the moving glyphs. Each
## stream is sampled backwards along the actual cubic used by the seal.
func draw_comet(canvas: Control, seal: Seal) -> void:
	var index := seal.index
	var local := seal.local
	if local <= 0.0:
		return
	var age := progress() - (0.04 + index * 0.035 + 0.48)
	if age >= 0.162:
		return
	var side := minf(canvas.size.x, canvas.size.y)
	var target := seal.target
	var color: Color = TaiChiCarouselFlow.BACKGROUND_COLORS[index]
	var light := color.lerp(TaiChiGlowDrawing.rice_paper(), 0.68)
	var born := smoothstep(0.004, 0.29, local)
	var strength := born * (1.0 - smoothstep(-0.13, 0.069, age))
	if strength > 0.001:
		var source := seal.source
		var speed := minf(local, 0.49 - maxf(0.0, age) * 5.6)
		var path := PackedVector2Array()
		var tints := PackedColorArray()
		var haze := PackedColorArray()
		var gold := PackedVector2Array()
		var blue := PackedVector2Array()
		var edges := PackedColorArray()
		var previous := flight_position(canvas.size, source, target, index, minf(1.0, local + 0.01))
		for j in 34:
			var u := float(j) / 33.0
			var pos := flight_position(canvas.size, source, target, index, local - speed * u)
			var normal := pos.direction_to(previous).orthogonal()
			var offset := side * (0.012 + 0.005 * sin(11.6 * u + index + elapsed * 4.2)) * sin(PI * u)
			var weight := strength * (1.0 - u * u)
			path.append(pos)
			gold.append(pos + offset * normal)
			blue.append(pos - offset * normal)
			tints.append(Color(light, weight * (1.0 - u)))
			haze.append(Color(color, weight * 0.44))
			edges.append(Color(color.lerp(light, 0.37), weight * 0.79))
			if j % 5 == 3:
				var star := pos + normal * offset * 2.1 * sin(4.259 * j - elapsed * 2.7)
				TaiChiGlowDrawing.draw_halo(canvas, star, 0.014 * side, Color(color, weight))
				TaiChiGlowDrawing.draw_bead(canvas, star, maxf(0.84, side * 0.00181), Color(light, weight))
			previous = pos
		var pen := maxf(0.94, 0.00167 * side)
		canvas.draw_polyline_colors(path, haze, pen * 8.3, true)
		canvas.draw_polyline_colors(path, tints, pen * 1.56, true)
		canvas.draw_polyline_colors(gold, edges, pen * 0.82, true)
		canvas.draw_polyline_colors(blue, edges, pen * 0.82, true)
		TaiChiGlowDrawing.draw_star(canvas, path[7], pen * 1.86, strength)
	var hit := smoothstep(-0.074, 0.0, age) * (1.0 - smoothstep(0.001, 0.162, age))
	if hit > 0.0:
		var expansion := smoothstep(-0.08, 0.162, age)
		var radius := side * (0.044 + 0.079 * expansion)
		TaiChiGlowDrawing.draw_halo(canvas, target, radius * 1.93, Color(color, hit * 0.87))
		canvas.draw_arc(target, radius, -PI, PI, 61, Color(light, hit * 0.61), maxf(0.8, side * 0.00157), true)
		for i in 18:
			var dir := Vector2.from_angle(i * TAU / 18.0 + 0.27 * index)
			var tip := target + dir * radius * (1.04 + 0.21 * sin(22.21 * i))
			canvas.draw_line(tip, tip + dir * side * 0.008 * hit, Color(light, hit * 0.86), 1.25, true)
	pass


## Continue the round seals in flight. A narrow moving glint follows
## the rim until the circular compass takes over from the eight seals.
func draw_medallion(canvas: Control, seal: Seal, time: float) -> void:
	var reveal := 1.0 - smoothstep(0.0, 0.87, frame_progress())
	if reveal <= 0.0:
		return
	var index := seal.index
	var local := seal.local
	var point := seal.position
	var value: int = TaiChiHexagramCatalog.TRIGRAM_VALUES[index]
	var lift := smoothstep(0.0, 0.12, local)
	var intensity := sin(PI * local)
	var r := seal.radius
	if r < 3.2:
		return
	# The same piece of jade lifts off. Its three pins become the moving tips
	# of the rim, and each seal takes on the color of its future landscape.
	var original := TaiChiEvolutionFlow.Lineage.metal((value & 1) == 1)
	var color := original.lerp(TaiChiCarouselFlow.BACKGROUND_COLORS[index], lift)
	var phase := time * 0.95 + value
	var head := local * TAU + index * 0.71
	var halo := r * lerpf(2.55, 2.38, lift)
	TaiChiGlowDrawing.draw_halo(canvas, point, halo, Color(color, reveal * lerpf(0.48, 0.72, lift)))
	TaiChiEvolutionFlow.Lineage.draw_enamel(canvas, point, r, color, phase + local * TAU, reveal)
	if lift < 1.0:
		TaiChiEvolutionFlow.Lineage.draw_rim(canvas, point, r, 3, color, phase, local * TAU, 1.0 - lift)
	if lift <= 0.0:
		return
	reveal *= lift
	var ink := color.lerp(TaiChiGlowDrawing.rice_paper(), 0.38)
	var edge := maxf(0.91, minf(canvas.size.x, canvas.size.y) * 0.00164)
	for half in 2:
		var angle := head + PI * half
		canvas.draw_arc(point, r, angle - 2.87, angle, 32, Color(ink, reveal * 0.84), edge, true)
		TaiChiGlowDrawing.draw_star(canvas, point + Vector2.from_angle(angle) * r, edge * 1.23, reveal * (0.33 + 0.58 * intensity))
	pass


func draw_moving_trigram(canvas: Control, seal: Seal, time: float) -> void:
	var index := seal.index
	var local := seal.local
	draw_medallion(canvas, seal, time)
	var alpha := lerpf(TaiChiTrigramDrawing.SOURCE_ALPHA, TaiChiTrigramDrawing.BASE_ALPHA, local)
	alpha += (0.11 + 0.13 * local) * smoothstep(0.02, 0.19, progress()) * (1.0 - smoothstep(0.71, 1.0, progress()))
	draw_trigram(canvas, seal.position, seal.rotation, TaiChiHexagramCatalog.TRIGRAM_VALUES[index], seal.width, seal.gap, seal.weight, alpha)
	var title: String = TaiChiHexagramCatalog.TRIGRAM_NAMES[index]
	var strength := 1.0 - 0.6 * sin(PI * local)
	var fading := smoothstep(0.10, 0.83, frame_progress())
	if fading < 1.0:
		TaiChiEvolutionFlow.draw_name(canvas, title, seal.label, seal.font_size, strength * (1.0 - fading))
	if fading > 0.0:
		TaiChiGlowDrawing.draw_light_centered_text(canvas, title, seal.label, seal.font_size, fading * TaiChiTrigramDrawing.LABEL_BASE_ALPHA)
	pass


static func flight_position(canvas_size: Vector2, source: Vector2, target: Vector2, index: int, local: float) -> Vector2:
	var side := minf(canvas_size.x, canvas_size.y)
	var curve: Vector4 = FLIGHT_CURVES[index]
	var depart := Vector2(canvas_size.x * 0.5, source.y) + Vector2(curve.x, curve.y + TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO) * side
	var approach := canvas_size * 0.5 + Vector2(curve.z, curve.w) * side
	# On a tall canvas the later seals have further to fall. Lead their
	# control points down so they stay clear of the earlier flight paths.
	var extra := (canvas_size.y - side) * (0.5 - TaiChiEvolutionFlow.ROW_TOP_RATIO)
	var lead := extra * (index - 3.5) * 0.21
	depart.y += lead
	approach.y += lead
	return source.bezier_interpolate(depart, approach, target, local)


func draw_trigram(canvas: Control, center: Vector2, rotation: float, value: int, width: float, line_gap: float, line_width: float, alpha: float) -> void:
	TaiChiTrigramDrawing.draw_symbol(canvas, center, value, 3, width, line_gap, line_width,
		alpha, rotation)
	pass


## Keep the compass, its moving graduations and the fixed bearings continuous
## from the last construction stroke through the first hexagram split.
func draw_frame(canvas: Control, center: Vector2, short_side: float, rotation: float = 0.0, detail: float = 1.0, panorama: float = 0.0) -> void:
	var reveal := frame_progress()
	if reveal <= 0.0:
		return
	var start := -PI * 0.5
	var end := start + TAU * reveal
	var inner := TaiChiHexagramCatalog.hexagram_inner_ring_radius(short_side)
	var outer := TaiChiHexagramCatalog.hexagram_outer_ring_radius(short_side)
	var core := short_side * 0.214
	var ring_alpha := reveal * (1.0 - 0.5 * panorama)
	canvas.draw_arc(center, inner, start, end, 192, TaiChiGlowDrawing.inner_ring_color(ring_alpha * 0.26), 1.2, true)
	canvas.draw_arc(center, outer, start, end, 192, TaiChiGlowDrawing.outer_ring_color(ring_alpha * 0.54), 1.0, true)
	canvas.draw_arc(center, core, start, end, 144, TaiChiGlowDrawing.inner_ring_color(reveal * 0.25 * (1.0 - panorama)), 1.0, true)
	if detail <= 0.0:
		return
	draw_lunar_marks(canvas, center, outer + short_side * 0.015, reveal, detail, rotation)
	TaiChiGlowDrawing.draw_glint(canvas, center + Vector2.from_angle(end) * outer, 2.0, sin(PI * reveal))
	for tick in TaiChiHexagramCatalog.HEXAGRAM_COUNT:
		var phase := float(tick) / TaiChiHexagramCatalog.HEXAGRAM_COUNT
		var alpha := smoothstep(phase, phase + 1.0 / TaiChiHexagramCatalog.HEXAGRAM_COUNT, reveal) * detail
		if alpha <= 0.0:
			break
		var angle := start + TAU * phase
		var direction := Vector2.from_angle(angle + rotation)
		var major := tick % 8 == 0
		var length := (outer - inner) * (0.68 if major else 0.24)
		canvas.draw_line(center + direction * (outer - length), center + direction * outer,
			TaiChiGlowDrawing.outer_ring_color(alpha * (0.85 if major else 0.38)), 1.2, true)
		if not major:
			continue
		var axis := Vector2.from_angle(angle + PI / 8.0)
		var diamond := center + axis * short_side * 0.34
		var radial := axis * short_side * 0.011
		var tangent := radial.orthogonal() * 0.46
		var color := TaiChiGlowDrawing.outer_ring_color(alpha * 0.68)
		canvas.draw_colored_polygon(PackedVector2Array([diamond - radial, diamond + tangent, diamond + radial, diamond - tangent]), color)
		canvas.draw_line(center + axis * core, diamond - radial * 2.0, Color(color, alpha * 0.14), 1.0, true)
		canvas.draw_line(diamond + radial * 2.0, center + axis * inner, Color(color, alpha * 0.14), 1.0, true)
		canvas.draw_arc(center, core + short_side * 0.012, angle - 0.31, angle + 0.31, 32, Color(color, alpha * 0.38), 1.2, true)
	pass


## Four groups of seven pearl markers counter-rotate around the sixty-four ticks.
func draw_lunar_marks(canvas: Control, center: Vector2, radius: float, reveal: float, detail: float, rotation: float) -> void:
	if radius < 172.0:
		return
	var step := TAU / 28.0
	for index in 28:
		var t := float(index) / 28.0
		var alpha := detail * smoothstep(t, t + 1.0 / 28.0, reveal)
		if alpha <= 0.0:
			break
		var angle := -PI * 0.5 + index * step - rotation * 0.43
		var pos := center + Vector2.from_angle(angle) * radius
		var major := index % 7 == 0
		var color := TaiChiGlowDrawing.outer_ring_color(alpha * (0.88 if major else 0.51))
		TaiChiGlowDrawing.draw_bead(canvas, pos, 2.3 if major else 1.25, color)
		if major:
			canvas.draw_circle(pos, 4.7, Color(color, alpha * 0.45), false, 1.0, true)
		canvas.draw_arc(center, radius, angle + 0.023, angle + step - 0.023, 10, Color(color, alpha * 0.17), 1.0, true)
	pass
