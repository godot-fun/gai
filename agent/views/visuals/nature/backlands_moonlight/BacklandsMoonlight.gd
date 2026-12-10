class_name BacklandsMoonlight
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Luar do Sertão":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/luar-do-sertao
##
## One canvas shader paints the indigo-to-teal sky, stars, low moon, serra ridge, caatinga
## ground and cinematic vignette; the mandacaru cacti, windmill and drifting fireflies are CPU
## drawn above it so the rotor can spin and the fireflies can answer agent activity. Every run
## reseeds the scene the way the source's "Regenerate" button does, so each render is unique.

const SCENE_SHADER: Shader = preload("res://agent/views/visuals/nature/backlands_moonlight/BacklandsMoonlight.gdshader")
## The source composes on a 800x800 square; every silhouette size below is a fraction of the
## render height so the scene keeps its proportions on wide viewports.
const HORIZON := 0.72
## Keep the transcript readable through the wash while the palette stays authored.
const OVERLAY_OPACITY := 0.94
## Dark ground falls back to this alpha so the transcript remains visible beneath the scene.
const DARK_ALPHA := 0.30
const BRIGHT_ALPHA := 0.76
const DARK_LEVEL := 0.02
const BRIGHT_LEVEL := 0.30
const MOON_MIN_RADIUS := 0.090
const MOON_MAX_RADIUS := 0.135
const CACTUS_MIN_COUNT := 3
const CACTUS_MAX_COUNT := 5
const FIREFLY_COUNT := 22
## Fraction of the render height covered by the firefly field (the source's 0.76..0.96 band).
const FIREFLY_MIN_Y := 0.76
const FIREFLY_MAX_Y := 0.96
const IDLE_ROTOR_SPEED := 0.32
const GUST_ROTOR_SPEED := 2.10
const SILHOUETTE_COLOR := Color(4.0 / 255.0, 7.0 / 255.0, 11.0 / 255.0)
const TUFT_COLOR := Color(5.0 / 255.0, 8.0 / 255.0, 11.0 / 255.0, 0.85)
const FIREFLY_GLOW_COLOR := Color(196.0 / 255.0, 226.0 / 255.0, 110.0 / 255.0)
const FIREFLY_CORE_COLOR := Color(232.0 / 255.0, 246.0 / 255.0, 158.0 / 255.0)
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## One mandacaru silhouette. All lengths are fractions of the render height.
class Cactus extends RefCounted:
	var x_fraction := 0.5
	var ground_y := 0.88
	var height := 0.28
	var width := 0.017
	var arms := 3
	var random_seed := 0


## One drifting, blinking firefly. Position is a fraction of the render size.
class Firefly extends RefCounted:
	var home := Vector2.ZERO
	var phase := 0.0
	var pulse_rate := 1.0
	var diameter := 0.0022
	var brightness := 1.0


## Silhouettes and fireflies painted above the shader sky. One canvas item keeps the whole lit
## scene down to a single queue_redraw per frame.
class SilhouetteLayer extends Control:
	var host: BacklandsMoonlight

	func _draw() -> void:
		if host != null:
			host.draw_scene(self)
		pass


var canvas: ColorRect
var shader_material: ShaderMaterial
var layer: SilhouetteLayer
var cacti: Array[Cactus] = []
var fireflies: Array[Firefly] = []
## Static caatinga tufts: x fraction, y fraction, height fraction.
var tufts: Array[Vector3] = []
var rng := RandomNumberGenerator.new()
var sky_seed := 0.0
var maria_seed := 0.0
var terrain_seed := 0.0
var moon_center := Vector2(0.48, 0.24)
var moon_radius := 0.11
var windmill_offset := 0.24
var rotor_angle := 0.0
var rotor_gust := 0.0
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
	canvas = ColorRect.new()
	canvas.name = "BacklandsMoonlightCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shader_material = ShaderMaterial.new()
	shader_material.shader = SCENE_SHADER
	canvas.material = shader_material
	add_child(canvas)
	layer = SilhouetteLayer.new()
	layer.name = "BacklandsMoonlightSilhouettes"
	layer.host = self
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	resized.connect(on_resized)
	reseed_scene()
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	rotor_gust = move_toward(rotor_gust, 0.0, frame_delta * 0.9)
	rotor_angle = fmod(rotor_angle + frame_delta * rotor_speed(), TAU)
	update_dynamic_uniforms()
	if layer != null:
		layer.queue_redraw()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	rotor_gust = 0.0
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
	rotor_gust = maxf(rotor_gust, 0.35)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 90.0, 0.05, 0.30)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse, 1.0)
	else:
		target_response_energy = minf(target_response_energy + impulse, 1.0)
	rotor_gust = minf(rotor_gust + impulse * 0.25, 1.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_success_pulse = maxf(target_success_pulse, 0.42)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	target_tool_pulse = 1.0
	rotor_gust = 1.0
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		target_failure_pulse = 1.0
	else:
		target_success_pulse = 1.0
	pass


## Rebuilds every seeded element: moon, sky haze, serra, cacti, windmill side, tufts, fireflies.
func reseed_scene() -> void:
	rng.randomize()
	sky_seed = rng.randf_range(0.0, 100.0)
	maria_seed = rng.randf_range(0.0, 100.0)
	terrain_seed = rng.randf_range(0.0, 100.0)
	moon_center = Vector2(rng.randf_range(0.24, 0.72), rng.randf_range(0.16, 0.32))
	moon_radius = rng.randf_range(MOON_MIN_RADIUS, MOON_MAX_RADIUS)
	windmill_offset = rng.randf_range(0.12, 0.30) if rng.randf() < 0.5 else rng.randf_range(0.66, 0.86)
	rotor_angle = rng.randf_range(0.0, TAU)
	reseed_cacti()
	reseed_tufts()
	reseed_fireflies()
	pass


func reseed_cacti() -> void:
	cacti.clear()
	var count := rng.randi_range(CACTUS_MIN_COUNT, CACTUS_MAX_COUNT)
	for index in range(count):
		var spec := Cactus.new()
		var spread := (float(index) + rng.randf_range(0.15, 0.85)) / float(count)
		spec.x_fraction = lerpf(0.06, 0.94, spread)
		spec.ground_y = rng.randf_range(0.87, 0.91)
		spec.height = rng.randf_range(0.200, 0.356)
		spec.width = rng.randf_range(0.0138, 0.0200)
		spec.arms = rng.randi_range(2, 4)
		spec.random_seed = rng.randi()
		cacti.append(spec)
	pass


func reseed_tufts() -> void:
	tufts.clear()
	for _index in range(42):
		tufts.append(Vector3(rng.randf_range(0.0, 1.0), rng.randf_range(0.84, 0.97), rng.randf_range(0.0038, 0.0113)))
	pass


func reseed_fireflies() -> void:
	fireflies.clear()
	for _index in range(FIREFLY_COUNT):
		var firefly := Firefly.new()
		firefly.home = Vector2(rng.randf_range(0.05, 0.95), rng.randf_range(FIREFLY_MIN_Y, FIREFLY_MAX_Y))
		firefly.phase = rng.randf_range(0.0, TAU)
		firefly.pulse_rate = rng.randf_range(0.55, 1.65)
		firefly.diameter = rng.randf_range(0.0020, 0.0038)
		firefly.brightness = rng.randf_range(0.45, 1.0)
		fireflies.append(firefly)
	pass


func update_static_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("horizon", HORIZON)
	shader_material.set_shader_parameter("overlay_opacity", OVERLAY_OPACITY)
	shader_material.set_shader_parameter("dark_alpha", DARK_ALPHA)
	shader_material.set_shader_parameter("bright_alpha", BRIGHT_ALPHA)
	shader_material.set_shader_parameter("dark_level", DARK_LEVEL)
	shader_material.set_shader_parameter("bright_level", BRIGHT_LEVEL)
	shader_material.set_shader_parameter("moon_center", moon_center)
	shader_material.set_shader_parameter("moon_radius", moon_radius)
	shader_material.set_shader_parameter("sky_seed", sky_seed)
	shader_material.set_shader_parameter("maria_seed", maria_seed)
	shader_material.set_shader_parameter("terrain_seed", terrain_seed)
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


func on_resized() -> void:
	update_static_uniforms()
	if layer != null:
		layer.queue_redraw()
	pass


func rotor_speed() -> float:
	return IDLE_ROTOR_SPEED * (1.0 + response_energy * 0.8 + tool_pulse * 0.6) + rotor_gust * GUST_ROTOR_SPEED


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


func draw_scene(target: CanvasItem) -> void:
	draw_tufts(target)
	draw_windmill(target)
	draw_cacti(target)
	draw_fireflies(target)
	pass


func draw_tufts(target: CanvasItem) -> void:
	var render := size.max(Vector2.ONE)
	for tuft: Vector3 in tufts:
		var base := Vector2(tuft.x * render.x, tuft.y * render.y)
		var blade := tuft.z * render.y
		for branch in range(-2, 3):
			var tip := base + Vector2(float(branch) * blade * 0.28, -blade + absf(float(branch)))
			target.draw_line(base, tip, TUFT_COLOR, 1.0, true)
	pass


func draw_cacti(target: CanvasItem) -> void:
	var render := size.max(Vector2.ONE)
	for spec: Cactus in cacti:
		# The source keeps the cacti clear of the windmill tower.
		if absf(spec.x_fraction - windmill_offset) < 0.12:
			continue
		draw_cactus(target, spec, render)
	pass


func draw_cactus(target: CanvasItem, spec: Cactus, render: Vector2) -> void:
	var center_x := spec.x_fraction * render.x
	var ground_y := spec.ground_y * render.y
	var height := spec.height * render.y
	var width := spec.width * render.y
	draw_capsule(target, Vector2(center_x, ground_y), Vector2(center_x, ground_y - height), width, SILHOUETTE_COLOR)
	var arm_rng := RandomNumberGenerator.new()
	arm_rng.seed = spec.random_seed
	for index in range(spec.arms):
		var side := 1.0 if index % 2 == 0 else -1.0
		var arm_y := ground_y - height * arm_rng.randf_range(0.35, 0.72)
		var reach := width * arm_rng.randf_range(1.4, 2.6)
		var rise := height * arm_rng.randf_range(0.22, 0.42)
		var arm_width := width * arm_rng.randf_range(0.62, 0.80)
		var points := arm_points(center_x, arm_y, side, reach, rise, arm_width)
		for point_index in range(points.size() - 1):
			draw_capsule(target, points[point_index], points[point_index + 1], arm_width, SILHOUETTE_COLOR)
	target.draw_circle(Vector2(center_x, ground_y - height), width * 0.525, SILHOUETTE_COLOR)
	pass


## Source arm path: a quadratic elbow that leaves the trunk and curls upward.
static func arm_points(center_x: float, arm_y: float, side: float, reach: float, rise: float, arm_width: float) -> PackedVector2Array:
	var start := Vector2(center_x, arm_y)
	var control := Vector2(center_x + side * reach, arm_y + arm_width * 0.3)
	var elbow := Vector2(center_x + side * reach, arm_y - rise * 0.4)
	var points := PackedVector2Array()
	for step_index in range(9):
		var t := float(step_index) / 8.0
		points.append(start.lerp(control, t).lerp(control.lerp(elbow, t), t))
	points.append(Vector2(center_x + side * reach, arm_y - rise))
	return points


## Silhouette stroke with round caps, matching the source's ROUND strokeCap on thick lines.
static func draw_capsule(target: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	target.draw_line(from, to, color, width, true)
	target.draw_circle(from, width * 0.5, color)
	target.draw_circle(to, width * 0.5, color)


func draw_windmill(target: CanvasItem) -> void:
	var render := size.max(Vector2.ONE)
	var unit := render.y
	var center_x := windmill_offset * render.x
	var ground_y := unit * 0.92
	var tower_height := unit * 0.244
	var base_half := unit * 0.055
	var top_half := unit * 0.0088
	var hub_y := ground_y - tower_height
	var color := SILHOUETTE_COLOR

	# Tower legs.
	var leg_width := unit * 0.004
	target.draw_line(Vector2(center_x - base_half, ground_y), Vector2(center_x - top_half, hub_y + unit * 0.010), color, leg_width, true)
	target.draw_line(Vector2(center_x + base_half, ground_y), Vector2(center_x + top_half, hub_y + unit * 0.010), color, leg_width, true)

	# Lattice braces.
	var rung_width := maxf(unit * 0.0018, 1.0)
	for index in range(5):
		var t0 := float(index) / 5.0
		var t1 := float(index + 1) / 5.0
		var y0 := lerpf(ground_y, hub_y + unit * 0.010, t0)
		var y1 := lerpf(ground_y, hub_y + unit * 0.010, t1)
		var w0 := lerpf(base_half, top_half, t0)
		var w1 := lerpf(base_half, top_half, t1)
		target.draw_line(Vector2(center_x - w0, y0), Vector2(center_x + w0, y0), color, rung_width, true)
		target.draw_line(Vector2(center_x - w0, y0), Vector2(center_x + w1, y1), color, rung_width, true)
		target.draw_line(Vector2(center_x + w0, y0), Vector2(center_x - w1, y1), color, rung_width, true)

	# Fan rotor: the classic many-bladed water-pump wheel.
	var fan_radius := unit * 0.0425
	var blade_width := maxf(unit * 0.0026, 1.0)
	var blade_count := 14
	for index in range(blade_count):
		var angle := rotor_angle + TAU * float(index) / float(blade_count)
		var inner := Vector2(center_x, hub_y) + Vector2.from_angle(angle) * fan_radius * 0.22
		var outer := Vector2(center_x, hub_y) + Vector2.from_angle(angle) * fan_radius
		target.draw_line(inner, outer, color, blade_width, true)
	target.draw_arc(Vector2(center_x, hub_y), fan_radius, 0.0, TAU, 48, color, maxf(unit * 0.0021, 1.0), true)

	# Hub and tail vane.
	target.draw_circle(Vector2(center_x, hub_y), unit * 0.0056, color)
	var tail_side := 1.0 if windmill_offset < 0.5 else -1.0
	var tail_root := center_x + tail_side * fan_radius * 0.9
	var tail_tip := center_x + tail_side * (fan_radius * 0.9 + unit * 0.0325)
	target.draw_colored_polygon(PackedVector2Array([
		Vector2(tail_root, hub_y - unit * 0.0038),
		Vector2(tail_tip, hub_y - unit * 0.0163),
		Vector2(tail_tip, hub_y + unit * 0.0113),
	]), color)
	pass


func draw_fireflies(target: CanvasItem) -> void:
	var render := size.max(Vector2.ONE)
	for firefly: Firefly in fireflies:
		var brightness := firefly_brightness(firefly)
		if brightness <= 0.01:
			continue
		var pos := firefly_position(firefly, render)
		var radius := firefly.diameter * render.y * 0.5
		for ring in range(6, 0, -1):
			var glow := FIREFLY_GLOW_COLOR
			glow.a = 0.045 * brightness
			target.draw_circle(pos, radius + float(ring) * render.y * 0.00425, glow)
		var core := FIREFLY_CORE_COLOR
		core.a = 0.95 * brightness
		target.draw_circle(pos, radius, core)
	pass


func firefly_position(firefly: Firefly, render: Vector2) -> Vector2:
	var drift_scale := 1.0 + response_energy * 1.8 + tool_pulse * 0.6
	var drift := Vector2(
		sin(elapsed * firefly.pulse_rate * 0.6 + firefly.phase),
		cos(elapsed * firefly.pulse_rate * 0.45 + firefly.phase * 1.7)) * 0.012 * drift_scale
	return (firefly.home + drift) * render


func firefly_brightness(firefly: Firefly) -> float:
	var blink := 0.62 + 0.38 * sin(elapsed * firefly.pulse_rate * 2.1 + firefly.phase)
	var response := 1.0 + tool_pulse * 0.45 + success_pulse * 0.30 - failure_pulse * 0.35
	return maxf(firefly.brightness * blink * response, 0.0)
