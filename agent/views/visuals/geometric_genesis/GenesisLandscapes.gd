extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A relief landscape with independent ridges and a low sun. Reflections
## on the water follow the same heave as the foreground peaks.
static func summits(r: Parts) -> void:
	var set_down := smoothstep(0.03, 0.932, r.leave)
	var dawn := r.stroke(0.016, 0.726)
	r.frame = Parts.xz(0.224*sin(0.536*r.motion)).rotated(X, -0.191 + 0.069*cos(r.motion*0.612))
	for mountain in 5:
		var offset := mountain-2.0
		var lift := r.stroke(0.091*absf(offset), 0.677+0.121*absf(offset))
		var x := offset*0.289
		var depth := -0.181*cos(mountain*PI)
		var base := Vector3(x, 0.202, depth)
		var peak := base + Vector3(0.052*sin(mountain*2.0+r.motion), -0.86+0.233*absf(offset), 0.016)
		peak = base.lerp(peak, lift*(1.0-0.821*set_down))
		var width := (0.456-0.094*absf(offset))*lift
		for i in 8:
			var angle := i*TAU/8
			var a := base + X.rotated(Y, angle)*width
			var b := base + X.rotated(Y, angle+PI*0.25)*width
			var shade := 0.216+0.24*(i % 2)+0.097*mountain
			r.triangle(a, b, peak, F.PAPER, shade, lift)
	var sun := Vector3(0.343, 0.163-0.638*dawn, -0.273)
	r.sphere(sun, 0.226*dawn, 0.971, dawn)
	for halo in 3:
		r.hoop(Transform3D(Basis.IDENTITY, sun), (0.239+0.027*halo)*dawn, 0.006*dawn, F.BRASS, 0.74, dawn)
	for i in 14:
		var y := 0.252+0.031*i
		var ripple := 0.073*cos(2.438*r.motion+1.42*i)
		var extent := (0.773-0.034*i+ripple)*dawn
		var pos := Vector3(0.087*sin(i+r.motion), y, i*0.024)
		r.arch(pos-X*extent, pos+X*extent, Y*ripple, 0.012*dawn, F.WIRE, i/14.0, dawn)
	pass


## A Fibonacci sphere of seed heads. The stems bend with the breeze,
## then release their seeds into the same field as the departing light.
static func dandelion(r: Parts) -> void:
	var time := r.motion
	var rise := r.stroke(0.02, 0.696)
	var breeze := 0.119*cos(0.828*time)
	var root := Vector3(-0.253, 0.851, 0)
	var heart := Vector3(0.061+breeze, 0.267-0.493*rise, 0)
	r.arch(root, heart, X*(0.16+0.53*breeze), 0.022*rise, F.BRASS, 0.94, rise)
	r.leaf(Parts.xy(-0.37).translated(root+Y*0.146), 0.121*rise, 0.731*rise, 0.093, -0.182, F.PETAL, 0.64, rise)
	r.leaf(Parts.xy(-2.65).translated(root+Y*0.215), 0.087*rise, 0.463*rise, -0.14, 0.262, F.PETAL, 0.39, rise)
	r.sphere(heart, 0.146*rise, 0.972, rise)
	r.hoop(Parts.yz(-0.814).translated(heart), 0.19*rise, 0.011*rise, F.BRASS, 0.971, rise)
	for i in 60:
		var y := (i+0.5)/30.0-1.0
		var phi := 2.39996323*i + 0.283*time
		var variation := Parts.noise(i+0.248)
		var open := r.stroke(0.317*variation, 0.671+0.328*variation)
		var lift := smoothstep(0.173*(1.0+y), 0.941, r.leave)
		var axis := Vector3(sqrt(1.0-y*y), y, 0).rotated(Y, phi)
		var tip := heart + axis*(0.477+0.069*variation)*open
		var drift := Vector3(0.402, -0.341, 0.027)*lift
		r.rod(heart, tip, 0.007*open*(1.0-lift), F.WIRE, variation, open)
		r.gem(tip+drift-axis*0.051, tip+drift+axis*0.108, 0.057*open, F.CRYSTAL, variation, open, 4)
	pass


## Four folded paper quadrants stretch across a kite. Pairs of small
## vanes trail its lower joint with increasing phase delay.
static func kite(r: Parts) -> void:
	var time := r.motion*1.181
	var furl := smoothstep(0.04, 0.898, r.leave)
	var rise := r.stroke(0.06, 0.68)
	r.frame = Parts.xy(-0.276-0.184*sin(time)).rotated(Y, 0.31*cos(0.61*time)+1.473*furl)
	r.frame.origin = Vector3(0.061*sin(time), -0.269, 0)
	var corners: Array[Vector3] = [Y*0.583, X*0.603, -Y*0.681, -X*0.603]
	for panel in 4:
		var open := r.stroke(0.074*panel, 0.599+0.112*panel)
		for i in 6:
			var rim := corners[panel]
			var next := corners[(panel+1) % 4]
			var a := rim.lerp(next, i/6.0)
			var b := rim.lerp(next, (i+1)/6.0)
			a.z = 0.046*sin(i*PI/6.0)
			b.z = 0.046*sin((i+1)*PI/6.0)
			r.triangle(a*open, b*open, Z*0.226*open, F.BLADE, 0.091+0.26*panel, open)
	var prev := corners[2]*rise
	for i in 10:
		var t := (i+1)*0.1
		var open := r.stroke(0.247*t, 0.689+0.308*t)
		var angle := time*1.89-5.48*t
		var shift := Vector3(-0.333*t+0.144*t*cos(angle), 0.341*t, 0.149*t*sin(angle))
		var pos := corners[2]*rise + shift*open
		r.rod(prev, pos, 0.011*open, F.BRASS, 0.72, open)
		var crossbar := X.rotated(Z, 0.141*sin(angle)+0.87)*0.055*open
		for side: float in [-1.0, 1.0]:
			var p := pos + side*crossbar
			r.triangle(p-Y*0.034, p+Y*0.034, pos, F.PAPER, 0.5+side*0.351, open)
		prev = pos
	pass


## Two covers swing on the spine. The free edges of the leaves curl
## with the turning wave before settling against the opposite cover.
static func book(r: Parts) -> void:
	var open := r.stroke(0.0, 0.884)
	var close := smoothstep(0.033, 0.924, r.leave)
	var turn := 0.73*r.motion
	r.frame = Parts.yz(-0.93+0.098*sin(turn)).rotated(Z, -0.213+0.133*cos(turn*0.77))
	r.frame.origin.y = 0.103
	var width := 0.683*open
	var spread := (1.376+0.083*sin(turn))*open*(1.0-close)
	for side: float in [-1.0, 1.0]:
		var hinge := Parts.xy(-PI/2 + side*spread)
		var cover := Parts.size_factors(width*0.51, 0.041, 0.502)
		cover.origin.x = width*0.5
		r.add(hinge*cover, S.BOX, F.ENAMEL, 0.237, open)
		for end: float in [-1.0, 1.0]:
			r.sphere(hinge * Vector3(width, 0, end*0.49), 0.044*open, 0.967, open)
	for i in 22:
		var t := i/21.0
		var wave := (t-0.5)*3.73 + sin(turn-0.73)
		var phase := tanh(2.0*wave)
		var a := -PI/2 + spread*(phase*0.734 + 0.297*(t-0.5))
		var pose := Parts.xy(a)
		var lift := 0.162+0.081*sin(turn+2.41*t)
		r.add(pose, S.BOOK_LEAF, F.PAPER, t, open, Vector4(width, lift, phase, 0))
	r.rod(Z*0.527, -Z*0.527, 0.064*open, F.BRASS, 0.84, open)
	r.gem(Z*0.45, Z*0.856, 0.065*open, F.CRYSTAL, 0.35, open, 4)
	pass
