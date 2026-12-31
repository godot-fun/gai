extends ColorRect

## Standalone rehearsal for rare carries and tool rollbacks. Run this scene
## with F6. Space pauses. Comma/period step back/forward, 1–6 jump to
## cues. 7/8 freeze at the impacts, 9/0 at the two lead lunges.
## Q/W inspect the claw marks, E/R ride each spine. T holds the finished
## dial in eclipse, Y catches the wave as it reaches the lens.
## A shows the connected cracks, D the broken glass. Z/X/C isolate
## the twin entry and each close pass. V/B/N repeat with the other lead.
## S toggles quarter speed, L changes the light and Esc exits.
## This scene uses synthetic events and never starts a live session.
const STEP := 1.0 / 60.0
const SUBSTEPS := 4
const FRAMES := 1560
const FIRST := 324
const SECOND := 938
const Motion := Abacus.Instrument.DialMotion
const PEAK := roundi(Motion.CREST / STEP)
const ECLIPSE := roundi((Motion.WIND_UP + Motion.HOLD * 0.5) / STEP)
const WAVE := roundi((Motion.TRANSIT - 0.15) / STEP)
const SWIPE := 56
const PASSING := 303
const CLOSE_UP := 44
const WEB := 89
const SHATTER := roundi(Motion.TRANSIT / STEP)
const TANDEM := 226
const LEADER := 258
const REPLY := 358
const STILLS := {
	KEY_7: FIRST + PEAK, KEY_8: SECOND + PEAK,
	KEY_9: FIRST + CLOSE_UP, KEY_0: SECOND + CLOSE_UP,
	KEY_Q: FIRST + SWIPE, KEY_W: SECOND + SWIPE,
	KEY_E: FIRST + PASSING, KEY_R: SECOND + PASSING,
	KEY_T: FIRST + ECLIPSE, KEY_Y: FIRST + WAVE,
	KEY_A: FIRST + WEB, KEY_D: FIRST + SHATTER,
	KEY_Z: FIRST + TANDEM, KEY_X: FIRST + LEADER, KEY_C: FIRST + REPLY,
	KEY_V: SECOND + TANDEM, KEY_B: SECOND + LEADER, KEY_N: SECOND + REPLY
}
const CUES := [24, 258, FIRST - 6, 673, SECOND - 18, 1426]
const CHUNK := "A passage of streamed text. "
const SESSION := 1

@onready var effect: Abacus = $Abacus

var frame := 0
var subframe := 0
var elapsed := 0.0
var paused := false
var slow := false
var prepared := false
var initial_theme := ThemeColor.current_theme


func _ready() -> void:
	I18nHelper.init_i18n()
	apply_light(ThemeColor.ThemeEnum.DARK)
	effect.set_process(false)
	effect.on_agent_start(SESSION)
	effect.set_visual_visible(true, true)
	while effect.warmup != null or not effect.models_ready():
		await get_tree().process_frame
	prepared = true
	seek(0)
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = initial_theme
	ThemeColor.refresh_derived_colors()
	pass


func apply_light(theme_mode: ThemeColor.ThemeEnum) -> void:
	ThemeColor.current_theme = theme_mode
	ThemeColor.refresh_derived_colors()
	color = Colors.app_background
	effect.on_theme_changed()
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not prepared:
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_COMMA:
			paused = true
			seek(maxi(0, frame - 1), subframe if frame > 0 else 0)
		KEY_PERIOD:
			paused = true
			tick()
		KEY_S:
			slow = not slow
		KEY_L:
			apply_light(ThemeColor.ThemeEnum.DARK if ThemeColor.is_light_theme() else ThemeColor.ThemeEnum.LIGHT)
		KEY_ESCAPE:
			gdf.shutdown()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			seek(CUES[event.keycode - KEY_1])
		_:
			if not STILLS.has(event.keycode):
				return
			paused = true
			seek(STILLS[event.keycode])
	get_viewport().set_input_as_handled()
	pass


func _process(delta: float) -> void:
	if not prepared:
		return
	if not paused:
		elapsed += minf(delta, 0.1) * (0.25 if slow else 1.0)
		while elapsed >= STEP / SUBSTEPS:
			elapsed -= STEP / SUBSTEPS
			sample_motion()
	# Keep the camera live even on a frozen frame.
	effect.update_view(delta)
	pass


## Replay simulation time without submitting the intermediate views.
func seek(cue: int, fraction: int = 0) -> void:
	elapsed = 0.0
	restart()
	for i in range(cue):
		tick()
	for i in range(fraction):
		sample_motion()
	effect.update_view(0.0)
	pass


func restart() -> void:
	frame = 0
	subframe = 0
	effect.on_agent_start(SESSION)
	effect.set_visual_visible(true, false)
	effect.modulate.a = 0.0
	pass


func tick() -> void:
	for i in range(SUBSTEPS):
		sample_motion()
	pass


## Shoot the fast closing stroke at 240 Hz. Slow playback shows each
## pose at 60 Hz while tool events still run once per original frame.
func sample_motion() -> void:
	if frame >= FRAMES:
		restart()
	if subframe == 0:
		play_events(frame)
	var cursor := frame + float(subframe) / SUBSTEPS
	var enter := cursor * STEP / effect.fade_in_seconds()
	var leave := maxf(0.0, FRAMES - cursor - 1.0) * STEP / effect.fade_out_seconds()
	effect.modulate.a = minf(1.0, minf(enter, leave))
	effect.step_abacus(STEP / SUBSTEPS)
	subframe += 1
	if subframe == SUBSTEPS:
		subframe = 0
		frame += 1
	pass


## No tool is actually invoked. The two large counts make an eight-place
## carry reproducible without waiting for millions of stream updates.
func play_events(i: int) -> void:
	if (i >= 153 and i < 216 and i % 6 == 0) or (i >= 614 and i < 662 and i % 5 == 0):
		effect.on_message_update(SESSION, CHUNK, OpenAiClient.STREAM_KIND_REASONING)
	if (i >= 220 and i < 313) or (i >= 538 and i < 605 and i % 4 == 0):
		effect.on_message_update(SESSION, CHUNK, OpenAiClient.STREAM_KIND_CONTENT)
		if i > 263 and i < 313 and i % 6 == 0:
			effect.on_message_update(SESSION, CHUNK, OpenAiClient.STREAM_KIND_CONTENT)
	match i:
		FIRST:
			effect.on_tool_execution_start(SESSION, "find", "read_file", {} as Dictionary[String, Variant])
		FIRST + PEAK + 22:
			effect.on_tool_execution_end(SESSION, "find", "read_file", AgentToolResult.ok("ok"))
		672:
			effect.set_value(1753)
		704:
			effect.on_tool_execution_start(SESSION, "inspect", "read_file", {} as Dictionary[String, Variant])
		729, 814:
			effect.set_value(1768)
		760:
			effect.on_tool_execution_end(SESSION, "inspect", "read_file", AgentToolResult.error("rollback"))
		852:
			effect.set_value(18_524_679)
		892:
			effect.set_value(99_999_999)
		SECOND:
			effect.on_tool_execution_start(SESSION, "sum", "verify", {} as Dictionary[String, Variant])
		SECOND + PEAK + 22:
			effect.on_tool_execution_end(SESSION, "sum", "verify", AgentToolResult.ok("ok"))
		1430:
			effect.on_agent_end(SESSION, "")
	pass
