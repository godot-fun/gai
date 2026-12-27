extends RefCounted

## Pins the ported pipeline: the baked sprite strip, the distance field, and the layer composition
## (cyber field behind, dither bars in front, no page background of its own).


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.VERTICAL_LINE_GLYPH_DITHER)
	assert(effect is VerticalLineGlyphDither)
	effect.free()
	pass


## The toolbar popup looks these keys up from the [VisualControl.Type] name, so a missing one shows
## the raw key instead of the effect's name.
static func translations_exist_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		assert(text.contains("\"visual_vertical_line_glyph_dither\""), "missing visual_vertical_line_glyph_dither in %s" % locale_path)
	pass


## Their glyph strip decodes to nine 40px cells, each a centred bar 4px wider than the last.
static func glyph_atlas_matches_the_sprite_strip_test() -> void:
	var atlas := VerticalDitherSdf.glyph_atlas()
	assert(atlas.get_width() == VerticalDitherSdf.ATLAS_CELL * VerticalDitherSdf.ATLAS_STEPS)
	assert(atlas.get_height() == VerticalDitherSdf.ATLAS_CELL)
	for step in range(VerticalDitherSdf.ATLAS_STEPS):
		var bar_width := step * VerticalDitherSdf.ATLAS_BAR_STEP
		var row := VerticalDitherSdf.ATLAS_CELL / 2
		var filled := 0
		for x in range(step * VerticalDitherSdf.ATLAS_CELL, (step + 1) * VerticalDitherSdf.ATLAS_CELL):
			if atlas.get_pixel(x, row).r > 0.5:
				filled += 1
		assert(filled == bar_width)
		# The bar is centred in its cell: the empty margins match on both sides.
		if bar_width > 0:
			var left := step * VerticalDitherSdf.ATLAS_CELL + (VerticalDitherSdf.ATLAS_CELL - bar_width) / 2
			assert(atlas.get_pixel(left, row).r > 0.5)
			assert(atlas.get_pixel(left - 1, row).r < 0.5)
	pass


## Render four adjacent Bayer tiles around the grid origin. At level 4 + n/16
## exactly n cells per tile must select bar 5, including at negative coordinates.
func ordered_bar_coverage_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	var viewport := SubViewport.new()
	viewport.size = Vector2i(320, 320)
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var bars := ColorRect.new()
	# Magnify each cell to 40 pixels so each atlas texel maps to one pixel.
	bars.size = Vector2.ONE * (40.0 / 0.01949)
	bars.position = Vector2(160, 160) - bars.size * Vector2(0.52251286, 0.51200686)
	var material := ShaderMaterial.new()
	material.shader = VerticalLineGlyphDither.GLYPH_SHADER
	material.set_shader_parameter("glyph_tex", VerticalLineGlyphDither.glyph_atlas())
	material.set_shader_parameter("assembly", 1.0)
	material.set_shader_parameter("ink_opacity", 1.0)
	bars.material = material
	viewport.add_child(bars)
	tree.root.add_child.call_deferred(viewport)
	await tree.process_frame
	var patch := Image.create(1, 1, false, Image.FORMAT_RF)
	var ranks := [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
	for n in range(17):
		patch.fill(Color((4.0 + float(n) / 16.0) / 8.0, 0, 0))
		material.set_shader_parameter("ray_tex", ImageTexture.create_from_image(patch))
		material.set_shader_parameter("glyph_time", float(n))
		await RenderingServer.frame_post_draw
		var frame := viewport.get_texture().get_image()
		for y in range(8):
			for x in range(8):
				# Bar 4 extends 8 pixels from centre, bar 5 extends 10.
				var wide := frame.get_pixel(x * 40 + 29, y * 40 + 20).a > 0.5
				assert(wide == (ranks[(y % 4) * 4 + x % 4] < n), "Bayer cell (%d, %d), step %d" % [x, y, n])
	viewport.queue_free()
	await tree.process_frame
	pass


static func distance_transform_of_one_source_test() -> void:
	var side := 11
	var mask := PackedByteArray()
	mask.resize(side * side)
	for index in range(side * side):
		mask[index] = 0
	mask[5 * side + 5] = 1
	var field := VerticalDitherSdf.distance_field(mask, side)
	assert(is_equal_approx(field[5 * side + 5], 0.0))
	assert(is_equal_approx(field[5 * side + 6], 1.0))
	assert(is_equal_approx(field[5 * side + 7], 2.0))
	assert(is_equal_approx(field[6 * side + 6], sqrt(2.0)))
	assert(is_equal_approx(field[0 * side + 5], 5.0))
	pass


## The field stores 0.5 on the silhouette edge, above it inside and below it outside.
static func encoded_field_is_negative_inside_test() -> void:
	var mask := Image.create(64, 64, false, Image.FORMAT_R8)
	for y in range(16, 48):
		for x in range(16, 48):
			mask.set_pixel(x, y, Color.WHITE)
	var field := VerticalDitherSdf.encode_mask(mask, 40.0)
	# The transform works on pixel centres, so a border pixel sits one pixel inside the edge and
	# each further pixel adds 1 / (2 * spread) to the stored value.
	var tolerance := 1.0 / 255.0
	assert(absf(field.get_pixel(16, 32).r - (0.5 + 1.0 / 80.0)) < tolerance)
	assert(absf(field.get_pixel(26, 32).r - (0.5 + 11.0 / 80.0)) < tolerance)
	assert(absf(field.get_pixel(32, 32).r - (0.5 + 16.0 / 80.0)) < tolerance)
	# Outside the silhouette the stored value drops below the edge value.
	assert(field.get_pixel(0, 0).r < 0.5)
	assert(field.get_pixel(15, 32).r < 0.5)
	# Deeper inside is a stronger "inside" than just behind the border.
	assert(field.get_pixel(24, 32).r > field.get_pixel(20, 32).r)
	pass


static func cached_textures_are_shared_test() -> void:
	assert(VerticalLineGlyphDither.glyph_atlas() == VerticalLineGlyphDither.glyph_atlas())
	pass


## The dither bars are the only ink: no page colour, no veil over the chat, and the alpha carries
## the effect's fade so the CanvasItem modulate chain still works.
static func dither_paints_only_its_own_bars_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/vertical_dither/VerticalDitherGlyph.gdshader")
	assert(source.contains("COLOR = vec4(ink, alpha)"))
	assert(source.contains("float fade = COLOR.a;"))
	assert(not source.contains("background"))
	assert(not source.contains("vignette"))
	# Grid density and origin come from their scene JSON.
	var effect_source := FileAccess.get_file_as_string("res://agent/views/visuals/vertical_dither/VerticalLineGlyphDither.gd")
	assert(effect_source.contains("CyberAmbientOverlay.new()"), "the cyber field must be the backdrop")
	pass


static func raymarch_keeps_the_source_constants_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/views/visuals/vertical_dither/VerticalDitherRaymarch.gdshader")
	# Extrusion, spin speed 0.44 scaled by 0.7, and the 96-step march.
	assert(source.contains("const int RAY_STEPS = 96;"))
	assert(source.contains("const float SPIN_SPEED = 0.44;"))
	assert(source.contains("const float SPIN_SCALE = 0.7;"))
	assert(source.contains("float angle = sin(glyph_time * SPIN_SPEED * SPIN_SCALE) * SPIN_AMPLITUDE;"))
	assert(source.contains("op_extrusion"))
	pass


## The mark is a short word, not the source's two-glyph "FX", so the bake has to shrink it until it
## fits the square field — otherwise the outer letters are sliced off by the distance lookup.
static func silhouette_fits_the_field_test() -> void:
	var font := Fonts.bold()
	var side := VerticalLineGlyphDither.SDF_SIZE
	var width := font.get_string_size(VerticalLineGlyphDither.SILHOUETTE_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1,
		VerticalLineGlyphDither.silhouette_font_size(font, VerticalLineGlyphDither.SILHOUETTE_TEXT, side)).x
	assert(width <= float(side) * VerticalLineGlyphDither.SDF_MAX_WIDTH_RATIO + 1.0)
	assert(width > float(side) * 0.6, "the mark should still fill the field")
	# A single narrow glyph keeps the source's own ratio instead of being blown up.
	assert(VerticalLineGlyphDither.silhouette_font_size(font, "F", side) == int(round(float(side) * VerticalLineGlyphDither.SDF_FONT_RATIO)))
	pass


## The dither square is centred, square, and reports its own aspect to the cell grid.
func layers_compose_behind_the_bars_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	var scene_tree := Engine.get_main_loop() as SceneTree
	scene_tree.root.add_child.call_deferred(effect)
	await scene_tree.process_frame
	await scene_tree.process_frame
	assert(effect.background is CyberAmbientOverlay)
	assert(effect.background.get_parent() == effect)
	assert(effect.scene_viewport != null)
	assert(effect.raymarch_material != null)
	assert(effect.raymarch_material.shader == VerticalLineGlyphDither.RAYMARCH_SHADER)
	assert(effect.dither_rect != null)
	assert(effect.dither_material.shader == VerticalLineGlyphDither.GLYPH_SHADER)
	assert(effect.dither_material.get_shader_parameter("glyph_tex") != null)
	var viewport_texture: ViewportTexture = effect.dither_material.get_shader_parameter("ray_tex")
	assert(viewport_texture != null)
	assert(effect.background.material == effect.backdrop_material)
	assert(effect.backdrop_material.get_shader_parameter("ray_tex") == viewport_texture)
	assert(effect.dither_rect.get_index() > effect.background.get_index(), "bars must paint over the field")
	effect.queue_free()
	await scene_tree.process_frame
	pass


func layout_centres_a_square_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.size = Vector2(1600.0, 1000.0)
	effect.build_layers()
	effect.layout_shape()
	var side := 1000.0 * VerticalLineGlyphDither.SHAPE_SIDE_RATIO
	assert(is_equal_approx(effect.dither_rect.size.x, side))
	assert(is_equal_approx(effect.dither_rect.size.y, side))
	assert(effect.dither_rect.position.is_equal_approx(Vector2(340.0, 40.0)))
	assert((effect.dither_material.get_shader_parameter("resolution") as Vector2).is_equal_approx(Vector2(side, side)))
	# A second call with the same surface is a no-op.
	var previous := effect.dither_rect.position
	effect.layout_shape()
	assert(effect.dither_rect.position == previous)
	effect.free()
	pass


## The source is dark-only; a white bar on a light chat would vanish, so the ink flips with the app
## theme while the effect is on screen.
func ink_follows_the_theme_test() -> void:
	var original := ThemeColor.current_theme
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	effect.refresh_ink()
	assert((effect.dither_material.get_shader_parameter("ink") as Color).is_equal_approx(VerticalLineGlyphDither.INK_DARK))
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	effect.refresh_ink()
	assert((effect.dither_material.get_shader_parameter("ink") as Color).is_equal_approx(VerticalLineGlyphDither.INK_LIGHT))
	assert(VerticalLineGlyphDither.INK_LIGHT.get_luminance() < VerticalLineGlyphDither.INK_DARK.get_luminance())
	ThemeColor.current_theme = original
	ThemeColor.refresh_derived_colors()
	effect.free()
	pass


func streaming_and_tools_brighten_the_bars_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	effect.step_field()
	assert(is_equal_approx(effect.dither_material.get_shader_parameter("ink_opacity"), VerticalLineGlyphDither.INK_OPACITY))
	effect.on_message_update(1, "an answer arrives", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.pulse > 0.0)
	effect.step_field()
	var pulsed: float = effect.dither_material.get_shader_parameter("ink_opacity")
	assert(pulsed > VerticalLineGlyphDither.INK_OPACITY)
	effect.on_tool_execution_start(1, "call-1", "grep", {} as Dictionary[String, Variant])
	assert(effect.pulse >= 0.5)
	# The pulse settles back to the resting ink once nothing else happens.
	for _step in range(200):
		effect.step_field()
	assert(effect.pulse == 0.0)
	assert(is_equal_approx(effect.dither_material.get_shader_parameter("ink_opacity"), VerticalLineGlyphDither.INK_OPACITY))
	effect.free()
	pass


func events_reach_the_backdrop_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	# The dither owns no events of its own: tools and turns are forwarded to the ambient field, so
	# its ripples and tints keep meaning what they mean in the standalone effect.
	assert(effect.background.bursts.is_empty())
	effect.on_tool_execution_start(1, "call-1", "grep", {} as Dictionary[String, Variant])
	assert(effect.background.bursts.size() == 1)
	effect.on_tool_execution_end(1, "call-1", "grep", AgentToolResult.new("", true, {}))
	assert(effect.background.bursts.size() == 2)
	assert(effect.background.status_tint == Colors.error)
	assert(effect.pulse >= 0.8)
	effect.free()
	pass


func assembly_sweeps_and_restart_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	effect.on_agent_start(1)
	assert(effect.dither_material.get_shader_parameter("assembly") == 0.0)
	assert(effect.dither_material.get_shader_parameter("glyph_time") == 0.0)
	effect.elapsed_ms = 1250.0
	for index in range(15):
		effect.step_lighting()
	assert(effect.dither_material.get_shader_parameter("glyph_time") == 1.25)
	assert(effect.backdrop_material.get_shader_parameter("assembly") == 1.0)
	assert(effect.assembly == 1.0)
	assert(effect.sweep > 0.0 and effect.sweep < 1.0)
	var initial_progress := effect.sweep
	effect.on_tool_execution_start(1, "early", "grep", {} as Dictionary[String, Variant])
	assert(effect.sweep == initial_progress)
	assert(effect.sweep_seconds == VerticalLineGlyphDither.TOOL_SWEEP_SECONDS)
	for index in range(60):
		effect.step_lighting()
	assert(effect.sweep == 1.0)
	effect.on_tool_execution_start(1, "first", "grep", {} as Dictionary[String, Variant])
	effect.step_lighting()
	var progress := effect.sweep
	assert(progress > 0.0 and progress < 1.0)
	effect.on_tool_execution_start(1, "second", "grep", {} as Dictionary[String, Variant])
	assert(effect.sweep == progress, "concurrent tools must not restart the beam")
	effect.on_agent_end(1, "")
	assert(effect.dither_material.get_shader_parameter("dissolving"))
	assert(effect.sweep_seconds == VerticalLineGlyphDither.FINAL_SWEEP_SECONDS)
	effect.on_agent_start(2)
	assert(effect.dither_material.get_shader_parameter("glyph_time") == 0.0)
	assert(effect.backdrop_material.get_shader_parameter("assembly") == 0.0)
	assert(not effect.dither_material.get_shader_parameter("dissolving"))
	assert(effect.assembly == 0.0 and effect.sweep == 1.0)
	effect.free()
	pass


func stream_activity_follows_characters_and_pauses_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	effect.on_agent_start(1)
	effect.on_message_update(1, "", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(1, "ignored", "unknown")
	assert(effect.sessions.is_empty())
	effect.on_message_update(1, "thinking", OpenAiClient.STREAM_KIND_REASONING)
	effect.step_field()
	assert(effect.activity.x > 0.0 and effect.activity.y == 0.0)
	effect.on_message_update(1, "abcdef", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(2, "ab", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_message_update(2, "cdef", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.sessions[1].stream.is_equal_approx(effect.sessions[2].stream))
	effect.on_message_complete(2, null)
	assert(effect.sessions[2].stream == Vector2.ZERO)
	for index in range(4):
		effect.step_field()
	assert(effect.activity.y > 0.0 and effect.activity.x == 0.0)
	for index in range(32):
		effect.step_field()
	assert(effect.activity == Vector3.ZERO)
	effect.on_message_update(1, "next", OpenAiClient.STREAM_KIND_CONTENT)
	effect.on_turn_end(1)
	assert(effect.sessions[1].stream == Vector2.ZERO)
	effect.free()
	pass


func parallel_tools_and_detached_sessions_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	var args: Dictionary[String, Variant] = {}
	effect.on_agent_start(1)
	effect.on_tool_execution_start(1, "a", "grep", args)
	effect.on_tool_execution_start(2, "a", "grep", args)
	effect.on_tool_execution_start(2, "b", "read", args)
	effect.on_session_detached(1)
	for index in range(96):
		effect.step_field()
	assert(effect.pulse == 0.0 and effect.activity.z == 1.0)
	effect.on_tool_execution_end(2, "a", "grep", AgentToolResult.new())
	effect.step_field()
	assert(effect.activity.z > 0.0 and effect.sessions.size() == 1)
	effect.on_tool_execution_end(2, "b", "read", AgentToolResult.new("", true))
	effect.step_field()
	assert(effect.results.x > 0.0 and effect.results.y > 0.0)
	assert(effect.background.bursts[-2].tint == Colors.success)
	assert(effect.background.bursts[-1].tint == Colors.error)
	for index in range(24):
		effect.step_field()
	assert(effect.activity == Vector3.ZERO and effect.results == Vector2.ZERO)
	effect.free()
	pass


func completion_error_and_stop_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.build_layers()
	for message: String in ["", "failed", "Stop.", "Stop..", "Stop..."]:
		effect.on_agent_start(1)
		assert(not effect.stopped and effect.results == Vector2.ZERO)
		effect.on_turn_start(1)
		effect.on_agent_end(1, message)
		if message.is_empty():
			assert(effect.results.x == 1.0 and effect.results.y == 0.0)
		elif message == "failed":
			assert(effect.results.x == 0.0 and effect.results.y == 1.0)
		else:
			assert(effect.stopped and effect.pulse == 0.0 and effect.sweep == 1.0)
			assert(effect.background.bursts.is_empty() and effect.background.status_tint_amount == 0.0)
			assert(effect.dither_material.get_shader_parameter("results") == Vector2.ZERO)
			effect.on_tool_execution_end(1, "late", "read", AgentToolResult.new("", true))
			assert(effect.results == Vector2.ZERO)
	effect.free()
	pass


func ripple_uniforms_follow_the_square_test() -> void:
	var effect := VerticalLineGlyphDither.new()
	effect.size = Vector2(1600, 1000)
	effect.build_layers()
	effect.layout_shape()
	var field := effect.background
	assert(effect.backdrop_material.get_shader_parameter("shape_origin") == Vector2(340, 40))
	assert(effect.backdrop_material.get_shader_parameter("shape_side") == 920.0)
	# Off-tree controls have no layout pass to resolve the full-rect anchors.
	field.set_anchors_preset(Control.PRESET_TOP_LEFT)
	field.size = effect.size
	field.ensure_layout()
	for index in range(CyberAmbientOverlay.MAX_BURSTS):
		field.emit_burst(Vector2(800, 500), 0.75)
	field.step_ripples()
	effect.sync_ripples()
	var data: PackedVector4Array = effect.dither_material.get_shader_parameter("ripples")
	var bands: PackedFloat32Array = effect.dither_material.get_shader_parameter("bands")
	assert(effect.dither_material.get_shader_parameter("ripple_count") == VerticalLineGlyphDither.RIPPLE_CAPACITY)
	var burst := field.bursts.back() as CyberAmbientOverlay.Ripple
	assert(data[-1].is_equal_approx(Vector4(460, 460, burst.radius, burst.strength)))
	assert(is_equal_approx(bands[-1], burst.band))
	effect.size = Vector2(1000, 1600)
	effect.layout_shape()
	assert(effect.backdrop_material.get_shader_parameter("shape_origin") == Vector2(40, 340))
	field.size = effect.size
	field.ensure_layout()
	effect.sync_ripples()
	data = effect.dither_material.get_shader_parameter("ripples")
	assert(effect.dither_material.get_shader_parameter("ripple_count") == CyberAmbientOverlay.WAVE_COUNT)
	assert(Vector2(data[0].x, data[0].y).is_equal_approx(field.waves[0].center - Vector2(40, 340)))
	effect.free()
	pass
