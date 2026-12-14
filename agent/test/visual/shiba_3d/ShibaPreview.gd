extends Control

## Drag or A/D to orbit, Space plays the cheek blush, R resets the view.
## Use 1–9 to play a motion, 0 to sit, or P to start/stop the full tour.
## I plays an isolated Agent interaction demo. Hover over the head for progress.
## E / Shift+E step through facial expressions. Press 0 to return to idle.
const Action := Shiba3D.Action
const Emotion := Shiba3D.Motion.Emotion
const KEYS := [
	Action.SIT, Action.WALK, Action.RUN, Action.JUMP, Action.ROLL,
	Action.DIG, Action.CHASE, Action.LIE, Action.SLEEP, Action.STAND,
]
const TOUR := [
	[Action.THINK, 1.5], [Action.WALK, 3.0], [Action.RUN, 4.6],
	[Action.JUMP, Shiba3D.Motion.JUMP_SECONDS], [Action.ROLL, Shiba3D.Motion.ROLL_SECONDS],
	[Action.DIG, 2.2], [Action.CHASE, Shiba3D.Motion.CHASE_SECONDS],
	[Action.LIE, 1.5], [Action.SLEEP, 3.6], [Action.STAND, 1.2],
	[Action.SPEAK, 1.6], [Action.NOD, 0.6], [Action.ALERT, 0.7], [Action.SAD, 1.35],
	[Action.DELIVER, Shiba3D.Motion.DELIVERY_SECONDS],
]
var dog := Shiba3D.new()
var index := -1
var expression_index := -1
var original_title: String
var remaining := 0.0
var replay: Tween


func _ready() -> void:
	set_process(false)
	var args := OS.get_cmdline_user_args()
	var capture := args.find("--capture-shiba")
	if capture >= 0:
		if capture + 1 >= args.size() or not args[capture + 1].is_absolute_path():
			push_error("Supply an absolute output directory after --capture-shiba")
			dog.free()
			gdf.shutdown(1)
			return
		set_process_input(false)
		var ok := await preload("ShibaCapture.gd").run(self, dog, args[capture + 1])
		gdf.shutdown(0 if ok else 1)
		return
	dog.preview = true
	original_title = get_window().title
	add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().process_frame
	dog.set_visual_visible(true, false)
	if "--demo-shiba-agent" in args:
		play_interactions()
	elif "--demo-shiba" in args:
		next_clip()
	pass


func _process(delta: float) -> void:
	remaining -= delta
	if remaining <= 0.0:
		next_clip()
	pass


func next_clip() -> void:
	index += 1
	if index >= TOUR.size():
		select_motion(Action.SIT)
		return
	dog.motion.play(TOUR[index][0], true)
	remaining = TOUR[index][1]
	set_process(true)
	pass


func select_motion(next: Action) -> void:
	set_process(false)
	index = -1
	if expression_index >= 0:
		expression_index = -1
		dog.motion.neutral = Shiba3D.Motion.Pose.new()
		get_window().title = original_title
	if replay != null:
		replay.kill()
		replay = null
		dog.director.finish("stop")
		dog.director.ending = Action.SIT
		dog.motion.reset_speech()
		dog.motion.attention = 0.0
		dog.expression_until = 0.0
	dog.motion.play(next, true)
	pass


func step_expression(direction: int) -> void:
	var next := posmod(maxi(0, expression_index) + direction, Emotion.size())
	select_motion(Action.SIT)
	dog.expression_until = 0.0
	expression_index = next
	dog.motion.neutral.attentive = 1.0
	dog.motion.neutral.emote(Emotion.values()[next])
	get_window().title = original_title + " · " + Emotion.keys()[next]
	pass


## Dispatch only to this dog. No runtime, persisted sessions, model or tools.
func play_interactions() -> void:
	select_motion(Action.SIT)
	if not TranslationServer.has_translation_for_locale(TranslationServer.get_locale(), true):
		var lang := I18n.get_locale().get_slice("_", 0)
		var config: I18nHelper.LocaleConfig = I18nHelper.LOCALE_PATHS.get(lang, I18nHelper.LOCALE_PATHS[I18n.EN])
		var locale := LocaleData.parse_json_file(config.locale_path)
		TranslationServer.add_translation(I18n.create_translation(locale))
		TranslationServer.set_locale(locale.locale)
	const SESSION := -31009
	dog.on_agent_start(SESSION)
	dog.on_turn_start(SESSION)
	dog.director.queue_changed(SESSION, 0)
	replay = create_tween()
	replay.tween_interval(1.85)
	var tools := [GrepTool.NAME, ReadTool.NAME, EditTool.NAME, EditTool.NAME, BashTool.NAME]
	var args: Dictionary[String, Variant] = {}
	for i in tools.size():
		var tool: String = tools[i]
		replay.tween_callback(dog.on_message_complete.bind(SESSION, null))
		replay.tween_callback(dog.on_tool_execution_start.bind(SESSION, str(i), tool, args))
		if tool == BashTool.NAME:
			replay.tween_interval(1.1)
			replay.tween_callback(dog.director.queue_changed.bind(SESSION, 1))
			replay.tween_interval(4.9)
		else:
			replay.tween_interval(1.35)
		var result := AgentToolResult.error("retry") if i == 2 else AgentToolResult.ok("ok")
		replay.tween_callback(dog.on_tool_execution_end.bind(SESSION, str(i), tool, result))
		replay.tween_callback(dog.on_turn_end.bind(SESSION))
		replay.tween_callback(dog.on_turn_start.bind(SESSION))
		replay.tween_interval(1.3 if i == 3 else 0.8)
	for i in 14:
		replay.tween_callback(dog.on_message_update.bind(SESSION, "OK!" if i == 13 else "…", OpenAiClient.STREAM_KIND_CONTENT))
		replay.tween_interval(0.12)
	replay.tween_callback(dog.on_message_complete.bind(SESSION, null))
	var diff := ChatEntry.new(ChatEntry.KIND_GIT_DIFF, ChatEntry.TITLE_GIT_DIFF, "demo.gd\t9\t1\ndemo.tscn\t1\t0")
	replay.tween_callback(dog.on_chat_entry_add.bind(SESSION, diff))
	replay.tween_callback(dog.on_agent_end.bind(SESSION, ""))
	replay.tween_interval(Shiba3D.Motion.DELIVERY_SECONDS + 0.2)
	replay.tween_callback(select_motion.bind(Action.SIT))
	pass


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		dog.actor.rotation.y += event.relative.x*0.012
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_0 and event.keycode <= KEY_9:
			select_motion(KEYS[event.keycode - KEY_0])
		match event.keycode:
			KEY_E:
				step_expression(-1 if event.shift_pressed else 1)
			KEY_I:
				if replay == null:
					play_interactions()
				else:
					select_motion(Action.SIT)
			KEY_P:
				if index >= 0:
					select_motion(Action.SIT)
				else:
					if replay != null or expression_index >= 0:
						select_motion(Action.SIT)
					next_clip()
			KEY_SPACE:
				dog.play_expression()
			KEY_R:
				dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
			KEY_A, KEY_D:
				dog.actor.rotation.y += PI/4 if event.keycode == KEY_D else -PI/4
	pass
