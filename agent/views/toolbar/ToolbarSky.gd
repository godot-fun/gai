class_name ToolbarSky
extends ColorRect

## The shader handles the resting landscape. Animate only one hover, flight path and
## click wave for the whole row, stopping CPU updates when they settle.

const SKY := preload("res://agent/views/toolbar/toolbar_sky.gdshader")
const PULSE_SECONDS := 0.86

var paint := ShaderMaterial.new()
var spacer: Control
var hovered: Button
var hover := Vector2.ZERO
var pulse := Vector2(0.0, 1.0)
var steering := Vector3.ZERO
var target := Vector3.ZERO


func _ready() -> void:
	set_process(false)
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.session_stop.connect(on_session_stop)
	pass


func on_agent_start(_session_id: int) -> void:
	if AgentSetting.get_visual_type() != VisualControl.Type.NONE:
		hide()
	pass


func on_session_stop(_session_id: int, _error_message: String) -> void:
	if not RuntimeManager.has_running_sessions():
		show()
	pass


func setup(row: HBoxContainer, gap: Control) -> void:
	paint.shader = SKY
	material = paint
	spacer = gap
	spacer.gui_input.connect(on_flight_input)
	spacer.mouse_exited.connect(release_plane)
	spacer.item_rect_changed.connect(update_geometry)
	row.item_rect_changed.connect(update_geometry)
	for button: Button in row.find_children("*", "Button"):
		button.mouse_entered.connect(set_hover.bind(button))
		button.mouse_exited.connect(set_hover)
		button.button_down.connect(send_pulse.bind(button))
	update_geometry()
	pass


func apply_theme() -> void:
	paint.set_shader_parameter("surface", Colors.deep_surface)
	paint.set_shader_parameter("accent", AgentToolbarButton.ink())
	paint.set_shader_parameter("mineral", SessionSidebarTheme.mineral())
	paint.set_shader_parameter("night", ThemeColor.is_dark_theme())
	paint.set_shader_parameter("rim_width", float(ControlSize.border_xs))
	pass


## The illustration stays inside the actual gap as labels change and the strip scrolls.
func update_geometry() -> void:
	var left := spacer.global_position.x - global_position.x
	paint.set_shader_parameter("opening", Vector2(left, left + spacer.size.x))
	if hovered != null:
		set_process(true)
	pass


func button_center(button: Button) -> float:
	return button.get_global_rect().get_center().x - global_position.x


func set_hover(button: Button = null) -> void:
	hovered = button
	set_process(true)
	pass


func send_pulse(button: Button) -> void:
	pulse = Vector2(button_center(button), 0.0)
	set_process(true)
	pass


func on_flight_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and spacer.size.x > spacer.size.y:
		var offset := (event as InputEventMouseMotion).position / spacer.size - Vector2(0.5, 0.5)
		target = Vector3(2.0 * offset.x, -2.0 * offset.y, 1.0)
		set_process(true)
	pass


func release_plane() -> void:
	target = Vector3.ZERO
	set_process(true)
	pass


func _process(delta: float) -> void:
	var spot := Vector2(hover.x, 0.0)
	if hovered != null:
		spot = Vector2(button_center(hovered), 1.0)
	if hover != spot:
		# Crossing the open sky should not drag the glow through the landscape.
		if hover.y < 0.01 or absf(hover.x - spot.x) > size.y * 2.0:
			hover.x = spot.x
		hover = hover.lerp(spot, 1.0 - exp(-delta * 18.0))
		if hover.distance_squared_to(spot) < 0.0001:
			hover = spot
		paint.set_shader_parameter("hover", hover)
	if steering != target:
		steering = steering.lerp(target, 1.0 - exp(-delta * (4.0 if target.z == 0.0 else 8.0)))
		if steering.distance_squared_to(target) < 0.000001:
			steering = target
		paint.set_shader_parameter("steering", steering)
	if pulse.y < 1.0:
		pulse.y = minf(1.0, pulse.y + delta / PULSE_SECONDS)
		paint.set_shader_parameter("pulse", pulse)
	set_process(hover != spot or steering != target or pulse.y < 1.0)
	pass
