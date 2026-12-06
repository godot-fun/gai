class_name AuroraBoreal
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Aurora Boreal":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/aurora-boreal
##
## One canvas shader paints everything above the ridge: the sky ramp, the twinkling star field, the
## green glow over the horizon and the four folded aurora curtains with their bloom. The ridge and
## the pines on it are CPU drawn above it, three seeded noise silhouettes and a tree every eight
## source pixels, exactly as the source generates them. Because only the sky animates in the sketch,
## the landscape is painted once per seeding and left alone.
##
## Source coordinates are kept everywhere: the sketch composes on a 1080x1920 portrait canvas, so
## [method unit_scale] maps its 1920px height onto the overlay and a wide window simply shows more
## sky and a longer ridge on each side. The aurora's time base is the sketch's frameCount clock at
## 30fps, which streaming and reasoning hurry along.
##
## Sky and ridge paint into one offscreen buffer inside [member composite_viewport], and the finished
## picture is laid over the chat by [member display], whose overlay shader weights the alpha by the
## picture's own brightness: the curtains keep their colour at [constant CURTAIN_OPACITY], while the
## near-black night sky and ridge fall back to [constant NIGHT_OPACITY] so the transcript stays
## readable underneath instead of disappearing behind a dark wash.

const SKY_SHADER: Shader = preload("res://agent/views/visuals/nature/aurora_boreal/AuroraBorealSky.gdshader")
const OVERLAY_SHADER: Shader = preload("res://agent/views/visuals/LandscapeOverlay.gdshader")
const SOURCE_WIDTH := 1080.0
const SOURCE_HEIGHT := 1920.0
const HORIZON := 1500.0 / 1920.0
## A very narrow window still shows this much sky, so the scene never collapses.
const MIN_FRAME_WIDTH := SOURCE_WIDTH * 0.5
## The source samples its three ridge lines every 2 source px.
const RIDGE_STEP := 2.0
## The source's three layered ridges: base line, peak amplitude and noise scale.
const RIDGE_BASE: Array[float] = [HORIZON * SOURCE_HEIGHT + 40.0, HORIZON * SOURCE_HEIGHT + 20.0, HORIZON * SOURCE_HEIGHT]
const RIDGE_AMPLITUDE: Array[float] = [180.0, 220.0, 140.0]
const RIDGE_NOISE_SCALE: Array[float] = [0.004, 0.006, 0.008]
## The source samples one noise field, shifting each ridge by its own HSB brightness times ten.
const RIDGE_NOISE_OFFSET: Array[float] = [80.0, 50.0, 30.0]
## HSB(220, 30, 8), HSB(220, 25, 5) and HSB(220, 20, 3): three dark blue ridges, back to front.
const RIDGE_COLORS: Array[Color] = [
	Color(0.056, 0.064, 0.080),
	Color(0.0375, 0.041667, 0.050),
	Color(0.024, 0.026, 0.030),
]
## HSB(220, 20, 2): the pines are darker than the ridge they stand on.
const TREE_COLOR := Color(0.016, 0.017333, 0.020)
## Pines are planted on the front ridge, one every fourth sample (eight source pixels).
const TREE_SAMPLE_STEP := 4
const TREE_KEEP_CHANCE := 0.55
const TREE_HEIGHT_MIN := 25.0
const TREE_HEIGHT_MAX := 60.0
const TREE_WIDTH_MIN := 0.25
const TREE_WIDTH_MAX := 0.40
const TREE_TRUNK := Vector2(2.0, 4.0)
## FastNoiseLite's fractal output sits compressed around the middle of its range, so stretch it
## back out before the source's 0..1 lerps: p5's noise() fills more of that range.
const NOISE_GAIN := 2.4
## A night scene is dark almost everywhere, so its overlay keeps more of the transparent end than the
## daylight sketches: the curtains and stars stay vivid while the night sky still lets the transcript
## and the toolbar icons behind it through.
const CURTAIN_OPACITY := 0.86
const NIGHT_OPACITY := 0.42
## Brightness at which the overlay is fully [constant NIGHT_OPACITY] and fully [constant CURTAIN_OPACITY].
const NIGHT_LEVEL := 0.02
const CURTAIN_LEVEL := 0.35
## The composited buffer itself is opaque; the display rect weights that alpha by brightness.
const BUFFER_OPACITY := 1.0
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## One pine on the front ridge, in source pixels: a triangle and a stub of trunk.
class Pine extends RefCounted:
	var x := 0.0
	var base_y := 0.0
	var height := 0.0
	var width := 0.0


## The ridge above the shader: three noise silhouettes and the pines standing on the nearest one.
class RidgeLayer extends Control:
	var host: AuroraBoreal

	func _draw() -> void:
		if host != null:
			host.draw_scene(self)
		pass


var composite_viewport: SubViewport
var display: TextureRect
var canvas: ColorRect
var shader_material: ShaderMaterial
var layer: RidgeLayer
var rng := RandomNumberGenerator.new()
var star_seed := 0.0
var ridge_seed := 0
var pine_seed := 0
## The three silhouettes, kept in source coordinates and rebuilt only per seeding or resize.
var ridges: Array[PackedVector2Array] = []
var pines: Array[Pine] = []
## The sketch's frameCount clock (seconds at 30fps), advanced every frame.
var aurora_time := 0.0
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
	# Sky and ridge composite into one opaque buffer, so the shapes never blend against the chat one
	# by one; the display rect then lays the finished picture down at a single alpha.
	composite_viewport = SubViewport.new()
	composite_viewport.name = "AuroraBorealComposite"
	composite_viewport.disable_3d = true
	composite_viewport.transparent_bg = false
	composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite_viewport)

	canvas = ColorRect.new()
	canvas.name = "AuroraBorealSky"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader_material = ShaderMaterial.new()
	shader_material.shader = SKY_SHADER
	canvas.material = shader_material
	composite_viewport.add_child(canvas)

	layer = RidgeLayer.new()
	layer.name = "AuroraBorealRidge"
	layer.host = self
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_viewport.add_child(layer)

	display = TextureRect.new()
	display.name = "AuroraBorealDisplay"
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
	base_material.set_shader_parameter("dark_alpha", NIGHT_OPACITY)
	base_material.set_shader_parameter("bright_alpha", CURTAIN_OPACITY)
	base_material.set_shader_parameter("dark_level", NIGHT_LEVEL)
	base_material.set_shader_parameter("bright_level", CURTAIN_LEVEL)
	return base_material


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	# Streaming and reasoning push the curtains along; the sketch's own pace is the floor.
	aurora_time += frame_delta * (1.0 + response_energy * 0.7 + reasoning_energy * 0.5 + tool_pulse * 0.4)
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	update_dynamic_uniforms()
	pass


func on_agent_start(_session_id: int) -> void:
	aurora_time = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	reseed_scene()
	layout_scene()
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


## A new night sky and a new ridge, standing in for the sketch's per-load random seeding.
func reseed_scene() -> void:
	rng.randomize()
	star_seed = rng.randf_range(0.0, 1000.0)
	ridge_seed = rng.randi()
	pine_seed = rng.randi()
	build_land()
	pass


func on_resized() -> void:
	layout_scene()
	pass


## Every child lives inside the composite viewport, so it needs an explicit size per resize; the
## same seeds then rebuild the same ridge and simply extend it to the new width.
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
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if composite_viewport != null:
		composite_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if should_show else SubViewport.UPDATE_DISABLED
	pass


## Screen pixels per source pixel: the sketch keeps its 1080x1920 proportions.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_HEIGHT


## Visible width in source pixels, widened to [constant MIN_FRAME_WIDTH] on a narrow window.
func frame_source_width() -> float:
	return maxf(size.x / unit_scale(), MIN_FRAME_WIDTH)


func update_static_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("unit_scale", unit_scale())
	shader_material.set_shader_parameter("star_seed", star_seed)
	shader_material.set_shader_parameter("overlay_opacity", BUFFER_OPACITY)
	pass


func update_dynamic_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("aurora_time", aurora_time)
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


## One noise sample in the source's own 0..1 range, stretched back out to fill it.
static func source_noise(noise: FastNoiseLite, x: float) -> float:
	return clampf(0.5 + noise.get_noise_1d(x) * 0.5 * NOISE_GAIN, 0.0, 1.0)


## Rebuilds the three ridges and the pines for the current frame size, in source coordinates.
func build_land() -> void:
	ridges.clear()
	for index in range(RIDGE_BASE.size()):
		ridges.append(build_ridge(index))
	build_pines()
	if layer != null:
		layer.queue_redraw()
	pass


func build_ridge(index: int) -> PackedVector2Array:
	# One noise field for all three ridges, sampled at x * scale + offset exactly like the sketch.
	var noise := FastNoiseLite.new()
	noise.seed = ridge_seed
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 1.0
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.5
	noise.fractal_lacunarity = 2.0
	var frame_width := frame_source_width()
	var points := PackedVector2Array()
	var x := 0.0
	while x <= frame_width:
		var height := source_noise(noise, x * RIDGE_NOISE_SCALE[index] + RIDGE_NOISE_OFFSET[index]) * RIDGE_AMPLITUDE[index]
		points.append(Vector2(x, RIDGE_BASE[index] - height))
		x += RIDGE_STEP
	return points


## The pines stand on the front ridge, one every fourth sample, a little over half of them kept.
func build_pines() -> void:
	pines.clear()
	if ridges.is_empty():
		return
	var front := ridges[ridges.size() - 1]
	var pine_rng := RandomNumberGenerator.new()
	pine_rng.seed = pine_seed
	for index in range(front.size()):
		if index % TREE_SAMPLE_STEP != 0:
			continue
		if pine_rng.randf() > TREE_KEEP_CHANCE:
			continue
		var pine := Pine.new()
		pine.x = front[index].x
		pine.base_y = front[index].y
		pine.height = pine_rng.randf_range(TREE_HEIGHT_MIN, TREE_HEIGHT_MAX)
		pine.width = pine.height * pine_rng.randf_range(TREE_WIDTH_MIN, TREE_WIDTH_MAX)
		pines.append(pine)
	pass


## Source draw order: the three ridges back to front, then the pines on the nearest one.
func draw_scene(target: CanvasItem) -> void:
	draw_ridges(target)
	draw_pines(target)
	pass


func draw_ridges(target: CanvasItem) -> void:
	var unit := unit_scale()
	for index in range(ridges.size()):
		var points := PackedVector2Array()
		for point: Vector2 in ridges[index]:
			points.append(point * unit)
		points.append(Vector2(size.x, size.y))
		points.append(Vector2(0.0, size.y))
		target.draw_colored_polygon(points, RIDGE_COLORS[index])
	pass


func draw_pines(target: CanvasItem) -> void:
	var unit := unit_scale()
	for pine: Pine in pines:
		var apex := Vector2(pine.x * unit, (pine.base_y - pine.height) * unit)
		var base := Vector2(pine.x * unit, pine.base_y * unit)
		var half_width := pine.width * 0.5 * unit
		target.draw_colored_polygon(PackedVector2Array([
			apex,
			base - Vector2(half_width, 0.0),
			base + Vector2(half_width, 0.0)]), TREE_COLOR)
		target.draw_rect(Rect2(base.x - TREE_TRUNK.x * 0.5 * unit, base.y, TREE_TRUNK.x * unit, TREE_TRUNK.y * unit), TREE_COLOR)
	pass
