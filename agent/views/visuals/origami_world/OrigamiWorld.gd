class_name OrigamiWorld
extends VisualEffect

## One continuous sheet of live pixels, including the toolbar, composer and sidebar.
enum Pattern { MAP, CROSS, DIAGONAL, PLANE, CRANE }

const FOLD_SHADER: Shader = preload("res://agent/views/visuals/origami_world/OrigamiWorld.gdshader")
const FoldStack := preload("res://agent/views/visuals/origami_world/FoldStack.gd")
const STACK_SHADER: Shader = preload("res://agent/views/visuals/origami_world/FoldStack.gdshader")
const PaperPlane := preload("res://agent/views/visuals/origami_world/PaperPlane.gd")
const PLANE_SHADER: Shader = preload("res://agent/views/visuals/origami_world/PaperPlane.gdshader")
const PaperCrane := preload("res://agent/views/visuals/origami_world/PaperCrane.gd")
const CRANE_SHADER: Shader = preload("res://agent/views/visuals/origami_world/PaperCrane.gdshader")
const OPENINGS: Array[Pattern] = [Pattern.CRANE, Pattern.PLANE, Pattern.MAP, Pattern.CROSS, Pattern.DIAGONAL]
const FLIGHT_REST := 0.75
const MAP_FOLD_END := 0.44
const MAP_OPEN_START := 1.3
const MAP_SECONDS := 2.1
const TURN_SECONDS := 1.0
const DIAGONAL_SECONDS := 1.25
const ENERGY_DECAY_PER_SECOND := 0.44
const IDLE_EPSILON := 0.001

## Rigid map fold, in paper coordinates. u runs along a zigzag, v along
## a pleat. The two edge directions keep their original lengths and dot
## product for any angle, so the print bends without stretching.
class PaperPose:
	const STRIDE := 0.352
	var aspect := 1.0
	var pitch := 0.3
	var skew := 0.36
	var profile := Vector4(1.0, 0.36, 1.0, 0.0)
	var view := Basis.IDENTITY
	var focal := 1.0
	var offset := Vector2.ZERO
	var scale := 1.0
	var perimeter := PackedVector2Array()

	func _init() -> void:
		perimeter.resize(16)
		pass

	func configure(ratio: float, amount: float, facets: float, phase: float) -> void:
		aspect = ratio
		pitch = 0.295 * aspect
		skew = 0.362 * minf(1.0, 1.82 / aspect)
		var angle := amount * (0.90 + 0.245 * smoothstep(0.0, 1.0, facets))
		# For the two axes (a, ±b, 0), (0, c, ±d), preserve b*c = skew,
		# a² + b² = 1 + skew² and c² + d² = 1.
		var c := cos(angle)
		var b := skew / c
		profile = Vector4(sqrt(1.0 + skew * skew - b * b), b, c, sin(angle))
		view = Basis(Vector3.BACK, -0.15 * cos(phase * 0.5) * amount)
		view *= Basis(Vector3.UP, 0.43 * cos(phase) * amount)
		view *= Basis(Vector3.RIGHT, (-0.19 + 0.32 * sin(phase)) * amount)
		focal = maxf(1.2, 0.715 * aspect)
		frame_paper(amount)
		pass

	func zigzag(u: float) -> float:
		return pitch * 0.5 - absf(absf(u) - pitch)

	func fold(point: Vector2) -> Vector3:
		var h := zigzag(point.x)
		var v := point.y - skew * h
		var z := STRIDE * 0.5 - absf(absf(v) - STRIDE)
		return Vector3(profile.x * point.x, profile.y * h + profile.z * v, profile.w * z)

	func project(point: Vector2) -> Vector2:
		var world := view * fold(point)
		return Vector2(world.x, world.y) * (scale * focal / (focal - world.z)) + offset

	## A projected facet is a convex polygon. Its extrema are always at
	## the crease intersections or the cut edges, including the four tips.
	func frame_paper(amount: float) -> void:
		scale = 1.0
		offset = Vector2.ZERO
		var bounds := Rect2(project(Vector2.ZERO), Vector2.ZERO)
		for column in range(-2, 3):
			var u := clampf(column * pitch, -0.5 * aspect, 0.5 * aspect)
			for row in range(-2, 3):
				var y := clampf(row * STRIDE + skew * zigzag(u), -0.5, 0.5)
				var screen := project(Vector2(u, y))
				bounds = bounds.expand(screen)
				# Clockwise, starting at the top left. Keep each shared corner once.
				if row == -2:
					perimeter[column + 2] = screen
				elif column == 2:
					perimeter[row + 6] = screen
				elif row == 2:
					perimeter[10 - column] = screen
				elif column == -2:
					perimeter[14 - row] = screen
		var extent := maxf(bounds.size.x / aspect, bounds.size.y)
		scale = minf(1.0 - amount * 0.10, (1.0 - amount * 0.135) / extent)
		offset = -bounds.get_center() * scale
		pass


## Vary the pattern and the starting edge across new runs in the same chat.
static var next_opening := 0

var pose := PaperPose.new()
var stack := FoldStack.new()
var plane := PaperPlane.new()
var crane := PaperCrane.new()
var crane_material: ShaderMaterial
var plane_material: ShaderMaterial
var fold_material: ShaderMaterial
var stack_material: ShaderMaterial
var sheet: ColorRect
var pattern := Pattern.MAP
var variation := -1
var reverse_first := false
var elapsed := 0.0
var deepest := 0.0
var exit_rate := 1.0
var fold_energy := 0.0
var fold_amount := 0.0
var fold_velocity := 0.0
var fold_phase := 0.0
var facet_hold := 0.0
var facet_mix := 0.0
var running := false


func _ready() -> void:
	super._ready()
	fold_material = ShaderMaterial.new()
	fold_material.shader = FOLD_SHADER
	stack_material = ShaderMaterial.new()
	stack_material.shader = STACK_SHADER
	plane_material = ShaderMaterial.new()
	plane_material.shader = PLANE_SHADER
	crane_material = ShaderMaterial.new()
	crane_material.shader = CRANE_SHADER
	crane.bind_sheet(crane_material)
	on_theme_changed()
	sheet = ColorRect.new()
	sheet.name = "Screen"
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.material = fold_material
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	apply_shader_state()
	pass


func on_theme_changed() -> void:
	for material: ShaderMaterial in [fold_material, stack_material, plane_material, crane_material]:
		material.set_shader_parameter("paper", Colors.app_background)
		material.set_shader_parameter("day", ThemeColor.is_light_theme())
	on_theme_color_changed()
	pass


func on_theme_color_changed() -> void:
	var accent := ThemeColor.accent_theme_color()
	for material: ShaderMaterial in [fold_material, stack_material, plane_material, crane_material]:
		material.set_shader_parameter("accent", VisualColor.appearance_color(accent, 0.0, 0.74))
		material.set_shader_parameter("bounce", VisualColor.appearance_color(accent, 0.115, 0.65))
	pass


func fade_in_seconds() -> float:
	return 0.18


func fade_out_seconds() -> float:
	return 0.28


func on_agent_start(_session_id: int) -> void:
	if variation < 0:
		pattern = OPENINGS[next_opening % OPENINGS.size()]
		variation = next_opening % FoldStack.DIRECTION_COUNT
		next_opening += 1
	running = true
	exit_rate = 1.0
	facet_hold = 0.0
	fold_energy = 0.0
	pulse(0.96)
	pass


## Ending a reply only disables the next cycle. Wait for this sheet to
## lie flat before VisualLayer fades the effect, even for a short reply.
func on_agent_end(_session_id: int, error_message: String) -> void:
	running = false
	if is_user_stop(error_message):
		unfold_after_stop()
	if not is_inside_tree() or variation < 0:
		return
	while not running and is_visible_in_tree() and elapsed < duration():
		await get_tree().process_frame
	pass


## Only a deliberate stop can reverse a turn. Pick the same pose on the
## opening half of the timeline. Both flights still land first.
func unfold_after_stop() -> void:
	fold_energy = 0.0
	facet_hold = 0.0
	match pattern:
		Pattern.CRANE:
			if PaperCrane.flight_time(elapsed) == 0.0:
				elapsed = PaperCrane.DURATION - turn_depth() * PaperCrane.OPEN_RATE
			exit_rate = 5.4
		Pattern.PLANE:
			if PaperPlane.flight_time(elapsed) == 0.0:
				elapsed = PaperPlane.DURATION - turn_depth() * PaperPlane.OPEN_RATE
			exit_rate = 5.4
		Pattern.MAP:
			var progress := minf(1.0, elapsed / MAP_FOLD_END)
			elapsed = maxf(elapsed, lerpf(MAP_SECONDS, MAP_OPEN_START, progress))
			exit_rate = 2.0
		_:
			elapsed = duration() - turn_depth() * open_seconds()
			exit_rate = 5.8
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if chunk.is_empty():
		return
	fold_energy = combine_energy(fold_energy, stream_energy_for_length(chunk.length(), 0.0015, 0.003, 0.036))
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	pulse(0.68)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	facet_hold = 1.2
	pulse(0.96)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	pulse(1.0 if result.is_error else 0.82)
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	step_fold(delta)
	apply_shader_state()
	pass


func pulse(strength: float) -> void:
	fold_energy = combine_energy(fold_energy, strength)
	pass


func open_seconds() -> float:
	return 1.22 if pattern == Pattern.DIAGONAL else 0.89


func duration() -> float:
	match pattern:
		Pattern.CRANE:
			return PaperCrane.DURATION
		Pattern.PLANE:
			return PaperPlane.DURATION
		Pattern.MAP:
			return MAP_SECONDS
		Pattern.CROSS:
			return FoldStack.TURNS * (TURN_SECONDS + open_seconds()) + 0.48
		_:
			return DIAGONAL_SECONDS + 0.23 + open_seconds()


## Read the same folding sequence backwards to reopen the outermost layer
## first. The flights use seconds, the stack uses completed half turns.
func turn_depth() -> float:
	if pattern == Pattern.CRANE:
		return PaperCrane.folding_time(elapsed)
	if pattern == Pattern.PLANE:
		return PaperPlane.folding_time(elapsed)
	if pattern == Pattern.MAP:
		return 0.0
	var limit := 1.0 if pattern == Pattern.DIAGONAL else float(FoldStack.TURNS)
	var closing := elapsed / (DIAGONAL_SECONDS if pattern == Pattern.DIAGONAL else TURN_SECONDS)
	var opening := maxf(0.0, duration() - elapsed) / open_seconds()
	return minf(limit, minf(closing, opening))


func advance_pattern(dt: float) -> void:
	if variation < 0:
		return
	var end := duration()
	if running and (pattern == Pattern.PLANE or pattern == Pattern.CRANE):
		end += FLIGHT_REST
	elapsed += dt * exit_rate
	deepest = maxf(deepest, turn_depth())
	if elapsed < end:
		return
	if not running:
		elapsed = end
		return
	elapsed -= end
	deepest = 0.0
	match pattern:
		Pattern.MAP:
			pattern = Pattern.CRANE
		Pattern.CRANE:
			pattern = Pattern.CROSS
		Pattern.CROSS:
			reverse_first = not reverse_first
			pattern = Pattern.DIAGONAL
		Pattern.DIAGONAL:
			variation = (variation + 1) % FoldStack.DIRECTION_COUNT
			pattern = Pattern.PLANE
		Pattern.PLANE:
			pattern = Pattern.MAP
			pulse(0.96)
	pass


## Keep the sheet in motion while the last pattern finishes after a reply.
func step_fold(delta: float) -> void:
	var dt := minf(delta, 0.1)
	advance_pattern(dt)
	# Extend the hold across bursts instead of restarting the sweep.
	var forming := minf(dt, facet_hold)
	facet_hold -= forming
	facet_mix = minf(1.0, facet_mix + forming * 1.75)
	facet_mix = maxf(0.0, facet_mix - (dt - forming) * 1.1)
	var activity := smoothstep(0.0, 0.88, fold_energy)
	var playing := running or (variation >= 0 and elapsed < duration())
	var target := lerpf(0.34 if playing else 0.0, 1.0, activity)
	var rate := 7.5 if target > fold_amount else 5.5
	var offset := fold_amount - target
	var impulse := fold_velocity + rate * offset
	var attenuation := exp(-rate * dt)
	fold_amount = clampf(target + (offset + impulse * dt) * attenuation, 0.0, 1.0)
	fold_velocity = (fold_velocity - rate * impulse * dt) * attenuation
	fold_phase = fmod(fold_phase + dt * (0.64 + 0.8 * fold_amount), TAU * 4.0)
	fold_energy = move_toward(fold_energy, 0.0, ENERGY_DECAY_PER_SECOND * dt)
	if target == 0.0 and fold_amount < IDLE_EPSILON and absf(fold_velocity) < IDLE_EPSILON:
		fold_amount = 0.0
		fold_velocity = 0.0
	pass


## Show only creases that were actually pressed, as each layer opens.
func crease_memory(depth: float) -> Vector2:
	var second := smoothstep(1.65, 1.95, deepest) * (1.0 - smoothstep(1.05, 1.35, depth))
	var third := smoothstep(2.65, 2.95, deepest) * (1.0 - smoothstep(2.05, 2.35, depth))
	return Vector2(second, third)


func apply_shader_state() -> void:
	if fold_material == null:
		return
	var depth := turn_depth() * modulate.a
	var amount := smoothstep(0.0, 0.70, depth)
	if pattern == Pattern.MAP:
		var envelope := smoothstep(0.0, MAP_FOLD_END, elapsed) * (1.0 - smoothstep(MAP_OPEN_START, MAP_SECONDS, elapsed))
		amount = smoothstep(0.0, 0.96, fold_amount * modulate.a * envelope)
	sheet.visible = amount > 0.00001 and size.x > 0.0 and size.y > 0.0
	if not sheet.visible:
		return
	var ratio := maxf(size.x, size.y) / minf(size.x, size.y)
	var active := fold_material if pattern == Pattern.MAP else stack_material
	if pattern == Pattern.CRANE:
		active = crane_material
	elif pattern == Pattern.PLANE:
		active = plane_material
	if sheet.material != active:
		sheet.material = active
	active.set_shader_parameter("fold_amount", amount)
	active.set_shader_parameter("fold_phase", fold_phase)
	active.set_shader_parameter("charge", fold_energy)
	if pattern == Pattern.CRANE:
		crane.configure(size.x / size.y, depth, PaperCrane.flight_time(elapsed))
		crane.apply(active)
		return
	if pattern == Pattern.PLANE:
		plane.configure(ratio, depth, PaperPlane.flight_time(elapsed))
		plane.apply(active)
		return
	if pattern != Pattern.MAP:
		stack.configure(ratio, depth, pattern == Pattern.DIAGONAL, variation, fold_phase, reverse_first)
		active.set_shader_parameter("crease_memory", crease_memory(depth))
		stack.apply(active)
		return
	pose.configure(ratio, amount, facet_mix, fold_phase)
	fold_material.set_shader_parameter("layout_data", Vector4(pose.aspect, pose.pitch, pose.skew, PaperPose.STRIDE))
	fold_material.set_shader_parameter("profile", pose.profile)
	fold_material.set_shader_parameter("orientation", pose.view)
	fold_material.set_shader_parameter("perimeter", pose.perimeter)
	fold_material.set_shader_parameter("camera", Vector4(pose.offset.x, pose.offset.y, pose.scale, pose.focal))
	pass
