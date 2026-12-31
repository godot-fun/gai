static func visual_type_is_registered_test() -> void:
	var effect := Visuals.create(Visuals.Type.READING_LOUPE)
	assert(effect != null)
	assert(effect.get_script() == ReadingLoupe)
	effect.free()
	pass


static func visual_script_instantiates_test() -> void:
	var effect: Variant = ReadingLoupe.new()
	assert(effect.get_script() == ReadingLoupe)
	effect.free()
	pass


static func rest_sample_is_the_original_pixel_test() -> void:
	var uv := Vector2(0.31, 0.74)
	assert(ReadingLoupe.sample_uv(uv, Vector2(0.8, 0.2), Vector2.ZERO, 1.0).is_equal_approx(uv))
	assert(ReadingLoupe.view_center_uv(Vector2(0.9, 0.1), Vector2.ZERO, 1.0).is_equal_approx(Vector2(0.5, 0.5)))
	pass


static func optical_axis_stays_under_the_same_pixel_test() -> void:
	var focus := ReadingLoupe.LENS_CENTER_UV
	for zoom: float in [1.0, 1.01, 1.25, ReadingLoupe.MAX_ZOOM]:
		assert(ReadingLoupe.sample_uv(focus, focus, Vector2.ZERO, zoom).is_equal_approx(focus))
		var delta := Vector2(0.038, -0.032)
		var sample := ReadingLoupe.sample_uv(focus + delta * zoom, focus, Vector2.ZERO, zoom)
		assert(sample.is_equal_approx(focus + delta))
	pass


static func growing_reply_cannot_make_a_focused_lens_jump_back_test() -> void:
	var effect := ReadingLoupe.new()
	effect.add_approach(1.0)
	for frame in 150:
		var previous := effect.zoom
		if frame == 48:
			effect.frame_zoom = ReadingLoupe.MIN_FRAME_ZOOM
		if frame == 85:
			effect.frame_zoom = ReadingLoupe.MAX_ZOOM
		effect.step_shot(1.0 / 60.0)
		assert(effect.zoom >= previous and effect.zoom <= ReadingLoupe.MAX_ZOOM)
		assert(effect.zoom - previous < 0.04)
	assert(effect.zoom > 1.74)
	effect.free()
	pass


static func smooth_focus_and_release_across_frame_rates_test() -> void:
	var distances: Array[float] = []
	for fps in [20, 60, 144]:
		var effect := ReadingLoupe.new()
		effect.on_agent_start(1)
		effect.on_message_update(1, "reading", OpenAiClient.STREAM_KIND_REASONING)
		for frame in fps:
			effect.step_shot(1.0 / fps)
		distances.append(effect.zoom)
		effect.begin_pullback()
		for frame in fps:
			var previous := effect.zoom
			effect.step_shot(1.0 / fps)
			assert(effect.zoom <= previous + 0.00001)
		assert(effect.zoom == 1.0 and effect.engagement == 0.0)
		effect.free()
	assert(distances.max() - distances.min() < 0.01)
	pass


static func queued_run_can_resume_an_unfinished_release_test() -> void:
	var effect := ReadingLoupe.new()
	effect.on_agent_start(1)
	for frame in 60:
		effect.step_shot(1.0 / 60.0)
	effect.begin_pullback()
	effect.step_shot(0.2)
	var before := effect.zoom
	assert(before > 1.0)
	effect.on_agent_start(2)
	assert(not effect.releasing and is_equal_approx(effect.zoom, before))
	effect.step_shot(0.05)
	assert(effect.zoom >= before)
	effect.free()
	pass


static func zoom_grows_only_with_approach_test() -> void:
	# The pass-through sample has to stay under the cap; anything above MAX_ZOOM clamps to it.
	var requested_zoom: float = lerpf(ReadingLoupe.MIN_FRAME_ZOOM, ReadingLoupe.MAX_ZOOM, 0.5)
	assert(requested_zoom < ReadingLoupe.MAX_ZOOM)
	assert(is_equal_approx(ReadingLoupe.zoom_for_approach(0.0, requested_zoom), 1.0))
	assert(ReadingLoupe.zoom_for_approach(0.4, requested_zoom) > 1.0)
	assert(ReadingLoupe.zoom_for_approach(0.8, requested_zoom) > ReadingLoupe.zoom_for_approach(0.4, requested_zoom))
	assert(is_equal_approx(ReadingLoupe.zoom_for_approach(1.0, requested_zoom), requested_zoom))
	assert(is_equal_approx(ReadingLoupe.zoom_for_approach(1.0, 8.0), ReadingLoupe.MAX_ZOOM))
	pass


static func streamed_chunks_keep_approach_restrained_test() -> void:
	var effect := ReadingLoupe.new()
	effect.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.target_approach, 0.003 * 0.22))
	effect.target_approach = 0.0
	effect.on_message_update(1, "a".repeat(10), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.target_approach, 0.016 * 0.22))
	effect.target_approach = 0.0
	effect.on_message_update(1, "a".repeat(1000), OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.target_approach, 0.040 * 0.22))
	effect.free()
	pass


static func fit_zoom_fills_the_short_bubble_on_screen_test() -> void:
	var bubble := Rect2(200.0, 500.0, 800.0, 180.0)
	var viewport := Vector2(1600.0, 900.0)
	var zoom: float = ReadingLoupe.fit_zoom_for_rect(bubble, viewport)
	assert(is_equal_approx(zoom, ReadingLoupe.MAX_ZOOM))
	assert(zoom > ReadingLoupe.MIN_FRAME_ZOOM)
	pass


static func fit_zoom_keeps_a_visible_punch_on_large_bubbles_test() -> void:
	var zoom: float = ReadingLoupe.fit_zoom_for_rect(Rect2(80.0, 40.0, 1400.0, 800.0), Vector2(1600.0, 900.0))
	assert(is_equal_approx(zoom, ReadingLoupe.MIN_FRAME_ZOOM))
	pass


static func fit_zoom_never_exceeds_the_cap_test() -> void:
	var zoom: float = ReadingLoupe.fit_zoom_for_rect(Rect2(10.0, 10.0, 40.0, 20.0), Vector2(1600.0, 900.0))
	assert(is_equal_approx(zoom, ReadingLoupe.MAX_ZOOM))
	pass


static func scan_ping_pongs_left_then_right_test() -> void:
	var forward: Vector2 = ReadingLoupe.scan_step(0.0, 1.0, 0.5, 1.0)
	assert(is_equal_approx(forward.x, 0.5))
	assert(is_equal_approx(forward.y, 1.0))
	var hit_right: Vector2 = ReadingLoupe.scan_step(0.9, 1.0, 0.5, 1.0)
	assert(is_equal_approx(hit_right.x, 1.0))
	assert(is_equal_approx(hit_right.y, -1.0))
	var backward: Vector2 = ReadingLoupe.scan_step(1.0, -1.0, 0.5, 1.0)
	assert(is_equal_approx(backward.x, 0.5))
	assert(is_equal_approx(backward.y, -1.0))
	var hit_left: Vector2 = ReadingLoupe.scan_step(0.1, -1.0, 0.5, 1.0)
	assert(is_equal_approx(hit_left.x, 0.0))
	assert(is_equal_approx(hit_left.y, 1.0))
	pass


static func scan_resets_only_for_a_new_entry_test() -> void:
	assert(ReadingLoupe.scan_should_reset(0, 12))
	assert(ReadingLoupe.scan_should_reset(12, 34))
	assert(not ReadingLoupe.scan_should_reset(12, 12))
	assert(not ReadingLoupe.scan_should_reset(12, 0))
	pass


static func lens_center_is_the_fixed_viewport_point_test() -> void:
	assert(ReadingLoupe.LENS_CENTER_UV.is_equal_approx(Vector2(0.4, 0.6)))
	pass


static func bubble_focus_stays_at_horizontal_center_test() -> void:
	var bubble := Rect2(200.0, 400.0, 800.0, 200.0)
	var viewport := Vector2(1600.0, 900.0)
	var center: Vector2 = ReadingLoupe.bubble_focus_uv(bubble, viewport, 3.0)
	var left: Vector2 = ReadingLoupe.scan_focus_uv(bubble, viewport, 3.0, 0.0)
	var right: Vector2 = ReadingLoupe.scan_focus_uv(bubble, viewport, 3.0, 1.0)
	assert(is_equal_approx(center.x, lerpf(left.x, right.x, 0.5)))
	assert(is_equal_approx(center.y, left.y))
	pass


static func focus_moves_at_constant_speed_test() -> void:
	var start := Vector2(0.20, 0.30)
	var target := Vector2(0.80, 0.70)
	var first: Vector2 = ReadingLoupe.step_focus(start, target, 0.25)
	var second: Vector2 = ReadingLoupe.step_focus(first, target, 0.25)
	var expected := ReadingLoupe.FOCUS_SPEED * 0.25
	assert(is_equal_approx(start.distance_to(first), expected))
	assert(is_equal_approx(first.distance_to(second), expected))
	pass


static func focus_speed_does_not_depend_on_distance_test() -> void:
	var start := Vector2(0.20, 0.40)
	var far := Vector2(0.90, 0.80)
	var near := start + (far - start).normalized() * 0.05
	var far_step: Vector2 = ReadingLoupe.step_focus(start, far, 0.10)
	var near_step: Vector2 = ReadingLoupe.step_focus(start, near, 0.10)
	assert(is_equal_approx(start.distance_to(far_step), start.distance_to(near_step)))
	assert(is_equal_approx(start.distance_to(far_step), ReadingLoupe.FOCUS_SPEED * 0.10))
	pass


static func focus_holds_scan_until_the_lens_arrives_test() -> void:
	assert(ReadingLoupe.focus_is_traveling(Vector2(0.2, 0.2), Vector2(0.8, 0.7)))
	assert(not ReadingLoupe.focus_is_traveling(Vector2(0.5, 0.5), Vector2(0.501, 0.500)))
	pass


func focus_advances_each_frame_without_horizontal_scan_test() -> void:
	var effect: Variant = ReadingLoupe.new()
	effect.focus_uv = Vector2(0.10, 0.20)
	effect.target_focus_uv = Vector2(0.80, 0.70)
	var start := effect.focus_uv as Vector2
	for _index in range(12):
		effect.step_shot(1.0 / 60.0)
	assert(is_equal_approx(start.distance_to(effect.focus_uv), ReadingLoupe.FOCUS_SPEED * 12.0 / 60.0))
	effect.free()
	pass


func approach_never_retreats_during_the_shot_test() -> void:
	var effect: Variant = ReadingLoupe.new()
	effect.add_approach(0.35)
	effect.step_shot(1.0 / 60.0)
	var after_first: float = effect.approach
	assert(after_first > 0.0)
	effect.reasoning_rate = 0.0
	for _index in range(12):
		effect.step_shot(1.0 / 60.0)
		assert(effect.approach + 0.00001 >= after_first)
		after_first = effect.approach
	effect.free()
	pass


func reasoning_advances_faster_than_silence_test() -> void:
	var quiet: Variant = ReadingLoupe.new()
	var thinking: Variant = ReadingLoupe.new()
	thinking.reasoning_rate = 1.0
	for _index in range(24):
		quiet.step_shot(1.0 / 60.0)
		thinking.step_shot(1.0 / 60.0)
	assert(thinking.approach > quiet.approach)
	quiet.free()
	thinking.free()
	pass


static func scan_step_still_ping_pongs_for_legacy_helpers_test() -> void:
	var hit_right: Vector2 = ReadingLoupe.scan_step(0.98, 1.0, 0.2, 1.0)
	assert(is_equal_approx(hit_right.x, 1.0))
	assert(is_equal_approx(hit_right.y, -1.0))
	pass


func pullback_is_the_only_way_out_test() -> void:
	var effect: Variant = ReadingLoupe.new()
	effect.approach = 0.72
	effect.target_approach = 0.72
	effect.begin_pullback()
	assert(effect.releasing)
	for _index in range(120):
		effect.step_shot(1.0 / 60.0)
	assert(effect.approach < 0.05)
	effect.free()
	pass


func shader_surface_enters_tree_test() -> void:
	var effect: Variant = ReadingLoupe.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.loupe_material != null)
	assert(effect.loupe_material.shader != null)
	effect.queue_free()
	await scene_tree.process_frame
	pass


func mount_loupe(view: SubViewport) -> ReadingLoupe:
	var layer := VisualLayer.new()
	view.add_child(layer)
	var effect := SimulateAgent.prepare_effect(layer, Visuals.Type.READING_LOUPE) as ReadingLoupe
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	return effect


func preview_starts_on_the_button_label_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1080, 680))
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.position = Vector2(655, 240)
	button.size = Vector2(220, 46)
	button.text = "Reading Loupe"
	view.add_child(button)
	view.notify_mouse_entered()
	var motion := InputEventMouseMotion.new()
	motion.position = button.position + Vector2(25, 18)
	view.push_input(motion, true)
	assert(view.gui_get_hovered_control() == button)
	var effect := mount_loupe(view)
	assert((effect.focus_uv * effect.size).is_equal_approx(button.get_rect().get_center()))
	effect._process(0.1)
	# A suspended preview should still be able to end without another process tick.
	await effect.on_agent_end(1, "")
	assert(not effect.screen_rect.visible and effect.zoom == 1.0)
	view.free()
	pass


func visual_layer_restart_and_manual_stop_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(960, 540))
	var layer := VisualLayer.new()
	view.add_child(layer)
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.READING_LOUPE)
	layer.on_agent_start(-301)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	var effect := layer.current_effect as ReadingLoupe
	effect.fade_tween.custom_step(1.0)
	for frame in 60:
		effect._process(1.0 / 60.0)
	layer.on_session_stop(-301, "")
	assert(layer.finishing and effect.releasing)
	effect._process(0.12)
	var previous_zoom := effect.zoom
	layer.on_agent_start(-302)
	assert(layer.current_effect == effect and effect.zoom == previous_zoom)
	await tree.process_frame
	assert(not layer.finishing and not effect.releasing and effect.visible)
	await layer.on_session_stop(-302, "Stop.")
	assert(effect.release_duration == ReadingLoupe.STOP_SECONDS)
	assert(effect.zoom == 1.0 and not effect.screen_rect.visible)
	effect.fade_tween.custom_step(1.0)
	assert(not effect.visible)
	view.free()
	pass


func visible_transcript_and_pointer_handoff_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1000, 700))
	var scroll := Control.new()
	scroll.position = Vector2(280, 56)
	scroll.size = Vector2(720, 480)
	view.add_child(scroll)
	var transcript := Control.new()
	transcript.name = "ChatListsContainer"
	scroll.add_child(transcript)
	var list := VBoxContainer.new()
	transcript.add_child(list)
	for index in 96:
		var bubble := AgentBubble.new()
		bubble.custom_minimum_size = Vector2(680, 180)
		list.add_child(bubble)
	var cached := list.duplicate() as VBoxContainer
	cached.hide()
	transcript.add_child(cached)
	await tree.process_frame
	await tree.process_frame
	var effect := mount_loupe(view)
	assert(effect.frame_control == list.get_child(2))
	assert(scroll.get_global_rect().has_point(effect.focus_uv * effect.size))
	list.position.y = -(list.get_child(60) as Control).position.y
	effect.refresh_frame_control()
	assert(effect.frame_control == list.get_child(62))
	list.position.y = scroll.size.y - list.size.y
	effect.refresh_frame_control()
	assert(effect.frame_control == list.get_child(-1))
	list.position.y = 0.0
	list.get_child(48).hide()
	effect.refresh_frame_control()
	assert(effect.frame_control == list.get_child(2))
	var original := effect.focus_uv
	for frame in 60:
		effect._process(1.0 / 60.0)
	assert(effect.focus_uv.is_equal_approx(original))
	assert(effect.screen_rect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.magnification.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(1, 1)
	motion.position = effect.screen_rect.get_rect().get_center()
	view.push_input(motion, true)
	assert(effect.following)
	motion.position = Vector2(897, 230)
	view.push_input(motion, true)
	for frame in 15:
		effect._process(1.0 / 60.0)
	# A second, fast movement must still hit exactly the pixel under the pointer
	# while the metal frame lags by a few pixels.
	motion.position = Vector2(793, 279)
	view.push_input(motion, true)
	effect._process(1.0 / 60.0)
	var source: Vector2 = effect.loupe_material.get_shader_parameter("focus_uv")
	var center: Vector2 = effect.loupe_material.get_shader_parameter("center_uv")
	var offset := motion.position - center * effect.size
	assert(offset.length() > 0.1 and offset.length() < 0.4 * ReadingLoupe.LENS_RADIUS * effect.size.y)
	assert((source * effect.size + offset / effect.zoom).distance_to(motion.position) < 0.01)
	motion.position = Vector2(60, 200)
	view.push_input(motion, true)
	assert(not effect.following)
	list.hide()
	cached.show()
	# A previously hidden VBox receives its first child layout on the next frame.
	await tree.process_frame
	await tree.process_frame
	for frame in 24:
		effect._process(1.0 / 60.0)
	assert(effect.pointer_weight == 0.0)
	assert(effect.frame_control == cached.get_child(2))
	list.free()
	cached.free()
	effect.refresh_frame_control()
	assert(effect.frame_control == null)
	view.free()
	pass


func glass_allows_clicks_and_text_selection_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var button := Button.new()
	button.toggle_mode = true
	button.position = Vector2(260, 215)
	button.size = Vector2(120, 44)
	view.add_child(button)
	var field := LineEdit.new()
	field.text = "The real text under the lens stays selectable."
	field.editable = false
	field.position = Vector2(220, 280)
	field.size = Vector2(400, 44)
	view.add_child(field)
	var effect := mount_loupe(view)
	for frame in 60:
		effect._process(1.0 / 60.0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_rect().get_center()
	click.pressed = true
	view.push_input(click, true)
	click.pressed = false
	view.push_input(click, true)
	assert(button.button_pressed)
	click.position = Vector2(245, 300)
	click.pressed = true
	view.push_input(click, true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(160, 0)
	drag.position = click.position + drag.relative
	view.push_input(drag, true)
	assert(not effect.following)
	click.position = drag.position
	click.pressed = false
	view.push_input(click, true)
	assert(not field.get_selected_text().is_empty())
	view.free()
	pass


## Verify the actual screen read, sampling orientation, alpha and release in GL.
func bounded_glass_pixels_test() -> void:
	if OSUtils.is_headless():
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var view := SimulateAgent.create_visual_viewport(tree.root, Vector2i(800, 500))
	var paper := ColorRect.new()
	paper.color = Color(0.12, 0.18, 0.23)
	paper.size = view.size
	view.add_child(paper)
	var mark := ColorRect.new()
	mark.color = Color(0.82, 0.67, 0.43)
	mark.position = Vector2(356, 296)
	mark.size = Vector2(8, 8)
	view.add_child(mark)
	var effect := mount_loupe(view)
	await RenderingServer.frame_post_draw
	var original := view.get_texture().get_image()
	effect.add_approach(1.0)
	for frame in 120:
		effect._process(1.0 / 60.0)
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	# 40 px from the (320, 300) optical axis becomes 70 px at 1.75x.
	assert(image.get_pixel(390, 300).r > 0.75)
	assert(image.get_pixel(360, 300).r < 0.18)
	var outside := Rect2i(550, 0, 250, 500)
	assert(image.get_region(outside).get_data() == original.get_region(outside).get_data())
	effect.modulate.a = 0.0
	await RenderingServer.frame_post_draw
	assert(view.get_texture().get_image().get_data() == original.get_data())
	effect.modulate.a = 1.0
	# At the window edge the housing is clipped, but the pixel beneath
	# the pointer must still be sampled from its original position.
	effect.guide_pointer(effect.screen_rect.get_rect().get_center())
	mark.position = Vector2(789, 93)
	effect.guide_pointer(mark.get_rect().get_center())
	for frame in 20:
		effect._process(1.0 / 60.0)
	await RenderingServer.frame_post_draw
	image = view.get_texture().get_image()
	assert(image.get_pixel(793, 97).r > 0.75)
	assert(image.get_pixel(787, 97).r > 0.70)
	assert(image.get_pixel(782, 97).r < 0.18)
	mark.position = Vector2(356, 296)
	effect.begin_pullback()
	effect._process(ReadingLoupe.RELEASE_SECONDS)
	await RenderingServer.frame_post_draw
	assert(not effect.screen_rect.visible)
	assert(view.get_texture().get_image().get_data() == original.get_data())
	view.free()
	pass
