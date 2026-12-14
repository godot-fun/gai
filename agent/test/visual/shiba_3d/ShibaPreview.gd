extends Control

## Drag or A/D to orbit, Space plays the cheek blush, R resets the view.
## Use 1–9 to play a motion, 0 to sit, or P to start/stop the full tour.
## I plays an isolated Agent interaction demo. Hover over the head for progress.
## T replays just the greeting, a sustained thought and the first reply.
## E / Shift+E step through facial expressions. Press 0 to return to idle.
## B / Shift+B cycle the family in place. Use --shiba-member followed by
## red, black, cream or puppy to rehearse or capture a specific character.
## M toggles the micro-motion tour. The regular idle reacts to the pointer.
## F plays the feedback poses. Press 3 for the double jump on its own.
## C shows how to interact without clicking. Stroke the forehead back and
## forth, pause on the nose or hold over a front paw and follow it up.
## L or --demo-shiba-life plays the complete companion rehearsal.
## H or --demo-shiba-edges visits the window edges and settles in a corner.
## V plays one visit. Subsequent visits cycle through the three gestures.
## --demo-shiba-pair plays the first. Use --capture-shiba <dir> --pair to capture all three.
## K or --demo-shiba-interface rehearses the composer and pointer. Capture with --interface.
## --capture-shiba <absolute directory> --edges saves the clipped poses.
## --capture-shiba <absolute directory> --life saves transparent key poses.
const LifeTour := preload("ShibaLifeTour.gd")
const EdgeTour := preload("ShibaEdgeTour.gd")
const PairTour := preload("ShibaPairTour.gd")
const InterfaceTour := preload("ShibaInterfaceTour.gd")
const CompanionTour := preload("ShibaCompanionTour.gd")
const Action := Shiba3D.Action
const Emotion := Shiba3D.Motion.Emotion
const Idle := Shiba3D.Idle
const Gesture := Idle.Gesture
const Member := Shiba3D.Member
const KEYS := [
	Action.SIT, Action.WALK, Action.RUN, Action.JUMP, Action.ROLL,
	Action.DIG, Action.CHASE, Action.LIE, Action.SLEEP, Action.STAND,
]
const TOUR := [
	[Action.THINK, 1.5], [Action.WALK, 3.0], [Action.RUN, 4.6],
	[Action.JUMP, Shiba3D.Motion.CHEER_SECONDS], [Action.ROLL, Shiba3D.Motion.ROLL_SECONDS],
	[Action.DIG, 2.2], [Action.CHASE, Shiba3D.Motion.CHASE_SECONDS],
	[Action.WAIT, Shiba3D.Motion.WAIT_SECONDS], [Action.LIE, 1.5], [Action.SLEEP, 3.6], [Action.STAND, 1.2],
	[Action.SPEAK, 1.6], [Action.NOD, 0.6], [Action.ALERT, 0.7], [Action.SAD, 1.35],
	[Action.DELIVER, Shiba3D.Motion.DELIVERY_SECONDS],
]
const FEEDBACK := [
	[Action.WAIT, Shiba3D.Motion.WAIT_SECONDS], [Action.DIG, 1.04], [Action.ALERT, 0.85],
	[Action.DIG, 1.04], [Action.NOD, 0.65], [Action.SPEAK, 0.87],
	[Action.JUMP, Shiba3D.Motion.CHEER_SECONDS], [Action.THINK, 1.1], [Action.SAD, 1.55],
]
var dog := Shiba3D.new()
var clips := TOUR
var index := -1
var idle_tour := false
var expression_index := -1
var original_title: String
var remaining := 0.0
var replay: Tween
var guide: CompanionTour
var life: LifeTour
var edges: EdgeTour
var pair: PairTour
var next_visit := 0
var interface_tour: InterfaceTour


func _ready() -> void:
	set_process(false)
	var args := OS.get_cmdline_user_args()
	var option := args.find("--shiba-member")
	if option >= 0:
		var member := args[option+1].to_upper() if option+1 < args.size() else ""
		if not Member.has(member):
			push_error("Unknown Shiba member. Choose from " + str(Member.keys()))
			dog.free()
			gdf.shutdown(1)
			return
		dog.motion.profile = Shiba3D.Profile.new(Member[member])
	var capture := args.find("--capture-shiba")
	if capture >= 0:
		if capture + 1 >= args.size() or not args[capture + 1].is_absolute_path():
			push_error("Supply an absolute output directory after --capture-shiba")
			dog.free()
			gdf.shutdown(1)
			return
		set_process_input(false)
		if "--life" in args or "--edges" in args or "--pair" in args or "--interface" in args:
			prepare_locale()
		var ok := await preload("ShibaCapture.gd").run(self, dog, args[capture + 1])
		gdf.shutdown(0 if ok else 1)
		return
	dog.preview = true
	original_title = get_window().title
	add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().process_frame
	dog.set_visual_visible(true, false)
	if "--demo-shiba-interface" in args:
		toggle_interface()
	elif "--demo-shiba-pair" in args:
		toggle_pair()
	elif "--demo-shiba-edges" in args:
		toggle_edges()
	elif "--demo-shiba-life" in args:
		toggle_life()
	elif "--demo-shiba-companion" in args:
		toggle_companion()
	elif "--demo-shiba-idle" in args:
		play_idle()
	elif "--demo-shiba-feedback" in args:
		toggle_tour(FEEDBACK)
	elif "--demo-shiba-dialogue" in args:
		play_interactions(true)
	elif "--demo-shiba-agent" in args:
		play_interactions()
	elif "--demo-shiba" in args:
		next_clip()
	pass


func _process(delta: float) -> void:
	if interface_tour != null:
		interface_tour.advance(dog, delta)
		if interface_tour.time >= InterfaceTour.DURATION:
			select_motion(Action.SIT)
		return
	if pair != null:
		if pair.advance(dog, delta):
			select_motion(Action.SIT)
		return
	if edges != null:
		edges.advance(dog, delta)
		if edges.time >= EdgeTour.DURATION:
			select_motion(Action.SIT)
		return
	if life != null:
		life.advance(dog, delta)
		if life.time >= LifeTour.DURATION:
			select_motion(Action.SIT)
		return
	if guide != null:
		guide.advance(dog, delta)
		if guide.time >= CompanionTour.DURATION:
			select_motion(Action.SIT)
		return
	remaining -= delta
	if remaining <= 0.0:
		next_clip()
	pass


func toggle_interface() -> void:
	var stop := interface_tour != null
	select_motion(Action.SIT)
	if not stop:
		prepare_locale()
		dog.set_process(false)
		interface_tour = InterfaceTour.new()
		get_window().title = original_title + " · SHIBA INTERFACE"
		set_process(true)
	pass


func toggle_pair() -> void:
	var stop := pair != null
	select_motion(Action.SIT)
	if not stop:
		prepare_locale()
		dog.set_process(false)
		pair = PairTour.new()
		pair.start(dog, Shiba3D.Pair.GAMES[next_visit])
		next_visit = (next_visit+1) % Shiba3D.Pair.GAMES.size()
		get_window().title = original_title + " · SHIBA VISIT"
		set_process(true)
	pass


func toggle_edges() -> void:
	var stop := edges != null
	select_motion(Action.SIT)
	if not stop:
		prepare_locale()
		dog.set_process(false)
		edges = EdgeTour.new()
		get_window().title = original_title + " · SHIBA EDGES"
		set_process(true)
	pass


func toggle_life() -> void:
	var stop := life != null
	select_motion(Action.SIT)
	if not stop:
		prepare_locale()
		dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
		dog.set_process(false)
		life = LifeTour.new()
		get_window().title = original_title + " · SHIBA LIFE"
		set_process(true)
	pass


func toggle_companion() -> void:
	var stop := guide != null
	select_motion(Action.SIT)
	if stop:
		return
	dog.set_process(false)
	dog.expression_until = 0.0
	dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
	dog.actor.idle.reset(421)
	guide = CompanionTour.new()
	dog.screen.add_child(guide)
	get_window().title = original_title + " · COMPANION"
	set_process(true)
	pass


func toggle_tour(tour: Array) -> void:
	var stop := index >= 0 and not idle_tour and clips == tour
	select_motion(Action.SIT)
	if not stop:
		clips = tour
		next_clip()
	pass


func next_clip() -> void:
	index += 1
	if idle_tour:
		next_gesture()
		return
	if index >= clips.size():
		select_motion(Action.SIT)
		return
	var action: Action = clips[index][0]
	play_motion(action)
	remaining = clips[index][1]
	get_window().title = original_title + " · " + Action.keys()[action]
	set_process(true)
	pass


func play_idle() -> void:
	select_motion(Action.SIT)
	dog.expression_until = 0.0
	dog.motion.attention = 0.0
	dog.motion.eye_attention = 0.0
	dog.actor.idle.automatic = false
	idle_tour = true
	next_clip()
	set_process(true)
	pass


func next_gesture() -> void:
	if index >= Gesture.size():
		select_motion(Action.SIT)
		return
	var idle := dog.actor.idle
	var gesture: Gesture = Gesture.values()[index]
	if gesture == Gesture.NONE:
		idle.play(Gesture.NONE)
		idle.blink_at = idle.clock + 0.54
		idle.twice = true
		idle.flick_at = idle.clock + 1.14
		idle.flick_ear = 1
		remaining = 1.87
		get_window().title = original_title + " · BLINK"
		return
	var delay := 0.18
	if gesture == Gesture.STRETCH:
		dog.motion.play(Action.LIE)
		delay = 0.92
	idle.play(gesture, -1.0 if gesture == Gesture.GLANCE else 1.0)
	idle.started += delay
	remaining = delay + Idle.DURATION[gesture] + 0.31
	get_window().title = original_title + " · " + Gesture.keys()[index]
	pass


func select_motion(next: Action) -> void:
	set_process(false)
	if interface_tour != null:
		interface_tour.stop(dog)
		interface_tour = null
	if pair != null:
		pair.stop(dog)
		pair = null
	if edges != null:
		edges.stop(dog)
		edges = null
	if life != null:
		life.stop(dog)
		life = null
	if guide != null:
		guide.queue_free()
		guide = null
		dog.set_process(dog.screen.visible)
	dog.reset_pointer()
	index = -1
	clips = TOUR
	get_window().title = original_title
	if idle_tour:
		idle_tour = false
		dog.actor.idle = Idle.new()
	if expression_index >= 0:
		expression_index = -1
		dog.motion.neutral = Shiba3D.Motion.Pose.new()
	if replay != null:
		replay.kill()
		replay = null
		dog.director.stop()
		dog.motion.reset_speech()
		dog.expression_until = 0.0
	play_motion(next)
	pass


func play_motion(action: Action) -> void:
	if action == Action.JUMP:
		dog.motion.cheer()
	else:
		dog.motion.play(action, true)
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


func prepare_locale() -> void:
	if not TranslationServer.has_translation_for_locale(TranslationServer.get_locale(), true):
		var lang := I18n.get_locale().get_slice("_", 0)
		var config: I18nHelper.LocaleConfig = I18nHelper.LOCALE_PATHS.get(lang, I18nHelper.LOCALE_PATHS[I18n.EN])
		var locale := LocaleData.parse_json_file(config.locale_path)
		TranslationServer.add_translation(I18n.create_translation(locale))
		TranslationServer.set_locale(locale.locale)
	pass


## Dispatch only to this dog. No runtime, persisted sessions, model or tools.
func play_interactions(dialogue: bool = false) -> void:
	select_motion(Action.SIT)
	const SESSION := -31009
	prepare_locale()
	dog.on_agent_start(SESSION)
	dog.on_turn_start(SESSION)
	dog.director.queue_changed(SESSION, 0)
	replay = create_tween()
	if dialogue:
		get_window().title = original_title + " · DIALOGUE"
		for i in 4:
			replay.tween_callback(dog.on_message_update.bind(SESSION, "…", OpenAiClient.STREAM_KIND_REASONING))
			replay.tween_interval(0.99)
		for i in 10:
			replay.tween_callback(dog.on_message_update.bind(SESSION, "." if i == 9 else "hi", OpenAiClient.STREAM_KIND_CONTENT))
			replay.tween_interval(0.16)
		replay.tween_interval(0.36)
		replay.tween_callback(dog.on_turn_end.bind(SESSION))
		replay.tween_interval(0.55)
		replay.tween_callback(select_motion.bind(Action.SIT))
		return
	replay.tween_interval(1.85)
	var tools := [GrepTool.NAME, ReadTool.NAME, ReadImageTool.NAME, EditTool.NAME, EditTool.NAME, BashTool.NAME]
	var failed_edit := false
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
		var result := AgentToolResult.ok("ok")
		if tool == EditTool.NAME and not failed_edit:
			failed_edit = true
			result = AgentToolResult.error("retry")
		replay.tween_callback(dog.on_tool_execution_end.bind(SESSION, str(i), tool, result))
		replay.tween_callback(dog.on_turn_end.bind(SESSION))
		replay.tween_callback(dog.on_turn_start.bind(SESSION))
		replay.tween_interval(1.3 if tool == EditTool.NAME and not result.is_error else 0.8)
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
	var guided := guide != null or edges != null or pair != null or interface_tour != null
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if guided:
			select_motion(Action.SIT)
		dog.actor.rotation.y += event.relative.x*0.012
	if event is InputEventKey and event.pressed and not event.echo:
		if guided and event.keycode in [KEY_A, KEY_D, KEY_R, KEY_SPACE]:
			select_motion(Action.SIT)
		if event.keycode >= KEY_0 and event.keycode <= KEY_9:
			select_motion(KEYS[event.keycode - KEY_0])
		match event.keycode:
			KEY_B:
				if pair != null or interface_tour != null:
					select_motion(Action.SIT)
				var next := posmod(dog.motion.profile.member + (-1 if event.shift_pressed else 1), Member.size())
				dog.motion.profile = Shiba3D.Profile.new(Member.values()[next])
				dog.actor.apply_profile(dog.motion.profile)
				get_window().title = original_title + " · " + Member.keys()[next]
			KEY_H:
				toggle_edges()
			KEY_V:
				toggle_pair()
			KEY_K:
				toggle_interface()
			KEY_L:
				toggle_life()
			KEY_C:
				toggle_companion()
			KEY_M:
				if idle_tour:
					select_motion(Action.SIT)
				else:
					play_idle()
			KEY_E:
				step_expression(-1 if event.shift_pressed else 1)
			KEY_I, KEY_T:
				if replay == null:
					play_interactions(event.keycode == KEY_T)
				else:
					select_motion(Action.SIT)
			KEY_F:
				toggle_tour(FEEDBACK)
			KEY_P:
				toggle_tour(TOUR)
			KEY_SPACE:
				dog.play_expression()
			KEY_R:
				dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
			KEY_A, KEY_D:
				dog.actor.rotation.y += PI/4 if event.keycode == KEY_D else -PI/4
	pass
