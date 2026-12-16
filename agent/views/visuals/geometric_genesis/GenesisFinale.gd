extends RefCounted

const Parts := preload("GenesisParts.gd")
const S := Parts.Surface
const F := Parts.Finish
const X := Parts.X
const Y := Parts.Y
const Z := Parts.Z


## Each tongue narrows to a moving tip. Heat travels up the entire
## column before the outer flames curl back towards the core.
static func flame(r: Parts) -> void:
	var time := r.motion
	var snuff := smoothstep(0.083, 0.906, r.leave)
	var rise := r.stroke(0, 0.491)
	r.frame = Parts.yz(-0.138+0.046*sin(time*0.712))
	for i in 33:
		var n := Parts.noise(2.31*i+r.model_seed)
		var f := sqrt(i/33.0)
		var theta := GeometricGenesis.GOLDEN_ANGLE*i+0.514*time
		var active := r.stroke(0.387*f+0.061*n, 0.637+0.312*f)
		var height := (1.404-0.742*f*f+0.107*sin(time*3.73+7.0*n))*active
		var point := X.rotated(Y, theta)*0.351*f*rise
		point.y = (0.573-0.118*f*n)*rise
		var pose := Parts.at(point.x, point.y, point.z)
		pose = pose * Parts.xz(theta) * Parts.size_factors((0.147+0.051*n)*active, height, 0.178*active)
		var flicker := Vector4(f, n, theta, snuff)
		r.add(pose, S.FLARE, F.EMBER, 1.0-f, active, flicker)
	for j in 21:
		var t := fposmod(time*0.515+Parts.noise(4.13*j), 1.0)
		var az := 2.397*j+time
		var center := X.rotated(Y, az)*(0.411+0.112*sin(t*4.38+az))
		center.y = 0.521-1.221*t
		var reach := rise*sin(t*PI)
		r.gem(center, center+Y*0.137*reach, 0.029*reach, F.BRASS, 1.0, reach, 5)
	r.sphere(-Y*0.472*rise, 0.27*rise, 0.98, rise)
	pass


## A square of paper pinches at its diagonal cuts. The four free
## corners roll into the spindle, leaving four high curved pockets.
static func pinwheel(r: Parts) -> void:
	var crank := r.stroke(0.007, 0.462)
	var brake := smoothstep(0.017, 0.917, r.leave)
	var spin := r.motion*1.042+0.372*sin(1.621*r.motion)+1.646*brake
	var hub := Vector3(0.076, -0.151, 0)*crank
	r.frame = Parts.xz(0.321+0.279*sin(0.417*r.motion)) * Parts.yz(0.193)
	var bottom := Vector3(-0.371, 0.835, -0.107)*crank
	r.rod(hub-Z*0.123, bottom, 0.029*crank, F.BRASS, 0.91, crank)
	r.sphere(bottom, 0.046*crank, 0.23, crank)
	r.rod(hub-Z*0.138, hub+Z*0.267, 0.074*crank, F.WIRE, 0.31, crank)
	r.sphere(hub+Z*0.224, 0.103*crank, 0.99, crank)
	for i in 4:
		var az := i*0.5*PI+spin
		var lift := r.stroke(0.061*i, 0.459+0.096*i)
		var curl := r.stroke(0.283+0.087*i, 0.739+0.084*i)
		var arm := Parts.xy(az+0.56*(1.0-lift))
		arm.origin = hub
		var tip := arm*(X*0.751*lift)
		var fold := arm*(Vector3(0.369, 0.37, -0.054)*lift)
		r.triangle(hub, tip, fold, F.PAPER, i/4.0, lift)
		r.rod(tip, fold, 0.008*lift, F.BRASS, 0.91, lift)
		for j in 8:
			var pose := arm.scaled_local(Vector3.ONE*lift)
			var fan := Vector4(j, curl*(1.0-brake), 0, 0)
			r.add(pose, S.VANE, F.NACRE, 0.431+0.527*(i%2), curl, fan)
	pass


## First the outer gate slams shut. Each successive frame locks in a
## little deeper, then travels back towards the viewer and splits apart.
static func tunnel(r: Parts) -> void:
	var zoom := smoothstep(0.0, 0.961, r.leave)
	var time := r.motion
	var yaw := 0.083*sin(time*0.791)
	r.frame = Parts.xz(0.137*cos(time*0.513)) * Parts.yz(0.171+0.113*sin(time*0.33))
	for i in 14:
		var k := fposmod(0.092*time+i/14.0, 1.0)
		var step := r.stroke(0.459*(1.0-k), 0.476+0.516*(1.0-k))
		var fade := smoothstep(0.0, 0.063, k)*(1.0-smoothstep(0.951, 1.0, k))
		var scale := (0.062+0.887*k*k)*(1.19-0.19*step)
		var angle := 0.387*time+1.42*k+0.873*(1.0-step)+zoom*1.313
		var center := Vector3(yaw, 0.077*sin(time*0.681), -0.816)*(1.0-k)
		for side in 6:
			var az := angle+side*TAU/6.0
			var direction := X.rotated(Z, az)
			var normal := direction.rotated(Z, 0.154*zoom)
			var pos := center+direction*scale*(0.867+0.326*zoom)
			var pose := Parts.xy(az+zoom*0.657)
			pose = pose * Parts.yz(0.263+zoom*1.063)
			pose.origin = pos+normal*0.031*zoom
			var size := Vector3(0.044*scale, 0.5*scale, 0.039*scale)*fade*step
			var finish := F.BRASS if i%4 == 0 else F.ENAMEL
			r.add(pose.scaled_local(size), S.BOX, finish, 0.169+k*0.738, step)
	pass


## Two polar jets punch through a shell of sixty-four ejecta.
## A tilted shock front catches the fragments as it expands.
static func supernova(r: Parts) -> void:
	var flare := r.stroke(0.173, 0.638)
	var pulse := 0.5+0.5*cos(2.891*r.motion)
	var collapse := smoothstep(0.074, 0.943, r.leave)
	var axis := -0.367+0.126*sin(0.447*r.motion)
	r.frame = Parts.xy(axis) * Parts.yz(-0.179+0.087*pulse)
	var core := r.stroke(0.002, 0.474)
	var radius := (0.254+0.066*pulse+0.317*(1.0-flare))*core
	r.sphere(Vector3.ZERO, radius, 0.99, core)
	for i in 64:
		var h := 2.0*(i+0.5)/64.0-1.0
		var k := Parts.noise(17.39*i+2.04*r.model_seed)
		var open := r.stroke(0.127+0.261*k, 0.631+0.341*k)
		var az := GeometricGenesis.GOLDEN_ANGLE*i+0.386*r.motion+1.391*(1.0-open)
		var beam := X.rotated(Y, az)*sqrt(1.0-h*h)+Y*h
		var breath := 0.09*sin(2.973*r.motion+az)
		var dist := open*(0.381+0.438*k+breath)*(1.0-0.774*collapse)
		var start := beam*0.177*core
		var end := beam*dist
		var width := (0.051+0.071*(1.0-k))*open
		r.gem(start, end, width, F.CRYSTAL, k, open, 5, 0.271, 0.729)
	for side: float in [-1.0, 1.0]:
		for i in 14:
			var angle := TAU*i/14.0+1.44*r.motion
			var dir := X.rotated(Y, angle)
			var light := r.stroke(0.157+0.021*i, 0.623+0.023*i)
			var tip := Y*side*(0.917-0.021*i+0.041*pulse)*light
			var cone := dir*(0.034+0.013*i)*light
			r.gem(dir*0.138*flare, tip+cone, 0.039*light, F.BRASS if i%4 else F.CRYSTAL, 0.93, light, 4, 0.26, 0.74)
	for j in 12:
		var f := j/12.0
		var echo := r.stroke(0.417*f, 0.551+0.436*f)
		var offset := fposmod(0.426*r.motion+f, 1.0)
		var ring := Parts.yz(-0.36-0.211*offset+0.656*collapse)
		var dist := (0.42+0.479*offset)*echo
		var width := 0.047*sin(PI*offset)*echo
		r.disc(ring, dist, width, F.ANNULUS, 0.079, echo)
	pass
