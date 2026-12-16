extends Node3D

## Values are shared with Coat.gdshader.
enum Part { HEAD, BODY, EAR, PAW, NOSE, TAIL, THIGH, FORELEG, UPPER_LEG, TONGUE }
const Motion := preload("ShibaMotion.gd")
const Profile := Motion.Profile
const Member := Profile.Member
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
const NOSE_SIZE := Vector3(0.126, 0.086, 0.081)
const EAR_X := 0.626
const EAR_Y := 0.674
const EAR_Z := -0.04

var rig := Node3D.new()
var ground := MeshInstance3D.new()
var chest: MeshInstance3D
var ears: Array[MeshInstance3D] = []
var head := Node3D.new()
var muzzle: MeshInstance3D
var nose: MeshInstance3D
var tongue: MeshInstance3D
var tail := Tail.new()
var paws: Array[MeshInstance3D] = []
var upper_legs: Array[MeshInstance3D] = []
var lower_legs: Array[MeshInstance3D] = []
var materials: Dictionary[int, ShaderMaterial] = {}
var coats: Array[ShaderMaterial] = []
var profile: Profile
var meshes: Dictionary[int, Mesh] = {}
var support_points: Dictionary[Mesh, PackedVector3Array] = {}
var outline := ShaderMaterial.new()
var shadow := ShaderMaterial.new()
var contacts := PackedVector3Array()
var idle := Idle.new()
var behavior := preload("ShibaBehavior.gd").new()
var dynamics := preload("ShibaDynamics.gd").new()
var seated := Motion.Pose.new()
var face := Expressions.Face.new()
var glow := Vector3.ZERO


## The companion uses the same projection, outlines and transparent
## ground as the lead. Its render target can be much smaller.
func mount(stage: SubViewport, camera: Camera3D, screen: TextureRect) -> void:
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture = stage.get_texture()
	var sticker := ShaderMaterial.new()
	sticker.shader = preload("Sticker.gdshader")
	screen.material = sticker
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.74
	stage.add_child(camera)
	camera.position = Vector3(0, 2.6, 8)
	camera.look_at(Vector3(0, 1.36, 0))
	stage.add_child(self)
	rotation.y = Motion.VIEW_YAW
	pass


func set_glow(light: Vector3) -> void:
	if glow == light:
		return
	glow = light
	for coat in coats:
		coat.set_shader_parameter("visitor_light", glow)
	pass


func apply_light(night: float, sunset: float, light_theme: bool) -> void:
	var tint := Vector2(night, sunset)
	for coat in coats:
		coat.set_shader_parameter("daylight", tint)
	shadow.set_shader_parameter("light_theme", light_theme)
	pass


## Body meshes are immutable. A second dog can reuse the sculpt and
## skin weights, with its own skeleton, materials and contact shadows.
func _init(appearance: Profile = Profile.new(), geometry: Dictionary[int, Mesh] = {}) -> void:
	meshes = geometry
	outline.shader = INK
	# Orbit with the actor, but stay on the floor as the rig leaps or rolls.
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.5, 3.5)
	shadow.shader = preload("Shadow.gdshader")
	ground.mesh = plane
	ground.material_override = shadow
	# Allow for the ink and sticker extending below the actual sole.
	ground.position.y = -0.075
	add_child(ground)
	contacts.resize(Motion.PAWS)
	add_child(rig)
	rig.add_child(head)
	rig.add_child(tail)
	chest = part(rig, Part.BODY, Vector3.ZERO, Vector3.ONE)
	muzzle = part(head, Part.HEAD, Vector3.ZERO, Vector3(1.0, 0.81, 0.8))
	nose = part(head, Part.NOSE, Vector3.ZERO, NOSE_SIZE)
	tongue = part(head, Part.TONGUE, Vector3.ZERO, Vector3.ONE)
	var plume := part(tail, Part.TAIL, Vector3.ZERO, Vector3.ONE)
	plume.skeleton = ^".."
	plume.skin = tail.create_skin_from_rest_transforms()
	for i in 2:
		ears.append(part(head, Part.EAR, Vector3.ZERO, Vector3.ONE))
	for i in Motion.PAWS:
		upper_legs.append(part(rig, Part.UPPER_LEG if i < 2 else Part.THIGH, Vector3.ZERO, Vector3.ONE))
		lower_legs.append(part(rig, Part.FORELEG, Vector3.ZERO, Vector3.ONE))
		paws.append(part(rig, Part.PAW, Vector3.ZERO, Vector3.ONE))
	apply_profile(appearance)
	pose(0.0, 0.0)
	pass


func apply_profile(appearance: Profile) -> void:
	profile = appearance
	for coat in coats:
		profile.apply_coat(coat)
	for ear in ears:
		ear.scale = profile.ears
	tail.scale = Vector3.ONE*profile.tail_scale
	pass


## Keep the preview orbit independent of the animated spine and roll pivot.
func pose(time: float, smug: float, motion: Motion.Pose = null, delta: float = 0.0) -> void:
	if motion == null:
		seated.rest_tail(time)
	var p := idle.compose(seated if motion == null else motion, smug)
	dynamics.advance(p, delta)
	var turn := Basis(Vector3.UP, p.yaw)
	var roll := Basis(Vector3.BACK, p.roll)
	var pivot := Vector3.UP*p.roll_pivot
	var folded := smoothstep(0.08, 0.68, 0.5 - 0.5*cos(p.roll))
	rig.transform = Transform3D(turn*roll, pivot + Vector3.UP*p.lift - turn*roll*pivot)
	# The chin follows the ribs a little late. Slow the exhale and vary
	# the depth of successive breaths without moving the seated base.
	var phase := time*2.38*profile.breathing + 0.36*sin(time*0.91) + 0.19*sin(time*0.43)
	var breath := sin(phase + 0.19*sin(phase))*(0.86 + 0.14*cos(time*0.71))
	var sit := 1.0 - p.stand
	var seated_size := Vector3(CHEST_WIDTH + 0.022*breath, CHEST_RADIUS_Y + 0.028*breath, CHEST_DEPTH + 0.014*breath)
	var standing_size := Vector3(0.59, 0.55, 0.91).lerp(Vector3(0.62, 0.43, 0.94), p.down)
	chest.scale = seated_size.lerp(standing_size, p.stand)*profile.build
	# Compress the rib cage around the seated base. Keep the head, paws
	# and leg solver in world units, even at maximum landing compression.
	chest.scale *= Vector3(1.0 + 0.055*p.compression, 1.0 - 0.09*p.compression, 1.0 + 0.04*p.compression)
	chest.position = Vector3(0, CHEST_HEIGHT + 0.028*breath, -0.12).lerp(Vector3(0, 0.94, -0.12), p.stand)
	chest.position.y -= 0.09*p.compression*seated_size.y*sit
	chest.position += p.body - Vector3.UP*(0.5 - 0.12*sit)*p.down
	if profile.member == Member.PUPPY:
		# Shorten the reach from the shoulders, never move a planted foot.
		chest.position.y -= 0.04*sit + 0.123*(p.stand-p.down) + 0.024*p.down
	chest.rotation = p.tilt
	for i in Motion.PAWS:
		solve_leg(i, p)
		dynamics.press_pad(paws[i], i, p)
		paws[i].scale *= Vector3(profile.leg_width, 1.0, profile.leg_width)
	head.position = Vector3(0, HEAD_HEIGHT + sin(phase-0.32)*0.018, 0.31).lerp(Vector3(0, 1.48, 0.52), p.stand)
	head.position += p.head + Vector3(0.0, -0.34*p.down - 0.23*p.asleep, 0.085*p.down)
	if profile.member == Member.PUPPY:
		# Give back the room under the chin on a deep bow. The nose
		# and the letter's bite point still meet at the usual height.
		head.position.y -= 0.13*smoothstep(1.03, 1.42, head.position.y)

	var tilt := -0.13*smug + sin(time*1.6)*0.023*sit
	head.rotation = Vector3(-0.11, 0.23, tilt) + p.look
	var soft := dynamics.squash
	muzzle.scale = Vector3(1.0 + 0.67*soft, 0.81*(1.0-soft), 0.8*(1.0+0.27*soft))
	muzzle.scale *= Vector3(profile.cheeks.x, profile.cheeks.y, 1.0)
	# Compress the stroked side while the opposite cheek stays in place.
	muzzle.position.x = -p.cheek
	muzzle.scale.x -= absf(p.cheek)
	nose.position = Vector3(0, -0.14*(1.0-soft) + 0.018*p.sniff, 0.996 + soft*0.22 - 0.012*p.sniff)
	nose.scale = NOSE_SIZE*Vector3(1.0+0.14*p.sniff, 1.0-0.11*p.sniff, 1.0-0.19*p.sniff)
	if idle.rub > 0.0:
		rub_cheek(idle.rub, idle.stroke)
	if behavior.scratch > 0.0:
		scratch_cheek(behavior.scratch, behavior.kick)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var perk := idle.ears[i]
		var droop := p.ears + side*p.ear_bias
		ears[i].rotation = Vector3(-0.4*droop, 0, -(profile.ear_tilt + droop + 0.48*perk)*side)
		ears[i].rotation += Vector3(0.74*dynamics.lag.x - 0.23*side*dynamics.lag.z, 0.39*dynamics.lag.z, 0.72*dynamics.lag.y - 0.62*side*dynamics.lag.x)
		ears[i].position = Vector3((EAR_X + 0.196*droop + 0.094*perk)*side, EAR_Y - 0.115*droop - 0.055*perk, EAR_Z)
		if folded > 0.0:
			ears[i].rotation = ears[i].rotation.lerp(Vector3(-1.17, 0.0, -0.73*side), folded)
			ears[i].position = ears[i].position.lerp(Vector3(0.64*side, 0.6, -0.025), folded)
	if absf(p.roll) > 0.0001:
		rig.position += turn*Vector3.LEFT*(0.18*sin(p.roll))
		ground_roll()
	pose_tail(time, smug, p, delta)
	pose_tongue(p.lick, p)
	update_shadow(p.lift)
	face.mix_from(p.face, Expressions.presets[Expressions.Emotion.SMUG], smug*(1.0 - clampf(p.shut, 0.0, 1.0)))
	face.eye_size *= profile.eye_scale
	var coat := materials[Part.HEAD]
	face.apply(coat)
	coat.set_shader_parameter("glance", p.glance)
	coat.set_shader_parameter("speech", p.speech*(1.0 - face.smug))
	coat.set_shader_parameter("grip", p.grip)
	coat.set_shader_parameter("pant", p.pant*(1.0-face.smug))
	coat.set_shader_parameter("blink", clampf(maxf(idle.blink, p.shut), 0.0, 1.0))
	coat.set_shader_parameter("sleeping", p.asleep)
	pass


## The low point of each ellipsoid follows its orientation, including the
## pad tipping onto its toes. No mesh readback is needed for the soft shadow.
static func contact_point(piece: Transform3D) -> Vector3:
	return piece * -piece.basis.transposed().y.normalized()


func update_shadow(lift: float) -> void:
	var skull := head.transform*muzzle.transform
	materials[Part.BODY].set_shader_parameter("body_to_head", skull.affine_inverse()*chest.transform)
	materials[Part.BODY].set_shader_parameter("left_arm", lower_legs[0].transform.affine_inverse()*chest.transform)
	materials[Part.BODY].set_shader_parameter("right_arm", lower_legs[1].transform.affine_inverse()*chest.transform)
	var root := global_transform if is_inside_tree() else transform
	materials[Part.FORELEG].set_shader_parameter("world_to_head", (root*rig.transform*skull).affine_inverse())
	for i in Motion.PAWS:
		contacts[i] = contact_point(rig.transform*paws[i].transform)
	shadow.set_shader_parameter("pads", contacts)
	shadow.set_shader_parameter("belly", contact_point(rig.transform*chest.transform))
	shadow.set_shader_parameter("chin", contact_point(rig.transform*skull))
	shadow.set_shader_parameter("airborne", clampf(lift/Motion.JUMP_HEIGHT, 0.0, 1.0))
	pass


## Anchor the narrow end inside the rump. Offsets use the torso's local
## coordinates so the tail follows the arch of the back through a dig.
func pose_tail(time: float, smug: float, p: Motion.Pose, delta: float) -> void:
	var dock := Vector3(0.38, -0.10, -0.875).lerp(Vector3(0.0, 0.425, -0.72), p.stand)
	tail.position = chest.transform*(dock + p.tail_offset)
	var wag := time*4.6*profile.wag_rate + 0.86*sin(time*1.24) + 0.55*p.wag*sin(time*5.2)
	var burst := smoothstep(-0.68, 0.88, sin(time*2.13 + sin(time*0.95)))
	var energy := (0.12 + 0.72*burst + 0.88*p.wag + 0.34*smug)*(1.0 - 0.84*p.worry)
	energy *= (1.0 - 0.60*p.down)*(1.0 - 0.94*p.asleep)
	var swing := 0.16*sin(wag)*energy
	var bounce := lerpf(0.138, 0.068, p.stand)*cos(wag-0.6)*energy
	tail.rotation = Vector3(0.0, 0.24 + swing, -0.105 + bounce + 0.12*smug) + p.tail
	var chin := Vector3.ZERO
	if p.tail_wrap != 0.0:
		# Curve forward along the near flank. A tipped rib cage must
		# not tip the resting tuft through the floor or across the eyes.
		var wrap_weight := absf(p.tail_wrap)
		var side := signf(p.tail_wrap)
		var hip := Vector3(0.31*side, chest.position.y + 0.118, -0.56)
		var under_nose := head.transform*nose.position + Vector3(0.16*side, -0.26, -0.04)
		chin = (under_nose-hip).rotated(Vector3.UP, PI*0.5)/profile.tail_scale
		tail.position = tail.position.lerp(hip, wrap_weight)
		tail.rotation = tail.rotation.lerp(Vector3(0.0, -PI*0.5, 0.0), wrap_weight)
	tail.follow_turn(p.yaw + tail.rotation.y, delta)
	tail.bend(p.tail_open, p.tail_drop, wag, energy, p.tail_wrap, chin)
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
	var muzzle_transform := head.transform * muzzle.transform
	var low := minf(bottom(up, muzzle_transform, muzzle.mesh), bottom(up, chest.transform, chest.mesh))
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


## Resolve the pad once. The wrist, knee and contact shadow all need the
## same endpoint, including a step taken halfway between two postures.
static func paw_target(i: int, p: Motion.Pose, side: float) -> Vector3:
	var upright := Motion.standing_paw(i)
	var seated_paw := Motion.seated_paw(i)
	if p.down <= 0.0:
		return seated_paw.lerp(upright, p.stand) + p.paws[i]
	var front := i < 2
	var prone := Vector3(0.42*side, Motion.FRONT_PAD, 1.17) if front else Vector3(0.49*side, Motion.REAR_PAD, -0.31)
	# Lying down from a sit must not send a hind paw back through its
	# standing position. Finish planting one pair before folding the other.
	var rise := (p.stand-p.down)/(1.0-p.down) if p.down < 1.0 else 0.0
	var phase := acos(1.0 - 2.0*p.down)/PI
	var offset := (0.0 if front else 0.5) + 0.04*(i % 2)
	var reach := smoothstep(offset, offset + 0.46, phase)
	var foot := seated_paw.lerp(upright, rise).lerp(prone, reach)
	foot.y += (0.33 if front else 0.215)*reach*(1.0 - reach)
	return foot + p.paws[i]


## Solve a pair of equal-length links in the sagittal plane. The elbows
## point back, the knees forward. A short overlap hides the joint seam.
func solve_leg(i: int, p: Motion.Pose) -> void:
	var side := -1.0 if i % 2 == 0 else 1.0
	var front := i < 2
	var foot := paw_target(i, p, side)
	paws[i].position = foot
	paws[i].rotation = Vector3(p.toes[i], side*0.16*p.down, 0.0)
	var joint := Vector3(0.33*side, 0.015, 0.5) if front else Vector3(0.35*side, 0.0, -0.54)
	var posture := Basis.from_euler(p.tilt)
	var anchor := chest.position + posture*joint
	var span := foot - anchor
	var bend := Vector3(0.0, span.z, -span.y).normalized()
	var length := 0.455 if front else 0.47
	if profile.member == Member.PUPPY:
		length -= 0.054
	# A hard square-root cutoff snaps the knee straight near full reach.
	var flex := length*length - 0.25*span.length_squared()
	var depth := sqrt(flex) if flex >= 0.04 else 0.2*exp((flex - 0.04)/0.08)
	var knee := anchor.lerp(foot, 0.5) + bend*(depth*(-1.0 if front else 1.0))
	if front and p.down > 0.0:
		knee.y = maxf(knee.y, 0.222)
	var upper := upper_legs[i]
	var lower := lower_legs[i]
	if front:
		# Loaded forelegs reach from just under the cheeks to the planted
		# wrist. Only expose the elbow as the dog breaks into a stride.
		var shoulder := chest.position + posture*Vector3(0.37*side, lerpf(0.126, -0.042, p.stand), 0.45)
		var wrist := foot + Vector3(-0.014*side, 0.051, -0.044)
		upper.visible = p.stride > 0.001
		if upper.visible:
			link(upper, anchor, knee, 0.19, p.stride, anchor, Vector3.ONE*0.11)
		var elbow := shoulder.lerp(knee, p.stride)
		var end := wrist.lerp(foot.lerp(knee, 0.105), p.stride)
		link(lower, elbow, end, lerpf(0.19, 0.164, p.stride)*profile.leg_width)
		var raised := maxf(p.wave if i == 1 else 0.0, p.offer[i])
		if raised > 0.0:
			offer_paw(i, p, raised, side)
	else:
		# The trailing leg stays extended until that paw comes forward.
		var thigh := Vector3(0.485*side, 0.39, -0.195)
		var support := lerpf(p.stand, 1.0, smoothstep(0.0, 0.38, -p.paws[i].z))
		link(upper, anchor, knee, 0.26, support, thigh, Vector3(0.32, 0.39, 0.456))
		lower.visible = p.stand > 0.001
		if lower.visible:
			var hock := (thigh + Vector3(0, -0.092, 0)).lerp(knee, support)
			link(lower, hock, foot.lerp(hock, 0.105), lerpf(0.101, 0.164, support)*profile.leg_width)
		var coat := upper.material_override as ShaderMaterial
		coat.set_shader_parameter("thigh_to_body", chest.transform.affine_inverse()*upper.transform)
		coat.set_shader_parameter("seated", 1.0 - support)
	if lower.visible and profile.leg_width > 1.0:
		# A thick wrist can reach the ground before the pad when folded.
		# Lift only the overlap inside the paw, leaving its sole fixed.
		var clearance := lower.position.y - lower.basis.transposed().y.length()
		lower.position.y += maxf(0.0, 0.026-clearance)
	pass


## The seated foreleg is a single tapered piece. Turn the pink pads
## toward the viewer and keep the wrist behind them as the paw lifts.
func offer_paw(i: int, p: Motion.Pose, weight: float, side: float) -> void:
	var paw := paws[i]
	var arc := sin(PI*weight)
	paw.position += Vector3(0.56*side, 0.42, 0.29)*weight + Vector3(0, 0.03, 0.16)*arc
	paw.position += Vector3(0.10, 0.15, 0.065)*p.offer[i]
	paw.rotation = paw.rotation.lerp(Vector3(-1.39, 0.67, -0.22*side), weight)
	if i == 1:
		paw.rotate_object_local(Vector3.UP, p.wave_turn)
	var shoulder := Vector3(0.26*side, 0.78, 0.41)
	var wrist := paw.position + Vector3(-0.11*weight*side, 0.07, -0.09-0.12*weight)
	reach_paw(lower_legs[i], shoulder, wrist, weight)
	pass


## Keep the pad against the cheek in head space. Roll the toes upward
## as the paw sweeps out past the muzzle, then stroke along its surface.
func rub_cheek(weight: float, stroke: float) -> void:
	var paw := paws[1]
	var normal := Vector3(0.64, -0.42, 0.67).normalized()
	var toes := Vector3.UP.slide(normal).normalized()
	var contact := Vector3(0.735, -0.324, 0.507) + 0.106*stroke*toes
	contact *= Vector3(profile.cheeks.x, profile.cheeks.y, 1.0)
	var goal := head.transform*(contact + 0.126*profile.leg_width*normal)
	paw.position = paw.position.lerp(goal, weight) + Vector3(0.17, 0.052, 0.30)*sin(PI*weight)
	var pad := head.basis*Basis(normal.cross(toes), normal, toes)
	paw.quaternion = paw.quaternion.slerp(pad.get_rotation_quaternion(), weight)
	var wrist := paw.position - 0.17*pad.z
	reach_paw(lower_legs[1], Vector3(0.245, 0.54, 0.53), wrist, weight)
	pass


## The near hind foot swings outside the seated knee, then oscillates
## along the cheek just under the ear. Keep the hock joined to the thigh.
func scratch_cheek(weight: float, beat: float) -> void:
	var paw := paws[3]
	var goal := head.transform*Vector3(1.003*profile.cheeks.x, 0.19 + 0.088*beat, 0.07)
	paw.position = paw.position.lerp(goal, weight) + Vector3(0.32, 0.13, 0.08)*sin(PI*weight)
	paw.quaternion = paw.quaternion.slerp(Quaternion.from_euler(Vector3(-1.04, -0.11, -0.60)), weight)
	var hip := Vector3(0.44, 0.48, -0.31)
	var knee := Vector3(0.61, 0.43, 0.04).lerp(Vector3(0.88, 0.80, -0.08), weight)
	link(upper_legs[3], hip, knee, 0.26, weight, upper_legs[3].position, upper_legs[3].scale)
	lower_legs[3].visible = true
	link(lower_legs[3], knee, paw.position, 0.157)
	pass


func reach_paw(leg: MeshInstance3D, shoulder: Vector3, wrist: Vector3, weight: float) -> void:
	var arm := wrist - shoulder
	leg.position = leg.position.lerp((shoulder + wrist)*0.5, weight)
	leg.quaternion = leg.quaternion.slerp(Quaternion(Vector3.DOWN, arm.normalized()), weight)
	leg.scale.y = lerpf(leg.scale.y, 0.5*arm.length() + 0.10, weight)
	pass


func link(piece: MeshInstance3D, start: Vector3, end: Vector3, radius: float, weight: float = 1.0, origin: Vector3 = Vector3.ZERO, size: Vector3 = Vector3.ONE) -> void:
	var delta := start - end
	piece.position = origin.lerp(start.lerp(end, 0.5), weight)
	piece.quaternion = Quaternion.IDENTITY.slerp(Quaternion(Vector3.UP, delta.normalized()), weight)
	piece.scale = size.lerp(Vector3(radius, delta.length()*0.5 + radius*0.7, radius*1.06), weight)
	pass


func part(parent: Node3D, kind: Part, pos: Vector3, radii: Vector3) -> MeshInstance3D:
	# Each hip supplies its own transform to the coat shader.
	var separate_coat := kind == Part.THIGH and materials.has(kind)
	if not meshes.has(kind):
		meshes[kind] = tail.build_mesh() if kind == Part.TAIL else sculpt(kind)
	if not materials.has(kind):
		var coat := ShaderMaterial.new()
		coat.shader = COAT
		coat.set_shader_parameter("part", kind)
		if kind in [Part.HEAD, Part.EAR, Part.FORELEG, Part.THIGH, Part.TAIL, Part.TONGUE]:
			var detail_ink := outline.duplicate() as ShaderMaterial
			detail_ink.set_shader_parameter(Part.keys()[kind].to_lower(), true)
			coat.next_pass = detail_ink
		elif kind != Part.NOSE:
			coat.next_pass = outline
		materials[kind] = coat
		coats.append(coat)
	var piece := MeshInstance3D.new()
	piece.mesh = meshes[kind]
	var material := materials[kind]
	if separate_coat:
		material = material.duplicate() as ShaderMaterial
		coats.append(material)
	piece.material_override = material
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
	ball.rings = 64 if kind == Part.HEAD else 16
	if kind == Part.EAR:
		ball.radial_segments = 40
		ball.rings = 28
	if kind == Part.THIGH:
		return ball
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		var p := points[i]
		match kind:
			Part.HEAD:
				var cheek := smoothstep(0.65, 0.96, absf(p.x))*smoothstep(-0.74, -0.10, p.z)
				p.x *= 1.0 - 0.17*p.y + 0.055*exp(-18.0*pow(p.y+0.24, 2))
				var tufts := 0.033*exp(-107.0*pow(p.y+0.074, 2)) + 0.042*exp(-106.0*pow(p.y+0.316, 2))
				p.x += signf(p.x)*cheek*tufts
				p.z += maxf(p.z, 0.0)*0.305*exp(-9.2*Vector2(p.x, p.y+0.23).length_squared())
			Part.EAR:
				# Hollow the front while keeping a full, rounded outer rim.
				var hollow := 1.0 - smoothstep(0.08, 0.62, absf(p.x) + 0.42*absf(p.y-0.12))
				p.z -= 0.36*maxf(p.z, 0.0)*hollow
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
