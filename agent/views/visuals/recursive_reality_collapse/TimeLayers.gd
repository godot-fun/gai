extends RefCounted

## The window is always live. Only four animation values and numeric event
## envelopes go into history, never screen pixels, messages or tool arguments.
## Slots match the action ids in Signals.gdshaderinc. A negative id travels out.
enum Kind { NONE, READ, SEARCH, WRITE, EDIT, COMMAND, OTHER, FAULT, TEXT, TURN }

const HZ := 30.0
const SAMPLES := 192
const MAX_DELAY := 6.0
const MAX_RETURN_SECONDS := 1.08
const MAX_SIGNALS := 32
const TRACKS := 3

class Trace:
	var owner_id: int
	var kind: int
	var started: float
	var duration: float
	var angle: float
	var reach: float
	var limit := MAX_DELAY

var now := 0.0
var history := PackedVector4Array()
var latest := Vector4.ZERO
var frame := 0
var signals_in_flight: Array[Trace] = []
var states := PackedVector4Array()
var tracks := PackedVector4Array()
var light := PackedVector2Array()
var next_angle := 0.0


func _init(plane_count: int) -> void:
	history.resize(SAMPLES)
	states.resize(plane_count)
	tracks.resize(plane_count * TRACKS)
	light.resize(plane_count)
	pass


static func family(name: String) -> Kind:
	match name:
		ReadTool.NAME, ReadImageTool.NAME, WebFetchTool.NAME:
			return Kind.READ
		GrepTool.NAME, GlobTool.NAME, ListDirTool.NAME, WebSearchTool.NAME, BrowserTool.NAME:
			return Kind.SEARCH
		WriteTool.NAME:
			return Kind.WRITE
		EditTool.NAME, DeleteTool.NAME:
			return Kind.EDIT
		BashTool.NAME, BashProcessTool.NAME, ComputerTool.NAME:
			return Kind.COMMAND
	return Kind.OTHER


## 0, 150, 350, 650 ms. Use continuous depth, not the recycling slot id.
## The rate of change of the delay increases towards the vanishing point.
static func delay(layer: float) -> float:
	var d := maxf(0.0, layer)
	if d < 3.0:
		return d * (17.0 + d * d) / 120.0
	d -= 3.0
	return minf(MAX_DELAY, 0.65 + d * (0.36666667 + 0.012 * d))


func clear() -> void:
	now = 0.0
	frame = 0
	next_angle = 0.0
	latest = Vector4.ZERO
	history.fill(Vector4.ZERO)
	states.fill(Vector4.ZERO)
	clear_signals()
	pass


func clear_signals() -> void:
	signals_in_flight.clear()
	tracks.fill(Vector4.ZERO)
	light.fill(Vector2.ZERO)
	# A queued run inherits the pose, but never the preceding tool or text.
	latest = Vector4(latest.x, latest.y, 0.0, 0.0)
	for i in history.size():
		var sample := history[i]
		history[i] = Vector4(sample.x, sample.y, 0.0, 0.0)
	pass


func detach(session_id: int) -> void:
	for i in range(signals_in_flight.size() - 1, -1, -1):
		if signals_in_flight[i].owner_id == session_id:
			signals_in_flight.remove_at(i)
	pass


## Resample the continuous motion at fixed ticks, including missed ticks.
## The last partial tick stays live even on a high refresh rate display.
func advance(delta: float, sample: Vector4) -> void:
	var end := now + delta
	var last := floori(end * HZ)
	for i in range(maxi(frame + 1, last - SAMPLES + 1), last + 1):
		var t := clampf((i / HZ - now) / maxf(delta, 0.000001), 0.0, 1.0)
		history[i % SAMPLES] = latest.lerp(sample, t)
	frame = last
	now = end
	latest = sample
	while not signals_in_flight.is_empty() and now - signals_in_flight[0].started > MAX_DELAY + 1.45:
		signals_in_flight.pop_front()
	pass


func read(seconds_ago: float) -> Vector4:
	if seconds_ago <= 0.0:
		return latest
	var tick := maxf(0.0, now - minf(seconds_ago, MAX_DELAY)) * HZ
	var i := floori(tick)
	var previous := history[i % SAMPLES]
	if i == frame:
		return previous.lerp(latest, (tick - i) / maxf(0.000001, now * HZ - i))
	return previous.lerp(history[(i + 1) % SAMPLES], tick - i)


## Offset concurrent calls around the aperture. Their return travels along
## the same path, starting at the depth reached before the tool finished.
func send(session_id: int, kind: int, duration: float, reach: float = -1.0, angle: float = -1.0) -> Trace:
	var ray := Trace.new()
	ray.owner_id = session_id
	ray.kind = kind
	ray.started = now
	ray.duration = duration
	ray.reach = reach
	if angle < 0.0:
		next_angle = fposmod(next_angle + 2.39996323, TAU)
		angle = next_angle
	ray.angle = angle
	if signals_in_flight.size() >= MAX_SIGNALS:
		signals_in_flight.pop_front()
	signals_in_flight.append(ray)
	return ray


## Turn the ray around at the same depth it has actually reached. A quick
## result should not send a second, orphaned scan all the way to the center.
func finish(session_id: int, kind: int, outbound: Trace, failed: bool) -> void:
	var angle := -1.0
	var reach := 0.65
	if outbound != null:
		angle = outbound.angle
		reach = minf(MAX_DELAY, now - outbound.started)
		outbound.limit = reach
	if failed:
		send(session_id, Kind.FAULT, 1.02, -1.0, angle)
	else:
		send(session_id, kind, 0.68, reach, angle)
	pass


func sample_plane(index: int, layer: float) -> void:
	var lag := delay(layer)
	states[index] = read(lag)
	var count := 0
	var power := 0.0
	var fault := 0.0
	var base := index * TRACKS
	for i in range(signals_in_flight.size() - 1, -1, -1):
		var ray := signals_in_flight[i]
		var start := lag
		var end := ray.reach if ray.reach >= 0.0 else ray.limit
		var gain := 1.0 - smoothstep(end, end + 0.14, lag)
		if ray.reach >= 0.0:
			# A long-running tool has already reached the innermost panes.
			# Speed up its return without dropping the deep part of the path.
			var speed := maxf(1.0, ray.reach / MAX_RETURN_SECONDS)
			start = maxf(0.0, ray.reach - lag) / speed
		var age := (now - ray.started - start) / ray.duration
		if age <= 0.0 or age >= 1.0 or gain <= 0.0:
			continue
		gain *= smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.48, 1.0, age))
		var intensity := gain * (0.35 if ray.kind == Kind.TEXT else 1.0)
		power = maxf(power, intensity)
		if ray.kind == Kind.FAULT:
			fault = maxf(fault, gain)
		# Keep active lanes packed so quiet pixels can skip the entire loop.
		if count < TRACKS:
			var id := -ray.kind if ray.reach >= 0.0 else ray.kind
			tracks[base + count] = Vector4(id, age, ray.angle, gain)
			count += 1
		elif ray.kind == Kind.FAULT and tracks[base + TRACKS - 1].x != Kind.FAULT:
			tracks[base + TRACKS - 1] = Vector4(ray.kind, age, ray.angle, gain)
	while count < TRACKS:
		tracks[base + count] = Vector4.ZERO
		count += 1
	light[index] = Vector2(power, fault)
	pass
