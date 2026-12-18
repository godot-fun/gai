class_name CyberCommandDeck
extends VisualEffect

## A projected globe links eight instrument panels. Events change the clocks
## and panel states here. DeckLayout owns the sockets, DeckProjection renders
## the globe and the radar. DeckReadout draws the panel type and badges.
const DeckToolInfo := preload("DeckToolInfo.gd")
const DeckReadout := preload("DeckReadout.gd")
const Layout := preload("DeckLayout.gd")
const DeckProjection := preload("DeckProjection.gd")
const MAX_PODS := Layout.MAX_PODS
const CONNECT_SECONDS := 0.44
const LINK_SECONDS := 0.16
const MIN_EXECUTION_SECONDS := 1.0
const COMPLETE_HOLD_SECONDS := 0.85
const RETURN_SECONDS := 0.50
const ECHO_SECONDS := 0.96
const END_SECONDS := 1.66
const DOCK_SECONDS := 0.96
const DEPLOY_SECONDS := 1.64
const RADAR_ECHO_SECONDS := 1.25
const ANALYSIS_RATE := 2.4
const ACTIVITY_RATE := 0.74
const ACCENT_HOT_HUE_OFFSET := 0.41
const ACCENT_COOL_HUE_OFFSET := 0.09

enum DeckPhase { IDLE, ACTIVE, REASONING, RESPONDING, ENDING }
enum PodState { NONE = -1, CONNECTING, EXECUTING, COMPLETE, FAILED, STOPPED }


class ToolPod extends RefCounted:
	var session: int
	var id: String
	var name: String
	var title: String
	var glyph: String
	var slot: int
	var state := PodState.CONNECTING
	var pending_state := PodState.NONE
	var age := 0.0
	var duration := 0.0
	var started_usec := Time.get_ticks_usec()
	var execution_span := 0.0
	var echo := 0.0
	var info: DeckToolInfo
	var number: String
	var reuse := false
	var previous_face: ToolPod

	func _init(session_id: int, tool_call_id: String, tool_name: String, pod_slot: int, args: Dictionary[String, Variant] = {}) -> void:
		session = session_id
		id = tool_call_id
		name = tool_name
		var label := DeckToolInfo.single_line(tool_name)
		title = ToolVisualDisplay.upper_name(label)
		glyph = ToolVisualDisplay.glyph(label)
		slot = pod_slot
		number = "%02d" % (slot + 1)
		info = DeckToolInfo.new(tool_name, args)
		pass

	## The visible execution has a minimum hold. The elapsed readout freezes
	## at the actual result, even if it arrived while the link was opening.
	func advance(delta: float) -> void:
		age += delta
		if pending_state == PodState.NONE:
			duration += delta
		if previous_face != null and age >= LINK_SECONDS:
			previous_face = null
		if state == PodState.CONNECTING and age >= CONNECT_SECONDS:
			reuse = false
			state = PodState.EXECUTING
			age -= CONNECT_SECONDS
		if state == PodState.EXECUTING and age >= MIN_EXECUTION_SECONDS and pending_state != PodState.NONE:
			execution_span = age
			state = pending_state
			age = 0.0
		echo = maxf(0.0, echo - delta / RADAR_ECHO_SECONDS)
		pass

	func fitted_title(font: Font, px: int, width: int, localized: bool = false) -> String:
		return info.heading.fit(info.label(title) if localized else title, font, px, width)


var phase := DeckPhase.IDLE
var pods: Array[ToolPod] = []
var pod_by_id: Dictionary[String, Dictionary] = {}
var layout := Layout.new()
var readout := DeckReadout.new()
var projection: DeckProjection
var glow: GradientTexture2D
var elapsed := 0.0
var radar_angle := 0.0
var spin := -1.95
var flow := 0.0
var analysis := 0.0
var activity := 0.0
var pulse := 1.0
var scan_wave := -1.0
var collapse := 0.0
var docking := 0.0
var turn_index := 0
var next_replacement_slot := 0
var generation := 0
var outcome := PodState.COMPLETE

static var palette_source := Color.TRANSPARENT
static var palette_dark := true
static var palette_cyan: Color
static var palette_blue: Color
static var palette_magenta: Color
static var palette_fill: Color


func _ready() -> void:
	super._ready()
	projection = DeckProjection.new()
	add_child(projection)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.18, 0.38, 0.74, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.69), Color(Color.WHITE, 0.26), Color(Color.WHITE, 0.045), Color(Color.WHITE, 0.0)])
	glow = GradientTexture2D.new()
	glow.gradient = gradient
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	pass


func fade_in_seconds() -> float:
	return 0.28


func fade_out_seconds() -> float:
	return 0.42


## A queued run can take over this very instance during the previous outro.
func on_agent_start(_session_id: int) -> void:
	generation += 1
	if projection != null:
		projection.reset(visible and generation > 1)
	pods.clear()
	pod_by_id.clear()
	next_replacement_slot = 0
	turn_index = 0
	elapsed = 0.0
	phase = DeckPhase.ACTIVE
	outcome = PodState.COMPLETE
	activity = 1.0
	analysis = 0.0
	pulse = 0.0
	scan_wave = -1.0
	collapse = 0.0
	docking = 0.0
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var run := generation
	if is_user_stop(error_message):
		outcome = PodState.STOPPED
	elif StringUtils.is_not_blank(error_message):
		outcome = PodState.FAILED
	for pod: ToolPod in pods:
		if pod.pending_state == PodState.NONE:
			pod.pending_state = outcome
	while is_inside_tree() and visible and run == generation and not all_pods_finished_holding():
		await get_tree().process_frame
	if not is_inside_tree() or not visible or run != generation:
		return
	phase = DeckPhase.ENDING
	scan_wave = 0.0
	activity = 1.0
	pulse = 0.0
	while is_inside_tree() and visible and run == generation and scan_wave < 1.0:
		await get_tree().process_frame
	pass


func on_session_detached(session_id: int) -> void:
	for pod: ToolPod in pods:
		if pod.session == session_id and pod.pending_state == PodState.NONE:
			pod.pending_state = PodState.STOPPED
	pass


func on_turn_start(_session_id: int) -> void:
	turn_index += 1
	phase = DeckPhase.ACTIVE
	pulse = 0.0
	activity = 1.0
	pass


func on_turn_end(_session_id: int) -> void:
	if phase != DeckPhase.ENDING:
		phase = DeckPhase.ACTIVE
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	phase = DeckPhase.REASONING if stream_kind == OpenAiClient.STREAM_KIND_REASONING else DeckPhase.RESPONDING
	if projection != null:
		projection.stream.push(elapsed, chunk.length(), phase == DeckPhase.REASONING)
	var strength := minf(1.0, 0.09 + sqrt(float(chunk.length())) * 0.054)
	activity = minf(activity + strength, 1.0)
	if pulse >= 1.0:
		pulse = 0.0
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	activity = 1.0
	pass


## Tool call IDs are scoped to a session, while the overlay is shared.
func find_pod(session_id: int, call_id: String) -> ToolPod:
	if not pod_by_id.has(call_id):
		return null
	return pod_by_id[call_id].get(session_id)


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, args: Dictionary[String, Variant]) -> void:
	var previous := find_pod(session_id, tool_call_id)
	if previous != null and previous.pending_state == PodState.NONE:
		return
	# Some providers reuse their IDs on the next turn.
	var slot := previous.slot if previous != null else pods.size()
	if slot == MAX_PODS:
		slot = next_replacement_slot
		next_replacement_slot = (slot + 1) % MAX_PODS
		var old := pods[slot]
		pod_by_id[old.id].erase(old.session)
		if pod_by_id[old.id].is_empty():
			pod_by_id.erase(old.id)
	var pod := ToolPod.new(session_id, tool_call_id, tool_name, slot, args)
	if slot < pods.size():
		# Release the old ID immediately. Its face fades until the new
		# packet arrives, keeping only one outgoing face even in a burst.
		var outgoing := pods[slot]
		if dock_progress(outgoing) == 0.0 and (outgoing.reuse or outgoing.state != PodState.CONNECTING):
			pod.reuse = true
			pod.previous_face = outgoing.previous_face if outgoing.previous_face != null else outgoing
		pods[slot] = pod
	else:
		pods.append(pod)
	if not pod_by_id.has(tool_call_id):
		pod_by_id[tool_call_id] = {}
	pod_by_id[tool_call_id][session_id] = pod
	activity = 1.0
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	var pod := find_pod(session_id, tool_call_id)
	if pod == null or pod.name != tool_name or pod.pending_state != PodState.NONE:
		return
	# Synchronous tools may start and finish before the next process tick.
	if pod.duration == 0.0:
		pod.duration = float(Time.get_ticks_usec() - pod.started_usec) * 0.000001
	pod.info.accept_result(result)
	pod.pending_state = PodState.FAILED if result.is_error else PodState.COMPLETE
	activity = 1.0
	pass


## Integrate the linear ramp and any time left at the target. Spin and
## camera travel then see the same motion across a long or a short frame.
static func ramp_area(start: float, finish: float, rate: float, delta: float) -> float:
	var span := minf(delta, absf(finish - start) / rate)
	return finish * delta + 0.5 * (start - finish) * span


func _process(delta: float) -> void:
	if not visible:
		return
	layout.fit(size)
	elapsed += delta
	var old_activity := activity
	var old_analysis := analysis
	var previous := radar_angle
	var speed := 1.5 if phase == DeckPhase.REASONING else 0.55
	radar_angle = fmod(radar_angle + delta * speed, TAU)
	analysis = move_toward(analysis, 1.0 if phase == DeckPhase.REASONING else 0.0, delta * ANALYSIS_RATE)
	activity = move_toward(activity, 0.16, delta * ACTIVITY_RATE)
	var busy := ramp_area(old_activity, activity, ACTIVITY_RATE, delta)
	var thinking := ramp_area(old_analysis, analysis, ANALYSIS_RATE, delta)
	flow += 0.63 * delta + 0.48 * busy + 0.21 * thinking
	spin = wrapf(spin + 0.068 * delta + 0.042 * thinking + 0.037 * busy, -PI, PI)
	pulse = minf(1.0, pulse + delta * 1.16)
	for pod: ToolPod in pods:
		pod.advance(delta)
		if pod.state >= PodState.COMPLETE and pod.age >= RETURN_SECONDS and pod.age - delta < RETURN_SECONDS:
			activity = 1.0
			if pulse >= 0.8:
				pulse = 0.0
		if radar_crossed_angle(previous, radar_angle, layout.bearings[pod.slot]):
			pod.echo = 1.0
	# Leave the result on screen for its full hold before returning the
	# bank to the rim. Incoming tools can reopen it at any point.
	if not pods.is_empty():
		if active_pod_count() > 0:
			docking = move_toward(docking, 0.0, delta * 2.64)
		elif docking > 0.0 or (phase == DeckPhase.RESPONDING and all_pods_finished_holding()):
			docking = minf(1.0, docking + delta / DOCK_SECONDS)
	if phase == DeckPhase.ENDING:
		scan_wave = minf(1.0, scan_wave + delta / END_SECONDS)
		collapse = smoothstep(0.157, 0.674, scan_wave)
	if projection != null:
		projection.advance(self, delta)
	queue_redraw()
	pass


func pod_rect(index: int, _center: Vector2) -> Rect2:
	layout.fit(size)
	return layout.rects[index]


func radar_radius(_center: Vector2) -> float:
	layout.fit(size)
	return layout.radius * Layout.SOCKET_RADIUS


func _draw() -> void:
	# Redraws from a resize or a theme change also update a paused projection.
	projection.visible = size.x >= 280.0 and size.y >= 220.0
	if not projection.visible:
		return
	sync_palette()
	layout.fit(size)
	projection.project(self)
	if projection.orbit_frame.has_area():
		return
	var presence := smoothstep(0.19, 0.74, elapsed)
	if not pods.is_empty():
		readout.fit(layout.text_rect(0).size)
	for pod: ToolPod in pods:
		draw_panel(pod, presence)
	projection.finish_panels()
	if scan_wave > 0.56:
		draw_result_caption()
	pass


## Keep the localized result close to the lens, with a quiet patch
## behind the letters when the underlying chat contains dense text.
func draw_result_caption() -> void:
	var enter := smoothstep(0.56, 0.722, scan_wave)
	var opacity := enter * (1.0 - smoothstep(0.0, 0.43, projection.camera.departure))
	if opacity < 0.002:
		return
	var radius := layout.radius
	var tint := display_color(outcome)
	var font := Fonts.semibold()
	var px := clampi(roundi(radius * 0.121), Typography.LABEL_MEDIUM, Typography.display_large)
	if layout.stacked:
		px = mini(px, maxi(Typography.LABEL_SMALL, roundi(radius * 0.16)))
	var text := core_status()
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var half := minf(size.x * 0.46, width * 0.5 + px * 1.12)
	var drop := maxf(32.0, radius * 0.752) + px * (1.0 - enter) * 0.46
	var pos := (layout.center + Vector2.DOWN * drop).round()
	var h := px * 0.84
	var rect := Rect2(pos - Vector2(half, h), Vector2(half, h) * 2.0)
	draw_colored_polygon(cut_panel_points(rect), Color(palette_fill, opacity * 0.93))
	var reach := minf(0.62 * radius, size.x * 0.46 - half) * enter
	for side: float in [-1.0, 1.0]:
		var dot := pos + Vector2((half - px * 0.42) * side, 0.0)
		var end := dot + Vector2(reach * side, 0.0)
		draw_line(dot, end, Color(tint, opacity * 0.36), layout.line_scale, true)
		draw_circle(dot, maxf(1.0, px * 0.064), Color(tint, opacity), true, -1.0, true)
		draw_glow(dot, px * 0.32, Color(tint, opacity * 0.76))
	draw_centered_text(pos + Vector2.DOWN * baseline(font, px), text, font, px, Color(tint.lerp(Colors.primary_text, 0.83), opacity))
	pass


static func baseline(font: Font, px: int) -> float:
	return roundf((font.get_ascent(px) - font.get_descent(px)) * 0.5)


func dock_progress(pod: ToolPod) -> float:
	if pod.state <= PodState.EXECUTING:
		return 0.0
	var delay := 0.094 * (3 - pod.slot / 2)
	var folded := smoothstep(delay, delay + 0.718, docking)
	if phase == DeckPhase.ENDING:
		# A run can finish without an answer stream. Bring open panels
		# back along their own wires before the last socket powers down.
		var start := 0.29 * delay
		folded = maxf(folded, smoothstep(start, start + 0.24, scan_wave))
	return folded


## The link shader uses normalized arc length, signed packet strength,
## wire brightness and the fraction of the path already laid down.
static func link_motion(pod: ToolPod, folded: float) -> Color:
	var level := 0.28 * pod.echo
	if pod.state == PodState.CONNECTING:
		var t := pod.age / LINK_SECONDS
		var point := minf(t, 1.0)
		return Color(point, 1.0 - smoothstep(1.0, 2.0, t), level + 0.68, 1.0 if pod.reuse else point)
	if pod.state == PodState.EXECUTING:
		var t := fmod(pod.age * 0.91, 1.0)
		var power := smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.91, 1.0, t))
		return Color(t, power * 0.68, level + 0.68, 1.0)
	var extent := DeckReadout.dock_distance(folded)
	if extent < 1.0:
		return Color(extent, -0.72 * sin(extent * PI), level + 0.43, extent)
	var t := pod.age / RETURN_SECONDS
	var power := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(1.0, COMPLETE_HOLD_SECONDS / RETURN_SECONDS, t))
	return Color(1.0 - smoothstep(0.0, 1.0, t), -1.12 * power, level + 0.29, 1.0)


func draw_glow(center: Vector2, radius: float, color: Color) -> void:
	var extent := Vector2.ONE * radius
	draw_texture_rect(glow, Rect2(center - extent, extent * 2.0), false, color)
	pass


static func panel_color(pod: ToolPod) -> Color:
	if pod.reuse:
		var next := display_color(PodState.EXECUTING)
		if pod.previous_face != null:
			return display_color(pod.previous_face.state).lerp(next, smoothstep(0.0, LINK_SECONDS, pod.age))
		return next
	var ink := display_color(pod.state)
	if pod.state == PodState.CONNECTING:
		return ink.lerp(display_color(PodState.EXECUTING), smoothstep(LINK_SECONDS, CONNECT_SECONDS, pod.age))
	if pod.state > PodState.EXECUTING and pod.age < 0.16:
		return display_color(PodState.EXECUTING).lerp(ink, smoothstep(0.0, 0.16, pod.age))
	return ink


static func display_color(state: PodState) -> Color:
	var color := pod_color(state)
	if state == PodState.EXECUTING:
		color = color.lerp(palette_blue, 0.52)
	var lift := clampf(0.51 - color.get_luminance(), 0.18, 0.48)
	return color.lerp(Colors.primary_text, lift if palette_dark else 0.24)


func draw_panel(pod: ToolPod, presence: float) -> void:
	var rect := layout.rects[pod.slot]
	var folded := dock_progress(pod)
	var face := pod.previous_face if pod.previous_face != null else pod
	var progress := 1.0 - smoothstep(0.01, DeckReadout.PICKUP_END, folded)
	if pod.state == PodState.CONNECTING and not pod.reuse:
		progress = smoothstep(LINK_SECONDS, CONNECT_SECONDS, pod.age)
	var color := panel_color(pod)
	var wire := presence * (1.0 - smoothstep(0.76, 1.0, folded))
	projection.set_link(face, Color(color, wire), link_motion(pod, folded))
	# The instrument faces the globe on both banks. The type stays LTR.
	var inset := layout.icon_inset()
	var edge := roundi(inset * 0.76)
	var opacity := smoothstep(0.0, 0.085, progress) * presence
	projection.set_panel(face, rect, Color(color, opacity), inset, progress)
	var mark := layout.icon_position(pod.slot)
	if pod.reuse:
		if pod.previous_face != null:
			presence *= 1.0 - smoothstep(0.0, LINK_SECONDS, pod.age)
		else:
			presence *= smoothstep(LINK_SECONDS, 0.28, pod.age)
	if folded > DeckReadout.PICKUP_START:
		DeckReadout.draw_docked(self, pod, folded, Color(color, presence), mark, edge)
	elif edge > 0 and progress > 0.42:
		var latch := smoothstep(0.42, 0.88, progress)
		var tint := DeckReadout.icon_color(face, color)
		var scaled := edge * (0.65 + 0.35 * latch) if latch < 1.0 else 0.0
		draw_icon(face, mark, edge, Color(tint, latch * presence), scaled)
	var alpha := presence * smoothstep(0.69, 0.98, progress) * (1.0 - smoothstep(0.0, 0.105, folded))
	if alpha > 0.001:
		readout.draw_info(self, face, layout.text_rect(pod.slot), Color(color, alpha), progress)
	pass


## Use one cached SVG texture throughout pickup, even at fractional sizes.
func draw_icon(pod: ToolPod, center: Vector2, edge: int, color: Color, scaled_edge: float = 0.0) -> void:
	var size_px := scaled_edge if scaled_edge > 0.0 else float(edge)
	var icon := tool_icon(pod.name)
	if icon.is_empty():
		var px := maxi(Typography.LABEL_SMALL, roundi(size_px * 0.58))
		draw_centered_text(center + Vector2.DOWN * baseline(Fonts.code(), px), pod.glyph, Fonts.code(), px, color)
		return
	var tex := IconStyle.tinted("res://agent/asset/mdi/" + icon + ".svg", Color.WHITE, edge)
	var top_left := center - Vector2.ONE * (size_px * 0.5)
	if scaled_edge > 0.0:
		draw_texture_rect(tex, Rect2(top_left, Vector2.ONE * size_px), false, color)
	else:
		draw_texture(tex, top_left.round(), color)
	pass


static func tool_icon(tool_name: String) -> String:
	match tool_name:
		ReadTool.NAME:
			return "file_open"
		EditTool.NAME:
			return "edit"
		WriteTool.NAME:
			return "file_save"
		DeleteTool.NAME:
			return "delete"
		BashTool.NAME, BashProcessTool.NAME:
			return "terminal"
		WebSearchTool.NAME, WebFetchTool.NAME:
			return "public"
		BrowserActTool.NAME, BrowserObserveTool.NAME, BrowserOpenTool.NAME:
			return "language"
		ReadImageTool.NAME:
			return "image"
		GrepTool.NAME, GlobTool.NAME:
			return "manage_search"
		ListDirTool.NAME:
			return "folder_open"
	return ""


func draw_indicator(pos: Vector2, pod: ToolPod, r: float, color: Color) -> void:
	var stroke := maxf(1.5, r * 0.31)
	match pod.state:
		PodState.COMPLETE:
			var t := smoothstep(0.0, 0.23, pod.age)
			var a := pos - Vector2(r, 0.0)
			var b := pos + Vector2(-0.22, 0.72) * r
			var c := pos + Vector2(1.0, -0.72) * r
			if t < 0.36:
				draw_line(a, a.lerp(b, t / 0.36), color, stroke, true)
			else:
				draw_polyline(PackedVector2Array([a, b, b.lerp(c, (t - 0.36) / 0.64)]), color, stroke, true)
		PodState.FAILED:
			var d := Vector2.ONE * r * 0.79
			draw_line(pos - d, pos + d * (smoothstep(0.0, 0.14, pod.age) * 2.0 - 1.0), color, stroke, true)
			if pod.age > 0.07:
				draw_line(pos - d.orthogonal(), pos + d.orthogonal() * (smoothstep(0.07, 0.21, pod.age) * 2.0 - 1.0), color, stroke, true)
		PodState.STOPPED:
			var d := Vector2.ONE * r * 0.81 * smoothstep(0.0, 0.17, pod.age)
			draw_rect(Rect2(pos - d, 2.0 * d), color)
		_:
			var a := (pod.age - CONNECT_SECONDS if pod.state == PodState.CONNECTING else pod.age) * 6.0
			draw_arc(pos, r, 0.0, TAU, 16, Color(color, 0.24 * color.a), stroke, true)
			draw_arc(pos, r, a, a + 4.1, 16, color, stroke, true)
	pass


## True when `target_angle` lies on the forward sweep arc from `previous_angle` to `current_angle` (handles wrap).
static func radar_crossed_angle(previous_angle: float, current_angle: float, target_angle: float) -> bool:
	var swept := fposmod(current_angle - previous_angle, TAU)
	var target_offset := fposmod(target_angle - previous_angle, TAU)
	return target_offset <= swept


func active_pod_count() -> int:
	var count := 0
	for pod: ToolPod in pods:
		if pod.state <= PodState.EXECUTING:
			count += 1
	return count


func core_status() -> String:
	if phase == DeckPhase.ENDING:
		match outcome:
			PodState.FAILED:
				return I18n.t(ToolVisualDisplay.TASK_FAILED)
			PodState.STOPPED:
				return I18n.t(ToolVisualDisplay.STOPPED)
		return I18n.t(ToolVisualDisplay.MISSION_COMPLETE)
	if active_pod_count() > 0:
		return I18n.t(ToolVisualDisplay.RUNNING)
	match phase:
		DeckPhase.REASONING:
			return I18n.t(ToolVisualDisplay.RADAR_ANALYSIS)
		DeckPhase.RESPONDING:
			return I18n.t(ToolVisualDisplay.SYNTHESIZING)
	return I18n.t(ToolVisualDisplay.SYSTEM_ONLINE)


static func pod_status(state: int) -> String:
	match state:
		PodState.CONNECTING:
			return I18n.t(ToolVisualDisplay.CONNECTING)
		PodState.EXECUTING:
			return I18n.t(ToolVisualDisplay.RUNNING)
		PodState.COMPLETE:
			return I18n.t(ToolVisualDisplay.COMPLETE)
		PodState.STOPPED:
			return I18n.t(ToolVisualDisplay.STOPPED)
	return I18n.t(ToolVisualDisplay.FAILED)


static func pod_color(state: int) -> Color:
	sync_palette()
	match state:
		PodState.COMPLETE:
			return Colors.success
		PodState.FAILED:
			return Colors.error
		PodState.STOPPED:
			return Colors.warning
		PodState.CONNECTING:
			return palette_magenta
	return palette_cyan


## Primary HUD tone — raw accent on dark themes, ink-darkened accent on light themes.
static func neon_cyan() -> Color:
	sync_palette()
	return palette_cyan


## Cool secondary tone derived from the accent hue.
static func neon_blue() -> Color:
	sync_palette()
	return palette_blue


## Hot contrast tone derived from the accent hue.
static func neon_magenta() -> Color:
	sync_palette()
	return palette_magenta


## Rebuild HUD colors when accent or appearance changes. Dark keeps neon; light switches to ink.
static func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	var dark := ThemeColor.is_dark_theme()
	if accent == palette_source and dark == palette_dark:
		return
	palette_source = accent
	palette_dark = dark
	if dark:
		palette_cyan = accent
		palette_blue = VisualColor.neon_color(accent, ACCENT_COOL_HUE_OFFSET)
		palette_magenta = VisualColor.neon_color(accent, ACCENT_HOT_HUE_OFFSET, 1.05)
		palette_fill = Colors.deep_surface
		return
	palette_cyan = VisualColor.ink_color(accent, 0.0, 1.12)
	palette_blue = VisualColor.ink_color(accent, ACCENT_COOL_HUE_OFFSET, 1.08)
	palette_magenta = VisualColor.ink_color(accent, ACCENT_HOT_HUE_OFFSET, 1.18)
	palette_fill = Colors.surface.lerp(palette_cyan, 0.08)
	pass


func all_pods_finished_holding() -> bool:
	for pod: ToolPod in pods:
		if pod.state < PodState.COMPLETE or pod.age < COMPLETE_HOLD_SECONDS:
			return false
	return true


## Use cached travel distances to keep speed constant through short bends.
## Without distances the original equal-time segment sampler is retained.
static func polyline_point(path: PackedVector2Array, amount: float, travel: PackedFloat32Array = PackedFloat32Array()) -> Vector2:
	if not travel.is_empty():
		var distance := clampf(amount, 0.0, 1.0) * travel[-1]
		var end := clampi(travel.bsearch(distance), 1, travel.size() - 1)
		return path[end - 1].move_toward(path[end], distance - travel[end - 1])
	var last_segment := path.size() - 2
	var scaled := clampf(amount, 0.0, 1.0) * float(last_segment + 1)
	var segment := mini(int(scaled), last_segment)
	return path[segment].lerp(path[segment + 1], fmod(scaled, 1.0))


## Open cut-corner pod outline (6 vertices). `closed_cut_panel` appends the first point for polylines.
static func cut_panel_points(rect: Rect2) -> PackedVector2Array:
	var cut := minf(rect.size.y * 0.22, rect.size.x * 0.074)
	return PackedVector2Array([
		rect.position + Vector2(cut, 0.0), rect.position + Vector2(rect.size.x, 0.0),
		rect.end - Vector2(0.0, cut), rect.end - Vector2(cut, 0.0),
		rect.position + Vector2(0.0, rect.size.y), rect.position + Vector2(0.0, cut),
	])


static func closed_cut_panel(rect: Rect2) -> PackedVector2Array:
	var points := cut_panel_points(rect)
	points.append(points[0])
	return points
