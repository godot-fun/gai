extends RefCounted

const Flow := TransformerController.Flow
const Sequence := Flow.Sequence
const Drawing := TransformerController.Drawing


static func prompt_window_and_repeated_vectors_test() -> void:
	var sample := Sequence.new()
	sample.reset("风 吹过 Wind，风")
	assert(sample.pieces == ["风", "吹", "过", "Wind", "，", "风"])
	assert(sample.spaces[1] == 1 and sample.spaces[3] == 1 and sample.spaces[4] == 0)
	assert(not sample.truncated)
	assert(sample.embeddings[0].is_equal_approx(sample.embeddings[5]))
	assert(not sample.embeddings[0].is_equal_approx(sample.embeddings[2]))
	assert(not is_equal_approx(sample.attention[0].x, sample.attention[5].x))
	sample.reset("日月".repeat(10000))
	assert(sample.pieces.size() == Sequence.CAPACITY and sample.truncated)
	sample.reset("  \r\n")
	assert(sample.query == 0 and sample.pieces.size() == 1)
	assert(sample.attention[0] == Vector4(1, 1, 1, 0))
	pass


static func each_head_normalizes_over_prefix_only_test() -> void:
	var sample := Sequence.new()
	sample.reset("光照在水面上，波纹闪闪。")
	for query in sample.pieces.size():
		sample.focus(query)
		var mass := Vector4.ZERO
		for i in Sequence.CAPACITY:
			var weight := sample.attention[i]
			if i > query:
				assert(weight == Vector4.ZERO)
			else:
				assert(weight.x > 0.0 and weight.y > 0.0 and weight.z > 0.0)
			mass += weight
		assert(mass.is_equal_approx(Vector4(1, 1, 1, 0)))
		var probability := 0.0
		for value in sample.spectrum:
			assert(value > 0.0)
			probability += value
		assert(is_equal_approx(probability, 1.0))
	pass


static func suffix_cannot_change_inspected_position_test() -> void:
	var first := Sequence.new()
	var second := Sequence.new()
	first.reset("月光落在湖上")
	second.reset("月光照亮山谷")
	first.focus(1)
	second.focus(1)
	assert(first.attention == second.attention)
	assert(first.layers == second.layers)
	assert(first.spectrum == second.spectrum)
	first.focus(5)
	second.focus(5)
	assert(first.spectrum != second.spectrum)
	pass


static func each_causal_row_and_residual_has_a_complete_prefix_test() -> void:
	var sample := Sequence.new()
	sample.reset("从两个方向同时看见月光与水波")
	assert(Sequence.row(Sequence.CAPACITY) == Sequence.PAIRS)
	for i in sample.pieces.size():
		sample.focus(i)
		var mass := Vector4.ZERO
		for j in i + 1:
			var weight := sample.links[Sequence.row(i) + j]
			mass += weight
			assert(weight == sample.attention[j])
		assert(mass.is_equal_approx(Vector4(1, 1, 1, 0)))
		for depth in Sequence.LAYERS:
			assert(sample.layers[depth] == sample.history[i * Sequence.LAYERS + depth])
			assert(sample.layers[depth].is_normalized())
		assert(sample.entropy > 0.0 and sample.entropy < 1.0)
	var previous := sample.history.duplicate()
	sample.reset("短")
	for i in range(Sequence.LAYERS, previous.size()):
		assert(sample.history[i] == Vector4.ZERO)
	for i in range(1, Sequence.PAIRS):
		assert(sample.links[i] == Vector4.ZERO)
	pass


static func same_last_piece_can_diverge_without_changing_its_embedding_test() -> void:
	var left := Sequence.new()
	var right := Sequence.new()
	left.reset("海上生明月")
	right.reset("现在是几月")
	assert(left.query == right.query and left.embeddings[left.query] == right.embeddings[right.query])
	assert(left.layers != right.layers and left.attention != right.attention)
	assert(left.spectrum != right.spectrum and left.context != right.context)
	var prefix := left.context
	var scores := left.spectrum.duplicate()
	left.append_batch(PackedStringArray(["，", "天"]), false)
	left.focus(4)
	assert(left.context == prefix and left.spectrum == scores)
	pass


static func long_wait_returns_to_the_word_only_on_content_test() -> void:
	var flow := Flow.new()
	flow.start(8, "月")
	var strongest := 0.0
	for frame in 1000:
		flow.advance(1.0 / 60.0)
		if frame > 600:
			strongest = maxf(strongest, flow.network())
		assert(flow.depth() >= 0.0 and flow.depth() <= Sequence.LAYERS - 1)
		assert(flow.selected.is_empty())
	assert(strongest > 0.96 and flow.step() == 3)
	flow.receive(8, "光", OpenAiClient.STREAM_KIND_CONTENT)
	for frame in 33:
		flow.advance(1.0 / 60.0)
	assert(flow.selected == "光" and flow.network() < 0.05)
	assert(flow.sequence.pieces == ["月"])
	pass


static func long_prompts_do_not_delay_the_opening_test() -> void:
	for prompt: String in ["", "短", "a mixed prompt 你好".repeat(1024)]:
		var flow := Flow.new()
		flow.start(9, prompt)
		var stages: Array[int] = []
		for frame in 600:
			if not stages.has(flow.step()):
				stages.append(flow.step())
			flow.advance(1.0 / 60.0)
		assert(stages == [0, 1, 2, 3, 4])
		assert(flow.selected.is_empty() and flow.sequence.emitted == 0)
	pass


static func reasoning_and_other_sessions_never_supply_display_words_test() -> void:
	var flow := Flow.new()
	flow.start(11, "问")
	flow.receive(11, "private", OpenAiClient.STREAM_KIND_REASONING)
	flow.receive(12, "other", OpenAiClient.STREAM_KIND_CONTENT)
	assert(flow.reasoning > 0.0 and flow.content > 0.0)
	assert(flow.answer.is_empty() and flow.pending.is_empty())
	flow.opening = Flow.LAYER_END
	flow.advance(0.1)
	assert(flow.selected.is_empty() and flow.sequence.pieces == ["问"])
	pass


static func content_must_land_before_it_can_change_the_context_test() -> void:
	var flow := Flow.new()
	flow.start(7, "海上生明月，")
	flow.receive(7, "天", OpenAiClient.STREAM_KIND_CONTENT)
	flow.opening = Flow.LAYER_END
	flow.advance(0.02)
	var scores := flow.sequence.spectrum.duplicate()
	assert(flow.selected == "天" and flow.step() == 5)
	var landing := Drawing.port(6, 7)
	assert(flow.feedback_position(landing).is_equal_approx(Flow.EXIT))
	flow.advance(0.5 * Flow.FLIGHT_TIME)
	assert(flow.sequence.emitted == 0)
	assert(flow.sequence.spectrum == scores)
	flow.advance(0.5 * Flow.FLIGHT_TIME)
	assert(flow.feedback_position(landing).is_equal_approx(landing))
	assert(flow.selected.is_empty() and flow.sequence.pieces[-1] == "天")
	assert(flow.sequence.spectrum != scores)
	assert(flow.sequence.emitted == 1 and flow.landing == 1.0)
	pass


static func long_stream_is_bounded_and_retains_latest_piece_test() -> void:
	var flow := Flow.new()
	flow.start(1, "过去".repeat(50))
	flow.opening = Flow.LAYER_END
	for i in 100:
		flow.receive(1, "fragment ".repeat(80) + str(i), OpenAiClient.STREAM_KIND_CONTENT)
		flow.advance(0.12)
		assert(flow.pending.length() <= Flow.TAIL_LIMIT)
		assert(flow.answer.length() <= Flow.TAIL_LIMIT)
		assert(flow.sequence.pieces.size() == Sequence.CAPACITY)
	flow.advance(Flow.FLIGHT_TIME)
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.sequence.position > 0 and flow.sequence.pieces[-1] == "99")
	assert(flow.selected.is_empty() and flow.pending.is_empty())
	pass


static func bursts_preserve_order_and_join_split_words_test() -> void:
	var flow := Flow.new()
	flow.start(7, "诗")
	flow.opening = Flow.LAYER_END
	flow.receive(7, "天涯共此时。", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.1)
	assert(flow.selected == "共此时。" and flow.sequence.pieces == ["诗"])
	flow.receive(7, " Moon", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.sequence.pieces == ["诗", "天", "涯", "共", "此", "时", "。"])
	assert(flow.selected == "Moon")
	flow.receive(7, "light shines.", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.selected == "shines." and flow.continuation)
	flow.advance(Flow.FLIGHT_TIME)
	assert(flow.sequence.pieces.slice(-3) == ["Moonlight", "shines", "."])
	assert(flow.answer == "天涯共此时。 Moonlight shines.")
	flow.advance(1.0)
	assert(flow.step() == 4)
	pass


static func instant_completion_traverses_all_stages_with_a_fixed_budget_test() -> void:
	var flow := Flow.new()
	flow.start(3, "海上生明月，")
	flow.receive(3, "天涯共此时。", OpenAiClient.STREAM_KIND_CONTENT)
	flow.close(0.66, true)
	flow.receive(3, "late", OpenAiClient.STREAM_KIND_CONTENT)
	var stages: Array[int] = []
	for frame in 150:
		if not stages.has(flow.step()):
			stages.append(flow.step())
		flow.advance(1.0 / 60.0)
	assert(stages == [0, 1, 2, 3, 4, 5])
	assert(flow.answer == "天涯共此时。" and flow.sequence.emitted == 6)
	assert(flow.closing == 1.0)
	pass


static func switching_while_inspecting_clears_partial_text_test() -> void:
	var flow := Flow.new()
	flow.start(7, "请续写诗句")
	flow.opening = Flow.LAYER_END
	flow.inspect(3)
	assert(flow.sequence.query == 3)
	flow.receive(7, "partial", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.01)
	flow.detach(7)
	flow.start(8, "短")
	flow.inspect(3)
	assert(flow.hover == -1 and flow.sequence.query == 0)
	assert(flow.selected.is_empty() and flow.incoming.is_empty() and flow.word_end.is_empty())
	flow.receive(8, "new", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.01)
	assert(flow.selected == "new" and not flow.continuation)
	pass


static func ports_stay_ordered_across_both_layouts_test() -> void:
	for live: bool in [false, true]:
		for count in range(1, Sequence.CAPACITY + 1):
			var previous := Vector2.ZERO
			for i in count:
				var p := Drawing.port(i, count, live)
				assert(Rect2(Vector2.ZERO, Drawing.SIZE).has_point(p))
				assert(p.x - previous.x > Typography.HEADLINE_LARGE)
				assert(p.y < Drawing.Lettering.STEPS_Y - 42.0)
				previous = p
			var first := Drawing.port(0, count, live)
			assert(is_equal_approx(first.x + previous.x, Drawing.SIZE.x))
	pass


static func preview_chapter_hits_only_target_visible_captions_test() -> void:
	var text := Drawing.Lettering.new()
	var flow := Flow.new()
	flow.start(1, "海上生明月，")
	text.flow = flow
	var center := Vector2(Drawing.SIZE.x * 0.5, text.STEPS_Y)
	assert(text.chapter_at(center) == -1)
	text.guided = true
	assert(not text.captions and text.chapter_at(center) == -1)
	text.captions = true
	for scale: float in [1.0, 1.4]:
		text.zoom = scale
		for i in Flow.STEPS.size():
			var label := center + Vector2((i - 2.5) * text.STEP_PITCH * sqrt(scale), 31.0)
			assert(text.chapter_at(label) == i)
			assert(text.chapter_at(label - Vector2(0, 100)) == -1)
	text.comparing = true
	assert(text.chapter_at(center + Vector2(2.5 * text.STEP_PITCH * sqrt(text.zoom), 0.0)) == -1)
	text.captions = false
	assert(text.chapter_at(center) == -1)
	text.captions = true
	flow.close(1.0)
	assert(text.chapter_at(center) == -1)
	text.free()
	pass


static func concurrent_calls_with_equal_ids_are_isolated_test() -> void:
	var flow := Flow.new()
	flow.start(41, "one")
	flow.begin_tool(41, "same", "read_file")
	flow.begin_tool(42, "same", "write_file")
	flow.end_tool(42, "same", true)
	flow.advance(0.4)
	assert(flow.tool_motion[0].z < 0.0 and flow.tool_motion[0].w == 0.0)
	assert(flow.tool_motion[1].z > 0.0 and flow.tool_motion[1].w == 1.0)
	flow.receive(41, "reply", OpenAiClient.STREAM_KIND_CONTENT)
	flow.detach(41)
	assert(flow.tools[0] == null and flow.tools[1] != null)
	assert(flow.session == 0 and flow.answer.is_empty() and flow.pending.is_empty())
	flow.begin_tool(42, "same", "read_file")
	assert(flow.tools[0] == null and flow.tools[1].resolved < 0.0)
	flow.end_tool(42, "same", false)
	flow.advance(Flow.TOOL_HOLD)
	assert(flow.tools[1] == null and flow.tool_motion[1] == Vector4.ZERO)
	for i in 50:
		flow.begin_tool(i, str(i), "read_file")
		flow.advance(0.1)
	assert(flow.tools.size() == Flow.TOOL_SLOTS)
	pass


static func complete_animation_switch_is_global_test() -> void:
	TransformerController.complete_animation_on_agent_end = true
	var first := TransformerController.new()
	var second := TransformerController.new()
	assert(first.complete_animation_on_agent_end)
	assert(second.complete_animation_on_agent_end)
	TransformerController.complete_animation_on_agent_end = false
	first.free()
	second.free()
	pass


static func handover_discards_the_previous_glyph_plate_test() -> void:
	var scene := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	scene.root.add_child.call_deferred(effect)
	await scene.process_frame
	effect.begin_prompt(71, "旧文本")
	effect.set_process(false)
	var plate := effect.drawing.imprint
	assert(plate.pieces == ["旧", "文", "本"])
	var shared := effect.flow
	shared.detach(71)
	shared.start(72, "next")
	effect.drawing.expose(shared)
	assert(plate.pieces == ["next"] and plate.word.is_empty())
	assert(plate.bounds[0].w > 0.0 and plate.bounds[1] == Vector4.ZERO)
	shared.opening = Flow.LAYER_END
	shared.receive(72, "hidden", OpenAiClient.STREAM_KIND_REASONING)
	effect.drawing.expose(shared)
	assert(plate.word.is_empty() and plate.reply.is_empty())
	shared.receive(72, "captured", OpenAiClient.STREAM_KIND_CONTENT)
	shared.advance(0.01)
	effect.drawing.expose(shared)
	assert(plate.word == "captured" and plate.word_rect.w > 0.0)
	effect.drawing.stop()
	assert(plate.word.is_empty() and plate.pieces.is_empty() and plate.reply.is_empty())
	effect.queue_free()
	await scene.process_frame
	pass


static func impact_eases_in_and_paused_uniforms_stay_still_test() -> void:
	var scene := Engine.get_main_loop() as SceneTree
	var effect := TransformerController.new()
	scene.root.add_child.call_deferred(effect)
	await scene.process_frame
	effect.begin_prompt(15, "海上生明月")
	effect.set_process(false)
	var flow := effect.flow
	var view := effect.drawing
	var before := view.context
	flow.opening = Flow.LAYER_END
	flow.receive(15, "天", OpenAiClient.STREAM_KIND_CONTENT)
	flow.advance(0.01)
	flow.advance(Flow.FLIGHT_TIME - 0.01)
	view.expose(flow)
	assert(view.context.is_equal_approx(before))
	flow.advance(0.02)
	view.expose(flow)
	var goal := flow.sequence.context
	var first := view.context
	assert(first.distance_to(before) > 0.0)
	assert(first.distance_to(before) < 0.02 * goal.distance_to(before))
	var layer := view.layers[-1]
	var activity := view.activity
	view.lettering.captions = true
	view.expose(flow)
	assert(view.context == first and view.layers[-1] == layer and view.activity == activity)
	flow.inspect(2)
	view.expose(flow)
	assert(view.weights[3].is_equal_approx(Vector4.ZERO))
	assert(view.context.is_equal_approx(flow.sequence.context))
	effect.queue_free()
	await scene.process_frame
	pass


static func restart_during_completion_keeps_new_projection_test() -> void:
	var scene := Engine.get_main_loop() as SceneTree
	var effect := VisualControl.create_effect(VisualControl.Type.TRANSFORMER) as TransformerController
	scene.root.add_child.call_deferred(effect)
	await scene.process_frame
	effect.begin_prompt(1, "旧")
	effect.set_visual_visible(true, false)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.drawing.sheet.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.drawing.stage.gui_disable_input)
	var old := effect.flow
	effect.on_agent_end(1, "")
	assert(old.closing >= 0.0)
	effect.begin_prompt(2, "新")
	await scene.process_frame
	await scene.process_frame
	assert(effect.flow != old and effect.flow.session == 2 and effect.is_processing())
	assert(effect.flow.sequence.pieces == ["新"] and effect.flow.closing < 0.0)
	await effect.on_agent_end(2, "cancel")
	assert(not effect.is_processing() and effect.flow == null)
	assert(effect.drawing.active_flow == null and effect.drawing.lettering.flow == null)
	assert(effect.drawing.stage.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_session_detached(2)
	effect.on_message_update(2, "late", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.flow == null)
	effect.queue_free()
	await scene.process_frame
	pass
