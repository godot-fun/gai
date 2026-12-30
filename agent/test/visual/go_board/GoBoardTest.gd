extends RefCounted


func new_board() -> GoBoard:
	var effect := GoBoard.new()
	effect.on_agent_start(1)
	return effect


func place(effect: GoBoard, cell: Vector2i, side: int) -> void:
	assert(effect.place_stone(cell, side, false))
	pass


func surround_white_stone(effect: GoBoard) -> void:
	place(effect, Vector2i(6, 5), GoBoard.Stone.WHITE)
	for cell: Vector2i in [Vector2i(5, 5), Vector2i(7, 5), Vector2i(6, 4), Vector2i(6, 6)]:
		place(effect, cell, GoBoard.Stone.BLACK)
	pass


## The factory is asserted from source: loading VisualControl pulls every effect script into the
## headless run, which crashes at engine shutdown in this build.
func visual_type_is_registered_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/VisualControl.gd")
	assert(source.contains("\tGO_BOARD,"))
	assert(source.contains("Type.GO_BOARD:"))
	assert(source.contains("return GoBoard.new()"))
	# Random picks actual enum values, so removed numeric ids and future explicit ids are safe.
	assert(source.contains("visual_type = visual_types.pick_random() as Type"))
	pass


func ui_blend_preserves_text_and_keeps_board_visible_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SubViewport.new()
	view.size = Vector2i(640, 360)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(view)
	var paper := ColorRect.new()
	view.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var label := Label.new()
	label.text = "Go board 123"
	label.position = Vector2(240, 140)
	paper.add_child(label)
	var canvas := CanvasLayer.new()
	view.add_child(canvas)
	var effect := GoBoard.new()
	canvas.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	effect.on_agent_start(1)
	var previous := ThemeColor.current_theme
	for theme in [ThemeColor.ThemeEnum.DARK, ThemeColor.ThemeEnum.LIGHT]:
		ThemeColor.current_theme = theme
		ThemeColor.refresh_derived_colors()
		paper.color = Colors.app_background
		label.add_theme_color_override("font_color", Colors.secondary_text)
		effect.on_theme_changed()
		effect.set_visual_visible(false, false)
		await RenderingServer.frame_post_draw
		var base := view.get_texture().get_image()
		effect.set_visual_visible(true, false)
		effect._process(0.016)
		for frame in 4:
			await RenderingServer.frame_post_draw
		var blended := view.get_texture().get_image()
		var glyph_pixels := 0
		var board_pixels := 0
		for y in range(120, 240):
			for x in range(200, 440):
				var before := base.get_pixel(x, y).get_luminance()
				var change := absf(blended.get_pixel(x, y).get_luminance() - before)
				if absf(before - paper.color.get_luminance()) > 0.2:
					glyph_pixels += 1
					assert(change < 0.03)
				elif change > 0.05:
					board_pixels += 1
		assert(glyph_pixels > 50 and board_pixels > 500)
	ThemeColor.current_theme = previous
	ThemeColor.refresh_derived_colors()
	view.free()
	pass


func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		for key: String in ["visual_go_board", "go_move", "go_captures", "go_black", "go_white", "go_komi"]:
			assert(text.contains("\"%s\"" % key), "missing key %s in %s" % [key, locale_path])
	pass


func group_without_liberties_is_captured_test() -> void:
	var effect := new_board()
	surround_white_stone(effect)
	assert(effect.liberties_of(effect.group_cells(Vector2i(6, 5))).is_empty())
	assert(effect.capture_adjacent_enemy(Vector2i(5, 5), GoBoard.Stone.BLACK) == 1)
	assert(not effect.stones.has(Vector2i(6, 5)))
	assert(effect.fading.size() == 1)
	effect.free()
	pass


func territory_only_claims_single_color_regions_test() -> void:
	var effect := new_board()
	for cell: Vector2i in [Vector2i(5, 5), Vector2i(7, 5), Vector2i(6, 4), Vector2i(6, 6)]:
		place(effect, cell, GoBoard.Stone.BLACK)
	var single := effect.compute_territory()
	assert(single.get(Vector2i(6, 5), -1) == GoBoard.Stone.BLACK)
	assert(single.get(Vector2i(0, 0), -1) == GoBoard.Stone.BLACK)
	place(effect, Vector2i(12, 12), GoBoard.Stone.WHITE)
	var split := effect.compute_territory()
	assert(split.get(Vector2i(6, 5), -1) == GoBoard.Stone.BLACK)
	assert(not split.has(Vector2i(0, 0)))
	effect.free()
	pass


func successful_tool_wins_the_fight_test() -> void:
	var effect := new_board()
	surround_white_stone(effect)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.fights.size() == 1)
	assert(not effect.liberties.is_empty())
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	assert(effect.fights.is_empty())
	assert(effect.captures[GoBoard.Stone.BLACK] == 1)
	assert(not effect.stones.has(Vector2i(6, 5)))
	assert(effect.flashes.size() == 1)
	effect.free()
	pass


func failed_tool_loses_the_group_and_leaves_a_mark_test() -> void:
	var effect := new_board()
	surround_white_stone(effect)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	var fought: Vector2i = effect.fights["t1"]
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.error("boom"))
	assert(effect.fights.is_empty())
	assert(effect.marks.size() == 1)
	assert(effect.captures[GoBoard.Stone.WHITE] == 1)
	assert(effect.stones.has(Vector2i(6, 5)))
	# White answers on the point the lost group vacated.
	assert(effect.stones[fought].side == GoBoard.Stone.WHITE)
	effect.free()
	pass


func reasoning_tries_shadows_and_answers_settle_them_test() -> void:
	var effect := new_board()
	effect.on_turn_start(1)
	effect.on_message_update(1, "thinking about the plan for a while", OpenAiClient.STREAM_KIND_REASONING)
	assert(not effect.shadows.is_empty())
	var shadowed: Vector2i = effect.shadows[0].cell
	for _index in range(2):
		effect.on_message_update(1, "streamed answer chunk with enough characters", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.stones.has(shadowed))
	assert(effect.move_number >= 1)
	effect.on_turn_start(1)
	assert(effect.shadows.is_empty())
	effect.free()
	pass


func scoring_adds_stones_territory_and_komi_test() -> void:
	var effect := new_board()
	for cell: Vector2i in [Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5), Vector2i(5, 6), Vector2i(6, 6)]:
		place(effect, cell, GoBoard.Stone.BLACK)
	var usage := OpenAiUsage.new()
	usage.total_tokens = 1000
	effect.on_message_complete(1, usage)
	effect.start_scoring()
	assert(is_equal_approx(effect.komi, 2.0))
	assert(effect.black_score == GoBoard.BOARD_SIZE * GoBoard.BOARD_SIZE)
	assert(is_equal_approx(effect.white_score, 2.0))
	effect.free()
	pass


func scoring_groups_empty_points_into_regions_test() -> void:
	var effect := new_board()
	for cell: Vector2i in [Vector2i(5, 5), Vector2i(7, 5), Vector2i(6, 4), Vector2i(6, 6)]:
		place(effect, cell, GoBoard.Stone.BLACK)
	effect.start_scoring()
	assert(effect.regions.size() == 2)
	assert(effect.regions[0].cells.size() >= effect.regions[1].cells.size())
	assert(effect.regions[1].cells.size() == 1)
	assert(effect.regions[1].owner == GoBoard.Stone.BLACK)
	effect.free()
	pass


func starfield_background_is_attached_test() -> void:
	var effect := GoBoard.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	assert(effect.starfield != null)
	assert(effect.starfield is GoBoardStarfield)
	assert(effect.starfield.show_behind_parent)
	assert(effect.starfield.cyan_stars != null)
	assert(effect.starfield.magenta_stars != null)
	assert(effect.starfield.cyan_stars.multimesh.instance_count == GoBoardStarfield.CYAN_COUNT)
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.starfield.elapsed, 0.0))
	effect.queue_free()
	await tree.process_frame
	pass


static func starfield_stays_fully_transparent_without_veil_test() -> void:
	var starfield := GoBoardStarfield.new()
	starfield.build_scene()
	var was_dark := ThemeColor.is_dark_theme()
	ThemeColor.set_theme(ThemeColor.ThemeEnum.DARK)
	starfield.sync_palette()
	assert(starfield.viewport.transparent_bg)
	assert(starfield.environment.background_color.a == 0.0)
	assert(starfield.environment.glow_enabled)
	ThemeColor.set_theme(ThemeColor.ThemeEnum.LIGHT)
	starfield.sync_palette()
	assert(starfield.viewport.transparent_bg)
	assert(starfield.environment.background_color.a == 0.0)
	assert(not starfield.environment.glow_enabled)
	assert(starfield.get_node_or_null("NightVeil") == null)
	var light_star: Color = starfield.cyan_material.get_shader_parameter("star_color")
	assert(light_star.v <= VisualColor.LIGHT_INK_VALUE_MAX)
	ThemeColor.set_theme(ThemeColor.ThemeEnum.DARK if was_dark else ThemeColor.ThemeEnum.LIGHT)
	starfield.free()
	pass


func board_survives_a_full_event_sequence_in_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := GoBoard.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	effect.size = Vector2(1280.0, 720.0)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_turn_start(1)
	for _index in range(3):
		effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
		effect.on_message_update(1, "streamed answer chunk with enough characters", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
	for _frame in range(3):
		await scene_tree.process_frame
	effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
	effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
	effect.on_message_complete(1, null)
	effect.on_turn_end(1)
	effect.start_scoring()
	for _frame in range(3):
		await scene_tree.process_frame
	effect.queue_free()
	await scene_tree.process_frame
	pass


func opening_places_alternating_stones_then_waits_test() -> void:
	var effect := new_board()
	for symmetry in range(8):
		effect.on_agent_start(1)
		effect.orientation = symmetry
		for index in range(8):
			effect.step_board(0.35)
			assert(effect.move_number == index + 1)
			assert(effect.stones[effect.last_move].side == index % 2)
		assert(effect.stones.size() == 8)
		effect.step_board(1.0)
		assert(effect.move_number == 8)
		assert(effect.growing.is_empty())
	effect.free()
	pass


func message_burst_is_paced_and_restart_clears_pending_work_test() -> void:
	var effect := new_board()
	for index in range(80):
		effect.on_message_update(1, "A long enough stream of answer text", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.move_number == 1)
	assert(effect.pending_moves == GoBoard.MAX_PENDING_MOVES)
	effect.step_board(GoBoard.MOVE_INTERVAL)
	assert(effect.move_number == 2)
	assert(effect.impact.z > 0.0)
	effect.start_scoring()
	effect.step_board(1.0)
	assert(effect.move_number == 2)
	assert(effect.pending_moves == 0)
	assert(effect.score_reveal > 0.0)
	effect.on_agent_start(2)
	assert(effect.stones.is_empty() and effect.growing.is_empty())
	assert(effect.impact == Vector3.ZERO and effect.echo == Vector3.ZERO)
	assert(effect.move_number == 0 and not effect.scoring)
	effect.free()
	pass


func concurrent_tools_keep_independent_liberties_test() -> void:
	var effect := new_board()
	for cell: Vector2i in [Vector2i(3, 3), Vector2i(15, 15)]:
		place(effect, cell, GoBoard.Stone.BLACK)
	for id: String in ["a", "b"]:
		effect.on_tool_execution_start(1, id, "read", {} as Dictionary[String, Variant])
	assert(effect.fights["a"] != effect.fights["b"])
	assert(effect.liberties.size() == 8)
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.ok("ok"))
	assert(effect.liberties.size() == 4)
	effect.on_tool_execution_end(1, "missing", "read", AgentToolResult.ok("ok"))
	assert(effect.liberties.size() == 4)
	effect.on_tool_execution_end(1, "b", "read", AgentToolResult.error("failed"))
	assert(effect.liberties.is_empty())
	assert(effect.captures[GoBoard.Stone.WHITE] == 1)
	effect.free()
	pass


func tool_before_first_token_contests_a_real_stone_test() -> void:
	var effect := new_board()
	effect.on_tool_execution_start(1, "first", "read", {} as Dictionary[String, Variant])
	assert(effect.stones.has(effect.fights["first"]))
	assert(effect.liberties.size() == 4)
	effect.on_tool_execution_end(1, "first", "read", AgentToolResult.ok("ok"))
	assert(effect.flashes.size() == 1)
	effect.free()
	pass


func projected_stones_stay_in_bounds_after_resize_test() -> void:
	var effect := new_board()
	effect.play_move()
	var first := effect.last_move
	for view: Vector2 in [Vector2(320, 640), Vector2(1024, 768), Vector2(2560, 1080)]:
		effect.size = view
		assert(effect.stone_radius(Vector2i(0, 0)) < effect.stone_radius(Vector2i(0, 18)))
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(18, 0), Vector2i(0, 18), Vector2i(18, 18)]:
			var center := effect.cell_center(corner)
			assert(Rect2(Vector2.ZERO, view).grow(-effect.stone_radius(corner)).has_point(center))
		assert(effect.hud_center(effect.board_rect()).y < view.y)
		assert(effect.stones.has(first))
	effect.free()
	pass


func long_run_releases_animations_and_scores_once_test() -> void:
	var effect := new_board()
	effect.rng.seed = 1234
	for index in range(260):
		effect.play_move()
		effect.step_board(0.25)
	assert(effect.move_number >= 200)
	assert(effect.stones.size() + effect.captures[0] + effect.captures[1] == effect.move_number)
	effect.start_scoring()
	effect.start_scoring()
	effect.step_board(2.0)
	assert(effect.fading.is_empty() and effect.growing.is_empty())
	assert(effect.score_reveal == 1.0)
	assert(effect.black_score + effect.white_score <= GoBoard.BOARD_SIZE * GoBoard.BOARD_SIZE)
	effect.free()
	pass


func detached_session_releases_only_its_contest_test() -> void:
	var effect := new_board()
	effect.on_tool_execution_start(1, "a", "read", {} as Dictionary[String, Variant])
	effect.on_tool_execution_start(2, "b", "read", {} as Dictionary[String, Variant])
	effect.on_session_detached(1)
	assert(not effect.fights.has("a") and effect.fights.has("b"))
	assert(effect.liberties.size() == 4)
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("late"))
	assert(effect.marks.is_empty())
	effect.on_tool_execution_end(2, "b", "read", AgentToolResult.ok("ok"))
	assert(effect.fights.is_empty() and effect.liberties.is_empty())
	effect.free()
	pass


func user_stop_freezes_without_failure_or_scoring_test() -> void:
	var effect := new_board()
	effect.play_move()
	await effect.on_agent_end(1, "Stop..")
	effect.step_board(0.5)
	assert(effect.move_number == 1)
	assert(effect.marks.is_empty() and not effect.scoring)
	effect.on_agent_start(2)
	effect.step_board(0.5)
	assert(effect.move_number == 1)
	effect.free()
	pass


func last_liberty_is_playable_on_a_crowded_board_test() -> void:
	var effect := new_board()
	var last := Vector2i(9, 9)
	for y in range(GoBoard.BOARD_SIZE):
		for x in range(GoBoard.BOARD_SIZE):
			var cell := Vector2i(x, y)
			if cell != last:
				place(effect, cell, GoBoard.Stone.WHITE)
	effect.play_move()
	assert(effect.last_move == last)
	assert(effect.captures[GoBoard.Stone.BLACK] == GoBoard.BOARD_SIZE * GoBoard.BOARD_SIZE - 1)
	assert(effect.stones.size() == 1)
	effect.free()
	pass


## A surrounded point is legal when it takes an enemy stone. A single
## recapture which would recreate the board must wait for an intervening move.
func ko_expires_after_a_move_elsewhere_test() -> void:
	var effect := new_board()
	var victim := Vector2i(5, 5)
	var take := Vector2i(5, 6)
	for cell: Vector2i in [Vector2i(4, 5), Vector2i(6, 5), Vector2i(5, 4)]:
		place(effect, cell, GoBoard.Stone.BLACK)
	for cell: Vector2i in [Vector2i(4, 6), Vector2i(6, 6), Vector2i(5, 7), victim]:
		place(effect, cell, GoBoard.Stone.WHITE)
	assert(not effect.has_open_neighbor(take) and effect.survives(take))
	assert(effect.tactical_points()[take] > 5.0)
	var candidate := GoBoard.Shadow.new()
	candidate.cell = take
	effect.shadows.append(candidate)
	effect.play_move()
	assert(effect.last_move == take and effect.ko == victim)
	assert(effect.captures[GoBoard.Stone.BLACK] == 1)
	assert(not effect.can_place(victim))
	effect.play_move()
	assert(effect.can_place(victim))
	effect.free()
	pass


func preview_closed_by_a_tool_is_rechecked_before_play_test() -> void:
	var effect := new_board()
	var candidate := GoBoard.Shadow.new()
	candidate.cell = Vector2i(9, 9)
	effect.shadows.append(candidate)
	for cell: Vector2i in effect.neighbors(candidate.cell):
		place(effect, cell, GoBoard.Stone.WHITE)
	assert(not effect.survives(candidate.cell))
	effect.play_move()
	assert(effect.shadows.is_empty() and not effect.stones.has(candidate.cell))
	assert(effect.move_number == 1 and effect.hand == GoBoard.Stone.WHITE)
	effect.free()
	pass


func camera_and_projected_overlays_agree_throughout_the_shot_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoBoard.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	var table := effect.table
	assert(table.stage.own_world_3d and table.stage.transparent_bg)
	assert(table.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	for view: Vector2 in [Vector2(390, 844), Vector2(1024, 768), Vector2(3840, 2160)]:
		effect.size = view
		for phase: float in [0.0, 0.4, 7.5, 20.0]:
			var reveal := 1.0 if phase > 10.0 else -1.0
			table.frame(effect.board_rect(), phase, Vector2(0.8, -0.6), 0.25, Vector3.ZERO, Vector3.ZERO, reveal)
			for cell: Vector2i in [Vector2i.ZERO, Vector2i(18, 0), Vector2i(9, 9), Vector2i(0, 18), Vector2i(18, 18)]:
				var pos := effect.plane_point(cell)
				var point := Vector3(pos.x, GoBoard.PITCH * 0.4, pos.y)
				var expected := table.position + table.camera.unproject_position(point) * table.size / Vector2(table.stage.size)
				assert(expected.distance_to(effect.cell_center(cell, 0.4)) < 0.1)
				assert(Rect2(Vector2.ZERO, view).has_point(expected))
	effect.queue_free()
	await tree.process_frame
	pass


func stone_instances_and_effects_follow_the_game_and_reset_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := GoBoard.new()
	tree.root.add_child.call_deferred(effect)
	await tree.process_frame
	effect.set_process(false)
	effect.size = Vector2(960, 720)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.play_move()
	effect.add_shadow()
	var preview := effect.shadows[0].cell
	effect.step_board(0.2)
	effect._process(0.016)
	var table := effect.table
	assert(table.pieces.visible_instance_count == 1)
	assert(table.motes.visible_instance_count == table.SPARKS)
	assert(table.occupancy.get_pixelv(preview).a < 0.0)
	assert(table.occupancy.get_pixelv(effect.last_move).a == 1.0)
	var resolution := table.stage.size
	var atlas := effect.relief.size
	effect.set_visual_visible(false, false)
	assert(table.stage.size == Vector2i(2, 2))
	assert(effect.relief.size == Vector2i(2, 2))
	assert(effect.starfield.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.set_visual_visible(true, false)
	assert(table.stage.size == resolution and table.pieces.visible_instance_count == 1)
	assert(effect.relief.size == atlas)
	assert(effect.starfield.container.stretch_shrink == 1)
	effect.on_tool_execution_start(1, "read", "read", {} as Dictionary[String, Variant])
	effect._process(0.016)
	assert(table.occupancy.get_pixelv(effect.last_move).b == 1.0)
	for point: Vector2i in effect.liberties:
		assert(table.occupancy.get_pixelv(point).b == -1.0)
	effect.on_agent_start(2)
	effect._process(0.016)
	assert(table.pieces.visible_instance_count == 0)
	assert(table.motes.visible_instance_count == 0)
	assert(table.occupancy.get_pixelv(preview).a == 0.0)
	effect.queue_free()
	await tree.process_frame
	pass


func chats_can_reuse_a_tool_id_and_finish_in_either_order_test() -> void:
	for first: int in [1, 2]:
		var effect := new_board()
		for cell: Vector2i in [Vector2i(2, 2), Vector2i(15, 14)]:
			place(effect, cell, GoBoard.Stone.BLACK)
		for session_id: int in [1, 2, 2]:
			effect.on_tool_execution_start(session_id, "call_1", "grep", {} as Dictionary[String, Variant])
		assert(effect.fights.size() == 2)
		assert(effect.liberties.size() == 8 and effect.contested.size() == 2)
		effect.on_tool_execution_end(first, "call_1", "grep", AgentToolResult.ok("ok"))
		assert(effect.contested.size() == 1 and effect.liberties.size() == 4)
		effect.on_tool_execution_end(first, "call_1", "grep", AgentToolResult.error("late"))
		assert(effect.marks.is_empty() and effect.fights.size() == 1)
		effect.on_tool_execution_end(3 - first, "call_1", "grep", AgentToolResult.ok("ok"))
		assert(effect.fights.is_empty() and effect.liberties.is_empty() and effect.contested.is_empty())
		effect.free()
	pass


func capture_clears_the_last_tool_highlight_before_the_tool_returns_test() -> void:
	var effect := new_board()
	var victim := Vector2i(9, 9)
	place(effect, victim, GoBoard.Stone.BLACK)
	for cell: Vector2i in [Vector2i(8, 9), Vector2i(10, 9), Vector2i(9, 8)]:
		place(effect, cell, GoBoard.Stone.WHITE)
	effect.on_tool_execution_start(1, "a", "read", {} as Dictionary[String, Variant])
	assert(effect.contested.has(victim) and effect.liberties.size() == 1)
	effect.hand = GoBoard.Stone.WHITE
	var capture := GoBoard.Shadow.new()
	capture.cell = Vector2i(9, 10)
	effect.shadows.append(capture)
	effect.play_move()
	assert(effect.captures[GoBoard.Stone.WHITE] == 1)
	assert(effect.liberties.is_empty() and effect.contested.is_empty() and effect.fights.is_empty())
	effect.on_tool_execution_end(1, "a", "read", AgentToolResult.error("late"))
	assert(effect.marks.is_empty() and not effect.stones.has(victim))
	effect.free()
	pass
