extends RefCounted

## A run leaves a bounded strip of actual events. Only the coarse category,
## completion state, order and concurrency are sent to the GPU. No text,
## arguments, result payloads or file paths enter the pattern.
enum Dye { START, THINK, READ, WRITE, SEARCH, TOOL, ANSWER, FINISH}
enum State { RUNNING, WOVEN, PULL, HOLE, MEND}
const DEPTH := 16
const LOOMS := 6
const WITHDRAW := 0.96
const REPAIR := 0.72

class Pick extends RefCounted:
	var kind: Dye
	var state := State.WOVEN
	var ordinal := 0
	var pattern := 0
	var start := 0.0
	var changed := 0.0
	var attempt := 0.0
	var spent := 0.0
	var source := 0
	var retry := false
	var repaired := false

	func coverage(now: float) -> float:
		var age := now - changed
		match state:
			State.PULL:
				return 1.0 - smoothstep(0.12, WITHDRAW, age)
			State.HOLE:
				return 0.0
			State.MEND:
				return smoothstep(0.0, REPAIR, age)
		return smoothstep(0.0, 0.54, now - start)

	func tension(now: float) -> float:
		if state in [State.PULL, State.HOLE]:
			return -1.0
		if state == State.MEND:
			return 1.0 - smoothstep(0.42, REPAIR, now - changed)
		return 0.0


var picks: Array[Pick] = []
var active: Dictionary[String, Pick] = {}
var clock := 0.0
var serial := 0
var signature := 0
var history := PackedVector4Array()
var shuttles := PackedVector4Array()
var shuttle_count := 0
var last_stream := -1
var finished := false


func _init() -> void:
	history.resize(DEPTH)
	shuttles.resize(LOOMS)
	pass


func reset() -> void:
	picks.clear()
	active.clear()
	clock = 0.0
	serial = 0
	signature = 11
	last_stream = -1
	shuttle_count = 0
	finished = false
	append(Dye.START)
	pass


func append(kind: Dye) -> Pick:
	serial += 1
	signature = (signature * 131 + kind * 37 + mini(LOOMS, active.size()) * 17 + serial) % 65521
	if picks.size() >= DEPTH:
		var i := picks.size() - 1
		while i >= 0 and (picks[i].state == State.RUNNING or picks[i].retry):
			i -= 1
		# If every displayed pick is busy, keep the most recent sixteen.
		# The call table still resolves older in-flight requests by ID.
		picks.remove_at(i if i >= 0 else picks.size() - 1)
	var pick := Pick.new()
	pick.kind = kind
	pick.ordinal = serial
	pick.pattern = signature % 29
	pick.start = clock
	pick.attempt = clock
	pick.changed = clock
	picks.push_front(pick)
	return pick


## Streaming tokens are not events in the pattern. Only a change of phase
## inserts a pick. Repeated reasoning chunks can arrive thousands of times.
func stream(reasoning: bool) -> void:
	var next := Dye.THINK if reasoning else Dye.ANSWER
	if finished or last_stream == next:
		return
	last_stream = next
	append(next)
	pass


func begin(key: String, source: int, kind: Dye) -> void:
	if finished or active.has(key):
		return
	last_stream = -1
	for row in picks:
		if row.source == source and row.state in [State.PULL, State.HOLE] and not row.retry:
			row.retry = true
			row.attempt = clock
			active[key] = row
			return
	var pick := append(kind)
	pick.source = source
	pick.state = State.RUNNING
	active[key] = pick
	pass


func resolve(key: String, failed: bool) -> void:
	if not active.has(key):
		return
	var row := active[key]
	active.erase(key)
	if failed:
		row.state = State.PULL
	elif row.retry:
		row.state = State.MEND
		row.repaired = true
	else:
		row.state = State.WOVEN
	row.retry = false
	row.changed = clock
	# A long call leaves a different rosette. Quantise only the time spent
	# on actual attempts, ignoring the interval before a retry.
	row.spent += maxf(0.0, clock - row.attempt)
	var duration_bin := mini(28, floori(4.0 * log(1.0 + 4.0 * row.spent)))
	row.pattern = (row.pattern + duration_bin * 7) % 29
	signature = (signature * 37 + row.ordinal * 11 + duration_bin * 13 + (5 if failed else 3)) % 65521
	pass


func detach(key: String) -> void:
	if active.has(key):
		var row := active[key]
		if row.retry:
			row.retry = false
		else:
			picks.erase(row)
		active.erase(key)
	pass


func finish(success: bool) -> void:
	if finished:
		return
	finished = true
	for key: String in active.keys():
		detach(key)
	if success:
		append(Dye.FINISH)
	pass


func advance(delta: float) -> void:
	clock += delta
	for row in picks:
		var age := clock - row.changed
		if row.state == State.PULL and age >= WITHDRAW:
			row.state = State.HOLE
		elif row.state == State.MEND and age >= REPAIR:
			row.state = State.WOVEN
	pass


## A pick stays at the same address through a failed attempt and its retry.
## Parallel shuttles retain their own lanes; only a failed lane unwinds.
func sample() -> void:
	shuttle_count = 0
	for i in range(DEPTH):
		if i >= picks.size():
			history[i] = Vector4(-1, 1, 0, 0)
			continue
		var row := picks[i]
		var tension := row.tension(clock)
		var coverage := row.coverage(clock)
		history[i] = Vector4(row.kind, coverage, tension, row.pattern + (32 if row.repaired else 0))
		if shuttle_count >= LOOMS or (row.state not in [State.RUNNING, State.PULL, State.MEND] and not row.retry):
			continue
		var fraction := coverage
		if row.state == State.RUNNING:
			fraction = 0.5 - 0.5 * cos((clock - row.start) * (3.1 + 0.08 * row.kind))
		shuttles[shuttle_count] = Vector4(row.kind, i, fraction, tension)
		shuttle_count += 1
	pass


func bind_to(material: ShaderMaterial) -> void:
	material.set_shader_parameter("history", history)
	material.set_shader_parameter("shuttles", shuttles)
	material.set_shader_parameter("shuttle_count", shuttle_count)
	material.set_shader_parameter("signature", signature)
	material.set_shader_parameter("row_count", picks.size())
	pass
