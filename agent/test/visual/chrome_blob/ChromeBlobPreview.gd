extends ColorRect

## F6 cycles the six tool forms without opening a session. Keys 1–6 hold a
## form, Space pauses, T switches appearance, C types sample text, R replays.
const TOOLS: Array[String] = ["preview", "read", "write", "grep", "bash", "web_search"]
const SHOT_SECONDS := 3.8
## One lap on a compact dial, one of the two wordmarks on a full dial.
const SAMPLE_TEXT := "光沿着弧面滑过，水银缓缓汇聚成一滴。 · Light follows the curve. · "

@onready var effect: ChromeBlob = $ChromeBlob
var original_theme := ThemeColor.current_theme
var next_shot := SHOT_SECONDS
var form_index := 0
var touring := true


func _ready() -> void:
	color = Colors.app_background
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func _process(_delta: float) -> void:
	if touring and effect.is_processing() and effect.elapsed >= next_shot:
		next_shot += SHOT_SECONDS
		show_form((form_index + 1) % TOOLS.size())
	pass


func replay() -> void:
	effect.orbit_yaw = 0.0
	effect.orbit_pitch = 0.0
	effect.update_camera()
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_process(true)
	touring = true
	next_shot = SHOT_SECONDS
	form_index = 0
	pass


func show_form(index: int) -> void:
	form_index = index
	effect.on_tool_execution_start(1, "preview", TOOLS[index], {})
	effect.set_process(true)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_6:
		touring = false
		show_form(event.keycode - KEY_1)
		return
	match event.keycode:
		KEY_SPACE:
			effect.set_process(not effect.is_processing())
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.on_theme_changed()
		KEY_C:
			effect.ring_queue += SAMPLE_TEXT
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
