class_name ZeroGravity
extends VisualEffect

## Lift the visible UI out of its layout one control at a time. The captured text
## stays on its own plate while the actual layout and input controls stay put.

const PlatePhysics := preload("res://agent/views/visuals/zero_gravity/PlatePhysics.gd")
const FloatingBodyState := preload("res://agent/views/visuals/zero_gravity/FloatingBodyState.gd")
const LANDING_SECONDS := 2.24
const STOP_SECONDS := 0.78
const LONG_STOP_SECONDS := 1.30
const STEP_SECONDS := 1.0 / 120.0
const ZERO_GRAVITY_SHADER: Shader = preload("res://agent/views/visuals/zero_gravity/ZeroGravity.gdshader")
const MAX_CHAT_BODY_COUNT := 18
const MAX_SIDEBAR_BODY_COUNT := 24
const MAX_SIDEBAR_TRANSITION_COUNT := 4
# The dense button grid and the chat layout are mutually exclusive.
const MAX_BODY_COUNT := 80
const SIDEBAR_MOTION_SCALE := 1.08
const SIDEBAR_MASS_SCALE := 0.78
const SIDEBAR_ENTER_SPEED := 4.2
const SIDEBAR_EXIT_SPEED := 2.4
const SIDEBAR_STICKY_DISTANCE_PX := 56.0
const ENERGY_DECAY_PER_SECOND := 0.34
const MOMENTUM_DECAY_PER_SECOND := 0.17
const FIELD_SPRING := 54.0
const FIELD_DAMPING := 12.8
const CENTER_SPRING := 9.5
const CENTER_DAMPING := 5.8
const MIN_RADIUS_PX := 260.0
const MAX_RADIUS_PX := 460.0
const SIDEBAR_REEVALUATE_SECONDS := 0.32
const SIDEBAR_ACTIVE_THRESHOLD := 0.03
const MAX_IMPULSE := 42.0
const IDLE_EPSILON := 0.001


var snapshot: BackBufferCopy
var plates: Node2D
var transcript: Control
var session_scroll: Control
var sidebar: AgentSessionSidebar
var backdrop: SubViewport
var scenery: ColorRect
var wind: ColorRect
var composer: Control
var chat_clip := Rect2()
var sidebar_clip := Rect2()
var rects := PackedVector4Array()
var motions := PackedVector4Array()
var poses := PackedVector4Array()
var active_bodies: Array[FloatingBodyState] = []
var running := false
var landing_time := 0.0
var landing_duration := LANDING_SECONDS
var landing_lift := 0.0
var lift := 0.0
var elapsed := 0.0
var arena := Rect2()
var flying: Array[PlatePhysics.Body] = []
var pointer := Vector2.INF
var zero_gravity_material: ShaderMaterial
var field_energy: float = 0.0
var field_strength: float = 0.0
var drift_momentum: float = 0.0
var field_velocity: float = 0.0
var field_center := Vector2(1.12, 0.58)
var field_center_velocity := Vector2.ZERO
var trail_center := field_center
var anchor_center := Vector2(0.68, 0.58)
var motion_phase: float = 0.0
var gravity_direction: float = 1.0
var reaction_impulse := Vector2.ZERO
var bodies: Array[FloatingBodyState] = []
var body_refresh_requested: bool = true
var sidebar_reevaluation_clock: float = 0.0
var chat_anchor_control: Control


func _ready() -> void:
	super._ready()
	rects.resize(MAX_BODY_COUNT)
	motions.resize(MAX_BODY_COUNT)
	poses.resize(MAX_BODY_COUNT)
	# Other UI shaders may have read the screen before all controls were drawn.
	snapshot = BackBufferCopy.new()
	snapshot.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(snapshot)
	plates = Node2D.new()
	plates.name = "FloatingPlates"
	zero_gravity_material = ShaderMaterial.new()
	zero_gravity_material.shader = ZERO_GRAVITY_SHADER
	zero_gravity_material.set_shader_parameter("focal_length", FloatingBodyState.FOCAL_LENGTH)
	plates.material = zero_gravity_material
	plates.draw.connect(draw_plates)
	plates.hide()
	add_child(plates)
	sync_palette()
	apply_shader_state()
	pass


func sync_palette() -> void:
	zero_gravity_material.set_shader_parameter("paper", Colors.app_background)
	zero_gravity_material.set_shader_parameter("row_surface", SessionSidebarTheme.surface())
	zero_gravity_material.set_shader_parameter("accent", VisualColor.appearance_color(ThemeColor.accent_theme_color()))
	zero_gravity_material.set_shader_parameter("daylight", float(ThemeColor.is_light_theme()))
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func _input(event: InputEvent) -> void:
	if visible and event is InputEventMouse:
		pointer = get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouse).position
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		pointer = Vector2.INF
	pass


func on_resized() -> void:
	request_body_refresh()
	pass


func fade_in_seconds() -> float:
	return 0.14


func fade_out_seconds() -> float:
	return 0.36


func on_agent_start(_session_id: int) -> void:
	if landing_time > 0.0:
		for body: FloatingBodyState in bodies:
			if not body.launched or body.lift <= 0.001:
				body.launched = false
				continue
			body.age = FloatingBodyState.RELEASE_SECONDS * inverse_smoothstep(body.lift)
			body.limit_motion(speed_limit())
	elif lift <= 0.001:
		reset_zero_gravity()
		refresh_bodies()
		field_center = clamp_field_center(anchor_center + Vector2(0.18, -0.04))
		trail_center = field_center
	running = true
	landing_time = 0.0
	pulse(0.72)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	running = false
	landing_lift = lift
	var longest_trip := 0.0
	for body: FloatingBodyState in bodies:
		if body.launched:
			longest_trip = maxf(longest_trip, body.begin_return(size))
	landing_duration = lerpf(STOP_SECONDS, LONG_STOP_SECONDS, longest_trip) if is_user_stop(error_message) else LANDING_SECONDS
	landing_time = landing_duration
	field_energy = 0.0
	drift_momentum = 0.0
	reaction_impulse = Vector2.ZERO
	if lift <= 0.001:
		reset_zero_gravity()
		return
	while landing_time > 0.0 and is_visible_in_tree():
		if not is_processing() or not can_process() or is_zero_approx(Engine.time_scale):
			reset_zero_gravity()
			break
		await get_tree().process_frame
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var chunk_energy := stream_energy_for_length(chunk.length(), 0.0016, 0.003, 0.042)
	field_energy = combine_energy(field_energy, chunk_energy)
	drift_momentum = combine_energy(drift_momentum, chunk_energy * 0.78)
	# Text streams left-to-right, so its arrival gives detached bodies a small opposite impulse.
	reaction_impulse = (reaction_impulse + Vector2(-32.0, gravity_direction * 14.0) * chunk_energy).limit_length(MAX_IMPULSE)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	request_body_refresh()
	pulse(0.70)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	request_body_refresh()
	pulse(0.94, -gravity_direction)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	pulse(1.0 if result.is_error else 0.82)
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	request_body_refresh()
	pass


func _process(delta: float) -> void:
	if not visible or (not running and landing_time <= 0.0):
		return
	sidebar_reevaluation_clock += delta
	if body_refresh_requested or should_reevaluate_sidebar(field_strength, drift_momentum, sidebar_reevaluation_clock):
		refresh_bodies()
	else:
		update_body_rects()
	# Bound catch-up after a stall, subdividing instead of slowing the field at low FPS.
	var remaining := minf(delta, 0.15)
	while remaining > 0.0:
		var dt := minf(remaining, STEP_SECONDS)
		step_field(dt)
		if running:
			lift = move_toward(lift, 1.0, dt * 3.2)
			step_bodies(dt)
			elapsed += dt
		else:
			step_landing(dt)
		remaining -= dt
	if not running and landing_time <= 0.0:
		reset_zero_gravity()
	else:
		apply_shader_state()
	pass


func pulse(strength: float, requested_direction: float = 0.0) -> void:
	if requested_direction != 0.0 or field_energy <= 0.12:
		gravity_direction = -gravity_direction if requested_direction == 0.0 else signf(requested_direction)
	field_energy = combine_energy(field_energy, strength)
	drift_momentum = combine_energy(drift_momentum, strength * 0.86)
	var lateral_impulse := sin(motion_phase * 1.37 + strength * 2.1) * 10.0
	reaction_impulse = (reaction_impulse + Vector2(lateral_impulse, gravity_direction * strength * 28.0)).limit_length(MAX_IMPULSE)
	pass


func step_field(delta: float) -> void:
	var safe_delta := minf(delta, 1.0 / 20.0)
	var target_strength := lerpf(0.54 if running else 0.0, 1.0, smoothstep(0.04, 0.88, field_energy))
	var acceleration := (target_strength - field_strength) * FIELD_SPRING - field_velocity * FIELD_DAMPING
	field_velocity += acceleration * safe_delta
	field_strength = clampf(field_strength + field_velocity * safe_delta, 0.0, 1.0)
	if field_strength == 0.0 or field_strength == 1.0:
		field_velocity *= 0.52
	motion_phase += safe_delta * lerpf(0.32, 1.08, field_strength)
	var orbit := Vector2(sin(motion_phase * 0.57) * 0.13, cos(motion_phase * 0.43) * 0.065)
	var desired_center := clamp_field_center(anchor_center + orbit)
	var center_acceleration := (desired_center - field_center) * CENTER_SPRING - field_center_velocity * CENTER_DAMPING
	field_center_velocity += center_acceleration * safe_delta
	field_center = clamp_field_center(field_center + field_center_velocity * safe_delta)
	var trail_blend := 1.0 - exp(-safe_delta * lerpf(1.0, 2.3, field_strength))
	trail_center = trail_center.lerp(field_center, trail_blend)
	field_energy = move_toward(field_energy, 0.0, ENERGY_DECAY_PER_SECOND * safe_delta)
	drift_momentum = move_toward(drift_momentum, 0.0, MOMENTUM_DECAY_PER_SECOND * safe_delta)
	reaction_impulse = reaction_impulse.move_toward(Vector2.ZERO, safe_delta * 52.0)
	if field_energy < IDLE_EPSILON:
		field_energy = 0.0
	if field_energy == 0.0 and field_strength < IDLE_EPSILON and absf(field_velocity) < IDLE_EPSILON:
		field_strength = 0.0
		field_velocity = 0.0
	pass


static func inverse_smoothstep(value: float) -> float:
	return 0.5 - sin(asin(clampf(1.0 - 2.0 * value, -1.0, 1.0)) / 3.0)


func speed_limit() -> float:
	return clampf(size.length() * 0.16, 205.0, 480.0)


## Sidebar and transcript share the same walls, so a detached session can
## cross the divider and strike a message. Keep clear of the composer.
func flight_area() -> Rect2:
	if chat_clip.has_area():
		return Rect2(0.0, chat_clip.position.y, size.x, chat_clip.size.y)
	if sidebar_clip.has_area():
		return sidebar_clip
	var area := Rect2(Vector2.ZERO, size)
	if not bodies.is_empty() and bodies[0].is_button:
		area = bodies[0].clip
		# The gallery controls above the first row must remain usable.
		var top := area.end.y
		for body: FloatingBodyState in bodies:
			if body.rect.has_area():
				top = minf(top, body.rect.position.y)
		var inset := clampf(top - area.position.y - Margin.ma_2, 0.0, maxf(0.0, area.size.y - 180.0))
		area.position.y += inset
		area.size.y -= inset
	return area


## Small continuous currents and passing tool pulses curve the trajectories.
## A still body has no minimum speed and a free one has no spring back to its slot.
func drift(body: FloatingBodyState, current: Vector2, delta: float) -> void:
	var phase := TAU * body.body_seed
	var contact := field_contact_for_body(body) * field_strength
	var flow := Vector2(cos(motion_phase * 0.44 + phase), sin(motion_phase * 0.53 + phase * 1.7))
	var force := current * contact + flow * field_strength * (9.0 + 5.0 * drift_momentum)
	# A broad cushion near the walls keeps slow movers from piling up there.
	var low := (body.center - arena.position - body.face_extent).max(Vector2.ZERO)
	var high := (arena.end - body.center - body.face_extent).max(Vector2.ZERO)
	var cushion := (high.min(Vector2.ONE * 72.0) - low.min(Vector2.ONE * 72.0)) / 72.0
	force += cushion * 21.0 * field_strength
	body.velocity += force * delta / body.mass
	var spin_limit := 0.62 if body.is_button else (0.44 if body.is_sidebar else 0.21)
	var spin_excess := body.angular_velocity - clampf(body.angular_velocity, -spin_limit, spin_limit)
	body.angular_velocity -= spin_excess * (1.0 - exp(-1.45 * field_strength * delta))
	body.advance_depth(delta, field_strength, arena.get_center())
	body.center += (body.velocity + body.parallax) * delta * body.lift
	body.rotation = wrapf(body.rotation + body.angular_velocity * delta * body.lift, -PI, PI)
	body.tumble_time += delta * (0.74 + 0.46 * body.body_seed)
	body.update_projection(arena)
	pass


func step_bodies(delta: float) -> void:
	arena = flight_area()
	flying.clear()
	if not arena.has_area():
		return
	var launch_speed := clampf(size.length() * 0.068, 68.0, 208.0)
	var current := (field_center - trail_center) * 92.0 + reaction_impulse * 0.52
	for index in bodies.size():
		var body := bodies[index]
		if not is_instance_valid(body.control) or not body.rect.has_area() or not body.fully_visible:
			body.launched = false
			body.participation = body.target_participation
			body.lift = 0.0
			body.offset = Vector2.ZERO
			body.rotation = 0.0
			continue
		var speed := SIDEBAR_ENTER_SPEED if body.target_participation > body.participation else SIDEBAR_EXIT_SPEED
		body.participation = move_toward(body.participation, body.target_participation, speed * delta)
		var clearance := 1.0
		if pointer.is_finite():
			var nearest := pointer.clamp(body.rect.position, body.rect.end)
			clearance = smoothstep(8.0, 36.0, pointer.distance_to(nearest))
		body.clearance = move_toward(body.clearance, clearance, delta * (12.0 if clearance < body.clearance else 3.0))
		if not body.launched:
			var distance := (body.rect.get_center() / size).distance_to(anchor_center)
			if elapsed < body.release_delay(distance):
				continue
			body.launch(index, launch_speed)
		body.age += delta
		body.lift = smoothstep(0.0, FloatingBodyState.RELEASE_SECONDS, body.age)
		body.impact = move_toward(body.impact, 0.0, delta * 2.6)
		drift(body, current, delta)
		if body.lift > 0.15:
			if body.clearance * body.participation > 0.35:
				flying.append(body)
			else:
				body.confine(arena)
	PlatePhysics.solve(flying, arena)
	# A second sweep resolves contacts introduced by the first correction.
	PlatePhysics.solve(flying, arena)
	var max_speed := speed_limit()
	for body: FloatingBodyState in bodies:
		if body.launched:
			# Limit the result of contact before a stop can capture that frame.
			body.limit_motion(max_speed)
			body.offset = body.center - body.rect.get_center()
	retire_settled_sidebar_bodies()
	pass


func step_landing(delta: float) -> void:
	arena = flight_area()
	landing_time = move_toward(landing_time, 0.0, delta)
	var t := 1.0 - landing_time / landing_duration
	lift = landing_lift * (1.0 - smoothstep(0.0, 1.0, t))
	for body: FloatingBodyState in bodies:
		if body.launched and body.rect.has_area():
			body.return_to_slot(t, landing_duration, arena, delta)
	pass


static func farther_first(a: FloatingBodyState, b: FloatingBodyState) -> bool:
	return a.depth < b.depth


func apply_shader_state() -> void:
	if zero_gravity_material == null:
		return
	active_bodies.clear()
	if size.x <= 0.0 or size.y <= 0.0:
		plates.hide()
		snapshot.hide()
		sync_backdrop(false)
		return
	var has_rows := false
	for body: FloatingBodyState in bodies:
		if not body.rect.has_area() or not is_instance_valid(body.control):
			continue
		if not body.fully_visible or body.clearance * body.participation <= 0.001:
			continue
		var travel := body.offset.length() + absf(body.rotation) * body.rect.size.x * 0.5 + body.lift * 10.0
		if travel < 0.035:
			continue
		has_rows = has_rows or body.is_sidebar
		active_bodies.append(body)
		if active_bodies.size() == MAX_BODY_COUNT:
			break
	active_bodies.sort_custom(farther_first)
	for index in active_bodies.size():
		var body := active_bodies[index]
		var displacement := (body.offset + body.projection_offset) / size
		rects[index] = normalized_rect(body.rect, size)
		motions[index] = Vector4(displacement.x, displacement.y, body.rotation, body.flight_scale)
		poses[index] = Vector4(body.tilt.x, body.tilt.y, body.depth, body.lift)
	plates.visible = not active_bodies.is_empty()
	snapshot.visible = plates.visible
	sync_backdrop(has_rows)
	zero_gravity_material.set_shader_parameter("body_count", active_bodies.size())
	if plates.visible:
		zero_gravity_material.set_shader_parameter("corner_radius", float(ControlSize.radius_lg))
		zero_gravity_material.set_shader_parameter("body_rects", rects)
		zero_gravity_material.set_shader_parameter("body_motions", motions)
		zero_gravity_material.set_shader_parameter("body_poses", poses)
		plates.queue_redraw()
	pass


## Session rows are transparent over animated scenery. Redraw just the shared
## landscape material once for all rows, without their titles or selection rims.
func sync_backdrop(has_rows: bool) -> void:
	if not has_rows or not is_instance_valid(sidebar) or not sidebar.landscape.is_visible_in_tree() or sidebar.landscape.material == null:
		if backdrop != null:
			backdrop.render_target_update_mode = SubViewport.UPDATE_DISABLED
			zero_gravity_material.set_shader_parameter("backdrop_rect", Vector4.ZERO)
		return
	if backdrop == null:
		backdrop = SubViewport.new()
		backdrop.name = "SidebarBackdrop"
		backdrop.disable_3d = true
		backdrop.gui_disable_input = true
		add_child(backdrop)
		scenery = ColorRect.new()
		scenery.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.add_child(scenery)
		scenery.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		wind = ColorRect.new()
		wind.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.add_child(wind)
		zero_gravity_material.set_shader_parameter("backdrop", backdrop.get_texture())
	var bounds := sidebar.landscape.get_global_rect()
	backdrop.size = Vector2i(bounds.size.ceil()).max(Vector2i(2, 2))
	backdrop.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	scenery.material = sidebar.landscape.material
	wind.visible = sidebar.wind_trail.visible
	if wind.visible:
		wind.material = sidebar.wind_trail.material
		wind.position = sidebar.wind_trail.position
		wind.size = sidebar.wind_trail.size
	zero_gravity_material.set_shader_parameter("backdrop_rect", normalized_rect(bounds, size))
	pass


static func body_kind(body: FloatingBodyState) -> float:
	if body.is_sidebar:
		return 1.0 if body.control is SessionRow and (body.control as SessionRow).selected else 0.8
	return 0.5 if body.is_button else 0.0


## Two local draws per moving body replace two full-screen loops over every slot.
func draw_plates() -> void:
	for index in active_bodies.size():
		var body := active_bodies[index]
		if not is_instance_valid(body.control) or not body.control.is_inside_tree():
			continue
		var source := body.rect
		# The light theme's panel shadows and the user border extend into the gutter.
		if body.control is BubbleContainer:
			var style := body.control.get_theme_stylebox("panel") as StyleBoxFlat
			if style != null and style.shadow_size > 0:
				source = source.merge(Rect2(body.rect.position + style.shadow_offset, body.rect.size).grow(style.shadow_size))
		if body.control is UserBubble:
			source = source.merge(body.rect.grow(Margin.ma_1))
		if body.is_sidebar and backdrop != null and backdrop.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			# The veil behind each title extends into the space between rows.
			var gap := ceilf(ControlSize.border_sm * 0.5)
			var last := body.control.get_index() + 1 == body.control.get_parent().get_child_count()
			source = source.grow_individual(Margin.ma_3, gap, 0.0, Margin.ma_3 if last else gap)
		source = source.intersection(body.clip)
		plates.draw_rect(source, Color(index / 255.0, 1.0, body_kind(body), body.clearance * body.participation))
	for index in active_bodies.size():
		var body := active_bodies[index]
		if not is_instance_valid(body.control) or not body.control.is_inside_tree():
			continue
		var extent := body.face_extent
		var region := Rect2(body.center - extent, extent * 2.0).grow(52.0).intersection(arena)
		if region.has_area():
			plates.draw_rect(region, Color(index / 255.0, body.impact * 0.45, body_kind(body), body.clearance * body.participation))
	pass


func refresh_bodies() -> void:
	sidebar_reevaluation_clock = 0.0
	body_refresh_requested = false
	if not is_inside_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	var root := get_viewport()
	if not is_instance_valid(transcript):
		transcript = root.find_child("ChatListsContainer", true, false) as Control
	if not is_instance_valid(session_scroll):
		session_scroll = root.find_child("SessionListScroll", true, false) as Control
		if session_scroll != null:
			sidebar = session_scroll.find_parent("Sidebar") as AgentSessionSidebar
	if not is_instance_valid(composer) and is_instance_valid(transcript):
		var bar := root.find_child("InputBar", true, false) as Control
		if bar != null:
			composer = bar.get_node_or_null("InputWrap") as Control
			if composer == null:
				composer = bar
	if not is_instance_valid(transcript) and not is_instance_valid(session_scroll):
		chat_anchor_control = null
		refresh_button_grid(root)
		update_body_rects()
		return
	update_clips()
	var candidates: Array[Control] = []
	var visible_bubbles: Array[Control] = []
	if chat_clip.has_area():
		collect_bubbles(transcript, candidates)
		visible_bubbles = visible_controls(candidates, chat_clip)
		if visible_bubbles.size() > MAX_CHAT_BODY_COUNT:
			visible_bubbles = visible_bubbles.slice(visible_bubbles.size() - MAX_CHAT_BODY_COUNT)
	chat_anchor_control = visible_bubbles.back() if not visible_bubbles.is_empty() else null
	var sidebar_rows: Array[Control] = []
	if sidebar_clip.has_area():
		collect_session_rows(session_scroll, sidebar_rows)
		sidebar_rows = visible_controls(sidebar_rows, sidebar_clip)
		sidebar_rows = nearest_controls_to_y(sidebar_rows, sidebar_clip.get_center().y, MAX_SIDEBAR_BODY_COUNT)
	var retained: Array[FloatingBodyState] = []
	var outgoing_sidebar: Array[FloatingBodyState] = []
	for existing: FloatingBodyState in bodies:
		if existing.is_sidebar and is_instance_valid(existing.control) and not sidebar_rows.has(existing.control):
			existing.target_participation = 0.0
			outgoing_sidebar.append(existing)
	outgoing_sidebar.sort_custom(func(first: FloatingBodyState, second: FloatingBodyState) -> bool:
		return first.participation > second.participation
	)
	for index in range(mini(outgoing_sidebar.size(), MAX_SIDEBAR_TRANSITION_COUNT)):
		retained.append(outgoing_sidebar[index])
	for control: Control in sidebar_rows:
		var body := find_body_for_control(control)
		if body == null:
			var body_seed := instance_seed(control.get_instance_id())
			body = FloatingBodyState.new(control, semantic_mass(control, control.get_global_rect()) * SIDEBAR_MASS_SCALE, body_seed, true, SIDEBAR_MOTION_SCALE)
			body.participation = 0.0
		body.target_participation = 1.0
		retained.append(body)
	for control: Control in visible_bubbles:
		var body := find_body_for_control(control)
		if body == null:
			var body_seed := instance_seed(control.get_instance_id())
			body = FloatingBodyState.new(control, semantic_mass(control, control.get_global_rect()), body_seed)
		retained.append(body)
	bodies = retained
	update_body_rects()
	pass


## On a screen of controls (such as the effects gallery), lift actual buttons
## in the visible flow rows. Leave navigation, text fields and scrollbars alone.
func refresh_button_grid(root: Viewport) -> void:
	var retained: Array[FloatingBodyState] = []
	var viewport_rect := Rect2(Vector2.ZERO, size)
	for row: Node in root.find_children("*", "FlowContainer", true, false):
		if row.get_viewport() != root or not (row as Control).is_visible_in_tree():
			continue
		var parent := row.get_parent()
		while parent != null and parent != root and not parent is ScrollContainer:
			parent = parent.get_parent()
		var scroll := parent as ScrollContainer
		var clip := viewport_rect if scroll == null else viewport_rect.intersection(scroll.get_global_rect())
		for child: Node in row.get_children():
			if not child is Button or not child.is_visible_in_tree():
				continue
			var button := child as Button
			if not clip.encloses(button.get_global_rect()):
				continue
			var body := find_body_for_control(button)
			if body == null:
				var seed := instance_seed(button.get_instance_id())
				body = FloatingBodyState.new(button, 0.82, seed)
				body.is_button = true
				body.scroll = scroll
			retained.append(body)
			if retained.size() >= MAX_BODY_COUNT:
				break
		if retained.size() >= MAX_BODY_COUNT:
			break
	bodies = retained
	anchor_center = Vector2(0.56, 0.56)
	pass


func update_clips() -> void:
	var viewport_rect := Rect2(Vector2.ZERO, size)
	chat_clip = Rect2()
	sidebar_clip = Rect2()
	if is_instance_valid(transcript) and transcript.is_visible_in_tree():
		var scroll := transcript.get_parent_control()
		chat_clip = viewport_rect.intersection(scroll.get_global_rect()) if scroll != null else viewport_rect
		if is_instance_valid(composer) and composer.is_visible_in_tree():
			chat_clip.size.y = clampf(composer.global_position.y - chat_clip.position.y, 0.0, chat_clip.size.y)
	if is_instance_valid(session_scroll) and session_scroll.is_visible_in_tree():
		sidebar_clip = viewport_rect.intersection(session_scroll.get_global_rect())
		if chat_clip.has_area():
			sidebar_clip = sidebar_clip.intersection(Rect2(0.0, chat_clip.position.y, size.x, chat_clip.size.y))
	pass


func update_body_rects() -> void:
	update_clips()
	for body: FloatingBodyState in bodies:
		if not is_instance_valid(body.control) or not body.control.is_visible_in_tree():
			body.rect = Rect2()
			continue
		body.clip = sidebar_clip if body.is_sidebar else chat_clip
		if body.is_button:
			body.clip = Rect2(Vector2.ZERO, size)
			if is_instance_valid(body.scroll):
				body.clip = body.clip.intersection(body.scroll.get_global_rect())
		var full := body.control.get_global_rect()
		var rect := full.intersection(body.clip)
		# Only a complete control can be detached without cropping its text.
		var inset := minf(full.position.y - body.clip.position.y, body.clip.end.y - full.end.y)
		body.fully_visible = inset >= -0.5 and rect.size.x >= full.size.x - 0.5
		if rect.size.y < 20.0 or rect.size.x < 48.0:
			body.rect = Rect2()
			continue
		if body.rect.size != rect.size and not body.is_button:
			body.mass = semantic_mass(body.control, rect) * (SIDEBAR_MASS_SCALE if body.is_sidebar else 1.0)
		body.rect = rect
	if is_instance_valid(chat_anchor_control) and chat_clip.has_area():
		var anchor := chat_anchor_control.get_global_rect().intersection(chat_clip)
		if anchor.has_area():
			anchor_center = clamp_field_center(anchor.get_center() / size)
	pass


func find_body_for_control(control: Control) -> FloatingBodyState:
	for body: FloatingBodyState in bodies:
		if body.control == control:
			return body
	return null


func field_contact_for_point(point: Vector2) -> float:
	if size.x <= 0.0 or size.y <= 0.0:
		return 0.0
	var radius := lerpf(MIN_RADIUS_PX, MAX_RADIUS_PX, field_strength)
	var secondary_center := clamp_field_center(field_center + Vector2(cos(motion_phase * 0.41) * 0.21, sin(motion_phase * 0.37 + 0.8) * 0.13))
	var tertiary_center := clamp_field_center(field_center + Vector2(cos(motion_phase * 0.29 + 2.4) * 0.27, sin(motion_phase * 0.33 + 2.1) * 0.17))
	var primary := ellipse_contact(point, field_center * size, radius, 0.72)
	var secondary := ellipse_contact(point, secondary_center * size, radius * 0.80, 0.72) * 0.88
	var tertiary := ellipse_contact(point, tertiary_center * size, radius * 0.66, 0.72) * 0.74
	var trail := ellipse_contact(point, trail_center * size, radius * 0.92, 0.72) * 0.24
	return maxf(maxf(primary, secondary), maxf(tertiary, trail))


func field_contact_for_body(body: FloatingBodyState) -> float:
	if not body.is_sidebar:
		return field_contact_for_point(body.center)
	if size.y <= 0.0:
		return 0.0
	var radius := lerpf(MIN_RADIUS_PX, MAX_RADIUS_PX, field_strength) * 0.76
	var secondary_y := clamp_field_center(field_center + Vector2(0.0, sin(motion_phase * 0.37 + 0.8) * 0.13)).y * size.y
	var tertiary_y := clamp_field_center(field_center + Vector2(0.0, sin(motion_phase * 0.33 + 2.1) * 0.17)).y * size.y
	var point_y := body.center.y
	var primary := axis_contact(point_y, field_center.y * size.y, radius)
	var secondary := axis_contact(point_y, secondary_y, radius * 0.80) * 0.88
	var tertiary := axis_contact(point_y, tertiary_y, radius * 0.66) * 0.74
	return maxf(primary, maxf(secondary, tertiary))


func retire_settled_sidebar_bodies() -> void:
	for index in range(bodies.size() - 1, -1, -1):
		var body := bodies[index]
		if not body.is_sidebar or body.target_participation > 0.0:
			continue
		if body.participation <= 0.001 or not is_instance_valid(body.control):
			bodies.remove_at(index)
	pass


func request_body_refresh() -> void:
	sidebar_reevaluation_clock = 0.0
	body_refresh_requested = true
	pass


func collect_bubbles(node: Node, result: Array[Control]) -> void:
	for child: Node in node.get_children():
		if child is BubbleContainer:
			result.append(child as Control)
		elif child is Control and child.visible:
			collect_bubbles(child, result)
	pass


func collect_session_rows(node: Node, result: Array[Control]) -> void:
	for child: Node in node.get_children():
		if child is SessionRow:
			result.append(child as Control)
		elif child is Control and child.visible:
			collect_session_rows(child, result)
	pass


func visible_controls(candidates: Array[Control], clip_rect: Rect2) -> Array[Control]:
	var viewport_rect := Rect2(Vector2.ZERO, size).intersection(clip_rect)
	var result: Array[Control] = []
	for candidate: Control in candidates:
		if not candidate.is_visible_in_tree():
			continue
		var visible_rect := candidate.get_global_rect().intersection(viewport_rect)
		if visible_rect.size.x >= 48.0 and visible_rect.size.y >= 20.0:
			result.append(candidate)
	result.sort_custom(func(first: Control, second: Control) -> bool:
		return first.global_position.y < second.global_position.y
	)
	return result


func nearest_controls_to_y(candidates: Array[Control], target_y: float, limit: int) -> Array[Control]:
	if candidates.size() <= limit:
		return candidates
	var ranked := candidates.duplicate()
	ranked.sort_custom(func(first: Control, second: Control) -> bool:
		return sidebar_selection_distance(first, target_y) < sidebar_selection_distance(second, target_y)
	)
	var selected: Array[Control] = []
	for index in range(limit):
		selected.append(ranked[index])
	selected.sort_custom(func(first: Control, second: Control) -> bool:
		return first.global_position.y < second.global_position.y
	)
	return selected


func sidebar_selection_distance(control: Control, target_y: float) -> float:
	var distance := absf(control.get_global_rect().get_center().y - target_y)
	var existing := find_body_for_control(control)
	if existing != null and existing.is_sidebar and existing.participation > 0.05:
		distance = maxf(0.0, distance - SIDEBAR_STICKY_DISTANCE_PX)
	return distance


func reset_zero_gravity() -> void:
	running = false
	landing_time = 0.0
	lift = 0.0
	elapsed = 0.0
	arena = Rect2()
	flying.clear()
	field_energy = 0.0
	field_strength = 0.0
	drift_momentum = 0.0
	field_velocity = 0.0
	field_center = Vector2(1.12, 0.58)
	field_center_velocity = Vector2.ZERO
	trail_center = field_center
	anchor_center = Vector2(0.68, 0.58)
	motion_phase = 0.0
	gravity_direction = 1.0
	sidebar_reevaluation_clock = 0.0
	reaction_impulse = Vector2.ZERO
	bodies.clear()
	chat_anchor_control = null
	body_refresh_requested = true
	apply_shader_state()
	pass


static func should_reevaluate_sidebar(strength: float, momentum: float, elapsed: float) -> bool:
	return elapsed >= SIDEBAR_REEVALUATE_SECONDS and maxf(strength, momentum) >= SIDEBAR_ACTIVE_THRESHOLD


static func semantic_mass_for_path(script_path: String, height: float) -> float:
	var lowered := script_path.to_lower()
	var base_mass := 1.0
	if "thinking" in lowered:
		base_mass = 0.68
	elif "tool" in lowered or "result" in lowered or "gitdiff" in lowered or "web" in lowered or "explorer" in lowered:
		base_mass = 1.46
	elif "error" in lowered:
		base_mass = 1.28
	elif "user" in lowered:
		base_mass = 1.12
	var height_mass := clampf(sqrt(maxf(height, 20.0) / 92.0), 0.72, 1.62)
	return base_mass * height_mass


static func instance_seed(instance_id: int) -> float:
	# Sequence IDs of controls in a FlowContainer are often evenly spaced.
	return float(hash(instance_id) & 0xffffff) / 16777216.0


static func ellipse_contact(point: Vector2, center: Vector2, radius: float, vertical_ratio: float) -> float:
	if radius <= 0.0:
		return 0.0
	var delta := point - center
	var normalized_distance := Vector2(delta.x / radius, delta.y / maxf(radius * vertical_ratio, 1.0)).length()
	return 1.0 - smoothstep(0.72, 1.28, normalized_distance)


static func axis_contact(value: float, center: float, radius: float) -> float:
	if radius <= 0.0:
		return 0.0
	return 1.0 - smoothstep(0.72, 1.28, absf(value - center) / radius)


static func clamp_field_center(center: Vector2) -> Vector2:
	return Vector2(clampf(center.x, 0.08, 0.94), clampf(center.y, 0.14, 0.90))


static func normalized_rect(rect: Rect2, viewport_size: Vector2) -> Vector4:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector4.ZERO
	return Vector4(rect.position.x / viewport_size.x, rect.position.y / viewport_size.y, rect.size.x / viewport_size.x, rect.size.y / viewport_size.y)


static func body_effect_rect(viewport_size: Vector2, toolbar_height: float) -> Vector4:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Vector4.ZERO
	var top := clampf(toolbar_height / viewport_size.y, 0.0, 1.0)
	return Vector4(0.0, top, 1.0, 1.0 - top)


static func semantic_mass(control: Control, rect: Rect2) -> float:
	var script_path := ""
	var script := control.get_script() as Script
	if script != null:
		script_path = script.resource_path
	return semantic_mass_for_path(script_path, rect.size.y)
