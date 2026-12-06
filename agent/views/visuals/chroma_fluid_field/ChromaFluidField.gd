class_name ChromaFluidField
extends SimulationEffect

## Chroma Fluid Field (彩色流体场): the interface sits over a GPU Navier–Stokes velocity field that
## is never drawn as a picture — only as one short line per grid point, stepping out along that
## point's own velocity. Each line takes its colour from the direction it flows through a cosine
## palette, so a stir reads as a ring of hues that slowly cycles while the grid settles back into
## faint grey dots. Ported from the rgbjoy.com page background (the cool-web-fx "Chroma Fluid
## Field" recreation).
##
## Streamed answers drag a pen along a typing caret, every tool call draws a curved stroke at its
## own spot, idle runs let a random stroke curl through every few seconds, and moving the mouse
## stirs the same fluid while the effect is visible.

const SIM_SHADER: Shader = preload("res://agent/views/visuals/chroma_fluid_field/ChromaFluidFieldSim.gdshader")
const DISPLAY_SHADER: Shader = preload("res://agent/views/visuals/chroma_fluid_field/ChromaFluidField.gdshader")

## Field pass kinds, mirrored by the shader's constants.
const PASS_ADVECT := 0
const PASS_WALL := 1
const PASS_DIVERGENCE := 2
const PASS_JACOBI := 3
const PASS_PROJECT := 4
const PASS_DAMPING := 5

## Field cells are 8×8 screen pixels, exactly like the source effect's GRID.
const FIELD_GRID := 8.0
const JACOBI_ITERATIONS := 3
## Grid points are one every 14 px and each line reaches 2.5 px per velocity unit.
const VECTOR_SPACING := 14.0
const VECTOR_SCALE := 2.5
const TOUCH_GAIN := 2.0
const VELOCITY_LIMIT := 30.0
const TOUCH_THICKNESS := 30.0
const DAMPING_PER_STEP := 0.985
const SETTLE_DAMPING_PER_STEP := 0.968
const SLEEP_SPEED := 0.015
const MOUSE_STEP_PX := 1.5
const MOUSE_STAMP_PX := 40.0
const STREAM_COST := 0.05
const MAX_STROKES_PER_FRAME := 3
const CARET_STEP := 0.02
const CARET_LINE_STEP := 0.09
const CARET_STROKE_SEGMENTS := 3
const CARET_VELOCITY_GAIN := 0.35
const OPENING_STROKES := 5
const TOOL_STROKE_SEGMENTS := 9
const TOOL_STROKE_STRENGTH := 1.2
const AMBIENT_SECONDS := 1.7
const AMBIENT_JITTER := 2.2
const MAX_PENDING_SEGMENTS := 384

## Dark theme matches the source effect. Light theme keeps its pale rest grey but deepens the
## palette so the strokes still read as ink on a white interface.
const REST_DARK := 0.35
const REST_LIGHT := 0.56
const GAIN_DARK := 1.25
const GAIN_LIGHT := 0.62
const LINE_ALPHA_DARK := 0.9
const LINE_ALPHA_LIGHT := 0.95

## Grid line mesh; the base display rect stays hidden because the field draws lines, not a wash.
var line_instance: MeshInstance2D
var grid_dims: Vector2i = Vector2i(1, 1)
var screen_size: Vector2 = Vector2.ONE
## Queued capsule stamps: xy = start UV, zw = end UV.
var pending_segments: Array[Vector4] = []
## Queued capsule payloads: xy = velocity in screen pixels per step, z = cap thickness in pixels.
var pending_velocities: Array[Vector4] = []
var damping: float = DAMPING_PER_STEP
var stroke_energy: float = 0.0
var caret: Vector2 = Vector2(0.24, 0.7)
var ambient_wait: float = AMBIENT_SECONDS
var mouse_anchor: Vector2 = Vector2.ZERO
var mouse_seen: bool = false


func _ready() -> void:
	super._ready()
	screen_size = get_viewport().get_visible_rect().size
	display_rect.visible = false
	line_instance = MeshInstance2D.new()
	line_instance.name = "ChromaFieldLines"
	line_instance.material = display_material
	add_child(line_instance)
	rebuild_line_mesh()
	apply_field_state()
	pass


func field_downscale() -> float:
	return FIELD_GRID


func activity_decay_per_second() -> float:
	return 0.55


func field_shader() -> Shader:
	return SIM_SHADER


func display_shader() -> Shader:
	return DISPLAY_SHADER


func pass_kinds() -> PackedInt32Array:
	var kinds := PackedInt32Array([PASS_ADVECT, PASS_WALL, PASS_DIVERGENCE])
	for _iteration in range(JACOBI_ITERATIONS):
		kinds.append(PASS_JACOBI)
	kinds.append(PASS_PROJECT)
	kinds.append(PASS_WALL)
	kinds.append(PASS_DAMPING)
	return kinds


func on_agent_start(session_id: int) -> void:
	pending_segments.clear()
	pending_velocities.clear()
	super.on_agent_start(session_id)
	damping = DAMPING_PER_STEP
	stroke_energy = 0.0
	caret = Vector2(0.24, 0.7)
	ambient_wait = AMBIENT_SECONDS
	mouse_seen = false
	queue_opening_swirl()
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	damping = SETTLE_DAMPING_PER_STEP
	if StringUtils.is_not_blank(error_message):
		failure_tint = 1.0
		stamp_stroke(Vector2(0.5, 0.5), randf() * TAU, minf(screen_size.x, screen_size.y) * 0.3, TAU * 0.8,
			12, TOUCH_THICKNESS * 1.2, 1.6)
	await super.on_agent_end(session_id, error_message)
	pass


func on_turn_start(_session_id: int) -> void:
	queue_centre_swirl(3, 0.15, TOUCH_THICKNESS, 1.3)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var energy := stream_energy_for_length(chunk.length())
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		stroke_energy += energy * 0.7
	else:
		stroke_energy += energy * 1.6
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	stamp_stroke(caret, randf() * TAU, 72.0, 1.4, 4, TOUCH_THICKNESS * 0.8, 1.0)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var anchor := tool_anchor(tool_name)
	var heading := float(absi(tool_name.hash()) % 628) / 100.0
	var sweep := 1.1 if anchor.x < 0.5 else -1.1
	stamp_stroke(anchor, heading, 120.0, sweep, TOOL_STROKE_SEGMENTS, TOUCH_THICKNESS, TOOL_STROKE_STRENGTH)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	var anchor := tool_anchor(tool_name)
	if result.is_error:
		failure_tint = 1.0
		stamp_stroke(anchor, randf() * TAU, 96.0, TAU * 0.7, 6, TOUCH_THICKNESS, 1.5)
	else:
		stamp_stroke(anchor, randf() * TAU, 60.0, -0.9, 4, TOUCH_THICKNESS * 0.7, 0.9)
	pass


func step_field(delta: float) -> void:
	stir_with_mouse()
	if activity_floor > 0.0:
		ambient_wait -= delta
		if ambient_wait <= 0.0:
			ambient_wait = AMBIENT_SECONDS + randf() * AMBIENT_JITTER
			stamp_ambient_stroke()
	else:
		ambient_wait = AMBIENT_SECONDS
	var strokes := 0
	while stroke_energy >= STREAM_COST and strokes < MAX_STROKES_PER_FRAME:
		stroke_energy -= STREAM_COST
		strokes += 1
		stamp_caret_stroke()
	drain_pending_segments()
	pass


## Stamps the pointer's path since the last frame, exactly like the source effect's pointermove.
func stir_with_mouse() -> void:
	if not is_inside_tree():
		return
	var pointer := get_local_mouse_position()
	if not mouse_seen:
		mouse_anchor = pointer
		mouse_seen = true
		return
	var delta := pointer - mouse_anchor
	if delta.length() < MOUSE_STEP_PX:
		return
	mouse_anchor = pointer
	var steps := maxi(1, ceili(delta.length() / MOUSE_STAMP_PX))
	for index in range(steps):
		var from := pointer - delta + delta * float(index) / float(steps)
		var to := pointer - delta + delta * float(index + 1) / float(steps)
		stamp_segment(from / screen_size, to / screen_size, delta / float(steps), TOUCH_THICKNESS)
	bump_activity(0.25)
	pass


## Moves the pen like handwriting: left to right with a slight wobble, then down a line.
func stamp_caret_stroke() -> void:
	var previous := caret
	caret.x += CARET_STEP
	if caret.x > 0.82:
		caret.x = 0.2
		caret.y = clampf(caret.y + CARET_LINE_STEP, 0.24, 0.84)
	var step_px := (caret - previous) * screen_size
	var heading := step_px.angle() + randf_range(-0.45, 0.45)
	stamp_stroke(previous, heading, step_px.length(), randf_range(-0.5, 0.5), CARET_STROKE_SEGMENTS,
		TOUCH_THICKNESS * 0.55, CARET_VELOCITY_GAIN * float(CARET_STROKE_SEGMENTS))
	pass


## A curved brush stroke of short segments, the source effect's `stroke()`.
func stamp_stroke(origin: Vector2, heading: float, length_px: float, sweep: float, segments: int, thickness: float, strength: float) -> void:
	var count := maxi(segments, 1)
	var step_px := length_px / float(count)
	var point := origin
	var angle := heading
	for _index in range(count):
		angle += sweep / float(count) + randf_range(-0.09, 0.09)
		var next := point + Vector2.from_angle(angle) * step_px / screen_size
		stamp_segment(point, next, (next - point) * screen_size * strength, thickness)
		point = next
	pass


## Queues one capsule stamp; the field drains a bounded number into the solver each frame.
func stamp_segment(from: Vector2, to: Vector2, velocity: Vector2, thickness: float) -> void:
	if pending_segments.size() >= MAX_PENDING_SEGMENTS:
		return
	pending_segments.append(Vector4(from.x, from.y, to.x, to.y))
	pending_velocities.append(Vector4(velocity.x, velocity.y, thickness, 0.0))
	pass


func drain_pending_segments() -> void:
	while not pending_segments.is_empty() and impulse_shapes.size() < MAX_IMPULSES:
		impulse_shapes.append(pending_segments.pop_front())
		impulse_vectors.append(pending_velocities.pop_front())
	pass


## Five curved strokes curling out of the centre, the source effect's opening swirl.
func queue_opening_swirl() -> void:
	var span := minf(screen_size.x, screen_size.y)
	var direction := -1.0 if randf() < 0.5 else 1.0
	for index in range(OPENING_STROKES):
		var angle := float(index) * TAU / float(OPENING_STROKES)
		var origin := Vector2(0.5, 0.5) + Vector2.from_angle(angle) * span * 0.05 / screen_size
		stamp_stroke(origin, angle + 0.9 * direction, span * 0.24, 0.9 * direction, 8, TOUCH_THICKNESS * 1.13, 1.4)
	pass


func queue_centre_swirl(strokes: int, span_fraction: float, thickness: float, strength: float) -> void:
	var span := minf(screen_size.x, screen_size.y)
	var direction := -1.0 if randf() < 0.5 else 1.0
	for index in range(strokes):
		var angle := float(index) * TAU / float(maxi(strokes, 1))
		var origin := Vector2(0.5, 0.5) + Vector2.from_angle(angle) * span * 0.04 / screen_size
		stamp_stroke(origin, angle + 0.9 * direction, span * span_fraction, 0.9 * direction, 7, thickness, strength)
	pass


## A random curved stroke, the source effect's touch-device stir.
func stamp_ambient_stroke() -> void:
	var sweep := (1.0 if randf() < 0.5 else -1.0) * (0.55 + randf() * 1.1)
	stamp_stroke(Vector2(randf_range(0.15, 0.85), randf_range(0.2, 0.8)), randf() * TAU, 112.0 + randf() * 184.0,
		sweep, 8 + randi() % 7, 26.0 + randf() * 12.0, 1.0)
	pass


func apply_field_state() -> void:
	chain.set_param("screen_size", screen_size)
	chain.set_param("touch_gain", TOUCH_GAIN)
	chain.set_param("velocity_limit", VELOCITY_LIMIT)
	chain.set_param("velocity_damping", damping)
	chain.set_param("velocity_sleep", SLEEP_SPEED)
	display_material.set_shader_parameter("screen_size", screen_size)
	display_material.set_shader_parameter("vector_scale", VECTOR_SCALE)
	pass


func update_theme_presentation() -> void:
	if display_material == null:
		return
	var dark := ThemeColor.is_dark_theme()
	display_material.set_shader_parameter("rest_level", REST_DARK if dark else REST_LIGHT)
	display_material.set_shader_parameter("palette_gain", GAIN_DARK if dark else GAIN_LIGHT)
	display_material.set_shader_parameter("line_alpha", LINE_ALPHA_DARK if dark else LINE_ALPHA_LIGHT)
	display_material.set_shader_parameter("error_color", Colors.error)
	pass


func on_viewport_size_changed() -> void:
	super.on_viewport_size_changed()
	screen_size = get_viewport().get_visible_rect().size
	pending_segments.clear()
	pending_velocities.clear()
	rebuild_line_mesh()
	apply_field_state()
	pass


## Rebuilds the one-line-per-grid-point mesh; its vertices carry cell UV and the line corner.
func rebuild_line_mesh() -> void:
	grid_dims = grid_dimensions(screen_size)
	var vertex_count := grid_dims.x * grid_dims.y * 2
	var vertices := PackedVector2Array()
	var uvs := PackedVector2Array()
	var corners := PackedColorArray()
	vertices.resize(vertex_count)
	uvs.resize(vertex_count)
	corners.resize(vertex_count)
	var index := 0
	for row in range(grid_dims.y):
		for column in range(grid_dims.x):
			var cell := Vector2((float(column) + 0.5) / float(grid_dims.x), (float(row) + 0.5) / float(grid_dims.y))
			var point := cell * screen_size
			for corner in range(2):
				vertices[index] = point
				uvs[index] = cell
				corners[index] = Color(0.0, 0.0, 0.0, 1.0) if corner == 0 else Color(1.0, 0.0, 0.0, 1.0)
				index += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	line_instance.mesh = mesh
	pass


## Grid points one every [constant VECTOR_SPACING] screen pixels.
static func grid_dimensions(for_screen: Vector2) -> Vector2i:
	return Vector2i(maxi(1, int(for_screen.x / VECTOR_SPACING)), maxi(1, int(for_screen.y / VECTOR_SPACING)))
