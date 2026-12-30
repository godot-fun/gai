extends Node

## Exercise the actual VisualControl event bridge without opening a saved chat.
## A graphical run also checks the two separate color buffers by readback.
const FIRST := -83041
const SECOND := -83042
const CALL := "shared"

var bridge: VisualControl
var events := AgentEvents.events


func _ready() -> void:
	var background := ColorRect.new()
	background.color = Colors.app_background
	background.size = Vector2(960, 540)
	add_child(background)
	var ink := ColorRect.new()
	ink.color = Colors.primary_text
	ink.position = Vector2(110, 100)
	ink.size = Vector2(20, 20)
	add_child(ink)
	bridge = SimulateAgent.mount_visual_control(self)
	bridge.size = background.size
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.PIXEL_CITY)
	var issue := await run_scenario()
	if issue.is_empty():
		issue = await inspect_chat_layout()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	RuntimeManager.remove_runtime(FIRST)
	RuntimeManager.remove_runtime(SECOND)
	if not issue.is_empty():
		Log.error("Pixel City replay failed at {}", issue)
		return
	gdf.events.test_passed.emit()
	pass


func start_session(session_id: int) -> void:
	RuntimeManager.get_or_create_runtime(session_id)
	events.agent_start.emit(session_id)
	var args: Dictionary[String, Variant] = {}
	events.tool_execution_start.emit(session_id, CALL, "read_file", args)
	pass


func stop_session(session_id: int) -> void:
	RuntimeManager.remove_runtime(session_id)
	events.session_stop.emit(session_id, "")
	pass


func run_scenario() -> String:
	start_session(FIRST)
	var city := bridge.current_effect as PixelCity
	if city == null or not city.visible or city.stage == null:
		return "visual selection"
	city.set_process(false)
	city.set_visual_visible(true, false)
	city.advance_animation(1.0)
	await get_tree().process_frame
	var camera := city.camera_x
	start_session(SECOND)
	events.message_update.emit(SECOND, "sample", OpenAiClient.STREAM_KIND_REASONING)
	if city.vehicles.size() != 2 or bridge.current_effect != city or city.camera_x != camera:
		return "second session reset the shot"
	events.tool_execution_end.emit(SECOND, CALL, "read_file", AgentToolResult.ok("ok"))
	if city.vehicles[0].exiting or city.vehicles[1].result != PixelCity.VehicleResult.SUCCESS:
		return "cross-session result collision"
	stop_session(FIRST)
	if not city.vehicles[0].exiting or city.active_tool_count != 0 or city.completing:
		return "session handover"
	for bounds in [Vector2(450, 800), Vector2(2560, 1080), Vector2(3840, 2160), Vector2(960, 540)]:
		bridge.size = bounds
		await get_tree().process_frame
		if city.view_size != bounds or city.surface.size != bounds or city.stage.size.x > 1920:
			return "stage bounds %s" % bounds
		var projected := city.stage.canvas_transform * city.view_size
		if projected.distance_to(Vector2(city.stage.size)) > 0.01 or city.camera_x <= 0.0:
			return "projection after resize %s" % bounds
	if DisplayServer.get_name() != "headless":
		var issue := await inspect_render(city)
		if not issue.is_empty():
			return issue
	stop_session(SECOND)
	if not city.completing:
		return "final fade"
	start_session(FIRST)
	if city.completing or bridge.current_effect != city or city.active_tool_count != 1:
		return "restart during fade"
	stop_session(FIRST)
	await get_tree().create_timer(city.fade_out_seconds() + 0.25).timeout
	if city.visible or city.stage.render_target_update_mode != SubViewport.UPDATE_DISABLED or city.stage.size != Vector2i(2, 2):
		return "suspend rendering after fade"
	return ""


## A bright test strip belongs to the shore only. A change below it proves that
## the water samples live scenery. The desktop marker must remain unmodified.
func inspect_render(city: PixelCity) -> String:
	await RenderingServer.frame_post_draw
	var frame := get_viewport().get_texture().get_image()
	if frame.get_width() >= 130 and frame.get_height() >= 120:
		var sample := frame.get_pixel(120, 110)
		if absf(sample.get_luminance() - Colors.primary_text.get_luminance()) > 0.025:
			return "text marker covered"
	var before := city.stage.get_texture().get_image()
	var lamp := ColorRect.new()
	lamp.color = Color.GREEN
	lamp.position = Vector2(300.0, city.river.top - 28.0)
	lamp.size = Vector2(80.0, 28.0)
	city.stage.add_child(lamp)
	city.stage.move_child(lamp, city.river.get_index())
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var after := city.stage.get_texture().get_image()
	lamp.free()
	var changed := 0
	for y in range(roundi(city.river.top) + 2, roundi(city.river.top) + 14):
		for x in range(310, 370):
			if after.get_pixel(x, y).g > before.get_pixel(x, y).g + 0.08:
				changed += 1
	return "" if changed > 160 else "shore reflection missing"


## Put the chat on a different canvas, as it is in Agent.tscn. Changing the
## input moves only the cutout. Losing the panel must never expose a full-screen
## overlay or leave the rain emitter running in the background.
func inspect_chat_layout() -> String:
	var layer := CanvasLayer.new()
	layer.offset = Vector2(36, 18)
	add_child(layer)
	var panel := Control.new()
	layer.add_child(panel)
	panel.position = Vector2(164, 42)
	panel.size = Vector2(710, 460)
	var composer := PanelContainer.new()
	panel.add_child(composer)
	composer.add_theme_stylebox_override("panel", ChatInputTheme.build_wrap_style(true))
	composer.position = Vector2(500, 370)
	composer.size = Vector2(60, 60)
	var city := PixelCity.new()
	bridge.add_child(city)
	city.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	city.set_process(false)
	city.chat_panel = panel
	city.composer = composer
	city.on_agent_start(FIRST)
	city.set_visual_visible(true, false)
	city.advance_animation(0.5, 0.62)
	await get_tree().process_frame
	if city.stage == null:
		return "panel stage unavailable"
	var start := city.stage.size
	var origin := panel.position + layer.offset
	if not city.surface.visible or city.surface.get_rect() != Rect2(Vector2.ZERO, city.size) or city.view_size != city.size:
		return "waterfront does not cover the full overlay"
	var inset: Vector4 = city.composite.get_shader_parameter("composer")
	if not Vector2(inset.x, inset.y).is_equal_approx((origin + composer.position) / city.size):
		return "input cutout offset"
	composer.position = Vector2(50, 284)
	composer.size = Vector2(600, 146)
	city.update_child_nodes()
	var expanded: Vector4 = city.composite.get_shader_parameter("composer")
	if city.stage.size != start or city.view_size != city.size or inset == expanded:
		return "input changed the framing"
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var screen := get_viewport().get_texture().get_image()
		var pixel := Vector2i(origin + composer.get_rect().get_center())
		if screen.get_size().x > pixel.x and screen.get_size().y > pixel.y:
			var sample := screen.get_pixelv(pixel)
			var style := composer.get_theme_stylebox("panel") as StyleBoxFlat
			if absf(sample.get_luminance() - style.bg_color.get_luminance()) > 0.025:
				return "input covered"
	panel.hide()
	city.update_child_nodes()
	if city.surface.visible or city.stage.size != Vector2i(2, 2) or city.weather.rain_particles.emitting:
		return "hidden chat kept rendering"
	panel.show()
	city.update_child_nodes()
	if not city.surface.visible or city.stage.size != start or not city.weather.rain_particles.emitting:
		return "chat did not resume"
	city.free()
	layer.free()
	return ""
