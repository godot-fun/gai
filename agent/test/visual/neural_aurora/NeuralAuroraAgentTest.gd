extends Node

## Exercise the shared bridge with transient runtimes. No saved sessions or real tool calls.
const Score := preload("res://agent/views/visuals/neural_aurora/AuroraScore.gd")
const FIRST := -53721
const SECOND := -53722
const EDGE_SECONDS := 0.00000001

var bridge := VisualControl.new()
var viewport: SubViewport
var events := AgentEvents.events


func _ready() -> void:
	viewport = SimulateAgent.create_visual_viewport(self, Vector2i(960, 540))
	viewport.add_child(bridge)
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
	if effect.field.texture == null or effect.field.stage.sheets.multimesh.visible_instance_count != 4:
		return "first comet draw"
	viewport.size = Vector2i(480, 800)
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
	if effect.label_in_core or effect.field.caption.size.x > int(viewport.size.x):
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
	if effect.field.destination == null or effect.field.destination.size != NeuralAurora.AuroraField.PARKED_SIZE:
		return "release second viewport after fade"
	return ""


## Step through more than half an hour of active time with the clocks held
## during GPU readback. Finish halfway through the last handoff.
func check_cycle(effect: NeuralAurora) -> String:
	effect.set_process(false)
	var score := effect.score
	score.begin(10158)
	var steps := 240
	var seen := {}
	var doors := {}
	var echoes := {}
	var duet := false
	var shared := false
	var elapsed := 0.0
	for index in steps:
		var form := score.shot.form
		var first := not seen.has(form)
		seen[form] = true
		if first and Score.PREMIERES.has(form) and elapsed - score.arrival < Score.PREMIERES[form]:
			return "premature appearance of %s" % Score.Form.find_key(form)
		elapsed += score.hold + score.duration
		viewport.size = Vector2i(960, 540) if index % 2 == 0 else Vector2i(480, 800)
		effect.advance_flow(score.hold * 0.5)
		effect.set_shader_parameters()
		var scenery := effect.field.stage.scenery
		if effect.field.recalling != (score.recollection != null) or effect.field.dual:
			return "memory state at shot %d" % index
		var new_echo := effect.field.recalling and not echoes.has(score.echo)
		if new_echo:
			echoes[score.echo] = true
			var other := effect.field.destination
			if other == null or other.size != effect.field.stage.size or other.scenery.plan != score.recollection:
				return "missing memory at shot %d" % index
		if scenery.plan != score.shot or effect.field.stage.crossing.visible:
			return "inactive stage at shot %d" % score.serial
		if scenery.events.multimesh.visible_instance_count != scenery.EVENT_COUNTS[score.shot.weather]:
			return "weather instances at shot %d" % score.serial
		var patches := effect.field.stage.surfaces.multimesh
		var visitors := effect.field.stage.visitors
		if visitors.multimesh.visible_instance_count != score.shot.visitor_count():
			return "visitor count for form %d" % int(score.current.x)
		if patches.visible_instance_count != int(score.current.w):
			return "patch count at form %d" % int(score.current.x)
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var frame := effect.field.stage.get_texture().get_image()
			if not has_emission(frame):
				return "empty form %d" % int(score.current.x)
			if new_echo:
				for window: ShaderMaterial in effect.field.windows:
					window.set_shader_parameter(&"echo_kind", Score.Echo.NONE)
				await RenderingServer.frame_post_draw
				var alone := effect.field.stage.get_texture().get_image()
				for window: ShaderMaterial in effect.field.windows:
					window.set_shader_parameter(&"echo_kind", score.echo)
				if not visible_difference(frame, alone):
					return "memory %s missing at shot %d" % [Score.Echo.find_key(score.echo), index]
			var foreground: CanvasItem
			if first:
				if scenery.life.visible:
					foreground = scenery.life
				elif scenery.observatory.visible:
					foreground = scenery.observatory
				elif scenery.crystal.visible:
					foreground = scenery.crystal
				elif scenery.flock.visible:
					foreground = scenery.flock
				elif form in [Score.Form.TRAIN, Score.Form.GALLEON, Score.Form.AIRSHIP]:
					foreground = scenery.voyagers
				elif scenery.towns.visible:
					foreground = scenery.towns
				elif scenery.relics.visible:
					foreground = scenery.relics
				elif scenery.garden.visible:
					foreground = scenery.garden
			elif scenery.partner.visible and not duet:
				foreground = scenery.partner
				duet = true
			elif score.shot.form != score.shot.setting and scenery.towns.visible and not shared:
				foreground = scenery.towns
				shared = true
			if foreground != null:
				foreground.hide()
				await RenderingServer.frame_post_draw
				var scene_only := effect.field.stage.get_texture().get_image()
				foreground.show()
				if not visible_difference(frame, scene_only):
					return "empty foreground at shot %d for form %d" % [index, form]
			if score.visitor != Score.Visitor.NONE:
				visitors.hide()
				await RenderingServer.frame_post_draw
				var hidden := effect.field.stage.get_texture().get_image()
				visitors.show()
				if not visible_difference(frame, hidden):
					return "empty visitor %d on form %d at shot %d" % [score.visitor, form, index]
		var duration := score.duration
		# In a particle crossing the uniforms change hands exactly at halfway.
		# Sample both sides to catch a discontinuity in geometry, tint or camera.
		var dual := score.passage != Score.Passage.DUST
		var epsilon := EDGE_SECONDS if not dual and DisplayServer.get_name() != "headless" else 0.0
		effect.advance_flow(score.hold + duration * 0.5 - epsilon)
		effect.set_shader_parameters()
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var midpoint := effect.field.stage.get_texture().get_image()
			if not has_emission(midpoint):
				return "empty bridge %d at shot %d path %d" % [score.gesture, index, score.path_id]
			if not dual:
				effect.advance_flow(epsilon * 2.0)
				effect.set_shader_parameters()
				await RenderingServer.frame_post_draw
				if visible_difference(midpoint, effect.field.stage.get_texture().get_image()):
					return "particle discontinuity at shot %d" % index
		if effect.field.recalling or effect.field.dual != dual or effect.field.stage.crossing.visible == dual:
			return "handoff visibility at shot %d" % score.serial
		if dual:
			var beyond := effect.field.destination
			if beyond == null or beyond.size != effect.field.stage.size or beyond.scenery.plan != score.next_shot:
				return "missing second scene"
			var stage := effect.field.stage
			if stage.motes.multimesh != beyond.motes.multimesh or scenery.flock.multimesh != beyond.scenery.flock.multimesh:
				return "duplicated swarm buffers"
			if stage.surfaces.multimesh == beyond.surfaces.multimesh or scenery.events.multimesh == beyond.scenery.events.multimesh:
				return "shared mutable draw counts"
			if DisplayServer.get_name() != "headless" and not has_emission(beyond.get_texture().get_image()):
				return "empty destination %d" % score.serial
		elif scenery.reveal > 0.0 or not scenery.framing.is_equal_approx(Vector3(0.0, 0.0, 1.0)):
			return "old stage still moving the particle camera at shot %d" % index
		if visitors.multimesh.visible_instance_count != 0:
			return "visitor still active during handoff"
		if index == steps - 1:
			break
		effect.advance_flow(duration * 0.34 - epsilon)
		effect.set_shader_parameters()
		var arriving := effect.field.destination if dual else effect.field.stage
		if arriving.surfaces.multimesh.visible_instance_count != int(score.incoming.w):
			return "incoming patch count"
		var offset := 0 if dual else int(score.current.w)
		if arriving.skin.get_shader_parameter("first_patch") != offset:
			return "incoming patch offset"
		if dual and not doors.has(score.passage):
			doors[score.passage] = true
			if DisplayServer.get_name() != "headless":
				var issue := await check_door(effect)
				if not issue.is_empty():
					return issue
				continue
		effect.advance_flow(duration * 0.16)
	effect.set_process(true)
	if seen.size() != Score.Form.size() or doors.size() + 1 != Score.Passage.size() or echoes.size() + 1 != Score.Echo.size():
		return "incomplete timeline"
	if DisplayServer.get_name() != "headless" and (not duet or not shared):
		return "missing paired composition"
	return ""


## Sample the very last instant on the second camera, then the first instant
## on the main camera. They must show the same world at the same local time.
func check_door(effect: NeuralAurora) -> String:
	var score := effect.score
	var door := score.passage
	effect.advance_flow(score.hold + score.duration - EDGE_SECONDS)
	effect.set_shader_parameters()
	await RenderingServer.frame_post_draw
	var before := effect.field.stage.get_texture().get_image()
	effect.advance_flow(EDGE_SECONDS)
	effect.set_shader_parameters()
	await RenderingServer.frame_post_draw
	var after := effect.field.stage.get_texture().get_image()
	if effect.field.dual or visible_difference(before, after):
		return "door seam %d to %s" % [door, Score.Form.find_key(score.shot.form)]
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
