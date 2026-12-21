extends ColorRect

## F6 starts two seconds before merger. 1–9 jump to the earlier chapters
## and 0 replays the collision. E crosses the ejecta, B reveals the shadow,
## L aligns the blue star, D approaches the disk, G skims it and O climbs.
## Pause first to land on the exact alignment. S toggles eighth speed and R reseeds.
## Space pauses, arrows step one frame and right-drag scrubs the whole flight.
## F11 toggles fullscreen. Escape leaves fullscreen or closes the preview.
const BEAM := Shells.PRECESSION_SECONDS + Shells.SOUTH_PASS - 2.0
const CHAPTERS := [0.0, 30.0, Shells.BREAKOUT_SECONDS - 2.0, 67.0, Shells.PRECESSION_SECONDS, 101.0, BEAM, 120.0, 134.5]
const MERGER := Shells.CONTACT_SECONDS - 2.0
const ENCOUNTERS := {KEY_E: 151.5, KEY_B: 156.5, KEY_L: 164.6, KEY_D: 169.0, KEY_G: 180.0, KEY_O: 190.5}
const FRAME := 1.0 / 60.0

@export var start_seconds := MERGER
var previous_mode := Window.MODE_WINDOWED

@onready var effect: Shells = $Shells


func _ready() -> void:
	effect.nebula_seed = 42.0
	effect.set_visual_visible(true, false)
	effect.update_theme_presentation(true)
	seek(start_seconds)
	pass


func _gui_input(event: InputEvent) -> void:
	var mouse := event as InputEventMouse
	if mouse != null and mouse.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		effect.set_process(false)
		var fraction := clampf(mouse.position.x / maxf(size.x, 1.0), 0.0, 1.0)
		seek(fraction * (Shells.JOURNEY_SECONDS - FRAME))
		accept_event()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.get_modifiers_mask() != 0:
		return
	if key.echo and key.keycode != KEY_LEFT and key.keycode != KEY_RIGHT:
		return
	match key.keycode:
		KEY_F11:
			if get_window().mode == Window.MODE_FULLSCREEN:
				get_window().mode = previous_mode
			else:
				previous_mode = get_window().mode
				get_window().mode = Window.MODE_FULLSCREEN
		KEY_ESCAPE:
			if get_window().mode == Window.MODE_FULLSCREEN:
				get_window().mode = previous_mode
			else:
				gdf.shutdown()
		KEY_SPACE:
			effect.set_process(not effect.is_processing())
		KEY_S:
			effect.playback_rate = 0.125 if effect.playback_rate == 1.0 else 1.0
		KEY_R:
			effect.nebula_seed = float(randi_range(Shells.SEED_MIN, Shells.SEED_MAX))
			effect.render_nebula()
		KEY_LEFT, KEY_RIGHT:
			effect.set_process(false)
			seek(effect.star_time + (FRAME if key.keycode == KEY_RIGHT else -FRAME))
		KEY_0:
			seek(Shells.CONTACT_SECONDS - 1.0 if effect.is_processing() else Shells.CONTACT_SECONDS)
		_:
			if ENCOUNTERS.has(key.keycode):
				seek(ENCOUNTERS[key.keycode] - (2.0 if effect.is_processing() else 0.0))
			elif key.keycode >= KEY_1 and key.keycode <= KEY_9:
				seek(CHAPTERS[key.keycode - KEY_1])
			else:
				return
	get_viewport().set_input_as_handled()
	pass


## Keep the repeating wind, the camera and both gas passes on one frame.
func seek(seconds: float) -> void:
	effect.star_time = fposmod(seconds, Shells.JOURNEY_SECONDS)
	effect.phase = fposmod(effect.star_time, Shells.LOOP_SECONDS) / Shells.LOOP_SECONDS
	effect.nebula_age = 0.0
	effect.render_nebula()
	pass
