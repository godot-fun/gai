static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PILLARS)
	assert(effect is Pillars)
	effect.free()
	pass


## One loop is one orbit of the ionising stars, so the phase wraps and the shadows repeat.
func phase_wraps_one_loop_test() -> void:
	var effect := make_effect()
	assert(is_equal_approx(effect.phase, 0.0))
	effect.step(Pillars.LOOP_SECONDS * 0.25)
	assert(is_equal_approx(effect.phase, 0.25))
	effect.step(Pillars.LOOP_SECONDS * 0.9)
	assert(is_equal_approx(effect.phase, 0.15))
	effect.free()
	pass


## The reference renders in a y-up texture space; without the flip the whole nebula is mirrored.
static func nebula_is_flipped_into_godot_uv_test() -> void:
	var source: String = Pillars.PILLARS_SHADER.code
	assert(source.contains("vec2 uv = vec2(UV.x, 1.0 - UV.y);"))
	# A tool anchor arrives as viewport UV, so its young star has to be converted in the same space.
	assert(source.contains("vec2((spot.x - 0.5) * aspect * FIELD_SCALE, (1.0 - spot.y) * FIELD_SCALE)"))
	pass


## Every constant of the reference photoevaporation rule survives the port.
static func shader_keeps_the_reference_rule_test() -> void:
	var source: String = Pillars.PILLARS_SHADER.code
	# The light marches out of the frame and the optical depth decides what is ionised.
	assert(source.contains("vec2 light = vec2(0.5 * cos(TAU * phase), 3.0 + 0.3 * sin(TAU * phase));"))
	assert(source.contains("vec2 direction = normalize(light - p);"))
	assert(source.contains("tau += knot_field(q) * 0.9 + bank_field(q) * 0.035;"))
	assert(source.contains("float lit = exp(-tau * 1.2);"))
	# The pillars are never drawn: they are what the shadows keep.
	assert(source.contains("bank_field(p) * (1.0 - lit) + knot_field(p) + 0.45 * (gas - 0.5)"))
	assert(source.contains("float dust = body * (0.6 + 0.8 * gas);"))
	assert(source.contains("float ionised = gas * (0.25 + 0.75 * lit)"))
	assert(source.contains("body * (1.0 - body) * 4.0"))
	assert(source.contains("float absorb = exp(-dust * 2.6);"))
	# The reference's tone mapping, kept verbatim.
	assert(source.contains("color / (color + vec3(0.45)) * 1.35"))
	assert(source.contains("pow(color, vec3(0.9))"))
	pass


## The effect always uses the original dark-background swatches.
func palette_matches_the_reference_test() -> void:
	assert(Pillars.AMBER_COLOR == Color(0.90, 0.48, 0.12))
	assert(Pillars.TEAL_COLOR == Color(0.05, 0.50, 0.62))
	assert(Pillars.CRIMSON_COLOR == Color(0.55, 0.06, 0.08))
	assert(Pillars.DUST_COLOR == Color(0.30, 0.11, 0.05))
	assert(Pillars.FRONT_COLOR == Color(1.0, 0.68, 0.38))
	var effect := make_effect()
	assert(effect.gas_material.get_shader_parameter("amber_tint") == Pillars.AMBER_COLOR)
	assert(effect.gas_material.get_shader_parameter("dust_tint") == Pillars.DUST_COLOR)
	effect.free()
	pass


## A new run draws its own gas field, so two runs never share the same nebula.
func agent_start_draws_a_fresh_seed_test() -> void:
	var effect := make_effect()
	assert(effect.nebula_seed >= float(Pillars.SEED_MIN))
	assert(effect.nebula_seed <= float(Pillars.SEED_MAX))
	assert(is_equal_approx(effect.nebula_seed, floorf(effect.nebula_seed)))
	effect.on_agent_start(1)
	assert(effect.nebula_seed >= float(Pillars.SEED_MIN) and effect.nebula_seed <= float(Pillars.SEED_MAX))
	assert(is_equal_approx(effect.phase, 0.0))
	assert(effect.spots.is_empty())
	effect.free()
	pass


## Streaming widens the ionised rim, but the pressure is chased and never steps in one frame: the
## gas fills the frame, so a jump would pulse the whole screen.
func streaming_pressure_is_chased_not_stepped_test() -> void:
	var effect := make_effect()
	effect.on_message_update(1, "a sentence of the reply", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_activity > 0.0)
	assert(is_equal_approx(effect.activity, 0.0))
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.activity, 0.0))
	effect.step(1.0 / 60.0)
	var first := effect.activity
	assert(first > 0.0)
	assert(first < effect.target_activity)
	effect.step(1.0 / 60.0)
	assert(effect.activity > first)
	effect.step(10.0)
	assert(is_equal_approx(effect.activity, 0.0))
	effect.free()
	pass


## No agent event may gain the whole image: that is what made the interface flash.
static func events_never_gain_the_whole_image_test() -> void:
	var source: String = Pillars.PILLARS_SHADER.code
	assert(not source.contains("color *= 1.0 + 0.35 * flare"))
	assert(not source.contains("(1.0 + 0.45 * activity)"))
	# The events do reach the shader, but only through the added rim colour.
	assert(source.contains("front * (0.45 + 0.15 * flare) * (1.0 + 0.2 * activity)"))
	# coverage scales the whole image in the composite, so it must stay event-free.
	assert(source.contains("float front = body * (1.0 - body) * 4.0 * exp(-max(tau - 0.2, 0.0) * 0.6) * gas;"))
	assert(source.contains("clamp(body * 0.85 + ionised * 0.55 + front + spot_light * 0.25, 0.0, 1.0)"))
	pass


## A finished message only flares the ionised front; nothing is ignited where it would blow the
## dust away.
func message_complete_flares_without_igniting_a_star_test() -> void:
	var effect := make_effect()
	effect.on_message_complete(1, OpenAiUsage.new())
	assert(effect.target_flare > 0.0)
	# The visible flare is chased, so it never steps in one frame.
	assert(is_equal_approx(effect.flare, 0.0))
	effect.step(1.0 / 60.0)
	assert(effect.flare > 0.0)
	assert(effect.spots.is_empty())
	effect.free()
	pass


## Each tool call ignites its young star at that tool's own anchor and merges with its own repeat.
func tool_call_ignites_one_star_per_anchor_test() -> void:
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


## A failing tool shifts the nebula to the error tint and scatters extra stars.
func failing_tool_tints_the_nebula_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "call", "grep", {})
	var failed := AgentToolResult.new()
	failed.is_error = true
	effect.on_tool_execution_end(1, "call", "grep", failed)
	# The tint is chased as well: an error must not recolour the whole frame in one frame.
	assert(is_equal_approx(effect.failure_tint, 0.0))
	assert(is_equal_approx(effect.target_failure_tint, 1.0))
	assert(effect.spots.size() > 1)
	effect.step(1.0)
	assert(effect.failure_tint > 0.0 and effect.failure_tint < 1.0)
	effect.free()
	pass


## A tool that was never seen starting still gets its star when its result arrives.
func tool_result_without_start_still_ignites_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_end(1, "call", "read", AgentToolResult.new())
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(SimulationEffect.tool_anchor("read")))
	assert(effect.target_flare > 0.0)
	effect.free()
	pass


## Stars clear their cavity and expire, so a long run never keeps yesterday's tools lit.
func stars_expire_and_stay_capped_test() -> void:
	var effect := make_effect()
	for index in range(Pillars.MAX_SPOTS + 4):
		effect.spawn_spot(Vector2(0.05 + 0.07 * float(index), 0.5), 1.0)
	assert(effect.spots.size() == Pillars.MAX_SPOTS)
	effect.step(Pillars.SPOT_LIFE_SECONDS + 0.1)
	assert(effect.spots.is_empty())
	effect.free()
	pass


## The shader receives the loop phase, the seed and the young stars through one parameter push.
func shader_state_is_pushed_test() -> void:
	var effect := make_effect()
	effect.nebula_seed = 42.0
	effect.on_tool_execution_start(1, "call", "write", {})
	effect.apply_shader_state()
	assert(is_equal_approx(effect.gas_material.get_shader_parameter("seed"), 42.0))
	assert(is_equal_approx(effect.gas_material.get_shader_parameter("phase"), effect.phase))
	assert(effect.gas_material.get_shader_parameter("spot_count") == 1)
	var shapes: PackedVector4Array = effect.gas_material.get_shader_parameter("spot_shape")
	assert(shapes.size() == Pillars.MAX_SPOTS)
	assert(Vector2(shapes[0].x, shapes[0].y).is_equal_approx(SimulationEffect.tool_anchor("write")))
	effect.free()
	pass


## The sky is a full-resolution field in the composite. Fine stars remain static and at least close
## to one pixel wide; only the sparse giants dim slightly, avoiding additive subpixel flashes.
func star_field_lives_in_the_composite_test() -> void:
	assert(not Pillars.PILLARS_SHADER.code.contains("starfield"))
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(source.contains("star_layer"))
	assert(source.contains("star_time * rate"))
	assert(source.contains("floor(1.0 + gate * 2.0) / LOOP_SECONDS"))
	assert(source.contains("if (twinkle_amount > 0.0)"))
	assert(source.contains("twinkle -= twinkle_amount"))
	# The three dense layers do not twinkle; only the sparse giants have a restrained 5% envelope.
	assert(source.contains("150.0, 0.04, 0.8, 0.0"))
	assert(source.contains("80.0, 0.05, 0.9, 0.0"))
	assert(source.contains("35.0, 0.06, 1.0, 0.0"))
	assert(source.contains("15.0, 0.08, 1.15, 0.05"))
	# Four layers of the reference, each at its own grid size.
	for grid: String in ["150.0", "80.0", "35.0", "15.0"]:
		assert(source.contains(grid))
	pass


## Dust swallows the stars behind it, as the reference's optical depth does. A linear falloff
## leaves single-pixel stars alive inside the columns, where they read as flicker, not as sky.
static func dust_swallows_the_stars_test() -> void:
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(source.contains("1.0 - smoothstep(0.15, 0.62, clamp(nebula.a, 0.0, 1.0))"))
	assert(not source.contains("1.0 - 0.9 * clamp(nebula.a"))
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


## The composite receives the sky clock and seed every frame.
func star_state_is_pushed_test() -> void:
	var effect := make_effect()
	effect.nebula_seed = 42.0
	effect.star_time = 12.5
	effect.apply_star_state()
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_time"), 12.5))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_seed"), 42.0))
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("star_strength"), Pillars.DARK_STAR_STRENGTH))
	effect.free()
	pass


## The gas fills the frame, so thin gas only tints the interface: dust, rims and stars keep their
## strength while the open sky steps back towards the dark surface.
static func thin_gas_only_tints_the_screen_test() -> void:
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(source.contains("float presence = 0.35 + 0.65 * smoothstep(0.1, 0.65"))
	assert(source.contains("nebula.rgb * presence + stars"))
	pass


## The dark-background nebula keeps the screen and adds its emission after absorption.
func dark_presentation_uses_emissive_blend_test() -> void:
	var effect := make_effect()
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("glow_gain"), Pillars.DARK_GLOW_GAIN))
	var source: String = Pillars.COMPOSITE_SHADER.code
	# The composite keeps the screen and adds the emission, which keeps the chat legible.
	assert(source.contains("hint_screen_texture"))
	assert(source.contains("+ emission"))
	assert(source.contains("nebula.rgb * presence + stars"))
	assert(not source.contains("light_mode"))
	assert(not source.contains("ink_strength"))
	effect.free()
	pass


## Dark gas is zero emission rather than black paint. Its coverage must absorb a bright screen or
## the whole effect mathematically disappears over white; luma gating preserves the black result.
static func dust_absorbs_bright_backgrounds_test() -> void:
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(source.contains("uniform float bright_background"))
	assert(source.contains("ABSORPTION_COVERAGE_POWER"))
	assert(source.contains("absorption_mask * bright_background * ABSORPTION_STRENGTH * fade"))
	assert(source.contains("BRIGHT_EMISSION_REDUCTION * lit"))
	assert(source.contains("screen * (1.0 - absorption) + emission"))
	pass


## The absorption response preserves black, vanishes with the effect fade and gives thin gas more
## contrast than a linear alpha on white.
static func absorption_response_is_safe_test() -> void:
	assert(is_equal_approx(compute_absorption(1.0, 0.0, 1.0), 0.0))
	assert(is_equal_approx(compute_absorption(1.0, 1.0, 0.0), 0.0))
	assert(is_equal_approx(compute_absorption(1.0, 1.0, 1.0), 0.9))
	assert(compute_absorption(0.2, 1.0, 1.0) > 0.2 * 0.9)
	pass


## One global composition mode preserves the relative coverage of glyph and border pixels. It is
## selected once at construction and does not introduce a second palette or a theme listener.
func text_uses_one_background_composition_mode_test() -> void:
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(not source.contains("surrounding_luminance"))
	assert(not source.contains("fwidth("))
	var effect := make_effect()
	var expected := 0.0 if ThemeColor.is_dark_theme() else 1.0
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("bright_background"), expected))
	var script_source := FileAccess.get_file_as_string("res://agent/views/visuals/pillars/Pillars.gd")
	assert(not script_source.contains("theme_changed.connect"))
	effect.free()
	pass


## The gas marches toward the light for every pixel, so it runs offscreen at a fraction of the
## window size and never touches the screen; only the cheap composite reads it.
func gas_runs_offscreen_at_a_fraction_of_the_window_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1000.0, 800.0)
	effect.update_render_size()
	assert(effect.nebula_viewport.size == Vector2i(500, 400))
	assert(effect.nebula_surface.size == Vector2(500.0, 400.0))
	assert(is_equal_approx(effect.gas_material.get_shader_parameter("render_size").x, 500.0))
	assert(not Pillars.PILLARS_SHADER.code.contains("hint_screen_texture"))
	assert(Pillars.PILLARS_SHADER.code.contains("blend_disabled"))
	effect.free()
	pass


## The gas covers the whole frame, so it re-renders every frame: a slower cadence would step the
## whole screen's brightness, and an interface that steps reads as flicker.
func gas_renders_every_frame_test() -> void:
	var effect := make_effect()
	effect.nebula_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	effect.render_nebula()
	assert(effect.nebula_viewport.render_target_update_mode == SubViewport.UPDATE_ONCE)
	# Nothing in the effect throttles the gas pass any more.
	var script: Script = load("res://agent/views/visuals/pillars/Pillars.gd")
	var constants: Dictionary = script.get_script_constant_map()
	assert(not constants.has("NEBULA_FRAMES_PER_SECOND"))
	effect.free()
	pass


static func locale_has_the_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_pillars\""))
	pass


static func compute_absorption(coverage: float, screen_luma: float, fade: float) -> float:
	var absorption_mask := pow(clampf(coverage, 0.0, 1.0), 0.65)
	return clampf(absorption_mask * screen_luma * 0.9 * fade, 0.0, 0.9)


func make_effect() -> Pillars:
	var effect := Pillars.new()
	effect.build_surface()
	return effect
