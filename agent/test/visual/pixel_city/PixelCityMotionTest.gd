extends RefCounted


static func duplicate_and_late_events_are_idempotent_test() -> void:
	var city := PixelCity.new()
	city.on_tool_execution_start(11, "a", "read", {})
	city.on_tool_execution_start(11, "a", "read", {})
	city.on_tool_execution_start(12, "a", "read", {})
	assert(city.active_tool_count == 2 and city.vehicles.size() == 2)
	city.on_tool_execution_end(12, "a", "read", AgentToolResult.error("failed"))
	city.on_tool_execution_end(12, "a", "read", AgentToolResult.ok("late"))
	city.on_tool_execution_end(99, "a", "read", AgentToolResult.error("unknown"))
	assert(city.active_tool_count == 1)
	assert(city.vehicles[0].result == PixelCity.VehicleResult.RUNNING)
	assert(city.vehicles[1].result == PixelCity.VehicleResult.FAILED)
	city.on_session_detached(11)
	city.on_tool_execution_end(11, "a", "read", AgentToolResult.ok("late"))
	assert(city.active_calls.is_empty() and city.active_tool_count == 0)
	city.free()
	pass


static func long_running_car_returns_until_completion_test() -> void:
	var city := PixelCity.new()
	city.size = Vector2(1280, 720)
	city.on_agent_start(1)
	city.on_tool_execution_start(1, "work", "build", {})
	for i in 12:
		city.advance_animation(2.0)
		assert(city.vehicles.size() == 1)
		assert(city.vehicles[0].progress >= -0.10 and city.vehicles[0].progress <= 1.10)
	city.on_tool_execution_end(1, "work", "build", AgentToolResult.ok("done"))
	city.advance_animation(6.0)
	assert(city.vehicles.is_empty())
	city.free()
	pass


static func visual_capacity_does_not_drop_active_calls_test() -> void:
	var city := PixelCity.new()
	for i in PixelCity.MAX_VEHICLES + 5:
		city.on_tool_execution_start(i % 2, str(i), "read", {})
	assert(city.vehicles.size() == PixelCity.MAX_VEHICLES)
	assert(city.active_tool_count == PixelCity.MAX_VEHICLES + 5)
	city.on_tool_execution_end(0, "0", "read", AgentToolResult.ok("done"))
	assert(city.active_tool_count == PixelCity.MAX_VEHICLES + 4)
	for car in city.vehicles:
		assert(not car.exiting)
	city.on_agent_end(1, "Stop.")
	assert(city.active_tool_count == 0 and city.active_calls.is_empty())
	for car in city.vehicles:
		assert(car.exiting)
	city.free()
	pass


static func scrolling_reuses_unchanged_facades_test() -> void:
	var layer := PixelCityLayer.new()
	var size := Vector2(1440.0, 810.0)
	layer.update_visual(size, 3.0, 0.0, 0.0, 0.0, 0.3, 0.0)
	var building := layer.buildings[4]
	var profile := building.profile
	var start := building.position.x
	var count := layer.buildings.size()
	layer.update_visual(size, 3.0, 264.0, 2.0, 0.0, 0.3, 0.0)
	assert(layer.buildings[3] == building and building.profile == profile)
	assert(is_equal_approx(start - building.position.x, 264.0 * layer.parallax_factor))
	layer.update_visual(size, 3.0, 327680.0, 32000.0, 1.0, 0.3, 0.0)
	assert(count == layer.buildings.size())
	for i in count:
		assert(layer.buildings[i].world_index == layer.first_index + i)
		assert(layer.buildings[i].daylight == 1.0)
	layer.free()
	pass


static func weather_and_camera_are_independent_of_tools_test() -> void:
	var quiet := PixelCity.new()
	var busy := PixelCity.new()
	for city in [quiet, busy]:
		city.size = Vector2(960, 540)
		city.on_agent_start(4)
	busy.on_tool_execution_start(4, "job", "build", {})
	for i in 100:
		busy.on_message_update(4, "more", OpenAiClient.STREAM_KIND_CONTENT)
		busy.advance_animation(0.5)
		quiet.advance_animation(0.5)
		assert(is_equal_approx(busy.rain_intensity, quiet.rain_intensity))
		assert(is_equal_approx(busy.camera_x, quiet.camera_x))
		assert(busy.train.position == quiet.train.position)
		assert(busy.ferry.position == quiet.ferry.position)
		if i == 67:
			assert(busy.rain_intensity > 0.6)
	assert(busy.rain_intensity == 0.0)
	quiet.free()
	busy.free()
	pass


static func shoreline_and_train_stay_registered_after_resize_test() -> void:
	var city := PixelCity.new()
	city.camera_x = 23.5
	for size in [Vector2(720, 480), Vector2(521, 911), Vector2(1440, 600), Vector2(3840, 2160)]:
		city.size = size
		city.update_child_nodes()
		assert(is_equal_approx(city.river.top, city.harbor.position.y))
		assert(is_equal_approx(city.river.top, city.near_city_layer.buildings[1].position.y))
		var track := city.bridge_layer.position.y + PixelBridgeLayer.TRACK_OFFSET * city.pixel_size()
		assert(is_equal_approx(track, city.train.position.y))
		assert(city.river.top < city.ferry.position.y and city.ferry.position.y < track)
	city.free()
	pass


static func passing_cars_keep_their_lane_and_gap_test() -> void:
	var city := PixelCity.new()
	city.size = Vector2(490, 890)
	city.on_agent_start(1)
	for i in PixelCity.MAX_VEHICLES:
		city.on_tool_execution_start(i, "same", "build", {})
	var outbound := 0
	for car in city.vehicles:
		outbound += car.lane
	assert(outbound == PixelCity.MAX_VEHICLES / 2)
	for tick in 360:
		if tick == 30:
			for i in range(4, PixelCity.MAX_VEHICLES):
				city.on_tool_execution_end(i, "same", "build", AgentToolResult.ok("done"))
		city.advance_traffic(0.1)
		for car in city.vehicles:
			for other in city.vehicles:
				if car != other and car.lane == other.lane:
					assert(absf(other.progress - car.progress) >= city.vehicle_gap() - 0.0001)
	assert(city.vehicles.size() == 4 and city.active_tool_count == 4)
	city.free()
	pass


static func late_result_crosses_the_screen_before_leaving_test() -> void:
	var city := PixelCity.new()
	city.size = Vector2(1280, 720)
	city.on_agent_start(1)
	city.on_tool_execution_start(1, "late", "build", {})
	var car := city.vehicles[0]
	car.progress = 1.03
	city.on_tool_execution_end(1, "late", "build", AgentToolResult.error("timeout"))
	city.advance_traffic(0.4)
	assert(city.vehicles.size() == 1 and car.progress < 0.0)
	city.advance_traffic(2.0)
	assert(car.progress > 0.3 and car.result == PixelCity.VehicleResult.FAILED)
	city.advance_traffic(3.0)
	assert(city.vehicles.is_empty())
	city.free()
	pass


static func signal_follows_the_tail_in_both_directions_test() -> void:
	var city := PixelCity.new()
	city.size = Vector2(1280, 720)
	city.on_agent_start(1)
	var train := city.train
	var bridge := city.bridge_layer
	var signal_bay := bridge.bays[3]
	var lamp := signal_bay.lamp
	assert(lamp.signal_post)
	var pole := signal_bay.position.x + lamp.position.x * bridge.pixel
	for time in [1.0, 1.0 + train.HEADWAY]:
		train.update_visual(city.view_size, bridge.pixel, time, true)
		assert(train.visible)
		assert((train.scale.x > 0) == (time < train.HEADWAY))
		train.position.x = pole - 2.0 * train.scale.x
		train.update_signals(bridge)
		assert(lamp.aspect == PixelBridgePierLights.Aspect.CLEAR)
		train.position.x = pole + 4.0 * train.scale.x
		train.update_signals(bridge)
		assert(lamp.aspect == PixelBridgePierLights.Aspect.STOP)
		train.position.x += train.CAR_LENGTH * train.CARS * train.scale.x
		train.update_signals(bridge)
		assert(lamp.aspect == PixelBridgePierLights.Aspect.STOP)
		train.position.x += 28.0 * train.scale.x
		train.update_signals(bridge)
		assert(lamp.aspect == PixelBridgePierLights.Aspect.CAUTION)
		train.position.x += 90.0 * train.scale.x
		train.update_signals(bridge)
		assert(lamp.aspect == PixelBridgePierLights.Aspect.CLEAR)
	city.free()
	pass
