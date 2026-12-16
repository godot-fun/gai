extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A plum branch. A common parent carries both buds at a fork, so
## even the outermost blossom sways with the growth of the trunk.
static func blossom(r: Parts) -> void:
	var breeze := sin(1.238*r.motion)
	r.frame = Parts.xz(0.286*sin(r.motion*0.317)) * Parts.xy(0.061*breeze)
	r.frame = r.frame.scaled(Vector3.ONE*0.937)
	var base := Vector3(-0.756, 0.401, 0.0)
	for i in 8:
		var f := (i+1)/8.0
		var limb := r.stroke(0.398*f, 0.319+0.351*f)
		var joint := Vector3(-0.762+1.421*f, 0.429-0.748*f+0.087*sin(8.51*f), 0.117*sin(7*f))
		joint = base.lerp(joint, limb)
		var trunk := 0.057*(1.0-0.757*f)*limb
		r.rod(base, joint, trunk, F.BRASS, f, limb)
		r.gem(base, joint, 1.21*trunk, F.CRYSTAL, 0.01, limb, 6, 0.13, 0.24)
		for side: float in [-1.0, 1.0]:
			var variation := Parts.noise(4.31*i+side*0.71)
			var flower := r.stroke(0.089+0.504*f+0.096*variation, 0.443+0.438*f+0.116*variation)
			var direction := Vector3(0.361*side+0.267*variation, 0.89*side+0.12*breeze, variation-0.31)
			var end := joint + direction*(0.087+0.267*variation)*flower
			var size := (0.093+0.096*variation)*flower
			var lean := Parts.xz(0.71*(variation-0.473)) * Parts.yz(0.386*cos(i*4.186+side))
			r.rod(joint, end, trunk*0.519*flower, F.BRASS, 0.99, flower)
			r.sphere(end, size*0.34, 0.99, flower)
			for j in 5:
				var gust := smoothstep(0.041*j, 0.78+0.04*j, r.leave)
				var az := j*TAU/5.0 + 3.32*variation + 0.19*breeze
				var pose := lean * Parts.xy(az+2.36*gust) * Parts.size_factors(1, 1, 0.271*flower)
				pose.origin = end+Vector3(0.46*variation+0.199*cos(az), 0.751+0.343*sin(az), 0.46*gust)*gust
				r.leaf(pose, size*0.506, size, 1.37*(1.0-flower), 0.121, F.PETAL, 0.28+0.541*variation, flower)
		base = joint
	pass


## A single, continuous veil above a rotating polar cap. The first and
## last row of each panel share both position and phase with the next.
static func aurora(r: Parts) -> void:
	var arc := r.stroke(0.013, 0.48)
	var night := smoothstep(0.116, 0.997, r.leave)
	r.frame = Parts.xy(-0.196+0.11*sin(r.motion*0.337)+0.47*night)
	r.frame = r.frame.scaled(Vector3.ONE*0.948)
	var pose := Parts.size_factors(0.885*arc, 0.808*arc, 0.731*arc)
	pose = pose.rotated(X, -PI*0.5).rotated(Y, r.motion*0.184)
	pose.origin = Vector3(0, 0.932*arc, -0.15)
	r.add(pose, S.SPHERE, F.PLANET, 0.433, arc, Vector4(1, 0.301, 0, 0))
	for j in 3:
		var ring := Parts.size_factors(1, 0.286, 1)
		ring.origin.y = (0.473+0.069*j)*arc
		r.hoop(ring, (0.692-0.059*j)*arc, (0.009-0.002*j)*arc, F.WIRE, 0.87, arc)
	for i in 64:
		var curve := Vector4(i, r.birth, r.leave, r.cut)
		var f := i/64.0
		var up := r.stroke(0.489*f, 0.607+0.379*f)
		r.add(Transform3D.IDENTITY, S.CURTAIN, F.AURORAL, 0.61, up, curve)
	pass


## One light illuminates the full cycle. The reflected ray in each
## moon is offset by one eighth of the lunar period.
static func phases(r: Parts) -> void:
	var turn := 0.191*r.motion
	var spin := smoothstep(0.017, 0.91, r.leave)
	var rise := r.stroke(0.01, 0.472)
	r.frame = Parts.yz(0.26*sin(turn+0.67)) * Parts.xy(0.147*sin(turn))
	r.sphere(Vector3.ZERO, 0.313*rise, 1.0, rise, F.MOON)
	for k in 8:
		var f := k/8.0
		var kinematic := r.stroke(0.409*f+0.091, 0.611+0.389*f)
		var angle := f*TAU+turn+1.336*(1.0-kinematic)-2.378*spin
		var axis := X.rotated(Z, angle)
		var pos := axis*0.684*kinematic*(1.0-0.663*spin)
		r.sphere(pos, 0.175*kinematic, f, kinematic, F.MOON)
		for j in 2:
			var t := (j+1)/3.0
			var az := angle+PI*0.25*t
			var point := X.rotated(Z, az)
			var range1 := point*0.684*kinematic*(1.0-0.663*spin)
			r.sphere(range1, 0.019*kinematic, 0.97, kinematic)
		r.rod(axis*0.389*kinematic, axis*0.472*kinematic, 0.012*kinematic, F.BRASS, 1.0, kinematic)
		var plate := Parts.at(0, 0, -0.11)*Parts.yz(0.5*PI)
		r.disc(plate, 0.889*kinematic, 0.026*kinematic, F.ANNULUS, 0.83, kinematic, 0.113*kinematic, angle-0.34)
		r.hoop(Transform3D(Basis.IDENTITY, pos), 0.192*kinematic, 0.005*kinematic, F.BRASS, 0.85, kinematic)
	pass


## The twenty vertices are the eight cube corners and the corners
## of three perpendicular golden rectangles. Edges are exactly 2/φ.
static func dodecahedron(r: Parts) -> void:
	var phi := 0.5+0.5*sqrt(5.0)
	var grow := r.stroke(0, 0.544)
	var shatter := smoothstep(0.036, 0.967, r.leave)
	var time := r.motion*0.413
	r.frame = Parts.xy(0.469*sin(0.52*time)) * Parts.yz(0.673+0.457*sin(time)+1.321*shatter)
	r.frame *= Parts.xz(time+0.78*(1.0-grow))
	var points := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for face: float in [-1.0, 1.0]:
			var a := side/phi
			var b := face*phi
			points.append(Vector3(side, face, -1))
			points.append(Vector3(side, face, 1))
			points.append(Vector3(0, a, b))
			points.append(Vector3(a, b, 0))
			points.append(Vector3(b, 0, a))
	var positions := PackedVector3Array()
	for i in points.size():
		var p := points[i]
		var k := 0.5+0.291*p.y
		var draw := r.stroke(0.353*k, 0.513+0.327*k)
		var splay := p.rotated(p.cross(Z).normalized(), 0.593*shatter*sin(i*7.178))
		var location := splay*0.452*draw*(1.0+0.341*shatter)
		positions.append(location)
		r.sphere(location, 0.083*draw, 0.96, draw)
	for i in points.size():
		for j in i:
			if points[i].distance_squared_to(points[j]) > 1.54:
				continue
			var f := 0.5+0.138*(points[i].y+points[j].y)
			var bar := r.stroke(0.121+0.368*f, 0.613+0.381*f)
			var begin := positions[i]
			var end := begin.lerp(positions[j], bar)
			r.gem(begin, end, 0.062*bar, F.CRYSTAL, 0.16+0.62*f, bar, 6, 0.169, 0.167)
			var t := 0.5+0.481*sin(1.58*r.motion+0.61*f)
			r.sphere(begin.lerp(end, t), 0.071*bar, 0.326, bar)
	r.gem(Y*0.385*grow, -Y*0.385*grow, 0.356*grow, F.CRYSTAL, 0.7, grow, 5)
	pass
