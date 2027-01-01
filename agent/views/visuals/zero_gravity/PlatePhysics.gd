extends RefCounted

## Isolated screen-space rigid bodies. No physics nodes, gravity or contacts
## from the application's world enter this solver.
const RESTITUTION := 0.58
const WALL_RESTITUTION := 0.48
const DEPTH_GAP := 0.18
const DEPTH_SPAN_PX := 420.0
const GAP := 2.0


class Body extends RefCounted:
	var center := Vector2.ZERO
	var velocity := Vector2.ZERO
	var rotation := 0.0
	var angular_velocity := 0.0
	# Normalized distance from the back of the volume towards the viewer.
	var depth := 0.5
	var depth_velocity := 0.0
	var mass := 1.0
	var half := Vector2.ZERO
	var axis_x := Vector2.RIGHT
	var axis_y := Vector2.DOWN
	var extent := Vector2.ZERO
	var face_extent := Vector2.ZERO
	var inverse_mass := 1.0
	var inverse_inertia := 0.0
	var impact := 0.0

	func update_shape(dimensions: Vector2) -> void:
		half = dimensions * 0.5 + Vector2.ONE * GAP
		axis_x = Vector2.from_angle(rotation)
		axis_y = Vector2(-axis_x.y, axis_x.x)
		extent = axis_x.abs() * half.x + axis_y.abs() * half.y
		face_extent = extent - (axis_x.abs() + axis_y.abs()) * GAP
		inverse_mass = 1.0 / mass
		inverse_inertia = 3.0 * inverse_mass / half.length_squared()
		pass

	func radius_on(axis: Vector2) -> float:
		return half.x * absf(axis.dot(axis_x)) + half.y * absf(axis.dot(axis_y))

	## Use the middle of a face for a flat hit, the leading corner for a glancing hit.
	func support(direction: Vector2) -> Vector2:
		var x := clampf(direction.dot(axis_x) * 90.0, -1.0, 1.0)
		var y := clampf(direction.dot(axis_y) * 90.0, -1.0, 1.0)
		return axis_x * half.x * x + axis_y * half.y * y

	func speed_at(arm: Vector2, normal: Vector2) -> float:
		return velocity.dot(normal) + angular_velocity * arm.cross(normal)

	func resistance(arm: Vector2, normal: Vector2) -> float:
		var lever := arm.cross(normal)
		return inverse_mass + lever * lever * inverse_inertia

	func impulse(arm: Vector2, push: Vector2) -> void:
		velocity += push * inverse_mass
		angular_velocity += arm.cross(push) * inverse_inertia
		impact = maxf(impact, smoothstep(24.0, 160.0, push.length() * inverse_mass))
		pass

	func wall(normal: Vector2, penetration: float) -> void:
		center += normal * penetration
		var arm := support(-normal)
		var speed := speed_at(arm, normal)
		if speed < 0.0:
			impulse(arm, normal * (-speed * (1.0 + WALL_RESTITUTION) / resistance(arm, normal)))
		pass

	func confine(area: Rect2) -> void:
		var low := area.position + extent
		var high := area.end - extent
		if low.x > high.x:
			center.x = area.get_center().x
		elif center.x < low.x:
			wall(Vector2.RIGHT, low.x - center.x)
		elif center.x > high.x:
			wall(Vector2.LEFT, center.x - high.x)
		if low.y > high.y:
			center.y = area.get_center().y
		elif center.y < low.y:
			wall(Vector2.DOWN, low.y - center.y)
		elif center.y > high.y:
			wall(Vector2.UP, center.y - high.y)
		pass


## Reject disjoint bounding boxes before projecting onto both pairs of face normals.
## Resolve penetration separately from velocity so resting contacts add no energy.
static func collide(a: Body, b: Body) -> bool:
	var dz := b.depth - a.depth
	if absf(dz) >= DEPTH_GAP:
		return false
	var delta := b.center - a.center
	var reach := a.extent + b.extent
	if absf(delta.x) >= reach.x or absf(delta.y) >= reach.y:
		return false
	var normal := Vector2.ZERO
	var overlap := INF
	var reference_a := true
	for i in 4:
		var axis := a.axis_x if i == 0 else a.axis_y
		if i >= 2:
			axis = b.axis_x if i == 2 else b.axis_y
		var separation := delta.dot(axis)
		var penetration := a.radius_on(axis) + b.radius_on(axis) - absf(separation)
		if penetration <= 0.0:
			return false
		if penetration < overlap:
			overlap = penetration
			normal = axis if separation >= 0.0 else -axis
			reference_a = i < 2
	# If two already overlapping silhouettes approach along Z, separate them
	# on that axis. An XY correction here would teleport a card sideways.
	var z_overlap := DEPTH_GAP - absf(dz)
	if z_overlap * DEPTH_SPAN_PX < overlap and not is_zero_approx(dz):
		var direction := signf(dz)
		var weight := a.inverse_mass + b.inverse_mass
		a.depth -= direction * z_overlap * a.inverse_mass / weight
		b.depth += direction * z_overlap * b.inverse_mass / weight
		var approach := (a.depth_velocity - b.depth_velocity) * direction
		if approach <= 0.0:
			return false
		var exchange := direction * approach * (1.0 + RESTITUTION) / weight
		a.depth_velocity -= exchange * a.inverse_mass
		b.depth_velocity += exchange * b.inverse_mass
		return true
	var correction := normal * overlap / (a.inverse_mass + b.inverse_mass)
	a.center -= correction * a.inverse_mass
	b.center += correction * b.inverse_mass

	# Project the incident vertex onto the shared span of the two faces.
	var tangent := Vector2(-normal.y, normal.x)
	var projection := (b.center - a.center).dot(tangent)
	var ra := a.radius_on(tangent)
	var rb := b.radius_on(tangent)
	var low := maxf(-ra, projection - rb)
	var high := minf(ra, projection + rb)
	var contact := projection + b.support(-normal).dot(tangent) if reference_a else a.support(normal).dot(tangent)
	if absf(a.axis_x.dot(b.axis_y)) < 0.01 or absf(a.axis_x.dot(b.axis_x)) < 0.01:
		contact = (low + high) * 0.5
	var arm_a := normal * a.radius_on(normal) + tangent * clampf(contact, low, high)
	var arm_b := a.center + arm_a - b.center
	var closing := a.speed_at(arm_a, normal) - b.speed_at(arm_b, normal)
	if closing <= 0.0:
		return false
	var resistance := a.resistance(arm_a, normal) + b.resistance(arm_b, normal)
	var push := normal * (closing * (1.0 + RESTITUTION) / resistance)
	a.impulse(arm_a, -push)
	b.impulse(arm_b, push)
	return true


## Sweep along X; distant rows of buttons never enter the narrow phase.
static func solve(bodies: Array[Body], area: Rect2) -> void:
	bodies.sort_custom(by_left_edge)
	for index in bodies.size():
		var a := bodies[index]
		for other in range(index + 1, bodies.size()):
			var b := bodies[other]
			if b.center.x - b.extent.x >= a.center.x + a.extent.x:
				break
			collide(a, b)
	for body: Body in bodies:
		body.confine(area)
	pass


static func by_left_edge(a: Body, b: Body) -> bool:
	return a.center.x - a.extent.x < b.center.x - b.extent.x
