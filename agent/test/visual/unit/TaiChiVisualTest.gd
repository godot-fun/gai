extends Node


func complete_animation_switch_is_global_test() -> void:
	TaiChi.complete_animation_on_agent_end = true
	var first := TaiChi.new()
	var second := TaiChi.new()
	assert(first.complete_animation_on_agent_end)
	assert(second.complete_animation_on_agent_end)
	TaiChi.complete_animation_on_agent_end = false
	first.free()
	second.free()
	pass


func timeline_carries_only_unused_time_test() -> void:
	var effect := TaiChi.new()
	effect.advance_timeline(TaiChiOpeningFlow.REVEAL_SECONDS + 0.25)
	assert(effect.tai_chi_duality_flow.active)
	assert(is_equal_approx(effect.tai_chi_duality_flow.elapsed, 0.25))
	assert(not effect.tai_chi_formation_flow.active)
	effect.advance_timeline(TaiChiDualityFlow.TRANSITION_SECONDS + TaiChiFormationFlow.TRANSITION_SECONDS)
	assert(is_equal_approx(effect.tai_chi_evolution_flow.elapsed, 0.25))
	effect.advance_timeline(120.0)
	assert(effect.tai_chi_divination_flow.animation_finished())
	assert(not effect.advance_timeline(1.0))
	effect.free()
	pass


func compass_sizes_leave_room_for_text_test() -> void:
	for side in [320.0, 400.0, 640.0, 1080.0, 2160.0]:
		var gap := TaiChiHexagramCatalog.fitted_label_gap(side)
		var radius: float = side * TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO + gap
		var half_label := TaiChiHexagramCatalog.orbit_label_font_size(side) * 0.5
		assert(radius + half_label < TaiChiHexagramCatalog.hexagram_inner_ring_radius(side))
		assert(gap - half_label > TaiChiHexagramCatalog.ORBIT_TRIGRAM_LINE_GAP * TaiChiHexagramCatalog.orbit_scale(side))
		var cell := TAU * TaiChiHexagramCatalog.hexagram_ring_radius(side) / TaiChiHexagramCatalog.HEXAGRAM_COUNT
		assert(TaiChiHexagramCatalog.wheel_symbol_width(side) * TaiChiHexagramCatalog.HEXAGRAM_HIGHLIGHT_SCALE < cell)
	pass


func narrow_carousel_quotes_fit_between_diagonal_trigrams_test() -> void:
	var font := Fonts.light()
	for quote: String in TaiChiCarouselFlow.XIANG_QUOTES:
		var split := TaiChiCarouselFlow.quote_break(quote)
		assert(split > 0 and split < quote.length())
		assert(quote[split - 1] in ["，", "；"])
		for side: float in [180.0, 240.0, 300.0, 375.0, 479.0]:
			var font_size := TaiChiCarouselFlow.compact_quote_font_size(side)
			for row: String in [quote.left(split), quote.substr(split)]:
				assert(font.get_string_size(row, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x < side * 0.38)
	pass


func static_result_stops_redrawing_while_timer_finishes_test() -> void:
	var flow := TaiChiDivinationFlow.new()
	flow.begin(34)
	assert(flow.advance(TaiChiDivinationFlow.TOTAL_SECONDS - TaiChiDivinationFlow.RESULT_HOLD_SECONDS))
	assert(not flow.animation_finished())
	assert(not flow.advance(TaiChiDivinationFlow.RESULT_HOLD_SECONDS))
	assert(flow.animation_finished())
	pass


func fill_layer_tracks_resize_and_dissolves_test() -> void:
	var effect := TaiChi.new()
	effect.create_fill_layer()
	effect.size = Vector2(960.0, 640.0)
	effect.advance_timeline(TaiChiOpeningFlow.REVEAL_SECONDS + TaiChiDualityFlow.TRANSITION_SECONDS + TaiChiFormationFlow.TRANSITION_SECONDS)
	effect.update_fill_layer()
	assert(effect.fill_layer.visible)
	var radius := effect.tai_chi_formation_flow.symbol_radius(effect.size)
	assert(is_equal_approx(effect.fill_layer.size.x, radius * 2.0 * TaiChi.FILL_EXTENT))
	effect.size = Vector2(400.0, 730.0)
	effect.on_resized()
	assert(effect.fill_layer.get_rect().get_center().is_equal_approx(effect.tai_chi_formation_flow.symbol_center(effect.size)))
	effect.advance_timeline(TaiChiEvolutionFlow.TRANSITION_SECONDS + TaiChiBaguaFlow.TRANSITION_SECONDS + TaiChiCarouselFlow.INTRO_SECONDS)
	effect.update_fill_layer()
	assert(not effect.fill_layer.visible)
	effect.free()
	pass


func queued_run_reopens_only_after_the_final_hold_test() -> void:
	var effect := TaiChi.new()
	effect.advance_timeline(15.0)
	effect.on_agent_start(2)
	assert(effect.tai_chi_evolution_flow.active)
	assert(is_equal_approx(effect.scroll_time, 15.0))
	effect.advance_timeline(100.0)
	effect.on_agent_start(3)
	assert(effect.stage_index == 0)
	assert(effect.scroll_time == 0.0)
	assert(not effect.tai_chi_divination_flow.active)
	assert(effect.tai_chi_opening_flow.line_progress() == 0.0)
	assert(effect.advance_timeline(0.25))
	effect.free()
	pass


func dipper_handle_lands_on_all_sixty_four_bearings_test() -> void:
	var flow := TaiChiDivinationFlow.new()
	assert(flow.DIPPER.size() == 7)
	var tip: Vector2 = flow.DIPPER[-1]
	for value in TaiChiHexagramCatalog.HEXAGRAM_COUNT:
		flow.begin(value)
		flow.advance(flow.PROMPT_SECONDS + flow.SPIN_SECONDS)
		var slot := TaiChiHexagramCatalog.fuxi_position_from_value(value)
		var angle := TAU * float(slot) / TaiChiHexagramCatalog.HEXAGRAM_COUNT
		assert(absf(angle_difference(tip.angle() + flow.pointer_rotation(), angle)) < 0.0001)
		assert(flow.highlighted_value() == value)
	pass


func brush_strokes_start_at_the_same_point_as_they_grow_test() -> void:
	var brush := TaiChiOpeningFlow.Brush
	assert(brush.ELEMENTS.size() == TaiChiHexagramCatalog.TRIGRAM_COUNT)
	assert(brush.STROKES.size() == TaiChiOpeningFlow.TITLE.length())
	assert(brush.indices.size() == (brush.BRISTLES - 1) * (brush.STEPS - 1) * 6)
	for vertex in brush.indices:
		assert(vertex >= 0 and vertex < brush.BRISTLES * brush.STEPS)
	for glyph: Array in brush.STROKES + brush.ELEMENTS:
		assert(not glyph.is_empty())
		for stroke: Array in glyph:
			assert(stroke.size() == 11)
			var half: Array = brush.trace_stroke(stroke, 0.5)
			var full: Array = brush.trace_stroke(stroke, 1.0)
			assert(half.size() == brush.BRISTLES and full.size() == brush.BRISTLES)
			for index in full.size():
				assert(half[index].size() == brush.STEPS and full[index].size() == brush.STEPS)
				assert(half[index][0].is_equal_approx(full[index][0]))
				assert(full[index][-1].is_finite())
	pass


func trigram_flights_keep_separate_lanes_test() -> void:
	var evolution := TaiChiEvolutionFlow.new()
	var bagua := TaiChiBaguaFlow.new()
	bagua.begin()
	for size: Vector2 in [Vector2(360, 600), Vector2(640, 640), Vector2(960, 640), Vector2(1920, 1080)]:
		var area := evolution.content_area(size)
		var side := minf(size.x, size.y)
		var radius := TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO * side
		for frame in 121:
			bagua.elapsed = bagua.TRANSITION_SECONDS * float(frame) / 120.0
			var positions := PackedVector2Array()
			for index in TaiChiHexagramCatalog.TRIGRAM_COUNT:
				var angle := TaiChiHexagramCatalog.compass_angle_from_trigram(index)
				var target := size * 0.5 + Vector2.from_angle(angle) * radius
				var source := Vector2(area.position.x + (index + 0.5) * area.size.x / TaiChiHexagramCatalog.TRIGRAM_COUNT, evolution.row_y(size, 3))
				var local := bagua.trigram_progress(index)
				var point := bagua.flight_position(size, source, target, index, local)
				if frame == 0:
					assert(point.is_equal_approx(source))
				if frame == 120:
					assert(point.is_equal_approx(target))
				assert(Rect2(Vector2.ZERO, size).has_point(point))
				for other in positions:
					assert(point.distance_to(other) > side * 0.045)
				positions.append(point)
	pass


func native_density_keeps_fill_and_ink_aligned_test() -> void:
	var effect := TaiChi.new()
	effect.create_fill_layer()
	effect.advance_timeline(TaiChiOpeningFlow.REVEAL_SECONDS + TaiChiDualityFlow.TRANSITION_SECONDS + TaiChiFormationFlow.TRANSITION_SECONDS + 0.5)
	for view: Vector2 in [Vector2(3840, 2160), Vector2(1440, 2560), Vector2(960, 540)]:
		effect.size = view
		effect.update_fill_layer()
		var density := TaiChi.art_scale(view)
		var area := view / density
		assert(minf(area.x, area.y) == minf(1080.0, minf(view.x, view.y)))
		var center := effect.tai_chi_evolution_flow.symbol_center(area) * density
		var radius := effect.tai_chi_evolution_flow.symbol_radius(area) * density
		assert(effect.fill_layer.get_rect().get_center().is_equal_approx(center))
		assert(is_equal_approx(effect.fill_layer.size.x, radius * 2.0 * TaiChi.FILL_EXTENT))
	effect.free()
	pass


func carousel_passage_joins_adjacent_compass_points_test() -> void:
	var order := TaiChiHexagramCatalog.COMPASS_ORDER
	for slot in range(order.size() - 1):
		var start := TaiChiHexagramCatalog.compass_angle_from_trigram(order[slot])
		var end := TaiChiHexagramCatalog.compass_angle_from_trigram(order[slot + 1])
		var radius := TaiChiCarouselFlow.FOCUS_RADIUS
		assert(TaiChiCarouselFlow.passage_point(slot, 0.0).distance_to(Vector2.from_angle(start) * radius) < 0.0001)
		assert(TaiChiCarouselFlow.passage_point(slot, 1.0).distance_to(Vector2.from_angle(end) * radius) < 0.0001)
		for step in 21:
			var point := TaiChiCarouselFlow.passage_point(slot, step / 20.0)
			assert(point.length() > radius - 0.0001 and point.length() < TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO - 0.04)
	pass


func portrait_quote_clears_the_dial_and_weather_test() -> void:
	for view: Vector2 in [Vector2(390, 844), Vector2(310, 382), Vector2(240, 360)]:
		var quote := TaiChiCarouselFlow.lake_quote_y(view)
		assert(quote > (view.y + view.x) * 0.5 and quote < view.y - 16.0)
		assert(TaiChi.Air.clear_of_quote(Vector2(view.x / 2.0, quote), quote) == 0.0)
	assert(TaiChiCarouselFlow.lake_quote_y(Vector2(375, 375)) == 0.0)
	assert(TaiChiCarouselFlow.lake_quote_y(Vector2(1920, 1080)) == 0.0)
	pass


func elemental_paintings_are_available_test() -> void:
	var plates := TaiChiElementBackground.PAINTINGS
	assert(plates.size() == TaiChiHexagramCatalog.TRIGRAM_COUNT)
	for plate: String in plates:
		assert(ResourceLoader.exists(TaiChiElementBackground.INK_PATH + plate))
	pass


func lightning_holds_its_branch_between_flashes_test() -> void:
	var start := Vector2(150, 0)
	var end := Vector2(280, 700)
	var path := TaiChi.Air.bolt_path(start, end, 5.3)
	assert(path[0].distance_to(start) < 0.001 and path[-1].distance_to(end) < 0.001)
	assert(path == TaiChi.Air.bolt_path(start, end, 5.3))
	assert(path != TaiChi.Air.bolt_path(start, end, 10.7))
	pass


func stars_follow_fuxi_bearings_and_yang_count_test() -> void:
	var nearest := PackedFloat32Array([1, 1, 1, 1, 1, 1, 1])
	var farthest := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0])
	for slot in TaiChiHexagramCatalog.HEXAGRAM_COUNT:
		var position := TaiChiDivinationFlow.star_position(slot)
		var angle := -PI * 0.5 + TAU * slot / TaiChiHexagramCatalog.HEXAGRAM_COUNT
		assert(absf(angle_difference(position.angle(), angle)) < 0.0001)
		assert(position.length() > 0.235 and position.length() < 0.38)
		var value := TaiChiHexagramCatalog.value_from_fuxi_position(slot)
		var count := String.num_int64(value, 2).count("1")
		nearest[count] = minf(nearest[count], position.length())
		farthest[count] = maxf(farthest[count], position.length())
	for count in 6:
		assert(farthest[count] < nearest[count + 1])
	pass


func resize_during_result_hold_keeps_same_landscape_test() -> void:
	var effect := TaiChi.new()
	var duration := 0.0
	for seconds: float in TaiChi.STAGE_SECONDS:
		duration += seconds
	effect.advance_timeline(duration - TaiChiDivinationFlow.RESULT_HOLD_SECONDS)
	var at_rest := effect.painting_time()
	effect.advance_timeline(TaiChiDivinationFlow.RESULT_HOLD_SECONDS)
	assert(is_equal_approx(effect.painting_time(), at_rest))
	effect.free()
	pass


func chat_reading_fade_preserves_playback_and_host_opacity_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1280, 720))
	var view := VisualControl.new()
	viewport.add_child(view)
	var effect := TaiChi.new()
	view.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.modulate.a = 0.67
	assert(effect.is_processing_input())
	for layer: Control in effect.get_children():
		assert(layer.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	effect._input(InputEventMouseMotion.new())
	effect.on_message_update(-1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.reading_left == 0.0)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	effect._input(wheel)
	effect._process(TaiChi.READING_FADE_SECONDS)
	assert(effect.foreground.self_modulate.a < 0.1 and effect.fill_layer.self_modulate.a < 0.1)
	assert(effect.genesis.layer.self_modulate.a < 0.1)
	assert(is_equal_approx(effect.modulate.a, 0.67))
	effect.on_message_update(-1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(TaiChi.READING_SECONDS)
	assert(effect.reading_blend == 1.0)
	effect._process(TaiChi.READING_RETURN_SECONDS)
	assert(effect.foreground.self_modulate.a == 1.0 and effect.fill_layer.self_modulate.a == 1.0)
	assert(effect.genesis.layer.self_modulate.a == 1.0)
	assert(is_equal_approx(effect.scroll_time, TaiChi.READING_FADE_SECONDS + TaiChi.READING_SECONDS + TaiChi.READING_RETURN_SECONDS))
	assert(is_equal_approx(effect.modulate.a, 0.67))
	viewport.free()
	pass


func standalone_preview_keeps_full_brightness_test() -> void:
	var effect := TaiChi.new()
	var key := InputEventKey.new()
	key.pressed = true
	effect._input(key)
	effect.on_message_update(-1, "answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.reading_left == 0.0)
	effect.free()
	pass


func consecutive_paintings_overlap_without_changing_the_weather_seed_test() -> void:
	var order := TaiChiHexagramCatalog.COMPASS_ORDER
	var flow := TaiChiCarouselFlow.new()
	flow.begin()
	assert(flow.scenery_opacity() == 0.0)
	for slot in range(order.size() - 1):
		var middle := flow.INTRO_SECONDS + (slot + 1) * flow.ITEM_SECONDS
		var half := flow.CROSSING * flow.ITEM_SECONDS
		flow.advance(middle - half - flow.elapsed)
		assert(flow.painting_slot() == slot)
		var seed := flow.background_seed(order[slot + 1])
		for i in range(1, 20):
			flow.advance(half * 0.1)
			assert(flow.painting_slot() == slot)
			assert(absf(flow.crossing_progress() - i / 20.0) < 0.0001)
			assert(flow.scenery_opacity() == 1.0)
			if i == 10:
				assert(flow.item_opacity() < 0.0001)
		flow.advance(half * 0.101)
		assert(flow.painting_slot() == slot + 1 and flow.crossing_progress() == 0.0)
		assert(flow.background_seed(flow.selected_index()) == seed)
		assert(absf(flow.painting_phase() - flow.item_phase()) < 0.0001)
	flow.advance(flow.TOTAL_SECONDS)
	assert(flow.crossing_progress() == 0.0 and flow.lotus_release() == 1.0)
	assert(flow.scenery_opacity() == 0.0)
	pass


func eight_rounds_pair_each_incoming_star_with_one_hexagram_test() -> void:
	var flow := TaiChiHexagramFlow.new()
	var slots := {}
	for round_index in flow.ROUND_COUNT:
		for slot in flow.ROUND_COUNT:
			var destination := flow.destination_slot(slot, round_index)
			assert(not slots.has(destination))
			slots[destination] = true
			var value := TaiChiHexagramCatalog.value_from_fuxi_position(destination)
			var order := TaiChiHexagramCatalog.COMPASS_ORDER
			assert((value & 7) == TaiChiHexagramCatalog.TRIGRAM_VALUES[order[slot]])
			assert((value >> 3) == TaiChiHexagramCatalog.TRIGRAM_VALUES[flow.lower_index_for_slot(slot, round_index)])
	assert(slots.size() == 64)
	pass


func lotus_lights_join_all_eight_trigram_bearings_test() -> void:
	var occupied := {}
	for i in 35:
		var size := Vector2(1366, 768)
		var end := TaiChi.Air.firefly_position(size, size.y, 1.82, i)
		var axis := (end - size * 0.5).normalized()
		var sector := i % 8
		assert(axis.distance_to(Vector2.from_angle(TAU * sector / 8.0)) < 0.0001)
		occupied[sector] = true
	assert(occupied.size() == 8)
	pass


func dipper_assembles_before_moving_and_all_stars_reach_their_target_test() -> void:
	var flow := TaiChiDivinationFlow.new()
	flow.begin(34)
	flow.advance(flow.PROMPT_SECONDS)
	for i in flow.DIPPER.size():
		var target: Vector2 = flow.DIPPER[i].rotated(-PI * 0.5)
		var phase := flow.dipper_phase(i)
		assert(phase >= 1.0)
		assert(flow.StarTrails.approach(target, i, phase, true).distance_to(target) < 0.0001)
		assert(flow.StarTrails.approach(target, i, 0.0, true).length() > 1.0)
	assert(flow.pointer_rotation() == 0.0)
	for slot in 64:
		var source := flow.star_position(slot)
		assert(flow.StarTrails.approach(source, slot, 1.0, false).distance_to(source) < 0.0001)
		for position in 64:
			var angle := -PI * 0.5 + TAU * position / 64.0
			var rim := TaiChiHexagramCatalog.hexagram_ring_radius(1.0)
			var start := flow.StarTrails.gather(source, angle, rim, -1.67, slot)
			var end := flow.StarTrails.gather(source, angle, rim, 0.0, slot)
			assert(start.distance_to(source) < 0.0001)
			assert(end.distance_to(Vector2.from_angle(angle) * rim) < 0.0001)
	pass


func flash_lift_and_medallion_use_the_same_position_for_all_results_test() -> void:
	var flow := TaiChiDivinationFlow.new()
	for value in 64:
		flow.begin(value)
		flow.advance(flow.LANDING_SECONDS)
		var bearing := Vector2.from_angle(flow.pointer_rotation() - PI * 0.5)
		assert(bearing.distance_to(flow.selected_direction()) < 0.0001)
		assert(flow.time_from_landing() == 0.0 and flow.flight_progress() == 0.0)
		for side: float in [320.0, 768.0, 1080.0]:
			var source := bearing * TaiChiHexagramCatalog.hexagram_ring_radius(side)
			assert(flow.flight_position(side).distance_to(source) < 0.005)
		flow.advance(flow.FLY_SECONDS)
		assert(flow.flight_position(1080.0).distance_to(flow.RESULT_OFFSET * 1080.0) < 0.001)
		flow.advance(flow.RESULT_REVEAL_SECONDS)
		var frozen := flow.time_from_landing()
		flow.advance(flow.RESULT_HOLD_SECONDS)
		assert(is_equal_approx(flow.time_from_landing(), frozen))
		assert(flow.highlighted_value() == value)
	pass


func camera_keeps_the_compass_centered_and_avoids_clipping_test() -> void:
	var effect := TaiChi.new()
	var start := 0.0
	for i in 6:
		start += TaiChi.STAGE_SECONDS[i]
	effect.advance_timeline(start)
	var low := 1.0
	var high := 1.0
	for frame in 900:
		effect.advance_timeline(1.0 / 30.0)
		assert(effect.compass_scale(390.0) == 1.0)
		var zoom := effect.compass_scale(1080.0)
		assert(TaiChiHexagramCatalog.hexagram_outer_ring_radius(1080) * zoom < 540.0)
		low = minf(low, zoom)
		high = maxf(high, zoom)
	assert(low < 0.88 and high > 1.02)
	assert(is_equal_approx(effect.compass_scale(1080.0), 1.0))
	effect.free()
	pass


func painting_cache_tracks_the_two_live_plates_even_across_a_skip_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := TaiChi.new()
	tree.root.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var bg := effect.tai_chi_element_background
	var flow := effect.tai_chi_carousel_flow
	var time := 0.0
	for i in 5:
		time += TaiChi.STAGE_SECONDS[i]
	effect._process(time + flow.INTRO_SECONDS * 0.25)
	assert(bg.paintings.is_empty())
	effect._process(flow.INTRO_SECONDS * 0.5)
	assert(bg.paintings.size() == 1 and bg.paintings.has(0))
	effect._process(flow.INTRO_SECONDS * 0.25 + flow.ITEM_SECONDS * 1.11)
	assert(flow.selected_index() == 4)
	assert(bg.current_painting == 0 and bg.next_painting == 4)
	assert(bg.paintings.size() == 2)
	effect._process(flow.ITEM_SECONDS * 5.99)
	assert(bg.current_painting == 2 and bg.next_painting == 1)
	assert(bg.paintings.size() == 2 and not bg.paintings.has(0))
	effect._process(flow.ITEM_SECONDS)
	assert(bg.paintings.is_empty())
	assert(bg.current_painting == -1 and bg.next_painting == -1)
	effect.free()
	pass


func falling_star_reaches_the_horizontal_stroke_test() -> void:
	for view: Vector2 in [Vector2(390, 844), Vector2(320, 320), Vector2(1920, 1080), Vector2(2048, 720)]:
		var target := view * 0.5 + Vector2.DOWN * minf(132.0, view.y * 0.17)
		var previous := TaiChi.Genesis.drop_position(view, 0.0)
		assert(previous.y < 0.0 and previous.x > target.x)
		for frame in range(1, 121):
			var pos := TaiChi.Genesis.drop_position(view, TaiChi.Genesis.ARRIVAL * frame / 120.0)
			assert(pos.x <= previous.x and pos.y > previous.y)
			previous = pos
		assert(previous.is_equal_approx(target))
		assert(TaiChi.Genesis.drop_position(view, 1.5).is_equal_approx(target))
	pass


func eclipses_become_the_two_pearls_test() -> void:
	var formation := TaiChiFormationFlow.new()
	var tree := TaiChiEvolutionFlow.new()
	for view: Vector2 in [Vector2(390, 844), Vector2(800, 600), Vector2(1920, 1080), Vector2(2048, 720)]:
		var center := formation.symbol_center(view)
		var pearl := Vector2.DOWN * formation.symbol_radius(view) * 0.5
		var sun := TaiChi.Genesis.luminary(view, 4.45, 1.0, true)
		var moon := TaiChi.Genesis.luminary(view, 4.45, 1.0, false)
		assert(sun.x < center.x and sun.y < center.y)
		assert(moon.x > center.x and moon.y > center.y)
		assert((sun + moon).is_equal_approx(view))
		for index in 2:
			var light := TaiChi.Genesis.luminary(view, 6.81, 1.0, index == 0)
			var expected := center + (pearl if index == 0 else -pearl)
			tree.reset()
			assert(light.is_equal_approx(expected))
			assert(tree.source_position(view, 1, index).is_equal_approx(light))
			assert(tree.sky_position(view, index).is_equal_approx(light))
			tree.elapsed = 2.41
			var turn := tree.jade_angle(tree.elapsed)
			var offset := tree.source_position(view, 1, index) - center
			assert(tree.sky_position(view, index).is_equal_approx(center + offset.rotated(turn)))
			tree.elapsed = tree.ROW_CUES[1].y
			assert(tree.descent(index) == 1.0)
			assert(tree.sky_position(view, index).is_equal_approx(tree.node_position(view, 1, index)))
	pass


func jade_rotation_stays_inside_its_bounds_test() -> void:
	var effect := TaiChi.new()
	effect.create_fill_layer()
	effect.size = Vector2(3840, 2160)
	var birth := TaiChiOpeningFlow.REVEAL_SECONDS + TaiChiDualityFlow.TRANSITION_SECONDS + TaiChiFormationFlow.TRANSITION_SECONDS
	assert(is_equal_approx(birth, TaiChi.Genesis.BIRTH))
	effect.advance_timeline(birth + 0.5 * TaiChiEvolutionFlow.SPIN_SECONDS)
	effect.update_fill_layer()
	var angle: float = effect.fill_material.get_shader_parameter("birth_rotation")
	assert(is_equal_approx(angle, -PI))
	assert(effect.fill_layer.rotation == 0.0)
	var view := effect.size / TaiChi.art_scale(effect.size)
	var center := effect.tai_chi_evolution_flow.symbol_center(view)
	assert(effect.fill_layer.get_rect().get_center().is_equal_approx(center * 2.0))
	effect.advance_timeline(0.5 * TaiChiEvolutionFlow.SPIN_SECONDS + 0.001)
	effect.update_fill_layer()
	assert(effect.fill_material.get_shader_parameter("birth_rotation") == 0.0)
	assert(is_equal_approx(TaiChi.Genesis.jade_angle(effect.scroll_time), -TAU))
	assert(effect.tai_chi_evolution_flow.row_progress(1) > 0.0)
	effect.free()
	pass


func inherited_lines_and_new_top_strokes_test() -> void:
	var tree := TaiChiEvolutionFlow.new()
	var values := [[], tree.DUALITY_VALUES, tree.FOUR_IMAGE_VALUES, TaiChiHexagramCatalog.TRIGRAM_VALUES]
	tree.begin()
	tree.advance(tree.TRANSITION_SECONDS)
	for view: Vector2 in [Vector2(390, 844), Vector2(320, 320), Vector2(1920, 1080), Vector2(2048, 720)]:
		for row in range(1, tree.ROW_COUNT):
			var count := 1 << row
			var pitch := tree.content_area(view).size.x / count
			assert(tree.symbol_width(view) < pitch)
			for index in count:
				var value: int = values[row][index]
				var source := tree.source_position(view, row, index)
				var target := tree.node_position(view, row, index)
				assert((value & 1) == 1 - index % 2)
				if row > 1:
					assert((value >> 1) == values[row - 1][index >> 1])
					assert(source.is_equal_approx(tree.node_position(view, row - 1, index >> 1)))
				assert(tree.Lineage.branch_point(source, target, 0.0).is_equal_approx(source))
				assert(tree.Lineage.branch_point(source, target, 1.0).is_equal_approx(target))
				assert(target.y - tree.name_offset(view) > 0.5 * tree.name_size(view))
				assert(source.y > target.y)
				if row == 3:
					var dir := Vector2.from_angle(TaiChiHexagramCatalog.compass_angle_from_trigram(index))
					var ring := 0.5 * view + dir * minf(view.x, view.y) * TaiChiHexagramCatalog.ORBIT_RADIUS_RATIO
					assert(TaiChiBaguaFlow.flight_position(view, target, ring, index, 0.0).is_equal_approx(target))
					assert(TaiChiBaguaFlow.flight_position(view, target, ring, index, 1.0).is_equal_approx(ring))
	pass


func constellation_centers_and_seven_lights_test() -> void:
	var tree := TaiChiEvolutionFlow.new()
	tree.elapsed = 9.21
	for view: Vector2 in [Vector2(390, 844), Vector2(320, 320), Vector2(1280, 720), Vector2(2048, 720)]:
		var auras := TaiChi.Asterisms.aura(view, tree.elapsed)
		assert(auras.size() == 4)
		for index in 4:
			var center := TaiChi.Asterisms.guardian_center(view, index, tree.elapsed)
			var scale := TaiChi.Asterisms.guardian_scale(view)
			var offset := Vector2(auras[index].x, auras[index].y) * minf(view.x, view.y)
			assert(center.is_equal_approx(view * 0.5 + offset))
			assert(auras[index].w == 1.0)
			assert(TaiChi.Asterisms.STARS[index].size() == 7)
			for anchor: Vector2 in TaiChi.Asterisms.STARS[index]:
				var pos := center + anchor * scale
				assert(Rect2(Vector2.ZERO, view).has_point(pos))
				assert(pos.y < tree.row_y(view, 2) - tree.name_offset(view))
			assert(TaiChi.Asterisms.depart(index, tree.ROW_CUES[3].y) == 1.0)
	pass


func three_verses_follow_their_own_lines_test() -> void:
	var tree := TaiChiEvolutionFlow.new()
	for row in range(1, 4):
		var cue: Vector2 = tree.ROW_CUES[row]
		tree.elapsed = cue.x
		assert(tree.verse_index() == row - 1)
		if row > 1:
			assert(tree.verse_opacity() == 0.0)
		tree.elapsed = lerpf(cue.x, cue.y, 0.52)
		assert(tree.verse_opacity() == 1.0)
		var count := 1 << row
		var last := 1.0
		for index in count:
			var local := tree.item_progress(tree.row_progress(row), index, count)
			assert(local <= last and local >= 0.0)
			last = local
		tree.elapsed = cue.y
		assert(tree.item_progress(tree.row_progress(row), count - 1, count) == 1.0)
	pass


func both_koi_enter_the_inner_ring_test() -> void:
	for view: Vector2 in [Vector2(390, 844), Vector2(320, 320), Vector2(1920, 1080)]:
		var side := minf(view.x, view.y)
		for frame in 140:
			var time := 11.12 + frame * 0.12
			var gather := smoothstep(23.25, 25.51, time)
			var pool := TaiChi.Koi.pond(view, time, gather)
			var heads := TaiChi.Koi.swim(view, time, gather)
			var yin := Vector2(heads.x, heads.y)
			var yang := Vector2(heads.z, heads.w)
			assert(yin.lerp(yang, 0.5).is_equal_approx(Vector2(pool.x, pool.y)))
			assert(Rect2(Vector2.ZERO, view).has_point(yin) and Rect2(Vector2.ZERO, view).has_point(yang))
			if gather == 1.0:
				assert(is_equal_approx(yin.distance_to(view * 0.5), side * 0.184))
				assert(is_equal_approx(yang.distance_to(view * 0.5), side * 0.184))
	pass


func seals_and_names_stay_clear_in_flight_test() -> void:
	var flow := TaiChiBaguaFlow.new()
	assert(flow.seals.size() == TaiChiHexagramCatalog.TRIGRAM_COUNT)
	assert(flow.FLIGHT_CURVES.size() == flow.seals.size())
	var tree := TaiChiEvolutionFlow.new()
	tree.begin()
	tree.advance(tree.TRANSITION_SECONDS)
	for view: Vector2 in [Vector2(180, 320), Vector2(390, 844), Vector2(540, 1520), Vector2(640, 480),
			Vector2(960, 640), Vector2(1920, 1080), Vector2(2048, 720), Vector2(2400, 540)]:
		flow.begin()
		for frame in 175:
			flow.position_seals(view, tree)
			var center := flow.taiji_center(view, tree)
			var jade := flow.taiji_radius(view, tree)
			for a in flow.seals:
				if frame == 0:
					assert(a.position.is_equal_approx(tree.node_position(view, 3, a.index)))
					assert(is_equal_approx(a.radius, tree.socket_radius(view, 3)))
					assert(is_equal_approx(a.width, tree.symbol_width(view)))
				var half := a.font_size * 0.5
				assert(Rect2(Vector2.ZERO, view).grow(-half).has_point(a.label))
				assert(a.position.distance_to(center) > a.radius + jade)
				assert(a.label.distance_to(center) > half + jade)
				for b in flow.seals:
					if a.index == b.index:
						continue
					assert(a.position.distance_to(b.position) > a.radius + b.radius)
					assert(a.label.distance_to(b.label) > half + b.font_size * 0.5)
					assert(a.label.distance_to(b.position) > half + b.radius)
			flow.advance(1.0 / 30.0)
	pass


func fish_skin_and_fin_mesh_indices_test() -> void:
	var koi := TaiChi.Koi
	assert(koi.SADDLES.size() == koi.JOINTS + 1)
	for part in 2:
		var rows := koi.JOINTS + 1 if part == 0 else koi.RAYS
		var cols := koi.RIB if part == 0 else koi.FIN_STEPS + 1
		var indices: PackedInt32Array = koi.faces if part == 0 else koi.fin_faces
		assert(indices.size() == 6 * (rows - 1) * (cols - 1))
		for index in indices:
			assert(index >= 0 and index < rows * cols)
	pass


func compass_burst_waits_for_all_eight_seals_test() -> void:
	var effect := TaiChi.new()
	effect.advance_timeline(TaiChi.Genesis.LOCK - 0.14)
	var flow := effect.tai_chi_bagua_flow
	assert(flow.active and flow.frame_progress() < 1.0)
	for i in 8:
		assert(flow.trigram_progress(i) == 1.0)
	effect.advance_timeline(0.14)
	assert(flow.frame_progress() == 1.0)
	assert(flow.taiji_progress() == 1.0)
	assert(not effect.tai_chi_carousel_flow.active)
	effect.free()
	pass


func star_field_and_water_follow_the_same_frame_on_resize_test() -> void:
	var effect := TaiChi.new()
	effect.genesis.create(effect)
	effect.create_fill_layer()
	effect.advance_timeline(16.95)
	var material := effect.genesis.material
	for screen: Vector2 in [Vector2(1920, 1080), Vector2(390, 844), Vector2(320, 320), Vector2(3840, 2160)]:
		effect.size = screen
		effect.on_resized()
		var scale := TaiChi.art_scale(screen)
		var view := screen / scale
		var side := minf(view.x, view.y)
		var center := view * 0.5
		assert(is_equal_approx(effect.scroll_time, 16.95))
		assert(material.get_shader_parameter("view") == view)
		var jade: Vector4 = material.get_shader_parameter("jade")
		var pixel := (center + Vector2(jade.x, jade.y) * side) * scale
		assert(pixel.is_equal_approx(effect.fill_layer.get_rect().get_center()))
		assert(is_equal_approx(jade.z * side * scale * TaiChi.FILL_EXTENT, effect.fill_layer.size.x * 0.5))
		var stars: PackedVector4Array = material.get_shader_parameter("auras")
		assert(stars.size() == 4)
		for i in 4:
			var point := center + Vector2(stars[i].x, stars[i].y) * side
			var expected := TaiChi.Asterisms.guardian_center(view, i, effect.tai_chi_evolution_flow.elapsed)
			assert(point.is_equal_approx(expected))
		var wakes: PackedVector4Array = material.get_shader_parameter("wakes")
		assert(wakes.size() == 3)
		for i in 3:
			var spawn := (floorf(effect.scroll_time * 1.86) - i) / 1.86
			var heads := TaiChi.Koi.swim(view, spawn, 0.0)
			var offset := Vector4(center.x, center.y, center.x, center.y)
			assert((offset + wakes[i] * side).is_equal_approx(heads))
	effect.free()
	pass


func intro_layer_disappears_and_resets_on_reuse_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var host := Control.new()
	tree.root.add_child(host)
	host.size = Vector2(1600, 900)
	var effect := TaiChi.new()
	host.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assert(effect.size == host.size)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var layer := effect.genesis.layer
	assert(not layer.visible and layer.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(layer.z_index < effect.fill_layer.z_index)
	effect._process(TaiChi.Genesis.ARRIVAL)
	assert(layer.visible)
	assert(is_equal_approx(effect.genesis.material.get_shader_parameter("drop_time"), TaiChi.Genesis.ARRIVAL))
	effect._process(TaiChi.Genesis.LOCK - effect.scroll_time)
	var impact: Vector2 = effect.genesis.material.get_shader_parameter("impact")
	assert(is_zero_approx(impact.y))
	assert(layer.visible)
	effect._process(TaiChi.Genesis.END + 0.01 - effect.scroll_time)
	assert(effect.tai_chi_carousel_flow.active and not layer.visible)
	effect._process(110.0)
	assert(not layer.visible)
	effect.on_agent_start(5)
	assert(not layer.visible and effect.stage_index == 0)
	effect._process(0.36)
	assert(layer.visible and not effect.fill_layer.visible)
	assert(effect.genesis.material.get_shader_parameter("growth") == Vector4.ZERO)
	host.free()
	pass
