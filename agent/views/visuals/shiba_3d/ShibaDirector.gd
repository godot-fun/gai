extends RefCounted

## Reduce interleaved Agent events to a single action. Keep a minimum stroke
## for same-frame tool calls and only one pending response, never a FIFO of
## old animations. No prompts, arguments or tool output are retained.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Work := Motion.Work
const STROKE_SECONDS := 0.64
const GREETING_SECONDS := Motion.GREETING_SECONDS
const CHASE_AFTER := 6.0
const LIE_AFTER := 12.0
const SLEEP_AFTER := 18.0


class Job:
	var session: int
	var name: String
	var action: Action
	var work: Work
	var retry: bool
	var started: float

	func _init(session_id: int, tool: String, kind: Work, retrying: bool, now: float) -> void:
		session = session_id
		name = tool
		started = now
		work = kind
		if work == Work.COMMAND or tool == BrowserActTool.NAME:
			action = Action.RUN
		elif work in [Work.READ, Work.PHOTO, Work.SEARCH, Work.WEB]:
			action = Action.WALK
		else:
			action = Action.DIG
		retry = retrying
		pass


var motion := Motion.new()
var jobs: Dictionary[String, Job] = {}
var failures: Dictionary[int, String] = {}
var pending: Dictionary[int, int] = {}
var diffs: Dictionary[int, int] = {}
var delivered_files := 0
var noticed_session := 0
var noticed_count := 0
var notice_until := 0.0
var time := 0.0
var turns := 0
var calls := 0
var running := false
var successes := 0
var stream := Action.SIT
var quiet := 0.0
var played_together := false
var last_outing := Action.CHASE
var stroke: Job
var focus: Job
var stroke_left := 0.0
var response := Action.SIT
var response_left := 0.0
var response_session := 0
var ending := Action.SIT


func start() -> void:
	jobs.clear()
	failures.clear()
	pending.clear()
	diffs.clear()
	delivered_files = 0
	time = 0.0
	turns = 0
	calls = 0
	noticed_count = 0
	notice_until = 0.0
	motion.greeting_age = 0.0
	motion.reset_speech()
	running = true
	ending = Action.SIT
	successes = 0
	stroke = null
	stroke_left = 0.0
	response_left = 0.0
	# A new request can skip the bonus hop until its paws start lifting.
	if motion.double_jump and motion.age < Motion.REBOUND_START:
		motion.double_jump = false
	# A queued run can arrive before the previous celebration even took off.
	if motion.age < 0.24:
		motion.play(Action.STAND)
	activity(Action.STAND)
	pass


## The first turn sees the remaining queue *after* the current prompt was
## popped. Only a subsequent increase means the user sent us another note.
func queue_changed(session_id: int, count: int) -> void:
	if not running:
		return
	var previous: int = pending.get(session_id, count)
	pending[session_id] = count
	if count > previous:
		noticed_session = session_id
		noticed_count = count
		notice_until = time + GREETING_SECONDS
		if motion.greeting_age >= GREETING_SECONDS:
			motion.greeting_age = 0.0
		if quiet > 2.0 and jobs.is_empty():
			stream = Action.SIT
		quiet = 0.0
		played_together = false
		select_action()
	elif count < previous and session_id == noticed_session:
		noticed_count = count
	pass


func turn_start() -> void:
	turns += 1
	motion.reset_speech()
	activity(Action.THINK)
	pass


func message(chunk: String, reasoning: bool) -> void:
	if chunk.is_empty():
		return
	if not reasoning:
		motion.speak(chunk)
	activity(Action.THINK if reasoning else Action.SPEAK)
	pass


func activity(next: Action) -> void:
	stream = next
	quiet = 0.0
	played_together = false
	select_action()
	pass


static func tool_work(name: String) -> Work:
	match name:
		ReadTool.NAME:
			return Work.READ
		ReadImageTool.NAME:
			return Work.PHOTO
		WriteTool.NAME, EditTool.NAME:
			return Work.WRITE
		DeleteTool.NAME:
			return Work.ERASE
	if ToolHelper.is_explorer_tool(name):
		return Work.SEARCH
	if ToolHelper.is_web_tool(name):
		return Work.WEB
	if ToolHelper.is_bash_tool(name):
		return Work.COMMAND
	return Work.TOOL


func begin_tool(session_id: int, call_id: String, tool: String) -> void:
	var key := str(session_id) + "/" + call_id
	if jobs.has(key):
		return
	var name := tool.to_lower()
	var job := Job.new(session_id, name, tool_work(name), failures.get(session_id) == name, time)
	jobs[key] = job
	calls += 1
	stroke = job
	stroke_left = STROKE_SECONDS
	if response == Action.NOD or (job.retry and response == Action.ALERT and response_session == session_id):
		response_left = 0.0
	activity(Action.THINK)
	pass


func end_tool(session_id: int, call_id: String, failed: bool) -> void:
	var key := str(session_id) + "/" + call_id
	var job: Job = jobs.get(key)
	if job == null:
		return
	jobs.erase(key)
	if failed:
		failures[session_id] = job.name
		react(session_id, Action.ALERT, 0.73)
	elif job.retry and failures.get(session_id) == job.name:
		failures.erase(session_id)
		successes += 1
		react(session_id, Action.JUMP, Motion.JUMP_SECONDS)
	else:
		successes += 1
		if jobs.is_empty() and response_left <= 0.0:
			react(session_id, Action.NOD, 0.58)
	activity(Action.THINK)
	pass


func react(session_id: int, next: Action, duration: float) -> void:
	response_session = session_id
	response = next
	response_left = duration
	pass


func detach(session_id: int) -> void:
	for key: String in jobs.keys():
		if jobs[key].session == session_id:
			jobs.erase(key)
	failures.erase(session_id)
	diffs.erase(session_id)
	pending.erase(session_id)
	if noticed_count > 0 and noticed_session == session_id:
		noticed_count = 0
	if stroke != null and stroke.session == session_id:
		stroke_left = 0.0
		stroke = null
	if response_session == session_id:
		response_left = 0.0
	select_action()
	pass


func finish(message: String, session_id: int = 0) -> float:
	running = false
	jobs.clear()
	failures.clear()
	pending.clear()
	noticed_count = 0
	motion.greeting_age = INF
	stroke = null
	stroke_left = 0.0
	response_left = 0.0
	var duration := 0.94
	if message.is_empty() and diffs.has(session_id):
		ending = Action.DELIVER
		delivered_files = diffs[session_id]
		duration = Motion.DELIVERY_SECONDS
	elif message.is_empty():
		ending = Action.ROLL if successes > 0 else Action.JUMP
		duration = Motion.ROLL_SECONDS if successes > 0 else Motion.CHEER_SECONDS
	elif message.begins_with("stop"):
		ending = Action.LIE
	else:
		ending = Action.SAD
	diffs.clear()
	# A retry or a queued run can finish during an earlier jump or roll.
	if motion.action in [Action.JUMP, Action.ROLL] and motion.committed():
		var length := motion.jump_duration() if motion.action == Action.JUMP else Motion.ROLL_SECONDS
		duration = length - motion.age + (0.0 if ending == motion.action else duration)
	select_action()
	return duration + 0.18


func advance(delta: float, heading: float) -> void:
	time += delta
	quiet += delta
	if motion.interacting:
		played_together = true
	if stroke_left > 0.0:
		stroke_left -= delta
		if stroke_left <= 0.0:
			stroke = null
	elif response_left > 0.0 and motion.action == response:
		response_left -= delta
	motion.work = focus.work if focus != null else Work.NONE
	motion.advance(delta, heading)
	select_action()
	pass


func select_action() -> void:
	focus = null
	if motion.committed() and motion.action != Action.CHASE:
		return
	if ending == Action.JUMP and motion.action != Action.JUMP:
		motion.cheer()
	elif ending != Action.SIT:
		motion.play(ending)
	elif not running:
		# Preview one-shots return to the default pose after their landing.
		if motion.action in [Action.JUMP, Action.ROLL, Action.CHASE] and not motion.committed():
			motion.play(Action.SIT)
	elif stroke != null:
		focus = stroke
		motion.play(stroke.action)
	elif response_left > 0.0:
		motion.play(response)
	elif not jobs.is_empty():
		focus = jobs.values().back()
		motion.play(focus.action)
	elif motion.interacting and quiet > 2.0 and motion.action in [Action.SIT, Action.WAIT, Action.LIE, Action.SLEEP]:
		# Finish the contact before a voluntary chase or nap. Agent time
		# keeps advancing and a new message or tool always takes priority.
		return
	elif quiet >= SLEEP_AFTER:
		motion.play(Action.SLEEP)
	elif quiet >= LIE_AFTER:
		motion.play(Action.LIE)
	# Alternate a short stroll with chasing the tail during long pauses.
	# Decide once per outing and give a hand on the dog priority over both.
	elif not played_together and quiet >= CHASE_AFTER and quiet < CHASE_AFTER + Motion.CHASE_SECONDS:
		if motion.action not in [Action.WALK, Action.CHASE]:
			var room := motion.travel >= Motion.TURN_RADIUS
			last_outing = Action.WALK if room and last_outing == Action.CHASE else Action.CHASE
		motion.play(last_outing)
	elif not played_together and quiet >= LIE_AFTER - Motion.WAIT_SECONDS:
		motion.play(Action.WAIT)
	elif quiet > 2.0:
		motion.play(Action.SIT)
	else:
		motion.play(stream)
	pass
