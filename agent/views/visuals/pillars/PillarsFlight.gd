extends RefCounted

## Local units are tenths of an exterior unit. The origin is inside the middle
## column, at the centre of the protostar. Keys are one second apart. Depth
## always increases, even when the camera turns into the star.
const ORIGIN := Vector3(0.095, 0.085, 0.34)
const PATH := [
	Vector3(-0.95, 0.55, -35.50), Vector3(1.72, 1.00, -33.00), Vector3(3.60, 1.18, -27.40),
	Vector3(3.45, 0.40, -20.20), Vector3(1.95, -0.08, -13.10), Vector3(0.45, -0.50, -7.60),
	Vector3(-0.52, -0.18, -4.28), Vector3(-0.50, 0.14, -2.45), Vector3(-0.255, 0.164, -1.572),
	Vector3(-0.049, 0.088, -1.092), Vector3(0.068, 0.027, -0.771), Vector3(0.106, -0.036, -0.536),
	Vector3(0.046, -0.062, -0.379), Vector3(-0.014, -0.013, -0.258), Vector3(-0.072, 0.028, -0.170),
	Vector3(-0.069, 0.015, -0.083), Vector3(-0.048, 0.008, -0.04), Vector3(-0.0324, 0.004, -0.0291),
	Vector3(-0.019, -0.001, -0.026), Vector3(-0.014, 0.002, -0.0226), Vector3(-0.011, 0.004, -0.018),
	Vector3(-0.01, 0.001, -0.0136), Vector3(-0.0062, -0.0016, -0.0108), Vector3(-0.0038, -0.001, -0.0084),
	Vector3(-0.0036, 0.00035, -0.0069), Vector3(-0.0037, 0.00065, -0.0054), Vector3(-0.00275, -0.00008, -0.0039),
	Vector3(-0.00144, -0.00027, -0.00234), Vector3(-0.00069, -0.00004, -0.00114), Vector3(-0.0003, 0.00003, -0.00046),
	Vector3(0.0, 0.0, 0.0), Vector3(0.00085, 0.0001, 0.0015), Vector3(0.005, 0.0006, 0.0085),
	Vector3(0.0175, -0.0031, 0.038), Vector3(0.011, -0.012, 0.132),
	Vector3(0.105, -0.046, 0.340), Vector3(0.140, -0.110, 0.636),
	Vector3(-0.020, -0.15, 1.12), Vector3(-0.34, -0.03, 1.94), Vector3(-0.72, 0.13, 3.65),
	Vector3(-0.68, 0.35, 6.50)
]
## Off-axis projection centre and bank in radians. Aim drifts ahead of the
## dolly on turns. The last inward roll centres the point of ignition.
const FRAMING := [
	Vector3(0.0, -0.0436, 0.0), Vector3(-0.060, -0.050, -0.031), Vector3(-0.130, -0.064, -0.056),
	Vector3(-0.160, -0.035, -0.082), Vector3(-0.126, 0.003, -0.036), Vector3(-0.035, 0.083, 0.035),
	Vector3(0.092, 0.038, 0.129), Vector3(0.178, -0.050, 0.199), Vector3(0.140, -0.065, 0.213),
	Vector3(0.105, -0.078, 0.117), Vector3(-0.050, -0.025, -0.020), Vector3(-0.130, 0.065, -0.144),
	Vector3(-0.100, 0.111, -0.200), Vector3(0.049, 0.044, -0.152), Vector3(0.200, -0.085, -0.040),
	Vector3(0.390, -0.108, 0.160), Vector3(0.456, -0.082, 0.323), Vector3(0.309, -0.094, 0.512),
	Vector3(0.04, -0.018, 0.495), Vector3(0.119, -0.175, 0.18), Vector3(0.007, -0.145, -0.168),
	Vector3(-0.083, -0.02, -0.393), Vector3(-0.08, 0.09, -0.212), Vector3(0.035, 0.196, 0.167),
	Vector3(0.029, 0.045, 0.475), Vector3(0.016, -0.125, 0.56), Vector3(-0.033, -0.096, 0.31),
	Vector3(-0.062, 0.037, -0.052), Vector3(0.008, 0.071, -0.435), Vector3(0.026, -0.033, -0.65),
	Vector3(-0.002, -0.01, -0.552), Vector3(-0.034, 0.071, -0.277), Vector3(-0.012, -0.085, 0.178),
	Vector3(0.065, -0.072, 0.4), Vector3(0.13, -0.081, 0.223),
	Vector3(0.140, -0.010, -0.130), Vector3(-0.086, 0.110, -0.245),
	Vector3(-0.018, 0.090, -0.180), Vector3(0.095, 0.031, -0.088), Vector3(0.067, -0.021, -0.020)
]
const DURATION := 40.0
const CORE_SECONDS := 30.0
const SUN_RADIUS := 0.043
const DIVE_YAW := 0.548
const REFRAME_SECONDS := DURATION - 6.0
## The opening at the far end frames another group of distant pillars. Place
## that vista independently while the first one is hidden by the dense core.
const DISTANT := [
	Vector3(0.71, -0.44, -4.90), Vector3(0.53, -0.46, -4.62), Vector3(0.15, -0.39, -4.32),
	Vector3(-0.25, -0.26, -4.00), Vector3(-0.40, -0.09, -3.68), Vector3(-0.26, 0.07, -3.42),
	ORIGIN + PATH[0] * 0.1, ORIGIN + PATH[1] * 0.1
]


static func sample_track(keys: Array, seconds: float, loop: bool = false) -> Vector3:
	var index := floori(seconds)
	var last := keys.size() - 1
	var a: Vector3 = keys[index]
	var b: Vector3 = keys[(index + 1) % keys.size()]
	var previous: Vector3 = keys[index - 1] if loop or index > 0 else 2.0 * a - b
	var following: Vector3 = keys[(index + 2) % keys.size()] if loop or index + 2 <= last else 2.0 * b - a
	return a.cubic_interpolate(b, previous, following, seconds - float(index))


## Evaluate the spline only once per frame, outside both fragment passes.
static func apply(phase: float, gas: ShaderMaterial, sky: ShaderMaterial) -> void:
	var seconds := fposmod(phase, 1.0) * DURATION
	var eye := sample_track(PATH, seconds)
	var shutter := sample_track(PATH, maxf(seconds - 1.0 / 92.0, 0.0))
	sky.set_shader_parameter("travel", eye - shutter)
	var horizon := ORIGIN + eye * 0.1 if seconds < REFRAME_SECONDS else sample_track(DISTANT, seconds - REFRAME_SECONDS)
	var framing := sample_track(FRAMING, seconds, true)
	var wide := smoothstep(1.0, 8.5, seconds) * (1.0 - smoothstep(DURATION - 4.0, DURATION, seconds))
	# Bank toward the centre and open the lens as the photosphere closes
	# over us. Release the yaw only once the core is behind the camera.
	var turn := smoothstep(15.72, 17.45, seconds) * (1.0 - smoothstep(32.25, 33.98, seconds))
	var heading := Vector2.from_angle(DIVE_YAW * turn)
	var axis := Vector2.from_angle(DIVE_YAW)
	var immersion := smoothstep(16.17, 18.15, seconds) * (1.0 - smoothstep(32.55, 34.0, seconds))
	var squeeze := smoothstep(22.8, 25.65, seconds) * (1.0 - smoothstep(26.5, 29.5, seconds))
	var focal := lerpf(2.45, 1.34, wide) - 0.19 * immersion + 0.31 * squeeze
	for material: ShaderMaterial in [gas, sky]:
		material.set_shader_parameter("eye_local", eye)
		material.set_shader_parameter("sun_radius", SUN_RADIUS)
		material.set_shader_parameter("core_time", seconds - CORE_SECONDS)
		material.set_shader_parameter("heading", heading)
		material.set_shader_parameter("solar_axis", axis)
		material.set_shader_parameter("eye_far", horizon)
		material.set_shader_parameter("lens", Vector4(framing.x, framing.y, framing.z, focal))
	pass
