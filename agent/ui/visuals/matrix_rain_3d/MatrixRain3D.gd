class_name MatrixRain3D
extends VisualEffect

## 3D Matrix digital rain after lastjung's gemini_experience matrix_rain_3d (three.js):
## https://github.com/lastjung/gemini_experience/blob/main/matrix_rain_3d/index.html
## Hundreds of long glyph columns hang at random depths in front of a perspective camera and
## fall past it. The CPU only moves and projects one quad per column into a single
## [MultiMeshInstance2D] buffer; [MatrixRain3D.gdshader] scrolls a katakana atlas along each quad.
## Reasoning speeds the fall, streamed answers brighten the heads, and each running tool claims a
## near column that turns success or error when the tool ends. Near green rain is the fast outer
## layer; complete transcript sentences from [ChatEntryCursor] fall deeper and slower behind it.

const RAIN_SHADER: Shader = preload("res://agent/ui/visuals/matrix_rain_3d/MatrixRain3D.gdshader")
const COLUMN_COUNT := 700
const COLUMN_HEIGHT := 58.0
const CAMERA_Z := 20.0
const FOV_DEGREES := 70.0
const NEAR_DEPTH := 1.0
const FADE_START_DISTANCE := 10.0
const FADE_END_DISTANCE := 100.0
const FALL_SPEED := 24.0
const BOTTOM_LIMIT := -60.0
const TOP_RESET := 60.0
const RAIN_DEPTH_MIN := 8.0
const RAIN_DEPTH_MAX := 90.0
const TOOL_DEPTH_MIN := 14.0
const TOOL_DEPTH_MAX := 26.0
const LOOK_RANGE := 0.35
const LOOK_DAMPING := 3.0
const END_DROP_SECONDS := 0.6
const END_SPEED_SCALE := 8.0
const DARK_INTENSITY := 1.3
const LIGHT_INTENSITY := 0.5
const BASE_MATRIX_COLOR := Color("42f58d")
const ATLAS_GRID := 16
const ATLAS_CELL := 64
const ATLAS_FONT_SIZE := 44
const ATLAS_SEED := 1999
const GLYPHS := "ﾊﾐﾋｰｳｼﾅﾓﾆｻﾜﾂｵﾘｱﾎﾃﾏｹﾒｴｶｷﾑﾕﾗｾﾈｽﾀﾇﾍｦｲｸｺabcdef0123456789"
const MAX_SENTENCE_STREAMS := 6
const MAX_SENTENCE_CHARS := 48
## Inner band only: model text stays behind the near green curtain and falls more slowly.
const SENTENCE_DEPTH_MIN := 48.0
const SENTENCE_DEPTH_MAX := 82.0
const SENTENCE_FALL_SPEED := 5.4
const SENTENCE_FONT_SHARE := 0.78
## Floats per instance in [member MultiMesh.buffer]: Transform2D (8), color (4), custom (4).
const INSTANCE_STRIDE := 16

enum ToolState { NONE, RUNNING, SUCCESS, FAILED }

## Rasterizing the atlas stalls the main thread for tens of milliseconds and [VisualControl]
## builds a fresh effect per run, so every instance shares one texture.
static var shared_glyph_texture: ImageTexture


## One transcript sentence hanging in world space; [member top_y] is its first glyph and each
## later glyph sits one world unit lower, so the sentence reads downward and its end leads.
class SentenceStream extends RefCounted:
	var text: String = ""
	var x: float = 0.0
	var top_y: float = 0.0
	var z: float = 0.0
	var speed: float = 1.0
	var color: Color = Color.WHITE

var rain: MultiMeshInstance2D
var rain_multimesh: MultiMesh
var rain_material: ShaderMaterial
var glyph_texture: ImageTexture
var instance_buffer := PackedFloat32Array()
var xs := PackedFloat32Array()
var ys := PackedFloat32Array()
var zs := PackedFloat32Array()
var speeds := PackedFloat32Array()
var offsets := PackedFloat32Array()
var brightness := PackedFloat32Array()
var seeds := PackedFloat32Array()
var highlights := PackedFloat32Array()
var tool_states := PackedInt32Array()
var release_pending := PackedByteArray()
var tool_columns: Dictionary[String, int] = {}
var sentences: Array[SentenceStream] = []
var had_sentences := false
var view_basis := Basis.IDENTITY
var focal := 1.0
var rng := RandomNumberGenerator.new()
var scroll_time := 0.0
var flicker_time := 0.0
var reasoning_energy := 0.0
var content_energy := 0.0
var error_pulse := 0.0
var end_speed_scale := 1.0
var ending := false
var yaw := 0.0
var pitch := 0.0
var matrix_color := BASE_MATRIX_COLOR
var tool_color := BASE_MATRIX_COLOR
var success_color := BASE_MATRIX_COLOR
var error_color := BASE_MATRIX_COLOR


func _ready() -> void:
	super._ready()
	create_rain_renderer()
	reset_columns()
	gdf.events.theme_changed.connect(sync_palette)
	gdf.events.theme_color_changed.connect(sync_palette)
	sync_palette()
	pass


func fade_out_seconds() -> float:
	return 0.45


func create_rain_renderer() -> void:
	rain_multimesh = MultiMesh.new()
	rain_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	rain_multimesh.use_colors = true
	rain_multimesh.use_custom_data = true
	rain_multimesh.mesh = column_mesh()
	rain_multimesh.instance_count = COLUMN_COUNT
	instance_buffer.resize(COLUMN_COUNT * INSTANCE_STRIDE)
	if shared_glyph_texture == null:
		shared_glyph_texture = ImageTexture.create_from_image(build_glyph_atlas(Fonts.semibold(), GLYPHS, ATLAS_SEED))
	glyph_texture = shared_glyph_texture
	rain_material = ShaderMaterial.new()
	rain_material.shader = RAIN_SHADER
	rain_material.set_shader_parameter("glyph_atlas", glyph_texture)
	rain_material.set_shader_parameter("atlas_grid", float(ATLAS_GRID))
	rain_material.set_shader_parameter("column_tiles", COLUMN_HEIGHT)
	rain = MultiMeshInstance2D.new()
	rain.name = "MatrixRain3DColumns"
	rain.multimesh = rain_multimesh
	rain.material = rain_material
	# Child rain draws after parent _draw, so the fast green layer stays outside the model text.
	add_child(rain)
	pass


## Explicit 2D quad: local y -0.5 is the top edge with UV.y 0, so a column's projected top and
## bottom map straight onto its basis without QuadMesh's 3D y-up flip.
static func column_mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func reset_columns() -> void:
	xs.resize(COLUMN_COUNT)
	ys.resize(COLUMN_COUNT)
	zs.resize(COLUMN_COUNT)
	speeds.resize(COLUMN_COUNT)
	offsets.resize(COLUMN_COUNT)
	brightness.resize(COLUMN_COUNT)
	seeds.resize(COLUMN_COUNT)
	highlights.resize(COLUMN_COUNT)
	tool_states.resize(COLUMN_COUNT)
	release_pending.resize(COLUMN_COUNT)
	tool_columns.clear()
	for index in range(COLUMN_COUNT):
		ys[index] = rng.randf_range(-50.0, 50.0)
		offsets[index] = rng.randf() * 100.0
		brightness[index] = rng.randf_range(0.5, 1.0)
		seeds[index] = rng.randf()
		place_rain_column(index, rng.randf_range(-50.0, 50.0), false)
		clear_tool_column(index)
	pass


func respawn_column(index: int) -> void:
	if release_pending[index] != 0:
		clear_tool_column(index)
	if tool_states[index] != ToolState.NONE:
		place_near_camera(index)
		return
	ys[index] = TOP_RESET
	place_rain_column(index, rng.randf_range(-60.0, 60.0), true)
	pass


## Near columns (outer) get the highest fall speeds; far columns stay slow so model text can read.
func place_rain_column(index: int, x: float, bias_near: bool) -> void:
	var depth_t := rng.randf()
	if bias_near:
		depth_t *= depth_t
	var depth := lerpf(RAIN_DEPTH_MIN, RAIN_DEPTH_MAX, depth_t)
	xs[index] = x
	zs[index] = CAMERA_Z - depth
	speeds[index] = rain_speed_for_depth(depth)
	pass


## Drops a tool column in close, just above the visible frustum, so it slides into view big.
func place_near_camera(index: int) -> void:
	var depth := rng.randf_range(TOOL_DEPTH_MIN, TOOL_DEPTH_MAX)
	var half_height := tan(deg_to_rad(FOV_DEGREES * 0.5)) * depth
	var aspect := size.x / size.y if size.y > 1.0 else 16.0 / 9.0
	xs[index] = rng.randf_range(-0.6, 0.6) * half_height * aspect
	ys[index] = half_height + COLUMN_HEIGHT * 0.5
	zs[index] = CAMERA_Z - depth
	speeds[index] = rain_speed_for_depth(depth) * rng.randf_range(0.95, 1.1)
	pass


static func rain_speed_for_depth(depth: float) -> float:
	var nearness := 1.0 - clampf(inverse_lerp(RAIN_DEPTH_MIN, RAIN_DEPTH_MAX, depth), 0.0, 1.0)
	return lerpf(0.22, 1.85, nearness * nearness)


func clear_tool_column(index: int) -> void:
	tool_states[index] = ToolState.NONE
	release_pending[index] = 0
	highlights[index] = 0.0
	pass


func on_agent_start(_session_id: int) -> void:
	reset_columns()
	sentences.clear()
	ending = false
	end_speed_scale = 1.0
	reasoning_energy = 0.25
	content_energy = 0.0
	error_pulse = 0.0
	scroll_time = 0.0
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	ending = true
	if StringUtils.is_not_blank(error_message):
		error_pulse = 1.0
	if not is_inside_tree():
		end_speed_scale = END_SPEED_SCALE
		return
	var tween := create_tween()
	tween.tween_property(self, "end_speed_scale", END_SPEED_SCALE, END_DROP_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await tween.finished
	pass


func on_turn_start(_session_id: int) -> void:
	reasoning_energy = maxf(reasoning_energy, 0.35)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_energy = minf(1.0, reasoning_energy + 0.06 + float(chunk.length()) / 260.0)
	else:
		content_energy = minf(1.0, content_energy + 0.05 + float(chunk.length()) / 320.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	content_energy = maxf(content_energy, 0.6)
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if tool_columns.has(tool_call_id) or xs.size() != COLUMN_COUNT:
		return
	var index := find_free_column(tool_call_id)
	tool_columns[tool_call_id] = index
	tool_states[index] = ToolState.RUNNING
	release_pending[index] = 0
	highlights[index] = 1.0
	place_near_camera(index)
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if not tool_columns.has(tool_call_id):
		return
	var index: int = tool_columns[tool_call_id]
	tool_columns.erase(tool_call_id)
	tool_states[index] = ToolState.FAILED if result.is_error else ToolState.SUCCESS
	release_pending[index] = 1
	highlights[index] = 1.0
	if result.is_error:
		error_pulse = maxf(error_pulse, 0.5)
	pass


func find_free_column(tool_call_id: String) -> int:
	var preferred: int = absi(tool_call_id.hash()) % COLUMN_COUNT
	for step: int in range(COLUMN_COUNT):
		var index: int = (preferred + step * 7) % COLUMN_COUNT
		if tool_states[index] == ToolState.NONE:
			return index
	return preferred


func _process(delta: float) -> void:
	if not visible or rain_multimesh == null:
		return
	var frame_delta := minf(delta, 0.1)
	if not ending and sentences.size() < MAX_SENTENCE_STREAMS and not RuntimeManager.runtimes.is_empty():
		var sentence := ChatEntryCursor.take_next_sentence()
		if not sentence.is_empty():
			var kind := sentence.entry.kind if sentence.entry != null else ChatEntry.KIND_AGENT
			spawn_sentence(sentence.text, ChatEntryCursor.color_for_entry_kind(kind))
	advance(frame_delta)
	update_camera(frame_delta, get_local_mouse_position())
	update_instances()
	apply_shader_state()
	if not sentences.is_empty() or had_sentences:
		queue_redraw()
	had_sentences = not sentences.is_empty()
	pass


## Collapses whitespace so each glyph occupies one rain cell, and drops the sentence in the
## deeper inner band so the near green rain stays the fast outer curtain.
func spawn_sentence(text: String, color: Color) -> void:
	var glyphs := text.replace(" ", "").replace("\t", "").replace("\n", "").replace("\r", "").left(MAX_SENTENCE_CHARS)
	if glyphs.is_empty() or sentences.size() >= MAX_SENTENCE_STREAMS:
		return
	var depth := rng.randf_range(SENTENCE_DEPTH_MIN, SENTENCE_DEPTH_MAX)
	var half_height := tan(deg_to_rad(FOV_DEGREES * 0.5)) * depth
	var aspect := size.x / size.y if size.y > 1.0 else 16.0 / 9.0
	var stream := SentenceStream.new()
	stream.text = glyphs
	stream.x = rng.randf_range(-0.75, 0.75) * half_height * aspect
	stream.top_y = half_height + float(glyphs.length())
	stream.z = CAMERA_Z - depth
	stream.speed = rng.randf_range(0.7, 1.0)
	stream.color = color
	sentences.append(stream)
	pass


func advance(delta: float) -> void:
	reasoning_energy = move_toward(reasoning_energy, 0.0, delta * 0.45)
	content_energy = move_toward(content_energy, 0.0, delta * 0.6)
	error_pulse = move_toward(error_pulse, 0.0, delta * 0.8)
	scroll_time += delta * (1.5 + reasoning_energy * 0.8)
	flicker_time += delta
	var fall := FALL_SPEED * (1.0 + reasoning_energy * 1.4) * end_speed_scale * delta
	for index in range(xs.size()):
		ys[index] -= speeds[index] * fall
		if ys[index] < BOTTOM_LIMIT and not ending:
			respawn_column(index)
		var state := tool_states[index]
		if state == ToolState.SUCCESS or state == ToolState.FAILED:
			highlights[index] = move_toward(highlights[index], 0.6, delta * 0.7)
	var sentence_fall := SENTENCE_FALL_SPEED * (1.0 + reasoning_energy * 0.6) * end_speed_scale * delta
	for index in range(sentences.size() - 1, -1, -1):
		var stream := sentences[index]
		stream.top_y -= stream.speed * sentence_fall
		var bottom_edge := -tan(deg_to_rad(FOV_DEGREES * 0.5)) * (CAMERA_Z - stream.z) - 1.0
		if stream.top_y < bottom_edge:
			sentences.remove_at(index)
	pass


## The camera eases toward the pointer like the source's mouse look, with a slow ambient drift
## so the depth still reads when the pointer rests outside the overlay.
func update_camera(delta: float, pointer: Vector2) -> void:
	var view := size.max(Vector2.ONE)
	var look := ((pointer - view * 0.5) / view).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	var target_yaw := -look.x * 2.0 * LOOK_RANGE + sin(flicker_time * 0.13) * 0.06
	var target_pitch := -look.y * 2.0 * LOOK_RANGE * 0.6 + sin(flicker_time * 0.09 + 1.3) * 0.04
	var blend := 1.0 - exp(-LOOK_DAMPING * delta)
	yaw = lerpf(yaw, target_yaw, blend)
	pitch = lerpf(pitch, target_pitch, blend)
	pass


func update_instances() -> void:
	if size.x < 2.0 or size.y < 2.0 or xs.size() != COLUMN_COUNT:
		return
	view_basis = Basis.from_euler(Vector3(pitch, yaw, 0.0)).transposed()
	var center := size * 0.5
	focal = size.y * 0.5 / tan(deg_to_rad(FOV_DEGREES * 0.5))
	var half_column := view_basis * Vector3(0.0, COLUMN_HEIGHT * 0.5, 0.0)
	var base_tint := matrix_color.lerp(error_color, error_pulse * 0.6)
	for index in range(COLUMN_COUNT):
		var offset := index * INSTANCE_STRIDE
		var view_point := view_basis * Vector3(xs[index], ys[index], zs[index] - CAMERA_Z)
		var depth := -view_point.z
		var fade := brightness[index] * (1.0 - smoothstep(FADE_START_DISTANCE, FADE_END_DISTANCE, view_point.length())) * smoothstep(NEAR_DEPTH * 2.0, NEAR_DEPTH * 8.0, depth)
		if fade <= 0.004:
			hide_instance(offset)
			continue
		var top := project(view_point + half_column, center, focal)
		var bottom := project(view_point - half_column, center, focal)
		var width := focal / depth
		var axis := bottom - top
		var length := axis.length()
		var reach := width + 1.0
		var outside := maxf(top.x, bottom.x) < -reach or minf(top.x, bottom.x) > size.x + reach or maxf(top.y, bottom.y) < 0.0 or minf(top.y, bottom.y) > size.y
		if length < 0.5 or outside:
			hide_instance(offset)
			continue
		var direction := axis / length
		var x_axis := Vector2(direction.y, -direction.x) * width
		var origin := (top + bottom) * 0.5
		var tint := column_tint(tool_states[index], base_tint)
		instance_buffer[offset] = x_axis.x
		instance_buffer[offset + 1] = axis.x
		instance_buffer[offset + 2] = 0.0
		instance_buffer[offset + 3] = origin.x
		instance_buffer[offset + 4] = x_axis.y
		instance_buffer[offset + 5] = axis.y
		instance_buffer[offset + 6] = 0.0
		instance_buffer[offset + 7] = origin.y
		instance_buffer[offset + 8] = tint.r
		instance_buffer[offset + 9] = tint.g
		instance_buffer[offset + 10] = tint.b
		instance_buffer[offset + 11] = fade
		instance_buffer[offset + 12] = speeds[index]
		instance_buffer[offset + 13] = offsets[index]
		instance_buffer[offset + 14] = highlights[index]
		instance_buffer[offset + 15] = seeds[index]
	rain_multimesh.buffer = instance_buffer
	pass


func _draw() -> void:
	var center := size * 0.5
	var font := Fonts.semibold()
	var dark := ThemeColor.is_dark_theme()
	for stream: SentenceStream in sentences:
		var last := stream.text.length() - 1
		for index in range(stream.text.length()):
			var view_point := view_basis * Vector3(stream.x, stream.top_y - float(index), stream.z - CAMERA_Z)
			var depth := -view_point.z
			if depth <= NEAR_DEPTH * 2.0:
				continue
			var position := project(view_point, center, focal)
			var font_size := clampi(roundi(focal / depth * SENTENCE_FONT_SHARE), 8, 72)
			if position.y < -font_size or position.y > size.y + font_size:
				continue
			var fade := 1.0 - smoothstep(FADE_START_DISTANCE, FADE_END_DISTANCE, view_point.length())
			var color := stream.color
			var alpha := 0.82
			if index == last:
				color = stream.color.lerp(Color.WHITE, 0.7) if dark else stream.color
				alpha = 1.0
			draw_centered_text(position + Vector2(0.0, font_size * 0.36), stream.text.substr(index, 1), font, font_size, VisualColor.stroke(color, alpha * fade))
	pass


func hide_instance(offset: int) -> void:
	for slot: int in range(INSTANCE_STRIDE):
		instance_buffer[offset + slot] = 0.0
	pass


## Pinhole projection matching three.js PerspectiveCamera: camera looks down -Z, y up.
static func project(view_point: Vector3, center: Vector2, focal: float) -> Vector2:
	var depth := maxf(-view_point.z, NEAR_DEPTH)
	return center + Vector2(view_point.x, -view_point.y) * focal / depth


func column_tint(state: int, base_tint: Color) -> Color:
	match state:
		ToolState.RUNNING:
			return tool_color
		ToolState.SUCCESS:
			return success_color
		ToolState.FAILED:
			return error_color
	return base_tint


func apply_shader_state() -> void:
	if rain_material == null:
		return
	rain_material.set_shader_parameter("scroll_time", scroll_time)
	rain_material.set_shader_parameter("flicker_time", flicker_time)
	rain_material.set_shader_parameter("content_energy", content_energy)
	pass


func sync_palette() -> void:
	## Keep the rain itself classic Matrix green; only dark/light intensity follows theme.
	matrix_color = VisualColor.appearance_color(BASE_MATRIX_COLOR)
	tool_color = VisualColor.appearance_color(BASE_MATRIX_COLOR)
	success_color = VisualColor.appearance_color(Colors.success)
	error_color = VisualColor.appearance_color(Colors.error)
	if rain_material != null:
		var dark := ThemeColor.is_dark_theme()
		rain_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
		rain_material.set_shader_parameter("intensity", DARK_INTENSITY if dark else LIGHT_INTENSITY)
	pass


## Rasterizes [param characters] once and scatters them over a 16 × 16 atlas like the source's
## canvas texture, so the shader's random cell index lands on a varied glyph. Mipmaps double as
## the bloom halo. Every glyph renders before any font page is copied, because rendering later
## glyphs can still write into a page fetched earlier.
static func build_glyph_atlas(font: Font, characters: String, seed_value: int) -> Image:
	var image := Image.create_empty(ATLAS_GRID * ATLAS_CELL, ATLAS_GRID * ATLAS_CELL, false, Image.FORMAT_RGBA8)
	var text_server := TextServerManager.get_primary_interface()
	var size_key := Vector2i(ATLAS_FONT_SIZE, 0)
	var glyphs: Array[Dictionary] = []
	for index in range(characters.length()):
		var glyph := render_glyph(font, characters.substr(index, 1), text_server, size_key)
		if not glyph.is_empty():
			glyphs.append(glyph)
	var pages: Dictionary[String, Image] = {}
	for glyph: Dictionary in glyphs:
		var rid: RID = glyph["rid"]
		var page_index: int = glyph["page"]
		var key := "%d:%d" % [rid.get_id(), page_index]
		if not pages.has(key):
			var page := text_server.font_get_texture_image(rid, size_key, page_index)
			if page != null and page.get_format() != Image.FORMAT_RGBA8:
				page.convert(Image.FORMAT_RGBA8)
			pages[key] = page
		glyph["image"] = pages[key]
	var picker := RandomNumberGenerator.new()
	picker.seed = seed_value
	for slot in range(ATLAS_GRID * ATLAS_GRID if not glyphs.is_empty() else 0):
		var glyph := glyphs[picker.randi() % glyphs.size()]
		var page: Image = glyph["image"]
		if page == null:
			continue
		var uv: Rect2 = glyph["uv"]
		var source := Rect2i(Vector2i(uv.position), Vector2i(mini(ceili(uv.size.x), ATLAS_CELL), mini(ceili(uv.size.y), ATLAS_CELL)))
		source = source.intersection(Rect2i(Vector2i.ZERO, page.get_size()))
		if source.size.x <= 0 or source.size.y <= 0:
			continue
		var origin := Vector2i((slot % ATLAS_GRID) * ATLAS_CELL, (slot / ATLAS_GRID) * ATLAS_CELL)
		image.blit_rect(page, source, origin + (Vector2i(ATLAS_CELL, ATLAS_CELL) - source.size) / 2)
	image.generate_mipmaps()
	return image


static func render_glyph(font: Font, character: String, text_server: TextServer, size_key: Vector2i) -> Dictionary:
	var code := character.unicode_at(0)
	var faces: Array[Font] = [font]
	for fallback: Variant in font.fallbacks:
		if fallback is Font:
			faces.append(fallback)
	for face: Font in faces:
		if not face.has_char(code):
			continue
		face.get_string_size(character, HORIZONTAL_ALIGNMENT_LEFT, -1, ATLAS_FONT_SIZE)
		for rid: RID in face.get_rids():
			var glyph_index := text_server.font_get_glyph_index(rid, ATLAS_FONT_SIZE, code, 0)
			if glyph_index == 0:
				continue
			text_server.font_render_glyph(rid, size_key, glyph_index)
			var page_index := text_server.font_get_glyph_texture_idx(rid, size_key, glyph_index)
			if page_index < 0:
				continue
			return {"rid": rid, "page": page_index, "uv": text_server.font_get_glyph_uv_rect(rid, size_key, glyph_index)}
	return {}
