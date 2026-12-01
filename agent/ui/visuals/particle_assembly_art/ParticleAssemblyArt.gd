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
const FIELD_SHADER: Shader = preload("res://agent/ui/visuals/particle_assembly_art/ParticleAssemblyArt.gdshader")

enum Form { DUST, CORE, DNA, NEURAL, SEARCH, DOCUMENT, TERMINAL, BRANCH, COMPLETE, ERROR }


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
	gdf.events.theme_changed.connect(on_visual_theme_changed)
	gdf.events.theme_color_changed.connect(on_visual_theme_changed)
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
	shader_form_value = float(Form.CORE)
	current_form = Form.DUST
	target_form = Form.CORE
	morph = 0.0
	set_targets(Form.DUST, Form.CORE)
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
		request_form(Form.DNA if target_form == Form.CORE else Form.CORE)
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
	pass


func _draw() -> void:
	if size.x < 160.0 or size.y < 120.0:
		return
	var center := size * 0.5
	var scale := minf(size.x, size.y) * 0.35
	draw_ambient_dust(center, scale)
	draw_shockwaves(center, scale)
	var eased := ease_in_out_cubic(morph)
	var base_color := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.0, 0.9, 1.12)
	var hot_color := form_color()
	for index in range(specks.size()):
		var speck := specks[index]
		var local_ease := ease_in_out_cubic(clampf((eased - speck.delay * 0.22) / 0.78, 0.0, 1.0))
		var position := particle_position(speck, local_ease, center, scale, elapsed)
		var depth := lerpf(speck.from_target.z, speck.to_target.z, local_ease)
		var pulse := energy_pulse(index)
		var alpha := clampf((0.3 + speck.depth * 0.35 + depth * 0.12) * speck.weight + pulse * 0.28, 0.08, 1.0)
		var radius := clampf(0.65 + speck.depth * 0.65 + pulse * 0.9 + depth * 0.18, 0.55, 2.45)
		var color := hot_color if pulse > 0.28 or speck.weight > 1.25 else base_color
		if index % TRAIL_STRIDE == 0 and morph < 0.96:
			var previous_ease := maxf(0.0, local_ease - 0.035 - activity * 0.025)
			var previous := particle_position(speck, previous_ease, center, scale, elapsed - 0.025)
			draw_line(previous, position, VisualColor.stroke(color, alpha * 0.26), maxf(0.55, radius * 0.46), true)
		# Starfall's original canvas uses square specks. Rects also batch far more cheaply
		# than thousands of tessellated circles while the transcript is repainting.
		var speck_size := radius * 1.42
		draw_rect(Rect2(position - Vector2.ONE * speck_size * 0.5, Vector2.ONE * speck_size), VisualColor.stroke(color, alpha))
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
		var target_data: Dictionary = targets[index % targets.size()]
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
		var from_data: Dictionary = from_targets[index % from_targets.size()]
		var to_data: Dictionary = to_targets[index % to_targets.size()]
		specks[index].from_target = from_data["point"]
		specks[index].to_target = to_data["point"]
		specks[index].weight = to_data["weight"]
	pass


func form_for_tool(tool_name: String) -> Form:
	var normalized := tool_name.to_lower()
	if "search" in normalized or "web" in normalized or "browser" in normalized:
		return Form.SEARCH
	if "read" in normalized or "file" in normalized or "list" in normalized:
		return Form.DOCUMENT
	if "git" in normalized or "branch" in normalized or "commit" in normalized:
		return Form.BRANCH
	if "shell" in normalized or "exec" in normalized or "command" in normalized or "terminal" in normalized:
		return Form.TERMINAL
	if "write" in normalized or "patch" in normalized or "edit" in normalized:
		return Form.DOCUMENT
	return Form.CORE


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


func append_line(points: Array, from: Vector3, to: Vector3, count: int, weight: float) -> void:
	for index in range(count):
		points.append(point(from.lerp(to, float(index) / maxf(1.0, float(count - 1))), weight))
	pass


func point(position: Vector3, weight: float) -> Dictionary:
	return {"point": position, "weight": weight}


func particle_position(speck: Speck, amount: float, center: Vector2, scale: float, time: float) -> Vector2:
	var from_point := animate_point(speck.from_target, current_form, speck.phase, time)
	var to_point := animate_point(speck.to_target, target_form, speck.phase, time)
	var point_3d := from_point.lerp(to_point, amount)
	var swirl := sin(PI * amount) * (0.14 + activity * 0.08)
	var delta := Vector2(to_point.x - from_point.x, -(to_point.y - from_point.y))
	var projected := Vector2(point_3d.x, -point_3d.y)
	projected += Vector2(-delta.y, delta.x) * swirl
	return center + projected * scale * perspective(point_3d.z)


func animate_point(value: Vector3, form: Form, phase: float, time: float) -> Vector3:
	var point_value := value
	if form == Form.DUST:
		point_value += Vector3(sin(time * 0.32 + phase) * 0.035, cos(time * 0.27 + phase * 1.3) * 0.04, 0.0)
	elif form == Form.DNA:
		point_value = rotate_x_frame(point_value, frame_dna_cos, frame_dna_sin)
	elif form in [Form.CORE, Form.NEURAL]:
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
	if target_form in [Form.SEARCH, Form.TERMINAL]:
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


func draw_shockwaves(center: Vector2, scale: float) -> void:
	for wave: Dictionary in shockwaves:
		var progress := float(wave["age"]) / 1.45
		var strength := float(wave["strength"])
		var color := form_color()
		draw_arc(center, scale * (0.16 + progress * 1.5), 0.0, TAU, 128, VisualColor.stroke(color, (1.0 - progress) * 0.32 * strength), 1.2, true)
	pass


func draw_ambient_dust(center: Vector2, scale: float) -> void:
	var color := VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.03)
	for index in range(AMBIENT_DUST_COUNT):
		var phase := float(index) * 2.399963
		var orbit := 1.25 + fmod(float(index) * 0.173, 0.95)
		var angle := phase + elapsed * (0.018 + float(index % 7) * 0.004)
		var position := center + Vector2(cos(angle) * orbit, sin(angle) * orbit * 0.62) * scale
		position += Vector2(sin(elapsed * 0.3 + phase), cos(elapsed * 0.26 + phase)) * 8.0
		var twinkle := 0.5 + sin(elapsed * 1.3 + phase) * 0.5
		draw_circle(position, 0.45 + twinkle * 0.55, VisualColor.stroke(color, 0.08 + twinkle * 0.16))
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
