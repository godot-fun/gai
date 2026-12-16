class_name JarvisField
extends RefCounted

## A spring lattice around twelve moving attractors. Only the 96 load-bearing
## sites need integration. The GPU grows fine branches in their local frames.
const HUBS := OrbGrowth.HUBS
const COUNT := OrbGrowth.ANCHORS
const STEP := 1.0 / 90.0
const SECTOR := TAU / HUBS

var sites := PackedVector3Array()
var goals := PackedVector3Array()
var velocity := PackedVector3Array()
var charge := PackedFloat32Array()
var recovery := PackedFloat32Array()
var seeds := PackedFloat32Array()
var mass := PackedFloat32Array()
var branches := PackedVector3Array()
var ready := false


func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17239
	sites.resize(COUNT)
	goals.resize(COUNT)
	velocity.resize(COUNT)
	charge.resize(COUNT)
	recovery.resize(COUNT)
	for i in COUNT:
		seeds.append(rng.randf() * TAU)
		mass.append(rng.randf_range(0.76, 1.18) + (0.71 if i < HUBS else 0.0))
		# A branch consists of a pair of forks, two tips and a trailing link.
		branches.append(Vector3(rng.randf_range(-0.068, 0.068), rng.randf_range(-0.07, 0.07), rng.randf_range(-0.095, 0.095)))
	reset()
	pass


func reset() -> void:
	ready = false
	velocity.fill(Vector3.ZERO)
	charge.fill(0.0)
	recovery.fill(0.0)
	pass


func ignite(hub: int) -> void:
	if ready and recovery[hub] <= 0.0:
		charge[hub] = 1.0
		recovery[hub] = 0.41
		velocity[hub] += sites[hub].normalized() * 0.41
	pass


func advance(orb: JarvisOrb, traffic: JarvisTraffic, delta: float, image: Image) -> void:
	var time := orb.elapsed
	var drive := orb.signal_time
	var shape := orb.form
	var locked := smoothstep(0.0, 1.0, orb.rings.alignment)
	var gaze := orb.attention
	var look := Basis.from_euler(Vector3(-gaze.y, gaze.x, 0.0) * 0.19)
	var axis := Basis.from_euler(OrbVisualScale.TOOL_ROTATION, EULER_ORDER_ZXY)
	var tilt := 0.22 * sin(time * 0.41) - 0.12
	var focus := 1.0 - 0.67 * orb.waiting
	var radius := 0.85 + 0.028 * orb.breath + 0.05 * orb.energy
	var lift := orb.rest_lift(0.61) * (1.0 - shape.z)
	var cursor := Vector2(gaze.x, gaze.y)
	for i in HUBS:
		var phase := seeds[i]
		var base := i * SECTOR
		var angle := base + orb.spin
		var spiral := angle + 0.084 * sin(time * 0.53 + phase) + 0.14 * sin(angle * 2.0 + drive * 0.17)
		var z := 0.56 * sin(3.0 * base + 0.46 * drive) + 0.18 * sin(time * 0.62 + phase)
		var stem := Vector3(cos(spiral), sin(spiral), 0.0)
		var rest := stem * (radius * sqrt(1.0 - 0.74 * z * z) + 0.05 * cos(phase))
		rest.z = z
		# Two opposing inward curls during reasoning, three plumes on output.
		var twist := float(i % 6) / 5.0
		var curl_angle := angle + 0.28 - twist * 0.61 + 0.058 * sin(phase + time)
		var curl_r := 0.611 + 0.465 * twist + 0.054 * sin(2.7 * drive - twist * 5.0)
		# The two leading hubs take turns passing in front of the outer
		# shutter. Preserve a clear line of sight to the central lens.
		var approach := 0.0
		if i % 6 == 0:
			approach = orb.depth * smoothstep(0.53, 0.99, cos(drive * 0.76 + base - 0.95))
			curl_r = lerpf(curl_r, 0.314, approach)
			curl_angle += 0.124 * approach
		var curl := Vector3(cos(curl_angle), sin(curl_angle), 0.0) * curl_r
		curl.z = lerpf(0.55 * cos(PI * twist + drive * 0.59) + tilt, 0.756, approach)
		curl.y *= 1.10
		var ray := float(i % 4) / 3.0
		# Each arm fans out in projection. A wave runs from the inner
		# socket to the tip, so that neighbors never bunch up at a crest.
		var push := sin(3.1 * drive - ray * 4.2 + floorf(i / 4.0) * TAU / 3.0)
		var plume_angle := angle + 0.322 - 0.485 * ray + 0.041 * push + 0.027 * sin(time + phase)
		var plume_r := 0.626 + ray * 0.49 + 0.043 * push
		var plume := Vector3(cos(plume_angle), sin(plume_angle), 0.0) * plume_r
		plume.z = (0.52 - 0.21 * ray) * sin(ray * 4.1 - 0.71 * drive + i * 0.14)
		var extend := smoothstep(0.0, 1.0, traffic.extension[i])
		var ring_r := lerpf(0.82 + 0.061 * cos(phase), 1.174, extend)
		var disk := axis * Vector3(cos(angle) * ring_r, sin(angle) * ring_r, 0.042 * sin(time + phase))
		var p := rest + (curl - rest) * shape.x + (plume - rest) * shape.y + (disk - rest) * shape.z
		p = look * p
		var plane := Vector2(p.x, p.y) / (1.0 - p.z / OrbVisualScale.CAMERA_DISTANCE)
		var notice := gaze.z * exp(-10.0 * plane.distance_squared_to(cursor)) * smoothstep(-0.5, 0.59, p.z)
		var arrival := traffic.request[i]
		var flash := exp(-50.0 * pow(1.0 - arrival.x, 2.0)) * arrival.w
		if maxf(flash, notice) > 0.46 or traffic.response[i].x > 0.84:
			ignite(i)
		p.z += 0.11 * notice
		p *= 1.0 + 0.014 * sin(phase + time * 2.6) + 0.034 * charge[i] + 0.017 * orb.stream_level
		# The six large sockets rise first. Smaller sockets recede in the gaps.
		var side := 1.0 if i % 2 == 0 else -1.0
		p *= 1.0 + lift * (0.035 + 0.077 * side)
		p.z += 0.121 * lift * side
		# Keep the tool ports out of the aperture at the far edge of the disk.
		var projected_radius := Vector2(p.x, p.y).length()
		var minimum := (0.52 + extend * 0.086 - 0.14 * approach * shape.x) * (1.0 - p.z / OrbVisualScale.CAMERA_DISTANCE)
		if projected_radius < minimum:
			var radial := Vector2(p.x, p.y).normalized() if projected_radius > 0.05 else Vector2.from_angle(angle)
			p.x = radial.x * minimum
			p.y = radial.y * minimum
		var ordered_r := 0.77 + 0.127 * cos(i * PI)
		var ordered := Vector3(cos(base), sin(base), 0.0) * ordered_r
		var undo := orb.lock_angle - orb.spin
		if orb.seal == OrbPhase.Phase.ERROR and i in [1, 2, 3]:
			ordered += Vector3(0.08, -0.18, 0.12) * sin(locked * 4.55)
		elif orb.seal == OrbPhase.Phase.STOPPED:
			ordered *= 0.74
		# Preserve the winding while locking into a twelve-fold rosette.
		ordered = ordered.rotated(Vector3.BACK, orb.spin + wrapf(undo, -PI, PI) * locked)
		goals[i] = p.lerp(ordered, locked).limit_length(1.18)
		fork(i, time, focus, shape, locked, axis, orb)
	if not ready or delta > 0.24:
		sites = goals.duplicate()
		velocity.fill(Vector3.ZERO)
		ready = true
	elif delta > 0.0:
		var steps := ceili(delta / STEP)
		for step in steps:
			integrate(delta / steps, locked)
	for i in COUNT:
		recovery[i] = maxf(0.0, recovery[i] - delta)
		charge[i] *= exp(-5.8 * delta)
		var p := sites[i].lerp(goals[i], locked)
		image.set_pixel(i, 0, Color(p.x, p.y, p.z, charge[i]))
	pass


func fork(hub: int, time: float, focus: float, shape: Vector3, locked: float, disk: Basis, orb: JarvisOrb) -> void:
	var p := goals[hub]
	var radial := Vector3(p.x, p.y, 0.0).normalized()
	var tangent := Vector3(-radial.y, radial.x, 0.0)
	var side := Vector3.BACK
	if shape.z > 0.0:
		var along := disk.z.cross(p).normalized()
		tangent = tangent.lerp(along, shape.z)
		side = side.lerp(disk.z, shape.z)
	var layer := -1.0 if hub % 2 == 0 else 1.0
	var width := 1.0 - 0.26 * shape.y - 0.15 * shape.x - 0.18 * shape.z
	# Seat the small joints inside the large ones as the seal closes.
	var spread := 1.0 - 0.92 * smoothstep(0.35, 0.94, locked)
	for j in OrbGrowth.BRANCHES:
		var i := OrbGrowth.branch(hub, j)
		var phase := seeds[i]
		var wobble := sin(time * 0.87 + phase * 2.0)
		var roll := 0.051 * sin(time * 1.11 + phase) + 0.12 * sin(0.43 * time - 2.0 * phase)
		var angle := j * 2.39996 + phase * 0.31 + 0.39 * sin(time * 0.63 + phase)
		var offset := Vector3(0.208 * cos(angle), 0.25 * sin(angle), 0.26 * layer * cos(j * 1.78 + time * 0.43))
		offset += branches[i] + Vector3(roll * 0.34, 0.055 * wobble, roll) * focus
		# Shear the forks along the local spiral instead of pushing every
		# tip into the following hub. Leave a gap around the primary lens.
		offset.y += (0.081 * shape.x - 0.078 * shape.y) * (1.0 - cos(angle))
		offset.y += offset.x * (0.51 * shape.x - 0.66 * shape.y)
		offset *= width
		if shape.z > 0.0:
			offset.x -= 0.13 * shape.z
		var lobe := j * TAU / OrbGrowth.BRANCHES
		var order := Vector3(0.152 * cos(lobe), 0.14 * sin(lobe), 0.06 * cos(lobe * 2.0))
		offset = offset.lerp(order * spread, locked)
		var goal := p + radial * offset.x + tangent * offset.y + side * offset.z
		goal.z *= 1.0 - 0.38 * orb.waiting * (1.0 - shape.z)
		goals[i] = goal.limit_length(1.224)
		if recovery[hub] > 0.0 and recovery[hub] < 0.37 - 0.038 * j and recovery[i] <= 0.0:
			charge[i] = 1.0
			recovery[i] = 0.52
	pass


## Semi-implicit Euler substeps keep the springs bounded on a stalled frame.
## Relative displacement couples each fork to its parent without forcing it
## to follow rigidly. Repel colliding hubs and adjacent fork tips locally.
func integrate(dt: float, locked: float) -> void:
	for i in COUNT:
		var mass_i := mass[i]
		var d := goals[i] - sites[i]
		var force := d * (172.0 + 178.0 * locked)
		if i >= HUBS:
			var parent := i % HUBS
			force += (sites[parent] - goals[parent] + d) * 86.0
			force += (velocity[parent] - velocity[i]) * 3.0
			var peer := i - HUBS
			separate(i, peer, 0.128 if peer < HUBS else 0.069, dt)
		else:
			for j in i:
				separate(i, j, 0.204, dt)
			var next := (i + 1) % HUBS
			force += (sites[next] - goals[next] + d) * 21.0
		var v := (velocity[i] + force * (dt / mass_i)) / (1.0 + dt * 15.8)
		velocity[i] = v.limit_length(4.7)
		sites[i] = (sites[i] + velocity[i] * dt).limit_length(1.221)
	pass


func separate(i: int, j: int, limit: float, dt: float) -> void:
	var offset := sites[i] - sites[j]
	var d := offset.length_squared()
	if d >= limit * limit or d < 0.0000001:
		return
	var impulse := offset * ((limit / sqrt(d) - 1.0) * 480.0 * dt)
	velocity[i] += impulse / mass[i]
	velocity[j] -= impulse / mass[j]
	pass
