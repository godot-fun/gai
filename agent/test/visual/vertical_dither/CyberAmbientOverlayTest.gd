extends RefCounted

## The field is a port of ChatGPT's /cyber canvas, so these tests pin the constants and the ring
## math from the source instead of the visual result. It is not selectable on its own any more: it
## only runs as the backdrop layer of [VerticalLineGlyphDither].


## The class is no longer a toolbar entry, so it must not be reachable through the effect factory.
static func owns_no_visual_type_test() -> void:
	for visual_name: String in VisualControl.Type:
		assert(visual_name != "CYBER_AMBIENT_OVERLAY", "the field is the dither's backdrop, not a type")
	pass


static func glyph_set_matches_source_test() -> void:
	assert(CyberAmbientOverlay.GLYPH_SET == ".:-=+*#%@<>/\\[]{}01")
	assert(CyberAmbientOverlay.GLYPH_SET.length() == 19)
	pass


static func glyph_budget_matches_source_test() -> void:
	# clamp(columns * rows / 72, 56, 180)
	assert(CyberAmbientOverlay.glyph_count_for(0, 0) == CyberAmbientOverlay.MIN_GLYPHS)
	assert(CyberAmbientOverlay.glyph_count_for(40, 20) == CyberAmbientOverlay.MIN_GLYPHS)
	assert(CyberAmbientOverlay.glyph_count_for(147, 83) == 169)
	assert(CyberAmbientOverlay.glyph_count_for(400, 400) == CyberAmbientOverlay.MAX_GLYPHS)
	pass


static func wave_profiles_match_source_test() -> void:
	assert(CyberAmbientOverlay.WAVE_SPEED == ([0.34, 0.28, 0.22] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_SPEED_SPREAD == ([0.12, 0.10, 0.10] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_BAND == ([16.0, 22.0, 30.0] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_BAND_SPREAD == ([6.0, 8.0, 10.0] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_STRENGTH == ([0.6, 0.82, 1.0] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_TARGET == ([0.4, 0.62, 0.85] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_TARGET_SPREAD == ([0.18, 0.18, 0.2] as Array[float]))
	assert(CyberAmbientOverlay.WAVE_COUNT == 3)
	assert(is_equal_approx(CyberAmbientOverlay.CANVAS_OPACITY, 0.72))
	assert(is_equal_approx(CyberAmbientOverlay.STEP_SECONDS, 1.0 / 24.0))
	pass


static func wave_strength_decays_quadratically_test() -> void:
	assert(is_equal_approx(CyberAmbientOverlay.wave_strength(1.0, 0.0, 100.0), 1.0))
	assert(is_equal_approx(CyberAmbientOverlay.wave_strength(1.0, 50.0, 100.0), 0.25))
	assert(is_equal_approx(CyberAmbientOverlay.wave_strength(1.0, 100.0, 100.0), 0.0))
	# A wave that overshoots its target never goes negative or grows again.
	assert(is_equal_approx(CyberAmbientOverlay.wave_strength(0.6, 250.0, 100.0), 0.0))
	pass


static func bottom_mask_matches_the_css_gradient_test() -> void:
	var height := 1000.0
	assert(is_equal_approx(CyberAmbientOverlay.bottom_mask(0.0, height), 1.0))
	assert(is_equal_approx(CyberAmbientOverlay.bottom_mask(700.0, height), 0.98))
	assert(is_equal_approx(CyberAmbientOverlay.bottom_mask(880.0, height), 0.75))
	assert(is_equal_approx(CyberAmbientOverlay.bottom_mask(1000.0, height), 0.0))
	# The mask only ever dims toward the footer.
	var previous := 2.0
	for step in range(21):
		var alpha := CyberAmbientOverlay.bottom_mask(float(step) * 50.0, height)
		assert(alpha <= previous)
		previous = alpha
	pass


static func hsl_color_matches_primary_hues_test() -> void:
	var red := CyberAmbientOverlay.hsl_color(0.0, 1.0, 0.5, 1.0)
	assert(red.is_equal_approx(Color(1.0, 0.0, 0.0, 1.0)))
	var green := CyberAmbientOverlay.hsl_color(120.0, 1.0, 0.5, 1.0)
	assert(green.is_equal_approx(Color(0.0, 1.0, 0.0, 1.0)))
	var blue := CyberAmbientOverlay.hsl_color(240.0, 1.0, 0.5, 1.0)
	assert(blue.is_equal_approx(Color(0.0, 0.0, 1.0, 1.0)))
	# The source lightens lit glyphs to 78% HSL, which must stay close to white instead of a
	# saturated HSV value.
	var pale := CyberAmbientOverlay.hsl_color(200.0, 1.0, 0.78, 1.0)
	assert(pale.get_luminance() > 0.5)
	assert(pale.a == 1.0)
	pass


static func ring_contribution_pushes_glyphs_outward_test() -> void:
	var ripple := CyberAmbientOverlay.Ripple.new()
	ripple.center = Vector2(500.0, 500.0)
	ripple.radius = 100.0
	ripple.band = 20.0
	ripple.base_strength = 1.0
	ripple.strength = 1.0
	var on_crest := CyberAmbientOverlay.ring_contribution(ripple, Vector2(100.0, 0.0))
	assert(on_crest.w > 99.0 and on_crest.w < 101.0)
	assert(on_crest.x > 0.5)
	# Displacement follows the outward unit vector.
	assert(on_crest.y > 0.0)
	assert(is_equal_approx(on_crest.z, 0.0))
	var below_crest := CyberAmbientOverlay.ring_contribution(ripple, Vector2(100.0, 100.0))
	assert(below_crest.y > 0.0)
	assert(below_crest.z > 0.0)
	# Far away from every ring nothing lights up.
	var outside := CyberAmbientOverlay.ring_contribution(ripple, Vector2(400.0, 0.0))
	assert(outside.x < 0.001)
	assert(absf(outside.y) < 0.001)
	pass


static func glow_intensity_follows_the_crest_test() -> void:
	var ripple := CyberAmbientOverlay.Ripple.new()
	ripple.radius = 200.0
	ripple.band = 24.0
	ripple.strength = 1.0
	assert(CyberAmbientOverlay.glow_intensity(ripple, 200.0) > CyberAmbientOverlay.GLOW_MIN_INTENSITY)
	assert(CyberAmbientOverlay.glow_intensity(ripple, 200.0) > CyberAmbientOverlay.glow_intensity(ripple, 230.0))
	assert(CyberAmbientOverlay.glow_intensity(ripple, 0.0) < CyberAmbientOverlay.GLOW_MIN_INTENSITY)
	# Strength scales the whole haze, so a nearly expired ripple stops painting squares.
	ripple.strength = 0.02
	assert(CyberAmbientOverlay.glow_intensity(ripple, 200.0) < CyberAmbientOverlay.GLOW_MIN_INTENSITY)
	pass


static func burst_center_is_deterministic_and_inside_the_field_test() -> void:
	var field := Vector2(1600.0, 900.0)
	var first := CyberAmbientOverlay.burst_center("call-abc", field)
	assert(first == CyberAmbientOverlay.burst_center("call-abc", field))
	assert(first.x >= 0.0 and first.x <= field.x)
	assert(first.y >= 0.0 and first.y <= field.y)
	assert(CyberAmbientOverlay.burst_center("call-xyz", field) != first)
	pass


func wave_origins_stay_inside_their_third_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.size = Vector2(900.0, 600.0)
	var span := effect.size.x / float(CyberAmbientOverlay.WAVE_COUNT)
	for band in range(CyberAmbientOverlay.WAVE_COUNT):
		var band_center := (float(band) + 0.5) / float(CyberAmbientOverlay.WAVE_COUNT) * effect.size.x
		for _sample in range(64):
			var center := effect.spawn_center(band)
			assert(absf(center.x - band_center) <= span * 0.45 + 0.001)
			assert(center.y >= 0.0 and center.y <= effect.size.y * CyberAmbientOverlay.WAVE_SPAWN_TOP)
	effect.free()
	pass


func seed_field_lays_out_three_waves_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.size = Vector2(1200.0, 800.0)
	effect.ensure_layout()
	var expected_columns := floori(1200.0 / CyberAmbientOverlay.CELL_SIZE)
	var expected_rows := floori(800.0 / CyberAmbientOverlay.CELL_SIZE)
	assert(effect.columns == expected_columns)
	assert(effect.rows == expected_rows)
	assert(effect.waves.size() == CyberAmbientOverlay.WAVE_COUNT)
	for index in range(effect.waves.size()):
		var wave := effect.waves[index]
		assert(wave.size_index == index)
		# The field opens in the source's steady state: ripples already somewhere on their way.
		assert(wave.radius > 0.0 and wave.radius < wave.target_radius)
		assert(is_equal_approx(wave.strength, CyberAmbientOverlay.wave_strength(wave.base_strength, wave.radius, wave.target_radius)))
	# A respawned ripple starts at the centre, exactly like a fresh page in the source.
	assert(CyberAmbientOverlay.create_ripple(0, Vector2.ZERO, 1000.0).radius == 0.0)
	assert(effect.glyphs.size() == CyberAmbientOverlay.glyph_count_for(expected_columns, expected_rows))
	for glyph: CyberAmbientOverlay.FieldGlyph in effect.glyphs:
		assert(glyph.column >= 0 and glyph.column < expected_columns)
		assert(glyph.row >= 0 and glyph.row < expected_rows)
		assert(glyph.glyph_offset >= 0 and glyph.glyph_offset < CyberAmbientOverlay.GLYPH_SET.length())
	# Waves only ever start in the visible part of the surface.
	assert(effect.waves[0].center.y <= effect.size.y * CyberAmbientOverlay.WAVE_SPAWN_TOP)
	effect.free()
	pass


func seeding_an_unsized_surface_is_a_no_op_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.seed_field()
	assert(effect.glyphs.is_empty())
	assert(effect.waves.is_empty())
	effect.free()
	pass


## The grid is ~2.5k segments, so it is cached per layout instead of rebuilt on every 24 Hz redraw.
func grid_cache_follows_the_surface_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.size = Vector2(1000.0, 400.0)
	effect.ensure_layout()
	assert(effect.grid_points.size() > 0)
	assert(effect.grid_colors.size() * 2 == effect.grid_points.size(), "one colour per segment")
	var narrow_points := effect.grid_points.size()
	var widest := 0.0
	for point: Vector2 in effect.grid_points:
		widest = maxf(widest, point.x)
	assert(is_equal_approx(widest, 1000.0) or widest > 1000.0 - CyberAmbientOverlay.CELL_SIZE)
	# A resize rebuilds it, and the drawing call itself adds nothing.
	effect.size = Vector2(600.0, 300.0)
	effect.ensure_layout()
	assert(effect.grid_points.size() != narrow_points)
	assert(effect.grid_colors.size() * 2 == effect.grid_points.size())
	effect.free()
	pass


func trail_samples_age_and_drop_test() -> void:
	var effect := CyberAmbientOverlay.new()
	var glyph := CyberAmbientOverlay.FieldGlyph.new()
	glyph.glow = 1.0
	glyph.position = Vector2(10.0, 10.0)
	effect.size = Vector2(800.0, 600.0)
	for _step in range(CyberAmbientOverlay.TRAIL_MAX_SAMPLES + 4):
		effect.age_trail(glyph)
		effect.push_trail(glyph)
	assert(glyph.trail_alphas.size() == CyberAmbientOverlay.TRAIL_MAX_SAMPLES)
	# Newest first, each older sample one decay factor dimmer.
	assert(glyph.trail_alphas[0] > glyph.trail_alphas[1])
	assert(glyph.trail_alphas[1] > glyph.trail_alphas[2])
	# Once the glyph stops painting, the whole trail evaporates.
	for _step in range(80):
		effect.age_trail(glyph)
	assert(glyph.trail_alphas.is_empty())
	assert(glyph.trail_positions.is_empty())
	effect.free()
	pass


static func settled_brightness_comes_from_the_fade_trail_test() -> void:
	# The source repaints static layers over a canvas that fades by 18% per frame, so they settle
	# at alpha / 0.18. Painting them once would leave the overlay far dimmer than the original.
	assert(is_equal_approx(CyberAmbientOverlay.TRAIL_ACCUMULATION, 1.0 / 0.18))
	assert(is_equal_approx(CyberAmbientOverlay.TRAIL_DECAY, 0.82))
	# The haze sits over chat text, so it stops well below the fully accumulated value.
	assert(CyberAmbientOverlay.GLOW_MAX_ALPHA < CyberAmbientOverlay.GLOW_ALPHA_DARK * CyberAmbientOverlay.TRAIL_ACCUMULATION)
	assert(CyberAmbientOverlay.GLYPH_SHADOW_MAX_ALPHA < 1.0)
	pass


func tool_events_burst_a_ripple_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.size = Vector2(1200.0, 800.0)
	effect.ensure_layout()
	assert(effect.bursts.is_empty())
	effect.on_tool_execution_start(1, "call-1", "grep", {} as Dictionary[String, Variant])
	assert(effect.bursts.size() == 1)
	var burst := effect.bursts[0]
	assert(burst.center == CyberAmbientOverlay.burst_center("call-1", effect.size))
	assert(burst.target_radius > 0.0)
	effect.on_tool_execution_end(1, "call-1", "grep", AgentToolResult.new("", true, {}))
	assert(effect.bursts.size() == 2)
	assert(effect.status_tint == Colors.error)
	assert(effect.status_tint_amount == 1.0)
	effect.on_tool_execution_end(1, "call-1", "grep", AgentToolResult.new("ok", false, {}))
	assert(effect.status_tint == Colors.success)
	# The oldest burst is recycled once the pool is full.
	for index in range(CyberAmbientOverlay.MAX_BURSTS + 2):
		effect.on_tool_execution_start(1, "call-%d" % index, "grep", {} as Dictionary[String, Variant])
	assert(effect.bursts.size() == CyberAmbientOverlay.MAX_BURSTS)
	effect.free()
	pass


func streaming_brightens_the_field_then_settles_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.on_message_update(1, "a streamed answer", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.stream_energy > 0.0)
	var boosted: float = effect.stream_energy
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	assert(is_equal_approx(effect.stream_energy, boosted))
	for _step in range(400):
		effect.step_field()
	assert(effect.stream_energy == 0.0)
	effect.free()
	pass


func bursts_expire_with_the_field_test() -> void:
	var effect := CyberAmbientOverlay.new()
	effect.size = Vector2(800.0, 600.0)
	effect.ensure_layout()
	effect.emit_burst(Vector2(400.0, 300.0), 1.0)
	for _step in range(2000):
		effect.step_field()
	assert(effect.bursts.is_empty())
	# The ambient waves keep respawning forever.
	assert(effect.waves.size() == CyberAmbientOverlay.WAVE_COUNT)
	effect.free()
	pass


## The overlay sits above the chat, so the fade trail must never be faked with a background node:
## the source's translucent surface rect would dim every message below it.
func no_background_wash_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/vertical_dither/CyberAmbientOverlay.gd")
	assert(not source.contains("ColorRect"), "the field must paint only glyphs, never a surface rect")
	assert(not source.contains("draw_rect(Rect2(Vector2.ZERO"), "no full-surface fill")
	assert(source.contains("func _draw() -> void:"))
	assert(source.contains("draw_multiline_colors"))
	pass
