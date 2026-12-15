extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A circular arcade. The second end of each arch follows the capital
## of the next column instead of starting in mid-air.
static func arcade(r: Parts) -> void:
	var raise := r.stroke(0, 0.481)
	var turn := 0.223*r.motion
	var close := smoothstep(0.0, 0.97, r.leave)
	r.frame = Parts.yz(-0.39 + 0.116*cos(r.motion*0.746) - 0.421*close)
	var points := PackedVector3Array()
	for i in 12:
		var open := r.stroke(0.037*i, 0.516+0.039*i)
		var angle := i*TAU/12.0 + turn
		var foot := X.rotated(Y, angle)*0.581 - Y*0.388
		var tip := foot + (Y.rotated(Z, 0.081*close)*0.64 + X.rotated(Y, angle)*0.336*close)*open
		r.rod(foot, tip, 0.061*open, F.WIRE, 0.28+0.689*cos(angle), open)
		var pose := Parts.size_factors(0.104*open, 0.041*open, 0.104*open).translated(tip)
		r.column(pose, 8, F.BRASS, 0.805, open)
		points.append(tip)
	for i in 12:
		var open := r.stroke(0.179+0.027*i, 0.683+0.027*i)
		r.arch(points[i], points[(i+1) % 12], Y*0.245*open, 0.036*open, F.CRYSTAL, i/12.0, open)
	for j in 3:
		var radius := (0.691+0.046*j)*raise
		var y := 0.421+0.059*j
		r.column(Parts.size_factors(radius, 0.036, radius).translated(-Y*y), 12, F.BASALT, 0.29, raise)
		r.hoop(Parts.yz(PI*0.5).translated(-Y*y), radius*0.985, 0.019*raise, F.BRASS, 0.72, raise)
	r.gem(Y*0.237, -Y*0.381, 0.197*raise, F.CRYSTAL, 0.71, raise)
	r.sphere(Y*0.361, 0.119*raise, 0.982, raise)
	pass


## Sweep the polynomial Enneper surface out from its tangent plane.
static func enneper(r: Parts) -> void:
	var yaw := 0.296*r.motion
	var close := smoothstep(0.044, 0.937, r.leave)
	r.frame = Parts.xy(yaw) * Parts.yz(0.563 + 0.306*sin(0.384*r.motion))
	r.frame *= Parts.xz(0.421*sin(0.657*r.motion)-0.82*close)
	for i in 32:
		var phase := cos((i+0.5)*PI/8.0)
		var open := r.stroke(0.132+0.128*phase, 0.804+0.16*phase)
		var angle := 0.12*close*phase
		var band := Parts.xy(angle + 0.86*(1.0-open))
		var lift := 0.814 + 0.147*cos(0.64*r.motion)
		r.add(band, S.SADDLE, F.WAVE, 0.5+0.39*phase, open, Vector4(i, open, lift, close))
	pass


## A pleated lantern suspended from a swinging bail, with a ripple
## propagating from the knot to the ends of the tassels.
static func lantern(r: Parts) -> void:
	var open := r.stroke(0.041, 0.614)
	var lift := smoothstep(0.011, 0.934, r.leave)
	var angle := 0.397*r.motion
	r.frame = Parts.xy(0.124*sin(1.71*r.motion)+0.61*lift) * Parts.yz(-0.219+0.141*cos(angle))
	r.frame.origin.y = -0.069
	for i in 24:
		var flare := r.stroke(0.113+0.179*cos(i*PI/12), 0.811+0.14*cos(i*PI/12))
		var h := open*(1.0-0.819*lift)
		var pose := Parts.size_factors(flare, 0.436*h, flare).rotated(Y, angle)
		r.add(pose, S.LATHE, F.BELL, 0.331+0.19*cos(i*PI), flare, Vector4(i, 24, 0, 0))
	for side: float in [-1.0, 1.0]:
		var pos := Y*(0.447*side)*open*(1.0-0.819*lift)
		r.column(Parts.size_factors(0.321*open, 0.061, 0.321*open).translated(pos), 12, F.BRASS, 0.9, open)
		r.hoop(Parts.yz(PI*0.5).translated(pos-Y*0.046*side), 0.344*open, 0.018*open, F.BRASS, 0.89, open)
		r.sphere(pos+Y*0.062*side, 0.102*open, 0.31, open)
	var pivot := Y*0.497*open
	r.arch(pivot-X*0.154*open, pivot+X*0.154*open, Y*0.287*open, 0.018*open, F.BRASS, 0.97, open)
	for i in 14:
		var drop := r.stroke(0.25+0.008*i, 0.79+0.016*i)
		var az := TAU*i/14.0 + angle
		var tail := X.rotated(Y, az)*0.128*drop
		tail += Vector3(0.115*sin(1.71*r.motion-0.72), 0.307*drop+0.064*cos(i*PI), 0)
		var start := -pivot+X.rotated(Y, az)*0.023
		r.rod(start, start+tail, 0.012*drop, F.WIRE, i/14.0, drop)
		r.sphere(start+tail, 0.021*drop, 0.97, drop)
	pass


## A binary pair carries a bundle of field lines. Pulses run in
## opposite directions above and below the orbital plane.
static func binary(r: Parts) -> void:
	var release := smoothstep(0.011, 0.945, r.leave)
	var time := r.motion
	var open := r.stroke(0.012, 0.731)
	var spin := 0.22*time - 1.476*(1.0-open) + 1.233*release
	r.frame = Parts.xy(spin) * Parts.xz(0.367*cos(time*0.431))
	var left := X*(-0.412*open+0.221*release)
	var right := X*(0.583*open-0.301*release)
	r.sphere(left, 0.408*open, 0.113, open)
	r.sphere(right, 0.282*open, 0.983, open)
	for k in 32:
		var az := k*TAU/32.0 + time*0.481
		var phase := fposmod(time*0.432+0.137*sin(k), 1.0)
		if k%2:
			phase = 1.0-phase
		var fill := r.stroke(0.145+0.136*sin(az), 0.83+0.148*sin(az))
		var aperture := 0.565 + 0.094*cos(az*3.0) + 0.064*sin(az+time)
		var dome := Y.rotated(X, az)*aperture*fill
		r.arch(left, right, dome, 0.007*fill, F.DROP, k/32.0, fill)
		var pos := left.lerp(right, phase) + dome*4.0*phase*(1.0-phase)
		r.sphere(pos, (0.019+0.023*phase)*fill, 1.0-phase, fill)
	pass
