extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## Biconical shards branch off a mother crystal and break loose tip first.
static func quartz(r: Parts) -> void:
	var spin := r.motion * 0.24 + 0.51 * r.cut
	var split := smoothstep(0.0, 1.0, r.leave)
	r.frame = Parts.xy(-0.114 + 0.13*sin(r.motion*0.32) + 0.43*split) * Parts.yz(-0.18 + 0.12*cos(r.motion*0.53))
	for i in 19:
		var group := ceili(i / 6.0)
		var slot := posmod(i - 1, 6)
		var variation := Parts.noise(7.1*i + r.model_seed)
		var az := slot*PI/3.0 + spin + 1.36*group
		var grown := r.stroke(0.068*group + 0.095*variation, 0.61 + 0.096*group + 0.09*variation)
		var peel := smoothstep(0.0, 1.0, r.leave*(1.0+0.19*group))
		var height := 0.892
		var width := 0.342
		var lean := 0.0
		var foot := 0.0
		var reach := 0.0
		match group:
			1:
				height = 0.466 + 0.12*variation
				width = 0.12 + 0.071*variation
				lean = 0.61 + 0.18*variation
				foot = 0.012
				reach = 0.35
			2:
				height = 0.211 + 0.141*variation
				width = 0.075 + 0.063*variation
				lean = 1.87 + 0.41*variation
				foot = 0.241
				reach = 0.471
			3:
				height = 0.088 + 0.052*variation
				width = 0.043 + 0.031*variation
				lean = -0.5 + 0.28*sin(slot + r.motion)
				foot = -0.139 + 0.281*cos(slot + r.motion*0.82)
				reach = 0.756 + 0.025*sin(2.0*az)
				az -= 1.58*spin
		var sides := 4.0 if r.cut == 1.0 else 6.0
		var pose := Parts.size_factors(width*grown, height*grown*grown, width*grown)
		pose = pose.rotated(Z, lean*grown + peel*0.85)
		pose.origin = Vector3(reach*grown + peel*(0.11 + variation*0.24), foot*grown + (1.0-grown)*0.27, 0.0)
		pose = pose.rotated(Y, az + (1.0-grown)*1.14 - peel*1.48)
		var hue := 0.99 if group == 3 else 0.13 + 0.21*group + 0.19*variation
		r.add(pose, S.GEM, F.CRYSTAL, hue, grown, Vector4(sides, 8.0/24.0, 10.0/24.0, spin*1.97 + slot*2.1 + peel*1.42))
	pass


## Whole rows turn, stop at right angles, then part along three axes.
static func cubes(r: Parts) -> void:
	for i in 27:
		var cell := Vector3(i % 3, i / 3 % 3, i / 9) - Vector3.ONE
		var lane := cell.y
		var order := (cell.x - cell.y + cell.z + 3.0) / 6.0
		var join := r.stroke(0.32*order, 0.60+0.39*order)
		var unfold := 1.0 - join
		var spread := smoothstep(0.0, 0.89, r.leave*(0.94+0.12*order))
		var clock := r.motion*0.42 + 0.31*lane + r.model_seed
		var slide := (floorf(clock)+smoothstep(0.36, 0.92, fposmod(clock, 1.0))) * PI*0.5
		var twist := lane*slide + 1.33*unfold*(lane-0.5) + 2.17*spread*lane
		var breathe := 0.329 + 0.016*sin(1.62*r.motion + lane*1.42)
		var pose := Parts.xy(unfold*PI*0.5*(cell.z+1.7)).scaled(Vector3.ONE*(0.143-0.018*r.cut)*join)
		pose.origin = cell * Vector3(breathe+0.211*unfold, 0.355+0.228*unfold+0.16*spread, breathe+0.211*unfold)
		pose.origin.x += 0.48*spread*cell.z
		pose = pose.rotated(Y, twist+0.26*r.motion+0.17+r.cut*0.37)
		pose = pose.rotated(X, -0.53-0.18*sin(0.52*r.motion)+1.16*unfold)
		pose = pose.rotated(Z, 0.075*sin(r.motion*0.48)-0.37*spread)
		r.add(pose, S.BOX, F.ENAMEL, 0.5+0.43*sin(i*5.1+r.model_seed), join)
	pass


## Rotate two triangular leaves about the ridge of every point.
static func aster(r: Parts) -> void:
	var swing := 0.096*r.motion + 0.43*sin(r.motion*0.31)
	var turn := Parts.xz(-0.33*cos(0.61*r.motion))
	for i in 31:
		var layer := i / 10
		var star := i % 10 / 2
		var side := (i % 2)*2.0 - 1.0
		var k := star*TAU/5.0
		var open := r.stroke(0.039*star+0.056*layer, 0.61+0.041*star+0.065*layer)
		var peel := smoothstep(0.025*star, 0.85, r.leave)
		var heading := k-0.5*PI + swing + (1.0-open)*(1.91-layer*0.75) + 1.86*peel
		r.frame = turn * Parts.yz(0.31*sin(0.47*r.motion)-0.26*peel)
		if i == 30:
			r.sphere(Vector3(0, 0, 0.435*open), 0.145*open, 0.55, open)
			continue
		if layer == 1:
			heading += PI/5.0 - 0.45*sin(r.motion*0.65) - swing*0.35
		if layer == 2:
			heading += PI/5.0 + 0.18*cos(k+r.motion)
		r.frame *= Parts.xy(heading) * Parts.at(0.29*peel, 0, 0)
		if i >= 20:
			var pose := Parts.size_factors(0.041, 0.097, 0.039).rotated(Z, PI*0.5)
			pose.origin = Vector3(0.854 if i % 2 == 1 else 0.644, 0, 0.036)
			r.add(pose.scaled(Vector3.ONE*open), S.GEM, F.CRYSTAL, 0.9, open, Vector4(4, 0.5, 0.5, 1.17*r.motion))
			continue
		var reach := 0.946-r.cut*0.028 if layer == 0 else 0.746+0.06*cos(k+r.motion)
		var hub := Vector3(0, 0, 0.469-0.6*layer)
		var ridge := Vector3(reach, 0, -0.077-0.06*layer)
		var a := side*PI/5.0
		var valley := Vector3(0.398*cos(a), 0.398*sin(a), -0.183+0.051*layer)
		var fold := side*(1.41*(1.0-open)+1.72*peel+0.083*sin(1.12*r.motion+k))
		var crease := (valley-hub).rotated((ridge-hub).normalized(), fold)
		var tri := Transform3D(Basis(crease, ridge-hub, Z*0.062), hub - Z*(0.128*layer))
		r.add(tri.scaled(Vector3.ONE*open), S.LEAF, F.BLADE, 0.38+0.25*side+0.22*layer, open)
	pass


## The outer petals uncurl first, followed by two shorter whorls.
static func lotus(r: Parts) -> void:
	for i in 31:
		var layer := i / 8
		var a := (i % 8)*PI*0.25 + layer*0.378
		var beat := 1.15*r.motion + a + layer
		var open := r.stroke(0.106*layer+0.060*cos(a), 0.62+0.106*layer+0.04*cos(a))
		var close := smoothstep(0.02*layer, 0.87, r.leave)
		var unfold := open*(1.0-close)
		r.frame = Parts.xy(r.motion*0.145 + close*1.91).scaled(Vector3.ONE*minf(1, open*1.5))
		r.frame = r.frame.rotated(X, 0.749+0.216*sin(r.motion*0.476)-0.72*close)
		r.frame.origin.y = 0.059
		if i >= 24:
			var center := Vector3(0, 0, 0.344+0.074*float(i == 30)+0.057*sin(beat))
			if i < 30:
				center += X.rotated(Z, i*TAU/6.0) * (0.177+0.019*cos(beat))
			r.sphere(center, 0.119 if i == 30 else 0.06, 0.98, open)
			continue
		var width := (0.316-layer*0.057)*(0.66+0.34*unfold)
		var hinge := (1.0-unfold)*1.34 + unfold*(0.159+0.223*layer+0.078*r.cut)
		var pose := Parts.xy(a+0.13*layer+0.73*(1.0-open))
		pose.origin.z = 0.036*layer-0.105
		var leaf := Vector4(width, 0.927-layer*0.168, hinge, sin(beat))
		r.add(pose, S.PETALS, F.PETAL, 0.25+0.28*layer+0.113*cos(3.0*a), open, leaf, Vector4(0.008*layer, 0.19, 0, 0))
	pass
