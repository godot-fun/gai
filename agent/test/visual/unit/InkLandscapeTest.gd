func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.INK_LANDSCAPE)
	assert(effect is InkLandscape)
	effect.free()
	pass


func main_dissolve_precedes_the_short_overlay_fade_test() -> void:
	var effect := InkLandscape.new()
	assert(effect.fade_out_seconds() > 0.0 and effect.fade_out_seconds() < InkLandscape.CLOSE_SECONDS)
	effect.set_landscape_alpha(0.42)
	assert(is_equal_approx(effect.exit_alpha, 0.42))
	effect.free()
	pass


func streams_drive_different_parts_of_the_painting_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.reasoning_ink == 0.0)
	effect.on_message_update(1, "Listen to the wind in the pines.", OpenAiClient.STREAM_KIND_REASONING)
	effect._process(0.1)
	assert(effect.reasoning_ink > 0.0)
	assert(effect.wind > effect.elapsed)
	assert(is_equal_approx(effect.current, effect.elapsed))
	effect.on_message_update(1, "A ripple passes through the reflection.", OpenAiClient.STREAM_KIND_CONTENT)
	effect._process(0.1)
	assert(effect.reply_ink > 0.0)
	assert(effect.current > effect.elapsed)
	assert(effect.turn_serial == 0)
	effect.free()
	pass


func tool_bird_tracks_result_test() -> void:
	var effect := InkLandscape.new()
	var args: Dictionary[String, Variant] = {"path": "res://project.godot"}
	effect.on_tool_execution_start(1, "tool-1", ReadTool.NAME, args)
	assert(effect.birds.size() == 1)
	var bird := effect.find_active_bird("tool-1")
	assert(bird != null)
	assert(bird.phase == InkLandscape.BirdPhase.ENTERING)
	assert(bird.result == InkLandscape.BirdResult.ACTIVE)
	effect.on_tool_execution_end(1, "tool-1", ReadTool.NAME, AgentToolResult.ok("done"))
	assert(effect.find_active_bird("tool-1") == null)
	assert(bird.result == InkLandscape.BirdResult.SUCCESS)
	effect.free()
	pass


func repeated_tools_retire_old_birds_without_abrupt_removal_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	var args: Dictionary[String, Variant] = {}
	for index in range(24):
		effect.on_tool_execution_start(1, "tool-%d" % index, ReadTool.NAME, args)
		effect._process(0.5)
	assert(effect.birds.size() >= InkLandscape.MAX_BIRDS)
	assert(effect.bird_serial == 24)
	var positions: Dictionary[Vector2, bool] = {}
	for bird: InkLandscape.BirdState in effect.birds:
		var position := InkLandscape.bird_position(bird.serial, bird.bird_seed)
		positions[position] = true
	assert(positions.size() == effect.birds.size())
	assert(effect.birds.any(func(bird: InkLandscape.BirdState) -> bool: return bird.result != InkLandscape.BirdResult.ACTIVE))
	effect.free()
	pass


func capacity_retirement_waits_for_entering_bird_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	var args: Dictionary[String, Variant] = {}
	for index in range(InkLandscape.MAX_BIRDS + 1):
		effect.on_tool_execution_start(1, "capacity-%d" % index, ReadTool.NAME, args)
	var retiring_bird: InkLandscape.BirdState = effect.birds[0]
	assert(retiring_bird.result == InkLandscape.BirdResult.SUCCESS)
	assert(retiring_bird.phase == InkLandscape.BirdPhase.ENTERING)
	assert(retiring_bird.entry < 1.0)
	effect._process(1.0)
	assert(retiring_bird.departure == 0.0)
	effect.free()
	pass


func tool_birds_enter_from_both_screen_edges_test() -> void:
	var effect := InkLandscape.new()
	var args: Dictionary[String, Variant] = {}
	effect.on_tool_execution_start(1, "top-bird", ReadTool.NAME, args)
	var target := InkLandscape.bird_exit_position(1, effect.birds[0].bird_seed)
	var spawn := InkLandscape.bird_spawn_position(target.x, 1)
	assert(spawn.y < 0.0)
	assert(target.y > 0.0 and target.y < 1.0)
	assert(spawn.x > target.x)
	effect.on_tool_execution_start(1, "bottom-bird", ReadTool.NAME, args)
	var second_target := InkLandscape.bird_exit_position(2, effect.birds[1].bird_seed)
	var second_spawn := InkLandscape.bird_spawn_position(second_target.x, 2)
	assert(second_spawn.y > 1.0)
	assert(second_spawn.x < second_target.x)
	effect.visible = true
	effect._process(0.5)
	assert(effect.birds[0].entry > 0.0 and effect.birds[0].entry < 1.0)
	effect.free()
	pass


func descending_birds_stay_in_distant_sky_test() -> void:
	for serial in range(1, 12, 2):
		var target := InkLandscape.bird_exit_position(serial, 0.5)
		var spawn := InkLandscape.bird_spawn_position(target.x, serial)
		assert(InkLandscape.bird_flies_down(serial))
		assert(spawn.y < target.y)
		assert(target.y >= 0.08 and target.y <= 0.34)
		var normal_perspective := InkLandscape.bird_perspective(target.y)
		var distant_perspective := InkLandscape.bird_perspective(target.y, true)
		assert(distant_perspective.x < normal_perspective.x)
		assert(distant_perspective.y < normal_perspective.y)
	pass


func tool_bird_enters_the_sky_on_a_curve_test() -> void:
	var effect := InkLandscape.new()
	var args: Dictionary[String, Variant] = {}
	effect.on_tool_execution_start(1, "cross-screen", ReadTool.NAME, args)
	var bird: InkLandscape.BirdState = effect.birds[0]
	var target := InkLandscape.bird_exit_position(bird.serial, bird.bird_seed)
	var spawn := InkLandscape.bird_spawn_position(target.x, bird.serial)
	var control := InkLandscape.bird_entry_control(spawn, target, bird.serial, bird.bird_seed)
	var middle := InkLandscape.bird_entry_position(spawn, control, target, 0.5)
	var finish := InkLandscape.bird_entry_position(spawn, control, target, 1.0)
	assert(spawn.y < 0.0)
	assert(middle.y < finish.y)
	assert(finish.y > 0.0 and finish.y < 1.0)
	assert(middle.x < spawn.x and middle.x > finish.x)
	effect.free()
	pass


func bird_entry_uses_constant_speed_test() -> void:
	var spawn := Vector2(0.72, 1.08)
	var target := Vector2(0.72, 0.4)
	var control := Vector2(0.84, 0.72)
	var first := InkLandscape.bird_entry_position(spawn, control, target, 0.25)
	var second := InkLandscape.bird_entry_position(spawn, control, target, 0.5)
	var third := InkLandscape.bird_entry_position(spawn, control, target, 0.75)
	var first_distance := spawn.distance_to(first)
	var second_distance := first.distance_to(second)
	var third_distance := second.distance_to(third)
	assert(absf(first_distance - second_distance) < 0.015)
	assert(absf(second_distance - third_distance) < 0.015)
	assert(not is_equal_approx(first.x, target.x))
	pass


func cached_bird_path_matches_entry_position_test() -> void:
	var spawn := Vector2(0.74, -0.08)
	var control := Vector2(0.61, 0.18)
	var target := Vector2(0.52, 0.36)
	var points := InkLandscape.bird_entry_path(spawn, control, target)
	var lengths := InkLandscape.bird_path_lengths(points)
	assert(points.size() == 25)
	assert(lengths.size() == points.size())
	for progress in [0.0, 0.2, 0.5, 0.8, 1.0]:
		var cached := InkLandscape.bird_path_position(points, lengths, lengths[-1], progress)
		var direct := InkLandscape.bird_entry_position(spawn, control, target, progress)
		assert(cached.is_equal_approx(direct))
	pass


func bird_entry_never_reverses_horizontal_direction_test() -> void:
	for serial in range(1, 7):
		var target := InkLandscape.bird_position(serial, 0.5)
		var spawn := InkLandscape.bird_spawn_position(target.x, serial)
		var control := InkLandscape.bird_entry_control(spawn, target, serial, 0.5)
		var previous := spawn
		var direction := signf(target.x - spawn.x)
		for index in range(1, 25):
			var current := InkLandscape.bird_entry_position(spawn, control, target, float(index) / 24.0)
			assert((current.x - previous.x) * direction >= -0.0001)
			previous = current
	pass


func bird_wing_is_sampled_as_smooth_curve_test() -> void:
	var center := Vector2(100.0, 80.0)
	var wing := InkLandscape.bird_wing_curve(center, 32.0, 12.0, -1.0, 1.0)
	assert(wing.size() == 13)
	assert(wing[0].is_equal_approx(center))
	assert(wing[-1].is_equal_approx(center + Vector2(-32.0, -4.8)))
	for index in range(1, wing.size()):
		assert(wing[index].distance_to(wing[index - 1]) < 5.0)
	pass


func bird_downstroke_bows_above_its_straight_chord_test() -> void:
	var center := Vector2(100.0, 80.0)
	var wing := InkLandscape.bird_wing_curve(center, 32.0, -12.0, 1.0, 1.0)
	assert(wing[-1].y > center.y)
	var straight_middle := center.lerp(wing[-1], 0.5)
	assert(wing[6].y < straight_middle.y - 1.0)
	assert(wing[-1].y > wing[-2].y)
	pass


func bird_speed_varies_smoothly_with_wing_stroke_test() -> void:
	var slow := InkLandscape.bird_flight_speed(0.0)
	var cruise := InkLandscape.bird_flight_speed(PI * 0.5)
	var fast := InkLandscape.bird_flight_speed(PI)
	assert(slow < cruise)
	assert(cruise < fast)
	assert(slow >= 0.50 and fast <= 1.50)
	pass


func departing_bird_shrinks_to_nothing_test() -> void:
	var full_size := InkLandscape.bird_departure_scale(0.0)
	var middle_size := InkLandscape.bird_departure_scale(0.5)
	var final_size := InkLandscape.bird_departure_scale(1.0)
	assert(is_equal_approx(full_size, 1.0))
	assert(middle_size > 0.0 and middle_size < full_size)
	assert(is_zero_approx(final_size))
	pass


func bird_departure_continues_entry_direction_test() -> void:
	for serial in range(1, 7):
		var target := InkLandscape.bird_exit_position(serial, 0.5)
		var spawn := InkLandscape.bird_spawn_position(target.x, serial)
		var control := InkLandscape.bird_entry_control(spawn, target, serial, 0.5)
		var entry_direction := (target - control).normalized()
		for falls in [false, true]:
			var first_offset := InkLandscape.bird_departure_offset(entry_direction, 0.001, falls)
			assert(first_offset.normalized().dot(entry_direction) > 0.999)
			assert(signf(first_offset.x) == signf(target.x - spawn.x))
	pass


func failed_bird_sags_without_reversing_departure_test() -> void:
	var control := Vector2(0.4, 0.7)
	var target := Vector2(0.6, 0.4)
	var tangent := (target - control).normalized()
	var success := InkLandscape.bird_departure_offset(tangent, 1.0, false)
	var failure := InkLandscape.bird_departure_offset(tangent, 1.0, true)
	assert(is_equal_approx(failure.x, success.x))
	assert(failure.y > success.y)
	assert(failure.x > 0.0)
	pass


func bird_downstroke_shortens_visible_wing_span_test() -> void:
	var raised := InkLandscape.bird_wing_span_scale(1.0)
	var level := InkLandscape.bird_wing_span_scale(0.0)
	var partial_downstroke := InkLandscape.bird_wing_span_scale(-0.5)
	var full_downstroke := InkLandscape.bird_wing_span_scale(-1.0)
	assert(is_equal_approx(raised, 1.0))
	assert(is_equal_approx(level, 1.0))
	assert(partial_downstroke < level and partial_downstroke > full_downstroke)
	assert(is_equal_approx(full_downstroke, 0.78))
	pass


func gliding_bird_finishes_flap_cycle_before_locking_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect.on_tool_execution_start(1, "glide-anchor", ReadTool.NAME, {})
	var bird: InkLandscape.BirdState = effect.birds[0]
	bird.entry = 1.0
	effect.on_tool_execution_end(1, "glide-anchor", ReadTool.NAME, AgentToolResult.ok("done"))
	var phase_before := bird.wing
	effect._process(0.01)
	assert(bird.phase == InkLandscape.BirdPhase.FINISHING)
	assert(bird.wing > phase_before)
	assert(bird.departure == 0.0)
	for _frame in range(180):
		effect._process(1.0 / 60.0)
		if bird.phase == InkLandscape.BirdPhase.DEPARTING:
			break
	assert(bird.phase == InkLandscape.BirdPhase.DEPARTING)
	var locked_phase := bird.wing
	assert(is_equal_approx(sin(locked_phase), 3.0 / 11.0))
	effect._process(0.1)
	assert(is_equal_approx(bird.wing, locked_phase))
	assert(bird.departure > 0.0)
	effect.free()
	pass


func bird_perspective_shrinks_and_fades_with_height_test() -> void:
	var far := InkLandscape.bird_perspective(-0.08)
	var upper := InkLandscape.bird_perspective(0.25)
	var near := InkLandscape.bird_perspective(1.0)
	assert(far.x < upper.x)
	assert(upper.x < near.x)
	assert(far.x < near.x)
	assert(far.y < near.y)
	assert(far.x < 0.06)
	assert(is_zero_approx(far.y))
	assert(is_equal_approx(near.x, 1.18))
	pass


func completed_tool_keeps_flapping_until_entry_finishes_test() -> void:
	var effect := InkLandscape.new()
	var args: Dictionary[String, Variant] = {}
	effect.on_tool_execution_start(1, "fast-tool", ReadTool.NAME, args)
	effect.on_tool_execution_end(1, "fast-tool", ReadTool.NAME, AgentToolResult.ok("done"))
	var initial_wing := effect.birds[0].wing
	effect.visible = true
	effect._process(1.0)
	assert(effect.birds[0].entry < 1.0)
	assert(effect.birds[0].wing > initial_wing + 6.9)
	assert(effect.birds[0].departure == 0.0)
	for _frame in range(600):
		effect._process(1.0 / 60.0)
	assert(effect.birds[0].entry == 1.0)
	effect._process(0.5)
	assert(effect.birds[0].departure > 0.0)
	effect.free()
	pass


func completed_tool_bird_departs_after_glide_test() -> void:
	var effect := InkLandscape.new()
	effect.on_tool_execution_start(1, "departing-tool", ReadTool.NAME, {})
	effect.birds[0].entry = 1.0
	effect.on_tool_execution_end(1, "departing-tool", ReadTool.NAME, AgentToolResult.ok("done"))
	effect.visible = true
	for _frame in range(600):
		effect._process(1.0 / 60.0)
		if effect.birds.is_empty():
			break
	assert(effect.birds.is_empty())
	effect.free()
	pass


func tool_ids_are_scoped_to_their_session_test() -> void:
	var effect := InkLandscape.new()
	effect.on_tool_execution_start(10, "same", ReadTool.NAME, {})
	effect.on_tool_execution_start(12, "same", ReadTool.NAME, {})
	effect.on_tool_execution_start(12, "other", ReadTool.NAME, {})
	effect.on_tool_execution_end(12, "same", ReadTool.NAME, AgentToolResult.error("failed"))
	assert(effect.birds[0].result == InkLandscape.BirdResult.ACTIVE)
	assert(effect.birds[1].result == InkLandscape.BirdResult.ERROR)
	effect.on_session_detached(12)
	assert(effect.find_active_bird("same", 10) == effect.birds[0])
	assert(effect.birds[1].result == InkLandscape.BirdResult.ERROR)
	assert(effect.birds[2].result == InkLandscape.BirdResult.SUCCESS)
	effect.free()
	pass


func tool_bursts_bound_both_active_and_retiring_birds_test() -> void:
	var effect := InkLandscape.new()
	for index in range(256):
		effect.on_tool_execution_start(1, str(index), ReadTool.NAME, {})
		if index % 3 == 0:
			effect.on_tool_execution_end(1, str(index), ReadTool.NAME, AgentToolResult.ok("done"))
	assert(effect.birds.size() <= InkLandscape.MAX_BIRDS * 2)
	var active := 0
	for bird: InkLandscape.BirdState in effect.birds:
		if bird.result == InkLandscape.BirdResult.ACTIVE:
			active += 1
	assert(active == InkLandscape.MAX_BIRDS - 1)
	assert(effect.find_active_bird("255") == null)
	assert(effect.find_active_bird("254") != null)
	effect.on_session_detached(1)
	for _frame in range(600):
		effect.advance_birds(1.0 / 30.0)
	assert(effect.birds.is_empty())
	effect.free()
	pass


func bursts_of_short_tools_preserve_a_running_tool_test() -> void:
	var effect := InkLandscape.new()
	effect.on_tool_execution_start(10, "slow", ReadTool.NAME, {})
	for index in range(100):
		effect.on_tool_execution_start(12, str(index), ReadTool.NAME, {})
		effect.on_tool_execution_end(12, str(index), ReadTool.NAME, AgentToolResult.ok("done"))
	assert(effect.find_active_bird("slow", 10) != null)
	effect.free()
	pass


func first_turn_opens_the_entire_scroll_test() -> void:
	var effect := InkLandscape.new()
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.visible = true
	effect._process(0.32)
	assert(effect.spread > 0.0 and effect.spread < InkLandscape.OPEN_SECONDS)
	assert(effect.wet.x > 0.0 and effect.wet.y == 0.0 and effect.wet.z == 0.0)
	for _frame in range(250):
		effect._process(1.0 / 60.0)
	assert(effect.spread == InkLandscape.OPEN_SECONDS)
	assert(effect.turn_serial == 1)
	effect.free()
	pass


func turns_deepen_existing_ink_and_leave_the_valley_open_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect.on_turn_start(1)
	effect._process(0.08)
	assert(effect.wet.x > 0.0 and effect.wet.y == 0.0)
	effect.on_turn_start(2)
	effect._process(0.08)
	assert(effect.wet.y > 0.0 and effect.wet.z == 0.0)
	effect.on_turn_start(1)
	effect._process(0.08)
	assert(effect.wet.z > 0.0)
	for index in range(200):
		effect.on_turn_start(index % 2)
		effect._process(0.05)
		assert(effect.wet[effect.wet.min_axis_index()] >= 0.0)
		assert(effect.wet[effect.wet.max_axis_index()] <= 1.0)
	assert(effect.turn_serial == 203)
	assert(effect.spread == InkLandscape.OPEN_SECONDS)
	for _frame in range(160):
		effect._process(0.1)
	assert(effect.wet.length() < 0.001)
	effect.free()
	pass


func hidden_scroll_keeps_its_position_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect._process(0.4)
	var age := effect.spread
	effect.visible = false
	effect._process(6.0)
	assert(is_equal_approx(effect.spread, age))
	assert(is_equal_approx(effect.elapsed, 0.4))
	effect.free()
	pass


func brush_waits_for_all_plates_before_opening_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect.scroll.visible = false
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect._process(5.0)
	assert(effect.elapsed == 0.0 and effect.spread == 0.0)
	assert(effect.fresh.x == 1.0)
	effect.scroll.visible = true
	effect._process(0.10)
	assert(effect.spread > 0.0 and effect.spread < 0.2)
	assert(effect.wet.x > 0.0)
	effect.free()
	pass


func each_reply_leaves_a_finite_ripple_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	assert(effect.drop.z == 1.0)
	effect.on_turn_start(1)
	effect.on_message_complete(1, null)
	var first := effect.drop
	assert(first.x >= 0.35 and first.x <= 0.70)
	assert(first.y > 0.82 and first.y < 0.92 and first.z == 0.0)
	effect._process(InkLandscape.RIPPLE_SECONDS * 0.5)
	assert(is_equal_approx(effect.drop.z, 0.5))
	effect.on_turn_start(2)
	effect.on_message_complete(2, null)
	assert(effect.drop.x != first.x and effect.drop.z == 0.0)
	effect._process(InkLandscape.RIPPLE_SECONDS * 2.0)
	assert(effect.drop.z == 1.0)
	effect.free()
	pass


func only_a_successful_run_leaves_a_seal_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect._process(InkLandscape.OPEN_SECONDS)
	for ending: String in ["", "Stop.", "Stop..", "Stop...", "request failed"]:
		effect.on_agent_start(1)
		assert(is_zero_approx(float(effect.wash.get_shader_parameter("impression"))))
		effect.on_agent_end(1, ending)
		assert(effect.completing and effect.signed_scroll == ending.is_empty())
		effect.finish_scroll(0.22, effect.run_serial)
		var stamp := float(effect.wash.get_shader_parameter("impression"))
		assert(is_equal_approx(stamp, 1.0 if ending.is_empty() else 0.0))
		effect.finish_scroll(1.0, effect.run_serial)
		assert(is_zero_approx(effect.exit_alpha))
	effect.free()
	pass


func banking_tool_bird_joins_the_glide_without_turning_back_test() -> void:
	var effect := InkLandscape.new()
	effect.on_tool_execution_start(1, "slow", ReadTool.NAME, {})
	var bird := effect.birds[0]
	bird.entry = 0.999
	var before := InkLandscape.bird_flight_position(bird)
	bird.phase = InkLandscape.BirdPhase.ACTIVE
	var target := InkLandscape.bird_flight_position(bird)
	assert(target.is_equal_approx(bird.target))
	bird.orbit = 0.001
	var after := InkLandscape.bird_flight_position(bird)
	assert(before.direction_to(target).dot(target.direction_to(after)) > 0.999)
	bird.orbit = 1.35
	before = InkLandscape.bird_flight_position(bird)
	bird.orbit += 0.001
	var bank := InkLandscape.bird_flight_position(bird)
	bird.phase = InkLandscape.BirdPhase.DEPARTING
	assert(InkLandscape.bird_flight_position(bird).is_equal_approx(bank))
	bird.departure = 0.001
	after = InkLandscape.bird_flight_position(bird)
	assert(before.direction_to(bank).dot(bank.direction_to(after)) > 0.999)
	effect.free()
	pass


func queued_run_cancels_the_previous_dissolve_test() -> void:
	var effect := InkLandscape.new()
	effect.visible = true
	effect.on_agent_start(1)
	effect._process(4.0)
	var previous := effect.run_serial
	effect.on_agent_end(1, "")
	effect.finish_scroll(0.65, previous)
	var opacity := effect.exit_alpha
	assert(opacity > 0.0 and opacity < 1.0)
	effect.on_agent_start(2)
	assert(not effect.completing and not effect.signed_scroll)
	effect.finish_scroll(1.0, previous)
	assert(is_equal_approx(effect.exit_alpha, opacity))
	effect._process(1.0)
	assert(is_equal_approx(effect.exit_alpha, 1.0))
	assert(effect.spread == InkLandscape.OPEN_SECONDS)
	effect.free()
	pass


func render_smoke_test() -> void:
	var host := Control.new()
	var effect := await seasonal_effect(host)
	assert(effect.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.scroll.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.scroll.show_behind_parent and effect.clip_contents)
	assert(effect.scroll.material == effect.wash and effect.material == effect.brush)
	assert(effect.wash.shader != null and effect.brush.shader != null)
	for key: StringName in InkLandscape.InkPage.CHANNELS:
		var plate := effect.wash.get_shader_parameter(key) as Texture2D
		assert(plate != null and plate.get_width() > 0 and plate.get_height() > 0)
	var layers := effect.get_child_count()
	for _turn in range(96):
		effect.on_turn_start(1)
		effect._process(0.05)
	assert(effect.get_child_count() == layers)
	assert(effect.boat.visible and effect.boat.use_parent_material)
	assert(effect.boat.position.x > host.size.x * 0.4 and effect.boat.position.x < host.size.x * 0.65)
	var before := effect.elapsed
	host.size = Vector2(540, 810)
	assert(effect.elapsed == before and effect.turn_serial == 96)
	assert(effect.scroll.size == host.size)
	assert(effect.wash.get_shader_parameter("extent") == host.size)
	assert(effect.boat.position.y > host.size.y * 0.7 and effect.boat.position.y < host.size.y)
	effect.on_theme_changed()
	assert(effect.wash.get_shader_parameter("night") == ThemeColor.is_dark_theme())
	assert(effect.brush.get_shader_parameter("night") == ThemeColor.is_dark_theme())
	effect.set_landscape_alpha(0.37)
	assert(is_equal_approx(effect.self_modulate.a, 0.37))
	assert(is_equal_approx(effect.scroll.self_modulate.a, 0.37))
	assert(is_equal_approx(effect.boat.self_modulate.a, 0.37))
	assert(is_equal_approx(float(effect.wash.get_shader_parameter("drying")), 0.63))
	host.free()
	pass


func wind_carries_blossoms_and_maple_leaves_to_the_water_test() -> void:
	var page := InkLandscape.InkPage.new()
	for canvas: Vector2 in [Vector2(540, 960), Vector2(1200, 840), Vector2(2560, 900)]:
		for spring: bool in [true, false]:
			page.season = InkLandscape.InkPage.SPRING if spring else InkLandscape.InkPage.AUTUMN
			page.fit(canvas)
			var twigs: Array = InkLandscape.SeasonAir.PETALS if spring else InkLandscape.SeasonAir.LEAVES
			for i in range(twigs.size()):
				var start := page.twig(twigs[i])
				var end := Vector2(0.33 if spring else 0.67, 0.88)
				assert(start.x < 0.5 if spring else start.x > 0.5)
				assert(start.y >= 0.0 and start.y < end.y)
				assert(InkLandscape.SeasonAir.leaf_path(start, end, i, 0.0, canvas.aspect()).is_equal_approx(start))
				assert(InkLandscape.SeasonAir.leaf_path(start, end, i, 1.0, canvas.aspect()).is_equal_approx(end))
				var afloat := InkLandscape.SeasonAir.leaf_path(start, end, i, 1.3, canvas.aspect())
				assert(afloat.x > end.x and absf(afloat.y - end.y) < 0.003)
				assert(InkLandscape.SeasonAir.landing_time(i, true) < InkLandscape.SeasonAir.landing_time(i, false))
	page.free()
	pass


func weather_follows_the_moving_shore_test() -> void:
	var air := InkLandscape.SeasonAir.new()
	air.passage = 0.5
	assert(air.strength(0.2) == 0.0 and air.strength(0.8) == 1.0)
	for x: float in [0.1, 0.41, 0.5, 0.57, 0.9]:
		air.outgoing = true
		var old := air.strength(x)
		air.outgoing = false
		assert(is_equal_approx(air.strength(x) + old, 1.0))
	air.free()
	pass


func wait_for_page(effect: InkLandscape) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var deadline := Time.get_ticks_msec() + 5000
	while effect.loading_page and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert(not effect.loading_page and effect.scroll.visible)
	pass


func seasonal_effect(host: Control) -> InkLandscape:
	var tree := Engine.get_main_loop() as SceneTree
	host.size = Vector2(1280, 720)
	tree.root.add_child.call_deferred(host)
	await tree.process_frame
	var effect := InkLandscape.new()
	effect.start_season = InkLandscape.InkPage.SPRING
	host.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	await wait_for_page(effect)
	return effect


func a_long_run_visits_all_four_seasons_without_losing_its_session_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var host := Control.new()
	var effect := await seasonal_effect(host)
	var child_count := effect.get_child_count()
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "long", ReadTool.NAME, {})
	var bird := effect.find_active_bird("long", 1)
	for index in range(4):
		assert(effect.scroll.season == index and effect.departing == null)
		assert(effect.get_child_count() == child_count)
		var old := effect.scroll
		for i in range(InkLandscape.InkPage.CHANNELS.size()):
			var plate := effect.wash.get_shader_parameter(InkLandscape.InkPage.CHANNELS[i]) as Texture2D
			assert(plate.resource_path == InkLandscape.InkPage.FOLDER + InkLandscape.InkPage.PLATES[index][i])
		effect._process(InkLandscape.InkPage.SECONDS - old.age - 0.01)
		assert(effect.scroll == old and not effect.loading_page)
		effect._process(0.02)
		await wait_for_page(effect)
		assert(effect.departing == old and effect.scroll.season == (index + 1) % 4)
		assert(effect.get_child_count() == child_count + 1)
		host.size = Vector2(540, 810) if index % 2 == 0 else Vector2(1720, 720)
		effect.on_theme_changed()
		effect.on_message_complete(1, null)
		effect._process(InkLandscape.PASSAGE_SECONDS * 0.5)
		for page: InkLandscape.InkPage in [old, effect.scroll]:
			assert(page.wash.get_shader_parameter("extent") == host.size)
			assert(page.wash.get_shader_parameter("night") == ThemeColor.is_dark_theme())
			assert(is_equal_approx(page.wash.get_shader_parameter("passage"), 0.5))
			assert(page.wash.get_shader_parameter("drop") == effect.drop)
		assert(not effect.boat.visible and effect.air.last_page == old)
		effect._process(InkLandscape.PASSAGE_SECONDS * 0.5 + 0.01)
		await tree.process_frame
		assert(not is_instance_valid(old) and effect.air.last_page == null)
		assert(effect.boat.visible and effect.boat.season == effect.scroll.season)
		assert(effect.turn_serial == 1 and effect.spread == InkLandscape.OPEN_SECONDS)
		assert(effect.find_active_bird("long", 1) == bird)
	effect.on_tool_execution_end(1, "long", ReadTool.NAME, AgentToolResult.ok("done"))
	assert(bird.result == InkLandscape.BirdResult.SUCCESS)
	host.free()
	pass


func a_new_selection_supersedes_a_pending_season_test() -> void:
	var host := Control.new()
	var effect := await seasonal_effect(host)
	effect.open_season(InkLandscape.InkPage.SUMMER)
	await wait_for_page(effect)
	effect.open_season(InkLandscape.InkPage.AUTUMN)
	effect.open_season(InkLandscape.InkPage.WINTER)
	effect.open_season(-1)
	assert(effect.requested_season == InkLandscape.InkPage.WINTER)
	effect._process(InkLandscape.PASSAGE_SECONDS + 0.01)
	await wait_for_page(effect)
	assert(effect.departing.season == InkLandscape.InkPage.SUMMER)
	assert(effect.scroll.season == InkLandscape.InkPage.WINTER)
	effect._process(InkLandscape.PASSAGE_SECONDS + 0.01)
	assert(effect.departing == null and effect.passage == 1.0)
	host.free()
	pass
