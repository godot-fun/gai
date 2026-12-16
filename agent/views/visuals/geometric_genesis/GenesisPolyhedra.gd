extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## Brilliant cut. Alternate crown and pavilion facets, closing the
## girdle before bringing the table down onto the upper eight vertices.
static func diamond(r: Parts) -> void:
	var yaw := r.motion*0.384
	var shatter := smoothstep(0.017, 0.97, r.leave)
	var wheel := Parts.yz(-0.341 + 0.134*cos(r.motion*0.517)).rotated(Z, 0.134*sin(0.49*r.motion))
	var top := r.stroke(0.222, 0.927)
	var peak := Y*0.482
	var tip := -Y*0.817
	for i in 8:
		var open := r.stroke(0.027*i, 0.687+0.034*i)
		var offset := (i % 2)*2.0-1.0
		var angle := yaw + i*PI/4.0
		var hinge := 1.41*(1.0-open) + offset*(0.87*shatter)
		r.frame = wheel * Parts.xz(angle+hinge).scaled(Vector3.ONE*open)
		var left := X.rotated(Y, -PI/8)*0.784 + Y*0.181
		var right := X.rotated(Y, PI/8)*0.784 + Y*0.181
		var middle := X*0.625 + Y*0.012
		var table := X*0.487 + peak + Y*0.253*(1.0-top)
		var table_next := table.rotated(Y, PI/4)
		r.frame.origin = r.frame.basis.x*0.211*shatter
		r.triangle(tip, left, middle, F.BLADE, 0.16, open)
		r.triangle(tip, right, middle, F.BLADE, 0.71, open)
		r.triangle(middle, left, right, F.PAPER, 0.47, open)
		r.triangle(left, right, table, F.BLADE, 0.31+0.22*offset, top)
		r.triangle(right, table, table_next, F.PAPER, 0.894, top)
		r.triangle(peak+Y*0.253*(1.0-top), table, table_next, F.PAPER, 0.59, top)
	r.frame = wheel
	r.sphere(Vector3.ZERO, top*0.24, 0.93, top)
	pass


## Orthographic display of a perspective projection from four dimensions.
## The vertices differ by exactly one bit along every tesseract edge.
static func hypercube(r: Parts) -> void:
	var open := r.stroke(0.036, 0.86)
	var collapse := smoothstep(0.0, 0.96, r.leave)
	var theta := 0.336*r.motion - (1.0-open)*2.29 + 1.77*collapse
	var roll := sin(0.531*r.motion)*0.46
	r.frame = Parts.xy(0.091*r.motion) * Parts.yz(0.594+roll) * Parts.xz(0.193*r.motion)
	var vertices := PackedVector3Array()
	for i in 16:
		var xw := Vector2(i & 1, (i>>3) & 1)*2.0-Vector2.ONE
		var yz := Vector2((i>>1) & 1, (i>>2) & 1)*2.0-Vector2.ONE
		xw = xw.rotated(theta)
		yz = yz.rotated(roll-0.81*collapse)
		var zoom := 1.445/(3.827-xw.y)
		var p := Vector3(xw.x, yz.x, yz.y)*zoom*open
		vertices.append(p)
		r.sphere(p, zoom*0.126*open, 0.47+0.483*float(i % 2), open)
	for i in 16:
		for dim in 4:
			var mask := 1 << dim
			if (i & mask) != 0:
				continue
			var join := r.stroke(0.091*dim, 0.693+0.094*dim)
			var end := vertices[i].lerp(vertices[i | mask], join)
			var material := F.BRASS if dim == 3 else F.WIRE
			r.rod(vertices[i], end, (0.017+0.003*dim)*join, material, 0.237*dim, join)
	r.sphere(Vector3.ZERO, open*0.093, 0.98, open)
	pass


## A fan pivots on a common pin. The paper carries a continuous UV
## chart, while light catches the alternating mountain and valley folds.
static func folding_fan(r: Parts) -> void:
	var close := smoothstep(0.0, 0.924, r.leave)
	var open := r.stroke(0.0, 0.882)
	var spread := (1.044+0.089*sin(r.motion*0.761))*open*(1.0-close*0.898)
	var hinge := -0.102+0.064*sin(r.motion*0.449) + 1.3*(1.0-open) - 1.1*close
	r.frame = Parts.xy(hinge)*Parts.xz(0.291*sin(r.motion*0.78))
	r.frame = r.frame.scaled(Vector3.ONE*0.962)
	r.frame.origin.y = 0.368
	for i in 24:
		var from := (i-12.0)/12.0*spread
		var to := (i-11.0)/12.0*spread
		var ridge := (1.0-2.0*(i % 2))*0.042
		var last := r.stroke(0.009*i, 0.416+0.024*i)
		var tip := Vector3(sin(from), -cos(from), ridge)*1.031*last
		r.rod(Vector3.ZERO, tip, (0.013 if i == 0 else 0.007)*last, F.BRASS, 0.48, last)
		var cut := Vector4(from, to, ridge, i)
		r.add(Transform3D.IDENTITY.scaled(Vector3.ONE*last), S.CANOPY, F.FAN, 0.411+ridge*5.0, last, cut)
	var pin := Vector3(0, 0, 0.038)
	r.sphere(pin, 0.081*open, 0.94, open)
	r.hoop(Parts.at(0, 0, 0.023), 0.127*open, 0.021*open, F.BRASS, 0.63, open)
	var knot := -Y*0.259 + X*0.033*cos(1.68*r.motion)
	r.rod(pin, knot, 0.009*open, F.BRASS, 0.981, open)
	r.gem(knot, knot-Y*0.229, 0.057*open, F.CRYSTAL, 0.23, open)
	pass


## Five trailing arms sweep into an inclined disc. The fine star field
## in Tracers follows the same radial law as the foreground clusters.
static func galaxy(r: Parts) -> void:
	var open := r.stroke(0.0, 0.772)
	var swirl := smoothstep(0.023, 0.913, r.leave)
	var alpha := 0.294*r.motion + 0.129*r.cut
	var tilt := 0.728 + 0.192*sin(0.39*r.motion) + 0.903*swirl
	var turn := -0.471 + 0.077*cos(r.motion*0.413)
	r.frame = Parts.xy(turn) * Parts.yz(tilt)
	for i in 120:
		var variation := Parts.noise(1.731*i + r.model_seed)
		var distance := (i/5+variation)/24.0
		var rise := r.stroke(0.27*distance, 0.627+0.351*distance)
		var angle := (i % 5)*TAU/5 - distance*4.177 + alpha
		angle += (1.0-rise)*3.61 - 3.2*swirl*distance
		var d := (0.045+distance*0.894)*rise
		var flare := pow(1.0-distance, 2.0)
		var size := (0.003 + 0.011*variation*variation + 0.009*flare)*rise
		var pos := X.rotated(Z, angle)*d + Z*(0.036+0.097*flare)*(variation-0.5)
		r.sphere(pos, size, variation, rise)
	r.sphere(Vector3.ZERO, open*0.086, 0.97, open)
	pass
