class_name ReadingLoupe
extends VisualEffect

## A reading glass over the live transcript. The focus ring can turn as text arrives,
## but the type stays still once in focus. Only the end of a run pulls the lens back.

const READING_LOUPE_SHADER: Shader = preload("res://agent/views/visuals/reading_loupe/ReadingLoupe.gdshader")
const READOUT_SHADER: Shader = preload("res://agent/views/visuals/reading_loupe/Readout.gdshader")
const ReadingDetail := preload("res://agent/views/visuals/reading_loupe/ReadingDetail.gd")
const LensPose := preload("res://agent/views/visuals/reading_loupe/LensPose.gd")
const ReadingField := preload("res://agent/views/visuals/reading_loupe/ReadingField.gd")
const MAX_ZOOM := 1.75
const MIN_FRAME_ZOOM := 1.13
const LENS_CENTER_UV := Vector2(0.4, 0.6)
const FRAME_PADDING := 0.04
const AMBIENT_APPROACH_PER_SECOND := 0.04
const REASONING_APPROACH_PER_SECOND := 0.12
const FOCUS_RATE := 6.0
const FOCUS_SPEED := 0.12
const FOLLOW_RATE := 26.0
const ANCHOR_REFRESH_SECONDS := 0.16
const LENS_RADIUS := 0.30
const SHADOW_EXTENT := 1.42
const ENTRY_SECONDS := 0.96
const RELEASE_SECONDS := 0.78
const STOP_SECONDS := 0.24


var pose := LensPose.new()
var field := ReadingField.new()
var radius_factor := 1.0
var active_tools: Dictionary[String, int] = {}
var tool_light := 0.0
var completion := 0.0
var screen_rect: ColorRect
var loupe_material: ShaderMaterial
var magnification: Label
var readout: ShaderMaterial
var detail: ReadingDetail
var approach: float = 0.0
var target_approach: float = 0.0
var approach_velocity: float = 0.0
var reasoning_rate: float = 0.0
var focus_uv := LENS_CENTER_UV
var target_focus_uv := LENS_CENTER_UV
var pointer_uv := LENS_CENTER_UV
var carriage_uv := LENS_CENTER_UV
var following := false
var pointer_weight := 0.0
var frame_zoom := MAX_ZOOM
var zoom := 1.0
var engagement := 0.0
var phase := 0.0
var activity := 0.0
var pulse := 0.0
var displayed_hundredths := 0
var frame_control: Control
var transcript: Control
var releasing: bool = false
var release_duration := RELEASE_SECONDS
var release_elapsed := 0.0
var release_from := Vector3.ZERO
var anchor_refresh_clock: float = ANCHOR_REFRESH_SECONDS


func _ready() -> void:
	super._ready()
	screen_rect = ColorRect.new()
	screen_rect.name = "ReadingLoupeSurface"
	screen_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loupe_material = ShaderMaterial.new()
	loupe_material.shader = READING_LOUPE_SHADER
	screen_rect.material = loupe_material
	add_child(screen_rect)
	magnification = Label.new()
	magnification.name = "Magnification"
	magnification.mouse_filter = Control.MOUSE_FILTER_IGNORE
	magnification.add_theme_font_override("font", Fonts.code())
	magnification.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	magnification.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	magnification.scale = Vector2.ONE * 0.5
	magnification.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	readout = ShaderMaterial.new()
	readout.shader = READOUT_SHADER
	magnification.material = readout
	screen_rect.add_child(magnification)
	hidden.connect(clear_detail)
	loupe_material.set_shader_parameter("camera_distance", LensPose.CAMERA_DISTANCE)
	sync_palette()
	apply_shader_state()
	pass


func sync_palette() -> void:
	if is_instance_valid(detail):
		detail.invalidate()
	var accent := ThemeColor.accent_theme_color()
	magnification.add_theme_color_override("font_color", Colors.LIGHT_TEXT if ThemeColor.is_light_theme() else Colors.DARK_TEXT)
	loupe_material.set_shader_parameter("paper", Colors.app_background)
	loupe_material.set_shader_parameter("accent", VisualColor.neon_color(accent))
	loupe_material.set_shader_parameter("light_theme", ThemeColor.is_light_theme())
	pass


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func on_resized() -> void:
	if is_instance_valid(detail):
		detail.invalidate()
	pose.previous = Vector2.INF
	following = false
	request_anchor_refresh()
	apply_shader_state()
	pass


## Moving onto the glass guides it. The transcript still owns scrolling,
## selection and clicks, including drags that started outside the lens.
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or releasing or not event is InputEventMouseMotion:
		return
	var motion := event as InputEventMouseMotion
	if not following and motion.button_mask != 0:
		return
	if not motion.relative.is_zero_approx() and screen_rect.visible:
		guide_pointer(motion.position)
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		following = false
	pass


func guide_pointer(point: Vector2) -> void:
	var area := chat_clip() if is_instance_valid(transcript) else Rect2(Vector2.ZERO, size)
	if not area.has_point(point):
		following = false
		return
	var radius := screen_rect.size.x / (2.0 * SHADOW_EXTENT)
	if following or point.distance_to(screen_rect.get_rect().get_center()) <= radius:
		pose.still_seconds = 0.0
		pointer_uv = point / size
		if not following:
			carriage_uv = pointer_uv
			add_approach(0.12)
		following = true
	pass


func fade_in_seconds() -> float:
	return 0.18


func fade_out_seconds() -> float:
	return 0.32


func on_agent_start(_session_id: int) -> void:
	# VisualLayer can reuse a still visible glass for a queued run during pullback.
	if releasing and engagement > 0.0:
		releasing = false
		target_approach = approach
		completion = 0.0
		pose.still_seconds = 0.0
	else:
		reset_shot()
	if is_inside_tree():
		var viewport := get_viewport()
		transcript = viewport.find_child("ChatListsContainer", true, false) as Control
		# A standalone preview can open directly over the launching button's label.
		if transcript == null and size.x > 0.0 and size.y > 0.0:
			var button := viewport.gui_get_hovered_control() as BaseButton
			if button != null:
				target_focus_uv = button.get_global_rect().get_center() / size
	refresh_frame_control()
	update_focus_targets()
	if engagement == 0.0:
		focus_uv = target_focus_uv
		radius_factor = field.radius_factor
	add_approach(0.42)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	begin_pullback(STOP_SECONDS if is_user_stop(error_message) else RELEASE_SECONDS)
	# Use the same clock as step_shot, including during fixed-FPS capture.
	# A queued run clears releasing and immediately cancels this wait.
	while releasing and engagement > 0.0 and is_visible_in_tree():
		if not is_processing() or not can_process() or is_zero_approx(Engine.time_scale):
			step_shot(release_duration)
			apply_shader_state()
			break
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	add_approach(0.018)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or releasing:
		return
	var chunk_energy := stream_energy_for_length(chunk.length(), 0.0016, 0.003, 0.040)
	activity = combine_energy(activity, 0.2 + chunk_energy * 6.0)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_rate = combine_energy(reasoning_rate, clampf(chunk_energy * 6.5, 0.08, 1.0))
		add_approach(chunk_energy * 0.52)
		return
	add_approach(chunk_energy * 0.22)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	request_anchor_refresh()
	completion = 1.0
	pulse = maxf(pulse, 0.55)
	add_approach(0.032)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	request_anchor_refresh()
	active_tools[str(session_id) + "/" + tool_call_id] = session_id
	pulse = 1.0
	pose.still_seconds = 0.0
	add_approach(0.028)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, _result: AgentToolResult) -> void:
	request_anchor_refresh()
	active_tools.erase(str(session_id) + "/" + tool_call_id)
	pulse = maxf(pulse, 0.78)
	pass


func on_session_detached(session_id: int) -> void:
	for key: String in active_tools.keys():
		if active_tools[key] == session_id:
			active_tools.erase(key)
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	# Container geometry is only authoritative after the layout pass.
	request_anchor_refresh()
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	if not releasing:
		anchor_refresh_clock += delta
		if anchor_refresh_clock >= ANCHOR_REFRESH_SECONDS:
			refresh_frame_control()
		update_focus_targets()
	step_shot(delta)
	apply_shader_state(clampf(delta, 0.0, 0.1))
	pass


func add_approach(amount: float) -> void:
	if releasing or amount <= 0.0:
		return
	target_approach = clampf(target_approach + amount, 0.0, 1.0)
	pass


func begin_pullback(duration: float = RELEASE_SECONDS) -> void:
	releasing = true
	active_tools.clear()
	release_duration = maxf(duration, 0.001)
	release_elapsed = 0.0
	release_from = Vector3(approach, zoom, engagement)
	target_approach = 0.0
	approach_velocity = 0.0
	reasoning_rate = 0.0
	pass


func step_shot(delta: float) -> void:
	var dt := clampf(delta, 0.0, 0.1)
	if releasing:
		release_elapsed += maxf(delta, 0.0)
		var weight := 1.0 - smoothstep(0.0, release_duration, release_elapsed)
		approach = release_from.x * weight
		zoom = lerpf(1.0, release_from.y, weight)
		# Drive the leaves with a linear clock. Their own pivot motion eases
		# at the mechanical stops, independently of the zoom's pullback.
		engagement = release_from.z * maxf(0.0, 1.0 - release_elapsed / release_duration)
	else:
		step_approach(dt)
		focus_uv = step_focus(focus_uv, target_focus_uv, dt)
		step_pointer(dt)
		field.advance(dt, engagement >= 0.78 and reasoning_rate > 0.04 and tool_light < 0.1 and not following)
		var fit := lerpf(field.radius_factor, 1.0, pointer_weight)
		radius_factor = lerpf(radius_factor, fit, 1.0 - exp(-dt * 5.0))
	pose.set_focus(engagement, zoom, MAX_ZOOM)
	tool_light = move_toward(tool_light, 0.0 if active_tools.is_empty() else 1.0, dt * 4.5)
	completion = move_toward(completion, 0.0, dt * 1.6)
	# This dial is motorized by agent events. The studio lights stay still.
	phase = fposmod(phase + dt * (0.74 * activity + 0.66 * reasoning_rate + 1.73 * tool_light), TAU)
	activity = move_toward(activity, 0.0, dt * 0.85)
	pulse = move_toward(pulse, 0.0, dt * 1.45)
	pass


## Give only the frame some inertia. Even across a fast jump the pointer
## remains inside the flat part of the glass, well away from the bevel.
func step_pointer(delta: float) -> void:
	pointer_weight = move_toward(pointer_weight, 1.0 if following else 0.0, delta / (0.18 if following else 0.32))
	if pointer_weight <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
		return
	var radius := minf(size.x, size.y) * LENS_RADIUS * radius_factor
	var destination := fit_center(pointer_uv, radius)
	carriage_uv = carriage_uv.lerp(destination, 1.0 - exp(-FOLLOW_RATE * delta))
	var lag := (carriage_uv - pointer_uv) * size
	carriage_uv = pointer_uv + lag.limit_length(radius * 0.38) / size
	pass


## Closed-form critically damped step. Bursts of deltas change the goal, never
## the current magnification. A tall, newly wrapped bubble cannot reverse the lens.
func step_approach(delta: float) -> void:
	engagement = minf(1.0, engagement + delta / ENTRY_SECONDS)
	add_approach((AMBIENT_APPROACH_PER_SECOND + reasoning_rate * REASONING_APPROACH_PER_SECOND) * delta)
	var offset := approach - target_approach
	var slope := approach_velocity + FOCUS_RATE * offset
	var decay := exp(-FOCUS_RATE * delta)
	approach = clampf(target_approach + (offset + slope * delta) * decay, approach, target_approach)
	approach_velocity = maxf(0.0, (approach_velocity - FOCUS_RATE * slope * delta) * decay)
	var goal := zoom_for_approach(approach, MAX_ZOOM if following else frame_zoom)
	# A short dwell at the mechanical stop makes the registration visible.
	# Incoming chunks can still raise the target during the dwell.
	var dock := smoothstep(0.635, 0.77, engagement) * (1.0 - smoothstep(0.85, 1.0, engagement))
	zoom = lerpf(zoom, maxf(goal, zoom), 1.0 - exp(-10.0 * delta * (1.0 - dock)))
	reasoning_rate = move_toward(reasoning_rate, 0.0, 0.55 * delta)
	pass


## The leaves pivot clear before the locking marks meet. During release
## this same path runs backwards from the current aperture.
func iris_opening() -> float:
	return smoothstep(0.175, 0.725, engagement)


func apply_shader_state(delta: float = 0.0) -> void:
	if loupe_material == null:
		return
	screen_rect.visible = engagement > 0.0 and size.x > 0.0 and size.y > 0.0
	if not screen_rect.visible:
		clear_detail()
		return
	# Bound the shader to the glass and its drop shadow, including on ultrawide displays.
	var lift := smoothstep(0.02, 0.62, engagement)
	var radius := minf(size.x, size.y) * LENS_RADIUS * radius_factor * lerpf(0.72, 1.0, lift)
	var radius_uv := Vector2.ONE * radius / size
	var extent := Vector2.ONE * ceilf(SHADOW_EXTENT * radius)
	var guide := smoothstep(0.0, 1.0, pointer_weight)
	var home := fit_center(focus_uv, radius)
	var center := home.lerp(carriage_uv, guide)
	pose.step(center * size, radius, engagement, delta)
	var span := radius_uv / zoom
	var source := home.lerp(focus_uv, lift).clamp(span, Vector2.ONE - span)
	# Map the lagging glass centre through the same zoom as the rest of the
	# plane. This keeps the actual hit target directly under the cursor.
	source = source.lerp(sample_uv(carriage_uv, pointer_uv, Vector2.ZERO, zoom), guide)
	screen_rect.position = (center * size - extent).round()
	screen_rect.size = extent * 2.0
	loupe_material.set_shader_parameter("radius_uv", radius_uv)
	loupe_material.set_shader_parameter("center_uv", center)
	loupe_material.set_shader_parameter("focus_uv", source)
	loupe_material.set_shader_parameter("tilt", pose.tilt)
	loupe_material.set_shader_parameter("dial_turn", pose.dial_turn)
	loupe_material.set_shader_parameter("motion", pose.motion)
	loupe_material.set_shader_parameter("suspension", pose.suspension)
	loupe_material.set_shader_parameter("stage", engagement)
	loupe_material.set_shader_parameter("aperture", iris_opening())
	loupe_material.set_shader_parameter("returning", releasing)
	loupe_material.set_shader_parameter("tool_light", tool_light)
	loupe_material.set_shader_parameter("completion", completion)
	loupe_material.set_shader_parameter("thinking", reasoning_rate)
	var reading_line := Vector4.ZERO
	if is_instance_valid(frame_control) and not field.lines.is_empty() and guide < 1.0:
		var origin := (frame_control.global_position + field.line.position) / size
		var span_uv := field.line.size / size
		reading_line = Vector4(origin.x, origin.y, span_uv.x, span_uv.y)
	loupe_material.set_shader_parameter("reading_line", reading_line)
	loupe_material.set_shader_parameter("guidance", guide)
	var resting := smoothstep(2.0, 3.25, pose.still_seconds) * (1.0 - maxf(tool_light, pulse))
	loupe_material.set_shader_parameter("resting", resting)
	loupe_material.set_shader_parameter("zoom_scale", zoom)
	loupe_material.set_shader_parameter("lift", lift)
	loupe_material.set_shader_parameter("phase", phase)
	loupe_material.set_shader_parameter("activity", activity)
	loupe_material.set_shader_parameter("pulse", pulse)
	engrave_scale(radius, resting, center * size - screen_rect.position)
	update_detail(source * size, radius / zoom, delta)
	pass


func clear_detail() -> void:
	if is_instance_valid(detail):
		loupe_material.set_shader_parameter("detail_sheet", null)
		loupe_material.set_shader_parameter("detail_weight", 0.0)
		detail.queue_free()
		detail = null
	pass


## A guided lens can land on a different reply from the automatic reading focus.
func detail_target() -> BubbleContainer:
	if following and pointer_weight > 0.5:
		var point := pointer_uv * size
		for list: Node in transcript.get_children():
			if list is VBoxContainer and (list as Control).is_visible_in_tree():
				var row := last_row_before(list, point.y)
				if row >= 0:
					var bubble := list.get_child(row) as BubbleContainer
					if bubble != null and bubble.visible and bubble.get_global_rect().has_point(point):
						return bubble
	return frame_control as BubbleContainer


## The original transcript remains interactive. Map a high-density tile
## only across the visible intersection of the current body and scroll area.
func update_detail(center: Vector2, span: float, delta: float) -> void:
	var weight := 0.0
	if zoom > 1.12 and engagement >= 0.55 and is_instance_valid(frame_control) \
			and is_instance_valid(transcript) and transcript.is_visible_in_tree() and not OSUtils.is_headless():
		if not is_instance_valid(detail):
			detail = ReadingDetail.new()
			add_child(detail)
			loupe_material.set_shader_parameter("detail_sheet", detail.get_texture())
		var bounds := Rect2(center - Vector2.ONE * span, Vector2.ONE * span * 2.0)
		var target := detail_target()
		if target != null and detail.prepare(target, bounds, chat_clip(), delta):
			var sheet := detail.sheet_rect
			var box := detail.body_rect
			loupe_material.set_shader_parameter("page_pixels", size)
			loupe_material.set_shader_parameter("sheet_rect", Vector4(sheet.position.x, sheet.position.y, sheet.size.x, sheet.size.y))
			loupe_material.set_shader_parameter("body_rect", Vector4(box.position.x, box.position.y, box.end.x, box.end.y))
			weight = detail.blend() * smoothstep(1.12, 1.42, zoom) * smoothstep(0.55, 0.78, engagement)
	loupe_material.set_shader_parameter("detail_weight", weight)
	pass


## A live reading on the stationary part of the bezel. Hide it before the
## numeral strokes would be less than a pixel wide.
func engrave_scale(radius: float, resting: float, center: Vector2) -> void:
	var opacity := smoothstep(150.0, 190.0, radius) * smoothstep(0.40, 0.66, engagement)
	loupe_material.set_shader_parameter("scale_opacity", opacity)
	magnification.visible = opacity > 0.0
	if not magnification.visible:
		return
	magnification.modulate.a = opacity * (1.0 - 0.22 * resting)
	var font_size := maxi(18, roundi(radius * 0.093))
	if magnification.get_theme_font_size("font_size") != font_size:
		magnification.add_theme_font_size_override("font_size", font_size)
	var hundredths := roundi(zoom * 100.0)
	if displayed_hundredths != hundredths:
		displayed_hundredths = hundredths
		magnification.text = "%.2f×" % zoom
	magnification.size = Vector2(radius * 0.52, radius * 0.24)
	var mark := pose.project(Vector2(0.0, 0.958))
	magnification.position = center + mark * radius - magnification.size * 0.25
	readout.set_shader_parameter("diameter", radius * 2.0)
	readout.set_shader_parameter("middle", magnification.size * 0.5)
	readout.set_shader_parameter("projection", Vector3(pose.tilt.x, pose.tilt.y, LensPose.CAMERA_DISTANCE))
	pass


## The glass rests below the toolbar even when the first message sits right at
## the top. Under direct control the optical axis instead coincides with the cursor.
func fit_center(point_uv: Vector2, radius: float) -> Vector2:
	var margin := Vector2.ONE * (radius * 1.03)
	var top_left := margin
	if is_instance_valid(transcript):
		top_left.y = minf(chat_clip().position.y + margin.y, size.y - margin.y)
	return (point_uv * size).clamp(top_left, size - margin) / size


func request_anchor_refresh() -> void:
	anchor_refresh_clock = ANCHOR_REFRESH_SECONDS
	pass


## ChatListCache keeps one visible VBox per transcript. Start at the bottom
## of the visible history, skipping hidden sessions and nested Markdown.
func refresh_frame_control() -> void:
	anchor_refresh_clock = 0.0
	frame_control = null
	if not is_instance_valid(transcript) or not transcript.is_visible_in_tree():
		field.clear_layout()
		return
	var clip := chat_clip()
	if not clip.has_area():
		field.clear_layout()
		return
	for list: Node in transcript.get_children():
		if not list is VBoxContainer or not (list as Control).is_visible_in_tree():
			continue
		for index in range(last_row_before(list, clip.end.y), -1, -1):
			var bubble := list.get_child(index) as BubbleContainer
			if bubble == null or not bubble.visible:
				continue
			var rect := bubble.get_global_rect()
			if rect.end.y <= clip.position.y and rect.has_area():
				break
			var visible_rect := rect.intersection(clip)
			if visible_rect.size.x >= 24.0 and visible_rect.size.y >= 12.0:
				var body := ReadingField.text_body(bubble)
				if is_instance_valid(body) and body.is_visible_in_tree() and body.size.y > 0.0 and not clip.intersects(body.get_global_rect()):
					continue
				frame_control = bubble
				var preferred := reading_anchor(visible_rect, size) * size
				field.measure(bubble, body, clip, preferred, minf(size.x, size.y) * LENS_RADIUS)
				return
	field.clear_layout()
	pass


## The common case is the newest row. When scrolled up, a VBox's ordered
## rows let us skip thousands of later entries. Hidden rows have stale positions,
## so fall back to walking the remaining interval if we encounter one.
static func last_row_before(list: VBoxContainer, bottom: float) -> int:
	var low := 0
	var high := list.get_child_count()
	if high == 0:
		return -1
	var last := list.get_child(-1) as Control
	if last == null or last.global_position.y < bottom:
		return high - 1
	while low < high:
		var mid := (low + high) >> 1
		var row := list.get_child(mid) as Control
		if row == null or not row.visible or row.size.y <= 0.0:
			break
		if row.global_position.y < bottom:
			low = mid + 1
		else:
			high = mid
	return high - 1


func chat_clip() -> Rect2:
	var viewport := Rect2(Vector2.ZERO, size)
	var scroll := transcript.get_parent() as Control
	if scroll == null:
		return viewport
	var clip := viewport.intersection(scroll.get_global_rect())
	# AgentChatView reserves the bottom inset for the floating composer.
	if transcript is MarginContainer:
		clip.size.y = maxf(0.0, clip.size.y - transcript.get_theme_constant("margin_bottom"))
	return clip


func update_focus_targets() -> void:
	if size.x <= 0.0 or size.y <= 0.0 or not is_instance_valid(frame_control) or not frame_control.is_visible_in_tree():
		return
	var frame_rect := frame_control.get_global_rect().intersection(chat_clip())
	if not frame_rect.has_area():
		return
	frame_zoom = minf(fit_zoom_for_rect(frame_rect, size), field.zoom_limit)
	target_focus_uv = reading_anchor(frame_rect, size)
	if not field.lines.is_empty():
		var point := field.anchor
		# If the user already zoomed past the automatic fit, retain the first
		# word instead of pulling back as the line grows.
		if zoom > field.zoom_limit:
			var radius := minf(size.x, size.y) * LENS_RADIUS * field.radius_factor
			point.x = minf(point.x, field.lines[0].position.x + radius * ReadingField.CLEAR_DIAMETER * 0.5 / zoom)
		target_focus_uv = (frame_control.global_position + point).clamp(frame_rect.position, frame_rect.end) / size
	pass


## Frame the start of a line even on a wide display. Keep the reading height
## fixed as long as it falls inside the visible part of the reply.
static func reading_anchor(rect: Rect2, viewport: Vector2) -> Vector2:
	if not rect.has_area() or viewport.x <= 0.0 or viewport.y <= 0.0:
		return LENS_CENTER_UV
	var radius := minf(viewport.x, viewport.y) * LENS_RADIUS
	var inset := (rect.size * 0.5).min(Vector2(radius * 0.44, radius * 0.50))
	var point := rect.position + inset
	point.y = clampf(LENS_CENTER_UV.y * viewport.y, point.y, rect.end.y - inset.y)
	return point / viewport


func reset_shot() -> void:
	pose = LensPose.new()
	field = ReadingField.new()
	radius_factor = 1.0
	active_tools.clear()
	tool_light = 0.0
	completion = 0.0
	approach = 0.0
	target_approach = 0.0
	approach_velocity = 0.0
	reasoning_rate = 0.0
	focus_uv = LENS_CENTER_UV
	target_focus_uv = LENS_CENTER_UV
	following = false
	pointer_weight = 0.0
	frame_zoom = MAX_ZOOM
	frame_control = null
	zoom = 1.0
	phase = 0.0
	activity = 0.0
	pulse = 0.0
	engagement = 0.0
	releasing = false
	anchor_refresh_clock = ANCHOR_REFRESH_SECONDS
	apply_shader_state()
	pass


static func zoom_for_approach(amount: float, target_zoom: float) -> float:
	var weight := clampf(amount, 0.0, 1.0)
	var safe_target := clampf(target_zoom, 1.0, MAX_ZOOM)
	return lerpf(1.0, safe_target, weight)


static func fit_zoom_for_rect(rect: Rect2, viewport: Vector2, padding: float = FRAME_PADDING) -> float:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0 or viewport.x <= 0.0 or viewport.y <= 0.0:
		return 1.0
	var inner := clampf(1.0 - 2.0 * padding, 0.2, 1.0)
	var size_uv := rect.size / viewport
	var zoom_x := inner / maxf(size_uv.x, 0.001)
	var zoom_y := inner / maxf(size_uv.y, 0.001)
	var cover := maxf(zoom_x, zoom_y)
	return clampf(maxf(cover, MIN_FRAME_ZOOM), 1.0, MAX_ZOOM)


static func step_focus(current: Vector2, target: Vector2, delta: float, speed: float = FOCUS_SPEED) -> Vector2:
	return current.move_toward(target, maxf(speed, 0.0) * maxf(delta, 0.0))


static func focus_is_traveling(current: Vector2, target: Vector2, arrive_epsilon: float = 0.004) -> bool:
	return current.distance_to(target) > arrive_epsilon


static func scan_step(current_t: float, direction: float, delta: float, one_way_seconds: float) -> Vector2:
	var period := maxf(one_way_seconds, 0.05)
	var signed := 1.0 if direction >= 0.0 else -1.0
	var next_t := clampf(current_t + signed * delta / period, 0.0, 1.0)
	var next_dir := signed
	if next_t >= 1.0:
		next_t = 1.0
		next_dir = -1.0
	elif next_t <= 0.0:
		next_t = 0.0
		next_dir = 1.0
	return Vector2(next_t, next_dir)


static func scan_should_reset(previous_id: int, next_id: int) -> bool:
	return next_id != 0 and next_id != previous_id


static func bubble_focus_uv(rect: Rect2, viewport: Vector2, zoom: float) -> Vector2:
	return scan_focus_uv(rect, viewport, zoom, 0.5)


static func scan_focus_uv(rect: Rect2, viewport: Vector2, zoom: float, amount: float) -> Vector2:
	if viewport.x <= 0.0 or viewport.y <= 0.0:
		return Vector2(0.5, 0.5)
	var left := rect.position.x / viewport.x
	var right := rect.end.x / viewport.x
	var half := 0.5 / maxf(zoom, 1.0)
	var start_x := left + half
	var end_x := right - half
	if end_x < start_x:
		start_x = (left + right) * 0.5
		end_x = start_x
	return Vector2(lerpf(start_x, end_x, clampf(amount, 0.0, 1.0)), rect.get_center().y / viewport.y)


static func view_center_uv(focus: Vector2, lateral: Vector2, zoom: float) -> Vector2:
	return sample_uv(Vector2(0.5, 0.5), focus, lateral, zoom)


static func sample_uv(screen_uv: Vector2, focus: Vector2, lateral: Vector2, zoom: float) -> Vector2:
	return (focus + lateral).lerp(screen_uv, 1.0 / maxf(zoom, 1.0))
