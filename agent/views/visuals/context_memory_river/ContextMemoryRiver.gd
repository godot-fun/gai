class_name ContextMemoryRiver
extends VisualEffect

## A living context map: source material flows into the model, older items recede,
## and generated content leaves through the output channel.

# Curved glyph rendering is relatively expensive, so only this many semantic
# text phrases may be visible at once.
const MAX_ITEMS := 32
const PARTICLE_SPEED := 0.19
const INPUT_TRAVEL_SPEED := 240.0
const INPUT_SPEED_MIN := 0.55
const INPUT_SPEED_MAX := 1.45
const ABSORPTION_DURATION := 0.62
## Characters remain fully visible up to the lens center, then dissolve over this distance.
const TEXT_CENTER_FADE_DISTANCE := 54.0
const INPUT_APPROACH_PROGRESS := 0.72
const INPUT_PROGRESS_SAMPLE := 0.002
const INPUT_MAX_PROGRESS_STEP := 0.025
## Halvings used to fit a progress step to the remaining frame budget at the
## approach/straight-pass boundary, where progress covers very different distances.
const INPUT_STEP_REFINE_PASSES := 8
const TRAIL_SAMPLE_COUNT := 9
const TEXT_TRAIL_SAMPLE_STEP := 12.0
# Sample history by travelled screen distance rather than frame count. This keeps
# curve quality stable across frame rates and bounds memory per item.
const MAX_PATH_HISTORY_POINTS := 128
const MAX_TEXT_PATH_HISTORY_POINTS := 1024
const PATH_HISTORY_STEP := 2.0
# A fixed small count adds depth without scaling draw cost with stream traffic.
const DECORATIVE_MOTE_COUNT := 7
const DECORATIVE_TRAIL_SAMPLES := 8
const DECORATIVE_TRAIL_SAMPLE_STEP := 12.0
const DECORATIVE_SPAWN_INTERVAL := 0.55
const CONTEXT_RING_RADIUS := 36.0
## Outward ripple reach at absorption: short phrases stay tight, long labels push farther.
const ABSORPTION_RIPPLE_SPREAD_MIN := 32.0
const ABSORPTION_RIPPLE_SPREAD_MAX := 256.0
const ABSORPTION_RIPPLE_WIDTH_REF := 200.0
const OUTPUT_SPIRAL_TURNS := 1.28
const OUTPUT_TRAIL_SAMPLES := 48
const OUTPUT_WAKE_SAMPLES := 32
const OUTPUT_ROTATION_SPEED := 0.9
const OUTPUT_OVERSCAN := 50.0
## Short source labels still need enough visual history to read as flowing output.
const OUTPUT_TRAIL_MIN_LENGTH := 120.0
const END_INPUT_SECONDS := 0.55
const END_OUTPUT_SECONDS := 0.65
const END_LENS_SECONDS := 0.78
const END_TIMEOUT_MSEC := 4000
const SHADER_PATH := "res://agent/views/visuals/context_memory_river/ContextMemoryRiverLens.gdshader"
const RING_RADIUS_CLOSE := 30.0
const LENS_REFERENCE_SIZE := Vector2(1000.0, 600.0)

enum StreamType { USER, SYSTEM, HISTORY, FILE, TOOL, WEB, THINKING, ERROR }


class StreamItem extends RefCounted:
	# Event identity remains fixed during flight.
	var stream_type: StreamType
	var label: String
	var progress: float = 0.0
	var speed: float
	var source_y_ratio: float
	var curve_direction: float
	var pulse: float = 1.0
	# These arrays share indices. Points are oldest -> newest and distances are
	# monotonically increasing; batch slice trim keeps cumulative distances valid.
	var path_history := PackedVector2Array()
	var path_distances := PackedFloat32Array()
	# Font metrics are immutable for an item and expensive enough to cache once.
	var glyph_advances := PackedFloat32Array()
	var label_width: float = 0.0
	## Resolved from its source entry or stream type at spawn, then fixed for this packet's life.
	var stroke_color: Color = Color.WHITE
	var absorption_triggered: bool = false
	## Cached for [method input_travel_distance] while [member ContextMemoryRiver.is_ending]; -1 until measured.
	var cached_input_path_length: float = -1.0


class AbsorptionEffect extends RefCounted:
	# Lightweight snapshot detached from an item after it reaches the context ring.
	var age: float = 0.0
	var color: Color
	var source_width: float


class OutputMote extends RefCounted:
	var progress: float = 0.0
	var speed: float
	var phase_offset: float
	var trail_length: float
	var color: Color = Color.WHITE


var items: Array[StreamItem] = []
var absorption_effects: Array[AbsorptionEffect] = []
var decorative_motes: Array[StreamItem] = []
var output_motes: Array[OutputMote] = []
var output_wake := PackedFloat32Array()
var output_density := 0.0
var elapsed: float = 0.0
var spawn_index: int = 0
var decorative_spawn_index: int = 0
var decorative_spawn_timer: float = 0.0
var output_spawn_index: int = 0
var usage_ratio: float = 0.0
var output_activity: float = 0.0
var is_ending: bool = false
var intake_strength := 1.0
var intake_charge := 0.0
var run_id := 0
var lens_closing: bool = false
var lens_close_progress: float = 0.0
var lens_field: ColorRect
var lens_material: ShaderMaterial
var halo := GradientTexture2D.new()
var packet_material := ShaderMaterial.new()


func _ready() -> void:
	super._ready()
	halo.gradient = Gradient.new()
	halo.gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.48, 1.0])
	halo.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.56), Color(Color.WHITE, 0.13), Color(Color.WHITE, 0.0)])
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1.0, 0.5)
	lens_field = ColorRect.new()
	lens_field.visible = false
	lens_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lens_field.show_behind_parent = true
	lens_material = ShaderMaterial.new()
	lens_field.material = lens_material
	add_child(lens_field)
	var loaded_shader: Shader = await ResourceHelper.async_load(SHADER_PATH)
	if loaded_shader == null or not is_instance_valid(lens_material):
		return
	lens_material.shader = loaded_shader
	packet_material.shader = loaded_shader
	packet_material.set_shader_parameter("draw_packets", true)
	material = packet_material
	lens_material.set_shader_parameter("ring_radius", CONTEXT_RING_RADIUS)
	lens_material.set_shader_parameter("spiral_sweep", TAU * OUTPUT_SPIRAL_TURNS)
	lens_material.set_shader_parameter("ring_radius_close", RING_RADIUS_CLOSE)
	sync_lens_shader(size * 0.5)
	lens_field.visible = true
	pass


func fade_in_seconds() -> float:
	return 0.35


func fade_out_seconds() -> float:
	return 0.45


func on_agent_start(_session_id: int) -> void:
	run_id += 1
	is_ending = false
	lens_closing = false
	lens_close_progress = 0.0
	queue_redraw()
	pass


func on_agent_end(_session_id: int, _error_message: String) -> void:
	# Stop admitting new work, then let the existing visual story finish in order:
	# intake -> absorption -> output -> lens close.
	is_ending = true
	output_activity = 1.0
	if not is_inside_tree():
		return
	# A queued run can reuse this overlay while the previous close is suspended.
	var ending_run := run_id
	var deadline := Time.get_ticks_msec() + END_TIMEOUT_MSEC
	while not visual_flow_is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if ending_run != run_id:
			return
	lens_closing = true
	while ending_run == run_id and lens_close_progress < 1.0:
		await get_tree().process_frame
	pass


func on_turn_end(_session_id: int) -> void:
	output_activity = maxf(output_activity, 0.6)
	pass


func on_chat_entry_add(_session_id: int, entry: ChatEntry) -> void:
	var stream_type := stream_type_for_entry(entry)
	if stream_type < 0:
		return
	# Streamed thinking and agent entries grow after this signal. Their complete
	# sentences are consumed from the transcript by ChatEntryCursor instead.
	if entry.kind == ChatEntry.KIND_THINKING or entry.kind == ChatEntry.KIND_AGENT:
		return
	# Source events need immediate feedback, but their detailed bodies would make
	# the intake river noisy. The type label keeps the event recognizable.
	var label := label_for_type(stream_type as StreamType)
	if entry.kind in [ChatEntry.KIND_RESULT, ChatEntry.KIND_WEB_RESULT, ChatEntry.KIND_COMPUTER_RESULT]:
		label = I18n.t("agent.visuals.result")
	elif stream_type in [StreamType.FILE, StreamType.WEB, StreamType.TOOL]:
		label = ToolVisualDisplay.localized_name(entry.title, label)
	add_item(stream_type as StreamType, label, entry)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.strip_edges().is_empty():
		return
	if stream_kind != OpenAiClient.STREAM_KIND_REASONING:
		output_activity = 1.0
	pass


func on_message_complete(session_id: int, _usage: OpenAiUsage) -> void:
	# The event's own usage may be missing or stale (a compaction rewrites the context without a
	# response), so the session's ratio is the one measure of context pressure in the app.
	var session := AgentSessionStore.load_session(session_id)
	usage_ratio = session.get_usage_ratio() if session != null else 0.0
	# Production streams can deliver several complete sentences between rendered
	# frames, then end immediately. Drain this session before session_stop removes
	# its cursor; the preview's artificial chunk delays otherwise hide the backlog.
	consume_session_transcript_sentences(session_id)
	queue_redraw()
	pass


## File tools have no start chat entry; other tools are drawn from [method on_chat_entry_add] only.
func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if not ToolHelper.is_file_tool(tool_name):
		return
	add_item(stream_type_for_tool_name(tool_name), ToolVisualDisplay.upper_name(tool_name))
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		output_activity = maxf(output_activity, 0.35)
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	elapsed += delta
	intake_strength = move_toward(intake_strength, 0.0 if is_ending else 1.0, delta / END_INPUT_SECONDS)
	output_activity = move_toward(output_activity, 0.0, delta * 0.65)
	if lens_closing:
		lens_close_progress = minf(lens_close_progress + delta / END_LENS_SECONDS, 1.0)
	var center := size * 0.5
	consume_transcript_sentences()
	# Keep a short afterglow when the head crosses into the lens.
	intake_charge = move_toward(intake_charge, 0.0, delta * 4.5)
	for index in range(items.size() - 1, -1, -1):
		var item := items[index]
		if advance_semantic_item(item, delta, center):
			items.remove_at(index)
	for index in range(absorption_effects.size() - 1, -1, -1):
		var effect := absorption_effects[index]
		effect.age += delta
		if effect.age >= ABSORPTION_DURATION:
			absorption_effects.remove_at(index)
	update_decorative_motes(delta, center)
	update_output_motes(delta)
	update_output_wake(center)
	sync_lens_shader(center)
	queue_redraw()
	pass


## Returns true only after the complete phrase has passed through the fade zone.
func advance_semantic_item(item: StreamItem, delta: float, center: Vector2) -> bool:
	var previous_position := item_position(item.progress, item, center)
	var next_progress := advance_input_progress(item, center, input_travel_distance(item, delta, center))
	var next_position := item_position(next_progress, item, center)
	# Track the actual approach without displacing the cached text path.
	if next_position.x < center.x:
		var distance := next_position.distance_to(center)
		intake_charge = maxf(intake_charge, 1.0 - smoothstep(0.0, lens_radius() * 2.8, distance))
	if not item.absorption_triggered and previous_position.x < center.x and next_position.x >= center.x:
		item.absorption_triggered = true
		add_absorption_effect(item)
	if next_progress >= 1.0:
		return true
	item.progress = next_progress
	item.pulse = move_toward(item.pulse, 0.0, delta)
	cache_item_path(item, center)
	return false


func input_travel_distance(item: StreamItem, delta: float, center: Vector2) -> float:
	var distance := delta * INPUT_TRAVEL_SPEED * item.speed
	if is_ending:
		if item.cached_input_path_length < 0.0:
			item.cached_input_path_length = input_path_length(item, center)
		distance = maxf(distance, item.cached_input_path_length * delta / END_INPUT_SECONDS)
	return distance


## Decorative motes follow the same distance-based motion as semantic items.
## Staggered creation guarantees they enter through the left edge instead of
## appearing halfway along a time-looped path when the visual becomes visible.
func update_decorative_motes(delta: float, center: Vector2) -> void:
	decorative_spawn_timer -= delta
	if not is_ending and decorative_motes.size() < DECORATIVE_MOTE_COUNT and decorative_spawn_timer <= 0.0:
		spawn_decorative_mote()
		decorative_spawn_timer = DECORATIVE_SPAWN_INTERVAL
	for index in range(decorative_motes.size() - 1, -1, -1):
		var mote := decorative_motes[index]
		mote.progress = advance_input_progress(mote, center, input_travel_distance(mote, delta, center))
		var pos := item_position(mote.progress, mote, center)
		cache_item_path(mote, center)
		if pos.x >= center.x:
			add_absorption_effect(mote, false)
			decorative_motes.remove_at(index)
	pass


func spawn_decorative_mote() -> void:
	var mote := StreamItem.new()
	mote.stream_type = decorative_spawn_index % 6 as StreamType
	mote.speed = randf_range(INPUT_SPEED_MIN, INPUT_SPEED_MAX)
	mote.source_y_ratio = 0.06 + fmod(float(decorative_spawn_index) * 0.61803398875 + 0.31, 1.0) * 0.88
	mote.curve_direction = -1.0 if decorative_spawn_index % 2 == 0 else 1.0
	mote.stroke_color = color_for_type(mote.stream_type)
	decorative_motes.append(mote)
	decorative_spawn_index += 1
	pass


func spawn_output_mote(source_width: float = OUTPUT_TRAIL_MIN_LENGTH, source_speed: float = 1.0, color: Color = Color.WHITE) -> void:
	var mote := OutputMote.new()
	mote.speed = source_speed
	mote.phase_offset = float(output_spawn_index % 6) * TAU / 6.0
	mote.trail_length = output_trail_length(source_width, size * 0.5)
	mote.color = color
	output_motes.append(mote)
	output_spawn_index += 1
	output_activity = 1.0
	pass


func update_output_motes(delta: float) -> void:
	for index in range(output_motes.size() - 1, -1, -1):
		var mote := output_motes[index]
		var progress_step := delta * PARTICLE_SPEED * mote.speed
		if is_ending:
			progress_step = maxf(progress_step, delta / END_OUTPUT_SECONDS)
		mote.progress += progress_step
		if mote.progress >= 1.0:
			output_motes.remove_at(index)
	pass


## Project packets onto a shared brightness profile. Overlapping wakes take
## the brighter value to bound light levels and keep the ribbon count fixed.
func update_output_wake(center: Vector2) -> void:
	output_density = 0.0
	if output_motes.is_empty():
		output_wake.clear()
		return
	output_wake.resize(OUTPUT_WAKE_SAMPLES)
	output_wake.fill(0.0)
	var length_px := output_channel_length(center)
	var footprint := maxf(OUTPUT_TRAIL_MIN_LENGTH / length_px, 0.15)
	for mote in output_motes:
		var head := mote.progress
		var intensity := smoothstep(0.0, 0.09, head) * (1.0 - smoothstep(0.76, 1.0, head))
		# Fade each contribution before a mote enters or leaves the list.
		output_density += intensity * footprint
		var reach := 0.68 + minf(mote.trail_length / length_px, 0.4)
		for i in OUTPUT_WAKE_SAMPLES:
			var u := float(i) / float(OUTPUT_WAKE_SAMPLES - 1)
			if u > head + 0.20:
				break
			var wake := smoothstep(head - reach, head - 0.24, u) * (1.0 - smoothstep(head, head + 0.20, u))
			output_wake[i] = maxf(output_wake[i], intensity * wake)
	pass


## Captures the minimum packet state needed by the short-lived intake animation.
## Keeping this separate from items prevents an absorbed packet from being drawn twice.
func add_absorption_effect(item: StreamItem, releases_output: bool = true) -> void:
	var effect := AbsorptionEffect.new()
	effect.color = item.stroke_color
	effect.source_width = item.label_width
	absorption_effects.append(effect)
	if releases_output:
		var output_color := ChatEntryCursor.color_for_entry_kind(ChatEntry.KIND_AGENT)
		spawn_output_mote(item.label_width, item.speed, output_color)
	pass


func add_item(stream_type: StreamType, label: String, entry: ChatEntry = null) -> void:
	if is_ending:
		return
	# Never evict a packet that is visibly in transit. At saturation, wait for an
	# existing packet to reach its destination before admitting another one.
	if items.size() >= MAX_ITEMS:
		return
	# A golden-ratio sequence distributes arrivals across the full height without
	# random state, obvious repetition, or dependence on the current item count.
	var source_y_ratio := 0.06 + fmod(float(spawn_index) * 0.61803398875 + 0.17, 1.0) * 0.88
	var curve_direction := -1.0 if spawn_index % 2 == 0 else 1.0
	var item := StreamItem.new()
	item.stream_type = stream_type
	item.label = label
	item.speed = randf_range(INPUT_SPEED_MIN, INPUT_SPEED_MAX)
	item.source_y_ratio = source_y_ratio
	item.curve_direction = curve_direction
	cache_text_metrics(item)
	item.stroke_color = ChatEntryCursor.color_for_entry_kind(entry.kind) if entry != null else color_for_type(item.stream_type)
	items.append(item)
	spawn_index += 1
	queue_redraw()
	pass


func visual_flow_is_empty() -> bool:
	return items.is_empty() and decorative_motes.is_empty() and absorption_effects.is_empty() and output_motes.is_empty()


## Uses the shared transcript cursor so sentence boundaries match MatrixRain and
## Jarvis. Incomplete reasoning stays in its ChatEntry until it becomes complete.
func consume_transcript_sentences() -> void:
	if is_ending:
		return
	while true:
		var sentence := ChatEntryCursor.take_next_sentence()
		if sentence.is_empty():
			return
		consume_transcript_sentence(sentence)
	pass


func consume_session_transcript_sentences(session_id: int) -> void:
	if is_ending:
		return
	while true:
		var sentence := ChatEntryCursor.take_next_sentence_from_session(session_id)
		if sentence.is_empty():
			return
		consume_transcript_sentence(sentence)
	pass


func consume_transcript_sentence(sentence: ChatEntryCursor.ChatEntrySentence) -> void:
	if sentence.entry == null:
		return
	if sentence.entry.kind == ChatEntry.KIND_THINKING:
		add_item(StreamType.THINKING, sentence.text, sentence.entry)
	pass


func _draw() -> void:
	if size.x < 320.0 or size.y < 220.0:
		return
	var center := size * 0.5
	draw_decorative_motes(center)
	draw_absorption_ripples(center)
	draw_output(center)
	for item: StreamItem in items:
		draw_item(item, center)
	pass


## Ambient comets share the intake path but never release an answer.
func draw_decorative_motes(center: Vector2) -> void:
	for mote: StreamItem in decorative_motes:
		var progress := mote.progress
		var alpha := smoothstep(0.0, 0.08, progress)
		var color := mote.stroke_color
		var trail := PackedVector2Array()
		var pos := item_position(progress, mote, center)
		if mote.path_history.size() >= 2:
			var current_distance := cached_current_distance(mote, pos)
			for sample in range(DECORATIVE_TRAIL_SAMPLES, -1, -1):
				trail.append(cached_point_at_distance(mote, pos, current_distance, float(sample) * DECORATIVE_TRAIL_SAMPLE_STEP))
		else:
			trail.append(pos)
		var radius := 1.45 + float(mote.stream_type % 3) * 0.46
		draw_comet(trail, color, alpha * 0.8, radius)
	pass


## Keep the head sharp and let the tail dissipate continuously along its path.
func draw_comet(points: PackedVector2Array, tint: Color, alpha: float, radius: float) -> void:
	if alpha <= 0.001:
		return
	var pos := points[-1]
	var color := luminous_color(tint)
	var shades := PackedColorArray()
	var bloom := PackedColorArray()
	var ink := alpha * VisualColor.ink_alpha()
	var segments := float(maxi(points.size() - 1, 1))
	for i in points.size():
		var fraction := float(i) / segments
		var strength := ink * fraction * (0.4 + 0.6 * fraction)
		shades.append(Color(color, minf(strength * 0.78, 1.0)))
		bloom.append(Color(tint, strength * 0.11))
	if points.size() > 1:
		draw_polyline_colors(points, bloom, radius * 2.5, true)
		draw_polyline_colors(points, shades, maxf(radius * 0.58, 1.0), true)
	var extent := Vector2.ONE * radius * 6.0
	draw_texture_rect(halo, Rect2(pos - extent, extent * 2.0), false, VisualColor.stroke(color, alpha * 0.66))
	draw_circle(pos, radius, VisualColor.stroke(color, alpha), true, -1.0, true)
	if ThemeColor.is_dark_theme():
		draw_circle(pos, radius * 0.62, Color(Color.WHITE, alpha), true, -1.0, true)
	pass


static func luminous_color(color: Color) -> Color:
	if not ThemeColor.is_dark_theme():
		return color
	var bright := color
	bright.v = 1.0
	return bright.lightened(0.23)


## Each absorbed phrase lights two opposing arcs on its expanding wavefront.
func draw_absorption_ripples(center: Vector2) -> void:
	for effect: AbsorptionEffect in absorption_effects:
		var ripple_phase := effect.age / (ABSORPTION_DURATION * 0.82)
		if ripple_phase >= 1.0:
			continue
		var easing := smoothstep(0.0, 1.0, ripple_phase)
		var spread := absorption_ripple_spread(effect.source_width)
		var radius := lens_radius() + 2.0 + spread * easing
		var fade := (1.0 - ripple_phase) * (1.0 - ripple_phase)
		var stroke := absorption_ripple_stroke_color(effect.color, spread, fade)
		draw_arc(center, radius, 0.0, TAU, 96, stroke, 1.25, true)
		if effect.source_width > 0.0:
			var shimmer := Color(luminous_color(stroke), stroke.a * 1.65)
			var sweep := PI * (0.11 + easing * 0.3)
			var angle := -0.8 + easing * PI + effect.color.h * TAU
			for i in 2:
				draw_arc(center, radius, angle, angle + sweep, 24, shimmer, 1.6, true)
				angle += PI
	pass


func draw_item(item: StreamItem, center: Vector2) -> void:
	var progress := item.progress
	var pos := item_position(progress, item, center)
	var color := luminous_color(item.stroke_color)
	# Incoming sources are semantic, so lay their real labels glyph-by-glyph on
	# the cached path instead of drawing a rigid horizontal label.
	var arrival_alpha := smoothstep(0.0, 0.04, progress)
	var text_alpha := arrival_alpha * (0.86 + item.pulse * 0.12)
	if pos.x < center.x and item.path_history.size() >= 2:
		var tangent := (pos - item.path_history[-2]).normalized()
		draw_packet_tip(pos + tangent * 4.0, center, color, arrival_alpha)
	draw_text_on_path(item, pos, item.label, VisualColor.stroke(color, text_alpha), VisualColor.stroke(color, arrival_alpha * 0.31), center.x)
	pass


## A bead marks the leading edge, brightening as it enters the aperture.
## Its glow follows the sampled path and never offsets the glyphs.
func draw_packet_tip(pos: Vector2, center: Vector2, color: Color, alpha: float) -> void:
	var radius := lens_radius()
	var distance := pos.distance_to(center)
	var charge := 1.0 - smoothstep(radius, 3.5 * radius, distance)
	var fade := alpha * smoothstep(0.0, radius, distance)
	var extent := Vector2.ONE * lerpf(7.0, 16.0, charge)
	draw_texture_rect(halo, Rect2(pos - extent, extent * 2.0), false, VisualColor.stroke(color, fade * (0.34 + charge * 0.38)))
	draw_circle(pos, 1.25 + charge * 0.62, VisualColor.stroke(color, fade), true, -1.0, true)
	if ThemeColor.is_dark_theme():
		draw_circle(pos, 0.82, Color(Color.WHITE, fade), true, -1.0, true)
	pass


## Glyphs and trails stay on their own cached curve even at crossings. The newest point
## is the right edge of the label. Characters are placed in reverse order so the
## phrase still reads left-to-right, and the tail continues behind its first glyph.
func draw_text_on_path(item: StreamItem, current: Vector2, text: String, color: Color, tail_color: Color, center_x: float) -> void:
	var font := Fonts.medium()
	var font_size := Typography.label_large
	if item.path_history.size() < 2:
		return
	var current_distance := cached_current_distance(item, current)
	var distance_from_head := 2.0
	var ascent := font.get_ascent(font_size)
	var descent := font.get_descent(font_size)
	var baseline_offset := (ascent - descent) * 0.5
	var rim := lens_radius() * 1.8
	var background := Colors.app_background
	var ahead_on_path := current
	for index in range(text.length() - 1, -1, -1):
		var advance := item.glyph_advances[index]
		distance_from_head += advance * 0.5
		var glyph_position := cached_point_at_distance(item, current, current_distance, distance_from_head)
		var tangent := ahead_on_path - glyph_position
		if tangent.length_squared() < 0.01:
			tangent = Vector2.RIGHT
		var base_rotation := clampf(tangent.angle(), -0.72, 0.72)
		ahead_on_path = glyph_position
		var glyph_color := color
		glyph_color.a *= center_fade_alpha(glyph_position.x, center_x)
		if glyph_position.x < -advance:
			break
		if glyph_color.a <= 0.001:
			distance_from_head += advance * 0.5
			continue
		draw_set_transform(glyph_position, base_rotation)
		var origin := Vector2(-advance * 0.5, baseline_offset)
		var rim_fade := 1.0 - smoothstep(rim, rim + font_size * 3.0, absf(glyph_position.x - center_x))
		if rim_fade > 0.0:
			draw_string_outline(font, origin, text[index], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 2, Color(background, glyph_color.a * rim_fade * 0.68))
		draw_string(font, origin, text[index], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, glyph_color)
		distance_from_head += advance * 0.5
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Continue along the same cached path so the tail meets the first glyph without
	# a visible kink or a separately invented curve.
	if ahead_on_path.x < 0.0:
		return
	var tail_start_distance := distance_from_head + 5.0
	var tail_points := PackedVector2Array()
	for sample in range(TRAIL_SAMPLE_COUNT + 1):
		var sample_distance := tail_start_distance + float(TRAIL_SAMPLE_COUNT - sample) * TEXT_TRAIL_SAMPLE_STEP
		tail_points.append(cached_point_at_distance(item, current, current_distance, sample_distance))
	var tail_shades := PackedColorArray()
	for i in tail_points.size():
		var strength := float(i) / float(TRAIL_SAMPLE_COUNT) * center_fade_alpha(tail_points[i].x, center_x)
		tail_shades.append(Color(tail_color, tail_color.a * strength))
	draw_polyline_colors(tail_points, tail_shades, 1.0, true)
	pass


static func center_fade_alpha(x: float, center_x: float) -> float:
	return 1.0 - smoothstep(center_x, center_x + TEXT_CENTER_FADE_DISTANCE, x)


func cache_text_metrics(item: StreamItem) -> void:
	var font := Fonts.medium()
	var font_size := Typography.label_large
	item.glyph_advances.clear()
	item.label_width = 0.0
	for glyph: String in item.label:
		var advance := maxf(font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, 4.0)
		item.glyph_advances.append(advance)
		item.label_width += advance
	pass


## Records only newly travelled points. Rendering can then reuse the actual path
## instead of resampling the complete Bézier curve for every glyph every frame.
## path_history and path_distances must always be appended and trimmed together.
func cache_item_path(item: StreamItem, center: Vector2) -> void:
	var pos := item_position(item.progress, item, center)
	if not item.path_history.is_empty() and item.path_history[item.path_history.size() - 1].distance_to(pos) < PATH_HISTORY_STEP:
		return
	var path_distance := 0.0
	if not item.path_history.is_empty():
		path_distance = item.path_distances[item.path_distances.size() - 1] + item.path_history[item.path_history.size() - 1].distance_to(pos)
	item.path_history.append(pos)
	item.path_distances.append(path_distance)
	var text_point_count := ceili((item.label_width + TEXT_CENTER_FADE_DISTANCE + 48.0) / PATH_HISTORY_STEP)
	var history_limit := mini(maxi(MAX_PATH_HISTORY_POINTS, text_point_count), MAX_TEXT_PATH_HISTORY_POINTS)
	var history_size := item.path_history.size()
	if history_size > history_limit:
		var drop := history_size - history_limit
		item.path_history = item.path_history.slice(drop, history_size)
		item.path_distances = item.path_distances.slice(drop, history_size)
	pass


static func cached_current_distance(item: StreamItem, current: Vector2) -> float:
	var last_index := item.path_history.size() - 1
	return item.path_distances[last_index] + item.path_history[last_index].distance_to(current)


## Finds a point behind the moving head by binary-searching cached cumulative
## distances. distance_from_head grows toward older points. This avoids repeated
## linear scans and allocating a reversed path during every redraw.
static func cached_point_at_distance(item: StreamItem, current: Vector2, current_distance: float, distance_from_head: float) -> Vector2:
	var target := current_distance - distance_from_head
	var last_index := item.path_history.size() - 1
	if target >= item.path_distances[last_index]:
		# Between the newest cached point and the current unsampled head.
		var segment_length := current_distance - item.path_distances[last_index]
		return item.path_history[last_index].lerp(current, (target - item.path_distances[last_index]) / maxf(segment_length, 0.001))
	if target <= item.path_distances[0]:
		# A new phrase can be wider than its recorded history. Extend the oldest
		# tangent so its early characters remain spaced rather than stacking.
		var oldest := item.path_history[0]
		var tangent := (oldest - item.path_history[1]).normalized()
		return oldest + tangent * (item.path_distances[0] - target)
	var low := 0
	var high := last_index
	# Locate the adjacent cached distances enclosing the requested target.
	while low + 1 < high:
		var middle := (low + high) / 2
		if item.path_distances[middle] <= target:
			low = middle
		else:
			high = middle
	var span := item.path_distances[high] - item.path_distances[low]
	return item.path_history[low].lerp(item.path_history[high], (target - item.path_distances[low]) / maxf(span, 0.001))


## S-curve from the left edge into the lens center, then straight through until
## the final glyph finishes its spatial fade.
func item_position(progress: float, item: StreamItem, center: Vector2) -> Vector2:
	var source_y := item.source_y_ratio * size.y
	var lane_offset := source_y - center.y
	var curve_direction := item.curve_direction
	var input_start := Vector2(-50.0, center.y + lane_offset)
	if progress >= INPUT_APPROACH_PROGRESS:
		var through_progress := inverse_lerp(INPUT_APPROACH_PROGRESS, 1.0, progress)
		var exit := center + Vector2(item.label_width + TEXT_CENTER_FADE_DISTANCE + 8.0, 0.0)
		return center.lerp(exit, through_progress)
	var approach_progress := progress / INPUT_APPROACH_PROGRESS
	var approach_eased := smoothstep(0.0, 1.0, approach_progress)
	var pull := smoothstep(0.56, 1.0, approach_eased)
	var bend := minf(size.y * 0.13, center.x * 0.16)
	var drift := sin(approach_progress * TAU * 1.25 + item.source_y_ratio * 9.0) * bend * 0.26 * (1.0 - pull)
	var control_a := Vector2(center.x * 0.2, center.y + lane_offset * 0.94 + curve_direction * bend)
	# End tangent aims right so the approach meets the through segment without a kink.
	var control_b := Vector2(lerpf(center.x * 0.68, center.x - 44.0, pull), lerpf(center.y + lane_offset * 0.64 - curve_direction * bend * 0.46, center.y, pull))
	var pos := cubic_bezier(input_start, control_a, control_b, center, approach_eased)
	pos.y += drift
	return pos


## Advances by screen distance rather than raw Bezier time, keeping the visible
## speed stable across the curved approach and the straight pass through the lens.
func advance_input_progress(item: StreamItem, center: Vector2, travel_distance: float) -> float:
	var progress := item.progress
	var remaining := maxf(travel_distance, 0.0)
	var pos := item_position(progress, item, center)
	while remaining > 0.001 and progress < 1.0:
		var probe := minf(progress + INPUT_PROGRESS_SAMPLE, 1.0)
		var probe_position := item_position(probe, item, center)
		var pixels_per_progress := pos.distance_to(probe_position) / maxf(probe - progress, 0.0001)
		var progress_step := minf(remaining / maxf(pixels_per_progress, 0.001), INPUT_MAX_PROGRESS_STEP)
		progress_step = minf(progress_step, 1.0 - progress)
		var next_progress := progress + progress_step
		var next_position := probe_position if is_equal_approx(next_progress, probe) else item_position(next_progress, item, center)
		if pos.distance_to(next_position) > remaining:
			# The straight pass covers far more screen distance per unit of progress
			# than the approach, so a step estimated on the approach side would fling
			# a wide phrase across the lens in a single frame. Fit the step to what is
			# left of the frame budget instead of trusting the local estimate.
			next_progress = fit_progress_to_distance(item, center, progress, pos, next_progress, remaining)
			next_position = item_position(next_progress, item, center)
		progress = next_progress
		remaining -= maxf(pos.distance_to(next_position), 0.001)
		pos = next_position
	return progress


## Narrows [param high_progress] down to the farthest progress whose position stays
## within [param budget] pixels of [param position]. Travel along the path grows
## monotonically with progress, so a fixed number of halvings converges.
func fit_progress_to_distance(item: StreamItem, center: Vector2, low_progress: float, pos: Vector2, high_progress: float, budget: float) -> float:
	var low := low_progress
	var high := high_progress
	for _pass in range(INPUT_STEP_REFINE_PASSES):
		var middle := (low + high) * 0.5
		if pos.distance_to(item_position(middle, item, center)) <= budget:
			low = middle
		else:
			high = middle
	return low


func input_path_length(item: StreamItem, center: Vector2) -> float:
	var length := 0.0
	var previous := item_position(0.0, item, center)
	for index in range(1, 41):
		var point := item_position(float(index) / 40.0, item, center)
		length += previous.distance_to(point)
		previous = point
	return length


static func cubic_bezier(start: Vector2, control_a: Vector2, control_b: Vector2, end: Vector2, progress: float) -> Vector2:
	var inverse := 1.0 - progress
	return inverse * inverse * inverse * start + 3.0 * inverse * inverse * progress * control_a + 3.0 * inverse * progress * progress * control_b + progress * progress * progress * end


## The aperture, emitted particles and ripples share the same physical rim.
func lens_radius() -> float:
	var ratio := size / LENS_REFERENCE_SIZE
	return CONTEXT_RING_RADIUS * clampf(minf(ratio.x, ratio.y), 0.82, 1.65)


func sync_lens_shader(center: Vector2) -> void:
	if lens_material == null or lens_material.shader == null:
		return
	var accent := ThemeColor.accent_theme_color()
	var ratio := usage_ratio
	var pulse_color := Colors.error if ratio >= 0.9 else (Colors.warning if ratio >= 0.72 else accent)
	var hue_direction := 1.0 if accent.h < 0.58 else -1.0
	var impact := 0.0
	var impact_color := accent
	var discharge := 0.0
	for effect in absorption_effects:
		var phase := effect.age / ABSORPTION_DURATION
		var weight := smoothstep(0.0, 0.12, phase) * (1.0 - phase) * (1.0 - phase)
		if effect.source_width <= 0.0:
			weight *= 0.25
		else:
			# A delayed highlight exits the glass just as the new comet appears.
			discharge = maxf(discharge, smoothstep(0.0, 0.28, phase) * (1.0 - smoothstep(0.28, 1.0, phase)))
		if weight > impact:
			impact = weight
			impact_color = effect.color
	lens_material.set_shader_parameter("lens_scale", lens_radius() / CONTEXT_RING_RADIUS)
	lens_material.set_shader_parameter("charge", intake_charge)
	lens_material.set_shader_parameter("discharge", discharge)
	lens_material.set_shader_parameter("intake_strength", intake_strength)
	var show_output := not output_wake.is_empty() and size.x >= 320.0 and size.y >= 220.0
	lens_material.set_shader_parameter("output_active", show_output)
	if show_output:
		lens_material.set_shader_parameter("output_wake", output_wake)
		lens_material.set_shader_parameter("spiral_length", output_channel_length(center))
		lens_material.set_shader_parameter("spiral_radius", output_spiral_radius(center))
		lens_material.set_shader_parameter("spiral_rotation", elapsed * OUTPUT_ROTATION_SPEED)
	lens_material.set_shader_parameter("impact", impact)
	lens_material.set_shader_parameter("impact_color", luminous_color(impact_color))
	lens_material.set_shader_parameter("elapsed", elapsed)
	lens_material.set_shader_parameter("current_color", VisualColor.appearance_color(accent, hue_direction * 0.05))
	lens_material.set_shader_parameter("glint_color", VisualColor.appearance_color(Colors.warning))
	lens_material.set_shader_parameter("deep_color", VisualColor.appearance_color(accent, hue_direction * 0.24, 0.65))
	lens_material.set_shader_parameter("lens_center_px", center)
	lens_material.set_shader_parameter("viewport_size", size)
	lens_material.set_shader_parameter("lens_close", lens_close_progress)
	lens_material.set_shader_parameter("context_usage", ratio)
	lens_material.set_shader_parameter("flow_activity", maxf(output_activity, minf(float(items.size()) / 6.0, 1.0)))
	var light_theme := 0.0 if ThemeColor.is_dark_theme() else 1.0
	lens_material.set_shader_parameter("light_theme", light_theme)
	packet_material.set_shader_parameter("light_theme", light_theme)
	lens_material.set_shader_parameter("pulse_color", VisualColor.appearance_color(pulse_color))
	pass


static func absorption_ripple_spread(source_width: float) -> float:
	var width_factor := smoothstep(0.0, ABSORPTION_RIPPLE_WIDTH_REF, maxf(source_width, 0.0))
	return lerpf(ABSORPTION_RIPPLE_SPREAD_MIN, ABSORPTION_RIPPLE_SPREAD_MAX, width_factor)


## Spread maps to stroke strength while hue stays on the stream type color.
static func absorption_ripple_stroke_color(type_color: Color, spread: float, fade: float) -> Color:
	var spread_weight := clampf(inverse_lerp(ABSORPTION_RIPPLE_SPREAD_MIN, ABSORPTION_RIPPLE_SPREAD_MAX, spread), 0.0, 1.0)
	var stroke_alpha := fade * lerpf(0.14, 0.30, spread_weight)
	var rgb := type_color
	if type_color.s > 0.04:
		rgb = Color.from_hsv(type_color.h, lerpf(type_color.s * 0.5, type_color.s, spread_weight), lerpf(type_color.v * 0.85, minf(type_color.v * 1.05, 1.0), spread_weight))
	else:
		rgb = type_color.lightened(lerpf(0.22, 0.0, spread_weight))
	return VisualColor.stroke(rgb, stroke_alpha)


## The shader draws the shared braided wake. Each absorbed phrase gets one comet head.
func draw_output(center: Vector2) -> void:
	if output_motes.is_empty():
		return
	var length_px := output_channel_length(center)
	# Keep individual heads visible while reducing overlapping tails in a burst.
	var detail := 1.0 - smoothstep(2.5, 8.0, output_density)
	var secondary := 1.0 - smoothstep(2.8, 4.5, output_density)
	var aperture := lens_radius()
	var start := center + Vector2(aperture, 0.0)
	var amplitude := output_spiral_radius(center)
	var ink := VisualColor.ink_alpha()
	var alpha := (0.78 + output_activity * 0.22) * lerpf(0.69, 1.0, detail)
	var accent := ThemeColor.accent_theme_color()
	var reflected := VisualColor.appearance_color(accent, 0.2 if accent.h < 0.58 else -0.2, 0.65)
	for mote: OutputMote in output_motes:
		var progress := mote.progress
		var travelled_distance := progress * length_px
		var edge_distance := length_px - OUTPUT_OVERSCAN - travelled_distance
		var particle_fade := smoothstep(0.0, aperture, travelled_distance) * smoothstep(-12.0, length_px * 0.11, edge_distance)
		if particle_fade <= 0.001:
			continue
		var base_phase := mote.phase_offset - elapsed * OUTPUT_ROTATION_SPEED
		var depth := cos(progress * TAU * OUTPUT_SPIRAL_TURNS + base_phase) * 0.5 + 0.5
		# Frame the bright source-length trace with a longer, much fainter wake.
		var trail_progress := minf(progress, mote.trail_length / length_px * lerpf(0.66, 1.0, detail))
		var tint := mote.color.lerp(reflected, (1.0 - depth) * 0.54)
		var intensity := alpha * particle_fade * lerpf(0.78, 1.0, depth)
		var glint := luminous_color(tint)
		# Keep knot spacing tied to the visible arc, even on the first short stroke.
		var tail_points := PackedVector2Array()
		var segments := clampi(ceili(trail_progress * 60.0), 3, OUTPUT_TRAIL_SAMPLES)
		for sample in range(segments, -1, -1):
			var u := progress - float(sample) * trail_progress / float(segments)
			tail_points.append(spiral_point(u, base_phase, start, length_px, amplitude))
		var wake_alpha := secondary * intensity * smoothstep(0.0, 0.14, progress)
		if wake_alpha >= 0.005:
			var wake_progress := minf(progress, trail_progress + 0.24)
			var wake := PackedVector2Array()
			var shades := PackedColorArray()
			# A stable sample count keeps the small glints from jumping between knots.
			var samples := mini(ceili((mote.trail_length / length_px + 0.24) * 48.0), OUTPUT_TRAIL_SAMPLES)
			for sample in range(samples, -1, -1):
				var fraction := float(sample) / float(samples)
				var offset := base_phase + sin(fraction * PI) * 0.24
				var point := spiral_point(progress - fraction * wake_progress, offset, start, length_px, amplitude)
				wake.append(point)
				var strength := ink * wake_alpha * (1.0 - fraction)
				shades.append(Color(reflected, strength * 0.38))
				if sample % 3 == 1:
					draw_circle(point, 0.6 + depth * 0.65, Color(glint, minf(strength * 0.8, 1.0)), true, -1.0, true)
			draw_polyline_colors(wake, shades, 1.0, true)
		var radius := lerpf(1.8, 3.5 + output_activity * 0.55, depth) * lerpf(0.8, 1.0, detail)
		draw_comet(tail_points, tint, intensity, radius)
		var shine := smoothstep(0.42, 1.0, depth) * intensity * detail
		if shine > 0.01:
			draw_output_glint(tail_points[-1], glint, shine)
	pass


func draw_output_glint(pos: Vector2, color: Color, shine: float) -> void:
	var flare := VisualColor.stroke(color, 0.84 * shine)
	var tip := Color(color, 0.0)
	var shades := PackedColorArray([tip, flare, tip])
	for axis: Vector2 in [Vector2.RIGHT, Vector2.DOWN]:
		var ray := axis * (18.0 if axis == Vector2.RIGHT else 9.0) * shine
		draw_polyline_colors(PackedVector2Array([pos - ray, pos, pos + ray]), shades, 1.1, true)
	pass


func output_spiral_position(progress: float, phase_offset: float, center: Vector2) -> Vector2:
	var start := center + Vector2(lens_radius(), 0.0)
	return spiral_point(progress, phase_offset - elapsed * OUTPUT_ROTATION_SPEED, start, output_channel_length(center), output_spiral_radius(center))


static func spiral_point(progress: float, base_phase: float, start: Vector2, length_px: float, amplitude: float) -> Vector2:
	var envelope := smoothstep(0.0, 0.48, progress) * (1.0 - smoothstep(0.68, 1.1, progress) * 0.55)
	var phase := progress * TAU * OUTPUT_SPIRAL_TURNS + base_phase
	return start + Vector2(progress * length_px, sin(phase) * amplitude * envelope)


func output_spiral_radius(center: Vector2) -> float:
	return minf(size.y * 0.235, center.x * 0.255)


func output_channel_length(center: Vector2) -> float:
	return maxf(size.x + OUTPUT_OVERSCAN - (center.x + lens_radius()), 1.0)


## A phrase controls the visible trace length without shortening the mote lifetime.
func output_trail_length(source_width: float, center: Vector2) -> float:
	var available_width := output_channel_length(center)
	return clampf(source_width, OUTPUT_TRAIL_MIN_LENGTH, available_width)



static func stream_type_for_tool_name(tool_name: String) -> StreamType:
	if ToolHelper.is_file_tool(tool_name):
		return StreamType.FILE
	if ToolHelper.is_web_tool(tool_name):
		return StreamType.WEB
	return StreamType.TOOL


static func stream_type_for_entry(entry: ChatEntry) -> int:
	if ChatEntry.is_context_kind(entry.kind):
		return StreamType.SYSTEM
	match entry.kind:
		ChatEntry.KIND_USER:
			return StreamType.USER
		ChatEntry.KIND_FILE_TOOL, ChatEntry.KIND_FILE_IMAGE_TOOL, ChatEntry.KIND_EXPLORER_TOOL, ChatEntry.KIND_WEB_TOOL, ChatEntry.KIND_BASH_TOOL, ChatEntry.KIND_COMPUTER_TOOL, ChatEntry.KIND_TOOL:
			return stream_type_for_tool_name(entry.title)
		ChatEntry.KIND_WEB_RESULT:
			return StreamType.WEB
		ChatEntry.KIND_RESULT, ChatEntry.KIND_COMPUTER_RESULT:
			return StreamType.TOOL
		ChatEntry.KIND_GIT_DIFF, ChatEntry.KIND_ASSET_DIFF:
			return StreamType.FILE
		ChatEntry.KIND_THINKING:
			return StreamType.THINKING
		ChatEntry.KIND_AGENT:
			return StreamType.HISTORY
		ChatEntry.KIND_ERROR:
			return StreamType.ERROR
	return -1


static func label_for_type(stream_type: StreamType) -> String:
	match stream_type:
		StreamType.USER:
			return I18n.t("agent.visuals.user")
		StreamType.SYSTEM:
			return I18n.t("agent.visuals.system")
		StreamType.FILE:
			return I18n.t("agent.visuals.file")
		StreamType.TOOL, StreamType.WEB:
			return ToolVisualDisplay.generic_name()
		StreamType.THINKING:
			return I18n.t("agent.visuals.thought")
		StreamType.ERROR:
			return I18n.t(ToolVisualDisplay.ERROR)
	return I18n.t("agent.visuals.history")


## Chat-semantic swatches tinted with [ThemeColor.mix_with_theme_color] so streams follow the active theme.
static func neon_base_for_type(stream_type: StreamType) -> Color:
	match stream_type:
		StreamType.USER:
			return ThemeColor.accent_theme_color()
		StreamType.SYSTEM:
			return ThemeColor.mix_with_theme_color(Colors.secondary_text, Weights.w_6)
		StreamType.HISTORY:
			return ThemeColor.mix_with_theme_color(Colors.secondary_text, Weights.w_6)
		StreamType.FILE:
			return ThemeColor.mix_with_theme_color(Colors.warning, Weights.w_7)
		StreamType.TOOL:
			return ThemeColor.mix_with_theme_color(Colors.success, Weights.w_7)
		StreamType.WEB:
			return ThemeColor.mix_with_theme_color(Colors.info, Weights.w_7)
		StreamType.THINKING:
			return ThemeColor.mix_with_theme_color(Colors.purple, Weights.w_7)
		StreamType.ERROR:
			return ThemeColor.mix_with_theme_color(Colors.error, Weights.w_4)
	return ThemeColor.mix_with_theme_color(Colors.secondary_text, Weights.w_6)


static func color_for_type(stream_type: StreamType) -> Color:
	return VisualColor.appearance_color(neon_base_for_type(stream_type))
