extends ColorRect

## F6 plays the flight without chat. Keys 1–4 jump to the two giants and
## their clusters. Space pauses, T switches the local palette, F11 toggles
## fullscreen, Enter climbs out of the disk, R restarts and Escape exits.
const LEAD_IN := 5.5
const STEP := 1.0 / 60.0

@onready var effect: Galaxy = $Galaxy


func _ready() -> void:
	color = Colors.app_background
	effect.resized.connect(effect.push_uniforms)
	seek(0.0)
	pass


## Reconstruct the orbit and integrated local-star positions at the chosen time.
func seek(seconds: float) -> void:
	effect.universe = GalaxyUniverse.new()
	effect.pointer_parallax = Vector2.ZERO
	effect.pointer_strength = 0.0
	effect.on_agent_start(1)
	effect.set_process(true)
	effect.set_visual_visible(true, is_zero_approx(seconds))
	for frame in range(roundi(seconds / STEP)):
		effect.advance_flight(STEP)
	effect.push_uniforms()
	pass


## Keep the editor and application preferences untouched.
func toggle_palette() -> void:
	var ink := effect.backdrop_material.shader == Galaxy.BACKDROP_SHADER
	color = Colors.LIGHT_BACKGROUND if ink else Colors.DARK_BACKGROUND
	effect.backdrop_material.shader = Galaxy.BACKDROP_INK_SHADER if ink else Galaxy.BACKDROP_SHADER
	effect.particle_material.shader = Galaxy.PARTICLE_INK_SHADER if ink else Galaxy.PARTICLE_SHADER
	effect.mote_material.shader = Galaxy.MOTE_INK_SHADER if ink else Galaxy.MOTE_SHADER
	effect.light_material.shader = Galaxy.LIGHT_INK_SHADER if ink else Galaxy.LIGHT_SHADER
	effect.push_uniforms()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			var shot := key.keycode - KEY_1
			var start := GalaxyCamera.FIRST_ENCOUNTER - LEAD_IN
			if shot >= 2:
				start += GalaxyCamera.ENCOUNTER_INTERVAL
			seek(start + (GalaxyCamera.CLUSTER_OFFSET if shot % 2 == 1 else 0.0))
		KEY_SPACE:
			effect.set_process(not effect.is_processing())
		KEY_ENTER:
			effect.set_process(true)
			effect.universe.pull_back()
		KEY_R:
			seek(0.0)
		KEY_T:
			toggle_palette()
		KEY_F11:
			var window := get_window()
			window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		KEY_ESCAPE:
			gdf.shutdown()
	pass
