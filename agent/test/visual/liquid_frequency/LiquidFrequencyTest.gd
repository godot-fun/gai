class_name LiquidFrequencyTest

## Contract checks for the LIQUID FREQUENCY visual effect: registration, the agent-event signal
## mapping that replaces the reference's FFT, the climax state machine, the camera fit that keeps
## the sculpture in frame at any aspect, the shard cloud's seeded state, and the HDR round trip the
## Compatibility renderer forces on every metal shader.

const EFFECT_SCRIPT := "res://agent/views/visuals/liquid_frequency/LiquidFrequency.gd"
const ENGINE_SCRIPT := "res://agent/views/visuals/liquid_frequency/LiquidFrequencyEngine.gd"
const SIGNALS_SCRIPT := "res://agent/views/visuals/liquid_frequency/LiquidFrequencySignals.gd"
const CLIMAX_SCRIPT := "res://agent/views/visuals/liquid_frequency/LiquidFrequencyClimax.gd"
const CAMERA_SCRIPT := "res://agent/views/visuals/liquid_frequency/LiquidFrequencyCamera.gd"
const SHARDS_SCRIPT := "res://agent/views/visuals/liquid_frequency/LiquidShards.gd"
const ENV_INCLUDE := "res://agent/views/visuals/liquid_frequency/LiquidStudioEnv.gdshaderinc"
const POST_SHADER := "res://agent/views/visuals/liquid_frequency/LiquidFrequencyPost.gdshader"
const METAL_SHADERS: Array[String] = [
	"res://agent/views/visuals/liquid_frequency/LiquidSculpture.gdshader",
	"res://agent/views/visuals/liquid_frequency/LiquidShard.gdshader",
	"res://agent/views/visuals/liquid_frequency/LiquidOrbitRing.gdshader",
]


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.LIQUID_FREQUENCY)
	assert(effect != null)
	assert(effect.get_script() == LiquidFrequency)
	assert(effect is LiquidFrequency)
	effect.free()
	pass


static func preview_registers_effect_test() -> void:
	var source := FileAccess.get_file_as_string("res://agent/test/visual/VisualEffectPreview.gd")
	assert(source.contains("VisualControl.Type.LIQUID_FREQUENCY"))
	pass


## Tool calls, prose streaming and turn boundaries each own one channel of the feature frame.
func agent_events_drive_the_feature_channels_test() -> void:
	var signals := LiquidFrequencySignals.new()
	signals.on_tool_start()
	assert(signals.beat)
	assert(is_equal_approx(signals.beat_strength, LiquidFrequencySignals.TOOL_BEAT))
	assert(signals.kick > 0.9)
	assert(signals.bass > 0.4)
	assert(signals.tension > 0.0)
	# Energy is smoothed from the channels, not bumped directly, and it keeps a music-like ceiling.
	signals.update(0.1)
	assert(signals.energy > 0.0)
	assert(signals.energy <= LiquidFrequencySignals.ENERGY_GAIN + 0.001)

	signals.clear_impulses()
	assert(not signals.beat)
	assert(is_equal_approx(signals.beat_strength, 0.0))

	# A second of streamed prose is what raises the treble and the mid channel.
	for index in 20:
		signals.on_stream("the quick brown fox jumps over the lazy dog ")
		signals.update(0.05)
	assert(signals.treble > 0.5)
	assert(signals.mid > 0.5)

	# Silence decays every channel back down.
	for index in 120:
		signals.update(0.05)
	assert(signals.treble < 0.05)
	assert(signals.kick < 0.01)
	pass


## A finished sentence inside a streamed chunk is a soft beat; a chunk without punctuation is not.
func sentences_beat_and_plain_text_does_not_test() -> void:
	var signals := LiquidFrequencySignals.new()
	signals.on_stream("still typing the same sentence")
	assert(not signals.beat)
	signals.on_stream("and now it ends.")
	assert(signals.beat)
	assert(is_equal_approx(signals.beat_strength, LiquidFrequencySignals.SENTENCE_BEAT))
	pass


func climax_runs_the_documented_phases_test() -> void:
	var climax := LiquidFrequencyClimax.new()
	assert(not climax.is_active())
	assert(climax.trigger(0.5, 1.0, 1.0, 0.5))
	assert(climax.phase == LiquidFrequencyClimax.Phase.PRE)
	# A climax never stacks: a second trigger while one is running is refused.
	assert(not climax.trigger(0.5, 1.0, 1.0, 0.5))

	var phases: Array[int] = []
	for frame in 400:
		climax.update(1.0 / 60.0)
		if phases.is_empty() or phases.back() != climax.phase:
			phases.append(climax.phase)
	assert(phases.has(LiquidFrequencyClimax.Phase.SCATTER))
	assert(phases.has(LiquidFrequencyClimax.Phase.GATHER))
	assert(phases.has(LiquidFrequencyClimax.Phase.REFORM))
	assert(phases.back() == LiquidFrequencyClimax.Phase.IDLE)
	assert(is_equal_approx(climax.liquid, 1.0))
	assert(climax.count == 1)
	pass


## The liquid really disappears on the burst and grows back with an elastic overshoot.
func climax_burst_squeezes_then_regrows_test() -> void:
	var climax := LiquidFrequencyClimax.new()
	climax.trigger(0.1, 1.0, 1.0, 0.5)
	var burst_frame := false
	var smallest := 1.0
	var largest := 0.0
	for frame in 240:
		climax.update(1.0 / 60.0)
		burst_frame = burst_frame or climax.burst
		smallest = minf(smallest, climax.liquid)
		largest = maxf(largest, climax.liquid)
	assert(burst_frame)
	assert(smallest < 0.1)
	assert(largest > 1.05)
	pass


func mode_weights_stay_normalised_test() -> void:
	var engine := LiquidFrequencyEngine.new()
	assert(engine.mode == LiquidFrequencyEngine.MODE_CHROME_HEART)
	engine.set_mode(LiquidFrequencyEngine.MODE_SINGULARITY)
	assert(engine.mode == LiquidFrequencyEngine.MODE_SINGULARITY)
	assert(engine.mode_b == LiquidFrequencyEngine.MODE_SINGULARITY)
	# Switching pushes a shockwave and starts the morph clock.
	assert(is_equal_approx(engine.waves[0], 0.0))
	assert(is_equal_approx(engine.waves[1], 0.7))
	assert(is_equal_approx(engine.mode_t, 0.0))
	for frame in 120:
		engine.update(1.0 / 60.0)
		var total := 0.0
		for weight in engine.mode_w:
			total += weight
		assert(is_equal_approx(total, 1.0))
	assert(engine.mode_w[LiquidFrequencyEngine.MODE_SINGULARITY] > 0.9)
	pass


## The camera keeps the sculpture's fit radius inside the frame at both aspects, which is what the
## reference's aspect-aware dolly does.
func camera_frames_the_sculpture_at_any_aspect_test() -> void:
	var camera := Camera3D.new()
	var rig := LiquidFrequencyCamera.new()
	rig.configure(camera)
	var engine := LiquidFrequencyEngine.new()
	for aspect: float in [16.0 / 9.0, 9.0 / 16.0, 1.0]:
		rig.azimuth = 0.7
		rig.elevation = 0.0
		rig.zoom = 1.0
		rig.zoom_target = 1.0
		rig.look_y = 0.0
		var view := Vector2(1600.0, 1600.0 / aspect)
		rig.update(camera, engine, 1.0 / 60.0, view, false, true)
		var half_height := rig.distance * tan(deg_to_rad(camera.fov) * 0.5)
		var half_width := half_height * aspect
		assert(rig.distance > 4.0)
		# Whichever side is the narrow one carries the fit radius.
		assert(absf(minf(half_height, half_width) - LiquidFrequencyCamera.FIT_RADIUS) < 0.35)
	camera.free()
	pass


## Dragging orbits and inertia keeps spinning for a moment after the pointer stops.
func drag_adds_orbit_inertia_test() -> void:
	var camera := Camera3D.new()
	var rig := LiquidFrequencyCamera.new()
	rig.configure(camera)
	var engine := LiquidFrequencyEngine.new()
	rig.drag_start(Vector2(100.0, 100.0))
	rig.drag_move(Vector2(200.0, 100.0))
	rig.drag_end()
	assert(rig.azimuth_velocity != 0.0)
	var az := rig.azimuth
	rig.update(camera, engine, 1.0 / 60.0, Vector2(1600.0, 900.0), false, true)
	assert(rig.azimuth != az)
	assert(absf(rig.azimuth_velocity) < 0.1)
	assert(rig.is_tap(Vector2(102.0, 101.0)))
	assert(not rig.is_tap(Vector2(140.0, 100.0)))
	camera.free()
	pass


## The pointer pulls a bump out of the liquid through the engine's shared uniforms.
func pointer_feeds_the_magnetic_field_test() -> void:
	var engine := LiquidFrequencyEngine.new()
	var material := ShaderMaterial.new()
	engine.apply_uniforms(material)
	assert(is_equal_approx(float(material.get_shader_parameter("u_mouse_str")), 0.0))
	engine.mouse.inside = true
	engine.mouse.last_move = engine.time
	engine.mouse.world = Vector3(0.5, 0.0, 0.0)
	for frame in 30:
		engine.update(1.0 / 60.0)
	assert(engine.mouse.strength > 0.5)
	engine.apply_uniforms(material)
	assert(float(material.get_shader_parameter("u_mouse_str")) > 0.5)
	pass


## Shards are seeded once and never spawned: the same count, inside the body, for the whole run.
func shard_cloud_is_seeded_not_spawned_test() -> void:
	var shards := LiquidShards.new()
	shards.build(LiquidFrequencyQuality.low())
	assert(shards.shard_count == LiquidFrequencyQuality.low().shard_side * LiquidFrequencyQuality.low().shard_side)
	assert(shards.positions.size() == shards.shard_count)
	assert(shards.multimesh.instance_count == shards.shard_count)
	assert(shards.multimesh.use_custom_data)
	var engine := LiquidFrequencyEngine.new()
	for frame in 60:
		shards.advance(1.0 / 60.0, engine)
	assert(shards.positions.size() == shards.shard_count)
	# Everything starts hidden inside the body and stays there while the sculpture is quiet.
	for index in mini(64, shards.shard_count):
		assert(shards.positions[index].length() < 3.5)
	shards.free()
	pass


## Each crystal has eight independent triangles, with a radial normal per vertex.
func crystal_mesh_is_flat_shaded_clusters_test() -> void:
	var mesh := LiquidShards.build_crystal_mesh()
	assert(mesh.get_surface_count() == 1)
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Four top fans and four bottom fans of six vertices each, once per crystal.
	assert(vertices.size() == 24 * (1 + LiquidShards.SATELLITES.size()))
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	assert(arrays[Mesh.ARRAY_INDEX] == null)
	assert(normals.size() == vertices.size())
	for normal in normals:
		assert(absf(normal.length() - 1.0) < 0.001)
	pass


func quality_tiers_bound_the_work_test() -> void:
	var high := LiquidFrequencyQuality.high()
	var medium := LiquidFrequencyQuality.medium()
	var low := LiquidFrequencyQuality.low()
	assert(high.steps > medium.steps and medium.steps > low.steps)
	assert(high.shard_side > medium.shard_side and medium.shard_side > low.shard_side)
	assert(high.dust > medium.dust and medium.dust > low.dust)
	assert(high.bloom and medium.bloom and not low.bloom)
	assert(high.msaa == Viewport.MSAA_2X)
	assert(low.msaa == Viewport.MSAA_DISABLED)
	assert(high.bounce)
	assert(not low.bounce)
	assert(LiquidFrequencyQuality.for_tier(LiquidFrequencyQuality.Tier.HIGH).name == "high")
	assert(low.scale_min <= low.scale_max)
	pass


func mode_for_tool_matches_the_tool_categories_test() -> void:
	var effect := LiquidFrequency.new()
	assert(effect.mode_for_tool("bash") == LiquidFrequencyEngine.MODE_MERCURY_OCEAN)
	assert(effect.mode_for_tool("web_search") == LiquidFrequencyEngine.MODE_SINGULARITY)
	assert(effect.mode_for_tool("write") == LiquidFrequencyEngine.MODE_SHATTERED_REALITY)
	assert(effect.mode_for_tool("read") == LiquidFrequencyEngine.MODE_CHROME_HEART)
	assert(effect.mode_for_tool("glob") == LiquidFrequencyEngine.MODE_CHROME_HEART)
	assert(effect.mode_for_tool("mcp_sql_query") == LiquidFrequencyEngine.MODE_CHROME_HEART)
	effect.free()
	pass


## A tool only reshapes the sculpture once the previous morph has settled.
func tool_shape_requests_wait_for_the_morph_test() -> void:
	var effect := LiquidFrequency.new()
	var engine := effect.engine
	engine.set_mode(LiquidFrequencyEngine.MODE_CHROME_HEART)
	engine.mode_t = 0.0
	effect.request_mode(LiquidFrequencyEngine.MODE_SINGULARITY)
	assert(engine.mode == LiquidFrequencyEngine.MODE_CHROME_HEART)
	engine.mode_t = LiquidFrequency.MODE_SETTLE_SECONDS + 1.0
	effect.request_mode(LiquidFrequencyEngine.MODE_SINGULARITY)
	assert(engine.mode == LiquidFrequencyEngine.MODE_SINGULARITY)
	effect.free()
	pass


## The Compatibility renderer writes an unshaded ALBEDO straight into an LDR target, so every metal
## shader encodes `linear / LF_HDR_MAX` and the grading pass decodes it with the same constant.
func hdr_round_trip_matches_the_include_test() -> void:
	var include_source := FileAccess.get_file_as_string(ENV_INCLUDE)
	assert(include_source.contains("#define LF_HDR_MAX 3.0"))
	for path: String in METAL_SHADERS:
		var source := FileAccess.get_file_as_string(path)
		assert(source.contains("LiquidStudioEnv.gdshaderinc"))
		assert(source.contains("ALBEDO = pow(clamp(col / LF_HDR_MAX"))
	var post_source := FileAccess.get_file_as_string(POST_SHADER)
	assert(post_source.contains("const float LF_HDR_MAX = 3.0;"))
	assert(post_source.contains("* LF_HDR_MAX"))
	pass


## The proxy sphere extends beyond all three probe positions. Only depth
## written at the ray hit will hide the two back planes and show the front.
func projected_hit_depth_test() -> void:
	var sculpture_source := FileAccess.get_file_as_string(METAL_SHADERS[0])
	assert(sculpture_source.contains("depth_draw_always"))
	assert(sculpture_source.contains("DEPTH = clip.z / clip.w"))
	for path: String in [METAL_SHADERS[1], METAL_SHADERS[2], "res://agent/views/visuals/liquid_frequency/LiquidDust.gdshader"]:
		var source := FileAccess.get_file_as_string(path)
		assert(not source.contains("depth_test_disabled"))
		assert(not source.contains("liquid_occludes"))
	if DisplayServer.get_name() == "headless":
		return

	var stage := SubViewport.new()
	stage.own_world_3d = true
	stage.transparent_bg = true
	stage.size = Vector2i(128, 128)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	tree.root.add_child(stage)
	var camera := Camera3D.new()
	camera.position.z = 7.0
	camera.fov = LiquidFrequencyCamera.FOV
	stage.add_child(camera)
	var body := LiquidSculpture.new()
	body.build(LiquidFrequencyQuality.low())
	stage.add_child(body)
	var engine := LiquidFrequencyEngine.new()
	engine.set_mode(LiquidFrequencyEngine.MODE_MERCURY_OCEAN)
	for frame in 120:
		engine.update(1.0 / 30.0)
	body.advance(engine, camera, stage.size.y)

	var probe := MeshInstance3D.new()
	probe.mesh = QuadMesh.new()
	var green := StandardMaterial3D.new()
	green.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	green.albedo_color = Color.GREEN
	green.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	green.render_priority = 4
	probe.material_override = green
	stage.add_child(probe)
	var pixels := PackedColorArray()
	for z: float in [-1.6, 0.0, 1.6]:
		probe.position.z = z
		await RenderingServer.frame_post_draw
		pixels.append(stage.get_texture().get_image().get_pixel(64, 64))
	stage.free()
	assert(pixels[0].a > 0.95 and pixels[0].is_equal_approx(pixels[1]))
	assert(pixels[0].b > 0.04 and pixels[2].g > 0.95 and pixels[2].b < 0.02)
	pass


## The overlay sits on top of the chat: the scene viewport is transparent and the grading pass
## outputs coverage as alpha, so the interface behind stays visible.
func overlay_stays_transparent_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("viewport.transparent_bg = true"))
	assert(effect_source.contains("Environment.BG_CLEAR_COLOR"))
	assert(effect_source.contains("Color(0.0, 0.0, 0.0, 0.0)"))
	var post_source := FileAccess.get_file_as_string(POST_SHADER)
	assert(post_source.contains("float coverage = cover + backdrop_alpha(r) * (1.0 - cover);"))
	assert(post_source.contains("float alpha = clamp(coverage, 0.0, 1.0) * u_fade * opacity;"))
	assert(post_source.contains("COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), alpha);"))
	assert(post_source.contains("const float HAZE_CORE_ALPHA = 0.24;"))
	# A purely additive trail would contribute no coverage and disappear in the composite.
	for path: String in [
		"res://agent/views/visuals/liquid_frequency/LiquidDust.gdshader",
		"res://agent/views/visuals/liquid_frequency/LiquidShockRing.gdshader",
	]:
		var source := FileAccess.get_file_as_string(path)
		assert(source.contains("blend_mix"))
		assert(not source.contains("blend_add"))
		assert(source.contains("ALPHA = "))
	pass


## The metal follows the interface theme so the chrome keeps its silhouette on white panels.
func light_theme_dims_the_studio_test() -> void:
	var effect := LiquidFrequency.new()
	var original_theme := ThemeColor.current_theme
	ThemeColor.current_theme = ThemeColor.ThemeEnum.LIGHT
	effect.on_theme_changed()
	var light_gain := effect.engine.chrome_gain
	ThemeColor.current_theme = ThemeColor.ThemeEnum.DARK
	effect.on_theme_changed()
	var engine := effect.engine
	ThemeColor.current_theme = original_theme
	effect.free()
	assert(engine.chrome_gain == 1.0)
	assert(light_gain == 0.72)
	engine.reveal = 1.0
	engine.update(1.0 / 60.0)
	var full := engine.env_intensity
	engine.chrome_gain = light_gain
	engine.update(1.0 / 60.0)
	assert(engine.env_intensity < full)
	pass


## The reference puts its rim light behind the subject (`getWorldDirection`), i.e. along the way the
## camera looks. The other sign would light the camera-facing side instead.
func rim_light_sits_behind_the_subject_test() -> void:
	assert(FileAccess.get_file_as_string(CAMERA_SCRIPT).contains("engine.env_rim_dir = -camera.transform.basis.z"))
	var camera := Camera3D.new()
	var rig := LiquidFrequencyCamera.new()
	rig.configure(camera)
	var engine := LiquidFrequencyEngine.new()
	rig.update(camera, engine, 1.0 / 60.0, Vector2(1600.0, 900.0), false, true)
	var forward := (Vector3(0.0, 0.0, 0.0) - camera.transform.origin).normalized()
	assert(engine.env_rim_dir.dot(forward) > 0.99)
	camera.free()
	pass


## Shock rings read the liquid depth without blocking later transparent effects.
func shock_rings_are_clipped_by_the_body_test() -> void:
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidShockRing.gdshader")
	assert(shader_source.contains("depth_draw_never"))
	assert(not shader_source.contains("depth_test_disabled"))
	var rings_source := FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidShockRings.gd")
	assert(rings_source.contains("engine.apply_uniforms(materials[index])"))
	pass


## Transparent draw order inside the effect follows the reference: liquid, shards, orbit rings, dust,
## shock rings.
func draw_order_matches_the_reference_test() -> void:
	var liquid_order := LiquidFrequency.new()
	var sculpture_priority := FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidSculpture.gd")
	var shards_priority := FileAccess.get_file_as_string(SHARDS_SCRIPT)
	assert(sculpture_priority.contains("material.render_priority = 0"))
	assert(shards_priority.contains("material.render_priority = 1"))
	assert(FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidOrbitRings.gd").contains("material.render_priority = 2"))
	assert(FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidDust.gd").contains("material.render_priority = 3"))
	assert(FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidShockRings.gd").contains("material.render_priority = 4"))
	liquid_order.free()
	pass


## The agent has no audio: nothing in the effect may read the reference's music pipeline.
func no_audio_and_no_text_test() -> void:
	for path: String in [EFFECT_SCRIPT, ENGINE_SCRIPT, SIGNALS_SCRIPT, CLIMAX_SCRIPT, CAMERA_SCRIPT, SHARDS_SCRIPT]:
		var source := FileAccess.get_file_as_string(path)
		assert(not source.contains("AudioStream"))
		assert(not source.contains("AudioServer"))
		assert(not source.contains("Label.new()"))
		assert(not source.contains("draw_string"))
	pass


## A run ending is this piece's drop: the overlay waits for the burst, gather and reform before it
## fades away.
func run_end_plays_the_climax_test() -> void:
	var source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(source.contains("func on_agent_end(_session_id: int, _error_message: String) -> void:"))
	assert(source.contains("engine.trigger_climax(\"run\")"))
	assert(source.contains("while is_inside_tree() and engine.climax.is_active() and deadline > 0.0:"))
	assert(source.contains("func _input(event: InputEvent) -> void:"))
	assert(source.contains("camera_rig.drag_start(to_view(button.position))"))
	assert(source.contains("camera_rig.zoom_by(-0.09)"))
	pass


## A tool call is loud, but the smoothed energy has to stay in the range a spectrum analysis would
## report — otherwise SHATTERED REALITY's cloud dissolves instead of holding its knot.
func energy_stays_in_a_music_like_range_test() -> void:
	var signals := LiquidFrequencySignals.new()
	for index in 6:
		signals.on_tool_start()
		signals.update(0.05)
	var peak := signals.energy
	assert(peak > 0.2)
	assert(peak <= LiquidFrequencySignals.ENERGY_GAIN + 0.001)
	# Idle decays back to nothing.
	for index in 200:
		signals.update(0.05)
	assert(signals.energy < 0.01)
	pass


## The effect must not stall when it appears: every pipeline is drawn once behind a hidden container
## before the user sees anything, and the shard cloud integrates every frame instead of every other.
func effect_prewarms_and_integrates_every_frame_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("prewarm()"))
	assert(effect_source.contains("container.visible = false"))
	assert(effect_source.contains("if viewport == null or prewarming:"))
	assert(effect_source.contains("DisplayServer.screen_get_refresh_rate()"))
	var shards_source := FileAccess.get_file_as_string(SHARDS_SCRIPT)
	assert(shards_source.contains("simulate(minf(delta, MAX_STEP), engine)"))
	assert(not shards_source.contains("accum"))
	assert(shards_source.contains("seed_cos[index] = cos(seed_theta[index])"))
	pass


func render_scale_preserves_display_and_bloom_layout_test() -> void:
	for tier: LiquidFrequencyQuality.Settings in [LiquidFrequencyQuality.low(), LiquidFrequencyQuality.medium(), LiquidFrequencyQuality.high()]:
		var effect := LiquidFrequency.new()
		effect.settings = tier
		effect.build_stage()
		effect.build_viewport()
		for full: Vector2 in [Vector2(1317, 711), Vector2(533, 961)]:
			effect.size = full
			effect.render_scale = tier.scale_min
			effect.layout_stage()
			assert(effect.viewport.size == Vector2i(full * tier.scale_min))
			assert(effect.container.size * effect.container.scale == full)
			assert(effect.container.texture == effect.viewport.get_texture())
			if tier.bloom:
				assert(effect.highlights.size == effect.viewport.size / 4)
				assert(effect.halo.size == effect.viewport.size / 8)
				assert(effect.viewport.get_parent() == effect.highlights)
				assert(effect.highlights.get_parent() == effect.halo)
			else:
				assert(effect.highlights == null and effect.halo == null)
				assert(effect.bloom_intensity() == 0.0)
		effect.free()
	pass


func magnetic_field_matches_rotating_liquid_test() -> void:
	var engine := LiquidFrequencyEngine.new()
	engine.update(0.05)
	var material := ShaderMaterial.new()
	engine.mouse.world = Vector3(0.47, 0.63, -0.12)
	engine.apply_uniforms(material)
	var world_to_object: Basis = material.get_shader_parameter("u_rot")
	var mouse: Vector3 = material.get_shader_parameter("u_mouse_obj")
	assert((world_to_object * engine.mouse.world / engine.liquid_scale()).is_equal_approx(mouse))
	engine.climax.liquid = 0.0
	engine.apply_uniforms(material)
	assert(float(material.get_shader_parameter("u_scale")) > 0.0)
	var collapsed_mouse: Vector3 = material.get_shader_parameter("u_mouse_obj")
	assert(collapsed_mouse.is_finite())
	pass


func hidden_shards_keep_zero_area_test() -> void:
	var shards := LiquidShards.new()
	shards.build(LiquidFrequencyQuality.low())
	shards.scales[0] = 1.0
	shards.write_transforms()
	assert(shards.drawn[0] == 1)
	shards.scales[0] = 0.0
	shards.write_transforms()
	assert(shards.drawn[0] == 0)
	assert(LiquidShards.HIDDEN_TRANSFORM.basis.x.is_zero_approx())
	# The dummy renderer returns identity for every MultiMesh transform.
	if DisplayServer.get_name() != "headless":
		assert(shards.multimesh.get_instance_transform(0) == LiquidShards.HIDDEN_TRANSFORM)
	shards.free()
	pass


func click_impulse_is_consumed_once_test() -> void:
	var engine := LiquidFrequencyEngine.new()
	engine.pulse_at(0.8)
	engine.update(1.0 / 60.0)
	assert(is_equal_approx(engine.shard_shock, 0.8))
	engine.update(1.0 / 60.0)
	assert(is_zero_approx(engine.shard_shock))
	engine.signals.on_tool_start()
	engine.update(1.0 / 60.0)
	assert(engine.wave_vectors[0].x == 0.0)
	assert(is_equal_approx(engine.wave_vectors[0].y, LiquidFrequencySignals.TOOL_BEAT))
	pass


func orbit_inertia_is_frame_rate_independent_test() -> void:
	var result := PackedFloat32Array()
	for hz: int in [30, 60, 144]:
		var camera := Camera3D.new()
		var rig := LiquidFrequencyCamera.new()
		rig.configure(camera)
		var engine := LiquidFrequencyEngine.new()
		rig.drag_start(Vector2.ZERO)
		rig.drag_move(Vector2(90.0, 0.0))
		rig.drag_end()
		for frame in hz:
			rig.update(camera, engine, 1.0 / hz, Vector2(1280, 720), false, true)
		result.append(rig.azimuth)
		camera.free()
	assert(is_equal_approx(result[0], result[1]) and is_equal_approx(result[1], result[2]))
	pass


## A burst should expand around the origin even when only a few hundred crystals are available.
func burst_distribution_is_balanced_test() -> void:
	var shards := LiquidShards.new()
	shards.build(LiquidFrequencyQuality.low())
	var center := Vector3.ZERO
	for direction in shards.burst_directions:
		assert(direction.is_normalized())
		center += direction
	assert((center / shards.shard_count).length() < 0.001)
	shards.free()
	pass


## A kick excites light immediately. The pressure builds over several
## samples without overshooting the input, including at low frame rates.
func pressure_and_current_response_test() -> void:
	for hz: int in [20, 30, 60, 120]:
		var engine := LiquidFrequencyEngine.new()
		engine.signals.on_tool_start()
		var peak := 0.0
		for i in (hz * 4):
			var before := engine.current
			engine.update(1.0 / hz)
			assert(engine.current > before and engine.current - before < 2.0 / hz)
			assert(engine.pressure >= 0.0 and engine.pressure <= 1.0)
			assert(engine.swell >= 0.0 and engine.swell <= 0.55)
			if i == 0:
				assert(engine.pressure < engine.kick and engine.swell < engine.bass)
			peak = maxf(peak, engine.pressure)
		assert(peak > 0.48 and peak < 0.8)
		assert(engine.pressure < 0.001 and engine.swell < 0.001)
	pass


func pulse_origin_follows_the_metal_test() -> void:
	var engine := LiquidFrequencyEngine.new()
	for i in 60:
		engine.update(1.0 / 60.0)
	var local_point := Vector3(0.43, 0.24, 0.87)
	engine.mouse.inside = true
	engine.mouse.world = engine.rot * local_point * engine.liquid_scale()
	engine.pulse_at(0.75)
	engine.update(0.05)
	assert(engine.wave_sources[0].is_equal_approx(local_point))
	for i in 3:
		engine.push_wave(0.45, Vector3.RIGHT)
		engine.update(0.05)
	assert(engine.wave_sources[3].is_equal_approx(local_point))
	assert(engine.wave_vectors[3].is_equal_approx(Vector2(0.2, 0.75)))
	engine.push_wave(0.3, Vector3.UP)
	assert(engine.wave_sources[3] == Vector3.RIGHT)
	pass


func pointer_wake_settles_test() -> void:
	var engine := LiquidFrequencyEngine.new()
	var rig := LiquidFrequencyCamera.new()
	var camera := Camera3D.new()
	rig.configure(camera)
	engine.mouse.strength = 1.0
	rig.update_pointer_ray(camera, engine, 1.0)
	var start := engine.mouse.world
	engine.mouse.x = 0.24
	rig.update_pointer_ray(camera, engine, 1.0, 1.0 / 60.0)
	assert(start.distance_to(engine.mouse.world) > start.distance_to(engine.mouse.wake))
	assert(start.distance_to(engine.mouse.wake) > 0.0)
	for i in 100:
		rig.update_pointer_ray(camera, engine, 1.0, 1.0 / 60.0)
	assert(engine.mouse.world.distance_to(engine.mouse.wake) < 0.0001)
	camera.free()
	pass


func moving_knot_is_closed_test() -> void:
	var shards := LiquidShards.new()
	shards.build_knot_frames()
	var count := LiquidShards.KNOT_SAMPLES
	assert(shards.knot_centers.size() == count + 1)
	assert(shards.knot_centers[0] == shards.knot_centers[count])
	assert(shards.knot_normals[0] == shards.knot_normals[count])
	assert(shards.knot_binormals[0] == shards.knot_binormals[count])
	for i in count:
		var center := shards.knot_centers[i].lerp(shards.knot_centers[i + 1], 0.5)
		var reference := LiquidShards.knot(TAU * (i + 0.5) / count)
		assert(center.distance_to(reference) < 0.0005)
		assert(absf(shards.knot_normals[i].dot(shards.knot_binormals[i])) < 0.00001)
	shards.free()
	pass


func liquid_drop_bounds_and_ribbon_axes_test() -> void:
	var body := LiquidSculpture.new()
	body.build(LiquidFrequencyQuality.low())
	var engine := LiquidFrequencyEngine.new()
	for i in 64:
		engine.flow = 0.37 * i
		engine.seed_value = i
		engine.pressure = 1.0
		engine.swell = 1.0
		body.update_ribbons(engine)
		body.update_drops(engine)
		for name: String in ["u_ribbon_a", "u_ribbon_b", "u_ribbon_c"]:
			var basis: Basis = body.material.get_shader_parameter(name)
			assert(basis.is_equal_approx(basis.orthonormalized()) and is_equal_approx(basis.determinant(), 1.0))
		for drop: Vector4 in body.satellites + body.drops:
			assert(drop.is_finite() and drop.w > 0.0)
			assert(Vector3(drop.x, drop.y, drop.z).length() + drop.w < LiquidSculpture.BOUND_RADIUS)
	body.free()
	pass


func curved_trails_match_the_quality_budget_test() -> void:
	var previous := 0
	for tier: LiquidFrequencyQuality.Settings in [LiquidFrequencyQuality.low(), LiquidFrequencyQuality.medium(), LiquidFrequencyQuality.high()]:
		var dust := LiquidDust.new()
		dust.build(tier.dust)
		var mesh := dust.multimesh.mesh as QuadMesh
		assert(dust.multimesh.instance_count == tier.dust)
		assert(mesh.subdivide_width > previous)
		previous = mesh.subdivide_width
		var engine := LiquidFrequencyEngine.new()
		engine.mouse.ray_o = Vector3(3, 4, 5)
		engine.burst = 1.0
		dust.advance(engine)
		var launch: Basis = dust.material.get_shader_parameter("u_launch")
		assert(launch.z.is_equal_approx(engine.mouse.ray_o.normalized()))
		engine.mouse.ray_o = Vector3(0, 1, 8)
		engine.burst = 0.0
		engine.chrome_gain = 0.72
		dust.advance(engine)
		assert(dust.material.get_shader_parameter("u_launch") == launch)
		assert(bool(dust.material.get_shader_parameter("u_light_theme")))
		dust.free()
	pass
