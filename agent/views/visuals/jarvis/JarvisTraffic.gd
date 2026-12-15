class_name JarvisTraffic
extends RefCounted

## Each route has separate request and response lanes. Packets keep their
## direction and velocity through a phase change. A result is only launched
## by a real completion and cannot be displaced by a subsequent token.
const HUBS := OrbGrowth.HUBS
const TRANSIT := 0.49
const KIND_STREAM := 0.0
const KIND_TOOL := 1.0
const KIND_ERROR := -1.0

var load_count := PackedInt32Array()
var light := PackedFloat32Array()
var extension := PackedFloat32Array()
var age := PackedFloat32Array()
var request := PackedVector4Array()
var response := PackedVector4Array()
var pending: Array[Array] = []
var next_probe := PackedFloat32Array()
var flash := 0.0
var last_arrival := -1
var sequence := 0
var credit := 0.0
var inbound := true


func _init() -> void:
	load_count.resize(HUBS)
	light.resize(HUBS)
	extension.resize(HUBS)
	age.resize(HUBS)
	request.resize(HUBS)
	response.resize(HUBS)
	next_probe.resize(HUBS)
	for i in HUBS:
		pending.append([])
	reset()
	pass


func reset() -> void:
	load_count.fill(0)
	light.fill(0.0)
	extension.fill(0.0)
	age.fill(0.0)
	next_probe.fill(0.0)
	request.fill(Vector4.ZERO)
	response.fill(Vector4.ZERO)
	for lane in pending:
		lane.clear()
	flash = 0.0
	last_arrival = -1
	sequence = 0
	credit = 0.0
	pass


## Prefer the least occupied sector, then maximize distance to other calls.
## In-flight results reserve their own path even during a fast sequence of calls.
func open(tool_name: String, spin: float) -> int:
	var preferred := posmod(tool_name.hash(), HUBS)
	var selected := preferred
	var best := -INF
	for n in HUBS:
		var i := (preferred + n) % HUBS
		var gap := HUBS
		for j in HUBS:
			if load_count[j] > 0:
				gap = mini(gap, mini(absi(i - j), HUBS - absi(i - j)))
		# Leave a third sector free when picking the second of a parallel group.
		var direction := i * TAU / HUBS + spin
		var facing := 0.16 * sin(direction) + 0.29 * absf(cos(direction))
		var score := minf(gap, 4.0) - 16.0 * load_count[i] - 0.65 * extension[i] + facing - 0.014 * n
		if score > best:
			selected = i
			best = score
	load_count[selected] += 1
	light[selected] = maxf(0.44, light[selected])
	age[selected] = 0.0
	next_probe[selected] = 1.18 + 0.067 * selected
	request[selected] = Vector4(0.0, 2.38, KIND_TOOL, 1.0)
	return selected


func close(hub: int, failed: bool, detached: bool = false) -> void:
	if load_count[hub] <= 0:
		return
	load_count[hub] -= 1
	if not detached:
		# Even a synchronous result has time to leave the satellite before
		# it folds up. Coalesce bursts only beyond the visible queue depth.
		var kind := KIND_ERROR if failed else KIND_TOOL
		if pending[hub].size() < 3:
			pending[hub].append(kind)
		elif failed:
			pending[hub][-1] = KIND_ERROR
	elif load_count[hub] == 0:
		request[hub] = Vector4.ZERO
	pass


func feed(chars: int, reasoning: bool) -> void:
	if chars == 0:
		return
	inbound = reasoning
	credit = minf(credit + 0.63 + sqrt(float(chars)) * 0.24, 4.0)
	pass


func send_input() -> void:
	for i in [1, 4, 7, 10]:
		if load_count[i] == 0 and absf(request[i].z) < 0.5:
			request[i] = Vector4(1.0, -1.47 - 0.03 * i, KIND_STREAM, 0.92)
	pass


func advance(delta: float, deployment: float, image: Image) -> void:
	flash *= exp(-6.4 * delta)
	last_arrival = -1
	if credit >= 0.6 and deployment > 0.43:
		for i in HUBS:
			sequence = (sequence + 5) % HUBS
			if request[sequence].w > 0.0 or load_count[sequence] > 0:
				continue
			var speed := 1.27 + minf(1.03, 0.23 * credit)
			request[sequence] = Vector4(1.0 if inbound else 0.0, -speed if inbound else speed, KIND_STREAM, 1.0)
			credit = maxf(0.0, credit - 1.0)
			break
	for i in HUBS:
		age[i] += delta
		var active := load_count[i] > 0
		# An occasional low-energy probe indicates an open tool, never progress.
		if active and age[i] > next_probe[i]:
			next_probe[i] = age[i] + 1.41 + 0.045 * i
			request[i] = Vector4(0.0, 1.33, KIND_TOOL, 0.69)
		if response[i].w == 0.0 and not pending[i].is_empty() and age[i] >= 0.285 and deployment > 0.44:
			response[i] = Vector4(1.0, -1.0 / TRANSIT, pending[i].pop_front(), 1.0)
		if deployment > 0.4:
			request[i] = travel(request[i], delta, i, false)
			response[i] = travel(response[i], delta, i, true)
		var returning := response[i].w > 0.0 or not pending[i].is_empty()
		var extend := active or returning
		extension[i] = move_toward(extension[i], 1.0 if extend else 0.0, delta * (3.12 if extend else 2.08))
		light[i] = move_toward(light[i], 1.0 if active else 0.0, delta * 3.4)
		var docked := smoothstep(0.0, 1.0, extension[i])
		image.set_pixel(i, 1, Color(light[i], docked, float(active), age[i]))
		var outgoing := request[i]
		var incoming := response[i]
		image.set_pixel(i, 2, Color(outgoing.x, outgoing.y, outgoing.z, outgoing.w))
		image.set_pixel(i, 3, Color(incoming.x, incoming.y, incoming.z, incoming.w))
	pass


func travel(packet: Vector4, delta: float, hub: int, result: bool) -> Vector4:
	if packet.w == 0.0:
		return packet
	packet.x += delta * packet.y
	if packet.x >= 0.0 and packet.x <= 1.0:
		return packet
	# A successful response on a later lane must not mask a simultaneous fault.
	if result and (last_arrival < 0 or packet.z < flash):
		last_arrival = hub
		flash = packet.z
	return Vector4.ZERO
