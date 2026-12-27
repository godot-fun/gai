class_name VerticalLineGlyphDither
extends VisualEffect

## Slowly tumbling extruded glyph, raymarched and re-rendered as vertical bars whose width tracks
## brightness — a Godot port of CodeRabbit's login background (distilled source:
## statico/cool-web-fx, Unlicense), composited in front of [CyberAmbientOverlay].
##
## Pipeline (maintainers)
## 1. [VerticalDitherSdf] bakes [constant SILHOUETTE_TEXT] into an R8 signed distance field with a
##    Felzenszwalb distance transform. The bake is identical on every run, so it is cached in
##    [member sdf_texture] and shared by all sessions.
## 2. [constant RAYMARCH_SHADER] extrudes that field into a slab and raymarches it while it tumbles,
##    writing lighting and soft occlusion into the red and green channels of [member scene_viewport].
## 3. [constant GLYPH_SHADER] pixelates that image onto a ~51-cell grid; each cell's luminance picks
##    one of nine vertical bars (width 4 px per step). The bars are the only ink — the source page's
##    #101014 background and its headline are deliberately dropped, so the cyber field shows through.
##
## Layout (maintainers)
## - The dither covers a centred square of [constant SHAPE_SIDE_RATIO] × the short surface side;
##   everything outside the slab is transparent, so the square is only a scale reference.
## - Cell size comes from `resolution`: a square surface has aspect 1, exactly like the source's
##   850 × 850 canvas.
##
## Timing
## - The slab tumbles in real time, but the raymarch render target refreshes at
##   [constant STEP_SECONDS] like the ambient field behind it: 96 raymarch steps per pixel are too
##   expensive to repeat at the display frame rate for a shape that turns this slowly.
## - The bake itself runs on the worker pool ([method ExecutorHelper.async_execute_pooled]): the two
##   256² distance transforms cost ~160 ms, which would otherwise stall the frame that starts a run.
##   Only the texture upload returns to the main thread.
##
## Theme
## - The source is dark-only. On the light theme the ink flips to [constant INK_LIGHT] so the bars
##   stay visible instead of painting white on white; [method refresh_ink] follows the switch live.

const RAYMARCH_SHADER: Shader = preload("res://agent/views/visuals/vertical_dither/VerticalDitherRaymarch.gdshader")
const GLYPH_SHADER: Shader = preload("res://agent/views/visuals/vertical_dither/VerticalDitherGlyph.gdshader")
const BACKDROP_SHADER: Shader = preload("res://agent/views/visuals/vertical_dither/VerticalDitherBackdrop.gdshader")

## The silhouette extruded into the slab — swap for any mark.
const SILHOUETTE_TEXT := "GAI"
## Resolution of the baked distance field and of the raymarch render target.
const SDF_SIZE := 256
## Pixel range mapped onto the field's 0..1 range, as the source bakes it.
const SDF_SPREAD := 40.0
## Silhouette font size as a fraction of the field, matching the source's bake.
const SDF_FONT_RATIO := 0.62
## Wider marks are shrunk to keep this much of the field free, so no letter is clipped at the edge.
const SDF_MAX_WIDTH_RATIO := 0.90
## Distance-field uv scale and slab proportions from the source shader.
const SDF_UV_SCALE := 0.42
const SLAB_HALF_THICKNESS := 0.16
const CAMERA_VIEW := 2.4
const RAYMARCH_SIZE := 256
const RAYMARCH_STEPS_PER_SECOND := 24.0
const STEP_SECONDS := 1.0 / RAYMARCH_STEPS_PER_SECOND

## Fraction of the shorter surface side the dither square covers.
const SHAPE_SIDE_RATIO := 0.92
## The source page paints the bars at 0.10 (and the standalone demo lifts it to 0.5). Over chat text
## the bars stay calm but readable, and briefly brighten while an answer streams.
const INK_OPACITY := 0.18
const INK_PULSE := 0.12
const PULSE_DECAY_PER_SECOND := 0.45
const RESULT_SECONDS := 0.85
const STREAM_RELEASE := 1.6
const STREAM_FLOOR := 0.32
const STREAM_CHARACTERS := 24.0
const ASSEMBLY_SECONDS := 0.58
const SWEEP_SECONDS := 2.4
const TOOL_SWEEP_SECONDS := 1.1
const FINAL_SWEEP_SECONDS := 0.32
const SWEEP_INTERVAL := 11.0
const RIPPLE_CAPACITY := CyberAmbientOverlay.WAVE_COUNT + CyberAmbientOverlay.MAX_BURSTS
## The source is dark-only (`#E4E4E7` bars on `#101014`). On the light theme the same bars would be
## invisible, so the ink flips to the dark end of the same zinc ramp — "ink on paper", the same swap
## [EarthDispatch] makes.
const INK_DARK := Color(0.894, 0.894, 0.906)
const INK_LIGHT := Color(0.212, 0.212, 0.235)

## The bake depends only on the constants above, so one field serves every session.
static var sdf_texture: ImageTexture = null
static var glyph_texture: ImageTexture = null

## A single visual can serve several sessions, including tools with identical call IDs.
class SessionActivity extends RefCounted:
	var stream := Vector2.ZERO
	var tools: Dictionary[String, bool] = {}


var sessions: Dictionary[int, SessionActivity] = {}
## Reasoning, answer and tool weights can overlap. Results fade independently.
var activity := Vector3.ZERO
var results := Vector2.ZERO
var stopped := false
var background: CyberAmbientOverlay
var scene_viewport: SubViewport
var raymarch_material: ShaderMaterial
var dither_rect: ColorRect
var dither_material: ShaderMaterial
var backdrop_material: ShaderMaterial
var elapsed_ms: float = 0.0
var frame_accumulator: float = 0.0
var pulse: float = 0.0
var assembly := 0.0
var sweep := 1.0
var sweep_seconds := SWEEP_SECONDS
var sweep_wait := 0.0
var finishing := false
var ripples := PackedVector4Array()
var bands := PackedFloat32Array()
var layout_size: Vector2 = Vector2.ZERO
var baking: bool = false
## Which end of the ink ramp the bars currently use; the app can switch theme mid-run.
var ink_is_dark: bool = true


func fade_in_seconds() -> float:
	return 0.45


func fade_out_seconds() -> float:
	return 0.6


func _ready() -> void:
	super._ready()
	build_layers()
	bake_silhouette()
	pass


## The ambient field is the backdrop; the dither bars are the only foreground ink.
func build_layers() -> void:
	background = CyberAmbientOverlay.new()
	# Sample the crests after the backdrop has advanced on this frame.
	background.process_priority = process_priority - 1
	ripples.resize(RIPPLE_CAPACITY)
	bands.resize(RIPPLE_CAPACITY)
	background.name = "CyberAmbientField"
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.set_visual_visible(true, false)

	scene_viewport = SubViewport.new()
	scene_viewport.name = "RaymarchViewport"
	scene_viewport.size = Vector2i(RAYMARCH_SIZE, RAYMARCH_SIZE)
	scene_viewport.disable_3d = true
	scene_viewport.transparent_bg = false
	scene_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(scene_viewport)
	var slab := ColorRect.new()
	slab.name = "Slab"
	slab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	raymarch_material = ShaderMaterial.new()
	raymarch_material.shader = RAYMARCH_SHADER
	raymarch_material.set_shader_parameter("sdf_size", float(SDF_SIZE))
	raymarch_material.set_shader_parameter("sdf_spread", SDF_SPREAD)
	raymarch_material.set_shader_parameter("sdf_scale", SDF_UV_SCALE)
	raymarch_material.set_shader_parameter("half_thickness", SLAB_HALF_THICKNESS)
	raymarch_material.set_shader_parameter("view_extent", CAMERA_VIEW)
	slab.material = raymarch_material
	scene_viewport.add_child(slab)

	backdrop_material = ShaderMaterial.new()
	backdrop_material.shader = BACKDROP_SHADER
	backdrop_material.set_shader_parameter("ray_tex", scene_viewport.get_texture())
	background.material = backdrop_material

	dither_rect = ColorRect.new()
	dither_rect.name = "DitherBars"
	dither_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dither_material = ShaderMaterial.new()
	dither_material.shader = GLYPH_SHADER
	dither_material.set_shader_parameter("ray_tex", scene_viewport.get_texture())
	dither_material.set_shader_parameter("glyph_tex", glyph_atlas())
	dither_material.set_shader_parameter("glyph_size", Vector2(VerticalDitherSdf.ATLAS_CELL * VerticalDitherSdf.ATLAS_STEPS,
		VerticalDitherSdf.ATLAS_CELL))
	dither_material.set_shader_parameter("ink_opacity", INK_OPACITY)
	dither_material.set_shader_parameter("ink", INK_DARK)
	dither_rect.material = dither_material
	add_child(dither_rect)
	refresh_ink()

	if sdf_texture != null:
		apply_sdf()
	pass


## Bakes the silhouette once. The mask is rasterized in an offscreen viewport because the distance
## transform needs real glyph coverage, then the transform itself runs on the CPU.
func bake_silhouette() -> void:
	if sdf_texture != null or baking:
		return
	baking = true
	var viewport := SubViewport.new()
	viewport.name = "SilhouetteBake"
	viewport.size = Vector2i(SDF_SIZE, SDF_SIZE)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var painter := SilhouettePainter.new()
	painter.text = SILHOUETTE_TEXT
	painter.font = Fonts.bold()
	painter.font_size = silhouette_font_size(painter.font, SILHOUETTE_TEXT, SDF_SIZE)
	painter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(painter)
	add_child(viewport)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var mask := viewport.get_texture().get_image() if is_inside_tree() else null
	viewport.queue_free()
	if mask == null or mask.get_width() != SDF_SIZE:
		# No renderer (headless run): the bars simply stay empty until a real frame exists.
		baking = false
		return
	# Two 256² exact distance transforms are a ~160 ms CPU burst. Keep them off the frame that
	# starts the session; only the texture upload has to happen back on the main thread.
	var field: Image = await ExecutorHelper.async_execute_pooled(
		func() -> Image: return VerticalDitherSdf.encode_mask(mask, SDF_SPREAD))
	if field == null:
		baking = false
		return
	sdf_texture = ImageTexture.create_from_image(field)
	apply_sdf()
	baking = false
	pass


func apply_sdf() -> void:
	if raymarch_material == null or sdf_texture == null:
		return
	raymarch_material.set_shader_parameter("sdf_tex", sdf_texture)
	pass


## The source bakes its mark at 0.62 of the field; a wider mark is shrunk until it fits inside
## [constant SDF_MAX_WIDTH_RATIO] of the square, otherwise the outer letters are clipped by `sd_2d`
## and the slab comes out with sliced-off ends.
static func silhouette_font_size(font: Font, text: String, field_side: int) -> int:
	var font_size := int(round(float(field_side) * SDF_FONT_RATIO))
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var max_width := float(field_side) * SDF_MAX_WIDTH_RATIO
	if text_width <= max_width or text_width <= 0.0:
		return font_size
	return maxi(1, floori(float(font_size) * max_width / text_width))


static func glyph_atlas() -> ImageTexture:
	if glyph_texture == null:
		glyph_texture = ImageTexture.create_from_image(VerticalDitherSdf.glyph_atlas())
	return glyph_texture


func on_agent_start(session_id: int) -> void:
	sessions.clear()
	activity = Vector3.ZERO
	results = Vector2.ZERO
	stopped = false
	elapsed_ms = 0.0
	frame_accumulator = 0.0
	pulse = 0.0
	assembly = 0.0
	sweep = 1.0
	sweep_wait = ASSEMBLY_SECONDS
	finishing = false
	if dither_material != null:
		backdrop_material.set_shader_parameter("assembly", assembly)
		dither_material.set_shader_parameter("glyph_time", 0.0)
		dither_material.set_shader_parameter("assembly", assembly)
		dither_material.set_shader_parameter("dissolving", false)
		dither_material.set_shader_parameter("sweep", sweep)
		apply_activity()
	if background != null:
		background.on_agent_start(session_id)
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	sessions.clear()
	activity = Vector3.ZERO
	stopped = is_user_stop(error_message)
	pulse = 0.0 if stopped else 1.0
	finishing = true
	if stopped:
		results = Vector2.ZERO
		sweep = 1.0
	else:
		results = Vector2(0.0, 1.0) if StringUtils.is_not_blank(error_message) else Vector2(1.0, 0.0)
		start_sweep(FINAL_SWEEP_SECONDS)
	if dither_material != null:
		dither_material.set_shader_parameter("dissolving", true)
		dither_material.set_shader_parameter("sweep", sweep)
		apply_activity()
	if background != null:
		background.on_agent_end(session_id, error_message)
	pass


func on_turn_start(session_id: int) -> void:
	if finishing:
		return
	clear_stream(session_id)
	pulse = maxf(pulse, 0.7)
	if background != null:
		background.on_turn_start(session_id)
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if finishing or chunk.is_empty() or stream_kind not in [OpenAiClient.STREAM_KIND_CONTENT, OpenAiClient.STREAM_KIND_REASONING]:
		return
	var state := session_activity(session_id)
	# Short deltas get a visible floor. Subsequent energy scales with character count.
	var energy := float(chunk.length()) / STREAM_CHARACTERS
	if stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
		state.stream = Vector2(0.0, minf(1.0, maxf(STREAM_FLOOR, state.stream.y) + energy))
		pulse = maxf(pulse, 0.12)
	else:
		state.stream = Vector2(minf(1.0, maxf(STREAM_FLOOR, state.stream.x) + energy), 0.0)
	if background != null:
		background.on_message_update(session_id, chunk, stream_kind)
	pass


func session_activity(session_id: int) -> SessionActivity:
	if not sessions.has(session_id):
		sessions[session_id] = SessionActivity.new()
	return sessions[session_id]


func clear_stream(session_id: int) -> void:
	if sessions.has(session_id):
		sessions[session_id].stream = Vector2.ZERO
	pass


func on_message_complete(session_id: int, _usage: OpenAiUsage) -> void:
	clear_stream(session_id)
	pass


func on_turn_end(session_id: int) -> void:
	clear_stream(session_id)
	pass


func on_session_detached(session_id: int) -> void:
	sessions.erase(session_id)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, args: Dictionary[String, Variant]) -> void:
	if finishing:
		return
	var state := session_activity(session_id)
	state.stream = Vector2.ZERO
	state.tools[tool_call_id] = true
	pulse = minf(1.0, pulse + 0.5)
	# A burst of parallel calls should not keep resetting the beam at the left edge.
	if sweep >= 1.0:
		start_sweep(TOOL_SWEEP_SECONDS)
	else:
		sweep_seconds = minf(sweep_seconds, TOOL_SWEEP_SECONDS)
	if background != null:
		background.on_tool_execution_start(session_id, tool_call_id, tool_name, args)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	if finishing:
		return
	if sessions.has(session_id):
		sessions[session_id].tools.erase(tool_call_id)
	if result.is_error:
		results.y = 1.0
	else:
		results.x = 1.0
	pulse = maxf(pulse, 0.8)
	if background != null:
		background.on_tool_execution_end(session_id, tool_call_id, tool_name, result)
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	layout_shape()
	refresh_ink()
	frame_accumulator += delta
	var steps := 0
	while frame_accumulator >= STEP_SECONDS and steps < 3:
		frame_accumulator -= STEP_SECONDS
		step_field()
		steps += 1
	pass


## Follows the app's light/dark switch while the effect is on screen.
func refresh_ink() -> void:
	if dither_material == null:
		return
	var is_dark := ThemeColor.is_dark_theme()
	if is_dark == ink_is_dark:
		return
	ink_is_dark = is_dark
	dither_material.set_shader_parameter("ink", INK_DARK if is_dark else INK_LIGHT)
	pass


func start_sweep(seconds: float) -> void:
	sweep_seconds = seconds
	sweep = 0.0
	sweep_wait = SWEEP_INTERVAL
	pass


## Delay assembly until the first SDF is ready, including on a cold start.
func step_lighting() -> void:
	assembly = minf(1.0, assembly + STEP_SECONDS / ASSEMBLY_SECONDS)
	sweep_wait -= STEP_SECONDS
	if not finishing and sweep_wait <= 0.0:
		start_sweep(SWEEP_SECONDS)
	sweep = minf(1.0, sweep + STEP_SECONDS / sweep_seconds)
	# Keep the local light and slab on the same 24 Hz clock, even across hidden frames.
	dither_material.set_shader_parameter("glyph_time", elapsed_ms / 1000.0)
	backdrop_material.set_shader_parameter("assembly", assembly)
	dither_material.set_shader_parameter("assembly", assembly)
	dither_material.set_shader_parameter("sweep", sweep)
	sync_ripples()
	pass


## The ambient field fills the control, while the bars occupy a centred square.
func sync_ripples() -> void:
	var count := 0
	for group: Array in [background.waves, background.bursts]:
		for wave: CyberAmbientOverlay.Ripple in group:
			var center := wave.center - dither_rect.position
			ripples[count] = Vector4(center.x, center.y, wave.radius, wave.strength)
			bands[count] = wave.band
			count += 1
	dither_material.set_shader_parameter("ripples", ripples)
	dither_material.set_shader_parameter("bands", bands)
	dither_material.set_shader_parameter("ripple_count", count)
	pass


func step_activity() -> void:
	var target := Vector3.ZERO
	for session_id: int in sessions:
		var state := sessions[session_id]
		target.x = maxf(target.x, state.stream.x)
		target.y = maxf(target.y, state.stream.y)
		if not state.tools.is_empty():
			target.z = 1.0
		state.stream = state.stream.move_toward(Vector2.ZERO, STEP_SECONDS * STREAM_RELEASE)
	activity = activity.move_toward(target, STEP_SECONDS * 4.0)
	results.x = move_toward(results.x, 0.0, STEP_SECONDS / RESULT_SECONDS)
	results.y = move_toward(results.y, 0.0, STEP_SECONDS / RESULT_SECONDS)
	pass


func apply_activity() -> void:
	dither_material.set_shader_parameter("activity", activity)
	dither_material.set_shader_parameter("results", results)
	dither_material.set_shader_parameter("success_ink", Colors.success)
	dither_material.set_shader_parameter("error_ink", Colors.error)
	dither_material.set_shader_parameter("stopped", stopped)
	var strength := maxf(pulse, activity.y * 0.68 + activity.x * 0.24)
	dither_material.set_shader_parameter("ink_opacity", INK_OPACITY + strength * INK_PULSE)
	pass


func step_field() -> void:
	if stopped:
		return
	elapsed_ms += STEP_SECONDS * 1000.0
	pulse = move_toward(pulse, 0.0, STEP_SECONDS * PULSE_DECAY_PER_SECOND)
	if dither_material != null:
		step_activity()
		apply_activity()
	if raymarch_material == null or sdf_texture == null:
		return
	step_lighting()
	raymarch_material.set_shader_parameter("glyph_time", elapsed_ms / 1000.0)
	scene_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func layout_shape() -> void:
	if dither_rect == null or size.x < 1.0 or size.y < 1.0:
		return
	if is_equal_approx(layout_size.x, size.x) and is_equal_approx(layout_size.y, size.y):
		return
	layout_size = size
	var side := minf(size.x, size.y) * SHAPE_SIDE_RATIO
	dither_rect.size = Vector2(side, side)
	dither_rect.position = (size - Vector2(side, side)) * 0.5
	backdrop_material.set_shader_parameter("shape_origin", dither_rect.position)
	backdrop_material.set_shader_parameter("shape_side", side)
	dither_material.set_shader_parameter("resolution", Vector2(side, side))
	pass


## Paints the silhouette white on black so it can be turned into a distance field.
class SilhouettePainter extends Control:
	var text: String = ""
	var font: Font
	var font_size: int = 96

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline := Vector2(size.x * 0.5 - text_size.x * 0.5, size.y * 0.5 + size.y * 0.02 + text_size.y * 0.34)
		draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
		pass
