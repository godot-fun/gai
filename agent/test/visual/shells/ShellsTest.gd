static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SHELLS)
	assert(effect is Shells)
	effect.free()
	pass


## One loop is one mass-loss period, so the phase wraps and every shell keeps the same shape.
func phase_wraps_one_loop_period_test() -> void:
	var effect := make_effect()
	assert(is_equal_approx(effect.phase, 0.0))
	effect.step(Shells.LOOP_SECONDS * 0.25)
	assert(is_equal_approx(effect.phase, 0.25))
	effect.step(Shells.LOOP_SECONDS * 0.9)
	assert(is_equal_approx(effect.phase, 0.15))
	effect.free()
	pass


## The shader must build every shell from its own age, which is what makes the loop seamless.
func shader_derives_shells_from_age_test() -> void:
	var source: String = Shells.SHELLS_SHADER.code
	assert(source.contains("float age = k + phase;"))
	assert(source.contains("if (k > shell_number)"))
	assert(source.contains("smoothstep(0.0, 0.8, age)"))
	assert(source.contains("1.0 - smoothstep(0.7, 1.0, life)"))
	pass


## The reference renders in a y-up texture space; without the flip the whole nebula is mirrored.
static func nebula_is_flipped_into_godot_uv_test() -> void:
	var source: String = Shells.SHELLS_SHADER.code
	assert(source.contains("vec2 uv = vec2(UV.x, 1.0 - UV.y);"))
	# A tool anchor arrives as viewport UV, so its jet has to be converted in the same space.
	assert(source.contains("vec2(spot.x - 0.5, 0.5 - spot.y)"))
	pass


## Every constant of the reference shell rule survives the port.
static func shader_keeps_the_reference_rule_test() -> void:
	var source: String = Shells.SHELLS_SHADER.code
	assert(source.contains("float age = k + phase;"))
	assert(source.contains("vec2 offset = 0.008 * age"))
	# The bend of the ring is the reference's 0.14, widened slightly by the load on the run.
	assert(source.contains("float bend = 0.14 + 0.06 * activity;"))
	assert(source.contains("warp(direction * 1.3 + age * 0.3, vec2(0.0)) - 0.5)"))
	assert(source.contains("float width = 0.012 + 0.02 * life;"))
	assert(source.contains("float birth = smoothstep(0.0, 0.8, age);"))
	assert(source.contains("float death = 1.0 - smoothstep(0.7, 1.0, life);"))
	assert(source.contains("exp(-pow(radius / 0.42, 3.0))"))
	assert(source.contains("smoothstep(0.12, 0.75, density)"))
	pass


## Dark themes keep the reference swatches untouched; a neon floor would pink the crimson.
func palette_matches_the_reference_test() -> void:
	assert(Shells.SHELL_COLD_COLOR == Color(0.60, 0.04, 0.10))
	assert(Shells.SHELL_HOT_COLOR == Color(0.90, 0.30, 0.05))
	assert(Shells.FOG_COLOR == Color(0.05, 0.62, 0.62))
	assert(Shells.CORE_COLOR == Color(0.95, 0.38, 0.42))
	assert(Shells.HOT_CORE_COLOR == Color(0.30, 0.65, 1.0))
	var effect := make_effect()
	effect.update_theme_presentation()
	if ThemeColor.is_dark_theme():
		assert(effect.shell_material.get_shader_parameter("shell_cold") == Shells.SHELL_COLD_COLOR)
		assert(effect.shell_material.get_shader_parameter("spark_tint") == Shells.HOT_CORE_COLOR)
	else:
		# On paper the same swatches are compressed into the ink band instead.
		assert(effect.shell_material.get_shader_parameter("shell_cold") == VisualColor.ink_color(Shells.SHELL_COLD_COLOR, 0.0, 1.2, 0.68))
	effect.free()
	pass


## A new run draws its own star, so two runs never share the same nebula.
func agent_start_draws_a_fresh_seed_test() -> void:
	var effect := make_effect()
	assert(effect.nebula_seed >= float(Shells.SEED_MIN))
	assert(effect.nebula_seed <= float(Shells.SEED_MAX))
	assert(is_equal_approx(effect.nebula_seed, floorf(effect.nebula_seed)))
	effect.on_agent_start(1)
	assert(effect.nebula_seed >= float(Shells.SEED_MIN) and effect.nebula_seed <= float(Shells.SEED_MAX))
	assert(is_equal_approx(effect.phase, 0.0))
	assert(effect.spots.is_empty())
	effect.free()
	pass


## Streaming thickens the gas and the pressure decays on its own once the reply stops.
func streaming_pressure_builds_and_decays_test() -> void:
	var effect := make_effect()
	effect.on_message_update(1, "a sentence of the reply", OpenAiClient.STREAM_KIND_CONTENT)
	var streamed := effect.activity
	assert(streamed > 0.0)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.activity, streamed))
	effect.step(1.0 / 60.0)
	assert(effect.activity < streamed)
	effect.step(10.0)
	assert(is_equal_approx(effect.activity, 0.0))
	effect.free()
	pass


## Finishing a message churns the gas a little harder and throws nothing at the centre: any extra
## brightness there would read as a regular blink rather than as the rhythm of the shells.
func message_complete_never_brightens_the_core_test() -> void:
	var effect := make_effect()
	var before := effect.activity
	effect.on_message_complete(1, OpenAiUsage.new())
	assert(effect.activity > before)
	assert(effect.spots.is_empty())
	# Nothing in the gas pass can pulse the emission any more.
	var source: String = Shells.SHELLS_SHADER.code
	assert(not source.contains("flare"))
	assert(source.contains("shell_hue * density * 0.95"))
	assert(not Shells.SHELLS_SHADER.code.contains("EMISSION_GAIN = 1.15"))
	effect.free()
	pass


## Each tool call throws its jet at that tool's own anchor and merges with its own repeat.
func tool_call_throws_one_jet_per_anchor_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "a", "bash", {})
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(SimulationEffect.tool_anchor("bash")))
	effect.step(1.0)
	effect.on_tool_execution_start(1, "b", "bash", {})
	assert(effect.spots.size() == 1)
	assert(is_equal_approx(effect.spots[0].age, 0.0))
	effect.free()
	pass


## A failing tool shifts the nebula to the error tint and scatters extra jets.
func failing_tool_tints_the_nebula_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "call", "grep", {})
	var failed := AgentToolResult.new()
	failed.is_error = true
	effect.on_tool_execution_end(1, "call", "grep", failed)
	assert(is_equal_approx(effect.failure_tint, 1.0))
	assert(effect.spots.size() > 1)
	effect.step(1.0)
	assert(effect.failure_tint < 1.0)
	effect.free()
	pass


## A tool that was never seen starting still gets its jet when its result arrives.
func tool_result_without_start_still_throws_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.new())
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(SimulationEffect.tool_anchor("read")))
	effect.free()
	pass


## Jets expand and expire, so a long run never keeps yesterday's tools lit.
func jets_expire_and_stay_capped_test() -> void:
	var effect := make_effect()
	for index in range(Shells.MAX_SPOTS + 4):
		effect.spawn_spot(Vector2(0.05 + 0.07 * float(index), 0.5), 1.0)
	assert(effect.spots.size() == Shells.MAX_SPOTS)
	effect.step(Shells.SPOT_LIFE_SECONDS + 0.1)
	assert(effect.spots.is_empty())
	effect.free()
	pass


## The shader receives the loop phase, the seed and the jets through one parameter push.
func shader_state_is_pushed_test() -> void:
	var effect := make_effect()
	effect.nebula_seed = 42.0
	effect.on_tool_execution_start(1, "call", "write", {})
	effect.apply_shader_state()
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("seed"), 42.0))
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("phase"), effect.phase))
	assert(effect.shell_material.get_shader_parameter("spot_count") == 1)
	var shapes: PackedVector4Array = effect.shell_material.get_shader_parameter("spot_shape")
	assert(shapes.size() == Shells.MAX_SPOTS)
	assert(Vector2(shapes[0].x, shapes[0].y).is_equal_approx(SimulationEffect.tool_anchor("write")))
	effect.free()
	pass


## The sky is a full-resolution field in the composite, drifting and twinkling on its own clock,
## with many more stars than the single layer the reference drew inside the gas pass.
func star_field_lives_in_the_composite_test() -> void:
	assert(not Shells.SHELLS_SHADER.code.contains("starfield"))
	var source: String = Shells.COMPOSITE_SHADER.code
	assert(source.contains("star_layer"))
	assert(source.contains("STAR_DRIFT"))
	assert(source.contains("star_time * (0.25 + gate * 1.6)"))
	# Every depth layer drifts at its own speed, so the field has parallax.
	assert(source.contains("star_time * STAR_DRIFT * depth"))
	pass


## The sky keeps its own clock: it never jumps when the nebula loop wraps, and restarts per run.
func star_clock_advances_and_resets_test() -> void:
	var effect := make_effect()
	effect.step(1.5)
	assert(is_equal_approx(effect.star_time, 1.5))
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.star_time, 0.0))
	effect.free()
	pass


## The composite receives the sky clock and seed every frame; light themes switch the sky off.
func star_state_is_pushed_test() -> void:
	var effect := make_effect()
	effect.nebula_seed = 42.0
	effect.star_time = 12.5
	effect.apply_star_state()
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_time"), 12.5))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_seed"), 42.0))
	effect.update_theme_presentation()
	var expected := Shells.DARK_STAR_STRENGTH if ThemeColor.is_dark_theme() else 0.0
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_strength"), expected))
	effect.free()
	pass


## The nebula is added over the screen on dark themes and blended in as ink on light ones.
func theme_presentation_picks_the_blend_test() -> void:
	var effect := make_effect()
	effect.update_theme_presentation()
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("glow_gain"), Shells.DARK_GLOW_GAIN))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("ink_strength"), Shells.LIGHT_INK_STRENGTH))
	var source: String = Shells.COMPOSITE_SHADER.code
	# The composite keeps the screen and only adds the emission, which keeps the chat legible.
	assert(source.contains("hint_screen_texture"))
	assert(source.contains("screen + emission"))
	assert(source.contains("nebula.rgb + stars"))
	assert(source.contains("mix(screen, nebula.rgb"))
	effect.free()
	pass


## The gas is several hundred noise samples per pixel, so it runs offscreen at a fraction of the
## window size and never touches the screen; only the cheap composite reads it.
func gas_runs_offscreen_at_a_fraction_of_the_window_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1000.0, 800.0)
	effect.update_render_size()
	assert(effect.nebula_viewport.size == Vector2i(500, 400))
	assert(effect.nebula_surface.size == Vector2(500.0, 400.0))
	assert(is_equal_approx(effect.shell_material.get_shader_parameter("render_size").x, 500.0))
	assert(not Shells.SHELLS_SHADER.code.contains("hint_screen_texture"))
	assert(Shells.SHELLS_SHADER.code.contains("blend_disabled"))
	effect.free()
	pass


## The gas only re-renders on demand: the composite keeps showing the last texture in between.
func gas_renders_on_demand_test() -> void:
	var effect := make_effect()
	effect.nebula_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	effect.render_nebula()
	assert(effect.nebula_viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	assert(Shells.NEBULA_FRAMES_PER_SECOND < 60.0)
	effect.free()
	pass


static func locale_has_the_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_shells\""))
	pass


func make_effect() -> Shells:
	var effect := Shells.new()
	effect.build_surface()
	return effect
