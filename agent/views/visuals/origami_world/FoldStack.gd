extends RefCounted

## A completed half turn leaves a rectangular stack. Keep the screen coordinates
## of its two outer faces and the number of sheets between them. The next hinge
## then rotates the whole stack, including its cut edges, in one rigid motion.
const THICKNESS := 0.0078
const TURNS := 3
const EDGES: Array[Vector2] = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
const DIRECTION_COUNT := 8  # Four starting edges, two directions along each crease.

var extent := Vector2.ONE
var footprint := Vector2.ONE
var layers := 1
var front := Vector4.ZERO
var back := Vector4.ZERO
var normal := Vector2.RIGHT
var progress := 0.0
var thickness := 0.0
var bend := 1.0
var imprints := Vector4.ZERO
var swing := Basis.IDENTITY
var view := Basis.IDENTITY
var center := Vector3.ZERO
var focal := 1.0
var offset := Vector2.ZERO
var scale := 1.0
var outline := PackedVector2Array()


func _init() -> void:
	outline.resize(12)
	pass


## A valley fold swings toward the eye. On alternate passes the first
## turn goes behind the screen and the last crosses both axes. A diagonal
## is always the last turn so its footprint can be nonrectangular.
func configure(aspect: float, travel: float, diagonal: bool, variation: int, phase: float, reverse_first: bool = false) -> void:
	extent = Vector2(aspect, 1.0)
	footprint = extent
	layers = 1
	front = Vector4(0, 0, 1, 1)
	back = front
	var across := EDGES[variation % EDGES.size()]
	var along := across.orthogonal()
	if variation >= EDGES.size():
		along = -along
	var step := 0 if diagonal else mini(floori(travel), TURNS - 1)
	var slope := 1.0 if across.x != 0.0 else 0.53
	var slant := ((across + along * slope) / extent).normalized()
	var last := slant if reverse_first else -across
	# Mirror the third crease across both earlier turns in print space.
	var reflected := last * (across + along)
	imprints = Vector4(along.x, along.y, reflected.x, reflected.y)
	normal = slant if diagonal else across
	if step >= 1:
		close_turn(across, reverse_first)
		normal = along
	if step >= 2:
		close_turn(along, false)
		normal = last
	progress = smoothstep(0.045, 0.955, travel - step)
	thickness = THICKNESS * layers
	bend = -1.0 if reverse_first and not diagonal and step == 0 else 1.0
	swing = Basis(Vector3(normal.y, -normal.x, 0.0), PI * progress * bend)
	var amount := smoothstep(0.0, 0.70, travel)
	var start := -across if reverse_first else across
	var aim := slant if diagonal else start.lerp(last, smoothstep(1.3, 2.65, travel)) + along * 0.84
	var pan := 0.55 * aim.x + 0.15 * sin(phase)
	var tilt := -0.49 * aim.y - 0.14 * cos(phase)
	var roll := -0.20 * sin(0.5 * phase) + 0.16 * aim.x
	view = Basis(Vector3.BACK, roll * amount) * Basis(Vector3.UP, pan * amount) * Basis(Vector3.RIGHT, tilt * amount)
	focal = maxf(1.72, 1.21 * aspect)
	frame_stack(amount, travel)
	pass


## The two outside faces come from opposite halves of the same print.
## Reflect only the moving half. A mountain fold swaps which face survives.
func close_turn(direction: Vector2, away: bool) -> void:
	var source := front if away else back
	var axis := Vector2(source.z, source.w)
	var half_step := footprint * direction * axis * 0.25
	var fixed := Vector2(source.x, source.y) - half_step
	var moving := Vector2(source.x, source.y) + half_step
	var mirror := axis * (Vector2.ONE - direction.abs() * 2.0)
	var stationary := Vector4(fixed.x, fixed.y, axis.x, axis.y)
	var turned := Vector4(moving.x, moving.y, mirror.x, mirror.y)
	front = stationary if away else turned
	back = turned if away else stationary
	footprint *= Vector2.ONE - direction.abs() * 0.5
	layers *= 2
	pass


func turn(point: Vector3) -> Vector3:
	var pivot := Vector3.BACK * thickness * (0.5 * bend)
	return pivot + swing * (point - pivot)


func project(point: Vector3) -> Vector2:
	var world := view * (point - center)
	return Vector2(world.x, world.y) * (scale * focal / (focal - world.z)) + offset


## Fit both prisms, including their thickness. A plane through the center
## cuts a rectangle into two quadrilaterals (triangles at opposite corners).
## Their projected convex hulls provide the exact silhouette for edge light.
func frame_stack(amount: float, travel: float) -> void:
	var half := footprint * 0.5
	var tangent := Vector2(-normal.y, normal.x)
	var tip := tangent * minf(half.x / maxf(0.000001, absf(tangent.x)), half.y / maxf(0.000001, absf(tangent.y)))
	var face := PackedVector2Array([tip, -tip])
	for corner: Vector2 in [half, -half, Vector2(half.x, -half.y), Vector2(-half.x, half.y)]:
		if corner.dot(normal) > 0.000001:
			face.append(corner)
	var midpoint := Vector3(normal.x * half.x, normal.y * half.y, 0.0) * 0.5
	center = (turn(midpoint) - midpoint) * 0.5
	scale = 1.0
	offset = Vector2.ZERO
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	var support := Vector4.ZERO
	for side in 2:
		var points := PackedVector2Array()
		for corner in face:
			for z in [-0.5, 0.5]:
				var point := Vector3(corner.x, corner.y, z * thickness)
				var p := project(turn(point) if side == 1 else Vector3(-point.x, -point.y, point.z))
				bounds = bounds.expand(p)
				var q := p / extent * 16.0
				support += Vector4(exp(-q.x), exp(-q.y), exp(q.x), exp(q.y))
				points.append(p)
		var hull := Geometry2D.convex_hull(points)
		for i in 6:
			outline[side * 6 + i] = hull[mini(i, hull.size() - 1)]
	# Ease past the instant when a turning corner overtakes the stationary
	# corner. Smooth extrema avoid a lens snap at the edge-on silhouette.
	var left := Vector2(log(support.x), log(support.y)) / -16.0
	var right := Vector2(log(support.z), log(support.w)) / 16.0
	var moving := smoothstep(0.0, 0.20, minf(progress, 1.0 - progress))
	var aim := bounds.get_center().lerp((left + right) * 0.5 * extent, moving)
	var span := (bounds.size / extent).lerp(right - left - Vector2.ONE * 0.14, moving)
	var zoom := 1.0 - 0.16 * amount + 0.36 * smoothstep(1.05, 2.90, travel)
	var limit := 0.14 * amount
	var fit := (1.0 - 0.13 * amount) / smooth_max(span.x, span.y, limit)
	var soft := 0.20 * amount
	scale = -smooth_max(-zoom, -fit, soft)
	offset = -aim * scale
	pass


func smooth_max(a: float, b: float, radius: float) -> float:
	var overlap := maxf(0.0, radius - absf(a - b))
	return maxf(a, b) + overlap * overlap / maxf(0.000001, 4.0 * radius)


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("extent", extent)
	material.set_shader_parameter("block", Vector3(footprint.x, footprint.y, thickness) * 0.5)
	material.set_shader_parameter("layers", float(layers))
	material.set_shader_parameter("front_print", front)
	material.set_shader_parameter("back_print", back)
	material.set_shader_parameter("crease", normal)
	material.set_shader_parameter("progress", progress)
	material.set_shader_parameter("imprints", imprints)
	material.set_shader_parameter("bend", bend)
	material.set_shader_parameter("swing", swing)
	material.set_shader_parameter("orientation", view)
	material.set_shader_parameter("center", center)
	material.set_shader_parameter("outline", outline)
	material.set_shader_parameter("camera", Vector4(offset.x, offset.y, scale, focal))
	pass
