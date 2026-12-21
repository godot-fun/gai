class_name MatrixRain3D
extends VisualEffect

## Digital rain inspired by lastjung's gemini_experience matrix_rain_3d:
## https://github.com/lastjung/gemini_experience/blob/main/matrix_rain_3d/index.html
##
## Travel down an aisle of code. Each instance is anchored where a stream meets the
## water. Its upright strip, broken reflection and horizontal wake share one clock.
## The camera moves through the field independently of the falling characters.

const RAIN_SHADER: Shader = preload("res://agent/views/visuals/matrix_rain_3d/MatrixRain3D.gdshader")
const HORIZON_SHADER: Shader = preload("res://agent/views/visuals/matrix_rain_3d/MatrixHorizon.gdshader")
const REPLY_SHADER: Shader = preload("res://agent/views/visuals/matrix_rain/MatrixReply.gdshader")
const ReplyAtlas := preload("res://agent/views/visuals/matrix_rain/MatrixReplyAtlas.gd")
const RAIN_COUNT := 480
## Tool columns have their own slots so the visible rain never jumps to a new lane.
const TOOL_COUNT := 8
const COLUMN_COUNT := RAIN_COUNT + TOOL_COUNT
const CAMERA_Z := 20.0
const FOV_DEGREES := 70.0
const DESIGN_ASPECT := 16.0 / 9.0
const NEAR_DEPTH := 1.0
const EYE_HEIGHT := 6.8
const RAIN_DEPTH_MIN := 7.0
const RAIN_DEPTH_MAX := 108.0
const AISLE_HALF_WIDTH := 8.0
const FIELD_HALF_WIDTH := 72.0
const TOOL_DEPTH_MIN := 16.0
const TOOL_DEPTH_MAX := 24.0
const TOOL_SPEED := 24.0
const TOOL_PERIOD := 30.0
const TOOL_RELEASE_SECONDS := 1.2
const LOOK_DAMPING := 3.5
const FALL_SPEED := 15.0
## The wrap spans a whole number of the shader's 30, 40 and 60 cell periods.
const BOTTOM_LIMIT := -60.0
const TOP_RESET := 60.0
const END_DROP_SECONDS := 0.9
const END_SPEED_SCALE := 6.0
const BASE_MATRIX_COLOR := Color("24ff78")
const DEEP_COLOR := Color("00bee8")
const TOOL_COLOR := Color("ffca62")
const ATLAS_GRID := 16
const ATLAS_CELL := 64
const ATLAS_FONT_SIZE := 46
const ATLAS_SEED := 1999
const GLYPHS := "ﾊﾐﾋｰｳｼﾅﾓﾆｻﾜﾂｵﾘｱﾎﾃﾏｹﾒｴｶｷﾑﾕﾗｾﾈｽﾀﾇﾍｦｲｸｺｷﾂﾘﾌﾆﾛﾝｶﾏ01234567890123456789:<>+-=ZXY"
const MAX_SENTENCE_STREAMS := 6
const MAX_SENTENCE_CHARS := 48
const SENTENCE_DEPTH_MIN := 48.0
const SENTENCE_DEPTH_MAX := 72.0
const SENTENCE_FALL_SPEED := 8.0
const SENTENCE_CELL := 1.75
const SENTENCE_INTERVAL := 0.62
## Floats per instance in [member MultiMesh.buffer]: Transform2D (8), color (4), custom (4).
const INSTANCE_STRIDE := 16

enum ToolState { NONE, RUNNING, SUCCESS, FAILED }

## Keep the atlas across runs. VisualControl recreates the effect when it is hidden.
static var shared_glyph_texture: ImageTexture


class SentenceStream extends RefCounted:
	var text: String
	var texture: ImageTexture
	var x: float
	var top_y: float
	var z: float
	var speed: float
	var color: Color
	var entry_kind: String


var horizon_layer: ColorRect
var horizon_material: ShaderMaterial
var rain: MultiMeshInstance2D
var rain_multimesh: MultiMesh
var rain_material: ShaderMaterial
var glyph_texture: ImageTexture
var instance_buffer := PackedFloat32Array()
var xs := PackedFloat32Array()
var ys := PackedFloat32Array()
var zs := PackedFloat32Array()
var speeds := PackedFloat32Array()
var brightness := PackedFloat32Array()
var seeds := PackedFloat32Array()
var highlights := PackedFloat32Array()
var tool_states := PackedInt32Array()
## Session -> tool call ID -> instance. IDs are only unique within a session.
var tool_columns: Dictionary[int, Dictionary] = {}
var next_tool_slot := 0
var sentences: Array[SentenceStream] = []
var had_sentences := false
var sentence_wait := 0.0
var sentence_lane := 0
var rng := RandomNumberGenerator.new()
var elapsed := 0.0
var reasoning_energy := 0.0
var content_energy := 0.0
var glow_energy := Vector2.ZERO
var error_pulse := 0.0
var reply_pulse := 0.0
var departure := 0.0
var end_speed_scale := 1.0
var ending := false
var yaw := 0.0
var pitch := 0.06
var camera_x := 0.0
var horizon := Vector2.ZERO
var view_basis := Basis.IDENTITY
var view_scale := 1.0
var focal := 1.0
var matrix_color := BASE_MATRIX_COLOR
var deep_color := DEEP_COLOR
var tool_color := TOOL_COLOR
var success_color := BASE_MATRIX_COLOR
var error_color := BASE_MATRIX_COLOR


func _ready() -> void:
	super._ready()
	clip_contents = true
	create_rain_renderer()
	reset_columns()
	sync_palette()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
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
	horizon_material = create_atlas_material(HORIZON_SHADER)
	horizon_layer = ColorRect.new()
	horizon_layer.name = "DistantRain"
	horizon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizon_layer.material = horizon_material
	horizon_layer.show_behind_parent = true
	add_child(horizon_layer)
	rain_material = create_atlas_material(RAIN_SHADER)
	rain_material.set_shader_parameter("eye_height", EYE_HEIGHT)
	rain = MultiMeshInstance2D.new()
	rain.name = "MatrixRain3DColumns"
	rain.multimesh = rain_multimesh
	rain.material = rain_material
	add_child(rain)
	var reply_material := ShaderMaterial.new()
	reply_material.shader = REPLY_SHADER
	material = reply_material
	pass


func create_atlas_material(shader: Shader) -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = shader
	result.set_shader_parameter("glyph_atlas", glyph_texture)
	result.set_shader_parameter("atlas_grid", float(ATLAS_GRID))
	result.set_shader_parameter("cell_pixels", float(ATLAS_CELL))
	return result


## The two quads share the same waterline origin. UV.y in [0, 1] is the vertical
## strip and its reflection, [2, 3] is the footprint on the horizontal plane.
static func column_mesh() -> ArrayMesh:
	var corners := PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN])
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	for plane in 2:
		for corner: Vector2 in corners:
			vertices.append(corner - Vector2.ONE * 0.5)
			uvs.append(corner + Vector2.DOWN * (2.0 * plane))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func reset_columns() -> void:
	xs.resize(COLUMN_COUNT)
	ys.resize(COLUMN_COUNT)
	zs.resize(COLUMN_COUNT)
	speeds.resize(COLUMN_COUNT)
	brightness.resize(COLUMN_COUNT)
	seeds.resize(COLUMN_COUNT)
	highlights.resize(COLUMN_COUNT)
	tool_states.resize(COLUMN_COUNT)
	tool_columns.clear()
	tool_states.fill(ToolState.NONE)
	highlights.fill(0.0)
	next_tool_slot = 0
	var phase := rng.randf()
	for index in RAIN_COUNT:
		var layer := (float(index) + rng.randf()) / RAIN_COUNT
		var side := -1.0 if index % 2 == 0 else 1.0
		# Stagger adjacent depths across both banks to avoid a random clump at the lens.
		var lane := fposmod(phase + floorf(index * 0.5) * 0.618034 + rng.randf_range(-0.035, 0.035), 1.0)
		xs[index] = side * lerpf(AISLE_HALF_WIDTH, FIELD_HALF_WIDTH, lane)
		ys[index] = rng.randf_range(-55.0, 55.0)
		zs[index] = CAMERA_Z - lerpf(RAIN_DEPTH_MIN, RAIN_DEPTH_MAX, layer)
		seeds[index] = rng.randf()
		brightness[index] = rng.randf_range(0.46, 1.0)
		speeds[index] = rain_speed_for_depth(CAMERA_Z - zs[index])
	pass


static func rain_speed_for_depth(depth: float) -> float:
	var near := 1.0 - clampf(inverse_lerp(RAIN_DEPTH_MIN, RAIN_DEPTH_MAX, depth), 0.0, 1.0)
	return 0.47 + 0.65 * near * near


func respawn_column(index: int) -> void:
	if index < RAIN_COUNT:
		# Keep the fraction of the frame past the wrap to avoid a pause at impact.
		ys[index] += TOP_RESET - BOTTOM_LIMIT
	else:
		tool_states[index] = ToolState.NONE
		highlights[index] = 0.0
	pass


func on_agent_start(_session_id: int) -> void:
	reset_columns()
	sentences.clear()
	sentence_wait = 0.0
	sentence_lane = 0
	ending = false
	departure = 0.0
	end_speed_scale = 1.0
	reasoning_energy = 0.25
	content_energy = 0.0
	glow_energy = Vector2.ZERO
	error_pulse = 0.0
	reply_pulse = 0.0
	elapsed = 0.0
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	ending = true
	if StringUtils.is_not_blank(error_message) and not is_user_stop(error_message):
		error_pulse = 1.0
	if not is_inside_tree():
		end_speed_scale = END_SPEED_SCALE
		return
	# A queued run can reuse this effect during the exit. Only advance() moves
	# the simulation, so a previous run can never accelerate the next one.
	await get_tree().create_timer(END_DROP_SECONDS).timeout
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
	reply_pulse = 1.0
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var claims: Dictionary = tool_columns.get(session_id, {})
	if claims.has(tool_call_id) or xs.size() != COLUMN_COUNT:
		return
	var index := available_tool_column()
	if index < 0:
		return
	var slot := index - RAIN_COUNT
	next_tool_slot = (slot + 1) % TOOL_COUNT
	claims[tool_call_id] = index
	tool_columns[session_id] = claims
	tool_states[index] = ToolState.RUNNING
	highlights[index] = 1.0
	var depth := rng.randf_range(TOOL_DEPTH_MIN, TOOL_DEPTH_MAX)
	var side := 1.0 if slot % 2 == 0 else -1.0
	xs[index] = depth * side * (0.43 + 0.16 * floorf(slot * 0.5))
	zs[index] = CAMERA_Z - depth
	ys[index] = EYE_HEIGHT + depth * 0.68
	pass


## During a burst, reuse the faintest completed wake only if all slots are occupied.
func available_tool_column() -> int:
	var oldest := -1
	for step in TOOL_COUNT:
		var index := RAIN_COUNT + (next_tool_slot + step) % TOOL_COUNT
		if tool_states[index] == ToolState.NONE:
			return index
		if tool_states[index] == ToolState.RUNNING:
			continue
		if oldest < 0 or highlights[index] < highlights[oldest]:
			oldest = index
	return oldest


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var claims: Dictionary = tool_columns.get(session_id, {})
	var index: int = claims.get(tool_call_id, -1)
	if index < 0:
		return
	claims.erase(tool_call_id)
	if claims.is_empty():
		tool_columns.erase(session_id)
	tool_states[index] = ToolState.FAILED if result.is_error else ToolState.SUCCESS
	# Even a tool that finished in one frame leaves a visible impact.
	ys[index] = clampf(ys[index], 0.0, 4.0)
	pass


func on_session_detached(session_id: int) -> void:
	var claims: Dictionary = tool_columns.get(session_id, {})
	for index: int in claims.values():
		respawn_column(index)
	tool_columns.erase(session_id)
	pass


func _process(delta: float) -> void:
	if not visible or rain_multimesh == null:
		return
	var frame_delta := minf(delta, 0.1)
	sentence_wait = maxf(0.0, sentence_wait - frame_delta)
	if not ending and sentence_wait <= 0.0 and sentences.size() < MAX_SENTENCE_STREAMS and not RuntimeManager.runtimes.is_empty():
		var sentence := ChatEntryCursor.take_next_sentence()
		if not sentence.is_empty():
			var kind := sentence.entry.kind if sentence.entry != null else ChatEntry.KIND_AGENT
			spawn_sentence(sentence.text, ChatEntryCursor.color_for_entry_kind(kind), kind)
			sentence_wait = SENTENCE_INTERVAL
		else:
			sentence_wait = 0.12
	advance(frame_delta)
	update_camera(frame_delta, get_local_mouse_position())
	update_instances()
	apply_shader_state()
	if not sentences.is_empty() or had_sentences:
		queue_redraw()
	had_sentences = not sentences.is_empty()
	pass


## Bake once and project a single strip per sentence. The shared atlas writes
## bottom-first, so reverse the input to keep the transcript readable downward.
func spawn_sentence(text: String, color: Color, entry_kind: String = "") -> void:
	var glyphs := text.replace(" ", "").replace("\t", "").replace("\n", "").replace("\r", "").left(MAX_SENTENCE_CHARS)
	if glyphs.is_empty() or sentences.size() >= MAX_SENTENCE_STREAMS:
		return
	var depth := rng.randf_range(SENTENCE_DEPTH_MIN, SENTENCE_DEPTH_MAX)
	var stream := SentenceStream.new()
	stream.text = glyphs
	stream.texture = ReplyAtlas.build_reply_texture(glyphs.reverse(), ReplyAtlas.reply_cell_size())
	stream.entry_kind = entry_kind
	var side := 1.0 if sentence_lane % 2 == 0 else -1.0
	stream.x = side * depth * (0.36 + floorf(sentence_lane * 0.5) * 0.23)
	sentence_lane = (sentence_lane + 1) % MAX_SENTENCE_STREAMS
	stream.top_y = depth * 0.78 + float(glyphs.length()) * SENTENCE_CELL
	stream.z = CAMERA_Z - depth
	stream.speed = rng.randf_range(0.85, 1.1)
	stream.color = color
	sentences.append(stream)
	pass


func advance(delta: float) -> void:
	elapsed += delta
	reasoning_energy = move_toward(reasoning_energy, 0.0, delta * 0.45)
	content_energy = move_toward(content_energy, 0.0, delta * 0.6)
	glow_energy = glow_energy.lerp(Vector2(reasoning_energy, content_energy), 1.0 - exp(-delta * 6.0))
	reply_pulse = move_toward(reply_pulse, 0.0, delta * 0.59)
	if ending:
		departure += delta / END_DROP_SECONDS
		end_speed_scale = lerpf(1.0, END_SPEED_SCALE, minf(1.0, departure * departure))
	if xs.size() == COLUMN_COUNT:
		advance_columns(delta)
		advance_tools(delta)
	var sentence_fall := SENTENCE_FALL_SPEED * (1.0 + reasoning_energy * 0.6) * end_speed_scale * delta
	for index in range(sentences.size() - 1, -1, -1):
		var stream := sentences[index]
		stream.top_y -= stream.speed * sentence_fall
		if stream.top_y < -EYE_HEIGHT:
			sentences.remove_at(index)
	pass


func advance_columns(delta: float) -> void:
	var fall := FALL_SPEED * (1.0 + reasoning_energy * 0.95) * end_speed_scale * delta
	var travel := (1.55 + reasoning_energy * 1.7) * end_speed_scale * delta
	for index in RAIN_COUNT:
		zs[index] += travel
		if zs[index] > CAMERA_Z - RAIN_DEPTH_MIN:
			zs[index] -= RAIN_DEPTH_MAX - RAIN_DEPTH_MIN
		speeds[index] = rain_speed_for_depth(CAMERA_Z - zs[index])
		ys[index] -= speeds[index] * fall
		if ys[index] < BOTTOM_LIMIT and not ending:
			respawn_column(index)
	pass


func advance_tools(delta: float) -> void:
	for index in range(RAIN_COUNT, COLUMN_COUNT):
		var state := tool_states[index]
		if state == ToolState.NONE:
			continue
		ys[index] -= delta * TOOL_SPEED
		if state == ToolState.RUNNING:
			if ys[index] < -TOOL_PERIOD * 0.5:
				ys[index] += TOOL_PERIOD
		else:
			highlights[index] = move_toward(highlights[index], 0.0, delta / TOOL_RELEASE_SECONDS)
			if highlights[index] <= 0.0:
				respawn_column(index)
	pass


func update_camera(delta: float, pointer: Vector2) -> void:
	var view := size.max(Vector2.ONE)
	var look := ((pointer - view * 0.5) / view).clamp(Vector2(-0.5, -0.5), Vector2(0.5, 0.5))
	var blend := 1.0 - exp(-LOOK_DAMPING * delta)
	var swing := minf(view.aspect(), 1.0)
	yaw = lerpf(yaw, (-look.x * 0.22 + sin(elapsed * 0.22) * 0.036) * swing, blend)
	pitch = lerpf(pitch, 0.06 - look.y * 0.2 + sin(elapsed * 0.31) * 0.034, blend)
	camera_x = lerpf(camera_x, (look.x * 3.2 + sin(elapsed * 0.32 + 0.3) * 1.4) * swing, blend)
	pass


## Screen pixels per world unit, measured at each column's contact with the water.
## A common vertical vanishing point leans the strips inwards as the camera looks up.
func update_instances() -> void:
	if size.x < 2.0 or size.y < 2.0 or xs.size() != COLUMN_COUNT:
		return
	view_basis = Basis(Vector3.UP, -yaw)
	focal = size.y * 0.5 / tan(deg_to_rad(FOV_DEGREES * 0.5))
	horizon = size * 0.5 + Vector2.DOWN * pitch * focal
	var half_span := size.x * 0.5 / focal
	view_scale = size.aspect() / DESIGN_ASPECT
	var bank_scale := maxf(0.78, view_scale)
	var radius := minf(size.x * 0.225, size.y * 0.165)
	var vanishing := project(view_basis * Vector3(-camera_x, -EYE_HEIGHT, -RAIN_DEPTH_MAX), horizon, focal)
	horizon_layer.size = Vector2(radius * 6.0, size.y)
	horizon_layer.position = Vector2(vanishing.x - radius * 3.0, 0.0)
	horizon_material.set_shader_parameter("waterline", Vector2(vanishing.y, size.y) / radius)
	project_columns(bank_scale, half_span, vanishing.x, radius)
	pass


func project_columns(bank_scale: float, half_span: float, center_x: float, radius: float) -> void:
	var base_tint := matrix_color.lerp(error_color, error_pulse * 0.72)
	var left_impact := Color.TRANSPARENT
	var right_impact := Color.TRANSPARENT
	var narrow := 1.0 - smoothstep(0.82, 1.6, size.aspect())
	for index in COLUMN_COUNT:
		var offset := index * INSTANCE_STRIDE
		var tool_slot := index >= RAIN_COUNT
		if tool_slot and tool_states[index] == ToolState.NONE:
			hide_column(offset)
			continue
		var scale_x := view_scale if tool_slot else bank_scale
		var distance := CAMERA_Z - zs[index]
		var point := view_basis * Vector3(xs[index] * scale_x - camera_x, 0.0, -distance)
		var depth := -point.z
		var angle := point.x / maxf(depth, NEAR_DEPTH)
		if tool_slot and narrow > 0.0:
			# In portrait, keep tool trails on either side of the opening while the
			# camera pans. The same lane retains its depth and falling phase.
			var side := signf(xs[index])
			var lane := floorf((index - RAIN_COUNT) * 0.5) / (TOOL_COUNT * 0.5 - 1.0)
			var screen_x := lerpf(center_x + side * radius * 1.29, horizon.x + side * size.x * 0.42, lane)
			angle = lerpf(angle, (screen_x - horizon.x) / focal, narrow)
		if depth < NEAR_DEPTH or absf(angle) > half_span * 1.18 + 4.0 / depth:
			hide_column(offset)
			continue
		var fade: float
		var tint: Color
		if tool_slot:
			fade = highlights[index]
			tint = column_tint(tool_states[index], base_tint)
			# Each side of the distant arc echoes its most recent landing.
			if tool_states[index] != ToolState.RUNNING:
				if xs[index] < 0.0 and fade > left_impact.a:
					left_impact = Color(tint, fade)
				elif xs[index] > 0.0 and fade > right_impact.a:
					right_impact = Color(tint, fade)
		else:
			var fog := smoothstep(15.0, RAIN_DEPTH_MAX, depth)
			var bank := smoothstep(0.78, 2.65, absf(horizon.x + angle * focal - center_x) / radius)
			fade = brightness[index] * (1.0 - 0.85 * fog) * (0.12 + 0.88 * bank) * 0.85
			fade *= smoothstep(RAIN_DEPTH_MIN, 13.0, distance) * (1.0 - smoothstep(90.0, RAIN_DEPTH_MAX, distance))
			tint = base_tint.lerp(deep_color, fog * 0.75 + seeds[index] * 0.24)
		if fade < 0.001:
			hide_column(offset)
			continue
		var unit := focal / depth
		var slope := pitch * angle
		instance_buffer[offset] = unit
		instance_buffer[offset + 1] = unit * slope
		instance_buffer[offset + 3] = horizon.x + angle * focal + slope * EYE_HEIGHT * unit
		instance_buffer[offset + 5] = unit
		instance_buffer[offset + 7] = horizon.y + EYE_HEIGHT * unit
		instance_buffer[offset + 8] = tint.r
		instance_buffer[offset + 9] = tint.g
		instance_buffer[offset + 10] = tint.b
		instance_buffer[offset + 11] = fade
		# INSTANCE_CUSTOM packs fall phase, camera depth, tool state and bearing.
		instance_buffer[offset + 12] = -ys[index]
		instance_buffer[offset + 13] = depth
		instance_buffer[offset + 14] = tool_states[index]
		instance_buffer[offset + 15] = angle
	rain_multimesh.buffer = instance_buffer
	horizon_material.set_shader_parameter("left_impact", left_impact)
	horizon_material.set_shader_parameter("right_impact", right_impact)
	pass


## Collapse both quads in place. Leave the other fields alone until the next projection.
func hide_column(offset: int) -> void:
	instance_buffer[offset] = 0.0
	instance_buffer[offset + 1] = 0.0
	instance_buffer[offset + 5] = 0.0
	instance_buffer[offset + 11] = 0.0
	pass


func _draw() -> void:
	for stream: SentenceStream in sentences:
		var point := view_basis * Vector3(stream.x * view_scale - camera_x, stream.top_y, stream.z - CAMERA_Z)
		var depth := -point.z
		var unit := focal / depth
		var stride := unit * SENTENCE_CELL
		var rows := minf(float(stream.text.length()), (stream.top_y + EYE_HEIGHT) / SENTENCE_CELL)
		if rows <= 0.0:
			continue
		var origin := project(point, horizon, focal)
		var slope := pitch * point.x / depth
		origin.x -= slope * point.y * unit
		var source := Rect2(0.0, 0.0, stream.texture.get_width(), rows * stream.texture.get_width())
		var target := Rect2(-0.5 * stride, 0.0, stride, rows * stride)
		var alpha := 0.76 * (1.0 - smoothstep(0.15, 0.85, departure))
		draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(slope, 1.0), origin))
		draw_texture_rect_region(stream.texture, target, source, VisualColor.stroke(stream.color, alpha))
	pass


static func project(view_point: Vector3, center: Vector2, focal_length: float) -> Vector2:
	var depth := maxf(-view_point.z, NEAR_DEPTH)
	return center + Vector2(view_point.x, -view_point.y) * focal_length / depth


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
	rain_material.set_shader_parameter("upper_span", horizon.y / focal)
	horizon_material.set_shader_parameter("error_pulse", error_pulse)
	for shader: ShaderMaterial in [rain_material, horizon_material]:
		shader.set_shader_parameter("elapsed", elapsed)
		shader.set_shader_parameter("reasoning", glow_energy.x)
		shader.set_shader_parameter("answer", glow_energy.y)
		shader.set_shader_parameter("reply_pulse", reply_pulse)
		shader.set_shader_parameter("exit_phase", departure)
	pass


func sync_palette() -> void:
	matrix_color = VisualColor.appearance_color(BASE_MATRIX_COLOR)
	deep_color = VisualColor.appearance_color(DEEP_COLOR)
	tool_color = VisualColor.appearance_color(TOOL_COLOR)
	success_color = VisualColor.appearance_color(Colors.success)
	error_color = VisualColor.appearance_color(Colors.error)
	for stream: SentenceStream in sentences:
		if not stream.entry_kind.is_empty():
			stream.color = ChatEntryCursor.color_for_entry_kind(stream.entry_kind)
	if rain_material != null:
		rain_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
		horizon_material.set_shader_parameter("light_mode", 0.0 if ThemeColor.is_dark_theme() else 1.0)
	pass


static func build_glyph_atlas(font: Font, characters: String, seed_value: int) -> Image:
	return GlyphAtlas.build(font, characters, ATLAS_GRID, ATLAS_CELL, ATLAS_FONT_SIZE, seed_value)
