extends ColorRect

## F6 for a clean flight. Click to ignite, Enter for an echo, R to reseed.
## Right-drag to scrub, Space to resume, arrows to step, 1–9 for chapters.
## S toggles quarter speed, 0 jumps to the outgoing shock, F11 fills the screen.
## Pass --dive after -- to start at the limb, and --once to exit after one pass.
const CHAPTERS := [0.0, 8.55, 11.7, 13.8, 15.88, 18.62, 23.88, 27.52, 28.42]

var windowed_mode := Window.MODE_WINDOWED

@onready var effect: Pillars = $Pillars


func _ready() -> void:
	effect.nebula_seed = 42.0
	effect.composite_material.set_shader_parameter("bright_background", 0.0)
	effect.set_visual_visible(true, false)
	var args := OS.get_cmdline_user_args()
	var standalone := get_parent() == get_tree().root
	seek(CHAPTERS[4] if standalone and "--dive" in args else 0.0)
	set_process(standalone and "--once" in args)
	pass


## Let the framework drain its background work once the flight wraps.
func _process(_delta: float) -> void:
	if effect.star_time >= Pillars.LOOP_SECONDS - 1.0e-8:
		set_process(false)
		gdf.shutdown()
	pass


func _gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if mouse == null:
		return
	if mouse.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		effect.set_process(false)
		seek(clampf(mouse.position.x / maxf(size.x, 1.0), 0.0, 1.0) * Pillars.LOOP_SECONDS)
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		effect.spawn_spot(mouse.position / size.max(Vector2.ONE), 1.0)
		effect.set_process(true)
		accept_event()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.get_modifiers_mask() != 0:
		return
	if key.echo and key.keycode != KEY_LEFT and key.keycode != KEY_RIGHT:
		return
	match key.keycode:
		KEY_F11, KEY_ESCAPE:
			if get_parent() != get_tree().root:
				return
			var window := get_window()
			if window.mode == Window.MODE_FULLSCREEN or window.mode == Window.MODE_EXCLUSIVE_FULLSCREEN:
				window.mode = windowed_mode
			elif key.keycode == KEY_ESCAPE:
				gdf.shutdown()
			else:
				windowed_mode = window.mode
				window.mode = Window.MODE_FULLSCREEN
		KEY_SPACE:
			effect.set_process(not effect.is_processing())
		KEY_0:
			seek(30.51)
		KEY_S:
			effect.playback_rate = 0.25 if effect.playback_rate == 1.0 else 1.0
		KEY_R:
			effect.on_agent_start(1)
		KEY_ENTER, KEY_KP_ENTER:
			effect.on_message_complete(1, OpenAiUsage.new())
			effect.set_process(true)
		KEY_LEFT, KEY_RIGHT:
			effect.set_process(false)
			var delta := 1.0 / 60.0 if key.keycode == KEY_RIGHT else -1.0 / 60.0
			seek(effect.phase * Pillars.LOOP_SECONDS + delta)
		_:
			if key.keycode < KEY_1 or key.keycode > KEY_9:
				return
			seek(CHAPTERS[key.keycode - KEY_1])
	get_viewport().set_input_as_handled()
	pass


## Move the camera, stellar dynamics and sky together. Scrubbing leaves the
## ages of click-triggered spots alone so they can be inspected while paused.
func seek(seconds: float) -> void:
	effect.star_time = fposmod(seconds, Pillars.LOOP_SECONDS)
	effect.phase = effect.star_time / Pillars.LOOP_SECONDS
	effect.apply_star_state()
	effect.render_nebula()
	pass
