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


## The dotted guide is one multiline with every dash on the same circle.
static func dashed_rings_cover_the_circle_test() -> void:
	var center := Vector2(300.0, 300.0)
	var radius := ChromeBlob.RingsLayer.DASH_RADIUS_INNER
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


func chrome_rig_uses_hdr_and_msaa_test() -> void:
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
	assert(is_equal_approx(effect.camera.fov, ChromeBlob.CAMERA_FOV))
	assert(effect.camera.position.is_equal_approx(Vector3(0.0, 0.0, ChromeBlob.CAMERA_DISTANCE)))
	assert(effect.container.get_child_count() == 1)
	assert(effect.container.get_child(0) == effect.diffusion)
	assert(effect.diffusion.get_child(0) == effect.highlights)
	assert(effect.highlights.get_child(0) == effect.viewport)
	assert(effect.container.texture == effect.viewport.get_texture())
	assert(effect.post_material.get_shader_parameter("highlights") == effect.highlights.get_texture())
	assert(effect.post_material.get_shader_parameter("diffusion") == effect.diffusion.get_texture())
	assert(effect.diffusion.disable_3d and effect.highlights.disable_3d)
	assert(effect.container.material is ShaderMaterial)
	assert(effect.blob.get_parent() == effect.viewport)
	assert(effect.blob.material_override == effect.surface_material)
	assert(effect.surface_material.shader.code.contains("form_point"))
	assert(effect.surface_material.shader.code.contains("blob_point"))
	var sphere := effect.blob.mesh as SphereMesh
	assert(is_equal_approx(sphere.radius, ChromeBlob.SPHERE_RADIUS))
	assert(is_equal_approx(sphere.height, ChromeBlob.SPHERE_RADIUS * 2.0))
	assert(sphere.radial_segments == ChromeBlob.SPHERE_SEGMENTS)
	assert(sphere.rings == ChromeBlob.SPHERE_RINGS)
	assert(effect.droplets.multimesh.instance_count == ChromeBlob.DROPLETS.size())
	assert(effect.droplets.multimesh.use_custom_data)
	assert(effect.droplets.material_override == effect.surface_material)
	assert(effect.droplets.multimesh.custom_aabb == effect.blob.custom_aabb)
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


## Arrival eases to a stop without a scale overshoot. The satellites stay
## registered with the core and the inscription turns once per minute.
func eased_arrival_and_rotation_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.blob.scale.x, 0.01))
	var previous := effect.grow
	var step := ChromeBlob.ARRIVAL_SECONDS / 60.0
	for frame in 60:
		effect.advance(step)
		assert(effect.grow >= previous and effect.grow <= 1.0)
		assert(effect.blob.scale.is_equal_approx(effect.droplets.scale))
		if frame == 0 or frame == 59:
			assert(effect.grow - previous < 0.003)
		previous = effect.grow
	assert(is_equal_approx(effect.blob.scale.x, 1.0))
	var spin_y := effect.blob.rotation.y
	effect.advance(1.0)
	assert(is_equal_approx(effect.blob.rotation.y - spin_y, 0.30))
	assert(is_equal_approx(effect.text_ring.rotation, TAU / 60.0 * effect.elapsed))
	effect.free()
	pass


## Independently integrate the base skin on a spiral about another axis.
## The droplets, their menisci and touch impulses have their own motion.
func moving_liquid_keeps_its_volume_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	var count := 1024
	for seconds: float in [0.0, 1.125, 2.55, 3.45, 5.85, 6.92, 8.18, 9.375, 10.75]:
		effect.advance(seconds - effect.elapsed)
		var total := 0.0
		for index in count:
			var x := (2.0 * index + 1.0) / count - 1.0
			var r := sqrt(1.0 - x * x)
			var angle := -2.39996322972865 * index + 0.75
			var radius := effect.liquid_radius(Vector3(x, r * cos(angle), r * sin(angle)))
			assert(radius > 0.0 and radius < ChromeBlob.BOUNDS_RADIUS)
			total += radius * radius * radius
		assert(absf(total / (count * pow(ChromeBlob.VOLUME_RADIUS, 3.0)) - 1.0) < 0.004)
	effect.free()
	pass


func liquid_flow_is_independent_of_frame_history_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	var points: Array[Vector4] = []
	for frame in 231:
		effect.advance(1.0 / 30.0)
		if frame % 21 == 0:
			points.append(effect.liquid_state)
	effect.on_agent_start(2)
	for frame in 231:
		for substep in 4:
			effect.advance(1.0 / 120.0)
		if frame % 21 == 0:
			assert(effect.liquid_state.is_equal_approx(points.pop_front()))
	assert(points.is_empty())
	var final := effect.liquid_state
	effect.on_agent_start(3)
	effect.advance(231.0 / 30.0)
	assert(effect.liquid_state.is_equal_approx(final))
	effect.free()
	pass


## Keep moving highlights tied to the previous view and wavefront. A cut,
## long pause or replay must never blend in an unrelated orientation.
func exposure_tracks_the_camera_and_resets_on_replay_test() -> void:
	var effect := make_effect()
	effect.size = Vector2.ONE * ChromeBlob.STAGE_MAX
	effect.layout_stage()
	effect.on_agent_start(1)
	var material := effect.surface_material
	assert(is_zero_approx(material.get_shader_parameter("shutter")))
	effect.advance(1.25)
	var view := effect.blob.basis.transposed() * effect.camera.basis
	var skin := effect.liquid_state
	var wake := effect.wake
	effect.orbit_by(Vector2(0.03, -0.02))
	effect.ripple = Vector4(0.0, 0.0, 1.0, 0.0)
	effect.advance(1.0 / 60.0)
	var to_previous: Basis = material.get_shader_parameter("to_previous")
	var local_view := effect.blob.basis.transposed() * effect.camera.basis
	assert((to_previous * local_view).is_equal_approx(view))
	assert(material.get_shader_parameter("previous_liquid") == skin)
	assert(material.get_shader_parameter("previous_wake") == wake)
	assert(material.get_shader_parameter("previous_ripple") == ChromeBlob.RIPPLE_IDLE)
	assert(is_equal_approx(material.get_shader_parameter("shutter"), 0.5))
	var width: float = effect.post_material.get_shader_parameter("edge_blend")
	assert(width > 0.0 and width < 0.12)
	var pulse := effect.ripple
	effect.advance(1.0 / 24.0)
	assert(material.get_shader_parameter("previous_ripple") == pulse)
	assert(is_equal_approx(material.get_shader_parameter("shutter") / 24.0, 0.018))
	assert(effect.post_material.get_shader_parameter("edge_blend") > width)
	effect.orbit_by(Vector2(0.8, 0.0))
	effect.advance(1.0 / 60.0)
	assert(is_zero_approx(material.get_shader_parameter("shutter")))
	effect.advance(1.0 / 60.0)
	assert(is_equal_approx(material.get_shader_parameter("shutter"), 0.5))
	effect.advance(0.5)
	assert(is_zero_approx(material.get_shader_parameter("shutter")))
	effect.size = Vector2.ONE * ChromeBlob.STAGE_MAX * 0.5
	effect.layout_stage()
	effect.advance(1.0 / 60.0)
	assert(is_equal_approx(effect.post_material.get_shader_parameter("edge_blend"), 0.25 * width))
	effect.on_agent_start(2)
	assert(is_zero_approx(material.get_shader_parameter("shutter")))
	assert(is_zero_approx(effect.post_material.get_shader_parameter("edge_blend")))
	effect.free()
	pass


## The overlay may be reused for a new run while the previous one fades.
func droplets_rejoin_the_surface_and_release_on_replay_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	assert(is_zero_approx(effect.surface_material.get_shader_parameter("separation")))
	effect.advance(ChromeBlob.RELEASE_SECONDS)
	assert(is_equal_approx(effect.surface_material.get_shader_parameter("separation"), 1.0))
	effect.on_tool_execution_start(1, "shell", "bash", {})
	settle(effect)
	await effect.on_agent_end(1, "")
	effect.advance(ChromeBlob.MORPH_SECONDS * 0.5)
	assert(is_equal_approx(effect.surface_material.get_shader_parameter("separation"), 0.5))
	effect.advance(ChromeBlob.MORPH_SECONDS * 0.5)
	assert(is_zero_approx(effect.surface_material.get_shader_parameter("separation")))
	assert(effect.form_weights[ChromeBlob.Form.BLOB] == 1.0)
	effect.on_agent_start(2)
	effect.advance(ChromeBlob.RELEASE_SECONDS)
	assert(is_equal_approx(effect.surface_material.get_shader_parameter("separation"), 1.0))
	effect.free()
	pass


## Look down the tangent from the camera to the bounding sphere. Its
## projection bounds every form and bead, including after a manual orbit.
static func projection_leaves_inscription_clear_test() -> void:
	var radius := ChromeBlob.BOUNDS_RADIUS
	var distance := ChromeBlob.CAMERA_DISTANCE
	var focal_length := 0.5 * ChromeBlob.STAGE_UNITS / tan(deg_to_rad(ChromeBlob.CAMERA_FOV * 0.5))
	var projected := focal_length * radius / sqrt(distance * distance - radius * radius)
	assert(projected > ChromeBlob.RingsLayer.DASH_RADIUS_INNER)
	assert(projected < ChromeBlob.SENSOR_FRACTION * ChromeBlob.STAGE_UNITS * 0.5)
	assert(projected < ChromeBlob.TextRingLayer.TEXT_RADIUS)
	pass


## The centre crop must preserve the original lens and resolve exactly
## four source pixels per output pixel, including at odd window sizes.
func sensor_preserves_framing_and_sample_alignment_test() -> void:
	var effect := make_effect()
	var projection := tan(deg_to_rad(ChromeBlob.CAMERA_FOV * 0.5))
	for side: int in [181, 320, 431, 655, 960, 1079, 1440]:
		effect.size = Vector2(side, side + 190)
		effect.layout_stage()
		var fraction: float = effect.post_material.get_shader_parameter("sensor_fraction")
		assert(fraction >= ChromeBlob.SENSOR_FRACTION)
		assert(is_equal_approx(tan(deg_to_rad(effect.camera.fov * 0.5)) / fraction, projection))
		assert(is_equal_approx(effect.viewport.size.x, effect.stage.size.x * fraction * 2.0))
		assert(effect.viewport.size.x == effect.viewport.size.y)
		assert(effect.viewport.size.x % 6 == 0)
		assert(effect.highlights.size * 6 == effect.viewport.size)
		assert(effect.diffusion.size == effect.highlights.size / 3)
	effect.free()
	pass


func satellites_use_the_same_centres_as_the_surface_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	for frame in 100:
		effect.advance(0.04)
		var positions: PackedVector4Array = effect.surface_material.get_shader_parameter("drops")
		var axes: PackedVector2Array = effect.surface_material.get_shader_parameter("drop_axes")
		assert(axes.size() == positions.size())
		assert(positions.size() == ChromeBlob.DROPLETS.size())
		assert(effect.surface_material.get_shader_parameter("body_frame").is_equal_approx(effect.blob.basis.orthonormalized()))
		for index in positions.size():
			var drop := positions[index]
			var axis := Vector3(drop.x, drop.y, drop.z)
			assert(is_equal_approx(drop.w, ChromeBlob.DROPLETS[index].w))
			var stretch := axes[index]
			assert(stretch.x > 0.0 and stretch.y > 0.0)
			assert(is_equal_approx(stretch.x * stretch.x * stretch.y, 1.0))
			assert(axis.length() + drop.w * maxf(stretch.x, stretch.y) < ChromeBlob.BOUNDS_RADIUS)
			if index > 0:
				assert(drop.w <= positions[index - 1].w)
	effect.free()
	pass


## Compare the pull, release and damped recoil at the same instants on replay.
func droplet_release_is_frame_rate_independent_test() -> void:
	var effect := make_effect()
	var poses: Array[Vector4] = []
	var sizes: Array[Vector2] = []
	for fps: int in [30, 60, 120]:
		effect.on_agent_start(fps)
		var step := roundi(fps / 10.0)
		for frame in 3 * fps:
			effect.advance(1.0 / fps)
			if (frame + 1) % step != 0:
				continue
			var drop := effect.drop_positions[0]
			var stretch := effect.drop_axes[0]
			if fps == 30:
				poses.append(drop)
				sizes.append(stretch)
			else:
				var index := roundi(effect.elapsed * 10.0) - 1
				assert(poses[index].is_equal_approx(drop))
				assert(sizes[index].is_equal_approx(stretch))
	assert(sizes[5].y > 1.35)
	assert(sizes[11].y < 1.0)
	assert(sizes[13].y > 1.07)
	assert(absf(sizes.back().y - 1.0) < 0.07)
	assert(is_equal_approx(effect.surface_material.get_shader_parameter("wake").w, 1.0))
	effect.on_agent_start(2)
	assert(is_zero_approx(effect.surface_material.get_shader_parameter("wake").w))
	effect.advance(1.25)
	var age: float = effect.surface_material.get_shader_parameter("wake").w
	assert(age > 0.0 and age < 1.0)
	effect.free()
	pass


func page_stays_readable_during_a_long_tool_test() -> void:
	var effect := make_effect()
	effect.advance(9.6)
	effect.on_tool_execution_start(1, "read-1", "read", {})
	settle(effect)
	for frame in 360:
		effect.advance(1.0 / 30.0)
		assert(absf(effect.blob.basis.z.normalized().z) > 0.8)
	assert(effect.target_form == ChromeBlob.Form.PAGE)
	effect.free()
	pass


## All three faces should remain visible, even if the tool arrives after
## several turns of free rotation. Also exercise the page-to-block handoff.
func block_keeps_its_three_quarter_view_test() -> void:
	var effect := make_effect()
	effect.on_tool_execution_start(1, "start", "preview", {})
	effect.advance(32.0)
	effect.on_tool_execution_start(1, "read", "read", {})
	settle(effect)
	effect.on_tool_execution_start(1, "write", "write", {})
	settle(effect)
	for frame in 360:
		effect.advance(1.0 / 30.0)
		var basis := effect.blob.basis.orthonormalized()
		assert(absf(basis.x.z) > 0.38)
		assert(absf(basis.y.z) > 0.38)
		assert(absf(basis.z.z) > 0.38)
	assert(effect.target_form == ChromeBlob.Form.BLOCK)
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
	assert(ChromeBlob.form_for_tool(BrowserTool.NAME) == ChromeBlob.Form.GLOBE)
	# MCP tools never match ToolHelper, so they are recognised by name instead.
	assert(ChromeBlob.form_for_tool("github_create_pull_request") == ChromeBlob.Form.BLOCK)
	assert(ChromeBlob.form_for_tool("filesystem_read_file") == ChromeBlob.Form.PAGE)
	assert(ChromeBlob.form_for_tool("mcp_sql_query") == ChromeBlob.Form.BLOB)
	# The names have to stay in enum order: they index the shader's form_weights array.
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


## A request arriving during a morph waits for the first shape to finish
## and rest. Counting the morph itself as rest would skip the finished pose.
func queued_tool_leaves_a_visible_pause_after_morph_test() -> void:
	var effect := make_effect()
	effect.advance(ChromeBlob.FORM_SETTLE_SECONDS)
	effect.on_tool_execution_start(1, "first", "grep", {})
	effect.advance(ChromeBlob.MORPH_SECONDS * 0.5)
	effect.on_tool_execution_start(1, "next", "read", {})
	effect.advance(ChromeBlob.MORPH_SECONDS * 0.5)
	effect.advance(ChromeBlob.FORM_SETTLE_SECONDS * 0.95)
	assert(effect.target_form == ChromeBlob.Form.GEM and effect.morph == 1.0)
	assert(effect.pending_form == ChromeBlob.Form.PAGE)
	effect.advance(ChromeBlob.FORM_SETTLE_SECONDS * 0.1)
	assert(effect.target_form == ChromeBlob.Form.PAGE and effect.morph == 0.0)
	assert(effect.form_weights[ChromeBlob.Form.GEM] == 1.0)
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
	var floor_value := image.get_pixel(384, 300).v
	var ceiling := image.get_pixel(384, 6).v
	assert(floor_value > ceiling * 2.0)
	pass


## The camera orbits like OrbitControls: drag spins the rig round the origin, pitch stays clamped.
func orbit_drag_spins_the_camera_test() -> void:
	var effect := ChromeBlob.new()
	effect.size = Vector2(1200, 700)
	effect.build_stage()
	effect.build_viewport()
	effect.build_camera()
	effect.layout_stage()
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


## Shrink and expand while streaming. The compact dial shows one complete
## wordmark or the latest half lap, but never discards the previous half.
func narrow_stage_preserves_ring_and_typing_position_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(320, 670)
	effect.layout_stage()
	var ring := effect.text_ring
	assert(effect.stage.size == Vector2(320, 320))
	assert(ring.visible_slots == ChromeBlob.TextRingLayer.DEFAULT_TEXT.length())
	assert(ring.font_size == roundi(ChromeBlob.TextRingLayer.MIN_FONT_SIZE * ChromeBlob.TextRingLayer.OVERSAMPLE))
	assert(is_equal_approx(ring.slot_angle(0), ring.slot_angle(ring.visible_slots)))
	assert(ring.slot_color(ring.visible_slots) == ring.head_ink)
	for index in 77:
		ring.write_char("铬")
	var typed := ring.chars.duplicate()
	effect.size = Vector2(1600, 900)
	effect.layout_stage()
	assert(ring.visible_slots == ChromeBlob.TextRingLayer.SLOT_COUNT)
	assert(ring.chars == typed)
	assert(ring.head == 77)
	assert(is_equal_approx(effect.cursor_angle, ring.slot_angle(76)))
	effect.free()
	pass


func full_width_glyphs_fit_each_visible_slot_test() -> void:
	var ring := ChromeBlob.TextRingLayer.new()
	for side: int in [180, 220, 320, 400, 460, 480, 640, 1080]:
		ring.build(float(side), Color.WHITE, Color.RED)
		var spacing := TAU * ChromeBlob.TextRingLayer.TEXT_RADIUS * ring.unit / float(ring.visible_slots)
		var letter_size := float(ring.font_size) / ChromeBlob.TextRingLayer.OVERSAMPLE
		assert(letter_size < spacing)
		if side >= 220:
			assert(letter_size >= ChromeBlob.TextRingLayer.MIN_FONT_SIZE)
	ring.free()
	pass


func cursor_survives_queue_compaction_test() -> void:
	var effect := make_effect()
	effect.ring_queue = "光".repeat(512)
	while effect.ring_cursor < effect.ring_queue.length():
		effect.type_ring_step()
	assert(effect.ring_cursor == 0 and effect.ring_queue.is_empty())
	effect.advance(1.0)
	assert(effect.text_ring.lead == 511 % ChromeBlob.TextRingLayer.SLOT_COUNT)
	assert(is_zero_approx(angle_difference(effect.cursor_angle, effect.text_ring.slot_angle(effect.text_ring.lead))))
	effect.on_agent_start(1)
	assert(effect.text_ring.lead == 0 and effect.cursor_angle == PI)
	effect.free()
	pass


func appearance_updates_reflections_and_cursor_together_test() -> void:
	var effect := make_effect()
	var previous_theme := ThemeColor.current_theme
	var previous_accent := ThemeColor.theme_color
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	ThemeColor.theme_color = Color(0.83, 0.20, 0.38, 0.43)
	ThemeColor.refresh_derived_colors()
	effect.on_theme_color_changed()
	assert(effect.surface_material.get_shader_parameter("accent_color") == ThemeColor.accent_theme_color())
	assert(effect.post_material.get_shader_parameter("ink_color") == effect.text_ring.head_ink)
	assert(effect.surface_material.get_shader_parameter("light_mode"))
	assert(effect.post_material.get_shader_parameter("light_mode"))
	var light_gain: float = effect.surface_material.get_shader_parameter("reflection_gain")
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	ThemeColor.refresh_derived_colors()
	effect.on_theme_changed()
	assert(not effect.surface_material.get_shader_parameter("light_mode"))
	assert(not effect.post_material.get_shader_parameter("light_mode"))
	assert(effect.surface_material.get_shader_parameter("reflection_gain") > light_gain)
	ThemeColor.current_theme = previous_theme
	ThemeColor.theme_color = previous_accent
	ThemeColor.refresh_derived_colors()
	effect.free()
	pass


## At 2.55 s the right-hand lobe protrudes beyond the old sphere and
## the top folds inwards. A ray through the notch should miss completely.
func drag_picks_the_folded_silhouette_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1200, 840)
	effect.layout_stage()
	effect.on_agent_start(1)
	effect.advance(2.55)
	var center := effect.stage.get_global_rect().get_center()
	var side := effect.stage.size.x
	assert(effect.liquid_contact(center + Vector2.UP * 0.247 * side) == Vector3.ZERO)
	var offset := Vector2.RIGHT * 0.285 * side
	var contact := effect.liquid_contact(center + offset)
	assert(contact.is_normalized())
	var local := contact * effect.liquid_radius(contact)
	var view := effect.camera.transform.affine_inverse() * (effect.blob.basis * local)
	var focal_length := side * 0.5 / tan(deg_to_rad(ChromeBlob.CAMERA_FOV * 0.5))
	var projected := Vector2(view.x, -view.y) * (focal_length / -view.z)
	assert(projected.distance_to(offset) < 0.25)
	effect.free()
	pass


## Near the top of the arriving blob this point lies on the neck
## under the largest bead, just beyond the unperturbed silhouette.
func liquid_contact_includes_the_meniscus_test() -> void:
	var effect := make_effect()
	effect.size = Vector2.ONE * 768.0
	effect.layout_stage()
	effect.on_agent_start(1)
	effect.advance(0.71)
	var center := effect.stage.get_global_rect().get_center()
	var contact := effect.liquid_contact(center + Vector2(-67.25, -190.75))
	assert(not contact.is_zero_approx())
	var body := effect.blob.basis.orthonormalized()
	assert(effect.contact_radius(contact, body) > effect.liquid_radius(contact))
	effect.free()
	pass


## A click or tiny adjustment should leave the surface alone. A drag
## stays on the parcel under the initial press as the surface moves.
func liquid_drag_tracks_the_original_contact_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(1140, 738)
	effect.layout_stage()
	effect.on_agent_start(1)
	effect.advance(2.0)
	effect.orbit_by(Vector2(1.12, 0.31))
	var center := effect.stage.get_global_rect().get_center()
	var contact := effect.liquid_contact(center)
	var parcel := effect.liquid_stream(contact)
	assert((effect.blob.basis * contact).is_equal_approx(effect.camera.position.normalized()))
	assert(effect.liquid_contact(center + Vector2(293.0, 0.0)) == Vector3.ZERO)
	var button := InputEventMouseButton.new()
	button.position = center
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	effect._input(button)
	button.pressed = false
	effect._input(button)
	assert(effect.ripple == ChromeBlob.RIPPLE_IDLE)
	button.pressed = true
	effect._input(button)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(1.0, 0.0)
	move.position = center + move.relative
	effect._input(move)
	assert(effect.ripple == ChromeBlob.RIPPLE_IDLE)
	effect.advance(0.08)
	assert(not parcel.is_equal_approx(effect.liquid_stream(contact)))
	move.relative = Vector2(18.0, 5.0)
	move.position += move.relative
	effect._input(move)
	effect.advance(0.5 * ChromeBlob.RIPPLE_SECONDS)
	assert(effect.ripple.is_equal_approx(Vector4(parcel.x, parcel.y, parcel.z, 0.5)))
	assert(effect.surface_material.get_shader_parameter("ripple") == effect.ripple)
	button.pressed = false
	effect._input(button)
	assert(effect.orbit_velocity.is_zero_approx())
	effect.advance(ChromeBlob.RIPPLE_SECONDS)
	assert(effect.ripple.w == 1.0)
	effect.change_form(ChromeBlob.Form.GEM)
	settle(effect)
	assert(effect.liquid_contact(center) == Vector3.ZERO)
	effect.free()
	pass


## The integrated release is independent of how many frames draw the coast.
func orbit_release_decay_test() -> void:
	var effect := make_effect()
	effect.size = Vector2(800, 800)
	effect.layout_stage()
	effect.on_agent_start(1)
	effect.advance(1.0)
	var button := InputEventMouseButton.new()
	button.position = effect.stage.get_global_rect().get_center()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = true
	effect._input(button)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(110.0, 23.0)
	move.position = button.position + move.relative
	effect._input(move)
	button.pressed = false
	effect._input(button)
	var velocity := effect.orbit_velocity
	var yaw := effect.orbit_yaw
	assert(is_equal_approx(velocity.length(), ChromeBlob.RELEASE_SPEED_LIMIT))
	for frame in 30:
		effect.advance_orbit(1.0 / 120.0)
	var integral := (1.0 - exp(-0.25 * ChromeBlob.ORBIT_DAMPING)) / ChromeBlob.ORBIT_DAMPING
	assert(is_equal_approx(effect.orbit_yaw - yaw, velocity.x * integral))
	assert(effect.orbit_velocity.length() < velocity.length())
	button.pressed = true
	effect._input(button)
	assert(effect.orbit_velocity.is_zero_approx())
	effect._input(move)
	effect.on_agent_start(2)
	assert(not effect.dragging and effect.orbit_velocity.is_zero_approx())
	assert(effect.ripple == ChromeBlob.RIPPLE_IDLE)
	effect.free()
	pass


func typing_lights_the_same_arc_in_both_materials_test() -> void:
	var effect := make_effect()
	effect.on_agent_start(1)
	effect.ring_queue = "Light on the dial"
	effect.advance(0.05)
	var emitter: Vector3 = effect.surface_material.get_shader_parameter("dial_light")
	assert(emitter == effect.post_material.get_shader_parameter("dial_light"))
	assert(Vector2(emitter.x, emitter.y).is_equal_approx(Vector2.from_angle(effect.ring_angle + effect.cursor_angle)))
	assert(emitter.z > 0.0 and emitter.z < 1.0)
	effect.ring_cursor = effect.ring_queue.length()
	effect.advance(0.05)
	assert(effect.typing_light < emitter.z)
	effect.on_agent_start(2)
	assert(is_zero_approx(effect.typing_light))
	effect.free()
	pass
