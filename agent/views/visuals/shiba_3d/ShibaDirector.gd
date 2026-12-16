extends RefCounted

## Reduce interleaved Agent events to a single action. Keep a minimum stroke
## for same-frame tool calls and only one pending response, never a FIFO of
## old animations. No prompts, arguments or tool output are retained.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Work := Motion.Work
const Navigation := preload("ShibaNavigation.gd")
const Trip := Navigation.Trip
const Phase := Navigation.Phase
const STROKE_SECONDS := 0.64
const GREETING_SECONDS := Motion.GREETING_SECONDS
const IDLE_AFTER := 2.0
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
var mind := preload("ShibaMind.gd").new()
var navigation := Navigation.new()
var jobs: Dictionary[String, Job] = {}
var failures: Dictionary[int, String] = {}
var attempts: Dictionary[int, int] = {}
var last_work := Work.NONE
var pending: Dictionary[int, int] = {}
var diffs: Dictionary[int, int] = {}
var delivered_files := 0
var noticed_session := 0
var noticed_count := 0
var notice_until := 0.0
var hello_until := 0.0
var time := 0.0
var turns := 0
var calls := 0
var running := false
var successes := 0
var stream := Action.SIT
var quiet := 0.0
var played_together := false
var explore_next := true
var stroke: Job
var focus: Job
var stroke_left := 0.0
var response := Action.SIT
var response_left := 0.0
var response_session := 0
var ending := Action.SIT


func clear_activity() -> void:
	jobs.clear()
	failures.clear()
	attempts.clear()
	pending.clear()
	diffs.clear()
	delivered_files = 0
	focus = null
	noticed_count = 0
	notice_until = 0.0
	stroke = null
	stroke_left = 0.0
	response_left = 0.0
	pass


func start() -> void:
	clear_activity()
	navigation.reset()
	last_work = Work.NONE
	time = 0.0
	turns = 0
	calls = 0
	successes = 0
	greet()
	motion.reset_speech()
	running = true
	ending = Action.SIT
	# A new request can skip the bonus hop until its paws start lifting.
	if motion.double_jump and motion.age < Motion.REBOUND_START:
		motion.double_jump = false
	# A queued run can arrive before the previous celebration even took off.
	if motion.age < 0.24:
		motion.play(Action.STAND)
	activity(Action.STAND)
	pass


## A wave at a queued message can outlive the message itself. Only an
## arrival should open the hello caption, including a delayed landing.
func greet(age: float = 0.0) -> void:
	motion.greeting_age = age
	hello_until = time + GREETING_SECONDS - age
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
		if quiet > IDLE_AFTER and jobs.is_empty():
			stream = Action.SIT
		activity(stream)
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
	if jobs.is_empty():
		navigation.cancel()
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
	last_work = job.work
	mind.result(failed, job.retry)
	if failed:
		attempts[session_id] = attempts.get(session_id, 0) + 1 if job.retry else 1
		failures[session_id] = job.name
		react(session_id, Action.ALERT, 0.73)
	elif job.retry and failures.get(session_id) == job.name:
		attempts.erase(session_id)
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
	attempts.erase(session_id)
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


func has_result(session_id: int) -> bool:
	return running and (turns > 0 or successes > 0 or diffs.has(session_id))


## Release the current run without choosing an ending pose.
func stop() -> void:
	navigation.cancel()
	running = false
	clear_activity()
	motion.greeting_age = INF
	ending = Action.SIT
	pass


func finish(end_message: String, session_id: int = 0) -> float:
	var deliver := end_message.is_empty() and diffs.has(session_id)
	var files: int = diffs.get(session_id, 0)
	stop()
	var duration := 0.94
	if deliver:
		ending = Action.DELIVER
		delivered_files = files
		duration = Motion.DELIVERY_SECONDS
	elif end_message.is_empty():
		ending = Action.ROLL if successes > 0 else Action.JUMP
		duration = Motion.ROLL_SECONDS if successes > 0 else Motion.CHEER_SECONDS
	elif end_message.begins_with("stop"):
		ending = Action.LIE
	else:
		ending = Action.SAD
	# A retry or a queued run can finish during an earlier jump or roll.
	if motion.action in [Action.JUMP, Action.ROLL] and motion.committed():
		var length := motion.jump_duration() if motion.action == Action.JUMP else Motion.ROLL_SECONDS
		duration = length - motion.age + (0.0 if ending == motion.action else duration)
	select_action()
	return duration + 0.18


func advance(delta: float, heading: float) -> void:
	time += delta
	quiet += delta
	mind.advance(delta, motion, not jobs.is_empty())
	navigation.advance(delta, motion)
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
		work_on(stroke)
	elif response_left > 0.0:
		navigation.cancel()
		motion.play(response)
	elif not jobs.is_empty():
		work_on(jobs.values().back())
	elif motion.interacting and quiet > IDLE_AFTER and motion.action in [Action.SIT, Action.WAIT, Action.LIE, Action.SLEEP]:
		# Finish the contact before a voluntary chase or nap. Agent time
		# keeps advancing and a new message or tool always takes priority.
		navigation.cancel()
		return
	elif explore():
		return
	elif quiet >= SLEEP_AFTER:
		motion.play(Action.SLEEP)
	elif quiet >= LIE_AFTER:
		if motion.action not in [Action.LIE, Action.SLEEP]:
			motion.rest_style = navigation.rng.randi_range(0, 2)
		motion.play(Action.LIE)
	elif not played_together and quiet >= CHASE_AFTER and quiet < CHASE_AFTER + Motion.CHASE_SECONDS:
		explore_next = true
		motion.play(Action.CHASE)
	elif not played_together and quiet >= LIE_AFTER - Motion.WAIT_SECONDS:
		motion.play(Action.WAIT)
	elif quiet > IDLE_AFTER:
		if motion.action != Action.SIT:
			# Leave the first greeting and its two paw targets in their usual places.
			motion.rest_style = navigation.rng.randi_range(0, 2) if navigation.visits > 0 or calls > 0 else 0
		motion.play(Action.SIT)
	else:
		motion.play(stream)
	pass


## A tool keeps its identity (and its bubble) during an inspection stop.
## Do not restart the stride for successive calls to the same kind of tool.
func work_on(job: Job) -> void:
	focus = job
	if job.action not in [Action.WALK, Action.RUN] or motion.travel < Motion.TURN_RADIUS:
		navigation.cancel()
		motion.play(job.action)
		return
	var next_job := motion.work != Work.NONE and motion.work != job.work
	if navigation.trip != Trip.WORK or (navigation.phase == Phase.INSPECT and (next_job or navigation.age >= navigation.duration)):
		navigation.begin(motion, Trip.WORK)
	motion.play(navigation.action(motion, job.action))
	pass


func explore() -> bool:
	if navigation.trip == Trip.WORK or motion.travel < Motion.TURN_RADIUS or motion.interacting:
		navigation.cancel()
		return false
	if navigation.trip == Trip.NONE:
		var x := Navigation.position(motion)
		if quiet > IDLE_AFTER and navigation.blocked(x) and motion.action in [Action.SIT, Action.LIE, Action.SLEEP]:
			var destination := navigation.choose(motion, Trip.YIELD)
			if absf(destination-x)*motion.travel <= 0.28:
				return false
			navigation.begin(motion, Trip.YIELD, destination, 0.23)
		elif not played_together and explore_next and quiet >= CHASE_AFTER - 0.68 and quiet < CHASE_AFTER + Motion.CHASE_SECONDS:
			navigation.begin(motion, Trip.EXPLORE, -1.0, maxf(0.0, CHASE_AFTER - quiet))
		elif quiet >= LIE_AFTER and motion.action not in [Action.LIE, Action.SLEEP]:
			var corner := navigation.choose(motion, Trip.REST)
			if absf(corner-x)*motion.travel < 0.18:
				return false
			navigation.begin(motion, Trip.REST, corner, 0.18)
		else:
			return false
	if navigation.trip == Trip.REST and navigation.phase == Phase.INSPECT:
		if navigation.rate > 0.0:
			motion.play(Action.STAND)
			return true
		navigation.cancel()
		return false
	if navigation.phase == Phase.INSPECT and navigation.age >= navigation.duration:
		navigation.cancel()
		played_together = true
		return false
	var next := navigation.action(motion, Action.WALK)
	if next == Action.WALK and navigation.trip == Trip.EXPLORE:
		explore_next = false
	motion.play(next)
	return true
