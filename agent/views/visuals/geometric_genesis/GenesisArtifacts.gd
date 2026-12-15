extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z
const SPIKES: Array[float] = [0.939, 0.468, 0.669, 0.468]


## Raised on a rotating wheel. The collar, belly and foot animate on
## one spindle, which unwinds the flutes again before the handoff.
static func vessel(r: Parts) -> void:
	var lift := r.stroke(0.002, 0.73)
	var wind := smoothstep(0.0, 0.929, r.leave)
	var turn := r.motion*0.59+2.768*(1.0-lift)+2.55*wind
	r.frame = Parts.yz(-0.198+0.079*sin(turn)) * Parts.xz(turn)
	var h := 0.714*lift*(1.0-0.861*wind)
	var foot := 0.656*lift
	for i in 24:
		var k := i/23.0
		var open := r.stroke(0.021+0.274*k, 0.677+0.208*k)
		var pose := Parts.size_factors(open, h, open).translated(Vector3(0, foot-h, 0))
		var flute := Vector4(i, 24, 1, 0.42+0.054*r.cut+wind*1.87)
		r.add(pose, S.LATHE, F.BELL, 0.24+0.337*cos(i*PI), open, flute)
	var levels := [-1.0, -0.905, -0.617, -0.54, 0.887, 1.0]
	var radii := [0.269, 0.215, 0.167, 0.185, 0.292, 0.316]
	for j in levels.size():
		var band := r.stroke(0.573-0.083*j, 0.996-0.051*j)
		var pos := Parts.at(0, foot-h+levels[j]*h, 0)
		r.hoop(pos * Parts.yz(0.5*PI), radii[j]*band, (0.021 if j%5 == 0 else 0.013)*band, F.BRASS, 0.99, band)
	for side: float in [-1.0, 1.0]:
		var rise := r.stroke(0.28, 0.861)
		var neck := Vector3(0.181*side, foot-1.52*h, 0)
		var belly := Vector3(0.42*side, foot-0.99*h, 0)
		var handle := Vector3(0.287*side, -0.161, 0)*rise
		r.arch(neck, belly, handle, 0.027*rise, F.BRASS, 0.97, rise)
		r.sphere(neck, 0.063*rise, 0.97, rise)
		r.sphere(belly, 0.072*rise, 0.97, rise)
	pass


## The card swings past north. The magnetic needle has a separate
## damped motion so the rose can fold shut underneath it.
static func compass_rose(r: Parts) -> void:
	var roll := r.stroke(0.018, 0.527)
	var close := smoothstep(0.0, 0.963, r.leave)
	var time := r.motion
	var turn := 0.13*sin(time*0.63)+0.63*(1.0-roll)+0.91*close
	r.frame = Parts.yz(-0.336+0.17*sin(time*0.47)) * Parts.xy(turn)
	for i in 3:
		var card := r.stroke(0.091*i, 0.523+0.117*i)
		var span := (0.623+0.081*i)*card*(1.0-0.782*close)
		r.hoop(Transform3D.IDENTITY, span, 0.017*card, F.BRASS, 1.0, card)
		r.disc(Parts.at(0, 0, -0.015) * Parts.yz(PI*0.5), span-0.029, 0.051*card, F.ANNULUS, 0.11*i, card, card)
	for i in 16:
		var az := TAU*i/16.0
		var grow := r.stroke(0.161+0.079*(i%4), 0.722+0.079*(i%4))
		var spoke := X.rotated(Z, az)
		var tip := spoke*SPIKES[i%4]*grow*(1.0-0.647*close)
		var ridge := spoke*0.199 + Z*0.133*grow
		for side: float in [-1.0, 1.0]:
			var base := spoke.rotated(Z, 0.361*side)*0.253*grow
			base += Z*(-0.073 if i%2 else 0.03)
			r.triangle(ridge, tip, base, F.BRASS if side < 0.0 else F.BLADE, 0.714+0.25*side, grow)
		var point := spoke*0.777*roll
		r.sphere(point, 0.031*grow, 0.32 if i%4 else 0.96, grow)
	var align := r.stroke(0.437, 0.978)
	var needle := Y.rotated(Z, 0.525+0.434*sin(1.45*time)+4.29*(1.0-align)+close*4.73)
	for side: float in [-1.0, 1.0]:
		var pivot := Z*0.163
		r.gem(pivot, pivot+side*0.656*align*needle, 0.091*align, F.CRYSTAL, 0.44+0.421*side, align, 4, 0.239, 0.761)
	r.sphere(Z*0.185, 0.119*align, 0.96, align)
	pass


## Each fin follows its own point on the travelling spinal wave. The
## two lobes trail the peduncle as it changes swimming direction.
static func koi(r: Parts) -> void:
	var beat := 2.348*r.motion
	var grow := r.stroke(0.0, 0.739)
	var dive := smoothstep(0.0, 0.959, r.leave)
	r.frame = Parts.xy(0.689+0.278*cos(beat*0.29)+1.439*dive) * Parts.yz(0.273*sin(0.437*beat))
	r.frame = r.frame.scaled(Vector3.ONE*0.93)
	r.frame.origin.x = 0.428*(1.0-grow)-0.574*dive
	for i in 20:
		var at := i/20.0
		var fill := r.stroke(0.316*at, 0.422+0.361*at)
		var pose := Parts.size_factors(grow, fill, fill)
		r.add(pose, S.CARP, F.SCALES, 0.267+0.481*at, fill, Vector4(i, beat, 0, grow))
	for side: float in [-1.0, 1.0]:
		var eye := Vector3(-0.564, 0.092*side+0.033*sin(beat-0.578), 0.093)*grow
		r.sphere(eye, 0.047*grow, 0.975, grow)
		r.sphere(eye+Z*0.026*grow, 0.031*grow, 0.0, grow, F.OPTIC)
		var jaw := Vector3(-0.685, 0.024*side, 0.0)*grow
		var tip := Vector3(-0.742, 0.173*side+0.044*sin(beat), 0.037)*grow
		r.arch(jaw, tip, X*(-0.106)*grow, 0.006*grow, F.BRASS, 0.2, grow)
		for j in 6:
			var at := 0.277+0.055*(j%3)+0.277*floorf(j/3.0)
			var y := (0.033+at*at*0.142)*sin(beat-4.66*at)
			var fin := Parts.at((1.083*at-0.692)*grow, (side*0.111+y)*grow, 0.031)
			fin = fin * Parts.xy(side*(1.327-0.187*(j%3)+0.286*sin(beat-5.81*at)))
			var open := r.stroke(0.09+at*0.38, 0.611+0.47*at)
			r.leaf(fin, 0.088*open, (0.417-0.204*at)*open, -0.238, -0.48*side, F.PETAL, at, open)
		for j in 8:
			var fill := r.stroke(0.332+0.023*j, 0.832+0.024*j)
			var pose := Parts.size_factors(grow, grow, fill)
			r.add(pose, S.CARP, F.WING, 0.761, fill, Vector4(j, beat, side, fill))
	pass


## Nine overlapping blades slide along their tangents. The first
## snap exposes the inner lens, then the pupil tracks a slow focus.
static func iris(r: Parts) -> void:
	var pulse := 0.044*sin(1.767*r.motion)+0.033*cos(2.982*r.motion)
	var base := r.stroke(0.021, 0.456)
	var focus := r.stroke(0.433, 0.959)
	var snap := smoothstep(0.041, 0.754, r.leave)
	var aperture := (0.336+pulse)*focus*(1.0-snap)
	var turn := 0.094*r.motion+1.71*(1.0-base)+0.876*snap
	r.frame = Parts.xz(0.261*cos(0.417*r.motion)) * Parts.yz(0.133) * Parts.xy(turn)
	for i in 9:
		var grow := r.stroke(0.019*i, 0.358+0.027*i)
		var az := TAU*i/9.0
		var pose := Parts.xy(az+aperture)
		var pivot := X.rotated(Z, az+aperture)*0.687*grow
		r.add(pose, S.SHUTTER, F.BLADE, i/9.0, grow, Vector4(grow, aperture, 0, 0))
		r.sphere(pivot+Z*0.087, 0.036*grow, 0.971, grow)
		for j in 3:
			var angle := az+j*TAU/27.0
			var pos := X.rotated(Z, angle)*0.832*base
			r.rod(pos*0.929, pos, 0.013*base, F.BRASS if j == 0 else F.WIRE, 0.667, base)
	for j in 3:
		var open := r.stroke(0.042*j, 0.469+0.07*j)
		var dist := (0.735+0.062*j)*open
		r.hoop(Transform3D.IDENTITY, dist, 0.021*open, F.BRASS if j != 1 else F.WIRE, 0.51, open)
	r.sphere(-Z*0.486, 0.492*base, 1.0, base, F.OPTIC)
	r.hoop(Parts.at(0, 0, 0.012), aperture*0.937, 0.017*focus, F.BRASS, 1.0, focus)
	r.sphere(Z*0.021, 0.128*focus, 0.0, focus, F.OPTIC)
	pass
