extends ColorRect

## F6 plays the actual overlay without a chat session. Keys 1–3 hold the
## closed cube, a double bearing and the transmission. 4 starts a macro
## tour. In 5, drag to crank the drive, right-drag to orbit, Shift-drag to
## pan. Double-click a joint to follow it, double-click again to return.
## 6 jumps between slow-motion cues of the live drive. Space toggles
## playback, arrows step, wheel zooms, R resets.
const Tour := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubeTour.gd")
const MAX_ZOOM := 8.0
enum Shot { PLAY, CLOSED, BEARING, DRIVE, TOUR, INSPECT, MOTION }
## Split, shields, crank, return, key, opposed turn, rack, folding knee,
## scissor stays and index fork. Times follow the uninterrupted live drive.
const CUES := [0.18, 2.29, 5.70, 9.73, 11.92, 13.31, 22.73, 30.44, 37.15, 41.52]

@onready var effect: BlackRubiksCube = $BlackRubiksCube
var home: Dictionary[int, Vector3i]
var delay := 0.0
var zoom := 1.0
var focus := Vector2.ZERO
var tour := Tour.new()
var mode := Shot.PLAY
var bearing := Vector2.ZERO
var tracked: Node3D
var dolly: Tween
var follow := 0.0
var follow_zoom := 1.0
var saved_focus := Vector2.ZERO
var saved_zoom := 1.0


func _ready() -> void:
	color = Colors.DARK_BACKGROUND
	home = effect.cubie_coordinates.duplicate()
	effect.on_agent_start(1)
	delay = effect.turn_cooldown
	effect.set_visual_visible(true, false)
	effect.resized.connect(on_effect_resized)
	set_process(false)
	var options := OS.get_cmdline_user_args()
	if options.has("--cube-tour"):
		show_shot(Shot.TOUR)
	elif options.has("--cube-inspect"):
		show_shot(Shot.INSPECT)
	elif options.has("--cube-motion"):
		show_shot(Shot.MOTION)
	pass


func _process(delta: float) -> void:
	if mode == Shot.MOTION:
		effect.advance(minf(delta, 0.1) / 3.0, Vector2.ZERO)
	elif mode == Shot.INSPECT:
		seek_drive(effect.assembly_time + 0.35 * minf(delta, 0.1))
	else:
		seek_tour(tour.seconds + minf(delta, 0.1))
	pass


func on_effect_resized() -> void:
	if mode == Shot.TOUR:
		tour.resize(effect)
		seek_tour(tour.seconds)
	elif mode == Shot.INSPECT or (mode == Shot.MOTION and not effect.optics.automatic):
		frame_lens()
	pass


## Re-evaluate the real overlay from rest for a backwards step. The
## centre pointer keeps the exact same orientation on the return pass.
func seek_motion(seconds: float) -> void:
	reset_pose()
	effect.optics.previous_gate = Vector3.ZERO
	effect.optics.release = 0.0
	effect.optics.follow_return = true
	effect.advance(maxf(0.0, seconds), Vector2.ZERO)
	if not effect.optics.automatic:
		frame_lens()
	pass


func next_cue() -> void:
	if mode != Shot.MOTION:
		show_shot(Shot.MOTION)
		return
	var next: float = CUES[0]
	for cue: float in CUES:
		if cue > effect.drift_time + 0.001:
			next = cue
			break
	zoom = 1.0
	focus = Vector2.ZERO
	effect.optics.set_automatic(true)
	seek_motion(next)
	set_process(true)
	pass


func seek_tour(time: float) -> void:
	var t := fposmod(time, Tour.DURATION)
	if t < tour.seconds or (t >= Tour.RETURN_START and tour.seconds < Tour.RETURN_START):
		reset_pose()
	tour.sample(effect, t)
	frame_lens()
	pass


## The drive is a reversible mechanism. Evaluate it from one position on
## the eight-second cycle and keep the inspector's viewing angles fixed.
func seek_drive(time: float) -> void:
	effect.set_assembly(fposmod(time, BlackRubiksCube.ASSEMBLY_DURATION))
	effect.cube.rotation = Vector3(bearing.x, bearing.y, 0.0)
	effect.update_surfaces()
	effect.update_optics()
	frame_lens()
	pass


func reset_pose() -> void:
	if effect.turn_active:
		effect.step_layer_turn(BlackRubiksCube.TURN_DURATION)
	effect.cubie_coordinates.assign(home)
	effect.set_assembly(BlackRubiksCube.ASSEMBLY_DURATION)
	for piece: MeshInstance3D in effect.cubies:
		piece.basis = Basis.IDENTITY
	effect.turn_index = 0
	effect.turn_cooldown = delay
	effect.drift_time = 0.0
	effect.cube.position = Vector3.ZERO
	effect.clutch_angle = 0.0
	effect.pointer_pitch = BlackRubiksCube.BASE_ROTATION.x
	effect.pointer_yaw = BlackRubiksCube.BASE_ROTATION.y
	effect.pulse_elapsed = 1.0
	effect.dial_material.set_shader_parameter("pulse", 1.0)
	pass


## Reuse the viewport and its reflection targets even when several shot
## keys arrive before the next frame. Reseat any moving parts first.
func show_shot(shot: Shot) -> void:
	stop_following()
	if mode == Shot.TOUR and shot != Shot.TOUR:
		tour.detach(effect)
		material = null
	mode = shot
	effect.optics.set_automatic(shot == Shot.PLAY or shot == Shot.MOTION)
	set_process(mode == Shot.TOUR or mode == Shot.MOTION)
	zoom = 1.0
	focus = Vector2.ZERO
	effect.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	effect.set_process(shot == Shot.PLAY)
	if mode == Shot.MOTION:
		seek_motion(CUES[0])
		return
	reset_pose()
	if mode == Shot.INSPECT:
		bearing = Vector2(0.15, 0.21)
		seek_drive(2.72)
		return
	if mode == Shot.TOUR:
		tour.attach(effect)
		material = tour.backdrop
		tour.seconds = 0.0
		seek_tour(0.0)
		return
	if shot == Shot.BEARING or shot == Shot.DRIVE:
		effect.begin_layer_turn()
		effect.step_layer_turn(BlackRubiksCube.TURN_DURATION)
		if shot == Shot.BEARING:
			effect.set_assembly(BlackRubiksCube.ASSEMBLY_DURATION)
			effect.begin_layer_turn()
			effect.step_layer_turn(BlackRubiksCube.TURN_DURATION * 0.5)
		else:
			effect.set_assembly(4.23)
	effect.advance(0.0, Vector2.ZERO)
	pass


## Project the actual joint centre into the full, unzoomed film plane.
## Using camera coordinates keeps this independent of supersampling.
func film_point(part: Node3D) -> Vector2:
	var point := effect.camera.to_local(part.global_position)
	var height := -2.0 * point.z * tan(deg_to_rad(effect.camera.fov) * 0.5)
	return Vector2(point.x, point.y) / height


func nearest_joint(point: Vector2) -> Node3D:
	var box := effect.gearbox
	if box.spread < 0.75:
		return null
	var closest: Node3D
	var distance := 0.09 / zoom
	for group: Array in [box.journals, box.pistons, box.screws, box.idlers, box.plungers, [box.spindle]]:
		for part: Node3D in group:
			var gap := point.distance_to(film_point(part))
			if gap < distance:
				closest = part
				distance = gap
	return closest


func stop_following() -> void:
	if dolly != null:
		dolly.kill()
		dolly = null
	tracked = null
	follow = 0.0
	pass


func set_follow_weight(weight: float) -> void:
	follow = weight
	frame_lens()
	pass


func toggle_follow(point: Vector2) -> void:
	var returning := tracked != null
	if not returning:
		tracked = nearest_joint(point)
		if tracked == null:
			return
		saved_focus = focus
		saved_zoom = zoom
		follow_zoom = maxf(3.25, saved_zoom)
	if dolly != null:
		dolly.kill()
	dolly = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	dolly.tween_method(set_follow_weight, follow, 0.0 if returning else 1.0, 0.64)
	if returning:
		dolly.tween_callback(stop_following)
	pass


## Shift the frustum in the render target. The engine redraws the
## close-up at the full resolution of the viewport, including when paused.
func frame_lens() -> void:
	var camera := effect.camera
	if tracked != null:
		# Pull back as the casing covers the joint. A reverse stroke can
		# expose it again without losing the chosen anchor.
		var weight := follow * smoothstep(0.12, 0.75, effect.gearbox.spread)
		focus = saved_focus.lerp(film_point(tracked), weight)
		zoom = lerpf(saved_zoom, follow_zoom, weight)
	var limit := Vector2.ONE * (0.5 - 0.5 / zoom)
	focus = focus.clamp(-limit, limit)
	var span := tour.span if mode == Shot.TOUR else 2.0 * camera.near * tan(deg_to_rad(camera.fov) * 0.5)
	var offset := focus * Vector2(effect.container.size.aspect(), 1.0)
	camera.set_frustum(span / zoom, offset * span, camera.near, camera.far)
	pass


func _unhandled_input(event: InputEvent) -> void:
	var pixels := effect.display_size().max(Vector2.ONE)
	var axes := Vector2(1.0, -1.0)
	if event is InputEventMouseButton and event.pressed:
		var local := get_global_transform_with_canvas().affine_inverse() * (event as InputEventMouseButton).position
		var point := ((local - effect.container.position) / pixels - Vector2.ONE * 0.5) * axes
		if mode == Shot.INSPECT and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
			toggle_follow(focus + point / zoom)
		elif event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var ratio := 1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8
			if tracked != null:
				follow_zoom = clampf(follow_zoom * ratio, 1.0, MAX_ZOOM)
				frame_lens()
				if follow_zoom == 1.0:
					stop_following()
				return
			var live := mode == Shot.PLAY or mode == Shot.MOTION
			if live and effect.optics.automatic:
				# Pick up the live film gate in place, even midway through a
				# push-in. The first wheel notch must not jump back to 1x.
				var span := 2.0 * effect.camera.near * tan(deg_to_rad(effect.camera.fov) * 0.5)
				zoom = effect.optics.zoom
				focus = effect.optics.aim / span
			var old := zoom
			zoom = clampf(zoom * ratio, 1.0, MAX_ZOOM)
			if live:
				effect.optics.set_automatic(zoom == 1.0)
				if zoom == 1.0:
					if mode == Shot.MOTION:
						seek_motion(effect.drift_time)
						return
					effect.optics.release_camera()
			focus += point * (1.0 / old - 1.0 / zoom)
			frame_lens()
	elif event is InputEventMouseMotion and event.button_mask != 0:
		var motion := make_input_local(event) as InputEventMouseMotion
		var delta := motion.relative / pixels
		if mode == Shot.INSPECT and motion.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			bearing.x = clampf(bearing.x + 2.0 * delta.y / zoom, -0.9, 0.9)
			bearing.y = clampf(bearing.y + 2.0 * delta.x / zoom, -1.14, 1.14)
			seek_drive(effect.assembly_time)
		elif motion.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if mode == Shot.INSPECT and not motion.shift_pressed:
				set_process(false)
				seek_drive(effect.assembly_time + delta.x * BlackRubiksCube.ASSEMBLY_DURATION / zoom)
			elif mode == Shot.MOTION and (motion.shift_pressed or effect.optics.automatic):
				set_process(false)
				seek_motion(effect.drift_time + delta.x * 2.0)
			elif zoom > 1.0:
				stop_following()
				focus -= delta * axes / zoom
				frame_lens()
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: show_shot(Shot.CLOSED)
			KEY_2: show_shot(Shot.BEARING)
			KEY_3: show_shot(Shot.DRIVE)
			KEY_4: show_shot(Shot.TOUR)
			KEY_5: show_shot(Shot.INSPECT)
			KEY_6: next_cue()
			KEY_R: show_shot(Shot.PLAY)
			KEY_SPACE:
				if mode == Shot.TOUR or mode == Shot.INSPECT or mode == Shot.MOTION:
					set_process(not is_processing())
					if mode == Shot.MOTION and effect.optics.automatic and not is_processing():
						effect.optics.update_lens(effect, 0.0)
				else:
					effect.set_process(not effect.is_processing())
					if mode == Shot.PLAY and effect.optics.automatic and not effect.is_processing():
						effect.optics.update_lens(effect, 0.0)
			KEY_LEFT, KEY_RIGHT:
				var direction := 1.0 if event.keycode == KEY_RIGHT else -1.0
				if mode == Shot.TOUR:
					set_process(false)
					seek_tour(tour.seconds + direction / 60.0)
				elif mode == Shot.INSPECT:
					set_process(false)
					seek_drive(effect.assembly_time + direction / 120.0)
				elif mode == Shot.MOTION:
					set_process(false)
					seek_motion(effect.drift_time + direction / 120.0)
			KEY_T: color = Colors.LIGHT_BACKGROUND if color == Colors.DARK_BACKGROUND else Colors.DARK_BACKGROUND
			KEY_F11:
				var window := get_window()
				window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			KEY_ESCAPE: gdf.shutdown()
	pass
