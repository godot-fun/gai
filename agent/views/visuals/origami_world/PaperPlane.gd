extends RefCounted

## A dart folded from the live window. All creases share the nose. Each turn
## takes place only after the previous pair is flat, so four moving surfaces
## suffice. The shader recovers the print of the folded layers by reflection.
const FOLD_TIME := 4.25
const GLIDE_TIME := 5.35
const HOLD := 0.34
const OPEN_RATE := 0.84
const DURATION := FOLD_TIME * (1.0 + OPEN_RATE) + GLIDE_TIME + 2.0 * HOLD
const TURNS := [0.0, 1.20, 2.22, 2.94, FOLD_TIME]
const WAKE_POINTS := 24
const SAMPLE_INTERVAL := 1.0 / 22.0

var extent := Vector2.ONE
var stage := 0
var crease := 0.0
var limit := 0.0
var keel := 0.0
var bevels := PackedVector2Array()
var angles := Vector2.ZERO
var axes := PackedVector3Array()
var nose := Vector3.ZERO
var outline := PackedVector2Array()
var camera := Vector4.ZERO
var wake := PackedVector4Array()
var wake_start := 0.0
var last_frame := -1.0
var last_sample := 0.0
var wake_bounds := Rect2()
var airborne := 0.0


func _init() -> void:
	bevels.resize(3)
	axes.resize(8)
	outline.resize(11)
	wake.resize(WAKE_POINTS)
	pass


static func folding_time(time: float) -> float:
	return clampf(minf(time, (DURATION - time) / OPEN_RATE), 0.0, FOLD_TIME)


static func flight_time(time: float) -> float:
	return clampf((time - FOLD_TIME - HOLD) / GLIDE_TIME, 0.0, 1.0)


## Follow a tilted loop in perspective. The derivative of the world-space
## position steers the nose. The outside wing rises as the plane banks.
static func orbit(aspect: float, flight: float) -> Transform3D:
	var theta := TAU * flight - 0.52 * sin(TAU * flight) + 0.21
	var c := cos(theta)
	var s := sin(theta)
	var f := focal_length(aspect)
	var point := Vector2(0.315 * aspect * s, 0.225 * c - 0.115 * s - 0.022 * sin(2.0 * theta) - 0.045)
	var tangent := Vector2(0.315 * aspect * c, -0.225 * s - 0.115 * c - 0.044 * cos(2.0 * theta))
	var distance := exp(-0.375 * c + 0.105 * s) / 0.394
	var rate := 0.375 * s + 0.105 * c
	var velocity := tangent + point * rate
	var forward := Vector3(velocity.x, velocity.y, -f * rate).normalized()
	var span := Vector3(0, -0.24, 1.0).cross(forward).normalized()
	var bank := 0.09 + 0.12 * sin(theta * 2.0) + 0.16 * s + 0.25 * smoothstep(0.0, 1.0, s)
	span = span.rotated(forward, bank)
	var attitude := Basis(forward, span, forward.cross(span))
	return Transform3D(attitude, Vector3(point.x * distance, point.y * distance, f * (1.0 - distance)))


static func focal_length(aspect: float) -> float:
	return maxf(1.66, aspect * 1.14)


func configure(aspect: float, depth: float, flight: float) -> void:
	if not is_equal_approx(extent.x, aspect):
		last_frame = -1.0
	extent = Vector2(aspect, 1.0)
	var lift := smoothstep(0.0, 0.8, depth)
	airborne = smoothstep(0.0, 0.145, flight) * smoothstep(0.0, 0.215, 1.0 - flight)
	var route := orbit(aspect, flight)
	var tilt := Basis(Vector3.BACK, -0.12 * lift)
	tilt *= Basis(Vector3.UP, 0.24 * lift)
	tilt *= Basis(Vector3.RIGHT, 0.36 * lift + 0.49 * smoothstep(2.14, 3.35, depth))
	var takeoff := Basis.from_euler(Vector3(0.76, 0.86, -0.61), EULER_ORDER_ZYX)
	var view := tilt.slerp(takeoff.slerp(route.basis, airborne), smoothstep(3.28, FOLD_TIME, depth))
	nose = view.x * (aspect * 0.5) + route.origin * airborne
	fold_surfaces(depth, view)
	frame_plane(lift, depth)
	update_wake(flight)
	pass


func fold_surfaces(depth: float, view: Basis) -> void:
	var tail := atan(0.5 / extent.x)
	var first := PI * 0.25
	# Leave a distinct third turn even for a nearly square window.
	var third := maxf(PI / 16.0, tail)
	var second := maxf(PI / 8.0, third + 0.108)
	bevels[0] = Vector2.from_angle(first)
	bevels[1] = Vector2.from_angle(second)
	bevels[2] = Vector2.from_angle(third)
	var cuts := Vector4(first, second, third, atan(0.168 / extent.x))
	stage = 0
	while stage < 3 and depth >= TURNS[stage + 1]:
		stage += 1
	limit = PI * 0.5 if stage == 0 else cuts[stage - 1]
	crease = cuts[stage]
	keel = 0.115 * smoothstep(0.0, 0.64, depth) + 1.27 * smoothstep(2.78, 3.54, depth)
	for i in 2:
		var side := float(i * 2 - 1)
		var start: float = TURNS[stage]
		var end: float = TURNS[stage + 1]
		var stagger := 0.31 if stage == 0 else 0.15
		if stage == 3:
			start = 3.42
			stagger = 0.045
		angles[i] = smoothstep(start + stagger * i, end - stagger * (1 - i), depth)
		var angle := (1.20 if stage == 3 else -PI) * side * angles[i]
		var hinge := Vector3(-cos(crease), side * sin(crease), 0.0)
		var body := view * Basis(Vector3.RIGHT, side * keel)
		var flap := body * Basis(hinge, angle)
		# Local coordinates run from the nose towards the tail and outwards.
		axes[4 * i] = -body.x
		axes[4 * i + 1] = body.y * side
		axes[4 * i + 2] = -flap.x
		axes[4 * i + 3] = flap.y * side
	pass


func point_on_panel(panel: int, q: Vector2) -> Vector3:
	return nose + axes[panel * 2] * q.x + axes[panel * 2 + 1] * q.y


func cut_end(angle: float) -> Vector2:
	var direction := Vector2.from_angle(angle)
	return direction * minf(extent.x / maxf(0.000001, direction.x), 0.5 / maxf(0.000001, direction.y))


func project(point: Vector3) -> Vector2:
	return Vector2(point.x, point.y) * (camera.z * camera.w / (camera.w - point.z)) + Vector2(camera.x, camera.y)


## The corners and the intersections of all active hinges with the cut
## edges are sufficient to frame the entire sheet, even when it overlaps.
func frame_plane(lift: float, depth: float) -> void:
	camera = Vector4(0.0, 0.0, 1.0, focal_length(extent.x))
	var tail := atan(0.5 / extent.x)
	for i in 2:
		var base := i * 5
		var panel := i * 2
		outline[base] = project(nose)
		outline[base + 1] = project(point_on_panel(panel + 1, cut_end(limit)))
		outline[base + 2] = project(point_on_panel(panel + 1, cut_end(clampf(tail, crease, limit))))
		outline[base + 3] = project(point_on_panel(panel, cut_end(crease)))
		outline[base + 4] = project(point_on_panel(panel, cut_end(minf(tail, crease))))
	var stern := project(point_on_panel(0, Vector2(extent.x, 0.0)))
	outline[10] = stern
	var bounds := Rect2(stern, Vector2.ZERO)
	for p in outline:
		bounds = bounds.expand(p)
	var span := bounds.size / extent
	var scale := minf(1.0 - 0.12 * lift, (1.0 - 0.14 * lift) / maxf(span.x, span.y))
	scale = minf(lerpf(scale, 1.0, airborne), (1.0 - 0.055 * lift) / maxf(span.x, span.y))
	var takeoff := Vector2(-0.047 * extent.x, 0.06) * smoothstep(3.52, FOLD_TIME, depth)
	var target := takeoff.lerp(bounds.get_center() * scale, airborne)
	var slack := (extent * (1.0 - 0.055 * lift) - bounds.size * scale).max(Vector2.ZERO) * 0.5
	# Ease the tracking camera away from the edges on the near pass.
	var excess := (target.abs() - slack * 0.55).max(Vector2.ZERO)
	var correction := excess * excess / (slack * 0.45 + excess).max(Vector2(0.00001, 0.00001))
	var offset := target - target.sign() * correction - bounds.get_center() * scale
	camera = Vector4(offset.x, offset.y, scale, camera.w)
	pass


## Fixed-time samples of both projected wingtips. Interpolate across frames
## so a slow frame or accelerated landing doesn't leave gaps in the trails.
func update_wake(flight: float) -> void:
	var time := flight * GLIDE_TIME
	var tips := Vector4(outline[2].x, outline[2].y, outline[7].x, outline[7].y)
	tips = tips * camera.z + Vector4(camera.x, camera.y, camera.x, camera.y)
	if airborne <= 0.30 or last_frame < 0.0 or time < last_frame or time - last_frame > 0.25:
		wake.fill(tips)
		wake_start = time
		last_sample = time
	while time - last_sample >= SAMPLE_INTERVAL:
		for i in range(WAKE_POINTS - 1, 1, -1):
			wake[i] = wake[i - 1]
		last_sample += SAMPLE_INTERVAL
		wake[1] = wake[0].lerp(tips, (last_sample - last_frame) / (time - last_frame))
	wake[0] = tips
	last_frame = time
	if airborne > 0.0:
		wake_bounds = Rect2(Vector2(tips.x, tips.y), Vector2.ZERO)
		for pair in wake:
			wake_bounds = wake_bounds.expand(Vector2(pair.x, pair.y)).expand(Vector2(pair.z, pair.w))
		wake_bounds = wake_bounds.grow(0.072)
	pass


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("extent", extent)
	material.set_shader_parameter("stage", stage)
	material.set_shader_parameter("cuts", Vector4(cos(crease), sin(crease), cos(limit), sin(limit)))
	material.set_shader_parameter("bevels", bevels)
	material.set_shader_parameter("angles", angles)
	material.set_shader_parameter("keel", keel)
	material.set_shader_parameter("axes", axes)
	material.set_shader_parameter("nose", nose)
	material.set_shader_parameter("outline", outline)
	material.set_shader_parameter("camera", camera)
	material.set_shader_parameter("airborne", airborne)
	if airborne > 0.0:
		material.set_shader_parameter("wake", wake)
		var phase := (last_frame - last_sample) / SAMPLE_INTERVAL
		var span := clampf((last_frame - wake_start) / SAMPLE_INTERVAL, 0.1, WAKE_POINTS - 1)
		material.set_shader_parameter("wake_time", Vector2(phase, span))
		material.set_shader_parameter("wake_bounds", Vector4(wake_bounds.position.x, wake_bounds.position.y, wake_bounds.end.x, wake_bounds.end.y))
	pass
