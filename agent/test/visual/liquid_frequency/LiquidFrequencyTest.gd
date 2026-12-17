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


## One crystal is eight triangles; the merged mote carries two satellites with it.
func crystal_mesh_is_flat_shaded_clusters_test() -> void:
	var mesh := LiquidShards.build_crystal_mesh()
	assert(mesh.get_surface_count() == 1)
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Four top fans and four bottom fans of six vertices each, once per crystal.
	assert(vertices.size() == 24 * (1 + LiquidShards.SATELLITES.size()))
	pass


func quality_tiers_bound_the_work_test() -> void:
	var high := LiquidFrequencyQuality.high()
	var medium := LiquidFrequencyQuality.medium()
	var low := LiquidFrequencyQuality.low()
	assert(high.steps > medium.steps and medium.steps > low.steps)
	assert(high.shard_side > medium.shard_side and medium.shard_side > low.shard_side)
	assert(high.dust > medium.dust and medium.dust > low.dust)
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


## Depth is the one thing the port cannot do like the reference: no custom fragment depth in the
## Compatibility renderer, so the surfaces that must fall behind the liquid test the SDF instead.
func occlusion_replaces_the_depth_write_test() -> void:
	var sdf_source := FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidSdf.gdshaderinc")
	assert(sdf_source.contains("bool liquid_occludes(vec3 world_pos)"))
	assert(sdf_source.contains("uniform vec3 u_cam_pos"))
	for path: String in [
		"res://agent/views/visuals/liquid_frequency/LiquidShard.gdshader",
		"res://agent/views/visuals/liquid_frequency/LiquidDust.gdshader",
		"res://agent/views/visuals/liquid_frequency/LiquidOrbitRing.gdshader",
	]:
		assert(FileAccess.get_file_as_string(path).contains("liquid_occludes(v_world)"))
	var sculpture_source := FileAccess.get_file_as_string(METAL_SHADERS[0])
	assert(not sculpture_source.contains("DEPTH"))
	pass


## The overlay sits on top of the chat: the scene viewport is transparent and the grading pass
## outputs coverage as alpha, so the interface behind stays visible.
func overlay_stays_transparent_test() -> void:
	var effect_source := FileAccess.get_file_as_string(EFFECT_SCRIPT)
	assert(effect_source.contains("viewport.transparent_bg = true"))
	assert(effect_source.contains("Environment.BG_CLEAR_COLOR"))
	assert(effect_source.contains("Color(0.0, 0.0, 0.0, 0.0)"))
	var post_source := FileAccess.get_file_as_string(POST_SHADER)
	assert(post_source.contains("float alpha = clamp(cover + backdrop_alpha(r) * (1.0 - cover), 0.0, 1.0) * u_fade;"))
	assert(post_source.contains("COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)) * u_fade, alpha);"))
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


## Anything the liquid can cover asks the SDF instead of the depth buffer, shock rings included.
func shock_rings_are_clipped_by_the_body_test() -> void:
	var shader_source := FileAccess.get_file_as_string("res://agent/views/visuals/liquid_frequency/LiquidShockRing.gdshader")
	assert(shader_source.contains("LiquidSdf.gdshaderinc"))
	assert(shader_source.contains("liquid_occludes(v_world)"))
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
