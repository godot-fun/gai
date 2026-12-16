extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A travelling ridge moves from the shoulders to the tips. The wake
## is a separate chain whose base follows the last point of the body.
static func manta(r: Parts) -> void:
	var time := 1.674*r.motion
	var fold := smoothstep(0.047, 0.89, r.leave)
	var open := r.stroke(0.0, 0.672)
	r.frame = Parts.xz(0.281*sin(0.46*r.motion)) * Parts.yz(0.11+0.227*sin(time*0.417))
	r.frame = r.frame.rotated(Z, -0.312+0.264*cos(r.motion*0.57)+0.571*fold)
	r.frame = r.frame.scaled(Vector3.ONE*0.977)
	r.frame.origin = Vector3(0, 0.024 + 0.051*cos(time)-0.214*fold, 0)
	for side: float in [-1.0, 1.0]:
		for i in 12:
			var fill := r.stroke(0.026*i, 0.681+0.027*i)
			var pose := Parts.size_factors(side*fill, fill, fill)
			var theta := 1.381*(1.0-fill) + 1.31*fold
			pose = pose.rotated(Y, side*theta)
			r.add(pose, S.FIN, F.MANTLE, 0.25+0.21*side, fill, Vector4(i, time, side, r.cut))
		r.sphere(Vector3(0.176*side, -0.398, 0.171)*open, 0.042*open, 0.97, open)
		var horn := Vector3(0.145*side, -0.661+0.046*cos(time), 0.196)*open
		r.gem(Vector3(0.237*side, -0.319, 0.116)*open, horn, 0.066*open, F.WIRE, 0.82, open, 6, 0.25, 0.75)
	var end := Vector3(0, 0.309, 0.112)
	for j in 9:
		var reach := r.stroke(0.041*j, 0.651+0.042*j)
		var v := (j+1)/9.0
		var tip := Vector3(0.171*v*sin(time-4.61*v), 0.309+0.581*v*reach, 0.112-0.173*v+0.119*v*sin(time-5.1*v))
		r.rod(end, tip, 0.045*(1.06-v)*reach, F.BRASS, v, reach)
		end = tip
	pass


## Each roof is eight pitched triangles with raised corners. Assemble
## the floors from below and lift the upper tiers off in reverse order.
static func pagoda(r: Parts) -> void:
	var base := Parts.yz(-0.237+0.089*sin(0.623*r.motion)).rotated(Z, 0.072*sin(r.motion*0.331))
	for tier in 4:
		var open := r.stroke(tier*0.115, 0.557+tier*0.124)
		var lift := smoothstep(0.112*(3-tier), 0.857, r.leave)
		var az := 0.292*r.motion + (1.0-open)*1.316 + lift*(0.78+tier*0.66)
		var y := 0.659-tier*0.317
		var width := 0.722 - tier*0.101
		r.frame = base * Parts.at(0, y*open-lift*0.297, 0) * Parts.xz(az).scaled(Vector3.ONE*open)
		var size := width*0.619
		var body := Parts.size_factors(size, 0.154, size).translated(Vector3(0, -0.131, 0))
		r.column(body, 4, F.BASALT, 0.21+tier*0.18, open)
		r.column(Parts.size_factors(size*1.113, 0.021, size*1.113), 4, F.BRASS, 0.63, open)
		var summit := Vector3(0, -0.368, 0)
		for k in 4:
			var angle := (k+0.5)*PI*0.5
			var corner := X.rotated(Y, angle)*width + Y*0.293
			for side: float in [-1.0, 1.0]:
				var valley := X.rotated(Y, angle+side*PI*0.25)*width*0.69 + Y*0.196
				r.triangle(corner, valley, summit, F.BLADE, 0.49+side*0.22, open)
			r.sphere(corner, 0.037, 0.97, open)
	r.frame = base
	var crown := r.stroke(0.431, 1.0)
	r.gem(Y*0.521, Y*(0.539+0.389*crown), 0.092*crown, F.CRYSTAL, 0.41, crown, 4, 0.125, 0.875)
	r.sphere(Y*0.671, 0.091*crown, 0.99, crown)
	r.hoop(Parts.yz(PI*0.5).translated(Y*0.666), 0.153*crown, 0.019*crown, F.BRASS, 0.57, crown)
	pass


## A flock in perspective. The wing fold lags behind the leading edge
## and the flock banks as a single arc before splitting into two streams.
static func flock(r: Parts) -> void:
	for i in 12:
		var t := i/11.0
		var side := 1.0 if i % 2 == 0 else -1.0
		var open := r.stroke(0.037*i, 0.578+0.037*i)
		var split := smoothstep(0.022*i, 0.968, r.leave)
		var variation := Parts.noise(0.79+i*1.241)
		var az := 3.87*t + 0.298*sin(r.motion*0.83) - 0.412
		var phase := 2.16*r.motion + 0.67*i
		var pos := Vector3(0.559*cos(az), -0.512*sin(az), 0.061*sin(az*2.0)-0.18*t)
		pos.x += 0.096*side*(0.54+variation)
		pos.y -= 0.085*side + 0.066*cos(phase)
		if i == 0:
			pos = Vector3(-0.071, 0.162+0.061*sin(phase), 0.428)
		var size := 0.651 if i == 0 else 0.195+0.078*variation
		pos *= open
		pos.x += side*split*0.314
		var rotation := (0.34 if i == 0 else -az-0.027) + (1.0-open)*side + split*2.221
		r.frame = Parts.xy(rotation) * Parts.yz(0.32*sin(0.41*r.motion+i*0.37))
		r.frame = r.frame.scaled(Vector3.ONE*size*open)
		r.frame.origin = pos
		var head := Vector3(0, -0.407, 0.017)
		var tail := Vector3(0, 0.317, 0.061)
		r.gem(head, tail, 0.123, F.BRASS, 0.94, open, 4, 0.25, 0.75)
		for dir: float in [-1.0, 1.0]:
			var shoulder := Vector3(0.359*dir, -0.053, 0.215+0.215*sin(phase))
			var tip := Vector3((0.837+0.167*cos(phase))*dir, -0.338, 0.527*sin(phase-0.657))
			r.triangle(head, tail, shoulder, F.PAPER, variation, open)
			r.triangle(shoulder, tail, tip, F.BLADE, 0.38+dir*0.28, open)
			r.triangle(Vector3.ZERO, tail, Vector3(0.284*dir, 0.64, -0.063), F.PAPER, variation, open)
	pass


## A dark disc eclipses the centre. The coronagraph alternates long
## faceted rays and minute enamel rays with luminous tips.
static func solstice(r: Parts) -> void:
	var phase := 0.169*r.motion
	var sunset := smoothstep(0.0, 0.89, r.leave)
	var open := r.stroke(0.0, 0.647)
	r.frame = Parts.yz(0.221*sin(0.577*r.motion)).rotated(Y, 0.211*cos(r.motion*0.477))
	for i in 36:
		var a := i*TAU/36.0
		var v := 0.5 + 0.5*sin(5.0*a-r.motion)
		var ray := r.stroke(0.173+0.147*cos(a), 0.834+0.153*cos(a))
		var depth := 0.094*sin(a*3.0+r.motion)
		var size := (0.831 if i % 2 == 0 else 0.618) + 0.094*v
		var bend := phase + 0.123*sin(a*3.0+phase)
		var root := X.rotated(Z, a+phase)*0.318
		var tip := X.rotated(Z, a+bend+1.047*(1.0-ray)-1.175*sunset)*size + Z*depth
		r.gem(root*ray, tip*ray, 0.096*ray, F.CRYSTAL, v, ray, 4, 0.291667, 0.708333)
		var fill := F.OPAL if i % 2 else F.BRASS
		r.sphere(tip*ray, (0.021+0.023*v)*ray, v, ray, fill)
	var pos := Vector3(0.051*cos(r.motion*0.673)+0.325*sunset, 0.027*sin(r.motion*0.486), 0.178)
	r.sphere(pos, 0.431*open, 0.174, open, F.PLANET)
	for ring in 3:
		var layer := Parts.at(0, 0, 0.105+0.029*ring)
		r.hoop(layer, open*(0.444+0.032*ring), (0.022-0.006*ring)*open, F.BRASS, 0.83, open)
	pass
