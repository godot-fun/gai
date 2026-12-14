extends Node3D

## Values are shared with Coat.gdshader.
enum Part { HEAD, BODY, EAR, PAW, NOSE, TAIL, THIGH, FORELEG, UPPER_LEG, TONGUE }
const Motion := preload("ShibaMotion.gd")
const Idle := preload("ShibaIdle.gd")
const Expressions := Motion.Expressions
const Tail := preload("ShibaTail.gd")
const COAT := preload("Coat.gdshader")
const INK := preload("Ink.gdshader")
const CHEST_WIDTH := 0.65
const CHEST_RADIUS_Y := 0.755
const CHEST_DEPTH := 0.72
const CHEST_HEIGHT := 0.755
const HEAD_HEIGHT := 1.62
const EAR_X := 0.626
const EAR_Y := 0.674
const EAR_Z := -0.04
const EAR_TILT := 0.29

var rig := Node3D.new()
var chest: MeshInstance3D
var ears: Array[MeshInstance3D] = []
var head := Node3D.new()
var muzzle: MeshInstance3D
var tongue: MeshInstance3D
var tail := Tail.new()
var paws: Array[MeshInstance3D] = []
var upper_legs: Array[MeshInstance3D] = []
var lower_legs: Array[MeshInstance3D] = []
var materials: Dictionary[int, ShaderMaterial] = {}
var meshes: Dictionary[int, Mesh] = {}
var support_points: Dictionary[Mesh, PackedVector3Array] = {}
var outline := ShaderMaterial.new()
var idle := Idle.new()
var seated := Motion.Pose.new()
var face := Expressions.Face.new()


func _init() -> void:
	outline.shader = INK
	add_child(rig)
	rig.add_child(head)
	rig.add_child(tail)
	chest = part(rig, Part.BODY, Vector3.ZERO, Vector3.ONE)
	muzzle = part(head, Part.HEAD, Vector3.ZERO, Vector3(1.0, 0.81, 0.8))
	part(head, Part.NOSE, Vector3(0, -0.14, 0.996), Vector3(0.126, 0.086, 0.081))
	tongue = part(head, Part.TONGUE, Vector3.ZERO, Vector3.ONE)
	var plume := part(tail, Part.TAIL, Vector3.ZERO, Vector3.ONE)
	plume.skeleton = ^".."
	plume.skin = tail.create_skin_from_rest_transforms()
	for i in 2:
		ears.append(part(head, Part.EAR, Vector3.ZERO, Vector3(0.39, 0.515, 0.237)))
	for i in Motion.PAWS:
		upper_legs.append(part(rig, Part.UPPER_LEG if i < 2 else Part.THIGH, Vector3.ZERO, Vector3.ONE))
		lower_legs.append(part(rig, Part.FORELEG, Vector3.ZERO, Vector3.ONE))
		var radius := Vector3(0.203, Motion.FRONT_PAD, 0.247) if i < 2 else Vector3(0.189, Motion.REAR_PAD, 0.23)
		paws.append(part(rig, Part.PAW, Vector3.ZERO, radius))
	pose(0.0, 0.0)
	pass


## Keep the preview orbit independent of the animated spine and roll pivot.
func pose(time: float, smug: float, motion: Motion.Pose = null, delta: float = 0.0) -> void:
	if motion == null:
		seated.rest_tail(time)
	var p := idle.compose(seated if motion == null else motion, smug)
	var turn := Basis(Vector3.UP, p.yaw)
	var roll := Basis(Vector3.BACK, p.roll)
	var pivot := Vector3.UP*0.89
	var folded := smoothstep(0.08, 0.68, 0.5 - 0.5*cos(p.roll))
	rig.transform = Transform3D(turn*roll, pivot + Vector3.UP*p.lift - turn*roll*pivot)
	# The chin follows the ribs a little late. Slow the exhale and vary
	# the depth of successive breaths without moving the seated base.
	var phase := time*2.38 + 0.36*sin(time*0.91) + 0.19*sin(time*0.43)
	var breath := sin(phase + 0.19*sin(phase))*(0.86 + 0.14*cos(time*0.71))
	var sit := 1.0 - p.stand
	var seated_size := Vector3(CHEST_WIDTH + 0.022*breath, CHEST_RADIUS_Y + 0.028*breath, CHEST_DEPTH + 0.014*breath)
	var standing_size := Vector3(0.59, 0.55, 0.91).lerp(Vector3(0.62, 0.43, 0.94), p.down)
	chest.scale = seated_size.lerp(standing_size, p.stand)
	# Compress the rib cage around the seated base. Keep the head, paws
	# and leg solver in world units, even at maximum landing compression.
	chest.scale *= Vector3(1.0 + 0.055*p.compression, 1.0 - 0.09*p.compression, 1.0 + 0.04*p.compression)
	chest.position = Vector3(0, CHEST_HEIGHT + 0.028*breath, -0.12).lerp(Vector3(0, 0.94, -0.12), p.stand)
	chest.position.y -= 0.09*p.compression*seated_size.y*sit
	chest.position += p.body - Vector3.UP*(0.5 - 0.12*sit)*p.down
	chest.rotation = p.tilt
	for i in Motion.PAWS:
		solve_leg(i, p)
	head.position = Vector3(0, HEAD_HEIGHT + sin(phase-0.32)*0.018, 0.31).lerp(Vector3(0, 1.48, 0.52), p.stand)
	head.position += p.head + Vector3(0.0, -0.34*p.down - 0.23*p.asleep, 0.085*p.down)

	var tilt := -0.13*smug + sin(time*1.6)*0.023*sit
	head.rotation = Vector3(-0.11, 0.23, tilt) + p.look
	if idle.rub > 0.0:
		rub_cheek(idle.rub, idle.stroke)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var perk := idle.ears[i]
		var droop := p.ears + side*p.ear_bias
		ears[i].rotation = Vector3(-0.4*droop, 0, -(EAR_TILT + droop + 0.48*perk)*side)
		ears[i].position = Vector3((EAR_X + 0.196*droop + 0.094*perk)*side, EAR_Y - 0.115*droop - 0.055*perk, EAR_Z)
		if folded > 0.0:
			ears[i].rotation = ears[i].rotation.lerp(Vector3(-1.17, 0.0, -0.73*side), folded)
			ears[i].position = ears[i].position.lerp(Vector3(0.64*side, 0.6, -0.025), folded)
	if absf(p.roll) > 0.0001:
		rig.position += turn*Vector3.LEFT*(0.18*sin(p.roll))
		ground_roll()
	pose_tail(time, smug, p, delta)
	pose_tongue(idle.lick, p)
	face.mix_from(p.face, Expressions.presets[Expressions.Emotion.SMUG], smug*(1.0 - clampf(p.shut, 0.0, 1.0)))
	var coat := materials[Part.HEAD]
	face.apply(coat)
	coat.set_shader_parameter("glance", p.glance)
	coat.set_shader_parameter("speech", p.speech*(1.0 - face.smug))
	coat.set_shader_parameter("grip", p.grip)
	coat.set_shader_parameter("pant", p.pant*(1.0-face.smug))
	coat.set_shader_parameter("blink", clampf(maxf(idle.blink, p.shut), 0.0, 1.0))
	coat.set_shader_parameter("sleeping", p.asleep)
	pass


## Anchor the narrow end inside the rump. Offsets use the torso's local
## coordinates so the tail follows the arch of the back through a dig.
func pose_tail(time: float, smug: float, p: Motion.Pose, delta: float) -> void:
	var dock := Vector3(0.38, -0.10, -0.875).lerp(Vector3(0.0, 0.425, -0.72), p.stand)
	tail.position = chest.transform*(dock + p.tail_offset)
	var wag := time*4.6 + 0.86*sin(time*1.24) + 0.55*p.wag*sin(time*5.2)
	var burst := smoothstep(-0.68, 0.88, sin(time*2.13 + sin(time*0.95)))
	var energy := (0.12 + 0.72*burst + 0.88*p.wag + 0.34*smug)*(1.0 - 0.84*p.worry)
	energy *= (1.0 - 0.60*p.down)*(1.0 - 0.94*p.asleep)
	var swing := 0.16*sin(wag)*energy
	var bounce := lerpf(0.138, 0.068, p.stand)*cos(wag-0.6)*energy
	tail.rotation = Vector3(0.0, 0.24 + swing, -0.105 + bounce + 0.12*smug) + p.tail
	tail.follow_turn(p.yaw + tail.rotation.y, delta)
	tail.bend(p.tail_open, p.tail_drop, wag, energy)
	var unfurled := smoothstep(0.15, 0.50, p.tail_open)
	materials[Part.TAIL].set_shader_parameter("unfurled", unfurled)
	materials[Part.TAIL].next_pass.set_shader_parameter("unfurled", unfurled)
	pass


## Sweep over the actual nose mesh, including when seen in profile.
func pose_tongue(lick: Vector2, p: Motion.Pose) -> void:
	var reach := lick.y*(1.0-p.grip)*(1.0-p.speech)
	tongue.visible = reach > 0.01
	if not tongue.visible:
		return
	var base := Vector3(0.018*lick.x, -0.269, 0.962)
	var tip := base + Vector3(0.098*lick.x, 0.198*reach - 0.029, 0.137)*reach
	tongue.position = base.lerp(tip, 0.5)
	tongue.quaternion = Quaternion(Vector3.UP, (tip-base).normalized())
	tongue.scale = Vector3(0.088*reach, 0.5*tip.distance_to(base) + 0.042*reach, 0.051*reach)
	pass


## As the dog turns over, support passes from paws to flank to the folded
## ears. Project the sculpted silhouettes on world up to find contact.
func ground_roll() -> void:
	var up := rig.basis.transposed().y
	var face := head.transform * muzzle.transform
	var low := minf(bottom(up, face, muzzle.mesh), bottom(up, chest.transform, chest.mesh))
	var levels := Vector4.ZERO
	for i in Motion.PAWS:
		levels[i] = bottom(up, paws[i].transform, paws[i].mesh)
	var reach := maxf(0.0, low - levels[levels.min_axis_index()])
	var blend := minf(1.0, reach/0.24)
	low -= reach*blend*(2.0 - blend)
	# A bent ankle may touch before the compressed paw pad.
	for leg in lower_legs:
		if leg.visible:
			low = minf(low, bottom(up, leg.transform, leg.mesh))
	for i in Motion.PAWS:
		paws[i].position += up*maxf(0.0, low - levels[i])
	# Soft ear tips yield under load so the head rolls over its cheeks.
	var local_up := head.basis.transposed()*up
	var left := bottom(up, head.transform*ears[0].transform, ears[0].mesh)
	var right := bottom(up, head.transform*ears[1].transform, ears[1].mesh)
	var load_depth := low - minf(left, right)
	low -= 0.13*smoothstep(0.0, 0.26, load_depth)
	ears[0].position += local_up*maxf(0.0, low - left)
	ears[1].position += local_up*maxf(0.0, low - right)
	rig.position.y = -low
	pass


func bottom(up: Vector3, piece: Transform3D, mesh: Mesh) -> float:
	if not support_points.has(mesh):
		support_points[mesh] = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var axis := piece.basis.transposed()*up
	var low := INF
	for pt in support_points[mesh]:
		low = minf(low, axis.dot(pt))
	return up.dot(piece.origin) + low


## Solve a pair of equal-length links in the sagittal plane. The elbows
## point back, the knees forward. A short overlap hides the joint seam.
func solve_leg(i: int, p: Motion.Pose) -> void:
	var side := -1.0 if i % 2 == 0 else 1.0
	var front := i < 2
	var seated_paw := Motion.seated_paw(i)
	var standing_paw := Motion.standing_paw(i)
	var resting_paw := Vector3(0.42*side, Motion.FRONT_PAD, 1.17) if front else Vector3(0.49*side, Motion.REAR_PAD, -0.31)
	var reach := p.down
	if p.down > 0.0 and p.down < 1.0:
		# Spread the slides across the whole eased lie-down. Front feet
		# take the weight before the hind pair folds underneath.
		var phase := acos(1.0 - 2.0*p.down)/PI
		var offset := (0.0 if front else 0.44) + (0.04 if i % 2 else 0.0)
		reach = smoothstep(offset, offset + 0.52, phase)
	var foot := standing_paw.lerp(resting_paw, reach) + p.paws[i]
	foot.y += (0.33 if front else 0.215)*reach*(1.0 - reach)
	var joint := Vector3(0.33*side, 0.015, 0.5) if front else Vector3(0.35*side, 0.0, -0.54)
	var anchor := chest.position + Basis.from_euler(p.tilt)*joint
	var span := foot - anchor
	var bend := Vector3(0.0, span.z, -span.y).normalized()
	var length := 0.455 if front else 0.47
	# A hard square-root cutoff snaps the knee straight near full reach.
	var flex := length*length - 0.25*span.length_squared()
	var depth := sqrt(flex) if flex >= 0.04 else 0.2*exp((flex - 0.04)/0.08)
	var knee := anchor.lerp(foot, 0.5) + bend*(depth*(-1.0 if front else 1.0))
	if front and p.down > 0.0:
		knee.y = maxf(knee.y, 0.222)
	paws[i].position = seated_paw.lerp(foot, p.stand)
	paws[i].rotation = Vector3(p.toes[i], side*0.16*p.down, 0.0)
	var upper := upper_legs[i]
	var lower := lower_legs[i]
	var thigh := Vector3(0.485*side, 0.39, -0.195)
	var leg := Vector3(0.252*side, 0.52, 0.46)
	upper.visible = not front or p.stand > 0.001
	lower.visible = front or p.stand > 0.001
	var rest := leg if front else thigh
	var upper_size := Vector3.ONE*0.11 if front else Vector3(0.32, 0.39, 0.456)
	var lower_size := Vector3(0.18, 0.46, 0.19) if front else Vector3.ONE*0.12
	link(upper, anchor, knee, 0.19 if front else 0.26, p.stand, rest, upper_size, 0.0)
	link(lower, knee, foot.lerp(knee, 0.105), 0.164, p.stand, rest, lower_size, -0.19 if front else 0.0)
	if i == 1 and p.wave > 0.0:
		offer_paw(paws[i], lower, p.wave)
	if not front:
		var coat := upper.material_override as ShaderMaterial
		coat.set_shader_parameter("thigh_to_body", chest.transform.affine_inverse()*upper.transform)
		coat.set_shader_parameter("seated", 1.0 - p.stand)
	pass


## The seated foreleg is a single tapered piece. Turn the pink pads
## toward the viewer and keep the wrist behind them as the paw lifts.
func offer_paw(paw: MeshInstance3D, leg: MeshInstance3D, weight: float) -> void:
	var arc := sin(PI*weight)
	paw.position += Vector3(0.56, 0.42, 0.29)*weight + Vector3(0, 0.03, 0.16)*arc
	paw.rotation = paw.rotation.lerp(Vector3(-1.39, 0.67, -0.22), weight)
	var shoulder := Vector3(0.26, 0.78, 0.41)
	var wrist := paw.position + Vector3(-0.11*weight, 0.07, -0.09)
	reach_paw(leg, shoulder, wrist, weight)
	pass


## Keep the pad against the cheek in head space. Roll the toes upward
## as the paw sweeps out past the muzzle, then stroke along its surface.
func rub_cheek(weight: float, stroke: float) -> void:
	var paw := paws[1]
	var normal := Vector3(0.64, -0.42, 0.67).normalized()
	var toes := Vector3.UP.slide(normal).normalized()
	var contact := Vector3(0.735, -0.324, 0.507) + 0.106*stroke*toes
	var goal := head.transform*(contact + 0.126*normal)
	paw.position = paw.position.lerp(goal, weight) + Vector3(0.17, 0.052, 0.30)*sin(PI*weight)
	var pad := head.basis*Basis(normal.cross(toes), normal, toes)
	paw.quaternion = paw.quaternion.slerp(pad.get_rotation_quaternion(), weight)
	var wrist := paw.position - 0.17*pad.z
	reach_paw(lower_legs[1], Vector3(0.245, 0.54, 0.53), wrist, weight)
	pass


func reach_paw(leg: MeshInstance3D, shoulder: Vector3, wrist: Vector3, weight: float) -> void:
	var arm := wrist - shoulder
	leg.position = leg.position.lerp((shoulder + wrist)*0.5, weight)
	leg.quaternion = leg.quaternion.slerp(Quaternion(Vector3.DOWN, arm.normalized()), weight)
	leg.scale.y = lerpf(leg.scale.y, 0.5*arm.length() + 0.10, weight)
	pass


func link(piece: MeshInstance3D, start: Vector3, end: Vector3, radius: float, weight: float, origin: Vector3, size: Vector3, pitch: float) -> void:
	if weight == 0.0:
		piece.position = origin
		piece.scale = size
		piece.rotation = Vector3(pitch, 0.0, 0.0)
		return
	var delta := start - end
	piece.position = origin.lerp(start.lerp(end, 0.5), weight)
	piece.quaternion = Quaternion(Vector3.RIGHT, pitch).slerp(Quaternion(Vector3.UP, delta.normalized()), weight)
	piece.scale = size.lerp(Vector3(radius, delta.length()*0.5 + radius*0.7, radius*1.06), weight)
	pass


func part(parent: Node3D, kind: Part, pos: Vector3, radii: Vector3) -> MeshInstance3D:
	# Each hip supplies its own transform to the coat shader.
	var separate_coat := kind == Part.THIGH and materials.has(kind)
	if not meshes.has(kind):
		meshes[kind] = tail.build_mesh() if kind == Part.TAIL else sculpt(kind)
		var coat := ShaderMaterial.new()
		coat.shader = COAT
		coat.set_shader_parameter("part", kind)
		if kind in [Part.FORELEG, Part.THIGH, Part.TAIL, Part.TONGUE]:
			var detail_ink := outline.duplicate() as ShaderMaterial
			detail_ink.set_shader_parameter(Part.keys()[kind].to_lower(), true)
			coat.next_pass = detail_ink
		elif kind != Part.NOSE:
			coat.next_pass = outline
		materials[kind] = coat
	var piece := MeshInstance3D.new()
	piece.mesh = meshes[kind]
	piece.material_override = materials[kind].duplicate() if separate_coat else materials[kind]
	piece.position = pos
	piece.scale = radii
	parent.add_child(piece)
	return piece


## Sculpt a continuous muzzle and broad cheeks so the ink pass only traces the silhouette.
func sculpt(kind: Part) -> Mesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 64 if kind == Part.HEAD else 28
	ball.rings = 40 if kind == Part.HEAD else 16
	if kind == Part.THIGH:
		return ball
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i]
		match kind:
			Part.HEAD:
				p.x *= 1.0 - 0.17*p.y + 0.055*exp(-18.0*pow(p.y+0.24, 2))
				p.z += maxf(p.z, 0.0)*0.305*exp(-9.2*Vector2(p.x, p.y+0.23).length_squared())
			Part.EAR:
				p.x *= 0.91 - 0.49*p.y
			Part.NOSE:
				p.x *= 1.0 + 0.39*p.y
			Part.PAW:
				if p.y < 0.0:
					p.x *= 1.0 - 0.17*p.y
					p.y = -1.0 + pow(1.0+p.y, 1.85)
			Part.FORELEG:
				var taper := 0.95 - 0.08*p.y + 0.36*p.y*p.y
				p.x *= taper
				p.z *= taper
			Part.BODY:
				p.x *= 1.0 - 0.17*p.y
		points[i] = p
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		surface.add_vertex(points[index])
	surface.generate_normals()
	surface.index()
	return surface.commit()
