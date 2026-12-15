extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## The rails and the gold cross members share the same pitch and phase.
static func helix(r: Parts) -> void:
	var pitch := 5.33 + 0.58*r.cut
	var rise := r.stroke(0.0, 0.92)
	var split := smoothstep(0.0, 0.89, r.leave)
	r.frame = Parts.xy(0.39 + 0.14*sin(0.44*r.motion) + 1.52*split) * Parts.yz(0.17*sin(0.52*r.motion))
	for i in 2:
		r.add(Transform3D.IDENTITY, S.COIL, F.WIRE, 0.13+0.82*i, rise, Vector4(pitch, rise, split, 2*i-1))
	for k in 19:
		var y := k/9.0-1.0
		var link := r.stroke(0.075+0.31*absf(y), 0.61+0.38*absf(y))
		var angle := pitch*y*rise + 0.77*r.motion
		var dist := 0.339 + 0.034*cos(5.0*y+1.37*r.motion)
		var point := Vector2.from_angle(angle)*dist
		point = point.lerp(Vector2(0.56, 0), split)
		var shift := Vector3(point.x, 0, point.y)
		var center := Vector3(0, y*0.819*rise, 0)
		var reach := link*(1.0-split)
		r.rod(center-shift*reach, center+shift*reach, 0.014*reach, F.BRASS, 0.73, link)
		r.sphere(center-shift, link*0.068, 0.93, link)
		r.sphere(center+shift, link*0.068, 0.15, link)
	pass


## Pitch circles are tangent. Reverse angular velocity in the ratio
## of tooth counts, with the pinions offset by half a tooth.
static func escapement(r: Parts) -> void:
	var base := Parts.xy(-0.15 + 0.28*sin(r.motion*0.24) + r.cut*0.88)
	base *= Parts.xz(0.25*cos(r.motion*0.67)) * Parts.yz(-0.23 + 0.19*sin(r.motion*0.42))
	var driver := r.motion*(0.28+0.034*r.cut)
	for wheel in 3:
		var teeth := 24.0 if wheel == 0 else (16.0 if wheel == 1 else 12.0)
		var radius := teeth*0.0201
		var axis := -0.595 if wheel == 1 else 0.637
		var lock := r.stroke(0.152*wheel, 0.644+0.153*wheel)
		var lift := smoothstep(0.065*wheel, 0.93, r.leave)
		var angle := driver if wheel == 0 else axis + PI - (driver-axis)*24.0/teeth + PI/teeth
		var pivot := Vector2(-0.272, 0.047)
		if wheel > 0:
			pivot += Vector2.from_angle(axis+0.55*lift)*(0.4824+radius+0.13*(1.0-lock)+0.14*lift)
		var plate := Parts.xy(angle + (1.0-lock)*2.34 + lift*2.13).scaled(Vector3.ONE*lock)
		plate = plate.rotated(Y, (1.0-lock)*1.74 + lift*(wheel-1.0)*1.79)
		plate.origin = Vector3(pivot.x, pivot.y, 0)
		r.frame = base * plate
		for sector in 4:
			r.add(Transform3D.IDENTITY, S.GEAR_RIM, F.GEAR, 0.18+wheel*0.36, lock, Vector4(sector, teeth, radius, 0))
		for arm in 6:
			var spoke := Parts.size_factors(0.32*radius, 0.074*radius, 0.027).rotated(Z, 0.23)
			spoke.origin.x = 0.47*radius
			r.add(spoke.rotated(Z, arm*TAU/6.0), S.BOX, F.ENAMEL, 0.13, lock)
		r.add(Parts.at(0, 0, 0.045), S.RING, F.BRASS, 0.8, lock, Vector4(0.636*radius, 0.017*radius, 0, 0))
		r.add(Parts.at(0, 0, 0.045), S.RING, F.BRASS, 0.8, lock, Vector4(0.271*radius, 0.047*radius, 0, 0))
		var hub := Parts.size_factors(0.226*radius, 0.226*radius, 0.191*radius)
		hub.origin.z = 0.057
		r.add(hub, S.SPHERE, F.OPAL, 0.12, lock, Vector4(1, 1, 0, 0))
		for hand in 2:
			var needle := Parts.size_factors(radius*0.076, radius*0.521, 0.031)
			needle.origin = Vector3(0, -radius*0.287, 0.109+hand*0.039)
			var az := (-2.28 if hand == 0 else 0.34)*angle + 13.0 + hand
			r.add(needle.rotated(Z, az), S.GEM, F.BRASS, 0.96, lock, Vector4(4, 0.25, 0.75, PI/4))
	pass


## Nine folded cells share a continuous pattern on each wing. Stagger
## the hinges at the shoulder so the tips follow the body through a beat.
static func monarch(r: Parts) -> void:
	var pulse := 0.5 + 0.5*sin(r.motion*1.92 + 0.48*sin(r.motion*2.31))
	var beat := pulse*pulse
	var fold := smoothstep(0.0, 0.91, r.leave)
	r.frame = Parts.xy(0.089*sin(0.77*r.motion)-0.135+0.57*fold)
	r.frame *= Parts.yz(-0.15-0.22*sin(r.motion*0.53))
	r.frame = r.frame.scaled(Vector3.ONE*0.923)
	r.frame.origin.y = 0.035*sin(r.motion*1.92)-0.28*fold
	for i in 42:
		var side := (i % 2)*2.0-1.0
		var idx := i / 2
		var low := float(idx >= 9)
		var delay := 0.18*low + 0.112*((idx % 9)+0.5)/9.0
		var open := r.stroke(delay*0.73, 0.645+delay)
		var hinge := 0.104 + (0.66*beat-0.22)*open + 0.081*low
		var pose := Parts.xz(hinge + 1.48*(1.0-open) + 1.33*fold + 0.112*side)
		pose.origin.y = 0.102
		pose = pose.scaled(Vector3(side, 1, 1)*open)
		var shape := Vector4(idx % 9, low, idx-18, 0)
		if idx < 18:
			r.add(pose, S.BUTTERFLY, F.WING, low, open, shape)
		else:
			r.add(pose, S.BUTTERFLY, F.PETAL, 0.15+(idx-18)*0.31, open, shape)
	var body := r.stroke(0.0, 0.61)
	for k in 7:
		var radius := (0.078 if k == 0 else 0.057-0.005*k)*body
		var knot := Parts.size_factors(radius, 1.38*radius, radius)
		knot.origin = Vector3(0, -0.131+0.096*k-0.003*k*k, 0.061)
		r.add(knot, S.SPHERE, F.OPAL, (k % 2)*0.91+0.07, body, Vector4(1, 1, 0, 0))
	for side: float in [-1.0, 1.0]:
		var pose := Parts.size_factors(side*body, body, body)
		r.add(pose, S.BUTTERFLY, F.BRASS, 0.86, body, Vector4(0, 0, 3, 0))
		r.sphere(pose * Vector3(0.218, -0.451, 0.07+0.031*sin(4.0+r.motion)), 0.022*body, 0.86, body, F.BRASS)
	pass


## A standing wave advances across the sheet. Its rows drain in order.
static func tide(r: Parts) -> void:
	for i in 21:
		var lane := i / 20.0
		var open := r.stroke(0.282*lane, 0.624+0.368*lane)
		var fold := smoothstep(0.24*(1.0-lane), 0.72+0.27*(1.0-lane), r.leave)
		var pose := Parts.at(0.0, 0.36*(1.0-open)+0.41*fold, 0.0)
		pose = pose.rotated(X, -0.637+0.16*sin(r.motion*0.72)-0.51*fold)
		pose = pose.rotated(Y, 0.276*sin(r.motion*0.54)+0.26+0.41*open*fold)
		pose = pose.rotated(Z, -0.087+0.31*cos(r.motion*0.29)+(1.0-open)*1.45-0.71*fold)
		pose = pose.scaled(Vector3.ONE*open*(0.812-fold*0.386))
		r.add(pose, S.SURF, F.WAVE, lane, open, Vector4(i, r.cut, open, 0))
	pass
