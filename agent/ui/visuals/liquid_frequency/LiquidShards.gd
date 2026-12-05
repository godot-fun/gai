class_name LiquidShards
extends Node3D

## The metal shard cloud, ported from the reference's GPGPU simulation (`shaders/shards.ts`).
##
## The reference keeps position and velocity in float textures and integrates them in a fragment
## shader. The Compatibility renderer has no compute shaders and no float render targets, so the same
## spring-damper runs here on the CPU over packed arrays — same forces, same constants, same
## per-shard staggered mode switch — and only the transforms cross to the GPU.
##
## Inertia comes for free: shards are never spawned or destroyed. Most of them hide inside the
## liquid body (scale 0) until the treble channel releases them into a stream, the burst throws them
## out, and the gather phase spirals them home.

const SHARD_SIZE := 0.05
## The CPU integration runs at 30 Hz; the reference clamps its step to 1/30 for exactly this reason.
const SIM_STEP := 1.0 / 30.0
const EPSILON := 0.0001

## A jittered, flat-shaded octahedral crystal — the reference's one geometry for every shard, plus
## two smaller satellites so a simulated mote reads as a cluster instead of a single speck.
const RING: Array[Vector3] = [
	Vector3(1.0, 0.05, 0.18),
	Vector3(0.12, -0.08, 1.0),
	Vector3(-0.92, 0.1, 0.25),
	Vector3(-0.2, -0.04, -0.95),
]
const SATELLITES: Array[Vector4] = [
	Vector4(0.42, 0.55, 0.30, 0.62),
	Vector4(-0.38, -0.52, 0.34, 0.44),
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
## SHATTERED REALITY builds its tube around a trefoil knot; the frame only depends on the shard seed
## and the knot shape, so it is built once instead of every simulation step.
var knot_centers := PackedVector3Array()
var knot_normals := PackedVector3Array()
var knot_binormals := PackedVector3Array()

var accum: float = 0.0
var multimesh: MultiMesh
var instance_node: MultiMeshInstance3D


func build(settings: LiquidFrequencyQuality.Settings) -> void:
	side = settings.shard_side
	shard_count = side * side
	_resize_state()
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
		var knot_center := knot(seed_x[index] * TAU)
		var tangent := (knot(seed_x[index] * TAU + 0.01) - knot_center).normalized()
		var binormal := tangent.cross(Vector3.UP).normalized()
		knot_centers[index] = knot_center
		knot_binormals[index] = binormal
		knot_normals[index] = binormal.cross(tangent)

	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = build_crystal_mesh()
	multimesh.instance_count = shard_count
	for index in shard_count:
		multimesh.set_instance_custom_data(index, Color(seed_x[index], seed_y[index], seed_z[index], seed_w[index]))
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))

	material = ShaderMaterial.new()
	material.shader = preload("res://agent/ui/visuals/liquid_frequency/LiquidShard.gdshader")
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




func _resize_state() -> void:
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
	knot_centers.resize(shard_count)
	knot_normals.resize(shard_count)
	knot_binormals.resize(shard_count)
	pass


## Advances the simulation at 30 Hz and pushes every visible shard's transform.
func advance(delta: float, engine: LiquidFrequencyEngine) -> void:
	if multimesh == null:
		return
	engine.apply_uniforms(material)
	material.set_shader_parameter("u_heat", engine.climax.heat)
	accum += delta
	if accum >= SIM_STEP:
		simulate(minf(accum, SIM_STEP), engine)
		accum = 0.0
	write_transforms()
	pass


func write_transforms() -> void:
	for index in shard_count:
		var size := scales[index] * SHARD_SIZE * (0.55 + seed_x[index] * 1.1)
		if size < 0.0004:
			if drawn[index] == 1:
				multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), positions[index]))
				drawn[index] = 0
			continue
		drawn[index] = 1
		var axis := Vector3(
			seed_y[index] * 2.0 - 1.0,
			seed_z[index] * 2.0 - 1.0,
			seed_w[index] * 2.0 - 1.0)
		var angle := spins[index] + seed_x[index] * TAU
		var basis := Basis(axis.normalized(), angle).scaled(Vector3.ONE * size)
		multimesh.set_instance_transform(index, Transform3D(basis, positions[index]))
	pass


## One simulation step. Mirrors `velocitySim` + `positionSim` force for force.
func simulate(dt: float, engine: LiquidFrequencyEngine) -> void:
	var c := engine.climax
	var free_base := c.explode * (1.0 - c.gather)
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
	var damp_free := 1.5

	for index in shard_count:
		var sx := seed_x[index]
		var sy := seed_y[index]
		var sz := seed_z[index]
		var sw := seed_w[index]
		var pos := positions[index]
		var vel := velocities[index]

		var mode := mode_b if mode_t > sy * 0.9 else mode_a
		var target := Vector3.ZERO
		var sc := 0.0
		var k := 9.0
		var damp := 4.5
		var shock_gain := 1.4
		var turb := 0.0

		if mode == LiquidFrequencyEngine.MODE_SHATTERED_REALITY:
			if sw < 0.16:
				var dir := Vector3(sx * 2.0 - 1.0, sy * 2.0 - 1.0, sz * 2.0 - 1.0 + EPSILON).normalized()
				var xz := rot2(Vector2(dir.x, dir.z), orbit * 0.1 * (0.5 + sy))
				dir.x = xz.x
				dir.z = xz.y
				sc = 0.45 + sy * 0.4
				target = dir * (2.3 + sx * 0.9) * (1.0 + bass * 0.15)
			else:
				# The knot frame is static per shard, so it is built once in [method build].
				var center := knot_centers[index]
				var v := sy * TAU + flow_value * 0.3
				var tube := (0.16 + 0.16 * sz) * (1.0 + energy * 0.6)
				var breathe := 1.0 + bass * 0.22 + kick * 0.12
				sc = 0.42 + 0.3 * sz
				var p := center * breathe + (knot_normals[index] * cos(v) + knot_binormals[index] * sin(v)) * tube
				var yz := rot2(Vector2(p.y, p.z), 1.05)
				p.y = yz.x
				p.z = yz.y
				target = obj_rot * p
			k = 7.5 - energy * 3.5
			damp = 3.0
			shock_gain = 3.4
			turb = energy * 2.6
		elif mode == LiquidFrequencyEngine.MODE_SINGULARITY:
			var collapse_scale := 1.0 - 0.88 * collapse
			if sw < 0.18:
				var radius := 1.25 + sx * 0.25
				var theta := sy * TAU + orbit * 1.1
				var p := Vector3(cos(theta) * radius, sin(theta) * radius, (sz - 0.5) * 0.06)
				var xz := rot2(Vector2(p.x, p.z), 0.6)
				p.x = xz.x
				p.z = xz.y
				sc = 0.4
				target = p * collapse_scale
			else:
				var radius := 0.9 + pow(sx, 1.7) * 2.7
				var omega := 1.5 / pow(radius, 1.5)
				var theta := sy * TAU + orbit * omega * 1.6
				var p := Vector3(cos(theta) * radius, (sz - 0.5) * 0.05 * radius, sin(theta) * radius)
				var yz := rot2(Vector2(p.y, p.z), 0.32)
				var xy := rot2(Vector2(p.x, yz.x), -0.18)
				p = Vector3(xy.x, xy.y, yz.y)
				sc = 0.35 + (1.0 - sx) * 0.55
				target = p * collapse_scale
			k = 30.0
			damp = 7.5
		else:
			var float_frac := 0.022 if mode == LiquidFrequencyEngine.MODE_CHROME_HEART else 0.014
			if sw < float_frac:
				var radius := 1.9 + sx * 1.1
				var theta := sy * TAU + orbit * (0.08 + 0.12 * sz)
				var phi := (sz - 0.5) * 2.2
				sc = 0.6 + sx * 0.6
				target = Vector3(cos(theta) * cos(phi), sin(phi) * 0.7, sin(theta) * cos(phi)) * radius
			elif sw < float_frac + release:
				var lane := floorf(sz * 3.0)
				var radius := 1.45 + sx * 0.55 + lane * 0.14
				var theta := sy * TAU + stream_value * (0.9 + 0.6 * sz) * (-1.0 if lane == 1.0 else 1.0)
				var p := Vector3(cos(theta) * radius, (sx - 0.5) * 0.16, sin(theta) * radius)
				var yz := rot2(Vector2(p.y, p.z), 0.5 + lane * 0.9)
				var xy := rot2(Vector2(p.x, yz.x), lane * 1.1)
				p = Vector3(xy.x, xy.y, yz.y)
				sc = 0.4 + 0.25 * sx
				target = p
			else:
				var dir := Vector3(sx * 2.0 - 1.0, sy * 2.0 - 1.0, sz * 2.0 - 1.0 + EPSILON).normalized()
				sc = 0.0
				target = obj_rot * (dir * 0.52)
				# A mote that is hidden inside the body and unexcited snaps straight home: none of
				# its state is visible, and this spring solve is the expensive part of the loop. It
				# wakes as soon as the stream releases it or the burst throws it out.
				if scales[index] < 0.002 and explode <= 0.0:
					positions[index] = target * (1.0 - 0.3 * collapse)
					velocities[index] = Vector3.ZERO
					scales[index] = 0.0
					spins[index] = fmod(spins[index] + dt * 0.3 * spin_dir[index], TAU)
					continue

		target *= 1.0 - 0.3 * collapse

		var to_target := target - pos
		var target_distance := to_target.length()
		var free := free_base
		var acc := to_target * k * (1.0 - free * 0.975)
		if explode > 0.0:
			var tangent := to_target.cross(Vector3.UP) + Vector3(EPSILON, 0.0, 0.0)
			acc += tangent.normalized() * target_distance * 3.2 * gather * (1.0 - gather) * (0.5 + sx)
			acc += to_target * 7.0 * gather * gather

		var s := swirl(pos * 0.9, sim_time)
		acc += s * (0.35 + energy * 1.4 + free * 1.1 + turb)

		# magnetic repulsion from the cursor ray
		var w := pos - ray_o
		var away := pos - (ray_o + ray_d * w.dot(ray_d))
		var away_distance := away.length()
		if mouse_str > 0.001:
			acc += away / maxf(away_distance, 0.001) * mouse_str * 16.0 * exp(-away_distance * away_distance * 4.0)

		vel += acc * dt

		# one-frame impulses
		var radial := (pos + Vector3(sx - 0.5, sy - 0.5, sz - 0.5) * 0.3 + Vector3(EPSILON, 0.0, 0.0)).normalized()
		vel += radial * shock * shock_gain * (0.5 + sz) * (1.0 - 0.7 * free)
		if burst > 0.0:
			var dir := (pos + Vector3(sx - 0.5, sy - 0.5, sz - 0.5) * 0.9 + Vector3(EPSILON, 0.0, 0.0)).normalized()
			vel += dir * burst * (2.2 + 5.0 * sz * sz)
			vel += dir.cross(Vector3.UP).normalized() * burst * (sw - 0.5) * 3.0

		vel *= exp(-lerpf(damp, damp_free, free) * dt)
		var speed := vel.length()
		if speed > 22.0:
			vel *= 22.0 / speed

		var target_scale := maxf(sc, explode * (0.75 + 0.5 * sx))
		var rate := 14.0 if target_scale > scales[index] else 3.5
		scales[index] += (target_scale - scales[index]) * (1.0 - exp(-dt * rate))

		pos += vel * dt
		spins[index] = fmod(spins[index] + dt * (0.3 + speed * 1.2) * spin_dir[index], TAU)
		positions[index] = pos
		velocities[index] = vel
	pass


static func knot(u: float) -> Vector3:
	var r := 2.0 + cos(3.0 * u)
	return Vector3(r * cos(2.0 * u), sin(3.0 * u) * 1.1, r * sin(2.0 * u)) * 0.52
	pass


## Divergence-free swirl field.
static func swirl(p: Vector3, t: float) -> Vector3:
	return Vector3(
		sin(p.y * 1.3 + t * 0.7) + sin(p.z * 2.1 - t * 0.5),
		sin(p.z * 1.5 - t * 0.6) + sin(p.x * 1.9 + t * 0.4),
		sin(p.x * 1.4 + t * 0.5) + sin(p.y * 2.3 - t * 0.7)) * 0.5
	pass


## GLSL's `mat2(c, -s, s, c) * v`, which rotates by -[param angle].
static func rot2(v: Vector2, angle: float) -> Vector2:
	var c := cos(angle)
	var s := sin(angle)
	return Vector2(c * v.x + s * v.y, -s * v.x + c * v.y)
	pass


static func hash_unit(value: float) -> float:
	return fposmod(sin(value * 12.9898) * 43758.5453, 1.0)
	pass


## The octahedral crystal, merged with two satellites, as one flat-shaded mesh.
static func build_crystal_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	append_crystal(surface, Basis.IDENTITY, Vector3.ZERO, 1.0)
	for satellite: Vector4 in SATELLITES:
		var axis := Vector3(satellite.y, satellite.z, satellite.x).normalized()
		append_crystal(surface, Basis(axis, satellite.w * TAU), Vector3(satellite.x, satellite.y, 0.0) * 0.55, satellite.w * 0.6)
	surface.generate_normals()
	return surface.commit()
	pass


static func append_crystal(surface: SurfaceTool, basis: Basis, offset: Vector3, size: float) -> void:
	var top := Vector3(0.0, 1.0, 0.0)
	var bottom := Vector3(0.0, -1.0, 0.0)
	for index in 4:
		var a: Vector3 = RING[index]
		var b: Vector3 = RING[(index + 1) % 4]
		surface.add_vertex(offset + basis * (top * size))
		surface.add_vertex(offset + basis * (a * size))
		surface.add_vertex(offset + basis * (b * size))
		surface.add_vertex(offset + basis * (bottom * size))
		surface.add_vertex(offset + basis * (b * size))
		surface.add_vertex(offset + basis * (a * size))
	pass
