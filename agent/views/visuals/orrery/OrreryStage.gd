class_name OrreryStage
extends Control

## Stage of [Orrery]: three concentric layers around a hub left of the stage, clipped to
## this control so the beams end at the stage edge.
## - Disc: child layers drawn behind this one (`show_behind_parent`). Four static web layers are
##   painted once in unit-disc space and only re-posed each frame (position, spin, scale, pulse
##   alpha), so 2000 curves cost four transforms. Each runner follows its own web layer; the comet
##   layer stays unspun because comets follow the ring, and also carries the ring shadow.
## - Ring: [OrreryScreen] tiles mapped around the annulus with polar texture coordinates; radial
##   texture x reads outward, so text sits upright on the visible right-hand side.
## - Beams: fine hairlines, travelling shafts, and emitted pulses beyond the outer rail.
## Ring and beams both turn on `orrery.outer_angle`; every radius scales with `orrery.zoom`.

## Cached mesh geometry: keep UI bars and table rules visually straight around the annulus.
const SEGMENTS_PER_TILE := 96
const FLASH_SLOTS_PER_TILE := 32
const WEB_ERROR_PX := 0.6
const RUNNER_TAIL := 6
const PULSE_RAMP := 0.035
const COMET_STEPS := 12
const COMET_HEAD_STEPS := 5
## Ring shadow starts this far inside the rim (unit-disc radius), darkening the web toward the ring.
const SHADOW_INNER := 0.8
const SHADOW_SEGMENTS := 96
## Thousands of overlapping hairlines add up; this keeps the woven field a backdrop to the runners.
const WEB_ALPHA_SCALE := 0.5
const PROCEDURAL_SHADER: Shader = preload("res://agent/views/visuals/orrery/OrreryProcedural.gdshader")

var orrery: Orrery
## Base web then three pulse layers, ordered from slowest to fastest.
## Node2D keeps cached draw commands when rotation and scale change.
var web_layers: Array[Node2D] = []
var runner_layer := MultiMeshInstance2D.new()
var comet_layer: Control
var ring_mesh: MeshInstance2D
var procedural_layer: ColorRect
var procedural_material: ShaderMaterial
## Disc radius (px) when the web layers were last painted; their labels are sized against it.
var web_radius: float = 0.0


func _ready() -> void:
	clip_contents = true
	create_ring_mesh()
	create_procedural_layer()
	for index in range(4):
		var layer := Node2D.new()
		layer.show_behind_parent = true
		add_child(layer)
		layer.draw.connect(draw_web_layer.bind(layer, index - 1))
		web_layers.append(layer)
	create_runner_layer()
	comet_layer = add_disc_layer()
	comet_layer.draw.connect(draw_comets)
	pass


## The screen texture is wrapped by one cached mesh instead of issuing a draw call per ring segment.
func create_ring_mesh() -> void:
	ring_mesh = MeshInstance2D.new()
	ring_mesh.name = "RingMesh"
	build_ring_mesh(Orrery.ring_tiles())
	ring_mesh.z_index = -2
	ring_mesh.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var ring_material := ShaderMaterial.new()
	ring_material.shader = preload("res://agent/views/visuals/orrery/OrreryRing.gdshader")
	ring_material.set_shader_parameter("tiles", float(Orrery.ring_tiles()))
	ring_material.set_shader_parameter("inner_radius", Orrery.DISC_RADIUS_RATIO)
	ring_material.set_shader_parameter("thickness", Orrery.RING_THICKNESS_RATIO)
	ring_mesh.material = ring_material
	add_child(ring_mesh)
	pass


## Rails, dense beam field, and shutdown scan are analytic and update through uniforms only.
func create_procedural_layer() -> void:
	procedural_layer = ColorRect.new()
	procedural_layer.name = "ProceduralLayer"
	procedural_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	procedural_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	procedural_layer.z_index = -1
	procedural_material = ShaderMaterial.new()
	procedural_material.shader = PROCEDURAL_SHADER
	procedural_layer.material = procedural_material
	add_child(procedural_layer)
	pass


func add_disc_layer() -> Control:
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.show_behind_parent = true
	add_child(layer)
	return layer


## Re-poses the disc layers for this frame; repaints the static web only when the stage resizes.
func sync_layers() -> void:
	if orrery == null or web_layers.is_empty():
		return
	sync_ring_mesh()
	sync_procedural_layer()
	var radius := maxf(disc_radius(), 1.0)
	var base_radius := size.y * Orrery.DISC_RADIUS_RATIO
	if absf(base_radius - web_radius) > 1.0:
		web_radius = base_radius
		for layer: Node2D in web_layers:
			layer.queue_redraw()
	for index in range(web_layers.size()):
		var layer := web_layers[index]
		layer.position = hub()
		layer.rotation = orrery.inner_angle + index * orrery.layer_phase
		layer.scale = Vector2(radius, radius)
		var pulse := 1.0 if index == 0 else 0.1 + 0.8 * orrery.layer_env[index - 1]
		layer.modulate = Color(1.0, 1.0, 1.0, pulse * orrery.draw_alpha)
	sync_runners()
	comet_layer.position = hub()
	comet_layer.scale = Vector2(radius, radius)
	comet_layer.queue_redraw()
	pass


func sync_ring_mesh() -> void:
	if ring_mesh == null:
		return
	if ring_mesh.texture == null and orrery.screen_viewport != null:
		ring_mesh.texture = orrery.screen_viewport.get_texture()
	ring_mesh.position = hub()
	ring_mesh.rotation = orrery.outer_angle
	ring_mesh.scale = Vector2.ONE * size.y * orrery.zoom
	ring_mesh.modulate = Color(1.0, 1.0, 1.0, orrery.draw_alpha)
	pass


func build_ring_mesh(tiles: int) -> void:
	var segments := tiles * SEGMENTS_PER_TILE
	var vertices := PackedVector2Array()
	var indices := PackedInt32Array()
	# Polar sampling needs no UV seams, so neighboring wedges share their vertices.
	vertices.resize(segments * 2)
	for segment in range(segments):
		var direction := Vector2.from_angle(TAU * segment / segments)
		var inner := segment * 2
		var next := (inner + 2) % vertices.size()
		vertices[inner] = direction * Orrery.DISC_RADIUS_RATIO
		vertices[inner + 1] = direction * (Orrery.DISC_RADIUS_RATIO + Orrery.RING_THICKNESS_RATIO)
		indices.append_array(PackedInt32Array([inner, inner + 1, next + 1, inner, next + 1, next]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ring_mesh.mesh = mesh
	pass


func sync_procedural_layer() -> void:
	if procedural_material == null:
		return
	procedural_material.set_shader_parameter("stage_size", size)
	procedural_material.set_shader_parameter("hub", hub())
	procedural_material.set_shader_parameter("inner_radius", inner_radius())
	procedural_material.set_shader_parameter("outer_radius", outer_radius())
	procedural_material.set_shader_parameter("rail_width", rail_width())
	procedural_material.set_shader_parameter("outer_angle", orrery.outer_angle)
	procedural_material.set_shader_parameter("draw_alpha", orrery.draw_alpha)
	procedural_material.set_shader_parameter("error_flash", orrery.error_flash)
	procedural_material.set_shader_parameter("turn_pulse", orrery.turn_pulse)
	procedural_material.set_shader_parameter("end_progress", orrery.end_progress if orrery.ending else 0.0)
	procedural_material.set_shader_parameter("ink_color", orrery.palette_ink)
	procedural_material.set_shader_parameter("error_color", orrery.palette_error)
	procedural_material.set_shader_parameter("back_color", orrery.palette_back)
	pass


func disc_radius() -> float:
	return inner_radius() - 1.5


func hub() -> Vector2:
	return Vector2(size.y * Orrery.HUB_X_RATIO, size.y * 0.5)


func inner_radius() -> float:
	return size.y * Orrery.DISC_RADIUS_RATIO * orrery.zoom


func outer_radius() -> float:
	return inner_radius() + size.y * Orrery.RING_THICKNESS_RATIO * orrery.zoom


func rail_width() -> float:
	return size.y * 0.03 * orrery.zoom


func _draw() -> void:
	if orrery == null or size.x < 16.0 or size.y < 16.0:
		return
	draw_beams()
	draw_ring()
	draw_labels()
	pass


func web_color(hue: int, alpha: float) -> Color:
	match hue:
		1:
			return VisualColor.stroke(orrery.palette_hot, alpha)
		2:
			return VisualColor.stroke(orrery.palette_violet, alpha)
	return VisualColor.stroke(orrery.palette_ink, alpha)


## One web layer in unit-disc space ([param layer] -1 is the base). Pulse layers are painted at full
## authored alpha and faded by the layer's modulate, so a pulse never repaints geometry.
func draw_web_layer(canvas: Node2D, layer: int) -> void:
	if orrery == null or web_radius <= 1.0:
		return
	if layer < 0:
		canvas.draw_circle(Vector2.ZERO, 1.0, Color(orrery.palette_screen, 0.55))
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for curve in range(orrery.web_layers.size()):
		if orrery.web_layers[curve] != layer:
			continue
		# Let faint threads recede while keeping colored paths continuous.
		var hue := orrery.web_hues[curve]
		var opacity := orrery.web_alphas[curve]
		var contrast := lerpf(0.58, 1.12, smoothstep(0.04, 0.30, opacity)) if hue == 0 else 1.65
		var color := web_color(hue, opacity * WEB_ALPHA_SCALE * contrast)
		var start := orrery.web_curves[3 * curve]
		var control := orrery.web_curves[3 * curve + 1]
		var finish := orrery.web_curves[3 * curve + 2]
		# Quadratic midpoint error falls with the square of the subdivision count.
		var bend := control.distance_to((start + finish) * 0.5)
		var segments := clampi(ceili(sqrt(0.5 * bend * web_radius * Orrery.ZOOM_MAX / WEB_ERROR_PX)), 4, 36)
		var previous := start
		for step in range(1, segments + 1):
			var next := Orrery.quad_point(start, control, finish, float(step) / segments)
			points.append(previous)
			points.append(next)
			colors.append(color)
			previous = next
	if not points.is_empty():
		canvas.draw_multiline_colors(points, colors)
	if layer < 0:
		draw_web_nodes(canvas)
	pass


## Node markers and dotted ring chains, authored in pixels at `web_radius` then mapped to unit space.
func draw_web_nodes(canvas: Node2D) -> void:
	var px := 1.0 / web_radius
	var font := Orrery.mono_font()
	var label_color := VisualColor.stroke(orrery.palette_ink, 0.5)
	for index in range(orrery.web_nodes.size()):
		var node := orrery.web_nodes[index]
		var at := Vector2(node.x, node.y)
		var color := VisualColor.stroke(orrery.palette_ink, 0.35 + 0.45 * Orrery.hash01(index, 2.0, 9.0))
		canvas.draw_arc(at, node.z * px, 0.0, TAU, 14, color, -1.0)
		if Orrery.hash01(index, 4.0, 1.0) < 0.4:
			canvas.draw_arc(at + Vector2(node.z * 2.2 * px, 0.0), node.z * 0.8 * px, 0.0, TAU, 12, color, -1.0)
		var label := orrery.web_labels[index]
		if not label.is_empty():
			canvas.draw_set_transform(at + Vector2(7.0 * px, 2.0 * px), 0.0, Vector2(px, px))
			canvas.draw_string(font, Vector2.ZERO, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, label_color)
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for chain: Vector3 in orrery.web_chains:
		for index in range(int(chain.z)):
			var angle := chain.y + float(index) * 0.022
			var lead := smoothstep(0.0, 1.0, float(index) / (chain.z - 1.0))
			var chain_color := VisualColor.stroke(orrery.palette_ink.lerp(orrery.palette_hot, 0.48 * lead), 0.24 + 0.56 * lead)
			canvas.draw_arc(Vector2.from_angle(angle) * chain.x, 2.2 * px, 0.0, TAU, 8, chain_color, -1.0)
	pass


## All runners share a strip. Each instance inherits the pose of its curve.
func create_runner_layer() -> void:
	var vertices := PackedVector2Array()
	for step in range(RUNNER_TAIL + 1):
		var t := float(step) / RUNNER_TAIL
		vertices.append(Vector2(t, -1.0))
		vertices.append(Vector2(t, 1.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var strip := ArrayMesh.new()
	strip.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_colors = true
	batch.use_custom_data = true
	batch.mesh = strip
	batch.instance_count = Orrery.RUNNER_COUNT
	var trail_material := ShaderMaterial.new()
	trail_material.shader = preload("res://agent/views/visuals/orrery/OrreryTrail.gdshader")
	runner_layer.material = trail_material
	runner_layer.multimesh = batch
	runner_layer.show_behind_parent = true
	add_child(runner_layer)
	pass


## Grow into the path and fade before the runner switches to a different curve.
static func trail_opacity(t: float, tail: float) -> float:
	return smoothstep(0.0, tail * 0.5, t) * smoothstep(0.0, tail, 1.0 - t)


func sync_runners() -> void:
	var radius := maxf(disc_radius(), 1.0)
	var batch := runner_layer.multimesh
	# Follow the same fading activity values as the instrument bars.
	var thinking := maxf(0.0, orrery.motion.x - orrery.motion.y)
	var accent := orrery.palette_hot.lerp(orrery.palette_violet, 0.7 * thinking)
	for index in range(orrery.runners.size()):
		var runner := orrery.runners[index]
		var tail := clampf(runner.speed * 0.35, 0.02, 0.18)
		var start := maxf(runner.t - tail, 0.0)
		var fade := trail_opacity(runner.t, tail)
		var color := orrery.tint(accent, fade) if runner.accent else orrery.ink(0.62 * fade)
		# Fit the exact quadratic through its endpoints and midpoint in strip coordinates.
		var width := 1.65 if runner.accent else 1.0
		var half_span := (width + 1.0) * 0.5
		# Anchor the bright tip in the full-precision transform. Compatibility renderers
		# can round the relative control and tail coordinates to half floats.
		var tip := orrery.web_point(runner.curve, runner.t)
		var middle := orrery.web_point(runner.curve, (start + runner.t) * 0.5)
		var offset := (orrery.web_point(runner.curve, start) - tip) * radius / half_span
		var control := (middle - tip) * (2.0 * radius / half_span) - offset * 0.5
		# Transform both the origin and the tangent with the web. Cancel the disc scale
		# on the strip itself so zooming keeps the original stroke width in pixels.
		var pose := web_layers[orrery.web_layers[runner.curve] + 1].transform
		batch.set_instance_transform_2d(index, pose.translated_local(tip).scaled_local(Vector2.ONE * (half_span / radius)))
		batch.set_instance_color(index, color)
		batch.set_instance_custom_data(index, Color(control.x, control.y, offset.x, offset.y))
	pass


## Ring shadow, then comets. Unspun: comets follow the ring by rotating with `outer_angle - rot0`.
func draw_comets() -> void:
	if orrery == null:
		return
	draw_ring_shadow()
	var radius := maxf(disc_radius(), 1.0)
	for comet: Orrery.Comet in orrery.comets:
		var span := comet.progress()
		if span.y <= span.x or span.z <= 0.0:
			continue
		var turn := orrery.outer_angle - comet.rot0
		var color := orrery.palette_violet if comet.tint else orrery.palette_ink
		var neck := span.y - (span.y - span.x) * 0.35
		draw_comet_strokes(comet, span.x, span.y, turn, COMET_STEPS, orrery.tint(color, 0.5 * span.z), 1.0 / radius)
		draw_comet_strokes(comet, neck, span.y, turn, COMET_HEAD_STEPS, orrery.tint(color, span.z), 1.7 / radius)
	pass


## Feather both the long stroke and its wider tip along the existing path.
func draw_comet_strokes(comet: Orrery.Comet, from: float, to: float, turn: float, steps: int, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var gradient := PackedColorArray()
	for step in range(steps):
		var k := float(step + 1) / steps
		gradient.append(Color(color, color.a * smoothstep(0.0, 1.0, k)))
	for line: PackedFloat32Array in comet.lines:
		var previous := comet.point(line, from).rotated(turn)
		for step in range(1, steps + 1):
			var next := comet.point(line, lerpf(from, to, float(step) / steps)).rotated(turn)
			points.append(previous)
			points.append(next)
			previous = next
		colors.append_array(gradient)
	comet_layer.draw_multiline_colors(points, colors, width)
	pass


## Darkens the web toward the ring so the disc and the ring read as separate planes.
func draw_ring_shadow() -> void:
	var clear := Color(orrery.palette_back, 0.0)
	var dark := Color(orrery.palette_back, 0.8 * orrery.draw_alpha)
	for index in range(SHADOW_SEGMENTS):
		var a0 := Vector2.from_angle(TAU * float(index) / float(SHADOW_SEGMENTS))
		var a1 := Vector2.from_angle(TAU * float(index + 1) / float(SHADOW_SEGMENTS))
		comet_layer.draw_primitive(PackedVector2Array([a0 * SHADOW_INNER, a0, a1, a1 * SHADOW_INNER]),
			PackedColorArray([clear, dark, dark, clear]), PackedVector2Array())
	pass


## Outer layer, turning with the ring: dense hairlines (a moiré at distance), travelling shafts,
## and pulses emitted by tools and answer tokens.
func draw_beams() -> void:
	var center := hub()
	var start := outer_radius() + rail_width() * 1.6
	var far := start + size.x + size.y
	var fade := 1.0 - orrery.end_progress
	var span := far - start
	var activity := orrery.motion
	var energy := 0.5 + 0.5 * clampf(activity.y + activity.x * 0.5 + activity.z * 0.5, 0.0, 1.0)
	for beam: Vector4 in orrery.beams:
		var angle := beam.x + orrery.outer_angle
		if cos(angle) < -0.2:
			continue
		var head := start + fposmod(beam.w + orrery.beam_travel * beam.z, 1.0) * span
		var tail := maxf(start, head - span * (0.12 + 0.3 * Orrery.hash01(beam.x, beam.y, 2.0)))
		var brightness := (0.25 + 0.6 * Orrery.hash01(beam.x, 1.0, 5.0)) * energy * fade
		draw_shaft(center, angle, beam.y, tail, head, orrery.palette_ink, brightness)
	for pulse: Vector4 in orrery.pulses:
		if pulse.y <= 0.0:
			continue
		var t := pulse.y / Orrery.PULSE_SECONDS
		# Ease through the first few frames, then follow the original deceleration.
		var travel := t * t / (2.0 * PULSE_RAMP) if t < PULSE_RAMP else t - PULSE_RAMP * 0.5
		travel /= 1.0 - PULSE_RAMP * 0.5
		var head := start + span * (1.0 - pow(1.0 - travel, 2.2))
		var tail := maxf(start, head - span * (0.18 + 0.2 * pulse.w))
		var color := orrery.palette_ink
		if pulse.w > 1.5:
			color = orrery.palette_error
		elif pulse.w > 0.5:
			color = orrery.palette_hot
		draw_shaft(center, pulse.x + orrery.outer_angle, pulse.z, tail, head, color, smoothstep(0.0, PULSE_RAMP, t) * (1.0 - t) * fade, true)
	pass


## A radial wedge from [param tail] to [param head]: transparent at the tail, brightest at the head.
func draw_shaft(center: Vector2, angle: float, half_width: float, tail: float, head: float, color: Color, alpha: float, soften_tip: bool = false) -> void:
	if head - tail < 1.0 or alpha <= 0.01:
		return
	var left := Vector2.from_angle(angle - half_width)
	var right := Vector2.from_angle(angle + half_width)
	var dim := orrery.tint(color, 0.0)
	var lit := orrery.tint(color, alpha)
	var peak := head - minf(10.0, (head - tail) * 0.2) if soften_tip else head
	draw_primitive(PackedVector2Array([center + left * tail, center + right * tail, center + right * peak, center + left * peak]),
		PackedColorArray([dim, dim, lit, lit]), PackedVector2Array())
	if soften_tip:
		draw_primitive(PackedVector2Array([center + left * peak, center + right * peak, center + right * head, center + left * head]),
			PackedColorArray([lit, lit, dim, dim]), PackedVector2Array())
	pass


## Dynamic ring overlays stay on the canvas. The tiled screen and static rails live in child GPU layers.
func draw_ring() -> void:
	var center := hub()
	var r1 := inner_radius()
	var r2 := outer_radius()
	var tiles := Orrery.ring_tiles()
	var segments := tiles * FLASH_SLOTS_PER_TILE
	var step := TAU / float(segments)
	draw_ring_flashes(center, r1, r2, step)
	pass


## Ring slots lit by landing comets: a bright inner edge fading outward across the slot.
func draw_ring_flashes(center: Vector2, r1: float, r2: float, step: float) -> void:
	for flash: Vector2 in orrery.ring_flashes:
		var slot := (floorf(flash.x / step) + 0.5) * step + orrery.outer_angle
		var d0 := Vector2.from_angle(slot - step * 0.5)
		var d1 := Vector2.from_angle(slot + step * 0.5)
		var rise := smoothstep(0.0, Orrery.FLASH_RISE, flash.y)
		var strength := 0.8 * Orrery.flash_level(flash.y)
		var reach := lerpf(r1, r2, rise)
		var contact := orrery.palette_ink.lerp(orrery.palette_hot, 0.65 * rise)
		var lit := orrery.tint(contact, 0.52 * strength)
		var dim := orrery.tint(contact, 0.0)
		draw_primitive(PackedVector2Array([center + d0 * r1, center + d0 * reach, center + d1 * reach, center + d1 * r1]),
			PackedColorArray([lit, dim, dim, lit]), PackedVector2Array())
		draw_line(center + d0 * r1, center + d1 * r1, orrery.ink(strength * 1.2), 2.0)
	pass


func draw_labels() -> void:
	var ts := orrery.text_size()
	var summary := StringUtils.format(I18n.t("agent.visuals.tool_summary"), orrery.finished_tools(), orrery.tool_total, orrery.running_tools())
	Orrery.mono_right(self, Vector2(size.x - ts, size.y - ts * 0.6), summary, ts, orrery.ink(0.75))
	# Live indicator with a level slider tracking stream energy.
	var level := clampf(maxf(orrery.motion.x, orrery.motion.y) + orrery.motion.z * 0.3, 0.0, 1.0)
	var slider_end := Vector2(size.x - ts * 4.5, ts * 1.2)
	var slider_start := slider_end - Vector2(ts * 6.0, 0.0)
	draw_line(slider_start, slider_end, orrery.ink(0.3), 1.0)
	draw_line(slider_start, slider_start.lerp(slider_end, level), orrery.ink(0.8), 2.0)
	draw_circle(slider_start.lerp(slider_end, level), ts * 0.3, orrery.ink(0.95))
	var live := 0.5 + 0.25 * orrery.runner_beat + 0.25 * orrery.impact
	draw_circle(slider_start - Vector2(ts * 1.2, 0.0), ts * 0.28, orrery.tint(orrery.palette_hot, live))
	Orrery.mono(self, slider_end + Vector2(ts * 0.8, ts * 0.35), I18n.t("agent.visuals.live"), ts - 1, orrery.ink(0.7))
	var zoom_text := "x%.2f" % orrery.zoom
	Orrery.mono(self, Vector2(ts, size.y - ts * 0.6), zoom_text, ts - 1, orrery.ink(0.5))
	pass
