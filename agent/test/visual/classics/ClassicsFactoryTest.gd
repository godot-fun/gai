extends RefCounted


static func every_classic_type_creates_its_effect_test() -> void:
	var expected: Dictionary[Visuals.Type, String] = {
		Visuals.Type.WARP_SPEED: "WarpSpeed",
		Visuals.Type.GAME_OF_LIFE: "GameOfLife",
		Visuals.Type.PIPES_3D: "Pipes3D",
		Visuals.Type.LAVA_LAMP: "LavaLamp",
		Visuals.Type.DOOM_FIRE: "DoomFire",
		Visuals.Type.FRACTAL_ZOOM: "FractalZoom",
		Visuals.Type.TESLA_LIGHTNING: "TeslaLightning",
		Visuals.Type.MURMURATION: "Murmuration",
	}
	for visual_type: Visuals.Type in expected:
		var effect := Visuals.create(visual_type)
		assert(effect != null)
		assert(effect.get_script().get_global_name() == expected[visual_type])
		effect.free()
	pass


static func every_classic_type_has_translations_test() -> void:
	for locale_path: String in ["res://agent/i18n/locale/en.json", "res://agent/i18n/locale/zh.json"]:
		var text := FileAccess.get_file_as_string(locale_path)
		for visual_name: String in ["warp_speed", "game_of_life", "pipes_3d", "lava_lamp", "doom_fire", "fractal_zoom", "tesla_lightning", "murmuration"]:
			assert(text.contains("\"visual_%s\"" % visual_name))
	pass


func classic_effects_survive_a_full_event_sequence_in_tree_test() -> void:
	var scene_tree := Engine.get_main_loop() as SceneTree
	for visual_type: Visuals.Type in [Visuals.Type.WARP_SPEED, Visuals.Type.GAME_OF_LIFE,
			Visuals.Type.PIPES_3D, Visuals.Type.LAVA_LAMP, Visuals.Type.DOOM_FIRE, Visuals.Type.FRACTAL_ZOOM,
			Visuals.Type.TESLA_LIGHTNING, Visuals.Type.MURMURATION]:
		var effect := Visuals.create(visual_type)
		scene_tree.root.add_child.call_deferred(effect)
		await scene_tree.process_frame
		effect.size = Vector2(1280.0, 720.0)
		effect.on_agent_start(1)
		effect.set_visual_visible(true, false)
		effect.on_turn_start(1)
		effect.on_message_update(1, "thinking about the plan", OpenAiClient.STREAM_KIND_REASONING)
		effect.on_message_update(1, "streamed answer chunk", OpenAiClient.STREAM_KIND_CONTENT)
		effect.on_tool_execution_start(1, "t1", "grep", {} as Dictionary[String, Variant])
		effect.on_tool_execution_start(1, "t2", "read_file", {} as Dictionary[String, Variant])
		for _frame in range(3):
			await scene_tree.process_frame
		effect.on_tool_execution_end(1, "t1", "grep", AgentToolResult.ok("done"))
		effect.on_tool_execution_end(1, "t2", "read_file", AgentToolResult.error("boom"))
		effect.on_message_complete(1, null)
		effect.on_turn_end(1)
		for _frame in range(3):
			await scene_tree.process_frame
		effect.queue_free()
		await scene_tree.process_frame
	pass
