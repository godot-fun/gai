class_name SnowBus
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Bus 142":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/bus-142
##
## The source subject was the abandoned bus of "Into the Wild"; this version keeps only the bus in
## the snow and drops the story around it, so the effect is named for what it paints: a bus standing
## in a frozen valley. The source loops a thaw cycle that lerps a cold palette into a warm one; here
## the agent run drives that progress instead — a slow ambient drift plus boosts from reasoning,
## tool results and the final message. The sky, fading stars, mountain ridges and horizon glow run
## in one canvas shader; the treeline, ground, the snow-covered bus, the seated figure, the drifting
## snow/embers and a closing line are CPU drawn above it.

const SKY_SHADER: Shader = preload("res://agent/ui/visuals/nature/snow_bus/SnowBusSky.gdshader")
## The source composes on an 800x500 canvas with the horizon at 0.60 of its height.
const SOURCE_HEIGHT := 500.0
const SOURCE_WIDTH := 800.0
const HORIZON := 0.60
## The whole scene is composited into one buffer and drawn once at this alpha, so the dark ground
## band never becomes fully opaque over the transcript behind it.
const OVERLAY_OPACITY := 0.88
## The composited buffer itself is opaque; the display rect applies [constant OVERLAY_OPACITY].
const BUFFER_OPACITY := 1.0
const PARTICLE_COUNT := 200
const TREE_COUNT := 24
const BUS_WIDTH := 140.0
const BUS_HEIGHT := 55.0
const BUS_X := 0.55
## Painted on the bus flank. The source showed the vehicle's fleet number, which belonged to the
## real bus the sketch was about; a snow-covered bus in a generic valley gets a word instead.
const BUS_LABEL := "SNOW"
## The line that fades in as the valley thaws, replacing the source's Into the Wild quote. It has to
## stay short enough to read as one centred line at 17px in the source's 800px frame.
const QUOTE_TEXT := "EVERY WINTER ENDS"
const COLD_TREE_COLOR := Color(20.0 / 255.0, 40.0 / 255.0, 64.0 / 255.0)
const WARM_TREE_COLOR := Color(106.0 / 255.0, 74.0 / 255.0, 48.0 / 255.0)
const COLD_GROUND_COLOR := Color(26.0 / 255.0, 42.0 / 255.0, 68.0 / 255.0)
const WARM_GROUND_COLOR := Color(138.0 / 255.0, 106.0 / 255.0, 64.0 / 255.0)
const COLD_BODY_COLOR := Color(20.0 / 255.0, 25.0 / 255.0, 35.0 / 255.0)
const WARM_BODY_COLOR := Color(40.0 / 255.0, 35.0 / 255.0, 30.0 / 255.0)
const COLD_WINDOW_COLOR := Color(30.0 / 255.0, 40.0 / 255.0, 55.0 / 255.0)
const WARM_WINDOW_COLOR := Color(55.0 / 255.0, 45.0 / 255.0, 35.0 / 255.0)
const COLD_TEXT_COLOR := Color(50.0 / 255.0, 60.0 / 255.0, 75.0 / 255.0)
const WARM_TEXT_COLOR := Color(75.0 / 255.0, 65.0 / 255.0, 50.0 / 255.0)
const COLD_PARTICLE_COLOR := Color(200.0 / 255.0, 220.0 / 255.0, 255.0 / 255.0, 150.0 / 255.0)
const WARM_PARTICLE_COLOR := Color(255.0 / 255.0, 180.0 / 255.0, 60.0 / 255.0, 180.0 / 255.0)


## A pine of the treeline: two stacked triangles in the source, base undulating around the horizon.
class Pine extends RefCounted:
	var x := 0.5
	var y := 0.6
	var height := 50.0
	var width := 20.0


## A snowflake that becomes an ember once the world warms.
class Particle extends RefCounted:
	var position := Vector2.ZERO
	var size := 2.0
	var speed := 20.0
	var drift := 0.0
	var phase := 0.0


## The thawing world above the shader backdrop.
class SceneLayer extends Control:
	var host: SnowBus

	func _draw() -> void:
		if host != null:
			host.draw_scene(self)
		pass


var composite_viewport: SubViewport
var display: TextureRect
var canvas: ColorRect
var shader_material: ShaderMaterial
var layer: SceneLayer
var rng := RandomNumberGenerator.new()
var star_seed := 0.0
var trees: Array[Pine] = []
var particles: Array[Particle] = []
var progress := 0.0
var target_progress := 0.0
var elapsed := 0.0


func _ready() -> void:
	super._ready()
	composite_viewport = SubViewport.new()
	composite_viewport.name = "SnowBusComposite"
	composite_viewport.disable_3d = true
	composite_viewport.transparent_bg = false
	composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite_viewport)

	canvas = ColorRect.new()
	canvas.name = "SnowBusSkyCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader_material = ShaderMaterial.new()
	shader_material.shader = SKY_SHADER
	canvas.material = shader_material
	composite_viewport.add_child(canvas)

	layer = SceneLayer.new()
	layer.name = "SnowBusSceneLayer"
	layer.host = self
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_viewport.add_child(layer)

	display = TextureRect.new()
	display.name = "SnowBusDisplay"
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
	# The source loops a 15 s thaw; a run instead warms slowly on its own and faster with activity.
	target_progress = maxf(target_progress, minf(elapsed / 45.0, 0.80))
	progress = smooth_energy(progress, target_progress, frame_delta, 0.9, 1.4)
	step_particles(frame_delta)
	update_dynamic_uniforms()
	layer.queue_redraw()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	progress = 0.0
	target_progress = 0.0
	reseed_scene()
	update_static_uniforms()
	update_dynamic_uniforms()
	if layer != null:
		layer.queue_redraw()
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	# The thaw completes as the run closes, so the closing line has time to appear.
	target_progress = 1.0
	pass


func on_turn_start(_session_id: int) -> void:
	target_progress = maxf(target_progress, 0.10)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 90.0, 0.05, 0.30)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_progress = minf(target_progress + impulse * 0.25, 0.95)
	else:
		target_progress = minf(target_progress + impulse * 0.35, 1.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_progress = 1.0
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	target_progress = minf(target_progress + 0.06, 1.0)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		target_progress = maxf(target_progress - 0.08, 0.0)
	else:
		target_progress = minf(target_progress + 0.10, 1.0)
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


func set_visual_visible(show: bool, animated: bool) -> void:
	super.set_visual_visible(show, animated)
	if composite_viewport != null:
		composite_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if show else SubViewport.UPDATE_DISABLED
	pass


## Screen pixels per source pixel; the canvas keeps the source's 8:5 proportions.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_HEIGHT


func reseed_scene() -> void:
	rng.randomize()
	star_seed = rng.randf_range(0.0, 1000.0)
	reseed_trees()
	reseed_particles()
	pass


func reseed_trees() -> void:
	trees.clear()
	# The source walks the 800-wide canvas placing pines with random gaps, so the cursor advances
	# in source pixels and is stored as a fraction of the render width.
	var cursor := 10.0
	while cursor < SOURCE_WIDTH and trees.size() < TREE_COUNT:
		var pine := Pine.new()
		pine.x = cursor / SOURCE_WIDTH
		pine.y = HORIZON + rng.randf_range(-0.02, 0.02)
		pine.height = rng.randf_range(30.0, 70.0)
		pine.width = rng.randf_range(12.0, 25.0)
		trees.append(pine)
		cursor += pine.width + rng.randf_range(15.0, 30.0)
	pass


func reseed_particles() -> void:
	particles.clear()
	for _index in range(PARTICLE_COUNT):
		var particle := Particle.new()
		particle.position = Vector2(rng.randf(), rng.randf())
		particle.size = rng.randf_range(1.5, 4.0)
		particle.speed = rng.randf_range(9.0, 36.0)
		particle.drift = rng.randf_range(-9.0, 9.0)
		particle.phase = rng.randf_range(0.0, TAU)
		particles.append(particle)
	pass


## Snow falls while the world is cold and drifts upward as embers once it warms.
func step_particles(delta: float) -> void:
	var direction := lerpf(1.0, -1.0, progress)
	var vertical := delta / SOURCE_HEIGHT
	var horizontal := delta / SOURCE_HEIGHT
	for particle: Particle in particles:
		particle.position.y += particle.speed * direction * vertical
		particle.position.x += (particle.drift + sin(elapsed * 1.2 + particle.phase) * 9.0) * horizontal
		if particle.position.y < 0.0:
			particle.position.y = 1.0
		elif particle.position.y > 1.0:
			particle.position.y = 0.0
		particle.position.x = fposmod(particle.position.x, 1.0)
	pass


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
	shader_material.set_shader_parameter("progress", progress)
	shader_material.set_shader_parameter("elapsed", elapsed)
	pass


static func smooth_energy(current: float, target: float, delta: float, rise_speed: float, fall_speed: float) -> float:
	var speed := rise_speed if target > current else fall_speed
	return lerpf(current, target, 1.0 - exp(-speed * delta))


## Source draw order: treeline, ground, bus, figure, particles, then the quote.
func draw_scene(target: CanvasItem) -> void:
	draw_treeline(target)
	draw_ground(target)
	draw_bus(target)
	draw_figure(target)
	draw_particles(target)
	draw_quote(target)
	pass


func bus_rect() -> Rect2:
	var unit := unit_scale()
	var bus_width := BUS_WIDTH * unit
	return Rect2(BUS_X * size.x - bus_width * 0.5, HORIZON * size.y - BUS_HEIGHT * unit, bus_width, BUS_HEIGHT * unit)


func draw_treeline(target: CanvasItem) -> void:
	var unit := unit_scale()
	var color := COLD_TREE_COLOR.lerp(WARM_TREE_COLOR, progress)
	for pine: Pine in trees:
		var center := Vector2(pine.x * size.x, pine.y * size.y)
		for layer_index in range(2):
			var layer_height := pine.height * 0.6 * unit
			var top_y := center.y - pine.height * unit + float(layer_index) * pine.height * 0.3 * unit
			var layer_width := pine.width * (0.6 + float(layer_index) * 0.25) * unit
			target.draw_colored_polygon(PackedVector2Array([
				Vector2(center.x, top_y),
				Vector2(center.x - layer_width * 0.5, top_y + layer_height),
				Vector2(center.x + layer_width * 0.5, top_y + layer_height)]), color)
	pass


func draw_ground(target: CanvasItem) -> void:
	var color := COLD_GROUND_COLOR.lerp(WARM_GROUND_COLOR, progress)
	target.draw_rect(Rect2(0.0, HORIZON * size.y, size.x, size.y * (1.0 - HORIZON)), color)
	pass


func draw_bus(target: CanvasItem) -> void:
	var unit := unit_scale()
	var body := bus_rect()
	var body_color := COLD_BODY_COLOR.lerp(WARM_BODY_COLOR, progress)
	var window_color := COLD_WINDOW_COLOR.lerp(WARM_WINDOW_COLOR, progress)

	draw_rounded_rect(target, body, Vector4(4.0, 4.0, 0.0, 0.0) * unit, body_color)
	draw_rounded_rect(target, Rect2(body.position + Vector2(6.0, -10.0) * unit, Vector2(body.size.x - 12.0 * unit, 12.0 * unit)), Vector4(4.0, 4.0, 0.0, 0.0) * unit, body_color)

	# Four evenly spaced windows.
	var margin := 12.0 * unit
	var gap := 6.0 * unit
	var window_width := (body.size.x - margin * 2.0 - gap * 3.0) / 4.0
	var window_height := 16.0 * unit
	for index in range(4):
		var window_position := Vector2(body.position.x + margin + float(index) * (window_width + gap), body.position.y + 10.0 * unit)
		draw_rounded_rect(target, Rect2(window_position, Vector2(window_width, window_height)), Vector4(2.0, 2.0, 2.0, 2.0) * unit, window_color)

	# Wheels.
	var wheel_radius := 7.0 * unit
	var wheel_y := body.position.y + body.size.y + wheel_radius * 0.3
	target.draw_circle(Vector2(body.position.x + 25.0 * unit, wheel_y), wheel_radius, body_color)
	target.draw_circle(Vector2(body.position.x + body.size.x - 25.0 * unit, wheel_y), wheel_radius, body_color)

	# The word painted on the flank.
	var text_color := COLD_TEXT_COLOR.lerp(WARM_TEXT_COLOR, progress)
	var font := Fonts.code()
	var font_size := maxi(roundi(11.0 * unit), 1)
	var center := Vector2(body.get_center().x, body.position.y + body.size.y - 14.0 * unit)
	draw_centered(target, BUS_LABEL, font, font_size, center, text_color)
	pass


func draw_figure(target: CanvasItem) -> void:
	var unit := unit_scale()
	var body := bus_rect()
	var roof_y := body.position.y - 10.0 * unit
	var figure_color := COLD_BODY_COLOR.lerp(WARM_BODY_COLOR, progress)
	var head_center := Vector2(BUS_X * size.x + 5.0 * unit, roof_y - 24.0 * unit)

	# Warm glow behind the figure once the world thaws.
	if progress > 0.5:
		var glow_alpha := remap(progress, 0.5, 1.0, 0.0, 40.0 / 255.0)
		var glow_center := Vector2(BUS_X * size.x + 5.0 * unit, roof_y - 18.0 * unit)
		for index in range(4, 0, -1):
			var glow := Color(220.0 / 255.0, 160.0 / 255.0, 60.0 / 255.0, glow_alpha * (1.0 - float(index) * 0.2))
			target.draw_ellipse(glow_center, float(index) * 9.0 * unit, float(index) * 8.0 * unit, glow)

	# Seated silhouette facing right: head plus a torso, thigh and shin.
	target.draw_circle(head_center, 8.0 * unit, figure_color)
	var stroke := 5.0 * unit
	draw_capsule(target, head_center + Vector2(0.0, 8.0 * unit), Vector2(head_center.x + 3.0 * unit, roof_y - 3.0 * unit), stroke, figure_color)
	draw_capsule(target, Vector2(head_center.x + 3.0 * unit, roof_y - 3.0 * unit), Vector2(head_center.x + 12.0 * unit, roof_y - 5.0 * unit), stroke, figure_color)
	draw_capsule(target, Vector2(head_center.x + 12.0 * unit, roof_y - 5.0 * unit), Vector2(head_center.x + 14.0 * unit, roof_y), stroke, figure_color)
	pass


func draw_particles(target: CanvasItem) -> void:
	var color := COLD_PARTICLE_COLOR.lerp(WARM_PARTICLE_COLOR, progress)
	var size_scale := lerpf(1.0, 1.5, progress) * unit_scale()
	for particle: Particle in particles:
		target.draw_circle(Vector2(particle.position.x * size.x, particle.position.y * size.y), particle.size * size_scale * 0.5, color)
	pass


func draw_quote(target: CanvasItem) -> void:
	if progress <= 0.7:
		return
	var alpha := clampf((progress - 0.7) / 0.2, 0.0, 1.0) * (220.0 / 255.0)
	var color := Color(255.0 / 255.0, 255.0 / 255.0, 245.0 / 255.0, alpha)
	var unit := unit_scale()
	draw_centered(target, QUOTE_TEXT, Fonts.code(), maxi(roundi(17.0 * unit), 1), Vector2(size.x * 0.5, size.y * 0.2), color)
	pass


## Text centred on [param center]; [method CanvasItem.draw_string] positions the baseline.
static func draw_centered(target: CanvasItem, text: String, font: Font, font_size: int, center: Vector2, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	target.draw_string(font, center - Vector2(width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


## p5's rounded rect: one radius per corner (top-left, top-right, bottom-right, bottom-left).
static func draw_rounded_rect(target: CanvasItem, rect: Rect2, radii: Vector4, color: Color) -> void:
	var limit := minf(rect.size.x, rect.size.y) * 0.5
	var top_left := clampf(radii.x, 0.0, limit)
	var top_right := clampf(radii.y, 0.0, limit)
	var bottom_right := clampf(radii.z, 0.0, limit)
	var bottom_left := clampf(radii.w, 0.0, limit)
	var points := PackedVector2Array()
	var segments := 6
	append_corner(points, Vector2(rect.position.x + top_left, rect.position.y + top_left), top_left, PI, PI * 1.5, segments)
	append_corner(points, Vector2(rect.position.x + rect.size.x - top_right, rect.position.y + top_right), top_right, PI * 1.5, TAU, segments)
	append_corner(points, Vector2(rect.position.x + rect.size.x - bottom_right, rect.position.y + rect.size.y - bottom_right), bottom_right, 0.0, PI * 0.5, segments)
	append_corner(points, Vector2(rect.position.x + bottom_left, rect.position.y + rect.size.y - bottom_left), bottom_left, PI * 0.5, PI, segments)
	target.draw_colored_polygon(points, color)
	pass


static func append_corner(points: PackedVector2Array, center: Vector2, radius: float, from_angle: float, to_angle: float, segments: int) -> void:
	if radius <= 0.0:
		points.append(center)
		return
	for index in range(segments + 1):
		var angle := lerpf(from_angle, to_angle, float(index) / float(segments))
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)
	pass


## Round capped stroke, matching the source's ROUND strokeCap on the figure.
static func draw_capsule(target: CanvasItem, from: Vector2, to: Vector2, width: float, color: Color) -> void:
	target.draw_line(from, to, color, width, true)
	target.draw_circle(from, width * 0.5, color)
	target.draw_circle(to, width * 0.5, color)
