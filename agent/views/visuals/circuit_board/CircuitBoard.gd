class_name CircuitBoard
extends VisualEffect

## Routes live in chip-local space. Changing the viewport stretches the outer
## runs while each packet keeps its lane and fractional flight time.
const BoardStage := preload("BoardStage.gd")
const FAN_OUT := [0.0, 0.0, 0.0, 36.0, 36.0, 36.0, 88.0, 88.0, 144.0, 144.0]
const LANES := 10
const PITCH := 8.0
const PIN := 103.0
const MAX_PULSES := 64
## The two screws are 136 units apart. Leave their radii and a five-unit gap clear.
const TITLE_WIDTH := 116
const CYAN := Color("48efff")
const MINT := Color("48ffbc")
const GOLD := Color("ffb04d")
const FAULT := Color("ff5069")
const TOOL_PHASE := "tool:"
const PHASE_KEYS := {
	"STANDBY": ToolVisualDisplay.IDLE,
	"BOOTING": "common.starting",
	"REASONING": ToolVisualDisplay.THINKING,
	"RESPONDING": ToolVisualDisplay.RESPONDING,
	"TOOL COMPLETE": ToolVisualDisplay.COMPLETE,
	"COMPLETE": ToolVisualDisplay.COMPLETE,
	"STOPPED": ToolVisualDisplay.STOPPED,
	"TOOL FAILED": ToolVisualDisplay.FAILED,
	"ERROR": ToolVisualDisplay.FAILED,
}

class Route:
	var points := PackedVector2Array()
	var distances := PackedFloat32Array()
	var length := 0.0
	var heat := 0.0
	var tint := CYAN

	func add_point(point: Vector2) -> void:
		if not points.is_empty():
			length += points[-1].distance_to(point)
		points.append(point)
		distances.append(length)
		pass

	func sample(distance: float) -> Vector2:
		var i := clampi(distances.bsearch(distance), 1, points.size() - 1)
		return points[i - 1].move_toward(points[i], distance - distances[i - 1])

	## Each route travels outward. Intersect the circle with its current
	## straight segment, including the diagonal runs between elbows.
	func distance_at_radius(radius: float) -> float:
		var radius_sq := radius * radius
		if radius <= 0 or radius_sq <= points[0].length_squared():
			return 0.0
		if radius_sq >= points[-1].length_squared():
			return length
		for i in range(1, points.size()):
			if points[i].length_squared() < radius_sq:
				continue
			var start := points[i - 1]
			var along := start.dot(start.direction_to(points[i]))
			var span := sqrt(maxf(0.0, along * along + radius_sq - start.length_squared())) - along
			return clampf(distances[i - 1] + span, distances[i - 1], distances[i])
		return length


class Terminal:
	var position: Vector2
	var charge := 0.0
	var tint := CYAN

class Packet:
	var lane: int
	var inward: bool
	var tint: Color
	var progress: float
	var duration: float

var traces: Array[Route] = []
var components: Array[Terminal] = []
var pulses: Array[Packet] = []
var chip_status := "STANDBY"
var label_status := ""
var text_scale := 1
var title := ""
var title_size := 15
var turn_count := 0
var streamed_chars := 0
var elapsed := 0.0
var finish_shots: Array[Vector2] = []
var activity := 0.0
var charge := 0.0
var next_packet := 0.0
var flow_inward := false
var duplex := false
var redraw_time := 0.0
var last_render := 0.0
var last_stream_packet := -1.0
var stage: BoardStage
var composite := ShaderMaterial.new()
var wave_start := 0.0
var wave_inward := false
var spin := 0.0
var separation := 0.0
var serial := 0
var built_size := Vector2.ZERO
var unit := 1.0
var accent := CYAN
var target := CYAN
var dark := true
var pointer_fade := 0.0
var pending_size := Vector2.ZERO
var resize_delay := 0.0


func _ready() -> void:
	super._ready()
	stage = BoardStage.new()
	add_child(stage)
	var display := TextureRect.new()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.texture = stage.get_texture()
	composite.shader = preload("composite.gdshader")
	display.material = composite
	add_child(display)
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	on_theme_changed()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		label_status = ""
	pass


func on_theme_changed() -> void:
	dark = ThemeColor.is_dark_theme()
	composite.set_shader_parameter("paper", Colors.app_background)
	composite.set_shader_parameter("light_board", not dark)
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	finish_shots.clear()
	turn_count = 0
	streamed_chars = 0
	serial = 0
	last_stream_packet = -1.0
	pointer_fade = 0.0
	redraw_time = 0.0
	last_render = 0.0
	spin = 0.0
	separation = 0.0
	next_packet = 0.5
	charge = 1.0
	accent = CYAN
	pulses.clear()
	traces.clear()
	components.clear()
	build_board()
	phase("BOOTING", CYAN, false, 20)
	if stage != null:
		stage.reset()
		stage.render(self, 0.0)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var failed := StringUtils.is_not_blank(error_message)
	pulses.clear()
	if is_user_stop(error_message):
		phase("STOPPED", CYAN, false, 32)
		return
	phase("ERROR" if failed else "COMPLETE", FAULT if failed else MINT, false, 32)
	# Only the overlay waits. Let the last wave reach the outer contacts
	# before fading, even when the response ends in the first shot.
	if stage != null and is_visible_in_tree() and elapsed < stage.flight.illumination_time():
		finish_shots = stage.flight.finish_shots(elapsed)
		var clock := elapsed
		var wait := 0.0
		for shot in finish_shots:
			wait += maxf(0.0, shot.x - clock) / shot.y
			clock = maxf(shot.x, clock)
		wait += stage.flight.illumination_time() - clock
		await get_tree().create_timer(wait + 0.18).timeout
	pass


func fade_out_seconds() -> float:
	return 0.85


func on_turn_start(_session_id: int) -> void:
	turn_count += 1
	phase("REASONING", CYAN, true, 14)
	pass


func on_turn_end(_session_id: int) -> void:
	phase("RESPONDING", MINT, false, 12)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	streamed_chars += chunk.length()
	var reasoning := stream_kind == OpenAiClient.STREAM_KIND_REASONING
	var status := "REASONING" if reasoning else "RESPONDING"
	# Coalesce rapid token callbacks so earlier signals can reach the contacts.
	if chip_status == status and elapsed - last_stream_packet < 0.055:
		return
	last_stream_packet = elapsed
	phase(status, CYAN if reasoning else MINT, reasoning, clampi(ceili(chunk.length() / 28.0), 1, 3))
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if stage != null:
		stage.last_tool = elapsed
	var mode := tool_flow_mode(tool_name)
	serial = posmod(tool_call_id.hash(), LANES * 8)
	phase(TOOL_PHASE + tool_name, GOLD, mode == "inward", 12)
	duplex = mode == "bidirectional"
	if duplex:
		burst(true, GOLD, 12)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	phase("TOOL FAILED" if result.is_error else "TOOL COMPLETE", FAULT if result.is_error else MINT, true, 12)
	pass


func phase(status: String, tint: Color, inward: bool, count: int) -> void:
	if chip_status != status or status == "BOOTING":
		wave_start = elapsed
		wave_inward = inward
	flow_inward = inward
	duplex = false
	chip_status = status
	target = tint
	activity = 1.0
	burst(inward, tint, count)
	pass


func finished() -> bool:
	return chip_status in ["COMPLETE", "STOPPED", "ERROR"]


func burst(inward: bool, tint: Color, count: int) -> void:
	if traces.is_empty():
		return
	for i in count:
		if pulses.size() >= MAX_PULSES:
			pulses.pop_front()
		var packet := Packet.new()
		# A coprime stride spreads consecutive tokens across all eight banks.
		packet.lane = serial * 31 % traces.size()
		serial += 1
		packet.tint = tint
		packet.inward = inward
		packet.duration = 0.48 if finished() else 0.55 + traces[packet.lane].length / 1050.0
		packet.progress = -float(i) * (0.006 if finished() else 0.024)
		pulses.append(packet)
	pass


func _process(delta: float) -> void:
	if not is_visible_in_tree() or size.x <= 0 or size.y <= 0:
		return
	# Stretch the last frame during a live window drag, then rebuild once.
	if not size.is_equal_approx(built_size):
		if pending_size != size:
			pending_size = size
			resize_delay = 0.14
		resize_delay -= delta
		if resize_delay <= 0:
			build_board()
	var before := elapsed
	advance_flight(delta)
	var motion := delta
	if stage != null and elapsed > before:
		var flight := stage.flight
		motion *= (flight.board_time(elapsed) - flight.board_time(before)) / (elapsed - before)
	activity = move_toward(activity, 0.16, delta * 0.45)
	charge = move_toward(charge, 0, delta * 2.2)
	accent = accent.lerp(target, 1.0 - exp(-delta * 10))
	next_packet -= motion
	if next_packet <= 0 and not finished():
		next_packet = lerpf(0.24, 0.085, activity)
		burst(flow_inward, target, 1)
		if duplex:
			flow_inward = not flow_inward
	# Fade locally around an active pointer instead of hiding the entire chip.
	var cursor := get_local_mouse_position() / built_size
	var moving := Input.get_last_mouse_velocity().length_squared() > 1.0
	pointer_fade = move_toward(pointer_fade, 0.94 if moving else 0.0, delta * (5.0 if moving else 0.65))
	composite.set_shader_parameter("cursor_uv", cursor)
	composite.set_shader_parameter("pointer_fade", pointer_fade)
	advance_pulses(motion)
	spin += motion * (0.72 + activity * 0.57)
	var spread := 1.0 if flow_inward or duplex else 0.35
	if finished():
		spread = 0.0
	separation = lerpf(separation, spread, 1.0 - exp(-motion * 5))
	redraw_time += delta
	if redraw_time >= 1.0 / 60.0:
		stage.render(self, elapsed - last_render)
		last_render = elapsed
		redraw_time = fmod(redraw_time, 1.0 / 60.0)
	pass


## Carry any unused fraction of a frame over to the next shot. The pulse
## simulation has its own clock so UI fades stay in real time.
func advance_flight(delta: float) -> void:
	while not finish_shots.is_empty():
		var shot := finish_shots[0]
		var remaining := maxf(0.0, shot.x - elapsed) / shot.y
		if delta < remaining:
			elapsed += delta * shot.y
			return
		elapsed = maxf(elapsed, shot.x)
		delta -= remaining
		finish_shots.pop_front()
	elapsed += delta
	pass


func advance_pulses(delta: float) -> void:
	for trace in traces:
		trace.heat = move_toward(trace.heat, 0, delta * 1.4)
	for terminal in components:
		terminal.charge = move_toward(terminal.charge, 0, delta * 1.8)
	for i in range(pulses.size() - 1, -1, -1):
		var packet := pulses[i]
		if packet.progress <= 0 and packet.progress + delta / packet.duration > 0:
			if packet.inward:
				components[packet.lane].charge = 0.8
				components[packet.lane].tint = packet.tint
			else:
				charge = maxf(charge, 0.55)
		packet.progress += delta / packet.duration
		if packet.progress < 0:
			continue
		var trace := traces[packet.lane]
		trace.heat = 1.0
		trace.tint = packet.tint
		if packet.progress >= 1:
			if packet.inward:
				charge = 1.0
			else:
				var terminal := components[packet.lane]
				terminal.charge = 1.0
				terminal.tint = packet.tint
			pulses.remove_at(i)
	pass


static func display_text_for_chip(text: String) -> String:
	var normalized := text.strip_edges().replace("\n", " ")
	return normalized.right(34) if normalized.length() > 34 else normalized


static func is_informative_chip_text(text: String) -> bool:
	var meaningful := text.strip_edges()
	for symbol in [" ", "\t", "\n", ".", ",", ":", ";", "!", "?", "*", "#", "$", "%", "/", "\\", "-", "_", "=", "+", "`", "~", "'", "\""]:
		meaningful = meaningful.replace(symbol, "")
	return meaningful.length() >= 5


static func display_tool_status(tool_name: String) -> String:
	if tool_name.strip_edges().is_empty():
		var running := I18n.t(ToolVisualDisplay.RUNNING)
		return ToolVisualDisplay.generic_name() if running == ToolVisualDisplay.RUNNING else running
	return ToolVisualDisplay.upper_name(tool_name).left(20)


func counter_text() -> String:
	var pattern := I18n.t("agent.visuals.turn")
	var number := "%02d" % turn_count
	var turn := number if pattern == "agent.visuals.turn" else StringUtils.format(pattern, number)
	return turn + "   /   %05d" % streamed_chars


static func tool_flow_mode(tool_name: String) -> String:
	var normalized := tool_name.to_lower()
	for token in ["read", "get", "list", "find", "search", "open", "fetch", "load"]:
		if normalized.contains(token):
			return "inward"
	for token in ["request", "http", "network", "sync", "upload", "download"]:
		if normalized.contains(token):
			return "bidirectional"
	return "outward"


## Fan out in banks of parallel 45° tracks. The outermost pins bend first,
## leaving the inner lanes a clear run all the way to their own solder pads.
func build_board() -> void:
	built_size = size if size.x > 0 and size.y > 0 else Vector2(1280, 720)
	# Keep room for the full launch and both bends, even in a square panel.
	var short_edge := minf(built_size.x, built_size.y)
	var long_edge := maxf(built_size.x, built_size.y)
	unit = minf(short_edge / 760.0, long_edge / 1352.0)
	var half := built_size / (2 * unit)
	var previous := traces
	traces = []
	for side in 4:
		var forward := Vector2.RIGHT.rotated(side * PI / 2).round()
		var span := absf(half.dot(forward))
		for sign_y: int in [-1, 1]:
			var lateral := forward.orthogonal() * sign_y
			for lane in LANES:
				var y := (lane + 0.5) * PITCH
				var shift: float = FAN_OUT[lane]
				var bend := 127.0 + (LANES - lane) * 4.0
				var group := floori(lane / 3.0)
				var variation := posmod(side * 7 + sign_y * 5 + group * 3, 9)
				var end := span - 30.0 - variation * 9.0 - (lane % 3) * 9
				end = maxf(end, bend + shift + 24)
				var route := Route.new()
				route.add_point(forward * PIN + lateral * y)
				if shift > 0:
					route.add_point(forward * bend + lateral * y)
					route.add_point(forward * (bend + shift) + lateral * (y + shift))
				var offset := clampf(span - 390, 0, 380) * (0.09 + lane * 0.022)
				if offset > 0:
					var second := 310.0 + (LANES - lane) * 5
					route.add_point(forward * second + lateral * (y + shift))
					route.add_point(forward * (second + offset) + lateral * (y + shift + offset))
					end = maxf(end, second + offset + 18)
				var index := traces.size()
				if index < previous.size():
					route.heat = previous[index].heat
					route.tint = previous[index].tint
				else:
					components.append(Terminal.new())
				var pad := components[index]
				pad.position = forward * end + lateral * (y + shift + offset)
				route.add_point(pad.position)
				traces.append(route)
	if stage != null:
		stage.build(self)
	pass


func fit_title() -> void:
	label_status = chip_status
	if chip_status.begins_with(TOOL_PHASE):
		title = display_tool_status(chip_status.trim_prefix(TOOL_PHASE))
	else:
		# The chip is visible in standalone scenes before the locale is loaded.
		var key: String = PHASE_KEYS[chip_status]
		title = I18n.t(key)
		if title == key:
			title = chip_status
	var font := Fonts.bold()
	var available := TITLE_WIDTH * text_scale
	title_size = 15 * text_scale
	while title_size > 9 * text_scale and font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > available:
		title_size -= 1
	while font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x > available:
		title = title.trim_suffix("…").left(-1) + "…"
	pass
