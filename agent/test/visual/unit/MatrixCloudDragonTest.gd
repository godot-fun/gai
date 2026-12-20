extends RefCounted

const Storm := MatrixRain.Storm
const Lightning := Storm.Lightning
const Cloud := Storm.CloudDragon
const VIEW := Vector2(1280, 720)


## Seed 58 starts with a glance, followed by nearly three seconds of empty
## sky. The two random streams let us vary the weather over the same route.
static func in_gap(seed_value: int) -> MatrixRain:
	var rain := MatrixRain.new()
	rain.size = VIEW
	rain.create_rain_renderer()
	rain.visible = true
	var storm := rain.storm
	var flight := storm.dragon.flight
	flight.rng.seed = 58
	storm.cloud_dragon.rng.seed = seed_value
	rain.on_agent_start(1)
	storm.advance(0.25, 0.25, VIEW, 0.0, false)
	var time := flight.takeoff + flight.duration + 0.02
	storm.advance(time - 0.25, time, VIEW, 0.0, false)
	assert(not flight.airborne and flight.next_takeoff - time > 2.5)
	return rain


static func flash(rain: MatrixRain) -> float:
	var storm := rain.storm
	var sky := storm.cloud_dragon
	var time := sky.scheduled + 0.001
	assert(is_finite(time))
	storm.advance(time - storm.flight_clock, time, VIEW, 0.0, false)
	assert(storm.lightning.visible and sky.visible and sky.revealed)
	assert(storm.lightning.impacts[sky.source].w == Lightning.CLOUD)
	return time


func lightning_reveals_a_coiling_silhouette_behind_the_bolt_test() -> void:
	var rain := in_gap(2)
	var storm := rain.storm
	var sky := storm.cloud_dragon
	var time := flash(rain)
	assert(sky.get_index() < storm.lightning.get_index() and storm.lightning.get_index() < storm.mist.get_index())
	assert(not storm.dragon.visible and storm.dragon.wind == Vector4.ZERO and storm.dragon.pearl == Vector4.ZERO)
	assert(sky.silhouette.multimesh == storm.dragon.multimesh)
	assert(sky.sky.get_shader_parameter("source_slot") == sky.source)
	assert(sky.sky.get_shader_parameter("storm") == storm.lightning.surface.get_shader_parameter("storm"))
	var first := sky.spine.duplicate()
	var bounds := Rect2(Vector2(first[0].x, first[0].y), Vector2.ZERO)
	var near_depth := 0.0
	var far_depth := INF
	for bone in first:
		assert(bone.is_finite())
		bounds = bounds.expand(Vector2(bone.x, bone.y))
		var radius := Vector2(bone.z, bone.w).length()
		near_depth = maxf(near_depth, radius)
		far_depth = minf(far_depth, radius)
	assert(bounds.size.x > VIEW.x * 0.8 and bounds.size.y > VIEW.y * 0.5)
	assert(far_depth > 0.0 and near_depth > far_depth * 1.25)
	storm.advance(0.29, time + 0.29, VIEW, 0.0, false)
	assert(sky.spine[0] != first[0] and sky.spine[43] != first[43])
	assert(not storm.dragon.visible and storm.mist.visible)
	rain.free()
	pass


func a_later_tool_bolt_cannot_keep_the_same_shadow_alive_test() -> void:
	var rain := in_gap(2)
	var storm := rain.storm
	var sky := storm.cloud_dragon
	var time := flash(rain)
	var first := sky.source
	storm.lightning.strike(Vector2(0.6, 0.43), time + 0.4, MatrixRain.ToolState.SUCCESS)
	storm.advance(0.4, time + 0.4, VIEW, 0.0, false)
	assert(sky.visible and sky.source == first)
	storm.advance(Cloud.FLASH_END - 0.39, time + Cloud.FLASH_END + 0.01, VIEW, 0.0, false)
	assert(storm.lightning.visible and not sky.visible and not sky.revealed)
	assert(sky.source == -1 and sky.canvas.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	storm.advance(0.10, time + Cloud.FLASH_END + 0.11, VIEW, 0.0, false)
	assert(not sky.visible)
	rain.free()
	pass


## A late frame may land right on the last viable moment, or miss it entirely.
## Rain can accelerate during the flash without bringing two dragons on screen.
func a_late_flash_leaves_room_for_the_next_flight_at_full_speed_test() -> void:
	for late: bool in [false, true]:
		var rain := in_gap(2)
		var storm := rain.storm
		var sky := storm.cloud_dragon
		var flight := storm.dragon.flight
		var takeoff := flight.next_takeoff
		var time := takeoff - Cloud.CLEARANCE + (0.01 if late else -0.01)
		assert(time > sky.scheduled)
		storm.advance(time - storm.flight_clock, time, VIEW, 0.0, false)
		assert(sky.scheduled == INF and sky.revealed == (not late))
		assert(storm.lightning.visible == (not late))
		if not late:
			assert(sky.next_reveal >= time + 14.0 and sky.next_reveal <= time + 22.0)
		var step := Cloud.FLASH_END + 0.005
		time += step
		storm.advance(step, time, VIEW, 1.0, false)
		assert(not sky.visible and not flight.airborne and flight.next_takeoff == takeoff)
		storm.lightning.strike(Vector2(0.38, 0.42), time, MatrixRain.ToolState.RUNNING)
		storm.advance(0.1, time + 0.1, VIEW, 1.0, false)
		assert(flight.airborne and flight.takeoff == takeoff and storm.lightning.visible)
		assert(not sky.visible and sky.candidate == -1)
		rain.free()
	pass


func overwritten_lightning_slots_and_session_stop_clear_the_shadow_test() -> void:
	var rain := in_gap(2)
	var storm := rain.storm
	var sky := storm.cloud_dragon
	var time := flash(rain)
	for i in Lightning.CAPACITY:
		storm.lightning.strike(Vector2(0.46, 0.64), time + 0.03, MatrixRain.ToolState.RUNNING)
	assert(not sky.visible and not sky.revealed)
	storm.advance(0.03, time + 0.03, VIEW, 0.0, false)
	assert(not sky.visible and storm.lightning.visible)
	rain.free()

	rain = in_gap(2)
	flash(rain)
	rain.on_agent_end(1, "")
	assert(not rain.storm.cloud_dragon.visible and not rain.storm.lightning.visible)
	rain.on_agent_start(2)
	assert(rain.storm.cloud_dragon.source == -1 and rain.storm.cloud_dragon.scheduled == INF)
	assert(not rain.storm.cloud_dragon.visible and rain.storm.cloud_dragon.next_reveal == 0.0)
	rain.free()
	pass


func a_flash_reprojects_without_changing_the_weather_or_route_test() -> void:
	var rain := in_gap(2)
	var storm := rain.storm
	var sky := storm.cloud_dragon
	var time := flash(rain)
	var pose := sky.spine.duplicate()
	var weather := sky.rng.state
	var route := storm.dragon.flight.rng.state
	for view: Vector2 in [Vector2(360, 800), Vector2(3840, 1080), Vector2(2160, 3840), VIEW]:
		storm.advance(0.0, time, view, 0.0, false)
		assert(sky.visible and sky.scale == view and sky.position == view * 0.5)
		assert(sky.canvas.size.x <= Cloud.MAX_WIDTH and sky.canvas.size.y <= Cloud.MAX_HEIGHT)
		assert(sky.rng.state == weather and storm.dragon.flight.rng.state == route)
		for bone in sky.spine:
			assert(bone.is_finite())
	assert(sky.spine == pose)
	storm.advance(0.0, time, Vector2(230, 700), 0.0, false)
	assert(not sky.visible and not sky.revealed)
	storm.advance(0.0, time, VIEW, 0.0, false)
	assert(not sky.visible)
	rain.free()
	pass


func tool_lightning_can_reveal_the_dragon_but_never_over_the_answer_test() -> void:
	var seen := 0
	for i in range(1, 10):
		var rain := in_gap(i)
		var storm := rain.storm
		var sky := storm.cloud_dragon
		var time := storm.flight_clock
		storm.lightning.strike(Vector2(0.36, 0.52), time, MatrixRain.ToolState.RUNNING)
		storm.advance(0.0, time, VIEW, 0.0, false)
		if sky.revealed:
			seen += 1
			assert(sky.visible and sky.scheduled == INF)
		storm.begin_answer(VIEW)
		storm.advance(0.1, time + 0.1, VIEW, 0.0, false)
		assert(storm.seal_shown and not sky.visible)
		storm.lightning.strike(Vector2(0.36, 0.61), time + 0.2, MatrixRain.ToolState.SUCCESS)
		storm.advance(0.1, time + 0.2, VIEW, 0.0, false)
		assert(not sky.visible and storm.lightning.visible)
		rain.free()
	assert(seen > 0 and seen < 9)
	pass


func distant_forks_can_flash_without_a_dragon_and_do_not_repeat_in_a_gap_test() -> void:
	var seen := 0
	var empty := 0
	var quiet := 0
	for i in range(1, 11):
		var rain := in_gap(i)
		var storm := rain.storm
		var sky := storm.cloud_dragon
		var time := sky.scheduled
		if is_finite(time):
			storm.advance(time - storm.flight_clock + 0.001, time + 0.001, VIEW, 0.0, false)
			assert(sky.visible and sky.scheduled == INF)
			if sky.revealed:
				seen += 1
			else:
				empty += 1
				assert(sky.canvas.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		else:
			quiet += 1
		var end := storm.dragon.flight.next_takeoff - 0.01
		storm.advance(end - storm.flight_clock, end, VIEW, 0.0, false)
		assert(not sky.visible and not sky.revealed and sky.scheduled == INF)
		rain.free()
	assert(seen > 0 and empty > 0 and quiet > 0)
	pass
