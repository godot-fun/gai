extends Node

## Replay the actual AgentEvents -> VisualControl bridge with transient
## runtimes. No sessions are saved and no model or tool is invoked.
# Load the bridge before the effect aliases so standalone runs use the app's initialization order.
var bridge := VisualControl.new()
var viewport: SubViewport

const Action := Shiba3D.Action
const Kind := Shiba3D.Edge.Kind
const Member := Shiba3D.Member
const FIRST := -31001
const SECOND := -31002
const QUEUED := -31003
var dog: Shiba3D
var events := AgentEvents.events


func _ready() -> void:
	viewport = SimulateAgent.create_visual_viewport(self, Vector2i(1024, 720))
	viewport.add_child(bridge)
	await get_tree().process_frame
	var ok := await run_scenario()
	AgentSessionStore.sessions.remove(FIRST)
	for session_id: int in [FIRST, SECOND, QUEUED]:
		RuntimeManager.remove_runtime(session_id)
	if not ok:
		Log.error("Shiba Agent signal replay failed")
		return
	Log.info("Shiba Agent signal replay passed")
	gdf.events.test_passed.emit()
	pass


func start_session(id: int) -> void:
	RuntimeManager.get_or_create_runtime(id)
	# Limit the preferred visual to this synchronous dispatch, without saving.
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.SHIBA_3D)
	events.agent_start.emit(id)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	events.turn_start.emit(id)
	pass


func stop_session(id: int, message: String) -> void:
	RuntimeManager.remove_runtime(id)
	events.session_stop.emit(id, message)
	pass


func check_action(next: Action) -> bool:
	if dog == null or not dog.visible or not dog.is_processing() or dog.motion.action != next:
		Log.error("Shiba did not show {} through VisualControl", Action.keys()[next])
		return false
	return true


func run_scenario() -> bool:
	var session := AgentSession.new(FIRST)
	session.pending_messages.append("already queued")
	AgentSessionStore.sessions.put(FIRST, session)
	start_session(FIRST)
	dog = bridge.current_effect as Shiba3D
	if not check_action(Action.THINK):
		return false
	if dog.edge_act.kind != Kind.SIDE or dog.actor.ground.visible:
		Log.error("First animated arrival missed the side of the window")
		return false
	events.message_update.emit(FIRST, "a", OpenAiClient.STREAM_KIND_CONTENT)
	if not check_action(Action.SPEAK):
		return false
	events.message_complete.emit(FIRST, OpenAiUsage.new())
	var args: Dictionary[String, Variant] = {}
	events.tool_execution_start.emit(FIRST, "id", ReadTool.NAME, args)
	if not check_action(Action.WALK):
		return false
	var home := dog.patrol_rect.position.x
	await get_tree().create_timer(0.44).timeout
	if dog.edge_act.kind != Kind.NONE or dog.screen.position.x >= home or dog.screen.position.x < Margin.ma_4:
		Log.error("Shiba walk did not stay in its patrol area")
		return false
	session.pending_messages.append("another message")
	events.session_queue_changed.emit(FIRST)
	await get_tree().create_timer(0.08).timeout
	if not check_action(Action.WALK) or dog.bubble.cue != "queued" or dog.bubble.detail != "2":
		Log.error("A queued message should be acknowledged during the active tool")
		return false
	session.pending_messages.clear()
	events.session_queue_changed.emit(FIRST)
	start_session(SECOND)
	events.tool_execution_start.emit(SECOND, "id", BashTool.NAME, args)
	if dog != bridge.current_effect or not check_action(Action.RUN):
		return false
	events.chat_entry_add.emit(SECOND, ChatEntry.new(ChatEntry.KIND_GIT_DIFF))
	stop_session(SECOND, "Stop.")
	events.tool_execution_end.emit(SECOND, "id", BashTool.NAME, AgentToolResult.error("stale"))
	if not check_action(Action.WALK):
		return false
	events.tool_execution_end.emit(FIRST, "id", ReadTool.NAME, AgentToolResult.ok("ok"))
	events.turn_end.emit(FIRST, 1)
	stop_session(FIRST, "")
	if not check_action(Action.ROLL):
		return false

	# Start during the old film. The two completion timers overlap with
	# no runtimes left when the old timer fires.
	var stopped_at := dog.screen.position
	start_session(QUEUED)
	if dog.screen.position != stopped_at or dog.actor.profile.member != Member.RED:
		Log.error("Queued Shiba run moved or replaced the dog during its farewell")
		return false
	if not check_action(Action.THINK):
		return false
	await get_tree().create_timer(1.55).timeout
	stop_session(QUEUED, "connection lost")
	if not check_action(Action.SAD):
		return false
	await get_tree().create_timer(0.96).timeout
	if not check_action(Action.SAD) or dog.modulate.a < 0.99:
		Log.error("Old completion hid a newer run")
		return false

	# Start again during the fade. Its completion callback must be cancelled.
	await get_tree().create_timer(0.33).timeout
	start_session(FIRST)
	await get_tree().create_timer(0.45).timeout
	if dog != bridge.current_effect or not check_action(Action.THINK):
		return false
	stop_session(FIRST, "Stop...")
	if not check_action(Action.LIE):
		return false
	await get_tree().create_timer(1.7).timeout
	if dog.visible or dog.is_processing():
		Log.error("Finished Shiba overlay remained active")
		return false

	# A diff is emitted before the final session_stop. A later queue event
	# without a running session must not steal the delivery animation.
	start_session(FIRST)
	dog = bridge.current_effect as Shiba3D
	if dog.actor.profile.member != Member.BLACK or dog.edge_act.kind != Kind.TOP:
		Log.error("First completed visit did not hand over to the hanging black Shiba")
		return false
	await get_tree().create_timer(0.96).timeout
	if dog.screen.position.y >= 0.0 or dog.actor.ground.visible or dog.bubble.visible:
		Log.error("Top entrance did not hide the ground and caption during the hang")
		return false
	var diff := ChatEntry.new(ChatEntry.KIND_GIT_DIFF, ChatEntry.TITLE_GIT_DIFF, "test.gd\t4\t2")
	events.chat_entry_add.emit(FIRST, diff)
	stop_session(FIRST, "")
	events.session_queue_changed.emit(FIRST)
	await get_tree().create_timer(1.6).timeout
	if not check_action(Action.DELIVER) or not dog.letter.visible or dog.bubble.cue != "deliver" or dog.bubble.detail != "1":
		Log.error("Shiba missed the final Git change report")
		return false
	if dog.edge_act.kind != Kind.NONE or not is_zero_approx(dog.camera.rotation.z):
		Log.error("Delivery inherited a hanging camera")
		return false
	await get_tree().create_timer(Shiba3D.Motion.DELIVERY_SECONDS - 1.6).timeout
	if not dog.letter.visible or dog.motion.frame.grip > 0.01 or dog.letter.position.y > 0.09:
		Log.error("Shiba failed to set the envelope down")
		return false
	await get_tree().create_timer(0.8).timeout
	if dog.visible or dog.is_processing():
		Log.error("Shiba delivery did not finish")
		return false

	# A final reply and the session stop often arrive in the same frame.
	# Keep the second landing fully visible, then let the overlay fade.
	start_session(FIRST)
	dog = bridge.current_effect as Shiba3D
	if dog.actor.profile.member != Member.CREAM or dog.edge_act.kind != Kind.CLIMB:
		Log.error("Second completed visit did not hand over to the climbing cream Shiba")
		return false
	events.message_update.emit(FIRST, "done!", OpenAiClient.STREAM_KIND_CONTENT)
	events.message_complete.emit(FIRST, OpenAiUsage.new())
	stop_session(FIRST, "")
	await get_tree().create_timer(Shiba3D.Motion.CHEER_SECONDS - 0.1).timeout
	if not check_action(Action.JUMP) or not dog.motion.double_jump or dog.modulate.a < 0.99 or dog.smug > 0.0:
		Log.error("Shiba cut the final celebration short")
		return false
	await get_tree().create_timer(0.9).timeout
	if dog.visible or dog.is_processing():
		Log.error("Shiba celebration did not finish")
		return false

	start_session(FIRST)
	dog = bridge.current_effect as Shiba3D
	if not check_action(Action.THINK) or dog.actor.profile.member != Member.PUPPY or dog.display_edge >= Shiba3D.DISPLAY_EDGE:
		Log.error("Third completed visit did not hand over to the smaller puppy")
		return false
	# Exercise the invited branch regardless of the live entrance draw.
	dog.pair_after = dog.elapsed + Shiba3D.Pair.DELAY
	await get_tree().create_timer(1.05).timeout
	if dog.edge_act.kind != Kind.SIDE or Rect2(Vector2.ZERO, dog.size).encloses(dog.screen.get_rect()):
		Log.error("Puppy did not peek in from the edge")
		return false
	# Advance the quiet interval without waiting for a real tool or model.
	for tick in 255:
		dog.advance_animation(1.0/30.0)
		if dog.pair != null and dog.pair.act == Shiba3D.Pair.Act.NOSE and dog.pair.age > 0.7:
			break
	if dog.pair == null or dog.pair.partner.actor.profile.member != Member.RED or dog.pair.act != Shiba3D.Pair.Act.NOSE:
		Log.error("Puppy did not meet the red Shiba during a quiet run")
		return false
	var guest := dog.pair.partner
	events.tool_execution_start.emit(FIRST, "look", ReadImageTool.NAME, args)
	await get_tree().process_frame
	await get_tree().process_frame
	if dog.pair == null or dog.pair.act != Shiba3D.Pair.Act.LEAVE or dog.pair.partner != guest or dog.director.calls != 1 or not check_action(Action.WALK):
		Log.error("Reading an image should interrupt the duet and keep one task")
		return false
	var stage := guest.stage
	for tick in 100:
		dog.advance_animation(1.0/30.0)
	await get_tree().process_frame
	if dog.pair != null or is_instance_valid(guest) or is_instance_valid(stage) or not dog.director.running:
		Log.error("The guest should leave and release its viewport while the puppy keeps working")
		return false
	events.tool_execution_end.emit(FIRST, "look", ReadImageTool.NAME, AgentToolResult.ok("ok"))
	stop_session(FIRST, "Stop.")
	await get_tree().create_timer(1.7).timeout
	if dog.visible or dog.is_processing() or dog.pair != null or is_instance_valid(guest) or Shiba3D.Mind.completed != 3:
		Log.error("Cancelling the puppy's run should hide it without advancing the family")
		return false
	return true
