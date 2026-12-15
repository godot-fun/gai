class_name GeometricGenesis
extends VisualEffect

## The live construction fills the compass. Each finished turn leaves a smaller
## impression at a fixed location on one of the two wings.
const Drawing := preload("GenesisDrawing.gd")
const MAX_SEALS := 64
const MAX_MOTIFS := 12
const GOLDEN_ANGLE := 2.399963229728653
const COMPLETION_SECONDS := 1.65
const DRAW_RATE := 0.735
const LANDING := 0.85
const COORDINATE_REVEAL_SECONDS := 1.0
const SIDE_SEQUENCE: Array[int] = [3, 4, 5, 4, 5, 6, 5, 6, 7, 6, 7, 8, 7, 8, 9, 8]
# Coprime wheel speeds, indexed by side count. Their difference is the rotational order.
const WINDINGS: Array[int] = [2, 3, 3, 5, 4, 5, 5]
const ALTERNATE_WINDINGS: Array[int] = [2, 3, 4, 5, 5, 3, 7]
const WEAVES: Array[int] = [1, 0, 4, 2, 3, 5, 2, 4, 0, 3, 2, 1, 4, 0, 5, 2]

enum SealState { CONSTRUCTING, COMPLETE }
enum ToolState { RUNNING, SUCCESS, FAILED, STOPPED }
enum GeometryKind { STAR, ROSETTE, RADIAL, NESTED, WEAVE, ELLIPSE, PARABOLA, ROSE, LISSAJOUS, SPIRAL }


class ToolMotif:
	var key: String
	var session: int
	var slot: int
	var bearing: float
	var state := ToolState.RUNNING
	var age := 0.0
	var pulse := 0.0

	func extension(growth: float) -> float:
		return smoothstep(0.0, 0.42, age) * smoothstep(0.0, 0.54, growth)

	func angle_at(progress: float) -> float:
		return bearing - (1.0 - progress) * 1.35

	func intensity() -> float:
		return 0.68 + 0.24*sin(age*6.0) if state == ToolState.RUNNING else pulse


class GeometrySeal:
	var turn: int
	var index: int
	var session: int
	var sides: int
	var complexity: int
	var geometry_kind: GeometryKind
	var form: Vector4
	var entrance: Vector4
	var inverse_winding := 1
	var growth := 0.0
	var state := SealState.CONSTRUCTING
	var motifs: Array[ToolMotif] = []
	var tool_count := 0
	var paths: Array[PackedVector2Array] = []

	## Linger just long enough to read the construction. Vary the accent
	## with each turn, but keep the flight to the archive on a steady clock.
	func reveal() -> float:
		var beat := lerpf(0.279, 0.368, entrance.z)
		var weight := 0.70 if geometry_kind in [GeometryKind.NESTED, GeometryKind.STAR, GeometryKind.ELLIPSE] else 0.59
		var hold := 1.0 - smoothstep(0.0, 0.238, absf(growth - beat))
		return lerpf(growth, 0.314, hold * weight)

	func flight() -> float:
		return smoothstep(0.066, 0.725, growth)


var seals: Array[GeometrySeal] = []
var active_seal: GeometrySeal
var focus: GeometrySeal
var outgoing: GeometrySeal
var queued: GeometrySeal
var draw_rate := DRAW_RATE
var active_tools: Dictionary[String, ToolMotif] = {}
var turn_serial := 0
var elapsed := 0.0
var motion := 0.0
var coordinate_reveal := 0.0
var reasoning_energy := 0.0
var answer_energy := 0.0
var tool_energy := 0.0
var response := Vector3.ZERO
var completing := false
var completion := 0.0
var ended_with_error := false
var tilt := Vector2.ZERO
var inspected: GeometrySeal
var inspection := 0.0
var hover_time := 0.0

var board_size := Vector2.ZERO
var compass_radius := 0.0
var caption_area := Rect2()
var positions := PackedVector2Array()
var radii := PackedFloat32Array()
var formula_layout: Dictionary[int, Rect2] = {}
var drawing: Drawing


func _ready() -> void:
	super._ready()
	drawing = Drawing.new()
	drawing.setup(self)
	AgentEvents.events.theme_changed.connect(drawing.sync_palette)
	AgentEvents.events.theme_color_changed.connect(drawing.sync_palette)
	pass


func fade_in_seconds() -> float:
	return 0.25


func fade_out_seconds() -> float:
	return 0.52


## VisualControl keeps the last hidden effect until the next run. Release
## its full-size render targets when the fade actually finishes.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if drawing == null:
		return
	if should_show:
		if board_size != Vector2.ZERO and not drawing.sheet.visible:
			drawing.fit_board()
	elif animated:
		fade_tween.tween_callback(drawing.release_surfaces)
	else:
		drawing.release_surfaces()
	pass


func on_agent_start(_session_id: int) -> void:
	# VisualControl can reuse us while a previous finish is still fading.
	seals.clear()
	active_tools.clear()
	active_seal = null
	focus = null
	outgoing = null
	queued = null
	draw_rate = DRAW_RATE
	turn_serial = 0
	elapsed = 0.0
	motion = 0.0
	coordinate_reveal = 0.0
	reasoning_energy = 0.35
	answer_energy = 0.0
	tool_energy = 0.0
	response = Vector3(reasoning_energy, 0.0, 0.0)
	completing = false
	completion = 0.0
	ended_with_error = false
	tilt = Vector2.ZERO
	inspected = null
	inspection = 0.0
	hover_time = 0.0
	board_size = Vector2.ZERO
	formula_layout.clear()
	if drawing != null:
		drawing.reset()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	finish_active_seal()
	stop_tools()
	ended_with_error = StringUtils.is_not_blank(error_message)
	completing = true
	if is_inside_tree():
		await get_tree().create_timer(COMPLETION_SECONDS).timeout
	pass


func on_turn_start(session_id: int) -> void:
	finish_active_seal()
	var slot := turn_serial % MAX_SEALS
	turn_serial += 1
	active_seal = make_seal(turn_serial, slot)
	active_seal.session = session_id
	if slot == seals.size():
		seals.append(active_seal)
	else:
		if inspected == seals[slot]:
			inspected = null
			inspection = 0.0
		for motif in seals[slot].motifs:
			if active_tools.get(motif.key) == motif:
				active_tools.erase(motif.key)
		seals[slot] = active_seal
	reasoning_energy = 1.0
	# A burst may finish several turns before a single flight has landed.
	# Events belong to the newest turn immediately. Only the presentation
	# waits, with one pending knot regardless of how many turns arrive.
	if focus == null or focus.growth >= LANDING or (focus.growth == 0.0 and outgoing == null):
		present(active_seal)
	else:
		queued = active_seal
	pass


func present(seal: GeometrySeal) -> void:
	outgoing = focus if focus != null and focus.growth > 0.0 else null
	focus = seal
	queued = null
	# Align the first lobe with the top pen. Latch the closest equivalent
	# angle so a spinning dial cannot switch sectors in mid-flight.
	var half_step := PI / seal.sides
	seal.entrance.w = wrapf(-PI * 0.5 - seal.form.w - motion * 0.092, -half_step, half_step)
	if drawing != null:
		drawing.change_form()
	pass


func on_turn_end(session_id: int) -> void:
	if active_seal != null and active_seal.session == session_id:
		finish_active_seal()
	pass


func finish_active_seal() -> void:
	if active_seal != null:
		active_seal.state = SealState.COMPLETE
		active_seal = null
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or completing:
		return
	if active_seal == null:
		on_turn_start(session_id)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_energy = minf(1.0, reasoning_energy + 0.14 + float(chunk.length()) / 180.0)
	else:
		answer_energy = minf(1.0, answer_energy + 0.24 + float(chunk.length()) / 160.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	answer_energy = 1.0
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var key := "%d/%s" % [session_id, tool_call_id]
	if completing or active_tools.has(key):
		return
	if active_seal == null:
		on_turn_start(session_id)
	var motif := ToolMotif.new()
	motif.session = session_id
	motif.slot = active_seal.index
	motif.key = key
	var motifs := active_seal.motifs
	if motifs.size() == MAX_MOTIFS:
		var oldest: ToolMotif = motifs.pop_front()
		if active_tools.get(oldest.key) == oldest:
			active_tools.erase(oldest.key)
	var angle := active_seal.form.w + float(tool_name.hash() % 24) * 0.043
	motif.bearing = fposmod(angle + float(active_seal.tool_count) * GOLDEN_ANGLE, TAU)
	active_seal.tool_count += 1
	motifs.append(motif)
	active_tools[key] = motif
	tool_energy = 1.0
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var key := "%d/%s" % [session_id, tool_call_id]
	if not active_tools.has(key):
		return
	var motif := active_tools[key]
	motif.state = ToolState.FAILED if result.is_error else ToolState.SUCCESS
	motif.pulse = 1.0
	active_tools.erase(key)
	tool_energy = 1.0
	if drawing != null and in_history(seals[motif.slot]):
		drawing.archive.invalidate(motif.slot)
		drawing.archive.refresh()
	pass


func on_session_detached(session_id: int) -> void:
	on_turn_end(session_id)
	stop_tools(session_id)
	pass


func stop_tools(session_id: int = -1) -> void:
	var changed := false
	for motif: ToolMotif in active_tools.values():
		if session_id == -1 or motif.session == session_id:
			motif.pulse = motif.intensity()
			motif.state = ToolState.STOPPED
			active_tools.erase(motif.key)
			if drawing != null and in_history(seals[motif.slot]):
				drawing.archive.invalidate(motif.slot)
				changed = true
	if changed:
		drawing.archive.refresh()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	var previous := coordinate_reveal
	var reveal_seconds := COORDINATE_REVEAL_SECONDS * (0.42 if completing else 1.0)
	coordinate_reveal = minf(1.0, coordinate_reveal + delta / reveal_seconds)
	reasoning_energy = move_toward(reasoning_energy, 0.0, delta * 0.73)
	answer_energy = move_toward(answer_energy, 0.0, delta * 0.85)
	tool_energy = move_toward(tool_energy, 0.0, delta * 1.55)
	# Message chunks arrive in bursts. Ease the actual deformation and tempo
	# so that a single token cannot displace the surface between frames.
	var impulse := Vector3(reasoning_energy, answer_energy, tool_energy)
	response = response.lerp(impulse, 1.0 - exp(-delta * 8.5))
	motion += delta * (0.77 + response.dot(Vector3(0.64, 0.34, 0.22)))
	if completing:
		completion = minf(1.0, completion + delta / COMPLETION_SECONDS)
	if focus != null:
		var draw_time := maxf(0.0, delta - maxf(0.0, 0.48 - previous) * reveal_seconds)
		advance_construction(draw_time)
		for motif in focus.motifs:
			motif.age += delta
			if motif.state == ToolState.RUNNING:
				motif.bearing = fposmod(motif.bearing + delta * 0.92, TAU)
			else:
				var decay := 2.8 if motif.state == ToolState.STOPPED else 1.25
				motif.pulse = move_toward(motif.pulse, 0.0, decay * delta)
		if outgoing != null and focus.growth >= LANDING:
			outgoing = null
			if drawing != null:
				drawing.archive.queue_redraw()
	if drawing == null:
		return
	if board_size == Vector2.ZERO:
		if minf(size.x, size.y) < 160.0:
			return
		prepare_formula_layout(size * 0.5)
		drawing.fit_board()
	var pointer := get_local_mouse_position()
	var cursor := (pointer - board_size * 0.5) / compass_radius
	var target := cursor.limit_length(1.0) * (1.0 - smoothstep(0.95, 1.6, cursor.length()))
	tilt = tilt.lerp(target, 1.0 - exp(-delta * 4.6))
	update_inspection(pointer, delta)
	drawing.advance()
	pass


## Keep the flight continuous across frame boundaries. Later turns in a
## burst are stamped together, without replaying a backlog of animations.
func advance_construction(delta: float) -> void:
	var target := 2.18 if queued != null else DRAW_RATE
	draw_rate = move_toward(draw_rate, target, 5.2 * delta)
	if completing:
		draw_rate = 2.65 if queued != null else 1.9
	var travel := delta * draw_rate
	if queued != null and focus.growth + travel >= LANDING:
		travel -= LANDING - focus.growth
		focus.growth = LANDING
		present(queued)
	focus.growth = minf(1.0, focus.growth + travel)
	pass


func in_history(seal: GeometrySeal) -> bool:
	return focus != null and seal.turn < focus.turn


static func make_seal(turn: int, index: int) -> GeometrySeal:
	var seal := GeometrySeal.new()
	seal.turn = turn
	seal.index = index
	var ordinal := turn - 1
	var cycle := ordinal / SIDE_SEQUENCE.size()
	var phase := (ordinal + 5 * cycle) % SIDE_SEQUENCE.size()
	seal.sides = SIDE_SEQUENCE[phase]
	seal.complexity = complexity_for_index(ordinal)
	seal.geometry_kind = geometry_kind_for(ordinal)
	if seal.geometry_kind == GeometryKind.STAR and seal.sides < 5:
		seal.geometry_kind = GeometryKind.RADIAL
	var windings := ALTERNATE_WINDINGS if cycle % 2 == 1 else WINDINGS
	var p := windings[seal.sides - 3]
	var weave := (WEAVES[phase] + cycle) % 6
	if weave in [2, 3] and p > 2:
		p = seal.sides - p
	# Coprime wheels visit each vertex once. Find the step which takes a
	# drawing nib to the neighbouring lobe of the three-dimensional knot.
	for step in range(1, seal.sides):
		if step * p % seal.sides == 1:
			seal.inverse_winding = step
			break
	var rotation := -PI * 0.5 + fmod(float(ordinal) * GOLDEN_ANGLE, TAU)
	seal.form = Vector4(p, p - seal.sides, weave, rotation)
	# Keep the entrance independent of frame time and of the recycled archive slot.
	# The family chooses the construction, the other components control handedness,
	# depth and the direction from which its first light approaches.
	var spin := 1.0 if ordinal % 2 == 0 else -1.0
	var depth := fposmod(0.236 + float(ordinal) * (sqrt(2.0) - 1.0), 1.0)
	seal.entrance = Vector4(seal.geometry_kind, spin, depth, 0.0)
	seal.paths = Drawing.Curves.construction_paths(seal.geometry_kind, seal.sides)
	return seal


static func complexity_for_index(index: int) -> int:
	if index < 3:
		return 0
	if index < 8:
		return 1
	if index < 16:
		return 2
	return 3 if index < 32 else 4


static func geometry_kind_for(index: int) -> GeometryKind:
	const K := GeometryKind
	const SEQUENCE: Array[GeometryKind] = [
		K.RADIAL, K.NESTED, K.STAR, K.ROSETTE, K.WEAVE, K.NESTED, K.ROSE, K.LISSAJOUS,
		K.ELLIPSE, K.STAR, K.PARABOLA, K.SPIRAL, K.RADIAL, K.WEAVE, K.ROSETTE, K.ROSE,
	]
	var cycle := index / SEQUENCE.size()
	return SEQUENCE[(index + 3 * cycle) % SEQUENCE.size()]


static func geometry_formula(kind: int, sides: int) -> String:
	match kind:
		GeometryKind.STAR:
			return "{%d / 2}" % sides
		GeometryKind.ROSETTE:
			return "ρ = r/2"
		GeometryKind.RADIAL:
			return "Δθ = 2π/%d" % sides
		GeometryKind.NESTED:
			return "rₖ = r · qᵏ"
		GeometryKind.WEAVE:
			return "θ = −%dφ" % (sides - 1)
		GeometryKind.ELLIPSE:
			return "x²/a² + y²/b² = 1"
		GeometryKind.PARABOLA:
			return "y = ax² + c"
		GeometryKind.ROSE:
			return "r = cos(%dθ)" % sides
		GeometryKind.LISSAJOUS:
			return "a : b = %d : %d" % [sides - 1, sides]
		GeometryKind.SPIRAL:
			return "r = bθ"
	return ""


## Reserve each impression and caption on the first frame. The two wings
## run vertically in a portrait window. New turns never move an older proof.
func prepare_formula_layout(origin: Vector2) -> void:
	if board_size != Vector2.ZERO:
		return
	board_size = size
	var portrait := size.y > size.x
	var span := minf(size.x, size.y)
	var length := maxf(size.x, size.y)
	var arrow_margin := clampf(length * 0.035, 20.0, 76.0)
	var extent := minf(maxf(length * 0.46, length * 0.5 - arrow_margin), span * 1.06)
	compass_radius = minf(0.368 * span, extent * 0.59)
	var caption_size := Vector2(2.05 * compass_radius, 1.6 * Typography.title_small)
	caption_area = Rect2(origin + Vector2.DOWN * compass_radius * 1.19 - caption_size * 0.5, caption_size)
	var inside := compass_radius * (1.30 if portrait else 1.12)
	var space := extent - inside
	positions.resize(MAX_SEALS)
	radii.resize(MAX_SEALS)
	var widths: Array[float] = [0.34, 0.28, 0.22, 0.16]
	var rows: Array[int] = [3, 5, 9, 15]
	var index := 0
	var label_widths := PackedFloat32Array()
	for tier in rows.size():
		var width := space * widths[tier]
		var stride := span * 0.89 / float(rows[tier])
		var radius := minf(width * 0.344, stride * 0.299)
		for row in rows[tier]:
			var offset := float((row + 1) / 2) * stride * (-1.0 if row % 2 == 0 else 1.0)
			var bow := space * (0.26 - 0.048 * tier) * pow(offset / (span * 0.45), 2)
			for direction: float in [-1.0, 1.0]:
				var along := (inside + width * 0.5 - bow) * direction
				var across := offset * direction
				var pos := origin + (Vector2(across, along) if portrait else Vector2(along, across))
				positions[index] = pos
				radii[index] = radius
				label_widths.append((stride if portrait else width) * 0.94)
				index += 1
		inside += width
	var occupied: Array[Rect2] = []
	for slot in MAX_SEALS:
		var label := find_formula_rect(positions[slot], radii[slot], occupied, label_widths[slot])
		formula_layout[slot] = label
		if label.has_area():
			occupied.append(label)
	pass


func find_formula_rect(center: Vector2, radius: float, occupied: Array[Rect2], width: float = 140.0) -> Rect2:
	var height := float(Typography.label_small) * 1.55
	var extent := Vector2(minf(width, size.x), minf(height, size.y))
	var distance := radius * 1.23 + height * 0.70
	var offset := Vector2(0.0, distance)
	for anchor: Vector2 in [center + offset, center - offset]:
		var pos := (anchor - extent * 0.5).clamp(Vector2.ZERO, size - extent)
		var candidate := Rect2(pos, extent)
		var clear := not overlaps_construction(candidate)
		for other in occupied:
			if candidate.intersects(other):
				clear = false
				break
		if clear:
			return candidate
	return Rect2(center, Vector2.ZERO)


func overlaps_construction(rect: Rect2) -> bool:
	var origin := board_size * 0.5
	if caption_area.intersects(rect) or origin.clamp(rect.position, rect.end).distance_to(origin) < compass_radius * 1.08:
		return true
	for i in positions.size():
		var nearest := positions[i].clamp(rect.position, rect.end)
		if nearest.distance_to(positions[i]) < radii[i] * 1.17 + 2.0:
			return true
	return false


## Inspect a small proof without taking mouse events away from the chat.
func update_inspection(pointer: Vector2, delta: float) -> void:
	var candidate: GeometrySeal
	if not completing and pointer.distance_to(board_size * 0.5) > compass_radius:
		for seal in seals:
			if in_history(seal) and seal != outgoing and pointer.distance_to(positions[seal.index]) < radii[seal.index] * 1.18:
				candidate = seal
				break
	if candidate == null or candidate != inspected:
		hover_time = 0.0
		inspection = move_toward(inspection, 0.0, delta * 6.0)
		if inspection == 0.0:
			inspected = candidate
	else:
		hover_time += delta
		if hover_time > 0.22:
			inspection = move_toward(inspection, 1.0, delta * 4.0)
	pass
