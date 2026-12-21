extends ColorRect

## F6 plays synthetic agent events against a clean background. Keys 1–9 hold a form,
## G tours all nine forms, B triggers a tool, Enter ends and R replays. Space pauses, period
## steps one frame, S slows time, T changes the local theme and Escape quits.
enum Playback { DEMO, HOLD, TOUR }

const FIRST_TOOL := 5.0
const TOOL_INTERVAL := 12.5
const TOOL_DURATION := 2.0
const TOUR_START := 14.5
const SHOT_SECONDS := 5.3

@onready var effect: StellarField = $StellarField
var paused := false
var slow := false
var playback := Playback.DEMO
var next_shot := TOUR_START
var next_tool := FIRST_TOOL
var original_theme := ThemeColor.current_theme


func _ready() -> void:
	color = Colors.app_background
	effect.set_process(false)
	replay()
	pass


func _exit_tree() -> void:
	ThemeColor.current_theme = original_theme
	ThemeColor.refresh_derived_colors()
	pass


func replay(mode: Playback = Playback.DEMO) -> void:
	paused = false
	playback = mode
	next_shot = TOUR_START
	next_tool = FIRST_TOOL
	effect.on_agent_start(1)
	effect.on_turn_start(1)
	effect.set_visual_visible(true, false)
	effect.modulate.a = 0.0
	effect.push_uniforms()
	pass


func _process(delta: float) -> void:
	if not paused:
		step_preview(minf(delta, 0.1) * (0.25 if slow else 1.0))
	pass


func step_preview(delta: float) -> void:
	var director := effect.director
	var now := director.time + delta
	if director.ending:
		var fade := (director.end_time + delta - StellarFieldDirector.END_SECONDS) / effect.fade_out_seconds()
		effect.modulate.a = 1.0 - clampf(fade, 0.0, 1.0)
		if fade >= 1.0:
			replay(Playback.TOUR if playback == Playback.TOUR else Playback.DEMO)
			return
	elif playback == Playback.TOUR and now >= TOUR_START:
		advance_tour(now)
	elif playback == Playback.HOLD:
		# Orbit in place without advancing the autopilot.
		director.act_time = StellarFieldDirector.minimum_seconds(StellarFieldDirector.Act.DRIFT)
	else:
		effect.modulate.a = minf(1.0, now / effect.fade_in_seconds())
		if director.time < next_tool and now >= next_tool:
			effect.on_tool_execution_start(1, "preview", "read", {})
		if now >= next_tool + TOOL_DURATION:
			effect.on_tool_execution_end(1, "preview", "read", AgentToolResult.ok("ok"))
			next_tool += TOOL_INTERVAL
		if now < next_tool and now > next_tool - 5.0 and int(now * 12.0) != int(director.time * 12.0):
			var reasoning := next_tool == FIRST_TOOL
			var kind := OpenAiClient.STREAM_KIND_REASONING if reasoning else OpenAiClient.STREAM_KIND_CONTENT
			effect.on_message_update(1, "·".repeat(14), kind)
	effect.advance_animation(delta)
	pass


## Start with the same agent run through the first detonation. Then let the
## director morph the same population directly between the remaining shots.
func advance_tour(now: float) -> void:
	var director := effect.director
	if now >= next_shot:
		if director.form_index == StellarFieldDirector.FORM_ORDER.size() - 1:
			director.finish("")
			return
		next_shot += SHOT_SECONDS
		director.enter_act(StellarFieldDirector.Act.DRIFT)
		director.morph_next()
		director.on_turn_start()
	if director.morph_time >= StellarFieldDirector.MORPH_SECONDS and int(now * 7.0) != int(director.time * 7.0):
		var kind := OpenAiClient.STREAM_KIND_REASONING if director.form_index % 2 == 0 else OpenAiClient.STREAM_KIND_CONTENT
		effect.on_message_update(1, "·".repeat(9), kind)
	pass


func select_form(form: StellarFieldDirector.Form) -> void:
	playback = Playback.HOLD
	effect.on_agent_start(1)
	var director := effect.director
	director.form_index = StellarFieldDirector.FORM_ORDER.find(form)
	director.morph_to(form)
	director.shots_snap(form)
	director.enter_act(StellarFieldDirector.Act.DRIFT)
	# Skip both the initial morph and the opening camera move.
	director.update(StellarFieldDirector.ACT_SECONDS[StellarFieldDirector.Act.BIRTH])
	effect.set_visual_visible(true, false)
	pass


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_9:
		select_form((event.keycode - KEY_0) as StellarFieldDirector.Form)
		return
	match event.keycode:
		KEY_SPACE:
			paused = not paused
		KEY_PERIOD:
			if paused:
				step_preview(1.0 / 60.0)
		KEY_S:
			slow = not slow
		KEY_T:
			ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT if ThemeColor.is_dark_theme() else ThemeColor.ThemeEnum.DARK
			ThemeColor.refresh_derived_colors()
			color = Colors.app_background
			effect.on_theme_changed()
		KEY_B:
			if not effect.director.ending and effect.director.active_tools == 0:
				playback = Playback.DEMO
				next_tool = effect.director.time
				effect.on_tool_execution_start(1, "preview", "read", {})
		KEY_ENTER:
			effect.director.finish("")
		KEY_G:
			replay(Playback.TOUR)
		KEY_R:
			replay()
		KEY_ESCAPE:
			gdf.shutdown()
	pass
