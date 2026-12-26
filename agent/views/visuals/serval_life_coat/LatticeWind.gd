extends RefCounted

## The first row of the wind map carries the leading hem, centre, trailing
## hem and lift velocity. The second carries the wind envelope, two bending
## responses and the slower recoil of the loose selvedge.
const STEPS := 2048
const STIFFNESS := Vector3(167.0, 88.0, 46.0)
const DRAG := Vector3(14.7, 7.8, 4.25)
const EXPOSURE := Vector3(1.0, 0.74, 0.29)

## Peak time, duration scale and relative pressure. Follow each long lift
## with a lighter breath. Leave room for the free hem to fall in between.
const GUSTS := [
	Vector3(1.07, 0.465, 1.09), Vector3(1.96, 0.215, 0.435), Vector3(2.64, 0.31, 0.24),
	Vector3(4.34, 0.53, 0.88), Vector3(5.39, 0.36, 0.81), Vector3(6.77, 0.34, 0.36),
	Vector3(8.32, 0.39, 0.91), Vector3(9.26, 0.21, 0.32), Vector3(11.29, 0.52, 1.04),
	Vector3(13.08, 0.33, 0.41), Vector3(14.83, 0.62, 0.61), Vector3(16.57, 0.47, 0.87),
	Vector3(18.71, 0.41, 0.58), Vector3(20.68, 0.33, 0.61), Vector3(21.32, 0.24, 0.28),
]

var period: float
var lift := PackedVector4Array()
var wake := PackedVector4Array()
var travel := PackedFloat32Array()


func _init(seconds: float) -> void:
	period = seconds
	lift.resize(STEPS)
	wake.resize(STEPS)
	travel.resize(STEPS)
	var dt := period / STEPS
	var pressure := PackedFloat32Array()
	pressure.resize(STEPS)
	var mean := 0.0
	for gust: Vector3 in GUSTS:
		var center := roundi(gust.x / dt)
		var reach := ceili(4.0 * gust.y / dt)
		for j in range(center - reach, center + reach + 1):
			# Rise quickly, then let the pressure drain away more slowly.
			var u := (j * dt - gust.x) / gust.y
			u /= 1.0 + 0.27 * tanh(2.0 * u)
			var push := gust.z * exp(-u * u)
			pressure[posmod(j, STEPS)] += push
			mean += push / STEPS
	solve_response(pressure, mean, dt)
	pass


## Three coupled masses carry the large motion. Two lighter damped modes
## respond to the rate at which air arrives, producing successively smaller
## creases even after the pressure has fallen. Discard the settling period.
func solve_response(pressure: PackedFloat32Array, mean: float, dt: float) -> void:
	var height := Vector3.ZERO
	var velocity := Vector3.ZERO
	var bend := Vector3.ZERO
	var rate := Vector3.ZERO
	var envelope := 0.0
	var distance := 0.0
	for i in range(-STEPS, STEPS):
		var push := pressure[i]
		var lead := height.y - height.x
		var trail := height.z - height.y
		var tension := Vector3(lead, trail - lead, -trail) * 31.0
		var force := STIFFNESS * (EXPOSURE * (push - mean) - height) + tension - velocity * DRAG
		velocity += force * dt
		height += velocity * dt
		envelope += (push - envelope) * (3.82 * dt)
		rate.x += (105.0 * (push - bend.x) - 3.25 * rate.x) * dt
		bend.x += rate.x * dt
		rate.y += (266.0 * (0.18 * rate.x - bend.y) - 4.2 * rate.y) * dt
		bend.y += rate.y * dt
		# The light hem rolls up after the main pressure peak has passed.
		rate.z += (46.0 * (envelope - bend.z) - 3.15 * rate.z) * dt
		bend.z += rate.z * dt
		if i >= 0:
			lift[i] = Vector4(height.x, height.y, height.z, velocity.y * 0.23)
			var recoil := 1.45 * (bend.z - envelope) - 0.094 * rate.z
			wake[i] = Vector4(envelope, rate.x * 0.21, rate.y * 0.077, recoil)
			travel[i] = distance
			distance += dt * 0.29 * (envelope / mean - 1.0)
	pass


## Integrating speed gives a continuous offset. Sampling it by phase keeps
## seeks, resizes and slow motion on the same trajectory as normal playback.
func travel_offset(time: float) -> float:
	var sample := fposmod(time, period) * STEPS / period
	var index := floori(sample)
	return lerpf(travel[index % STEPS], travel[(index + 1) % STEPS], sample - index)
