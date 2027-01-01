class_name EInkRefresh
extends VisualEffect

## The GPU remembers changes across the interface. Streaming bubbles also
## supply the positions of new glyphs for the short local reversal.
const EINK_SHADER := preload("EInkRefresh.gdshader")
const CHARGE_SHADER := preload("Charge.gdshader")
const GlyphRefresh := preload("GlyphRefresh.gd")
const MAX_PIXELS := 2560 * 1440
const SAMPLE_PERIOD := 1.0 / 20.0
const FULL_SECONDS := 0.78
const FINISH_SECONDS := 0.53
const PAGE_HOLD := 8.0
const MIN_ERASE_GAP := 2.0
const FAST_SECONDS := 0.28
const PARTIAL_SECONDS := 0.36
const STUCK_SECONDS := 1.35


class Refresh:
	var progress := 0.0
	var duration: float
	var start_presence: float


var screen_rect: ColorRect
var eink_material: ShaderMaterial
var history: SubViewport
var sensor: ShaderMaterial
var glyphs := GlyphRefresh.new()
var sample_time := 0.0
var priming := true
var full_refresh: Refresh
var presence := 0.0
var presence_target := 0.0
var run_id := 0
var closing := false
var opening := false
var page_age := 0.0
var reasoning := 0.0
var writing := 0.0
var ghost := 0.0
var busy: Dictionary[int, Dictionary] = {}
var tool_time := 0.0
var release := 0.0
var stuck := 0.0


func _ready() -> void:
	super._ready()
	history = SubViewport.new()
	history.name = "Charge"
	history.disable_3d = true
	history.gui_disable_input = true
	history.transparent_bg = true
	history.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	history.render_target_update_mode = SubViewport.UPDATE_DISABLED
	history.size = Vector2i(2, 2)
	add_child(history)
	sensor = ShaderMaterial.new()
	sensor.shader = CHARGE_SHADER
	sensor.set_shader_parameter("panel", get_viewport().get_texture())
	make_panel(history, sensor)
	eink_material = ShaderMaterial.new()
	eink_material.shader = EINK_SHADER
	eink_material.set_shader_parameter("charge", history.get_texture())
	screen_rect = make_panel(self, eink_material)
	visibility_changed.connect(on_resized)
	RenderingServer.frame_pre_draw.connect(print_stream)
	on_theme_changed()
	on_resized()
	pass


func make_panel(parent: Node, material_to_use: ShaderMaterial) -> ColorRect:
	var surface := ColorRect.new()
	surface.name = "EInkPanel"
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.material = material_to_use
	parent.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return surface


func on_resized() -> void:
	if eink_material == null:
		return
	var live := is_visible_in_tree() and size.x > 1.0 and size.y > 1.0
	set_process(live)
	history.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var rect := get_global_transform_with_canvas() * Rect2(Vector2.ZERO, size)
	var viewport_size := get_viewport().get_visible_rect().size.max(Vector2.ONE)
	var extent := rect.size.max(Vector2.ONE)
	var downscale := minf(1.0, sqrt(MAX_PIXELS / extent.x / extent.y))
	history.size = Vector2i(extent * downscale).max(Vector2i(2, 2)) if live else Vector2i(2, 2)
	var origin := rect.position / viewport_size
	var span := extent / viewport_size
	sensor.set_shader_parameter("frame", Vector4(origin.x, origin.y, span.x, span.y))
	sensor.set_shader_parameter("extent", extent)
	eink_material.set_shader_parameter("extent", extent)
	reset_charge()
	pass


func on_theme_changed() -> void:
	if eink_material == null:
		return
	eink_material.set_shader_parameter("paper", Colors.app_background)
	eink_material.set_shader_parameter("night", ThemeColor.is_dark_theme())
	eink_material.set_shader_parameter("fault", Colors.error)
	sensor.set_shader_parameter("night", ThemeColor.is_dark_theme())
	reset_charge()
	pass


func reset_charge() -> void:
	priming = true
	sample_time = 0.0
	glyphs.clear()
	if eink_material != null:
		eink_material.set_shader_parameter("sense", false)
		glyphs.upload(self, eink_material, sensor)
	pass


func fade_in_seconds() -> float:
	return 0.09


func fade_out_seconds() -> float:
	return 0.22


func on_agent_start(_session_id: int) -> void:
	run_id += 1
	busy.clear()
	closing = false
	opening = true
	# A queued reply can reuse a sheet halfway through its fade.
	presence = presence * modulate.a if is_visible_in_tree() else 0.0
	presence_target = 1.0
	writing = 0.0
	reasoning = 0.0
	tool_time = 0.0
	release = 0.0
	stuck = 0.0
	start_full_refresh()
	apply_shader_state()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	busy.clear()
	if is_user_stop(error_message) or not is_visible_in_tree() or not is_processing():
		run_id += 1
		presence_target = 0.0
		full_refresh = null
		opening = false
		reset_charge()
		return
	# Session stop also flushes the last batch of text. Leave time for the
	# last glyph to turn positive before clearing the page.
	var current_run := run_id
	var clear_page := full_refresh == null and page_age >= MIN_ERASE_GAP
	var deadline := page_age + 0.23
	while full_refresh == null and page_age < deadline and glyphs.is_printing() and is_processing() and can_process():
		await get_tree().process_frame
		if current_run != run_id:
			return
	# Short replies finish the current transition.
	if clear_page and full_refresh == null and is_processing():
		closing = true
		presence_target = 0.0
		start_full_refresh()
	var erase := full_refresh
	while erase != null and full_refresh == erase and is_visible_in_tree() and is_processing():
		await get_tree().process_frame
	# A queued run can reuse this node before the last erase has completed.
	if current_run == run_id and full_refresh == null:
		presence_target = 0.0
	pass


func on_turn_start(_session_id: int) -> void:
	# Rapid tool loops share a sheet, even when multiple sessions are active.
	if page_age >= PAGE_HOLD and ghost > 0.3 and full_refresh == null:
		start_full_refresh()
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var thought := stream_kind == OpenAiClient.STREAM_KIND_REASONING
	if thought:
		reasoning = FAST_SECONDS
	else:
		writing = PARTIAL_SECONDS
	var load_ink := stream_energy_for_length(chunk.length(), 0.004, 0.014, 0.5)
	ghost = combine_energy(ghost, load_ink)
	var app := get_parent().owner as Agent if is_inside_tree() else null
	if app != null:
		var messages := app.agent_chat_view.chat_list_cache.get_list(session_id)
		if messages == null or not messages.is_visible_in_tree():
			return
		glyphs.messages = messages
	glyphs.queue_batch(chunk.length(), thought)
	pass


## The bubble flusher and container layout both run after stream events.
## Inspect the finished layout immediately before drawing the panel.
func print_stream() -> void:
	if not is_processing() or not is_visible_in_tree() or not can_process() or closing:
		return
	if maxf(writing, reasoning) <= 0.0:
		glyphs.pending = 0
	if glyphs.pending > 0:
		glyphs.observe()
	glyphs.upload(self, eink_material, sensor)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	reasoning = 0.0
	writing = PARTIAL_SECONDS
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if busy.is_empty():
		tool_time = 0.0
	if not busy.has(session_id):
		busy[session_id] = {}
	busy[session_id][tool_call_id] = true
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if busy.has(session_id):
		busy[session_id].erase(tool_call_id)
		if busy[session_id].is_empty():
			busy.erase(session_id)
	if result.is_error:
		stuck = STUCK_SECONDS
	else:
		release = PARTIAL_SECONDS
	pass


func on_session_detached(session_id: int) -> void:
	busy.erase(session_id)
	pass


func start_full_refresh() -> void:
	full_refresh = Refresh.new()
	full_refresh.duration = FINISH_SECONDS if closing else FULL_SECONDS
	full_refresh.start_presence = presence
	page_age = 0.0
	ghost = 0.0
	reset_charge()
	pass


func _process(delta: float) -> void:
	step_panel(minf(delta, 0.1))
	apply_shader_state()
	pass


func step_panel(delta: float) -> void:
	page_age += delta
	glyphs.advance(delta)
	reasoning = maxf(0.0, reasoning - delta)
	writing = maxf(0.0, writing - delta)
	release = maxf(0.0, release - delta)
	stuck = maxf(0.0, stuck - delta)
	if not busy.is_empty():
		tool_time = fmod(tool_time + delta, 1.0)
	if full_refresh != null:
		full_refresh.progress += delta / full_refresh.duration
		# Only fade between the original UI and the paper. A mid-turn
		# charge reset leaves the paper at exactly the same opacity.
		if opening or closing:
			var weight := smoothstep(0.0, 0.5 if opening else 1.0, full_refresh.progress)
			presence = lerpf(full_refresh.start_presence, presence_target, weight)
		if full_refresh.progress >= 1.0:
			full_refresh = null
			opening = false
	elif presence_target == 0.0:
		presence = move_toward(presence, 0.0, delta / fade_out_seconds())
	else:
		sample_time += delta
	pass


func apply_shader_state() -> void:
	if eink_material == null:
		return
	# Retain the fractional remainder across frames, including at 30 Hz.
	var samples := floori(sample_time / SAMPLE_PERIOD + 0.00001)
	if samples > 0:
		var interval := samples * SAMPLE_PERIOD
		sensor.set_shader_parameter("reset", priming)
		sensor.set_shader_parameter("interval", interval)
		history.render_target_update_mode = SubViewport.UPDATE_ONCE
		eink_material.set_shader_parameter("sense", not priming)
		priming = false
		sample_time = maxf(0.0, sample_time - interval)
	eink_material.set_shader_parameter("presence", presence)
	eink_material.set_shader_parameter("drive", Vector3(reasoning / FAST_SECONDS, writing / PARTIAL_SECONDS, ghost))
	eink_material.set_shader_parameter("tool", Vector4(float(not busy.is_empty()), tool_time, release / PARTIAL_SECONDS, stuck / STUCK_SECONDS))
	pass
