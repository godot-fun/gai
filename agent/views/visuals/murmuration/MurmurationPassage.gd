extends Node2D

## Small groups cross the lens between broad turns of the main flock. The third
## coordinate is approach, used for perspective, pitch and the timing of a glide.
const Swift := preload("res://agent/views/visuals/murmuration/MurmurationSwift.gd")
const Flight := preload("res://agent/views/visuals/murmuration/MurmurationFlight.gd")
const INTERVAL := 9.43
const DURATION := 4.13
const PATHS := [
	[Vector3(-0.16, 0.79, 0.04), Vector3(0.14, 0.47, 0.27), Vector3(0.34, 0.55, 0.59),
	 Vector3(0.62, 0.69, 1.00), Vector3(0.82, 0.39, 0.38), Vector3(0.94, 0.18, 0.11), Vector3(1.16, 0.33, 0.04)],
	[Vector3(1.16, 0.53, 0.03), Vector3(0.84, 0.76, 0.15), Vector3(0.60, 0.39, 0.42),
	 Vector3(0.41, 0.23, 0.87), Vector3(0.19, 0.46, 0.77), Vector3(0.09, 0.78, 0.35), Vector3(-0.16, 0.72, 0.09)],
	[Vector3(0.63, 1.18, 0.04), Vector3(0.27, 0.77, 0.13), Vector3(0.22, 0.37, 0.34),
	 Vector3(0.42, 0.23, 0.54), Vector3(0.78, 0.55, 1.00), Vector3(0.94, 0.74, 0.68), Vector3(1.22, 0.59, 0.13)],
	[Vector3(-0.13, 0.24, 0.08), Vector3(0.25, 0.19, 0.29), Vector3(0.53, 0.40, 0.54),
	 Vector3(0.67, 0.74, 0.22), Vector3(0.45, 0.69, 0.75), Vector3(0.23, 0.39, 0.84), Vector3(-0.22, 0.47, 0.12)],
]
const OFFSETS: Array[float] = [0.0, -0.237, 0.257]
const HEIGHTS: Array[float] = [0.0, -0.187, 0.123]
const SIZES: Array[float] = [1.0, 0.41, 0.28]

var swifts: Array[Swift] = []
var roost_weight := 0.0


func _init() -> void:
	name = "ClosePass"
	for i in SIZES.size():
		var swift := Swift.new()
		swift.name = "Swift%d" % (i + 1)
		swift.visible = false
		swift.size = Vector2.ONE * 256.0
		swift.pivot_offset = swift.size * 0.5
		swifts.append(swift)
		add_child(swift)
	move_child(swifts[0], -1)
	pass


func layout(unit: float) -> void:
	for i in swifts.size():
		var pixels := clampi(ceili(unit * SIZES[i] * 0.79 / 128.0), 2, 10) * 128
		swifts[i].stage.size = Vector2i(pixels, pixels)
		swifts[i].sunlight.size = Vector2i(pixels, pixels)
	pass


func palette(teal: Color, indigo: Color, dark: bool) -> void:
	for swift: Swift in swifts:
		swift.wings.set_shader_parameter("plume", teal)
		swift.wings.set_shader_parameter("twilight", indigo)
		swift.wings.set_shader_parameter("ink", not dark)
		swift.lens.set_shader_parameter("ink", not dark)
	pass


func sample(path: Array, t: float, flight: Flight, i: int) -> Vector3:
	var last := path.size() - 1
	var u := clampf(t, 0.0, 1.0) * last
	var k := mini(floori(u), last - 1)
	# Match velocity AND acceleration at every waypoint. A jump in the
	# curvature would jerk the roll and kink both wingtip trails.
	var a: Vector3 = path[maxi(0, k - 1)]
	var b: Vector3 = path[k]
	var c: Vector3 = path[k + 1]
	var d: Vector3 = path[mini(last, k + 2)]
	var x := u - k
	var point := b + 0.5 * x * (c - a + x * (a - 2.0 * b + c))
	point -= (d - 3.0 * c + 3.0 * b - a) * (x * x * x * (x - 1.0) * (x - 1.5))
	var unit := minf(flight.sky.x, flight.sky.y)
	var pos := Vector2(point.x, point.y) * flight.sky + Vector2(0.0, flight.top)
	pos.y += unit * HEIGHTS[i] * (0.76 + 0.42 * cos(9.4 * t + i))
	var roost := flight.anchor + flight.split * float(i == 1)
	pos += (roost - flight.sky * 0.5) * (roost_weight * 0.52 * sin(PI * t))
	return Vector3(pos.x, pos.y, clampf(point.z, 0.0, 1.0))


func fly(flight: Flight, departure: float, breeze: Vector3) -> void:
	# The roost dissolves as tools end. Keep the takeoff tangent fixed
	# through this change, including when it points almost straight down.
	if departure <= 0.0:
		roost_weight = flight.gathering
	var time := flight.clock + 0.34
	var cycle := floori((time - departure) / INTERVAL)
	var path: Array = PATHS[(cycle + flight.opening) % PATHS.size()]
	var unit := minf(flight.sky.x, flight.sky.y)
	var start := fmod(time - departure, INTERVAL)
	for i in swifts.size():
		var swift := swifts[i]
		var t := (start + OFFSETS[i]) / DURATION
		swift.visible = t > 0.0 and t < 1.0 and departure < 0.85
		if not swift.visible:
			continue
		var point := sample(path, t, flight, i)
		var a := point - sample(path, t - 0.032, flight, i)
		var b := sample(path, t + 0.032, flight, i) - point
		var direction := Vector2(a.x + b.x, a.y + b.y)
		var turn := Vector2(a.x, a.y).angle_to(Vector2(b.x, b.y))
		if departure > 0.0:
			var velocity := direction / (0.064 * DURATION)
			var arc := climb(velocity, unit, departure, i)
			point.x += arc.origin.x
			point.y += arc.origin.y
			direction = arc.x
			var bank_rate := direction.cross(arc.y) / maxf(0.001, direction.length_squared())
			turn = lerpf(turn, bank_rate * 0.032 * DURATION, smoothstep(0.0, 0.14, departure))
			turn *= 1.0 - smoothstep(0.31, 0.45, departure)
		var steer := clampf(2.24 * turn, -1.0, 1.0)
		var bank := -0.98 * steer + 0.24 * sin(7.1 * t + 1.7 * i) - 0.19
		var pitch := clampf((a.z + b.z) * 2.0, -0.61, 0.61)
		pitch = lerpf(pitch, -0.27, smoothstep(0.0, 0.57, departure))
		var phase := time * (17.1 + 1.08 * i) + 1.24 * i + 0.85 * sin(3.0 * time)
		var glide := smoothstep(0.43, 0.93, point.z)
		var power := (0.84 - 0.72 * glide) * (0.79 + 0.21 * cos(5.8 * time + i))
		# Counter the wing stroke with a small reaction through the breast.
		pitch += 0.054 * power * cos(phase - 0.34)
		bank += 0.059 * power * sin(0.5 * phase)
		swift.rotation = direction.angle()
		swift.key = Vector3(sin(swift.rotation + 0.46) * 0.62, cos(swift.rotation + 0.46) * 0.62, 0.78).normalized()
		swift.pose(phase, power, steer, time, bank, pitch)
		var center := Vector2(point.x, point.y)
		center += direction.normalized().orthogonal() * sin(phase - 0.42) * power * unit * 0.0078 * SIZES[i]
		var offset := center - Vector2(breeze.x, breeze.y)
		center += offset * 0.78 * breeze.z * (1.0 - smoothstep(0.0, 0.33 * unit, offset.length()))
		var diameter := unit * SIZES[i] * (0.036 + (0.382 if i == 0 else 0.31) * point.z * point.z)
		diameter *= 1.0 - 0.54 * smoothstep(0.09, 0.55, departure)
		swift.scale = Vector2.ONE * diameter / swift.size.x
		swift.position = center - swift.pivot_offset
		var vertical := Vector2(sin(swift.rotation), cos(swift.rotation)) * diameter
		var clearance := Vector3(vertical.x, vertical.y, center.y - flight.top) / (0.021 * unit)
		swift.lens.set_shader_parameter("height_above_toolbar", clearance)
		var reveal := smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.86, 1.0, t))
		reveal *= smoothstep(flight.top, flight.top + 0.14 * unit, center.y)
		swift.modulate.a = reveal * (0.48 + 0.52 * point.z) * (1.0 - smoothstep(0.31, 0.85, departure))
		swift.wings.set_shader_parameter("sun", 0.22 + 0.16 * sin(time * 3.81 + i) + 0.64 * smoothstep(0.0, 0.5, departure))
		swift.lens.set_shader_parameter("aperture", Vector2(clampf(2.0 / diameter, 0.001, 0.042), point.z))
	pass


## Integrate a quadratic Bézier in velocity space, returning displacement
## and its first two derivatives. The middle vector carries the bird around
## the turn even if it was diving straight down when the answer ended.
func climb(velocity: Vector2, unit: float, age: float, index: int) -> Transform2D:
	const RISE := 0.45
	var side := 1.0 if velocity.x >= -0.001 * unit else -1.0
	var target := Vector2(side * (0.78 + 0.16 * index), -1.96) * unit
	var heading := velocity.normalized()
	var via := (heading + target.normalized()).normalized() * clampf(velocity.length() * 1.48, 0.37 * unit, 1.66 * unit)
	var t := minf(RISE, age)
	var u := t / RISE
	var a := 2.0 * (via - velocity)
	var b := velocity - 2.0 * via + target
	var offset := t * (velocity + u * (0.5 * a + u * b / 3.0)) + (age - t) * target
	var speed := velocity + u * (a + u * b)
	var acceleration := (a + 2.0 * u * b) / RISE if age < RISE else Vector2.ZERO
	return Transform2D(speed, acceleration, offset)
