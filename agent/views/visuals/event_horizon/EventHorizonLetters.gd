extends RefCounted

## The screen and the flying strokes share one timetable. The only CPU
## textures are a spatial index and three rows of geometry and timing data.
## The colour of a letter always comes from the current screen texture.
const Layout := preload("res://agent/views/visuals/event_horizon/EventHorizonTextLayout.gd")
const SHADER := preload("res://agent/views/visuals/event_horizon/eh_letters.gdshader")
const MAX_RUNS := 12
const GLYPHS_PER_RUN := 12
const CAPACITY := MAX_RUNS * GLYPHS_PER_RUN
const BANDS := 6
const COLUMNS := 8
const VEILS := 2
const SPARKS := 8
const REFRESH := 0.46
const FIRST := 0.185
const LAST := 0.695
const MIN_INTERVAL := 0.005

class Run:
	var first := 0
	var step := 1
	var clocks := PackedColorArray()
	var launches := PackedVector2Array()

var layout := Layout.new()
var runs: Dictionary[int, Run] = {}
var watched: Dictionary[int, Rect2] = {}
var projection := Transform2D.IDENTITY
var strokes: MultiMeshInstance2D
var ink := ShaderMaterial.new()
var grade: ShaderMaterial
var index_image: Image
var index_texture: ImageTexture
var records := Image.create_empty(CAPACITY, 3, false, Image.FORMAT_RGBAF)
var record_texture: ImageTexture
var cells: Array[Rect2] = []
var timings := PackedColorArray()
var row_limit := MAX_RUNS
var page_size := Vector2.ZERO
var seed := -1.0
var next_read := 0.0
var anchor := Vector2.ZERO


## Bands touch exactly until the tearing front reaches them. Their two
## sides then have independent trajectories. All type uses the same mesh.
static func ribbon_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var codes := PackedVector2Array()
	var indices := PackedInt32Array()
	for piece in BANDS + VEILS + SPARKS:
		var strip := piece < BANDS
		var steps := COLUMNS if piece < BANDS + VEILS else 1
		var code := Vector2(piece, 0.0 if strip else (1.0 if steps > 1 else 2.0))
		for x in steps + 1:
			var base := vertices.size()
			for y in 2:
				var v := float(piece + y) / BANDS if strip else float(y)
				vertices.append(Vector3(float(x) / steps, v, 0.0))
				codes.append(code)
			if x < steps:
				indices.append_array(PackedInt32Array([base, base + 1, base + 2, base + 2, base + 1, base + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = codes
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func build(material: ShaderMaterial) -> MultiMeshInstance2D:
	grade = material
	ink.shader = SHADER
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = ribbon_mesh()
	batch.instance_count = CAPACITY
	batch.visible_instance_count = 0
	for i in CAPACITY:
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
		batch.set_instance_custom_data(i, Color(i, 0.0, 0.0, 1.0))
	strokes = MultiMeshInstance2D.new()
	strokes.name = "LooseType"
	strokes.multimesh = batch
	strokes.material = ink
	strokes.visible = false
	return strokes


func set_quality(fraction: float) -> void:
	var limit := clampi(roundi(MAX_RUNS * fraction), 5, MAX_RUNS)
	if row_limit != limit:
		row_limit = limit
		reset()
	pass


func reset() -> void:
	if strokes != null and strokes.visible:
		strokes.visible = false
		grade.set_shader_parameter("u_ink_gain", 0.0)
	if seed >= 0.0:
		runs.clear()
		watched.clear()
		layout.rows.clear()
		cells.clear()
		timings.clear()
		strokes.multimesh.visible_instance_count = 0
	seed = -1.0
	next_read = 0.0
	pass


## A streamed reply can move the transcript without a mouse event.
## Check only the participating controls between full layout passes.
static func source_rect(control: Control) -> Rect2:
	var rect := Rect2(Vector2.ZERO, control.size)
	if control is RichTextLabel:
		rect.position.y -= (control as RichTextLabel).get_v_scroll_bar().value
	return control.get_global_transform_with_canvas() * rect


func moved(overlay: Control) -> bool:
	if overlay.get_global_transform_with_canvas() != projection:
		return true
	for id: int in watched:
		var control := instance_from_id(id) as Control
		if not is_instance_valid(control) or not control.is_visible_in_tree() or source_rect(control) != watched[id]:
			return true
	return false


func project(overlay: Control, size: Vector2, center: Vector2, shadow: float, state: Vector4, gain: float, cover: float, dt: float) -> void:
	if state.x <= 0.0001 or state.z < FIRST - 0.02 or state.z >= 0.945 or gain <= 0.0 or cover <= 0.0 or not overlay.is_inside_tree():
		reset()
		return
	if seed != state.w or page_size != size:
		anchor = center * size
		next_read = 0.0
	next_read -= dt
	if next_read <= 0.0 or moved(overlay):
		var scene := overlay.get_tree().current_scene
		if not is_instance_valid(scene):
			reset()
			return
		projection = overlay.get_global_transform_with_canvas()
		var rows := layout.collect(scene, overlay, size, overlay.get_parent())
		arrange(rows, size, state.w, state.z)
		next_read = REFRESH
	var active := not cells.is_empty()
	strokes.visible = active
	grade.set_shader_parameter("u_ink_gain", gain if active else 0.0)
	if active:
		ink.set_shader_parameter("u_glass", state)
		ink.set_shader_parameter("u_res", size)
		ink.set_shader_parameter("u_bh_uv", center)
		ink.set_shader_parameter("u_shadow_r", shadow)
		ink.set_shader_parameter("u_ink_gain", gain * cover)
	pass


## Once a row starts to peel, appending more Markdown must not re-time
## the characters already in the air. Follow layout changes by row ID,
## retaining only indices and clocks for the duration of this pass.
func arrange(rows: Array[Layout.Row], size: Vector2, orbit: float, phase: float) -> void:
	var fresh := seed != orbit or page_size != size
	if fresh:
		runs.clear()
	var active: Dictionary[int, Run] = {}
	var budget := row_limit * GLYPHS_PER_RUN
	var reserved := 0
	for i in rows.size():
		var row := rows[i]
		var variety := fposmod(0.618034 * (i + 1) + orbit * 1.53, 1.0)
		row.priority = variety + minf(1.0, row.cells.size() / 9.0) + (0.85 if row.rich else 0.0)
		if runs.has(row.id):
			active[row.id] = runs[row.id]
			reserved += runs[row.id].clocks.size()
	runs = active
	rows.sort_custom(func(a: Layout.Row, b: Layout.Row) -> bool: return a.priority > b.priority)
	var count := mini(row_limit, rows.size())
	var next_cells: Array[Rect2] = []
	var next_timings := PackedColorArray()
	var launches := PackedVector2Array()
	watched.clear()
	for row in rows:
		if not runs.has(row.id):
			if runs.size() >= row_limit or reserved >= budget or (not fresh and phase >= LAST):
				continue
			var begin := FIRST if fresh else maxf(FIRST, phase + 0.008)
			var limit := mini(budget - reserved, mini(28, floori(float(budget) / count)))
			var run := schedule(row.cells, limit, runs.size(), count, orbit, minf(begin, LAST))
			runs[row.id] = run
			reserved += run.clocks.size()
		if not watched.has(row.source_id):
			watched[row.source_id] = source_rect(instance_from_id(row.source_id) as Control)
		var track := runs[row.id]
		for j in track.clocks.size():
			var index := track.first + j * track.step
			if index >= 0 and index < row.cells.size():
				# Keep the source on the moving line, but detach the
				# trajectory from scrolling once a glyph took flight.
				if phase <= track.clocks[j].r:
					track.launches[j] = row.cells[index].position
				launches.append(track.launches[j])
				next_cells.append(row.cells[index])
				next_timings.append(track.clocks[j])
	seed = orbit
	if size == page_size and cells == next_cells and timings == next_timings:
		return
	page_size = size
	cells = next_cells
	timings = next_timings
	strokes.multimesh.visible_instance_count = cells.size()
	if not cells.is_empty():
		upload(launches)
	pass


## The closest end peels first. The whole run has to cross the shadow
## before the baseline can fill in again, starting at the last vacancy.
func schedule(line: Array[Rect2], limit: int, slot: int, count: int, orbit: float, begin: float) -> Run:
	var run := Run.new()
	var key := fposmod(0.437 + slot * 0.754878 + orbit, 1.0)
	# When a new row appears very late in the pass, take a shorter
	# run so the remaining characters never jump off in one frame.
	var available := 1 + floori((LAST - begin) / MIN_INTERVAL)
	var n := mini(line.size(), mini(limit, available))
	if line[-1].get_center().distance_squared_to(anchor) < line[0].get_center().distance_squared_to(anchor):
		run.first = line.size() - 1
		run.step = -1
	var order := pow(float(slot) / maxi(1, count - 1), 0.78) if count > 1 else 0.60
	var interval := 0.011 + 0.005 * key
	if count <= 3:
		interval = 0.058 if count == 1 else 0.036
	var span_limit := 0.19 if count > 3 else 0.51 / sqrt(float(count))
	var span := minf(minf(LAST - begin, span_limit), interval * (n - 1))
	var start := begin + order * (LAST - begin - span)
	var duration := 0.166 + 0.033 * key - 0.023 * order
	var settle := start + span + duration * 1.04
	for j in n:
		var rank := float(j) / maxi(1, n - 1)
		var launch := start + span * rank
		var heal := settle + (1.0 - rank) * minf(0.903 - settle, minf(0.060, span * 0.38))
		run.clocks.append(Color(launch, duration, key, heal))
		run.launches.append(line[run.first + run.step * j].position)
	return run


## The R8 lookup is zero off the type. An index refers to exactly the
## same cell in the inverse page mapping and the forward strip mesh.
func upload(launches: PackedVector2Array) -> void:
	var resolution := Vector2i(page_size.min(Vector2(2048, 2048)).ceil())
	var resize := index_image == null or index_image.get_size() != resolution
	if resize:
		index_image = Image.create_empty(resolution.x, resolution.y, false, Image.FORMAT_R8)
	index_image.fill(Color.BLACK)
	var scale := Vector2(resolution) / page_size
	# The page's contrast protection samples mip levels around a glyph.
	# Give its outer fringe an owner first. Actual cells always win.
	var boxes: Array[Rect2i] = []
	for i in cells.size():
		var rect := cells[i]
		var start := Vector2i((rect.position * scale).round())
		var stop := Vector2i((rect.end * scale).round())
		var box := Rect2i(start, stop - start)
		boxes.append(box)
		index_image.fill_rect(box.grow(12), Color((i + 1) / 255.0, 0.0, 0.0))
		records.set_pixel(i, 0, Color(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
		records.set_pixel(i, 1, timings[i])
		records.set_pixel(i, 2, Color(launches[i].x, launches[i].y, 0.0, 0.0))
	for i in boxes.size():
		index_image.fill_rect(boxes[i], Color((i + 1) / 255.0, 0.0, 0.0))
	if resize:
		index_texture = ImageTexture.create_from_image(index_image)
		grade.set_shader_parameter("ink_index", index_texture)
	else:
		index_texture.update(index_image)
	if record_texture == null:
		record_texture = ImageTexture.create_from_image(records)
		grade.set_shader_parameter("ink_data", record_texture)
		ink.set_shader_parameter("ink_data", record_texture)
	else:
		record_texture.update(records)
	pass
