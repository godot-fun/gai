static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.WARPED_TEXT_WALL)
	assert(effect != null)
	assert(effect.get_script() == WarpedTextWall)
	effect.free()
	pass


static func shader_bends_glyphs_and_rows_together_test() -> void:
	var source := WarpedTextWall.WALL_SHADER.code
	assert(source.contains("vec2 grid = (cloth * span + 0.5 * resolution) / cell_size"))
	assert(source.contains("vec2 source_cell = floor(grid)"))
	assert(source.contains("vec2 local_pixel = fract(grid) * cell_size"))
	assert(source.contains("mod(source_cell, glyph_map_size)"))
	pass


## With a single repeated character and frozen input, changing character IDs
## cannot fake a moving baseline. Check the actual ink mask across the sheet.
func moving_ink_mask_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(360, 240)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await tree.process_frame
	var wall := WarpedTextWall.new()
	wall.size = Vector2(view.size)
	view.add_child(wall)
	wall.set_visual_visible(true, false)
	wall.set_process(false)
	wall.on_message_update(1, "一".repeat(600), OpenAiClient.STREAM_KIND_CONTENT)
	wall._process(0.0)
	wall.wall_material.set_shader_parameter("reveal_start", -WarpedTextWall.REVEAL_SECONDS)
	for frame in range(3):
		await RenderingServer.frame_post_draw
	var before := view.get_texture().get_image()
	for frame in range(60):
		wall._process(1.0 / 60.0)
	await RenderingServer.frame_post_draw
	var after := view.get_texture().get_image()
	view.queue_free()
	for band in range(3):
		var moved := 0
		var ink := 0
		for y in range(band * 80, (band + 1) * 80):
			for x in range(0, 360, 2):
				if before.get_pixel(x, y).a > 0.06:
					ink += 1
					if after.get_pixel(x, y).a == 0.0:
						moved += 1
		assert(ink > 100)
		assert(moved > ink * 0.4)
	pass


## The visual is an overlay above chat: empty character cells must reveal the transcript rather
## than reproduce Nell's opaque page background.
static func shader_background_is_transparent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gdshader")
	assert(not source.contains("paper_color"))
	assert(source.contains("float alpha = glyph_alpha *"))
	assert(source.contains("* COLOR.a"))
	assert(source.contains("COLOR = vec4(tint, alpha * ink_alpha)"))
	assert(not source.contains("COLOR = vec4(color, 1.0)"))
	pass


static func answer_text_builds_dynamic_unicode_atlas_test() -> void:
	var effect := WarpedTextWall.new()
	effect.atlas_painter = WarpedTextWall.AtlasPainter.new()
	effect.atlas_viewport = SubViewport.new()
	effect.rebuild_glyph_atlas(WarpedTextWall.wrapped_lines("回答 Answer！", 18, 2))
	assert(effect.glyph_slots.has("回"))
	assert(effect.glyph_slots.has("答"))
	assert("".join(effect.atlas_painter.glyphs).contains("Answer"))
	assert(effect.atlas_painter.glyphs[0] == " ")
	effect.atlas_viewport.free()
	effect.atlas_painter.free()
	effect.free()
	pass


## Exercise the app's event bridge with an in-memory session. The prompt must
## already be painted before the model has emitted any answer tokens.
func prompt_survives_reasoning_and_tools_until_answer_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var host := VisualControl.new()
	viewport.add_child(host)
	var session := AgentSessionStore.create_session()
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "旧问题"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "海风"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT_PROMPT, "", "隐藏上下文"))
	RuntimeManager.get_or_create_runtime(session.id)
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.WARPED_TEXT_WALL)
	host.on_agent_start(session.id)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	var wall := host.current_effect as WarpedTextWall
	assert(wall != null and wall.visible and wall.surface.visible)
	assert(wall.opening_text == "海风" and wall.stream_text.is_empty())
	assert(wall.glyph_slots.has("风") and not wall.glyph_slots.has("旧"))
	wall.set_process(false)
	var revision := wall.source_revision
	host.on_message_update(session.id, "推理内容", OpenAiClient.STREAM_KIND_REASONING)
	host.on_message_update(session.id, " \n", OpenAiClient.STREAM_KIND_CONTENT)
	host.on_tool_execution_start(session.id, "1", "read", {})
	host.on_tool_execution_end(session.id, "1", "read", null)
	host.on_message_complete(session.id, OpenAiUsage.new())
	for frame in range(60):
		wall._process(1.0 / 60.0)
	assert(wall.source_revision == revision and wall.surface.visible)
	assert(wall.stream_text.is_empty() and wall.opening_text == "海风")
	host.on_message_update(session.id, "星", OpenAiClient.STREAM_KIND_CONTENT)
	host.on_message_update(session.id, "光", OpenAiClient.STREAM_KIND_CONTENT)
	wall._process(0.01)
	assert(wall.opening_text.is_empty() and wall.stream_text == "星光")
	assert(wall.elapsed > 1.0 and wall.pending_rows)
	assert(wall.glyph_slots.has("海") and wall.glyph_slots.has("星"))
	for frame in range(100):
		wall._process(1.0 / 60.0)
	assert(not wall.pending_rows and wall.displayed_lines == wall.target_lines)
	assert(wall.displayed_lines == WarpedTextWall.wrapped_lines("星光", WarpedTextWall.COLUMN_CELLS, wall.displayed_lines.size()))
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.sessions.remove(session.id)
	viewport.free()
	pass


## A same-frame reply must not cancel the opening fade. A queued run owns
## its own page even if the previous completion timer is still pending.
func instant_reply_and_queued_restart_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(640, 360))
	var host := VisualControl.new()
	viewport.add_child(host)
	var wall := WarpedTextWall.new()
	host.add_child(wall)
	wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.current_effect = wall
	var session := AgentSessionStore.create_session()
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "甲"))
	wall.on_agent_start(session.id)
	wall.set_visual_visible(true, false)
	wall.on_message_update(session.id, "乙", OpenAiClient.STREAM_KIND_CONTENT)
	host.on_session_stop(session.id, "")
	assert(host.finishing and wall.visible and wall.fade_tween == null)
	await tree.create_timer(0.35).timeout
	assert(wall.visible and wall.glyph_slots.has("乙"))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "丙"))
	host.on_agent_start(session.id)
	assert(wall.opening_text == "丙" and wall.stream_text.is_empty())
	assert(wall.glyph_slots.has("丙") and not wall.glyph_slots.has("甲") and not wall.glyph_slots.has("乙"))
	await tree.create_timer(1.0).timeout
	assert(wall.visible and not host.finishing and wall.fade_tween == null)
	host.on_session_stop(session.id, "Stop.")
	assert(wall.fade_tween != null)
	AgentSessionStore.sessions.remove(session.id)
	viewport.free()
	pass


static func wall_ink_follows_theme_accent_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gd")
	assert(source.contains("ThemeColor.accent_theme_color()"))
	assert(source.contains("VisualColor.appearance_color(accent)"))
	assert(not source.contains("Color(\"ff5069\")"))
	pass


static func streaming_character_map_rebuilds_are_coalesced_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/warped_text_wall/WarpedTextWall.gd")
	assert(source.contains("rebuild_cooldown <= 0.0"))
	assert(source.contains("rebuild_cooldown = STREAM_REBUILD_INTERVAL"))
	assert(source.contains("Image.create_from_data"))
	assert(not source.contains("image.set_pixel"))
	assert(source.contains("glyph_map_texture.update(image)"))
	assert(source.count("wrapped_lines(text, COLUMN_CELLS, grid_size.y)") == 1)
	assert(not source.contains("set_shader_parameter(\"activity\""))
	pass


static func mixed_width_wrapping_test() -> void:
	var lines := WarpedTextWall.wrapped_lines("天地玄黄宇宙洪荒", 3, 2)
	assert(lines.size() == 2)
	assert("".join(lines[0]) == "天地玄")
	assert("".join(lines[1]) == "黄宇宙")
	lines = WarpedTextWall.wrapped_lines("ABCD EF 中文", 4, 2)
	assert("".join(lines[0]) == "ABCD EF")
	assert(lines[1][0] == "中")
	assert(WarpedTextWall.wrapped_lines("   ", 4, 2).is_empty())
	assert(WarpedTextWall.wrapped_lines("A", 1, 3).size() == 3)
	pass


static func long_answer_atlas_test() -> void:
	var text := ""
	for index in range(400):
		text += String.chr(0x4e00 + index)
	var effect := WarpedTextWall.new()
	effect.atlas_viewport = SubViewport.new()
	effect.atlas_painter = WarpedTextWall.AtlasPainter.new()
	effect.rebuild_glyph_atlas(WarpedTextWall.wrapped_lines(text, 20, 20))
	assert(effect.glyph_slots[text.right(1)] == 400)
	assert(effect.atlas_viewport.size.y == 7 * WarpedTextWall.LINE_HEIGHT * WarpedTextWall.ATLAS_SCALE)
	effect.atlas_viewport.free()
	effect.atlas_painter.free()
	effect.free()
	pass


func gpu_surface_enters_tree_test() -> void:
	var effect := WarpedTextWall.new()
	effect.size = Vector2(960.0, 540.0)
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.surface != null)
	assert(not effect.surface.visible)
	assert(effect.atlas_viewport != null)
	assert(effect.glyph_map_texture != null)
	assert(effect.wall_material.shader == WarpedTextWall.WALL_SHADER)
	assert(effect.presentation_size == Vector2i(960, 540))
	effect.set_visual_visible(true, false)
	effect.on_message_update(1, "中文", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.01)
	assert(effect.glyph_slots.has("中"))
	assert(effect.surface.visible)
	assert(effect.wall_material.get_shader_parameter("atlas_size") == Vector2(effect.atlas_viewport.size) / WarpedTextWall.ATLAS_SCALE)
	var texture := effect.glyph_map_texture
	effect.on_message_update(1, "回答", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.01)
	assert(not effect.glyph_slots.has("答"))
	for frame in range(31):
		effect._process(1.0 / 60.0)
	assert(effect.glyph_slots.has("答"))
	assert(effect.glyph_map_texture == texture)
	effect.on_agent_start(2)
	assert(effect.glyph_slots.size() == 1)
	assert(not effect.surface.visible)
	effect.queue_free()
	await scene_tree.process_frame
	pass


## Hold the fabric still and compare coverage at both ends and the midpoint.
## Rebuilding the atlas must not flash the new page for a frame before blending.
func changed_text_blends_in_place_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	var view := SubViewport.new()
	view.size = Vector2i(240, 160)
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child.call_deferred(view)
	await tree.process_frame
	var wall := WarpedTextWall.new()
	wall.size = Vector2(view.size)
	view.add_child(wall)
	wall.set_visual_visible(true, false)
	wall.set_process(false)
	wall.on_message_update(1, "一", OpenAiClient.STREAM_KIND_CONTENT)
	wall._process(0.0)
	for frame in range(3):
		await RenderingServer.frame_post_draw
	var empty := view.get_texture().get_image()
	wall.wall_material.set_shader_parameter("reveal_start", -WarpedTextWall.REVEAL_SECONDS * 0.5)
	await RenderingServer.frame_post_draw
	var entering := view.get_texture().get_image()
	wall.wall_material.set_shader_parameter("reveal_start", -WarpedTextWall.REVEAL_SECONDS)
	await RenderingServer.frame_post_draw
	var before := view.get_texture().get_image()
	var chunk := ""
	for index in range(200):
		chunk += String.chr(0x4e01 + index)
	wall.on_message_update(1, chunk, OpenAiClient.STREAM_KIND_CONTENT)
	wall.rebuild_cooldown = 0.0
	wall.rebuild_character_map()
	await RenderingServer.frame_post_draw
	var first := view.get_texture().get_image()
	wall.wall_material.set_shader_parameter("blend_start", -WarpedTextWall.TEXT_BLEND_SECONDS * 0.5)
	await RenderingServer.frame_post_draw
	var middle := view.get_texture().get_image()
	wall.wall_material.set_shader_parameter("blend_start", -WarpedTextWall.TEXT_BLEND_SECONDS)
	await RenderingServer.frame_post_draw
	var last := view.get_texture().get_image()
	view.queue_free()
	var changed := 0
	var early := 0
	var late := 0
	var revealed := 0
	for y in range(0, view.size.y, 2):
		for x in range(0, view.size.x, 2):
			var a := before.get_pixel(x, y).a
			var b := last.get_pixel(x, y).a
			assert(absf(a - first.get_pixel(x, y).a) < 0.01)
			assert(empty.get_pixel(x, y).a == 0.0)
			if a > 0.1:
				var entry := entering.get_pixel(x, y).a
				assert(entry > 0.0 and entry < a)
				revealed += 1
			var mid := middle.get_pixel(x, y).a
			assert(mid >= minf(a, b) - 0.01 and mid <= maxf(a, b) + 0.01)
			if absf(a - b) > 0.1:
				var progress := (mid - a) / (b - a)
				assert(progress > 0.0 and progress < 1.0)
				if progress > 0.55:
					early += 1
				if progress < 0.45:
					late += 1
				changed += 1
	assert(revealed > 50)
	assert(changed > 100 and early > 0 and late > 0)
	pass


static func appended_text_rotates_rows_and_settles_test() -> void:
	var wall := WarpedTextWall.new()
	wall.target_lines = WarpedTextWall.wrapped_lines("最初", 18, 12)
	wall.displayed_lines = wall.next_display_lines()
	var original := wall.displayed_lines
	wall.target_lines = WarpedTextWall.wrapped_lines("最初的文字", 18, 12)
	wall.displayed_lines = wall.next_display_lines()
	assert(wall.pending_rows)
	for row in range(original.size()):
		assert((wall.displayed_lines[row] != original[row]) == (row % WarpedTextWall.ROW_GROUPS == 0))
	wall.target_lines = WarpedTextWall.wrapped_lines("最初的文字继续增加", 18, 12)
	for group in range(WarpedTextWall.ROW_GROUPS):
		wall.displayed_lines = wall.next_display_lines()
	assert(not wall.pending_rows)
	assert(wall.displayed_lines == wall.target_lines)
	wall.free()
	pass


func rapid_tool_turns_keep_the_same_page_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var wall := WarpedTextWall.new()
	wall.size = Vector2(960, 540)
	tree.root.add_child.call_deferred(wall)
	await tree.process_frame
	wall.set_process(false)
	wall.set_visual_visible(true, false)
	var session := AgentSessionStore.create_session()
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "旧回答"))
	wall.on_message_update(session.id, "当前回答", OpenAiClient.STREAM_KIND_CONTENT)
	wall._process(0.0)
	var revision := wall.rendered_revision
	var usage := OpenAiUsage.new()
	for index in range(120):
		wall.on_turn_start(session.id)
		wall.on_message_update(session.id, "思考", OpenAiClient.STREAM_KIND_REASONING)
		wall.on_message_complete(session.id, usage)
		wall.on_tool_execution_start(session.id, str(index), "probe", {})
		wall.on_tool_execution_end(session.id, str(index), "probe", null)
		wall.on_turn_end(session.id)
		wall._process(1.0 / 60.0)
	AgentSessionStore.sessions.remove(session.id)
	assert(wall.stream_text == "当前回答")
	assert(wall.source_revision == revision)
	assert(wall.rendered_revision == revision)
	assert(is_equal_approx(wall.elapsed, 2.0))
	wall._process(0.18)
	assert(is_equal_approx(wall.elapsed, 2.0 + WarpedTextWall.MAX_MOTION_STEP))
	wall.queue_free()
	await tree.process_frame
	pass


static func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_warped_text_wall\""))
	pass
