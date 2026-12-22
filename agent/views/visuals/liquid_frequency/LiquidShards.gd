class_name LiquidShards
extends Node3D

## The metal shard cloud, ported from the reference's GPGPU simulation (`shaders/shards.ts`).
##
## The reference keeps position and velocity in float textures and integrates them in a fragment
## shader. The Compatibility renderer has no compute shaders and no float render targets, so the same
## spring-damper runs on packed arrays. Each crystal changes its target at a seeded time.
##
## Inertia comes for free: shards are never spawned or destroyed. Most of them hide inside the
## liquid body (scale 0) until the treble channel releases them into a stream, the burst throws them
## out, and the gather phase spirals them home.

const SHARD_SIZE := 0.05
const KNOT_SAMPLES := 512
const HIDDEN_TRANSFORM := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
## Longest integration step: the reference clamps its own step to 1/30 so a slow frame cannot
## explode the spring-damper. The simulation still runs once per rendered frame, like `useFrame`.
const MAX_STEP := 1.0 / 30.0
const EPSILON := 0.0001

## A jittered, flat-shaded octahedral crystal — the reference's one geometry for every shard, plus
## four smaller satellites so a simulated mote reads as a cluster instead of a single speck. This
## port simulates fewer motes than the reference (see [LiquidFrequencyQuality]), so each one carries
## more crystals to keep the cloud's density.
const RING: Array[Vector3] = [
	Vector3(1.0, 0.05, 0.18),
	Vector3(0.12, -0.08, 1.0),
	Vector3(-0.92, 0.1, 0.25),
	Vector3(-0.2, -0.04, -0.95),
]
const SATELLITES: Array[Vector4] = [
	Vector4(0.42, 0.55, 0.30, 0.62),
	Vector4(-0.38, -0.52, 0.34, 0.44),
	Vector4(0.30, -0.44, -0.46, 0.38),
	Vector4(-0.46, 0.36, -0.30, 0.52),
]

var material: ShaderMaterial
var shard_count: int = 0
var side: int = 0

var seed_x := PackedFloat32Array()
var seed_y := PackedFloat32Array()
var seed_z := PackedFloat32Array()
var seed_w := PackedFloat32Array()
var positions := PackedVector3Array()
var velocities := PackedVector3Array()
var spins := PackedFloat32Array()
var scales := PackedFloat32Array()
var spin_dir := PackedFloat32Array()
var drawn := PackedByteArray()
## Per-shard constants computed from each seed once at construction.
var axes := PackedVector3Array()
var hidden_dirs := PackedVector3Array()
var radial_offsets := PackedVector3Array()
var burst_directions := PackedVector3Array()
var draw_sizes := PackedFloat32Array()
var spin_offsets := PackedFloat32Array()
## Seed-only terms the simulation would otherwise recompute every frame per shard.
var seed_theta := PackedFloat32Array()
## cos/sin of the seed angle, so a branch whose angle is "seed + global" pays one multiply instead
## of two transcendentals per shard.
var seed_cos := PackedFloat32Array()
var seed_sin := PackedFloat32Array()
var height := PackedFloat32Array()
var knot_tubes := PackedFloat32Array()
var far_radii := PackedFloat32Array()
var polar_radii := PackedFloat32Array()
var sing_radii := PackedFloat32Array()
var sing_omegas := PackedFloat32Array()
var knot_centers := PackedVector3Array()
var knot_normals := PackedVector3Array()
var knot_binormals := PackedVector3Array()

var multimesh: MultiMesh
var instance_node: MultiMeshInstance3D


func build(settings: LiquidFrequencyQuality.Settings) -> void:
	side = settings.shard_side
	shard_count = side * side
	# Compensate for sparser samples on lower tiers without changing the simulation.
	var shard_size := SHARD_SIZE * clampf(float(LiquidFrequencyQuality.HIGH_SHARD_SIDE) / side, 1.0, 1.55)
	resize_state()
	build_knot_frames()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240517
	for index in shard_count:
		seed_x[index] = rng.randf()
		seed_y[index] = rng.randf()
		seed_z[index] = rng.randf()
		seed_w[index] = rng.randf()
		var direction := Vector3(
			seed_x[index] * 2.0 - 1.0,
			seed_y[index] * 2.0 - 1.0,
			seed_z[index] * 2.0 - 1.0)
		positions[index] = direction.normalized() * 0.5
		spins[index] = rng.randf() * TAU
		scales[index] = 0.0
		spin_dir[index] = 1.0 if hash_unit(float(index)) > 0.5 else -1.0
		drawn[index] = 0
		axes[index] = Vector3(
			seed_y[index] * 2.0 - 1.0,
			seed_z[index] * 2.0 - 1.0,
			seed_w[index] * 2.0 - 1.0).normalized()
		hidden_dirs[index] = direction.normalized() * 0.52
		radial_offsets[index] = (Vector3(seed_x[index], seed_y[index], seed_z[index]) - Vector3(0.5, 0.5, 0.5)) * 0.3
		# A Fibonacci sphere distributes launch angles independently of speed and size.
		var latitude := 1.0 - 2.0 * (index + 0.5) / shard_count
		var longitude := index * 2.39996323
		var radius := sqrt(1.0 - latitude * latitude)
		burst_directions[index] = Vector3(radius * cos(longitude), latitude, radius * sin(longitude))
		draw_sizes[index] = shard_size * (0.38 + seed_w[index] * seed_w[index] * 1.25)
		spin_offsets[index] = seed_x[index] * TAU
		seed_theta[index] = seed_y[index] * TAU
		seed_cos[index] = cos(seed_theta[index])
		seed_sin[index] = sin(seed_theta[index])
		height[index] = seed_z[index] - 0.5
		knot_tubes[index] = 0.035 + 0.19 * seed_z[index] * seed_z[index]
		far_radii[index] = 1.9 + seed_x[index] * 1.1
		polar_radii[index] = 1.25 + seed_x[index] * 0.25
		var sing_radius := 0.85 + pow(seed_x[index], 1.7) * 1.65
		sing_radii[index] = sing_radius
		sing_omegas[index] = 1.5 / pow(sing_radius, 1.5)

	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = build_crystal_mesh()
	multimesh.instance_count = shard_count
	for index in shard_count:
		multimesh.set_instance_custom_data(index, Color(seed_x[index], seed_y[index], seed_z[index], seed_w[index]))
		multimesh.set_instance_transform(index, HIDDEN_TRANSFORM)

	material = ShaderMaterial.new()
	material.shader = preload("res://agent/views/visuals/liquid_frequency/LiquidShard.gdshader")
	material.render_priority = 1

	var instance := MultiMeshInstance3D.new()
	instance.name = "ShardInstances"
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-9.0, -9.0, -9.0), Vector3(18.0, 18.0, 18.0))
	instance.extra_cull_margin = 8.0
	add_child(instance)
	instance_node = instance
	pass


func resize_state() -> void:
	seed_x.resize(shard_count)
	seed_y.resize(shard_count)
	seed_z.resize(shard_count)
	seed_w.resize(shard_count)
	positions.resize(shard_count)
	velocities.resize(shard_count)
	spins.resize(shard_count)
	scales.resize(shard_count)
	spin_dir.resize(shard_count)
	drawn.resize(shard_count)
	axes.resize(shard_count)
	hidden_dirs.resize(shard_count)
	radial_offsets.resize(shard_count)
	burst_directions.resize(shard_count)
	draw_sizes.resize(shard_count)
	spin_offsets.resize(shard_count)
	seed_theta.resize(shard_count)
	seed_cos.resize(shard_count)
	seed_sin.resize(shard_count)
	height.resize(shard_count)
	knot_tubes.resize(shard_count)
	far_radii.resize(shard_count)
	polar_radii.resize(shard_count)
	sing_radii.resize(shard_count)
	sing_omegas.resize(shard_count)
	pass


## Cache one closed moving frame. The duplicate sample at the seam makes the
## last interpolation match the first. Each shard can move at its own speed.
func build_knot_frames() -> void:
	knot_centers.resize(KNOT_SAMPLES + 1)
	knot_normals.resize(KNOT_SAMPLES + 1)
	knot_binormals.resize(KNOT_SAMPLES + 1)
	for i in KNOT_SAMPLES + 1:
		var u := TAU * (i % KNOT_SAMPLES) / KNOT_SAMPLES
		var tangent := (knot(u + 0.001) - knot(u - 0.001)).normalized()
		var binormal := tangent.cross(Vector3.UP).normalized()
		knot_centers[i] = knot(u)
		knot_binormals[i] = binormal
		knot_normals[i] = binormal.cross(tangent)
	pass


## Advances the simulation once per rendered frame — the reference integrates in `useFrame`, and a
## 30 Hz cloud inside a 60 Hz scene reads as judder — then pushes every visible shard's transform.
func advance(delta: float, engine: LiquidFrequencyEngine) -> void:
	if multimesh == null:
		return
	engine.apply_uniforms(material)
	simulate(minf(delta, MAX_STEP), engine)
	write_transforms()
	pass


func write_transforms() -> void:
	for index in shard_count:
		var size := scales[index] * draw_sizes[index]
		if size < 0.0004:
			if drawn[index] == 1:
				multimesh.set_instance_transform(index, HIDDEN_TRANSFORM)
				drawn[index] = 0
			continue
		drawn[index] = 1
		var transform_basis := Basis(axes[index], spins[index] + spin_offsets[index]) * size
		multimesh.set_instance_transform(index, Transform3D(transform_basis, positions[index]))
	pass


## Integrate the springs, activity impulses and burst vortex.
##
## These branches are the hot path of the whole effect at 60 Hz, so everything that only depends on a
## shard's seed (`pow` terms, the knot frame, the ring radii) is precomputed in [method build], and
## the 2×2 rotations the reference applies to a home position are written out instead of calling a
## helper per shard.
func simulate(dt: float, engine: LiquidFrequencyEngine) -> void:
	var c := engine.climax
	var free_base := c.explode * (1.0 - c.gather)
	var scatter_size := c.explode * (1.0 - 0.93 * smoothstep(0.33, 0.98, c.gather))
	var gather := c.gather
	var collapse := c.collapse
	var explode := c.explode
	var orbit := engine.orbit
	var stream_value := engine.stream
	var flow_value := engine.flow
	var energy := engine.energy
	var bass := engine.bass
	var kick := engine.kick
	var release := engine.release
	var shock := engine.shard_shock
	var burst := engine.burst
	var sim_time := engine.time
	var mode_a := engine.mode_a
	var mode_b := engine.mode_b
	var mode_t := engine.mode_t
	var obj_rot := engine.rot
	var ray_o := engine.mouse.ray_o
	var ray_d := engine.mouse.ray_d
	var mouse_str := engine.mouse.strength
	# Frame-wide damping and tilt are shared by all particles of a mode.
	var drag := exp(-lerpf(4.5, 1.5, free_base) * dt)
	var knot_drag := exp(-lerpf(6.0, 1.5, free_base) * dt)
	var disk_drag := exp(-lerpf(7.5, 1.5, free_base) * dt)
	var has_mouse := mouse_str > 0.001
	var collapse_scale := 1.0 - 0.88 * collapse
	var target_collapse := 1.0 - 0.3 * collapse
	var heart_frac := 0.022
	var mercury_frac := 0.014
	var free_shock := 1.0 - 0.7 * free_base
	var swirl_scale := (0.35 + energy * 1.4) * 0.5
	var grow := 1.0 - exp(-dt * 14.0)
	var shrink := 1.0 - exp(-dt * 3.5)
	var knot_flow := flow_value * 0.47
	var travel := engine.dust_phase / TAU
	var knot_tube_gain := 1.0 + energy * 0.6
	var knot_breathe := 1.0 + engine.swell * 0.22 + engine.pressure * 0.12
	var orbit_polar := orbit * 1.1
	var knot_cf := cos(knot_flow)
	var knot_sf := sin(knot_flow)
	var polar_cf := cos(orbit_polar)
	var polar_sf := sin(orbit_polar)
	# The swirl field only depends on time through these six phases; hoisting them out of the loop
	# removes six multiplies per shard.
	var swirl_t1 := sim_time * 0.7
	var swirl_t2 := sim_time * 0.5
	var swirl_t3 := sim_time * 0.6
	var swirl_t4 := sim_time * 0.4
	var swirl_t5 := sim_time * 0.5
	var swirl_t6 := sim_time * 0.7
	# Constant angles the reference rotates a shard's home by.
	var knot_basis := obj_rot * Basis(Vector3.RIGHT, -1.05)
	var c_polar := cos(0.6)
	var s_polar := sin(0.6)
	var c_tilt := cos(0.32)
	var s_tilt := sin(0.32)
	var c_roll := cos(-0.18)
	var s_roll := sin(-0.18)

	for index in shard_count:
		var sy := seed_y[index]
		var sw := seed_w[index]
		var mode := mode_b if mode_t > sy * 0.9 else mode_a
		var float_frac := heart_frac if mode == LiquidFrequencyEngine.MODE_CHROME_HEART else mercury_frac
		if mode < LiquidFrequencyEngine.MODE_SHATTERED_REALITY and sw >= float_frac + release and scales[index] < 0.002 and explode <= 0.0:
			# Keep the launch position up to date without solving a dormant spring.
			positions[index] = obj_rot * hidden_dirs[index] * target_collapse
			velocities[index] = Vector3.ZERO
			spins[index] = fmod(spins[index] + dt * 0.3 * spin_dir[index], TAU)
			continue

		var sx := seed_x[index]
		var sz := seed_z[index]
		var pos := positions[index]
		var vel := velocities[index]
		var target := Vector3.ZERO
		var sc := 0.0
		var k := 9.0
		var damping := drag
		var shock_gain := 1.4

		if mode == LiquidFrequencyEngine.MODE_SHATTERED_REALITY:
			if sw < 0.085:
				var dir := Vector3(sx * 2.0 - 1.0, sy * 2.0 - 1.0, sz * 2.0 - 1.0 + EPSILON).normalized()
				var xz := rot2(Vector2(dir.x, dir.z), orbit * 0.1 * (0.5 + sy))
				dir.x = xz.x
				dir.z = xz.y
				sc = 0.45 + sy * 0.4
				target = dir * (2.3 + sx * 0.9) * (1.0 + bass * 0.15)
			else:
				var cv := seed_cos[index] * knot_cf - seed_sin[index] * knot_sf
				var sv := seed_sin[index] * knot_cf + seed_cos[index] * knot_sf
				var tube := knot_tubes[index] * knot_tube_gain
				var u := sx + travel * (0.12 + 0.09 * sy)
				var segment := (u - floorf(u)) * KNOT_SAMPLES
				var i := int(segment)
				var blend := segment - i
				var ring := knot_normals[i].lerp(knot_normals[i + 1], blend)
				var across := knot_binormals[i].lerp(knot_binormals[i + 1], blend)
				var center := knot_centers[i].lerp(knot_centers[i + 1], blend)
				sc = 0.52 + 0.19 * sz
				target = knot_basis * (center * knot_breathe + (ring * cv + across * sv) * tube)
			k = 26.0
			damping = knot_drag
			shock_gain = 1.65
		elif mode == LiquidFrequencyEngine.MODE_SINGULARITY:
			if sw < 0.18:
				var polar := polar_radii[index]
				var ct := seed_cos[index] * polar_cf - seed_sin[index] * polar_sf
				var st := seed_sin[index] * polar_cf + seed_cos[index] * polar_sf
				var px := ct * polar
				var pz := st * polar
				sc = 0.4
				# `p.xz = rot2(0.6) * p.xz`
				target = Vector3(c_polar * px + s_polar * pz, st * polar, -s_polar * px + c_polar * pz) * collapse_scale
			else:
				var radius := sing_radii[index]
				var theta := seed_theta[index] + orbit * sing_omegas[index] * 1.6
				var ct := cos(theta)
				var st := sin(theta)
				var px := ct * radius
				var pz := st * radius
				var py := height[index] * 0.05 * radius
				# `p.yz = rot2(0.32) * p.yz` then `p.xy = rot2(-0.18) * p.xy`
				var y1 := c_tilt * py + s_tilt * pz
				var z1 := -s_tilt * py + c_tilt * pz
				sc = 0.29 + (1.0 - sx) * 0.41
				target = Vector3(c_roll * px + s_roll * y1, -s_roll * px + c_roll * y1, z1) * collapse_scale
			k = 30.0
			damping = disk_drag
		else:
			if sw < float_frac:
				var radius := far_radii[index]
				var theta := seed_theta[index] + orbit * (0.08 + 0.12 * sz)
				var phi := height[index] * 2.2
				sc = 0.85 + sx * 0.65
				target = Vector3(cos(theta) * cos(phi), sin(phi) * 0.7, sin(theta) * cos(phi)) * radius
			elif sw < float_frac + release:
				var lane := floorf(sz * 3.0)
				var radius := 1.45 + sx * 0.55 + lane * 0.14
				var theta := seed_theta[index] + stream_value * (0.9 + 0.6 * sz) * (-1.0 if lane == 1.0 else 1.0)
				var p := Vector3(cos(theta) * radius, (sx - 0.5) * 0.16, sin(theta) * radius)
				var yz := rot2(Vector2(p.y, p.z), 0.5 + lane * 0.9)
				var xy := rot2(Vector2(p.x, yz.x), lane * 1.1)
				sc = 0.4 + 0.25 * sx
				target = Vector3(xy.x, xy.y, yz.y)
			else:
				sc = 0.0
				target = obj_rot * hidden_dirs[index]

		target *= target_collapse

		var to_target := target - pos
		var free := free_base
		var acc := to_target * k * (1.0 - free * 0.975)
		if explode > 0.0:
			var tangent := pos.cross(Vector3(0.0, 0.6, -0.8))
			acc += tangent * (0.68 * free + 8.0 * gather * (1.0 - gather)) * (0.5 + sx)
			acc += to_target * 7.0 * gather * gather

		# `swirl(pos * 0.9, sim_time)`, inlined: this is the hottest line of the whole effect.
		var sxp := pos.x * 0.9
		var syp := pos.y * 0.9
		var szp := pos.z * 0.9
		acc.x += (sin(syp * 1.3 + swirl_t1) + sin(szp * 2.1 - swirl_t2)) * swirl_scale
		acc.y += (sin(szp * 1.5 - swirl_t3) + sin(sxp * 1.9 + swirl_t4)) * swirl_scale
		acc.z += (sin(sxp * 1.4 + swirl_t5) + sin(syp * 2.3 - swirl_t6)) * swirl_scale

		# magnetic repulsion from the cursor ray
		if has_mouse:
			var w := pos - ray_o
			var away := pos - (ray_o + ray_d * w.dot(ray_d))
			var away_distance := away.length()
			acc += away / maxf(away_distance, 0.001) * mouse_str * 16.0 * exp(-away_distance * away_distance * 4.0)

		vel += acc * dt

		# one-frame impulses
		if shock > 0.0:
			var radial := (pos + radial_offsets[index]).normalized()
			vel += radial * shock * shock_gain * (0.5 + sz) * free_shock
		if burst > 0.0:
			var dir := (burst_directions[index] + pos * 0.35).normalized()
			vel += dir * burst * (1.35 + 4.7 * sz * sz)
			vel += dir.cross(Vector3.UP) * burst * (sw - 0.5) * 2.0

		vel *= damping
		var speed := vel.length()
		if speed > 22.0:
			vel *= 22.0 / speed

		var target_scale := maxf(sc, scatter_size * (0.55 + 0.4 * sx))
		var easing := grow if target_scale > scales[index] else shrink
		scales[index] += (target_scale - scales[index]) * easing

		pos += vel * dt
		spins[index] = fmod(spins[index] + dt * (0.3 + speed * 1.2) * spin_dir[index], TAU)
		positions[index] = pos
		velocities[index] = vel
	pass


static func knot(u: float) -> Vector3:
	var r := 2.0 + cos(3.0 * u)
	return Vector3(r * cos(2.0 * u), sin(3.0 * u) * 1.1, r * sin(2.0 * u)) * 0.52


## GLSL's `mat2(c, -s, s, c) * v`, which rotates by -[param angle].
static func rot2(v: Vector2, angle: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	return Vector2(c * v.x + s * v.y, -s * v.x + c * v.y)


static func hash_unit(value: float) -> float:
	return fposmod(sin(value * 12.9898) * 43758.5453, 1.0)


## The octahedral crystal, merged with four satellites, as one flat-shaded mesh.
static func build_crystal_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_crystal(surface, Basis.IDENTITY, Vector3.ZERO, 1.0)
	for satellite: Vector4 in SATELLITES:
		var axis := Vector3(satellite.y, satellite.z, satellite.x).normalized()
		append_crystal(surface, Basis(axis, satellite.w * TAU), Vector3(satellite.x, satellite.y, satellite.z) * 0.92, satellite.w * 0.63)
	return surface.commit()


static func append_crystal(surface: SurfaceTool, transform_basis: Basis, offset: Vector3, size: float) -> void:
	var top := Vector3(0.0, 1.0, 0.0)
	var bottom := Vector3(0.0, -1.0, 0.0)
	for index in 4:
		var a: Vector3 = RING[index]
		var b: Vector3 = RING[(index + 1) % 4]
		for vertex: Vector3 in [top, a, b, bottom, b, a]:
			var radial := transform_basis * vertex
			surface.set_normal(radial.normalized())
			surface.add_vertex(offset + radial * size)
	pass
