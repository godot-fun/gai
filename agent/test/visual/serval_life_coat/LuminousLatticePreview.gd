extends ColorRect

## F6 runs a local preview without starting a session or writing settings.
## 1–5 jump to wave, crossing, knot, blossom or fan. Left/right click send
## success/error ripples. S toggles quarter speed. Space pauses, period
## steps one full frame, T toggles theme, Enter ends, R restarts.
@onready var effect: ServalLifeCoat = $Lattice
var original_theme := ThemeColor.current_theme
var paused := false
var slow_motion := false


func _ready() -> void:
	color = Colors.app_background
	effect.set_process(false)
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func replay() -> void:
	paused = false
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.modulate.a = 0.0
	pass


func jump_to(phase: float) -> void:
	var keep_paused := paused
	replay()
	paused = keep_paused
	effect.motion.elapsed = 2.5
	effect.motion.flow = phase
	effect.motion.crest = 1.0
	effect.modulate.a = 1.0
	effect.upload_motion()
	pass


func _process(delta: float) -> void:
	if not paused:
		var rate := 0.25 if slow_motion else 1.0
		step_preview(minf(delta, 0.1) * rate, effect.get_local_mouse_position())
	pass


func step_preview(delta: float, local: Vector2) -> void:
	var now := effect.motion.elapsed
	if not effect.motion.finishing:
		# Repeat a short reasoning / tool / streaming sequence at a fixed token rate.
		var tick := int((now + delta) * 10.0)
		if tick != int(now * 10.0):
			var beat := tick % 120
			if beat == 31:
				effect.on_tool_execution_start(1, "preview", "read_file", {})
			elif beat == 46:
				effect.on_tool_execution_end(1, "preview", "read_file", AgentToolResult.ok("ok"))
			elif beat == 104:
				effect.on_message_complete(1, OpenAiUsage.new())
			elif beat < 31 or (beat > 46 and beat < 104):
				var kind := OpenAiClient.STREAM_KIND_REASONING if beat < 31 else OpenAiClient.STREAM_KIND_CONTENT
				effect.on_message_update(1, "·".repeat(24), kind)
	effect.advance_animation(delta, local)
	if effect.motion.finishing:
		effect.modulate.a = 1.0 - effect.motion.release
		if effect.motion.release >= 1.0:
			replay()
	else:
		effect.modulate.a = minf(1.0, effect.motion.elapsed / effect.fade_in_seconds())
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not effect.motion.finishing:
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and effect.size.x > 0.0 and effect.size.y > 0.0:
			var strength := 1.0 if event.button_index == MOUSE_BUTTON_LEFT else -1.0
			effect.motion.ripple(effect.get_local_mouse_position() / effect.size, strength)
			effect.upload_motion()
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1:
			jump_to(1.3)
		KEY_2:
			jump_to(5.95)
		KEY_3:
			jump_to(10.24)
		KEY_4:
			jump_to(16.55)
		KEY_5:
			jump_to(20.30)
		KEY_S:
			slow_motion = not slow_motion
		KEY_SPACE:
			paused = not paused
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0, effect.get_local_mouse_position())
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.on_theme_changed()
		KEY_ENTER:
			paused = false
			effect.on_agent_end(1, "")
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
