static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.SERVAL_LIFE_COAT)
	assert(effect != null)
	assert(effect.get_script() == ServalLifeCoat)
	effect.free()
	pass


static func coat_constants_are_ported_verbatim_test() -> void:
	assert(ServalLifeCoat.INK_FIELD == 96)
	assert(is_equal_approx(ServalLifeCoat.GRID_SIZE, 5.0))
	assert(is_equal_approx(ServalLifeCoat.CELL_SIZE, 7.0))
	assert(is_equal_approx(ServalLifeCoat.SEED_DENSITY, 0.16))
	assert(is_equal_approx(ServalLifeCoat.SPOT_SIZE, 1.5))
	assert(is_equal_approx(ServalLifeCoat.INK_LEVEL, 0.15))
	assert(is_equal_approx(ServalLifeCoat.CONTRAST, 1.6))
	assert(is_equal_approx(ServalLifeCoat.HOVER_STRENGTH, 7.2))
	assert(is_equal_approx(ServalLifeCoat.HOVER_GLOW_CORE, 0.6))
	assert(is_equal_approx(ServalLifeCoat.HOVER_BOX_INK, 0.5))
	assert(is_equal_approx(ServalLifeCoat.GLOW_RADIAL, 0.65))
	assert(is_equal_approx(ServalLifeCoat.TRAIL_RADIUS, 0.07))
	assert(is_equal_approx(ServalLifeCoat.TRAIL_TAIL, 0.7))
	assert(is_equal_approx(ServalLifeCoat.EASE_IN, 0.12))
	assert(is_equal_approx(ServalLifeCoat.EASE_OUT, 0.7))
	assert(is_equal_approx(ServalLifeCoat.FADE, 0.06))
	# The site's 550 px wash disc and its edge masks.
	assert(is_equal_approx(ServalLifeCoat.WASH_RADIUS_PX, 275.0))
	assert(is_equal_approx(ServalLifeCoat.WASH_ALPHA, 0.3))
	assert(is_equal_approx(ServalLifeCoat.WASH_LIGHT_MIX, 0.2))
	assert(ServalLifeCoat.FEATHER.is_equal_approx(Vector2(0.14, 0.11)))
	# Serval's shade ratios against its middle stop (#703fdc), now applied to the accent.
	assert(is_equal_approx(ServalLifeCoat.SHADE_DIM_SAT, 0.82))
	assert(is_equal_approx(ServalLifeCoat.SHADE_DIM_VALUE, 0.37))
	assert(is_equal_approx(ServalLifeCoat.SHADE_HOT_SAT, 0.45))
	assert(is_equal_approx(ServalLifeCoat.SHADE_HOT_VALUE, 1.16))
	assert(is_equal_approx(ServalLifeCoat.UNLIT_VALUE_DARK, 0.33))
	assert(is_equal_approx(ServalLifeCoat.UNLIT_VALUE_LIGHT, 0.94))
	pass


static func shader_keeps_the_halftone_math_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/serval_life_coat/ServalLifeCoat.gdshader")
	# Nearest grid point, sparkle gate, square dot coverage, and the four-stop ramp.
	assert(source.contains("vec2 c = floor(p / spacing + 0.5) * spacing"))
	assert(source.contains("float luma = clamp(texture(life_tex, uv).r * CONTRAST, 0.0, 1.0)"))
	assert(source.contains("float size = max(0.0, DOT_MIN + luma * DOT_SIZE - smoothstep("))
	assert(source.contains("float coverage = 1.0 - smoothstep(radius - soft, radius + soft, max(corner.x, corner.y))"))
	assert(source.contains("float t = luma * 3.0"))
	assert(source.contains("uniform vec2 feather = vec2(0.14, 0.11)"))
	assert(source.contains("smoothstep(0.5 - SPARKLE_SOFTNESS, 0.5 + SPARKLE_SOFTNESS, wave) * SPARKLE_AMOUNT"))
	pass


static func wash_shader_draws_the_pointer_disc_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/serval_life_coat/ServalLifeCoatWash.gdshader")
	# A 30% mix is the screen blend of the source's dark disc, and the same mix over white in light.
	assert(source.contains("render_mode blend_mix, unshaded"))
	assert(source.contains("float disc = 1.0 - smoothstep(0.0, 1.0, distance_to_center)"))
	assert(source.contains("disc *= disc"))
	assert(source.contains("clamp(disc * mask * strength * wash_color.a, 0.0, 1.0)"))
	pass


static func locale_names_exist_test() -> void:
	for locale_path in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_serval_life_coat\""))
	pass


func build_seeded_field(columns: int, rows: int) -> ServalLifeCoat.LifeField:
	var effect := ServalLifeCoat.new()
	effect.life_rng.seed = 20261201
	var field := effect.build_life(columns, rows)
	effect.free()
	return field


func spots_are_labelled_into_measured_blobs_test() -> void:
	var field := build_seeded_field(137, 77)
	assert(field.columns == 137)
	assert(field.rows == 77)
	assert(field.alive.size() == 137 * 77)
	assert(field.ids.size() == 137 * 77)
	assert(field.bytes.size() == 137 * 77 * 4)
	assert(field.glow.size() == field.target.size())
	assert(field.glow.size() == field.centroids.size())
	assert(field.radii.size() == field.centroids.size())
	var alive_cells := 0
	var highest_id := 0
	for index in range(field.alive.size()):
		if field.alive[index] != 0:
			alive_cells += 1
			assert(field.ids[index] > 0)
			highest_id = maxi(highest_id, field.ids[index])
		else:
			assert(field.ids[index] == 0)
	# Only the coat's own cells are stepped each frame.
	assert(field.active.size() == alive_cells)
	# The site's density target covers roughly a sixth of the grid.
	var coverage := float(alive_cells) / float(field.alive.size())
	assert(coverage > 0.04 and coverage < 0.45)
	assert(highest_id == field.glow.size() - 1)
	for blob in range(1, field.centroids.size()):
		assert(field.centroids[blob].x >= 0.0 and field.centroids[blob].x < 137.0)
		assert(field.centroids[blob].y >= 0.0 and field.centroids[blob].y < 77.0)
		assert(field.radii[blob] >= 0.0)
	pass


func the_same_seed_builds_the_same_coat_test() -> void:
	var first := build_seeded_field(64, 48)
	var second := build_seeded_field(64, 48)
	assert(first.alive == second.alive)
	assert(first.ids == second.ids)
	pass


func life_cells_read_the_matching_ink_cell_test() -> void:
	var field := build_seeded_field(96, 96)
	for y in [0, 1, 47, 95]:
		for x in [0, 1, 47, 95]:
			assert(field.field_index[y * 96 + x] == y * ServalLifeCoat.INK_FIELD + x)
	var wide := build_seeded_field(192, 96)
	assert(wide.field_index[0] == 0)
	assert(wide.field_index[191] == ServalLifeCoat.INK_FIELD - 1)
	assert(wide.field_index[95 * 192] == 95 * ServalLifeCoat.INK_FIELD)
	pass


func ink_box_peaks_at_its_centre_and_falls_off_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.screen_size = Vector2(1600.0, 900.0)
	effect.ensure_ink()
	effect.stamp_ink_box(Vector2(0.5, 0.5), Vector2(0.1, 0.1), ServalLifeCoat.HOVER_BOX_INK)
	var centre := 48 * ServalLifeCoat.INK_FIELD + 48
	var corner := 8 * ServalLifeCoat.INK_FIELD + 8
	assert(is_equal_approx(effect.ink[centre], ServalLifeCoat.HOVER_BOX_INK))
	assert(effect.ink[corner] == 0.0)
	var edge := 48 * ServalLifeCoat.INK_FIELD + 60
	assert(effect.ink[edge] > 0.0 and effect.ink[edge] < effect.ink[centre])
	effect.free()
	pass


func ink_decays_towards_zero_without_a_box_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.screen_size = Vector2(1600.0, 900.0)
	effect.ensure_ink()
	effect.ink.fill(0.5)
	effect.focus_half = Vector2.ZERO
	effect.pulses.clear()
	effect.step_ink(ServalLifeCoat.TRAIL_TAIL)
	var sample := 8 * ServalLifeCoat.INK_FIELD + 8
	assert(absf(effect.ink[sample] - 0.5 * exp(-1.0)) < 0.002)
	effect.free()
	pass


func lit_blobs_boost_their_cells_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.life_rng.seed = 5
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.ensure_ink()
	effect.life = effect.build_life(143, 143)
	var field := effect.life
	# Find one alive cell and light the ink right under it.
	var alive_index := -1
	for index in range(field.alive.size()):
		if field.alive[index] != 0:
			alive_index = index
			break
	assert(alive_index >= 0)
	var ink_index := field.field_index[alive_index]
	var ink_x := ink_index % ServalLifeCoat.INK_FIELD
	@warning_ignore("integer_division")
	var ink_y := ink_index / ServalLifeCoat.INK_FIELD
	var centre := Vector2((float(ink_x) + 0.5) / 96.0, (float(ink_y) + 0.5) / 96.0)
	for _frame in range(40):
		effect.ink.fill(0.0)
		effect.stamp_ink_box(centre, Vector2(0.004, 0.004), ServalLifeCoat.HOVER_BOX_INK)
		effect.update_life(1.0 / 60.0, 0.0)
	var unlit := int(ServalLifeCoat.INK_LEVEL * 255.0)
	assert(field.bytes[alive_index * 4] > unlit)
	var dark_cell := -1
	for index in range(field.alive.size()):
		if field.alive[index] == 0:
			dark_cell = index
			break
	assert(dark_cell >= 0)
	assert(field.bytes[dark_cell * 4] == 0)
	effect.free()
	pass


func glow_eases_in_fast_and_out_slow_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.life_rng.seed = 11
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.ensure_ink()
	effect.life = effect.build_life(143, 143)
	var field := effect.life
	var alive_index := -1
	for index in range(field.alive.size()):
		if field.alive[index] != 0:
			alive_index = index
			break
	var ink_index := field.field_index[alive_index]
	var ink_x := ink_index % ServalLifeCoat.INK_FIELD
	@warning_ignore("integer_division")
	var ink_y := ink_index / ServalLifeCoat.INK_FIELD
	var centre := Vector2((float(ink_x) + 0.5) / 96.0, (float(ink_y) + 0.5) / 96.0)
	effect.ink.fill(0.0)
	effect.stamp_ink_box(centre, Vector2(0.004, 0.004), ServalLifeCoat.HOVER_BOX_INK)
	effect.update_life(1.0 / 60.0, 0.0)
	var after_one_frame := effect.peak_glow()
	assert(after_one_frame > 0.0)
	var lit := field.ids[alive_index]
	effect.ink.fill(0.0)
	effect.focus_half = Vector2.ZERO
	effect.pulses.clear()
	effect.update_life(1.0 / 60.0, 0.0)
	var falling := effect.peak_glow()
	assert(falling < after_one_frame)
	assert(lit > 0)
	effect.free()
	pass


func tool_calls_stamp_a_pulse_at_their_anchor_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
	assert(effect.pulses.size() == 1)
	assert(effect.pulses[0].center.is_equal_approx(SimulationEffect.tool_anchor("grep")))
	assert(effect.pulses[0].remaining == ServalLifeCoat.PULSE_SECONDS)
	for _index in range(ServalLifeCoat.MAX_PULSES + 3):
		effect.push_pulse(Vector2(0.5, 0.5), Vector2(0.05, 0.05), 1.0)
	assert(effect.pulses.size() == ServalLifeCoat.MAX_PULSES)
	effect.free()
	pass


func pulses_expire_after_their_lifetime_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.push_pulse(Vector2(0.5, 0.5), Vector2(0.05, 0.05), 1.0)
	effect.step_focus(0.2)
	assert(effect.pulses.size() == 1)
	effect.step_focus(ServalLifeCoat.PULSE_SECONDS)
	assert(effect.pulses.is_empty())
	effect.free()
	pass


func streamed_answer_moves_the_focus_box_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.on_agent_start(1)
	var start := effect.caret_position()
	for _index in range(20):
		effect.on_message_update(1, "a streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
	var moved := effect.caret_position()
	assert(not start.is_equal_approx(moved))
	assert(effect.stream_energy > 0.0)
	assert(effect.pulses.size() >= 1)
	effect.free()
	pass


func agent_start_lights_the_centre_of_the_coat_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.on_agent_start(1)
	assert(effect.activity_floor == 1.0)
	assert(effect.focus_half.length() > ServalLifeCoat.CARET_BOX.length())
	assert(effect.pulses.size() == 1)
	assert(effect.pulses[0].center.is_equal_approx(Vector2(0.5, 0.5)))
	for value in effect.ink:
		assert(value == 0.0)
	effect.free()
	pass


func the_wash_appears_under_the_cursor_without_sliding_in_test() -> void:
	var effect := ServalLifeCoat.new()
	effect.screen_size = Vector2(1000.0, 1000.0)
	effect.pointer_position = Vector2(0.8, 0.7)
	effect.pointer_placed = true
	effect.pointer_target = 1.0
	effect.follow_pointer(1.0 / 60.0)
	assert(effect.pointer_shown.is_equal_approx(Vector2(0.8, 0.7)))
	assert(effect.pointer_opacity > 0.0)
	# A later move eases instead of snapping.
	effect.pointer_position = Vector2(0.2, 0.3)
	effect.follow_pointer(1.0 / 60.0)
	assert(effect.pointer_shown.x > 0.2 and effect.pointer_shown.x < 0.8)
	# And when the pointer leaves, the fade-out rate brings the disc back down.
	effect.pointer_target = 0.0
	for _frame in range(60):
		effect.follow_pointer(1.0 / 60.0)
	assert(effect.pointer_opacity < 0.02)
	effect.free()
	pass


func palette_repaints_on_theme_or_accent_change_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/serval_life_coat/ServalLifeCoat.gd")
	assert(source.contains("gdf.events.theme_changed.connect(update_theme_presentation)"))
	assert(source.contains("gdf.events.theme_color_changed.connect(update_theme_presentation)"))
	assert(source.contains("VisualColor.appearance_color(ThemeColor.accent_theme_color())"))
	assert(source.contains("GRID_OPACITY * (1.1 if dark else 2.4)"))
	pass


func coat_palette_follows_the_theme_accent_test() -> void:
	var original_theme := ThemeColor.current_theme
	var original_color := ThemeColor.theme_color
	var effect := ServalLifeCoat.new()
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.theme_color = Color("#703fdc")
	var purple := effect.coat_palette()
	ThemeColor.theme_color = Color("#0ec0a8")
	var teal := effect.coat_palette()
	effect.free()
	ThemeColor.theme_color = original_color
	ThemeColor.current_theme = original_theme
	# The ramp keeps the accent's hue, and every stop traces Serval's ratios around the middle one.
	assert(absf(purple["mid"].h - Color("#703fdc").h) < 0.02)
	assert(absf(teal["mid"].h - Color("#0ec0a8").h) < 0.02)
	assert(absf(purple["dim"].h - purple["mid"].h) < 0.01)
	assert(absf(purple["hot"].h - purple["mid"].h) < 0.01)
	assert(purple["dim"].v < purple["mid"].v)
	assert(purple["hot"].v > purple["mid"].v)
	assert(not is_equal_approx(purple["mid"].h, teal["mid"].h))
	assert(not is_equal_approx(purple["hot"].h, teal["hot"].h))
	pass


func light_theme_turns_the_ramp_into_ink_test() -> void:
	var original_theme := ThemeColor.current_theme
	var original_color := ThemeColor.theme_color
	var effect := ServalLifeCoat.new()
	ThemeColor.theme_color = Color("#703fdc")
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	var dark := effect.coat_palette()
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	var light := effect.coat_palette()
	effect.free()
	ThemeColor.theme_color = original_color
	ThemeColor.current_theme = original_theme
	# Neon on dark, ink on white: the middle stop deepens and the hot stop dives into the hue.
	assert(light["mid"].v < dark["mid"].v)
	assert(light["hot"].v < light["mid"].v)
	assert(dark["hot"].v > dark["mid"].v)
	# The unlit grid stays a paper tint in light mode and a near-black brand tint in dark mode.
	assert(light["unlit"].v > 0.9)
	assert(dark["unlit"].v < 0.4)
	assert(light["unlit"].s < dark["unlit"].s)
	# The wash is a paper-tinted disc in light mode, the brand disc in dark mode.
	assert(light["wash"].v > 0.8)
	assert(is_equal_approx(dark["wash"].v, dark["mid"].v))
	pass


func surface_uploads_a_coat_texture_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	var effect := ServalLifeCoat.new()
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	effect.visible = true
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.surface != null)
	assert(effect.surface.material == effect.halftone_material)
	assert(effect.wash_rect != null)
	assert(effect.life != null)
	assert(effect.life_texture != null)
	assert(effect.life_texture.get_width() == effect.life.columns)
	assert(effect.life_texture.get_height() == effect.life.rows)
	# Both passes carry the site's edge masks, and the wash keeps its 275 px radius.
	assert((effect.halftone_material.get_shader_parameter("feather") as Vector2).is_equal_approx(ServalLifeCoat.FEATHER))
	assert((effect.wash_material.get_shader_parameter("feather") as Vector2).is_equal_approx(ServalLifeCoat.FEATHER))
	assert(is_equal_approx(float(effect.wash_material.get_shader_parameter("radius")),
		ServalLifeCoat.WASH_RADIUS_PX / effect.screen_size.y))
	effect.queue_free()
	await scene_tree.process_frame
	pass
