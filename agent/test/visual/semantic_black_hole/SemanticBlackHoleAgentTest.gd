extends Node

## Replay concurrent sessions through VisualControl, without opening a chat or running tools.
const FIRST := -78431
const SECOND := -78432
const EXTERNAL := "mcp__demo__search_with_a_very_long_localized_name_and_additional_parameters"

var bridge := VisualControl.new()
var viewport: SubViewport
var events := AgentEvents.events


func _ready() -> void:
	viewport = SimulateAgent.create_visual_viewport(self, Vector2i(960, 540))
	viewport.add_child(bridge)
	var saved_type := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.SEMANTIC_BLACK_HOLE)
	var failure := await run_scenario()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, saved_type)
	RuntimeManager.remove_runtime(FIRST)
	RuntimeManager.remove_runtime(SECOND)
	if not failure.is_empty():
		Log.error("Semantic Black Hole failed at {}", failure)
		gdf.shutdown(1)
		return
	gdf.events.test_passed.emit()
	pass


func start_session(id: int) -> void:
	RuntimeManager.get_or_create_runtime(id)
	events.agent_start.emit(id)
	events.turn_start.emit(id)
	pass


func stop_session(id: int) -> void:
	RuntimeManager.remove_runtime(id)
	events.session_stop.emit(id, "")
	pass


func run_scenario() -> String:
	start_session(FIRST)
	var effect := bridge.current_effect as SemanticBlackHole
	if effect == null or not effect.visible:
		return "selection"
	var stage := effect.field.stage
	var args: Dictionary[String, Variant] = {}
	events.message_update.emit(FIRST, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	events.tool_execution_start.emit(FIRST, "id", ReadTool.NAME, args)
	await get_tree().process_frame
	await get_tree().process_frame
	if effect.age <= 0.0 or stage.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		return "first draw"
	# Step the effect clock directly to keep tests independent of GPU frame times.
	effect.set_process(false)
	effect.advance_motion(1.6)
	start_session(SECOND)
	events.tool_execution_start.emit(SECOND, "id", EXTERNAL, args)
	stop_session(FIRST)
	if effect.focus == null or effect.focus.session != SECOND or effect.active_calls.size() != 1:
		return "concurrent session handover"
	for bounds: Vector2 in [Vector2(320, 240), Vector2(420, 800), Vector2(1280, 720)]:
		viewport.size = Vector2i(bounds)
		effect.advance_motion(0.1)
		await get_tree().process_frame
		if stage.size != Vector2i(bounds) or effect.size != bounds:
			return "viewport resize %s" % bounds
		var badge := effect.tool_badge.get_rect()
		var gate := bounds * 0.5 + effect.gate_position(effect.wormhole_angle) * minf(bounds.x, bounds.y)
		if not Rect2(Vector2.ZERO, bounds).encloses(badge) or badge.has_point(gate):
			return "caption bounds %s" % bounds
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not has_disk(stage.get_texture().get_image()):
			return "disk emission or shadow"
	var badge_before := effect.tool_badge.get_rect()
	events.tool_execution_end.emit(SECOND, "id", EXTERNAL, AgentToolResult.ok("done"))
	effect.advance_motion(0.43)
	stop_session(SECOND)
	await get_tree().process_frame
	if effect.completing or not effect.has_pending_result() or effect.tool_badge.get_rect() != badge_before:
		return "packet hold"
	start_session(FIRST)
	await get_tree().process_frame
	if effect.completing or effect.has_pending_result() or effect.focus != null:
		return "restart during return"
	stop_session(FIRST)
	effect.advance_motion(0.8)
	if not effect.completing or effect.completion <= 0.0:
		return "contraction"
	start_session(SECOND)
	await get_tree().process_frame
	if bridge.current_effect != effect or effect.completing or not effect.visible or effect.completion != 0.0:
		return "restart during contraction"
	events.tool_execution_start.emit(SECOND, "instant", ReadTool.NAME, args)
	events.tool_execution_end.emit(SECOND, "instant", ReadTool.NAME, AgentToolResult.ok("done"))
	stop_session(SECOND)
	effect.advance_motion(SemanticBlackHole.SUCCESS_RETURN_SECONDS)
	await get_tree().process_frame
	if effect.completing or effect.success_return < 1.0:
		return "arrival on the ring"
	effect.advance_motion(SemanticBlackHole.SUCCESS_ABSORB_SECONDS + SemanticBlackHole.RETURN_FADE_SECONDS + 0.01)
	await get_tree().process_frame
	if not effect.completing:
		return "release after absorption"
	effect.advance_motion(SemanticBlackHole.COMPLETE_SECONDS)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if stage.get_texture().get_image().get_used_rect().has_area():
			return "residual light after completion"
	await get_tree().create_timer(effect.fade_out_seconds() + 0.18).timeout
	if effect.visible or stage.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		return "suspension after fade"
	if stage.size != SemanticBlackHole.BlackHoleField.PARKED_SIZE:
		return "viewport release"
	return ""


## Check only the private stage. It should contain two luminous wings, an opaque
## dark shadow and a transparent sky far from the disk.
func has_disk(image: Image) -> bool:
	var center := image.get_size() / 2
	var shadow := image.get_pixelv(center)
	if shadow.a < 0.6 or shadow.v > 0.20 or image.get_pixel(0, 0).a > 0.05:
		return false
	var wings := Vector2i.ZERO
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			var pixel := image.get_pixel(x, y)
			if pixel.a * pixel.v > 0.4:
				if x < center.x - 100:
					wings.x += 1
				elif x > center.x + 100:
					wings.y += 1
	return wings.x > 50 and wings.y > 50
