class_name MoonlightOnWater
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Sob a Lua":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/brasilidade/sob-a-lua
##
## The source paints sky, gold crescent, stars, tree-line and the figure into an offscreen `pg`
## buffer, then mirrors that buffer for the still water. This port keeps the same split: one
## canvas shader paints the sky inside an offscreen [SubViewport], the figure with its parasol is
## CPU drawn into that same buffer, and the water shader samples it with the depth-dependent
## wobble of the original. Every run reseeds the night ("each load a new night"), and agent
## activity drives the moonlight rim and the ripple.

const SKY_SHADER: Shader = preload("res://agent/views/visuals/nature/moonlight_on_water/MoonlightOnWaterSky.gdshader")
const MIRROR_SHADER: Shader = preload("res://agent/views/visuals/nature/moonlight_on_water/MoonlightOnWaterMirror.gdshader")
const WATER_SHADER: Shader = preload("res://agent/views/visuals/nature/moonlight_on_water/MoonlightOnWaterSurface.gdshader")
## The source composes on an 800x800 canvas with the waterline at 0.66 of its height, so every
## length below is kept in that space and scaled by the render height.
const SOURCE_SIZE := 800.0
const HORIZON := 0.66
## Keep the transcript readable through the painting while the palette stays authored.
const OVERLAY_OPACITY := 0.85
const HEAD_UNIT_MIN := 25.0
const HEAD_UNIT_MAX := 28.0
const MOON_RADIUS_MIN := 48.0
const MOON_RADIUS_MAX := 70.0
const PARASOL_TILT := 0.4
const PARASOL_SEGMENTS := 7
const FIGURE_COLOR := Color(40.0 / 255.0, 46.0 / 255.0, 100.0 / 255.0)
const FIGURE_HIGHLIGHT_COLOR := Color(108.0 / 255.0, 138.0 / 255.0, 198.0 / 255.0)
const GOLD_COLOR := Color(233.0 / 255.0, 187.0 / 255.0, 96.0 / 255.0)
const GOLD_RIB_COLOR := Color(150.0 / 255.0, 110.0 / 255.0, 40.0 / 255.0)
const SPECULAR_COLOR := Color(200.0 / 255.0, 218.0 / 255.0, 245.0 / 255.0)
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## The figure and its parasol, painted above the shader sky inside the offscreen buffer.
class FigureLayer extends Control:
	var host: MoonlightOnWater

	func _draw() -> void:
		if host != null:
			host.draw_figure(self)
		pass


var sky_viewport: SubViewport
var sky_canvas: ColorRect
var sky_material: ShaderMaterial
var figure_layer: FigureLayer
var mirror_canvas: ColorRect
var mirror_material: ShaderMaterial
var water_canvas: ColorRect
var water_material: ShaderMaterial
var rng := RandomNumberGenerator.new()
var night_seed := 8.0
var moon_x := 0.5
var moon_y := 0.28
var moon_radius := 58.0
var crescent := 0.6
var figure_x := 0.5
var head_unit := 26.0
var parasol_tilt := 0.0
var wobble_phase := 0.0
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
	sky_viewport = SubViewport.new()
	sky_viewport.name = "MoonlightOnWaterSkyViewport"
	sky_viewport.disable_3d = true
	sky_viewport.transparent_bg = false
	sky_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sky_viewport)

	sky_canvas = ColorRect.new()
	sky_canvas.name = "MoonlightOnWaterSkyCanvas"
	sky_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_material = ShaderMaterial.new()
	sky_material.shader = SKY_SHADER
	sky_canvas.material = sky_material
	sky_viewport.add_child(sky_canvas)

	figure_layer = FigureLayer.new()
	figure_layer.name = "MoonlightOnWaterFigureLayer"
	figure_layer.host = self
	figure_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky_viewport.add_child(figure_layer)

	mirror_canvas = ColorRect.new()
	mirror_canvas.name = "MoonlightOnWaterAboveCanvas"
	mirror_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mirror_material = ShaderMaterial.new()
	mirror_material.shader = MIRROR_SHADER
	mirror_canvas.material = mirror_material
	add_child(mirror_canvas)

	water_canvas = ColorRect.new()
	water_canvas.name = "MoonlightOnWaterSurfaceCanvas"
	water_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	water_material = ShaderMaterial.new()
	water_material.shader = WATER_SHADER
	water_canvas.material = water_material
	add_child(water_canvas)

	resized.connect(on_resized)
	reseed_night()
	layout_scene()
	pass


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
	wobble_phase = fmod(wobble_phase + frame_delta * (0.32 + response_energy * 0.9 + tool_pulse * 0.7), TAU)
	update_dynamic_uniforms()
	figure_layer.queue_redraw()
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if sky_viewport != null:
		sky_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if should_show else SubViewport.UPDATE_DISABLED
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
	if figure_layer != null:
		figure_layer.queue_redraw()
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


## A new night: moon, crescent phase, tree-line, figure pose and parasol angle all reseed.
func reseed_night() -> void:
	rng.randomize()
	night_seed = rng.randf_range(0.0, 1000.0)
	moon_x = rng.randf_range(0.2, 0.8)
	moon_y = rng.randf_range(0.16, 0.4)
	moon_radius = rng.randf_range(MOON_RADIUS_MIN, MOON_RADIUS_MAX)
	crescent = rng.randf_range(0.45, 0.8)
	figure_x = rng.randf_range(0.42, 0.58)
	head_unit = rng.randf_range(HEAD_UNIT_MIN, HEAD_UNIT_MAX)
	parasol_tilt = rng.randf_range(-PARASOL_TILT, PARASOL_TILT)
	wobble_phase = fmod(night_seed, TAU)
	pass


func on_resized() -> void:
	layout_scene()
	pass


## Screen pixels per source pixel; the painting keeps the 800-square proportions on any window.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_SIZE


func layout_scene() -> void:
	if sky_viewport == null:
		return
	var view := size.max(Vector2.ONE)
	var horizon_pixels := maxf(roundf(view.y * HORIZON), 1.0)
	var sky_size := Vector2i(maxi(roundi(view.x), 1), maxi(roundi(horizon_pixels), 1))
	if sky_viewport.size != sky_size:
		sky_viewport.size = sky_size
	sky_canvas.size = Vector2(sky_size)
	figure_layer.size = Vector2(sky_size)
	mirror_canvas.position = Vector2.ZERO
	mirror_canvas.size = Vector2(view.x, horizon_pixels)
	water_canvas.position = Vector2(0.0, horizon_pixels)
	water_canvas.size = Vector2(view.x, maxf(view.y - horizon_pixels, 1.0))
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func update_static_uniforms() -> void:
	if sky_material == null:
		return
	var base_scale := unit_scale()
	var full_source := size.max(Vector2.ONE) / base_scale
	sky_material.set_shader_parameter("render_size", Vector2(sky_viewport.size))
	sky_material.set_shader_parameter("unit_scale", base_scale)
	sky_material.set_shader_parameter("seed", night_seed)
	sky_material.set_shader_parameter("moon_x", moon_x)
	sky_material.set_shader_parameter("moon_y", moon_y)
	sky_material.set_shader_parameter("moon_radius", moon_radius)
	sky_material.set_shader_parameter("crescent", crescent)
	for surface_material: ShaderMaterial in [mirror_material, water_material]:
		surface_material.set_shader_parameter("sky_texture", sky_viewport.get_texture())
		surface_material.set_shader_parameter("full_size", full_source)
		surface_material.set_shader_parameter("overlay_opacity", OVERLAY_OPACITY)
	mirror_material.set_shader_parameter("uv_offset", Vector2.ZERO)
	mirror_material.set_shader_parameter("uv_scale", Vector2(1.0, HORIZON))
	water_material.set_shader_parameter("uv_offset", Vector2(0.0, HORIZON))
	water_material.set_shader_parameter("uv_scale", Vector2(1.0, 1.0 - HORIZON))
	water_material.set_shader_parameter("source_width", full_source.x)
	pass


func update_dynamic_uniforms() -> void:
	if sky_material == null:
		return
	sky_material.set_shader_parameter("elapsed", elapsed)
	sky_material.set_shader_parameter("response_energy", response_energy)
	sky_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	sky_material.set_shader_parameter("tool_pulse", tool_pulse)
	sky_material.set_shader_parameter("success_pulse", success_pulse)
	sky_material.set_shader_parameter("failure_pulse", failure_pulse)
	water_material.set_shader_parameter("wobble_phase", wobble_phase)
	water_material.set_shader_parameter("wobble_scale", 1.0 + response_energy * 0.8 + tool_pulse * 0.5)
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


## The figure stands at the water's edge with a parasol, lit from the moon side. Ported from the
## source's `figure()`: head-relative coordinates ([code]h[/code] heads above the feet).
func draw_figure(target: CanvasItem) -> void:
	var view := figure_layer.size.max(Vector2.ONE)
	var head := head_unit * unit_scale()
	var center_x := figure_x * view.x
	var feet_y := view.y
	var tilt := parasol_tilt + sin(elapsed * 0.45) * 0.08

	# Legs, then feet, all in the source's limb widths (multiples of the head unit).
	var left_leg := PackedVector2Array([
		figure_point(center_x, feet_y, head, -0.5, 3.5),
		figure_point(center_x, feet_y, head, -0.55, 1.8),
		figure_point(center_x, feet_y, head, -0.55, 0.1)])
	draw_limb(target, left_leg, PackedFloat32Array([1.0, 0.85, 0.62]), head)
	var right_leg := PackedVector2Array([
		figure_point(center_x, feet_y, head, 0.5, 3.5),
		figure_point(center_x, feet_y, head, 0.55, 1.8),
		figure_point(center_x, feet_y, head, 0.6, 0.1)])
	draw_limb(target, right_leg, PackedFloat32Array([1.0, 0.85, 0.62]), head)
	var foot_point := figure_point(center_x, feet_y, head, -0.55, 0.05)
	target.draw_ellipse(foot_point, 0.5 * head, 0.21 * head, FIGURE_COLOR)
	foot_point = figure_point(center_x, feet_y, head, 0.72, 0.05)
	target.draw_ellipse(foot_point, 0.5 * head, 0.21 * head, FIGURE_COLOR)

	# Torso: the source's curve through shoulders, waist, hips and the neck notch, closed back to
	# the first vertex. Its duplicated end control points are dropped because a triangulated fill
	# cannot follow a curve that folds back onto itself.
	var torso := PackedVector2Array([
		figure_point(center_x, feet_y, head, -1.32, 6.0),
		figure_point(center_x, feet_y, head, -0.72, 4.5),
		figure_point(center_x, feet_y, head, -0.9, 3.3),
		figure_point(center_x, feet_y, head, 0.9, 3.3),
		figure_point(center_x, feet_y, head, 0.72, 4.5),
		figure_point(center_x, feet_y, head, 1.32, 6.0),
		figure_point(center_x, feet_y, head, 0.45, 6.25),
		figure_point(center_x, feet_y, head, -0.45, 6.25)])
	target.draw_colored_polygon(curve_through(torso, 8), FIGURE_COLOR)

	var neck_center := figure_point(center_x, feet_y, head, 0.0, 6.35)
	target.draw_rect(Rect2(neck_center - Vector2(0.3, 0.35) * head, Vector2(0.6, 0.7) * head), FIGURE_COLOR)
	var head_center := figure_point(center_x, feet_y, head, 0.0, 7.0)
	target.draw_circle(head_center, 0.85 * head, FIGURE_COLOR)

	var relaxed_arm := PackedVector2Array([
		figure_point(center_x, feet_y, head, 1.2, 5.85),
		figure_point(center_x, feet_y, head, 1.45, 4.7),
		figure_point(center_x, feet_y, head, 1.25, 3.6)])
	draw_limb(target, relaxed_arm, PackedFloat32Array([0.7, 0.6, 0.5]), head)
	var hand := figure_point(center_x, feet_y, head, -0.95, 7.4)
	var raised_arm := PackedVector2Array([
		figure_point(center_x, feet_y, head, -1.2, 5.85),
		figure_point(center_x, feet_y, head, -1.25, 6.7),
		hand])
	draw_limb(target, raised_arm, PackedFloat32Array([0.7, 0.62, 0.5]), head)

	draw_parasol(target, hand, head, tilt)
	draw_moonlight_rim(target, center_x, feet_y, head, head_center)
	pass


func draw_parasol(target: CanvasItem, hand: Vector2, head: float, tilt: float) -> void:
	var canopy := hand + Vector2(tilt * head * 0.6, -1.9 * head)
	target.draw_line(hand, canopy, GOLD_COLOR, 0.16 * head, true)
	var radius := 3.4 * head
	var canopy_points := PackedVector2Array()
	for index in range(PARASOL_SEGMENTS + 1):
		var t := float(index) / float(PARASOL_SEGMENTS)
		canopy_points.append(Vector2(canopy.x - radius + 2.0 * radius * t, canopy.y))
	for step_index in range(25):
		var angle := float(step_index) * PI / 24.0
		canopy_points.append(Vector2(canopy.x + cos(angle) * radius, canopy.y - sin(angle) * radius * 0.62))
	target.draw_colored_polygon(dedupe_polygon(canopy_points), GOLD_COLOR)

	# Scalloped fringe.
	for index in range(PARASOL_SEGMENTS):
		var x := canopy.x - radius + 2.0 * radius * ((float(index) + 0.5) / float(PARASOL_SEGMENTS))
		target.draw_colored_polygon(PackedVector2Array([
			Vector2(x - radius / float(PARASOL_SEGMENTS), canopy.y),
			Vector2(x + radius / float(PARASOL_SEGMENTS), canopy.y),
			Vector2(x, canopy.y + 0.5 * head)]), GOLD_COLOR)

	# Ribs and finial.
	for index in range(1, PARASOL_SEGMENTS):
		var x := canopy.x - radius + 2.0 * radius * (float(index) / float(PARASOL_SEGMENTS))
		target.draw_line(Vector2(canopy.x, canopy.y - radius * 0.6), Vector2(x, canopy.y), GOLD_RIB_COLOR, 0.05 * head, true)
	target.draw_circle(Vector2(canopy.x, canopy.y - radius * 0.62), 0.2 * head, GOLD_COLOR)
	pass


## Rim light on the moon side: the genre's signature luminous blue-black skin.
func draw_moonlight_rim(target: CanvasItem, center_x: float, feet_y: float, head: float, head_center: Vector2) -> void:
	var moon_side := 1.0 if moon_x > figure_x else -1.0
	var rim := FIGURE_HIGHLIGHT_COLOR
	rim.a = clampf((210.0 + tool_pulse * 45.0 + success_pulse * 20.0 - failure_pulse * 60.0) / 255.0, 0.0, 1.0)
	var start_angle := -PI * 0.5 if moon_side > 0.0 else PI * 0.5
	var end_angle := PI * 0.5 if moon_side > 0.0 else PI * 1.5
	target.draw_arc(head_center, 0.85 * head, start_angle, end_angle, 24, rim, 0.16 * head, true)
	draw_capsule(target, figure_point(center_x, feet_y, head, moon_side * 1.28, 5.9),
		figure_point(center_x, feet_y, head, moon_side * 0.86, 3.5), 0.14 * head, rim)
	draw_capsule(target, figure_point(center_x, feet_y, head, moon_side * 0.55, 3.3),
		figure_point(center_x, feet_y, head, moon_side * 0.58, 0.3), 0.14 * head, rim)

	var cheek := FIGURE_HIGHLIGHT_COLOR
	cheek.a = 120.0 / 255.0
	target.draw_circle(figure_point(center_x, feet_y, head, moon_side * 0.4, 7.05), 0.5 * head, cheek)
	var specular := SPECULAR_COLOR
	specular.a = 210.0 / 255.0
	target.draw_circle(figure_point(center_x, feet_y, head, moon_side * 0.5, 7.18), 0.17 * head, specular)
	var bounce := GOLD_COLOR
	bounce.a = 45.0 / 255.0
	target.draw_ellipse(figure_point(center_x, feet_y, head, 0.0, 7.75), 0.75 * head, 0.25 * head, bounce)
	pass


## Head-relative source coordinates: [param x] heads sideways, [param y] heads above the feet.
static func figure_point(center_x: float, feet_y: float, head: float, x: float, y: float) -> Vector2:
	return Vector2(center_x + x * head, feet_y - y * head)


## Tapered limb: the source strokes each segment at the average of both endpoint widths.
func draw_limb(target: CanvasItem, points: PackedVector2Array, widths: PackedFloat32Array, head: float) -> void:
	for index in range(points.size() - 1):
		var width := (widths[index] + widths[index + 1]) * 0.5 * head
		draw_capsule(target, points[index], points[index + 1], width, FIGURE_COLOR)
	pass


## Round capped stroke, matching the source's ROUND strokeCap on limbs and rim lights.
static func draw_capsule(target: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	target.draw_line(from, to, color, width, true)
	target.draw_circle(from, width * 0.5, color)
	target.draw_circle(to, width * 0.5, color)


## Samples p5's `curveVertex` chain (Catmull-Rom through the listed points).
static func curve_through(points: PackedVector2Array, samples_per_segment: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	var count := points.size()
	for index in range(count - 1):
		var p0 := points[maxi(index - 1, 0)]
		var p1 := points[index]
		var p2 := points[index + 1]
		var p3 := points[mini(index + 2, count - 1)]
		for step_index in range(samples_per_segment):
			var t := float(step_index) / float(samples_per_segment)
			result.append(catmull_rom_point(p0, p1, p2, p3, t))
	result.append(points[count - 1])
	# p5 tolerates repeated vertices; draw_colored_polygon's triangulation does not.
	return dedupe_polygon(result)


## Drops repeated vertices and a closing vertex identical to the first, which would otherwise
## make the polygon triangulation fail.
static func dedupe_polygon(points: PackedVector2Array) -> PackedVector2Array:
	var cleaned := PackedVector2Array()
	for point: Vector2 in points:
		if cleaned.is_empty() or cleaned[cleaned.size() - 1].distance_to(point) > 0.001:
			cleaned.append(point)
	if cleaned.size() > 2 and cleaned[0].distance_to(cleaned[cleaned.size() - 1]) <= 0.001:
		cleaned.remove_at(cleaned.size() - 1)
	return cleaned


static func catmull_rom_point(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t3)
