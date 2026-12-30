extends RefCounted

const AGENT := preload("res://agent/Agent.tscn")
const PREVIEW := preload("res://agent/test/visual/VisualEffectPreview.gd")
const Type := VisualControl.Type

## Mount the real UI without starting services or opening saved sessions.
class TestAgent extends Agent:
	func _ready() -> void:
		apply_theme()
		agent_session_sidebar.setup()
		agent_chat_input.setup(input_bar, input_wrap, input_inner, input_field, send_button)
		pass

	func apply_main_window_chrome() -> void:
		pass

	func _exit_tree() -> void:
		pass


static func visual_type_order_matches_preview_groups_test() -> void:
	var ordered: Array[int] = [Type.NONE, Type.RANDOM]
	for group: Dictionary in PREVIEW.EFFECT_GROUPS:
		for effect: Dictionary in group["effects"]:
			ordered.append(effect["type"])
	assert(ordered == Type.values())
	pass


static func every_effect_mounts_on_the_expected_layer_test() -> void:
	assert(VisualControl.BACKGROUND_LAYER < 0 and VisualControl.OVERLAY_LAYER > 0)
	for id: int in Type.values():
		if id == Type.NONE or id == Type.RANDOM:
			continue
		var visuals := VisualControl.new()
		var effect := SimulateAgent.prepare_effect(visuals, id as VisualControl.Type)
		var name := str(Type.find_key(id))
		assert(effect != null and effect.get_parent() == visuals, name)
		var background := id in [Type.CIRCUIT_BOARD, Type.LAVA_LAMP, Type.SAND_DUNES, Type.NOISE_TERRAIN]
		var expected := VisualControl.BACKGROUND_LAYER if background else VisualControl.OVERLAY_LAYER
		assert(visuals.layer == expected, name)
		visuals.free()
	pass


func switching_to_circuit_board_and_back_sets_layer_before_tree_entry_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(320, 180))
	var visuals := VisualControl.new()
	stage.add_child(visuals)
	var layers: Array[int] = []
	visuals.child_entered_tree.connect(func(_child: Node) -> void: layers.append(visuals.layer))
	SimulateAgent.prepare_effect(visuals, Type.RIPPLE_SURFACE)
	SimulateAgent.prepare_effect(visuals, Type.CIRCUIT_BOARD)
	SimulateAgent.prepare_effect(visuals, Type.GAME_OF_LIFE)
	assert(layers == [VisualControl.OVERLAY_LAYER, VisualControl.BACKGROUND_LAYER, VisualControl.OVERLAY_LAYER])
	stage.free()
	pass


func mount_agent() -> Agent:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SubViewport.new()
	stage.size = Vector2i(1280, 720)
	tree.root.add_child(stage)
	var app: Agent = AGENT.instantiate()
	app.set_script(TestAgent)
	stage.add_child(app)
	# Let apply_theme's deferred window update finish before teardown.
	await tree.process_frame
	return app


func switching_from_go_board_to_jarvis_keeps_overlay_test() -> void:
	var app := await mount_agent()
	var visuals: VisualControl = app.get_node("VisualControl")
	assert(RenderingServer.get_default_clear_color().is_equal_approx(Colors.app_background))
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.GO_BOARD)
	visuals.on_agent_start(-1)
	var board := visuals.current_effect as GoBoard
	assert(board != null and board.visible)
	assert(visuals.layer == VisualControl.OVERLAY_LAYER)
	assert(app.chat_area_panel.get_theme_stylebox("panel") is StyleBoxEmpty)
	assert(board.find_children("*", "BackBufferCopy", true, false).size() == 1)
	assert(board.get_global_rect() == app.get_global_rect())
	var chat_rect := app.chat_area_panel.get_global_rect()
	app.body_split.split_offset = roundi(app.agent_session_sidebar.size.x) + 80
	await app.get_tree().process_frame
	await app.get_tree().process_frame
	assert(app.chat_area_panel.get_global_rect() != chat_rect)
	assert(board.get_global_rect() == app.get_global_rect())

	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.JARVIS)
	visuals.on_session_stop(-1, "Stop.")
	board.fade_tween.custom_step(board.fade_out_seconds() + 0.1)
	visuals.on_agent_start(-2)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	assert(visuals.current_effect is JarvisControl)
	assert(RenderingServer.get_default_clear_color().is_equal_approx(Colors.app_background))
	assert(visuals.current_effect.get_canvas_layer_node() == visuals)
	assert(visuals.layer == VisualControl.OVERLAY_LAYER)
	assert(visuals.current_effect.get_rect() == Rect2(Vector2.ZERO, app.size))
	app.get_viewport().free()
	pass


func run_effect_hides_decorations_until_last_session_stops_test() -> void:
	var app := await mount_agent()
	var toolbar := app.agent_toolbar
	var sidebar := app.agent_session_sidebar
	var visuals: VisualControl = app.get_node("VisualControl")

	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.NONE)
	AgentEvents.events.agent_start.emit(-1)
	assert(visuals.current_effect == null and toolbar.sky.visible and sidebar.landscape.visible)
	AgentEvents.events.session_stop.emit(-1, "")
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.PIXEL_CITY)
	AgentEvents.events.agent_start.emit(-1)
	var effect := visuals.current_effect
	assert(effect.visible and not toolbar.sky.visible and not sidebar.landscape.visible)
	assert(not sidebar.pinned_section.rule.visible and not sidebar.chats_section.rule.visible)
	assert(not sidebar.new_session_button.sky.get_shader_parameter("decorated"))
	assert(toolbar.workspace_button.is_visible_in_tree() and sidebar.new_session_button.is_visible_in_tree())
	RuntimeManager.get_or_create_runtime(-2)
	AgentEvents.events.agent_start.emit(-2)
	AgentEvents.events.session_stop.emit(-1, "")
	assert(not visuals.finishing and not toolbar.sky.visible and not sidebar.landscape.visible)
	RuntimeManager.remove_runtime(-2)
	AgentEvents.events.session_stop.emit(-2, "")
	assert(effect.visible and toolbar.sky.visible and sidebar.landscape.visible)
	AgentEvents.events.agent_start.emit(-1)
	assert(visuals.current_effect == effect and not toolbar.sky.visible and not sidebar.landscape.visible)
	AgentEvents.events.session_stop.emit(-1, "")
	effect.fade_tween.custom_step(effect.fade_out_seconds() + 0.1)
	assert(not effect.visible and toolbar.sky.visible and sidebar.landscape.visible)
	assert(sidebar.pinned_section.rule.visible and sidebar.chats_section.rule.visible)
	assert(sidebar.new_session_button.sky.get_shader_parameter("decorated"))
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	app.get_viewport().free()
	pass
