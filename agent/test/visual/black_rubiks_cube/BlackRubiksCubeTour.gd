extends RefCounted

## A preview-only camera track. Each cue pairs film seconds with the
## physical time of the same uninterrupted deployment in the live effect.
const GLAZE := 2.8
const IRIS := 5.6
const TURN_START := 5.9
const PLANET := 7.8
const RACE := 9.55
const DEPLOY := 11.85
const STROKE_START := 12.6
const SCREW := 13.95
const CHUCK := 16.1
const CRANK := 19.35
const PISTON := 22.95
const REVEAL := 25.65
const RETURN_START := 32.65
const DURATION := 36.0
const TURN := [
	Vector2(TURN_START, 0.0), Vector2(PLANET, 0.265), Vector2(RACE, 0.48),
	Vector2(DEPLOY, 1.03), Vector2(STROKE_START, BlackRubiksCube.TURN_DURATION),
]
const STROKE := [
	Vector2(STROKE_START, 0.0), Vector2(SCREW, 0.76), Vector2(CHUCK, 1.375),
	Vector2(17.04, 1.66), Vector2(18.65, 1.845), Vector2(CRANK, 2.14),
	Vector2(PISTON, 3.78), Vector2(REVEAL, 5.03), Vector2(28.9, 6.28),
	Vector2(RETURN_START, BlackRubiksCube.ASSEMBLY_DURATION),
]

var seconds := 0.0
var span := 0.0
var focus_depth := 0.0
var lens: MeshInstance3D
var glass := ShaderMaterial.new()
var backdrop := ShaderMaterial.new()


func attach(effect: BlackRubiksCube) -> void:
	if lens == null:
		backdrop.shader = preload("res://agent/test/visual/black_rubiks_cube/StudioBackdrop.gdshader")
		lens = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * 2.0
		glass.shader = preload("res://agent/test/visual/black_rubiks_cube/MacroLens.gdshader")
		# Read the opaque scene before the contact shading multiplies it.
		glass.render_priority = -10
		quad.material = glass
		lens.mesh = quad
		lens.extra_cull_margin = BlackRubiksCube.CAMERA_POSITION.z
		lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		effect.viewport.add_child(lens)
	resize(effect)
	pass


func resize(effect: BlackRubiksCube) -> void:
	var height := maxf(1.0, floorf(minf(effect.size.x, effect.size.y)))
	var width := maxf(1.0, floorf(minf(effect.size.x, height * 16.0 / 9.0)))
	effect.fit_viewport(Vector2(width, height), 1728.0)
	backdrop.set_shader_parameter("aspect", effect.size.max(Vector2.ONE).aspect())
	pass


func detach(effect: BlackRubiksCube) -> void:
	lens.visible = false
	effect.camera.position = BlackRubiksCube.CAMERA_POSITION
	effect.camera.frustum_offset = Vector2.ZERO
	effect.on_resized()
	pass


## Monotone Hermite interpolation. At a cut the camera can change lens
## but the shaft must carry its angular velocity through the splice.
static func slope(track: Array, i: int) -> float:
	var next := mini(i + 1, track.size() - 1)
	var last := maxi(i - 1, 0)
	var a: Vector2 = track[i] - track[last]
	var b: Vector2 = track[next] - track[i]
	if a.x == 0:
		return b.y / b.x
	if b.x == 0:
		return a.y / a.x
	return 2.0 / (a.x / a.y + b.x / b.y)


static func sample_time(track: Array, t: float) -> float:
	for i: int in range(1, track.size()):
		var a: Vector2 = track[i - 1]
		var b: Vector2 = track[i]
		if t <= b.x:
			var span := b.x - a.x
			var u := clampf((t - a.x) / span, 0.0, 1.0)
			var tangent := lerpf(slope(track, i - 1), -slope(track, i), u)
			return lerpf(a.y, b.y, smoothstep(0.0, 1.0, u)) + span * u * (1.0 - u) * tangent
	return track.back().y


## Sample poses by time instead of accumulating camera deltas. The outer
## shell makes one quarter turn before its front hub becomes the spindle.
func sample(effect: BlackRubiksCube, t: float) -> void:
	seconds = t
	effect.drift_time = 3.8 * (1.0 - cos(TAU * t / DURATION))
	var pulse := clampf((t - 6.0) / 2.63, 0.0, 1.0)
	effect.pulse_elapsed = pulse if t >= 6.0 else 1.0
	effect.clutch_angle = (1.0 - cos(PI * pulse)) * (2.2 / (PI * effect.PULSE_RATE)) * (1.0 - smoothstep(CRANK, RETURN_START, t))
	effect.dial_material.set_shader_parameter("pulse", effect.pulse_elapsed)
	if t >= RETURN_START:
		if effect.turn_index == 0:
			effect.begin_layer_turn()
		effect.pose_layer_turn(remap(t, RETURN_START, DURATION, BlackRubiksCube.TURN_DURATION, 0.0))
	elif t >= TURN_START:
		if effect.turn_index == 0:
			effect.begin_layer_turn()
		if effect.turn_active:
			effect.pose_layer_turn(sample_time(TURN, t))
			if t >= STROKE_START:
				effect.finish_layer_turn()
		if t >= STROKE_START:
			effect.set_assembly(sample_time(STROKE, t))
	effect.cube.position = Vector3.ZERO
	compose(effect, t)
	effect.update_surfaces()
	if effect.turn_active:
		effect.set_clearance(effect.clearance)
	pass


## Aim in model coordinates, so the focus plane follows the mechanism
## even when the front spindle descends into the drive socket.
func frame(effect: BlackRubiksCube, pose: Vector3, target: Vector3, height: float, aperture: float, rack: float = 0.0) -> void:
	effect.cube.rotation = pose
	var point := effect.cube.transform * target
	var camera := effect.camera
	var dolly := 1.0 + 0.258 * effect.gearbox.spread
	camera.position = Vector3(point.x, point.y, BlackRubiksCube.CAMERA_POSITION.z * dolly)
	var distance := camera.position.z - point.z
	focus_depth = distance + rack * dolly
	var aspect := effect.container.size.aspect()
	var fit := maxf(1.0, (1.38 if aperture > 0.0 else 1.05) / aspect)
	span = height * dolly * fit * camera.near / distance
	lens.visible = aperture > 0.0
	if lens.visible:
		glass.set_shader_parameter("focus_distance", focus_depth)
		glass.set_shader_parameter("aperture", aperture)
	pass


func compose(effect: BlackRubiksCube, t: float) -> void:
	var u := 0.0
	var open := effect.gearbox.spread
	backdrop.set_shader_parameter("shadow_scale", 1.0 + 0.62 * open)
	if t < GLAZE:
		u = smoothstep(0.0, GLAZE + 0.6, t)
		frame(effect, Vector3(0.53 - 0.19 * u, 0.86 - 0.39 * u, -0.11 + 0.12 * u), Vector3.ZERO, 5.64 - 0.49 * u, 0.0)
	elif t < IRIS:
		u = inverse_lerp(GLAZE, IRIS, t)
		var target := Vector3(-1.08 + 0.38 * u, 1.033 - 0.373 * u, 1.493)
		frame(effect, Vector3(0.46 - 0.24 * u, 0.73 - 0.45 * u, -0.21 + 0.30 * u), target, 0.95 - 0.156 * u, 0.21, 0.12 * (0.55 - u))
	elif t < PLANET:
		u = inverse_lerp(IRIS, PLANET, t)
		var target := Vector3(0.084 - 0.13 * u, 0.033 - 0.014 * u, 1.508)
		frame(effect, Vector3(0.25 - 0.24 * u, 0.52 - 0.57 * u, -0.22 + 0.14 * u), target, 0.85 - 0.13 * u, 0.38, 0.081 * (u - 0.68))
	elif t < RACE:
		u = inverse_lerp(PLANET, RACE, t)
		# The macro lens rides one physical pinion across the top of
		# the dial. Keep the ratchet and the edge of the iris in frame.
		var angles: Vector3 = effect.reduction.get_shader_parameter("angles")
		var axis := Vector2.from_angle(angles.y + TAU / effect.Epicyclic.COUNT) * effect.Epicyclic.AXLE
		var target := Vector3(axis.x + 0.04 * (u - 0.5), axis.y, 1.512)
		frame(effect, Vector3(0.22 + 0.31 * u, -0.56 + 0.42 * u, -0.24 * u), target, 0.229 - 0.047 * u, 0.39, 0.029 * (0.51 - u))
	elif t < DEPLOY:
		u = inverse_lerp(RACE, DEPLOY, t)
		var azimuth := 0.9 - 0.60 * u
		var target := Vector3(-1.33 * sin(azimuth), 0.5 + 0.5 * effect.clearance, 1.33 * cos(azimuth))
		frame(effect, Vector3(0.21 + 0.07 * u, 0.75 - 0.29 * u, -0.21 + 0.17 * u), target, 0.92 + 0.22 * u, 0.27, -0.022)
	elif t < SCREW:
		u = inverse_lerp(DEPLOY, SCREW, t)
		frame(effect, Vector3(0.39 - 0.11 * u, 0.63 - 0.25 * u, -0.12 + 0.066 * u), Vector3.ZERO, 5.82 + 1.47 * open, 0.0)
	elif t < CHUCK:
		u = inverse_lerp(SCREW, CHUCK, t)
		var housing := effect.gearbox.pitch
		var target := Vector3(-0.5 * housing.x - 0.12 + 0.49 * u, housing.y - 0.24 * u, 0.851)
		frame(effect, Vector3(0.22 - 0.24 * u, 0.36 - 0.68 * u, 0.17 - 0.27 * u), target, 0.811 + 0.46 * u, 0.25, 0.053 - 0.097 * u)
	elif t < CRANK:
		u = inverse_lerp(CHUCK, CRANK, t)
		var aim := smoothstep(0.06, 0.65, u)
		var target := Vector3(0.22 * aim, 0.436 * aim, effect.gearbox.spindle.position.z + 0.423)
		frame(effect, Vector3(0.24 - 0.29 * u, 0.56 - 0.77 * u, -0.16 + 0.24 * u), target, 1.94 - 0.745 * aim, 0.113, 0.474 * aim)
	elif t < PISTON:
		u = inverse_lerp(CRANK, PISTON, t)
		var target := Vector3(-1.21 - 0.48 * u, -0.15 + 0.42 * u, 0.38)
		frame(effect, Vector3(0.26 - 0.28 * u, 0.36 - 0.47 * u, -0.24 + 0.36 * u), target, 1.09 + 0.20 * u, 0.217, -0.17 * smoothstep(0.11, 0.68, u))
	elif t < REVEAL:
		u = inverse_lerp(PISTON, REVEAL, t)
		var target := Vector3(-1.50 - 0.19 * u, 1.19 + 0.79 * u, 0.55)
		frame(effect, Vector3(0.27 - 0.33 * u, 0.44 - 0.37 * u, 0.12 - 0.15 * u), target, 1.46 - 0.13 * u, 0.183, -0.086)
	elif t < RETURN_START:
		u = smoothstep(REVEAL, 31.08, t)
		var closing := smoothstep(30.05, RETURN_START, t)
		var pose := Vector3(0.28 - 0.38 * u, -0.45 + 0.59 * u, 0.12 - 0.16 * u)
		pose = pose.lerp(Vector3(0.31, 0.46, -0.05), closing)
		frame(effect, pose, Vector3.ZERO, 5.64 + (1.94 - 0.54 * u) * open, 0.0)
	else:
		u = smoothstep(RETURN_START, DURATION, t)
		var pose := Vector3(0.31, 0.46, -0.05).lerp(Vector3(0.53, 0.86, -0.11), u)
		frame(effect, pose, Vector3.ZERO, 5.64 + 1.55 * effect.clearance, 0.0)
	pass
