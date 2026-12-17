extends ColorRect

## F6 plays a silent étude using synthetic events. Drag across the keys to play
## a glissando across all 88 keys or click below them to launch notes. M toggles manual play.
## Space pauses, period steps, S slows, T switches theme, R replays, F previews
## a failed ending and Escape exits. This scene never saves app preferences.
const PHRASES := [
	[0.10, "月光落在琴键上。"],
	[0.48, "听。"],
	[0.82, "潮汐从左手的低音里醒来。"],
	[1.25, "一颗星。"],
	[1.62, "又一颗。"],
	[2.03, "水面上慢慢漾开一圈圈金色的波纹。"],
	[2.29, "微风。"],
	[2.72, "风里有遥远的钟声。"],
	[3.04, "星光顺着琴弦逆流而上。"],
	[3.37, "群星应和。"],
	[3.78, "月亮在海面写下一行长长的诗。"],
	[4.16, "听见了吗？"],
	[4.55, "海浪在呼吸。"],
	[5.08, "远处的灯火依次亮起。"],
	[6.30, "一瞬的寂静。"],
	[6.82, "下一阵潮声轻轻叩响了窗。"],
	[7.27, "风向变了。"],
	[7.56, "星河翻涌。"],
	[7.89, "一簇浪花越过低垂的夜幕。"],
	[8.17, "回声。"],
	[8.42, "再来一次。"],
	[8.73, "琴声在浪尖汇合。"],
	[9.06, "月色和潮水都涌向同一个地方。"],
	[9.40, "此刻。"],
	[9.72, "整片海都是星光。"],
	[10.54, "潮退了。"],
	[11.03, "余音留在夜色里。"],
]
const END_TIME := 12.36

var effect := PianoRhythm.new()
var cursor := 0
var last_key := Vector2i(-1, 0)
var paused := false
var slow := false
var manual := false
var finishing := false


func _ready() -> void:
	color = Colors.app_background
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	replay()
	pass


func replay() -> void:
	cursor = 0
	last_key = Vector2i(-1, 0)
	finishing = false
	paused = false
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.modulate.a = 0.0
	pass


func _process(delta: float) -> void:
	if not paused:
		step_preview(delta * 0.25 if slow else delta)
	pass


func step_preview(delta: float) -> void:
	if not manual and not finishing:
		play_score(effect.elapsed, effect.elapsed + delta)
	effect.advance_animation(delta)
	effect.modulate.a = smoothstep(0.0, effect.fade_in_seconds(), effect.elapsed)
	if finishing and not effect.ending:
		var fade := (effect.coda_time - effect.CODA_SECONDS) / effect.fade_out_seconds()
		effect.modulate.a = 1.0 - smoothstep(0.0, 1.0, fade)
		if is_zero_approx(effect.modulate.a):
			replay()
	pass


func play_score(before: float, now: float) -> void:
	while cursor < PHRASES.size() and now >= PHRASES[cursor][0]:
		var sentence: String = PHRASES[cursor][1]
		var thinking := cursor % 5 < 2
		var kind := OpenAiClient.STREAM_KIND_REASONING if thinking else OpenAiClient.STREAM_KIND_CONTENT
		effect.on_message_update(1, sentence, kind)
		var entry := ChatEntry.KIND_THINKING if thinking else ChatEntry.KIND_AGENT
		effect.request_note(effect.NoteKind.REASONING if thinking else effect.NoteKind.ANSWER, "", sentence, entry)
		cursor += 1
	if before < 1.42 and now >= 1.42:
		effect.on_tool_execution_start(1, "read", "read", {})
	if before < 4.73 and now >= 4.73:
		effect.on_tool_execution_end(1, "read", "read", AgentToolResult.ok("ok"))
	if before < 5.80 and now >= 5.80:
		effect.on_tool_execution_start(1, "search", "web_search", {})
	if before < 6.54 and now >= 6.54:
		effect.on_tool_execution_end(1, "search", "web_search", AgentToolResult.error("Unavailable"))
	if before < 8.04 and now >= 8.04:
		effect.on_tool_execution_start(1, "write", "write", {})
	if before < 10.56 and now >= 10.56:
		effect.on_tool_execution_end(1, "write", "write", AgentToolResult.ok("ok"))
	if now >= END_TIME:
		finish("")
	pass


func finish(error: String) -> void:
	if finishing:
		return
	finishing = true
	effect.on_agent_end(1, error)
	pass


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		last_key = Vector2i(-1, 0)
		if event.pressed:
			play_at(event.position)
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		play_at(event.position)
	pass


func play_at(point: Vector2) -> void:
	effect.ensure_layout()
	var key := effect.keyboard.key_at(point)
	if key == last_key or finishing:
		return
	last_key = key
	var note := effect.spawn_note(key.x, effect.NoteKind.ANSWER)
	if note == null:
		return
	if point.y <= effect.hit_y():
		if key.y == 1:
			note.notation.accidental = 1
			note.seam = key.x
		effect.strike(note)
	else:
		note.y = minf(note.y, point.y)
	effect.place_note(note, 0.2)
	if paused:
		effect.advance_animation(0.0)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0)
		KEY_R:
			replay()
		KEY_S:
			slow = not slow
		KEY_M:
			manual = not manual
			replay()
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			ChatBubbleFactory.refresh_panel_colors()
			color = Colors.app_background
			effect.advance_animation(0.0)
		KEY_F:
			finish("Failed")
		KEY_ESCAPE:
			gdf.shutdown()
	pass
