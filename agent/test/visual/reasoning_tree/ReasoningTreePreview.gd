extends ColorRect

## F6 plays the real overlay against a clean background without starting an agent.
## Keys 1–4 hold spring through winter. 0 resumes the seasonal clock.
## Space jumps to the flight, R replays and T changes this preview's palette.
## Move the mouse to stir the canopy or water. Escape exits the standalone scene.

const TOOLS: Array[String] = [
	"list_dir", "read_file", "glob", "grep", "web_search", "web_fetch",
	"read_image", "write", "bash", "edit", "read_file", "bash",
]
const FIRST_TOOL := 2.0
const INTERVAL := 1.20
# Run through winter and exercise the transfer from full branches to the moon.
const CALL_COUNT := 24

@onready var effect: ReasoningTree = $ReasoningTree

var cycle := 0
var index := 0
var running := false
var closing := false
var held_season := -1


func _ready() -> void:
	I18nHelper.init_i18n()
	DisplayScale.apply_ui_scale()
	color = Colors.app_background
	resized.connect(replay)
	replay()
	pass


func replay() -> void:
	cycle += 1
	index = 0
	running = false
	closing = false
	effect.on_agent_start(cycle)
	if held_season >= 0:
		effect.year_phase = float(held_season)
	effect.set_visual_visible(true, true)
	effect.on_turn_start(cycle)
	pass


func _process(_delta: float) -> void:
	if held_season >= 0:
		effect.year_phase = float(held_season)
	if closing:
		if not effect.visible:
			replay()
		return
	var phase := effect.visual_time - FIRST_TOOL - index * INTERVAL
	if index == CALL_COUNT:
		if phase >= 0.0:
			fly()
		return
	if not running and phase >= 0.0:
		running = true
		effect.on_tool_execution_start(cycle, str(index), TOOLS[index % TOOLS.size()], {})
	if running and phase >= 0.85:
		resolve()
		effect.on_turn_end(cycle)
		if index < CALL_COUNT:
			effect.on_turn_start(cycle)
		return
	var stream := OpenAiClient.STREAM_KIND_CONTENT if running else OpenAiClient.STREAM_KIND_REASONING
	effect.on_message_update(cycle, "·", stream)
	pass


func resolve() -> void:
	var result := AgentToolResult.error("failed") if index in [5, 8, 18] else AgentToolResult.ok("ok")
	effect.on_tool_execution_end(cycle, str(index), TOOLS[index % TOOLS.size()], result)
	effect.on_message_complete(cycle, null)
	index += 1
	running = false
	pass


func fly() -> void:
	closing = true
	var ticket := cycle
	if index < CALL_COUNT:
		if running:
			resolve()
		effect.on_turn_end(cycle)
	await effect.on_agent_end(cycle, "")
	if ticket == cycle:
		effect.set_visual_visible(false, true)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.is_pressed() or event.is_echo():
		return
	var key := (event as InputEventKey).keycode
	match key:
		KEY_0:
			held_season = -1
		KEY_1, KEY_2, KEY_3, KEY_4:
			held_season = key - KEY_1
			if closing:
				replay()
		KEY_ESCAPE:
			gdf.shutdown()
		KEY_R:
			replay()
		KEY_SPACE:
			if not closing:
				fly()
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			AgentEvents.events.theme_changed.emit()
	pass
