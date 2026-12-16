extends Node2D

## Draw light into an isolated plate and add the captions after tone mapping.
## The chat compositor protects existing text and never receives pointer events.
const Flow := preload("TransformerFlow.gd")
const Sequence := preload("TransformerSequence.gd")
const ChatSpace := preload("ChatSpace.gd")
const Lettering := preload("TransformerLettering.gd")
const Imprint := preload("TransformerImprint.gd")
const SIZE := Vector2(1600, 900)
const MATTER := preload("Matter.gdshader")
const WEAVE := preload("Weave.gdshader")
const WAKE_LINES := 144
const PLUME_LINES := 36
const TOOL_STRANDS := 32
const FIRST_LINK := WAKE_LINES + Sequence.CAPACITY * PLUME_LINES
const PAIR_LINES := 12
const APERTURE := preload("Aperture.gdshader")
const SILK := preload("Silk.gdshader")
const OPTIONS := preload("Possibilities.gdshader")
const RETURN := preload("Return.gdshader")
const FORMATION := preload("Formation.gdshader")
const BLOOM := preload("Bloom.gdshader")
const OVERLAY := preload("Overlay.gdshader")

# Both particle counts divide evenly into 120-quad blocks.
const GRAINS_PER_BLOCK := 120

var stage := SubViewport.new()
var sheet := TextureRect.new()
var space := ChatSpace.new()
var lettering := Lettering.new()
var imprint := Imprint.new()
var pass_rect := ColorRect.new()
var warm_index := 0
var batches: Array[MultiMeshInstance2D] = []
var weave: MultiMesh
var rings: MultiMesh
var matter: MultiMesh
var silk: MultiMesh
var options: MultiMesh
var feedback: MultiMesh
var formation: MultiMesh
var paints: Array[ShaderMaterial] = []
var bloom := ShaderMaterial.new()
var overlay := ShaderMaterial.new()
var framed_area := Rect2()
var sites := PackedVector4Array()
var weights := PackedVector4Array()
var layers := PackedVector4Array()
var layer_targets := PackedVector4Array()
var context_target := Vector4.ZERO
var context := Vector4.ZERO
var entropy := 0.0
var activity := Vector4.ZERO
var activity_target := Vector4.ZERO
var last_query := -1
var states := PackedVector4Array()
var spectrum := PackedFloat32Array()
var opening_centers := PackedFloat32Array()
var expanded_centers := PackedFloat32Array()
var active_flow: Flow
var active_session := 0
var last_clock := 0.0


func setup(effect: Control) -> void:
	sites.resize(Sequence.CAPACITY)
	states.resize(Sequence.CAPACITY)
	weights.resize(Sequence.CAPACITY)
	layers.resize(Sequence.LAYERS)
	layer_targets.resize(Sequence.LAYERS)
	spectrum.resize(Sequence.BINS)
	stage.disable_3d = true
	stage.gui_disable_input = true
	stage.handle_input_locally = false
	stage.transparent_bg = true
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	effect.add_child(stage)
	imprint.setup(stage)
	stage.add_child(self)
	var points := grain_mesh()
	var strands := strip_mesh(96)
	weave = add_layer(WEAVE, strands, FIRST_LINK + Sequence.PAIRS * PAIR_LINES)
	matter = add_layer(MATTER, points, 126000 / GRAINS_PER_BLOCK)
	silk = add_layer(SILK, strands, 1296)
	rings = add_layer(APERTURE, strip_mesh(192), Sequence.LAYERS * 48)
	options = add_layer(OPTIONS, strip_mesh(56), Sequence.BINS * 9)
	feedback = add_layer(RETURN, strip_mesh(72), Sequence.CAPACITY * 16 + 36 + Flow.TOOL_SLOTS * TOOL_STRANDS)
	formation = add_layer(FORMATION, points, 30720 / GRAINS_PER_BLOCK)
	bloom.shader = BLOOM
	pass_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pass_rect.size = SIZE
	pass_rect.material = bloom
	add_child(pass_rect)
	add_child(lettering)
	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.texture = stage.get_texture()
	overlay.shader = OVERLAY
	sheet.material = overlay
	effect.add_child(sheet)
	sync_palette()
	pass


## Position comes from the shader, so store the local grain index in X.
## A block shares one identity transform, including on the warm-up pass.
static func grain_mesh() -> ArrayMesh:
	var points := PackedVector2Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in GRAINS_PER_BLOCK:
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			points.append(Vector2(i, 0))
			uv.append(corner)
		for index in [0, 1, 2, 0, 2, 3]:
			indices.append(4 * i + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The strip is reused by hundreds of curves. Both ends have a full tangent
## and each instance gets its own depth, colour and path in the vertex shader.
static func strip_mesh(segments: int) -> ArrayMesh:
	var points := PackedVector2Array()
	for i in segments + 1:
		var u := float(i) / segments
		points.append(Vector2(u, 0.0))
		points.append(Vector2(u, 1.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, arrays)
	return mesh


func add_layer(shader: Shader, mesh: Mesh, count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = mesh
	batch.instance_count = count
	# The vertices are positioned entirely by the shader. Upload identity
	# transforms in one batch instead of crossing the renderer API per grain.
	var transforms := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0])
	while transforms.size() < count * 8:
		transforms.append_array(transforms)
	transforms.resize(count * 8)
	batch.buffer = transforms
	batch.custom_aabb = AABB(Vector3.ZERO, Vector3(SIZE.x, SIZE.y, 1.0))
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("origin", Flow.EXIT)
	paint.set_shader_parameter("bend", Flow.BEND)
	paint.set_shader_parameter("sweep", Flow.SWEEP)
	paint.set_shader_parameter("px", 1.0)
	paint.set_shader_parameter("count", 1)
	if shader == RETURN:
		paint.set_shader_parameter("tool_sites", PackedVector2Array(Flow.TOOL_SITES))
		paint.set_shader_parameter("tool_strands", TOOL_STRANDS)
	if shader == MATTER or shader == FORMATION:
		paint.set_shader_parameter("block_size", GRAINS_PER_BLOCK)
		paint.set_shader_parameter("plate", imprint.plate.get_texture())
	paints.append(paint)
	var layer := MultiMeshInstance2D.new()
	layer.multimesh = batch
	layer.material = paint
	batches.append(layer)
	add_child(layer)
	return batch


## GL compiles on first draw. Exercise one material per frame on a tiny
## hidden plate during takeoff, so touching down needs no new programs.
func warm_next() -> void:
	if warm_index >= batches.size() + 2:
		return
	if warm_index == 0:
		sheet.hide()
		stage.size = Vector2i(64, 36)
	for i in batches.size():
		var layer := batches[i]
		layer.visible = i == warm_index
		if layer.visible:
			layer.multimesh.visible_instance_count = 1
	pass_rect.visible = warm_index >= batches.size()
	pass_rect.material = overlay if warm_index > batches.size() else bloom
	stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	warm_index += 1
	pass


func limit_batches(flow: Flow) -> void:
	var t := flow.opening
	var n := flow.sequence.pieces.size()
	rings.visible_instance_count = rings.instance_count if flow.returned and flow.aperture > 0.001 and flow.revisit < 0.999 else 0
	matter.visible_instance_count = -1
	var lines := WAKE_LINES if t < 2.94 or (flow.closing > 0.0 and not flow.returned) else 0
	if t >= 3.02 and (t <= 7.32 or flow.revisit > 0.001):
		lines = FIRST_LINK + Sequence.row(n) * PAIR_LINES
	elif t > 1.33 and t < 3.02:
		lines = WAKE_LINES + n * PLUME_LINES
	weave.visible_instance_count = lines
	silk.visible_instance_count = silk.instance_count if flow.opening > 5.15 and flow.closing < 0.81 else 0
	options.visible_instance_count = options.instance_count if flow.opening > 7.57 and flow.closing < 0.81 else 0
	var streams := n * 16 if t > 1.39 else 0
	if not flow.selected.is_empty():
		streams = Sequence.CAPACITY * 16 + 36
	if flow.tools.count(null) < Flow.TOOL_SLOTS:
		streams = feedback.instance_count
	feedback.visible_instance_count = streams
	formation.visible_instance_count = formation.instance_count if not flow.selected.is_empty() else 0
	for layer in batches:
		layer.visible = layer.multimesh.visible_instance_count != 0
	pass


func sync_palette() -> void:
	var accent := VisualColor.neon_color(ThemeColor.accent_theme_color())
	for paint in paints:
		paint.set_shader_parameter("accent", accent)
	bloom.set_shader_parameter("night", ThemeColor.is_dark_theme())
	overlay.set_shader_parameter("night", ThemeColor.is_dark_theme())
	lettering.sync_palette()
	pass


func frame(view: Vector2, offset: Vector2 = Vector2.ZERO, protect: bool = true) -> void:
	var fit := maxf(0.01, minf(view.x / SIZE.x, view.y / SIZE.y))
	framed_area = Rect2((offset + (view - SIZE * fit) * 0.5).round(), (SIZE * fit).round())
	pass_rect.show()
	pass_rect.material = bloom
	overlay.set_shader_parameter("live", protect and not lettering.guided)
	place_source()
	# Preserve fine paths on small windows, cap the optical pass on UHD displays.
	var px := clampf(fit, 0.8, 1.6)
	stage.size = Vector2i((SIZE * px).round())
	scale = Vector2(stage.size) / SIZE
	lettering.px = px
	lettering.zoom = clampf(0.79 / fit, 1.0, 1.52)
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	for paint in paints:
		paint.set_shader_parameter("px", px)
		paint.set_shader_parameter("live", not lettering.guided)
	pass


## Include the return point in the composite even when a wide chat places
## it beyond the 16:9 artwork. Keep all 3D-to-page math in canvas units.
func place_source(point: Vector2 = Vector2.INF) -> void:
	if not framed_area.has_area():
		return
	var area := framed_area
	if space.margin.has_area():
		area = area.merge(space.margin)
	if point.is_finite():
		area = area.merge(Rect2(point, Vector2.ZERO).grow(48.0 * framed_area.size.y / SIZE.y))
		overlay.set_shader_parameter("source", (point - framed_area.position) / framed_area.size * SIZE)
	sheet.position = area.position
	sheet.size = area.size
	var offset := (area.position - framed_area.position) / framed_area.size
	var span := area.size / framed_area.size
	overlay.set_shader_parameter("crop", Vector4(offset.x, offset.y, span.x, span.y))
	overlay.set_shader_parameter("anchored", point.is_finite())
	pass


## Keep only a frozen texture for the host's fade. The states effect can live
## until the next request, so release the prompt and reply as soon as it ends.
func stop() -> void:
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	active_flow = null
	active_session = 0
	imprint.reset()
	lettering.flow = null
	lettering.hit_boxes.clear()
	pass


func track(flow: Flow, mouse: Vector2, delta: float) -> void:
	if not framed_area.has_area():
		return
	var point := space.unproject((mouse - framed_area.position) / framed_area.size) * SIZE
	lettering.hovered_step = lettering.chapter_at(point)
	var target := Vector2.ZERO
	var focus := -1
	if sheet.get_rect().has_point(mouse) and Rect2(Vector2.ZERO, SIZE).has_point(point):
		target = 2.0 * point / SIZE - Vector2.ONE
		if flow.opening > Flow.VECTOR_END and flow.closing < 0.0 and flow == active_flow:
			focus = lettering.hit_test(point)
	flow.pointer = flow.pointer.lerp(target, 1.0 - exp(-delta * 4.0))
	flow.inspect(focus)
	pass


func measure(flow: Flow) -> void:
	var pieces := flow.sequence.pieces
	opening_centers.resize(pieces.size())
	expanded_centers.resize(pieces.size())
	lettering.widths.resize(pieces.size())
	var compact := 0.0
	var spread := 0.0
	for i in pieces.size():
		var width := Fonts.medium().get_string_size(Imprint.shorten(pieces[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, Typography.DISPLAY_MEDIUM).x
		lettering.widths[i] = width
		if i > 0 and flow.sequence.spaces[i] != 0:
			compact += 4.0 * Margin.STEP
		opening_centers[i] = compact + width * 0.5
		compact += width
		spread += maxf(82.0, width + 33.0)
		expanded_centers[i] = spread - maxf(82.0, width + 33.0) * 0.5
	var factor := minf(1.42, 1344.0 / maxf(1.0, spread))
	lettering.opening_size = factor
	for i in pieces.size():
		opening_centers[i] = 800.0 + (opening_centers[i] - compact * 0.5) * factor
		expanded_centers[i] = 800.0 + (expanded_centers[i] - spread * 0.5) * factor
	pass


static func port(index: int, count: int, live: bool = false) -> Vector2:
	var slot := float(index) / (count - 1) if count > 1 else 0.5
	var span := minf(1053.0, (count - 1) * 94.0)
	var curve := 31.0 * sin(PI * slot) * minf(1.0, span / 950.0)
	return Vector2(800.0 + span * (slot - 0.5), (712.0 if live else 722.0) + curve)


func arrange(flow: Flow) -> Vector2:
	var count := flow.sequence.pieces.size()
	var t := flow.opening
	var split := smoothstep(0.47, 1.69, t)
	var raise := smoothstep(1.46, 2.92, t)
	var fold := smoothstep(5.17, 6.85, t)
	var scroll := smoothstep(0.73, 1.0, flow.flight) if not flow.selected.is_empty() else 0.0
	var added := flow.incoming.size() - int(flow.continuation)
	var next := mini(count + added, Sequence.CAPACITY)
	var shift := count + added - next
	for i in count:
		var slot := float(i) / (count - 1) if count > 1 else 0.5
		var from := port(i, count, not lettering.guided)
		var to := from - Vector2(80, 12) if i < shift else port(i - shift, next, not lettering.guided)
		var site := from.lerp(to, scroll)
		if fold < 1.0:
			var x := lerpf(opening_centers[i], expanded_centers[i], split)
			var extent := minf(1216.0, (count - 1) * 222.0)
			x = lerpf(x, 800.0 + (slot - 0.5) * extent, raise)
			var y := lerpf(429.0, 592.0 + 47.0 * sin(slot * PI), raise)
			site = Vector2(x, y).lerp(site, fold)
		var alpha := smoothstep(0.0, 0.33, t - slot * 0.27)
		if i < shift or (flow.continuation and i == count - 1):
			alpha *= 1.0 - scroll
		if i >= count - flow.arrived and i < count - 1:
			alpha *= 1.0 - flow.landing
		sites[i] = Vector4(site.x, site.y, alpha, float(i >= count - flow.sequence.emitted))
	return port(next - 1, next, not lettering.guided)


func expose(flow: Flow) -> void:
	var seq := flow.sequence
	limit_batches(flow)
	if active_flow != flow or active_session != flow.session:
		active_flow = flow
		active_session = flow.session
		space = ChatSpace.new()
		lettering.hit_boxes.clear()
		last_clock = flow.clock
		imprint.reset()
		flow.dirty = true
	var changed := flow.dirty or seq.query != last_query
	last_query = seq.query
	if flow.dirty:
		measure(flow)
		for paint in paints:
			paint.set_shader_parameter("vectors", seq.embeddings)
			if paint.shader == MATTER or paint.shader == WEAVE:
				paint.set_shader_parameter("links", seq.links)
		flow.dirty = false
	if imprint.refresh(flow):
		for paint in paints:
			if paint.shader == MATTER:
				paint.set_shader_parameter("letter", imprint.bounds)
				paint.set_shader_parameter("reply", imprint.reply_rect)
				paint.set_shader_parameter("font_px", Typography.DISPLAY_MEDIUM * lettering.opening_size)
			if paint.shader == FORMATION:
				paint.set_shader_parameter("word", imprint.word_rect)
	var destination := arrange(flow)
	var t := flow.opening
	var stamps := Vector4(flow.clock, t, flow.current, maxf(0.0, flow.closing))
	var pulse := Vector4(flow.reasoning, flow.content, flow.turn_wave, flow.finished)
	var flight := Vector4(flow.flight if not flow.selected.is_empty() else -1.0, flow.landing, destination.x, destination.y)
	var eye := Vector4(flow.pointer.x, flow.pointer.y, float(seq.query), flow.drift)
	# The hover target can change with the preview clock paused. In that case
	# display the new values immediately, without drifting on subsequent frames.
	var dt := flow.clock - last_clock
	last_clock = flow.clock
	var jump := dt <= 0.0 and changed
	interpolate(seq, pulse, maxf(0.0, dt), jump)
	var network := flow.network()
	if network > 0.0:
		var depth := flow.depth()
		var first := floori(depth)
		var second := mini(first + 1, Sequence.LAYERS - 1)
		for i in seq.pieces.size():
			var offset := Sequence.LAYERS * i
			states[i] = seq.history[offset + first].lerp(seq.history[offset + second], depth - first)
	var continuation := Vector2(flow.decoding if flow.returned else -1.0, flow.aperture if flow.returned else 0.0)
	overlay.set_shader_parameter("phase", Vector2(continuation.x, stamps.w))
	overlay.set_shader_parameter("shot", space.shot)
	for paint in paints:
		paint.set_shader_parameter("cycle", continuation)
		paint.set_shader_parameter("network", network)
		paint.set_shader_parameter("revisit", flow.revisit)
		if network > 0.0:
			paint.set_shader_parameter("hidden", states)
		paint.set_shader_parameter("stamps", stamps)
		paint.set_shader_parameter("pulse", activity)
		paint.set_shader_parameter("eye", eye)
		paint.set_shader_parameter("flight", flight)
		paint.set_shader_parameter("layers", layers)
		paint.set_shader_parameter("spectrum", spectrum)
		paint.set_shader_parameter("entropy", entropy)
		paint.set_shader_parameter("context", context)
		paint.set_shader_parameter("ports", sites)
		paint.set_shader_parameter("count", seq.pieces.size())
		paint.set_shader_parameter("weights", weights)
		paint.set_shader_parameter("inspect", flow.hover >= 0)
		paint.set_shader_parameter("tools", flow.tool_motion)
	bloom.set_shader_parameter("captions", lettering.guided and lettering.captions)
	lettering.render(flow, sites, weights)
	pass


## A newly appended word changes every downstream value at once. Two
## successive filters ease the sheet into motion after impact. Changing a
## caption on a paused frame must not advance either filter.
func interpolate(seq: Sequence, pulse: Vector4, dt: float, jump: bool) -> void:
	var blend := 1.0 if jump else 1.0 - exp(-10.0 * dt)
	var evolve := 1.0 if jump else 1.0 - exp(-5.9 * dt)
	var shift := 1.0 if jump else 1.0 - exp(-3.53 * dt)
	var beat := 1.0 if jump else 1.0 - exp(-18.0 * dt)
	context_target = context_target.lerp(seq.context, shift)
	context = context.lerp(context_target, shift)
	activity_target = activity_target.lerp(pulse, beat)
	activity = activity.lerp(activity_target, beat)
	entropy = lerpf(entropy, seq.entropy, evolve)
	for i in Sequence.CAPACITY:
		weights[i] = weights[i].lerp(seq.attention[i], blend)
	for i in Sequence.LAYERS:
		layer_targets[i] = layer_targets[i].lerp(seq.layers[i], evolve)
		layers[i] = layers[i].lerp(layer_targets[i], evolve)
	for i in Sequence.BINS:
		spectrum[i] = lerpf(spectrum[i], seq.spectrum[i], blend)
	pass
