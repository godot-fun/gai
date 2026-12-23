extends RefCounted

## Free-surface oscillations of the bath, in sculpture space. The three
## bands are spherical harmonics of degrees 2, 3 and 4. Their squared
## frequencies scale as l(l-1)(l+2). The broadest motion settles last.
## Volume and translation are already handled in LiquidMercury.
const ZERO := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
const OMEGA := 4.05
const STIFFNESS := Vector3(1.0, 3.75, 9.0) * (OMEGA * OMEGA)
const DRAG := Vector3(2.56, 4.0, 6.25)
const DRAW := Vector3(0.065, 0.064, 0.016)
const RELEASE := Vector3(0.118, 0.16, 0.088)
const RETURN := Vector3(0.38, 0.47, 0.27)
const SHEAR := Vector3(0.21, 0.28, 0.165)


## A rolling current follows a curved path just under the skin. Steering
## changes at irregular intervals. Inertia smooths both the velocity
## and the pressure, so a new target never makes a crease in the motion.
class Current extends RefCounted:
	var crest: Vector3
	var tangent: Vector3
	var pace: float
	var load: float
	var steering := Vector3.ZERO
	var target := Vector3.ZERO
	var rate := Vector3.ZERO
	var remaining := 0.0

	func _init(rng: RandomNumberGenerator, speed: float, strength: float) -> void:
		pace = speed
		load = strength
		var y := rng.randf_range(-0.95, 0.95)
		var a := rng.randf_range(-PI, PI)
		var r := sqrt(1.0 - y * y)
		crest = Vector3(r * cos(a), y, r * sin(a))
		tangent = crest.cross(Vector3.UP).normalized().rotated(crest, rng.randf_range(-PI, PI))
		pass

	func advance(dt: float, rng: RandomNumberGenerator) -> void:
		# Finish the old course at the actual turn, even between substeps.
		if remaining <= dt:
			if remaining > 0.0:
				integrate(remaining)
			dt -= remaining
			remaining = rng.randf_range(0.55, 1.67) / pace
			# Angular speed, turn rate about the normal and pressure.
			target = Vector3(rng.randf_range(0.46, 1.35), rng.randf_range(-1.46, 1.46), rng.randf_range(0.32, 1.0))
		remaining -= dt
		if dt > 0.0:
			integrate(dt)
		pass

	## Exact critically damped steering between turns. Integrate the moving
	## frame at the midpoint so bending and advancing happen together.
	func integrate(dt: float) -> void:
		var omega := 1.35 + 2.3 * pace
		var decay := exp(-omega * dt)
		var offset := steering - target
		var impulse := (rate + omega * offset) * dt
		var prior := steering
		steering = target + (offset + impulse) * decay
		rate = (rate - omega * impulse) * decay
		var turn := (prior + steering) * (0.5 * pace * dt)
		var change := crest.cross(tangent) * turn.y - crest * turn.x
		var mid := (tangent + change * 0.5) / (1.0 + 0.25 * change.length_squared())
		crest = (crest + mid * turn.x).normalized()
		tangent = (2.0 * mid - tangent).slide(crest).normalized()
		pass


## Real harmonics, normalized so the dot product within each band equals
## P_l(a · n). A pull along any direction has the same response. Adding
## velocity in this basis leaves the wake behind when its source moves.
class Field extends RefCounted:
	# Drift only transports surface detail. Poles hold the zonal terms.
	# The remaining coefficients are cosine/sine pairs in order of m.
	var drift := Vector3.ZERO
	var poles := Vector3.ZERO
	var l2 := Vector4.ZERO
	var l3 := Vector4.ZERO
	var l3_high := Vector2.ZERO
	var l4 := Vector4.ZERO
	var l4_high := Vector4.ZERO

	func project(n: Vector3) -> void:
		var z := n.z
		var z2 := z * z
		var x2 := n.x * n.x
		var y2 := n.y * n.y
		var q := Vector2(x2 - y2, 2.0 * n.x * n.y)
		var t := Vector2(n.x * (x2 - 3.0 * y2), n.y * (3.0 * x2 - y2))
		drift = n
		poles = Vector3(0.5 * (3.0 * z2 - 1.0), 0.5 * z * (5.0 * z2 - 3.0), 0.125 * ((35.0 * z2 - 30.0) * z2 + 3.0))
		l2 = Vector4(2.0 * n.x * z, 2.0 * n.y * z, q.x, q.y) * 0.866025404
		var f := 0.612372436 * (5.0 * z2 - 1.0)
		l3 = Vector4(f * n.x, f * n.y, 1.936491673 * z * q.x, 1.936491673 * z * q.y)
		l3_high = 0.790569415 * t
		f = 0.790569415 * z * (7.0 * z2 - 3.0)
		var g := 0.559016994 * (7.0 * z2 - 1.0)
		l4 = Vector4(f * n.x, f * n.y, g * q.x, g * q.y)
		f = 2.091650066 * z
		l4_high = Vector4(f * t.x, f * t.y, 0.739509973 * (q.x * q.x - q.y * q.y), 1.479019946 * q.x * q.y)
		pass

	func add_field(other: Field, weights: Vector3) -> void:
		drift += other.drift * weights.x
		poles += other.poles * weights
		l2 += other.l2 * weights.x
		l3 += other.l3 * weights.y
		l3_high += other.l3_high * weights.y
		l4 += other.l4 * weights.z
		l4_high += other.l4_high * weights.z
		pass

	func sample(at: Field) -> float:
		return poles.dot(at.poles) + l2.dot(at.l2) + l3.dot(at.l3) + l3_high.dot(at.l3_high) + l4.dot(at.l4) + l4_high.dot(at.l4_high)


var shape := Field.new()
var velocity := Field.new()
var probe := Field.new()
var quadrature: Array[Field] = []
var strain := ZERO
var shear := ZERO
var transport := Vector3.ZERO
var currents: Array[Current] = []
var rng := RandomNumberGenerator.new()


## Steering has a separate random stream from the drop schedule.
func start_currents(seed_value: int) -> void:
	rng.seed = seed_value ^ 0x6E8BE9
	currents.assign([Current.new(rng, 0.276, 1.0), Current.new(rng, 0.46, 0.61)])
	pass


func cache_direction(n: Vector3) -> void:
	var field := Field.new()
	field.project(n)
	quadrature.append(field)
	pass


func reset() -> void:
	shape = Field.new()
	velocity = Field.new()
	shear = ZERO
	transport = Vector3.ZERO
	# After a mode change, retain the course but rebuild pressure from rest.
	for flow in currents:
		flow.steering.z = 0.0
		flow.rate.z = 0.0
	update_strain()
	pass


func displacement(n: Vector3, sample_index: int = -1) -> float:
	if sample_index >= 0:
		return shape.sample(quadrature[sample_index])
	probe.project(n)
	return shape.sample(probe)


func rise_speed(n: Vector3) -> float:
	probe.project(n)
	return velocity.sample(probe)


## Sample the tangential velocity of the rolling cells at a future lift.
## Each angular velocity gives a different flow on the far side of the bath.
func current_at(n: Vector3) -> Vector3:
	var stream := 0.4 * transport.slide(n)
	for flow in currents:
		var pole := flow.crest.cross(flow.tangent)
		stream += pole.cross(n) * (flow.load * (0.52 + 0.48 * flow.steering.x))
	return stream.limit_length(1.0)


func pull(axis: Vector3, tension: float, dt: float) -> void:
	probe.project(axis)
	velocity.add_field(probe, DRAW * STIFFNESS * (tension * dt))
	pass


func recoil(axis: Vector3, strength: float) -> void:
	probe.project(axis)
	velocity.add_field(probe, -RELEASE * strength)
	pass


## Normal momentum presses the landing patch in. Tangential momentum
## pushes up a lip ahead of the impact and drains its upstream side.
func impact(axis: Vector3, inward: float, slide: Vector3, mass: float) -> void:
	probe.project(axis)
	velocity.add_field(probe, -RETURN * (inward * mass))
	var speed := slide.length()
	if speed > 0.0001:
		var offset := slide * (0.44 / speed)
		var impulse := SHEAR * (mass * minf(speed, 0.7))
		probe.project((axis + offset).normalized())
		velocity.add_field(probe, impulse)
		probe.project((axis - offset).normalized())
		velocity.add_field(probe, -impulse)
	pass


## Displace the free surface with a broad rise and a trailing trough.
## The symmetric tensor gives a tangential current (S n) × n that
## transports the surface pattern without inflating the whole sphere.
func circulate(dt: float) -> void:
	shear = ZERO
	var target := Vector3.ZERO
	# Two turns in a single step must consume their random draws in time order.
	if currents.size() == 2 and currents[1].remaining < currents[0].remaining and currents[0].remaining <= dt:
		currents.reverse()
	for flow in currents:
		flow.advance(dt, rng)
		var strength := flow.load * flow.steering.z
		var crest := flow.crest
		var trough := (crest * 0.52 - flow.tangent * 0.854).normalized()
		var impulse := Vector3(0.021, 0.019, 0.003) * STIFFNESS * (strength * dt)
		probe.project(crest)
		velocity.add_field(probe, impulse)
		probe.project(trough)
		velocity.add_field(probe, -impulse)
		var normal := crest.cross(flow.tangent)
		var pole := normal * (strength * 0.127)
		target += (0.54 * flow.tangent + 0.76 * normal) * (flow.steering.x * flow.load)
		shear.x += crest * pole.x + pole * crest.x
		shear.y += crest * pole.y + pole * crest.y
		shear.z += crest * pole.z + pole * crest.z
	transport = transport.lerp(target, 1.0 - exp(-0.89 * dt))
	pass


## Symplectic Euler at the same substep as the bridges. All active
## pulls have added to velocity before the free surface moves.
func advance(dt: float) -> void:
	circulate(dt)
	velocity.add_field(velocity, -DRAG * dt)
	velocity.add_field(shape, -STIFFNESS * dt)
	shape.add_field(velocity, Vector3.ONE * dt)
	update_strain()
	pass


## The quadrupole is n·Qn. Projecting Qn onto the tangent plane gives
## half its surface gradient, the lateral motion of the broad swell.
func update_strain() -> void:
	var polar := shape.poles.x
	var a := shape.l2 * 0.866025404
	strain = Basis(Vector3(a.z - 0.5 * polar, a.w, a.x), Vector3(a.w, -a.z - 0.5 * polar, a.y), Vector3(a.x, a.y, polar))
	pass


## Trace the surface pattern back through that motion. The first moment
## of the load draws material into the near shoulder, with no radial
## translation. Normalization removes the radial part of the flow.
func material_axis(n: Vector3, inlet: Vector3 = Vector3.ZERO) -> Vector3:
	return (n - (strain * n + shape.drift) * 1.55 - (shear * n).cross(n) - inlet).normalized()


func apply(material: ShaderMaterial) -> void:
	material.set_shader_parameter("u_body_shear", shear)
	material.set_shader_parameter("u_body_strain", strain)
	material.set_shader_parameter("u_body_drift", shape.drift)
	material.set_shader_parameter("u_body_poles", Vector2(shape.poles.y, shape.poles.z))
	material.set_shader_parameter("u_body_l3", shape.l3)
	material.set_shader_parameter("u_body_l3_high", shape.l3_high)
	material.set_shader_parameter("u_body_l4", shape.l4)
	material.set_shader_parameter("u_body_l4_high", shape.l4_high)
	pass
