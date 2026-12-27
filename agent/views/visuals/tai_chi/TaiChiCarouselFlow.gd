class_name TaiChiCarouselFlow
extends RefCounted

## Presents every trigram once. The taiji dissolves while the compass rotates,
## then the final item fades away so the hexagram stage can reuse the same frame.

const Brush := preload("res://agent/views/visuals/tai_chi/TaiChiBrush.gd")
const Passage := preload("res://agent/views/visuals/tai_chi/TaiChiPassage.gd")
const INTRO_SECONDS := 4.2
const ITEM_SECONDS := 4.8
const TOTAL_SECONDS := INTRO_SECONDS + ITEM_SECONDS * TaiChiHexagramCatalog.TRIGRAM_COUNT
const PASSAGE := 0.18
## A crossing lasts 2.4 seconds. The outgoing plate stays bound until the
## last trace of its ink has left the screen, including on a skipped frame.
const CROSSING := 0.25
const FOCUS_RADIUS := 0.226
const BACKGROUND_COLORS := [
	Color("e5ac5c"), Color("409b8b"), Color("ed381e"), Color("8663ee"),
	Color("3eb889"), Color("296cf0"), Color("9dbde0"), Color("d89535"),
]
# Cloud, water, fire, mountain, wind, earth, lightning, and marsh shader families.
const BACKGROUND_EFFECTS := [0, 7, 2, 6, 4, 1, 3, 5]
const FEATURES := [
	"刚健 · 自强 · 创造",
	"喜悦 · 交流 · 润泽",
	"光明 · 依附 · 文明",
	"发动 · 奋起 · 警醒",
	"渗透 · 谦逊 · 顺入",
	"险陷 · 流动 · 智慧",
	"静止 · 界限 · 笃实",
	"柔顺 · 承载 · 包容",
]
const XIANG_QUOTES := [
	"天行健，君子以自强不息。",
	"丽泽，兑；君子以朋友讲习。",
	"明两作，离；大人以继明照于四方。",
	"洊雷，震；君子以恐惧修省。",
	"随风，巽；君子以申命行事。",
	"水洊至，习坎；君子以常德行，习教事。",
	"兼山，艮；君子以思不出其位。",
	"地势坤，君子以厚德载物。",
]

var elapsed: float = 0.0
var active: bool = false
var brush := Brush.new()
var passage := Passage.new()


func reset() -> void:
	elapsed = 0.0
	active = false
	pass


func begin() -> void:
	elapsed = 0.0
	active = true
	pass


func advance(delta: float) -> bool:
	if not active or elapsed >= TOTAL_SECONDS:
		return false
	elapsed = minf(TOTAL_SECONDS, elapsed + delta)
	return true


func progress() -> float:
	return clampf(elapsed / TOTAL_SECONDS, 0.0, 1.0)


func finished() -> bool:
	return elapsed >= TOTAL_SECONDS


func intro_progress() -> float:
	return smoothstep(0.0, 1.0, clampf(elapsed / INTRO_SECONDS, 0.0, 1.0))


func taiji_opacity() -> float:
	return 1.0 - smoothstep(0.12, 0.88, intro_progress())


func taiji_rotation() -> float:
	return ease(intro_progress(), -1.2) * TAU * 1.5


func ring_rotation() -> float:
	return elapsed * 0.095


func carousel_time() -> float:
	return maxf(0.0, elapsed - INTRO_SECONDS)


func selected_index() -> int:
	var order_index := mini(int(floor(carousel_time() / ITEM_SECONDS)), TaiChiHexagramCatalog.COMPASS_ORDER.size() - 1)
	return TaiChiHexagramCatalog.COMPASS_ORDER[order_index]


func item_phase() -> float:
	if finished():
		return 1.0
	return fmod(carousel_time(), ITEM_SECONDS) / ITEM_SECONDS


func item_opacity() -> float:
	if elapsed < INTRO_SECONDS:
		return 0.0
	var phase := item_phase()
	return smoothstep(0.093, PASSAGE, phase) * (1.0 - smoothstep(0.803, 0.914, phase))


func scenery_opacity() -> float:
	return smoothstep(INTRO_SECONDS - 0.49, INTRO_SECONDS + 0.63, elapsed) \
		* (1.0 - smoothstep(TOTAL_SECONDS - 1.28, TOTAL_SECONDS, elapsed))


## The clock for the scenery overlaps two slots. Text and compass selection
## still change at the midpoint. Only the first and last plate fade to paper.
func painting_slot() -> int:
	return clampi(floori(carousel_time() / ITEM_SECONDS - CROSSING), 0, TaiChiHexagramCatalog.TRIGRAM_COUNT - 1)


func painting_phase() -> float:
	return carousel_time() / ITEM_SECONDS - painting_slot()


func crossing_progress() -> float:
	if painting_slot() == TaiChiHexagramCatalog.TRIGRAM_COUNT - 1:
		return 0.0
	return clampf((painting_phase() - 1.0 + CROSSING) / (2.0 * CROSSING), 0.0, 1.0)


func lotus_release() -> float:
	return smoothstep(TOTAL_SECONDS - 1.3, TOTAL_SECONDS, elapsed)


func background_color(index: int) -> Color:
	return Color(BACKGROUND_COLORS[index])


func background_effect(index: int) -> int:
	return int(BACKGROUND_EFFECTS[index])


func background_seed(index: int) -> float:
	var item_serial := TaiChiHexagramCatalog.compass_position_from_trigram(index)
	return float(index) * 7.13 + float(item_serial) * 11.47 + 1.0


func draw(canvas: Control, bagua: TaiChiBaguaFlow) -> void:
	if not active:
		return
	var center := canvas.size * 0.5
	var short_side := minf(canvas.size.x, canvas.size.y)
	var orbit_radius := short_side * TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO
	bagua.draw_frame(canvas, center, short_side, ring_rotation())
	passage.draw(canvas, painting_slot(), crossing_progress())
	draw_passage(canvas, center, short_side)
	draw_trigrams(canvas, bagua, center, orbit_radius)
	draw_explanation(canvas, center)
	pass


## A single moving glint carries the viewer between successive segments
## during the two fades. Its path stays inside the trigram band.
static func passage_point(from_slot: int, progress: float) -> Vector2:
	var arc := smoothstep(0.0, 1.0, progress)
	var angle := -PI * 0.5 + TAU * (from_slot + arc) / TaiChiHexagramCatalog.TRIGRAM_COUNT
	return Vector2.from_angle(angle) * (FOCUS_RADIUS + 0.046 * sin(PI * arc))


func draw_passage(canvas: Control, center: Vector2, side: float) -> void:
	var clock := carousel_time() / ITEM_SECONDS
	var next := roundi(clock)
	if next <= 0 or next >= TaiChiHexagramCatalog.TRIGRAM_COUNT or absf(clock - next) >= PASSAGE:
		return
	var progress := (clock - next + PASSAGE) / (2.0 * PASSAGE)
	var alpha := sin(PI * progress)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for sample in 25:
		var u := float(sample) / 24.0
		points.append(center + passage_point(next - 1, maxf(0.0, progress - 0.30 * u)) * side)
		colors.append(TaiChiGlowDrawing.outer_ring_color(alpha * (1.0 - u)))
	canvas.draw_polyline_colors(points, colors, maxf(1.0, side * 0.0025), true)
	TaiChiGlowDrawing.draw_star(canvas, points[0], clampf(side * 0.0044, 1.5, 5.0), alpha)
	pass


func draw_trigrams(canvas: Control, bagua: TaiChiBaguaFlow, center: Vector2, orbit_radius: float) -> void:
	var short_side := minf(canvas.size.x, canvas.size.y)
	var scale := TaiChiHexagramCatalog.orbit_scale(short_side)
	var selected := selected_index()
	var explanation_alpha := item_opacity()
	for index in TaiChiHexagramCatalog.TRIGRAM_COUNT:
		var angle := TaiChiHexagramCatalog.compass_angle_from_trigram(index)
		var position := center + Vector2.from_angle(angle) * orbit_radius
		var focus := explanation_alpha if index == selected else 0.0
		if focus > 0.0:
			var radius := short_side * FOCUS_RADIUS
			var arc_color := background_color(index).lerp(Colors.primary_text, 0.38)
			canvas.draw_arc(center, radius, angle - 0.31 * focus, angle + 0.31 * focus, 32, Color(arc_color, focus * 0.9), 2.6, true)
			TaiChiGlowDrawing.draw_glint(canvas, center + Vector2.from_angle(angle) * radius, 2.0, focus)
		var pulse := 0.5 + 0.5 * sin(elapsed * 2.2)
		var width := TaiChiHexagramCatalog.orbit_trigram_width(short_side) \
			* (1.0 + 0.1 * pulse * focus)
		var alpha := lerpf(TaiChiTrigramDrawing.BASE_ALPHA, TaiChiTrigramDrawing.HIGHLIGHT_ALPHA, focus)
		bagua.draw_trigram(canvas, position, angle + PI * 0.5,
			TaiChiHexagramCatalog.TRIGRAM_VALUES[index], width,
			TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_GAP * scale,
			TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_WIDTH * scale, alpha)
		var label_position := center + Vector2.from_angle(angle) * (
			orbit_radius + TaiChiHexagramCatalog.fitted_label_gap(short_side))
		var label_alpha := lerpf(TaiChiTrigramDrawing.LABEL_BASE_ALPHA, TaiChiTrigramDrawing.LABEL_HIGHLIGHT_ALPHA, focus)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, TaiChiHexagramCatalog.TRIGRAM_NAMES[index], label_position,
			TaiChiHexagramCatalog.orbit_label_font_size(short_side), label_alpha)
	pass


func draw_explanation(canvas: Control, center: Vector2) -> void:
	brush.wet_strokes.clear()
	var short_side := minf(canvas.size.x, canvas.size.y)
	var alpha := item_opacity()
	var index := selected_index()
	var phase := item_phase()
	var lift := (1.0 - smoothstep(0.093, 0.257, phase)) * minf(24.0, short_side * 0.08)
	var side := minf(155.0, short_side * 0.157)
	var origin := center - Vector2(side * 0.5, short_side * 0.043 + lift + side * 0.5)
	var ink := TaiChiGlowDrawing.rice_paper().lerp(background_color(index), 0.13)
	shed_ink(canvas, Brush.ELEMENTS[index], origin, side, smoothstep(0.794, 0.945, phase), ink)
	if alpha <= 0.0:
		return
	brush.draw_glyph(canvas, Brush.ELEMENTS[index], origin, side, smoothstep(0.093, 0.257, phase), Color(ink, alpha))
	TaiChiGlowDrawing.draw_light_centered_text(canvas, TaiChiHexagramCatalog.trigram_statement(index), center + Vector2(0.0, short_side * 0.105), clampi(int(short_side * 0.035), 12, 36), alpha * 0.9)
	TaiChiGlowDrawing.draw_light_centered_text(canvas, FEATURES[index], center + Vector2(0.0, short_side * 0.155), clampi(int(short_side * 0.022), 9, 23), alpha * 0.76)
	draw_quote(canvas, center, short_side, index, alpha * 0.88)
	pass


## Let each outgoing stroke shed its own ink along its cubic spine. The
## flecks spiral out to meet the silks as the next central figure opens.
func shed_ink(canvas: Control, glyph: Array, origin: Vector2, size: float, u: float, tint: Color) -> void:
	if u <= 0.0 or u >= 1.0:
		return
	var center := canvas.size * 0.5
	var samples := maxi(4, ceili(60.0 / glyph.size()))
	var gold := TaiChiGlowDrawing.gold()
	for i in glyph.size():
		var pen: Array = glyph[i]
		var a := Vector2(pen[0], pen[1])
		var b := Vector2(pen[2], pen[3])
		var c := Vector2(pen[4], pen[5])
		var d := Vector2(pen[6], pen[7])
		for j in samples:
			var id := i * 7.23 + j * 3.78
			var point := a.bezier_interpolate(b, c, d, (j + 0.5) / samples)
			var pos := origin + point * size * 0.01 - center
			var age := smoothstep(0.17 + 0.13 * sin(id), 0.83 + 0.16 * cos(id), u)
			var glow := sin(age * PI)
			var orbit := pos.normalized() * size * (1.32 + 0.22 * sin(5.67 * id))
			var tip := pos.lerp(orbit, age * age).rotated((0.86 + 0.45 * cos(id)) * age)
			var light := gold.lerp(tint, 1.0 - age)
			var radius := maxf(1.9, size * (0.036 + 0.013 * sin(8.49 * id)))
			TaiChiGlowDrawing.draw_halo(canvas, center + tip, radius * 2.84, Color(light, glow * 0.36))
			TaiChiGlowDrawing.draw_halo(canvas, center + tip, radius, Color(light, glow * 1.5))
	pass


## A narrow dial has little space between 震 and 艮. Use the open lake below
## it in portrait, or split the passage between the image and its teaching.
func draw_quote(canvas: Control, center: Vector2, side: float, index: int, alpha: float) -> void:
	var quote: String = XIANG_QUOTES[index]
	var lake := lake_quote_y(canvas.size)
	if lake > 0.0:
		var font_size := clampi(int(side * 0.043), 8, 16)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, quote, Vector2(center.x, lake), font_size, alpha)
	elif side < 480.0:
		var font_size := compact_quote_font_size(side)
		var midpoint := center + Vector2.DOWN * side * 0.26
		var offset := Vector2.DOWN * font_size * 0.64
		var split := quote_break(quote)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, quote.left(split), midpoint - offset, font_size, alpha)
		TaiChiGlowDrawing.draw_light_centered_text(canvas, quote.substr(split), midpoint + offset, font_size, alpha)
	else:
		TaiChiGlowDrawing.draw_light_centered_text(canvas, quote, center + Vector2.DOWN * side * 0.265, clampi(int(side * 0.019), 9, 20), alpha)
	pass


## Shared baseline for the text, weather shader and nearby moving objects.
static func lake_quote_y(size: Vector2) -> float:
	if size.x < 480.0 and size.y >= size.x + 72.0:
		return (size.y + size.x) * 0.5 + 16.0
	return 0.0


static func compact_quote_font_size(side: float) -> int:
	return clampi(int(side * 0.033), 6, 11)


static func quote_break(quote: String) -> int:
	var split := quote.find("；")
	return (split if split >= 0 else quote.find("，")) + 1
