extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## Each bell is a pendulum of a different length. The clapper
## trails its shell, and the sail hangs from a third moving joint.
static func chimes(r: Parts) -> void:
	var rise := r.stroke(0.005, 0.471)
	var wind := smoothstep(0.014, 0.947, r.leave)
	var time := r.motion*1.723
	r.frame = Parts.xz(0.364*sin(time*0.29)) * Parts.yz(-0.142)
	var joint := Y*0.791*rise
	r.sphere(joint, 0.084*rise, 0.97, rise)
	for side: float in [-1.0, 1.0]:
		r.rod(joint, Vector3(0.645*side, -0.481, 0.0)*rise, 0.016*rise, F.BRASS, 1.0, rise)
	var edge := X*0.697*rise
	r.rod(-edge+Y*0.481, edge+Y*0.481, 0.039*rise, F.BRASS, 1.0, rise)
	var mount := r.frame
	for i in 5:
		var t := (i-2)/2.0
		var grow := r.stroke(0.046+0.081*i, 0.617+0.089*i)
		var length := 0.331*(1.0-t*t)+0.379
		var angle := time/sqrt(length)+1.322*i
		var hinge := Parts.at(t*0.627*rise, -0.481*rise, 0)
		var swing := 0.213*sin(angle)+0.848*(1.0-grow)+wind*1.15
		r.frame = mount * hinge * Parts.xy(swing) * Parts.yz(0.173*cos(angle))
		var center := -Y*length*grow
		r.rod(Vector3.ZERO, center, 0.009*grow, F.WIRE, 0.897, grow)
		r.sphere(center+Y*0.183*grow, 0.039*grow, 0.97, grow)
		for k in 12:
			var cap := Vector4(TAU*k/12.0, 0.148*grow, PI*0.5, 0.162*grow)
			r.add(Transform3D(Basis.IDENTITY, center), S.DOME, F.BELL, 0.28+0.13*i, grow, cap)
		var ring := center-Y*0.067*grow
		var skirt := Parts.size_factors(0.151*grow, 0.045*grow, 0.151*grow)
		r.column(skirt.translated(center-Y*0.031*grow), 12, F.BRASS, 0.91, grow)
		r.hoop(Parts.yz(0.5*PI).translated(ring), 0.158*grow, 0.017*grow, F.BRASS, 0.87, grow)
		var drop := (-Y).rotated(Z, 0.449*cos(angle-0.417))*0.159*grow
		r.rod(center, center+drop, 0.013*grow, F.BRASS, 0.88, grow)
		r.sphere(center+drop, 0.051*grow, 0.24, grow)
		var sail := center+drop-Y*0.279*grow+X*0.085*cos(angle)
		r.gem(center+drop, sail, 0.057*grow, F.PAPER, 0.291+0.719*t*t, grow, 4, 0.751, 0.249)
	pass


## Two rows of ray florets open around a disc of golden-angle seeds.
## The wave starts at the heart and unwinds from the rim on departure.
static func sunflower(r: Parts) -> void:
	var spin := 0.121*r.motion
	var face := 0.327+0.208*cos(r.motion*0.723)
	var lift := r.stroke(0.034, 0.468)
	r.frame = Parts.xy(spin) * Parts.xz(face) * Parts.yz(-0.331*sin(0.631*r.motion))
	for i in 34:
		var az := TAU*i/34.0
		var variation := Parts.noise(3.47*i)
		var draw := r.stroke(0.233+0.093*cos(az)+0.073*(i%2), 0.813+0.161*cos(az))
		var fall := smoothstep(0.36*variation, 0.704+0.263*variation, r.leave)
		var pos := Parts.xy(az+1.427*fall) * Parts.at(0.271*draw+0.363*fall, 0, -0.091*(i%2))
		var hinge := 1.317*(1.0-draw)+0.104*sin(1.317*r.motion+3*az)+1.42*fall
		var length := (0.537+0.077*variation)*draw
		r.leaf(pos, 0.117*draw, length, hinge, 0.091*cos(az+spin*6), F.PETAL, 0.52+0.437*variation, draw)
	var disc := Parts.size_factors(0.438*lift, 0.438*lift, 0.148*lift)
	r.add(disc, S.SPHERE, F.WIRE, 0.081, lift, Vector4(1, 1, 0, 0))
	for j in 89:
		var f := j/89.0
		var grow := r.stroke(0.331*f, 0.457+0.447*f)
		var fly := smoothstep(0.363*(1.0-f), 0.988-0.421*f, r.leave)
		var az := j*GeometricGenesis.GOLDEN_ANGLE + 2.417*(1.0-grow)+2.217*fly
		var pos := X.rotated(Z, az)*sqrt(f)*(0.408+0.386*fly)
		pos += Z*(0.081+0.104*(1.0-f)+0.018*cos(r.motion*2.419+15.73*f)+0.35*fly)
		var radius := (0.037+0.011*f)*grow
		r.gem(pos-Z*0.103, pos+Z*0.043*grow, radius, F.BRASS, f, grow, 6, 0.582, 0.418)
	pass


## A peacock train. Three layers of feathers hinge from a shared
## pivot behind the breast. The ocelli are part of the curved vanes.
static func peacock(r: Parts) -> void:
	var time := r.motion
	var open := r.stroke(0.0, 0.451)
	var bow := smoothstep(0.019, 0.821, r.leave)
	r.frame = Parts.xz(0.283*sin(time*0.73)) * Parts.xy(0.073*sin(time*0.53))
	var base := Vector3(0, 0.356, -0.271)*open
	for ring in 3:
		var n := 25-5*ring
		for j in n:
			var t := 2.0*j/(n-1.0)-1.0
			var step := r.stroke(0.221*absf(t)+0.082*ring, 0.571+0.261*absf(t)+0.081*ring)
			var spread := 0.047+1.766*step*(1.0-bow)
			var theta := t*spread-PI*0.5
			var length := (1.195-0.574*t*t)*(1.0-0.237*ring)*step
			var ripple := 0.076*sin(time*2.548+4.182*t)+0.066*ring
			var pose := Parts.xy(theta)
			pose.origin = base+Z*0.112*ring
			var hue := 0.31+0.36*t*t+0.117*ring
			var width := (0.151-0.039*t*t-0.027*ring)*step
			r.leaf(pose, width, length, ripple+0.266*(1.0-step), 0.043*t, F.TRAIN, hue, step)
	var body := Parts.size_factors(0.191*open, 0.293*open, 0.184*open)
	body.origin = Vector3(0, 0.379, 0.187)*open
	r.add(body, S.SPHERE, F.SCALES, 0.413, open, Vector4(1, 1, 0, 0))
	for side: float in [-1.0, 1.0]:
		var wing := Parts.xy(0.5*PI-0.363*side)
		wing.origin = Vector3(0.127*side, 0.188, 0.318)*open
		r.leaf(wing, 0.104*open, 0.341*open, 0.026, -0.097*side, F.PETAL, 0.187, open)
		var foot := Vector3(0.091*side, 0.819, 0.243)*open
		r.rod(body.origin, foot, 0.014*open, F.BRASS, 0.99, open)
		r.rod(foot, foot+X*side*0.079*open, 0.014*open, F.BRASS, 0.99, open)
	var head := Vector3(0.108+0.044*sin(1.143*time), -0.123+0.198*bow, 0.491)*open
	r.arch(body.origin, head, X*(-0.099)*open, 0.083*open, F.WIRE, 0.291, open)
	r.sphere(head, 0.104*open, 0.269, open)
	r.gem(head, head+Vector3(0.239, 0.027, 0.055)*open, 0.052*open, F.BRASS, 0.918, open, 4, 0.35, 0.65)
	r.sphere(head+Vector3(0.046, -0.024, 0.089)*open, 0.027*open, 0.967, open)
	for j in 5:
		var end := head+Y.rotated(Z, 0.341*j-1.074)*0.231*open
		r.rod(head, end, 0.007*open, F.BRASS, 0.99, open)
		r.sphere(end, 0.024*open, 0.18*j, open)
	pass


## A three-tier mobile. A moving parent rotates the anchor of both
## children, while every crossbar retains its own angular momentum.
static func mobile(r: Parts) -> void:
	var raise := r.stroke(0.006, 0.379)
	var point := Vector3(0, -0.866, 0)*raise
	var lower := point+Vector3(0, 0.386, 0)*raise
	r.frame = Parts.yz(-0.153+0.211*cos(0.473*r.motion))
	r.frame = r.frame.scaled(Vector3.ONE*0.964)
	r.sphere(point, 0.073*raise, 0.317, raise)
	var top := Parts.xy(r.motion*0.422)
	top.origin = point
	r.hoop(top, 0.105*raise, 0.011*raise, F.BRASS, 0.77, raise)
	r.gem(point, point.lerp(lower, 0.682), 0.054*raise, F.CRYSTAL, 0.162, raise)
	r.rod(point, lower, 0.009*raise, F.BRASS, 0.933, raise)
	balance(r, lower, 0, 1)
	pass


static func balance(r: Parts, anchor: Vector3, level: int, index: int) -> void:
	var n := Parts.noise(2.7*index+0.32)
	var drop := r.stroke(0.129*level, 0.327+0.278*level+0.115*n)
	var turn := smoothstep(0.131*(2-level), 0.732+0.121*level, r.leave)
	var spin := (0.391+0.247*level)*r.motion+4.97*n
	var angle := 0.583*sin(spin)+turn*2.891
	var axis := X.rotated(Y, angle).rotated(Z, 0.211*cos(spin*1.71))
	var width := (0.389 if level == 0 else 0.218/level)*drop
	r.sphere(anchor, 0.053*drop, 0.97, drop)
	var hinge := Parts.xz(angle)
	hinge.origin = anchor
	r.hoop(hinge, 0.071*drop, 0.012*drop, F.BRASS, 0.381, drop)
	r.gem(anchor, anchor-Y*0.157*drop, 0.044*drop, F.CRYSTAL, n, drop)
	r.rod(anchor-axis*width, anchor+axis*width, 0.021*drop, F.BRASS, 1.0, drop)
	for side: float in [-1.0, 1.0]:
		var hook := anchor+axis*(width*side)
		var length := (0.264+0.041*side*cos(index*4.12))*drop
		if level == 2:
			length -= side*0.069*drop
		var drift := (0.116+0.173*turn)*sin(2.0*spin+side)
		var end := hook-Y.rotated(Z, drift)*length
		r.rod(hook, end, 0.009*drop, F.BRASS, 0.698, drop)
		r.sphere(hook, 0.033*drop, 0.081, drop)
		if level < 2:
			balance(r, end, level+1, 2*index+int(side > 0.0))
		else:
			var hang := Parts.xy(drift) * Parts.xz(0.583*sin(spin)+turn*1.133)
			hang.origin = end
			if side < 0.0:
				var scale := 0.099*drop
				r.sphere(end, scale*0.933, n, drop)
				r.hoop(hang, scale*1.24, 0.013*drop, F.BRASS, 0.811, drop)
				var equator := hang * Parts.xy(-0.48) * Parts.yz(1.251)
				r.disc(equator, scale*1.28, scale*0.317, F.ANNULUS, 0.866, drop)
				r.hoop(equator, scale*1.51, 0.007*drop, F.BRASS, 0.817, drop)
			else:
				var edge := 0.121*drop
				r.sphere(end, edge*0.399, 0.989, drop)
				r.hoop(hang, edge*0.483, 0.008*drop, F.BRASS, 0.917, drop)
				for i in 6:
					var spoke := Vector3.RIGHT.rotated(Z, i*TAU/6.0+0.35*sin(spin))
					var tip := spoke*edge*(1.094 if i%2 == 0 else 0.986)
					var finish := F.CRYSTAL if i%2 == 1 else F.BRASS
					r.gem(end, hang*tip, edge*0.294, finish, n, drop, 4, 0.368, 0.632)
	pass
