extends RefCounted

## One clock for the entire exposure. The opening has a fixed budget, regardless
## of prompt length. After that, each return trip is driven by a public delta.
const Sequence := preload("TransformerSequence.gd")
const TOKEN_END := 1.65
const VECTOR_END := 3.65
const ATTENTION_END := 6.05
const SCORE_START := 7.85
const LAYER_END := 8.35
const TOOL_SITES := [Vector2(1400, 378), Vector2(200, 378), Vector2(1400, 595), Vector2(200, 595)]
const TOOL_SLOTS := 4
const TAIL_LIMIT := 120
const FLIGHT_TIME := 1.34
const EXIT := Vector2(800, 406)
const BEND := Vector2(745, 570)
const SWEEP := Vector2(1060, 680)
const CAMERA_CYCLE := 20.0
const TOOL_HOLD := 1.15
const STEPS := ["split", "embed", "attend", "transform", "score", "feedback"]


class Tool:
	var session: int
	var id: String
	var label: String
	var age := 0.0
	var resolved := -1.0
	var failed := false


var sequence := Sequence.new()
var session := 0
var clock := 0.0
var opening := 0.0
var decoding := 0.0
var returned := false
var aperture := 0.0
var drift := 0.0
var quiet := 0.0
var revisit := 0.0
var current := 0.0
var turn := 0
var turn_wave := 0.0
var reasoning := 0.0
var content := 0.0
var finished := 0.0
var answer := ""
var pending := ""
var selected := ""
var incoming := PackedStringArray()
var continuation := false
var word_end := ""
var arrived := 0
var flight := 0.0
var landing := 0.0
var tools: Array[Tool] = []
var closing := -1.0
var close_time := 0.0
var quick_finish := false
var dirty := true
var pointer := Vector2.ZERO
var hover := -1
var tool_motion := PackedVector4Array()


func _init() -> void:
	tools.resize(TOOL_SLOTS)
	tool_motion.resize(TOOL_SLOTS)
	pass


func start(id: int, prompt: String) -> void:
	session = id
	sequence.reset(prompt)
	answer = ""
	pending = ""
	selected = ""
	word_end = ""
	incoming.clear()
	continuation = false
	arrived = 0
	hover = -1
	turn = 0
	content = 0.0
	reasoning = 0.0
	flight = 0.0
	landing = 0.0
	quiet = 0.0
	revisit = 0.0
	dirty = true
	pass


## The passenger has already been written into chat. Commit the bounded
## batch received during the journey once. Do not project the passenger a
## second time or repeat the prefill when the conversation comes back.
func return_to_chat(delivered: bool = true) -> void:
	if returned:
		return
	returned = true
	decoding = 0.0
	opening = LAYER_END + 1.0
	aperture = 1.0
	turn_wave = 1.0
	if delivered and not pending.is_empty():
		launch()
		if not selected.is_empty():
			commit()
	inspect(-1)
	pass


func next_turn(id: int) -> void:
	turn_wave = 1.0
	if id == session:
		turn += 1
		answer = ""
		pending = ""
		word_end = ""
	pass


## Timing from every live run can energise the shared light. Never concatenate
## transcripts from different sessions, or put reasoning text on the canvas.
func receive(id: int, chunk: String, kind: String) -> void:
	if chunk.is_empty() or closing >= 0.0:
		return
	if kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning = minf(1.0, reasoning + 0.45 + minf(0.4, chunk.length() * 0.02))
	elif kind == OpenAiClient.STREAM_KIND_CONTENT:
		content = 1.0
		if id == session:
			var text := chunk.right(TAIL_LIMIT).replace("\n", " ").replace("\t", " ").replace("\r", " ")
			if chunk.length() + pending.length() > TAIL_LIMIT:
				word_end = ""
			answer = (answer + text).right(TAIL_LIMIT)
			pending = (pending + text).right(TAIL_LIMIT)
	pass


func tool_slot(id: int, call_id: String) -> int:
	var slot := 0
	for i in TOOL_SLOTS:
		var existing := tools[i]
		if existing != null and existing.session == id and existing.id == call_id:
			return i
		var oldest := tools[slot]
		if oldest == null:
			continue
		if existing == null or existing.resolved > oldest.resolved \
				or (existing.resolved == oldest.resolved and existing.age > oldest.age):
			slot = i
	return slot


func begin_tool(id: int, call_id: String, label: String) -> void:
	var slot := tool_slot(id, call_id)
	var tool := Tool.new()
	tool.session = id
	tool.id = call_id
	tool.label = ToolVisualDisplay.title_name(label.left(48))
	tools[slot] = tool
	pass


func end_tool(id: int, call_id: String, failed: bool) -> void:
	for tool in tools:
		if tool != null and tool.session == id and tool.id == call_id:
			tool.resolved = 0.0
			tool.failed = failed
			return
	pass


func detach(id: int) -> void:
	for i in TOOL_SLOTS:
		if tools[i] != null and tools[i].session == id:
			tools[i] = null
	if session == id:
		start(0, "")
	pass


func close(seconds: float, quick: bool = false) -> void:
	close_time = maxf(seconds, 0.01)
	quick_finish = quick
	closing = 0.0
	pass


func feedback_position(target: Vector2) -> Vector2:
	return EXIT.bezier_interpolate(BEND, SWEEP, target, smoothstep(0.52, 1.0, flight))


func step() -> int:
	if opening < TOKEN_END:
		return 0
	if opening < VECTOR_END:
		return 1
	if opening < ATTENTION_END:
		return 2
	if opening < SCORE_START or (revisit > 0.48 and selected.is_empty()):
		return 3
	return 5 if not selected.is_empty() or landing > 0.06 else 4


func network() -> float:
	var lift := smoothstep(4.44, 5.86, opening) * (1.0 - smoothstep(5.91, 7.32, opening))
	return maxf(lift, revisit)


func depth() -> float:
	return 5.0 * lerpf(smoothstep(5.0, 7.46, opening), 0.5 + 0.5 * sin(current * 0.61), revisit)


## Give a new call several seconds in focus, even when it began in flight.
## A long-running tool keeps its connection while the layers reopen into
## the network. A real result draws the connections back into the center.
func evolve_aperture(delta: float) -> float:
	var phase := fmod(decoding, 19.2)
	var target := 1.0 - smoothstep(3.1, 6.3, phase) * (1.0 - smoothstep(12.4, 17.3, phase))
	var focus := 0.0
	for tool in tools:
		if tool == null:
			continue
		if tool.resolved >= 0.0:
			focus = 1.0
			continue
		var weight := 1.0 - smoothstep(5.2, 9.4, minf(decoding, tool.age))
		focus = maxf(focus, weight)
		target = maxf(target, weight)
	aperture = lerpf(aperture, target, 1.0 - exp(-delta * 2.4))
	return focus


## Both views share the event envelopes. The 3D camera stays with one
## piece and does not need to animate the overview's sliding text window.
func advance_signals(delta: float) -> void:
	clock += delta
	current += delta * (0.83 + reasoning * 0.58 + content * 0.8 + turn_wave * 0.45)
	reasoning *= exp(-delta * 1.9)
	content *= exp(-delta * 2.7)
	turn_wave *= exp(-delta * 1.4)
	landing *= exp(-delta * 3.7)
	finished *= exp(-delta * 2.6)
	advance_tools(delta)
	pass


func advance(delta: float, opening_rate: float = 1.0) -> void:
	advance_signals(delta)
	# Finish the last trip even when the server sent the entire answer in
	# one frame. There can only be a packet in flight and one pending batch.
	if closing >= 0.0 and (returned or (selected.is_empty() and pending.is_empty())):
		closing = minf(1.0, closing + delta / close_time)
		return

	if opening >= LAYER_END:
		decoding += delta
		var tool_focus := evolve_aperture(delta) if returned else 0.0
		var phase := fmod(decoding, CAMERA_CYCLE)
		drift = smoothstep(4.0, 9.0, phase) * (1.0 - smoothstep(12.0, 17.0, phase))
		# During a long silence the camera can follow the mixing again.
		# New content brings it back to the emerging word without a cut.
		if pending.is_empty() and selected.is_empty():
			quiet += delta * (0.93 + 0.26 * reasoning)
		else:
			quiet = 0.0
		var dwell := fmod(quiet, 16.8)
		var target := smoothstep(2.5, 5.2, dwell) * (1.0 - smoothstep(9.2, 12.64, dwell))
		target *= lerpf(1.0, 0.18, tool_focus)
		revisit = lerpf(revisit, target, 1.0 - exp(-delta * (6.9 if quiet == 0.0 else 2.5)))
	var speed := 2.35 if not pending.is_empty() or turn > 1 else opening_rate
	if quick_finish:
		speed = 7.0
	opening = minf(LAYER_END + 1.0, opening + delta * speed)
	if opening >= LAYER_END and not selected.is_empty():
		flight = minf(1.0, flight + delta / (0.55 if quick_finish else FLIGHT_TIME))
		if flight >= 1.0:
			commit()
	if opening >= LAYER_END and selected.is_empty() and not pending.is_empty():
		if not returned or decoding >= 0.74:
			launch()
	pass


func commit() -> void:
	sequence.append_batch(incoming, continuation)
	arrived = mini(incoming.size(), Sequence.CAPACITY)
	incoming.clear()
	continuation = false
	dirty = true
	landing = 1.0
	selected = ""
	pass


## Show one legible fragment in flight but commit the whole bounded batch.
## A paragraph delivered at once must not create a minute of queued animation.
func launch() -> void:
	incoming = LocalTokenizer.split(pending)
	continuation = not word_end.is_empty() and LocalTokenizer.is_word_char(pending.unicode_at(0))
	var ends_word := LocalTokenizer.is_word_char(pending.unicode_at(pending.length() - 1))
	var source := (word_end + pending if continuation else pending).strip_edges()
	pending = ""
	if incoming.is_empty():
		word_end = ""
		return
	if continuation:
		incoming[0] = word_end + incoming[0]
	word_end = incoming[-1].left(Sequence.PIECE_LIMIT) if ends_word else ""
	selected = incoming[-1]
	var i := incoming.size() - 2
	while i >= 0 and selected.length() < 4 and not LocalTokenizer.is_word_char(selected.unicode_at(0)):
		if not source.ends_with(incoming[i] + selected):
			break
		selected = incoming[i] + selected
		i -= 1
	selected = selected.left(Sequence.PIECE_LIMIT)
	flight = 0.0
	pass


func advance_tools(delta: float) -> void:
	for i in TOOL_SLOTS:
		tool_motion[i] = Vector4.ZERO
		var tool := tools[i]
		if tool == null:
			continue
		tool.age += delta
		if tool.resolved >= 0.0:
			tool.resolved += delta
			if tool.resolved >= TOOL_HOLD:
				tools[i] = null
				continue
		var fade := smoothstep(0.0, 0.3, tool.age) * (1.0 - smoothstep(0.68, TOOL_HOLD, tool.resolved))
		tool_motion[i] = Vector4(fade, tool.age, tool.resolved, float(tool.failed))
	pass


func inspect(index: int) -> void:
	hover = index if index >= 0 and index < sequence.pieces.size() else -1
	var target := hover if hover >= 0 else sequence.pieces.size() - 1
	if target != sequence.query:
		sequence.focus(target)
	pass
