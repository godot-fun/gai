extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A binary tree with a golden-angle turn between generations. Descendants
## inherit the animated joint at their parent, so branches stay connected.
static func cypress(r: Parts) -> void:
	var wind := 0.039*sin(r.motion*1.56)
	r.frame = Parts.xz(0.48*sin(r.motion*0.416)+0.14*r.cut) * Parts.yz(0.16*cos(r.motion*0.67))
	r.frame = r.frame.scaled(Vector3(0.954, 1.038, 0.953))
	r.frame.origin.y = 0.052
	grow(r, Vector3(0, 0.742, 0), Vector3.DOWN, 0, 1, wind)
	pass


static func grow(r: Parts, root: Vector3, axis: Vector3, depth: int, branch: int, wind: float) -> void:
	var variation := Parts.noise(branch*2.47+r.model_seed)
	var open := r.stroke(depth*0.127, 0.451+depth*0.115+variation*0.068)
	var fall := smoothstep(0.066*(4-depth), 0.901-0.035*depth, r.leave)
	var end := root + axis*open*(0.464*pow(0.768, depth))
	var width := (0.064-depth*0.012)*open
	r.rod(root, end, 0.54*width, F.BRASS, 0.53, open)
	r.gem(root, end, width, F.CRYSTAL, variation, open, 6, 0.125, 0.416667)
	if depth < 4:
		for side: int in 2:
			var angle := (1.0-2.0*side)*(0.579+0.245*variation+wind) + 0.072*sin(branch*2.73+r.motion)
			var direction := axis.rotated(Y, (depth-1.0)*0.47+0.31*variation)
			direction = direction.rotated(Z, angle*(1.0-fall)).slerp(Vector3.DOWN, 0.158)
			grow(r, end, direction, depth+1, branch*2+side, wind)
	else:
		var drift := Vector3(0.17*sin(branch), 0.94+0.48*variation, 0.17*cos(branch))*fall*fall
		var pivot := end+drift
		var reach := open*(1.0-0.56*fall)
		var leaf := axis.rotated(Z, 0.11*sin(r.motion*1.7+branch))
		r.gem(pivot, pivot+leaf*0.218*reach, reach*0.073, F.CRYSTAL, 0.66*variation, open, 4)
		for side: float in [-1.0, 1.0]:
			var tip := pivot + axis.rotated(Z, side*1.017+3.2*fall)*reach*0.196
			r.gem(pivot, tip, reach*0.062, F.CRYSTAL, 0.12+0.64*variation, open, 4)
		r.sphere(pivot+axis*0.023, reach*(0.048+0.026*variation), 0.99, open)
	pass


## A kinetic stack of plates. Each tier turns through the previous
## one's angle, then slides into a plane from alternating directions.
static func stairs(r: Parts) -> void:
	var wave := 0.94*sin(0.719*r.motion)
	r.frame = Parts.yz(-0.39+0.12*cos(r.motion*0.686)).rotated(Z, -0.143+0.097*wave)
	for i in 19:
		var t := i/18.0
		var side := 2.0*(i % 2)-1.0
		var step := r.stroke(0.39*t, 0.581+0.418*t)
		var split := smoothstep(0.31*t, 0.74+t*0.25, r.leave)
		var theta := r.motion*0.48 + 0.196*i + wave*2.09*t + 0.117*r.cut*i
		var width := (0.401 + 0.066*cos(t*TAU+wave))*step
		var level := 0.641 - 1.282*t
		var pose := Parts.xz(theta+1.694*split)
		pose.origin = Vector3(side*(0.67*(1.0-step)+0.38*split), level*step, 0)
		pose = pose.rotated(Z, side*(1.0-step)*0.99 + 0.64*split)
		var board := Vector3(width, 0.022*step, width)
		r.add(pose.scaled_local(board), S.BOX, F.ENAMEL, 0.172+0.757*t, step)
		var rim := pose * Parts.at(0, -0.014*step, 0)
		r.add(rim.scaled_local(Vector3(width*1.031, 0.004*step, width*1.031)), S.BOX, F.BRASS, t, step)
	r.rod(Vector3.DOWN*0.73, Vector3.UP*0.73, 0.041*r.stroke(0, 0.53), F.BRASS, 0.87, 1.0)
	pass


## Twelve lancets are assembled like a stained glass window. Each
## keystone captures two facets and a hinged finial.
static func window(r: Parts) -> void:
	var base := Parts.xy(r.motion*0.087) * Parts.xz(0.34*sin(0.78*r.motion))
	base = base.rotated(X, -0.312 + 0.22*cos(0.53*r.motion))
	for i in 12:
		var heading := i*TAU/12.0
		var wave := sin(heading*3.0+r.motion*1.32)
		var order := float(i % 3)*0.151
		var open := r.stroke(order, 0.638+order)
		var flip := smoothstep(order, 0.642+order, r.leave)
		var hinge := (1.0-open)*1.29 - 1.73*flip
		r.frame = base * Parts.xy(heading+0.43*flip)
		r.frame *= Parts.at(0.163*open, 0, 0) * Parts.xz(hinge).scaled(Vector3.ONE*open)
		var crest := Vector3(0.347, 0, 0.243+0.047*wave)
		var tip := Vector3(0.691, 0, -0.033)
		var l := Vector3(0.433, -0.144, 0.021)
		var h := Vector3(0.433, 0.144, 0.021)
		r.triangle(Vector3.ZERO, l, crest, F.BLADE, 0.17, open)
		r.triangle(Vector3.ZERO, h, crest, F.BLADE, 0.62, open)
		r.triangle(tip, l, crest, F.PAPER, 0.63, open)
		r.triangle(tip, h, crest, F.PAPER, 0.27, open)
		r.hoop(Parts.at(0.548, 0.143, -0.022), 0.148, 0.014, F.BRASS, 0.58, open)
		r.gem(crest, tip+X*0.089, 0.046, F.CRYSTAL, 0.88, open)
	r.frame = base
	var hub := r.stroke(0.211, 0.735)
	r.sphere(Z*0.164, 0.192*hub, 0.96, hub)
	pass


## A set of eccentric gimbals, each with its own equator and satellite.
## The axes precess independently around a small faceted nucleus.
static func orrery(r: Parts) -> void:
	var rise := r.stroke(0.01, 0.71)
	var split := smoothstep(0.13, 0.94, r.leave)
	r.frame = Parts.yz(0.21*cos(r.motion*0.622)).rotated(Z, 0.134*r.motion)
	for i in 4:
		var open := r.stroke(0.103*i, 0.632+0.117*i)
		var axis := i*PI*0.25 + r.motion*0.224
		var angle := (1.147+0.272*sin(0.706*r.motion+i))*open
		var rim := Parts.xy(axis + split*1.34) * Parts.yz(angle + i*split)
		var dist := (0.877-0.057*i)*open
		var v := r.motion*(1.13+0.17*i) + i*1.96 + 2.191*split
		r.hoop(rim, dist, 0.014*open, F.BRASS, 0.71, open)
		r.hoop(rim, 0.936*dist, 0.009*open, F.WIRE, 0.33, open)
		for side: float in [-1.0, 1.0]:
			var center := rim * (X.rotated(Z, v)*side*dist)
			r.sphere(center, open*(0.067 + 0.025*side), 0.48+0.481*side, open)
	for i in 8:
		var a := i*TAU/8.0 + 0.714*r.motion
		var distal := Vector3(0.252*cos(a), 0.252*sin(a), 0.157*cos(a*3.0+r.motion))*rise
		r.gem(Vector3.ZERO, distal, 0.102*rise, F.CRYSTAL, i/8.0, rise, 4, 0.375, 0.625)
	r.sphere(Vector3.ZERO, 0.147*rise, 0.45, rise)
	pass
