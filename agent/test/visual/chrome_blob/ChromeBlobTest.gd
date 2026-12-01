static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.CHROME_BLOB)
	assert(effect is ChromeBlob)
	effect.free()
	pass


## The source's plus is punched out of the dot, so the mark has to be transparent where it crosses.
func mark_texture_carves_the_plus_test() -> void:
	var texture := ChromeBlob.make_mark_texture()
	var image := texture.get_image()
	var size := image.get_width()
	var center := Vector2(size, size) * 0.5
	# 2 px per stage unit at 160 px / 80 units.
	assert(image.get_pixelv(Vector2i(center)).a < 0.02)
	assert(image.get_pixelv(Vector2i(center + Vector2(0.0, 14.0))).a < 0.02)
	assert(image.get_pixelv(Vector2i(center + Vector2(14.0, 0.0))).a < 0.02)
	assert(image.get_pixelv(Vector2i(center + Vector2(0.0, 30.0))).a > 0.98)
	assert(image.get_pixelv(Vector2i(center + Vector2(0.0, 60.0))).a > 0.98)
	# 60 px is 30 stage units: past the 37-unit dot, so the corner stays empty.
	assert(image.get_pixelv(Vector2i(center + Vector2(60.0, 60.0))).a < 0.02)
	pass


static func box_distance_matches_the_rim_test() -> void:
	assert(is_equal_approx(ChromeBlob.box_distance(Vector2.ZERO, Vector2(1.0, 10.0)), -1.0))
	assert(is_equal_approx(ChromeBlob.box_distance(Vector2(0.0, 12.0), Vector2(1.0, 10.0)), 2.0))
	assert(is_equal_approx(ChromeBlob.box_distance(Vector2(3.0, 3.0), Vector2.ONE), sqrt(8.0)))
	pass


## Both dashed rings come out of one multiline: even point pairs, every point on its radius.
static func dashed_rings_cover_the_circle_test() -> void:
	var center := Vector2(300.0, 300.0)
	var radius := ChromeBlob.RingsLayer.DASH_RADIUS_OUTER
	var segments := ChromeBlob.RingsLayer.dash_segments(center, radius)
	assert(segments.size() % 2 == 0)
	var count := segments.size() / 2
	assert(count == int(round(TAU * radius / (ChromeBlob.RingsLayer.DASH_ON + ChromeBlob.RingsLayer.DASH_GAP))))
	var step := TAU / float(count)
	var dash := step * (ChromeBlob.RingsLayer.DASH_ON / (ChromeBlob.RingsLayer.DASH_ON + ChromeBlob.RingsLayer.DASH_GAP))
	for index in count:
		var from := segments[index * 2]
		var to := segments[index * 2 + 1]
		assert(from.is_equal_approx(center + Vector2.from_angle(step * float(index)) * radius))
		assert(to.is_equal_approx(center + Vector2.from_angle(step * float(index) + dash) * radius))
	pass


func stage_is_square_and_centred_test() -> void:
	var effect := ChromeBlob.new()
	effect.size = Vector2(1200.0, 700.0)
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.layout_stage()
	assert(is_equal_approx(effect.stage.size.x, effect.stage.size.y))
	assert(is_equal_approx(effect.stage.size.x, 700.0 * ChromeBlob.STAGE_FIT))
	assert(effect.stage.position.is_equal_approx(((effect.size - effect.stage.size) * 0.5).floor()))
	assert(effect.rings.size == effect.stage.size)
	assert(effect.text_ring.size == effect.stage.size)
	assert(effect.container.get_parent() == effect.stage)
	assert(is_equal_approx(effect.container.anchor_right, 1.0))
	assert(is_equal_approx(effect.container.anchor_bottom, 1.0))
	assert(effect.rings.get_index() < effect.container.get_index())
	assert(effect.text_ring.get_index() < effect.container.get_index())
	effect.free()
	pass


func scene_matches_the_reference_rig_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.layout_stage()
	assert(effect.viewport.transparent_bg)
	assert(effect.viewport.msaa_3d == Viewport.MSAA_4X)
	assert(effect.environment.background_mode == Environment.BG_CLEAR_COLOR)
	assert(effect.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	assert(effect.environment.tonemap_mode == Environment.TONE_MAPPER_LINEAR)
	assert(effect.environment.sky != null)
	assert(effect.environment.sky.radiance_size == Sky.RADIANCE_SIZE_512)
	var sky_material := effect.environment.sky.sky_material as PanoramaSkyMaterial
	assert(sky_material != null)
	assert(sky_material.panorama.resource_path == ChromeBlob.ENVIRONMENT_PANORAMA)
	assert(is_equal_approx(effect.camera.fov, 75.0))
	assert(effect.camera.position.is_equal_approx(Vector3(0.0, 0.0, ChromeBlob.CAMERA_DISTANCE)))
	assert(effect.container.get_child_count() == 1)
	assert(effect.container.get_child(0) == effect.viewport)
	assert(effect.container.material is ShaderMaterial)
	assert(effect.blob.get_parent() == effect.viewport)
	assert(effect.blob.material_override == effect.surface_material)
	assert(effect.surface_material.shader.code.contains("form_point"))
	assert(effect.surface_material.shader.code.contains("blob_point"))
	var sphere := effect.blob.mesh as SphereMesh
	assert(is_equal_approx(sphere.radius, ChromeBlob.SPHERE_RADIUS))
	assert(is_equal_approx(sphere.height, ChromeBlob.SPHERE_RADIUS * 2.0))
	assert(sphere.radial_segments == ChromeBlob.SPHERE_SEGMENTS)
	assert(sphere.rings == ChromeBlob.SPHERE_SEGMENTS)
	var directional_lights := 0
	for child: Node in effect.viewport.get_children():
		if child is DirectionalLight3D:
			directional_lights += 1
	assert(directional_lights == 1)
	effect.free()
	pass


## Roughness, metalness, reflectivity and the reflection gain each drift on their own sine.
func material_drift_breathes_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.on_agent_start(1)
	effect.update_surface()
	var roughness_at_zero: float = effect.surface_material.get_shader_parameter("roughness_value")
	assert(is_equal_approx(roughness_at_zero, 0.01))
	assert(is_equal_approx(effect.surface_material.get_shader_parameter("metalness"), 1.0))
	effect.elapsed = 2.0
	effect.update_surface()
	assert(effect.surface_material.get_shader_parameter("roughness_value") != roughness_at_zero)
	assert(effect.surface_material.get_shader_parameter("reflection_gain") != 1.0)
	effect.free()
	pass


## The blob grows in from scale .01 at 1.6/s, spins .005 rad on y per 1/60 s, and its ring turns
## once a minute.
func animation_matches_the_reference_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.blob.scale.x, 0.01))
	effect.advance(0.25)
	assert(is_equal_approx(effect.blob.scale.x, 0.01 + 1.6 * 0.25))
	effect.advance(1.0)
	assert(is_equal_approx(effect.blob.scale.x, 1.0))
	var spin_y := effect.blob.rotation.y
	var spin_x := effect.blob.rotation.x
	effect.advance(1.0)
	assert(is_equal_approx(effect.blob.rotation.y - spin_y, 0.30))
	assert(is_equal_approx(effect.blob.rotation.x - spin_x, 0.12))
	assert(is_equal_approx(effect.text_ring.rotation, TAU / 60.0 * 2.25))
	effect.free()
	pass


## Every tool gets its own solid, following the categories ToolHelper already draws, and unknown
## (MCP) tools fall back to name matching instead of all looking the same.
static func form_for_tool_maps_every_tool_test() -> void:
	assert(ChromeBlob.form_for_tool("glob") == ChromeBlob.Form.GEM)
	assert(ChromeBlob.form_for_tool("grep") == ChromeBlob.Form.GEM)
	assert(ChromeBlob.form_for_tool("list_dir") == ChromeBlob.Form.GEM)
	assert(ChromeBlob.form_for_tool("read") == ChromeBlob.Form.PAGE)
	assert(ChromeBlob.form_for_tool("read_image") == ChromeBlob.Form.PAGE)
	assert(ChromeBlob.form_for_tool("write") == ChromeBlob.Form.BLOCK)
	assert(ChromeBlob.form_for_tool("edit") == ChromeBlob.Form.BLOCK)
	assert(ChromeBlob.form_for_tool("delete") == ChromeBlob.Form.BLOCK)
	assert(ChromeBlob.form_for_tool("bash") == ChromeBlob.Form.SPIKE)
	assert(ChromeBlob.form_for_tool("bash_process") == ChromeBlob.Form.SPIKE)
	assert(ChromeBlob.form_for_tool("web_search") == ChromeBlob.Form.GLOBE)
	assert(ChromeBlob.form_for_tool("web_fetch") == ChromeBlob.Form.GLOBE)
	assert(ChromeBlob.form_for_tool("browser_open") == ChromeBlob.Form.GLOBE)
	# MCP tools never match ToolHelper, so they are recognised by name instead.
	assert(ChromeBlob.form_for_tool("github_create_pull_request") == ChromeBlob.Form.BLOCK)
	assert(ChromeBlob.form_for_tool("filesystem_read_file") == ChromeBlob.Form.PAGE)
	assert(ChromeBlob.form_for_tool("mcp_sql_query") == ChromeBlob.Form.BLOB)
	# The names have to stay in enum order: they index the shader's form_weights array.
	assert(ChromeBlob.FORM_NAMES == ["blob", "page", "block", "gem", "spike", "globe"])
	assert(ChromeBlob.FORM_NAMES.size() == ChromeBlob.FORM_COUNT)
	pass


## A tool call melts the blob into its solid over MORPH_SECONDS; it must never jump there, which
## is what made the earlier activity swell read as a heartbeat.
func tool_calls_morph_instead_of_pulsing_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "call", "bash", {})
	assert(effect.pending_form == ChromeBlob.Form.SPIKE)
	assert(is_equal_approx(effect.form_weights[ChromeBlob.Form.BLOB], 1.0))
	assert(is_equal_approx(effect.form_weights[ChromeBlob.Form.SPIKE], 0.0))
	var previous := effect.form_weights.duplicate()
	var largest_step := 0.0
	for frame in 120:
		effect.advance(1.0 / 60.0)
		var total := 0.0
		for index in ChromeBlob.FORM_COUNT:
			largest_step = maxf(largest_step, absf(effect.form_weights[index] - previous[index]))
			total += effect.form_weights[index]
			assert(effect.form_weights[index] >= -0.001 and effect.form_weights[index] <= 1.001)
		assert(is_equal_approx(total, 1.0))
		previous = effect.form_weights.duplicate()
	assert(effect.morph >= 1.0)
	assert(effect.form_weights[ChromeBlob.Form.SPIKE] > 0.999)
	assert(largest_step < 0.2)
	assert(effect.surface_material.get_shader_parameter("form_weights") != null)
	effect.free()
	pass


## The shape follows the newest tool that is still running, and melts back to the blob afterwards.
func shape_follows_the_running_tools_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "a", "grep", {})
	settle(effect)
	assert(effect.target_form == ChromeBlob.Form.GEM)
	effect.on_tool_execution_start(1, "b", "write", {})
	settle(effect)
	assert(effect.target_form == ChromeBlob.Form.BLOCK)
	# The older tool finishing hands the shape back to the one still running.
	effect.on_tool_execution_end(1, "b", "write", AgentToolResult.new())
	settle(effect)
	assert(effect.target_form == ChromeBlob.Form.GEM)
	effect.on_tool_execution_end(1, "a", "grep", AgentToolResult.new())
	assert(is_equal_approx(effect.core_return_timer, ChromeBlob.TOOL_RETURN_DELAY))
	for frame in 240:
		effect.advance(1.0 / 60.0)
	assert(effect.target_form == ChromeBlob.Form.BLOB)
	assert(effect.form_weights[ChromeBlob.Form.BLOB] > 0.999)
	effect.free()
	pass


## Requests are coalesced: a burst of tool churn ends on the last form instead of flickering.
func rapid_tool_churn_settles_on_the_last_form_test() -> void:
	var effect := make_effect()
	for tool_name: String in ["grep", "write", "bash", "read", "glob"]:
		effect.on_tool_execution_start(1, tool_name, tool_name, {})
	settle(effect)
	assert(effect.target_form == ChromeBlob.Form.GEM)
	effect.free()
	pass


func make_effect() -> ChromeBlob:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.layout_stage()
	effect.reset_forms()
	return effect


## Runs the animation loop until the current morph has finished.
static func settle(effect: ChromeBlob) -> void:
	for frame in 180:
		effect.advance(1.0 / 60.0)
		if effect.morph >= 1.0 and effect.pending_form < 0:
			return
	pass


## The ring carries the run's own sentences, so tool transcripts must never reach it.
static func ring_takes_prose_only_test() -> void:
	assert(ChromeBlob.is_ring_worthy("This is a complete sentence about the code."))
	assert(ChromeBlob.is_ring_worthy("这个仓库里有一个智能体循环，它会不断读代码。"))
	assert(not ChromeBlob.is_ring_worthy("{\"path\": \"a/b\", \"line\": 3}"))
	assert(not ChromeBlob.is_ring_worthy("|---|---|"))
	assert(not ChromeBlob.is_ring_worthy("   "))
	pass


static func ring_text_is_compacted_test() -> void:
	assert(ChromeBlob.compact_ring_text("  **bold**\n  text  ") == "bold text")
	assert(ChromeBlob.compact_ring_text("a\tb\nc") == "a b c")
	pass


## The ring is cut into fixed slots: one turn of the circle, evenly spaced, no gaps.
func ring_slots_cover_the_circle_test() -> void:
	var layer := ChromeBlob.TextRingLayer.new()
	layer.build(600.0, Color.WHITE, Color.RED)
	assert(layer.chars.size() == ChromeBlob.TextRingLayer.SLOT_COUNT)
	var previous := -10.0
	for index in ChromeBlob.TextRingLayer.SLOT_COUNT:
		var angle := layer.slot_angle(index)
		assert(angle > previous)
		previous = angle
	var step := layer.slot_angle(1) - layer.slot_angle(0)
	assert(is_equal_approx(step, TAU / float(ChromeBlob.TextRingLayer.SLOT_COUNT)))
	assert(is_equal_approx(layer.slot_angle(0), PI))
	layer.free()
	pass


## Typing moves the head one slot at a time and only ever rewrites that one slot.
func ring_types_one_slot_at_a_time_test() -> void:
	var layer := ChromeBlob.TextRingLayer.new()
	layer.build(600.0, Color.WHITE, Color.RED)
	var before := layer.chars.duplicate()
	for index in 5:
		var slot := layer.head
		layer.write_char(str(index))
		assert(layer.chars[slot] == str(index))
		# Nothing else on the ring moved.
		for other in ChromeBlob.TextRingLayer.SLOT_COUNT:
			if other != slot:
				assert(layer.chars[other] == before[other])
		assert(layer.head == (slot + 1) % ChromeBlob.TextRingLayer.SLOT_COUNT)
		before = layer.chars.duplicate()
	layer.free()
	pass


## The glyph under the head is drawn in the accent colour, the two behind it trail off.
func ring_head_is_highlighted_test() -> void:
	var layer := ChromeBlob.TextRingLayer.new()
	var ink := Color(1, 1, 1, 0.8)
	var accent := Color(0.0, 0.9, 0.7, 1.0)
	layer.build(600.0, ink, accent)
	for index in 6:
		layer.write_char("a")
	assert(layer.slot_color(layer.head - 1) == accent)
	var trail: Color = layer.slot_color(layer.head - 2)
	assert(trail != ink and trail != accent)
	assert(layer.slot_color(layer.head - 5) == ink)
	layer.free()
	pass


## Queued characters are typed in order, one tick at a time, wrapping the head around the ring.
func ring_queue_types_in_order_test() -> void:
	var effect := make_effect()
	effect.ring_queue = "abcdef"
	effect.ring_cursor = 0
	var written := ""
	var start_head := effect.text_ring.head
	for tick in 6:
		effect.type_ring_step()
		written += effect.text_ring.chars[(start_head + tick) % ChromeBlob.TextRingLayer.SLOT_COUNT]
		effect.ring_type_timer = 0.0
	assert(written == "abcdef")
	assert(effect.ring_cursor == 6)
	assert(effect.text_ring.head == (start_head + 6) % ChromeBlob.TextRingLayer.SLOT_COUNT)
	effect.free()
	pass


## A backlog types faster, so a long stream never falls behind the ring.
func ring_types_faster_with_a_backlog_test() -> void:
	var effect := make_effect()
	effect.ring_queue = "x".repeat(1000)
	effect.ring_cursor = 0
	effect.ring_type_timer = 0.0
	var head := effect.text_ring.head
	effect.advance_ring(ChromeBlob.RING_TYPE_SECONDS + 0.001)
	assert(effect.ring_cursor > 1)
	assert(effect.ring_cursor <= ChromeBlob.RING_TYPE_MAX_STEP)
	assert(effect.text_ring.head == (head + effect.ring_cursor) % ChromeBlob.TextRingLayer.SLOT_COUNT)
	effect.free()
	pass


## Theme changes rebuild the ring and must keep the glyphs already typed onto it.
func palette_change_keeps_the_ring_text_test() -> void:
	var effect := make_effect()
	effect.ring_queue = "kept"
	effect.ring_cursor = 0
	for tick in 4:
		effect.type_ring_step()
	var typed := effect.text_ring.chars.duplicate()
	effect.apply_palette()
	assert(effect.text_ring.chars == typed)
	effect.free()
	pass


## A new run starts from the wordmark instead of the previous run's sentences.
func agent_start_resets_the_ring_test() -> void:
	var effect := make_effect()
	effect.ring_queue = "Left over from the previous run."
	effect.ring_cursor = 0
	for tick in 5:
		effect.type_ring_step()
	effect.on_agent_start(1)
	assert(effect.ring_queue.is_empty())
	assert(effect.ring_cursor == 0)
	assert(effect.text_ring.head == 0)
	# Back to the wordmark, and every slot filled.
	var wordmark := ChromeBlob.TextRingLayer.DEFAULT_TEXT
	for index in ChromeBlob.TextRingLayer.SLOT_COUNT:
		assert(effect.text_ring.chars[index] == wordmark[index % wordmark.length()])
	effect.free()
	pass


## A chrome blob is nothing but its environment, so the shipped HDRI has to reach the shader as
## float data rather than a clipped 8-bit PNG.
func environment_panorama_is_hdr_test() -> void:
	var texture := load(ChromeBlob.ENVIRONMENT_PANORAMA) as Texture2D
	assert(texture != null)
	var image := texture.get_image()
	assert(image.get_size() == Vector2i(768, 384))
	assert(image.get_format() in [Image.FORMAT_RGBF, Image.FORMAT_RGBAF, Image.FORMAT_RGBH, Image.FORMAT_RGBAH])
	# The warehouse floor fills the lower half and is lit far brighter than the ceiling void.
	var floor := image.get_pixel(384, 300).v
	var ceiling := image.get_pixel(384, 6).v
	assert(floor > ceiling * 2.0)
	pass


## The camera orbits like OrbitControls: drag spins the rig round the origin, pitch stays clamped.
func orbit_drag_spins_the_camera_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_camera()
	effect.layout_stage()
	effect.dragging = true
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = effect.stage.get_global_rect().get_center()
	effect._input(press)
	assert(effect.dragging)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(360.0, 0.0)
	effect._input(motion)
	assert(is_equal_approx(effect.camera.position.length(), ChromeBlob.CAMERA_DISTANCE))
	assert(is_equal_approx(effect.orbit_yaw, -TAU * 0.5))
	motion.relative = Vector2(0.0, 100000.0)
	effect._input(motion)
	assert(is_equal_approx(effect.orbit_pitch, ChromeBlob.PITCH_LIMIT))
	assert(effect.camera.position.y > 0.0)
	# A press outside the stage never starts a drag, so the chat keeps its pointer.
	effect.dragging = false
	press.position = effect.stage.get_global_rect().end + Vector2(20.0, 20.0)
	effect._input(press)
	assert(effect.dragging == false)
	effect.free()
	pass
