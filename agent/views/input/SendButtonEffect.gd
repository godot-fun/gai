class_name SendButtonEffect
extends ColorRect

## A passive layer on the native button. Only a successful queue insertion launches the plane.
## The pose can change mid-flight, including when the runtime starts on the very next frame.
enum Mode { IDLE, READY, RUNNING, STOP }
enum Ending { NONE, CHEER, PUZZLED, BLINK, RETURN }

const EFFECT := preload("res://agent/views/input/SendButtonEffect.gdshader")
## Shared with the collapsed context ring, in fractions of the button's width.
const DISC_RADIUS := 0.47
const FLY_OUT_SECONDS := 1.52
const TRAIL_HOLD_SECONDS := 1.20
const TRAIL_FADE_SECONDS := 5.76
const FLIGHT_SECONDS := FLY_OUT_SECONDS + TRAIL_HOLD_SECONDS + TRAIL_FADE_SECONDS
# Reserve room on both sides of the diagonal for three staggered birds.
const MIN_FLOCK_ROOM := 8.0
const FLOCK_CHANCE := 0.18
const RETURN_SECONDS := 2.80
const POSE_SECONDS := 0.21
const SPEECH_HOLD := 0.32
const LONG_RUN_MS := 12000
const END_SECONDS := {
	Ending.CHEER: 0.88,
	Ending.PUZZLED: 1.18,
	Ending.BLINK: 0.52,
	Ending.RETURN: RETURN_SECONDS,
}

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
var return_at_ms := 0
var ending := Ending.NONE
var ending_elapsed := 0.0
var thinking_left := 0.0
var tool_count := 0
var activity := Vector3.ZERO
var stretch_in := 0.0
var mist_cursor := Vector2.INF
var mist_pointer := Vector2.INF
var mist_velocity := Vector2.ZERO
var random := RandomNumberGenerator.new()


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
	resized.connect(apply_geometry)
	apply_geometry()
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_entered.connect(on_hover.bind(true))
	button.mouse_exited.connect(on_hover.bind(false))
	button.gui_input.connect(on_pointer_input)
	button.button_down.connect(on_press.bind(true))
	button.button_up.connect(on_press.bind(false))
	AgentEvents.events.message_update.connect(on_message_update)
	AgentEvents.events.tool_execution_start.connect(on_tool_start.unbind(3))
	AgentEvents.events.tool_execution_end.connect(on_tool_end.unbind(3))
	set_process_input(false)
	set_process(false)
	pass


func apply_geometry() -> void:
	paint.set_shader_parameter("button_size", size)
	pass


func apply_theme() -> void:
	var accent := ThemeColor.accent_theme_color()
	# Keep the visor lit even for very dark custom accents.
	accent.v = maxf(accent.v, 0.68)
	paint.set_shader_parameter("accent", accent)
	paint.set_shader_parameter("mineral", SessionSidebarTheme.mineral())
	paint.set_shader_parameter("stop_color", Colors.error)
	paint.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	queue_badge.offset_left = ControlSize.radius_xs
	queue_badge.offset_top = -Margin.ma_5
	queue_badge.offset_right = Margin.ma_5
	queue_badge.offset_bottom = -ControlSize.radius_xs
	pass


func show_mode(next: Mode, active_session_id: int) -> void:
	var session_changed := session_id != active_session_id
	if next == mode and not session_changed:
		return
	mode = next
	if mode != Mode.IDLE or session_changed:
		clear_ending()
	start_pose = pose
	target_pose = Vector3(float(mode == Mode.READY), float(mode == Mode.RUNNING), float(mode == Mode.STOP))
	transition = 0.0
	if session_changed:
		session_id = active_session_id
		set_flight(1.0)
		return_at_ms = 0
		reset_activity()
		transition = 1.0
		elapsed = 0.0
	if mode == Mode.RUNNING:
		greeting_left = 1.1 if hovered else 0.0
	else:
		speech_left = 0.0
		thinking_left = 0.0
	set_process(true)
	advance(0.0)
	pass


func launch() -> void:
	clear_ending()
	# Latch the same controls the shader used for the visible plane. Pointer motion
	# and the button's release spring must not steer the plane after takeoff.
	var press: float = paint.get_shader_parameter("press")
	paint.set_shader_parameter("launch_controls", Vector4(pointer.x, pointer.y, smoothstep(0.0, 1.0, hover), press))
	set_flight(0.0)
	# Pick once at takeoff. Resizing or refreshing the queue never rolls again.
	var room := minf(flight_bounds.x, flight_bounds.y) > MIN_FLOCK_ROOM
	paint.set_shader_parameter("show_birds", room and random.randf() < FLOCK_CHANCE)
	set_process(true)
	pass


func reset_activity() -> void:
	thinking_left = 0.0
	speech_left = 0.0
	speech = 0.0
	tool_count = 0
	activity = Vector3.ZERO
	stretch_in = random.randf_range(13.0, 21.0)
	paint.set_shader_parameter("speech", speech)
	paint.set_shader_parameter("activity", activity)
	pass


func begin_run() -> void:
	clear_ending()
	reset_activity()
	return_at_ms = Time.get_ticks_msec() + LONG_RUN_MS
	pass


## A withdrawn queue head also emits session_stop. Only a matching agent_start
## arms a reaction. A new draft or another item in the queue takes priority.
func finish_run(message: String, can_celebrate: bool) -> void:
	if return_at_ms == 0:
		return
	var long_run := Time.get_ticks_msec() >= return_at_ms
	return_at_ms = 0
	reset_activity()
	if mode != Mode.IDLE:
		return
	if VisualEffect.is_user_stop(message):
		ending = Ending.BLINK
	elif not message.is_empty():
		ending = Ending.PUZZLED
	elif not can_celebrate or flight * FLIGHT_SECONDS < FLY_OUT_SECONDS:
		return
	elif long_run and flight == 1.0:
		ending = Ending.RETURN
	else:
		ending = Ending.CHEER
	ending_elapsed = 0.0
	set_process(true)
	advance_ending(0.0)
	pass


func clear_ending() -> void:
	if ending == Ending.NONE:
		return
	ending = Ending.NONE
	ending_elapsed = 0.0
	paint.set_shader_parameter("reaction", Vector4.ZERO)
	paint.set_shader_parameter("home", 1.0)
	pass


## The real button is already idle. Only the passive artwork lingers.
func advance_ending(delta: float) -> void:
	ending_elapsed += delta
	var t := minf(1.0, ending_elapsed / END_SECONDS[ending])
	if t >= 1.0:
		clear_ending()
		return
	var weight := 1.0 - smoothstep(0.68, 1.0, t)
	var response := Vector4(weight, 0.0, 0.0, 0.0)
	match ending:
		Ending.RETURN:
			sync_flight_bounds()
			paint.set_shader_parameter("home", t)
			response.x = 1.0 - smoothstep(0.69, 0.84, t)
			response.y = smoothstep(0.43, 0.62, t)
		Ending.CHEER:
			response.y = smoothstep(0.0, 0.25, t) * weight
		Ending.PUZZLED:
			response.z = smoothstep(0.0, 0.24, t) * weight
		Ending.BLINK:
			response.w = smoothstep(0.0, 0.27, t) * (1.0 - smoothstep(0.37, 0.72, t))
	paint.set_shader_parameter("reaction", response)
	pass


## Distances to the right and top edges in disc radii. Only the exit distance can
## change on resize. The shader keeps the launch direction fixed.
func sync_flight_bounds() -> void:
	var radius := size.x * DISC_RADIUS
	if radius <= 0.0:
		return
	var viewport := get_global_transform_with_canvas().affine_inverse() * get_viewport_rect()
	var center := size * 0.5
	# The wrap can move before its container places the button. Keep the last
	# visible bounds so an intermediate layout cannot collapse a flight.
	if not viewport.has_point(center):
		return
	var bounds := Vector2(viewport.end.x - center.x, center.y - viewport.position.y) / radius
	if not flight_bounds.is_equal_approx(bounds):
		flight_bounds = bounds
		paint.set_shader_parameter("flight_bounds", bounds)
	pass


func set_flight(value: float) -> void:
	flight = value
	if flight < 1.0:
		sync_flight_bounds()
	else:
		paint.set_shader_parameter("show_birds", false)
	# The ink stays connected to the button during the hold.
	var seconds := flight * FLIGHT_SECONDS
	var after_exit := maxf(0.0, seconds - FLY_OUT_SECONDS)
	var fade_time := after_exit - TRAIL_HOLD_SECONDS
	var scattering := flight < 1.0 and fade_time >= 0.0
	if scattering != is_processing_input():
		set_process_input(scattering)
		reset_wind()
		if scattering:
			mist_cursor = get_viewport().get_mouse_position()
	paint.set_shader_parameter("flight_time", seconds)
	paint.set_shader_parameter("travel", minf(1.0, seconds / FLY_OUT_SECONDS))
	paint.set_shader_parameter("after_exit", after_exit)
	paint.set_shader_parameter("dissolve", clampf(fade_time / TRAIL_FADE_SECONDS, 0.0, 1.0))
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
	if id != session_id or mode != Mode.RUNNING or chunk.is_empty():
		return
	if kind == OpenAiClient.STREAM_KIND_CONTENT:
		thinking_left = 0.0
		speech_left = SPEECH_HOLD
	elif kind == OpenAiClient.STREAM_KIND_REASONING:
		speech_left = 0.0
		thinking_left = 0.84
	pass


func on_tool_start(id: int) -> void:
	if id == session_id:
		tool_count += 1
		speech_left = 0.0
		thinking_left = 0.0
	pass


func on_tool_end(id: int) -> void:
	if id == session_id:
		tool_count = maxi(0, tool_count - 1)
	pass


func advance_pilot(delta: float) -> void:
	elapsed = fmod(elapsed + delta, 12.0)
	greeting_left = maxf(0.0, greeting_left - delta)
	speech_left = maxf(0.0, speech_left - delta)
	thinking_left = maxf(0.0, thinking_left - delta)
	speech = move_toward(speech, float(speech_left > 0.0), delta * 8.0)
	activity.x = move_toward(activity.x, float(thinking_left > 0.0), delta * 4.6)
	activity.y = move_toward(activity.y, float(tool_count > 0), delta * 5.0)
	# Stretch only in a quiet pause between replies, never during the launch.
	var resting := flight == 1.0 and tool_count == 0 and thinking_left == 0.0 and speech_left == 0.0 and not hovered
	if resting and mode == Mode.RUNNING:
		stretch_in -= delta
		if stretch_in < -1.4:
			stretch_in = random.randf_range(13.0, 21.0)
	activity.z = move_toward(activity.z, float(resting and stretch_in < 0.0), delta * 2.7)
	paint.set_shader_parameter("elapsed", elapsed)
	paint.set_shader_parameter("speech", speech)
	paint.set_shader_parameter("activity", activity)
	paint.set_shader_parameter("greeting", smoothstep(0.0, 0.28, greeting_left))
	pass


## Only enabled while the trail is dissolving. Observe motion in this viewport
## without handling any events or putting a mouse target over the chat.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		mist_cursor = event.position
	pass


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_APPLICATION_FOCUS_OUT] and mist_cursor.is_finite():
		reset_wind()
	pass


func reset_wind() -> void:
	mist_cursor = Vector2.INF
	mist_pointer = Vector2.INF
	mist_velocity = Vector2.ZERO
	paint.set_shader_parameter("stir", Vector4.ZERO)
	pass


func update_wind(local_mouse: Vector2, delta: float) -> void:
	var radius := size.x * DISC_RADIUS
	if radius <= 0.0 or delta <= 0.0:
		return
	var point := (local_mouse - size * 0.5) / radius
	var velocity := Vector2.ZERO
	if mist_pointer.is_finite():
		if point == mist_pointer and mist_velocity == Vector2.ZERO:
			return
		velocity = ((point - mist_pointer) / (delta * 26.0)).limit_length()
	mist_pointer = point
	mist_velocity = mist_velocity.lerp(velocity, 1.0 - exp(-delta * 13.0))
	if mist_velocity.length_squared() < 0.00001:
		mist_velocity = Vector2.ZERO
	paint.set_shader_parameter("stir", Vector4(point.x, point.y, mist_velocity.x, mist_velocity.y))
	pass


func _process(delta: float) -> void:
	advance(delta)
	pass


func advance(delta: float) -> void:
	if ending != Ending.NONE:
		advance_ending(delta)
	if transition < 1.0 or delta == 0.0:
		transition = minf(1.0, transition + delta / POSE_SECONDS)
		pose = start_pose.lerp(target_pose, smoothstep(0.0, 1.0, transition))
		paint.set_shader_parameter("pose", pose)
	if flight < 1.0:
		set_flight(minf(1.0, flight + delta / FLIGHT_SECONDS))
		if mist_cursor.is_finite():
			update_wind(get_global_transform_with_canvas().affine_inverse() * mist_cursor, delta)
	if hover != float(hovered):
		hover = move_toward(hover, float(hovered), delta / 0.18)
		paint.set_shader_parameter("hover", smoothstep(0.0, 1.0, hover))
	if pointer != pointer_target:
		pointer = pointer.move_toward(pointer_target, delta * 12.0)
		paint.set_shader_parameter("pointer", pointer)

	if mode == Mode.RUNNING or pose.y > 0.0 or ending != Ending.NONE:
		advance_pilot(delta)
	elif transition == 1.0 and flight == 1.0 and hover == float(hovered) and pointer == pointer_target:
		set_process(false)
	pass
