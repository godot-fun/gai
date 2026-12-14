extends RefCounted

const Action := Shiba3D.Action
const Motion := Shiba3D.Motion


static func reset_history() -> void:
	Shiba3D.Mind.completed = 0
	Shiba3D.Mind.home = 1.0
	Shiba3D.Mind.last_visit = -1.0
	Shiba3D.Mind.total_pats = 0
	pass


static func mount_dog(parent: Node = null, preview: bool = false) -> Shiba3D:
	var dog := Shiba3D.new()
	dog.preview = preview
	if parent == null:
		parent = (Engine.get_main_loop() as SceneTree).root
	parent.add_child(dog)
	dog.set_anchors_preset(Control.PRESET_TOP_LEFT)
	dog.size = Vector2(1024, 720)
	dog.set_visual_visible(true, false)
	dog.set_process(false)
	return dog


static func create_dog(parent: Node = null) -> Shiba3D:
	reset_history()
	var dog := mount_dog(parent)
	dog.on_agent_start(1)
	dog.on_turn_start(1)
	return dog


static func shiba_greeting_test() -> void:
	var dog := create_dog()
	dog.advance_animation(0.43)
	assert(dog.motion.action == Action.THINK and dog.bubble.cue == "hello")
	assert(dog.actor.paws[1].position.y > 0.5)
	assert(dog.actor.paws[0].position.is_equal_approx(Motion.seated_paw(0)))
	dog.advance_animation(0.74)
	assert(dog.actor.paws[1].position.is_equal_approx(Motion.seated_paw(1)))
	dog.on_turn_start(1)
	dog.advance_animation(0.43)
	assert(dog.bubble.cue == "think" and is_zero_approx(dog.motion.frame.wave))
	dog.free()
	pass


## A message arriving mid-stroke should turn the raised paw into a wave.
static func shiba_greeting_during_rub_test() -> void:
	var dog := create_dog()
	dog.actor.idle.reset(421)
	dog.advance_animation(2.2)
	dog.advance_animation(0.33)
	dog.actor.idle.play(Shiba3D.Idle.Gesture.RUB)
	dog.advance_animation(0.89)
	var paw := dog.actor.paws[1]
	assert(paw.position.y > 0.8)
	dog.director.queue_changed(1, 0)
	dog.director.queue_changed(1, 1)
	for i in 26:
		var previous := paw.position
		dog.advance_animation(1.0/60)
		assert(paw.position.y > 0.42 and previous.distance_to(paw.position) < 0.13)
		assert(dog.actor.paws[0].position.is_equal_approx(Motion.seated_paw(0)))
	assert(dog.actor.idle.gesture == Shiba3D.Idle.Gesture.NONE and dog.motion.frame.wave > 0.9)
	dog.advance_animation(0.7)
	assert(paw.position.is_equal_approx(Motion.seated_paw(1)))
	dog.free()
	pass


static func shiba_greeting_after_landing_test() -> void:
	for action: Action in [Action.ROLL, Action.JUMP]:
		var dog := create_dog()
		dog.director.successes = 1 if action == Action.ROLL else 0
		dog.on_agent_end(1, "")
		dog.advance_animation(0.46)
		dog.on_agent_start(2)
		dog.on_turn_start(2)
		dog.advance_animation(0.12)
		assert(dog.motion.action == action and is_zero_approx(dog.motion.frame.wave))
		assert(dog.bubble.cue == "hello" and dog.bubble.below == (action == Action.JUMP))
		for i in 125:
			if dog.motion.action == Action.THINK:
				break
			dog.advance_animation(1.0/60)
		# Do not balance on one foreleg while both hind feet tuck in.
		for i in 26:
			dog.advance_animation(1.0/60)
			var supports := 0
			for paw in dog.actor.paws:
				if (paw.transform*Vector3.DOWN).y < 0.001:
					supports += 1
			assert(supports >= 2)
		assert(dog.motion.action == Action.THINK and dog.motion.frame.wave > 0.9)
		dog.free()
	pass


## A new chunk keeps the current gesture. The gaze returns before the
## muzzle, then the head settles while the tail picks up the response.
static func shiba_first_reply_test() -> void:
	var dog := create_dog()
	var motion := dog.motion
	for i in 3:
		dog.on_message_update(1, "…", OpenAiClient.STREAM_KIND_REASONING)
		dog.advance_animation(1.2)
	assert(motion.frame.glance.x > 0.04 and motion.frame.look.z > 0.22)
	var idle := dog.actor.idle
	idle.blink_at = idle.clock + 0.09
	idle.twice = false
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.1)
	assert(motion.frame.glance.is_zero_approx() and motion.frame.look.z > 0.1)
	assert(is_zero_approx(idle.blink) and motion.frame.speech > 0.0)
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.14)
	assert(dog.actor.face.eye_size > 1.15 and motion.frame.head.y > 0.06)
	var wag := motion.frame.wag
	dog.advance_animation(0.17)
	assert(motion.frame.head.y < -0.04 and motion.frame.wag > wag)
	dog.advance_animation(0.10)
	assert(idle.blink > 0.9)
	for i in 12:
		dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
		dog.advance_animation(0.1)
		assert(is_equal_approx(dog.actor.face.eye_size, 1.0))
	assert(is_zero_approx(dog.actor.face.blush) and dog.bubble.cue == "reply")
	dog.free()
	pass


## A short turn has no time for a full nod. A long gap before the first
## word is different from a network pause in the middle of a sentence.
static func shiba_reply_timing_test() -> void:
	var dog := create_dog()
	var motion := dog.motion
	dog.advance_animation(1.12)
	dog.on_turn_end(1)
	dog.on_turn_start(1)
	dog.advance_animation(0.04)
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.24)
	assert(is_equal_approx(motion.frame.face.eye_size, 1.0))
	assert(is_zero_approx(motion.frame.head.y) and motion.frame.speech > 0.0)
	dog.on_turn_start(1)
	for first: bool in [true, false]:
		dog.advance_animation(2.1)
		dog.advance_animation(0.36)
		assert(motion.action == Action.SIT)
		dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
		dog.advance_animation(0.24)
		assert((motion.frame.face.eye_size > 1.10) == first)
		assert(motion.frame.speech > 0.0)
	dog.free()
	pass


## The first chunk can be a whole sentence. Keep its question or
## exclamation readable even when a look back would normally peak.
static func shiba_first_reply_intonation_test() -> void:
	for word: String in ["好吗？", "好！"]:
		var motion := Motion.new()
		motion.play(Action.THINK)
		motion.advance(1.6)
		motion.speak(word)
		motion.play(Action.SPEAK)
		motion.advance(0.24)
		var pose := motion.frame
		if word.ends_with("？"):
			assert(pose.look.z < -0.2 and pose.head.y < 0.0)
		else:
			assert(pose.face.stars > 0.9 and pose.head.y > 0.0 and pose.head.y < 0.05)
	pass


## Let a blink in progress finish without closing the eyes a second time.
static func shiba_reply_during_blink_test() -> void:
	var dog := create_dog()
	dog.advance_animation(1.3)
	var idle := dog.actor.idle
	idle.blink_at = idle.clock - 0.05
	idle.twice = true
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.02)
	assert(idle.blink > 0.95)
	dog.advance_animation(0.25)
	assert(is_zero_approx(idle.blink))
	dog.free()
	pass


static func shiba_stream_rhythm_test() -> void:
	var dog := create_dog()
	dog.advance_animation(1.2)
	dog.on_message_update(1, "…", OpenAiClient.STREAM_KIND_REASONING)
	dog.advance_animation(0.3)
	assert(is_zero_approx(dog.motion.frame.speech))
	var widest := 0.0
	for i in 36:
		dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
		dog.advance_animation(1.0/60)
		widest = maxf(widest, dog.motion.frame.speech)
	assert(widest > 0.89 and dog.bubble.cue == "reply")
	dog.advance_animation(0.62)
	assert(dog.motion.action == Action.SPEAK and is_zero_approx(dog.motion.frame.speech))
	assert(is_zero_approx(dog.actor.face.jaw))
	dog.on_message_update(1, "好吗？”", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.23)
	assert(dog.motion.frame.look.z < -0.2)
	assert(dog.actor.face.eye_open.y < 0.7 and dog.actor.face.mouth_tilt < 0.0)
	var before := dog.actor.face.eye_open
	dog.on_message_update(1, "OK!", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.01)
	assert(dog.actor.face.eye_open.distance_to(before) < 0.05)
	dog.advance_animation(0.22)
	assert(dog.motion.frame.look.z > -0.09 and dog.motion.frame.head.y > 0.0)
	assert(dog.actor.face.stars > 0.9 and is_zero_approx(dog.actor.face.jaw))
	dog.free()
	pass


static func shiba_reply_nod_test() -> void:
	var dog := create_dog()
	dog.advance_animation(1.4)
	var previous := 0.0
	var fastest := 0.0
	for i in 240:
		dog.on_message_update(1, "好", OpenAiClient.STREAM_KIND_CONTENT)
		dog.advance_animation(1.0/60)
		var pitch := dog.motion.frame.look.x
		if i >= 30:
			fastest = maxf(fastest, absf(pitch - previous)*60.0)
		previous = pitch
	assert(fastest > 0.02 and fastest < 0.07)
	for i in 60:
		dog.on_message_update(1, "。", OpenAiClient.STREAM_KIND_CONTENT)
		dog.advance_animation(1.0/60)
		if i == 25:
			assert(dog.motion.frame.head.y < -0.02)
	assert(absf(dog.motion.frame.head.y) < 0.002)
	dog.free()
	pass


static func shiba_tool_cues_test() -> void:
	var dog := create_dog()
	var samples := {
		ReadTool.NAME: "read", GrepTool.NAME: "search", ReadImageTool.NAME: "photo",
		WebSearchTool.NAME: "web", BrowserActTool.NAME: "web", BashTool.NAME: "command",
		EditTool.NAME: "write", DeleteTool.NAME: "erase", "mcp__demo__echo": "tool",
	}
	var read_pitch := 0.0
	for tool: String in samples:
		dog.on_tool_execution_start(1, tool, tool, {})
		dog.on_tool_execution_start(1, tool, "duplicate", {})
		dog.advance_animation(0.72)
		assert(dog.bubble.cue == samples[tool])
		assert(dog.accents.paper.visible == (tool == EditTool.NAME))
		assert(dog.accents.reading.visible == (tool in [ReadTool.NAME, ReadImageTool.NAME]))
		if dog.accents.reading.visible:
			assert(dog.accents.print_ink.get_shader_parameter("photo") == (tool == ReadImageTool.NAME))
		if tool == ReadTool.NAME:
			read_pitch = dog.motion.frame.look.x
		if tool == GrepTool.NAME:
			assert(dog.motion.frame.look.x > read_pitch + 0.12)
		if tool == EditTool.NAME:
			assert(dog.accents.dust.visible_instance_count == 0)
		dog.on_tool_execution_end(1, tool, tool, AgentToolResult.ok("ok"))
		dog.advance_animation(0.36)
		assert(dog.bubble.cue == "ok" and not dog.accents.paper.visible)
		assert(not dog.accents.reading.visible)
		if tool == EditTool.NAME:
			assert(dog.story.cue == Shiba3D.Story.Cue.STAMP)
		elif tool in [GrepTool.NAME, WebSearchTool.NAME]:
			assert(dog.story.cue == Shiba3D.Story.Cue.FOUND)
	assert(dog.director.calls == samples.size())
	dog.free()
	pass


## A turn or an inspection stop must not restart the page entrance or
## run the sheet through the floor or either of the moving front pads.
static func shiba_page_travel_test() -> void:
	for tool: String in [ReadTool.NAME, ReadImageTool.NAME]:
		var dog := create_dog()
		dog.navigation.rng.seed = 421
		dog.advance_animation(1.4)
		dog.on_tool_execution_start(1, tool, tool, {})
		var page := dog.accents.reading
		var vertices: PackedVector3Array = page.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var walking := false
		var stopped := false
		for i in 300:
			dog.advance_animation(1.0/30)
			walking = walking or dog.motion.action == Action.WALK
			stopped = stopped or dog.motion.action == Action.STAND
			assert(page.visible and is_equal_approx(dog.motion.page_time, (i+1)/30.0))
			if i >= 9:
				assert(page.scale.x > 0.85)
			var left := dog.actor.paws[0].transform.affine_inverse()
			var right := dog.actor.paws[1].transform.affine_inverse()
			for vertex in vertices:
				var point := page.transform*vertex
				assert(point.y > 0.0)
				assert((left*point).length_squared() > 1.0 and (right*point).length_squared() > 1.0)
		assert(walking and stopped)
		dog.on_tool_execution_end(1, tool, tool, AgentToolResult.ok("ok"))
		dog.advance_animation(0.1)
		assert(not page.visible)
		dog.free()
	pass


## Reflow the same live job. A tick must not shift the label, and a
## compact icon must expand into the current title and time on resize.
static func shiba_caption_resize_test() -> void:
	var words := Translation.new()
	words.locale = TranslationServer.get_locale()
	words.add_message("agent.visuals.shiba.command", "Running")
	TranslationServer.add_translation(words)
	var dog := create_dog()
	dog.on_tool_execution_start(1, "run", BashTool.NAME, {})
	dog.advance_animation(5.1)
	var badge := dog.bubble
	var full := badge.bounds.size
	assert(not badge.title.is_empty() and badge.timer == "00:05")
	dog.advance_animation(1.0)
	assert(badge.timer == "00:06" and badge.bounds.size == full)
	for edge: int in [80, 152, 160, 224, 576]:
		dog.size = Vector2.ONE*(edge + 2*Margin.ma_4)
		dog.advance_animation(1.0/30)
		var card := Rect2(dog.screen.position + badge.bounds.position, badge.bounds.size)
		assert(Rect2(Vector2.ZERO, dog.size).grow(-2.0).encloses(card))
		assert(badge.title.is_empty() == (edge < badge.COMPACT_EDGE))
	assert(badge.bounds.size == full and badge.timer == "00:06")
	dog.free()
	TranslationServer.remove_translation(words)
	pass


static func shiba_retry_and_parallel_test() -> void:
	var dog := create_dog()
	dog.on_tool_execution_start(1, "a", BashTool.NAME, {})
	dog.advance_animation(5.1)
	assert(dog.bubble.detail == "00:05")
	dog.on_tool_execution_start(2, "a", ReadTool.NAME, {})
	dog.advance_animation(0.7)
	assert(dog.bubble.cue == "parallel" and dog.bubble.detail == "2")
	dog.on_session_detached(2)
	dog.advance_animation(0.3)
	assert(dog.bubble.cue == "command" and dog.bubble.detail == "00:06")
	dog.on_tool_execution_end(1, "a", BashTool.NAME, AgentToolResult.error("failed"))
	dog.advance_animation(0.16)
	assert(dog.bubble.cue == "oops")
	dog.on_tool_execution_start(1, "b", BashTool.NAME, {})
	dog.advance_animation(0.75)
	assert(dog.bubble.cue == "retry" and dog.motion.action == Action.RUN)
	dog.on_tool_execution_end(1, "b", BashTool.NAME, AgentToolResult.ok("ok"))
	dog.advance_animation(0.2)
	assert(dog.bubble.cue == "fixed" and dog.motion.action == Action.JUMP)
	dog.free()
	pass


## A turn boundary immediately before a retry should not flash a
## thinking sticker. A genuine pause should still show it.
static func shiba_tool_gap_test() -> void:
	var dog := create_dog()
	dog.advance_animation(1.2)
	dog.on_tool_execution_start(1, "a", EditTool.NAME, {})
	dog.advance_animation(0.8)
	dog.on_tool_execution_end(1, "a", EditTool.NAME, AgentToolResult.error("failed"))
	dog.on_turn_end(1)
	dog.on_turn_start(1)
	for i in 48:
		dog.advance_animation(1.0/60)
		assert(dog.bubble.cue == "oops")
	assert(dog.motion.action == Action.THINK)
	dog.on_tool_execution_start(1, "b", EditTool.NAME, {})
	dog.advance_animation(1.0/60)
	assert(dog.bubble.cue == "retry")
	dog.advance_animation(0.7)
	dog.on_tool_execution_end(1, "b", EditTool.NAME, AgentToolResult.ok("ok"))
	for i in 78:
		dog.advance_animation(1.0/60)
		assert(dog.bubble.cue == "fixed" and dog.bubble.below)
	dog.advance_animation(0.32)
	assert(dog.bubble.cue == "think" and not dog.bubble.below)
	dog.free()
	pass


static func shiba_pointer_gaze_leads_head_test() -> void:
	var dog := create_dog()
	dog.advance_animation(1.3)
	dog.director.activity(Action.SIT)
	dog.advance_animation(0.45)
	var aim := dog.face*dog.screen.size
	dog.observe_pointer(Vector2.ZERO, 0.02)
	dog.observe_pointer(aim + Vector2(0.19, 0.0)*dog.screen.size, 0.07)
	dog.advance_animation(0.07)
	assert(dog.motion.frame.glance.x > 0.035)
	assert(dog.motion.frame.look.is_zero_approx() and is_zero_approx(dog.report_until))
	assert(dog.actor.idle.flick_ear == 1)
	dog.observe_pointer(aim + Vector2(0.19, 0.0)*dog.screen.size, 0.35)
	dog.advance_animation(0.35)
	assert(dog.motion.frame.look.y > 0.3 and dog.report_until > dog.elapsed)
	var edge := (dog.face + Vector2(0.28, 0.0))*dog.screen.size
	dog.observe_pointer(edge, 0.1)
	assert(dog.hover > dog.HOVER_SECONDS)
	dog.observe_pointer(Vector2.ZERO, 0.12)
	dog.observe_pointer(edge, 0.1)
	assert(is_zero_approx(dog.hover))
	dog.free()
	pass


static func shiba_progress_hover_test() -> void:
	var dog := create_dog()
	dog.on_tool_execution_start(1, "a", ReadTool.NAME, {})
	dog.advance_animation(0.7)
	assert(dog.bubble.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var parked := dog.screen.position + dog.face*dog.screen.size
	for i in 30:
		dog.observe_pointer(parked - dog.screen.position, 1.0/60)
		dog.advance_animation(1.0/60)
	assert(dog.bubble.cue == "read" and is_zero_approx(dog.motion.attention))
	for i in 40:
		dog.observe_pointer(dog.face*dog.screen.size, 1.0/60)
		dog.advance_animation(1.0/60)
	assert(dog.bubble.cue == "progress" and dog.bubble.counts == Vector2i(1,1))
	assert(dog.motion.action == Action.WALK and dog.motion.age > 1.3)
	dog.observe_pointer(Vector2.ZERO, 0.45)
	dog.advance_animation(1.5)
	assert(dog.bubble.cue == "read" and is_zero_approx(dog.motion.attention))
	dog.on_agent_start(2)
	dog.on_turn_start(2)
	dog.advance_animation(Shiba3D.Director.SLEEP_AFTER)
	dog.advance_animation(1.0)
	assert(dog.motion.frame.asleep == 1.0)
	assert(dog.actor.face.eye_open.x < 0.25)
	dog.observe_pointer(Vector2.ZERO, 0.05)
	dog.observe_pointer(dog.face*dog.screen.size, 0.5)
	dog.advance_animation(0.5)
	assert(dog.bubble.counts == Vector2i(1,0) and dog.motion.frame.asleep < 0.1)
	assert(dog.actor.face.eye_open == Vector2.ONE and dog.actor.face.eye_size > 1.0)
	dog.observe_pointer(Vector2.ZERO, 0.5)
	dog.advance_animation(1.5)
	assert(not dog.bubble.visible and dog.motion.frame.asleep == 1.0)
	assert(dog.actor.face.eye_open.x < 0.25)
	dog.free()
	pass


## Exercise the same local mouse projection as the overlay. A click on
## the dog's face must still reach the chat control underneath it.
static func shiba_pointer_input_test() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1024, 720)
	(Engine.get_main_loop() as SceneTree).root.add_child(view)
	var button := Button.new()
	button.size = view.size
	view.add_child(button)
	var dog := create_dog(view)
	dog._process(1.2)
	var move := InputEventMouseMotion.new()
	move.position = dog.screen.position + dog.face*dog.screen.size
	view.push_input(move, true)
	for i in 27:
		dog._process(1.0/60)
	assert(dog.bubble.cue == "progress")
	var click := InputEventMouseButton.new()
	click.position = move.position
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	view.push_input(click, true)
	assert(button.button_pressed)
	click.pressed = false
	view.push_input(click, true)
	assert(not button.button_pressed)
	view.free()
	pass


static func shiba_queue_withdrawal_test() -> void:
	var dog := create_dog()
	dog.advance_animation(1.5)
	dog.director.queue_changed(1, 1)
	dog.advance_animation(0.2)
	assert(dog.bubble.cue == "think")
	dog.director.queue_changed(1, 2)
	dog.advance_animation(0.42)
	assert(dog.bubble.cue == "queued" and dog.bubble.detail == "2")
	var paw := dog.actor.paws[1].position
	dog.director.queue_changed(1, 3)
	dog.advance_animation(1.0/60)
	assert(dog.bubble.detail == "3" and dog.actor.paws[1].position.distance_to(paw) < 0.04)
	dog.director.queue_changed(1, 0)
	dog.advance_animation(1.0/60)
	assert(dog.bubble.cue == "think" and dog.actor.paws[1].position.y > 0.5)
	dog.free()
	pass


## A final diff can arrive after a long quiet period while the paws are
## still extended. Keep the envelope above the floor and clear of the pads.
static func shiba_delivery_test() -> void:
	var dog := create_dog()
	var report := ChatEntry.new(ChatEntry.KIND_GIT_DIFF, ChatEntry.TITLE_GIT_DIFF, "a.gd\t1\t3\nb.gd\t7\t2\n")
	dog.advance_animation(Shiba3D.Director.SLEEP_AFTER)
	dog.advance_animation(1.0)
	dog.on_chat_entry_add(1, report)
	dog.on_agent_end(1, "")
	var vertices: PackedVector3Array = dog.letter.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var pushed := false
	for i in ceili(Motion.DELIVERY_SECONDS*60):
		dog.advance_animation(1.0/60)
		assert(dog.motion.action == Action.DELIVER and dog.bubble.cue == "deliver")
		assert(dog.bubble.detail == "2")
		if dog.motion.age >= 0.84 and dog.motion.age <= Motion.SET_DOWN:
			assert(dog.motion.frame.grip == 1.0)
			assert(dog.letter.visible and dog.letter.position.is_equal_approx(dog.actor.head.transform*Shiba3D.Letter.BITE))
		if dog.motion.age >= Motion.SET_DOWN+0.43:
			assert(dog.letter.visible and is_zero_approx(dog.motion.frame.grip))
			assert(dog.letter.position.y < 0.06)
			if dog.letter.position.z >= 1.12:
				pushed = true
		if not dog.letter.visible:
			continue
		var left := dog.actor.paws[0].transform.affine_inverse()
		var right := dog.actor.paws[1].transform.affine_inverse()
		for vertex in vertices:
			vertex.z -= 0.13*vertex.x*vertex.x
			var point := dog.letter.transform*vertex
			assert(point.y > 0.0 and Vector2(point.x,point.z).length() < 1.80)
			assert((left*point).length() > 1.0 and (right*point).length() > 1.0)
	assert(pushed and is_zero_approx(dog.motion.frame.stand))
	dog.on_agent_start(2)
	dog.on_turn_start(2)
	dog.advance_animation(0.1)
	assert(not dog.letter.visible and dog.director.diffs.is_empty() and dog.director.delivered_files == 0)
	dog.on_chat_entry_add(2, report)
	dog.on_agent_end(2, "failed")
	dog.advance_animation(0.5)
	assert(not dog.letter.visible and dog.bubble.cue == "error" and dog.bubble.detail.is_empty())
	dog.free()
	pass
