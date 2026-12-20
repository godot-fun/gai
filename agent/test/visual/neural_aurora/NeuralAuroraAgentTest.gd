extends Node

## Exercise the shared bridge with transient runtimes. No saved sessions or real tool calls.
const Score := NeuralAurora.AuroraScore
const FIRST := -53721
const SECOND := -53722

var bridge := VisualControl.new()
var events := AgentEvents.events


func _ready() -> void:
	add_child(bridge)
	bridge.size = Vector2(960, 540)
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.NEURAL_AURORA)
	var failure := await run_scenario()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	RuntimeManager.remove_runtime(FIRST)
	RuntimeManager.remove_runtime(SECOND)
	if not failure.is_empty():
		Log.error("Neural Aurora replay failed at {}", failure)
		gdf.shutdown(1)
		return
	gdf.events.test_passed.emit()
	pass


func begin(id: int) -> void:
	RuntimeManager.get_or_create_runtime(id)
	events.agent_start.emit(id)
	events.turn_start.emit(id)
	pass


func finish(id: int) -> void:
	RuntimeManager.remove_runtime(id)
	events.session_stop.emit(id, "")
	pass


func run_scenario() -> String:
	begin(FIRST)
	var effect := bridge.current_effect as NeuralAurora
	if effect == null or not effect.visible:
		return "initial selection"
	var args: Dictionary[String, Variant] = {}
	events.message_update.emit(FIRST, "thought", OpenAiClient.STREAM_KIND_REASONING)
	events.tool_execution_start.emit(FIRST, "id", ReadTool.NAME, args)
	# process_frame fires before the controller uploads the first draw.
	await get_tree().process_frame
	await get_tree().process_frame
	if effect.field.texture == null or effect.field.sheets.multimesh.visible_instance_count != 4:
		return "first comet draw"
	bridge.size = Vector2(480, 800)
	await get_tree().process_frame
	if effect.field.stage.size != Vector2i(480, 800) or effect.tool_pulse <= 0.0:
		return "portrait resize"
	if effect.field.stage.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		return "viewport inactive"
	begin(SECOND)
	var long_name := "long_running_external_tool_with_an_extra_wide_identifier"
	events.tool_execution_start.emit(SECOND, "id", long_name, args)
	events.tool_execution_end.emit(SECOND, "id", long_name, AgentToolResult.ok("done"))
	finish(FIRST)
	if bridge.current_effect != effect or effect.playing_tool.get("session") != SECOND:
		return "concurrent session handover"
	if effect.label_in_core or effect.field.caption.size.x > int(bridge.size.x):
		return "caption bounds"
	await get_tree().create_timer(NeuralAurora.MIN_TOOL_PLAY_SECONDS + 0.1).timeout
	if effect.success_pulse <= 0.0 or effect.label_opacity <= 0.0:
		return "early result hold"
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not has_emission(effect.field.stage.get_texture().get_image()):
			return "light outside the glass"
		if not effect.field.caption.get_texture().get_image().get_used_rect().has_area():
			return "rendered caption"
	# Restart while an old stop callback is draining the remaining tool queue.
	finish(SECOND)
	begin(FIRST)
	await get_tree().process_frame
	if effect.completing or not effect.playing_tool.is_empty():
		return "restart during result hold"
	var issue := await check_cycle(effect)
	if not issue.is_empty():
		return issue
	finish(FIRST)
	await get_tree().process_frame
	if not effect.completing:
		return "final contraction"
	begin(SECOND)
	await get_tree().process_frame
	if effect.completing or bridge.current_effect != effect or not effect.visible:
		return "restart during contraction"
	finish(SECOND)
	await get_tree().create_timer(NeuralAurora.COMPLETE_SECONDS + effect.fade_out_seconds() + 0.25).timeout
	if effect.visible or effect.field.stage.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		return "rendering suspended after fade"
	if effect.field.stage.size != NeuralAurora.AuroraField.PARKED_SIZE:
		return "release viewport after fade"
	return ""


## Step through three cycles with time held still during GPU readback. Finish
## halfway through the last handoff to exercise cancellation in flight.
func check_cycle(effect: NeuralAurora) -> String:
	effect.set_process(false)
	var score := effect.score
	score.begin(10158)
	var steps := Score.Form.size() * 3
	for index in steps:
		bridge.size = Vector2(960, 540) if index % 2 == 0 else Vector2(480, 800)
		effect.advance_flow(score.hold * 0.5)
		effect.set_shader_parameters()
		var patches := effect.field.surfaces.multimesh
		var visitors := effect.field.visitors
		if visitors.multimesh.visible_instance_count != Score.VISITOR_PATCHES[score.visitor]:
			return "visitor count for form %d" % int(score.current.x)
		if patches.visible_instance_count != int(score.current.w):
			return "patch count at form %d" % int(score.current.x)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var frame := effect.field.stage.get_texture().get_image()
			if not has_emission(frame):
				return "empty form %d" % int(score.current.x)
			if score.visitor != Score.Visitor.NONE:
				visitors.hide()
				await RenderingServer.frame_post_draw
				var hidden := effect.field.stage.get_texture().get_image()
				visitors.show()
				if not visible_difference(frame, hidden):
					return "empty visitor %d on form %d" % [score.visitor, int(score.current.x)]
		var duration := score.duration
		effect.advance_flow(score.hold + duration * 0.5)
		effect.set_shader_parameters()
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			if not has_emission(effect.field.stage.get_texture().get_image()):
				return "empty bridge %d" % score.gesture
		if visitors.multimesh.visible_instance_count != 0:
			return "visitor still active during handoff"
		if index == steps - 1:
			break
		effect.advance_flow(duration * 0.34)
		effect.set_shader_parameters()
		if patches.visible_instance_count != int(score.incoming.w):
			return "incoming patch count"
		if effect.field.skin.get_shader_parameter("first_patch") != int(score.current.w):
			return "incoming patch offset"
		effect.advance_flow(duration * 0.16)
	effect.set_process(true)
	return ""


## Compare two draws at the same clock position so a bright background
## cannot mask an uncompiled or invisible visitor shader.
func visible_difference(frame: Image, hidden: Image) -> bool:
	var changed := 0
	for y in range(0, frame.get_height(), 4):
		for x in range(0, frame.get_width(), 4):
			# The private texture stores straight alpha. Compare actual emitted RGB.
			var a := frame.get_pixel(x, y)
			var b := hidden.get_pixel(x, y)
			var change := a * a.a - b * b.a
			if maxf(absf(change.r), maxf(absf(change.g), absf(change.b))) > 0.047:
				changed += 1
				if changed > 16:
					return true
	return false


## Read the private stage only. A broken flow pass can still leave a bright center.
func has_emission(image: Image) -> bool:
	var center := Vector2(image.get_size()) * 0.5
	var radius := minf(center.x, center.y) * 0.44
	var lit := 0
	for y in range(0, image.get_height(), 8):
		for x in range(0, image.get_width(), 8):
			if Vector2(x, y).distance_to(center) < radius:
				continue
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.3 and pixel.v > 0.3:
				lit += 1
	return lit > 20
