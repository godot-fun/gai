extends RefCounted

const Preview := preload("LuminousLatticePreview.gd")
const Motion := ServalLifeCoat.Motion
const PREVIEW := preload("LuminousLatticePreview.tscn")
const OUTSIDE := Vector2(-1.0, -1.0)
const TIDE := Vector4(1.0, 0.0, 0.0, 0.0)
const CROSSING := Vector4(0.0, 1.0, 0.0, 0.0)
const KNOT := Vector4(0.0, 0.0, 1.0, 0.0)
const BLOSSOM := Vector4(0.0, 0.0, 0.0, 1.0)


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SERVAL_LIFE_COAT)
	assert(effect is ServalLifeCoat)
	effect.free()
	pass


static func locale_names_exist_test() -> void:
	var names := {"en": "Gilded Silk", "zh": "流光织锦"}
	for locale: String in names:
		var file := "res://agent/i18n/locale/%s.json" % locale
		var strings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
		assert(strings.agent.toolbar.visual_serval_life_coat == names[locale])
	pass


func shape_transitions_are_continuous_across_the_loop_test() -> void:
	var motion := Motion.new()
	var previous := motion.shape_weights()
	var seen: Array[Vector4] = []
	for step in range(2201):
		motion.flow = Motion.CYCLE * step / 2200.0
		var weights := motion.shape_weights()
		assert(weights.x >= 0.0 and weights.y >= 0.0 and weights.z >= 0.0 and weights.w >= 0.0)
		assert(is_equal_approx(weights.x + weights.y + weights.z + weights.w, 1.0))
		assert(weights.distance_to(previous) < 0.01)
		if weights in [TIDE, CROSSING, KNOT, BLOSSOM] and not seen.has(weights):
			seen.append(weights)
		previous = weights
	assert(seen == [TIDE, CROSSING, KNOT, BLOSSOM])
	assert(previous == TIDE)
	pass


func flow_is_independent_of_frame_rate_test() -> void:
	var motion := Motion.new()
	motion.feed(75, false)
	var reference := Motion.new()
	reference.feed(75, false)
	reference.advance(1.0)
	for frame in 144:
		motion.advance(1.0 / 144.0)
	assert(is_equal_approx(motion.flow, reference.flow))
	assert(is_equal_approx(motion.energy, reference.energy))
	assert(is_equal_approx(motion.momentum, reference.momentum))
	pass


func long_streams_accelerate_without_jumping_or_running_away_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.motion.advance(600.0)
	var phase := effect.motion.flow
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.motion.momentum == 0.0)
	for index in 100:
		effect.on_message_update(1, "a long chunk", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.motion.flow == phase)
	assert(effect.motion.momentum == 1.0)
	effect.motion.advance(0.1)
	assert(effect.motion.flow > phase + 0.046 and effect.motion.flow < phase + 0.092)
	effect.motion.advance(8.0)
	assert(effect.motion.energy < 0.001)
	effect.free()
	pass


func reasoning_is_quieter_than_an_answer_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.on_message_update(2, "message", OpenAiClient.STREAM_KIND_REASONING)
	var thinking := effect.motion.reasoning
	var momentum := effect.motion.momentum
	effect.on_message_update(2, "message", OpenAiClient.STREAM_KIND_CONTENT)
	assert(thinking > 0.0 and effect.motion.reasoning < thinking)
	assert(momentum > 0.0 and effect.motion.momentum - momentum > momentum)
	effect.free()
	pass


func turns_do_not_restart_a_moving_highlight_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.on_agent_start(1)
	effect.motion.advance(1.0)
	var crest := effect.motion.crest
	assert(crest > 0.0 and crest < 1.0)
	effect.on_turn_start(2)
	assert(effect.motion.crest == crest)
	effect.motion.advance(2.0)
	effect.on_message_complete(1, OpenAiUsage.new())
	assert(effect.motion.crest == 0.0)
	effect.free()
	pass


func pointer_enters_locally_leaves_a_wake_and_fades_test() -> void:
	var motion := Motion.new()
	var start := Vector2(0.05, 0.7)
	motion.follow_pointer(0.1, start, true)
	assert(motion.pointer == start and motion.wake == start)
	assert(motion.pointer_opacity > 0.0 and motion.pointer_opacity < 1.0)
	motion.follow_pointer(0.05, Vector2(0.93, start.y), true)
	assert(motion.pointer.x > motion.wake.x and motion.wake.x > start.x)
	var last := motion.pointer
	motion.follow_pointer(1.2, OUTSIDE, false)
	assert(motion.pointer == last and motion.pointer_opacity < 0.01)
	motion.follow_pointer(0.02, Vector2.ONE, true)
	assert(motion.pointer == Vector2.ONE and motion.wake == Vector2.ONE)
	pass


func tool_events_share_an_anchor_and_signal_their_result_test() -> void:
	var effect := ServalLifeCoat.new()
	var anchor := SimulationEffect.tool_anchor("read_file")
	effect.on_tool_execution_start(1, "a", "read_file", {})
	var pulse := effect.motion.pulses[0]
	assert(Vector2(pulse.x, pulse.y).is_equal_approx(anchor))
	assert(pulse.w > 0.0 and pulse.w < 1.0)
	effect.motion.advance(0.3)
	effect.on_tool_execution_end(1, "a", "read_file", AgentToolResult.ok("ok"))
	assert(effect.motion.pulses[0] == Vector4(anchor.x, anchor.y, 0.0, 1.0))
	assert(effect.motion.pulses[1].z > 0.0)
	effect.on_tool_execution_end(2, "b", "write", AgentToolResult.error("failed"))
	assert(effect.motion.pulses[0].w < 0.0)
	effect.free()
	pass


func concurrent_calls_at_one_origin_preserve_errors_without_stacking_test() -> void:
	var motion := Motion.new()
	for index in 64:
		motion.ripple(Motion.CENTER, -1.0 if index == 5 else 1.0)
	assert(motion.pulses[0].w == -1.0 and motion.pulses[1] == Vector4.ZERO)
	motion.advance(0.25)
	motion.ripple(Motion.CENTER, 1.0)
	assert(motion.pulses[0].w == 1.0 and motion.pulses[1].w == -1.0)
	pass


func oldest_waves_are_recycled_and_expire_independently_test() -> void:
	var motion := Motion.new()
	for index in Motion.MAX_PULSES + 1:
		motion.ripple(Vector2(0.1 * index, 0.4), 1.0)
		motion.advance(0.06)
	assert(motion.pulses.size() == Motion.MAX_PULSES)
	assert(is_equal_approx(motion.pulses[-1].x, 0.1))
	motion.advance(Motion.PULSE_SECONDS - 0.12)
	assert(motion.pulses[0].w != 0.0 and motion.pulses[-1] == Vector4.ZERO)
	motion.advance(0.2)
	for wave in motion.pulses:
		assert(wave == Vector4.ZERO)
	pass


func stop_failure_and_success_have_distinct_endings_test() -> void:
	var effect := ServalLifeCoat.new()
	for marker in ["Stop.", " Stop.. ", "Stop..."]:
		effect.on_agent_start(1)
		effect.on_tool_execution_start(1, "a", "read", {})
		effect.on_agent_end(1, marker)
		assert(effect.motion.finishing and not effect.motion.completed)
		assert(effect.motion.pulses[0] == Vector4.ZERO)
	effect.on_agent_start(1)
	effect.on_agent_end(1, "Stop unexpectedly")
	assert(effect.motion.pulses[0] == Vector4(0.5, 0.5, 0.0, -1.0))
	assert(not effect.motion.completed)
	effect.on_agent_start(1)
	effect.motion.advance(3.0)
	effect.on_agent_end(1, "")
	effect.on_message_update(1, "late", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.motion.momentum == 0.0 and effect.motion.crest == 0.0)
	assert(effect.motion.completed)
	effect.motion.advance(effect.fade_out_seconds())
	assert(effect.motion.release == 1.0)
	effect.free()
	pass


func petals_open_in_order_and_reset_while_concealed_test() -> void:
	var motion := Motion.new()
	motion.flow = 12.3
	assert(motion.shape_weights() == KNOT and motion.bloom_progress() == 0.0)
	motion.flow = 14.7
	var partial := motion.bloom_progress()
	assert(motion.shape_weights() == BLOSSOM and partial > 0.0 and partial < 1.0)
	motion.flow = 16.6
	assert(motion.bloom_progress() == 1.0)
	motion.flow = Motion.CYCLE
	assert(motion.shape_weights() == TIDE and motion.bloom_progress() == 0.0)
	pass


func wind_lifts_the_leading_edge_first_then_settles_test() -> void:
	var profile := Motion.wind.lift
	var peak := Vector3i.ZERO
	var heights := Vector3.ZERO
	var trailing_low := 0.0
	for i in profile.size():
		var sample := profile[i]
		assert(sample.is_finite() and sample.distance_to(profile[i - 1]) < 0.075)
		trailing_low = minf(trailing_low, sample.z)
		if i < profile.size() / 6.0:
			for axis in 3:
				if sample[axis] > heights[axis]:
					heights[axis] = sample[axis]
					peak[axis] = i
	assert(peak.x < peak.y and peak.y < peak.z)
	assert(heights.x > heights.y and heights.y > heights.z)
	assert(heights.z > 0.25 and trailing_low < -0.12)
	pass


func wind_accelerates_and_subsides_without_reversing_at_the_loop_test() -> void:
	var wind := Motion.wind
	var dt := Motion.CYCLE / wind.travel.size()
	var lowest := INF
	var highest := 0.0
	var previous := (wind.travel[-1] - wind.travel[-2]) / dt + 1.0
	for i in wind.travel.size():
		var offset := wind.travel_offset(i * dt)
		var speed := (offset - wind.travel[i - 1]) / dt + 1.0
		assert(is_equal_approx(offset, wind.travel[i]))
		assert(speed > 0.5 and speed < 1.8 and absf(speed - previous) < 0.04)
		lowest = minf(lowest, speed)
		highest = maxf(highest, speed)
		previous = speed
	assert(lowest < 0.8 and highest > 1.36)
	assert(is_equal_approx(wind.travel_offset(-0.5 * dt), wind.travel_offset(31.0 * Motion.CYCLE - 0.5 * dt)))
	pass


func smaller_creases_outlast_the_lift_and_damp_in_the_lull_test() -> void:
	var wake := Motion.wind.wake
	var turns := Vector2i.ZERO
	var peak := 0.0
	var quiet := 0.0
	for i in wake.size():
		var sample := wake[i]
		assert(sample.is_finite() and sample.distance_to(wake[i - 1]) < 0.14)
		if sample.y * wake[i - 1].y < 0.0:
			turns.x += 1
		if sample.z * wake[i - 1].z < 0.0:
			turns.y += 1
		# The first trailing wave persists while the envelope falls.
		var phase := i * Motion.CYCLE / wake.size()
		var bending := Vector2(sample.y, sample.z).length()
		if phase > 2.35 and phase < 3.0:
			peak = maxf(peak, bending)
		elif phase > 3.35 and phase < 3.72:
			quiet = maxf(quiet, bending)
	assert(turns.y > turns.x and turns.x > 2 * Motion.Wind.GUSTS.size())
	assert(peak > 0.51 and quiet < 0.4 * peak)
	pass


func loose_hem_rolls_back_after_the_gust_test() -> void:
	var wind := Motion.wind
	var pressure := 0
	var recoil := 0
	for i in ceili(2.0 * wind.wake.size() / Motion.CYCLE):
		if wind.wake[i].x > wind.wake[pressure].x:
			pressure = i
		if wind.wake[i].w > wind.wake[recoil].w:
			recoil = i
	var lag := (recoil - pressure) * Motion.CYCLE / wind.wake.size()
	assert(lag > 0.14 and lag < 0.45)
	assert(wind.wake[recoil].w > 0.25 and wind.lift[recoil].w < 0.0)
	pass


func mount_effect() -> ServalLifeCoat:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := ServalLifeCoat.new()
	tree.root.add_child(effect)
	effect.set_process(false)
	effect.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	effect.size = Vector2(960, 540)
	return effect


func targets_are_passive_and_only_run_when_visible_test() -> void:
	var effect := await mount_effect()
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.surface.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	var targets := [effect.field, effect.underlay, effect.folds, effect.glow, effect.bloom]
	for target: SubViewport in targets:
		assert(target.gui_disable_input and target.transparent_bg)
		assert(target.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.set_visual_visible(true, false)
	for target: SubViewport in targets:
		assert(target.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	effect.set_visual_visible(false, false)
	effect._process(0.05)
	effect.size = Vector2(5120, 2880)
	assert(effect.motion.elapsed == 0.0)
	for target: SubViewport in targets:
		assert(target.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		assert(target.size == Vector2i(2, 2))
	effect.free()
	pass


func render_channels_share_the_same_surface_coordinates_test() -> void:
	var effect := await mount_effect()
	effect.set_visual_visible(true, false)
	effect.on_tool_execution_start(1, "tool", "read", {})
	effect.advance_animation(0.04, effect.size * Vector2(0.15, 0.72))
	assert(effect.motion.pointer.is_equal_approx(Vector2(0.15, 0.72)))
	for layer in [effect.depth, effect.nearest, effect.farthest, effect.silk, effect.inner_silk]:
		for uniform_name in ["wind_profile", "wind_shift", "cycle_seconds", "forms", "flow", "energy", "resolution", "opening", "elapsed", "release", "pointer", "pointer_strength", "pulses"]:
			assert(effect.lattice.get_shader_parameter(uniform_name) == layer.get_shader_parameter(uniform_name))
	assert(effect.silk.get_shader_parameter("cycle_seconds") == Motion.CYCLE)
	assert(effect.silk.get_shader_parameter("grain_tile") is ImageTexture)
	var wind := effect.silk.get_shader_parameter("wind_profile") as ImageTexture
	assert(wind != null and wind.get_height() == 2 and wind.get_width() == Motion.wind.lift.size())
	var offset := Motion.wind.travel_offset(effect.motion.flow)
	assert(not is_zero_approx(offset) and is_equal_approx(effect.silk.get_shader_parameter("wind_shift"), offset))
	if DisplayServer.get_name() != "headless":
		var image := wind.get_image()
		for row in 2:
			var samples := Motion.wind.lift if row == 0 else Motion.wind.wake
			for x in [0, 89, 257, 504, wind.get_width() - 1]:
				var color := image.get_pixel(x, row)
				assert(Vector4(color.r, color.g, color.b, color.a).distance_to(samples[x]) < 0.002)
	for index in effect.depth_views.size():
		assert(effect.depth_views[index].get_shader_parameter("view_index") == index)
	for uniform_name in ["energy", "reasoning", "crest", "completed"]:
		assert(effect.silk.get_shader_parameter(uniform_name) == effect.motion.get(uniform_name))
	for key in ["grain_tile", "night", "base_tint", "crest", "completed", "reasoning"]:
		assert(effect.silk.get_shader_parameter(key) == effect.inner_silk.get_shader_parameter(key))
	for cloth in effect.cloth_materials:
		assert(cloth.get_shader_parameter("folds") == effect.folds.get_texture())
	assert(effect.inner_silk.shader == ServalLifeCoat.TRANSMISSION and effect.silk.shader == ServalLifeCoat.SILK)
	assert(effect.silk.get_shader_parameter("transmitted") == effect.underlay.get_texture())
	assert(effect.lattice.get_shader_parameter("pulses") == effect.motion.pulses)
	assert(effect.composite.get_shader_parameter("light_field") == effect.field.get_texture())
	assert(effect.composite.get_shader_parameter("diffusion") == effect.glow.get_texture())
	assert(effect.composite.get_shader_parameter("bloom") == effect.bloom.get_texture())
	effect.free()
	pass


func resize_preserves_phase_pointer_and_particle_identity_test() -> void:
	var effect := await mount_effect()
	effect.set_visual_visible(true, false)
	effect.on_tool_execution_end(1, "t", "read", null)
	effect.advance_animation(0.03, effect.size * 0.23)
	var phase := effect.motion.flow
	var batch := effect.particles.multimesh
	var pulse := effect.motion.pulses[0]
	effect.size = Vector2.ZERO
	effect.advance_animation(0.03, Vector2.ZERO)
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.size = Vector2(481, 801)
	assert(effect.field.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.motion.flow == phase and effect.motion.pulses[0] == pulse)
	assert(effect.motion.pointer.is_equal_approx(Vector2(0.23, 0.23)))
	assert(effect.particles.multimesh == batch)
	assert(effect.field.size == Vector2i(481, 801))
	assert(effect.glow.size == Vector2i(121, 201))
	var tile := Vector2i(121, 201) if OS.has_feature("mobile") else Vector2i(241, 401)
	assert(effect.underlay.size == tile)
	assert(effect.folds.size == effect.underlay.size * Vector2i(3, 1))
	assert(effect.bloom.size == Vector2i(31, 51))
	effect.free()
	pass


func changing_theme_and_accent_recolors_existing_points_test() -> void:
	var original_theme := ThemeColor.current_theme
	var original_accent := ThemeColor.theme_color
	var effect := await mount_effect()
	effect.set_visual_visible(true, false)
	effect.advance_animation(0.04, OUTSIDE)
	var phase := effect.motion.flow
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.theme_color = Color("#703fdc")
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_changed.emit()
	var purple: Color = effect.lattice.get_shader_parameter("base_tint")
	assert(effect.composite.get_shader_parameter("night"))
	ThemeColor.theme_color = Color("#0ec0a8")
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_color_changed.emit()
	var teal: Color = effect.lattice.get_shader_parameter("base_tint")
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_changed.emit()
	var ink: Color = effect.lattice.get_shader_parameter("base_tint")
	assert(not effect.lattice.get_shader_parameter("night") and not effect.composite.get_shader_parameter("night"))
	assert(effect.composite.get_shader_parameter("paper") == Colors.app_background)
	assert(effect.motion.flow == phase)
	effect.free()
	ThemeColor.current_theme = original_theme
	ThemeColor.theme_color = original_accent
	ThemeColor.refresh_derived_colors()
	assert(not is_equal_approx(purple.h, teal.h))
	assert(ink.v <= VisualColor.LIGHT_INK_VALUE_MAX and ink.v < teal.v)
	pass


func another_run_interrupts_the_fade_cleanly_test() -> void:
	var effect := await mount_effect()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.on_agent_end(1, "failure")
	effect.set_visual_visible(false, true)
	effect.fade_tween.custom_step(0.3)
	effect.advance_animation(0.1, OUTSIDE)
	assert(effect.modulate.a < 1.0 and effect.motion.release > 0.0)
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(effect.visible and effect.modulate.a == 1.0)
	assert(not effect.motion.finishing and effect.motion.release == 0.0)
	assert(effect.motion.pulses[0] == Vector4.ZERO)
	effect.free()
	pass


func optional_stitches_reuse_one_batch_test() -> void:
	var effect := await mount_effect()
	effect.set_visual_visible(true, false)
	var batch := effect.particles.multimesh
	var ribbon := batch.visible_instance_count
	effect.motion.flow = 10.0
	effect.upload_motion()
	var knot := batch.visible_instance_count
	effect.motion.flow = 16.0
	effect.upload_motion()
	assert(ribbon > 0 and ribbon < knot and knot < batch.instance_count)
	assert(batch.visible_instance_count == batch.instance_count)
	effect.motion.flow = 20.3
	effect.upload_motion()
	assert(batch.visible_instance_count == ribbon)
	effect.motion.flow = Motion.CYCLE
	effect.upload_motion()
	assert(effect.particles.multimesh == batch and batch.visible_instance_count == ribbon)
	effect.free()
	pass


func cloth_and_shadows_share_panels_during_the_unfolding_test() -> void:
	var effect := await mount_effect()
	effect.set_visual_visible(true, false)
	var panels := effect.panels
	for stage: SubViewport in [effect.field, effect.underlay, effect.folds]:
		assert(stage.own_world_3d and not stage.disable_3d)
		var shared := 0
		for child in stage.get_children():
			if child is MultiMeshInstance3D and child.multimesh == panels:
				shared += 1
		assert(shared == (3 if stage == effect.folds else 1))
	assert(effect.field.find_world_3d() != effect.underlay.find_world_3d())
	assert(effect.underlay.find_world_3d() != effect.folds.find_world_3d())
	assert(panels.visible_instance_count == 2)
	for phase: float in [8.38, 10.24, 13.5, 16.55, 20.3]:
		effect.motion.flow = phase
		effect.upload_motion()
		var expected := 4
		if phase == 13.5:
			expected = 6
		elif phase == 20.3:
			expected = 2
		assert(panels.visible_instance_count == expected and panels == effect.panels)
	effect.free()
	pass


func preview_key(preview: Preview, key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	preview._unhandled_input(event)
	pass


func preview_playback_and_theme_are_local_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var original := ThemeColor.current_theme
	var preview := PREVIEW.instantiate() as Preview
	tree.root.add_child(preview)
	preview_key(preview, KEY_4)
	assert(preview.effect.motion.shape_weights() == BLOSSOM)
	preview_key(preview, KEY_3)
	assert(preview.effect.motion.shape_weights() == KNOT)
	preview_key(preview, KEY_2)
	assert(preview.effect.motion.shape_weights() == CROSSING)
	preview_key(preview, KEY_S)
	var before := preview.effect.motion.elapsed
	preview._process(0.04)
	assert(is_equal_approx(preview.effect.motion.elapsed - before, 0.01))
	preview_key(preview, KEY_S)
	before = preview.effect.motion.elapsed
	preview._process(0.04)
	assert(is_equal_approx(preview.effect.motion.elapsed - before, 0.04))
	preview_key(preview, KEY_1)
	assert(preview.effect.motion.shape_weights() == TIDE)
	preview_key(preview, KEY_SPACE)
	preview_key(preview, KEY_5)
	var fan := Vector4(0.5, 0.0, 0.0, 0.5)
	assert(preview.paused and preview.effect.motion.shape_weights().is_equal_approx(fan))
	var phase := preview.effect.motion.flow
	await tree.process_frame
	assert(preview.effect.motion.flow == phase)
	preview_key(preview, KEY_PERIOD)
	assert(preview.effect.motion.flow > phase)
	preview_key(preview, KEY_T)
	assert(ThemeColor.current_theme != original and preview.color == Colors.app_background)
	preview_key(preview, KEY_ENTER)
	assert(preview.effect.motion.finishing)
	preview_key(preview, KEY_R)
	assert(not preview.effect.motion.finishing and preview.effect.motion.elapsed == 0.0)
	preview.free()
	assert(ThemeColor.current_theme == original)
	pass


func mount_preview(dimensions: Vector2i) -> Preview:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SubViewport.new()
	stage.size = dimensions
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(stage)
	var preview := PREVIEW.instantiate() as Preview
	stage.add_child(preview)
	preview.set_process(false)
	return preview


## Graphical runs also check the composited pixels, including the screen read,
## the inherited fade and both palettes. The dummy renderer has no framebuffer.
func drawing_preserves_text_and_fades_to_the_untouched_frame_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preview := await mount_preview(Vector2i(640, 400))
	var stage := preview.get_viewport() as SubViewport
	var label := Label.new()
	label.text = "Readable text 0123456789"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview.add_child(label)
	preview.move_child(label, 0)
	preview.jump_to(1.3)
	for palette in 2:
		if palette == 1:
			preview_key(preview, KEY_T)
		label.add_theme_color_override("font_color", Colors.primary_text)
		preview.effect.hide()
		var original := await render_frame(stage)
		preview.effect.show()
		preview.effect.modulate.a = 0.0
		var faded := await render_frame(stage)
		assert(faded.get_data() == original.get_data())
		preview.effect.modulate.a = 0.5
		var halfway := await render_frame(stage)
		preview.effect.modulate.a = 1.0
		var painted := await render_frame(stage)
		var letters := 0
		var lit := 0
		var brightness := 0.0
		var partial := 0.0
		for y in stage.size.y:
			for x in stage.size.x:
				var source := original.get_pixel(x, y)
				var target := painted.get_pixel(x, y)
				if absf(source.g - preview.color.g) > 0.4:
					letters += 1
					assert(source == target)
				elif absf(source.g - target.g) > 0.04:
					lit += 1
					brightness += absf(source.g - target.g)
					partial += absf(source.g - halfway.get_pixel(x, y).g)
		assert(letters > 80 and lit > 1000 and lit < stage.size.x * stage.size.y * 0.5)
		assert(absf(partial / brightness - 0.5) < 0.05)
	stage.free()
	pass


func render_frame(stage: SubViewport) -> Image:
	await RenderingServer.frame_post_draw
	return stage.get_texture().get_image()


## Reject a blank render, an opaque wash or harsh clipped edges at any
## of the five poses. Sparse sampling keeps the GPU readback test short.
func all_five_poses_keep_an_open_background_in_both_themes_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await check_pose_background(Vector2i(720, 432))
	await check_pose_background(Vector2i(432, 768))
	pass


func check_pose_background(dimensions: Vector2i) -> void:
	var preview := await mount_preview(dimensions)
	var stage := preview.get_viewport() as SubViewport
	for palette in 2:
		if palette == 1:
			preview_key(preview, KEY_T)
		for key in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
			preview_key(preview, key)
			var image := await render_frame(stage)
			var paper := image.get_pixel(0, 0)
			var samples := 0
			var colored := 0
			var bright := 0
			for y in range(0, stage.size.y, 4):
				for x in range(0, stage.size.x, 4):
					var color := image.get_pixel(x, y)
					var delta := color - paper
					var difference := maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b)))
					if difference > 0.05:
						colored += 1
					if difference > 0.38:
						bright += 1
					if x == 0 or y == 0 or x >= stage.size.x - 4 or y >= stage.size.y - 4:
						assert(difference < 0.09)
					samples += 1
			assert(colored > samples * 0.05 and colored < samples * 0.65)
			assert(bright > samples * 0.006)
	stage.free()
	pass


## Check actual colour changes on either side of each mesh handoff. The
## material weights alone cannot detect a frame with a missing panel.
func rendered_shape_handoffs_are_continuous_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preview := await mount_preview(Vector2i(384, 216))
	var stage := preview.get_viewport() as SubViewport
	# Include an opening seam late in a long run to catch extra turns from
	# interpolating accumulated angles instead of the current cycle.
	var late_split := 24.0 * Motion.CYCLE + 3.75
	for phase: float in [2.65, 4.85, 7.2, 9.5, 12.3, 14.7, 18.6, 20.30, Motion.CYCLE, late_split]:
		preview.jump_to(phase - 0.001)
		var earlier := await render_frame(stage)
		preview.jump_to(phase + 0.001)
		var later := await render_frame(stage)
		var difference := 0.0
		var samples := 0
		for y in range(0, stage.size.y, 4):
			for x in range(0, stage.size.x, 4):
				var delta := later.get_pixel(x, y) - earlier.get_pixel(x, y)
				difference += maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b)))
				samples += 1
		assert(difference / samples < 0.015, "Discontinuity at phase %s" % phase)
	stage.free()
	pass


## The caster, front and back views must be aligned. At a crossing of the
## two dyes, their depths are different and the two panels have opposite rows.
func interlaced_silk_has_visible_depth_and_backing_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preview := await mount_preview(Vector2i(768, 432))
	var stage := preview.get_viewport() as SubViewport
	preview.jump_to(5.95)
	var atlas := await render_frame(preview.effect.folds)
	var tile := preview.effect.underlay.size
	var occluders := 0
	var overlaps := 0
	for y in tile.y:
		for x in tile.x:
			var caster := atlas.get_pixel(x, y)
			if caster.g > 0.5:
				occluders += 1
			var near := atlas.get_pixel(x + tile.x, y)
			var far := atlas.get_pixel(x + tile.x * 2, y)
			if near.g < 0.5 or far.g < 0.5:
				continue
			assert(near.r >= far.r - 0.01)
			if near.r - far.r > 0.06 and (near.b - 0.5) * (far.b - 0.5) < 0.0:
				overlaps += 1
	assert(occluders > tile.x * tile.y * 0.05)
	assert(overlaps > tile.x * tile.y * 0.01)
	stage.free()
	pass


## Removing only the transmitted light must change the actual crossings in
## both palettes. A single-layer fan must leave no residual colour behind.
func light_passes_through_the_crossing_and_clears_on_the_fan_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preview := await mount_preview(Vector2i(768, 432))
	var effect := preview.effect
	var stage := preview.get_viewport() as SubViewport
	var tile := effect.underlay.size
	for palette in 2:
		if palette == 1:
			preview_key(preview, KEY_T)
		preview.jump_to(5.51)
		var woven := await render_frame(effect.field)
		var atlas := effect.folds.get_texture().get_image()
		var lower := effect.underlay.get_texture().get_image()
		effect.silk.set_shader_parameter("transmitted", null)
		var front := await render_frame(effect.field)
		effect.silk.set_shader_parameter("transmitted", effect.underlay.get_texture())
		var overlaps := 0
		var deeper := 0
		var transmitted := 0
		var total := 0.0
		for y in tile.y:
			for x in tile.x:
				var near := atlas.get_pixel(x + tile.x, y)
				var far := atlas.get_pixel(x + tile.x * 2, y)
				if near.g < 0.5 or far.g < 0.5 or near.r - far.r < 0.05:
					continue
				overlaps += 1
				# A single layer contributes at most 0.25 squared to alpha.
				if lower.get_pixel(x, y).a > 0.07:
					deeper += 1
				var uv := (Vector2(x, y) + Vector2.ONE * 0.5) / Vector2(tile)
				var pixel := Vector2i(uv * Vector2(effect.field.size))
				var delta := woven.get_pixelv(pixel) - front.get_pixelv(pixel)
				var change := maxf(absf(delta.r), maxf(absf(delta.g), absf(delta.b)))
				total += change
				if change > 0.025:
					transmitted += 1
		assert(overlaps > 0.05 * tile.x * tile.y)
		assert(deeper > 0.01 * overlaps and transmitted > 0.6 * overlaps)
		assert(total / overlaps > 0.055 and total / overlaps < 0.43)
		preview.jump_to(20.3)
		var fan := await render_frame(effect.underlay)
		assert(not fan.get_used_rect().has_area())
	stage.free()
	pass


## Switch off the key-light depth tile only. The silhouettes and the
## underlying ribbons should stay in place, with both penumbra and shade.
func crossing_casts_a_soft_shadow_without_cutting_out_the_backing_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var preview := await mount_preview(Vector2i(576, 324))
	var effect := preview.effect
	var stage := preview.get_viewport() as SubViewport
	preview.jump_to(5.21)
	var shaded := await render_frame(effect.field)
	for child in effect.folds.get_children():
		if child is MultiMeshInstance3D and child.material_override == effect.depth:
			child.visible = false
	var direct := await render_frame(effect.field)
	var soft := 0
	var dark := 0
	for y in range(0, stage.size.y, 2):
		for x in range(0, stage.size.x, 2):
			var a := shaded.get_pixel(x, y)
			var b := direct.get_pixel(x, y)
			assert(a.a == b.a)
			var delta := b.v - a.v
			if delta > 0.05:
				dark += 1
			elif delta > 0.008:
				soft += 1
	var samples := stage.size.x * stage.size.y / 4.0
	assert(soft > samples * 0.018 and dark > samples * 0.024)
	stage.free()
	pass
