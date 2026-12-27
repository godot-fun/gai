class_name CyberAmbientOverlay
extends VisualEffect

## Matrix field of monospace glyphs ruffled by invisible circular waves — a Godot port of the
## `#cyber-ambient-overlay-canvas` 2D canvas on ChatGPT's /cyber header (distilled source:
## statico/cool-web-fx, Unlicense).
##
## This field is the backdrop layer of [VerticalLineGlyphDither] and has no toolbar entry of its
## own: the dither bars are painted in front of it, so the two read as one effect. It lives in the
## `vertical_dither/` folder because it never runs without it.
##
## Geometry (maintainers)
## - Glyphs live on a fixed [constant CELL_SIZE] lattice and only ever occupy one cell.
## - Position is `column * CELL_SIZE + CELL_SIZE * 0.5` horizontally and the cell **top**
##   vertically — the source draws with a top text baseline, not a centred one.
## - Glyph count is `clamp(columns * rows / 72, 56, 180)`, re-seeded whenever the surface resizes.
##
## Waves (maintainers)
## - Three ripples — small / medium / large — start in the top 82% of the surface, one per
##   horizontal third, and are respawned at least `min(W, H) * 0.28` away from the previous one.
## - Speed is authored in px per 24 Hz step (the source's `requestAnimationFrame` gate), so the
##   field advances [constant STEP_SECONDS] at a time no matter how fast the app renders.
## - Strength is `base * (1 - radius / target)²`, so a ripple fades as it grows.
## - Each ripple carries three gaussian rings: the crest plus two trailing rings 3.2 and 6.2 cells
##   behind it. They both shove glyphs outward and light them up.
##
## Trail (maintainers)
## - The source canvas paints a translucent surface rect every frame instead of clearing, which
##   leaves a fade trail. An overlay must never wash the chat below it, so every glyph keeps its own
##   short paint history. Near glyphs retain 82% per step and distant glyphs retain 56%.
## - Depth changes colour, character cycling and trail persistence without moving the lattice.
##   The parent supplies a shader that dims the field behind the spinning mark.
##
## Integration
## - A tool call bursts an extra ripple at its own spot (green after success, red after failure),
##   streamed answer text brightens the field, and the end of a run sends out one last wave.

const GLYPH_SET: String = ".:-=+*#%@<>/\\[]{}01"
## Lattice pitch and glyph size in surface pixels.
const CELL_SIZE := 13.0
## Source frame gate — 24 fps of simulation, independent of the app frame rate.
const STEP_SECONDS := 1.0 / 24.0
## Canvas opacity in the source (`#cyber-ambient-overlay-canvas { opacity: .72 }`).
const CANVAS_OPACITY := 0.72

const MIN_GLYPHS := 56
const MAX_GLYPHS := 180
const CELLS_PER_GLYPH := 72
const WALK_CHANCE := 0.1
const TELEPORT_CHANCE := 0.012
const DRIFT_STEP := 0.08

## Horizontal thirds; index 0 is the small wave, 2 the large one.
const WAVE_COUNT := 3
const WAVE_SPAWN_TOP := 0.82
const WAVE_MIN_DISTANCE := 0.28
const WAVE_SPAWN_TRIES := 10
const WAVE_SPEED: Array[float] = [0.34, 0.28, 0.22]
const WAVE_SPEED_SPREAD: Array[float] = [0.12, 0.10, 0.10]
const WAVE_BAND: Array[float] = [16.0, 22.0, 30.0]
const WAVE_BAND_SPREAD: Array[float] = [6.0, 8.0, 10.0]
const WAVE_STRENGTH: Array[float] = [0.6, 0.82, 1.0]
const WAVE_TARGET: Array[float] = [0.4, 0.62, 0.85]
const WAVE_TARGET_SPREAD: Array[float] = [0.18, 0.18, 0.2]

## One-shot ripples emitted by agent events.
const MAX_BURSTS := 3
const BURST_SPEED := 0.55
const BURST_BAND := 30.0
const BURST_BAND_SPREAD := 12.0
const BURST_TARGET := 0.55
const BURST_TARGET_SPREAD := 0.2

## Glyph rings: cells behind the crest, intensity weight, displacement weight, band scale.
const GLYPH_RING_CELLS: Array[float] = [0.0, 3.2, 6.2]
const GLYPH_RING_INTENSITY: Array[float] = [1.0, 0.82, 0.62]
const GLYPH_RING_DISPLACEMENT: Array[float] = [1.1, 0.78, 0.48]
const GLYPH_RING_BAND: Array[float] = [1.0, 1.25, 1.4]
## Displacement is a fraction of a cell, so the field never opens gaps between characters.
const GLYPH_DISPLACEMENT_CELLS := 0.7
## The brightness modulation travelling along the rings.
const RING_MODULATION_DISTANCE := 0.065
const RING_MODULATION_RADIUS := 0.09
const RING_MODULATION_GAIN := 0.1
## Band widths past a ripple's crest (and its outermost ring) where nothing is drawn any more.
const RING_REACH_BANDS := 5.0

## Glow squares use their own, wider rings so they read as a haze around the crest.
const GLOW_RING_CELLS: Array[float] = [0.0, 3.4, 6.8]
const GLOW_RING_INTENSITY: Array[float] = [1.0, 0.62, 0.38]
const GLOW_RING_BAND: Array[float] = [1.05, 1.2, 1.35]
## How many band-widths past its outermost ring a ripple's glow is still worth painting.
const GLOW_REACH_BANDS := 4.2
const GLOW_MIN_INTENSITY := 0.06
const GLOW_SATURATION := 0.46
const GLOW_LIGHTNESS_DARK := 0.6
const GLOW_LIGHTNESS_LIGHT := 0.52
const GLOW_ALPHA_DARK := 0.06
const GLOW_ALPHA_LIGHT := 0.08
## The settled haze sits over chat text, so it is held below the fully accumulated value.
const GLOW_MAX_ALPHA := 0.16

const GRID_COLOR: Color = Color("6c6e8a")
const GRID_ALPHA := 0.034
## Two distant, two middle and one near character per group. Keep the original
## random sequence for placement, walking, wave centres and burst timing.
const DEPTHS: Array[float] = [0.0, 0.5, 0.0, 0.5, 1.0]
## Vertical grid lines are split into segments so the bottom mask can fade them.
const GRID_SEGMENTS := 8

const GLYPH_MIN_GLOW := 0.006
const GLYPH_LIGHTNESS_DARK := 0.78
const GLYPH_LIGHTNESS_LIGHT := 0.46
const GLYPH_BASE_ALPHA := 0.05
const GLYPH_ALPHA_GAIN := 0.72
const GLYPH_STREAM_GAIN := 0.2
const GLYPH_MAX_ALPHA := 0.88
const GLYPH_SHADOW_LIGHTNESS_DARK := 0.72
const GLYPH_SHADOW_LIGHTNESS_LIGHT := 0.46
const GLYPH_SHADOW_BASE := 0.2
const GLYPH_SHADOW_GAIN := 0.24
const GLYPH_SHADOW_MIN_WIDTH := 2.0
const GLYPH_SHADOW_WIDTH_GAIN := 4.0
const GLYPH_SHADOW_MAX_WIDTH := 6
const GLYPH_HUE_SPEED := 0.045
const GLYPH_HUE_GLOW_SHIFT := 90.0
const GLYPH_ROTATE_MS := 220.0
const GLYPH_DISTANCE_HUE_GAIN := 0.045
const GLYPH_WAVE_RADIUS_HUE_GAIN := 0.04
const BREATH_MS := 950.0
const BREATH_BASE := 0.82
const BREATH_GAIN := 0.12
const VERTICAL_FADE_HEIGHT := 1.06
const VERTICAL_FADE_MIN := 0.22
const TINT_MIX := 0.45

## Fade trail: how much of a sample survives one step, and when it stops being visible.
const TRAIL_DECAY := 0.82
const TRAIL_MIN_ALPHA := 0.035
const TRAIL_MAX_SAMPLES := 6
## The source repaints its static layers over a canvas that only fades by 18% per frame, so they
## settle at `alpha / (1 - 0.82)`. Painting them once per frame at the painted alpha would leave
## this overlay far dimmer than the original, so the settled value is applied directly.
const TRAIL_ACCUMULATION := 1.0 / (1.0 - TRAIL_DECAY)
## A halo is a blur wash, not a fill; letting it accumulate to full opacity reads as a fat outline.
const GLYPH_SHADOW_MAX_ALPHA := 0.5
## The source page has been running long enough that its three ripples sit at random ages, so the
## overlay opens in that steady state instead of with three pinpricks at radius zero.
const WAVE_INITIAL_RADIUS_MIN := 0.15
const WAVE_INITIAL_RADIUS_MAX := 0.85

const STREAM_DECAY_PER_SECOND := 0.35
const TINT_DECAY_PER_SECOND := 0.6


## One expanding ring. [member speed] is in pixels per [constant STEP_SECONDS].
class Ripple extends RefCounted:
	var tint := Color.TRANSPARENT
	var tint_amount := 0.0
	var center: Vector2 = Vector2.ZERO
	var radius: float = 0.0
	var speed: float = 0.3
	var band: float = 20.0
	var base_strength: float = 1.0
	var strength: float = 1.0
	var target_radius: float = 1.0
	var size_index: int = 0


## One lattice character plus the short history of what it painted.
class FieldGlyph extends RefCounted:
	var depth := 1.0
	var column: int = 0
	var row: int = 0
	var glyph_offset: int = 0
	var hue_offset: float = 0.0
	var drift: float = 0.0
	var position: Vector2 = Vector2.ZERO
	var glyph_index: int = 0
	var hue: float = 0.0
	var glow: float = 0.0
	## Newest sample first; parallel packed arrays keep the per-step bookkeeping allocation free.
	var trail_positions := PackedVector2Array()
	var trail_glyphs := PackedInt32Array()
	var trail_hues := PackedFloat32Array()
	var trail_alphas := PackedFloat32Array()


var glyphs: Array[FieldGlyph] = []
var waves: Array[Ripple] = []
var bursts: Array[Ripple] = []
var elapsed_ms: float = 0.0
var frame_accumulator: float = 0.0
var stream_energy: float = 0.0
var status_tint: Color = Color.WHITE
var status_tint_amount: float = 0.0
var layout_size: Vector2 = Vector2.ZERO
## Theme lookup, refreshed once per redraw instead of once per glyph and glow span.
var dark_theme: bool = true
## The grid only changes with the surface size, so its ~2k segments are built once per layout.
var grid_points := PackedVector2Array()
var grid_colors := PackedColorArray()
var columns: int = 0
var rows: int = 0
var font: Font
var font_size: int = int(CELL_SIZE)
var glyph_ascent: float = 0.0
var glyph_half_advance: float = 0.0


func fade_in_seconds() -> float:
	return 0.4


func fade_out_seconds() -> float:
	return 0.6


func on_agent_start(_session_id: int) -> void:
	elapsed_ms = 0.0
	frame_accumulator = 0.0
	stream_energy = 0.0
	status_tint_amount = 0.0
	if layout_size == size:
		seed_field()
	else:
		ensure_layout()
	if not glyphs.is_empty():
		emit_burst(size * 0.5, 0.8)
	queue_redraw()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	stream_energy = 0.0
	if is_user_stop(error_message):
		status_tint_amount = 0.0
		bursts.clear()
		queue_redraw()
		return
	status_tint = Colors.error if StringUtils.is_not_blank(error_message) else Colors.success
	status_tint_amount = 1.0
	emit_burst(size * Vector2(0.5, 0.42), 1.1, status_tint)
	queue_redraw()
	pass


func on_turn_start(_session_id: int) -> void:
	emit_burst(size * Vector2(randf_range(0.2, 0.8), randf_range(0.1, 0.5)), 0.8)
	queue_redraw()
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	if stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
		stream_energy = minf(1.0, stream_energy + float(chunk.length()) / 80.0)
	elif stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		stream_energy = minf(1.0, stream_energy + float(chunk.length()) / 180.0)
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	emit_burst(burst_center(tool_call_id, size), 0.9)
	queue_redraw()
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	status_tint = Colors.error if result.is_error else Colors.success
	status_tint_amount = 1.0
	emit_burst(burst_center(tool_call_id, size), 1.0, status_tint)
	queue_redraw()
	pass


func _process(delta: float) -> void:
	# The field also runs as the backdrop of [VerticalLineGlyphDither], where the parent fades out
	# while this child stays "visible": only simulate while the whole tree is on screen.
	if not is_visible_in_tree():
		return
	ensure_layout()
	if glyphs.is_empty():
		return
	frame_accumulator += delta
	var steps := 0
	while frame_accumulator >= STEP_SECONDS and steps < 3:
		frame_accumulator -= STEP_SECONDS
		step_field()
		steps += 1
	if steps > 0:
		queue_redraw()
	pass


func ensure_layout() -> void:
	if size.x < 1.0 or size.y < 1.0:
		return
	if is_equal_approx(layout_size.x, size.x) and is_equal_approx(layout_size.y, size.y):
		return
	layout_size = size
	columns = maxi(1, floori(size.x / CELL_SIZE))
	rows = maxi(1, floori(size.y / CELL_SIZE))
	font = Fonts.code()
	glyph_ascent = font.get_ascent(font_size)
	glyph_half_advance = font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * 0.5
	build_grid()
	seed_field()
	queue_redraw()
	pass


func seed_field() -> void:
	glyphs.clear()
	waves.clear()
	bursts.clear()
	if columns < 1 or rows < 1:
		return
	for index in range(glyph_count_for(columns, rows)):
		var glyph := FieldGlyph.new()
		glyph.depth = DEPTHS[index % DEPTHS.size()]
		glyph.column = randi() % columns
		glyph.row = randi() % rows
		glyph.glyph_offset = randi() % GLYPH_SET.length()
		glyph.hue_offset = randf() * 360.0
		glyph.drift = randf() * TAU
		glyphs.append(glyph)
	var diagonal := size.length()
	var previous := Vector2.ZERO
	for index in range(WAVE_COUNT):
		var center: Vector2 = spawn_center(index) if index == 0 else push_away(previous, index)
		waves.append(create_ripple(index, center, diagonal, randf_range(WAVE_INITIAL_RADIUS_MIN, WAVE_INITIAL_RADIUS_MAX)))
		previous = center
	pass


## Glyph budget of the source: `clamp(columns * rows / 72, 56, 180)`.
static func glyph_count_for(column_count: int, row_count: int) -> int:
	var cells := maxi(column_count, 0) * maxi(row_count, 0)
	return clampi(floori(float(cells) / float(CELLS_PER_GLYPH)), MIN_GLYPHS, MAX_GLYPHS)


static func create_ripple(size_index: int, center: Vector2, diagonal: float, start_ratio: float = 0.0) -> Ripple:
	var ripple := Ripple.new()
	ripple.center = center
	ripple.size_index = size_index
	ripple.speed = WAVE_SPEED[size_index] + randf() * WAVE_SPEED_SPREAD[size_index]
	ripple.band = WAVE_BAND[size_index] + randf() * WAVE_BAND_SPREAD[size_index]
	ripple.base_strength = WAVE_STRENGTH[size_index]
	ripple.target_radius = diagonal * (WAVE_TARGET[size_index] + randf() * WAVE_TARGET_SPREAD[size_index])
	ripple.radius = ripple.target_radius * start_ratio
	ripple.strength = wave_strength(ripple.base_strength, ripple.radius, ripple.target_radius)
	return ripple


## Strength decays quadratically as a ripple approaches its target radius.
static func wave_strength(base_strength: float, radius: float, target_radius: float) -> float:
	var progress := clampf(radius / maxf(target_radius, 0.0001), 0.0, 1.0)
	return base_strength * (1.0 - progress) * (1.0 - progress)


## A wild spawn point inside one horizontal third, in the top 82% of the surface.
func spawn_center(band: int) -> Vector2:
	var span := size.x / float(WAVE_COUNT)
	var band_center := (float(band) + 0.5) / float(WAVE_COUNT) * size.x
	var center_x := clampf(band_center + (randf() - 0.5) * span * 0.9, 0.0, size.x)
	return Vector2(center_x, randf() * size.y * WAVE_SPAWN_TOP)


## Respawning keeps the new centre at least `min(W, H) * 0.28` from the previous one, so the three
## ripples never stack into a single bright spot.
func push_away(previous: Vector2, band: int) -> Vector2:
	var minimum := minf(size.x, size.y) * WAVE_MIN_DISTANCE
	var candidate := spawn_center(band)
	for _attempt in range(WAVE_SPAWN_TRIES):
		candidate = spawn_center(band)
		if candidate.distance_to(previous) >= minimum:
			return candidate
	return candidate


## Deterministic ripple origin for an event key, so one tool keeps its own spot on the surface.
static func burst_center(key: String, field: Vector2) -> Vector2:
	var hash_value := absi(key.hash())
	var x_ratio := float(hash_value % 1000) / 1000.0
	var y_ratio := float((hash_value / 1000) % 1000) / 1000.0
	return Vector2(clampf(x_ratio * field.x, 0.0, maxf(field.x, 0.0)), clampf(y_ratio * field.y * 0.85, 0.0, maxf(field.y, 0.0)))


func emit_burst(center: Vector2, strength: float, tint: Color = Color.TRANSPARENT) -> Ripple:
	if bursts.size() >= MAX_BURSTS:
		bursts.remove_at(0)
	var burst := Ripple.new()
	burst.tint = tint
	burst.tint_amount = tint.a
	burst.center = center
	burst.speed = BURST_SPEED
	burst.band = BURST_BAND + randf() * BURST_BAND_SPREAD
	burst.base_strength = strength
	burst.strength = strength
	burst.target_radius = size.length() * (BURST_TARGET + randf() * BURST_TARGET_SPREAD)
	bursts.append(burst)
	return burst


## CSS mask of the source: opaque across the top, dissolving toward the footer.
static func bottom_mask(y: float, height: float) -> float:
	if height <= 0.0:
		return 1.0
	var ratio := clampf(y / height, 0.0, 1.0)
	if ratio <= 0.7:
		return lerpf(1.0, 0.98, ratio / 0.7)
	if ratio <= 0.88:
		return lerpf(0.98, 0.75, (ratio - 0.7) / 0.18)
	return lerpf(0.75, 0.0, (ratio - 0.88) / 0.12)


## HSL, because the source paints `hsla(hue, 100%, 78%, …)` — HSV would wash the rainbow out.
## The triple is converted to HSV and handed to the engine, which is the same color as the source's
## HSL (checked to 3e-7 per channel) in one native call: this runs once per glyph and per trail
## sample, ~1000 times a redraw.
static func hsl_color(hue_degrees: float, saturation: float, lightness: float, alpha: float) -> Color:
	var value := lightness + saturation * minf(lightness, 1.0 - lightness)
	if value <= 0.0:
		return Color(0.0, 0.0, 0.0, alpha)
	return Color.from_hsv(fposmod(hue_degrees, 360.0) / 360.0, 2.0 * (1.0 - lightness / value), value, alpha)


## One ripple's contribution to a glyph: x = intensity, yz = radial displacement, w = distance.
static func ring_contribution(ripple: Ripple, delta: Vector2) -> Vector4:
	var distance := delta.length()
	# Most glyphs are nowhere near a ripple's rings; three exp() calls per glyph and ripple were
	# the bulk of the step cost. exp(-RING_REACH_BANDS) is below the glyph visibility threshold, so
	# skipping is exact for everything that would have been drawn.
	if absf(distance - ripple.radius) > ripple.band * RING_REACH_BANDS + CELL_SIZE * GLYPH_RING_CELLS[2]:
		return Vector4(0.0, 0.0, 0.0, distance)
	var direction: Vector2 = delta / distance if distance > 0.0001 else Vector2.ZERO
	var crest := exp(-absf(distance - ripple.radius) / ripple.band)
	var middle := exp(-absf(distance - (ripple.radius - CELL_SIZE * GLYPH_RING_CELLS[1])) / (ripple.band * GLYPH_RING_BAND[1]))
	var tail := exp(-absf(distance - (ripple.radius - CELL_SIZE * GLYPH_RING_CELLS[2])) / (ripple.band * GLYPH_RING_BAND[2]))
	var rings := crest + middle * GLYPH_RING_INTENSITY[1] + tail * GLYPH_RING_INTENSITY[2]
	var modulation := sin(distance * RING_MODULATION_DISTANCE - ripple.radius * RING_MODULATION_RADIUS) * RING_MODULATION_GAIN * rings
	var intensity := maxf(0.0, rings + modulation) * ripple.strength
	var displacement := (crest * GLYPH_RING_DISPLACEMENT[0] + middle * GLYPH_RING_DISPLACEMENT[1] \
		+ tail * GLYPH_RING_DISPLACEMENT[2]) * CELL_SIZE * GLYPH_DISPLACEMENT_CELLS * ripple.strength
	return Vector4(intensity, direction.x * displacement, direction.y * displacement, distance)


## Faint haze square painted along one ripple's rings; 0 when the cell is not on them.
static func glow_intensity(ripple: Ripple, distance: float) -> float:
	var crest := exp(-absf(distance - ripple.radius) / (ripple.band * GLOW_RING_BAND[0]))
	var middle := exp(-absf(distance - (ripple.radius - CELL_SIZE * GLOW_RING_CELLS[1])) / (ripple.band * GLOW_RING_BAND[1]))
	var tail := exp(-absf(distance - (ripple.radius - CELL_SIZE * GLOW_RING_CELLS[2])) / (ripple.band * GLOW_RING_BAND[2]))
	var intensity := (crest * GLOW_RING_INTENSITY[0] + middle * GLOW_RING_INTENSITY[1] + tail * GLOW_RING_INTENSITY[2]) * ripple.strength
	return clampf(intensity, 0.0, 1.0)


func step_field() -> void:
	elapsed_ms += STEP_SECONDS * 1000.0
	step_ripples()
	step_glyphs()
	stream_energy = move_toward(stream_energy, 0.0, STEP_SECONDS * STREAM_DECAY_PER_SECOND)
	status_tint_amount = move_toward(status_tint_amount, 0.0, STEP_SECONDS * TINT_DECAY_PER_SECOND)
	pass


func step_ripples() -> void:
	for index in range(waves.size()):
		var wave := waves[index]
		wave.radius += wave.speed
		wave.strength = wave_strength(wave.base_strength, wave.radius, wave.target_radius)
		if wave.radius >= wave.target_radius:
			waves[index] = create_ripple(index, push_away(wave.center, index), size.length())
	for index in range(bursts.size() - 1, -1, -1):
		var burst := bursts[index]
		burst.tint_amount = move_toward(burst.tint_amount, 0.0, STEP_SECONDS * TINT_DECAY_PER_SECOND)
		burst.radius += burst.speed
		burst.strength = wave_strength(burst.base_strength, burst.radius, burst.target_radius)
		if burst.radius >= burst.target_radius:
			bursts.remove_at(index)
	pass


func step_glyphs() -> void:
	var breath := sin(elapsed_ms / BREATH_MS)
	var reference_radius := waves[2].radius if waves.size() >= WAVE_COUNT else 0.0
	for glyph: FieldGlyph in glyphs:
		age_trail(glyph)
		var rate := lerpf(0.42, 1.0, glyph.depth)
		glyph.drift += DRIFT_STEP * rate
		if randf() < WALK_CHANCE:
			glyph.column = posmod(glyph.column + (1 if randf() < 0.5 else -1), columns)
			glyph.row = posmod(glyph.row + (1 if randf() < 0.5 else -1), rows)
		if randf() < TELEPORT_CHANCE:
			glyph.column = randi() % columns
			glyph.row = randi() % rows
		var glyph_x := float(glyph.column) * CELL_SIZE + CELL_SIZE * 0.5
		var glyph_y := float(glyph.row) * CELL_SIZE
		var cell := Vector2(glyph_x, glyph_y)
		var intensity := 0.0
		var offset := Vector2.ZERO
		# The source keeps the distance of the *last* ripple it walked and feeds that into the
		# character rotation, so one glyph per cell keeps rotating with the same flicker here.
		var last_distance := 0.0
		for wave: Ripple in waves:
			var contribution := ring_contribution(wave, cell - wave.center)
			intensity += contribution.x
			offset += Vector2(contribution.y, contribution.z)
			last_distance = contribution.w
		for burst: Ripple in bursts:
			var contribution := ring_contribution(burst, cell - burst.center)
			intensity += contribution.x
			offset += Vector2(contribution.y, contribution.z)
			last_distance = contribution.w
		var displaced := cell + offset
		var vertical_fade := clampf(1.0 - displaced.y / (size.y * VERTICAL_FADE_HEIGHT), VERTICAL_FADE_MIN, 1.0)
		var glow := clampf(intensity * (BREATH_BASE + BREATH_GAIN * breath), 0.0, 1.0) * vertical_fade
		glyph.position = displaced
		glyph.glow = glow
		if glow < GLYPH_MIN_GLOW:
			continue
		var base_rotation := float(glyph.glyph_offset) + elapsed_ms * rate / GLYPH_ROTATE_MS + glyph.drift * 4.0 \
			+ last_distance * GLYPH_DISTANCE_HUE_GAIN + reference_radius * GLYPH_WAVE_RADIUS_HUE_GAIN \
			+ glow * float(GLYPH_SET.length())
		glyph.glyph_index = posmod(floori(base_rotation), GLYPH_SET.length())
		glyph.hue = fposmod(glyph.hue_offset + elapsed_ms * rate * GLYPH_HUE_SPEED + glow * GLYPH_HUE_GLOW_SHIFT, 360.0)
		push_trail(glyph)
	pass


## Ages every sample by one step and drops the tail that has faded out.
func age_trail(glyph: FieldGlyph) -> void:
	var count := glyph.trail_alphas.size()
	for index in range(count):
		glyph.trail_alphas[index] *= lerpf(0.56, TRAIL_DECAY, glyph.depth)
	var keep := count
	for index in range(count - 1, -1, -1):
		if glyph.trail_alphas[index] >= TRAIL_MIN_ALPHA:
			break
		keep = index
	if keep < count:
		glyph.trail_positions.resize(keep)
		glyph.trail_glyphs.resize(keep)
		glyph.trail_hues.resize(keep)
		glyph.trail_alphas.resize(keep)
	pass


func push_trail(glyph: FieldGlyph) -> void:
	var painted := clampf(GLYPH_BASE_ALPHA + glyph.glow * (GLYPH_ALPHA_GAIN + stream_energy * GLYPH_STREAM_GAIN), 0.0, GLYPH_MAX_ALPHA)
	# A glyph that keeps painting the same cell builds up on the source canvas, so the settled
	# brightness is what the eye sees; the trail samples below carry its fading history.
	var alpha := minf(painted * TRAIL_ACCUMULATION, GLYPH_MAX_ALPHA)
	alpha *= bottom_mask(glyph.position.y, size.y) * CANVAS_OPACITY
	alpha *= lerpf(0.40, 0.96, glyph.depth)
	glyph.trail_positions.insert(0, glyph.position)
	glyph.trail_glyphs.insert(0, glyph.glyph_index)
	glyph.trail_hues.insert(0, glyph.hue)
	glyph.trail_alphas.insert(0, alpha)
	if glyph.trail_alphas.size() > TRAIL_MAX_SAMPLES:
		glyph.trail_positions.resize(TRAIL_MAX_SAMPLES)
		glyph.trail_glyphs.resize(TRAIL_MAX_SAMPLES)
		glyph.trail_hues.resize(TRAIL_MAX_SAMPLES)
		glyph.trail_alphas.resize(TRAIL_MAX_SAMPLES)
	pass


func _draw() -> void:
	if font == null or glyphs.is_empty():
		return
	if size.x < 200.0 or size.y < 160.0:
		return
	dark_theme = ThemeColor.is_dark_theme()
	draw_glow()
	draw_grid()
	draw_glyphs()
	pass


func grid_alpha(y: float) -> float:
	return GRID_ALPHA * TRAIL_ACCUMULATION * CANVAS_OPACITY * bottom_mask(y, size.y)


func draw_grid() -> void:
	draw_multiline_colors(grid_points, grid_colors)
	pass


## Grid geometry only changes when the surface does; rebuilding ~2k segments on every 24 Hz redraw
## was pure churn.
func build_grid() -> void:
	grid_points.clear()
	grid_colors.clear()
	if size.x < 1.0 or size.y < 1.0:
		return
	var column := 0.0
	while column <= size.x:
		for index in range(GRID_SEGMENTS):
			var start_y := size.y * float(index) / float(GRID_SEGMENTS)
			var end_y := size.y * float(index + 1) / float(GRID_SEGMENTS)
			grid_points.append(Vector2(column, start_y))
			grid_points.append(Vector2(column, end_y))
			grid_colors.append(Color(GRID_COLOR, grid_alpha((start_y + end_y) * 0.5)))
		column += CELL_SIZE
	var row := 0.0
	while row <= size.y:
		grid_points.append(Vector2(0.0, row))
		grid_points.append(Vector2(size.x, row))
		grid_colors.append(Color(GRID_COLOR, grid_alpha(row)))
		row += CELL_SIZE
	pass


func draw_glow() -> void:
	var primary: Ripple = waves[0] if not waves.is_empty() else null
	if primary == null:
		return
	for wave: Ripple in waves:
		draw_ripple_glow(wave, primary)
	for burst: Ripple in bursts:
		draw_ripple_glow(burst, primary)
	pass


func draw_ripple_glow(ripple: Ripple, primary: Ripple) -> void:
	if ripple.strength <= 0.01:
		return
	var outer := ripple.radius + ripple.band * GLOW_REACH_BANDS
	var inner := ripple.radius - CELL_SIZE * GLOW_RING_CELLS[2] - ripple.band * GLOW_REACH_BANDS
	if outer <= 0.0:
		return
	var first_row := maxi(0, floori((ripple.center.y - outer) / CELL_SIZE))
	var last_row := mini(rows - 1, floori((ripple.center.y + outer) / CELL_SIZE))
	for row in range(first_row, last_row + 1):
		var cell_y := float(row) * CELL_SIZE + CELL_SIZE * 0.5
		var dy := cell_y - ripple.center.y
		if absf(dy) >= outer:
			continue
		var half_outer := sqrt(outer * outer - dy * dy)
		var half_inner := 0.0
		if inner > 0.0 and absf(dy) < inner:
			half_inner = sqrt(inner * inner - dy * dy)
		draw_glow_span(ripple, primary, cell_y, -half_outer, -half_inner)
		draw_glow_span(ripple, primary, cell_y, half_inner, half_outer)
	pass


## One horizontal run of glow squares, between two offsets from the ripple centre.
func draw_glow_span(ripple: Ripple, primary: Ripple, cell_y: float, from_dx: float, to_dx: float) -> void:
	if to_dx - from_dx < CELL_SIZE:
		return
	var first_column := maxi(0, floori((ripple.center.x + from_dx) / CELL_SIZE))
	var last_column := mini(columns - 1, floori((ripple.center.x + to_dx) / CELL_SIZE))
	var lightness: float = GLOW_LIGHTNESS_DARK if dark_theme else GLOW_LIGHTNESS_LIGHT
	var base_alpha: float = minf((GLOW_ALPHA_DARK if dark_theme else GLOW_ALPHA_LIGHT) * TRAIL_ACCUMULATION,
		GLOW_MAX_ALPHA) * CANVAS_OPACITY * bottom_mask(cell_y, size.y)
	for column in range(first_column, last_column + 1):
		var cell_x := float(column) * CELL_SIZE + CELL_SIZE * 0.5
		var delta := Vector2(cell_x - ripple.center.x, cell_y - ripple.center.y)
		var intensity := glow_intensity(ripple, delta.length())
		if intensity < GLOW_MIN_INTENSITY:
			continue
		var to_primary := Vector2(cell_x - primary.center.x, cell_y - primary.center.y)
		var hue := fposmod(to_primary.length() * 0.14 + primary.radius * 0.9, 360.0)
		var rect := Rect2(cell_x - CELL_SIZE * 0.5 + 1.0, cell_y - CELL_SIZE * 0.5 + 1.0, CELL_SIZE - 2.0, CELL_SIZE - 2.0)
		var color := hsl_color(hue, GLOW_SATURATION, lightness, intensity * base_alpha)
		if ripple.tint_amount > 0.0:
			color = color.lerp(Color(ripple.tint, color.a), ripple.tint_amount)
		draw_rect(rect, color)
	pass


func draw_glyphs() -> void:
	for glyph: FieldGlyph in glyphs:
		draw_glyph_trail(glyph)
		if glyph.glow < GLYPH_MIN_GLOW or glyph.trail_alphas.is_empty():
			continue
		draw_glyph_sample(glyph, 0)
	pass


func draw_glyph_trail(glyph: FieldGlyph) -> void:
	for index in range(glyph.trail_alphas.size() - 1, 0, -1):
		draw_glyph_sample(glyph, index)
	pass


func draw_glyph_sample(glyph: FieldGlyph, index: int) -> void:
	var pos := glyph.trail_positions[index]
	var alpha := glyph.trail_alphas[index]
	# Older samples often overlap in one cell. Keep their combined ink below the head.
	if index > 0:
		alpha *= 0.30
	if alpha < TRAIL_MIN_ALPHA or pos.y < -CELL_SIZE or pos.y > size.y + CELL_SIZE:
		return
	var glow := glyph.glow if index == 0 else 0.0
	var hue := glyph.trail_hues[index]
	var saturation := lerpf(0.38, 1.0, glyph.depth)
	var text := GLYPH_SET.substr(glyph.trail_glyphs[index], 1)
	var baseline := pos + Vector2(-glyph_half_advance, glyph_ascent)
	var color := hsl_color(hue, saturation, GLYPH_LIGHTNESS_DARK if dark_theme else GLYPH_LIGHTNESS_LIGHT, alpha)
	if status_tint_amount > 0.0:
		color = color.lerp(Color(status_tint, alpha), status_tint_amount * TINT_MIX * maxf(glow, 0.35))
	if glow > 0.0 and glyph.depth > 0.0:
		var shadow_lightness: float = GLYPH_SHADOW_LIGHTNESS_DARK if dark_theme else GLYPH_SHADOW_LIGHTNESS_LIGHT
		var shadow_alpha := minf((GLYPH_SHADOW_BASE + glow * GLYPH_SHADOW_GAIN) * TRAIL_ACCUMULATION,
			GLYPH_SHADOW_MAX_ALPHA) * bottom_mask(pos.y, size.y) * CANVAS_OPACITY
		shadow_alpha *= glyph.depth
		var shadow_width := clampi(roundi(GLYPH_SHADOW_MIN_WIDTH + glow * GLYPH_SHADOW_WIDTH_GAIN), 1, GLYPH_SHADOW_MAX_WIDTH)
		draw_string_outline(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, shadow_width,
			hsl_color(hue, saturation, shadow_lightness, shadow_alpha))
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
	pass
