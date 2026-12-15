extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## Place four smaller tetrahedra at the corners of a regular tetrahedron.
## Two generations fold in with opposite twists.
static func sierpinski(r: Parts) -> void:
	var top := Y*0.934
	var verts: Array[Vector3] = [top]
	for k in 3:
		verts.append(X.rotated(Y, k*TAU/3)*0.877 - Y*0.311)
	var base := Parts.xz(0.342*r.motion).rotated(X, -0.461 + 0.244*cos(0.614*r.motion))
	base.origin.y = 0.079
	for i in 16:
		var open := r.stroke((i % 4)*0.101, 0.634+0.103*(i % 4))
		var split := smoothstep(i*0.013, 0.864, r.leave)
		var extent := 0.5 + 0.27*(1.0-open) + 0.235*split
		var pos := verts[i / 4]*extent + verts[i % 4]*0.251
		var spin := (1.0-open)*2.49 + 1.19*split
		var leaf := Parts.xz(spin).rotated(Z, (i % 4)*0.51*spin)
		leaf.origin = pos
		r.frame = base * leaf.scaled_local(Vector3.ONE*0.237*open)
		for side in 4:
			var hue := 0.17 + 0.18*side + 0.13*(i % 2)
			r.triangle(verts[side], verts[(side+1) % 4], verts[(side+2) % 4], F.BLADE, hue, open)
	pass


## A pendulum wave. Slightly different natural frequencies turn a
## straight row of bobs into a travelling curve, then bring it back.
static func pendulum(r: Parts) -> void:
	var collapse := smoothstep(0.01, 0.98, r.leave)
	var rise := r.stroke(0.0, 0.667)
	r.frame = Parts.xz(-0.391 + 0.194*cos(0.436*r.motion)).rotated(X, -0.47+0.144*cos(0.531*r.motion))
	r.frame = r.frame.rotated(Z, 0.123+0.24*collapse).scaled(Vector3.ONE*0.867)
	r.rod(Vector3(-0.77*rise, -0.426, 0), Vector3(0.77*rise, -0.426, 0), 0.034*rise, F.BRASS, 0.88, rise)
	for i in 15:
		var x := (i-7)*0.092
		var open := r.stroke(i*0.021, 0.657+i*0.024)
		var pivot := Vector3(x, -0.426, 0)
		var length := 0.891 / pow(1.0+0.068*x, 2.0)
		var angle := 0.786*cos((r.motion+29.0)*sqrt(7.69/length))
		angle += (1.0-open)*1.78 + collapse*1.63
		var bob := pivot + Vector3.UP.rotated(X, angle)*length*open*(1.0-0.348*collapse)
		r.rod(pivot, bob, 0.009*open, F.BRASS if i%2 == 0 else F.WIRE, i/15.0, open)
		r.sphere(pivot, 0.034*rise, 0.98, open)
		r.sphere(bob, (0.095+0.016*cos(i*1.789))*open, float(i % 3)*0.46+0.063, open, F.DROP)
		var glint := pivot.lerp(bob, fposmod(0.357*r.motion+0.095*i, 1.0))
		r.sphere(glint, 0.019*open, 0.969, open)
	pass


## Slender forewings and hindwings beat out of phase. A segmented
## abdomen follows the thorax with a small time lag at each joint.
static func dragonfly(r: Parts) -> void:
	var time := r.motion*4.518
	var land := smoothstep(0.031, 0.887, r.leave)
	var rise := r.stroke(0.0, 0.611)
	var base := Parts.xy(-0.537 + 0.181*cos(0.52*r.motion) + 0.461*land)
	base *= Parts.yz(0.165*sin(0.751*r.motion)+0.58*land)
	base = base.scaled(Vector3.ONE*0.955)
	base.origin = Vector3(0, 0.034*sin(0.632*time)-0.138*land, 0)
	for i in 4:
		var side := 1.0-2.0*(i % 2)
		var level := i/2
		var open := r.stroke(level*0.231, 0.67+0.229*level)
		var pose := Parts.at(0.039*side, -0.195+0.139*level, 0)
		pose *= Parts.xy(side*(-0.242+0.448*level+0.99*(1.0-open)))
		pose *= Parts.size_factors(side, 1.0, 1.0)
		var beat := 0.211 + 0.416*sin(time+0.761*level) + 0.897*land
		r.frame = base * pose * Parts.xz(beat).scaled(Vector3.ONE*open)
		r.leaf(Transform3D.IDENTITY, 0.139, 0.871, 0.031, 0.056, F.PETAL, 0.17, open)
		r.arch(Vector3.ZERO, X*0.845, Y*0.028-Z*0.067, 0.012, F.BRASS, 0.91, open)
		r.sphere(Vector3(0.753, 0.017, -0.021), 0.032, 0.97, open)
	r.frame = base
	for side: float in [-1.0, 1.0]:
		r.sphere(Vector3(0.082*side, -0.317, 0.068), 0.071*rise, 0.77, rise)
	r.gem(Y*0.384, -Y*0.079, 0.124*rise, F.CRYSTAL, 0.32, rise)
	var tail := Vector3.ZERO
	for i in 11:
		var open := r.stroke(0.037*i, 0.611+0.037*i)
		var t := (i+1)/11.0
		var tip := Vector3(0.131*t*t*cos(r.motion-2*t), 0.863*t, -0.074*t)*open
		var radius := (0.065-0.037*t)*open
		r.rod(tail, tip, radius, F.WIRE, t, open)
		r.sphere(tip, radius*1.172, 0.97, open)
		tail = tip
	pass


## Water and beads on each jet use the same parabola. The outer
## cascades leave first. The high central jet collapses last.
static func fountain(r: Parts) -> void:
	var close := smoothstep(0.0, 0.96, r.leave)
	var open := r.stroke(0.0, 0.633)
	r.frame = Parts.yz(-0.25+0.084*sin(0.629*r.motion))
	r.frame.origin.y = 0.117
	for i in 24:
		var angle := (i % 12)*PI/6.0 + 0.215*r.motion + (i / 12)*0.172
		var row := float(i / 12)
		var lift := r.stroke(0.093*row+0.216*absf(cos(angle)), 0.593+0.372*absf(cos(angle)))
		var x := 0.394+0.343*row
		var y := 1.014 - 0.454*row + 0.102*sin(3.0*angle+1.72*r.motion)
		var base := -Y*0.321
		var end := base + X.rotated(Y, angle)*x*lift
		var rise := Y*y*lift*(1.0-close*0.879)
		r.arch(base, end, rise, 0.017*lift, F.DROP, 0.13+0.684*row, lift)
		var t := fposmod(0.532*r.motion+Parts.noise(i), 1.0)
		var drop := base.lerp(end, t) + rise*(4.0*t*(1.0-t))
		r.sphere(drop, 0.047*lift*sin(PI*t), 0.97, lift)
	for j in 3:
		var pose := Parts.yz(PI*0.5).translated(-Y*(0.315+0.058*j))
		r.hoop(pose, open*(0.796-0.081*j), 0.034*open, F.BRASS, 0.81, open)
	pass
