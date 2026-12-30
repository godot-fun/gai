class_name Cat3D
extends VisualEffect

## A small transparent, independently rendered stage on the right of the chat.
const STAGE_SIZE := Vector2(608, 473)
const MIN_STAGE_WIDTH := 144.0
const CAMERA_SIZE := 4.25
const RENDER_SUPERSAMPLING := 2.0
const Actor := preload("res://agent/views/visuals/cat_3d/CatActor.gd")
const StoryLayer := preload("res://agent/views/visuals/cat_3d/CatStoryLayer.gd")
const Bubble := preload("res://agent/views/visuals/cat_3d/CatBubble.gd")
const Effects = preload("res://agent/views/visuals/cat_3d/CatEffects.gd")

const Mood := Actor.Mood
const PRESS_SECONDS := 0.42
const REACTION_SECONDS := 0.65

var mood := Mood.REST
var elapsed := 0.0
var failures := 0
var successes := 0
var task_started := 0.0
var age := 0.0
class RunningTool:
	var title: String
	var identity: String
	var started: float
	var retry_of := -1

	func _init(session_id: int, name: String, now: float) -> void:
		title = ToolVisualDisplay.title_name(name)
		identity = str(session_id) + "/" + name.to_lower()
		started = now
		pass


var active_tools: Dictionary[String, RunningTool] = {}
var failed_tool := ""
var failure_at := -10.0
var output_activity := 0.0
var last_output := -10.0
var fast_until := 0.0
var recovered_result := false
var last_celebration := -30.0
var result_name := ""
var result_left := 0.0
var result_failed := false
var pending_result := false
var last_pose_time := 0.0
var bubble: Bubble
var stream_mood := Mood.REST
var screen: TextureRect
var effects: Effects
var camera: Camera3D
var stage: SubViewport
var actor: Actor
var frame_time := 0.0
var last_tool_at := -10.0
var rapid_count := 0
var success_at := -10.0
var burst_until := -10.0
var target_rate := 30.0
var story_layer: StoryLayer


func is_overlay() -> bool:
	return true


func _ready() -> void:
	super._ready()
	effects = Effects.new()
	add_child(effects)
	stage = SubViewport.new()
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	screen = TextureRect.new()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture = stage.get_texture()
	add_child(screen)
	story_layer = StoryLayer.new()
	screen.add_child(story_layer)
	bubble = Bubble.new()
	bubble.design_width = STAGE_SIZE.x
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bubble)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = CAMERA_SIZE
	stage.add_child(camera)
	camera.position = Vector3(0, 3.55, 10)
	camera.look_at(Vector3(0, 1.84, 0))
	actor = Actor.new()
	stage.add_child(actor)
	set_process(false)
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if should_show:
		layout_stage()
	elif animated:
		fade_tween.tween_callback(stop_stage)
	else:
		stop_stage()
	pass


func stop_stage() -> void:
	set_process(false)
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass


func layout_stage() -> void:
	var inset := float(Margin.ma_4)
	var available := (size - Vector2.ONE * inset * 2).max(Vector2.ZERO)
	var aspect := STAGE_SIZE.aspect()
	var width := minf(STAGE_SIZE.x, minf(available.x, available.y * aspect))
	screen.size = Vector2(width, width / aspect).round()
	bubble.size = screen.size
	screen.position = Vector2(size.x - screen.size.x - inset, (size.y - screen.size.y) * 0.5).round()
	screen.visible = screen.size.x >= MIN_STAGE_WIDTH
	var active := screen.visible
	effects.visible = active
	effects.origin = screen.position
	effects.bounds = size
	effects.unit = screen.size.x / STAGE_SIZE.x
	set_process(active)
	if active:
		stage.size = Vector2i((screen.size * RENDER_SUPERSAMPLING).round())
		frame_time = 1.0
	else:
		stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass


func react(next: Actor.Mood) -> void:
	if next == Mood.CELEBRATE and effects != null:
		var duration := elapsed - task_started
		effects.paw_trail = duration >= 15.0
		if actor != null:
			actor.celebration_strength = clampf(0.67 + 0.022 * duration + 0.048 * successes, 0.68, 1.05)
			actor.story.finish_rub = duration >= 45.0 and failures == 0
			actor.ending = Actor.Ending.NORMAL
			if failures > 0:
				actor.ending = Actor.Ending.RELIEF
			elif duration >= 15.0:
				actor.ending = Actor.Ending.LONG
			elif successes >= 4:
				actor.ending = Actor.Ending.PROUD
			elif duration < 3.0:
				actor.ending = Actor.Ending.QUICK
			effects.quiet_finish = actor.ending in [Actor.Ending.QUICK, Actor.Ending.RELIEF]
			if elapsed - last_celebration < 6.0:
				actor.celebration_strength *= 0.62
				effects.quiet_finish = true
			elif not effects.quiet_finish:
				last_celebration = elapsed
	mood = next
	age = 0.0
	pass


func on_agent_start(_session_id: int) -> void:
	task_started = elapsed
	last_tool_at = -10.0
	rapid_count = 0
	success_at = -10.0
	burst_until = -10.0
	if actor != null:
		actor.failure_streak = 0
		actor.retry_at = -10.0
		actor.story.begin_session()
		actor.story.finish_rub = false
	failed_tool = ""
	result_failed = false
	recovered_result = false
	output_activity = 0.0
	last_output = -10.0
	failures = 0
	successes = 0
	active_tools.clear()
	pending_result = false
	result_left = 0.0
	stream_mood = Mood.THINK
	react(stream_mood)
	pass


func on_turn_start(_session_id: int) -> void:
	set_stream(Mood.THINK)
	pass


func on_turn_end(_session_id: int) -> void:
	set_stream(Mood.REST)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	# Retain only a bounded activity signal, never the text.
	if stream_kind == OpenAiClient.STREAM_KIND_CONTENT and not chunk.is_empty():
		output_activity = minf(1.0, output_activity + minf(0.48, 0.13 + 0.027 * chunk.length()))
		last_output = elapsed
	set_stream(Mood.THINK if stream_kind == OpenAiClient.STREAM_KIND_REASONING else Mood.TYPE)
	pass


func set_stream(next: Actor.Mood) -> void:
	stream_mood = next
	if active_tools.is_empty() and mood in [Mood.REST, Mood.THINK, Mood.TYPE] and mood != next:
		react(next)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	rapid_count = mini(6, rapid_count + 1) if elapsed - last_tool_at < 0.35 else 1
	if rapid_count > 1:
		burst_until = elapsed + 0.3 + 0.04 * rapid_count
	last_tool_at = elapsed
	var tool := RunningTool.new(session_id, tool_name, elapsed)
	# A call already in progress when the error arrived cannot be a retry.
	if result_failed and result_left > 0.0 and failed_tool == tool.identity:
		tool.retry_of = failures
	active_tools[str(session_id) + "/" + tool_call_id] = tool
	if tool.retry_of >= 0:
		if actor != null and mood != Mood.PRESS:
			actor.retry_at = maxf(elapsed, failure_at + 0.32)
		result_left = minf(result_left, maxf(0.0, failure_at + 0.32 - elapsed))
		if mood == Mood.STARTLED:
			react(Mood.WAIT)
		elif mood == Mood.PRESS:
			pending_result = false
		return
	if mood not in [Mood.PRESS, Mood.NOD, Mood.STARTLED]:
		if rapid_count >= 3:
			if mood != Mood.WAIT:
				react(Mood.WAIT)
		else:
			react(Mood.PRESS)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var key := str(session_id) + "/" + tool_call_id
	if not active_tools.has(key):
		return
	var tool := active_tools[key]
	var recovered := tool.retry_of == failures and failed_tool == tool.identity and not result.is_error
	if result.is_error:
		failed_tool = tool.identity
		failure_at = elapsed
		failures += 1
	else:
		successes += 1
		success_at = elapsed
	# Update the bubble immediately, even when the paw is still in motion.
	if recovered or result_left <= 0.0 or not result_failed or result.is_error:
		recovered_result = recovered
		result_name = tool.title
		result_failed = result.is_error
		result_left = 1.65 if result_failed else 1.15
	active_tools.erase(key)
	if actor != null and tool.retry_of >= 0:
		actor.retry_at = -10.0
	if recovered:
		failed_tool = ""
		pending_result = false
		react(Mood.NOD)
	elif mood == Mood.PRESS:
		pending_result = true
	elif mood != Mood.STARTLED and (result.is_error or mood != Mood.NOD):
		react(Mood.STARTLED if result.is_error else Mood.NOD)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	active_tools.clear()
	pending_result = false
	result_left = 0.0
	var message := error_message.strip_edges().to_lower()
	react(Mood.CELEBRATE if message.is_empty() else (Mood.CANCEL if message.begins_with("stop") else Mood.SAD))
	if is_inside_tree():
		await get_tree().create_timer(2.0).timeout
	pass


func advance(delta: float) -> void:
	result_left = maxf(0.0, result_left - delta)
	output_activity *= exp(-delta * 3.8)
	elapsed += delta
	age += delta
	# Finish one press per burst. Never enqueue a backlog of stale gestures.
	if mood == Mood.PRESS and age >= PRESS_SECONDS:
		age -= PRESS_SECONDS
		mood = Mood.WAIT
		if pending_result:
			mood = Mood.STARTLED if result_failed else Mood.NOD
			pending_result = false
	if mood in [Mood.NOD, Mood.STARTLED] and age >= REACTION_SECONDS:
		react(stream_mood if active_tools.is_empty() else Mood.WAIT)
	pass


func status_mood() -> Actor.Mood:
	if result_left > 0.0 and result_failed:
		return Mood.STARTLED
	if not active_tools.is_empty():
		return Mood.PRESS if mood == Mood.PRESS else Mood.WAIT
	if result_left > 0.0:
		return Mood.NOD
	return mood


func status_tool() -> String:
	if result_left > 0.0 and (result_failed or active_tools.is_empty()):
		return result_name
	return "" if active_tools.is_empty() else active_tools.values().back().title


## The screen always gets the actual tool name. Only the label is abbreviated.
func bubble_detail(status: Actor.Mood, tool: String) -> String:
	if status not in [Mood.PRESS, Mood.WAIT]:
		return tool
	if active_tools.size() > 1:
		var label := I18n.t(ToolVisualDisplay.PARALLEL_TOOLS)
		return label % active_tools.size() if label.contains("%d") else "×%d" % active_tools.size()
	if rapid_count >= 3 and elapsed < burst_until:
		return ""
	if active_tools.is_empty():
		return tool
	var running: RunningTool = active_tools.values().back()
	var seconds := floori(elapsed - running.started)
	if seconds < 5:
		return tool
	var timer := "%02d:%02d" % [floori(seconds / 60.0), seconds % 60]
	return timer if tool.length() > 7 else tool + " · " + timer


## Keep the running indicator through tiny gaps, never delay an error or final result.
func display_mood() -> Actor.Mood:
	var status := status_mood()
	if status == Mood.NOD and not recovered_result and rapid_count >= 2 and elapsed < burst_until and elapsed - success_at < 0.105:
		return Mood.WAIT
	return status


func continuing_work(pose: Actor.Mood) -> bool:
	return elapsed < burst_until and status_mood() != Mood.STARTLED and pose in [Mood.NOD, Mood.WAIT, Mood.PRESS, Mood.TYPE]


func _process(delta: float) -> void:
	advance(delta)
	frame_time += delta
	var rate := actor.frame_rate(mood, age, elapsed)
	if rate >= 60.0:
		fast_until = elapsed + 0.15
	elif elapsed < fast_until and actor.sleep_depth < 0.9:
		rate = 60.0
	# Carry time within a cadence, never carry a partial fast tick into a slower one.
	if rate < target_rate and last_pose_time > 0.0:
		frame_time = elapsed - last_pose_time
	target_rate = rate
	var interval := 1.0 / rate
	if frame_time + 0.000001 >= interval:
		var status := display_mood()
		var tool := status_tool()
		var pose := Mood.REST if mood == Mood.NOD and status == Mood.STARTLED else mood
		if status == Mood.WAIT and (mood == Mood.NOD or (rapid_count >= 3 and elapsed < burst_until and mood in [Mood.THINK, Mood.TYPE])):
			pose = Mood.WAIT
		var mouse := get_local_mouse_position()
		actor.observe_pointer((mouse - screen.position) / effects.unit, Rect2(Vector2.ZERO, size).has_point(mouse), elapsed)
		actor.update_monitor(status, tool, elapsed - last_pose_time)
		var ongoing := continuing_work(pose)
		actor.burst_work = move_toward(actor.burst_work, 1.0 if ongoing else 0.0, (elapsed - last_pose_time) * 6.0)
		actor.stream_drive = clampf(output_activity * 1.6, 0.0, 1.0) if last_output >= 0.0 else 1.0
		actor.pose(pose, elapsed, age, elapsed - last_pose_time)
		effects.relief = actor.relief
		effects.impact_age = actor.impact_age
		effects.present(pose, elapsed, age, elapsed - last_pose_time, actor.sleep_depth)
		frame_camera(elapsed - last_pose_time)
		var pin := Vector2.ZERO
		match actor.story.beat:
			Actor.Stories.Beat.BREAK:
				for i in 2:
					story_layer.contacts[i] = project(actor.keys[actor.key_targets[i]].global_position)
			Actor.Stories.Beat.NOTE: pin = project(actor.tuft.global_position) - Vector2(0, 10)
			Actor.Stories.Beat.FIREFLY: pin = project(actor.wrists[1].to_global(Vector3(0, -0.15, 0))) - Vector2(0, 30)
			Actor.Stories.Beat.BUTTERFLY: pin = project(actor.head.to_global(Vector3(0, -0.11, 0.89)))
			Actor.Stories.Beat.FISH:
				story_layer.monitor = project(actor.display.global_position)
				pin = project(actor.wrists[1].to_global(Vector3(0, -0.15, 0))) - Vector2(0, 34)
		story_layer.present(actor.story, pin, effects.unit)
		var face := project(actor.head.global_position)
		var overlap := 1.0 - smoothstep(283.0, 346.0, face.x)
		bubble.clearance = lerpf(bubble.clearance, maxf(overlap, actor.inspect), 1.0 - exp(-(elapsed - last_pose_time) * 19.0))
		effects.paw = project(actor.wrists[1].global_position)
		if actor.impact_age < 0.2:
			effects.key_position = project(actor.keys[8].global_position)
		effects.hit = actor.high_five
		bubble.anchor = bubble.anchor.lerp(face, 1.0 - exp(-10.0 * (elapsed - last_pose_time)))
		bubble.present(status, bubble_detail(status, tool), elapsed, actor.sleep_depth)
		last_pose_time = elapsed
		frame_time = fmod(maxf(0.0, frame_time - interval), interval)
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func project(point: Vector3) -> Vector2:
	return camera.unproject_position(point) * STAGE_SIZE / Vector2(stage.size)


func frame_camera(delta: float) -> void:
	var blend := 1.0 - exp(-delta * 4.5)
	var zoom := 0.0
	if mood == Mood.THINK:
		zoom = -0.065
	elif mood == Mood.CELEBRATE:
		zoom = 0.11 - actor.high_five * 0.085
	elif mood == Mood.STARTLED:
		zoom = 0.065
	camera.size = lerpf(camera.size, CAMERA_SIZE + zoom, blend)
	camera.position.x = lerpf(camera.position.x, 0.063 * actor.focus + 0.068 * maxf(0.0, actor.tail_pose.x), blend)
	camera.position.y = lerpf(camera.position.y, 3.55 - 0.022 * actor.enter_press + 0.33 * (camera.size - CAMERA_SIZE), blend)
	pass
