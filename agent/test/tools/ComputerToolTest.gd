extends RefCounted


class MouseProbe extends ComputerAction.MouseAction:
	var executed := false

	func async_mouse(_mapping: ComputerScreenshot, _cancel_scope: CancelScope) -> String:
		executed = true
		return ""


static func observe() -> void:
	var screen := DisplayServer.get_primary_screen()
	ComputerScreenshot.latest = ComputerScreenshot.new(screen, -1, ScreenUtils.screen_rect(screen), Vector2i(80, 64))
	pass


## Prevalidation runs before cancellation. Never send test inputs to the desktop.
static func validate_batch(steps: Array, id: int = 1) -> String:
	var args: Dictionary[String, Variant] = {"actions":steps}
	var scope := CancelScope.new()
	scope.cancel()
	var result := await ComputerTool.new().async_execute(AgentSession.new(id), args, scope)
	assert(result.is_error)
	return "" if result.content == "Cancelled" else result.content


static func schema_and_validation_test() -> void:
	var tool := ComputerTool.new()
	var schema := tool.get_parameters()
	assert(schema.properties.keys() == ["actions"] and schema.required == ["actions"])
	assert(AgentToolRegistry.tools.has("computer") == (OSUtils.is_windows() and AgentSetting.get_computer_tool_enabled()))
	for mouse in ["left", "right", "wheel", "back", "forward"]:
		var click := JsonUtils.dict_to_object({"action":"click","x":1,"y":0,"mouse":mouse}, ComputerAction) as ComputerAction
		assert(click != null and click.mouse == mouse and click.validate().is_empty())
		var encoded: Dictionary = JSON.parse_string(click.serialize())
		assert(encoded.mouse == mouse and encoded.keys == [])
	var press := ComputerAction.Keypress.new()
	press.keys = ["CTRL","shift","s"]
	assert(ComputerAction.key_codes(press.keys) == PackedInt32Array([17, 16, 83]))
	press.keys = ["WIN","F12"]
	assert(ComputerAction.key_codes(press.keys) == PackedInt32Array([91, 123]))
	press.keys = ["F1", "f24"]
	assert(ComputerAction.key_codes(press.keys) == PackedInt32Array([112, 135]))
	for key in ["F0", "F25", "F1x"]:
		press.keys = [key]
		assert(ComputerAction.key_codes(press.keys).is_empty())
	press.keys = ["CTRL","ctrl"]
	assert(ComputerAction.key_codes(press.keys).is_empty())
	press.keys = ["Enter", "return"]
	assert(press.validate() == "Unknown key combination")
	press.keys = [" ctrl ", "f", "9"]
	assert(ComputerAction.key_codes(press.keys) == PackedInt32Array([17, 70, 57]))
	var scope := CancelScope.new()
	scope.cancel()
	for invalid in [
		{"window":11, "actions":[{"action":"screenshot_monitor"}]}, {"actions":[]},
		{"actions":[{"action":"activate","window":11}]}, {"actions":[{"action":"launch_app","app":"x"}]},
		{"actions":[{"action":"keypress","keys":[]}]},
		{"actions":[{"action":"keypress"}]}, {"actions":[{"action":"drag","x":0,"y":0,"to_x":1}]},
		{"actions":[{"action":"keypress","keys":["CTRL","unknown"]}]}, {"actions":[{"action":"keypress","keys":"CTRL"}]},
		{"actions":[{"action":"click","x":1,"y":2,"keys":[2]}]},
		{"actions":[{"action":"move","x":1.5,"y":2}]},
		{"actions":[{"action":"move","x":"1","y":2}]},
		{"actions":[{"action":"type","text":123}]},
		{"actions":[{"action":"drag","path":[{"x":1,"y":2},{"x":3,"y":4}]}]},
		{"actions":[{"action":"drag","x":1,"y":2,"to_y":3}]},
		{"actions":[{"action":"click","x":1,"y":1,"mouse":"middle"}]},
		{"actions":[{"action":"keypress","key":"unknown"}]},
		{"actions":[{"action":"click","mouse":"left","x":-1,"y":1}]},
		{"actions":[{"action":"click","mouse":"left","x":4294967296,"y":1}]},
		{"actions":[{"action":"scroll","x":0,"y":1}]}
	]:
		var args: Dictionary[String, Variant] = {}
		args.assign(invalid)
		var result := await tool.async_execute(AgentSession.new(1), args, scope)
		assert(result.is_error and result.content != "Cancelled")
	pass


static func step_validation_order_test() -> void:
	var monitor := ComputerAction.ScreenshotMonitor.new()
	monitor.screen = -2
	assert(monitor.validate_step(null, false) == "Invalid screen")
	var click := ComputerAction.Click.new()
	assert(click.validate_step(null, true) == "Invalid coordinate")
	click.x = 0
	click.y = 0
	assert(click.validate_step(null, true) == "Take a screenshot before using coordinates")
	pass


static func last_action_test() -> void:
	for action in ["list_apps", "list_windows", "screenshot_monitor", "screenshot_window"]:
		var error := await validate_batch([{"action":action}, {"action":"wait"}])
		assert(error == action + " must be last at step 1")
		assert((await validate_batch([{"action":"wait"}, {"action":action}])).is_empty())
	pass


static func action_defaults_test() -> void:
	for step: Dictionary in [
		{"action":"click","mouse":"left","y":0},
		{"action":"move","x":0}, {"action":"type"}, {"action":"keypress"}, {"action":"drag"},
		{"action":"scroll","x":0,"y":0},
		{"action":"drag","x":0,"y":0,"to_x":1}
	]:
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		assert(action != null and not action.validate().is_empty())
	for step: Dictionary in [
		{"action":"wait","ms":20}, {"action":"screenshot_monitor"}, {"action":"type","text":"abc","window":1},
		{"action":"click","mouse":"left","x":0,"y":0,"count":2,"screenshotId":"a1"},
		{"action":"drag","x":0,"y":0,"to_x":1,"to_y":0,"z":1}
	]:
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		assert(action != null and action.validate().is_empty())
	pass


static func action_validation_test() -> void:
	for step: Dictionary in [
		{"action":"move","x":1,"y":2},
		{"action":"double_click","x":1,"y":2},
		{"action":"click","x":1,"y":2,"mouse":"left","keys":["CTRL"]},
		{"action":"scroll","x":1,"y":2,"scroll_x":0,"scroll_y":-1000}
	]:
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		assert(action != null and action.validate().is_empty())
		step.y = -1
		action = JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		assert(action != null and action.validate() == "Invalid coordinate")
		step.y = 1.5
		assert(JsonUtils.dict_to_object(step, ComputerAction) == null)
	var scroll := ComputerAction.Scroll.new()
	scroll.x = 0
	scroll.y = 0
	for amount in [0, 1001, -1001]:
		scroll.scroll_x = amount
		assert(scroll.validate() == "Invalid scroll amount")
	var drag := JsonUtils.dict_to_object({"action":"drag","x":1,"y":2,"to_x":0,"to_y":-1}, ComputerAction) as ComputerAction
	assert(drag != null and drag.validate() == "Invalid coordinate")
	for step: Dictionary in [
		{"action":"keypress","keys":["CTRL","ctrl"]},
		{"action":"click","mouse":"left","x":0,"y":0,"keys":["unknown"]}
	]:
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		assert(action != null and action.validate() == "Unknown key combination")
	pass


static func action_deserialize_and_validate_test() -> void:
	var click := JsonUtils.dict_to_object({"action":"click","x":0.0,"y":2.0,"mouse":"right"}, ComputerAction) as ComputerAction
	assert(click != null and click.x == 0 and click.y == 2 and click.mouse == "right")
	click.mouse = "middle"
	assert(click.validate() == "Invalid mouse value")
	assert(JsonUtils.dict_to_object({}, ComputerAction) == null)
	assert(JsonUtils.dict_to_object({"action":"unknown"}, ComputerAction) == null)
	for amount: Variant in ["1", 1.5]:
		assert(JsonUtils.dict_to_object({"action":"scroll","x":0,"y":0,"scroll_x":amount,"scroll_y":0}, ComputerAction) == null)
	assert(JsonUtils.dict_to_object({"action":"type","text":123}, ComputerAction) == null)
	assert(JsonUtils.dict_to_object({"action":"click","x":0,"y":0,"mouse":1}, ComputerAction) == null)
	assert(JsonUtils.dict_to_object({"action":"drag","x":0,"y":0,"to_x":1,"to_y":"2"}, ComputerAction) == null)
	for step: Dictionary in [
		{"action":"keypress","keys":[2]},
		{"action":"scroll","x":0,"y":0,"scroll_x":1,"scroll_y":0,"keys":["CTRL",2]},
		{"action":"drag","x":0,"y":0,"to_x":1,"to_y":2,"keys":"SHIFT"}
	]:
		assert(JsonUtils.dict_to_object(step, ComputerAction) == null)
	assert(JsonUtils.dict_to_object({"action":"move","x":4294967296,"y":0}, ComputerAction) == null)
	assert((JsonUtils.dict_to_object({"action":"type"}, ComputerAction) as ComputerAction).validate() == "Expected non-empty text")
	for value: Variant in [null, "1", 1.5, 4294967296]:
		assert(JsonUtils.dict_to_object({"action":"drag","x":0,"y":0,"to_x":value,"to_y":2}, ComputerAction) == null)
	pass


static func mixed_action_deserialization_test() -> void:
	var tool := ComputerTool.new()
	observe()
	var args := tool.parse_args('{"actions":[{"action":"drag","x":1,"y":2,"to_x":3,"to_y":4,"keys":["SHIFT"]},{"action":"keypress","keys":["CTRL","A"]}]}')
	var drag := JsonUtils.dict_to_object(args.actions[0], ComputerAction) as ComputerAction.Drag
	var press := JsonUtils.dict_to_object(args.actions[1], ComputerAction) as ComputerAction.Keypress
	assert(drag != null and drag.keys == ["SHIFT"])
	assert(ComputerAction.key_codes(drag.keys) == PackedInt32Array([16]))
	assert(drag.point() == Vector2i(1, 2) and drag.target_point() == Vector2i(3, 4))
	assert(press.keys == ["CTRL", "A"])
	assert(JSON.parse_string(JsonUtils.object_to_json([drag, press])) == args.actions)
	var invalid := [{"action":"type","text":"skip"}, {"action":"unknown"}]
	assert(not (await validate_batch(invalid)).is_empty())
	var rejected := await validate_batch([{"action":"wait"}, {"action":"move","x":"1","y":0}])
	assert(rejected == "Invalid action at step 2")
	rejected = await validate_batch([{"action":"type","text":"skip"}, {"action":"move","x":-1,"y":0}])
	assert(rejected == "Invalid coordinate at step 2")
	rejected = await validate_batch([{"action":"type","text":"skip"}, {"action":"keypress"}])
	assert(rejected == "Expected a keys array with a key for keypress at step 2")
	ComputerScreenshot.latest = null
	pass


static func action_serialization_test() -> void:
	for step: Dictionary in [
		{"action":"wait"}, {"action":"screenshot_monitor"}, {"action":"screenshot_window"}, {"action":"type","text":"test"},
		{"action":"keypress","keys":["CTRL","A"]}, {"action":"move","x":1,"y":2},
		{"action":"double_click","x":1,"y":2}, {"action":"click","x":0,"y":0},
		{"action":"click","x":1,"y":2,"mouse":"right","keys":["CTRL"]},
		{"action":"scroll","x":1,"y":2,"scroll_y":3}, {"action":"scroll","x":1,"y":2,"scroll_x":-1},
		{"action":"drag","x":0,"y":0,"to_x":1,"to_y":2}
	]:
		var action := JsonUtils.dict_to_object(step, ComputerAction) as ComputerAction
		assert(action != null and action.validate().is_empty())
		var json := action.serialize()
		var restored := JsonUtils.json_to_object(json, ComputerAction) as ComputerAction
		assert(restored != null and restored.get_script() == action.get_script())
		assert(restored.validate().is_empty() and str(restored) == str(action))
		assert(JSON.parse_string(restored.serialize()) == JSON.parse_string(json))
		assert((action is ComputerAction.MouseAction) == (action.action in ["click", "double_click", "move", "drag", "scroll"]))
	pass


static func session_and_coordinates_test() -> void:
	var click := {"action":"click","mouse":"left","x":4,"y":5}
	var rejected := await validate_batch([click])
	assert(not rejected.is_empty())
	observe()
	rejected = await validate_batch([click, {"action":"click","mouse":"left","x":80,"y":0}])
	assert(rejected == "Point outside the latest image at step 2")
	var steps := [click, {"action":"type","text":"hello"}, {"action":"keypress","keys":["CTRL","S"]}]
	assert((await validate_batch(steps, 2)).is_empty())
	assert((await validate_batch([click])).is_empty())
	ComputerScreenshot.latest = null
	pass


static func screenshot_targets_test() -> void:
	var monitor := JsonUtils.dict_to_object({"action":"screenshot_monitor","window":1}, ComputerAction) as ComputerAction.ScreenshotMonitor
	assert(monitor.screen == -1 and str(monitor) == "screenshot_monitor(-1)")
	var window := JsonUtils.dict_to_object({"action":"screenshot_window","screen":0}, ComputerAction) as ComputerAction.ScreenshotWindow
	assert(window.window == 0 and str(window) == "screenshot_window(0)")
	for invalid in [{"action":"screenshot"}, {"action":"screenshot_window","window":-1}]:
		assert(not (await validate_batch([invalid])).is_empty())
	pass


static func screenshot_monitor_test() -> void:
	var shot := JsonUtils.dict_to_object({"action":"screenshot_monitor","screen":1}, ComputerAction) as ComputerAction.ScreenshotMonitor
	assert(shot.screen == 1 and str(shot) == "screenshot_monitor(1)")
	for screen in range(DisplayServer.get_screen_count()):
		shot.screen = screen
		assert(shot.validate().is_empty())
		assert(str(shot) == "screenshot_monitor(%d)" % screen)
	for screen in [-2, DisplayServer.get_screen_count(), 0.5, "0"]:
		var result := await validate_batch([{"action":"type","text":"skip"}, {"action":"screenshot_monitor","screen":screen}])
		assert(not result.is_empty())
	pass


static func mouse_rechecks_window_before_input_test() -> void:
	var step := MouseProbe.new()
	var scope := CancelScope.new()
	var mapping := ComputerScreenshot.new(0, 0, Rect2i(0, 0, 80, 64), Vector2i(80, 64))
	var result := await step.async_execute(mapping, scope)
	assert(result.is_error and result.content == "Target changed, take a new screenshot")
	assert(not step.executed)
	mapping.window = -1
	result = await step.async_execute(mapping, scope)
	assert(result == null and step.executed)
	pass


static func selected_display_bounds_change_test() -> void:
	var click := {"action":"click","x":5,"y":5,"mouse":"left"}
	observe()
	ComputerScreenshot.latest.rect.position.x += 100
	var result := await validate_batch([{"action":"type","text":"skip"}, click])
	assert(result == "Target changed, take a new screenshot at step 2")
	observe()
	assert((await validate_batch([click])).is_empty())
	observe()
	var mapping := ComputerScreenshot.latest
	mapping.rect.size.x += 10
	for i in 2:
		assert(not (await validate_batch([click])).is_empty())
		assert(ComputerScreenshot.latest == mapping)
	ComputerScreenshot.latest = null
	pass


static func shared_screenshot_survives_session_cleanup_test() -> void:
	observe()
	var mapping := ComputerScreenshot.latest
	AgentEvents.events.session_stop.emit(22, "")
	AgentEvents.events.session_removed.emit(22)
	assert(ComputerScreenshot.latest == mapping)
	ComputerScreenshot.latest = null
	pass


static func headless_capture_preserves_mapping_test() -> void:
	if not OSUtils.is_headless():
		return
	var tool := ComputerTool.new()
	var mapping := ComputerScreenshot.new(0, -1, Rect2i(0, 0, 80, 64), Vector2i(80, 64))
	ComputerScreenshot.latest = mapping
	var args: Dictionary[String, Variant] = {"actions":[{"action":"screenshot_monitor"}]}
	var result := await tool.async_execute(AgentSession.new(3), args, CancelScope.new())
	assert(result.is_error and result.content.contains("Screen unavailable"))
	assert(ComputerScreenshot.latest == mapping and result.deferred_messages.is_empty())
	ComputerScreenshot.latest = null
	pass


static func cancelled_request_test() -> void:
	var tool := ComputerTool.new()
	observe()
	var mapping := ComputerScreenshot.latest
	var cancel_scope := CancelScope.new()
	cancel_scope.cancel()
	var args: Dictionary[String, Variant] = {"actions":[{"action":"type","text":"cancelled"}]}
	var result := await tool.async_execute(AgentSession.new(3), args, cancel_scope)
	assert(result.is_error)
	assert(ComputerScreenshot.latest == mapping)
	ComputerScreenshot.latest = null
	pass


static func cancelled_text_input_test() -> void:
	var scope := CancelScope.new()
	scope.cancel()
	var step := ComputerAction.TypeText.new()
	step.text = "cancelled"
	var result := await step.async_execute(null, scope)
	assert(result.is_error and result.content == "Cancelled, text may be partially entered")
	pass


static func cancelled_drag_input_test() -> void:
	var scope := CancelScope.new()
	scope.cancel()
	var drag := JsonUtils.dict_to_object({"action":"drag","x":1,"y":2,"to_x":20,"to_y":30}, ComputerAction) as ComputerAction.Drag
	var mapping := ComputerScreenshot.new(0, -1, Rect2i(0, 0, 80, 64), Vector2i(80, 64))
	var result := await drag.async_execute(mapping, scope)
	assert(result.is_error and result.content == "Drag cancelled")
	pass


static func session_stop_cancels_running_batch_test() -> void:
	var tool := ComputerTool.new()
	var session := AgentSession.new(7)
	var runtime := RuntimeManager.get_or_create_runtime(session.id)
	var args: Dictionary[String, Variant] = {"actions":[{"action":"wait"}, {"action":"type","text":"skip"}]}
	RuntimeManager.request_stop.call_deferred(session.id)
	var started := Time.get_ticks_msec()
	var result := await tool.async_execute(session, args, runtime.cancel_scope)
	RuntimeManager.remove_runtime(session.id)
	# Stop ends the wait at once instead of holding the run for its full three seconds.
	assert(Time.get_ticks_msec() - started < TimeUtils.MILLIS_PER_SECOND)
	assert(runtime.stop_requested and result.is_error)
	assert(result.content == "After 1 completed actions: Cancelled")
	pass


static func cancelled_app_query_test() -> void:
	if not OSUtils.is_windows():
		return
	var scope := CancelScope.new()
	var args: Dictionary[String, Variant] = {"actions":[{"action":"list_apps"}]}
	scope.cancel.call_deferred()
	var result := await ComputerTool.new().async_execute(AgentSession.new(7), args, scope)
	assert(result.is_error and result.content == "After 0 completed actions: Cancelled")
	pass


static func input_batches_reuse_screenshot_test() -> void:
	observe()
	var mapping := ComputerScreenshot.latest
	var steps := [
		{"action":"move","x":1,"y":2,"keys":["CTRL"]},
		{"action":"double_click","x":0,"y":0,"keys":["SHIFT"]},
		{"action":"scroll","x":5,"y":4,"scroll_x":2,"scroll_y":-1,"keys":["ALT"]}
	]
	assert((await validate_batch(steps)).is_empty())
	var move := JsonUtils.dict_to_object(steps[0], ComputerAction) as ComputerAction.Move
	var double_click := JsonUtils.dict_to_object(steps[1], ComputerAction) as ComputerAction.DoubleClick
	var scroll := JsonUtils.dict_to_object(steps[2], ComputerAction) as ComputerAction.Scroll
	assert(str(move) == "move(1, 2)" and not JSON.parse_string(move.serialize()).has("keys"))
	assert(not JSON.parse_string(double_click.serialize()).has("keys"))
	assert(scroll.scroll_y == -1)
	assert((await validate_batch([{"action":"click","x":1,"y":2}])).is_empty())
	assert(ComputerScreenshot.latest == mapping)
	ComputerScreenshot.latest = null
	pass


static func drag_endpoints_test() -> void:
	observe()
	var drag := {"action":"drag","keys":["CTRL"],"x":1,"y":1,"to_x":5,"to_y":64}
	assert(not (await validate_batch([{"action":"type","text":"skip"},drag])).is_empty())
	drag.to_y = 8
	drag.x = 80
	assert(not (await validate_batch([drag])).is_empty())
	drag.x = 1
	assert((await validate_batch([drag])).is_empty())
	var step := JsonUtils.dict_to_object(drag, ComputerAction) as ComputerAction.Drag
	assert(step.point() == Vector2i(1, 1) and step.target_point() == Vector2i(5, 8))
	ComputerScreenshot.latest = null
	pass


static func app_and_window_actions_test() -> void:
	for data in [{"action":"list_apps","query":"Note"}, {"action":"open_app","app":"Notepad"}, {"action":"list_windows"}, {"action":"screenshot_window","window":0}]:
		var step := JsonUtils.dict_to_object(data, ComputerAction) as ComputerAction
		assert(step != null and step.validate().is_empty())
	var shot := JsonUtils.dict_to_object({"action":"screenshot_window","window":3000000000}, ComputerAction) as ComputerAction.ScreenshotWindow
	assert(str(shot) == "screenshot_window(3000000000)")
	for invalid in [{"action":"open_app","app":" "}, {"action":"list_apps","query":1}, {"action":"screenshot_window","window":-2}, {"action":"screenshot_window","window":1.5}]:
		assert(not (await validate_batch([invalid])).is_empty())
	var mapping := ComputerScreenshot.new(1, -1, Rect2i(-1800, 200, 1600, 900), Vector2i(800, 450))
	assert(mapping.image_to_screen(Vector2i(100, 50)) == Vector2i(-1599, 301))
	pass
