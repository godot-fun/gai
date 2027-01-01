extends ColorRect

## F6 replays a local conversation. Only the visual receives these events.
const SESSION := -17403
const FPS := 60.0
const START := 24
const FINISH := 1008
const OUTRO := 132
const PLAYBACK_KEYS := "R 重播　　T 光波　　C 坍缩　　1–7 工具"
const VIEW_KEYS := "空格 暂停　　→ 逐帧　　L 深浅色　　按住 B 对照　　Esc 退出"
const TOOL_NAMES := [ReadTool.NAME, GrepTool.NAME, WriteTool.NAME, EditTool.NAME, BashTool.NAME]
const STAGES := ["现实剥离", "时间递归", "并行检索", "写入结晶", "编辑切面", "指令冲击", "裂纹弥合", "文字散射", "奇点坍缩"]
const QUESTION := "如果每一面镜子都比上一面慢一点，会看到什么？"
const EXAMPLE := """## 光穿过时间

第一面镜子映出此刻。再往里看，同一道光会在 150、350、650 毫秒后依次抵达。

```gdscript
func delay_ms(layer: int) -> int:
    return [0, 150, 350, 650][layer]
```"""
const REPLY := "留意镜框上的那一点光。它在外层已经折返，深处却还留着来时的轨迹。最后，每一扇窗都折进同一颗水晶，缩成一点，再把光还给屏幕。"

class Cue:
	var call_id: String
	var tool_name: String
	var due: int
	var failed: bool

@onready var status: Label = $Status
@onready var effect: RecursiveRealityCollapse = $Mirrors
@onready var scroll: ScrollContainer = $Scroll
@onready var messages: VBoxContainer = $Scroll/Messages
@onready var keys: Label = $Keys

var entry := ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "")
var original_theme := ThemeColor.current_theme
var original_locale := TranslationServer.get_locale()
var translation: Translation
var elapsed := 0.0
var tick := 0
var paused := false
var bare := false
var ending := -1
var sequence := 0
var stage := 0
var script_frame := 0
var resume_at := 0
var calls: Array[Cue] = []


func _ready() -> void:
	if not TranslationServer.has_translation_for_locale(I18n.ZH, true):
		translation = I18n.create_translation(LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[I18n.ZH].locale_path))
		TranslationServer.add_translation(translation)
	TranslationServer.set_locale(I18n.ZH)
	DisplayScale.apply_ui_scale()
	messages.add_theme_constant_override("separation", Margin.ma_3)
	status.add_theme_font_override("font", Fonts.semibold())
	status.add_theme_font_size_override("font_size", Typography.title_large)
	keys.add_theme_font_override("font", Fonts.medium())
	keys.add_theme_font_size_override("font_size", Typography.label_large)
	keys.add_theme_constant_override("outline_size", ControlSize.border_md)
	resized.connect(layout)
	layout()
	replay()
	pass


func _exit_tree() -> void:
	if translation != null:
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original_locale)
	if ThemeColor.current_theme != original_theme:
		use_theme(original_theme)
	pass


func layout() -> void:
	var pad := maxf(Margin.ma_4, minf(size.x * 0.04, size.y * 0.07))
	scroll.offset_left = pad
	status.position = Vector2(pad, pad)
	scroll.offset_top = pad + status.get_minimum_size().y + Margin.ma_4
	scroll.offset_right = -maxf(pad, minf(size.x * 0.56, size.x - Typography.body_large * 30.0))
	var compact := size.x < 56.0 * Typography.label_large
	keys.text = PLAYBACK_KEYS + ("\n" if compact else "　　") + VIEW_KEYS
	keys.offset_top = -maxf(Margin.ma_12, keys.get_minimum_size().y + Margin.ma_4)
	scroll.offset_bottom = keys.offset_top - Margin.ma_2
	pass


func use_theme(value: ThemeColor.ThemeEnum) -> void:
	ThemeColor.current_theme = value
	ThemeColor.refresh_derived_colors()
	AgentEvents.events.theme_change_ready.emit()
	pass


func rebuild() -> void:
	color = Colors.app_background
	status.add_theme_color_override("font_color", VisualColor.appearance_color(ThemeColor.accent_theme_color()).lerp(Colors.primary_text, 0.16))
	keys.add_theme_color_override("font_color", Colors.secondary_text)
	keys.add_theme_color_override("font_outline_color", Colors.app_background)
	ScrollBarStyle.apply(scroll.get_v_scroll_bar())
	effect.on_theme_changed()
	for child in messages.get_children():
		child.free()
	var question := ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, QUESTION))
	# This isolated sample has no session history or input to restore.
	var delete_button := question.find_child("DeleteFromHereButton", true, false) as Button
	if delete_button != null:
		delete_button.hide()
	ChatBubbleFactory.append(messages, SESSION, ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, EXAMPLE))
	if not entry.body.is_empty():
		ChatBubbleFactory.append(messages, SESSION, entry)
	pass


func set_stage(index: int) -> void:
	stage = index
	status.text = "%02d  /  %s" % [stage + 1, STAGES[stage]]
	if paused:
		status.text += "    ·    %.2f s" % (tick / FPS)
	pass


func set_paused(value: bool) -> void:
	paused = value
	effect.process_mode = Node.PROCESS_MODE_DISABLED if paused else Node.PROCESS_MODE_INHERIT
	set_stage(stage)
	pass


func replay() -> void:
	effect.set_visual_visible(false, false)
	effect.reset_reality()
	calls.clear()
	sequence = 0
	script_frame = 0
	resume_at = 0
	ending = -1
	elapsed = 0.0
	tick = 0
	entry.body = ""
	set_paused(false)
	set_stage(0)
	rebuild()
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and bare:
		bare = false
		effect.modulate.a = 1.0
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or event.echo:
		return
	if event.keycode == KEY_B:
		bare = event.pressed
		effect.modulate.a = 0.0 if bare else 1.0
	if not event.pressed:
		return
	match event.keycode:
		KEY_SPACE:
			set_paused(not paused)
		KEY_RIGHT:
			set_paused(true)
			step_frame()
		KEY_R:
			replay()
		KEY_L:
			use_theme(ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK)
			rebuild()
		KEY_T, KEY_C, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
			audition(event.keycode)
		KEY_ESCAPE:
			gdf.shutdown()
	pass


## Step the simulation locally. Pausing the preview must leave the rest
## of the engine, the GUI and the framework's shutdown path running.
func step_frame() -> void:
	tick += 1
	elapsed = tick / FPS
	play_frame(tick)
	if effect.is_processing():
		effect.step_reality(1.0 / FPS)
		if effect.is_processing():
			effect.apply_shader_state()
	set_paused(true)
	pass


func audition(key: Key) -> void:
	if ending >= 0:
		replay()
	# Pre-roll an early shortcut so it sees the same fully opened shaft as
	# the automatic demo. Give the new cue room before the script resumes.
	while script_frame < START + 90:
		tick += 1
		play_frame(tick)
		if effect.is_processing():
			effect.step_reality(1.0 / FPS)
	elapsed = tick / FPS
	resume_at = tick + 132
	set_paused(false)
	match key:
		KEY_C:
			close_mirrors()
		KEY_T:
			calls.clear()
			effect.on_session_detached(SESSION)
			set_stage(1)
			effect.on_message_complete(SESSION, null)
		KEY_6:
			set_stage(2)
			cue(ReadTool.NAME, 98)
			cue(GrepTool.NAME, 82)
			cue(EditTool.NAME, 75)
		KEY_7:
			set_stage(5)
			cue(BashTool.NAME, 32, true)
		_:
			var index := key - KEY_1
			set_stage(index + 1)
			cue(TOOL_NAMES[index], 86)
	pass


func cue(tool_name: String, duration: int, failed: bool = false) -> void:
	sequence += 1
	var call := Cue.new()
	call.tool_name = tool_name
	call.call_id = str(sequence)
	call.due = tick + duration
	call.failed = failed
	calls.append(call)
	effect.on_tool_execution_start(SESSION, call.call_id, tool_name, {})
	pass


func finish_calls() -> void:
	for i in range(calls.size() - 1, -1, -1):
		var call := calls[i]
		if tick < call.due:
			continue
		calls.remove_at(i)
		if call.failed:
			set_stage(6)
		var result := AgentToolResult.error("preview") if call.failed else AgentToolResult.ok("")
		effect.on_tool_execution_end(SESSION, call.call_id, call.tool_name, result)
	pass


func close_mirrors() -> void:
	ending = tick
	set_stage(8)
	calls.clear()
	effect.tools.clear()
	effect.begin_collapse(1.0)
	pass


func _process(delta: float) -> void:
	if paused:
		return
	elapsed += delta
	while tick < floori(FPS * elapsed + 0.000001):
		tick += 1
		play_frame(tick)
	pass


func play_frame(current: int) -> void:
	if ending >= 0:
		var age := current - ending
		if age >= OUTRO:
			replay()
		elif age >= 100 and not entry.body.is_empty():
			messages.get_child(-1).modulate.a = 1.0 - smoothstep(100.0, OUTRO - 1.0, age)
		return
	finish_calls()
	if current < resume_at:
		return
	script_frame += 1
	var frame := script_frame
	match frame:
		START:
			effect.on_agent_start(SESSION)
			effect.set_visual_visible(true, false)
			effect.modulate.a = 0.0 if bare else 1.0
			effect.on_turn_start(SESSION)
		126:
			set_stage(1)
			cue(ReadTool.NAME, 126)
		192:
			set_stage(2)
			cue(GrepTool.NAME, 105)
		327:
			set_stage(3)
			cue(WriteTool.NAME, 83)
		445:
			set_stage(4)
			cue(EditTool.NAME, 84)
		561:
			set_stage(5)
			cue(BashTool.NAME, 70, true)
		714:
			set_stage(7)
			effect.on_turn_start(SESSION)
		978:
			effect.on_message_complete(SESSION, null)
		FINISH:
			close_mirrors()
	if frame >= 32 and frame < 126 and frame % 4 == 0:
		effect.on_message_update(SESSION, "…", OpenAiClient.STREAM_KIND_REASONING)
	if frame >= 720 and frame < 978 and frame % 4 == 0 and entry.body.length() < REPLY.length():
		var chunk := REPLY.substr(entry.body.length(), 1)
		effect.on_message_update(SESSION, chunk, OpenAiClient.STREAM_KIND_CONTENT)
		entry.body += chunk
		if entry.body.length() == 1:
			ChatBubbleFactory.append(messages, SESSION, entry)
		else:
			(messages.get_child(-1) as BubbleContainer).refresh(entry)
	pass
