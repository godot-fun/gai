extends ColorRect

## F6 opens Mercury Ocean directly. Move from the centre through the rim to
## draw a bead. G studies the gathering metal at quarter speed. M follows
## release and return at half speed. B isolates the bath. N changes the
## seed, R replays, Space pauses and Right steps 1/120 s.
const BATH_ZOOM := 0.765
const SHOT_LENGTH := 4.8
const GATHER_LENGTH := 2.0
const STEP := 1.0 / 120.0

enum Shot { WIDE, BATH, GATHER, RELEASE }

var effect: LiquidFrequency
var wide_seed := 0
var shot := Shot.WIDE
var paused := false
var close_up: bool:
	get: return shot == Shot.GATHER or shot == Shot.RELEASE
var bath_only: bool:
	get: return shot == Shot.BATH
var stop_time: float:
	get: return GATHER_LENGTH if shot == Shot.GATHER else SHOT_LENGTH


func _ready() -> void:
	color = Colors.app_background
	replay()
	pass


## Reset the camera, signals and particles together. Pointer input is
## confined to the wide view so the studies can run undisturbed.
func replay(new_flow: bool = false) -> void:
	var previous := effect
	if previous != null:
		previous.set_process_input(false)
	paused = false
	effect = LiquidFrequency.new()
	var engine := effect.engine
	engine.mode = LiquidFrequencyEngine.MODE_MERCURY_OCEAN
	engine.mode_a = engine.mode
	engine.mode_b = engine.mode
	engine.mode_w = PackedFloat32Array([0.0, 1.0, 0.0, 0.0])
	engine.update(0.0)
	add_child(effect)
	if shot == Shot.GATHER:
		# Look across the upstream shoulder and the two long reflections.
		effect.camera_rig.azimuth = 1.64
	if not close_up and (new_flow or wide_seed != 0 or bath_only):
		var mercury := effect.sculpture.mercury
		mercury.start_run(-1 if new_flow else wide_seed)
		wide_seed = mercury.run_seed
		if bath_only:
			# Skip the opening lift and keep the seeded currents running.
			mercury.reset(engine)
			mercury.next_lift = INF
			effect.camera_rig.zoom_target = BATH_ZOOM
			effect.camera_rig.zoom = BATH_ZOOM
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_process_input(not close_up and not bath_only)
	if bath_only:
		effect.advance(0.0)
	effect.resized.connect(on_preview_resized)
	# Keep the last frame visible while the new pipelines warm up.
	if previous != null:
		while effect.prewarming:
			await get_tree().process_frame
		previous.queue_free()
	pass


func on_preview_resized() -> void:
	if paused and not effect.prewarming:
		advance_preview(0.0)
	pass


func _process(delta: float) -> void:
	if paused or effect.prewarming:
		return
	var speed := 1.0
	if close_up:
		speed = 0.25 if shot == Shot.GATHER else 0.5
	advance_preview(minf(delta, 0.1) * speed)
	effect.track_frame_rate(delta)
	pass


func advance_preview(seconds: float) -> void:
	if not close_up:
		effect.advance(seconds)
		return
	var camera := effect.camera
	camera.set_perspective(LiquidFrequencyCamera.FOV, camera.near, camera.far)
	effect.advance(minf(seconds, maxf(0.0, stop_time - effect.engine.time)))
	frame_drop()
	if effect.engine.time >= stop_time:
		paused = true
	pass


## An off-axis frustum magnifies the live surface without changing the
## viewing direction or the studio reflections. Widen the gate in portrait.
func frame_drop() -> void:
	var t := effect.engine.time
	var rise := smoothstep(1.0, 2.55, t)
	var fall := smoothstep(2.55, 3.72, t)
	var focus := Vector2(1.0, 0.456) + rise * Vector2(0.173, 0.184) - fall * Vector2(0.190, 0.377)
	var height := 1.15 + 0.115 * rise + 0.095 * fall
	if shot == Shot.GATHER:
		focus = Vector2(0.36, 0.45) + Vector2(0.14, 0.15) * rise
		height = 1.43 + 0.09 * rise
	var view := effect.viewport.size
	var gate := 1.12 if shot == Shot.GATHER else 1.45
	height *= maxf(1.0, gate * view.y / view.x)
	var camera := effect.camera
	var unit := camera.near / effect.camera_rig.distance
	camera.set_frustum(height * unit, focus * unit, camera.near, camera.far)
	effect.sculpture.material.set_shader_parameter("u_pixel", height / (effect.camera_rig.distance * view.y))
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_N:
			if close_up:
				shot = Shot.WIDE
			replay(true)
		KEY_B:
			shot = Shot.WIDE if bath_only else Shot.BATH
			replay()
		KEY_G:
			shot = Shot.WIDE if shot == Shot.GATHER else Shot.GATHER
			replay()
		KEY_M:
			shot = Shot.WIDE if shot == Shot.RELEASE else Shot.RELEASE
			replay()
		KEY_SPACE:
			if close_up and effect.engine.time >= stop_time:
				replay()
			else:
				paused = not paused
		KEY_RIGHT:
			if not effect.prewarming:
				paused = true
				advance_preview(STEP)
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
