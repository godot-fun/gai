extends RefCounted


static func visual_type_is_registered_test() -> void:
	var effect := Visuals.create(Visuals.Type.HEAT_MIRAGE)
	assert(effect is HeatMirage)
	effect.free()
	pass


func streams_drive_independent_layers_test() -> void:
	var effect := HeatMirage.new()
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.mirage_is_idle())
	effect.on_message_update(1, "reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_mirage > 0.0 and effect.target_flow == 0.0)
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.mirage_strength > 0.0 and effect.flow_strength == 0.0)
	var lift := effect.target_mirage
	for i in 100:
		effect.on_message_update(1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_mirage == lift)
	assert(effect.target_flow > 0.9 and effect.target_flow <= 1.0)
	assert(effect.field_energy <= 1.0)
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.flow_strength > 0.0 and effect.flow_strength < effect.target_flow)
	effect.free()
	pass


func overlapping_fronts_keep_their_origins_test() -> void:
	var effect := HeatMirage.new()
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.step_mirage_field(0.1)
	var first := effect.fronts[0]
	effect.on_tool_execution_start(2, "b", "write", {})
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("failed"))
	assert(first.y > 0.0 and first.z > 0.0)
	assert(effect.fronts.size() == 3 and effect.fronts[0] == first)
	assert(effect.fronts[1].x != first.x)
	assert(effect.fronts[2].x == first.x and effect.fronts[2].y == 0.0)
	assert(effect.fronts[2].w == 1.0 and effect.fronts[0].w == 0.0)
	effect.on_tool_execution_end(2, "b", "write", AgentToolResult.ok("ok"))
	assert(effect.fronts.size() == HeatMirage.FRONT_COUNT)
	assert(effect.fronts[0].x == effect.fronts[2].x and effect.fronts[2].w == 0.0)
	for i in 120:
		effect.step_mirage_field(1.0 / 60.0)
	assert(effect.fronts.is_empty())
	effect.free()
	pass


func waiting_for_a_tool_keeps_air_moving_test() -> void:
	var effect := HeatMirage.new()
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "t", "grep", {})
	for i in 300:
		effect.step_mirage_field(1.0 / 60.0)
	assert(effect.fronts.is_empty() and not effect.mirage_is_idle())
	var phase := effect.flow_phase
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.flow_phase > phase and effect.reveal == 1.0)
	await effect.on_agent_end(1, "Stop...")
	assert(effect.fronts.is_empty())
	for i in 240:
		effect.step_mirage_field(1.0 / 60.0)
	assert(effect.mirage_is_idle() and effect.reveal == 0.0)
	phase = effect.flow_phase
	effect.step_mirage_field(1.0 / 60.0)
	assert(effect.flow_phase == phase)
	effect.free()
	pass


func restart_during_the_last_wave_test() -> void:
	var effect := HeatMirage.new()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	for i in 12:
		effect.step_mirage_field(0.1)
	await effect.on_agent_end(1, "network failure")
	assert(effect.fronts.size() == 1 and effect.fronts[0].w == 1.0)
	effect.step_mirage_field(0.1)
	var phase := effect.flow_phase
	var reveal := effect.reveal
	effect.on_agent_start(2)
	assert(effect.fronts.is_empty() and effect.running)
	assert(effect.flow_phase == phase and effect.reveal == reveal)
	await effect.on_agent_end(2, "")
	assert(effect.fronts[0].w == 0.0)
	effect.free()
	pass


## A queued run can start before the previous session's completion timer fires.
func previous_session_cannot_fade_the_new_run_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 450))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.HEAT_MIRAGE)
	layer.on_agent_start(-91)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	var effect := layer.current_effect as HeatMirage
	layer.on_session_stop(-91, "")
	assert(layer.finishing and not effect.running)
	layer.on_agent_start(-92)
	assert(layer.current_effect == effect and effect.running)
	await tree.create_timer(HeatMirage.CLOSE_SECONDS + 0.08).timeout
	assert(effect.visible and effect.modulate.a == 1.0)
	assert(not layer.finishing and effect.fronts.is_empty())
	view.free()
	pass


func mount_resize_and_theme_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1024, 640))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.HEAT_MIRAGE) as HeatMirage
	assert(not effect.visible and not effect.is_processing())
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.mirage_material.shader == HeatMirage.MIRAGE_SHADER)
	var city: Texture2D = effect.mirage_material.get_shader_parameter("city")
	assert(city != null)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	assert(effect.is_processing())
	effect.step_mirage_field(0.1)
	var phase := effect.flow_phase
	for bounds: Vector2i in [Vector2i(3840, 2160), Vector2i(620, 990), Vector2i(1280, 720)]:
		view.size = bounds
		await tree.process_frame
		effect.on_theme_changed()
		effect.on_theme_color_changed()
		assert(effect.size == Vector2(bounds) and effect.screen_rect.size == effect.size)
		assert(effect.mirage_material.get_shader_parameter("resolution") == effect.size)
		assert(effect.mirage_material.get_shader_parameter("city") == city)
		assert(effect.mirage_material.get_shader_parameter("paper") == Colors.app_background)
		assert(effect.flow_phase >= phase)
	effect.set_visual_visible(false, false)
	assert(not effect.is_processing())
	phase = effect.flow_phase
	await tree.process_frame
	assert(effect.flow_phase == phase)
	view.free()
	pass


## Exercise the screen-texture pass with the compatibility renderer. Headless
## Godot has no framebuffer to sample.
func rendered_ink_and_fade_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var initial_theme := ThemeColor.current_theme
	for theme: ThemeColor.ThemeEnum in [ThemeColor.ThemeEnum.DARK, ThemeColor.ThemeEnum.LIGHT]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		await check_rendered_frame()
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func check_rendered_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(720, 450))
	var paper := ColorRect.new()
	paper.color = Colors.app_background
	view.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "热力蜃景   0123   Heat Mirage"
	label.add_theme_font_override("font", Fonts.regular())
	label.add_theme_font_size_override("font_size", Typography.title_large)
	label.add_theme_color_override("font_color", Colors.primary_text)
	view.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var effect := HeatMirage.new()
	view.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	for i in 16:
		effect.step_mirage_field(0.1)
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var calm := view.get_texture().get_image()
	effect.on_tool_execution_start(1, "a", "read", {})
	for i in 4:
		effect.step_mirage_field(0.1)
	effect.apply_shader_state()
	await RenderingServer.frame_post_draw
	var wave := view.get_texture().get_image()
	var ink := 0
	var animated := 0
	for y in range(0, view.size.y, 2):
		for x in range(0, view.size.x, 2):
			var source := original.get_pixel(x, y)
			if absf(source.get_luminance() - paper.color.get_luminance()) > 0.15:
				ink += 1
				assert(source == wave.get_pixel(x, y) and source == calm.get_pixel(x, y))
			elif absf(calm.get_pixel(x, y).get_luminance() - wave.get_pixel(x, y).get_luminance()) > 0.055:
				animated += 1
	assert(ink > 40 and animated > 150)
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == original.get_data())
	view.free()
	pass
