extends RefCounted

## The normal semantic sculptures keep priority at a turn, tool change,
## answer or stop. A sustained beat opens room for one longer action.
const Reel = preload("Reel.gd")
const Tapestry = preload("Tapestry.gd")
const Act = Reel.Act
const Dye = Tapestry.Dye
const FADE := 0.68
const OUT := 0.62
const INTERRUPT := 0.31
const REST := -1
const REPERTOIRE := [
	Act.THREAD, Act.ARROW_INK, Act.TIMEPIECE, Act.BINDING, Act.LANTERN, Act.LIBRARY,
	Act.DANCE, Act.BLADE, Act.ARCHER, Act.SPACEWALK, Act.PUPPET,
	Act.DROPS, Act.PIGMENT, Act.BALLOON, Act.POWDER, Act.SYRUP,
	Act.LOCK, Act.GLASS, Act.CLAY, Act.CARVE, Act.PRINT, Act.WATCH,
]
const THEMES := {
	Dye.READ: [Act.PRINT, Act.BINDING, Act.LIBRARY, Act.PUPPET],
	Dye.SEARCH: [Act.ARROW_INK, Act.SPACEWALK, Act.ARCHER, Act.PIGMENT],
	Dye.WRITE: [Act.CARVE, Act.CLAY, Act.GLASS, Act.LANTERN],
	Dye.TOOL: [Act.TIMEPIECE, Act.LOCK, Act.WATCH, Act.POWDER, Act.SYRUP],
	Dye.THINK: [Act.THREAD, Act.SPACEWALK, Act.PUPPET, Act.BALLOON, Act.LIBRARY, Act.DROPS],
	Dye.ANSWER: [Act.GLASS, Act.BLADE, Act.CLAY, Act.SYRUP, Act.DANCE],
}
const CHAPTERS := {
	Act.THREAD: [Act.DANCE, Act.DROPS, Act.BROCADE],
	Act.ARROW_INK: [Act.ARCHER, Act.PIGMENT],
	Act.TIMEPIECE: [Act.LOCK, Act.WATCH],
	Act.BINDING: [Act.DANCE],
	Act.LANTERN: [Act.BROCADE],
	Act.LIBRARY: [Act.BINDING, Act.DANCE, Act.DROPS, Act.BROCADE, Act.LANTERN],
}
# VisualControl creates a new overlay for each run. Keep only the last few
# opening act numbers across overlays, never session IDs or task records.
static var recent_openings: Array[int] = []
var reel := Reel.new()
var record := Tapestry.new()
var current := REST
var time := 0.0
var amount := 0.0
var retreat := 0.0
var exit_strength := 0.0
var exit_point := Vector2.ZERO
var closing := false
var enabled := false
var preview := false
var next_at := 0.0
var subject := Dye.START
var last_tool := Dye.START
var cue := Vector2.ZERO
var remaining: Array[int] = []
var last_act := REST
var last_opening := REST
var opening_shown := false
var last_fabric := -1
var completed := 0
var stamp := 0


func reset(run: int) -> void:
	clear()
	enabled = true
	preview = false
	record.reset()
	stamp = hash(run) & 0x7fffffff
	remaining.assign(REPERTOIRE)
	last_act = REST
	opening_shown = false
	if is_live() and not recent_openings.is_empty():
		last_opening = recent_openings.back()
	completed = 0
	last_fabric = -1
	subject = Dye.START
	last_tool = Dye.START
	next_at = 5.6
	pass


func is_live() -> bool:
	return is_instance_valid(reel.stage.canvas) and reel.stage.canvas.is_inside_tree()


func clear() -> void:
	current = REST
	time = 0.0
	amount = 0.0
	closing = false
	retreat = 0.0
	reel.stage.clear()
	pass


func interrupt() -> void:
	if current != REST and not closing:
		exit_point = focus_point()
		if amount > 0.5:
			exit_point = reel.track.clamp(Vector2(106, 69), Vector2(1094, 631))
		closing = true
		retreat = INTERRUPT
		exit_strength = amount
	pass


func stream(thinking: bool) -> void:
	if enabled and not record.finished:
		record.stream(thinking)
		subject = Dye.THINK if thinking else Dye.ANSWER
	pass


func start_tool(key: String, identity: int, kind: Tapestry.Dye) -> void:
	if not enabled:
		return
	record.begin(key, identity, kind)
	last_tool = kind
	subject = kind
	if current == Act.THREAD and in_loom():
		# A tool actually arrived on the loom. Preserve every visible thread
		# and let this run drive the brass drum instead of looping to a jump.
		current = Act.LIBRARY
		time += Reel.OVERTURE
		remaining.erase(current)
		last_act = current
	elif not in_loom():
		interrupt()
	if record.active.size() <= 2:
		next_at = record.clock + (1.04 if record.active.size() > 1 else 2.18)
	pass


func end_tool(key: String, failed: bool) -> void:
	if not enabled:
		return
	record.resolve(key, failed)
	if failed and not in_loom():
		interrupt()
		next_at = record.clock + 1.76
	pass


func in_loom() -> bool:
	if current == Act.BROCADE:
		return true
	if current == Act.LANTERN:
		return time < Reel.LAST_PICK
	var local := time - Reel.OVERTURE if current == Act.LIBRARY else time
	return current in [Act.THREAD, Act.LIBRARY] and local >= Reel.LOOM and local < Reel.TAUT


func end(success: bool) -> void:
	record.finish(success)
	interrupt()
	pass


func advance(delta: float) -> void:
	if not enabled or preview:
		return
	record.advance(delta)
	if current == REST:
		return
	time += delta
	if closing:
		retreat = maxf(0.0, retreat - delta)
		amount = exit_strength * smoothstep(0.0, INTERRUPT, retreat)
		if retreat <= 0.0:
			clear()
		return
	if not opening_shown and time >= FADE:
		opening_shown = true
		last_opening = current
		if is_live():
			recent_openings.append(current)
			if recent_openings.size() > 4:
				recent_openings.pop_front()
	var length := Reel.duration(current)
	amount = smoothstep(0.0, FADE, time) * (1.0 - smoothstep(length - OUT, length, time))
	if time >= length:
		completed += 1
		clear()
		next_at = record.clock + 4.71 + float(record.signature % 37) * 0.061
	pass


## Don't schedule a solo right after the film it was part of.
func overlaps(previous: int, act: int) -> bool:
	var chapters: Array = CHAPTERS.get(previous, [previous])
	var candidate: Array = CHAPTERS.get(act, [act])
	for beat in chapters:
		if candidate.has(beat):
			return true
	return false


func choose(tool_count: int) -> int:
	if (record.active.size() >= 2 or tool_count >= 3) and last_fabric != tool_count and last_act != Act.BROCADE:
		last_fabric = tool_count
		return Act.BROCADE
	if remaining.is_empty():
		remaining.assign(REPERTOIRE)
	if last_act == REST and last_opening == REST and tool_count == 0:
		return Act.THREAD
	var kind := last_tool if tool_count > 0 and last_act in [REST, Act.BROCADE] else subject
	var pool: Array[int] = []
	var suggested: Array = THEMES.get(kind, [])
	var previous := last_opening if last_act == REST else last_act
	var fresh: Array[int] = []
	var avoid_recent := last_act == REST and is_live()
	for act in remaining:
		if not overlaps(previous, act) and not (avoid_recent and recent_openings.has(act)):
			fresh.append(act)
			if suggested.has(act):
				pool.append(act)
	if pool.is_empty():
		pool.assign(remaining if fresh.is_empty() else fresh)
		if pool.size() > 1:
			pool.erase(previous)
	return pool[(stamp + record.signature + completed * 7) % pool.size()]


func offer(tool_count: int) -> void:
	if not enabled or preview or current != REST or record.finished or record.clock < next_at:
		return
	play(choose(tool_count))
	pass


## An existing sculpture can hand over a prop instead of making another
## idle choice. Respect the same cooldown and no-repeat bag as a timed cue.
func segue(act: Reel.Act) -> void:
	if enabled and not preview and current == REST and not record.finished and record.clock >= next_at and remaining.has(act):
		play(act)
	pass


func play(act: Reel.Act) -> void:
	current = act
	remaining.erase(current)
	last_act = current
	time = 0.0
	amount = 0.0
	pass


## The standalone F6 gallery uses the very same draw path, without opening
## a session or injecting tool activity into the application.
func seek(act: Reel.Act, seconds: float) -> void:
	enabled = true
	preview = true
	current = act
	time = clampf(seconds, 0.0, Reel.duration(act))
	amount = 1.0
	closing = false
	pass


func focus_point() -> Vector2:
	if closing:
		return exit_point
	match current:
		Act.THREAD, Act.DANCE:
			return Vector2(600, 531)
		Act.ARROW_INK, Act.ARCHER:
			return Vector2(538, 282)
		Act.TIMEPIECE:
			return Vector2(451, 231)
		Act.LOCK:
			return Vector2(356, 500)
		Act.BROCADE:
			return Reel.shuttle_point(0.0)
	return Reel.Stage.CENTER


func draw(bounds: Rect2, quality: int, dark: bool, quiet: float, parallel: float, pulse: float) -> void:
	var stage := reel.stage
	if current == REST or amount <= 0.001 or stage.canvas == null:
		stage.clear()
		return
	var frame := bounds
	# A live weave can sit inside the constellation while all tool orbits
	# remain visible. Reading and editing retreat to the free right margin.
	var size := bounds.size * (1.0 - 0.62 * parallel) * (1.0 - 0.56 * quiet)
	frame = Rect2(bounds.get_center() - size * 0.5, size)
	frame.position += bounds.size * Vector2(0.25, -0.13) * quiet
	stage.attractor = focus_point()
	stage.frame(frame, quality, dark, amount * (1.0 - 0.54 * quiet), amount, pulse)
	cue = stage.center + (stage.attractor - Reel.Stage.CENTER) * stage.unit
	reel.draw(current, time, record)
	pass
