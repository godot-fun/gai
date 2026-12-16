extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A quill writes itself from the nib upwards. Barbs on opposite
## sides split at slightly different points on the curved rachis.
static func plume(r: Parts) -> void:
	var bend := sin(1.524*r.motion)
	var wave := smoothstep(0.126, 0.947, r.leave)
	var nib := r.stroke(0, 0.364)
	r.frame = Parts.xy(0.619+0.138*bend-0.619*wave) * Parts.xz(0.392*sin(0.893*r.motion))
	var shaft := Vector3(-0.126, 0.873, 0)*nib
	var root := Vector3(0.027, 0.502, 0)*nib
	r.gem(shaft, root, 0.046*nib, F.BRASS, 0.92, nib, 8, 0.844, 0.156)
	for i in 34:
		var f := i/34.0
		var t := (i+1)/34.0
		var grow := r.stroke(0.519*f, 0.46+0.537*f)
		var arc := 0.128*sin(PI*t)
		var segment_end := Vector3(0.027+arc-0.225*t*t, 0.502-1.247*t, 0.088*sin(t*3.0+bend))*nib
		r.rod(root, segment_end, 0.019*(1.0-0.69*f)*grow, F.BRASS, 0.88, grow)
		for side: float in [-1.0, 1.0]:
			var g := r.stroke(0.518*f, 0.459+0.538*f)
			var flick := smoothstep(0.541*(1.0-f), 0.99-0.43*f, r.leave)
			var theta := 0.817-0.441*f+0.078*sin(4.71*t+2.21*bend)
			var noise := Parts.noise(2*i+side)
			var length := 0.162+0.346*sin(pow(t, 0.79)*PI)+side*0.027
			var pose := Parts.xy(-PI*0.5+side*theta-0.323*f)
			pose.origin = root+X*(0.29*side*flick)
			pose = pose * Parts.xz(0.441*flick+0.073*cos(17.0*t+bend))
			var width := 0.038 - 0.014*f
			var hue := 0.19+0.38*f+0.284*noise
			var trim := 1.0 if i%9 else 0.741
			r.leaf(pose, width*g, trim*length*g, 0.134*side, -0.367*side-0.128*f, F.PETAL, hue, g)
		root = segment_end
	# Keep the base of both strokes in contact with the quill while
	# the nib rocks. The thinner return stroke follows a moment later.
	var start := r.frame*shaft
	var end := Vector3(0.61, 0.536+0.051*bend, 0.041)
	r.frame = Transform3D.IDENTITY
	var pen := Transform3D(Basis(end-start, Vector3.UP, Z), start)
	for i in 2:
		var flow := smoothstep(0.239+0.134*i, 0.897+0.103*i, r.birth)
		var line := Vector4(flow, i, bend, 0.022 if i == 0 else 0.006)
		r.add(pen, S.STROKE, F.OPAL if i == 0 else F.BRASS, 0.393, flow, line)
	var ink := r.stroke(0.143, 0.536)
	var dot := r.stroke(0.779, 0.981)
	r.sphere(start, 0.037*ink, 0.994, ink)
	r.sphere(end, 0.029*dot, 0.994, dot)
	pass


## A suspension span. First the piers rise, then a cable is hauled
## over each pair of towers and the vertical hangers meet the deck.
static func bridge(r: Parts) -> void:
	var raise := r.stroke(0.0, 0.537)
	var deck := r.stroke(0.117, 0.621)
	var sail := smoothstep(0.01, 0.941, r.leave)
	r.frame = Parts.yz(-0.361+0.141*cos(0.684*r.motion)) * Parts.xz(-0.494+0.369*sin(0.441*r.motion)+1.303*sail)
	var road := Parts.size_factors(0.898*deck, 0.045*deck, 0.184*deck)
	r.add(road.translated(-Y*0.17), S.BOX, F.ENAMEL, 0.368, deck)
	for side: float in [-1.0, 1.0]:
		var center := Vector3(0.474*side, 0, 0)
		var stone := Parts.size_factors(0.091*raise, 0.161*raise, 0.237*raise)
		r.add(stone.translated(center-Y*0.311), S.BOX, F.ENAMEL, 0.892, raise)
		for h in 3:
			var level := center+Y*(0.186+0.157*h)*raise
			r.rod(level-Z*0.161, level+Z*0.161, 0.027*raise, F.BRASS, 1.0, raise)
		for face: float in [-1.0, 1.0]:
			var root := center-Y*0.17+Z*0.161*face
			var tip := root+Y*0.759*raise*(1.0-0.928*sail)
			var pillar := Parts.size_factors(0.051*raise, 0.386*raise*(1.0-0.928*sail), 0.046*raise)
			r.add(pillar.translated(0.5*(root+tip)), S.BOX, F.ENAMEL, 0.267, raise)
			r.sphere(tip, 0.058*raise, 0.975, raise)
			var end := root+X*0.416*side*deck
			r.arch(tip, end, -Y*0.097*deck, 0.012*deck, F.BRASS, 0.861, deck)
			for j in 4:
				var f := (j+1)/5.0
				var growth := r.stroke(0.231+0.064*j, 0.718+0.079*j)
				var clip := tip.lerp(end, f)-Y*0.388*deck*f*(1.0-f)
				r.rod(clip, clip.lerp(root.lerp(end, f), growth), 0.007*growth, F.WIRE, f, growth)
	for side: float in [-1.0, 1.0]:
		var a := Vector3(-0.474, 0.17-0.759*raise*(1.0-0.928*sail), 0.161*side)
		var b := a + X*0.948
		var bend := -Y*0.491*deck*(1.0-sail)
		r.arch(a, b, bend, 0.018*deck, F.BRASS, 0.617, deck)
		for i in 17:
			var t := (i+1)/18.0
			var g := r.stroke(0.217+0.413*t, 0.571+0.416*t)
			var clip := a.lerp(b, t)+bend*4.0*t*(1.0-t)
			var end := clip+Y*(clip.y-0.154)
			r.rod(clip, clip.lerp(end, g), 0.008*g, F.WIRE, 0.21+0.59*t, g)
			var k := fposmod(r.motion*0.481+t, 1.0)
			r.sphere(clip.lerp(end, k), 0.017*g, 0.97, g)
	pass


## A pair of tails leave the nucleus at different angles. The dust
## keeps travelling along the original trajectory during the bank.
static func comet(r: Parts) -> void:
	var drive := r.stroke(0.004, 0.613)
	var push := smoothstep(0.017, 0.873, r.leave)
	var theta := -0.631+0.113*cos(0.773*r.motion)-0.73*push
	var pos := X*(-0.441*drive+0.61*(1.0-drive)-0.261*push)
	r.frame = Parts.xy(theta)
	r.sphere(pos, 0.306*drive, 0.313, drive)
	for i in 10:
		var turn := TAU*i/10.0 + 0.531*r.motion
		var dir := Y.rotated(X, turn)
		var point := pos+dir*0.252*drive
		var end := point+(-X*0.141+dir*0.059)*drive
		r.gem(pos, end, 0.138*drive, F.CRYSTAL, 0.221+i*0.059, drive, 6, 0.57, 0.43)
	for i in 29:
		var n := Parts.noise(17.0*i+1.73)
		var open := r.stroke(0.07+0.273*n, 0.61+0.38*n)
		var time := r.motion*(0.851+0.573*n)
		var angle := TAU*i/29.0+time*0.197
		var trail := Y.rotated(X, angle)
		var begin := pos+trail*0.213*open
		var length := 1.279-0.516*n
		var fan := 0.11+0.271*n+0.081*sin(time+angle)
		var end := pos+(X*length+trail*fan+Y*0.184*n)*open
		var arch := Y.rotated(X, angle+0.617)*(0.074+0.046*cos(time+angle))*open
		var width := (0.056-0.044*n)*open
		var pose := Transform3D(Basis(end-begin, arch, Z*width), begin)
		r.add(pose, S.STREAM, F.WAVE, n, open, Vector4(width, time, angle, 0.0))
	pass


## A binary tree maze. Each interior junction has either a north
## or a west wall. From the northwest cell there is exactly one
## monotone route to the southeast exit. The traveller follows it.
static func maze(r: Parts) -> void:
	var open := r.stroke(0.007, 0.474)
	var fall := smoothstep(0.123, 0.997, r.leave)
	var unit := 0.177*open
	r.frame = Parts.yz(-0.774-0.141*sin(0.577*r.motion)) * Parts.xz(r.motion*0.211+0.529+1.473*fall)
	var floor_pose := Parts.size_factors(3.61*unit, 0.04*open, 3.61*unit)
	r.add(floor_pose.translated(-Y*0.097), S.BOX, F.ENAMEL, 0.738, open)
	for side: float in [-1.0, 1.0]:
		for i in 2:
			var d := 0.5 if i == 0 else 0.0
			var wall_length := 3.5-d
			var pose := Parts.size_factors(wall_length*unit+0.016*open, 0.111*open, 0.024*open)
			pose.origin = Vector3(-d*unit*side, -0.039, 3.5*unit*side)
			r.add(pose.rotated(Y, i*PI/2.0), S.BOX, F.BRASS, 0.97, open)
	for j in 6:
		for i in 6:
			var noise := Parts.noise(7*j+i+31*r.model_seed)
			var age := r.stroke(0.056*(i+j), 0.419+0.057*(i+j))
			var k := 0.103*age*(1.0-0.949*fall)
			var pose := Parts.size_factors(0.63*unit, k, 0.021*age)
			pose.origin = X*(-unit*0.5)
			if noise < 0.5:
				pose = pose.rotated(Y, PI*0.5)
			pose.origin += Vector3(unit*(i-2.5), 0.094-k, unit*(j-2.5))
			r.add(pose, S.BOX, F.ENAMEL, 0.181+0.637*noise, age)
	var point := Vector2i(0, 0)
	var distance := fposmod(3.47*r.motion, 14.0)
	var center := Vector3(-3.0*unit, -0.056, -3.0*unit)
	for k in 14:
		var i := point.x
		var j := point.y
		var across := j == 6 or (i < 6 and Parts.noise(7*j+i+31*r.model_seed) >= 0.5)
		var step := Vector2i.RIGHT if across else Vector2i.DOWN
		var start := center + Vector3(i, 0, j)*unit
		if k == 0:
			step = Vector2i.DOWN
			start -= Z*unit*0.5
		elif k == 13:
			step = Vector2i.DOWN
		else:
			point += step
		var finish := start + Vector3(step.x, 0, step.y)*unit*(0.5 if k%13 == 0 else 1.0)
		var grow := r.stroke(0.211+0.034*k, 0.536+0.035*k)
		r.rod(start, finish, 0.011*grow, F.BRASS, 0.97, grow)
		var light := clampf(distance-k, 0.0, 1.0)
		var weight := exp(-6.41*pow(distance-k-0.5, 2.0))
		r.sphere(start.lerp(finish, light), (0.013+0.054*weight)*grow, 0.97, grow)
	pass
