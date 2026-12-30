extends Node

## Exercise the real event bridge with transient runtimes. A graphical run also
## verifies each instanced layer independently against a transparent viewport.
const FIRST := -47231
const SECOND := -47232

var stage := SubViewport.new()
var bridge: VisualControl
var events := AgentEvents.events


func _ready() -> void:
	stage.size = Vector2i(960, 540)
	stage.disable_3d = true
	stage.transparent_bg = true
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(stage)
	bridge = SimulateAgent.mount_visual_control(stage)
	bridge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.MURMURATION)
	var issue := await replay()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	RuntimeManager.remove_runtime(FIRST)
	RuntimeManager.remove_runtime(SECOND)
	if not issue.is_empty():
		Log.error("Murmuration replay failed at {}", issue)
		gdf.events.log_error.emit()
		return
	gdf.events.test_passed.emit()
	pass


func start_session(id: int) -> void:
	RuntimeManager.get_or_create_runtime(id)
	events.agent_start.emit(id)
	pass


func stop_session(id: int) -> void:
	RuntimeManager.remove_runtime(id)
	events.session_stop.emit(id, "")
	pass


func replay() -> String:
	start_session(FIRST)
	var effect := bridge.current_effect as Murmuration
	if effect == null or not effect.visible or effect.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return "initial selection"
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	var args: Dictionary[String, Variant] = {}
	events.tool_execution_start.emit(FIRST, "call", "grep", args)
	effect.advance_animation(0.1, -Vector2.ONE)
	var elapsed := effect.flight.clock
	start_session(SECOND)
	events.tool_execution_start.emit(SECOND, "call", "shell", args)
	if effect.roosts.size() != 2 or effect.flight.clock != elapsed or effect.primary == effect.secondary:
		return "overlapping calls with the same ID"
	stop_session(FIRST)
	events.tool_execution_end.emit(FIRST, "call", "grep", AgentToolResult.error("late"))
	if effect.leaving or effect.roosts.size() != 1 or not effect.hawks.is_empty():
		return "session handover"
	events.tool_execution_end.emit(SECOND, "call", "shell", AgentToolResult.ok("done"))
	if not effect.roosts.is_empty() or effect.hawks.size() != 1:
		return "remaining tool release"
	for bounds: Vector2i in [Vector2i(480, 820), Vector2i(2560, 1080), Vector2i(960, 540)]:
		var before := effect.positions[0] / effect.size
		stage.size = bounds
		await get_tree().process_frame
		if effect.size != Vector2(bounds) or not before.is_equal_approx(effect.positions[0] / effect.size):
			return "layout after resize"
		if effect.flight.clock != elapsed or effect.flock_instances.multimesh.custom_aabb.size.x != bounds.x:
			return "flight restarted or culled after resize"
	if DisplayServer.get_name() != "headless":
		for i in 16:
			effect.advance_animation(0.1, -Vector2.ONE)
		effect.sky.visible = false
		effect.bird_instances.visible = false
		if not effect.sky.wake.visible or not await has_sparse_ink():
			return "missing close pass or wingtip trail"
		effect.sky.visible = true
		effect.bird_instances.visible = true
		var first_frame := await render_frame()
		var repeat := await render_frame()
		if first_frame.get_data() != repeat.get_data():
			return "stale lighting after reactivation"
		if not await preserves_lettering():
			return "close pass obscuring text"
		for i in 33:
			effect.advance_animation(0.1, -Vector2.ONE)
		if effect.sky.wake.visible or effect.passage.swifts[0].visible:
			return "lingering wake"
		effect.bird_instances.visible = false
		if not await has_sparse_ink():
			return "missing distant flock or opaque background"
		var density := effect.sky.sun.get_texture().get_image()
		if not has_depth_layers(density):
			return "empty flock shadow"
		effect.sky.visible = false
		effect.bird_instances.visible = true
		if not await has_sparse_ink():
			return "missing foreground birds"
		if not populated_tiles_match(effect.atlas.get_texture().get_image(), effect):
			return "missing or leaking 3D companion"
		effect.sky.visible = true
		if not await preserves_lettering():
			return "birds obscuring text"
		effect.flight.clock = effect.flight.duet.MIDPOINT
		effect.advance_animation(1.0 / 60.0, -Vector2.ONE)
		effect.bird_instances.visible = false
		if effect.flight.duet.weight < 0.99 or not await has_sparse_ink():
			return "duet surface projection"
		effect.bird_instances.visible = true
		for i in 18:
			effect.advance_animation(1.0 / 60.0, Vector2(160 + i * 14, 6.0))
		if not effect.sky.draft.visible or not await toolbar_is_clear(effect.flight.top):
			return "cursor crossing toolbar"
		effect.begin_departure("")
		for i in 13:
			effect.advance_animation(0.05, -Vector2.ONE)
		if not effect.completed or not await has_sparse_ink():
			return "missing ascent"
		for i in 7:
			effect.advance_animation(0.05, -Vector2.ONE)
		if not await toolbar_is_clear(effect.flight.top):
			return "ascent crossing toolbar"
	stop_session(SECOND)
	if not effect.leaving:
		return "departure"
	start_session(FIRST)
	await get_tree().process_frame
	if bridge.current_effect != effect or effect.leaving or not effect.visible or not effect.hawks.is_empty():
		return "restart during departure"
	effect.set_process(true)
	stop_session(FIRST)
	await get_tree().create_timer(Murmuration.EXIT_SECONDS + effect.fade_out_seconds() + 0.25).timeout
	if effect.visible or effect.count_visible() > 0:
		return "final departure"
	if effect.flock_instances.multimesh.visible_instance_count != 0 or effect.bird_multimesh.visible_instance_count != 0:
		return "still submitting birds after departure"
	if effect.atlas.batch.visible_instance_count != 0 or effect.atlas.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		return "companion pass left active"
	if not effect.suspended or effect.sky.view.size != Vector2i(2, 2) or effect.atlas.size != Vector2i(2, 2):
		return "idle render targets"
	effect.on_agent_start(FIRST)
	effect.set_visual_visible(true, false)
	if effect.suspended or effect.sky.view.size != stage.size * 2 or effect.bird_multimesh.visible_instance_count == 0:
		return "restoring suspended render targets"
	if DisplayServer.get_name() != "headless" and not await has_sparse_ink():
		return "blank restored frame"
	effect.set_visual_visible(false, false)
	return ""


func render_frame() -> Image:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return stage.get_texture().get_image()


func toolbar_is_clear(top: float) -> bool:
	var frame := await render_frame()
	var toolbar := frame.get_region(Rect2i(0, 0, stage.size.x, floori(top)))
	return not toolbar.get_used_rect().has_area()


func populated_tiles_match(image: Image, effect: Murmuration) -> bool:
	var grid := effect.atlas.grid
	var cell := image.get_size() / grid
	for i in effect.atlas.batch.instance_count:
		var origin := cell * Vector2i(i % grid.x, floori(float(i) / grid.x))
		var bounds := image.get_region(Rect2i(origin, cell)).get_used_rect()
		if i < effect.positions.size():
			if not bounds.has_area() or not Rect2i(Vector2i.ZERO, cell).grow(-1).encloses(bounds):
				return false
		elif bounds.has_area():
			return false
	return true


func has_sparse_ink() -> bool:
	var frame := await render_frame()
	var covered := 0
	for y in range(0, stage.size.y, 4):
		for x in range(0, stage.size.x, 4):
			if frame.get_pixel(x, y).a > 0.05:
				covered += 1
	return covered > 8 and covered < stage.size.x * stage.size.y / 64


## An additive render target stores thickness in RGB. Alpha can remain zero.
func has_depth_layers(density: Image) -> bool:
	var peak := Vector3.ZERO
	for y in range(0, density.get_height(), 8):
		for x in range(0, density.get_width(), 8):
			var sample := density.get_pixel(x, y)
			peak = peak.max(Vector3(sample.r, sample.g, sample.b))
			if minf(peak.x, minf(peak.y, peak.z)) > 0.05:
				return true
	return false


## Check the exact pixels where an unobstructed bird would cover a glyph.
func preserves_lettering() -> bool:
	var birds := await render_frame()
	var paper := ColorRect.new()
	paper.color = Color.BLACK
	paper.size = stage.size
	stage.add_child(paper)
	stage.move_child(paper, 0)
	var label := Label.new()
	label.size = stage.size
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.body_large)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.text = "Murmuration  群鸟展翼  ".repeat(180)
	paper.add_child(label)
	bridge.visible = false
	var letters := await render_frame()
	bridge.visible = true
	var overlay := await render_frame()
	paper.queue_free()
	var samples := 0
	for y in range(0, stage.size.y, 3):
		for x in range(0, stage.size.x, 3):
			var glyph := letters.get_pixel(x, y)
			if birds.get_pixel(x, y).a < 0.1 or glyph.r < 0.8:
				continue
			samples += 1
			var difference := overlay.get_pixel(x, y) - glyph
			if maxf(absf(difference.r), maxf(absf(difference.g), absf(difference.b))) > 0.01:
				return false
	return samples > 10
