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
	assert(effect.wash.get_shader_parameter("paper_colour") == Colors.app_background)
	effect.set_landscape_alpha(0.37)
	assert(is_equal_approx(effect.self_modulate.a, 0.37))
	assert(is_equal_approx(effect.scroll.self_modulate.a, 0.37))
	assert(is_equal_approx(effect.boat.self_modulate.a, 0.37))
	assert(is_equal_approx(float(effect.wash.get_shader_parameter("drying")), 0.63))
	host.free()
	pass


## A dark user bubble can be just five green levels above the paper.
## Paint a dozen overlapping strokes across bare paper, a panel and a glyph.
func repeated_strokes_overlay_chat_and_reveal_it_when_hidden_test() -> void:
	if OSUtils.is_headless():
		return
	for dark: bool in [true, false]:
		var paper := Colors.DARK_BACKGROUND if dark else Colors.LIGHT_BACKGROUND
		var panel := paper
		panel.g = minf(panel.g + 5.0 / 255.0, 1.0)
		var glyph := Color.WHITE if dark else Color.BLACK
		var brush := ShaderMaterial.new()
		brush.shader = InkLandscape.BRUSH
		var viewport := SubViewport.new()
		viewport.disable_3d = true
		viewport.size = Vector2i(480, 160)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await attach_stage(viewport)
		var canvas := VisualControl.new()
		viewport.add_child(canvas)
		for i in range(3):
			var swatch := ColorRect.new()
			swatch.size = Vector2(160, 160)
			swatch.position.x = 160.0 * i
			swatch.color = [paper, panel, glyph][i]
			viewport.add_child(swatch)
		for _layer in range(12):
			var dab := ColorRect.new()
			dab.size = Vector2(viewport.size)
			dab.color = Color(0.85, 0.81, 0.66) if dark else Color(0.21, 0.14, 0.08)
			dab.material = brush
			canvas.add_child(dab)
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		assert(absf(image.get_pixel(80, 80).g - paper.g) > 0.5)
		assert(absf(image.get_pixel(240, 80).g - panel.g) > 0.5)
		assert(absf(image.get_pixel(400, 80).g - glyph.g) > 0.05)
		canvas.hide()
		await RenderingServer.frame_post_draw
		image = viewport.get_texture().get_image()
		assert(absf(image.get_pixel(240, 80).g - panel.g) < 0.01)
		assert(absf(image.get_pixel(400, 80).g - glyph.g) < 0.01)
		viewport.free()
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


## After frame_post_draw the next process_frame can arrive before deferred
## additions. Wait for the host to enter the tree and finish its ready stack.
func attach_stage(stage: Node) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child.call_deferred(stage)
	await stage.ready
	await tree.process_frame
	pass


func seasonal_effect(host: Control) -> InkLandscape:
	host.size = Vector2(1280, 720)
	await attach_stage(host)
	var effect := InkLandscape.new()
	effect.start_season = InkLandscape.InkPage.SPRING
	effect.allow_visions = false
	effect.almanac.set_term(InkLandscape.InkPage.Almanac.CLEAR_BRIGHT)
	host.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	await wait_for_page(effect)
	return effect


func a_long_run_visits_every_painting_without_losing_its_session_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var host := Control.new()
	var effect := await seasonal_effect(host)
	var child_count := effect.get_child_count()
	effect.on_turn_start(1)
	effect.on_tool_execution_start(1, "long", ReadTool.NAME, {})
	var bird := effect.find_active_bird("long", 1)
	const Page := InkLandscape.InkPage
	var route := Page.PILGRIM + [Page.JADE]
	for step in range(route.size()):
		var index: int = route[step]
		assert(effect.scroll.season == index and effect.departing == null)
		assert(effect.get_child_count() == child_count)
		var old := effect.scroll
		if step == Page.PLATES.size():
			assert(old.panorama != null and old.day_length == Page.Voyage.DURATION)
			for fraction: float in [0.08, 0.317, 0.608, 0.99]:
				effect._process(old.day_length * fraction - old.age)
				while old.panorama.loading:
					await tree.process_frame
				var position := old.panorama.cursor
				var aspect := host.size.x / host.size.y
				for slot in range(3):
					var rect := Page.Voyage.frame_for(old.panorama.current + slot - 1, position, aspect)
					assert(old.panorama.marks[slot].is_equal_approx(rect))
				effect._process(0.0)
				assert(old.panorama.resident.size() <= 3 and old.panorama.rejected.is_empty())
				assert(old.panorama.bank == old.panorama.current)
				var tile := effect.wash.get_shader_parameter("shore") as Texture2D
				assert(tile.resource_path == Page.FOLDER + Page.Voyage.STATIONS[old.panorama.bank])
		else:
			assert(old.panorama == null and old.day_length == Page.duration(index))
		for i in range(Page.CHANNELS.size() if old.panorama == null else 0):
			var plate := effect.wash.get_shader_parameter(InkLandscape.InkPage.CHANNELS[i]) as Texture2D
			assert(plate.resource_path == InkLandscape.InkPage.FOLDER + InkLandscape.InkPage.PLATES[index][i])
		effect._process(old.day_length - old.age - 0.01)
		assert(effect.scroll == old and not effect.loading_page)
		effect._process(0.02)
		await wait_for_page(effect)
		assert(effect.departing == old and effect.scroll.season == route[(step + 1) % route.size()])
		assert(effect.departing.seam == effect.scroll.seam)
		assert(effect.wash.get_shader_parameter("seam") == effect.departing.wash.get_shader_parameter("seam"))
		assert(effect.get_child_count() == child_count + 1)
		host.size = Vector2(540, 810) if index % 2 == 0 else Vector2(1720, 720)
		effect.on_theme_changed()
		effect.on_message_complete(1, null)
		effect._process(effect.passage_seconds * 0.5)
		for page: InkLandscape.InkPage in [old, effect.scroll]:
			assert(page.wash.get_shader_parameter("extent") == host.size)
			assert(page.wash.get_shader_parameter("night") == ThemeColor.is_dark_theme())
			assert(is_equal_approx(page.wash.get_shader_parameter("passage"), 0.5))
			assert(page.wash.get_shader_parameter("drop") == effect.drop)
		assert(effect.air.last_page == old)
		if effect.scroll.transition == Page.Passage.MIRROR:
			assert(effect.boat.visible == old.has_vessel())
		else:
			assert(not effect.boat.visible)
		effect._process(effect.passage_seconds * 0.5 + 0.01)
		await tree.process_frame
		assert(not is_instance_valid(old) and effect.air.last_page == null)
		assert(effect.boat.visible == effect.scroll.has_vessel())
		assert(effect.boat.season == effect.scroll.season)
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


func each_inscription_has_a_bounded_brush_path_test() -> void:
	const Page := InkLandscape.InkPage
	const ScriptOrder := Page.Lettering
	assert(Page.PLATES.size() == 18 and Page.NAMES.size() == Page.PLATES.size())
	for id in range(Page.NAMES.size()):
		assert(Page.PLATES[id].size() == Page.CHANNELS.size())
	for name: String in Page.NAMES + Page.VISIONS.slice(1) + [Page.Voyage.TITLE, Page.HARVEST_TITLE]:
		assert(name.length() == 4)
		for character in name:
			assert(ScriptOrder.GUIDES.has(character))
			var count := 0
			var path: String = ScriptOrder.GUIDES[character]
			for segment in path.split(" ", false):
				assert(segment.length() >= 4 and segment.length() % 2 == 0)
				for i in range(0, segment.length(), 2):
					var joint := ScriptOrder.point(segment, i)
					assert(joint == joint.clamp(Vector2.ZERO, Vector2.ONE))
					if i > 0:
						count += 1
			assert(count > 0 and count <= ScriptOrder.MAX_PIECES)
		var first := ScriptOrder.paths(name)
		assert(first != null and first == ScriptOrder.paths(name))
	pass


func wind_front_and_time_of_day_stay_continuous_test() -> void:
	const Wind := InkLandscape.InkPage.Breeze
	var tip := Vector2(0.89, 0.35)
	var bow := Vector2(0.39, 0.35)
	for i in range(150):
		var t := float(i) * 0.254
		var gust := Wind.at(t, tip)
		assert(gust > 0.0 and gust < 1.03)
		assert(absf(gust - Wind.at(t + 0.01, tip)) < 0.027)
		assert(is_equal_approx(gust, Wind.at(t + 1.8, bow)))
	var opening := Wind.weather(0.0, 0.0)
	var shower := Wind.weather(7.5, 0.0)
	var clearing := Wind.weather(22.0, 0.0)
	var dusk := Wind.weather(35.0, 0.0)
	assert(opening.x > 0.99 and clearing.x < 0.01)
	assert(shower.z > 0.99 and clearing.z < 0.01 and dusk.z > 0.4)
	assert(dusk.y > 0.99 and shower.y < 0.01)
	var page := InkLandscape.InkPage.new()
	page.age = 7.0
	page.day_length = 14.0
	page.read_air(9.1)
	assert(is_equal_approx(page.time_of_day(), 0.5 * InkLandscape.InkPage.SECONDS))
	assert(page.wash.get_shader_parameter("weather") == page.weather)
	assert(is_equal_approx(page.wash.get_shader_parameter("wind"), 9.1))
	page.free()
	pass


func brush_and_screen_share_the_same_painted_positions_test() -> void:
	const Page := InkLandscape.InkPage
	var page := Page.new()
	for id in range(Page.PLATES.size()):
		page.season = id
		for size: Vector2 in [Vector2(540, 960), Vector2(1600, 900), Vector2(2700, 860)]:
			page.fit(size)
			var point := Vector2(0.699, 0.519)
			assert(page.stamp_at.x > 0.0 and page.stamp_at.x < 1.0)
			assert(page.stamp_at.y >= 0.0 and page.stamp_at.y < 0.23)
			assert(page.bank.size.x > 0.0 and page.bank.size.y > 0.0)
			assert(is_equal_approx(page.wash.get_shader_parameter("far_bank"), page.river))
			var shore := page.bank.position + point * page.bank.size
			if id == Page.AUTUMN or id == Page.PLUM:
				shore.x = 1.0 - shore.x
			assert(shore.is_equal_approx(page.shore_point(point)))
			if id == Page.JADE:
				page.age = Page.SECONDS
				assert(is_equal_approx(page.shore_point(Vector2.ONE).x, 1.0))
				page.age = 0.0
				assert(is_zero_approx(page.shore_point(Vector2.ZERO).x))
			if id == Page.DESERT:
				var tower := page.shore_point(Vector2(0.773, 0.427))
				assert(tower.x > 0.54 and tower.x < 1.0)
	page.free()
	pass


func narrow_scroll_keeps_roofs_and_footpaths_in_frame_test() -> void:
	const Page := InkLandscape.InkPage
	var page := Page.new()
	var travellers := InkLandscape.Travellers.new()
	var caravan := InkLandscape.Caravan.new()
	for size: Vector2 in [Vector2(414, 890), Vector2(540, 960), Vector2(742, 744)]:
		page.size = size
		for id: int in [Page.BAMBOO, Page.TEMPLE, Page.SHU]:
			page.season = id
			page.fit(size)
			travellers.follow(page, 1.0)
			travellers.survey(id)
			var cropped := (page.bank.size * size).aspect()
			assert(cropped > 0.65)
			for fraction: float in [0.25, 0.5, 0.85]:
				assert(Rect2(Vector2.ZERO, size).has_point(travellers.point_at(fraction)))
		page.season = Page.DESERT
		page.fit(size)
		caravan.follow(page, 1.0)
		var fort := page.shore_point(Vector2(0.773, 0.427))
		assert(fort.x > 0.68 and fort.x < 0.92)
		for step in range(17):
			var mark := caravan.trail(0.10 + 0.05 * step) / size
			assert(mark.y > 0.825 and mark.y < 0.955)
			assert(mark.y > fort.y + 0.19)
	caravan.free()
	travellers.free()
	page.free()
	pass


func passages_cover_both_papers_at_any_aspect_test() -> void:
	const Page := InkLandscape.InkPage
	var page := Page.new()
	for id in range(Page.PLATES.size()):
		page.season = id
		page.fit(Vector2(560, 810))
		page.set_seam(page.choose_seam(posmod(id - 1, Page.PLATES.size())))
		for aspect: float in [0.48, 1.0, 1.78, 3.74]:
			var furthest := 0.0
			for p: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE, page.sun]:
				var d := page.distance_across(p, aspect)
				assert(d >= -0.0001 and d < 1.0001)
				furthest = maxf(furthest, d)
			assert(is_equal_approx(furthest, 1.0))
			if id == Page.MOON_RIVER or id == Page.LOTUS:
				assert(is_zero_approx(page.distance_across(page.sun, aspect)))
	page.free()
	pass


func boat_and_its_reflection_share_a_waterline_after_resize_test() -> void:
	var host := Control.new()
	var effect := await seasonal_effect(host)
	effect._process(4.0)
	for resolution: Vector2 in [Vector2(512, 920), Vector2(1600, 900), Vector2(1952, 744)]:
		host.size = resolution
		effect._process(0.25)
		var boat := effect.boat
		assert(boat.visible and boat.vessel.season == effect.scroll.season)
		assert(boat.studio.transparent_bg and boat.studio.disable_3d)
		assert(effect.wash.get_shader_parameter("ship") == boat.studio.get_texture())
		assert(effect.wash.get_shader_parameter("ship_at") == boat.waterline)
		var line := boat.waterline
		assert((Vector2(line.x, line.y) * resolution).is_equal_approx(boat.position))
		assert((Vector2(line.z, line.w) * resolution).is_equal_approx(boat.scale))
	effect.open_season(InkLandscape.InkPage.DESERT)
	await wait_for_page(effect)
	effect._process(0.7 * InkLandscape.PASSAGE_SECONDS)
	assert(not effect.boat.visible)
	assert(effect.boat.studio.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(is_zero_approx(effect.departing.wash.get_shader_parameter("ship_strength")))
	assert(is_zero_approx(effect.wash.get_shader_parameter("ship_strength")))
	assert(effect.departing.wash.get_shader_parameter("ship") == null)
	host.free()
	pass


func a_foot_holds_a_step_while_its_partner_moves_test() -> void:
	const Page := InkLandscape.InkPage
	var travellers := InkLandscape.Travellers.new()
	var page := Page.new()
	page.size = Vector2(1440, 810)
	for id: int in [Page.SPRING, Page.BAMBOO, Page.SHU, Page.TEMPLE]:
		page.season = id
		page.fit(page.size)
		travellers.follow(page, 1.0)
		travellers.survey(id)
		assert(travellers.visible and travellers.total > 200.0)
		assert(travellers.distances.size() == travellers.route.size())
		for i in range(1, travellers.distances.size()):
			assert(travellers.distances[i] > travellers.distances[i - 1])
		var planted := travellers.step_point(10.0, 0.0, 36, 1.0)
		assert(planted.is_equal_approx(travellers.step_point(10.83, 0.0, 36, 1.0)))
		assert(not planted.is_equal_approx(travellers.step_point(11.83, 0.0, 36, 1.0)))
		assert(travellers.point_at(0.45).is_finite())
	travellers.free()
	page.free()
	pass


func fish_swim_inside_the_open_pond_test() -> void:
	for i in range(3):
		var previous := InkLandscape.Pond.course(0.0, i)
		for tick in range(1, 721):
			var p := InkLandscape.Pond.course(tick * 0.05, i)
			assert(p.x > 0.0 and p.x < 1.0)
			assert(p.y > 0.56 and p.y < 0.98)
			assert(p.distance_to(previous) < 0.005)
			previous = p
	pass


func preview_print_retains_the_viewport_aspect_test() -> void:
	const Print := preload("res://agent/test/visual/ink_landscape/InkPrint.gd")
	assert(Print.print_size(Vector2(1280, 720)) == Vector2i(3840, 2160))
	assert(Print.print_size(Vector2(900, 1600)) == Vector2i(2160, 3840))
	assert(Print.print_size(Vector2(640, 640)) == Vector2i(3840, 3840))
	assert(Print.print_size(Vector2.ZERO) == Vector2i(3840, 2160))
	assert(await Print.write_png(null, "") == ERR_INVALID_PARAMETER)
	pass


## The official phase instants are UTC. This is a visual ephemeris, so test
## the illuminated side and a narrow tolerance instead of exact event times.
func lunar_quarters_and_solstice_test() -> void:
	const Calendar := InkLandscape.InkPage.Almanac
	var calendar := Calendar.new()
	var times := ["2026-12-09T00:52:00", "2026-12-17T05:42:00", "2026-12-24T01:28:00", "2026-12-30T18:59:00"]
	for i in range(times.size()):
		calendar.sample(Time.get_unix_time_from_datetime_string(times[i]))
		var error := wrapf(calendar.phase - 0.25 * i, -0.5, 0.5)
		assert(absf(error) < 0.006)
		assert(absf(calendar.light_fraction() - [0.0, 0.5, 1.0, 0.5][i]) < 0.019)
	var instant := Time.get_unix_time_from_datetime_string("2026-12-21T20:50:00")
	calendar.sample(instant - 5400)
	assert(calendar.term == Calendar.HEAVY_SNOW)
	var air := calendar.climate
	calendar.sample(instant + 5400)
	assert(calendar.term == Calendar.WINTER_SOLSTICE)
	assert(calendar.climate.distance_to(air) < 0.005)
	pass


func every_solar_term_has_a_painting_test() -> void:
	const Page := InkLandscape.InkPage
	const Year := Page.Almanac
	var year := Year.new()
	assert(Page.OBSERVATIONS.size() == 24 and Year.TERMS.size() == Year.AIR.size())
	var visits := {}
	var start := Time.get_unix_time_from_datetime_string("2026-01-01T00:00:00")
	for i in range(365):
		year.sample(start + i * Year.DAY)
		assert(year.phase >= 0.0 and year.phase < 1.0)
		assert(year.light_fraction() >= 0.0 and year.light_fraction() <= 1.0)
		assert(year.climate.y >= 0.0 and year.climate.y <= 1.0)
		assert(Page.OBSERVATIONS[year.term] >= 0 and Page.OBSERVATIONS[year.term] < Page.PLATES.size())
		visits[year.term] = true
	assert(visits.size() == 24)
	year.set_term(-1)
	assert(year.term == Year.MAJOR_COLD)
	year.set_term(Year.TERMS.size())
	assert(year.term == Year.SPRING_BEGINS and year.climate == Year.AIR[0])
	pass


func both_routes_include_the_entire_collection_test() -> void:
	const Page := InkLandscape.InkPage
	var effect := InkLandscape.new()
	var cuts := {}
	for route: Array in [Page.PILGRIM, Page.RHYME]:
		effect.echo_route = route == Page.RHYME
		var index := Page.SPRING
		var seen := {}
		for i in range(Page.PLATES.size()):
			assert(not seen.has(index) and index == route[i])
			seen[index] = true
			var next := effect.next_painting(index)
			cuts[Page.passage_for(index, next)] = true
			index = next
		assert(index == Page.SPRING and seen.size() == Page.PLATES.size())
	assert(cuts.size() == Page.Passage.size())
	effect.free()
	pass


func autumn_water_turns_before_the_mountains_test() -> void:
	const Page := InkLandscape.InkPage
	var page := Page.new()
	page.season = Page.WINTER
	page.fit(Vector2(1440, 810))
	page.set_seam(page.choose_seam(Page.AUTUMN), Page.passage_for(Page.AUTUMN, Page.WINTER))
	assert(page.transition == Page.Passage.MIRROR)
	assert(page.passage_front(0.34) == 0.0 and page.passage_front(1.0) == 1.0)
	assert(page.distance_across(Vector2(0.52, 0.91), 1.78) < page.distance_across(Vector2(0.52, 0.33), 1.78))
	page.season = Page.LOTUS
	page.fit(Vector2(1440, 810))
	page.set_seam(page.choose_seam(Page.SPRING), Page.passage_for(Page.SPRING, Page.LOTUS))
	assert(page.transition == Page.Passage.PETAL and page.passage_front(0.227) == 0.0)
	assert(is_zero_approx(page.distance_across(Vector2(0.374, 0.864), 1.78)))
	page.free()
	pass


func handscroll_keeps_neighbours_offscreen_at_the_swap_test() -> void:
	const Trip := InkLandscape.InkPage.Voyage
	assert(Trip.DURATION >= 300.0 and Trip.DURATION <= 600.0)
	assert(Trip.STATIONS.size() == 10 and Trip.STATIONS.size() == Trip.FEET.size())
	for aspect: float in [0.46, 0.77, 1.0, 1.777, 2.27, 3.61]:
		var previous := -1.0
		for i in range(181):
			var position := Trip.position_at(i / 180.0)
			var camera := Trip.camera(position, aspect)
			var bank := roundi(position)
			assert(camera > previous)
			previous = camera
			if bank > 1:
				assert(Trip.frame_for(bank - 2, position, aspect).end.x < 0.0)
			if bank < Trip.STATIONS.size() - 2:
				assert(Trip.frame_for(bank + 2, position, aspect).position.x > 1.0)
			var rect := Trip.frame_for(bank, position, aspect)
			assert(is_equal_approx(rect.position.y + rect.size.y * Trip.FEET[bank], Trip.HORIZON))
		assert(is_equal_approx(Trip.position_at(1.0), float(Trip.STATIONS.size() - 1)))
	pass

func wind_reaches_the_ridge_before_the_river_test() -> void:
	const Wind := InkLandscape.InkPage.Breeze
	var tree := Vector2(0.89, 0.204)
	var lake := Vector2(0.23, 0.834)
	var first := 0.11 - 3.6 * tree.x + 2.5 * tree.y
	var last := 0.11 - 3.6 * lake.x + 2.5 * lake.y
	assert(last - first > 3.0)
	assert(Wind.at(2.7, tree, first) > Wind.at(2.7, lake, first) + 0.5)
	assert(Wind.at(5.8, tree, last) + 0.5 < Wind.at(5.8, lake, last))
	assert(is_zero_approx(Wind.at(5.8, tree, first, 1.0)))
	pass


func angler_pauses_for_more_than_five_seconds_test() -> void:
	const Page := InkLandscape.InkPage
	var sheet := Page.new()
	sheet.season = Page.WINTER
	sheet.age = 11.1
	sheet.read_air(sheet.age)
	var clock := sheet.clock
	for i in range(73):
		sheet.age = 11.1 + 0.10 * i
		sheet.read_air(sheet.age)
		assert(is_equal_approx(sheet.clock, clock))
		assert(sheet.quiet == 1.0 and sheet.breeze == 0.0)
	sheet.age = 25.0
	sheet.read_air(sheet.age)
	assert(sheet.quiet == 0.0 and sheet.clock > clock)
	sheet.free()
	pass


func moon_rises_and_the_fish_touches_its_reflection_test() -> void:
	const Page := InkLandscape.InkPage
	var sheet := Page.new()
	var pond := InkLandscape.Pond.new()
	sheet.size = Vector2(1328, 747)
	sheet.season = Page.MOON_RIVER
	sheet.day_length = Page.duration(sheet.season)
	sheet.fit(sheet.size)
	var last_y := 1.0
	for i in range(37):
		sheet.age = i * sheet.day_length / Page.SECONDS
		sheet.read_air(sheet.age)
		assert(sheet.sun.y <= last_y)
		last_y = sheet.sun.y
	assert(sheet.day_length >= 90.0 and last_y < 0.29)
	for season: int in [Page.LOTUS, Page.MOON_RIVER]:
		sheet.season = season
		sheet.fit(sheet.size)
		sheet.age = (13.47 if season == Page.LOTUS else 16.17) * sheet.day_length / Page.SECONDS
		sheet.read_air(sheet.age)
		pond.follow(sheet, 1.0)
		var pulse: Vector3 = sheet.wash.get_shader_parameter("moon_pool")
		assert(absf(pulse.z) < 0.0001 and pulse.y > sheet.river)
		var head := pond.glider(0.0) * sheet.size
		var tail := head - Vector2(51.2, 0.0) * pond.unit
		assert(tail.distance_to(Vector2(pulse.x, pulse.y) * sheet.size) < 0.03)
	sheet.free()
	pond.free()
	pass


func bell_flock_and_the_last_bird_are_separated_test() -> void:
	const Flock := InkLandscape.Flights
	assert(Flock.RUSHES >= 20 and Flock.RUSHES <= 40)
	assert(Flock.flight_delay(3) - Flock.flight_delay(2) > 1.0)
	for i in range(3, 16):
		assert(Flock.flight_delay(16) - Flock.flight_delay(i) > 3.0)
	assert(InkLandscape.BirdLife.bend(6.3) > 5.0)
	assert(InkLandscape.BirdLife.bend(12.73) < 0.0)
	assert(absf(InkLandscape.BirdLife.bend(15.9)) < 0.02)
	pass


func footprints_meet_on_the_snowy_path_test() -> void:
	const Home := InkLandscape.Hearth
	var previous := 0.0
	for i in range(301):
		var t := 0.1 * i
		var position := Home.homeward(t)
		assert(position >= previous and position <= 1.0)
		previous = position
	assert(Home.waiting(9.0) > Home.homeward(9.0) + 0.4)
	assert(absf(Home.homeward(13.5) - Home.waiting(13.5)) < 0.075)
	assert(Home.homeward(24.0) == 1.0 and Home.waiting(24.0) == 1.0)
	assert(InkLandscape.WhiteDeer.dip(12.0) == 0.0 and InkLandscape.WhiteDeer.dip(18.0) == 1.0)
	assert(InkLandscape.WhiteDeer.dip(24.0) == 0.0)
	pass


func a_vision_keeps_a_quiet_interval_test() -> void:
	const Page := InkLandscape.InkPage
	var effect := InkLandscape.new()
	effect.vision_seed = fposmod(0.056 - Page.ISLE * 0.217, 1.0)
	assert(effect.choose_vision(Page.ISLE) == Page.Vision.KUN)
	effect.last_vision = 0.0
	effect.elapsed = 177.0
	assert(effect.choose_vision(Page.ISLE) == Page.Vision.NONE)
	effect.elapsed = 182.0
	effect.vision_seed = fposmod(0.214 - Page.ISLE * 0.217, 1.0)
	assert(effect.choose_vision(Page.ISLE) == Page.Vision.DRAGON)
	effect.allow_visions = false
	assert(effect.choose_vision(Page.ISLE) == Page.Vision.NONE)
	effect.free()
	pass


func one_sun_crosses_the_river_and_desert_even_during_a_theme_change_test() -> void:
	const Page := InkLandscape.InkPage
	var host := Control.new()
	var effect := await seasonal_effect(host)
	effect.open_season(Page.AUTUMN)
	await wait_for_page(effect)
	effect._process(effect.passage_seconds + 0.1)
	effect.open_season(Page.DESERT)
	await wait_for_page(effect)
	assert(effect.scroll.transition == Page.Passage.SUNSET)
	for resolution: Vector2 in [Vector2(1440, 810), Vector2(471, 989), Vector2(1920, 605)]:
		effect._process(effect.passage_seconds * 0.25)
		host.size = resolution
		effect.on_theme_changed()
		var before: Vector2 = effect.departing.wash.get_shader_parameter("sun")
		var after: Vector2 = effect.wash.get_shader_parameter("sun")
		assert(Vector2(1.0 - before.x, before.y).is_equal_approx(after))
		assert(effect.departing.wash.get_shader_parameter("sun_radius") == effect.wash.get_shader_parameter("sun_radius"))
	effect._process(effect.passage_seconds)
	assert(effect.departing == null)
	assert(is_equal_approx(effect.wash.get_shader_parameter("sun_radius"), effect.scroll.sun_radius))
	host.free()
	pass


func each_extra_inscription_uses_its_own_column_and_atlas_test() -> void:
	const Page := InkLandscape.InkPage
	var entries := [
		[Page.ISLE, Page.Vision.KUN, "鯤遊雲海", "OceanTitles.png", 3],
		[Page.PLUM, Page.Vision.DEER, "白鹿飲泉", "DreamTitles.png", 0],
		[Page.MOON_RIVER, Page.Vision.STARS, "星河入夢", "DreamTitles.png", 1],
		[Page.ISLE, Page.Vision.DRAGON, "臥龍出岫", "DreamTitles.png", 2],
		[Page.SUMMER, Page.Vision.NONE, "芒種水田", "DreamTitles.png", 3],
	]
	for row: Array in entries:
		var sheet := Page.new()
		sheet.vision = row[1]
		sheet.almanac.set_term(Page.Almanac.GRAIN_IN_EAR)
		var plates := await Page.load_plates(row[0], sheet.vision, sheet.almanac.term)
		sheet.paint(row[0], plates)
		assert(sheet.heading() == row[2])
		assert(plates[3].resource_path == Page.FOLDER + row[3])
		assert(sheet.wash.get_shader_parameter("title_column") == row[4])
		assert(sheet.wash.get_shader_parameter("pen") == Page.Lettering.paths(row[2]))
		sheet.free()
	pass


func paused_voyage_keeps_the_right_bank_after_a_cancelled_seek_and_resize_test() -> void:
	const Page := InkLandscape.InkPage
	var tree := Engine.get_main_loop() as SceneTree
	var host := Control.new()
	var effect := await seasonal_effect(host)
	effect.open_season(Page.JADE, true)
	await wait_for_page(effect)
	effect._process(effect.passage_seconds + 0.1)
	var sheet := effect.scroll
	var trip := sheet.panorama
	var original := sheet.age
	for destination: float in [320.0, 165.0, 254.0, 104.0, original]:
		sheet.age = destination
		effect.paint_frame(sheet)
		assert(trip.resident.size() <= 3)
	while trip.loading:
		await tree.process_frame
	assert(trip.bank == 0 and trip.current == 0)
	assert(trip.resident.size() == 2 and trip.resident.has(0) and trip.resident.has(1))
	for extent: Vector2 in [Vector2(470, 845), Vector2(1664, 633), Vector2(880, 880)]:
		host.size = extent
		await tree.process_frame
		assert(sheet.size == extent and sheet.age == original)
		var rect := Page.Voyage.frame_for(0, trip.cursor, extent.aspect())
		assert(trip.marks[1].is_equal_approx(rect))
		assert(is_equal_approx(effect.wash.get_shader_parameter("camera_x"), Page.Voyage.camera(trip.cursor, extent.aspect())))
	host.free()
	pass


func paused_moon_reflection_follows_the_sky_after_resize_test() -> void:
	const Page := InkLandscape.InkPage
	var host := Control.new()
	var effect := await seasonal_effect(host)
	effect.open_season(Page.MOON_RIVER)
	await wait_for_page(effect)
	effect._process(42.0)
	var sheet := effect.scroll
	for extent: Vector2 in [Vector2(440, 928), Vector2(1590, 785)]:
		host.size = extent
		var reflection: Vector3 = sheet.wash.get_shader_parameter("moon_pool")
		assert(is_equal_approx(sheet.sun.x, reflection.x) and is_equal_approx(sheet.sun.x, sheet.moon_pool.x))
		assert(sheet.age == 42.0)
	host.free()
	pass


func paused_preview_print_uses_a_clean_copy_of_the_selected_vision_test() -> void:
	const Page := InkLandscape.InkPage
	const Preview := preload("res://agent/test/visual/ink_landscape/InkLandscapePreview.gd")
	const Print := preload("res://agent/test/visual/ink_landscape/InkPrint.gd")
	const Scene := preload("res://agent/test/visual/ink_landscape/InkLandscapePreview.tscn")
	var screen := SubViewport.new()
	screen.disable_3d = true
	screen.size = Vector2i(960, 540)
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await attach_stage(screen)
	var previous_theme := ThemeColor.current_theme
	var viewer := Scene.instantiate() as Preview
	screen.add_child(viewer)
	await wait_for_page(viewer.effect)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_F9
	viewer._unhandled_key_input(key)
	await wait_for_page(viewer.effect)
	var source := viewer.effect
	assert(ThemeColor.is_dark_theme() and source.scroll.vision == Page.Vision.STARS)
	assert(source.scroll.heading() == "星河入夢" and source.scroll.day_length == 96.0)
	viewer.set_paused(true)
	source._process(64.0 - source.scroll.age)
	var phase := source.almanac.phase
	key.keycode = KEY_M
	viewer._unhandled_key_input(key)
	assert(not is_equal_approx(phase, source.almanac.phase))
	assert(source.wash.get_shader_parameter("phase") == source.almanac.phase)
	if not OSUtils.is_headless():
		var cover := ColorRect.new()
		cover.color = Color.MAGENTA
		cover.size = Vector2(screen.size)
		viewer.add_child(cover)
		var studio := Print.new()
		viewer.add_child(studio)
		var photo := await studio.develop(source, screen.size)
		assert(photo != null and photo.get_size() == screen.size)
		var painted := 0
		for y in range(8, screen.size.y, 24):
			for x in range(8, screen.size.x, 24):
				var pixel := photo.get_pixel(x, y)
				assert(pixel != Color.MAGENTA)
				if pixel.g > 0.34:
					painted += 1
		assert(painted > 12)
		assert(screen.get_texture().get_image().get_pixel(540, 270) == Color.MAGENTA)
	assert(viewer.paused and is_equal_approx(source.scroll.age, 64.0))
	assert(source.scroll.vision == Page.Vision.STARS and not source.completing)
	screen.free()
	assert(ThemeColor.current_theme == previous_theme)
	pass
