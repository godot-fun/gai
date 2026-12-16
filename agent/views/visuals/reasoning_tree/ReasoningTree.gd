class_name ReasoningTree
extends VisualEffect

## A single tree for the global overlay. Only public tool names and event timing
## enter the picture. Streams excite the fibers without advancing the turn clock.

const Geometry := preload("ReasoningTreeGeometry.gd")
const MOON := preload("Moon.gdshader")
const KOI := preload("Koi.gdshader")
const LANDSCAPE := preload("Landscape.gdshader")
const FILAMENTS := preload("Filaments.gdshader")
const PETALS := preload("Petals.gdshader")
const PHOENIX := preload("Phoenix.gdshader")
const OVERLAY := preload("Overlay.gdshader")
const REFLECTION := preload("Reflection.gdshader")
const LANDING_TIME := 0.34
const INTRO_SPEED := 0.82
const SEASON_SECONDS := 9.5
const CLOSING_SPEED := 1.7
const TOOL_GROWTH := 1.05
const MIN_TOOL_TIME := 0.49
const DROP_TIME := 0.63
const LEAP_TIME := 1.14
const LEAP_INTERVAL := 4.6
const SPLASH_TIME := 0.74 # Last spray delay plus its time in the air.
const LABEL_LIFETIME := 1.47
const BLOOM_SECONDS := 3.58
const MAX_LABELS := 3
const MOON_MARKS := 120
const MAX_WAKES := 8

enum BranchState { EMPTY, RUNNING, SUCCESS, FAILED }


class Branch:
	var session_id: int
	var label: String
	var state := BranchState.RUNNING
	var started_at: float
	var finished_at := -1.0


var branches: Array[Branch] = []
var active_tools: Dictionary[String, Branch] = {}
var next_branch := 0
var moon_marks := PackedFloat32Array()
var flights := PackedVector2Array()
var mark_sessions := PackedInt64Array()
var next_mark := 0
var turn_index := 0
var visual_time := 0.0
var branch_time := 0.0
var growth := 0.0
var reasoning := 0.0
var content := 0.0
# The moon follows turn progress. The foliage has its own seasonal clock.
var target_season := 0.0
var season := 0.0
var year_phase := 0.0
var wave_clock := 0.0
var launch := 1.0
var pointer := Vector2.INF
var gust := Vector2.ZERO
var gaze := Vector2.ZERO
var wakes := PackedVector4Array()
var next_wake := 0
var last_wake := -1.0
var finish := -1.0
var settle := 0.0

# Store the last crossing for throttling even after the splash has faded.
var leap := Vector4.ZERO:
	set(value):
		leap = value
		if water != null:
			(koi.material as ShaderMaterial).set_shader_parameter("leap", value)
			water.set_shader_parameter("leap", value)
			if value.w == 0.0:
				koi.visible = false

var koi_session := 0
var koi: MeshInstance2D
var water: ShaderMaterial
var moon: ShaderMaterial
var petals: ShaderMaterial
var phoenix: MeshInstance2D
var stage: SubViewport
var image: TextureRect
var framed_area: Rect2
var flowers := PackedVector2Array()
var paints: Array[ShaderMaterial] = []
var call_states := PackedVector4Array()
var labels_visible := false


func _init() -> void:
	call_states.resize(Geometry.BOUGH_COUNT)
	flights.resize(Geometry.BOUGH_COUNT)
	moon_marks.resize(MOON_MARKS)
	mark_sessions.resize(MOON_MARKS)
	wakes.resize(MAX_WAKES)
	pass


func _ready() -> void:
	super._ready()
	build_stage()
	sync_palette()
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func build_stage() -> void:
	stage = SubViewport.new()
	stage.name = "Mirror"
	stage.transparent_bg = true
	stage.disable_3d = true
	stage.handle_input_locally = false
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	var art := Node2D.new()
	stage.add_child(art)
	moon = add_plane(art, MOON)
	var hills := add_mesh(art, LANDSCAPE)
	var wood := add_mesh(art, FILAMENTS)
	koi = add_mesh(art, KOI)
	koi.visible = false
	var foliage := add_mesh(art, PETALS)
	petals = foliage.material as ShaderMaterial
	phoenix = add_mesh(art, PHOENIX)
	phoenix.visible = false
	water = add_plane(art, REFLECTION)
	image = TextureRect.new()
	image.name = "Tree"
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.show_behind_parent = true
	image.texture = stage.get_texture()
	var overlay := ShaderMaterial.new()
	overlay.shader = OVERLAY
	image.material = overlay
	add_child(image)

	var geometry := await ExecutorHelper.async_execute_pooled(ReasoningTree.grow_tree) as Geometry
	if geometry == null or not is_inside_tree() or is_queued_for_deletion():
		return
	flowers = geometry.flowers
	hills.mesh = geometry.landscape.bake()
	wood.mesh = geometry.wood.bake()
	koi.mesh = geometry.koi.bake()
	foliage.mesh = geometry.foliage.bake()
	phoenix.mesh = geometry.phoenix.bake()
	update_paints()
	queue_redraw()
	pass


## Keep the worker independent of the node's lifetime. The view can be closed
## before the pool starts the job. Only the main thread uploads the meshes.
static func grow_tree() -> Geometry:
	var geometry := Geometry.new()
	geometry.grow()
	return geometry


func add_plane(parent: Node2D, shader: Shader) -> ShaderMaterial:
	var plane := ColorRect.new()
	plane.position = -Geometry.ROOT
	plane.size = Geometry.SPAN
	plane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := make_paint(shader)
	plane.material = paint
	parent.add_child(plane)
	return paint


func add_mesh(parent: Node2D, shader: Shader) -> MeshInstance2D:
	var layer := MeshInstance2D.new()
	layer.material = make_paint(shader)
	parent.add_child(layer)
	return layer


func make_paint(shader: Shader) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter("landing", LANDING_TIME)
	paint.set_shader_parameter("drop_time", DROP_TIME)
	paint.set_shader_parameter("leap_time", LEAP_TIME)
	paints.append(paint)
	return paint


func sync_palette() -> void:
	var overlay := image.material as ShaderMaterial
	overlay.set_shader_parameter("night", ThemeColor.is_dark_theme())
	overlay.set_shader_parameter("paper", Colors.app_background)
	var accent := VisualColor.appearance_color(ThemeColor.accent_theme_color())
	for paint in paints:
		paint.set_shader_parameter("night", ThemeColor.is_dark_theme())
		paint.set_shader_parameter("accent", accent)
	queue_redraw()
	pass


## Fit once per run. Narrow windows compress the empty spaces between boughs
## before reducing height. Bound the offscreen render cost on high-DPI displays.
static func fit_area(bounds: Vector2) -> Rect2:
	var height := maxf(1.0, minf(bounds.y, bounds.x / 1.23))
	var extent := Vector2(minf(bounds.x, height * Geometry.SPAN.aspect()), height)
	return Rect2((bounds - extent) * 0.5, extent)


func on_agent_start(_session_id: int) -> void:
	branches.clear()
	active_tools.clear()
	call_states.fill(Vector4.ZERO)
	labels_visible = false
	next_branch = 0
	moon_marks.fill(0.0)
	flights.fill(Vector2.ZERO)
	mark_sessions.fill(0)
	next_mark = 0
	sync_history()
	turn_index = 0
	visual_time = 0.0
	branch_time = 0.0
	growth = 0.0
	reasoning = 0.0
	content = 0.0
	target_season = 0.0
	season = 0.0
	year_phase = 0.0
	wave_clock = 0.0
	launch = 1.0
	pointer = Vector2.INF
	gust = Vector2.ZERO
	gaze = Vector2.ZERO
	wakes.fill(Vector4.ZERO)
	next_wake = 0
	last_wake = -1.0
	leap = Vector4.ZERO
	koi_session = 0
	if water != null:
		water.set_shader_parameter("wakes", wakes)
	finish = -1.0
	settle = 0.0
	framed_area = fit_area(size)
	if stage != null:
		image.position = framed_area.position
		image.size = framed_area.size
		var resolution := clampf(framed_area.size.y / Geometry.SPAN.y, 0.90, 1.60)
		stage.size = Vector2i(Geometry.SPAN * resolution)
		var scale_factor := Vector2(stage.size) / Geometry.SPAN
		stage.canvas_transform = Transform2D(0.0, scale_factor, 0.0, Geometry.ROOT * scale_factor)
		for paint in paints:
			paint.set_shader_parameter("aspect_scale", framed_area.size.aspect() / Geometry.SPAN.aspect())
		update_paints()
	queue_redraw()
	pass


func on_turn_start(_session_id: int) -> void:
	turn_index += 1
	var progress := clampf(float(turn_index) / float(AgentSetting.get_max_turns()), 0.0, 1.0)
	target_season = maxf(target_season, sqrt(progress))
	reasoning = 1.0
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning = minf(1.0, reasoning + 0.32)
	else:
		content = minf(1.0, content + 0.38)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	content = 1.0
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var key := tool_key(session_id, tool_call_id)
	if active_tools.has(key):
		return
	var branch := Branch.new()
	branch.session_id = session_id
	launch = 0.0
	branch.started_at = branch_time
	branch.label = tool_label(tool_name)
	active_tools[key] = branch
	show_branch(branch)
	pass


## Keep live tools on their own branches even during a burst of calls.
## Overflow stays in active_tools until a tip is available.
func show_branch(branch: Branch) -> void:
	var empty := branches.find(null)
	if empty >= 0:
		branches[empty] = branch
		return
	if branches.size() < Geometry.BOUGH_COUNT:
		branches.append(branch)
		return
	for offset in range(Geometry.BOUGH_COUNT):
		var index := (next_branch + offset) % Geometry.BOUGH_COUNT
		if branches[index].state != BranchState.RUNNING:
			archive_result(branches[index], index)
			branches[index] = branch
			next_branch = (index + 1) % Geometry.BOUGH_COUNT
			return
	# An overflow call can finish while every visible tip is still in use.
	if branch.state != BranchState.RUNNING:
		archive_result(branch)
	pass


## Two rings of sixty engraved marks preserve the results of retired pendants.
## The sign is the outcome, the magnitude is the reveal time. Zero means empty.
func archive_result(branch: Branch, slot: int = -1) -> void:
	if branch == null:
		return
	moon_marks[next_mark] = (visual_time + 1.0) * (-1.0 if branch.state == BranchState.FAILED else 1.0)
	mark_sessions[next_mark] = branch.session_id
	if slot >= 0:
		flights[slot] = Vector2(moon_marks[next_mark], next_mark)
	next_mark = (next_mark + 1) % MOON_MARKS
	sync_history()
	pass


func sync_history() -> void:
	if moon != null:
		moon.set_shader_parameter("marks", moon_marks)
		petals.set_shader_parameter("flights", flights)
	pass


## Admit a waiting tool once the previous result has had time to bloom.
func promote_waiting_tool() -> void:
	if branches.size() < Geometry.BOUGH_COUNT or active_tools.is_empty():
		return
	var slot := -1
	var running := 0
	for i in range(branches.size()):
		var branch := branches[i]
		if branch == null:
			slot = i
		elif branch.state == BranchState.RUNNING:
			running += 1
		elif slot < 0 and branch_time - branch.finished_at > LABEL_LIFETIME:
			slot = i
	if slot >= 0 and active_tools.size() > running:
		for branch: Branch in active_tools.values():
			if not branches.has(branch):
				archive_result(branches[slot], slot)
				branches[slot] = branch
				branch.started_at = branch_time
				break
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	var key := tool_key(session_id, tool_call_id)
	var branch: Branch = active_tools.get(key)
	if branch == null:
		return
	active_tools.erase(key)
	branch.state = BranchState.FAILED if result.is_error else BranchState.SUCCESS
	branch.finished_at = maxf(branch.started_at + MIN_TOOL_TIME, branch_time)
	branch.label = tool_label(tool_name)
	if not branches.has(branch):
		show_branch(branch)
	content = 1.0
	pass


func on_session_detached(session_id: int) -> void:
	if koi_session == session_id:
		leap = Vector4.ZERO
		koi_session = 0
	for key: String in active_tools.keys():
		if active_tools[key].session_id == session_id:
			active_tools.erase(key)
	for i in range(branches.size()):
		if branches[i] != null and branches[i].session_id == session_id:
			branches[i] = null
	for i in range(flights.size()):
		if mark_sessions[int(flights[i].y)] == session_id:
			flights[i] = Vector2.ZERO
	for i in range(MOON_MARKS):
		if mark_sessions[i] == session_id:
			moon_marks[i] = 0.0
			mark_sessions[i] = 0
	sync_history()
	pass


static func tool_key(session_id: int, tool_call_id: String) -> String:
	return str(session_id) + "/" + tool_call_id


static func tool_label(tool_name: String) -> String:
	var title := ToolVisualDisplay.title_name(tool_name, I18n.t("agent.visuals.tool"))
	return title if title.length() <= 20 else title.left(19) + "…"


func on_agent_end(_session_id: int, error_message: String) -> void:
	if not StringUtils.is_blank(error_message):
		finish = -1.0
		return
	# During an immediate completion, let the opening and first pendant finish
	# before handing the leaves over to the wings.
	var last_result := branch_time
	for branch in branches:
		if branch != null:
			last_result = maxf(last_result, branch.finished_at)
	settle = maxf(0.0, LANDING_TIME - visual_time) + maxf(0.0, (TOOL_GROWTH - growth) / CLOSING_SPEED)
	settle += last_result - branch_time
	finish = 0.0
	if is_inside_tree():
		await get_tree().create_timer(settle + BLOOM_SECONDS).timeout
	pass


func fade_out_seconds() -> float:
	return 0.52


func _process(delta: float) -> void:
	if not visible:
		return
	if is_inside_tree() and framed_area.has_area():
		update_gust(get_local_mouse_position(), delta)
	var growth_delta := maxf(0.0, delta - maxf(0.0, LANDING_TIME - visual_time))
	visual_time += delta
	launch = minf(1.0, launch + delta)
	if finish >= 0.0:
		finish += delta
	else:
		# Seasons pass even on a single, long turn. The moon still tracks actual turns.
		year_phase = fmod(year_phase + growth_delta / SEASON_SECONDS, 4.0)
	reasoning = move_toward(reasoning, 0.0, delta * 1.15)
	content = move_toward(content, 0.0, delta * 0.78)
	wave_clock = fmod(wave_clock + delta * (0.70 + reasoning * 0.67), 2.0)
	season = move_toward(season, target_season, delta * 0.48)
	# Hold the pendant clock until the branches are in place. A very short run
	# accelerates the opening, so even an immediate result blooms before fade-out.
	var speed := CLOSING_SPEED if finish >= 0.0 else INTRO_SPEED
	var previous_time := branch_time
	branch_time += maxf(0.0, growth_delta - maxf(0.0, (TOOL_GROWTH - growth) / speed))
	growth = minf(1.55, growth + growth_delta * speed)
	check_impact(previous_time)
	promote_waiting_tool()
	update_paints()
	pass


## The pearl and the fish share one impact clock. Only crossings in this frame
## can launch a jump. A burst of completions cannot queue a school of late fish.
func check_impact(previous_time: float) -> void:
	if finish >= 0.0 or branch_time <= previous_time:
		return
	for i in range(mini(branches.size(), flowers.size())):
		var branch := branches[i]
		if branch == null or branch.state != BranchState.SUCCESS:
			continue
		var hit := branch.finished_at + DROP_TIME
		if hit <= previous_time or hit > branch_time:
			continue
		var when := visual_time - (branch_time - hit)
		if leap.w != 0.0 and when - leap.x < LEAP_INTERVAL:
			continue
		# An outer branch sends a fish inwards, inner branches send it out.
		# Keep both splashes clear of the trunk, even in a narrow window.
		var x := flowers[i].x
		var reach := absf(x)
		var destination := reach - 306.0 if reach > 388.0 else reach + 301.0
		leap = Vector4(when, x, signf(x) * destination, -1.0 if leap.w > 0.0 else 1.0)
		koi_session = branch.session_id
		break
	pass


## Observe the pointer without taking input from the chat. A local gust decays
## when the pointer rests. Entering the window does not cause a spurious gust.
func update_gust(position_in_view: Vector2, delta: float) -> void:
	var follow := 1.0 - exp(-delta * 3.4)
	if not framed_area.has_point(position_in_view):
		pointer = Vector2.INF
		gust = Vector2.ZERO
		gaze = gaze.lerp(Vector2.ZERO, follow)
		return
	var uv := (position_in_view - framed_area.position) / framed_area.size
	gaze = gaze.lerp(uv * 2.0 - Vector2.ONE, follow)
	var local := uv * Geometry.SPAN - Geometry.ROOT
	var velocity := Vector2.ZERO
	if pointer.is_finite():
		velocity = ((local - pointer) / maxf(0.001, delta * 1000.0)).limit_length()
	pointer = local
	gust = gust.lerp(velocity, 1.0 - exp(-delta * 8.0))
	# Each wake survives the pointer leaving the pond. Eight slots cover the
	# lifetime of the waves even under a continuous, fast stroke.
	if local.y > -72.0 and local.y < 154.0 and velocity.length() > 0.05 and visual_time - last_wake >= 0.17:
		wakes[next_wake] = Vector4(local.x, local.y, visual_time, 0.29 + 0.58 * velocity.length())
		next_wake = (next_wake + 1) % MAX_WAKES
		last_wake = visual_time
		if water != null:
			water.set_shader_parameter("wakes", wakes)
	pass


func update_paints() -> void:
	var ascent := finish - settle
	var show_names := false
	for i in range(mini(branches.size(), flowers.size())):
		var branch := branches[i]
		if branch == null:
			call_states[i] = Vector4.ZERO
			continue
		var age := branch_time - branch.started_at
		var since_result := maxf(0.0, branch_time - branch.finished_at) if branch.finished_at >= 0.0 else 0.0
		var state := BranchState.RUNNING if branch_time < branch.finished_at else branch.state
		call_states[i] = Vector4(state, age, since_result, flowers[i].x)
		show_names = show_names or (age > 0.25 and since_result < LABEL_LIFETIME)
	# The meshes animate entirely on the GPU. Only names need a canvas redraw,
	# including one last pass to clear the final label.
	show_names = show_names and ascent < 1.0
	if show_names or labels_visible:
		queue_redraw()
	labels_visible = show_names
	if phoenix != null:
		phoenix.visible = ascent >= 0.54
	if koi != null:
		koi.visible = leap.w != 0.0 and visual_time - leap.x < LEAP_TIME + SPLASH_TIME and ascent < 0.60
	var wind := Vector4(pointer.x, pointer.y, gust.x, gust.y) if pointer.is_finite() else Vector4.ZERO
	for paint in paints:
		paint.set_shader_parameter("wind", wind)
		paint.set_shader_parameter("gaze", gaze)
		paint.set_shader_parameter("seconds", visual_time)
		paint.set_shader_parameter("growth", growth)
		paint.set_shader_parameter("launch", launch)
		paint.set_shader_parameter("year_phase", year_phase)
		paint.set_shader_parameter("activity", Vector4(reasoning, content, season, wave_clock))
		paint.set_shader_parameter("finish", ascent)
		paint.set_shader_parameter("calls", call_states)
	pass


func _draw() -> void:
	if not labels_visible or not framed_area.has_area():
		return
	draw_tool_names()
	pass


func draw_tool_names() -> void:
	var font := Fonts.medium()
	var font_size := Typography.label_large
	var labels := label_positions(font, font_size)
	for i: int in labels:
		var state := call_states[i]
		var opacity := smoothstep(0.25, 0.48, state.y) * (1.0 - smoothstep(0.76, LABEL_LIFETIME, state.z))
		opacity *= 1.0 - smoothstep(0.64, 1.0, finish - settle)
		var color := VisualColor.appearance_color(ThemeColor.accent_theme_color())
		if state.x == BranchState.SUCCESS:
			color = VisualColor.appearance_color(Color("ffd383"))
		elif state.x == BranchState.FAILED:
			color = Colors.error
		var origin := labels[i].position + Vector2.DOWN * font.get_ascent(font_size)
		var label := branches[i].label
		draw_string_outline(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ControlSize.border_lg, Color(Colors.app_background, opacity * 0.75))
		draw_string(font, origin, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(color, opacity))
	pass


## Reserve the pendants' swing arcs so a long name cannot cover its neighbors.
func label_positions(font: Font, font_size: int) -> Dictionary[int, Rect2]:
	var candidates: Array[int] = []
	var occupied: Array[Rect2] = []
	var labels: Dictionary[int, Rect2] = {}
	var radius := Vector2(0.042, 0.029) * framed_area.size.y
	for i in range(branches.size()):
		var state := call_states[i]
		if branches[i] == null or state.y <= 0.25:
			continue
		occupied.append(Rect2(pendant_position(i) - radius, radius * 2.0))
		if state.z < LABEL_LIFETIME:
			candidates.append(i)
	candidates.sort_custom(label_priority)
	for i in candidates:
		var extent := font.get_string_size(branches[i].label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var point := pendant_position(i)
		point.x = clampf(point.x - extent.x * 0.5, Margin.ma_1, maxf(Margin.ma_1, size.x - extent.x - Margin.ma_1))
		point.y += framed_area.size.y * 0.032
		var rect := Rect2(point, extent)
		if not Rect2(Vector2.ZERO, size).encloses(rect) or occupied.any(func(other: Rect2) -> bool: return other.intersects(rect)):
			continue
		labels[i] = rect
		# Leave room for both outlines and a clear gap between long names.
		occupied.append(rect.grow(Margin.ma_1 + 2 * ControlSize.border_lg))
		if labels.size() >= MAX_LABELS:
			break
	return labels


func pendant_position(index: int) -> Vector2:
	return framed_area.position + (flowers[index] + Geometry.ROOT) / Geometry.SPAN * framed_area.size


## Prefer live calls, then the newest result. Never move a pendant to fit a name.
func label_priority(a: int, b: int) -> bool:
	var first := call_states[a]
	var second := call_states[b]
	if first.x == BranchState.RUNNING:
		return second.x != BranchState.RUNNING or first.y < second.y
	return second.x != BranchState.RUNNING and first.z < second.z
