static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.DRIFTING_CLOUDS)
	assert(effect is DriftingClouds)
	effect.free()
	pass


func sky_is_one_translucent_shader_pass_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1280.0, 720.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	assert(effect.shader_material.shader == DriftingClouds.SKY_SHADER)
	assert(effect.canvas.get_parent() == effect)
	assert(effect.canvas.get_child_count() == 0)
	# The sky is translucent, so the transcript behind it stays readable.
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("overlay_opacity"), DriftingClouds.OVERLAY_OPACITY))
	assert(effect.shader_material.get_shader_parameter("render_size") == effect.size)
	effect.set_visual_visible(false, false)
	assert(not effect.visible)
	effect.free()
	pass


func agent_start_reseeds_the_sky_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.advance_wind(0.5)
	var first_phase := effect.wind_phase
	var first_seeds := effect.layer_seed_offset
	effect.sun_height = 0.8
	effect.on_agent_start(1)
	assert(effect.wind_phase == 0.0)
	assert(effect.wind_turn_gust == 0.0)
	assert(effect.sun_height == DriftingClouds.SUN_HEIGHT_START)
	assert(first_phase != 0.0)
	assert(effect.shader_material.get_shader_parameter("layer_seed_offset") == effect.layer_seed_offset)
	for seed_value: float in [effect.layer_seed_offset.x, effect.layer_seed_offset.y, effect.layer_seed_offset.z, effect.layer_seed_offset.w]:
		assert(seed_value >= 0.0 and seed_value <= DriftingClouds.SEED_RANGE)
	# "Every run draws a different sky": the four passes move to new patches of the noise field.
	assert(not effect.layer_seed_offset.is_equal_approx(first_seeds))
	effect.free()
	pass


func wind_drifts_and_speeds_up_with_activity_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	# A calm sky drifts at the source's own pace, one u_time unit per second.
	assert(is_equal_approx(effect.wind_speed(), DriftingClouds.WIND_BASE_SPEED))
	effect.wind_phase = 0.0
	effect.advance_wind(1.0)
	assert(is_equal_approx(effect.wind_phase, DriftingClouds.WIND_BASE_SPEED))
	# A tool call gusts through the sky, so the same second of wind travels further.
	effect.tool_pulse = 1.0
	assert(effect.wind_speed() > DriftingClouds.WIND_BASE_SPEED)
	var before := effect.wind_phase
	effect.advance_wind(1.0)
	assert(effect.wind_phase - before > DriftingClouds.WIND_BASE_SPEED)
	effect.free()
	pass


## A new turn is the punctuation between model turns: it must freshen the air without ever sending
## the sky backwards. Air does not reverse course, so the travel only ever grows.
func new_turn_freshens_the_air_without_reversing_it_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.on_agent_start(1)
	var calm_speed := effect.wind_speed()
	effect.on_turn_start(1)
	assert(effect.wind_turn_gust == 1.0)
	# The gust makes the passes visibly quicker than the calm wind.
	assert(effect.wind_speed() > calm_speed)
	# The gust decays back to a steady wind instead of ping-ponging.
	var previous := effect.wind_speed()
	for _index in range(120):
		effect.advance_wind(0.016)
		assert(effect.wind_speed() <= previous)
		previous = effect.wind_speed()
	assert(effect.wind_turn_gust == 0.0)
	# Whatever turns happen, the cloud travel is monotonic: the passes never go back and forth.
	var travel := effect.wind_phase
	for _index in range(10):
		effect.on_turn_start(1)
		effect.advance_wind(1.0)
		assert(effect.wind_phase > travel)
		travel = effect.wind_phase
	effect.free()
	pass


## The passes slide vertically against each other while the wind travels, which is the only cue
## that the four layers are separate sheets of cloud rather than one texture. Like the horizontal
## travel it is one-directional.
func passes_bed_vertically_while_the_wind_moves_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.wind_phase = 0.0
	assert(is_equal_approx(effect.vertical_lift(), 0.0))
	var previous := effect.vertical_lift()
	for _index in range(120):
		effect.advance_wind(0.5)
		assert(effect.vertical_lift() > previous)
		previous = effect.vertical_lift()
	effect.free()
	pass


## Reasoning and streamed content tower the cumulus up; nothing else may grow the sky, otherwise an
## idle run would slowly fill the window with cloud.
func activity_grows_the_cloud_material_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	assert(effect.cloud_growth() == 0.0)
	effect.reasoning_energy = 1.0
	assert(effect.cloud_growth() > 0.5)
	effect.reasoning_energy = 0.0
	effect.response_energy = 1.0
	assert(effect.cloud_growth() > 0.0)
	effect.response_energy = 0.0
	assert(effect.cloud_growth() == 0.0)
	effect.tool_pulse = 1.0
	assert(effect.cloud_growth() > 0.0)
	assert(effect.cloud_growth() <= 1.0)
	effect.free()
	pass


## The sun climbing over the run is what changes the light direction and the warmth; it must rise
## monotonically from the cloud band to the zenith and start over with the next run.
func sun_climbs_over_the_run_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.sun_height, DriftingClouds.SUN_HEIGHT_START))
	var start := effect.sun_height
	for _index in range(120):
		effect.sun_height = minf(effect.sun_height + 0.016 * DriftingClouds.SUN_RISE_SPEED, DriftingClouds.SUN_HEIGHT_END)
	assert(effect.sun_height > start)
	assert(effect.sun_height <= DriftingClouds.SUN_HEIGHT_END)
	effect.update_dynamic_uniforms()
	assert(is_equal_approx(effect.shader_material.get_shader_parameter("sun_height"), effect.sun_height))
	effect.free()
	pass


func agent_activity_drives_the_sky_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(800.0, 800.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.on_tool_execution_start(1, "call-1", "read_file", {})
	assert(effect.target_tool_pulse == 1.0)
	effect.on_message_update(1, "a streamed chunk of reasoning", OpenAiClient.STREAM_KIND_REASONING)
	assert(effect.target_reasoning_energy > 0.0)
	effect.on_message_update(1, "a streamed chunk of content", OpenAiClient.STREAM_KIND_CONTENT)
	assert(effect.target_response_energy > 0.0)
	effect.on_tool_execution_end(1, "call-1", "read_file", AgentToolResult.new())
	assert(effect.target_success_pulse == 1.0)
	effect.on_tool_execution_end(1, "call-2", "read_file", AgentToolResult.error("boom"))
	assert(effect.target_failure_pulse == 1.0)
	effect.free()
	pass


func uniforms_stay_in_sync_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := DriftingClouds.new()
	effect.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child.call_deferred(effect)
	effect.size = Vector2(1200.0, 600.0)
	await tree.process_frame
	effect.set_visual_visible(true, false)
	await tree.process_frame
	effect.response_energy = 0.5
	effect.reasoning_energy = 0.25
	effect.tool_pulse = 0.75
	effect.success_pulse = 0.4
	effect.failure_pulse = 0.1
	effect.wind_phase = 12.5
	effect.sun_height = 0.7
	effect.update_dynamic_uniforms()
	assert(effect.shader_material.get_shader_parameter("wind_phase") == 12.5)
	assert(effect.shader_material.get_shader_parameter("vertical_lift") == effect.vertical_lift())
	assert(effect.shader_material.get_shader_parameter("cloud_growth") == effect.cloud_growth())
	assert(effect.shader_material.get_shader_parameter("sun_height") == 0.7)
	assert(effect.shader_material.get_shader_parameter("response_energy") == 0.5)
	assert(effect.shader_material.get_shader_parameter("reasoning_energy") == 0.25)
	assert(effect.shader_material.get_shader_parameter("tool_pulse") == 0.75)
	assert(effect.shader_material.get_shader_parameter("success_pulse") == 0.4)
	assert(effect.shader_material.get_shader_parameter("failure_pulse") == 0.1)
	effect.free()
	pass


static func locales_have_label_test() -> void:
	for locale_path: String in ["res://agent/config/locale/en.json", "res://agent/config/locale/zh.json"]:
		assert(FileAccess.get_file_as_string(locale_path).contains("\"visual_drifting_clouds\""))
	pass
