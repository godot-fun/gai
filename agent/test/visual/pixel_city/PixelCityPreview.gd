extends ColorRect

## F6 runs the production scene with local sample calls. T changes theme, W
## cycles rain / clear / automatic, B and F send success and failure, R replays.
## Space pauses, period steps, Escape quits. No session or preference is saved.
const WEATHER: Array[float] = [-1.0, 0.62, 0.0]

var original_theme := ThemeColor.current_theme
var city: PixelCity
var paused := false
var weather_mode := 0
var next_car := 0.0
var serial := 0
var pending: Dictionary[String, float] = {}


func _ready() -> void:
	color = Colors.app_background
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func replay() -> void:
	if is_instance_valid(city):
		city.free()
	paused = false
	pending.clear()
	serial = 0
	next_car = 0.85
	city = PixelCity.new()
	add_child(city)
	city.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	city.set_process(false)
	city.on_agent_start(1)
	city.set_visual_visible(true, false)
	pass


func _process(delta: float) -> void:
	if not paused:
		step_preview(minf(delta, 0.1))
	pass


func step_preview(delta: float) -> void:
	if city.elapsed >= next_car:
		dispatch(serial % 4 == 3)
		next_car += 5.25
	for key: String in pending.keys():
		if city.elapsed >= pending[key]:
			var result := AgentToolResult.error("failed") if key.begins_with("f") else AgentToolResult.ok("ok")
			city.on_tool_execution_end(1, key, "read_file", result)
			pending.erase(key)
	city.advance_animation(delta, WEATHER[weather_mode])
	pass


func dispatch(failed: bool) -> void:
	serial += 1
	var key := ("failed-" if failed else "ok-") + str(serial)
	city.on_tool_execution_start(1, key, "read_file", {})
	pending[key] = city.elapsed + 2.3
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
			city.weather.rain_particles.speed_scale = 0.0 if paused else 1.0
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0)
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			city.on_theme_changed()
		KEY_W:
			weather_mode = (weather_mode + 1) % WEATHER.size()
		KEY_B, KEY_F:
			dispatch(event.keycode == KEY_F)
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
