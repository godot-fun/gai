class_name GoldenTrumpetTree
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Ipê no Cerrado":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/ipe-no-cerrado
##
## The dusk sky, horizon glow and mauve earth run in one canvas shader. The recursive ipê crown,
## its several thousand blossom puffs, the termite mounds, dry grass and settled petals are drawn
## once per night into an offscreen [SubViewport], because redrawing that crown every frame would
## cost thousands of canvas commands. Only the petals still drifting down and the birds animate on
## top. Every run grows a different tree, like the source's "Regenerate". The source's stepped edge
## vignette is dropped: this is a full-window overlay, not a framed picture.

const SKY_SHADER: Shader = preload("res://agent/views/visuals/nature/golden_trumpet_tree/GoldenTrumpetTreeSky.gdshader")
## The source composes on an 800x800 canvas with the horizon at 0.74 of its height.
const SOURCE_SIZE := 800.0
const HORIZON := 0.74
## The trunk's foot sits at 0.855 of the canvas in the source.
const TRUNK_BASE_Y := 0.855
const GROUND_PETAL_Y := 0.86
## The whole scene is composited into one buffer. The display rect weights its alpha by brightness,
## so the warm sky stays vivid while the dark ground remains see-through over the transcript.
const OVERLAY_SHADER: Shader = preload("res://agent/views/visuals/LandscapeOverlay.gdshader")
const SKY_OPACITY := 0.76
const LAND_OPACITY := 0.34
## Brightness at which the display is fully [constant LAND_OPACITY] and fully [constant SKY_OPACITY].
const LAND_LEVEL := 0.02
const SKY_LEVEL := 0.30
## The composited buffer itself is opaque; the display shader weights that alpha by brightness.
const BUFFER_OPACITY := 1.0
const TRUNK_WIDTH := 15.0
const CROWN_DEPTH := 6
const BIRD_COLOR := Color(50.0 / 255.0, 22.0 / 255.0, 42.0 / 255.0)
## How far outside the frame a bird travels before it wraps to the other side (fraction of width).
const BIRD_MARGIN := 0.08
const BARK_COLOR := Color(24.0 / 255.0, 9.0 / 255.0, 15.0 / 255.0)
const CONTOUR_COLOR := Color(38.0 / 255.0, 15.0 / 255.0, 24.0 / 255.0)
const GRASS_COLOR := Color(30.0 / 255.0, 12.0 / 255.0, 19.0 / 255.0)
const MOUND_COLOR := Color(52.0 / 255.0, 22.0 / 255.0, 32.0 / 255.0)
const BLOSSOM_COLOR := Color(248.0 / 255.0, 176.0 / 255.0, 28.0 / 255.0)
const BLOSSOM_HIGHLIGHT_COLOR := Color(255.0 / 255.0, 216.0 / 255.0, 84.0 / 255.0)
const AURA_COLOR := Color(255.0 / 255.0, 190.0 / 255.0, 60.0 / 255.0)
const PETAL_COLOR := Color(246.0 / 255.0, 178.0 / 255.0, 40.0 / 255.0)
const SETTLED_PETAL_COLOR := Color(232.0 / 255.0, 160.0 / 255.0, 36.0 / 255.0)
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## One limb segment in source pixels, offset from the trunk's foot.
class Branch extends RefCounted:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var width := 1.0


## A crown node that carries blossom clusters. [member scale] follows the source's size roll.
class Blossom extends RefCounted:
	var position := Vector2.ZERO
	var scale := 1.0


## A single blossom puff: one body circle plus its sunlit highlight.
class Puff extends RefCounted:
	var position := Vector2.ZERO
	var size := 6.0


## A petal, either drifting down or already settled on the ground.
class Petal extends RefCounted:
	var offset := Vector2.ZERO
	var size := 4.0
	var rotation := 0.0
	var alpha := 1.0
	var phase := 0.0
	var speed := 16.0
	var spin := 0.0
	var drift := 8.0


## A distant bird: a five-point wing stroke that glides slowly across the sky. The source paints
## them as still silhouettes, so the wing beat stays calm instead of fluttering.
class Bird extends RefCounted:
	var position := Vector2.ZERO
	var size := 4.0
	var phase := 0.0
	var direction := 1.0
	## Fraction of the render width crossed per second.
	var speed := 0.0
	## Wing-beat frequency in Hz: one full beat per cycle, kept slow so the bird glides.
	var flap_rate := 0.28
	## Mirror of the wing posture, the source's per-bird random([-1, 1]).
	var wing_sign := 1.0


## The once-per-night painted layer: contour, grass, mounds, tree, blossoms and settled petals.
class BakeLayer extends Control:
	var host: GoldenTrumpetTree

	func _draw() -> void:
		if host != null:
			host.draw_painted_scene(self)
		pass


## Petals and birds, which keep moving while the run is active.
class AnimatedLayer extends Control:
	var host: GoldenTrumpetTree

	func _draw() -> void:
		if host != null:
			host.draw_animated_scene(self)
		pass


var composite_viewport: SubViewport
var display: TextureRect
var sky_canvas: ColorRect
var sky_material: ShaderMaterial
var scene_viewport: SubViewport
var bake_layer: BakeLayer
var static_canvas: TextureRect
var animated_layer: AnimatedLayer
var rng := RandomNumberGenerator.new()
var branches: Array[Branch] = []
var blossoms: Array[Blossom] = []
var puffs: Array[Puff] = []
var mounds: Array[PackedVector4Array] = []
var grass: Array[Vector4] = []
var contour: Array[Vector2] = []
var falling_petals: Array[Petal] = []
var settled_petals: Array[Petal] = []
var birds: Array[Bird] = []
var crown_center := Vector2.ZERO
var tree_xf := 0.36
var ground_petal_offset := 0.0
var sky_seed := 0.0
var elapsed := 0.0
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
	scene_viewport = SubViewport.new()
	scene_viewport.name = "IpeCerradoSceneViewport"
	scene_viewport.disable_3d = true
	scene_viewport.transparent_bg = true
	scene_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(scene_viewport)
	bake_layer = BakeLayer.new()
	bake_layer.name = "IpeCerradoBakeLayer"
	bake_layer.host = self
	bake_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_viewport.add_child(bake_layer)

	static_canvas = TextureRect.new()
	static_canvas.name = "IpeCerradoPaintedCanvas"
	static_canvas.texture = scene_viewport.get_texture()
	static_canvas.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	static_canvas.stretch_mode = TextureRect.STRETCH_SCALE
	static_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	static_canvas.modulate = Color.WHITE
	static_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE

	animated_layer = AnimatedLayer.new()
	animated_layer.name = "IpeCerradoAnimatedLayer"
	animated_layer.host = self
	animated_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE

	composite_viewport = SubViewport.new()
	composite_viewport.name = "IpeCerradoComposite"
	composite_viewport.disable_3d = true
	composite_viewport.transparent_bg = false
	composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite_viewport)

	sky_canvas = ColorRect.new()
	sky_canvas.name = "GoldenTrumpetTreeSkyCanvas"
	sky_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_canvas.material = sky_material
	composite_viewport.add_child(sky_canvas)
	composite_viewport.add_child(static_canvas)
	composite_viewport.add_child(animated_layer)

	display = TextureRect.new()
	display.name = "IpeCerradoDisplay"
	display.texture = composite_viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display.material = create_overlay_material()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(display)

	resized.connect(on_resized)
	reseed_night()
	layout_scene()
	pass


## The display shader reduces alpha for dark earth and tree silhouettes while preserving bright sky colour.
func create_overlay_material() -> ShaderMaterial:
	var overlay_material := ShaderMaterial.new()
	overlay_material.shader = OVERLAY_SHADER
	overlay_material.set_shader_parameter("dark_alpha", LAND_OPACITY)
	overlay_material.set_shader_parameter("bright_alpha", SKY_OPACITY)
	overlay_material.set_shader_parameter("dark_level", LAND_LEVEL)
	overlay_material.set_shader_parameter("bright_level", SKY_LEVEL)
	return overlay_material


func _process(delta: float) -> void:
	if not visible or sky_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	step_petals(frame_delta)
	step_birds(frame_delta)
	update_dynamic_uniforms()
	animated_layer.queue_redraw()
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	var update_mode := SubViewport.UPDATE_ALWAYS if should_show else SubViewport.UPDATE_DISABLED
	if scene_viewport != null:
		scene_viewport.render_target_update_mode = update_mode
	if composite_viewport != null:
		composite_viewport.render_target_update_mode = update_mode
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	reseed_night()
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
	shake_petals()
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		target_failure_pulse = 1.0
	else:
		target_success_pulse = 1.0
	pass


## A new cerrado dusk: sky, tree, mounds, grass, petals and birds all reseed.
func reseed_night() -> void:
	rng.randomize()
	sky_seed = rng.randf_range(0.0, 1000.0)
	tree_xf = rng.randf_range(0.30, 0.42) if rng.randf() < 0.5 else rng.randf_range(0.58, 0.70)
	grow_tree()
	reseed_contour()
	reseed_grass()
	reseed_mounds()
	reseed_petals()
	reseed_birds()
	pass


## Recursive crown growth: every fork kinks hard but never dips below the horizontal.
func grow_tree() -> void:
	branches.clear()
	blossoms.clear()
	puffs.clear()
	var lean := rng.randf_range(-0.14, 0.14)
	var trunk_height := rng.randf_range(140.0, 170.0)
	var kink := Vector2(sin(lean) * trunk_height * 0.55 + rng.randf_range(-8.0, 8.0), -trunk_height * 0.55)
	add_branch(Vector2.ZERO, kink, TRUNK_WIDTH)
	grow_branch(kink, -PI * 0.5 + lean, trunk_height * 0.5, 12.0, CROWN_DEPTH)
	crown_center = Vector2.ZERO
	for blossom: Blossom in blossoms:
		crown_center += blossom.position
	if not blossoms.is_empty():
		crown_center /= float(blossoms.size())
	for blossom: Blossom in blossoms:
		var puff_count := rng.randi_range(5, 8)
		for _index in range(puff_count):
			var angle := rng.randf_range(0.0, TAU)
			var distance := rng.randf_range(2.0, 11.0) * blossom.scale
			var puff := Puff.new()
			puff.position = blossom.position + Vector2(cos(angle) * distance, sin(angle) * distance * 0.85)
			puff.size = rng.randf_range(5.0, 11.0) * blossom.scale
			puffs.append(puff)
	pass


func grow_branch(from: Vector2, angle: float, length: float, width: float, depth: int) -> void:
	var to := from + Vector2.from_angle(angle) * length
	add_branch(from, to, width)
	if depth <= 0 or length < 9.0:
		add_blossom(to, rng.randf_range(0.7, 1.3))
		return
	if depth <= 3:
		add_blossom(to, rng.randf_range(0.5, 0.9))
	var kid_count := 2 if rng.randf() < 0.75 else 3
	for index in range(kid_count):
		var spread := rng.randf_range(0.35, 0.8)
		if index == 1:
			spread = -spread
		elif index == 2:
			spread *= -1.0 if rng.randf() < 0.5 else 1.0
		var kink := rng.randf_range(-0.15, 0.15)
		var child_angle := clampf(angle + spread + kink, -PI * 0.94, -PI * 0.06)
		grow_branch(to, child_angle, length * rng.randf_range(0.62, 0.8), maxf(width * 0.62, 1.2), depth - 1)
	pass


func add_branch(from: Vector2, to: Vector2, width: float) -> void:
	var branch := Branch.new()
	branch.from = from
	branch.to = to
	branch.width = width
	branches.append(branch)
	pass


func add_blossom(pos: Vector2, base_scale: float) -> void:
	var blossom := Blossom.new()
	blossom.position = pos
	blossom.scale = base_scale
	blossoms.append(blossom)
	pass


## Rolling cerrado contour under the horizon, jittered per night.
func reseed_contour() -> void:
	contour.clear()
	contour.append(Vector2(0.0, 1.0))
	contour.append(Vector2(0.0, 0.85))
	var steps: Array[float] = [0.08, 0.20, 0.35, 0.50, 0.65, 0.78, 0.90]
	for contour_position: float in steps:
		contour.append(Vector2(contour_position, 0.82 + rng.randf_range(-0.025, 0.025)))
	contour.append(Vector2(1.0, 0.845))
	contour.append(Vector2(1.0, 1.0))
	pass


func reseed_grass() -> void:
	grass.clear()
	for _index in range(60):
		grass.append(Vector4(rng.randf_range(0.0, 1.0), rng.randf_range(0.80, 0.97), rng.randf_range(4.0, 12.0), rng.randf_range(0.7, 1.3)))
	pass


## Termite mounds: a stack of shrinking, wobbling ellipses, kept clear of the trunk.
func reseed_mounds() -> void:
	mounds.clear()
	var count := rng.randi_range(3, 5)
	for index in range(count):
		var spread := (float(index) + rng.randf_range(0.2, 0.8)) / float(count)
		var x_fraction := lerpf(0.05, 0.95, spread)
		if absf(x_fraction - tree_xf) < 0.12:
			continue
		var mound_width := rng.randf_range(34.0, 70.0)
		var mound_height := rng.randf_range(18.0, 42.0)
		var base_y := 0.83 + rng.randf_range(0.0, 0.06)
		var ellipses := PackedVector4Array()
		for step_index in range(7):
			var t := float(step_index) / 6.0
			var width := mound_width * (1.0 - t * 0.72) * (1.0 + rng.randf_range(0.0, 0.2))
			var center := Vector2(
				x_fraction + rng.randf_range(-3.0, 3.0) / SOURCE_SIZE,
				base_y - mound_height * t / SOURCE_SIZE)
			ellipses.append(Vector4(center.x, center.y, width, mound_height * 0.5))
		mounds.append(ellipses)
	pass


func reseed_petals() -> void:
	falling_petals.clear()
	settled_petals.clear()
	ground_petal_offset = (GROUND_PETAL_Y - TRUNK_BASE_Y) * SOURCE_SIZE
	var count := rng.randi_range(26, 40)
	for _index in range(count):
		var t := rng.randf()
		var petal := Petal.new()
		petal.offset = Vector2(
			crown_center.x + rng.randf_range(-1.0, 1.0) * (60.0 + t * 130.0),
			lerpf(crown_center.y + 40.0, ground_petal_offset + rng.randf_range(-4.0, 18.0), pow(t, 0.8)))
		petal.size = rng.randf_range(2.5, 5.5)
		petal.rotation = rng.randf_range(0.0, TAU)
		petal.alpha = rng.randf_range(150.0, 230.0) / 255.0
		petal.phase = rng.randf_range(0.0, TAU)
		petal.speed = rng.randf_range(9.0, 22.0)
		petal.spin = rng.randf_range(-1.4, 1.4)
		petal.drift = rng.randf_range(4.0, 14.0)
		falling_petals.append(petal)
	for _index in range(46):
		var petal := Petal.new()
		petal.offset = Vector2(
			crown_center.x + gaussian() * 70.0,
			ground_petal_offset + rng.randf_range(-3.0, 26.0))
		petal.size = rng.randf_range(3.0, 6.0)
		petal.alpha = rng.randf_range(90.0, 190.0) / 255.0
		settled_petals.append(petal)
	pass


func reseed_birds() -> void:
	birds.clear()
	var count := rng.randi_range(3, 6)
	for _index in range(count):
		var bird := Bird.new()
		bird.position = Vector2(rng.randf_range(0.10, 0.85), rng.randf_range(0.08, 0.38))
		bird.size = rng.randf_range(2.5, 7.0)
		bird.phase = rng.randf_range(0.0, TAU)
		bird.direction = -1.0 if rng.randf() < 0.5 else 1.0
		bird.speed = rng.randf_range(0.0025, 0.0060)
		bird.flap_rate = rng.randf_range(0.20, 0.35)
		bird.wing_sign = -1.0 if rng.randf() < 0.5 else 1.0
		birds.append(bird)
	pass


## Box-Muller in the source's normal distribution for the petals pooled under the crown.
func gaussian() -> float:
	var u := maxf(rng.randf(), 0.000001)
	var v := rng.randf()
	return sqrt(-2.0 * log(u)) * cos(TAU * v)


func layout_scene() -> void:
	if scene_viewport == null or composite_viewport == null:
		return
	var view := size.max(Vector2.ONE)
	var viewport_size := Vector2i(maxi(roundi(view.x), 1), maxi(roundi(view.y), 1))
	if scene_viewport.size != viewport_size:
		scene_viewport.size = viewport_size
		bake_layer.size = Vector2(viewport_size)
	if composite_viewport.size != viewport_size:
		composite_viewport.size = viewport_size
	for control: Control in [sky_canvas, static_canvas, animated_layer]:
		control.position = Vector2.ZERO
		control.size = Vector2(viewport_size)
	bake_layer.queue_redraw()
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func on_resized() -> void:
	layout_scene()
	pass


## Screen pixels per source pixel; the painting keeps the 800-square proportions.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_SIZE


func tree_origin() -> Vector2:
	return Vector2(tree_xf * size.x, TRUNK_BASE_Y * size.y)


func update_static_uniforms() -> void:
	if sky_material == null:
		return
	sky_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	sky_material.set_shader_parameter("unit_scale", unit_scale())
	sky_material.set_shader_parameter("sky_seed", sky_seed)
	sky_material.set_shader_parameter("overlay_opacity", BUFFER_OPACITY)
	pass


func update_dynamic_uniforms() -> void:
	if sky_material == null:
		return
	sky_material.set_shader_parameter("response_energy", response_energy)
	sky_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	sky_material.set_shader_parameter("success_pulse", success_pulse)
	sky_material.set_shader_parameter("failure_pulse", failure_pulse)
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


## A gust shakes loose a few more petals when a tool starts running.
func shake_petals() -> void:
	for petal: Petal in falling_petals:
		petal.speed += rng.randf_range(2.0, 10.0)
		petal.phase += rng.randf_range(0.0, TAU)
	pass


func step_petals(delta: float) -> void:
	var energy := 1.0 + response_energy * 1.2 + tool_pulse * 0.8
	for petal: Petal in falling_petals:
		petal.offset.y += petal.speed * delta * energy
		petal.phase += delta * 1.4
		petal.rotation += petal.spin * delta
		if petal.offset.y > ground_petal_offset + 22.0:
			petal.offset = Vector2(
				crown_center.x + rng.randf_range(-1.0, 1.0) * 190.0,
				crown_center.y + rng.randf_range(0.0, 40.0))
			petal.speed = rng.randf_range(9.0, 22.0)
	pass


func step_birds(delta: float) -> void:
	# A gentle glide: streaming only quickens the wing beat by a third, never into a flutter.
	var quickening := 1.0 + response_energy * 0.35
	for bird: Bird in birds:
		bird.phase += delta * TAU * bird.flap_rate * quickening
		bird.position.x += bird.direction * bird.speed * delta
		# Wrap only once the bird has left the frame; wrapping inside it would teleport across the sky.
		if bird.position.x < -BIRD_MARGIN:
			bird.position.x = 1.0 + BIRD_MARGIN
		elif bird.position.x > 1.0 + BIRD_MARGIN:
			bird.position.x = -BIRD_MARGIN
	pass


func draw_painted_scene(target: CanvasItem) -> void:
	draw_contour(target)
	draw_grass(target)
	draw_mounds(target)
	draw_tree(target)
	draw_blossoms(target)
	draw_settled_petals(target)
	pass


func draw_animated_scene(target: CanvasItem) -> void:
	draw_falling_petals(target)
	draw_birds(target)
	pass


func draw_contour(target: CanvasItem) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in contour:
		points.append(Vector2(point.x * size.x, point.y * size.y))
	target.draw_colored_polygon(points, CONTOUR_COLOR)
	pass


func draw_grass(target: CanvasItem) -> void:
	var unit := unit_scale()
	for tuft: Vector4 in grass:
		var base := Vector2(tuft.x * size.x, tuft.y * size.y)
		var blade := tuft.z * unit
		for branch_index in range(-2, 3):
			var tip := base + Vector2(float(branch_index) * blade * 0.3, -blade + absf(float(branch_index)) * 1.5)
			target.draw_line(base, tip, GRASS_COLOR, tuft.w * unit, true)
	pass


func draw_mounds(target: CanvasItem) -> void:
	var unit := unit_scale()
	for mound: PackedVector4Array in mounds:
		for ellipse: Vector4 in mound:
			var center := Vector2(ellipse.x * size.x, ellipse.y * size.y)
			target.draw_ellipse(center, ellipse.z * 0.5 * unit, ellipse.w * 0.5 * unit, MOUND_COLOR)
	pass


func draw_tree(target: CanvasItem) -> void:
	var origin := tree_origin()
	var unit := unit_scale()
	for branch: Branch in branches:
		var from := origin + branch.from * unit
		var to := origin + branch.to * unit
		draw_capsule(target, from, to, branch.width * unit, BARK_COLOR)
	# Root flare.
	var foot := Vector2(origin.x, TRUNK_BASE_Y * size.y)
	target.draw_colored_polygon(PackedVector2Array([
		foot + Vector2(-14.0, 2.0) * unit,
		foot + Vector2(14.0, 2.0) * unit,
		foot + Vector2(0.0, -26.0) * unit]), BARK_COLOR)
	pass


func draw_blossoms(target: CanvasItem) -> void:
	var origin := tree_origin()
	var unit := unit_scale()
	# Three nested rings instead of the source's single 46px puff give the crown a glow that fades
	# outward instead of ending on a visible circle edge.
	var aura := AURA_COLOR
	aura.a = 14.0 / 255.0 * (1.0 + success_pulse * 0.5)
	var aura_rings: Array[float] = [1.0, 0.7, 0.45]
	for blossom: Blossom in blossoms:
		var center := origin + blossom.position * unit
		for ring: float in aura_rings:
			aura.a = 6.0 / 255.0 * ring * (1.0 + success_pulse * 0.5)
			target.draw_circle(center, 23.0 * blossom.scale * ring * unit, aura)
	for puff: Puff in puffs:
		var center := origin + puff.position * unit
		var radius := puff.size * 0.5 * unit
		target.draw_circle(center, radius, BLOSSOM_COLOR)
		target.draw_circle(center - Vector2(puff.size * 0.12, puff.size * 0.18) * unit, radius * 0.6, BLOSSOM_HIGHLIGHT_COLOR)
	pass


func draw_settled_petals(target: CanvasItem) -> void:
	draw_petals(target, settled_petals, false)
	pass


func draw_falling_petals(target: CanvasItem) -> void:
	draw_petals(target, falling_petals, true)
	pass


func draw_petals(target: CanvasItem, petals: Array[Petal], animated: bool) -> void:
	var origin := tree_origin()
	var unit := unit_scale()
	for petal: Petal in petals:
		var offset := petal.offset
		if animated:
			offset.x += sin(petal.phase) * petal.drift
		var color := PETAL_COLOR if animated else SETTLED_PETAL_COLOR
		color.a = petal.alpha
		target.draw_set_transform(origin + offset * unit, petal.rotation, Vector2.ONE)
		target.draw_ellipse(Vector2.ZERO, petal.size * 1.7 * 0.5 * unit, petal.size * 0.8 * 0.5 * unit, color)
		target.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	pass


## Normalised wing beat of one bird, -1..1: flipping the sign swaps the silhouette between a
## raised and a lowered wing posture, which is what reads as a wing beat.
static func bird_flap(bird: Bird) -> float:
	return sin(bird.phase) * bird.wing_sign


func draw_birds(target: CanvasItem) -> void:
	var unit := unit_scale()
	for bird: Bird in birds:
		# The source freezes each bird in one of two mirrored wing postures. Animating that same
		# oscillation inverts the silhouette every half cycle, so the wings actually beat up and
		# down. The constant bend keeps the bird from flattening into a dash mid-beat.
		var beat := bird_flap(bird)
		var span := bird.size * 0.55
		var tip_offset := (beat * 0.35 + 0.16) * span
		var inner_offset := (-beat * 0.88 - 0.10) * span
		var body_offset := (beat * 0.10 + 0.08) * span
		var center := Vector2(bird.position.x * size.x, bird.position.y * size.y)
		var points := PackedVector2Array([
			center + Vector2(-bird.size * 1.1, tip_offset) * unit,
			center + Vector2(-bird.size * 0.38, inner_offset) * unit,
			center + Vector2(0.0, body_offset) * unit,
			center + Vector2(bird.size * 0.38, inner_offset) * unit,
			center + Vector2(bird.size * 1.1, tip_offset) * unit])
		target.draw_polyline(points, BIRD_COLOR, maxf(0.8, bird.size * 0.18) * unit, true)
	pass


## Round capped bark stroke, matching the source's ROUND strokeCap on limbs.
static func draw_capsule(target: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	target.draw_line(from, to, color, width, true)
	target.draw_circle(from, width * 0.5, color)
	target.draw_circle(to, width * 0.5, color)
