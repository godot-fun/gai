extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## A suspended lyre. A travelling pluck bends each string around its
## bead so the two halves remain connected as the note moves.
static func lyre(r: Parts) -> void:
	var drift := cos(0.526*r.motion)
	var lift := smoothstep(0.11, 0.947, r.leave)
	r.frame = Parts.xz(0.426*drift + lift*1.51).rotated(Z, 0.111*sin(r.motion*0.39)).scaled(Vector3.ONE*0.966)
	for side: float in [-1.0, 1.0]:
		var joint := Vector3(0, 0.681, 0)
		for i in 10:
			var t := (i+1)/10.0
			var open := r.stroke(t*0.18, 0.563+t*0.226)
			var x := (0.496*sqrt(t)+0.136*sin(t*TAU)+0.109*t)
			var z := 0.117*sin(t*TAU+side*0.471)
			var tip := Vector3(side*x, 0.681-1.314*t, z)*open
			r.rod(joint, tip, 0.058*open, F.BRASS, t, open)
			r.sphere(tip, open*(0.071+0.033*float(i == 9)), 0.16+t*0.57, open)
			joint = tip
	var bridge := r.stroke(0.206, 0.797)
	r.rod(Vector3(-0.649*bridge, -0.536, 0), Vector3(0.649*bridge, -0.536, 0), 0.039*bridge, F.BRASS, 0.719, bridge)
	for i in 13:
		var x := (i-6)*0.066
		var open := r.stroke(0.157+0.017*i, 0.742+0.02*i)
		var reach := 0.661 - 1.37*x*x
		var travel := 0.47 + 0.344*sin(2.638*r.motion-0.472*i)
		var sway := 0.061*sin(i*1.283-3.51*r.motion)
		var high := Vector3(x, -0.536, 0)
		var low := Vector3(x*0.733, reach, -0.028)
		var bead := high.lerp(low, travel) + Z*sway
		r.rod(high, bead, 0.009*open, F.WIRE, travel, open)
		r.rod(low, bead, 0.009*open, F.WIRE, travel, open)
		r.sphere(bead, 0.034*open, 0.96, open)
	r.gem(Vector3(-0.428, 0.671, 0), Vector3(0.428, 0.671, 0), 0.131*bridge, F.CRYSTAL, 0.37, bridge)
	pass


## Golden-angle phyllotaxis on an ellipsoid. Individual scales hinge
## away from the centre in a wave travelling up the cone.
static func pinecone(r: Parts) -> void:
	var yaw := r.motion*0.384
	var tip := smoothstep(0.01, 0.976, r.leave)
	r.frame = Parts.yz(-0.143+0.184*sin(0.712*r.motion)).rotated(Z, 0.291*cos(0.416*r.motion)+0.728*tip)
	for i in 90:
		var t := (i+0.5)/90.0
		var phase := 2.39996323*i + yaw
		var open := r.stroke(0.311*t, 0.569+0.419*t)
		var ring := pow(sin(t*PI), 0.592)
		var wave := sin(1.472*r.motion-6.166*t)
		var angle := 0.451 + 0.19*wave + (1.0-open)*0.745 + 1.18*tip
		var reach := 0.387*ring*open
		var axis := Basis(Vector3(sin(angle), -cos(angle), 0), Z, Vector3(-cos(angle), -sin(angle), 0))
		var pivot := Vector3(reach, 0.803 - t*1.349*open, 0)
		var pose := Transform3D(axis, pivot).rotated(Y, phase-1.276*tip*t)
		pose = pose.scaled_local(Vector3(1, 1, 0.36)*open)
		var tint := 0.16 + 0.41*t + 0.29*wave
		r.leaf(pose, 0.091+0.071*ring, 0.357+0.071*ring, 0.0, 0.179, F.PETAL, tint, open)
	pass


## The two sails unfurl from their own mast, with a moving fold along
## the leech. A low faceted hull rocks around its long axis.
static func sail(r: Parts) -> void:
	var roll := smoothstep(0.019, 0.981, r.leave)
	var launch := r.stroke(0.0, 0.531)
	var time := 1.37*r.motion
	r.frame = Parts.xz(-0.277 + 0.183*sin(0.391*r.motion) - 1.43*roll)
	r.frame = r.frame.rotated(X, -0.196+0.097*cos(time))
	r.frame = r.frame.rotated(Z, -0.094+0.091*sin(time))
	r.frame.origin.y = 0.043*sin(time+0.81)
	var bow := Vector3(-0.848, 0.271, 0)*launch
	var stern := Vector3(0.744, 0.314, 0)*launch
	var keel := Vector3(0, 0.668, 0)*launch
	for side: float in [-1.0, 1.0]:
		var ledge := Vector3(0, 0.374, side*0.239)*launch
		r.triangle(bow, ledge, keel, F.BLADE, 0.27, launch)
		r.triangle(stern, ledge, keel, F.BLADE, 0.78, launch)
		r.rod(bow, ledge, 0.027*launch, F.BRASS, 0.971, launch)
		r.rod(stern, ledge, 0.027*launch, F.BRASS, 0.971, launch)
	for side: float in [-1.0, 1.0]:
		var open := r.stroke(0.146+0.061*side, 0.675+0.061*side)
		var mast := Vector3(0.133*side, 0.389, 0)
		var peak := mast + Y*open*(1.076+0.181*side)
		var foot := Vector3(0.131*side, 0.244, 0)
		r.rod(mast, peak, 0.019*open, F.BRASS, 0.71, open)
		r.sphere(peak, 0.039*open, 0.97, open)
		var edge := foot
		for i in 12:
			var v := (i+1)/12.0
			var fill := r.stroke(0.195+v*0.195, 0.734+v*0.256)
			var p := foot + Vector3(side*v*(0.634-0.041*side), -0.116*v*v, 0.151*sin(v*PI))*fill
			p.z += (0.061*cos(i*PI) + 0.15*sin(time+side))*v*fill
			r.triangle(edge, p, peak-Y*0.086*open, F.PAPER, 0.46+0.27*side+0.15*cos(i*PI), fill)
			edge = p
		r.rod(foot, edge, 0.011*open, F.BRASS, 0.97, open)
		r.rod(peak, bow if side < 0 else stern, 0.004*open, F.WIRE, 0.37, open)
	pass


## Eight fluted points rise above a circlet of hinged enamel panels.
static func crown(r: Parts) -> void:
	var roll := smoothstep(0.073, 0.942, r.leave)
	var sing := r.stroke(0.0, 0.62)
	r.frame = Parts.xz(0.341*r.motion).rotated(X, -0.397+0.193*cos(0.547*r.motion)-0.923*roll)
	r.frame = r.frame.rotated(Z, 0.138*sin(0.63*r.motion))
	for i in 8:
		var a := i*TAU/8
		var wave := 0.107*sin(r.motion*1.27 + 2.0*a)
		var open := r.stroke(0.041*i, 0.631+0.047*i)
		var high := (0.812+wave)*open
		var left := X.rotated(Y, a-PI/8)*0.571*sing - Y*0.278
		var right := X.rotated(Y, a+PI/8)*0.571*sing - Y*0.278
		var pivot := X.rotated(Y, a)
		var tip := pivot*(0.632+0.236*roll)*open + Y*(high-0.278)
		var mid := pivot*0.673*sing - Y*0.079
		r.triangle(left, mid, tip, F.BLADE, 0.86, open)
		r.triangle(mid, right, tip, F.BLADE, 0.27, open)
		r.sphere(tip, 0.062*open, 0.98, open)
		r.gem(mid, tip, 0.064*open, F.BRASS, 0.88, open, 6)
		r.sphere(mid, 0.093*open, 0.36, open)
	for j in 3:
		var ring := Parts.yz(PI*0.5).translated(-Y*(0.274+0.098*j))
		r.hoop(ring, (0.561-0.012*j)*sing, 0.047*sing, F.BRASS, 0.96, sing)
	pass
