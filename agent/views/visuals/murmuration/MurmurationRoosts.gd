extends RefCounted

## Two broad streams reach the most distant tools. Smaller, distinct sites
## get local turns of their own. Keep a site's index until the last birds
## have left it, so adding/removing another call cannot teleport a flock.
const SITES := 12
const STRIDE := 23
const PULL := 1.48
const RELEASE := 1.93

var active := false
var nearby: Array[Vector2] = []
var pending: Array[Vector2] = []
var circles := PackedVector4Array()


func _init() -> void:
	circles.resize(SITES)
	pass


func reset() -> void:
	circles.fill(Vector4.ZERO)
	active = false
	nearby.clear()
	pending.clear()
	pass


func assign(calls: Array[Vector2], first: Vector2, second: Vector2) -> void:
	nearby.clear()
	pending.clear()
	for point in calls:
		if not nearby.has(point):
			nearby.append(point)
	for point in nearby:
		if point != first and point != second:
			pending.append(point)
	for i in SITES:
		var turn := circles[i]
		var site := Vector2(turn.x, turn.y)
		if pending.has(site):
			pending.erase(site)
			circles[i].w = PULL
		elif turn.z > 0.0:
			circles[i].w = -RELEASE
		else:
			circles[i] = Vector4.ZERO
	pass


func advance(delta: float) -> void:
	if not active and pending.is_empty():
		return
	active = false
	for i in SITES:
		var turn := circles[i]
		if turn.z <= 0.0 and not pending.is_empty():
			var site: Vector2 = pending.pop_front()
			turn = Vector4(site.x, site.y, 0.0, PULL)
		turn.z = clampf(turn.z + delta * turn.w, 0.0, 1.0)
		if turn.z > 0.0:
			active = true
		circles[i] = turn if turn.z > 0.0 else Vector4.ZERO
	pass


## Give all live sites a local influence, even when many calls share a target.
func nearest(pos: Vector2, extent: Vector2, preferred: Vector2) -> Vector2:
	if nearby.size() < 3:
		return preferred
	var winner := preferred
	var best := preferred.distance_squared_to(pos)
	for point in nearby:
		var candidate := point * extent
		var d := candidate.distance_squared_to(pos)
		if d < best:
			winner = candidate
			best = d
	return winner


func steer(index: int, pos: Vector2, extent: Vector2, unit: float, desired: Vector2) -> Vector2:
	var group := index % STRIDE
	if not active or group >= SITES:
		return desired
	var turn := circles[group]
	if turn.z <= 0.0:
		return desired
	var offset := Vector2(turn.x, turn.y) * extent - pos
	var radial := offset.normalized()
	var side := 1.0 if group % 2 == 0 else -1.0
	var swirl := radial * (offset.length() - 0.14 * unit) * 3.6 + radial.orthogonal() * unit * side * 0.41
	return desired.lerp(swirl, smoothstep(0.0, 1.0, turn.z))
