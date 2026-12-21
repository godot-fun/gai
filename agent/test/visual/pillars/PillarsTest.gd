static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PILLARS)
	assert(effect is Pillars)
	effect.free()
	pass


## The camera returns to the same pose after one flight.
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


## The two passes use the same flight and aspect even for odd viewport sizes.
func volume_and_sky_share_camera_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(577.0, 901.0)
	effect.step(Pillars.LOOP_SECONDS * 0.37)
	effect.update_render_size()
	for material: ShaderMaterial in [effect.gas_material, effect.composite_material]:
		assert(is_equal_approx(material.get_shader_parameter("phase"), 0.37))
		assert(is_equal_approx(material.get_shader_parameter("aspect"), 577.0 / 901.0))
		assert(is_equal_approx(material.get_shader_parameter("loop_seconds"), Pillars.LOOP_SECONDS))
		assert(not material.shader.code.contains("TIME"))
	for key: String in ["eye_local", "eye_far", "lens", "sun_radius", "heading", "solar_axis", "core_time"]:
		var pose: Variant = effect.gas_material.get_shader_parameter(key)
		assert(pose != null and pose == effect.composite_material.get_shader_parameter(key))
	var volume := effect.gas_material.get_shader_parameter("lattice") as ImageTexture3D
	assert(volume != null and volume == Pillars.noise_volume())
	assert(volume.get_depth() == 64)
	effect.free()
	pass


## Follow the actual world-space path. The camera enters and exits once,
## passes through the stellar centre, and never runs the flight backward.
static func pillar_traversal_test() -> void:
	var track: Array = Pillars.FlightPath.PATH
	assert(track.size() == int(Pillars.LOOP_SECONDS) + 1)
	assert(Pillars.FlightPath.FRAMING.size() == int(Pillars.LOOP_SECONDS))
	var previous_z := -INF
	var previous_distance := INF
	var crossings := 0
	var inside_frames := 0
	var centre := Pillars.FlightPath.CORE_SECONDS
	var radius := Pillars.FlightPath.SUN_RADIUS
	for frame in range(roundi(Pillars.LOOP_SECONDS * 60.0)):
		var seconds := float(frame) / 60.0
		var eye := Pillars.FlightPath.sample_track(track, seconds)
		assert(eye.is_finite() and eye.z > previous_z)
		if (previous_distance < radius) != (eye.length() < radius):
			crossings += 1
		if eye.length() < radius:
			inside_frames += 1
			var world := Pillars.FlightPath.ORIGIN + eye * 0.1
			assert(world.distance_to(Vector3(0.095, 0.085, 0.34)) < 0.01)
			if seconds <= centre:
				assert(eye.length() < previous_distance)
			else:
				assert(eye.length() > previous_distance)
		if seconds == centre:
			assert(eye.is_zero_approx())
		previous_z = eye.z
		previous_distance = eye.length()
	assert(crossings == 2 and inside_frames > 15 * 60 and previous_z > 2.0)
	pass


## The gas and particle passes must agree on the radius, axis and time
## even when the flight is scrubbed directly across the collision.
func stellar_clock_and_heading_test() -> void:
	var effect := make_effect()
	for seconds: float in [16.2, 22.5, 30.0, 30.4, 32.7, 0.0]:
		effect.phase = seconds / Pillars.LOOP_SECONDS
		effect.apply_shader_state()
		for shader: ShaderMaterial in [effect.gas_material, effect.composite_material]:
			var heading: Vector2 = shader.get_shader_parameter("heading")
			assert(heading.is_normalized())
			assert(is_equal_approx(shader.get_shader_parameter("core_time"), seconds - Pillars.FlightPath.CORE_SECONDS))
			assert(is_equal_approx(shader.get_shader_parameter("sun_radius"), Pillars.FlightPath.SUN_RADIUS))
			if seconds == Pillars.FlightPath.CORE_SECONDS:
				var eye: Vector3 = shader.get_shader_parameter("eye_local")
				assert(eye.is_zero_approx() and heading.y > 0.45)
			if seconds == 0.0:
				assert(heading == Vector2.RIGHT)
	effect.free()
	pass


## The foreground is behind the lens by the join. Test the distant view and
## lens on both sides, including an exact endpoint requested by a scrub.
func vista_wrap_test() -> void:
	var effect := make_effect()
	effect.apply_shader_state()
	var start: Vector3 = effect.gas_material.get_shader_parameter("eye_far")
	var lens: Vector4 = effect.gas_material.get_shader_parameter("lens")
	effect.phase = 1.0 - 0.000001
	effect.apply_shader_state()
	var end: Vector3 = effect.gas_material.get_shader_parameter("eye_far")
	var end_lens: Vector4 = effect.gas_material.get_shader_parameter("lens")
	assert(start.distance_to(end) < 0.0001 and lens.distance_to(end_lens) < 0.0001)
	Pillars.FlightPath.apply(1.0, effect.gas_material, effect.composite_material)
	assert(effect.gas_material.get_shader_parameter("eye_far") == start)
	effect.free()
	pass


func palette_is_bound_to_the_gas_pass_test() -> void:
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


## Streaming lights the ionised rim, but the pressure is chased and never steps in one frame: the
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
	# Exposure changes stay local to the front, never entering the coverage mask.
	for line: String in source.split("\n"):
		var code := line.get_slice("//", 0)
		if code.contains("activity") or code.contains("flare"):
			assert(line.contains("uniform") or line.contains("front_tint.rgb * front"))
	pass


## A finished message illuminates existing material without igniting another star.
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


func light_echo_completes_and_resets_test() -> void:
	var effect := make_effect()
	effect.on_message_complete(1, OpenAiUsage.new())
	assert(is_zero_approx(effect.echo_age))
	effect.step(Pillars.ECHO_SECONDS * 0.5)
	effect.on_message_complete(1, OpenAiUsage.new())
	effect.apply_shader_state()
	assert(is_equal_approx(effect.gas_material.get_shader_parameter("echo_progress"), 0.5))
	effect.step(Pillars.ECHO_SECONDS)
	assert(is_equal_approx(effect.echo_age, Pillars.ECHO_SECONDS))
	effect.on_message_complete(1, OpenAiUsage.new())
	assert(is_zero_approx(effect.echo_age))
	effect.on_agent_start(2)
	assert(is_equal_approx(effect.echo_age, Pillars.ECHO_SECONDS))
	effect.free()
	pass


## Each tool call ignites its young star at that tool's own anchor and merges with its own repeat.
func tool_call_ignites_one_star_per_anchor_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "a", "bash", {})
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(SimulationEffect.tool_anchor("bash")))
	effect.step(1.0)
	var previous := effect.spots[0].shape()
	assert(previous.w > 0.0)
	effect.on_tool_execution_start(1, "b", "bash", {})
	assert(effect.spots.size() == 1)
	assert(is_equal_approx(effect.spots[0].age, 0.0))
	assert(effect.spots[0].shape().is_equal_approx(previous))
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
	assert(shapes[0].z > 0.0 and is_zero_approx(shapes[0].w))
	effect.step(Pillars.SPOT_IGNITION_SECONDS)
	effect.apply_shader_state()
	var lit: PackedVector4Array = effect.composite_material.get_shader_parameter("spot_shape")
	assert(lit[0].w > 0.0 and lit[0].z > shapes[0].z)
	assert(lit == effect.gas_material.get_shader_parameter("spot_shape"))
	effect.step(Pillars.SPOT_LIFE_SECONDS)
	effect.apply_shader_state()
	assert(effect.composite_material.get_shader_parameter("spot_count") == 0)
	assert(effect.gas_material.get_shader_parameter("spot_count") == 0)
	assert(Vector2(shapes[0].x, shapes[0].y).is_equal_approx(SimulationEffect.tool_anchor("write")))
	effect.free()
	pass


## The sky is a full-resolution field in the composite. Fine stars keep constant energy and stay close
## to one pixel wide; only the sparse giants dim slightly, avoiding additive subpixel flashes.
func star_field_lives_in_the_composite_test() -> void:
	assert(not Pillars.PILLARS_SHADER.code.contains("starfield"))
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(source.contains("star_layer"))
	assert(source.contains("star_time * rate"))
	assert(source.contains("floor(1.0 + gate / density * 2.0) / loop_seconds"))
	assert(source.contains("if (twinkle_amount > 0.0)"))
	assert(source.contains("twinkle -= twinkle_amount"))
	# The three dense layers do not twinkle; only the sparse giants have a restrained 5% envelope.
	assert(source.count("0.0, cool, warm)") == 3)
	assert(source.count("0.05, cool, warm)") == 1)
	assert(source.contains("beacon(delta, tint"))
	assert(source.contains("brightness * taper"))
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
	assert(source.contains("opacity * lit * fade"))
	assert(source.contains("BRIGHT_EMISSION_REDUCTION * lit"))
	assert(source.contains("screen * (1.0 - absorption) + emission"))
	pass


## One global composition mode preserves the relative coverage of glyph and border pixels. It is
## selected once at construction and does not introduce a second palette or a theme listener.
func text_uses_one_background_composition_mode_test() -> void:
	var source: String = Pillars.COMPOSITE_SHADER.code
	assert(not source.contains("surrounding_luminance"))
	assert(not source.contains("fwidth("))
	assert(source.contains("detail_mask(SCREEN_UV, SCREEN_PIXEL_SIZE, screen)"))
	var effect := make_effect()
	var expected := 0.0 if ThemeColor.is_dark_theme() else 1.0
	assert(is_equal_approx(effect.composite_material.get_shader_parameter("bright_background"), expected))
	var script_source := FileAccess.get_file_as_string("res://agent/views/visuals/pillars/Pillars.gd")
	assert(not script_source.contains("theme_changed.connect"))
	effect.free()
	pass


## The turbulent gas pass runs offscreen. Only the full-resolution composite reads the screen.
func gas_starts_native_and_caps_at_4k_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1000.0, 800.0)
	effect.update_render_size()
	assert(effect.nebula_viewport.size == Vector2i(1000, 800))
	assert(effect.nebula_surface.size == effect.size)
	effect.size = Vector2(7680, 4320)
	effect.update_render_size()
	assert(effect.nebula_viewport.size == Vector2i(3840, 2160))
	assert(is_equal_approx(effect.gas_material.get_shader_parameter("render_size").x, 3840.0))
	assert(effect.composite_material.get_shader_parameter("render_size") == effect.size)
	assert(not Pillars.PILLARS_SHADER.code.contains("hint_screen_texture"))
	assert(Pillars.PILLARS_SHADER.code.contains("blend_disabled"))
	effect.free()
	pass


func sustained_load_only_scales_the_volume_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1200.0, 720.0)
	effect.update_render_size()
	effect.adapt_resolution(0.5)
	assert(is_equal_approx(effect.volume_scale, 1.0))
	for i in range(24):
		effect.adapt_resolution(1.0 / 30.0)
	assert(is_equal_approx(effect.volume_scale, 0.8))
	assert(effect.nebula_viewport.size == Vector2i(960, 576))
	assert(effect.composite_material.get_shader_parameter("render_size") == effect.size)
	for i in range(80):
		effect.adapt_resolution(0.01)
	assert(is_equal_approx(effect.volume_scale, 0.8))
	for i in range(340):
		effect.adapt_resolution(0.01)
	assert(is_equal_approx(effect.volume_scale, 1.0))
	for i in range(250):
		effect.adapt_resolution(1.0 / 20.0)
	assert(is_equal_approx(effect.volume_scale, 0.4))
	effect.free()
	pass


func vsync_recovers_detail_and_backs_off_after_a_failed_upgrade_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1200.0, 720.0)
	for frame in range(25):
		effect.adapt_resolution(1.0 / 30.0)
	assert(is_equal_approx(effect.volume_scale, 0.8))
	for frame in range(4 * 48):
		effect.adapt_resolution(1.0 / 60.0)
	assert(effect.nebula_viewport.size == Vector2i(1200, 720))
	# If native draws too slowly, avoid bouncing back every three seconds.
	for frame in range(25):
		effect.adapt_resolution(1.0 / 30.0)
	for frame in range(8 * 48):
		effect.adapt_resolution(1.0 / 60.0)
	assert(effect.nebula_viewport.size == Vector2i(960, 576))
	for frame in range(13 * 48):
		effect.adapt_resolution(1.0 / 60.0)
	assert(effect.nebula_viewport.size == Vector2i(1200, 720))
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
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_pillars\""))
	pass


## Exercise the F6 preview independently from the agent event bus.
func preview_pose_and_interaction_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.disable_3d = true
	tree.root.add_child(viewport)
	var demo := preload("res://agent/test/visual/pillars/PillarsPreview.tscn").instantiate()
	viewport.add_child(demo)
	var effect := demo.get_node("Pillars") as Pillars
	assert(effect.visible and effect.is_processing())
	press_key(viewport, KEY_SPACE)
	assert(not effect.is_processing())
	press_key(viewport, KEY_3)
	assert(is_equal_approx(effect.star_time, 11.7))
	press_key(viewport, KEY_5)
	assert(is_equal_approx(effect.star_time, 15.88))
	press_key(viewport, KEY_7)
	assert(is_equal_approx(effect.star_time, 23.88))
	press_key(viewport, KEY_9)
	assert(is_equal_approx(effect.star_time, 28.42))
	press_key(viewport, KEY_0)
	assert(is_equal_approx(effect.star_time, 30.51))
	press_key(viewport, KEY_S)
	assert(effect.playback_rate == 0.25)
	press_key(viewport, KEY_S)
	assert(effect.playback_rate == 1.0)
	assert(not effect.is_processing())
	press_key(viewport, KEY_1)
	press_key(viewport, KEY_LEFT)
	assert(is_equal_approx(effect.star_time, Pillars.LOOP_SECONDS - 1.0 / 60.0))
	press_key(viewport, KEY_RIGHT)
	assert(is_zero_approx(effect.phase))
	var press := InputEventMouseButton.new()
	press.position = Vector2(128.0, 160.0)
	press.button_index = MOUSE_BUTTON_RIGHT
	press.button_mask = MOUSE_BUTTON_MASK_RIGHT
	press.pressed = true
	viewport.push_input(press, true)
	assert(is_equal_approx(effect.phase, 0.2))
	var scrub := InputEventMouseMotion.new()
	scrub.position = Vector2(400.0, 160.0)
	scrub.button_mask = MOUSE_BUTTON_MASK_RIGHT
	viewport.push_input(scrub, true)
	assert(is_equal_approx(effect.phase, 0.625) and not effect.is_processing())
	press.position = scrub.position
	press.button_mask = 0
	press.pressed = false
	viewport.push_input(press, true)
	assert(effect.spots.is_empty())
	assert(is_equal_approx(effect.star_time, effect.phase * Pillars.LOOP_SECONDS))
	press_key(viewport, KEY_ENTER)
	assert(is_zero_approx(effect.echo_age) and effect.is_processing())
	press_key(viewport, KEY_R)
	assert(is_zero_approx(effect.phase) and effect.spots.is_empty())
	var click := InputEventMouseButton.new()
	click.position = Vector2(160.0, 180.0)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	viewport.push_input(click, true)
	assert(effect.spots.size() == 1)
	assert(effect.spots[0].center.is_equal_approx(Vector2(0.25, 0.5)))
	viewport.queue_free()
	pass


func press_key(viewport: SubViewport, keycode: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	viewport.push_input(key, true)
	key.pressed = false
	viewport.push_input(key, true)
	pass


## With a graphics device, check the actual composite and loop seam on a fixed sky.
## Headless Godot has no framebuffer, so its tests exercise the shader bindings above.
func rendered_nebula_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	var background := ColorRect.new()
	background.size = viewport.size
	background.color = Color.BLACK
	viewport.add_child(background)
	var effect := Pillars.new()
	background.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	effect.nebula_seed = 42.0
	effect.composite_material.set_shader_parameter("bright_background", 0.0)
	var first := await capture_frame(viewport, effect)
	for frame in range(roundi(Pillars.LOOP_SECONDS * 60.0)):
		effect.step(1.0 / 60.0)
	assert(is_zero_approx(effect.phase))
	var wrapped := await capture_frame(viewport, effect)
	effect.activity = 1.0
	effect.flare = 1.0
	var active := await capture_frame(viewport, effect)
	var warm := 0
	var cool := 0
	var changed := 0
	for y in range(0, first.get_height(), 3):
		for x in range(0, first.get_width(), 3):
			var pixel := first.get_pixel(x, y)
			if pixel.r > pixel.b + 0.1:
				warm += 1
			if pixel.b > pixel.r + 0.1:
				cool += 1
			assert(absf(pixel.get_luminance() - wrapped.get_pixel(x, y).get_luminance()) < 0.01)
			if active.get_pixel(x, y).get_luminance() > pixel.get_luminance() + 0.04:
				changed += 1
	assert(warm > 100 and cool > 100)
	assert(changed > 10 and changed < 3600)
	effect.activity = 0.0
	effect.flare = 0.0
	effect.step(0.5 * Pillars.LOOP_SECONDS)
	var approach := await capture_frame(viewport, effect)
	var moving := 0
	for y in range(0, first.get_height(), 5):
		for x in range(0, first.get_width(), 5):
			if absf(first.get_pixel(x, y).get_luminance() - approach.get_pixel(x, y).get_luminance()) > 0.08:
				moving += 1
	assert(moving > 400)
	effect.spawn_spot(Vector2(0.25, 0.5), 1.0)
	effect.step(Pillars.SPOT_IGNITION_SECONDS)
	var ignition := await capture_frame(viewport, effect)
	assert(ignition.get_pixel(120, 135).get_luminance() > 0.8)
	effect.spots.clear()
	background.color = Color.WHITE
	effect.composite_material.set_shader_parameter("bright_background", 1.0)
	var light := await capture_frame(viewport, effect)
	var darkest := 1.0
	for y in range(160, light.get_height(), 4):
		for x in range(0, light.get_width(), 4):
			darkest = minf(darkest, light.get_pixel(x, y).get_luminance())
	assert(darkest > 0.35 and darkest < 0.8)
	effect.modulate.a = 0.5
	var middle := await capture_frame(viewport, effect)
	for y in range(0, light.get_height(), 12):
		for x in range(0, light.get_width(), 12):
			var expected := light.get_pixel(x, y).lerp(Color.WHITE, 0.5)
			assert(absf(expected.get_luminance() - middle.get_pixel(x, y).get_luminance()) < 0.025)
	effect.modulate.a = 0.0
	var faded := await capture_frame(viewport, effect)
	assert(faded.get_pixel(80, 220).get_luminance() > 0.99)
	viewport.queue_free()
	pass


## Sample the visible reveal, transit, close pass and cold exit on a real
## graphics device. Pixel counts use broad ranges to tolerate GPU precision.
func rendered_flight_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	var preview := preload("res://agent/test/visual/pillars/PillarsPreview.tscn").instantiate()
	viewport.add_child(preview)
	var effect := preview.get_node("Pillars") as Pillars
	effect.set_process(false)
	preview.seek(8.55)
	var inlet := await capture_frame(viewport, effect)
	preview.seek(11.7)
	var reveal := await capture_frame(viewport, effect)
	preview.seek(13.8)
	var transit := await capture_frame(viewport, effect)
	preview.seek(15.88)
	var limb := await capture_frame(viewport, effect)
	preview.seek(34.65)
	var outlet := await capture_frame(viewport, effect)
	var deep_shadow := 0
	var hot := 0
	var plasma := 0
	var blue := 0
	for y in range(0, 270, 3):
		for x in range(0, 480, 3):
			if inlet.get_pixel(x, y).get_luminance() < 0.17:
				deep_shadow += 1
			var lit := reveal.get_pixel(x, y)
			if lit.r > 0.8 and lit.g > 0.35 and lit.b < 0.73:
				hot += 1
			var solar := limb.get_pixel(x, y)
			if solar.r > 0.76 and solar.r > solar.b + 0.25:
				plasma += 1
			var ice := outlet.get_pixel(x, y)
			if ice.b > ice.r + 0.09:
				blue += 1
	assert(deep_shadow > 6000 and hot > 80)
	assert(plasma > 5000 and blue > 1300)
	assert(transit.get_pixel(286, 153).get_luminance() < 0.37)
	assert(transit.get_pixel(250, 150).r > 0.8)
	viewport.size = Vector2i(270, 480)
	preview.seek(13.8)
	var portrait := await capture_frame(viewport, effect)
	assert(portrait.get_pixel(155, 255).get_luminance() < 0.43)
	assert(portrait.get_pixel(102, 255).r > 0.75)
	viewport.queue_free()
	pass


## Check the two pressure fronts, the brief ignition, and the returning
## colour. Seeking back to the pinch must give the same image after impact.
func rendered_ignition_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SubViewport.new()
	viewport.size = Vector2i(480, 270)
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(viewport)
	var demo := preload("res://agent/test/visual/pillars/PillarsPreview.tscn").instantiate()
	viewport.add_child(demo)
	var effect := demo.get_node("Pillars") as Pillars
	effect.set_process(false)
	demo.seek(18.62)
	var plunge := await capture_frame(viewport, effect)
	demo.seek(23.88)
	var distant_core := await capture_frame(viewport, effect)
	demo.seek(26.7)
	var near_core := await capture_frame(viewport, effect)
	demo.seek(28.42)
	var pinch := await capture_frame(viewport, effect)
	demo.seek(Pillars.FlightPath.CORE_SECONDS)
	var impact := await capture_frame(viewport, effect)
	demo.seek(30.51)
	var release := await capture_frame(viewport, effect)
	demo.seek(28.42)
	var scrubbed := await capture_frame(viewport, effect)
	var fire := 0
	var distant_area := 0
	var near_area := 0
	var warm := 0
	var cold := 0
	var light := 0
	var blue := 0
	for y in range(0, 270, 4):
		for x in range(0, 480, 4):
			var p := plunge.get_pixel(x, y)
			var a := pinch.get_pixel(x, y)
			var b := release.get_pixel(x, y)
			assert(absf(a.get_luminance() - scrubbed.get_pixel(x, y).get_luminance()) < 0.012)
			if p.r - p.b > 0.18:
				fire += 1
			if is_core_light(distant_core.get_pixel(x, y)):
				distant_area += 1
			if is_core_light(near_core.get_pixel(x, y)):
				near_area += 1
			if a.r - a.b > 0.2:
				warm += 1
			if a.b - a.r > 0.2:
				cold += 1
			if impact.get_pixel(x, y).get_luminance() > 0.72:
				light += 1
			if b.b > b.r + 0.16:
				blue += 1
	assert(fire > 1900 and warm > 700 and cold > 700)
	# The blue-white core must grow across the frame before the two flows close.
	assert(distant_area > 200 and near_area > 3 * distant_area)
	assert(light > 6000 and blue > 1000)
	viewport.size = Vector2i(270, 480)
	demo.seek(28.42)
	var tall := await capture_frame(viewport, effect)
	assert(tall.get_pixel(135, 240).get_luminance() > 0.49)
	var left_fire := 0
	var right_ice := 0
	for y in range(0, 480, 4):
		for x in range(0, 135, 4):
			var left := tall.get_pixel(x, y)
			var right := tall.get_pixel(269 - x, y)
			if left.r - left.b > 0.2:
				left_fire += 1
			if right.b - right.r > 0.2:
				right_ice += 1
	assert(left_fire > 300 and right_ice > 300)
	viewport.queue_free()
	pass


static func is_core_light(pixel: Color) -> bool:
	return pixel.b > 0.8 and pixel.g > 0.67 and pixel.r > 0.49


func capture_frame(viewport: SubViewport, effect: Pillars) -> Image:
	effect.apply_star_state()
	effect.render_nebula()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func make_effect() -> Pillars:
	var effect := Pillars.new()
	effect.build_surface()
	return effect
