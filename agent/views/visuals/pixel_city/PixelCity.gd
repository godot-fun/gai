class_name PixelCity
extends VisualEffect

## A travelling view of the waterfront. The scenery has one clock, independent of
## the agent streams. Only vehicles on the near lane belong to individual calls.
const HORIZON_RATIO := 0.56
const RIVER_TOP_RATIO := HORIZON_RATIO
const BRIDGE_TOP_RATIO := 0.82
const MAX_VEHICLES := 10
const MIN_PIXEL_SIZE := 0.66
const CRUISE_SPEED := 10.0
const AMBIENT_WEATHER_SECONDS := 48.0
const RIVER_SURFACE_SHADER: Shader = preload("PixelRiverSurface.gdshader")
const COMPOSITE_SHADER: Shader = preload("PixelCityComposite.gdshader")
const Harbor := preload("PixelHarbor.gd")
const Ferry := preload("PixelFerry.gd")
const Train := preload("PixelTrain.gd")
const Riverside := preload("PixelRiverside.gd")

enum VehicleResult { RUNNING, SUCCESS, FAILED }

var vehicles: Array[PixelVehicle] = []
var elapsed := 0.0
var time_of_day := 0.5
var camera_x := 0.0
var camera_speed := 0.0
var target_camera_speed := 0.0
var reasoning_energy := 0.0
var city_energy := 0.0
var rain_intensity := 0.0
var rain_target := 0.0
var active_tool_count := 0
var active_calls: Dictionary[int, Dictionary] = {}
var completing := false

var sky_background := PixelSkyBackground.new()
var star_field := PixelStarField.new()
var sun := PixelCelestialBody.new()
var moon := PixelCelestialBody.new()
var cloud_layer := PixelCloudLayer.new()
var far_city_layer := PixelCityLayer.new()
var near_city_layer := PixelCityLayer.new()
var harbor := Harbor.new()
var river := PixelRiver.new()
var ferry := Ferry.new()
var bridge_layer := PixelBridgeLayer.new()
var train := Train.new()
var vehicle_layer := Node2D.new()
var riverside := Riverside.new()
var weather := PixelWeather.new()

var stage: SubViewport
var composite := ShaderMaterial.new()
var surface: TextureRect
var view_size := Vector2.ZERO
var chat_panel: Control
var composer: Control


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	moon.is_moon = true
	far_city_layer.distant = true
	far_city_layer.foreground = near_city_layer
	far_city_layer.parallax_factor = 0.12
	var water := ShaderMaterial.new()
	water.resource_local_to_scene = true
	water.shader = RIVER_SURFACE_SHADER
	river.material = water
	add_layer(sky_background, "SkyBackground")
	add_layer(star_field, "StarField")
	add_layer(sun, "Sun")
	add_layer(moon, "Moon")
	add_layer(cloud_layer, "CloudLayer")
	add_layer(far_city_layer, "FarCityLayer")
	add_layer(near_city_layer, "NearCityLayer")
	add_layer(harbor, "Harbor")
	add_layer(river, "River")
	add_layer(ferry, "Ferry")
	add_layer(bridge_layer, "BridgeLayer")
	add_layer(train, "Train")
	add_layer(vehicle_layer, "VehicleLayer")
	add_layer(riverside, "Riverside")
	add_layer(weather, "Weather")
	pass


func add_layer(layer: Node2D, title: String) -> void:
	layer.name = title
	add_child(layer)
	pass


func _ready() -> void:
	super()
	var app := get_parent().owner as Agent
	if app != null and app.is_node_ready():
		chat_panel = app.chat_area_panel
		composer = app.input_wrap
	visibility_changed.connect(sync_presentation)
	pass


## Allocate the render target on first presentation. The river samples only the
## isolated scenery. A single final pass protects desktop text and applies fades.
func mount_stage() -> void:
	stage = SubViewport.new()
	stage.name = "Waterfront"
	stage.disable_3d = true
	stage.gui_disable_input = true
	stage.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	for layer in get_children():
		if layer is Node2D:
			layer.reparent(stage, false)
	composite.shader = COMPOSITE_SHADER
	surface = TextureRect.new()
	surface.name = "Composite"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	surface.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	surface.texture = stage.get_texture()
	surface.material = composite
	add_child(surface)
	composite.set_shader_parameter("in_app", chat_panel != null)
	pass


func sync_presentation() -> void:
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		suspend_stage()
		return
	if stage == null:
		mount_stage()
	update_child_nodes()
	pass


func suspend_stage() -> void:
	if stage == null or not surface.visible:
		return
	surface.hide()
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	stage.size = Vector2i(2, 2)
	weather.update_visual(view_size, pixel_size(), elapsed, 0.0)
	pass


func on_resized() -> void:
	sync_presentation()
	pass


## The app also has a landscape in the sidebar. Limit the harbour to the chat
## panel, measuring in local canvas coordinates across the two CanvasLayers.
## The composer is a cutout in the composite, never an input to camera framing.
func layout_waterfront() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var inset := Vector4(-1.0, -1.0, -1.0, -1.0)
	var radius := 0.0
	if is_instance_valid(chat_panel):
		var local := get_global_transform_with_canvas().affine_inverse()
		var panel := local * chat_panel.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, chat_panel.size)
		area = area.intersection(panel) if chat_panel.is_visible_in_tree() else Rect2()
		if is_instance_valid(composer) and composer.is_visible_in_tree() and area.has_area():
			var rect := local * composer.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, composer.size)
			var begin := (rect.position - area.position) / area.size
			var end := (rect.end - area.position) / area.size
			inset = Vector4(begin.x, begin.y, end.x, end.y)
			var style := composer.get_theme_stylebox("panel") as StyleBoxFlat
			if style != null and composer.size.y > 0.0:
				radius = style.corner_radius_top_left * rect.size.y / composer.size.y / area.size.y
	var previous := view_size
	if previous.y > 0.0 and area.size.y > 0.0:
		camera_x *= area.size.y / previous.y
	view_size = area.size
	if stage == null:
		return
	var changed := surface.size != view_size
	surface.position = area.position
	surface.size = view_size
	if view_size.x < 2.0 or view_size.y < 2.0 or not is_visible_in_tree():
		suspend_stage()
		return
	if stage.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		surface.show()
	composite.set_shader_parameter("composer", inset)
	composite.set_shader_parameter("composer_radius", radius)
	# Up to three subpixels per art pixel keep slow tracking smooth while
	# bounding the cost of reflections on high DPI and ultra-wide windows.
	var density := minf(1.0, minf(3.0 / pixel_size(), 1920.0 / view_size.x))
	var target := Vector2i((view_size * density).round()).maxi(2)
	if changed or stage.size != target:
		stage.size = target
		stage.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(target) / view_size)
	pass


func on_theme_changed() -> void:
	if is_visible_in_tree():
		update_child_nodes()
	pass


func on_theme_color_changed() -> void:
	on_theme_changed()
	pass


func fade_in_seconds() -> float:
	return 0.7


func fade_out_seconds() -> float:
	return 0.8


func on_agent_start(_session_id: int) -> void:
	completing = false
	var clock := Time.get_time_dict_from_system()
	time_of_day = (float(clock.hour) + float(clock.minute) / 60.0) / 24.0
	reasoning_energy = 0.22
	city_energy = 0.3
	target_camera_speed = CRUISE_SPEED
	update_child_nodes()
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	completing = true
	target_camera_speed = 0.0
	active_calls.clear()
	active_tool_count = 0
	for vehicle in vehicles:
		vehicle.depart()
	pass


func on_session_detached(session_id: int) -> void:
	if active_calls.has(session_id):
		active_tool_count -= active_calls[session_id].size()
		active_calls.erase(session_id)
	for vehicle in vehicles:
		if vehicle.session_id == session_id:
			vehicle.depart()
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var calls: Dictionary = active_calls.get_or_add(session_id, {})
	if calls.has(tool_call_id):
		return
	calls[tool_call_id] = true
	active_tool_count += 1
	if vehicles.size() >= MAX_VEHICLES:
		var oldest: PixelVehicle = vehicles.pop_front()
		oldest.queue_free()
	var vehicle := PixelVehicle.new()
	vehicle.session_id = session_id
	vehicle.tool_call_id = tool_call_id
	vehicle.vehicle_seed = absi((tool_name + tool_call_id).hash())
	var balance := 0
	for other in vehicles:
		balance += 1 if other.lane == 0 else -1
	vehicle.lane = vehicle.vehicle_seed % 2 if balance == 0 else int(balance > 0)
	vehicle.progress = entry_position(vehicle, -0.04, vehicle_gap())
	vehicle.speed = 0.12 + stable_random(vehicle.vehicle_seed, 3) * 0.035
	vehicle_layer.add_child(vehicle)
	vehicles.append(vehicle)
	vehicle.update_layout(view_size, pixel_size())
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if not active_calls.has(session_id) or not active_calls[session_id].erase(tool_call_id):
		return
	if active_calls[session_id].is_empty():
		active_calls.erase(session_id)
	active_tool_count -= 1
	for vehicle in vehicles:
		if vehicle.session_id != session_id or vehicle.tool_call_id != tool_call_id or vehicle.exiting:
			continue
		vehicle.depart(VehicleResult.FAILED if result.is_error else VehicleResult.SUCCESS)
		break
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		return
	advance_animation(minf(delta, 0.1))
	pass


## The preview can drive the same clock with a held weather condition.
func advance_animation(delta: float, rain_override: float = -1.0) -> void:
	elapsed += delta
	camera_speed = move_toward(camera_speed, target_camera_speed, delta * 14.0)
	camera_x += camera_speed * delta * view_size.y / 720.0
	time_of_day = fposmod(time_of_day + delta * (0.0012 + reasoning_energy * 0.0022), 1.0)
	if not completing:
		rain_target = ambient_rain_at(elapsed) if rain_override < 0.0 else clampf(rain_override, 0.0, 1.0)
	rain_intensity = move_toward(rain_intensity, rain_target, delta * 0.6)
	advance_traffic(delta)
	update_child_nodes()
	pass


## Progress is relative to the screen, but even on a narrow panel the cars
## need about one body length and a little space between their bumpers.
func vehicle_gap() -> float:
	return clampf(28.0 * pixel_size() / view_size.x, 0.08, 0.36) if view_size.x > 0.0 else 0.1


func entry_position(vehicle: PixelVehicle, start: float, gap: float) -> float:
	var entry := minf(start, -0.5 * gap)
	for other in vehicles:
		if vehicle != other and vehicle.lane == other.lane:
			entry = minf(entry, other.progress - gap)
	return entry


func advance_traffic(delta: float) -> void:
	if vehicles.is_empty():
		return
	var gap := vehicle_gap()
	var margin := maxf(0.10, 0.5 * gap)
	for index in range(vehicles.size() - 1, -1, -1):
		var car := vehicles[index]
		var limit := INF
		for other in vehicles:
			if car.lane == other.lane and other.progress > car.progress:
				limit = minf(limit, other.progress - gap)
		car.advance(delta, limit)
		if car.progress <= 1.0 + margin:
			continue
		if car.exiting and not car.last_lap:
			vehicles.remove_at(index)
			car.queue_free()
		else:
			car.last_lap = false
			car.progress = entry_position(car, -margin, gap)
	pass


func update_child_nodes() -> void:
	layout_waterfront()
	if view_size.x < 2.0 or view_size.y < 2.0:
		return
	var pixel := pixel_size()
	var night := ThemeColor.is_dark_theme()
	var daylight := 0.0 if night else 1.0
	if stage != null:
		composite.set_shader_parameter("paper", Colors.app_background)
		composite.set_shader_parameter("night", night)
		composite.set_shader_parameter("rain", rain_intensity)
	sun.update_visual(view_size, pixel, time_of_day, daylight, rain_intensity, false)
	moon.update_visual(view_size, pixel, time_of_day, daylight, rain_intensity, true)
	var light_source := moon.position if night else sun.position
	sky_background.update_visual(view_size, pixel, elapsed, night, rain_intensity, light_source)
	star_field.update_visual(view_size, pixel, elapsed, daylight, rain_intensity, camera_x, moon)
	cloud_layer.update_visual(view_size, pixel, camera_x, elapsed, daylight, rain_intensity)
	far_city_layer.update_visual(view_size, pixel, camera_x, elapsed, daylight, city_energy, rain_intensity)
	near_city_layer.update_visual(view_size, pixel, camera_x, elapsed, daylight, city_energy, rain_intensity)
	harbor.update_visual(view_size, pixel, camera_x, elapsed, night)
	river.update_visual(view_size, pixel, camera_x, elapsed, rain_intensity, light_source.x)
	ferry.update_visual(view_size, pixel, elapsed, night)
	bridge_layer.update_visual(view_size, pixel, camera_x, elapsed)
	train.update_visual(view_size, pixel, elapsed, night)
	train.update_signals(bridge_layer)
	for vehicle in vehicles:
		vehicle.update_layout(view_size, pixel)
	riverside.update_visual(view_size, pixel, camera_x, elapsed, night)
	weather.update_visual(view_size, pixel, elapsed, rain_intensity)
	pass


func pixel_size() -> float:
	# Frame tall windows with a little more sky instead of shrinking the whole port.
	var bounds := size if view_size == Vector2.ZERO else view_size
	return maxf(MIN_PIXEL_SIZE, maxf(bounds.y / 344.0, minf(bounds.y / 270.0, bounds.x / 350.0)))


func reading_safe_rect() -> Rect2:
	return Rect2(size.x * 0.22, size.y * 0.16, size.x * 0.56, size.y * 0.50)


static func shoreline(view: Vector2, pixel: float) -> float:
	return roundf(view.y * HORIZON_RATIO / pixel) * pixel


static func daylight_at(day_time: float) -> float:
	var elevation := sin(fposmod(day_time, 1.0) * TAU - PI * 0.5)
	return smoothstep(-0.18, 0.24, elevation)


static func ambient_rain_at(environment_seconds: float) -> float:
	var phase := fposmod(environment_seconds, AMBIENT_WEATHER_SECONDS)
	return smoothstep(24.0, 30.0, phase) * (1.0 - smoothstep(38.0, AMBIENT_WEATHER_SECONDS, phase)) * 0.62


static func stable_random(seed_value: int, salt: int) -> float:
	return fposmod(sin(float(seed_value * 92821 + salt * 68917)) * 43758.5453, 1.0)
