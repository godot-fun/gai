class_name CrimsonDusk
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Crimson Dusk":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/crimson-dusk
##
## One canvas shader paints the crimson-to-purple sky, the warm horizon glow, the indigo ocean
## with its reflection shimmer and the dark foreground. The sailboat, the cerrado-like shore, the
## lifeguard tower on its stilts and the birds are CPU drawn above it, so the boat can bob on the
## swell and the birds can beat their wings. Every run reseeds the sky, waves, shore, boat and
## birds, exactly like the source's "Regenerate". The source's stepped edge vignette is dropped:
## this is a full-window overlay, not a framed picture.

const SCENE_SHADER: Shader = preload("res://agent/views/visuals/nature/crimson_dusk/CrimsonDusk.gdshader")
## The source composes on an 800x800 canvas: horizon at 0.565, ocean floor at 0.82.
const SOURCE_SIZE := 800.0
const HORIZON := 0.565
const OCEAN_BOTTOM := 0.82
## The whole scene is composited into one buffer and drawn once at this alpha, so nothing (the
## dark shore included) ever becomes fully opaque over the transcript behind it.
const OVERLAY_OPACITY := 0.88
## The composited buffer itself is opaque; the display rect applies [constant OVERLAY_OPACITY].
const BUFFER_OPACITY := 1.0
const HULL_COLOR := Color(12.0 / 255.0, 4.0 / 255.0, 7.0 / 255.0)
const TERRAIN_COLOR := Color(18.0 / 255.0, 5.0 / 255.0, 8.0 / 255.0)
const TOWER_COLOR := Color(13.0 / 255.0, 5.0 / 255.0, 8.0 / 255.0)
const BIRD_COLOR := Color(10.0 / 255.0, 5.0 / 255.0, 8.0 / 255.0)
## How far outside the frame a bird travels before it wraps to the other side (fraction of width).
const BIRD_MARGIN := 0.08
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## A distant bird: a five-point wing stroke that glides slowly across the dusk. The source paints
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


## Silhouettes above the shader: shore, sailboat, lifeguard tower and birds.
class SilhouetteLayer extends Control:
	var host: CrimsonDusk

	func _draw() -> void:
		if host != null:
			host.draw_scene(self)
		pass


var composite_viewport: SubViewport
var display: TextureRect
var canvas: ColorRect
var shader_material: ShaderMaterial
var layer: SilhouetteLayer
var rng := RandomNumberGenerator.new()
var sky_seed := 0.0
var terrain_seed := 0.0
var wave_phase := 0.0
var terrain: Array[Vector2] = []
## Boat placement in source pixels: x as a fraction of the width, waterline y as a source y.
var boat_x := 0.34
var boat_water_y := 480.0
var boat_scale := 0.75
var birds: Array[Bird] = []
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
	composite_viewport = SubViewport.new()
	composite_viewport.name = "CrimsonDuskComposite"
	composite_viewport.disable_3d = true
	composite_viewport.transparent_bg = false
	composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite_viewport)

	canvas = ColorRect.new()
	canvas.name = "CrimsonDuskCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader_material = ShaderMaterial.new()
	shader_material.shader = SCENE_SHADER
	canvas.material = shader_material
	composite_viewport.add_child(canvas)

	layer = SilhouetteLayer.new()
	layer.name = "CrimsonDuskSilhouettes"
	layer.host = self
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_viewport.add_child(layer)

	display = TextureRect.new()
	display.name = "CrimsonDuskDisplay"
	display.texture = composite_viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display.modulate = Color(1.0, 1.0, 1.0, OVERLAY_OPACITY)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(display)

	resized.connect(on_resized)
	reseed_scene()
	layout_scene()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	wave_phase = fmod(wave_phase + frame_delta * (0.32 + response_energy * 0.9 + tool_pulse * 0.6), TAU * 8.0)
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


## A new dusk: sky haze, waves, shore, boat placement and the birds all reseed.
func reseed_scene() -> void:
	rng.randomize()
	sky_seed = rng.randf_range(0.0, 1000.0)
	terrain_seed = rng.randf_range(0.0, 1000.0)
	wave_phase = rng.randf_range(0.0, TAU * 4.0)
	boat_x = rng.randf_range(0.18, 0.50)
	boat_water_y = HORIZON * SOURCE_SIZE + rng.randf_range(28.0, 58.0)
	boat_scale = rng.randf_range(0.55, 0.95)
	reseed_terrain()
	reseed_birds()
	pass


func reseed_terrain() -> void:
	terrain.clear()
	terrain.append(Vector2(0.0, 1.0))
	terrain.append(Vector2(0.0, 0.92))
	var steps: Array[float] = [0.08, 0.20, 0.35, 0.50, 0.65, 0.78, 0.90]
	for terrain_position: float in steps:
		terrain.append(Vector2(terrain_position, lerpf(0.845, 0.840, terrain_position) + rng.randf_range(-0.014, 0.014)))
	terrain.append(Vector2(1.0, 0.870))
	terrain.append(Vector2(1.0, 1.0))
	pass


func reseed_birds() -> void:
	birds.clear()
	var count := rng.randi_range(4, 7)
	for _index in range(count):
		var bird := Bird.new()
		bird.position = Vector2(rng.randf_range(0.10, 0.80), rng.randf_range(0.10, 0.42))
		bird.size = rng.randf_range(2.5, 7.5)
		bird.phase = rng.randf_range(0.0, TAU)
		bird.direction = -1.0 if rng.randf() < 0.5 else 1.0
		bird.speed = rng.randf_range(0.0025, 0.0060)
		bird.flap_rate = rng.randf_range(0.20, 0.35)
		bird.wing_sign = -1.0 if rng.randf() < 0.5 else 1.0
		birds.append(bird)
	pass


func on_resized() -> void:
	layout_scene()
	pass


## Every child lives inside the composite viewport, so it needs an explicit size per resize.
func layout_scene() -> void:
	if composite_viewport == null:
		return
	var view := size.max(Vector2.ONE)
	var viewport_size := Vector2i(maxi(roundi(view.x), 1), maxi(roundi(view.y), 1))
	if composite_viewport.size != viewport_size:
		composite_viewport.size = viewport_size
	canvas.size = Vector2(viewport_size)
	layer.size = Vector2(viewport_size)
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if composite_viewport != null:
		composite_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if should_show else SubViewport.UPDATE_DISABLED
	pass


## Screen pixels per source pixel; the painting keeps the 800-square proportions.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_SIZE


func update_static_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("unit_scale", unit_scale())
	shader_material.set_shader_parameter("sky_seed", sky_seed)
	shader_material.set_shader_parameter("overlay_opacity", BUFFER_OPACITY)
	pass


func update_dynamic_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("wave_phase", wave_phase)
	shader_material.set_shader_parameter("response_energy", response_energy)
	shader_material.set_shader_parameter("reasoning_energy", reasoning_energy)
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


## Source draw order: boat, foreground, tower, then the birds.
func draw_scene(target: CanvasItem) -> void:
	draw_boat(target)
	draw_shore(target)
	draw_tower(target)
	draw_birds(target)
	pass


func draw_boat(target: CanvasItem) -> void:
	var unit := unit_scale()
	var origin := Vector2(boat_x * size.x, boat_water_y * unit)
	# A slow swell lifts the hull.
	origin.y += sin(elapsed * 0.75) * 1.4 * unit
	var half_width := 52.0 * boat_scale * unit
	var hull_depth := 11.0 * boat_scale * unit
	var mast_height := 90.0 * boat_scale * unit
	target.draw_colored_polygon(PackedVector2Array([
		origin + Vector2(-half_width, 0.0),
		origin + Vector2(-half_width * 0.88, hull_depth),
		origin + Vector2(half_width * 0.88, hull_depth),
		origin + Vector2(half_width, 0.0)]), HULL_COLOR)
	var mast_x := origin.x - half_width * 0.05
	target.draw_line(Vector2(mast_x, origin.y), Vector2(mast_x, origin.y - mast_height), HULL_COLOR, maxf(1.2, 1.8 * boat_scale) * unit, true)
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(mast_x, origin.y - mast_height),
		Vector2(mast_x, origin.y),
		Vector2(origin.x + half_width * 0.88, origin.y - mast_height * 0.12)]), HULL_COLOR)
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(mast_x, origin.y - mast_height * 0.72),
		Vector2(mast_x, origin.y),
		Vector2(origin.x - half_width * 0.82, origin.y - hull_depth * 0.5)]), HULL_COLOR)
	var reflection := HULL_COLOR
	reflection.a = 30.0 / 255.0
	target.draw_line(Vector2(mast_x, origin.y + hull_depth), Vector2(mast_x, origin.y + mast_height * 0.18), reflection, maxf(0.8, 1.2 * boat_scale) * unit, true)
	pass


func draw_shore(target: CanvasItem) -> void:
	var points := PackedVector2Array()
	for point: Vector2 in terrain:
		points.append(Vector2(point.x * size.x, point.y * size.y))
	target.draw_colored_polygon(points, TERRAIN_COLOR)
	pass


func draw_tower(target: CanvasItem) -> void:
	var unit := unit_scale()
	var center_x := 0.61 * size.x
	var ground_y := 0.87 * size.y
	var half_width := 26.0 * unit
	var cabin_height := 70.0 * unit
	var leg_height := 205.0 * unit
	var platform_y := ground_y - leg_height

	# Four splayed legs.
	var leg_width := 4.0 * unit
	target.draw_line(Vector2(center_x - half_width - 1.0 * unit, platform_y), Vector2(center_x - half_width - 6.0 * unit, ground_y), TOWER_COLOR, leg_width, true)
	target.draw_line(Vector2(center_x + half_width + 1.0 * unit, platform_y), Vector2(center_x + half_width + 6.0 * unit, ground_y), TOWER_COLOR, leg_width, true)
	target.draw_line(Vector2(center_x - half_width + 8.0 * unit, platform_y), Vector2(center_x - half_width + 3.0 * unit, ground_y), TOWER_COLOR, leg_width, true)
	target.draw_line(Vector2(center_x + half_width - 8.0 * unit, platform_y), Vector2(center_x + half_width - 3.0 * unit, ground_y), TOWER_COLOR, leg_width, true)

	# Cross braces.
	var brace_width := 2.0 * unit
	target.draw_line(Vector2(center_x - half_width + 4.0 * unit, platform_y + leg_height * 0.22), Vector2(center_x + half_width - 4.0 * unit, platform_y + leg_height * 0.68), TOWER_COLOR, brace_width, true)
	target.draw_line(Vector2(center_x + half_width - 4.0 * unit, platform_y + leg_height * 0.22), Vector2(center_x - half_width + 4.0 * unit, platform_y + leg_height * 0.68), TOWER_COLOR, brace_width, true)

	# Deck, cabin and roof.
	target.draw_rect(Rect2(center_x - half_width - 6.0 * unit, platform_y - 5.0 * unit, half_width * 2.0 + 12.0 * unit, 5.0 * unit), TOWER_COLOR)
	target.draw_rect(Rect2(center_x - half_width, platform_y - cabin_height, half_width * 2.0, cabin_height), TOWER_COLOR)
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(center_x - half_width - 8.0 * unit, platform_y - cabin_height),
		Vector2(center_x + half_width + 8.0 * unit, platform_y - cabin_height),
		Vector2(center_x, platform_y - cabin_height - 24.0 * unit)]), TOWER_COLOR)

	# Railing.
	var rail_top := platform_y - 15.0 * unit
	var rail_width := 1.5 * unit
	var rail_left := center_x - half_width - 6.0 * unit
	var rail_right := center_x + half_width + 6.0 * unit
	target.draw_line(Vector2(rail_left, rail_top), Vector2(rail_right, rail_top), TOWER_COLOR, rail_width, true)
	var post := rail_left
	while post <= rail_right:
		target.draw_line(Vector2(post, rail_top), Vector2(post, platform_y - 5.0 * unit), TOWER_COLOR, rail_width, true)
		post += 7.0 * unit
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
