class_name ServalLifeCoat
extends VisualEffect

## Serval Life Coat (薮猫皮毛): a halftone dot grid with a serval's coat of spots hidden in it —
## ported from the cool-web-fx "Serval Life Coat" recreation of serval.com's LifeCoat background.
##
## Three CPU stages mirror the site's own JavaScript, then one fragment shader draws the dots:
## 1. [method build_life] seeds random rotated ellipses over a 7 px cell grid, flood-fills them
##    into numbered blobs, and measures each blob's centroid and radius.
## 2. [method step_ink] decays a 96×96 ink field and stamps the focus box into it. The site stamps
##    whichever card the pointer is over; here the focus box wanders with the streamed answer, a
##    tool call stamps its own pulse, and the pointer washes the coat like the site's cursor glow.
## 3. [method update_life] eases every blob toward the strongest ink under its cells and boosts the
##    cells it covers with a breathing glow, leaving one byte per cell for the halftone pass.
##
## The shader draws square dots on a 5 px grid, shrinks them under a diagonal sparkle wave, and
## colours them with the source's four-stop ramp. The ramp is Serval's own shade ratios applied to
## the theme accent ([method coat_palette]), so the coat repaints whenever the theme colour does. The coat runs Conway's Life on the site but that
## section ships paused, so the spots here stay still too.

const HALFTONE_SHADER: Shader = preload("res://agent/views/visuals/serval_life_coat/ServalLifeCoat.gdshader")
const WASH_SHADER: Shader = preload("res://agent/views/visuals/serval_life_coat/ServalLifeCoatWash.gdshader")


## Resolution of the CursorField ink buffer, fixed in the source as well.
const INK_FIELD := 96
const MAX_COLUMNS := 256
const MAX_ROWS := 192

# FEATURE_ROWS_TUNING, copied verbatim from the site's bundle.
const GRID_SIZE := 5.0
const SOFTNESS := 0.1
const CELL_SIZE := 7.0
const SEED_DENSITY := 0.16
const SPOT_SIZE := 1.5
const INK_LEVEL := 0.15
const CONTRAST := 1.6
const GRID_OPACITY := 0.09
const HOVER_STRENGTH := 7.2
const HOVER_GLOW_CORE := 0.6
const HOVER_BOX_INK := 0.5
const GLOW_RADIAL := 0.65
const TRAIL_RADIUS := 0.07
const TRAIL_TAIL := 0.7
const EASE_IN := 0.12
const EASE_OUT := 0.7
const FADE := 0.06

# FEATURE_ROWS_DARK_SHADE is Serval's own three-stop glow ramp: #302251, #703fdc and #c3aeff are
# all one hue (~258°) at (saturation, value) = (0.58, 0.32), (0.71, 0.86) and (0.32, 1.00). Their
# ratios against the middle stop are what [method coat_palette] applies to the user's accent, so
# the coat follows the theme colour instead of Serval's purple.
const SHADE_DIM_SAT := 0.82
const SHADE_DIM_VALUE := 0.37
const SHADE_HOT_SAT := 0.45
const SHADE_HOT_VALUE := 1.16
## Light theme turns the ramp into ink: the low stop lifts, the hot stop deepens into the hue.
const SHADE_DIM_SAT_LIGHT := 0.73
const SHADE_DIM_VALUE_LIGHT := 0.67
const SHADE_HOT_SAT_LIGHT := 1.05
const SHADE_HOT_VALUE_LIGHT := 0.64
## The unlit grid is 9% brand over the site's near-black paper. An overlay sits on the interface
## instead, so it keeps that hue at its own saturation and value per appearance.
const UNLIT_SAT := 0.92
const UNLIT_VALUE_DARK := 0.33
const UNLIT_SAT_LIGHT := 0.14
const UNLIT_VALUE_LIGHT := 0.94
## Light mode multiplies a 30% paper-tinted disc instead of a screen-blended brand one.
const WASH_LIGHT_MIX := 0.2

## Focus box: the site's hovered card. It wanders along a slow lissajous while a run streams.
const CARET_RADIUS := Vector2(0.26, 0.2)
const CARET_BOX := Vector2(0.115, 0.085)
const FOCUS_FOLLOW := 5.5
const OPENING_BOX_SCALE := 1.7
const IDLE_BOX_SCALE := 1.35
const STREAM_PHASE_PER_CHARACTER := 0.0028
const STREAM_BASE_SPIN := 0.5
const STREAM_SPIN_GAIN := 2.4
const STREAM_ENERGY_DECAY_PER_SECOND := 0.9

## Tool pulses are the site's second card briefly taking the ink under the pointer.
const PULSE_HALF := Vector2(0.07, 0.06)
const PULSE_SECONDS := 0.9
const MAX_PULSES := 6

## The site's intersected edge masks: 14% of the width and 11% of the height feather the coat.
const FEATHER := Vector2(0.14, 0.11)

## Pointer wash, the site's screen-blended disc. It also stirs a little ink on its own.
## The source's disc is a fixed 550 px square, so its closest-side radius is 275 px.
const WASH_RADIUS_PX := 275.0
const WASH_ALPHA := 0.3
const WASH_FOLLOW := 11.0
const WASH_FADE_IN := 5.0
const WASH_FADE_OUT := 7.1
const POINTER_HALF := 0.045
const POINTER_INK := 0.34
const POINTER_STEP_PX := 1.5

const SETTLE_LIMIT_MSEC := 900
const SETTLE_GLOW := 0.05
## The coat's CPU stages run at 30 Hz; the halftone shader keeps 60 fps on its own.
const FIELD_HZ := 30.0
const FIELD_STEP_SECONDS := 1.0 / FIELD_HZ


## One built coat: numbered blobs, their geometry, and the per-cell state the halftone reads.
class LifeField:
	var columns: int = 1
	var rows: int = 1
	var alive: PackedByteArray = PackedByteArray()
	var ids: PackedInt32Array = PackedInt32Array()
	var centroids: PackedVector2Array = PackedVector2Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	## Ink-cell index each life cell reads from, both grids running top-down.
	var field_index: PackedInt32Array = PackedInt32Array()
	## Flat indices of the alive cells only. Dead cells never carry ink or glow, so the per-frame
	## loops visit the coat instead of every cell of the screen.
	var active: PackedInt32Array = PackedInt32Array()
	var intensity: PackedFloat32Array = PackedFloat32Array()
	var cell_ink: PackedFloat32Array = PackedFloat32Array()
	## Per-blob eased glow, indexed by blob id.
	var glow: PackedFloat32Array = PackedFloat32Array()
	var target: PackedFloat32Array = PackedFloat32Array()
	## One RGBA texel per cell; only the red channel is sampled.
	var bytes: PackedByteArray = PackedByteArray()


## A temporary ink box that fades out where a tool ran.
class InkPulse:
	var center: Vector2 = Vector2.ZERO
	var half: Vector2 = Vector2.ZERO
	var strength: float = 1.0
	var remaining: float = 0.0


var surface: ColorRect
var halftone_material: ShaderMaterial
var wash_rect: ColorRect
var wash_material: ShaderMaterial
var life_texture: ImageTexture
var life_image: Image
var life: LifeField
var life_rng := RandomNumberGenerator.new()

var screen_size: Vector2 = Vector2(1920.0, 1080.0)
## Decaying ink over the coat, [constant INK_FIELD]² floats in row-major order.
var ink: PackedFloat32Array = PackedFloat32Array()
var elapsed: float = 0.0
## Accumulator for the fixed-rate CPU field step.
var field_clock: float = 0.0
## Non-zero while a run is live, exactly like the site's hovered card always existing.
var activity_floor: float = 0.0
var focus_center: Vector2 = Vector2(0.5, 0.5)
var focus_half: Vector2 = CARET_BOX
var stream_phase: float = 0.0
var stream_energy: float = 0.0
var pulses: Array[InkPulse] = []

var pointer_position: Vector2 = Vector2(0.5, 0.5)
## Eased disc centre, so the wash slides after the cursor instead of snapping to it.
var pointer_shown: Vector2 = Vector2(0.5, 0.5)
var pointer_target: float = 0.0
var pointer_opacity: float = 0.0
var pointer_last: Vector2 = Vector2(-1.0, -1.0)
var pointer_seen: bool = false
## Set by the first pointer sighting so the disc appears under the cursor instead of sliding in.
var pointer_placed: bool = false


func _ready() -> void:
	super._ready()
	life_rng.randomize()
	halftone_material = ShaderMaterial.new()
	halftone_material.shader = HALFTONE_SHADER
	surface = ColorRect.new()
	surface.name = "ServalLifeCoatSurface"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.material = halftone_material
	add_child(surface)
	wash_material = ShaderMaterial.new()
	wash_material.shader = WASH_SHADER
	wash_rect = ColorRect.new()
	wash_rect.name = "ServalLifeCoatWash"
	wash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash_rect.material = wash_material
	add_child(wash_rect)
	ensure_ink()
	update_theme_presentation()
	get_viewport().size_changed.connect(on_viewport_size_changed)
	update_resolution()
	upload_life()
	apply_wash_state()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_theme_color_changed() -> void:
	update_theme_presentation()
	pass


func on_resized() -> void:
	update_resolution()
	pass


func fade_in_seconds() -> float:
	return 0.45


func fade_out_seconds() -> float:
	return 0.9


## The coat's four colours, derived from the active accent so spots, glow and grid all follow the
## theme colour. Called on every theme and accent change.
func coat_palette() -> Dictionary[String, Color]:
	var dark := ThemeColor.is_dark_theme()
	var middle := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	var hue := middle.h
	var palette: Dictionary[String, Color] = {}
	palette["mid"] = middle
	palette["dim"] = Color.from_hsv(hue,
		clampf(middle.s * (SHADE_DIM_SAT if dark else SHADE_DIM_SAT_LIGHT), 0.0, 1.0),
		clampf(middle.v * (SHADE_DIM_VALUE if dark else SHADE_DIM_VALUE_LIGHT), 0.0, 1.0))
	palette["hot"] = Color.from_hsv(hue,
		clampf(middle.s * (SHADE_HOT_SAT if dark else SHADE_HOT_SAT_LIGHT), 0.0, 1.0),
		clampf(middle.v * SHADE_HOT_VALUE if dark else middle.v * SHADE_HOT_VALUE_LIGHT, 0.0, 1.0))
	palette["unlit"] = Color.from_hsv(hue,
		clampf(middle.s * (UNLIT_SAT if dark else UNLIT_SAT_LIGHT), 0.0, 1.0),
		UNLIT_VALUE_DARK if dark else UNLIT_VALUE_LIGHT)
	palette["wash"] = middle if dark else Color.WHITE.lerp(middle, WASH_LIGHT_MIX)
	return palette


func update_theme_presentation() -> void:
	if halftone_material == null:
		return
	var dark := ThemeColor.is_dark_theme()
	var palette := coat_palette()
	halftone_material.set_shader_parameter("unlit_color", palette["unlit"])
	halftone_material.set_shader_parameter("dim_color", palette["dim"])
	halftone_material.set_shader_parameter("mid_color", palette["mid"])
	halftone_material.set_shader_parameter("hot_color", palette["hot"])
	halftone_material.set_shader_parameter("unlit_alpha", GRID_OPACITY * (1.1 if dark else 2.4))
	wash_material.set_shader_parameter("wash_color", Color(palette["wash"], WASH_ALPHA))
	pass


func update_resolution() -> void:
	if halftone_material == null:
		return
	var rect := size
	if rect.x < 2.0 or rect.y < 2.0:
		rect = get_viewport().get_visible_rect().size
	screen_size = Vector2(maxf(rect.x, 2.0), maxf(rect.y, 2.0))
	var spacing := GRID_SIZE
	halftone_material.set_shader_parameter("resolution", screen_size)
	halftone_material.set_shader_parameter("spacing", spacing)
	halftone_material.set_shader_parameter("soft", maxf(0.5, SOFTNESS * spacing * 0.3))
	halftone_material.set_shader_parameter("feather", FEATHER)
	wash_material.set_shader_parameter("resolution", screen_size)
	wash_material.set_shader_parameter("radius", WASH_RADIUS_PX / screen_size.y)
	wash_material.set_shader_parameter("feather", FEATHER)
	rebuild_life_if_needed()
	pass


func on_viewport_size_changed() -> void:
	update_resolution()
	pass


func rebuild_life_if_needed() -> void:
	var columns := clampi(roundi(screen_size.x / CELL_SIZE), 2, MAX_COLUMNS)
	var rows := clampi(roundi(screen_size.y / CELL_SIZE), 2, MAX_ROWS)
	if life != null and life.columns == columns and life.rows == rows:
		return
	life = build_life(columns, rows)
	life_image = null
	pass


## Seeds the coat, labels its blobs, and measures them — the site's LifeField constructor.
func build_life(columns: int, rows: int) -> LifeField:
	var field := LifeField.new()
	field.columns = columns
	field.rows = rows
	var cell_count := columns * rows
	field.alive = PackedByteArray()
	field.alive.resize(cell_count)
	field.ids = PackedInt32Array()
	field.ids.resize(cell_count)
	seed_serval_spots(field)
	var blob_count := label_spots(field)
	measure_spots(field, blob_count)
	field.field_index = PackedInt32Array()
	field.field_index.resize(cell_count)
	field.active = PackedInt32Array()
	for y in range(rows):
		for x in range(columns):
			var ink_x := mini(INK_FIELD - 1, floori(float(x) / float(columns) * INK_FIELD))
			var ink_y := mini(INK_FIELD - 1, floori(float(y) / float(rows) * INK_FIELD))
			var index := y * columns + x
			field.field_index[index] = ink_y * INK_FIELD + ink_x
			if field.ids[index] != 0:
				field.active.append(index)
	field.intensity = PackedFloat32Array()
	field.intensity.resize(cell_count)
	field.cell_ink = PackedFloat32Array()
	field.cell_ink.resize(cell_count)
	field.glow = PackedFloat32Array()
	field.glow.resize(blob_count)
	field.target = PackedFloat32Array()
	field.target.resize(blob_count)
	field.bytes = PackedByteArray()
	field.bytes.resize(cell_count * 4)
	return field


## servalSpotLevels: random rotated ellipses whose count follows the target coverage.
func seed_serval_spots(field: LifeField) -> void:
	var spot_scale := maxf(1.0, SPOT_SIZE)
	var spot_count := maxi(1, roundi(float(field.columns * field.rows) * SEED_DENSITY / (PI * spot_scale * spot_scale * 1.9)))
	for _spot in range(spot_count):
		var center_x := life_rng.randf() * float(field.columns)
		var center_y := life_rng.randf() * float(field.rows)
		var semi_major := spot_scale * (0.6 + 0.9 * life_rng.randf())
		var semi_minor := semi_major * (1.4 + 1.4 * life_rng.randf())
		var theta := life_rng.randf() * PI
		var cosine := cos(theta)
		var sine := sin(theta)
		var reach := ceili(semi_minor)
		var origin_x := roundi(center_x)
		var origin_y := roundi(center_y)
		for dy in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var u := cosine * dx + sine * dy
				var v := -sine * dx + cosine * dy
				if u * u / (semi_major * semi_major) + v * v / (semi_minor * semi_minor) > 1.0:
					continue
				var x := origin_x + dx
				var y := origin_y + dy
				if x < 0 or x >= field.columns or y < 0 or y >= field.rows:
					continue
				field.alive[y * field.columns + x] = 1
	pass


## labelSpots: 8-connected flood fill into numbered blobs. Returns the blob count + 1.
func label_spots(field: LifeField) -> int:
	var columns := field.columns
	var rows := field.rows
	var next_id := 1
	var stack := PackedInt32Array()
	for index in range(field.alive.size()):
		if field.alive[index] == 0 or field.ids[index] != 0:
			continue
		var blob := next_id
		next_id += 1
		field.ids[index] = blob
		stack.append(index)
		while not stack.is_empty():
			var cell := stack[stack.size() - 1]
			stack.remove_at(stack.size() - 1)
			var cell_x := cell % columns
			@warning_ignore("integer_division")
			var cell_y := cell / columns
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var x := cell_x + dx
					var y := cell_y + dy
					if x < 0 or x >= columns or y < 0 or y >= rows:
						continue
					var neighbour := y * columns + x
					if field.alive[neighbour] == 0 or field.ids[neighbour] != 0:
						continue
					field.ids[neighbour] = blob
					stack.append(neighbour)
	return next_id


## measureSpots: centroid and max radius per blob, used by the glowCore falloff.
func measure_spots(field: LifeField, blob_count: int) -> void:
	var columns := field.columns
	var centroids := PackedVector2Array()
	var counts := PackedFloat32Array()
	centroids.resize(blob_count)
	counts.resize(blob_count)
	for index in range(field.ids.size()):
		var blob := field.ids[index]
		if blob == 0:
			continue
		@warning_ignore("integer_division")
		var cell_y := index / columns
		centroids[blob] += Vector2(float(index % columns), float(cell_y))
		counts[blob] += 1.0
	for blob in range(1, blob_count):
		if counts[blob] > 0.0:
			centroids[blob] /= counts[blob]
	field.centroids = centroids
	var radii := PackedFloat32Array()
	radii.resize(blob_count)
	for index in range(field.ids.size()):
		var blob := field.ids[index]
		if blob == 0:
			continue
		@warning_ignore("integer_division")
		var cell_y := index / columns
		var distance := Vector2(float(index % columns), float(cell_y)).distance_to(centroids[blob])
		if distance > radii[blob]:
			radii[blob] = distance
	field.radii = radii
	pass


func ensure_ink() -> void:
	if ink.size() == INK_FIELD * INK_FIELD:
		return
	ink = PackedFloat32Array()
	ink.resize(INK_FIELD * INK_FIELD)
	pass


func on_agent_start(_session_id: int) -> void:
	activity_floor = 1.0
	elapsed = 0.0
	stream_phase = 0.0
	stream_energy = 0.0
	pulses.clear()
	focus_center = caret_position()
	focus_half = CARET_BOX * OPENING_BOX_SCALE
	pointer_opacity = 0.0
	pointer_target = 0.0
	pointer_last = Vector2(-1.0, -1.0)
	pointer_seen = false
	pointer_placed = false
	ensure_ink()
	ink.fill(0.0)
	if life != null:
		life.intensity.fill(0.0)
		life.glow.fill(0.0)
	push_pulse(Vector2(0.5, 0.5), CARET_BOX * 1.8, 1.4)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	activity_floor = 0.0
	if StringUtils.is_not_blank(error_message):
		push_pulse(SimulationEffect.tool_anchor("failure"), CARET_BOX * 1.6, 1.6)
	if not is_inside_tree():
		return
	var start_msec := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_msec < SETTLE_LIMIT_MSEC and peak_glow() > SETTLE_GLOW:
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	push_pulse(caret_position(), PULSE_HALF * 1.2, 1.1)
	stream_energy = maxf(stream_energy, 0.45)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var weight := 0.6 if stream_kind == OpenAiClient.STREAM_KIND_REASONING else 1.0
	stream_phase += float(chunk.length()) * STREAM_PHASE_PER_CHARACTER * weight
	stream_energy = minf(1.0, stream_energy + float(chunk.length()) * 0.004 * weight)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	stream_energy = minf(1.0, stream_energy + 0.35)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	push_pulse(SimulationEffect.tool_anchor(tool_name), PULSE_HALF, 1.2)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	if agent_tool_result != null and agent_tool_result.is_error:
		push_pulse(SimulationEffect.tool_anchor(tool_name), PULSE_HALF * 1.5, 1.7)
	else:
		push_pulse(SimulationEffect.tool_anchor(tool_name), PULSE_HALF * 0.8, 0.9)
	pass


func push_pulse(center: Vector2, half: Vector2, strength: float) -> void:
	while pulses.size() >= MAX_PULSES:
		pulses.remove_at(0)
	var pulse := InkPulse.new()
	pulse.center = Vector2(clampf(center.x, 0.0, 1.0), clampf(center.y, 0.0, 1.0))
	pulse.half = half
	pulse.strength = strength
	pulse.remaining = PULSE_SECONDS
	pulses.append(pulse)
	pass


func peak_glow() -> float:
	if life == null:
		return 0.0
	var peak := 0.0
	for blob in range(1, life.glow.size()):
		peak = maxf(peak, life.glow[blob])
	return peak


func _process(delta: float) -> void:
	if not visible or life == null or halftone_material == null:
		return
	var safe_delta := minf(delta, 1.0 / 20.0)
	elapsed += safe_delta
	step_pointer(safe_delta)
	# The coat is a 50 000-cell CPU field; stepping it at 30 Hz halves the cost and the sparkle
	# wave still moves every frame because the shader owns it.
	field_clock += safe_delta
	if field_clock >= FIELD_STEP_SECONDS:
		step_focus(field_clock)
		step_ink(field_clock)
		update_life(field_clock, elapsed)
		upload_life()
		field_clock = 0.0
	halftone_material.set_shader_parameter("elapsed", elapsed)
	pass


## Moves the focus box to wherever the answer is streaming, then to a slow idle drift.
func step_focus(delta: float) -> void:
	stream_energy = move_toward(stream_energy, 0.0, delta * STREAM_ENERGY_DECAY_PER_SECOND)
	var goal_center := Vector2(0.5 + sin(elapsed * 0.21) * 0.3, 0.5 + cos(elapsed * 0.15) * 0.27)
	var goal_half := CARET_BOX * IDLE_BOX_SCALE
	if activity_floor > 0.0:
		stream_phase += delta * (STREAM_BASE_SPIN + stream_energy * STREAM_SPIN_GAIN)
		goal_center = caret_position()
		goal_half = CARET_BOX * (1.0 + stream_energy * 0.25)
	var follow := 1.0 - exp(-delta * FOCUS_FOLLOW)
	focus_center = focus_center.lerp(goal_center, follow)
	focus_half = focus_half.lerp(goal_half, follow)
	var index := 0
	while index < pulses.size():
		var pulse := pulses[index]
		pulse.remaining -= delta
		if pulse.remaining <= 0.0:
			pulses.remove_at(index)
			continue
		index += 1
	pass


func caret_position() -> Vector2:
	return Vector2(0.5 + sin(stream_phase) * CARET_RADIUS.x, 0.5 + sin(stream_phase * 0.71 + 1.3) * CARET_RADIUS.y)


## CursorField decay plus the card-center stamp: a box of ink with a smooth (1 − r)² falloff.
func step_ink(delta: float) -> void:
	ensure_ink()
	var decay := exp(-delta / TRAIL_TAIL)
	for index in range(ink.size()):
		ink[index] *= decay
	stamp_ink_box(focus_center, focus_half, HOVER_BOX_INK)
	for pulse in pulses:
		var fade := clampf(pulse.remaining / PULSE_SECONDS, 0.0, 1.0)
		stamp_ink_box(pulse.center, pulse.half, HOVER_BOX_INK * pulse.strength * fade)
	if pointer_opacity > 0.01:
		stamp_ink_box(pointer_position, Vector2(POINTER_HALF, POINTER_HALF), POINTER_INK * pointer_opacity)
	pass


func stamp_ink_box(center: Vector2, half: Vector2, ink_level: float) -> void:
	if ink.size() != INK_FIELD * INK_FIELD:
		return
	var aspect := screen_size.x / maxf(screen_size.y, 1.0)
	var reach_x := maxf(1.0, float(INK_FIELD) * TRAIL_RADIUS)
	var reach_y := maxf(1.0, minf(INK_FIELD, float(INK_FIELD) * TRAIL_RADIUS * aspect))
	var center_x := INK_FIELD * center.x
	var center_y := INK_FIELD * center.y
	var half_x := INK_FIELD * half.x
	var half_y := INK_FIELD * half.y
	var from_x := maxi(0, floori(center_x - half_x - reach_x))
	var to_x := mini(INK_FIELD - 1, ceili(center_x + half_x + reach_x))
	var from_y := maxi(0, floori(center_y - half_y - reach_y))
	var to_y := mini(INK_FIELD - 1, ceili(center_y + half_y + reach_y))
	for y in range(from_y, to_y + 1):
		for x in range(from_x, to_x + 1):
			var offset_x := maxf(absf(float(x) + 0.5 - center_x) - half_x, 0.0) / reach_x
			var offset_y := maxf(absf(float(y) + 0.5 - center_y) - half_y, 0.0) / reach_y
			var radial := sqrt(offset_x * offset_x + offset_y * offset_y)
			if radial > 1.0:
				continue
			var level := (1.0 - radial) * (1.0 - radial) * ink_level
			var index := y * INK_FIELD + x
			if level > ink[index]:
				ink[index] = level
	pass


## LifeField.update with driveSpotTargets folded in: eased per-blob glow and the breathing boost.
func update_life(delta: float, time: float) -> void:
	if life == null or ink.size() != INK_FIELD * INK_FIELD:
		return
	var columns := life.columns
	var ids := life.ids
	var intensity := life.intensity
	var cell_ink := life.cell_ink
	var glow := life.glow
	var target := life.target
	var field_index := life.field_index
	var bytes := life.bytes
	var centroids := life.centroids
	var radii := life.radii
	var active := life.active
	target.fill(0.0)
	for active_index in range(active.size()):
		var index := active[active_index]
		var blob := ids[index]
		var level := ink[field_index[index]]
		cell_ink[index] = level
		if level > 0.02 and level > target[blob]:
			target[blob] = level
	var rise := 1.0 - exp(-delta / EASE_IN)
	var fall := 1.0 - exp(-delta / EASE_OUT)
	for blob in range(1, glow.size()):
		var goal := target[blob]
		var current := glow[blob]
		var eased := current + (goal - current) * (rise if goal > current else fall)
		glow[blob] = 0.0 if eased < 0.004 and goal <= 0.0 else eased
	var easing := 1.0 - exp(-delta / FADE)
	# hover breath: the 7.2 strength breathes ±20% at 2 rad/s.
	var strength := (HOVER_STRENGTH * (1.0 + sin(time * 2.0) * 0.2)) * (1.0 + stream_energy * 0.35)
	for active_index in range(active.size()):
		var index := active[active_index]
		var level := intensity[index] + (INK_LEVEL - intensity[index]) * easing
		intensity[index] = level
		var value := level
		var blob := ids[index]
		var blob_glow := glow[blob]
		if blob_glow > 0.004:
			var shape := 1.0 - GLOW_RADIAL * (1.0 - cell_ink[index])
			if radii[blob] > 0.5:
				@warning_ignore("integer_division")
				var cell_y := index / columns
				var distance := Vector2(float(index % columns), float(cell_y)).distance_to(centroids[blob])
				var radial := minf(1.0, distance / radii[blob])
				shape *= 1.0 - HOVER_GLOW_CORE * radial * radial
			value = level * (1.0 + shape * strength * blob_glow)
		bytes[index * 4] = int(clampf(value, 0.0, 1.0) * 255.0)
	pass


func upload_life() -> void:
	if halftone_material == null or life == null:
		return
	if life_image == null or life_image.get_width() != life.columns or life_image.get_height() != life.rows:
		life_image = Image.create_empty(life.columns, life.rows, false, Image.FORMAT_RGBA8)
		life_texture = ImageTexture.create_from_image(life_image)
		halftone_material.set_shader_parameter("life_tex", life_texture)
	life_image.set_data(life.columns, life.rows, false, Image.FORMAT_RGBA8, life.bytes)
	life_texture.update(life_image)
	pass


## Pointer wash: appears where the pointer enters the coat, follows it with an ease, and stays
## under a resting cursor exactly like the site's screen-blended disc.
func step_pointer(delta: float) -> void:
	if not is_inside_tree():
		return
	var local := get_local_mouse_position()
	var inside := Rect2(Vector2.ZERO, screen_size).has_point(local)
	if screen_size.x > 1.0 and (not pointer_seen or local.distance_to(pointer_last) > POINTER_STEP_PX):
		# First sighting is placed, not eased, exactly like the source's `ws.placed` flag.
		pointer_placed = not pointer_seen
		pointer_seen = true
		pointer_last = local
		pointer_position = local / screen_size
		pointer_target = 1.0 if inside else 0.0
	elif not inside:
		pointer_target = 0.0
	follow_pointer(delta)
	pass


## Slides the disc after the cursor and eases its opacity, the source's wash follow / fade.
func follow_pointer(delta: float) -> void:
	if pointer_placed:
		pointer_shown = pointer_position
		pointer_placed = false
	else:
		pointer_shown = pointer_shown.lerp(pointer_position, 1.0 - exp(-delta * WASH_FOLLOW))
	var rate := WASH_FADE_IN if pointer_target > pointer_opacity else WASH_FADE_OUT
	pointer_opacity += (pointer_target - pointer_opacity) * (1.0 - exp(-delta * rate))
	apply_wash_state()
	pass


func apply_wash_state() -> void:
	if wash_material == null:
		return
	wash_material.set_shader_parameter("center", pointer_shown)
	wash_material.set_shader_parameter("strength", clampf(pointer_opacity, 0.0, 1.0))
	pass
