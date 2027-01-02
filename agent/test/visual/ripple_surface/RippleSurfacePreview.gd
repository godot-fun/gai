extends ColorRect

## F6 replays a local run. Click or drag on the pool during playback.
## Theme changes are local to the preview and no session is created.

const TICK := 1.0 / 60.0
const REPLY := "一滴雨落下，水面凹了下去。周围的水向中心汇拢，托起一颗更小的水珠。它落回水面，又推开一圈波纹。"
const ANSWER_START := 522
const LETTER_TICKS := 4

@onready var effect: RippleSurface = $RippleSurface
@onready var caption: VBoxContainer = $Caption
@onready var title: Label = $Caption/Title
@onready var stage: Label = $Caption/Stage
@onready var keys: Label = $Keys

var initial_theme := ThemeColor.current_theme
var elapsed := 0.0
var frame := 0
var run := 0
var answer_end := ANSWER_START + LETTER_TICKS * REPLY.length()


func _ready() -> void:
	DisplayScale.apply_ui_scale()
	caption.add_theme_constant_override("separation", Margin.ma_4)
	title.add_theme_font_override("font", Fonts.semibold())
	title.add_theme_font_size_override("font_size", Typography.display_small)
	stage.add_theme_font_override("font", Fonts.regular())
	stage.add_theme_font_size_override("font_size", Typography.body_large)
	keys.add_theme_font_override("font", Fonts.medium())
	keys.add_theme_font_size_override("font_size", Typography.label_large)
	refresh_palette()
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func refresh_palette() -> void:
	color = Colors.app_background
	title.add_theme_color_override("font_color", Colors.primary_text)
	stage.add_theme_color_override("font_color", VisualColor.appearance_color(ThemeColor.accent_theme_color()).lerp(Colors.primary_text, 0.43))
	keys.add_theme_color_override("font_color", Colors.secondary_text)
	effect.on_theme_changed()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_L:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			refresh_palette()
		KEY_H:
			caption.visible = not caption.visible
			keys.visible = caption.visible
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass


func replay() -> void:
	run += 1
	elapsed = 0.0
	frame = 0
	stage.text = "01　落水"
	effect.on_agent_start(run)
	effect.set_visual_visible(true, true)
	pass


func _process(delta: float) -> void:
	elapsed += minf(delta, 0.05)
	while elapsed >= TICK:
		elapsed -= TICK
		frame += 1
		play(frame)
	pass


func play(tick: int) -> void:
	match tick:
		88:
			stage.text = "02　推理"
			effect.on_turn_start(run)
		195:
			stage.text = "03　并行检索"
			effect.on_tool_execution_start(run, "search", "grep", {})
		258:
			effect.on_tool_execution_start(run, "source", "read", {})
		308:
			effect.on_tool_execution_end(run, "source", "read", AgentToolResult.ok(""))
		365:
			effect.on_tool_execution_end(run, "search", "grep", AgentToolResult.ok(""))
		405:
			stage.text = "04　执行命令"
			effect.on_tool_execution_start(run, "command", "bash", {})
		454:
			stage.text = "05　模拟工具报错"
			effect.on_tool_execution_end(run, "command", "bash", AgentToolResult.error("preview"))
		ANSWER_START:
			effect.on_turn_start(run)
			stage.text = ""
	if tick >= 98 and tick < 179 and tick % 5 == 0:
		effect.on_message_update(run, "水滴落下时，水面怎么变化？", OpenAiClient.STREAM_KIND_REASONING)
	if tick >= ANSWER_START and tick < answer_end and (tick - ANSWER_START) % LETTER_TICKS == 0:
		var chunk := REPLY.substr(stage.text.length(), 1)
		stage.text += chunk
		effect.on_message_update(run, chunk, OpenAiClient.STREAM_KIND_CONTENT)
	elif tick == answer_end:
		effect.on_message_complete(run, null)
	elif tick == answer_end + 48:
		finish(run)
	elif tick == answer_end + 159:
		replay()
	pass


func finish(generation: int) -> void:
	await effect.on_agent_end(generation, "")
	if generation == run:
		effect.set_visual_visible(false, true)
	pass
