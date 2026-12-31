extends TextureRect

## A pair of cast dragons on either side of the star chart. Both use the
## same geometry. Only the small tables of spine frames change during flight.
const DialMotion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const DragonFlight := preload("res://agent/views/visuals/abacus/DragonFlight.gd")
const Forepaw := preload("res://agent/views/visuals/abacus/Forepaw.gd")
const Dragon := preload("res://agent/views/visuals/abacus/Dragon.gd")
const DRAGON := preload("res://agent/views/visuals/abacus/Dragon.gdshader")
const WAKE := preload("res://agent/views/visuals/abacus/Wake.gdshader")
const STREAMERS := preload("res://agent/views/visuals/abacus/Streamers.gdshader")
const PEARL_TRAIL := preload("res://agent/views/visuals/abacus/PearlTrail.gdshader")
const AURA := preload("res://agent/views/visuals/abacus/Aura.gdshader")
const BONES := 128
const SAMPLES := 12
const GUIDE: Array[Vector3] = [
	Vector3(-6.72, 1.93, 0.94), Vector3(-7.88, 2.39, 0.58),
	Vector3(-8.76, 1.47, -0.12), Vector3(-8.19, 0.29, -0.49),
	Vector3(-6.87, -0.20, 0.14), Vector3(-6.56, -1.31, 0.70),
	Vector3(-7.38, -2.48, 0.69), Vector3(-7.69, -3.42, 0.26),
	Vector3(-6.54, -4.05, -0.48), Vector3(-5.42, -4.03, -0.86),
	Vector3(-4.04, -3.54, -0.54), Vector3(-2.93, -3.78, -0.37),
	Vector3(-1.01, -3.99, -0.18), Vector3(0.31, -3.63, 0.34),
	Vector3(2.2, -3.75, 0.91)
]

static var sculpture: ArrayMesh

class Guardian extends RefCounted:
	var flight: DragonFlight
	var paw := Forepaw.new()
	var skin := ShaderMaterial.new()
	var wake := ShaderMaterial.new()
	var braid := ShaderMaterial.new()
	var streamers := MultiMeshInstance3D.new()
	var frames := Image.create_empty(BONES, 3, false, Image.FORMAT_RGBAF)
	var texture := ImageTexture.create_from_image(frames)
	var curve := PackedVector3Array()
	var samples := PackedVector3Array()
	var lengths := PackedFloat32Array()
	var pearl := Vector3.ZERO
	var focus := 0.0
	var hand := 1.0
	var source := Vector2.ZERO
	var light_position := Vector2.ZERO
	var eye := Vector2.ZERO
	var snout := Vector2.ZERO
	var lip := Vector2.ZERO
	var crossing := 0.0
	var mouth := Vector2.ZERO
	var trail := MeshInstance2D.new()
	var silk := ShaderMaterial.new()
	var orbit := Vector2(7.54, 4.06)
	var pursuit := 0.0
	var azimuth := 0.0
	var reach := 1.0
	var banking := 0.0
	var scale_base := 1.0
	var magnification := 1.0

	func _init(side: float) -> void:
		hand = side
		flight = DragonFlight.new(side)
		curve.resize(GUIDE.size())
		samples.resize((GUIDE.size() - 1) * SAMPLES + 1)
		lengths.resize(samples.size())
		skin.shader = DRAGON
		skin.set_shader_parameter("spine", texture)
		skin.set_shader_parameter("jade", hand < 0.0)
		wake.shader = WAKE
		wake.set_shader_parameter("spine", texture)
		wake.set_shader_parameter("jade", hand < 0.0)
		braid.shader = STREAMERS
		braid.set_shader_parameter("spine", texture)
		braid.set_shader_parameter("jade", hand < 0.0)
		pass

	## The pearl follows a cubic with a tangent at the carp's mouth.
	## Its wake samples that same arc, including when the user ends a
	## session mid-entrance or resizes the window.
	func pass_pearl(time: float, closing: float, light: bool) -> void:
		var leaving := smoothstep(0.13, 0.84, time)
		var arriving := smoothstep(0.36, 0.91, closing)
		var u := minf(leaving, 1.0 - arriving)
		light_position = source
		trail.visible = u < 1.0 and u > 0.0
		crossing = 0.0
		if u >= 1.0:
			return
		if u <= 0.0:
			light_position = mouth
			return
		var start := mouth + (mouth * 0.21 + mouth.rotated(-PI * 0.5)) * 2.96
		var end := source * 0.83 + source.rotated(PI * 0.5) * 0.66
		light_position = mouth.bezier_interpolate(start, end, source, u)
		silk.set_shader_parameter("control_a", Vector4(mouth.x, mouth.y, start.x, start.y))
		silk.set_shader_parameter("control_b", Vector4(end.x, end.y, source.x, source.y))
		silk.set_shader_parameter("progress", u)
		silk.set_shader_parameter("inward", arriving > 0.0)
		silk.set_shader_parameter("daylight", light)
		silk.set_shader_parameter("phase", time)
		pass


	## Both pearls are released on tangents from the jaws. Their radii
	## vanish at the same instant as the gap in the rail, then reopen
	## with opposite curvature as the heads recoil.
	func breathe(target: Vector2, time: float, force: float) -> void:
		var leave := smoothstep(-0.738 + 1.62 * flight.lead, -0.192, time) * 0.64
		var sink := smoothstep(-0.212, 0.0, time) * 0.36
		var return_trip := 1.0 - smoothstep(0.073, 0.495 + flight.lead * 0.39, time)
		crossing = (leave + sink) * return_trip * force
		var spin := -2.48 if time > 0.0 else 2.48
		var ray := (source - target).rotated(flight.polarity * spin * crossing * crossing)
		light_position = target + ray * (1.0 - crossing)
		pass


	## A cubic B-spline rounds the turns even when a travelling bend brings
	## two controls close together. Extrapolate the ends to pin the skull.
	func sample_path(i: int, t: float) -> Vector3:
		var b := curve[i]
		var c := curve[i + 1]
		var a := curve[i - 1] if i > 0 else b * 2.0 - c
		var d := curve[i + 2] if i + 2 < curve.size() else c * 2.0 - b
		var u := 1.0 - t
		return (a * u * u * u + b * (4.0 + t * t * (3.0 * t - 6.0)) + c * (4.0 + u * u * (3.0 * u - 6.0)) + d * t * t * t) / 6.0

	## The skull can pass much closer to the lens than the tail. Integrate
	## distance in bind space so the scutes keep their pitch in perspective.
	func scale_at(depth: float) -> float:
		return scale_base / (1.0 - 0.124 * clampf(depth - 1.19, 0.0, 4.19))

	func resample() -> void:
		var last := curve.size() - 1
		samples[0] = curve[0]
		for i in range(last):
			for j in range(1, SAMPLES + 1):
				var k := i * SAMPLES + j
				samples[k] = sample_path(i, float(j) / SAMPLES)
				var scale_factor := scale_at(0.5 * (samples[k].z + samples[k - 1].z))
				lengths[k] = lengths[k - 1] + samples[k - 1].distance_to(samples[k]) / scale_factor
		pass

	## Match the off-axis perspective in Dragon.gdshader. A pearl must
	## still leave the lip when the nose points straight at the audience.
	static func project_head(center: Vector3, offset: Vector3, perspective: float) -> Vector3:
		var scale_factor := 1.0 / maxf(0.58, 1.0 - perspective * offset.z)
		return center + offset * Vector3(scale_factor, scale_factor, 1.0)

	func animate(t: float, drift: Vector2, aspect_turn: float, rest_zoom: float, close: float) -> void:
		var zoom := (0.79 + 0.066 * hand * sin(azimuth - 1.08) + 0.072 * maxf(flight.dive, 0.0)) * reach
		var arc := flight.orbit_blend
		scale_base = lerpf(lerpf(rest_zoom, 0.982 * flight.size, flight.brace), zoom, arc)
		var offset := 2.91 if hand < 0.0 else 0.0
		var phase := t + offset
		var bank_turn := smoothstep(0.0, 1.52, -aspect_turn)
		var twist := bank_turn * (-0.315 if hand < 0.0 else -0.11)
		var tilt := Basis(Vector3.BACK, aspect_turn + flight.stance * twist * (1.0 - flight.brace))
		var inset := (1.0 / rest_zoom - 1.0) * 5.61
		var angle := flight.polarity * (0.429 + azimuth) - aspect_turn
		var drift_3d := Vector3(drift.x, -drift.y, 0.0)
		var entry := 1.0 - smoothstep(0.0, 1.42, t)
		# Give the muzzle extra room at the oblique corners, leaving the
		# outer sweep of the spine in place.
		var clearance := 0.443 + 0.58 * exp(-pow((aspect_turn + 0.31) * 6.0, 2.0))
		for i in range(GUIDE.size()):
			var d := float(i)
			var v := GUIDE[i]
			var w := phase * 0.94 - d * 0.81
			var flex := smoothstep(0.0, 5.0, d)
			v.x += sin(w) * (0.13 + 0.28 * flex) + 0.097 * focus * exp(-d)
			v.x -= clearance * exp(-0.71 * d)
			if hand < 0.0:
				v.y += 0.42 * bank_turn * smoothstep(4.0, 8.0, d)
			v.x -= absf(sin(2.0 * aspect_turn)) * (0.38 + 0.73 * exp(-d))
			v.x -= inset * (0.48 + 0.52 * exp(-d))
			v.y += cos(w * 1.06) * (0.14 + 0.096 * flex) + 0.094 * sin(d + 0.46 * t)
			v.z += 0.34 * sin(0.76 * phase - 0.89 * d)
			v.y -= focus * 0.16 * exp(-d) + 0.44 * close + entry * (0.51 + 0.21 * sin(d))
			v.x -= 0.54 * close + entry * 0.93
			v.x *= hand
			v.y *= hand * flight.stance
			v += drift_3d * (0.08 + 0.04 * v.z)
			v = tilt * v * rest_zoom
			if flight.strength > 0.0 and flight.time < 1.26:
				v = flight.thrust(i, v)
			var sweep := flight.uncoil(d, pursuit)
			if sweep > 0.0:
				var orbit_point := flight.on_orbit(i, angle, flight.orbit_phase + offset, orbit, reach, zoom)
				v = v.lerp(orbit_point, sweep)
			if flight.cue > 0.158 and flight.cue < 1.32:
				v = flight.breach_point(v, d)
			curve[i] = v
		resample()
		var passing := maxf(0.0, flight.dive)
		var perspective := 0.108 * flight.pounce + 0.067 * passing + 0.034 * flight.breach + 0.073 * flight.tandem
		var k := 1
		var nose := tilt * Vector3(hand, -hand * flight.stance * (0.33 + 0.14 * sin(phase * 1.16) + 0.15 * focus), 0.29 + 0.10 * cos(phase * 0.8)).normalized()
		if flight.brace > 0.0:
			nose = flight.heading_to_axle(nose)
		if arc > 0.0:
			nose = nose.slerp(flight.heading(angle, focus, orbit), arc).normalized()
		# Roll the head over the outside of the bend so we see the crown
		# as it reverses direction. Let the ribcage bank independently,
		# keeping the feet to the inside of the arc.
		banking = PI * hand * (1.0 - smoothstep(-0.72, 0.72, nose.x * hand)) * arc
		banking += (0.17 - 0.115 * flight.pounce) * flight.rush - hand * 0.23 * flight.recoil + 0.356 * flight.dive
		banking += passing * (0.41 * cos(flight.time * 8.76 + hand) - 0.23 * hand)
		var shoulder := -PI if hand < 0.0 else 0.0
		shoulder += PI * 0.5 * (1.0 - lerpf(flight.stance, flight.polarity, arc))
		if flight.inverting:
			shoulder += flight.departure * (1.59 * hand + 0.17) * flight.attack
		var neck := 0.76 + (0.56 * flight.attack if flight.inverting else 0.0)
		var dorsal := (Vector3.BACK * hand).cross(nose).normalized()
		var untwist := 0.0
		if flight.facing > 0.0:
			var facing := flight.through_glass(nose)
			dorsal = Quaternion(nose, facing) * dorsal
			nose = facing
			var upright := (flight.brow * Vector3.UP).slide(nose).normalized()
			var cant := -0.213 * hand + 0.057 * sin(flight.cue * 13.0)
			# Unwrap the roll about the expected side of the orbit. A
			# shortest-arc blend flips halfway through the reverse bank.
			var bearing := aspect_turn - (PI * hand if flight.lead > 0.0 and flight.cue > 1.5 else 0.0)
			var roll := bearing + wrapf(upright.signed_angle_to(dorsal, nose) - bearing, -PI, PI)
			untwist = (cant - banking - roll) * flight.facing
		if flight.pounce > 0.0:
			# Near the optical axis the screen-space tangent is tiny. Keep
			# the brows level with the shot as the snout passes through it.
			var facing := flight.confront(nose)
			dorsal = Quaternion(nose, facing) * dorsal
			nose = facing
			var brow_up := (flight.brow * Vector3.UP).slide(nose).normalized()
			dorsal = dorsal.slerp(brow_up, smoothstep(0.21, 0.874, flight.pounce)).normalized()
		var previous_axis := nose
		for i in range(BONES):
			var d := Dragon.LENGTH * float(i) / (BONES - 1)
			while k + 1 < lengths.size() and lengths[k] < d:
				k += 1
			var blend := inverse_lerp(lengths[k - 1], lengths[k], d)
			var point := samples[k - 1].lerp(samples[k], blend)
			# Blend tangents as well as positions. Snapping to the next segment
			# would cause the long claws and dorsal fins to chatter.
			var before := (samples[maxi(k - 2, 0)] - samples[k]).normalized()
			var after := (samples[k - 1] - samples[mini(k + 1, samples.size() - 1)]).normalized()
			var axis := nose.lerp(before.lerp(after, blend), smoothstep(0.0, neck, d)).normalized()
			# Parallel transport keeps the crest continuous even when
			# the tangent points straight at the viewer. Reproject each
			# step so roundoff cannot accumulate along the 128 bones.
			dorsal = (Quaternion(previous_axis, axis) * dorsal).slide(axis).normalized()
			previous_axis = axis
			var bank := lerpf(0.094, 0.35, smoothstep(0.0, 2.0, d)) * sin(phase * 1.07 - d * 1.26)
			bank += untwist * (1.0 - smoothstep(0.02, 3.82, d))
			bank += smoothstep(0.0, 1.97, d) * (0.52 * flight.pass_at(d) + 0.44 * flight.attack * sin(flight.time * 8.6 - d * 0.8))
			var up := dorsal.rotated(axis, bank + lerpf(banking, shoulder, smoothstep(0.24, 2.62, d)))
			var lens := scale_at(point.z)
			var near := maxf(0.0, flight.pass_at(d))
			lens *= 1.0 + 0.744 * flight.brush_at(d) + 0.121 * flight.emerge(d)
			lens *= 1.0 + (0.102 + 0.29 * smoothstep(0.61, 3.71, d)) * near * near
			frames.set_pixel(i, 0, Color(point.x, point.y, point.z, lens))
			frames.set_pixel(i, 1, Color(axis.x, axis.y, axis.z, 1.0))
			frames.set_pixel(i, 2, Color(up.x, up.y, up.z, 1.0))
			if i == 0:
				magnification = lens
				var opening := lerpf(0.36 + 0.12 * sin(phase * 2.2), 0.485, flight.roar)
				var jaw := axis * (1.47 - 0.23 * flight.roar) - up * opening
				pearl = project_head(point, jaw * lens, perspective)
				var brow := axis * Dragon.EYE.x + up * Dragon.EYE.y + axis.cross(up) * (Dragon.EYE.z * hand)
				var socket := project_head(point, brow * lens, perspective)
				eye = Vector2(socket.x, -socket.y)
				var bridge := project_head(point, (axis * 0.81 + up * 0.046) * lens, perspective)
				snout = Vector2(bridge.x, -bridge.y)
				var throat := project_head(point, (axis * 0.54 - up * 0.352) * lens, perspective)
				lip = Vector2(throat.x, -throat.y)
		source = Vector2(pearl.x, -pearl.y)
		texture.update(frames)
		skin.set_shader_parameter("phase", phase)
		skin.set_shader_parameter("breath", focus)
		skin.set_shader_parameter("pearl", pearl)
		skin.set_shader_parameter("action", Vector4(flight.brace, flight.roar, flight.recoil, flight.dive))
		skin.set_shader_parameter("perspective", perspective)
		skin.set_shader_parameter("pounce", maxf(flight.pounce, 0.84 * flight.facing))
		var grip := flight.tilt * Vector3(hand, -0.42 * hand * flight.polarity, 0.14)
		skin.set_shader_parameter("grip", grip.slerp(Vector3.BACK, 0.75 * flight.pounce + maxf(0.81 * passing, 0.75 * flight.tandem)))
		wake.set_shader_parameter("phase", phase)
		braid.set_shader_parameter("phase", phase)
		pass


var motion: DialMotion
var stage := SubViewport.new()
var camera := Camera3D.new()
var depth_map := SubViewport.new()
var depth_camera := Camera3D.new()
var pair: Array[Guardian] = []
var aura := ShaderMaterial.new()
var foreground := TextureRect.new()
var near_aura := ShaderMaterial.new()
var turn := 0.0
var zoom := 1.0
var stage_size := Vector2i(2, 2)
var gate := Vector3(0.0, 0.0, 1.0)
var beam_x := 4.0
var tension := 0.0


func setup(movement: DialMotion) -> void:
	motion = movement
	name = "Guardians"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.size = Vector2i(2, 2)
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.gui_disable_input = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(stage)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position.z = 12.0
	camera.far = 27.0
	stage.add_child(camera)
	# Photograph the very same meshes from the same optical axis. Layer
	# one alone selects the depth output in the shared spatial material.
	depth_map.size = Vector2i(2, 2)
	depth_map.world_3d = stage.find_world_3d()
	depth_map.transparent_bg = true
	depth_map.gui_disable_input = true
	depth_map.msaa_3d = Viewport.MSAA_4X
	depth_map.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(depth_map)
	depth_camera.projection = camera.projection
	depth_camera.position = camera.position
	depth_camera.far = camera.far
	depth_camera.cull_mask = 1
	depth_map.add_child(depth_camera)
	texture = stage.get_texture()
	aura.shader = AURA
	aura.set_shader_parameter("depth_map", depth_map.get_texture())
	material = aura
	foreground.name = "NearArc"
	foreground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foreground.show_behind_parent = true
	foreground.texture = texture
	near_aura.shader = AURA
	near_aura.set_shader_parameter("depth_map", depth_map.get_texture())
	near_aura.set_shader_parameter("foreground", true)
	foreground.material = near_aura
	if sculpture == null:
		prepare_sculpture()
	var strip := PlaneMesh.new()
	strip.orientation = PlaneMesh.FACE_Z
	strip.subdivide_width = 145
	strip.subdivide_depth = 4
	var braid := MultiMesh.new()
	braid.mesh = strip
	braid.transform_format = MultiMesh.TRANSFORM_3D
	braid.instance_count = 4
	braid.custom_aabb = sculpture.custom_aabb
	for i in range(braid.instance_count):
		braid.set_instance_transform(i, Transform3D.IDENTITY)
	var thread := PlaneMesh.new()
	thread.orientation = PlaneMesh.FACE_Z
	thread.subdivide_width = 95
	thread.custom_aabb = AABB(Vector3(-16, -16, -1), Vector3(32, 32, 2))
	for side: float in [1.0, -1.0]:
		var guardian := Guardian.new(side)
		guardian.trail.mesh = thread
		guardian.silk.shader = PEARL_TRAIL
		guardian.silk.set_shader_parameter("jade", side < 0.0)
		guardian.trail.material = guardian.silk
		guardian.trail.show_behind_parent = true
		foreground.add_child(guardian.trail)
		var statue := MeshInstance3D.new()
		statue.mesh = sculpture
		statue.material_override = guardian.skin
		stage.add_child(statue)
		var ribbon := MeshInstance3D.new()
		ribbon.mesh = strip
		ribbon.material_override = guardian.wake
		ribbon.custom_aabb = sculpture.custom_aabb
		stage.add_child(ribbon)
		guardian.streamers.multimesh = braid
		guardian.streamers.material_override = guardian.braid
		stage.add_child(guardian.streamers)
		pair.append(guardian)
	visibility_changed.connect(sync_resolution)
	sync_resolution()
	pass


## One shared mesh also serves as the in-flight placeholder. A static task
## holds no scene nodes, so switching effects mid-carve is safe.
static func prepare_sculpture() -> void:
	sculpture = ArrayMesh.new()
	# The vertex shader bends the straight bind pose around the instrument.
	sculpture.custom_aabb = AABB(Vector3(-16, -16, -8), Vector3(32, 32, 16))
	var arrays: Array = await ExecutorHelper.async_execute_pooled(func() -> Array: return Dragon.new().carve())
	sculpture.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	pass


static func angle_for(bounds: Vector2) -> float:
	return -0.5 * PI * (1.0 - smoothstep(0.96, 1.24, bounds.x / bounds.y))


static func zoom_for(bounds: Vector2) -> float:
	return 1.0 - 0.16 * smoothstep(0.64, 0.96, bounds.x / bounds.y) * (1.0 - smoothstep(1.26, 1.61, bounds.x / bounds.y))


static func pitch_for(bounds: Vector2) -> float:
	var angle := angle_for(bounds)
	var scale_factor := zoom_for(bounds)
	var span := Vector2(19.76, 10.72) * scale_factor
	span.x += (1.0 - scale_factor) * 11.12
	var clearance := Vector2(absf(cos(angle)), absf(sin(angle)))
	var box := Vector2(span.dot(clearance), span.dot(Vector2(clearance.y, clearance.x)))
	box = box.max(Vector2(13.5, 11.15))
	return minf(bounds.x / box.x, bounds.y / box.y)


func fit(bounds: Vector2, pitch: float) -> void:
	# Round the stage outwards in tiles without rescaling the image. The
	# outer sliver is clipped by the effect during a live window resize.
	var density := minf(1.5, 3584.0 / maxf(bounds.x, bounds.y))
	var resolution := (bounds * (density / 128.0)).ceil() * 128.0
	size = resolution / density
	position = (bounds - size) * 0.5
	# The outward bank exposes the long whiskers at the end of the
	# reverse sweep. Reserve their reach before clamping the orbit.
	var radius := (bounds / pitch * 0.5 - Vector2(2.12, 1.79)).clamp(Vector2(3.66, 3.66), Vector2(7.77, 7.49))
	turn = angle_for(bounds)
	zoom = zoom_for(bounds)
	var axis := Vector2.from_angle(turn).abs()
	var extent := Vector2(20.02, 10.56)
	var rotated := Vector2(extent.dot(axis), extent.dot(Vector2(axis.y, axis.x)))
	var room := bounds / (pitch * rotated)
	for dragon: Guardian in pair:
		dragon.trail.position = size * 0.5
		dragon.trail.scale = Vector2.ONE * pitch
		dragon.orbit = radius
		dragon.flight.size = minf(1.0, minf(room.x, room.y))
		dragon.wake.set_shader_parameter("boundary", bounds / (2.0 * pitch))
		dragon.braid.set_shader_parameter("boundary", bounds / (2.0 * pitch))
	focus_view(bounds, Transform2D.IDENTITY, pitch)
	aura.set_shader_parameter("field", size / pitch)
	near_aura.set_shader_parameter("field", size / pitch)
	foreground.size = size
	foreground.position = position
	stage_size = Vector2i(resolution)
	sync_resolution()
	pass


## Put the visible rectangle on the 3D sensors before projecting it back
## onto the moving stage. Leave a strip for the cast shadow and refraction.
## The matte and colour passes must agree even during a bank or a pan.
func focus_view(bounds: Vector2, view: Transform2D, pitch: float) -> void:
	var inv := view.affine_inverse()
	var offset := inv * (bounds * 0.5) - bounds * 0.5
	var roll := inv.get_rotation()
	var box := bounds * absf(cos(roll)) + Vector2(bounds.y, bounds.x) * absf(sin(roll))
	var fill := view.get_scale().x * minf(bounds.x / box.x, bounds.y / box.y)
	var crop := 1.0 + 0.92 * maxf(0.0, fill - 1.0)
	camera.size = size.y / (pitch * crop)
	camera.position = Vector3(offset.x / pitch, -offset.y / pitch, 12.0)
	depth_camera.size = camera.size
	depth_camera.position = camera.position
	gate = Vector3(offset.x / size.x, offset.y / size.y, crop)
	aura.set_shader_parameter("gate", gate)
	near_aura.set_shader_parameter("gate", gate)
	for actor: Guardian in pair:
		actor.paw.pose(actor.flight, actor.frames, actor.skin, bounds, view, pitch, turn)
	pass


func sync_resolution() -> void:
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		stage.size = Vector2i(2, 2)
		depth_map.size = Vector2i(2, 2)
		depth_map.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	stage.size = stage_size
	depth_map.size = stage_size / 2
	pass


func reset() -> void:
	beam_x = 4.0
	tension = 0.0
	for dragon: Guardian in pair:
		dragon.focus = 0.0
	pass


## Smooth out individual chunks and carry the light to the next decimal
## column. The two guardians breathe together while a tool is working.
func advance(delta: float, energy: float, thinking: float, active: bool, target_x: float) -> void:
	var weight := 1.0 - exp(-delta * 9.1)
	tension = lerpf(tension, float(active), weight)
	beam_x = lerpf(beam_x, target_x, 1.0 - exp(-delta * 12.2))
	for dragon: Guardian in pair:
		var breath := maxf(thinking if dragon.hand < 0.0 else energy, tension * 0.86)
		dragon.focus = lerpf(dragon.focus, breath, weight)
	pass


func frame(phase: float, cursor: Vector2, flare: float, closing: float, failure: float, light: bool, target: Vector2) -> void:
	var reveal := smoothstep(0.07, 1.67, phase) * (1.0 - closing)
	for dragon: Guardian in pair:
		dragon.pursuit = maxf(motion.chase, smoothstep(0.0, 0.59, closing))
		dragon.azimuth = motion.azimuth + 2.27 * closing
		dragon.reach = 1.0 - 0.37 * (1.0 - smoothstep(0.12, 1.07, phase)) - 0.36 * closing
		dragon.flight.direct(motion, dragon.pursuit, turn, closing)
		dragon.animate(phase, cursor, turn, zoom, closing)
		dragon.pass_pearl(phase, closing, light)
		if motion.light_time > -0.74 and motion.light_time < 0.58 and motion.force > 0.0:
			dragon.breathe(target, motion.light_time, motion.force)
		dragon.skin.set_shader_parameter("strike_light", motion.light())
		dragon.skin.set_shader_parameter("reveal", reveal)
		dragon.skin.set_shader_parameter("flare", flare)
		dragon.skin.set_shader_parameter("failure", failure)
		var wind := 0.46 * dragon.pursuit + 0.45 * dragon.flight.rush + 0.71 * motion.recoil
		wind += 0.48 * absf(dragon.flight.dive) + 0.26 * motion.charge
		dragon.streamers.visible = wind > 0.002
		dragon.braid.set_shader_parameter("wind", wind)
		dragon.braid.set_shader_parameter("contact", motion.contact)
		dragon.braid.set_shader_parameter("daylight", light)
		dragon.wake.set_shader_parameter("daylight", light)
		dragon.wake.set_shader_parameter("flare", flare)
		dragon.wake.set_shader_parameter("energy", 0.16 + 0.69 * dragon.pursuit + 0.26 * dragon.focus)
	var over := smoothstep(0.11, 0.91, pair[0].pursuit)
	foreground.visible = over > 0.0
	var weaving := foreground.visible and pair[0].flight.arc > 0.0
	var closeup := not motion.opening and motion.cue < 0.49 and motion.shot_weight > 0.0
	var sampling := (weaving or closeup) and is_visible_in_tree()
	depth_map.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if sampling else SubViewport.UPDATE_DISABLED
	sync_aura(aura, phase, light, reveal, over)
	if foreground.visible:
		sync_aura(near_aura, phase, light, reveal, over)
	pass


func sync_aura(layer: ShaderMaterial, phase: float, light: bool, reveal: float, over: float) -> void:
	layer.set_shader_parameter("muzzles", Vector4(pair[0].source.x, pair[0].source.y, pair[1].source.x, pair[1].source.y))
	layer.set_shader_parameter("charge", motion.charge)
	layer.set_shader_parameter("pearl_a", pair[0].light_position)
	layer.set_shader_parameter("pearl_b", pair[1].light_position)
	layer.set_shader_parameter("phase", phase)
	layer.set_shader_parameter("daylight", light)
	layer.set_shader_parameter("reveal", reveal)
	layer.set_shader_parameter("over", over)
	layer.set_shader_parameter("strike", maxf(pair[0].flight.pounce, pair[1].flight.pounce))
	layer.set_shader_parameter("weave", pair[0].flight.arc)
	layer.set_shader_parameter("power", Vector2(pair[0].focus, pair[1].focus))
	pass
