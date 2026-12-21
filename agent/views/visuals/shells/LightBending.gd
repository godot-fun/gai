extends RefCounted

## Schwarzschild null rays tabulated in their orbital plane. Distances
## are measured in Schwarzschild radii. A column is a single impact
## parameter b. A row is the angle travelled, starting at infinity.
## The gas and display passes share this texture at any camera distance.
const CRITICAL := 1.5 * sqrt(3.0)
const SPREAD := 1024.0
const OUTER := 80.0
const COLUMNS := 1537
const ANGLE_STEPS := 640
const ANGLE_SPAN := 2.0 * TAU
const ANGLE_STEP := ANGLE_SPAN / ANGLE_STEPS

static var paths: ImageTexture
static var samples := PackedFloat32Array()
static var next_column := 0


static func texture() -> ImageTexture:
	if paths == null:
		prepare(COLUMNS)
	return paths


## Logarithmic spacing on both sides of the unstable photon orbit.
## Inverse of the coordinate mapping in LightBending.gdshaderinc.
static func impact_at(column: int) -> float:
	var x := 2.0 * column / (COLUMNS - 1.0) - 1.0
	var extent := OUTER - 1.0 if x > 0.0 else 1.0
	var offset := (pow(1.0 + SPREAD * extent, absf(x)) - 1.0) / SPREAD
	return CRITICAL * (1.0 + signf(x) * offset)


## Amortise the first trip's ray tracing over the earlier approach.
## A direct seek can finish the remaining columns in the same frame.
static func prepare(budget: int) -> bool:
	if paths != null:
		return true
	if samples.is_empty():
		samples.resize(COLUMNS * (ANGLE_STEPS + 2))
	var stop := mini(next_column + budget, COLUMNS)
	for column in range(next_column, stop):
		trace(samples, column, maxf(0.0001, impact_at(column)))
	next_column = stop
	if next_column < COLUMNS:
		return false
	var image := Image.create_from_data(COLUMNS, ANGLE_STEPS + 2, false, Image.FORMAT_RF, samples.to_byte_array())
	paths = ImageTexture.create_from_image(image)
	samples.clear()
	return true


## With q = b/r the geodesic reduces to q'' = -q + 1.5 q²/b.
## Integrate with fourth-order Runge–Kutta. Row zero stores the total
## deflection angle including the straight path of π. Clamp captured
## rays at the horizon and let escaping rays end in zero-filled space.
static func trace(values: PackedFloat32Array, column: int, impact: float) -> void:
	var k := 1.5 / impact
	var h := ANGLE_STEP
	var q := 0.0
	var speed := 1.0
	values[column] = ANGLE_SPAN
	for i in range(1, ANGLE_STEPS + 1):
		var a := q * (k * q - 1.0)
		var mid := q + 0.5 * h * speed
		var b := mid * (k * mid - 1.0)
		var mid2 := mid + 0.25 * h * h * a
		var c := mid2 * (k * mid2 - 1.0)
		var end := q + h * speed + 0.5 * h * h * b
		var d := end * (k * end - 1.0)
		var before := q
		q += h * (speed + h * (a + b + c) / 6.0)
		speed += h * (a + 2.0 * b + 2.0 * c + d) / 6.0
		if q <= 0.0:
			values[column] = (i - 1.0 + before / (before - q)) * h
			break
		if q >= impact:
			for j in range(i, ANGLE_STEPS + 1):
				values[(j + 1) * COLUMNS + column] = impact
			break
		values[(i + 1) * COLUMNS + column] = q
	pass
