extends RefCounted

## Reserve all sockets, even for a run that never calls a tool. The first
## pair sits closest to the equator, then the two banks fill outwards.
const MAX_PODS := 8
const ROWS := [-0.5, 0.5, -1.5, 1.5]
const SOCKET_RADIUS := 1.30

var viewport := Vector2.ZERO
var center := Vector2.ZERO
var radius := 0.0
var line_scale := 1.0
var stacked := false
var rects: Array[Rect2] = []
var paths: Array[PackedVector2Array] = []
var travel: Array[PackedFloat32Array] = []
var contacts := PackedVector2Array()
var bearings := PackedFloat32Array()
var label_size := 0
var revision := 0


func fit(view: Vector2) -> void:
	if viewport == view and label_size == Typography.label_medium:
		return
	revision += 1
	viewport = view
	label_size = Typography.label_medium
	stacked = view.x < view.y * 1.18 or (view.x < 680.0 and view.y > view.x * 0.72)
	rects.resize(MAX_PODS)
	paths.resize(MAX_PODS)
	travel.resize(MAX_PODS)
	contacts.resize(MAX_PODS)
	bearings.resize(MAX_PODS)
	center = (view * 0.5).round()
	if stacked:
		fit_stacked(view)
	else:
		fit_wide(view)
	line_scale = clampf(radius / 214.0, 1.0, 2.12)
	for slot in MAX_PODS:
		var rect := rects[slot]
		var sign_x := -1.0 if slot % 2 == 0 else 1.0
		var y := (rect.get_center().y - center.y) / radius
		var direction := Vector2(sign_x, y * 0.53).normalized()
		var port := rect.get_center() - Vector2.RIGHT * sign_x * rect.size.x * 0.5
		if stacked:
			var x := 0.80 if slot < 4 else 1.67
			direction = Vector2(sign_x * x, signf(y)).normalized()
			port = rect.get_center() - Vector2.DOWN * signf(y) * rect.size.y * 0.5
			if slot >= 4:
				port.x = rect.position.x if sign_x < 0.0 else rect.end.x
				port.y = rect.get_center().y
		contacts[slot] = port - rect.position
		bearings[slot] = direction.angle()
		var socket := center + direction * SOCKET_RADIUS * radius
		var path := connect_socket(socket, port, slot >= 4)
		paths[slot] = path
		var lengths := PackedFloat32Array([0.0])
		for i in range(1, path.size()):
			lengths.append(lengths[-1] + path[i - 1].distance_to(path[i]))
		travel[slot] = lengths
	pass


func fit_wide(view: Vector2) -> void:
	radius = maxf(1.0, floorf(minf(view.x * 0.144, view.y * 0.216)))
	var span := minf(view.x, view.y * 2.14)
	var width := roundf(minf(span * 0.222, maxf(span * 0.204, label_size * 17.0)))
	var height := roundf(minf(radius * 0.52, maxf(radius * 0.472, label_size * 5.0)))
	# Keep the globe-facing ports fixed and preserve readability in small windows.
	var pod_scale := 1.0 - 0.2 * smoothstep(1200.0, 1920.0, span)
	var pod_size := (Vector2(width, height) * pod_scale).round()
	var spacing := radius * 0.634
	for slot in MAX_PODS:
		var x := span * 0.452 - width + pod_size.x * 0.5
		if slot >= 4:
			x -= span * 0.014
		var offset := Vector2(-x if slot % 2 == 0 else x, ROWS[slot / 2] * spacing)
		rects[slot] = Rect2((center + offset - pod_size * 0.5).round(), pod_size)
	pass


## Two rows above and below the projection keep long names usable in portrait.
func fit_stacked(view: Vector2) -> void:
	radius = maxf(1.0, floorf(minf(view.x * 0.212, view.y * 0.129)))
	var zone := view.y * 0.5 - 2.08 * radius
	var gap := roundf(minf(view.x * 0.025, zone * 0.075))
	var side := roundf(minf(view.x * 0.435, maxf(radius * 3.65, 130.0)))
	var height := roundf(minf(zone * 0.38, maxf(label_size * 4.85, radius * 0.58)))
	var row_y := roundf(radius * 2.08 + zone * 0.5 - (height + gap) * 0.5)
	for slot in MAX_PODS:
		var sign_x := -1.0 if slot % 2 == 0 else 1.0
		var sign_y := -1.0 if (slot / 2) % 2 == 0 else 1.0
		var offset := Vector2((side + gap) * 0.5 * sign_x, (row_y + (height + gap if slot >= 4 else 0.0)) * sign_y)
		var pod_size := Vector2(side, height)
		rects[slot] = Rect2((view * 0.5 + offset - pod_size * 0.5).round(), pod_size)
	pass


func connect_socket(socket: Vector2, port: Vector2, outside: bool) -> PackedVector2Array:
	if stacked:
		if outside:
			var shoulder_x := port.x + (port.x - center.x) * 0.061
			var shoulder := Vector2(shoulder_x, socket.y + clampf(port.y - socket.y, -radius * 1.4, radius * 1.4) * 0.21)
			return PackedVector2Array([socket, shoulder, Vector2(shoulder_x, port.y), port])
		var rail := center.x + (port.x - center.x) * 1.36
		var sign_y := signf(port.y - center.y)
		var offset := center.y + sign_y * radius * 1.31
		var turn := minf(absf(rail - port.x), absf(port.y - offset) * 0.44)
		return PackedVector2Array([socket, Vector2(rail, offset), Vector2(rail, port.y - sign_y * turn), port])
	var diff := port - socket
	var elbow := minf(absf(diff.y), absf(diff.x) * 0.56)
	var kink := Vector2(signf(diff.x) * elbow, diff.y)
	var mid := socket + Vector2((diff.x - kink.x) * 0.37, 0.0)
	return PackedVector2Array([socket, mid, mid + kink, port])


## All panels share the same dimensions. The center of the socket is a
## known distance from the inward-facing edge on either side of the globe.
func icon_inset() -> float:
	var size := rects[0].size
	if size.y < 36.0 or size.x < 147.0:
		return 0.0
	return roundf(minf(size.y * 0.501, size.x * 0.162))


func icon_position(slot: int) -> Vector2:
	var inset := icon_inset()
	if inset == 0.0:
		return paths[slot][-1]
	var rect := rects[slot]
	return Vector2(rect.end.x - inset if slot % 2 == 0 else rect.position.x + inset, rect.get_center().y)


func text_rect(slot: int) -> Rect2:
	var rect := rects[slot]
	var pad := roundf(minf(rect.size.y * 0.166, rect.size.x * 0.054))
	var inward := maxf(pad, roundf(icon_inset() * 2.04))
	var offset := pad if slot % 2 == 0 else inward
	return Rect2(rect.position + Vector2.RIGHT * offset, Vector2(rect.size.x - pad - inward, rect.size.y))
