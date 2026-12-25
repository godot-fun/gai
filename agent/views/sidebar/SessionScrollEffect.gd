class_name SessionScrollEffect
extends ShaderMaterial

## Paint only the native grabber. Godot keeps its rounded mask, page length, hit tests
## and mouse capture, even when a drag leaves the narrow gutter.
signal grip_changed(active: bool)

const JADE := preload("res://agent/views/sidebar/jade.gdshader")

var bar: VScrollBar
var held := false:
	set(value):
		if held != value:
			held = value
			grip_changed.emit(held)
var touch := Vector2.ZERO
var flow := Vector2.ZERO
var speed := 0.0
var last_value := 0.0


func setup(target: VScrollBar) -> void:
	bar = target
	shader = JADE
	bar.use_parent_material = false
	bar.material = self
	bar.gui_input.connect(on_pointer_input)
	bar.visibility_changed.connect(reset)
	bar.get_window().focus_exited.connect(reset)
	reset()
	pass


func reset() -> void:
	held = false
	last_value = bar.value
	speed = 0.0
	touch = Vector2.ZERO
	flow = Vector2.ZERO
	set_shader_parameter("touch", touch)
	set_shader_parameter("flow", flow)
	pass


func on_pointer_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		set_shader_parameter("pointer_y", event.position.y)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			held = event.pressed
		elif event is InputEventMouseMotion:
			# A focus change can interrupt the press while the native thumb still has capture.
			held = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	pass


## Let the highlight coast briefly after the wheel stops. Integrate the decaying
## speed in thumb lengths so changing the list length does not change the cadence.
func advance(delta: float, hovered: bool) -> void:
	if not bar.visible:
		return
	var target := Vector2(1.0 if hovered or held else 0.0, 1.0 if held else 0.0)
	if touch != target:
		touch = touch.move_toward(target, delta * 5.6)
		set_shader_parameter("touch", touch)
	# Give the pointer the only highlight during a drag.
	var distance := 0.0 if held else bar.value - last_value
	last_value = bar.value
	if distance == 0.0 and speed == 0.0 and flow.y == 0.0:
		return
	speed = clampf(speed + 12.0 * distance / maxf(bar.page, 1.0), -1.0, 1.0)
	var decay := exp(-4.6 * delta)
	flow.x = fposmod(flow.x + 0.30 * speed * (1.0 - decay), 1.0)
	speed *= decay
	flow.y = lerpf(flow.y, absf(speed), 1.0 - exp(-14.0 * delta))
	if absf(speed) < 0.004 and flow.y < 0.004:
		speed = 0.0
		flow.y = 0.0
	set_shader_parameter("flow", flow)
	pass
