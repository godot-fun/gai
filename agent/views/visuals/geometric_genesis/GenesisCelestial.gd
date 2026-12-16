extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## Four quadrants share one globe, seven annuli and six satellites.
static func saturn(r: Parts) -> void:
	var wake := r.stroke(0.01, 0.675)
	var lift := smoothstep(0.02, 0.98, r.leave)
	var tilt := -0.436 + 0.097*sin(0.411*r.motion)
	var skew := -0.33 + 0.139*sin(0.292*r.motion) + 0.17*r.cut
	r.frame = Parts.xy(skew+1.18*lift) * Parts.yz(tilt)
	var radius := (0.459-0.024*r.cut)*wake*(1.0-0.67*lift)
	var globe := Transform3D(Basis(X, Z, -Y), Vector3.ZERO)
	globe = globe.scaled(Vector3.ONE*radius).rotated(Y, 0.23*r.motion+3.11*(1.0-wake))
	for i in 4:
		r.add(globe, S.SPHERE, F.PLANET, tilt, wake, Vector4(0.5, 0.5, (i % 2)*0.5, (i / 2)*0.5))
	for j in 7:
		wake = r.stroke(0.111+0.032*j, 0.717+0.04*j)
		var width := 0.083 if j == 3 else (0.029 if j % 2 == 1 else 0.013)
		var dist := 0.56 + 0.052*j + (0.054 if j >= 4 else 0.0)
		var arc := Vector4(dist, width, minf(wake, 1.0), 0.38*r.motion-0.19*j)
		var ring := Parts.yz(0.012*(j-3.0) + (1.0-wake)*1.92 - lift*(1.6+0.35*j))
		r.add(ring.scaled(Vector3.ONE*(0.48+0.52*wake)), S.DISC, F.ANNULUS, j, wake, arc)
	for i in range(11, 17):
		wake = r.stroke(0.32, 0.859 + 0.025*(i-11))
		var phase := (0.28+0.21*sin(i))*r.motion + i*2.4
		var pos := X.rotated(Y, phase).rotated(X, 0.46*sin(i*1.9)-lift*1.92) * 0.838
		r.sphere(pos*wake, (0.093 if i == 16 else 0.031)*wake, 0.49+0.48*cos(i), wake)
	pass


## Branches sprout in pairs, with the outer twigs breaking away first.
static func frost(r: Parts) -> void:
	for i in 97:
		var arm := i / 16
		var id := i % 16
		var a := arm*TAU/6.0
		var jitter := 0.041*cos(r.motion*0.98+a)
		var open := r.stroke(0.012*arm, 0.67+0.011*arm)
		var fall := smoothstep(0.013*arm, 0.97, r.leave)
		var slot := (id-1)/2
		var side := 2.0*(id % 2)-1.0
		var start := 0.0
		var length := 0.947
		var ray := 0.0
		var width := 0.084
		var offset := Vector3.ZERO
		if id > 0 and id < 15:
			var order := slot % 5
			start = 0.15+0.131*order
			open = r.stroke(0.143+order*0.051+0.031*sin(a), 0.719+0.049*order)
			fall = smoothstep(0.036*slot, 0.73, r.leave)
			length = 0.316-0.034*order
			width = 0.039+0.008*cos(order)
			ray = side*(0.96+jitter+0.076*r.cut)
			if slot >= 5:
				offset = X.rotated(Z, ray)*0.184*open
				ray += side*0.969
				width *= 0.54
				length *= 0.39
		r.frame = Parts.xy(a + r.motion*0.134 + 0.19 + 1.06*fall)
		r.frame = r.frame.rotated(X, 0.222*cos(0.51*r.motion) + fall*(1.4+0.37*sin(a)))
		r.frame.origin.y = 0.21*fall*fall
		if i == 96 or id == 15:
			var pos := Vector3(0.0 if i == 96 else open*0.864, 0, 0.063)
			r.sphere(pos, (0.137 if i == 96 else 0.047)*open, 0.51 if i == 96 else 0.99, open)
			continue
		var pose := Parts.size_factors(width, length*0.5, width).scaled(Vector3.ONE*open)
		pose.origin.y = -length*open*0.5
		pose = pose.rotated(Z, PI*0.5 + ray*open + 0.95*side*fall)
		pose.origin += offset + Vector3(start, 0, jitter+0.019*side)
		var cut := Vector4(4, 0.375, 0.625, 0.45*r.motion+side*0.519)
		r.add(pose, S.GEM, F.CRYSTAL, 0.45+0.32*side, open, cut)
	pass


## A ruled hyperboloid. Straight generators connect opposite rims.
static func spool(r: Parts) -> void:
	var rise := r.stroke(0.0, 0.79)
	var flatten := smoothstep(0.03, 0.94, r.leave)
	var height := 0.681*rise*(1.0-0.86*flatten)
	var radius := (0.557+0.036*sin(r.motion*0.87))*rise
	var spread := rise*(1.27+0.133*sin(r.motion*0.94)-0.071*r.cut)
	r.frame = Parts.xz(0.316*r.motion)
	r.frame = r.frame.rotated(X, -0.35+0.144*sin(r.motion*0.51)-0.53*flatten)
	r.frame = r.frame.rotated(Z, -0.097+0.176*cos(r.motion*0.34)-0.81*flatten)
	for i in 48:
		var side := -1.0 if i < 24 else 1.0
		var angle := (i % 24)*TAU/24
		var fill := r.stroke(0.18+0.09*cos(angle), 0.82+0.145*sin(angle))
		var pose := Parts.size_factors(radius, height, radius).rotated(Y, angle)
		r.add(pose, S.DISC, F.STRINGS, 0.5+0.48*side, fill, Vector4(0.123, side*spread, fill, 0))
	for j in 3:
		for side: float in [-1.0, 1.0]:
			var rim := Parts.yz(PI*0.5)
			rim.origin.y = side*(height + j*0.038*rise)
			var circle := Vector4(radius*(1.0-0.035*j), rise*(0.029 if j == 0 else 0.013), 0, 0)
			r.add(rim, S.RING, F.BRASS, 0.8, rise, circle)
	for i in range(54, 68):
		var t := fposmod(0.25*r.motion+0.618*i, 1.0)
		var variation := Parts.noise(i)
		var phase := i*2.4 + r.motion*1.34
		var dist := pow(absf(2.0*t-1.0), 1.6)*0.383*variation*rise
		var pos := Vector3(cos(phase)*dist, height*(2.0*t-1.0), sin(phase)*dist)
		r.sphere(pos, (0.029+0.042*variation)*sin(PI*t)*rise, 0.96, rise)
	pass


## The tube radius grows in proportion to the spiral. Each whorl rests
## on the one before it, with the pearl suspended just inside the lip.
static func nautilus(r: Parts) -> void:
	var yaw := -0.16+0.22*cos(r.motion*0.593)
	var turns := 2.21+0.15*r.cut
	var tilt := 0.624+0.18*sin(r.motion*0.581)
	var angle := -0.217+0.097*cos(r.motion*0.49)
	for i in 37:
		var chamber := (i+0.5)/36.0 if i < 36 else 35.91/36.0
		var open := r.stroke(0.369*chamber, 0.567+0.427*chamber)
		var close := smoothstep(0.42*(1.0-chamber), 0.961-0.42*chamber, r.leave)
		var shift := 0.32+0.29*cos(r.motion*0.364)+close*0.97
		r.frame = Parts.xz(yaw) * Parts.xy(shift) * Parts.yz(tilt)
		r.frame *= Parts.at(-0.084, 0.098, 0) * Parts.xy(-2.04*(1.0-open)-4.19*close*chamber)
		r.frame = r.frame.scaled_local(Vector3.ONE*open*(0.958-0.42*close))
		if i < 36:
			r.add(Transform3D.IDENTITY, S.CHAMBER, F.NACRE, chamber, open, Vector4(i, turns, angle, 0))
		else:
			var theta := TAU*turns*(chamber-1.0)
			var dist := 0.689*exp(0.167*theta)
			var pearl := X.rotated(Z, theta+angle)*dist
			r.frame = r.frame.scaled_local(Vector3.ONE*0.992)
			r.sphere(pearl, dist*(0.295+0.219*(1.0-open)), 0.97, open)
	pass
