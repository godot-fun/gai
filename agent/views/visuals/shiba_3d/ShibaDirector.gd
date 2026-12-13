extends RefCounted

## Reduce interleaved Agent events to a single action. Keep a minimum stroke
## for same-frame tool calls and only one pending response, never a FIFO of
## old animations. No prompts, arguments or tool output are retained.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const STROKE_SECONDS := 0.64
const CHASE_AFTER := 6.0
const LIE_AFTER := 12.0
const SLEEP_AFTER := 18.0


class Job:
	var session: int
	var name: String
	var action: Action
	var retry: bool

	func _init(session_id: int, tool: String, next: Action, retrying: bool) -> void:
		session = session_id
		name = tool
		action = next
		retry = retrying
		pass


var motion := Motion.new()
var jobs: Dictionary[String, Job] = {}
var failures: Dictionary[int, String] = {}
var running := false
var successes := 0
var stream := Action.SIT
var quiet := 0.0
var stroke: Job
var stroke_left := 0.0
var response := Action.SIT
var response_left := 0.0
var response_session := 0
var ending := Action.SIT


func start() -> void:
	jobs.clear()
	failures.clear()
	running = true
	ending = Action.SIT
	successes = 0
	stroke = null
	stroke_left = 0.0
	response_left = 0.0
	# A queued run can arrive before the previous celebration even took off.
	if motion.age < 0.24:
		motion.play(Action.STAND)
	activity(Action.STAND)
	pass


func activity(next: Action) -> void:
	stream = next
	quiet = 0.0
	select_action()
	pass


static func tool_action(name: String) -> Action:
	match name:
		BashTool.NAME, BashProcessTool.NAME, BrowserActTool.NAME:
			return Action.RUN
		ReadTool.NAME, ReadImageTool.NAME, GrepTool.NAME, GlobTool.NAME, ListDirTool.NAME, WebSearchTool.NAME, WebFetchTool.NAME, BrowserOpenTool.NAME, BrowserObserveTool.NAME:
			return Action.WALK
	return Action.DIG


func begin_tool(session_id: int, call_id: String, tool: String) -> void:
	var key := str(session_id) + "/" + call_id
	if jobs.has(key):
		return
	var name := tool.to_lower()
	var job := Job.new(session_id, name, tool_action(name), failures.get(session_id) == name)
	jobs[key] = job
	stroke = job
	stroke_left = STROKE_SECONDS
	if response == Action.NOD:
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
	if stroke != null and stroke.session == session_id:
		stroke_left = 0.0
		stroke = null
	if response_session == session_id:
		response_left = 0.0
	select_action()
	pass


func finish(message: String) -> float:
	running = false
	jobs.clear()
	failures.clear()
	stroke = null
	stroke_left = 0.0
	response_left = 0.0
	var duration := 0.94
	if message.is_empty():
		ending = Action.ROLL if successes > 0 else Action.JUMP
		duration = Motion.ROLL_SECONDS if successes > 0 else Motion.JUMP_SECONDS
	elif message.begins_with("stop"):
		ending = Action.LIE
	else:
		ending = Action.SAD
	# A retry or a queued run can finish during an earlier jump or roll.
	if motion.action in [Action.JUMP, Action.ROLL] and motion.committed():
		var length := Motion.JUMP_SECONDS if motion.action == Action.JUMP else Motion.ROLL_SECONDS
		duration = length - motion.age + (0.0 if ending == motion.action else duration)
	select_action()
	return duration + 0.18


func advance(delta: float, heading: float) -> void:
	quiet += delta
	if stroke_left > 0.0:
		stroke_left -= delta
		if stroke_left <= 0.0:
			stroke = null
	elif response_left > 0.0 and motion.action == response:
		response_left -= delta
	motion.advance(delta, heading)
	select_action()
	pass


func select_action() -> void:
	if motion.committed() and motion.action != Action.CHASE:
		return
	if ending != Action.SIT:
		motion.play(ending)
	elif not running:
		# Preview one-shots return to the default pose after their landing.
		if motion.action in [Action.JUMP, Action.ROLL, Action.CHASE] and not motion.committed():
			motion.play(Action.SIT)
	elif stroke != null:
		motion.play(stroke.action)
	elif response_left > 0.0:
		motion.play(response)
	elif not jobs.is_empty():
		motion.play(jobs.values().back().action)
	elif quiet >= SLEEP_AFTER:
		motion.play(Action.SLEEP)
	elif quiet >= LIE_AFTER:
		motion.play(Action.LIE)
	elif quiet >= CHASE_AFTER and quiet < CHASE_AFTER + Motion.CHASE_SECONDS:
		motion.play(Action.CHASE)
	elif quiet > 2.0:
		motion.play(Action.SIT)
	else:
		motion.play(stream)
	pass
