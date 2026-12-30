class_name VisualLayer
extends CanvasLayer

## All active sessions share one effect. VisualLayer forwards events
## from the first active run until the last one stops.
##
## Lay out effects once when shown. Keep that layout for the run, even if the window
## changes size or a parent is hidden and shown. Override VisualEffect.on_resized only for
## size-dependent updates that preserve the running animation.

var current_effect: VisualEffect
var run_id := 0
var finishing := false


func _ready() -> void:
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.session_stop.connect(on_session_stop)
	AgentEvents.events.session_queue_changed.connect(on_session_queue_changed)
	AgentEvents.events.turn_start.connect(on_turn_start)
	AgentEvents.events.turn_end.connect(on_turn_end)
	AgentEvents.events.message_update.connect(on_message_update)
	AgentEvents.events.message_complete.connect(on_message_complete)
	AgentEvents.events.tool_execution_start.connect(on_tool_execution_start)
	AgentEvents.events.tool_execution_end.connect(on_tool_execution_end)
	AgentEvents.events.chat_entry_add.connect(on_chat_entry_add)
	pass


func on_agent_start(session_id: int) -> void:
	ChatEntryCursor.remove_session(session_id)
	var effect := prepare_effect()
	# A visible effect already represents another active run. Its later events are still
	# forwarded below, but it is deliberately not reset for each concurrent session.
	if effect == null or (effect.visible and not finishing):
		return
	# A queued run may start during the last run's completion animation or fade.
	run_id += 1
	finishing = false
	effect.on_agent_start(session_id)
	effect.set_visual_visible(true, not effect.visible)
	pass


func prepare_effect() -> VisualEffect:
	if current_effect != null:
		if current_effect.visible:
			return current_effect
		current_effect.queue_free()
		current_effect = null
	var visual_type := AgentSetting.get_visual_type() as Visuals.Type
	var effect := Visuals.create(visual_type)
	if effect == null and visual_type != Visuals.Type.NONE:
		effect = Visuals.create(Visuals.Type.RANDOM)
	if effect == null:
		return null
	current_effect = effect
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return current_effect


func on_session_stop(session_id: int, error_message: String) -> void:
	ChatEntryCursor.remove_session(session_id)
	var effect := current_effect
	if not is_instance_valid(effect):
		return
	if RuntimeManager.has_running_sessions():
		effect.on_session_detached(session_id)
		return
	var completed_run := run_id
	finishing = true
	# Some effects play a completion animation before the final fade.
	@warning_ignore("redundant_await")
	await effect.on_agent_end(session_id, error_message)
	if completed_run != run_id or RuntimeManager.has_running_sessions() or not is_instance_valid(effect):
		return
	effect.set_visual_visible(false, true)
	pass


func on_session_queue_changed(session_id: int) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_session_queue_changed(session_id)
	pass


func on_turn_start(session_id: int) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_turn_start(session_id)
	pass


func on_turn_end(session_id: int, _turn: int) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_turn_end(session_id)
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_message_update(session_id, chunk, stream_kind)
	pass


func on_message_complete(session_id: int, usage: OpenAiUsage) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_message_complete(session_id, usage)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, args: Dictionary[String, Variant]) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_tool_execution_start(session_id, tool_call_id, tool_name, args)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_tool_execution_end(session_id, tool_call_id, tool_name, agent_tool_result)
	pass


func on_chat_entry_add(session_id: int, entry: ChatEntry) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_chat_entry_add(session_id, entry)
	pass


func get_running_effect(session_id: int) -> VisualEffect:
	if not RuntimeManager.is_running(session_id):
		return null
	var effect := current_effect
	return effect if effect != null and effect.visible else null
