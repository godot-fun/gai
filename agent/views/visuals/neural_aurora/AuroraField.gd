extends TextureRect

## The isolated viewport accumulates light. Its last draw uses a mipmapped copy for bloom,
## reflections and the glass core. Only the final texture is blended onto the application.
const DIRECTORY := "res://agent/views/visuals/neural_aurora/"
const Score := preload(DIRECTORY + "AuroraScore.gd")
const FLOW := preload(DIRECTORY + "AuroraFlow.gdshader")
const GUESTS := preload(DIRECTORY + "AuroraVisitors.gdshader")
const OPTICS := preload(DIRECTORY + "NeuralAurora.gdshader")
const DISPLAY := preload(DIRECTORY + "AuroraOverlay.gdshader")
const MOTE_COUNT := 24000
const SHEET_COUNT := 3
const MAX_PIXELS := 3840 * 2160
const MAX_EDGE := 8192
const PARKED_SIZE := Vector2i(2, 2)

var stage: SubViewport
var sheets: MultiMeshInstance2D
var motes: MultiMeshInstance2D
var surfaces: MultiMeshInstance2D
var visitors: MultiMeshInstance2D
var guest := ShaderMaterial.new()
var skin := ShaderMaterial.new()
var silk := ShaderMaterial.new()
var dust := ShaderMaterial.new()
var lens := ShaderMaterial.new()
var overlay := ShaderMaterial.new()
var caption: SubViewport
var caption_anchor := Vector2.ZERO
var caption_tracks_core := false
var show_origin := true
var whale_presence := 0.0
var passes: Array[ShaderMaterial] = [silk, dust, lens, skin, guest]


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage = make_buffer()
	caption = make_buffer()
	silk.shader = FLOW
	skin.shader = FLOW
	skin.set_shader_parameter("surfaces", true)
	guest.shader = GUESTS
	dust.shader = FLOW
	dust.set_shader_parameter("particles", true)
	lens.shader = OPTICS
	overlay.shader = DISPLAY
	overlay.set_shader_parameter("caption", caption.get_texture())
	var sheet := QuadMesh.new()
	sheet.subdivide_width = 511
	sheet.subdivide_depth = 63
	sheets = add_batch(sheet, SHEET_COUNT + 1, silk)
	sheets.multimesh.visible_instance_count = SHEET_COUNT
	var patch := QuadMesh.new()
	patch.subdivide_width = 143
	patch.subdivide_depth = 39
	surfaces = add_batch(patch, Score.MAX_PATCHES * 2, skin)
	surfaces.multimesh.visible_instance_count = 0
	var miniature := QuadMesh.new()
	miniature.subdivide_width = 95
	miniature.subdivide_depth = 31
	visitors = add_batch(miniature, int(Score.VISITOR_PATCHES.max()), guest)
	visitors.multimesh.visible_instance_count = 0
	motes = add_batch(QuadMesh.new(), MOTE_COUNT, dust)
	var composite := ColorRect.new()
	composite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite.material = lens
	stage.add_child(composite)
	composite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material = overlay
	texture = stage.get_texture()
	resized.connect(update_rendering)
	visibility_changed.connect(update_rendering)
	update_rendering()
	pass


func make_buffer() -> SubViewport:
	var buffer := SubViewport.new()
	buffer.size = PARKED_SIZE
	buffer.disable_3d = true
	buffer.gui_disable_input = true
	buffer.transparent_bg = true
	buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(buffer)
	return buffer


## Rasterize only when the text or typography changes, even if the glow moves every frame.
func draw_caption(bounds: Vector2, center: Vector2, step_y: float) -> void:
	caption.size = Vector2i(bounds.ceil()).maxi(2)
	caption.render_target_update_mode = SubViewport.UPDATE_ONCE
	caption_anchor = center
	caption_tracks_core = step_y > 0.0
	overlay.set_shader_parameter("caption_center", center)
	overlay.set_shader_parameter("line_step", step_y)
	pass


## All vertex positions come from INSTANCE_ID and UV. The transforms stay immutable.
func add_batch(quad: QuadMesh, count: int, shader: ShaderMaterial) -> MultiMeshInstance2D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = quad
	batch.instance_count = count
	for index in count:
		batch.set_instance_transform_2d(index, Transform2D.IDENTITY)
	var node := MultiMeshInstance2D.new()
	node.multimesh = batch
	node.material = shader
	stage.add_child(node)
	return node


func update_rendering() -> void:
	# VisualControl can keep the last hidden effect around until the next run.
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		stage.size = PARKED_SIZE
		return
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	overlay.set_shader_parameter("canvas_size", size)
	stage.size = stage_size(size)
	var pixels := Vector2(stage.size)
	var span := minf(pixels.x, pixels.y)
	var extent := pixels / span
	sheets.position = pixels * 0.5
	motes.position = sheets.position
	surfaces.position = sheets.position
	visitors.position = sheets.position
	guest.set_shader_parameter("span", span)
	skin.set_shader_parameter("span", span)
	silk.set_shader_parameter("span", span)
	dust.set_shader_parameter("span", span)
	set_uniform("extent", extent)
	pass


## Keep a single scale on both axes, including very wide multi-monitor layouts.
static func stage_size(bounds: Vector2) -> Vector2i:
	var area := maxf(1.0, bounds.x * bounds.y)
	var longest := maxf(1.0, maxf(bounds.x, bounds.y))
	var factor := minf(1.0, minf(sqrt(MAX_PIXELS / area), MAX_EDGE / longest))
	return Vector2i((bounds * factor).floor()).maxi(2)


func sync_palette(accent: Color, success: Color, error: Color, light_theme: bool) -> void:
	set_uniform("accent_color", accent)
	set_uniform("success_color", success)
	set_uniform("error_color", error)
	lens.set_shader_parameter("light_theme", light_theme)
	pass


func show_comet(amount: float) -> void:
	var count := SHEET_COUNT if show_origin else 0
	if amount > 0.0:
		count += 1
	silk.set_shader_parameter("comet_only", not show_origin)
	if sheets.multimesh.visible_instance_count != count:
		sheets.multimesh.visible_instance_count = count
	pass


func set_score(score: Score, completion: float) -> void:
	var current := score.current
	var incoming := score.incoming
	var transition := score.transition
	var gesture := score.gesture
	var seconds := score.elapsed - score.arrival
	set_visitor(score.visitor, seconds, transition, completion)
	# skin_visibility() fades both ends completely. Skip those batches, including
	# incoming geometry that has not yet begun to emerge from the dust.
	var reach := 0.74 if gesture == Score.Gesture.WHIRL else 0.5
	var show_current := transition < reach and completion < 0.55
	var show_next := transition > 1.0 - reach and completion < 0.55
	show_origin = (show_current and int(current.x) == Score.Form.AURORA) or (show_next and int(incoming.x) == Score.Form.AURORA)
	# Let the raised canopy and the diving bell meet in the middle. A direct
	# interpolation would clip the poles of the orbit between unlike heights.
	var origin := Score.anchor(current) * (1.0 - smoothstep(0.0, 0.472, transition))
	origin += Score.anchor(incoming) * smoothstep(0.528, 1.0, transition)
	# Reserve room for wing tips and fins in square and portrait windows.
	origin.x *= lerpf(0.26, 1.0, smoothstep(1.0, 1.51, size.x / maxf(1.0, size.y)))
	if int(current.x) == Score.Form.HORIZON and whale_presence > 0.0:
		# Sink the moon towards the far shore as the whale crests.
		var drift := 0.186 * smoothstep(0.2, 3.1, seconds)
		origin += Vector2(drift if current.z > 0.5 else -drift, 0.051) * whale_presence
	origin *= 1.0 - smoothstep(0.0, 0.52, completion)
	set_uniform(&"origin", origin)
	if caption_tracks_core:
		overlay.set_shader_parameter("caption_center", caption_anchor + origin * minf(size.x, size.y))
	set_uniform(&"act", current)
	set_uniform(&"next_act", incoming)
	set_uniform(&"transition", transition)
	set_uniform(&"gesture", gesture)
	set_uniform(&"alternate", score.cycle % 2 == 1)
	skin.set_shader_parameter("first_patch", 0 if show_current else int(current.w))
	var count := (int(current.w) if show_current else 0) + (int(incoming.w) if show_next else 0)
	if surfaces.multimesh.visible_instance_count != count:
		surfaces.multimesh.visible_instance_count = count
	pass


## Visitors share the same light buffer, including its reflection in the sea.
## No extra draw is submitted during the first cycle or between encounters.
func set_visitor(kind: int, seconds: float, transition: float, completion: float) -> void:
	var amount := smoothstep(0.0, 1.14, seconds) * (1.0 - smoothstep(0.0, 0.36, transition))
	amount *= 1.0 - smoothstep(0.0, 0.39, completion)
	var whale := amount if kind == Score.Visitor.WHALE else 0.0
	if whale != whale_presence:
		whale_presence = whale
		set_uniform("whale_presence", whale)
	var count: int = Score.VISITOR_PATCHES[kind] if amount > 0.0 else 0
	if count != visitors.multimesh.visible_instance_count:
		visitors.multimesh.visible_instance_count = count
	if count > 0:
		guest.set_shader_parameter("visitor", kind)
		guest.set_shader_parameter("visit_time", seconds)
		guest.set_shader_parameter("presence", amount)
	pass


func set_uniform(key: StringName, value: Variant) -> void:
	for shader: ShaderMaterial in passes:
		shader.set_shader_parameter(key, value)
	pass
