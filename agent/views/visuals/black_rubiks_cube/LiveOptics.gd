extends RefCounted

## The production camera follows the mechanism's stroke, including speed
## changes during tool calls. Shift the film gate to track a part without
## changing the eye position or the reflections on the glass.
const Gearbox := preload("res://agent/views/visuals/black_rubiks_cube/Gearbox.gd")
const HALF_SHELL := 1.53
const DIAL_TURN := 3
const BEARING_TURN := 8

var automatic := true
var zoom := 1.0
var aim := Vector2.ZERO
var focus_distance := 0.0
var close_weight := 0.0
var return_weight := 0.0
var follow_return := true
var release := 0.0
var held := Vector4.ZERO
var gate: ColorRect
var mask := ShaderMaterial.new()
var dials: Array[MeshInstance3D] = []
var lock_batches: Array[MultiMesh] = []
var lens: MeshInstance3D
var glass := ShaderMaterial.new()
var previous_eye := Transform3D.IDENTITY
var previous_gate := Vector3.ZERO
var last_clearance := 0.0
var last_angle := 0.0
var last_turn := 0.0
var last_pitch := Vector2.ONE
var last_stay := Vector2.ZERO
var last_shield := Vector2.ZERO
var last_axial := Vector2(0.0, 1.0)
var last_rod := Vector4.ZERO
var last_pump := Vector3.ZERO
var last_knees := Vector4.ZERO
var last_axles := Vector4.ZERO
var last_guides := Vector4.ZERO
var last_way := Vector2.ZERO
var last_crank := 0.0


func mount(viewport: SubViewport) -> void:
	const Parts := Gearbox.Parts
	glass.shader = preload("res://agent/views/visuals/black_rubiks_cube/LiveLens.gdshader")
	glass.render_priority = -10
	glass.set_shader_parameter("wheel_centers", Vector2(Parts.AXLE, Parts.AUX_AXIS))
	glass.set_shader_parameter("gear_ratios", Vector2.ONE * Parts.DRIVE / Vector2(Parts.CRANK, Parts.IDLER))
	glass.set_shader_parameter("spring_seat", Parts.SEAT)
	glass.set_shader_parameter("guard", Vector3(Parts.THROAT, Parts.FRONT_GUARD, Parts.SHIM))
	var plane := QuadMesh.new()
	plane.size = Vector2.ONE * 2.0
	plane.material = glass
	lens = MeshInstance3D.new()
	lens.name = "LiveLens"
	lens.mesh = plane
	lens.extra_cull_margin = 26.0
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lens.visible = false
	viewport.add_child(lens)
	gate = ColorRect.new()
	gate.name = "FilmGate"
	gate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.shader = preload("res://agent/views/visuals/black_rubiks_cube/FilmGate.gdshader")
	gate.material = mask
	gate.visible = false
	viewport.add_child(gate)
	gate.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func set_automatic(enabled: bool) -> void:
	automatic = enabled
	for dial: MeshInstance3D in dials:
		dial.visible = true
	for batch: MultiMesh in lock_batches:
		batch.visible_instance_count = -1
	gate.visible = false
	lens.visible = false
	previous_gate = Vector3.ZERO
	last_axles = Vector4.ZERO
	glass.set_shader_parameter("folding", false)
	release = 0.0
	zoom = 1.0
	aim = Vector2.ZERO
	pass


## Analytic support of the three slabs along a view plane. This includes
## projecting bezels and independently extended counter-rotating shoulders.
static func support(effect: BlackRubiksCube, local: Vector3) -> float:
	if effect.gearbox.visible:
		var pitch := effect.gearbox.pitch
		return local.abs().dot(Vector3(pitch.x + 0.54, pitch.y + 0.54, HALF_SHELL + effect.gearbox.extension))
	if not effect.turn_active:
		return local.abs().dot(Vector3.ONE) * HALF_SHELL
	var axis := Vector3(effect.turn_axis)
	var extent := Vector3.ONE * HALF_SHELL - axis
	var limit := 0.0
	for i: int in range(-1, 2):
		var direction := local
		var offset := float(i)
		if i == effect.turn_layer:
			direction = effect.turn_pivot.basis.transposed() * local
			offset *= 1.0 + effect.clearance
		elif i != 0 and not effect.counter_cubies.is_empty():
			direction = effect.counter_pivot.basis.transposed() * local
			offset *= 1.0 + effect.clearance
		elif effect.turn_layer == 0:
			offset *= 1.0 + effect.clearance
		limit = maxf(limit, direction.abs().dot(extent) + local.dot(axis) * offset)
	return limit


## Round the transition into a framing constraint to avoid a sudden stop
## as a corner passes the edge of the gate.
static func distance_for(effect: BlackRubiksCube) -> float:
	var cube := effect.cube
	var slope := 0.916 * tan(deg_to_rad(effect.camera.fov * 0.5))
	var distance := 9.74 - 0.26 * sin(effect.drift_time * 0.63)
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN]:
		var normal := side / slope + Vector3.BACK
		var required := support(effect, cube.basis.transposed() * normal) + cube.position.dot(normal)
		var blend := maxf(0.0, 0.76 - absf(distance - required))
		distance = maxf(distance, required) + blend * blend / 3.04
	return distance


func release_camera() -> void:
	follow_return = false
	if focus_distance <= 0.0:
		return
	held = Vector4(aim.x, aim.y, zoom, focus_distance)
	release = 1.0
	pass


static func detail_turn(index: int) -> bool:
	var shot := index % BlackRubiksCube.TURN_SEQUENCE
	return shot == DIAL_TURN or shot == BEARING_TURN


## Keep oblique pointer poses from putting the dial edge-on or hiding
## the rollers behind a corner. The user can still turn the assembly.
func align_mount(effect: BlackRubiksCube) -> void:
	close_weight = 0.0
	return_weight = 0.0
	if not effect.turn_active and not follow_return and effect.assembly_time >= Gearbox.DURATION:
		effect.cube.rotation = effect.cube.rotation.lerp(effect.park_pose, smoothstep(0.0, 1.0, release))
		return
	if follow_return and not effect.turn_active and effect.assembly_time > 4.5:
		var phase := effect.assembly_time
		var dwell := 1.0 - effect.turn_cooldown / effect.TURN_PAUSE
		var target := effect.cube.rotation
		match effect.turn_index % effect.REVEAL_SEQUENCE:
			effect.DOCK_TURN:
				return_weight = Gearbox.stroke_fraction(6.39, 7.98, phase)
				if phase >= Gearbox.DURATION:
					return_weight *= 1.0 - Gearbox.stroke_fraction(0.28, 1.0, dwell)
				target = Vector3(0.285, 0.64, -0.14)
			effect.STAY_TURN:
				# Let the hinge do the initial pan. Ease off the moving
				# carriage only after its vertical travel has crested.
				return_weight = Gearbox.stroke_fraction(4.51, 6.52, phase) * (1.0 - smoothstep(7.34, Gearbox.DURATION, phase))
				target = Vector3(-0.086 + 0.21 * smoothstep(6.6, 7.76, phase), -0.17, 0.095)
		effect.cube.rotation = effect.cube.rotation.lerp(target, 0.72 * return_weight)
	if effect.inspecting_lock():
		var t := 1.0 - effect.turn_cooldown / effect.TURN_PAUSE
		close_weight = smoothstep(0.0, 0.357, minf(t, 1.0 - t))
		var target := Vector3(0.39 - 0.48 * t, 0.83 - 0.77 * t, -0.45 + 0.66 * t)
		var weight := 0.86 * smoothstep(0.0, 0.43, minf(t, 1.0 - t))
		effect.cube.rotation = effect.cube.rotation.lerp(target, weight)
		return
	if not detail_turn(effect.turn_index):
		return
	if not effect.turn_active:
		if effect.turn_index % effect.TURN_SEQUENCE == BEARING_TURN:
			close_weight = smoothstep(0.01, 0.98, effect.turn_cooldown / effect.TURN_PAUSE)
			effect.cube.rotation = effect.cube.rotation.lerp(Vector3(0.678, -0.027, -0.28), 0.92 * close_weight)
		return
	# The turn can finish under braking with the bearing still square to
	# the lens. Release that tilt over the whole deceleration, even if a
	# new session takes over. Never pursue a later shot after a stop.
	var parking := effect.park_time >= 0.0
	var t := (effect.park_start if parking else effect.turn_elapsed) / effect.TURN_DURATION
	var tracking := 1.0 - smoothstep(0.0, effect.PARK_TIME, effect.park_time)
	close_weight = tracking * smoothstep(0.0, 0.41, minf(t, 1.0 - t))
	var angle := effect.cube.rotation
	var target := Vector3(0.37 - 0.29 * t, 0.49 - 0.40 * t, -0.24 + 0.39 * t)
	var weight := tracking * smoothstep(0.0, 0.465, t)
	if effect.turn_index % effect.TURN_SEQUENCE == BEARING_TURN:
		close_weight = tracking * smoothstep(0.0, 0.41, t)
		var approach := smoothstep(0.555, 0.897, t)
		# Cross the bearing axis during the shot. Look under the moving
		# race first, then square up to the teeth for the handoff.
		var cant := -0.212 + 0.319 * smoothstep(0.302, 0.645, t)
		cant = lerpf(cant, -0.027, smoothstep(0.645, 0.897, t))
		target = Vector3(lerpf(0.68 - 0.59 * t, 0.678, approach), cant, 0.42 - 0.70 * t)
		effect.cube.rotation = angle.lerp(target, 0.92 * weight)
		return
	effect.cube.rotation = angle.lerp(target, 0.70 * tracking * smoothstep(0.0, 0.465, minf(t, 1.0 - t)))
	pass


## On successive reveals the view follows the crank, the crosshead and
## the main chuck. Each target is derived from the working linkage.
func drive_subject(effect: BlackRubiksCube) -> Vector3:
	var box := effect.gearbox
	var cycle := floori(effect.turn_index / 6.0)
	var bank := cycle % 2
	var pin := box.journals[bank].position
	var bearing := Vector3(box.cranks[bank].position.x, 0.0, pin.z)
	var t := effect.assembly_time
	var subject := bearing.lerp(pin, 0.28)
	match cycle % 3:
		0:
			subject.x *= 0.86
			subject.y += 0.32 - 0.63 * smoothstep(2.8, 5.1, t)
		1:
			var slot := bank * 2 + 1
			var wrist := box.pistons[slot].position
			subject = subject.lerp(wrist, 0.67 + 0.30 * smoothstep(2.3, 4.52, t))
			subject.z += 0.12
			# Pull focus through the retracting guard to the knee just
			# before it straightens, then pick up the working piston.
			var guard := Vector3(bearing.x * 0.94, 0.48, Gearbox.Parts.FRONT_GUARD)
			var joint := bearing.lerp(box.toggles[slot].position, 0.81)
			subject = guard.lerp(joint, box.guard_opening).lerp(subject, smoothstep(1.54, 2.78, t))
		2:
			var wheel := box.idlers[1].position
			subject = Vector3(0.0, 0.0, 0.72).lerp(wheel, smoothstep(2.4, 5.3, t) * 0.74)
	return subject


func frame(effect: BlackRubiksCube, step: float) -> void:
	if not automatic:
		return
	var camera := effect.camera
	if camera.is_inside_tree():
		# The tallest dial step at r=0.303 stands 0.045 above a flat
		# half-width of 0.415. At a rear slope below 2:1 even the crown
		# projects inside the body. Keep grazing views and their flutes.
		for dial: MeshInstance3D in dials:
			var eye := dial.to_local(camera.global_position)
			dial.visible = -eye.z < 0.5 * maxf(absf(eye.x), absf(eye.y))
	var box := effect.gearbox
	var t := effect.assembly_time
	var point := Vector3(0.0, 0.0, 1.65)
	var power := 1.0
	if box.visible:
		var stage := effect.cube.transform * box.stage.transform
		var wide := Vector3(0.0, 0.0, (stage * Vector3(0.0, 0.0, 0.64)).z)
		close_weight = smoothstep(1.68, 3.67, minf(t, Gearbox.DURATION - t))
		if effect.turn_index % effect.REVEAL_SEQUENCE == effect.STAY_TURN and t < 3.67:
			close_weight = 0.79 * Gearbox.stroke_fraction(0.38, 1.62, t) + 0.21 * close_weight
		point = point.lerp(wide.lerp(stage * drive_subject(effect), close_weight), box.spread)
		power = 3.26 if floori(effect.turn_index / 6.0) % 3 == 2 else 4.18
	elif effect.inspecting_lock():
		# The keeper is on the front hub and the tongue on its left-hand
		# neighbour. Its physical seat is invariant under permutations.
		var glide := 1.0 - effect.turn_cooldown / effect.TURN_PAUSE
		var keeper := Vector3(-0.64 + 0.11 * glide, 0.21 - 0.42 * glide, 1.513)
		point = point.lerp(effect.cube.transform * keeper, close_weight)
		power = 6.24
	elif effect.turn_active and effect.turn_index % effect.TURN_SEQUENCE == DIAL_TURN:
		# The dial belongs to the front slab, which moves out during both
		# middle turns and positive end turns.
		var z := 1.515 + (effect.clearance if effect.turn_layer >= 0 else 0.0)
		var hub := effect.cube.transform * Vector3(0.0, 0.0, z)
		point = point.lerp(hub, close_weight)
		power = 4.08
	elif effect.turn_index % effect.TURN_SEQUENCE == BEARING_TURN:
		var radial := effect.cube.basis.transposed() * Vector3.BACK
		radial.x = 0.0
		var race := radial.normalized() * Gearbox.Parts.RACE
		race.x = -0.5 * (1.0 + effect.clearance)
		# Follow a roller to the registering fork on the near corner.
		# Stay on both halves until the actual dwell starts.
		var seat := Gearbox.Parts.DOG_RADIUS * sqrt(0.5)
		var corner := Vector3(race.x, seat, seat)
		var index := smoothstep(0.544, 0.869, effect.turn_elapsed / effect.TURN_DURATION)
		point = point.lerp(effect.cube.transform * race.lerp(corner, index), close_weight)
		power = lerpf(4.76, 6.31, index)
	zoom = pow(power, close_weight)
	if return_weight > 0.0:
		var stay := effect.turn_index % effect.REVEAL_SEQUENCE == effect.STAY_TURN
		var seat := Vector3(-0.545 * box.pitch.x, -0.043, 1.515 + 0.55 * box.extension)
		var subject := box.brace_center - Vector3.UP * 0.287 if stay else seat
		point = point.lerp(effect.cube.transform * subject, return_weight)
		zoom = exp(lerpf(log(zoom), log(3.71 if stay else 2.93), return_weight))
		close_weight = lerpf(close_weight, 1.0, return_weight)
	if effect.finishing or effect.park_time >= 0.0:
		zoom = 1.0
		point = Vector3(0.0, 0.0, 1.65)
	focus_distance = camera.position.z - point.z
	aim = Vector2(point.x, point.y) * camera.near / focus_distance
	if release > 0.0:
		release = move_toward(release, 0.0, step / 0.52)
		var latch := smoothstep(0.0, 1.0, release)
		zoom = exp(lerpf(log(zoom), log(held.z), latch))
		aim = aim.lerp(Vector2(held.x, held.y), latch)
		focus_distance = lerpf(focus_distance, held.w, latch)
	gate.visible = zoom > 1.00001
	if gate.visible:
		mask.set_shader_parameter("opening", smoothstep(1.0, 1.6, zoom))
		var span := 2.0 * camera.near * tan(deg_to_rad(camera.fov * 0.5))
		camera.set_frustum(span / zoom, aim, camera.near, camera.far)
	else:
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	update_lens(effect, step)
	pass


## Keep the shutter time independent of refresh rate. Only the geometry
## transforms survive a frame, so a restarted overlay cannot trail colour.
func update_lens(effect: BlackRubiksCube, step: float) -> void:
	var eye := effect.camera.transform.affine_inverse() * effect.cube.transform
	var gate_scale := 0.5 * zoom / tan(deg_to_rad(effect.camera.fov * 0.5))
	var film := Vector3(aim.x / effect.camera.near, aim.y / effect.camera.near, gate_scale)
	var box := effect.gearbox
	var travel := box.pitch - last_pitch
	var axis := Vector3(effect.turn_axis)
	var turn := effect.turn_pivot.rotation.dot(axis)
	var rotating := Vector3.ZERO
	if effect.turn_active:
		rotating[1 + effect.turn_layer] = 1.0
		if not effect.counter_cubies.is_empty():
			rotating[1 - effect.turn_layer] = -1.0
	var shutter := 0.0
	if previous_gate.z > 0.0 and step > 0.00001 and step <= 0.1:
		shutter = minf(2.0, 1.0 / ((178.0 if effect.turn_active else 157.0) * step))
	var macro := smoothstep(1.0, 4.5, zoom)
	lens.visible = true
	glass.set_shader_parameter("focus_distance", focus_distance)
	glass.set_shader_parameter("aperture", 0.009 + macro * 0.106)
	glass.set_shader_parameter("exposure", shutter)
	glass.set_shader_parameter("local_from_eye", eye.affine_inverse())
	glass.set_shader_parameter("previous_eye", previous_eye if shutter > 0.0 else eye)
	glass.set_shader_parameter("gate_now", film)
	glass.set_shader_parameter("gate_then", previous_gate if shutter > 0.0 else film)
	glass.set_shader_parameter("spindle", Vector4(axis.x, axis.y, axis.z, turn - last_turn if effect.turn_active else 0.0))
	glass.set_shader_parameter("layers", rotating)
	glass.set_shader_parameter("lift", effect.clearance - last_clearance)
	glass.set_shader_parameter("gap", effect.clearance)
	glass.set_shader_parameter("carriage", Vector4(box.pitch.x, box.pitch.y, travel.x, travel.y))
	var axial := Vector2(box.extension, box.spindle.position.z if box.spindle != null else 1.0)
	glass.set_shader_parameter("axial", Vector3(axial.x, axial.x - last_axial.x, axial.y - last_axial.y))
	glass.set_shader_parameter("brace", Vector4(box.stay_step.x, box.stay_step.y, last_stay.x, last_stay.y))
	var shift := box.shield_travel - last_shield
	glass.set_shader_parameter("shield", Vector4(box.shield_travel.x, box.shield_travel.y, shift.x, shift.y))
	glass.set_shader_parameter("revolution", wrapf(box.angle - last_angle, -PI, PI))
	if box.visible:
		# Sample the endpoints rather than inferring the piston speed from
		# the wheel. The opposite bank is the same linkage rotated by pi.
		var pin := box.journals[0].position - box.cranks[0].position
		var rod := Vector4(pin.x, pin.y, box.pistons[0].position.y, box.pistons[1].position.y)
		var cam := box.pump_arms[0].position
		var pump := Vector3(cam.x, cam.y, box.plungers[0].position.y)
		glass.set_shader_parameter("rod", rod)
		glass.set_shader_parameter("rod_step", rod - last_rod)
		glass.set_shader_parameter("pump", pump)
		glass.set_shader_parameter("pump_step", pump - last_pump)
		# Folded rods do not follow the straight chord between the ends.
		# Expose their hinges only while the carriers are in transit.
		if box.engaged < 1.0 or last_axles != Vector4.ZERO:
			track_carriers(box)
		last_rod = rod
		last_pump = pump
	elif last_axles != Vector4.ZERO:
		last_axles = Vector4.ZERO
		glass.set_shader_parameter("folding", false)
	previous_gate = film
	previous_eye = eye
	last_angle = box.angle
	last_clearance = effect.clearance
	last_turn = turn
	last_pitch = box.pitch
	last_stay = box.stay_step
	last_shield = box.shield_travel
	last_axial = axial
	pass


func track_carriers(box: Gearbox) -> void:
	if box.engaged == 1.0:
		last_axles = Vector4.ZERO
		glass.set_shader_parameter("folding", false)
		return
	var crank := box.cranks[0]
	var idler := box.idlers[0]
	var low := box.toggles[0].position - crank.position
	var high := box.toggles[1].position - crank.position
	var knees := Vector4(low.x, low.y, high.x, high.y)
	var axles := Vector4(-crank.position.x, -idler.position.y, crank.position.z, idler.position.z)
	var guides := Vector4(box.guide_x, box.cylinder_seat, box.pump_face, box.socket.position.z)
	var way := Vector2(-box.ways[0].position.y, box.ways[0].position.z)
	var spin := crank.rotation.z
	# The first sample after cruise is still in register. Do not use
	# the previous opening's neutral crank angle during an odd stop.
	var valid := last_axles != Vector4.ZERO
	glass.set_shader_parameter("folding", valid)
	if valid:
		glass.set_shader_parameter("knees", knees)
		glass.set_shader_parameter("knee_step", knees - last_knees)
		glass.set_shader_parameter("axles", axles)
		glass.set_shader_parameter("axle_step", axles - last_axles)
		glass.set_shader_parameter("guides", guides)
		glass.set_shader_parameter("guide_step", guides - last_guides)
		glass.set_shader_parameter("way", Vector4(way.x, way.y, way.x - last_way.x, way.y - last_way.y))
		glass.set_shader_parameter("reindex", Vector2(1.0 - cos(spin - last_crank), sin(spin - last_crank)))
	last_crank = spin
	last_knees = knees
	last_axles = axles
	last_guides = guides
	last_way = way
	pass
