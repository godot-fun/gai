class_name GoldenDawn
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Golden Dawn":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/golden-dawn
##
## One canvas shader paints the four-stop sky ramp with its two noise bands, the gold pooled on
## the horizon and the morning star with its halo. The land is CPU drawn above it - the mountain
## silhouette, the foreground ridge, the pines, the cabin with its smoking chimney and the birds -
## so the chimney can breathe, the window can flicker like a hearth and the whole scene can
## regenerate per run, like the source's "Regenerate" button. The sketch's stepped edge vignette is
## dropped: this is a full-window overlay, not a framed picture, and a dark ring around the edges
## would bury the sidebar and the toolbar icons.
##
## Source coordinates are kept everywhere: the sketch composes on an 800x800 square, so
## [method unit_scale] maps its 800px height onto the overlay and a wide window simply shows more
## sky, more mountain and more trees on each side.
##
## Sky and land paint into one offscreen buffer inside [member composite_viewport], and the
## finished picture is laid over the chat by [member display], whose overlay shader weights the
## alpha by the picture's own brightness: the sky keeps its colour at [constant SKY_OPACITY], while
## the near-black ridge and foreground fall back to [constant LAND_OPACITY] so the transcript stays
## readable underneath instead of disappearing behind a dark wash.

const SKY_SHADER: Shader = preload("res://agent/views/visuals/nature/golden_dawn/GoldenDawnSky.gdshader")
const OVERLAY_SHADER: Shader = preload("res://agent/views/visuals/LandscapeOverlay.gdshader")
const SOURCE_SIZE := 800.0
const HORIZON := 0.58
const TERRAIN := 0.74
## A very narrow window still shows this much landscape, so the scene never collapses.
const MIN_FRAME_WIDTH := SOURCE_SIZE * 0.5
## Mountain ridge: sampled every 2 source px off the source's seeded noise line.
const MOUNTAIN_STEP := 2.0
const MOUNTAIN_PEAK_MIN := SOURCE_SIZE * 0.08
const MOUNTAIN_PEAK_MAX := SOURCE_SIZE * 0.28
## FastNoiseLite's fractal output sits compressed around the middle of its range, so stretch it
## back out before the source's 0..1 lerps: p5's noise() fills more of that range.
const NOISE_GAIN := 2.4
## The foreground ridge the source calls xPoints, with its jittered base line.
const RIDGE_X_POINTS: Array[float] = [0.08, 0.20, 0.35, 0.50, 0.65, 0.78, 0.90]
const RIDGE_BASE_TOP := 0.848
const RIDGE_BASE_BOTTOM := 0.840
const RIDGE_JITTER := 0.030
const RIDGE_LEFT_SHOULDER := 0.90
const RIDGE_RIGHT_SHOULDER := 0.872
## The source paints the foreground gradient one row at a time; this many bands read the same.
const FOREGROUND_BANDS := 52
## Pines: 4..7 of them, 0.09..0.17 of the frame tall, split either side of the cabin.
const PINE_MIN_COUNT := 4
const PINE_MAX_COUNT := 8
const PINE_HEIGHT_MIN := SOURCE_SIZE * 0.09
const PINE_HEIGHT_MAX := SOURCE_SIZE * 0.17
const PINE_WIDTH_RATIO := 0.35
const PINE_CLAMP := 0.04
## The cabin, in absolute source pixels, exactly as the source draws it.
const CABIN_BODY_WIDTH := 72.0
const CABIN_BODY_HEIGHT := 40.0
const CABIN_ROOF_HEIGHT := 28.0
const CABIN_ROOF_OVERHANG := 9.0
const CHIMNEY_WIDTH := 9.0
const CHIMNEY_HEIGHT := 22.0
const CHIMNEY_ROOF_FRACTION := 0.55
const WINDOW_BLOOM_SIZE := Vector2(26.0, 20.0)
const WINDOW_BLOOM_OFFSET := Vector2(-13.0, -0.62)
const WINDOW_LIGHT_SIZE := Vector2(18.0, 15.0)
const WINDOW_LIGHT_OFFSET := Vector2(-9.0, -0.58)
## Birds: 4..8 of them across the upper sky, drawn as the source's five-point wing stroke.
const BIRD_MIN_COUNT := 4
const BIRD_MAX_COUNT := 9
const BIRD_X_RANGE := Vector2(0.08, 0.82)
const BIRD_Y_RANGE := Vector2(0.08, 0.44)
const BIRD_SIZE_RANGE := Vector2(2.5, 7.5)
## How far outside the frame a bird travels before it wraps to the other side (fraction of width).
const BIRD_MARGIN := 0.06
## One full chimney smoke cycle, in seconds: the wisps climb and fade, then start again.
const SMOKE_LOOP_SECONDS := 3.4
const SMOKE_RISE := 22.0
const SMOKE_SWAY := 1.6
const SMOKE_SEGMENTS := 10
## The finished painting is laid over the chat through one alpha that follows its own brightness, so
## the sky keeps its colour while the near-black ridge and foreground stay see-through and the
## transcript, the toolbar icons and the sidebar behind them remain readable.
const SKY_OPACITY := 0.76
const LAND_OPACITY := 0.34
## Brightness at which the overlay is fully [constant LAND_OPACITY] and fully [constant SKY_OPACITY].
const LAND_LEVEL := 0.02
const SKY_LEVEL := 0.30
## The composited buffer itself is opaque; the display rect weights that alpha by brightness.
const BUFFER_OPACITY := 1.0
const MOUNTAIN_COLOR := Color(16.0 / 255.0, 8.0 / 255.0, 24.0 / 255.0)
const RIDGE_COLOR := Color(18.0 / 255.0, 8.0 / 255.0, 22.0 / 255.0)
const PINE_COLOR := Color(28.0 / 255.0, 14.0 / 255.0, 36.0 / 255.0)
const CABIN_COLOR := Color(42.0 / 255.0, 24.0 / 255.0, 54.0 / 255.0)
const BIRD_COLOR := Color(10.0 / 255.0, 5.0 / 255.0, 8.0 / 255.0)
const SMOKE_COLOR := Color(196.0 / 255.0, 140.0 / 255.0, 64.0 / 255.0, 90.0 / 255.0)
const WINDOW_BLOOM_COLOR := Color(255.0 / 255.0, 200.0 / 255.0, 80.0 / 255.0, 40.0 / 255.0)
const WINDOW_LIGHT_COLOR := Color(255.0 / 255.0, 210.0 / 255.0, 100.0 / 255.0, 220.0 / 255.0)
const FOREGROUND_TOP := Color(22.0 / 255.0, 10.0 / 255.0, 24.0 / 255.0)
const FOREGROUND_BOTTOM := Color(12.0 / 255.0, 6.0 / 255.0, 16.0 / 255.0)
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## One pine, planted in source pixels: a trunk-less stack of three narrowing tiers.
class Pine extends RefCounted:
	var x := 0.0
	var base_y := 0.0
	var height := 0.0


## One bird: the source's five-point wing stroke, with the phase animated so the wings beat.
class Bird extends RefCounted:
	## x as a fraction of the frame width, y in source pixels.
	var position := Vector2.ZERO
	var size := 4.0
	var phase := 0.0
	var direction := 1.0
	## Fraction of the render width crossed per second.
	var speed := 0.0
	## Wing-beat frequency in Hz, kept slow so the bird glides rather than flutters.
	var flap_rate := 0.45


## The land above the shader: mountains, foreground, pines, cabin and birds.
class LandscapeLayer extends Control:
	var host: GoldenDawn

	func _draw() -> void:
		if host != null:
			host.draw_scene(self)
		pass


var composite_viewport: SubViewport
var display: TextureRect
var canvas: ColorRect
var shader_material: ShaderMaterial
var layer: LandscapeLayer
var mountain_noise := FastNoiseLite.new()
var terrain_noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
var sky_seed := 0.0
var mountain_seed := 0
var terrain_seed := 0
var pine_seed := 0
var bird_seed := 0
## Cabin and star placement kept as fractions of the frame, so a resize keeps them in place.
var cabin_fraction := 0.5
var star_fraction := 0.28
var star_height_fraction := 0.14
var mountains: PackedVector2Array
var ridge: PackedVector2Array
var pines: Array[Pine] = []
var birds: Array[Bird] = []
var elapsed := 0.0
var smoke_time := 0.0
var response_energy := 0.0
var reasoning_energy := 0.0
var tool_pulse := 0.0
var success_pulse := 0.0
var failure_pulse := 0.0
var target_response_energy := 0.0
var target_reasoning_energy := 0.0
var target_tool_pulse := 0.0
var target_success_pulse := 0.0
var target_failure_pulse := 0.0


func _ready() -> void:
	super._ready()
	# Sky and land composite into one opaque buffer, so the shapes never blend against the chat one
	# by one; the display rect then lays the finished picture down at a single alpha.
	composite_viewport = SubViewport.new()
	composite_viewport.name = "GoldenDawnComposite"
	composite_viewport.disable_3d = true
	composite_viewport.transparent_bg = false
	composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite_viewport)

	canvas = ColorRect.new()
	canvas.name = "GoldenDawnSky"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader_material = ShaderMaterial.new()
	shader_material.shader = SKY_SHADER
	canvas.material = shader_material
	composite_viewport.add_child(canvas)

	layer = LandscapeLayer.new()
	layer.name = "GoldenDawnLandscape"
	layer.host = self
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_viewport.add_child(layer)

	display = TextureRect.new()
	display.name = "GoldenDawnDisplay"
	display.texture = composite_viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display.material = create_overlay_material()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(display)

	resized.connect(on_resized)
	reseed_scene()
	layout_scene()
	pass


## The display shader that weights the painting's alpha by its own brightness.
func create_overlay_material() -> ShaderMaterial:
	var base_material := ShaderMaterial.new()
	base_material.shader = OVERLAY_SHADER
	base_material.set_shader_parameter("dark_alpha", LAND_OPACITY)
	base_material.set_shader_parameter("bright_alpha", SKY_OPACITY)
	base_material.set_shader_parameter("dark_level", LAND_LEVEL)
	base_material.set_shader_parameter("bright_level", SKY_LEVEL)
	return base_material


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	# Streaming hurries the chimney along; an idle run smokes at the source's own pace.
	smoke_time = fmod(smoke_time + frame_delta * (1.0 + response_energy * 0.9) / SMOKE_LOOP_SECONDS, 1.0)
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	step_birds(frame_delta)
	update_dynamic_uniforms()
	if layer != null:
		layer.queue_redraw()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	smoke_time = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	reseed_scene()
	update_static_uniforms()
	update_dynamic_uniforms()
	if layer != null:
		layer.queue_redraw()
	pass


func on_turn_start(_session_id: int) -> void:
	target_reasoning_energy = maxf(target_reasoning_energy, 0.30)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 90.0, 0.05, 0.30)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse, 1.0)
	else:
		target_response_energy = minf(target_response_energy + impulse, 1.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_success_pulse = maxf(target_success_pulse, 0.42)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	target_tool_pulse = 1.0
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		target_failure_pulse = 1.0
	else:
		target_success_pulse = 1.0
	pass


## A whole new dawn: sky noise, mountain line, ridge, pines, birds, cabin and star all reseed.
func reseed_scene() -> void:
	rng.randomize()
	sky_seed = rng.randf_range(0.0, 1000.0)
	mountain_seed = rng.randi()
	terrain_seed = rng.randi()
	pine_seed = rng.randi()
	bird_seed = rng.randi()
	cabin_fraction = rng.randf_range(0.38, 0.62)
	star_fraction = rng.randf_range(0.12, 0.45)
	star_height_fraction = rng.randf_range(0.06, 0.22)
	build_noise()
	reseed_birds()
	build_land()
	pass


## The source's two noise fields: the mountain line and the foreground ridge jitter.
func build_noise() -> void:
	mountain_noise.seed = mountain_seed
	mountain_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	# p5 samples noise(mountainSeed + x * 0.004), so one noise unit spans 250 source px.
	mountain_noise.frequency = 0.004
	mountain_noise.fractal_octaves = 4
	mountain_noise.fractal_gain = 0.5
	mountain_noise.fractal_lacunarity = 2.0
	terrain_noise.seed = terrain_seed
	terrain_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	terrain_noise.frequency = 1.0
	terrain_noise.fractal_octaves = 3
	terrain_noise.fractal_gain = 0.5
	terrain_noise.fractal_lacunarity = 2.0
	pass


func reseed_birds() -> void:
	birds.clear()
	var bird_rng := RandomNumberGenerator.new()
	bird_rng.seed = bird_seed
	var count := bird_rng.randi_range(BIRD_MIN_COUNT, BIRD_MAX_COUNT - 1)
	for _index in range(count):
		var bird := Bird.new()
		bird.position.x = bird_rng.randf_range(BIRD_X_RANGE.x, BIRD_X_RANGE.y)
		bird.position.y = bird_rng.randf_range(BIRD_Y_RANGE.x, BIRD_Y_RANGE.y) * SOURCE_SIZE
		bird.size = bird_rng.randf_range(BIRD_SIZE_RANGE.x, BIRD_SIZE_RANGE.y)
		bird.phase = bird_rng.randf_range(0.0, TAU)
		bird.direction = -1.0 if bird_rng.randf() < 0.5 else 1.0
		bird.speed = bird_rng.randf_range(0.0025, 0.0060)
		bird.flap_rate = bird_rng.randf_range(0.30, 0.55)
		birds.append(bird)
	pass


func on_resized() -> void:
	layout_scene()
	pass


## Every child lives inside the composite viewport, so it needs an explicit size per resize; the
## same seeds then rebuild the same landscape and simply extend it to the new width.
func layout_scene() -> void:
	if composite_viewport == null:
		return
	var view := size.max(Vector2.ONE)
	var viewport_size := Vector2i(maxi(roundi(view.x), 1), maxi(roundi(view.y), 1))
	if composite_viewport.size != viewport_size:
		composite_viewport.size = viewport_size
	for child: Control in [canvas, layer]:
		child.position = Vector2.ZERO
		child.size = Vector2(viewport_size)
	build_land()
	if layer != null:
		layer.queue_redraw()
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if composite_viewport != null:
		composite_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if should_show else SubViewport.UPDATE_DISABLED
	pass


## Screen pixels per source pixel: the painting keeps the source's 800x800 proportions.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_SIZE


## Visible width in source pixels, widened to [constant MIN_FRAME_WIDTH] on a narrow window.
func frame_source_width() -> float:
	return maxf(size.x / unit_scale(), MIN_FRAME_WIDTH)


func cabin_center_x() -> float:
	return cabin_fraction * frame_source_width()


func update_static_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("unit_scale", unit_scale())
	shader_material.set_shader_parameter("sky_seed", sky_seed)
	shader_material.set_shader_parameter("star_center", Vector2(star_fraction, star_height_fraction))
	shader_material.set_shader_parameter("overlay_opacity", BUFFER_OPACITY)
	pass


func update_dynamic_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("elapsed", elapsed)
	shader_material.set_shader_parameter("response_energy", response_energy)
	shader_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	shader_material.set_shader_parameter("tool_pulse", tool_pulse)
	shader_material.set_shader_parameter("success_pulse", success_pulse)
	shader_material.set_shader_parameter("failure_pulse", failure_pulse)
	pass


func decay_targets(delta: float) -> void:
	target_response_energy = move_toward(target_response_energy, 0.0, delta * ENERGY_DECAY)
	target_reasoning_energy = move_toward(target_reasoning_energy, 0.0, delta * REASONING_DECAY)
	target_tool_pulse = move_toward(target_tool_pulse, 0.0, delta * PULSE_DECAY)
	target_success_pulse = move_toward(target_success_pulse, 0.0, delta * PULSE_DECAY)
	target_failure_pulse = move_toward(target_failure_pulse, 0.0, delta * PULSE_DECAY)
	pass


func reset_targets() -> void:
	target_response_energy = 0.0
	target_reasoning_energy = 0.0
	target_tool_pulse = 0.0
	target_success_pulse = 0.0
	target_failure_pulse = 0.0
	pass


static func smooth_energy(current: float, target: float, delta: float, rise_speed: float, fall_speed: float) -> float:
	var speed := rise_speed if target > current else fall_speed
	return lerpf(current, target, 1.0 - exp(-speed * delta))


## Rebuilds every seeded shape for the current frame size, in source coordinates.
func build_land() -> void:
	build_mountains()
	build_ridge()
	build_pines()
	pass


## One noise sample in the source's own 0..1 range, stretched back out to fill it.
static func source_noise(noise: FastNoiseLite, x: float) -> float:
	return clampf(0.5 + noise.get_noise_1d(x) * 0.5 * NOISE_GAIN, 0.0, 1.0)


## The mountain line: the source samples its noise every 2 px into a lerp of two peak heights.
func build_mountains() -> void:
	var frame_width := frame_source_width()
	mountains = PackedVector2Array()
	var x := 0.0
	while x <= frame_width:
		var peak_height := lerpf(MOUNTAIN_PEAK_MIN, MOUNTAIN_PEAK_MAX, source_noise(mountain_noise, x))
		mountains.append(Vector2(x, HORIZON * SOURCE_SIZE - peak_height))
		x += MOUNTAIN_STEP
	pass


## The foreground ridge: seven jittered points between two shoulders.
func build_ridge() -> void:
	var frame_width := frame_source_width()
	ridge = PackedVector2Array()
	for index in range(RIDGE_X_POINTS.size()):
		var pos := RIDGE_X_POINTS[index]
		var base := lerpf(RIDGE_BASE_TOP, RIDGE_BASE_BOTTOM, pos)
		var jitter := source_noise(terrain_noise, float(index) * 0.5) * RIDGE_JITTER - RIDGE_JITTER * 0.5
		ridge.append(Vector2(pos * frame_width, (base + jitter) * SOURCE_SIZE))
	pass


## The pines cluster either side of the cabin, exactly in the source's two x windows.
func build_pines() -> void:
	var pine_rng := RandomNumberGenerator.new()
	pine_rng.seed = pine_seed
	pines.clear()
	var frame_width := frame_source_width()
	var ground_y := TERRAIN * SOURCE_SIZE
	var cabin_x := cabin_center_x()
	var count := pine_rng.randi_range(PINE_MIN_COUNT, PINE_MAX_COUNT - 1)
	var half := int(floor(count * 0.5))
	for index in range(count):
		var pine := Pine.new()
		pine.height = pine_rng.randf_range(PINE_HEIGHT_MIN, PINE_HEIGHT_MAX)
		var x := 0.0
		if index < half:
			x = pine_rng.randf_range(cabin_x - frame_width * 0.40, cabin_x - frame_width * 0.09)
		else:
			x = pine_rng.randf_range(cabin_x + frame_width * 0.08, cabin_x + frame_width * 0.36)
		pine.x = clampf(x, frame_width * PINE_CLAMP, frame_width * (1.0 - PINE_CLAMP))
		pine.base_y = ground_y
		pines.append(pine)
	pass


func step_birds(delta: float) -> void:
	# A gentle glide: streaming only quickens the wing beat by a third, never into a flutter.
	var quickening := 1.0 + response_energy * 0.35
	for bird: Bird in birds:
		bird.phase += delta * TAU * bird.flap_rate * quickening
		bird.position.x += bird.direction * bird.speed * delta
		# Wrap only once the bird has left the frame; wrapping earlier would teleport it mid-sky.
		if bird.position.x < -BIRD_MARGIN:
			bird.position.x = 1.0 + BIRD_MARGIN
		elif bird.position.x > 1.0 + BIRD_MARGIN:
			bird.position.x = -BIRD_MARGIN
	pass


## Source draw order: mountains, foreground gradient, ridge, pines, cabin, then the birds.
func draw_scene(target: CanvasItem) -> void:
	draw_mountains(target)
	draw_foreground(target)
	draw_ridge(target)
	draw_pines(target)
	draw_cabin(target)
	draw_birds(target)
	pass


func draw_mountains(target: CanvasItem) -> void:
	var unit := unit_scale()
	var points := PackedVector2Array()
	points.append(Vector2(0.0, size.y))
	for point: Vector2 in mountains:
		points.append(point * unit)
	points.append(Vector2(size.x, size.y))
	target.draw_colored_polygon(points, MOUNTAIN_COLOR)
	pass


## The source paints lerp(22,12), lerp(10,6), lerp(24,16) over the foreground band, row by row.
func draw_foreground(target: CanvasItem) -> void:
	var top := TERRAIN * SOURCE_SIZE * unit_scale()
	var band_height := maxf(size.y - top, 0.0) / float(FOREGROUND_BANDS)
	if band_height <= 0.0:
		return
	for index in range(FOREGROUND_BANDS):
		var pos := (float(index) + 0.5) / float(FOREGROUND_BANDS)
		target.draw_rect(Rect2(0.0, top + float(index) * band_height, size.x, band_height + 1.0),
			FOREGROUND_TOP.lerp(FOREGROUND_BOTTOM, pos))
	pass


func draw_ridge(target: CanvasItem) -> void:
	var unit := unit_scale()
	var points := PackedVector2Array()
	points.append(Vector2(0.0, size.y))
	points.append(Vector2(0.0, RIDGE_LEFT_SHOULDER * SOURCE_SIZE * unit))
	for point: Vector2 in ridge:
		points.append(point * unit)
	points.append(Vector2(size.x, RIDGE_RIGHT_SHOULDER * SOURCE_SIZE * unit))
	points.append(Vector2(size.x, size.y))
	target.draw_colored_polygon(points, RIDGE_COLOR)
	pass


func draw_pines(target: CanvasItem) -> void:
	var unit := unit_scale()
	for pine: Pine in pines:
		draw_pine(target, pine.x * unit, pine.base_y * unit, pine.height * unit)
	pass


## Three tiers, each narrower and higher, exactly like the source's drawPineTree().
func draw_pine(target: CanvasItem, x: float, base_y: float, height: float) -> void:
	var half_width := height * PINE_WIDTH_RATIO
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(x, base_y - height),
		Vector2(x - half_width, base_y),
		Vector2(x + half_width, base_y)]), PINE_COLOR)
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(x, base_y - height * 0.60),
		Vector2(x - half_width * 0.72, base_y - height * 0.24),
		Vector2(x + half_width * 0.72, base_y - height * 0.24)]), PINE_COLOR)
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(x, base_y - height * 0.28),
		Vector2(x - half_width * 0.44, base_y - height * 0.52),
		Vector2(x + half_width * 0.44, base_y - height * 0.52)]), PINE_COLOR)
	pass


func draw_cabin(target: CanvasItem) -> void:
	var unit := unit_scale()
	var center_x := cabin_center_x() * unit
	var ground_y := TERRAIN * SOURCE_SIZE * unit
	var body_width := CABIN_BODY_WIDTH * unit
	var body_height := CABIN_BODY_HEIGHT * unit
	var roof_height := CABIN_ROOF_HEIGHT * unit
	var overhang := CABIN_ROOF_OVERHANG * unit
	# Body.
	target.draw_rect(Rect2(center_x - body_width * 0.5, ground_y - body_height, body_width, body_height), CABIN_COLOR)
	# Roof, wider than the body.
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(center_x - body_width * 0.5 - overhang, ground_y - body_height),
		Vector2(center_x + body_width * 0.5 + overhang, ground_y - body_height),
		Vector2(center_x, ground_y - body_height - roof_height)]), CABIN_COLOR)
	# Chimney.
	var chimney_x := center_x + body_width * 0.25
	var chimney_top_y := ground_y - body_height - roof_height * CHIMNEY_ROOF_FRACTION
	target.draw_rect(Rect2(chimney_x, chimney_top_y, CHIMNEY_WIDTH * unit, CHIMNEY_HEIGHT * unit), CABIN_COLOR)
	draw_window(target, center_x, ground_y, body_height, unit)
	draw_smoke(target, Vector2(chimney_x + CHIMNEY_WIDTH * 0.5 * unit, chimney_top_y), unit)
	pass


## The window is the cabin's only light: tool work and a finished reply are the hearth flaring up.
func window_brightness() -> float:
	var lift := clampf(1.0 + tool_pulse * 0.35 + success_pulse * 0.40 - failure_pulse * 0.50, 0.0, 2.0)
	var flicker := 0.92 + 0.08 * sin(elapsed * 2.3)
	return lift * flicker


func draw_window(target: CanvasItem, center_x: float, ground_y: float, body_height: float, unit: float) -> void:
	var brightness := window_brightness()
	var bloom := Color(WINDOW_BLOOM_COLOR, clampf(WINDOW_BLOOM_COLOR.a * brightness, 0.0, 1.0))
	var light := Color(WINDOW_LIGHT_COLOR, clampf(WINDOW_LIGHT_COLOR.a * brightness, 0.0, 1.0))
	target.draw_rect(Rect2(
		center_x + WINDOW_BLOOM_OFFSET.x * unit,
		ground_y + WINDOW_BLOOM_OFFSET.y * body_height,
		WINDOW_BLOOM_SIZE.x * unit,
		WINDOW_BLOOM_SIZE.y * unit), bloom)
	target.draw_rect(Rect2(
		center_x + WINDOW_LIGHT_OFFSET.x * unit,
		ground_y + WINDOW_LIGHT_OFFSET.y * body_height,
		WINDOW_LIGHT_SIZE.x * unit,
		WINDOW_LIGHT_SIZE.y * unit), light)
	pass


## Two wisps climbing off the chimney: the source's static curves, driven up and swayed by time.
func draw_smoke(target: CanvasItem, origin: Vector2, unit: float) -> void:
	var rise := smoke_time * SMOKE_RISE * unit
	var fade := sin(PI * smoke_time)
	if fade <= 0.0:
		return
	var sway := sin(elapsed * 0.8 + smoke_time * PI) * SMOKE_SWAY * (0.4 + smoke_time)
	var color := Color(SMOKE_COLOR, SMOKE_COLOR.a * fade)
	var width := maxf(1.0, 1.6 * unit)
	var head := origin - Vector2(0.0, rise) + Vector2(sway, 0.0) * unit
	var first := PackedVector2Array([
		head,
		head - Vector2(0.0, 7.0) * unit,
		head + Vector2(6.0, -15.0) * unit,
		head + Vector2(3.0, -24.0) * unit,
		head + Vector2(-4.0, -32.0) * unit])
	target.draw_polyline(curve_points(first, SMOKE_SEGMENTS), color, width, true)
	var second := PackedVector2Array([
		head + Vector2(1.0, 1.0) * unit,
		head + Vector2(-4.0, -7.0) * unit,
		head + Vector2(-7.0, -16.0) * unit,
		head + Vector2(-3.0, -24.0) * unit])
	target.draw_polyline(curve_points(second, SMOKE_SEGMENTS), Color(color, color.a * 0.7), width, true)
	pass


## p5's curveVertex() splines through the interior control points, with the outer entries only
## steering the tangents, so sampling it here keeps the wisps as curved as the source's.
static func curve_points(control: PackedVector2Array, samples_per_span: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	if control.size() < 4:
		return control
	for index in range(1, control.size() - 2):
		for step in range(samples_per_span):
			var t := float(step) / float(samples_per_span)
			points.append(catmull_rom_point(control[index - 1], control[index], control[index + 1], control[index + 2], t))
	points.append(control[control.size() - 2])
	return points


static func catmull_rom_point(previous: Vector2, start: Vector2, end: Vector2, following: Vector2, t: float) -> Vector2:
	var squared := t * t
	var cubed := squared * t
	return 0.5 * (
		(2.0 * start)
		+ (end - previous) * t
		+ (2.0 * previous - 5.0 * start + 4.0 * end - following) * squared
		+ (3.0 * start - previous - 3.0 * end + following) * cubed)


func draw_birds(target: CanvasItem) -> void:
	var unit := unit_scale()
	for bird: Bird in birds:
		var flap := sin(bird.phase) * bird.size * 0.55
		var center := Vector2(bird.position.x * size.x, bird.position.y * unit)
		var points := PackedVector2Array([
			center + Vector2(-bird.size * 1.1, flap * 0.35) * unit,
			center + Vector2(-bird.size * 0.38, -flap * 0.88) * unit,
			center + Vector2(0.0, flap * 0.10) * unit,
			center + Vector2(bird.size * 0.38, -flap * 0.88) * unit,
			center + Vector2(bird.size * 1.1, flap * 0.35) * unit])
		target.draw_polyline(points, BIRD_COLOR, maxf(0.8, bird.size * 0.18) * unit, true)
	pass
