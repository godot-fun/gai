extends ColorRect

## F6 opens Mercury Ocean directly. Move from the centre through the rim to
## draw a bead. M toggles a half-speed close-up of the first release and
## return. N starts a fresh wide take, R replays the current view.
## Space pauses and Right steps 1/120 s.
const SHOT_LENGTH := 4.8
const STEP := 1.0 / 120.0

var effect: LiquidFrequency
var wide_seed := 0
var close_up := false
var paused := false


func _ready() -> void:
	color = Colors.app_background
	replay()
	pass


## Reset the camera, signals and particles together. The inspection camera
## follows one unperturbed drop, so pointer input belongs to the wide view.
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
	if not close_up and (new_flow or wide_seed != 0):
		var mercury := effect.sculpture.mercury
		mercury.start_run(-1 if new_flow else wide_seed)
		wide_seed = mercury.run_seed
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.set_process_input(not close_up)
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
	advance_preview(minf(delta, 0.1) * (0.5 if close_up else 1.0))
	effect.track_frame_rate(delta)
	pass


func advance_preview(seconds: float) -> void:
	if not close_up:
		effect.advance(seconds)
		return
	var camera := effect.camera
	camera.set_perspective(LiquidFrequencyCamera.FOV, camera.near, camera.far)
	effect.advance(minf(seconds, maxf(0.0, SHOT_LENGTH - effect.engine.time)))
	frame_drop()
	if effect.engine.time >= SHOT_LENGTH:
		paused = true
	pass


## An off-axis frustum magnifies the live surface without changing the
## viewing direction or the studio reflections. Widen the gate in portrait.
func frame_drop() -> void:
	var t := effect.engine.time
	var rise := smoothstep(1.0, 2.55, t)
	var fall := smoothstep(2.55, 3.72, t)
	var focus := Vector2(1.0, 0.456) + rise * Vector2(0.173, 0.184) - fall * Vector2(0.190, 0.377)
	var view := effect.viewport.size
	var height := (1.15 + 0.115 * rise + 0.095 * fall) * maxf(1.0, 1.45 * view.y / view.x)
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
			close_up = false
			replay(true)
		KEY_M:
			close_up = not close_up
			replay()
		KEY_SPACE:
			if close_up and effect.engine.time >= SHOT_LENGTH:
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
