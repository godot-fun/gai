extends Skeleton3D

## Each cross-section follows one frame on the spine. Keep the mesh, UVs
## and round tip attached to those frames throughout a change of posture.
const STEPS := 56
const CAP_RINGS := 8
const LAST_RING := STEPS + CAP_RINGS
const SIDES := 24
const WRAP_TIP := Vector3(1.73, -0.16, 0.66)

var spine := PackedVector3Array()
var coil := PackedVector3Array()
var open_angles := PackedVector3Array()
var wrap_links := PackedVector3Array()
var heading := NAN
var velocity := 0.0
var lag := 0.0


func _init() -> void:
	var tangent_angle := 0.0
	var last := Vector3.ZERO
	for i in STEPS+1:
		add_bone("Tail%d" % i)
		spine.append(rest_point(float(i)/STEPS))
		if i == 0:
			continue
		var link := spine[i] - spine[i-1]
		var plane := Vector2(link.x, link.y)
		# Unwrap the tangent through the full turn. Blending positions
		# directly would pinch the loop shut halfway through a gesture.
		tangent_angle += angle_difference(tangent_angle, plane.angle())
		coil.append(Vector3(tangent_angle, plane.length(), link.z))
		var u := (i - 0.5)/STEPS
		var raised := 0.15 + 1.12*smoothstep(0.0, 0.68, u) + 0.68*smoothstep(0.60, 1.0, u)
		var trailing := 0.14 + 0.55*sin(TAU*u) + 0.83*u
		var low := 0.12 - 1.22*smoothstep(0.015, 0.46, u) + 1.42*smoothstep(0.50, 0.94, u)
		open_angles.append(Vector3(raised, trailing, low))
		# The resting plume rounds the haunch, dips to the floor, then
		# curls back under the chin. Cache each link in dock coordinates.
		var point := Vector3.ZERO.bezier_interpolate(Vector3(0.05, -0.34, 0.98), Vector3(1.21, -0.55, 1.34), WRAP_TIP, float(i)/STEPS)
		wrap_links.append(point - last)
		last = point
	for i in STEPS+1:
		var frame := section(i)
		set_bone_rest(i, frame)
		set_bone_pose(i, frame)
	pass


## Begin at the dock and curl in depth so the tip clears the first turn.
static func rest_point(u: float) -> Vector3:
	var angle := 7.72*u - PI/2
	var radial := Vector3(cos(angle), sin(angle), 0.0)
	var side := -0.025*u - 0.205*pow(u, 2.5)
	var reach := 0.205*(1.0 - exp(-17.0*u)) + 0.039*u*u
	return Vector3(reach, 0.40, side) + radial*(0.40 - 0.333*u)


func section(i: int) -> Transform3D:
	var tangent := (spine[mini(i+1, STEPS)] - spine[maxi(i-1, 0)]).normalized()
	var inward := Vector3.BACK.cross(tangent).normalized()
	return Transform3D(Basis(tangent, inward, tangent.cross(inward)), spine[i])


## Exact damped spring for the tuft relative to the moving dock.
## Zero-delta stills must not advance the spring during an orbit capture.
func follow_turn(target: float, delta: float) -> void:
	if delta <= 0.0:
		return
	if is_nan(heading) or delta > 0.25:
		heading = target
		velocity = 0.0
		lag = 0.0
		return
	const DECAY := 11.0
	const RATE := 15.0
	var offset := clampf(lag + angle_difference(target, heading), -0.42, 0.42)
	heading = target
	var a := cos(RATE*delta)
	var b := sin(RATE*delta)/RATE
	var damping := exp(-DECAY*delta)
	lag = damping*(offset*a + (velocity + DECAY*offset)*b)
	velocity = damping*(velocity*a - (DECAY*velocity + (RATE*RATE+DECAY*DECAY)*offset)*b)
	pass


## Integrate the bend from the hip outwards. A wave of flex reaches
## the pale tuft after the root has already changed direction.
func bend(open: float, drop: float, phase: float, energy: float, tail_wrap: float = 0.0, chin: Vector3 = Vector3.ZERO) -> void:
	# Quadratic interpolation keeps the tip's velocity continuous through
	# horizontal, particularly as a running dog settles down to sleep.
	var up := 1.0 - drop
	var posture := Vector3(up*up, 2.0*up*drop, drop*drop)
	var reach := (0.83 + (0.40 if up > drop else 0.15)*(up-drop)*(up-drop))/STEPS
	# Ease out as the coil opens. Curve away from the cheek only after
	# clearing the haunch so the first few rings stay above the knee.
	var release := open*(2.0 - open)
	var arc := 0.94*release*(1.0 - release)
	var mirror := Vector3(1.0, 1.0, -signf(tail_wrap))
	var offset := chin - WRAP_TIP*mirror
	for i in STEPS:
		var u := (i+0.5)/STEPS
		var link := coil[i]
		var wave := phase - 1.78*u
		var angle := lerpf(link.x, open_angles[i].dot(posture), release) - arc*smoothstep(0.0, 0.26, u)
		angle += 0.27*release*energy*u*sin(wave)
		var length := lerpf(link.y, reach, release)
		var side := lerpf(link.z, (-0.06 - 0.15*posture.x + 0.21*energy*u*cos(wave))/STEPS, release)
		var segment := Vector3(cos(angle)*length, sin(angle)*length, side)
		segment = segment.rotated(Vector3.UP, lag*u*u*(1.0-0.8*drop))
		if tail_wrap != 0.0:
			# Distribute the chin correction along the curve with the
			# derivative of smoothstep, keeping both end tangents intact.
			var curled := wrap_links[i]*mirror + offset*(6.0*u*(1.0-u)/STEPS)
			segment = segment.lerp(curled, absf(tail_wrap))
		spine[i+1] = spine[i] + segment
	for i in STEPS+1:
		set_bone_pose(i, section(i))
	pass


## Keep cream markings on the inside of the bend. The cap shares the
## final ring's bone and turns its normals toward the tangent.
func build_mesh() -> Mesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in LAST_RING+1:
		var bone := mini(i, STEPS)
		var frame := get_bone_rest(bone)
		var t := float(i)/LAST_RING
		var cap := maxf(0.0, i-STEPS)*PI/(2.0*CAP_RINGS)
		var u := float(bone)/STEPS
		var radius := 0.106 + 0.075*sin(PI*u) - 0.019*smoothstep(0.52, 0.9, u)
		radius *= sqrt(minf(1.0, 19.0*u))
		surface.set_bones(PackedInt32Array([bone, 0, 0, 0]))
		surface.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
		for j in SIDES:
			var a := TAU*j/SIDES
			var normal := frame.basis*Vector3(sin(cap), -cos(a)*cos(cap), sin(a)*cos(cap))
			surface.set_normal(normal)
			surface.set_uv(Vector2(t, 0.5+0.5*cos(a)))
			surface.add_vertex(frame.origin + normal*radius*Vector3(1.0, 1.0, 1.08))
			if i == 0:
				continue
			var k := i*SIDES+j
			var n := i*SIDES+(j+1)%SIDES
			# At either pole the ring shrinks to a single point.
			if i > 1:
				surface.add_index(k-SIDES)
				surface.add_index(n-SIDES)
				surface.add_index(k)
			if i < LAST_RING:
				surface.add_index(k)
				surface.add_index(n-SIDES)
				surface.add_index(n)
	return surface.commit()
