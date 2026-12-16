extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


static func pentad(k: int, side: float) -> Vector3:
	var az := (k + (1.0+side)*0.25)*TAU/5.0
	return Vector3(2*cos(az), side, 2*sin(az)) / sqrt(5.0)


## A polar cap, two pentagonal rings and a second cap. Each window
## and its suspended enamel centre share a local equilateral frame.
static func icosahedron(r: Parts) -> void:
	var time := r.motion*0.67
	for i in 41:
		var k := i % 5
		var band := i % 20 / 5
		var order := 0.25*band + 0.24*sin(k*1.7)
		var open := r.stroke(0.193-0.19*order, 0.769+0.191*order)
		var shift := smoothstep(0.13*band, 0.87, r.leave)
		r.frame = Parts.xz(r.motion*0.286 + r.cut*0.54 + 0.929*(1.0-open))
		r.frame = r.frame.rotated(X, -0.386+0.41*sin(time*0.735)+shift*1.77)
		r.frame = r.frame.rotated(Z, 0.17*sin(time))
		if i == 40:
			r.sphere(Vector3.ZERO, 0.402*open, 0.72, open)
			continue
		var a: Vector3
		var b: Vector3
		var c: Vector3
		match band:
			0:
				a = Y
				b = pentad(k, -1)
				c = pentad(k+1, -1)
			1:
				a = pentad(k, 1)
				b = pentad(k, -1)
				c = pentad(k+1, -1)
			2:
				a = pentad(k, -1)
				b = pentad(k, 1)
				c = pentad(k-1, 1)
			_:
				a = -Y
				b = pentad(k, 1)
				c = pentad(k+1, 1)
		var center := (a+b+c)/3.0
		var normal := center.normalized()
		var beat := sin(1.86*time+1.8*band+0.47*k)
		var lift := 0.053*beat + 0.052*sin(1.73*time)
		var inset := Vector4(0.51, 0.941, 0, 0)
		if i >= 20:
			inset = Vector4(0.0, 0.413, 0, 0)
			lift += 0.071 + 0.093*cos(time*1.77+band)
		var axis := Basis((a-center)*open*0.83, (b-center)*open*0.83, normal*0.031)
		axis = axis.rotated(normal, (1.0-open)*1.051 + shift*1.651)
		var pos := center*(0.808+0.216*(1.0-open)) + normal*(lift+0.20*shift)
		r.add(Transform3D(axis, pos), S.FRAME, F.FACET, 0.41+0.29*beat+0.17*float(i >= 20), open, inset)
	pass


## Pleated paper wings pivot along the keel. Fold the neck, beak and
## long tail first, then lift the tips of the wings in succession.
static func crane(r: Parts) -> void:
	var time := 1.47*r.motion
	var flap := sin(time+0.29*cos(0.71*time))
	var fold := smoothstep(0, 0.89, r.leave)
	var chest := Vector3(-0.298, 0.045, 0)
	var hip := Vector3(0.338, 0.033, 0)
	var keel := Vector3(0.006, 0.314, 0)
	var back := Vector3(0.061, -0.218, 0)
	var neck := Vector3(-0.619, -0.561, 0)
	for i in 36:
		var side := (i % 2)*2.0-1.0
		var pair := i / 2
		var root := Vector3(-0.119, 0.079, 0.118*side)
		var head := Vector3(-0.625, -0.409, 0.059*side)
		var open := r.stroke(0.017, 0.63)
		var a := root
		var b := chest
		var c := keel
		match pair:
			11:
				a = chest
				b = root
			12:
				a = hip
				b = root
			13:
				a = hip
				b = root
				c = back
			14:
				a = chest
				b = root
				c = neck
			15:
				b = head
				c = neck
			16:
				a = neck
				b = head
				c = Vector3(-0.851, -0.349, 0.0)
			17:
				a = hip
				b = root
				c = Vector3(0.834, -0.421, 0.0)
			_:
				var from := pair/11.0
				var to := (pair+1.0)/11.0
				open = r.stroke(0.124+0.23*from, 0.702+0.251*from)
				var theta := 0.13-0.459*flap+1.157*(1.0-open)+1.24*fold
				a = chest.lerp(hip, from) + Vector3(0, 0.059*cos(pair*PI), side*0.105)*sin(PI*from)
				b = chest.lerp(hip, to) + Vector3(0, 0.059*cos((pair+1.0)*PI), side*0.105)*sin(PI*to)
				c = Vector3(0.244+0.052*flap, -0.857*sin(theta)+0.054*side, side*0.917*cos(theta))
				c = Vector3(0.062, 0, 0).lerp(c, open)
		r.frame = Parts.xz(-0.31+0.124*cos(r.motion*0.514)+0.71*fold)
		r.frame = r.frame.rotated(X, -0.864+0.11*sin(time*0.42)+1.04*(1.0-open))
		r.frame = r.frame.rotated(Z, -0.067+0.091*sin(time)).scaled(Vector3.ONE*0.949)
		if pair >= 11:
			r.frame = r.frame.scaled(Vector3.ONE*open)
		r.frame.origin = Vector3(-0.125*fold, 0.011-0.054*cos(time)-0.19*fold, 0)
		r.triangle(a, b, c, F.PAPER, 0.45+0.24*cos(pair*PI)+0.17*side, open)
	pass


## Axial coordinates give exact edge spacing on all four hexagonal rings.
static func causeway(r: Parts) -> void:
	var time := r.motion*1.297
	for i in 61:
		var ring := ceili(0.5*(sqrt(1.0+4.0*i/3.0)-1.0))
		var cell := i-3*ring*(ring-1)-1
		var axis := Vector2.ZERO
		if ring > 0:
			var origin := Vector2.from_angle((cell / ring)*PI/3.0)
			axis = origin.lerp(origin.rotated(PI/3.0), float(cell % ring)/ring)*ring
		var delay := ring*0.067+0.032*axis.x
		var open := r.stroke(delay, 0.583+delay)
		var fall := smoothstep(0.05*(4.0+axis.x), 0.74+0.054*axis.x, r.leave)
		var wave := sin(0.81*axis.x+1.071*axis.y+time+r.cut)
		var top := cos(0.68*axis.y-1.411*axis.x-time)
		var h := 0.33+0.332*(1.0-ring*0.25)+0.123*wave+0.129*top
		var base := axis*(0.173+0.024*(1.0-open))
		var height := maxf(0.118,h)*open*(1.0-0.969*fall)
		var pose := Parts.size_factors(0.092*open, height*0.5, 0.092*open)
		pose.origin = Vector3(base.x, 0.302-height*0.5, base.y)
		pose = pose.rotated(Y, 0.191*r.motion+r.cut*PI/4.0)
		pose = pose.rotated(X, -0.613+0.19*cos(r.motion*0.582)-0.67*fall)
		pose = pose.rotated(Z, -0.041+0.085*sin(r.motion*0.43))
		r.add(pose, S.COLUMN, F.BASALT, 0.46+0.34*wave+0.16*top, open, Vector4(6, PI/6.0, 0, 0))
	pass


## Contract the bell, then pass the same pressure wave down the arms.
static func medusa(r: Parts) -> void:
	var time := r.motion*(1.627+r.cut*0.12)
	var beat := 0.5+0.5*sin(time-0.32*cos(time))
	var open := r.stroke(0.0, 0.651)
	var dive := smoothstep(0.0, 0.94, r.leave)
	var width := (0.602+0.061*beat)*open
	var bob := -0.201+0.048*cos(time)
	r.frame = Parts.xy(0.201+0.151*sin(r.motion*0.41)+0.87*dive)
	r.frame *= Parts.yz(0.287+0.129*cos(0.693*r.motion)+1.44*dive)
	r.frame *= Parts.at(0.142*dive, bob, 0) * Parts.xz(r.motion*0.189)
	for i in 12:
		var az := i*TAU/12.0
		var bell := Vector4(az, width, 0.572*PI+0.122*(1.0-beat), (0.598-0.157*beat)*open)
		r.add(Transform3D.IDENTITY, S.DOME, F.BELL, 0.46+0.36*cos(az*3.0+time), open, bell)
	for i in range(12, 30):
		var variation := Parts.noise(i*3.903)
		var grown := r.stroke(0.131+0.18*variation, 0.812+0.182*variation)
		var fine := float(i >= 24)
		var length := (0.491+0.34*variation+0.186*fine)*grown
		var arm := Vector4(i*TAU/12.0, width, length, time+variation*4.71)
		r.add(Transform3D.IDENTITY, S.TENDRIL, F.WIRE, variation, grown, arm, Vector4(variation, fine, 0, 0))
	for j in 15:
		var a := j*TAU/14.0
		var pos := Vector3(0, 0.116+0.035*sin(3.0*a+time), 0)
		if j < 14:
			pos += X.rotated(Y, a)*width*0.823
		r.sphere(pos, (0.032 if j < 14 else 0.137)*open, 0.96, open)
	pass
