class_name ParticleAssemblyArt
extends VisualEffect

## Event-driven particle organism inspired by SpaceX Starfall's assembly art.
## One cloud continuously morphs between semantic sculptures instead of looping
## through fixed cards; agent and tool events become its visual choreography.

const PARTICLE_COUNT := 3000
const MORPH_SECONDS := 1.45
const TRAIL_STRIDE := 16
const AMBIENT_DUST_COUNT := 90
const PARTICLE_FRAME_INTERVAL := 1.0 / 60.0
const FORM_SETTLE_SECONDS := 0.18
const TOOL_RETURN_DELAY := 0.58
const MAX_SHOCKWAVES := 3
const FIELD_SHADER: Shader = preload("res://agent/views/visuals/particle_assembly_art/ParticleAssemblyArt.gdshader")

## Sculptures the cloud can morph into. New values go at the end: [member shader_form_value] feeds
## the raw ordinal to the shader's `form_id`, so inserting in the middle shifts every phase offset.
## [constant IDLE_FORMS] cycles the calm shapes; the concrete ones answer agent and tool events.
enum Form { DUST, CORE, DNA, NEURAL, SEARCH, DOCUMENT, TERMINAL, BRANCH, COMPLETE, ERROR, GEAR, RADAR, IMAGE, HOURGLASS, MEMORY, GLOBE, GAI, WORDMARK }

## Long idle stretches rotate through these instead of ping-ponging CORE/DNA, which made the
## rhythm obvious during a paused session.
const IDLE_FORMS: Array[Form] = [Form.CORE, Form.DNA, Form.GLOBE, Form.GAI, Form.WORDMARK]

## Tooth centers of the brand badge in degrees: five cogs across the top, round silhouette below.
const GAI_TEETH_DEGREES: Array[float] = [8.0, 52.0, 90.0, 128.0, 172.0]


class Speck extends RefCounted:
	var dust: Vector2
	var depth: float
	var phase: float
	var from_target: Vector3
	var to_target: Vector3
	var weight: float
	var delay: float


var specks: Array[Speck] = []
var forms: Dictionary[Form, Array] = {}
var current_form := Form.DUST
var target_form := Form.CORE
var morph := 0.0
var elapsed := 0.0
var activity := 0.35
var stream_energy := 0.0
var form_hold := 0.0
var shockwaves: Array[Dictionary] = []
var tool_count := 0
var failed_tool_count := 0
var ending := false
var ended_with_error := false
var field: ColorRect
var field_material: ShaderMaterial
var shader_flash := 0.0
var shader_flash_target := 0.0
var shader_palette_dirty := true
var frame_dna_cos := 1.0
var frame_dna_sin := 0.0
var frame_core_x_cos := 1.0
var frame_core_x_sin := 0.0
var frame_core_y_cos := 1.0
var frame_core_y_sin := 0.0
var frame_spin_cos := 1.0
var frame_spin_sin := 0.0
var frame_sweep_cos := 1.0
var frame_sweep_sin := 0.0
var redraw_accumulator := 0.0
var pending_form := -1
var core_return_timer := -1.0
var active_tools: Dictionary[String, Form] = {}
var shader_form_value := float(Form.CORE)


func _ready() -> void:
	super()
	setup_shader_field()
	build_forms()
	build_particles()
	pass


func on_theme_changed() -> void:
	on_visual_theme_changed()
	pass


func on_theme_color_changed() -> void:
	on_visual_theme_changed()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	activity = 0.55
	stream_energy = 0.0
	tool_count = 0
	failed_tool_count = 0
	active_tools.clear()
	pending_form = -1
	core_return_timer = -1.0
	ending = false
	ended_with_error = false
	shader_flash = 0.35
	shader_flash_target = 0.35
	shader_form_value = float(Form.WORDMARK)
	current_form = Form.DUST
	target_form = Form.WORDMARK
	morph = 0.0
	set_targets(Form.DUST, Form.WORDMARK)
	burst(0.25)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	ending = true
	ended_with_error = StringUtils.is_not_blank(error_message)
	request_form(Form.ERROR if ended_with_error else Form.COMPLETE, true)
	burst(1.0)
	if is_inside_tree():
		await get_tree().create_timer(2.6).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	ending = false
	activity = 1.0
	request_form(Form.NEURAL)
	burst(0.42)
	pass


func on_turn_end(_session_id: int) -> void:
	if not ending:
		request_form(Form.CORE)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or ending:
		return
	activity = minf(1.0, activity + float(chunk.length()) / 260.0)
	stream_energy = minf(1.0, stream_energy + float(chunk.length()) / 180.0)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING and target_form not in [Form.NEURAL, Form.DNA]:
		request_form(Form.NEURAL)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	if not ending:
		request_form(Form.DNA)
		burst(0.3)
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	tool_count += 1
	activity = 1.0
	var form := form_for_tool(tool_name)
	active_tools[tool_call_id] = form
	core_return_timer = -1.0
	request_form(form)
	burst(0.62)
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	active_tools.erase(tool_call_id)
	if result.is_error:
		failed_tool_count += 1
		request_form(Form.ERROR, true)
		core_return_timer = 0.9 if active_tools.is_empty() else -1.0
		burst(0.8)
	elif active_tools.is_empty():
		core_return_timer = TOOL_RETURN_DELAY
		burst(0.42)
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	redraw_accumulator += delta
	cache_frame_rotation()
	form_hold += delta
	activity = move_toward(activity, 0.2, delta * 0.24)
	stream_energy = move_toward(stream_energy, 0.0, delta * 0.5)
	shader_flash_target = move_toward(shader_flash_target, 0.0, delta * 1.15)
	shader_flash = lerpf(shader_flash, shader_flash_target, 1.0 - exp(-delta * 9.0))
	shader_form_value = lerpf(shader_form_value, float(target_form), 1.0 - exp(-delta * 4.5))
	if core_return_timer >= 0.0:
		core_return_timer -= delta
		if core_return_timer < 0.0 and active_tools.is_empty() and not ending:
			request_form(Form.CORE)
	if morph < 1.0:
		morph = minf(1.0, morph + delta / MORPH_SECONDS)
		if morph >= 1.0:
			current_form = target_form
	try_start_pending_form()
	if not ending and pending_form < 0 and form_hold > 5.8 and morph >= 1.0 and active_tools.is_empty():
		request_form(next_idle_form())
	for index in range(shockwaves.size() - 1, -1, -1):
		var wave: Dictionary = shockwaves[index]
		wave["age"] = float(wave["age"]) + delta
		if float(wave["age"]) >= 1.45:
			shockwaves.remove_at(index)
	update_shader_field()
	if redraw_accumulator >= PARTICLE_FRAME_INTERVAL:
		redraw_accumulator = fmod(redraw_accumulator, PARTICLE_FRAME_INTERVAL)
		queue_redraw()
	pass


func setup_shader_field() -> void:
	field = ColorRect.new()
	field.name = "ParticleEnergyField"
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field.show_behind_parent = true
	field.color = Color.WHITE
	field_material = ShaderMaterial.new()
	field_material.shader = FIELD_SHADER
	field.material = field_material
	add_child(field)
	update_shader_field()
	pass


func update_shader_field() -> void:
	if field_material == null:
		return
	if shader_palette_dirty:
		field_material.set_shader_parameter("accent_color", VisualColor.appearance_color(ThemeColor.accent_theme_color()))
		field_material.set_shader_parameter("state_color", form_color())
		field_material.set_shader_parameter("dark_theme", 1.0 if ThemeColor.is_dark_theme() else 0.0)
		shader_palette_dirty = false
	field_material.set_shader_parameter("activity", activity)
	field_material.set_shader_parameter("morph", morph)
	field_material.set_shader_parameter("event_flash", shader_flash)
	field_material.set_shader_parameter("form_id", shader_form_value)
	field_material.set_shader_parameter("viewport_size", size)
	pass


func on_visual_theme_changed() -> void:
	shader_palette_dirty = true
	queue_redraw()
	pass


func cache_frame_rotation() -> void:
	var dna_angle := elapsed * 0.3
	frame_dna_cos = cos(dna_angle)
	frame_dna_sin = sin(dna_angle)
	var core_x_angle := sin(elapsed * 0.25) * 0.15
	frame_core_x_cos = cos(core_x_angle)
	frame_core_x_sin = sin(core_x_angle)
	var core_y_angle := elapsed * 0.16
	frame_core_y_cos = cos(core_y_angle)
	frame_core_y_sin = sin(core_y_angle)
	# GEAR turns in plane like a mechanism; RADAR sweeps faster so the beam reads as scanning.
	var spin_angle := elapsed * 0.26
	frame_spin_cos = cos(spin_angle)
	frame_spin_sin = sin(spin_angle)
	var sweep_angle := -elapsed * 0.9
	frame_sweep_cos = cos(sweep_angle)
	frame_sweep_sin = sin(sweep_angle)
	pass


func _draw() -> void:
	if size.x < 160.0 or size.y < 120.0:
		return
	var center := size * 0.5
	var base_scale := minf(size.x, size.y) * 0.35
	draw_ambient_dust(center, base_scale)
	draw_shockwaves(center, base_scale)
	var eased := ease_in_out_cubic(morph)
	var base_color := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.0, 0.9, 1.12)
	var hot_color := form_color()
	for index in range(specks.size()):
		var speck := specks[index]
		var local_ease := ease_in_out_cubic(clampf((eased - speck.delay * 0.22) / 0.78, 0.0, 1.0))
		var pos := particle_position(speck, local_ease, center, base_scale, elapsed)
		var depth := lerpf(speck.from_target.z, speck.to_target.z, local_ease)
		var pulse := energy_pulse(index)
		var alpha := clampf((0.3 + speck.depth * 0.35 + depth * 0.12) * speck.weight + pulse * 0.28, 0.08, 1.0)
		var radius := clampf(0.65 + speck.depth * 0.65 + pulse * 0.9 + depth * 0.18, 0.55, 2.45)
		var color := hot_color if pulse > 0.28 or speck.weight > 1.25 else base_color
		if index % TRAIL_STRIDE == 0 and morph < 0.96:
			var previous_ease := maxf(0.0, local_ease - 0.035 - activity * 0.025)
			var previous := particle_position(speck, previous_ease, center, base_scale, elapsed - 0.025)
			draw_line(previous, pos, VisualColor.stroke(color, alpha * 0.26), maxf(0.55, radius * 0.46), true)
		# Starfall's original canvas uses square specks. Rects also batch far more cheaply
		# than thousands of tessellated circles while the transcript is repainting.
		var speck_size := radius * 1.42
		draw_rect(Rect2(pos - Vector2.ONE * speck_size * 0.5, Vector2.ONE * speck_size), VisualColor.stroke(color, alpha))
	pass


func change_form(form: Form, force: bool = false) -> void:
	if form == target_form and not force:
		return
	var eased := ease_in_out_cubic(morph)
	for index in range(specks.size()):
		var speck := specks[index]
		speck.from_target = speck.from_target.lerp(speck.to_target, eased)
	target_form = form
	shader_palette_dirty = true
	var targets: Array = forms[form]
	for index in range(specks.size()):
		var target_data: Dictionary = targets[speck_target_index(index, targets.size())]
		specks[index].to_target = target_data["point"]
		specks[index].weight = target_data["weight"]
	morph = 0.0
	form_hold = 0.0
	pass


## Coalesces rapid event changes. Normal requests wait for the current morph to finish;
## priority requests replace the pending target but still preserve the active trajectory.
func request_form(form: Form, priority: bool = false) -> void:
	if form == target_form and pending_form < 0:
		return
	if priority or pending_form < 0 or form != Form.CORE:
		pending_form = form
	try_start_pending_form()
	pass


## Idle progression. Unknown current shape (a work form just ended) restarts the calm cycle at CORE.
func next_idle_form() -> Form:
	var index := IDLE_FORMS.find(target_form)
	if index < 0:
		return Form.CORE
	return IDLE_FORMS[(index + 1) % IDLE_FORMS.size()] as Form


func try_start_pending_form() -> void:
	if pending_form < 0 or morph < 1.0:
		return
	if pending_form == target_form:
		pending_form = -1
		return
	if form_hold < MORPH_SECONDS + FORM_SETTLE_SECONDS:
		return
	var next_form := pending_form as Form
	pending_form = -1
	change_form(next_form)
	pass


func set_targets(from: Form, to: Form) -> void:
	var from_targets: Array = forms[from]
	var to_targets: Array = forms[to]
	for index in range(specks.size()):
		var from_data: Dictionary = from_targets[speck_target_index(index, from_targets.size())]
		var to_data: Dictionary = to_targets[speck_target_index(index, to_targets.size())]
		specks[index].from_target = from_data["point"]
		specks[index].to_target = to_data["point"]
		specks[index].weight = to_data["weight"]
	pass


## Built-in tool names decide the sculpture first. Substring matching alone misfiled tools
## (`memory_read` matched "read" and became DOCUMENT, `browser_open` matched "browser" and became a
## magnifier); only the git workflow stays keyword-based because it arrives through bash, and any
## remaining name — MCP servers, future registries — falls back to GEAR.
func form_for_tool(tool_name: String) -> Form:
	match tool_name:
		ReadImageTool.NAME:
			return Form.IMAGE
		ReadTool.NAME, WriteTool.NAME, EditTool.NAME, DeleteTool.NAME:
			return Form.DOCUMENT
		GlobTool.NAME, GrepTool.NAME, ListDirTool.NAME:
			return Form.RADAR
		BashTool.NAME:
			return Form.TERMINAL
		BashProcessTool.NAME:
			return Form.HOURGLASS
		WebSearchTool.NAME, WebFetchTool.NAME, BrowserOpenTool.NAME, BrowserObserveTool.NAME, BrowserActTool.NAME:
			return Form.SEARCH
		MemoryToolRegistry.MemoryReadTool.NAME, MemoryToolRegistry.MemoryWriteTool.NAME:
			return Form.MEMORY
	var normalized := tool_name.to_lower()
	if "git" in normalized or "branch" in normalized or "commit" in normalized:
		return Form.BRANCH
	return Form.GEAR


func build_forms() -> void:
	forms[Form.DUST] = build_dust()
	forms[Form.CORE] = build_core()
	forms[Form.DNA] = build_helix()
	forms[Form.NEURAL] = build_neural()
	forms[Form.SEARCH] = build_search()
	forms[Form.DOCUMENT] = build_document()
	forms[Form.TERMINAL] = build_terminal()
	forms[Form.BRANCH] = build_branch()
	forms[Form.COMPLETE] = build_complete()
	forms[Form.ERROR] = build_error()
	forms[Form.GEAR] = build_gear()
	forms[Form.RADAR] = build_radar()
	forms[Form.IMAGE] = build_image()
	forms[Form.HOURGLASS] = build_hourglass()
	forms[Form.MEMORY] = build_memory()
	forms[Form.GLOBE] = build_globe()
	forms[Form.GAI] = build_gai()
	forms[Form.WORDMARK] = build_wordmark()
	pass


func build_particles() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 0x51A7FA11
	for index in range(PARTICLE_COUNT):
		var speck := Speck.new()
		speck.dust = Vector2(random.randf_range(-1.25, 1.25), random.randf_range(-0.9, 0.9))
		speck.depth = random.randf()
		speck.phase = random.randf_range(0.0, TAU)
		speck.delay = random.randf()
		specks.append(speck)
	set_targets(Form.DUST, Form.CORE)
	pass


func build_dust() -> Array:
	var points: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = 0xD057A11
	for index in range(PARTICLE_COUNT):
		points.append(point(Vector3(random.randf_range(-1.28, 1.28), random.randf_range(-0.88, 0.88), random.randf_range(-0.5, 0.5)), 0.6))
	return points


func build_core() -> Array:
	var points: Array = []
	for index in range(780):
		var y := 1.0 - 2.0 * (float(index) + 0.5) / 780.0
		var ring := sqrt(maxf(0.0, 1.0 - y * y))
		var angle := 2.399963 * float(index)
		points.append(point(Vector3(ring * cos(angle), y, ring * sin(angle)) * 0.58, 1.0))
	for ring_index in range(4):
		var radius := 0.78 + float(ring_index) * 0.13
		for index in range(220):
			var angle := TAU * float(index) / 220.0
			var p := Vector3(cos(angle) * radius, sin(angle) * radius * 0.34, 0.0)
			points.append(point(rotate_x(p, float(ring_index) * 0.58), 0.75))
	return points


func build_helix() -> Array:
	var points: Array = []
	for index in range(720):
		var u := float(index) / 719.0
		for phase_value: float in [0.0, PI]:
			var angle: float = u * TAU * 2.5 + phase_value
			points.append(point(Vector3((u - 0.5) * 1.85, cos(angle) * 0.35, sin(angle) * 0.35), 1.15))
	for rung in range(28):
		var u := (float(rung) + 0.5) / 28.0
		var angle := u * TAU * 2.5
		var a := Vector3((u - 0.5) * 1.85, cos(angle) * 0.35, sin(angle) * 0.35)
		var b := Vector3(a.x, -a.y, -a.z)
		for step in range(28):
			points.append(point(a.lerp(b, float(step + 1) / 29.0), 1.38 if rung == 14 else 0.85))
	return points


func build_neural() -> Array:
	var points: Array = []
	var centers: Array[Vector3] = [Vector3.ZERO, Vector3(-0.75, -0.35, 0.1), Vector3(-0.62, 0.55, -0.15), Vector3(0.72, -0.42, -0.08), Vector3(0.68, 0.5, 0.16), Vector3(0.0, -0.82, 0.05), Vector3(0.05, 0.86, -0.04)]
	for center_index in range(centers.size()):
		for index in range(180):
			var angle := TAU * float(index) / 180.0
			var radius := 0.08 + 0.055 * sin(float(index) * 2.399)
			points.append(point(centers[center_index] + Vector3(cos(angle), sin(angle), sin(angle * 2.0)) * radius, 1.4 if center_index == 0 else 1.0))
	for index in range(1, centers.size()):
		append_line(points, centers[0], centers[index], 185, 0.82)
		append_line(points, centers[index], centers[1 + index % (centers.size() - 1)], 80, 0.62)
	return points


func build_search() -> Array:
	var points: Array = []
	for ring_index in range(7):
		var radius := 0.56 + float(ring_index - 3) * 0.012
		for index in range(330):
			var angle := TAU * float(index) / 330.0
			points.append(point(Vector3(cos(angle) * radius - 0.16, sin(angle) * radius + 0.12, sin(angle) * 0.08), 1.0))
	append_line(points, Vector3(0.25, -0.28, 0.0), Vector3(0.92, -0.92, 0.0), 690, 1.25)
	return points


func build_document() -> Array:
	var points: Array = []
	for edge in range(4):
		var a: Vector3
		var b: Vector3
		if edge == 0: a = Vector3(-0.62, -0.82, 0.0); b = Vector3(-0.62, 0.82, 0.0)
		elif edge == 1: a = Vector3(-0.62, 0.82, 0.0); b = Vector3(0.32, 0.82, 0.0)
		elif edge == 2: a = Vector3(0.62, 0.52, 0.0); b = Vector3(0.62, -0.82, 0.0)
		else: a = Vector3(0.62, -0.82, 0.0); b = Vector3(-0.62, -0.82, 0.0)
		append_line(points, a, b, 330, 1.0)
	append_line(points, Vector3(0.32, 0.82, 0.0), Vector3(0.62, 0.52, 0.0), 220, 1.25)
	append_line(points, Vector3(0.32, 0.82, 0.0), Vector3(0.32, 0.52, 0.0), 150, 0.9)
	append_line(points, Vector3(0.32, 0.52, 0.0), Vector3(0.62, 0.52, 0.0), 150, 0.9)
	for row in range(5):
		append_line(points, Vector3(-0.4, 0.25 - float(row) * 0.22, 0.02), Vector3(0.4 - float(row % 2) * 0.14, 0.25 - float(row) * 0.22, 0.02), 190, 0.72)
	return points


func build_terminal() -> Array:
	var points: Array = []
	append_line(points, Vector3(-0.72, 0.45, 0.0), Vector3(-0.12, 0.0, 0.0), 760, 1.2)
	append_line(points, Vector3(-0.12, 0.0, 0.0), Vector3(-0.72, -0.45, 0.0), 760, 1.2)
	append_line(points, Vector3(0.02, -0.48, 0.0), Vector3(0.78, -0.48, 0.0), 900, 1.0)
	return points


func build_branch() -> Array:
	var points: Array = []
	append_line(points, Vector3(0.0, 0.9, 0.0), Vector3(0.0, -0.9, 0.0), 900, 1.0)
	append_line(points, Vector3(0.0, 0.42, 0.0), Vector3(-0.68, 0.05, 0.0), 520, 0.9)
	append_line(points, Vector3(-0.68, 0.05, 0.0), Vector3(-0.68, -0.48, 0.0), 390, 0.9)
	append_line(points, Vector3(0.0, 0.0, 0.0), Vector3(0.7, -0.38, 0.0), 520, 0.9)
	for center: Vector3 in [Vector3(0.0, 0.9, 0.0), Vector3(0.0, -0.9, 0.0), Vector3(-0.68, -0.48, 0.0), Vector3(0.7, -0.38, 0.0)]:
		for index in range(120):
			var angle := TAU * float(index) / 120.0
			points.append(point(center + Vector3(cos(angle), sin(angle), 0.0) * 0.09, 1.35))
	return points


func build_complete() -> Array:
	var points: Array = []
	append_line(points, Vector3(-0.82, 0.0, 0.0), Vector3(-0.22, -0.58, 0.0), 1050, 1.25)
	append_line(points, Vector3(-0.22, -0.58, 0.0), Vector3(0.92, 0.66, 0.0), 1700, 1.35)
	for index in range(360):
		var angle := TAU * float(index) / 360.0
		points.append(point(Vector3(cos(angle), sin(angle), 0.0) * 1.08, 0.48))
	return points


func build_error() -> Array:
	var points: Array = []
	for index in range(2200):
		var angle := TAU * float(index) / 2200.0
		if absf(wrapf(angle - PI * 0.25, -PI, PI)) < 0.2:
			continue
		points.append(point(Vector3(cos(angle), sin(angle), sin(angle * 3.0) * 0.08) * 0.78, 1.0))
	append_line(points, Vector3(-0.42, 0.42, 0.0), Vector3(0.42, -0.42, 0.0), 520, 1.35)
	append_line(points, Vector3(0.42, 0.42, 0.0), Vector3(-0.42, -0.42, 0.0), 520, 1.35)
	return points


## Fallback sculpture for tools this build does not know: MCP servers and future registries.
## The silhouette is a toothed cog rather than a core so an unknown tool still reads as "something
## external is running" instead of looking like idle.
func build_gear() -> Array:
	var points: Array = []
	var teeth := 12
	var tooth_samples := 16
	var profile: Array[Vector3] = []
	for index in range(teeth * tooth_samples):
		var tooth_phase := fposmod(float(index) / float(tooth_samples), 1.0)
		var radius := 0.56
		if tooth_phase < 0.3:
			radius = 0.8
		elif tooth_phase < 0.45:
			radius = lerpf(0.8, 0.56, (tooth_phase - 0.3) / 0.15)
		elif tooth_phase < 0.85:
			radius = 0.56
		else:
			radius = lerpf(0.56, 0.8, (tooth_phase - 0.85) / 0.15)
		var angle := TAU * float(index) / float(teeth * tooth_samples)
		profile.append(Vector3(cos(angle) * radius, sin(angle) * radius, 0.0))
	for index in range(profile.size()):
		append_line(points, profile[index], profile[(index + 1) % profile.size()], 9, 1.02)
	append_ellipse(points, Vector3.ZERO, 0.24, 0.24, 300, 1.1)
	append_ellipse(points, Vector3.ZERO, 0.12, 0.12, 160, 0.9)
	for spoke in range(4):
		var angle := TAU * float(spoke) / 4.0 + PI * 0.25
		append_line(points, Vector3(cos(angle) * 0.24, sin(angle) * 0.24, 0.0), Vector3(cos(angle) * 0.56, sin(angle) * 0.56, 0.0), 90, 0.8)
	return points


## Explorer tools (grep / glob / list_dir). Distinct from SEARCH because a dial has no handle and
## shows several nested rings; the beam spins through [method animate_point].
func build_radar() -> Array:
	var points: Array = []
	for ring_index in range(4):
		var radius := 0.26 + float(ring_index) * 0.19
		append_arc(points, Vector3.ZERO, radius, radius, 0.0, TAU - 0.34, 300, 1.25 if ring_index == 0 else 0.82)
	for tick in range(8):
		var angle := TAU * float(tick) / 8.0
		var inner := 0.86
		var outer := 0.95 if tick % 2 == 0 else 0.9
		append_line(points, Vector3(cos(angle) * inner, sin(angle) * inner, 0.0), Vector3(cos(angle) * outer, sin(angle) * outer, 0.0), 40, 0.7)
	for beam in range(3):
		var beam_angle := -0.6 - float(beam) * 0.16
		var length := 0.83 - float(beam) * 0.12
		append_line(points, Vector3.ZERO, Vector3(cos(beam_angle) * length, sin(beam_angle) * length, 0.0), 280 - beam * 70, 1.4 - float(beam) * 0.3)
	var blips: Array[Vector3] = [Vector3(0.42, 0.34, 0.0), Vector3(-0.5, -0.26, 0.0), Vector3(0.16, -0.58, 0.0), Vector3(-0.22, 0.52, 0.0), Vector3(0.58, -0.06, 0.0)]
	for blip: Vector3 in blips:
		# Concentric rings read as a solid contact dot once the specks overlap.
		for step in range(3):
			append_ellipse(points, blip, 0.038 - float(step) * 0.012, 0.038 - float(step) * 0.012, 30, 1.45)
	return points


## Image reads: frame plus the classic sun-and-ridges pictogram, so it cannot be confused with the
## folded-corner DOCUMENT used for text files.
func build_image() -> Array:
	var points: Array = []
	var left := -0.92
	var right := 0.92
	var top := 0.68
	var bottom := -0.68
	append_line(points, Vector3(left, bottom, 0.0), Vector3(left, top, 0.0), 300, 1.15)
	append_line(points, Vector3(left, top, 0.0), Vector3(right, top, 0.0), 340, 1.15)
	append_line(points, Vector3(right, top, 0.0), Vector3(right, bottom, 0.0), 300, 1.15)
	append_line(points, Vector3(right, bottom, 0.0), Vector3(left, bottom, 0.0), 340, 1.15)
	append_ellipse(points, Vector3(0.5, 0.34, 0.0), 0.13, 0.13, 180, 1.3)
	var ridges: Array[Vector3] = [Vector3(-0.78, -0.5, 0.0), Vector3(-0.3, 0.02, 0.0), Vector3(-0.02, -0.26, 0.0), Vector3(0.3, 0.16, 0.0), Vector3(0.62, -0.2, 0.0), Vector3(0.78, -0.5, 0.0)]
	for index in range(ridges.size() - 1):
		append_line(points, ridges[index], ridges[index + 1], 240, 1.05)
	return points


## Long waits: bash_process polling and any future backoff. Nothing else in the set says "still
## running", and the falling sand gives the idle forms something to contrast against.
func build_hourglass() -> Array:
	var points: Array = []
	var half_width := 0.46
	var cap_y := 0.74
	append_line(points, Vector3(-half_width, cap_y, 0.0), Vector3(half_width, cap_y, 0.0), 380, 1.4)
	append_line(points, Vector3(-half_width, -cap_y, 0.0), Vector3(half_width, -cap_y, 0.0), 380, 1.4)
	append_line(points, Vector3(-half_width, cap_y, 0.0), Vector3.ZERO, 460, 1.1)
	append_line(points, Vector3(half_width, cap_y, 0.0), Vector3.ZERO, 460, 1.1)
	append_line(points, Vector3(-half_width, -cap_y, 0.0), Vector3.ZERO, 460, 1.1)
	append_line(points, Vector3(half_width, -cap_y, 0.0), Vector3.ZERO, 460, 1.1)
	# Sand: the wedge left in the upper bulb, the falling stream, and the pile filling the lower one.
	append_line(points, Vector3(-0.24, 0.52, 0.0), Vector3(0.24, 0.52, 0.0), 200, 0.72)
	append_line(points, Vector3(-0.12, 0.4, 0.0), Vector3(0.12, 0.4, 0.0), 140, 0.66)
	append_line(points, Vector3(0.0, 0.3, 0.0), Vector3(0.0, -0.26, 0.0), 220, 0.55)
	append_line(points, Vector3(-0.12, -0.38, 0.0), Vector3(0.12, -0.38, 0.0), 140, 0.6)
	append_line(points, Vector3(-0.22, -0.5, 0.0), Vector3(0.22, -0.5, 0.0), 180, 0.68)
	append_line(points, Vector3(-0.34, -0.62, 0.0), Vector3(0.34, -0.62, 0.0), 220, 0.75)
	return points


## Durable memory tools: a stacked disk cylinder. Neutral color in [method form_color] keeps it
## visually separate from the accent-colored work shapes.
func build_memory() -> Array:
	var points: Array = []
	var radius_x := 0.7
	var radius_y := 0.24
	var tiers: Array[float] = [0.46, 0.0, -0.46]
	for tier_index in range(tiers.size()):
		append_ellipse(points, Vector3(0.0, tiers[tier_index], 0.0), radius_x, radius_y, 320, 1.35 if tier_index == 0 else 0.85)
	append_line(points, Vector3(-radius_x, 0.46, 0.0), Vector3(-radius_x, -0.46, 0.0), 420, 1.05)
	append_line(points, Vector3(radius_x, 0.46, 0.0), Vector3(radius_x, -0.46, 0.0), 420, 1.05)
	append_ellipse(points, Vector3(0.0, 0.46, 0.0), 0.34, 0.12, 200, 1.15)
	return points


## Third idle shape: a wireframe globe spinning through [method animate_point] so a long pause no
## longer alternates between only two silhouettes.
func build_globe() -> Array:
	var points: Array = []
	var radius := 0.8
	for latitude: float in [-60.0, -30.0, 0.0, 30.0, 60.0]:
		var radians := deg_to_rad(latitude)
		var ring_radius := radius * cos(radians)
		append_ellipse(points, Vector3(0.0, radius * sin(radians), 0.0), ring_radius, ring_radius * 0.26, 280, 0.9)
	for longitude in range(6):
		var lon_radius := radius * absf(cos(PI * float(longitude) / 6.0))
		if lon_radius < 0.02:
			append_line(points, Vector3(0.0, -radius, 0.0), Vector3(0.0, radius, 0.0), 300, 0.8)
			continue
		append_ellipse(points, Vector3.ZERO, lon_radius, radius, 300, 1.0 if longitude == 0 else 0.8)
	return points


## Brand mark: the gear badge with its teeth across the top, the pixel "AI" lettering, the pill
## separator, and the circuit traces. Letters carry the hot weight so the mark reads as a logo
## before the badge outline resolves.
func build_gai() -> Array:
	var points: Array = []
	var contour_samples := 200
	for index in range(contour_samples):
		var angle := TAU * float(index) / float(contour_samples)
		var next_angle := TAU * float(index + 1) / float(contour_samples)
		var from := Vector3(cos(angle), sin(angle), 0.0) * gai_outline_radius(angle)
		var to := Vector3(cos(next_angle), sin(next_angle), 0.0) * gai_outline_radius(next_angle)
		append_line(points, from, to, 7, 1.0)
	append_gai_letters(points)
	append_line(points, Vector3(0.18, -0.13, 0.0), Vector3(0.18, 0.13, 0.0), 80, 0.95)
	append_ellipse(points, Vector3(0.18, 0.13, 0.0), 0.035, 0.035, 26, 0.95)
	append_ellipse(points, Vector3(0.18, -0.13, 0.0), 0.035, 0.035, 26, 0.95)
	var trace: Array[Vector3] = [Vector3(-0.72, -0.42, 0.0), Vector3(-0.38, -0.42, 0.0), Vector3(-0.28, -0.54, 0.0), Vector3(0.08, -0.54, 0.0), Vector3(0.18, -0.42, 0.0), Vector3(0.64, -0.42, 0.0)]
	for index in range(trace.size() - 1):
		append_line(points, trace[index], trace[index + 1], 65, 0.9)
	# The two vents cut through the right edge, exactly like the logo's side traces.
	append_line(points, Vector3(0.74, -0.06, 0.0), Vector3(0.98, -0.06, 0.0), 50, 0.9)
	append_line(points, Vector3(0.74, -0.24, 0.0), Vector3(0.98, -0.24, 0.0), 50, 0.9)
	return points


## Full wordmark: the app name "GAI" spelled out in the same pixel lettering. Its width matches the
## dust cloud's spread, so the session-start reveal lands on a stable silhouette.
func build_wordmark() -> Array:
	var points: Array = []
	var glyphs: Array[Dictionary] = [
		{"left": -1.125, "rows": ["01110", "10001", "10000", "10111", "01111"]},
		{"left": -0.225, "rows": ["01110", "10001", "11111", "10001", "10001"]},
		{"left": 0.675, "rows": ["111", "010", "010", "010", "111"]},
	]
	append_pixel_glyphs(points, glyphs, 0.15, 0.0, 1)
	return points


## Badge silhouette: cog teeth over the upper half, plain round edge underneath. Teeth are flat
## plateaus with a short taper so the five bumps stay separate at particle resolution.
func gai_outline_radius(angle: float) -> float:
	var radius := 0.86
	for tooth_degrees: float in GAI_TEETH_DEGREES:
		var delta := absf(wrapf(angle - deg_to_rad(tooth_degrees), -PI, PI))
		if delta > 0.34:
			continue
		if delta <= 0.19:
			radius = maxf(radius, 1.0)
		else:
			radius = maxf(radius, lerpf(1.0, 0.86, (delta - 0.19) / 0.15))
	return radius


## Pixel "AI" of the logo. Weight above 1.25 routes the cells through the hot color in
## [method _draw], so the lettering glows against the badge outline.
func append_gai_letters(points: Array) -> void:
	var glyphs: Array[Dictionary] = [
		{"left": -0.62, "rows": ["01110", "10001", "11111", "10001", "10001"]},
		{"left": 0.26, "rows": ["111", "010", "010", "010", "111"]},
	]
	append_pixel_glyphs(points, glyphs, 0.13, 0.02)
	pass


## Lays the pixel glyphs out left to right and draws every lit cell. Shared by the badge's compact
## "AI" and the full GAI wordmark so both keep identical letterforms.
func append_pixel_glyphs(points: Array, glyphs: Array[Dictionary], cell: float, center_y: float, rings: int = 2) -> void:
	var half := cell * 0.5
	for glyph: Dictionary in glyphs:
		var rows: Array = glyph["rows"]
		var left: float = glyph["left"]
		var top := center_y + float(rows.size()) * half - half
		for row_index in range(rows.size()):
			var row: String = rows[row_index]
			for column in range(row.length()):
				if row[column] != "1":
					continue
				var cell_center := Vector3(left + float(column) * cell + half, top - float(row_index) * cell, 0.0)
				append_pixel(points, cell_center, half * 0.94, rings)
	pass


## One block of the pixel lettering. [param rings] nested square outlines: two where the lettering
## shares the speck budget with a larger mark (the badge), one where it is the whole sculpture.
## With a fixed 3000 specks, a single bright ring reads bolder than two dim ones.
func append_pixel(points: Array, center: Vector3, half: float, rings: int = 2) -> void:
	for step in range(rings):
		var h := half * (1.0 - 0.5 * float(step))
		var corners: Array[Vector3] = [
			Vector3(center.x - h, center.y - h, 0.0),
			Vector3(center.x + h, center.y - h, 0.0),
			Vector3(center.x + h, center.y + h, 0.0),
			Vector3(center.x - h, center.y + h, 0.0),
		]
		for index in range(4):
			append_line(points, corners[index], corners[(index + 1) % 4], 12 if rings == 1 else 8 - step * 2, 1.45)
	pass


func append_line(points: Array, from: Vector3, to: Vector3, count: int, weight: float) -> void:
	for index in range(count):
		points.append(point(from.lerp(to, float(index) / maxf(1.0, float(count - 1))), weight))
	pass


## Closed ring in the XY plane. Radii differ so one helper covers circles and flattened ellipses.
func append_ellipse(points: Array, center: Vector3, radius_x: float, radius_y: float, count: int, weight: float) -> void:
	for index in range(count):
		var angle := TAU * float(index) / float(count)
		points.append(point(center + Vector3(cos(angle) * radius_x, sin(angle) * radius_y, 0.0), weight))
	pass


## Open ring segment. Radar dials use it to leave the gap that separates them from the SEARCH lens.
func append_arc(points: Array, center: Vector3, radius_x: float, radius_y: float, from_angle: float, to_angle: float, count: int, weight: float) -> void:
	for index in range(count):
		var angle := lerpf(from_angle, to_angle, float(index) / maxf(1.0, float(count - 1)))
		points.append(point(center + Vector3(cos(angle) * radius_x, sin(angle) * radius_y, 0.0), weight))
	pass


func point(pos: Vector3, weight: float) -> Dictionary:
	return {"point": pos, "weight": weight}


## Spreads the fixed speck budget across the whole target list. The plain `index % size` mapping
## dropped everything past index [constant PARTICLE_COUNT], which silently erased the tail of every
## sculpture built from more points than there are specks (hourglass sand, last globe meridian).
func speck_target_index(index: int, count: int) -> int:
	return int(float(index) * float(count) / float(PARTICLE_COUNT))


func particle_position(speck: Speck, amount: float, center: Vector2, base_scale: float, time: float) -> Vector2:
	var from_point := animate_point(speck.from_target, current_form, speck.phase, time)
	var to_point := animate_point(speck.to_target, target_form, speck.phase, time)
	var point_3d := from_point.lerp(to_point, amount)
	var swirl := sin(PI * amount) * (0.14 + activity * 0.08)
	var delta := Vector2(to_point.x - from_point.x, -(to_point.y - from_point.y))
	var projected := Vector2(point_3d.x, -point_3d.y)
	projected += Vector2(-delta.y, delta.x) * swirl
	return center + projected * base_scale * perspective(point_3d.z)


func animate_point(value: Vector3, form: Form, phase: float, time: float) -> Vector3:
	var point_value := value
	if form == Form.DUST:
		point_value += Vector3(sin(time * 0.32 + phase) * 0.035, cos(time * 0.27 + phase * 1.3) * 0.04, 0.0)
	elif form == Form.DNA:
		point_value = rotate_x_frame(point_value, frame_dna_cos, frame_dna_sin)
	elif form == Form.GEAR:
		point_value = rotate_z_frame(point_value, frame_spin_cos, frame_spin_sin)
	elif form == Form.RADAR:
		point_value = rotate_z_frame(point_value, frame_sweep_cos, frame_sweep_sin)
	elif form in [Form.CORE, Form.NEURAL, Form.GLOBE]:
		point_value = rotate_y_frame(rotate_x_frame(point_value, frame_core_x_cos, frame_core_x_sin), frame_core_y_cos, frame_core_y_sin)
	elif form == Form.BRANCH:
		point_value.z += sin(time * 1.1 + point_value.y * 4.0 + phase) * 0.055
	return point_value


func perspective(depth: float) -> float:
	return 1.12 / maxf(0.72, 1.12 - depth * 0.24)


func energy_pulse(index: int) -> float:
	var travel := fposmod(elapsed * (0.34 + activity * 0.48) + float(index) / float(PARTICLE_COUNT), 1.0)
	var band := 1.0 - smoothstep(0.08, 0.34, absf(travel - 0.5))
	return clampf(band * (0.34 + activity * 0.5) + stream_energy * 0.22, 0.0, 1.0)


func form_color() -> Color:
	if target_form == Form.ERROR:
		return VisualColor.appearance_color(Colors.error)
	if target_form == Form.COMPLETE:
		return VisualColor.appearance_color(Colors.success)
	if target_form == Form.HOURGLASS:
		return VisualColor.appearance_color(Colors.warning)
	if target_form == Form.MEMORY:
		return VisualColor.appearance_color(Colors.secondary_text)
	if target_form in [Form.GAI, Form.WORDMARK]:
		return VisualColor.appearance_color(ThemeColor.accent_theme_color())
	if target_form == Form.GEAR:
		return VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.16)
	if target_form in [Form.SEARCH, Form.TERMINAL, Form.RADAR]:
		return VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.09)
	return VisualColor.appearance_color(ThemeColor.accent_theme_color(), -0.06)


func burst(strength: float) -> void:
	if not shockwaves.is_empty() and float(shockwaves.back()["age"]) < 0.24:
		shockwaves.back()["strength"] = maxf(float(shockwaves.back()["strength"]), strength)
	else:
		if shockwaves.size() >= MAX_SHOCKWAVES:
			shockwaves.pop_front()
		shockwaves.append({"age": 0.0, "strength": strength})
	shader_flash_target = maxf(shader_flash_target, strength)
	pass


func draw_shockwaves(center: Vector2, base_scale: float) -> void:
	for wave: Dictionary in shockwaves:
		var progress := float(wave["age"]) / 1.45
		var strength := float(wave["strength"])
		var color := form_color()
		draw_arc(center, base_scale * (0.16 + progress * 1.5), 0.0, TAU, 128, VisualColor.stroke(color, (1.0 - progress) * 0.32 * strength), 1.2, true)
	pass


func draw_ambient_dust(center: Vector2, base_scale: float) -> void:
	var color := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.03)
	for index in range(AMBIENT_DUST_COUNT):
		var phase := float(index) * 2.399963
		var orbit := 1.25 + fmod(float(index) * 0.173, 0.95)
		var angle := phase + elapsed * (0.018 + float(index % 7) * 0.004)
		var pos := center + Vector2(cos(angle) * orbit, sin(angle) * orbit * 0.62) * base_scale
		pos += Vector2(sin(elapsed * 0.3 + phase), cos(elapsed * 0.26 + phase)) * 8.0
		var twinkle := 0.5 + sin(elapsed * 1.3 + phase) * 0.5
		draw_circle(pos, 0.45 + twinkle * 0.55, VisualColor.stroke(color, 0.08 + twinkle * 0.16))
	pass


func ease_in_out_cubic(value: float) -> float:
	if value < 0.5:
		return 4.0 * value * value * value
	return 1.0 - pow(-2.0 * value + 2.0, 3.0) * 0.5


func rotate_x(value: Vector3, angle: float) -> Vector3:
	var cosine := cos(angle)
	var sine := sin(angle)
	return Vector3(value.x, value.y * cosine - value.z * sine, value.y * sine + value.z * cosine)


func rotate_y(value: Vector3, angle: float) -> Vector3:
	var cosine := cos(angle)
	var sine := sin(angle)
	return Vector3(value.x * cosine + value.z * sine, value.y, -value.x * sine + value.z * cosine)


func rotate_x_frame(value: Vector3, cosine: float, sine: float) -> Vector3:
	return Vector3(value.x, value.y * cosine - value.z * sine, value.y * sine + value.z * cosine)


func rotate_y_frame(value: Vector3, cosine: float, sine: float) -> Vector3:
	return Vector3(value.x * cosine + value.z * sine, value.y, -value.x * sine + value.z * cosine)


func rotate_z_frame(value: Vector3, cosine: float, sine: float) -> Vector3:
	return Vector3(value.x * cosine - value.y * sine, value.x * sine + value.y * cosine, value.z)
