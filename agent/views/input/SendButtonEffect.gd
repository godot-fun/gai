class_name SendButtonEffect
extends ColorRect

## A passive layer on the native button. Only a successful queue insertion launches the plane.
## The pose can change mid-flight, including when the runtime starts on the very next frame.
enum Mode { IDLE, READY, RUNNING, STOP }

const EFFECT := preload("res://agent/views/input/SendButtonEffect.gdshader")
## Shared with the collapsed context ring, in fractions of the button's width.
const DISC_RADIUS := 0.47
const FLY_OUT_SECONDS := 1.52
const TRAIL_HOLD_SECONDS := 1.20
# The release travels to the edge in the first half. The last stars fade in the second.
const TRAIL_FADE_SECONDS := 3.84
const FLIGHT_SECONDS := FLY_OUT_SECONDS + TRAIL_HOLD_SECONDS + TRAIL_FADE_SECONDS
const POSE_SECONDS := 0.21
const SPEECH_HOLD := 0.32

var queue_badge := Label.new()
var paint := ShaderMaterial.new()
var mode := Mode.IDLE
var session_id: int = -1
var pose := Vector3.ZERO
var start_pose := Vector3.ZERO
var target_pose := Vector3.ZERO
var transition := 1.0
var flight := 1.0
var flight_bounds := Vector2.ZERO
var hover := 0.0
var hovered := false
var pointer := Vector2.ZERO
var pointer_target := Vector2.ZERO
var press_tween: Tween
var speech_left := 0.0
var speech := 0.0
var elapsed := 0.0
var greeting_left := 0.0


func setup(button: Button) -> void:
	name = "SendButtonEffect"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paint.shader = EFFECT
	paint.set_shader_parameter("disc_radius", DISC_RADIUS)
	paint.set_shader_parameter("press", 0.0)
	material = paint
	button.add_child(self)
	queue_badge.name = "QueueBadge"
	queue_badge.visible = false
	queue_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_badge.z_index = 1
	queue_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	queue_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	queue_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	add_child(queue_badge)
	resized.connect(sync_size)
	sync_size()
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_entered.connect(on_hover.bind(true))
	button.mouse_exited.connect(on_hover.bind(false))
	button.gui_input.connect(on_pointer_input)
	button.button_down.connect(on_press.bind(true))
	button.button_up.connect(on_press.bind(false))
	AgentEvents.events.message_update.connect(on_message_update)
	set_process(false)
	pass


func sync_size() -> void:
	paint.set_shader_parameter("button_size", size)
	pass


func apply_theme() -> void:
	var accent := ThemeColor.accent_theme_color()
	# Keep the visor lit even for very dark custom accents.
	accent.v = maxf(accent.v, 0.68)
	paint.set_shader_parameter("accent", accent)
	paint.set_shader_parameter("stop_color", Colors.error)
	paint.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	queue_badge.offset_left = ControlSize.radius_xs
	queue_badge.offset_top = -Margin.ma_5
	queue_badge.offset_right = Margin.ma_5
	queue_badge.offset_bottom = -ControlSize.radius_xs
	pass


func show_mode(next: Mode, active_session_id: int) -> void:
	if next == mode and session_id == active_session_id:
		return
	mode = next
	start_pose = pose
	target_pose = Vector3(float(mode == Mode.READY), float(mode == Mode.RUNNING), float(mode == Mode.STOP))
	transition = 0.0
	if session_id != active_session_id:
		session_id = active_session_id
		set_flight(1.0)
		transition = 1.0
		elapsed = 0.0
		speech = 0.0
		speech_left = 0.0
	if mode == Mode.RUNNING:
		greeting_left = 1.1 if hovered else 0.0
	else:
		speech_left = 0.0
	set_process(true)
	advance(0.0)
	pass


func launch() -> void:
	# Latch the same controls the shader used for the visible plane. Pointer motion
	# and the button's release spring must not steer the plane after takeoff.
	var press: float = paint.get_shader_parameter("press")
	paint.set_shader_parameter("launch_controls", Vector4(pointer.x, pointer.y, smoothstep(0.0, 1.0, hover), press))
	set_flight(0.0)
	set_process(true)
	pass


## Distances to the right and top edges in disc radii. Only the exit distance can
## change on resize. The shader keeps the launch direction fixed.
func sync_flight_bounds() -> void:
	var radius := size.x * DISC_RADIUS
	if radius <= 0.0:
		return
	var viewport := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var center := size * 0.5
	var bounds := Vector2(viewport.end.x - center.x, center.y - viewport.position.y) / radius
	if not flight_bounds.is_equal_approx(bounds):
		flight_bounds = bounds
		paint.set_shader_parameter("flight_bounds", bounds)
	pass


func set_flight(value: float) -> void:
	flight = value
	if flight < 1.0:
		sync_flight_bounds()
	# The pilot and glint react to the exit immediately. The whole trail lingers.
	var seconds := flight * FLIGHT_SECONDS
	var after_exit := maxf(0.0, seconds - FLY_OUT_SECONDS)
	paint.set_shader_parameter("travel", minf(1.0, seconds / FLY_OUT_SECONDS))
	paint.set_shader_parameter("after_exit", after_exit)
	paint.set_shader_parameter("dissolve", clampf((after_exit - TRAIL_HOLD_SECONDS) / TRAIL_FADE_SECONDS, 0.0, 1.0))
	# Let the plane clear the corner before revealing remaining queued messages.
	queue_badge.modulate.a = smoothstep(0.52, 0.80, seconds)
	pass


func on_hover(value: bool) -> void:
	hovered = value
	greeting_left = 0.92 if hovered else 0.0
	if not hovered:
		pointer_target = Vector2.ZERO
	set_process(true)
	pass


func on_pointer_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and hovered and size.x > 0.0:
		pointer_target = ((event.position / size) * 2.0 - Vector2.ONE).limit_length()
		set_process(true)
	pass


func on_press(down: bool) -> void:
	if press_tween:
		press_tween.kill()
	press_tween = create_tween().set_ease(Tween.EASE_OUT)
	press_tween.set_trans(Tween.TRANS_QUAD if down else Tween.TRANS_BACK)
	press_tween.tween_property(paint, "shader_parameter/press", float(down), 0.075 if down else 0.22)
	pass


## Coalesce token bursts. Never store the text or allocate a tween per chunk.
func on_message_update(id: int, chunk: String, kind: String) -> void:
	if id == session_id and mode == Mode.RUNNING and kind == OpenAiClient.STREAM_KIND_CONTENT and not chunk.is_empty():
		speech_left = SPEECH_HOLD
	pass


func _process(delta: float) -> void:
	advance(delta)
	pass


func advance(delta: float) -> void:
	if transition < 1.0 or delta == 0.0:
		transition = minf(1.0, transition + delta / POSE_SECONDS)
		pose = start_pose.lerp(target_pose, smoothstep(0.0, 1.0, transition))
		paint.set_shader_parameter("pose", pose)
	if flight < 1.0:
		set_flight(minf(1.0, flight + delta / FLIGHT_SECONDS))
	if hover != float(hovered):
		hover = move_toward(hover, float(hovered), delta / 0.18)
		paint.set_shader_parameter("hover", smoothstep(0.0, 1.0, hover))
	if pointer != pointer_target:
		pointer = pointer.move_toward(pointer_target, delta * 12.0)
		paint.set_shader_parameter("pointer", pointer)

	if mode == Mode.RUNNING or pose.y > 0.0:
		elapsed = fmod(elapsed + delta, 12.0)
		greeting_left = maxf(0.0, greeting_left - delta)
		paint.set_shader_parameter("greeting", smoothstep(0.0, 0.28, greeting_left))
		speech_left = maxf(0.0, speech_left - delta)
		speech = move_toward(speech, float(speech_left > 0.0), delta * 8.0)
		paint.set_shader_parameter("elapsed", elapsed)
		paint.set_shader_parameter("speech", speech)

	if mode != Mode.RUNNING and transition == 1.0 and flight == 1.0 and hover == float(hovered) and pointer == pointer_target:
		set_process(false)
	pass
