extends RefCounted

const AGENT := preload("res://agent/Agent.tscn")
const Type := VisualControl.Type

## Expected foreground effects independent of each effect's implementation.
const OVERLAYS := [
	Type.JARVIS, Type.CAT_3D, Type.SHIBA_3D,
	Type.TRANSFORMER, Type.EVENT_HORIZON, Type.HOLO_FOIL, Type.SOAP_BUBBLES,
	Type.FILTER_CAROUSEL, Type.ELECTRONIC_CONTOURS, Type.READING_LOUPE,
	Type.PHOSPHOR_SCOPE, Type.HEAT_MIRAGE, Type.EINK_REFRESH, Type.IMPOSSIBLE_ROOM,
	Type.PHASE_WEAVE, Type.TOPOLOGICAL_FOLD, Type.INTERFACE_DELAMINATION,
	Type.ZERO_GRAVITY, Type.RECURSIVE_REALITY_COLLAPSE, Type.EMBER_SNAP,
	Type.RIPPLE_SURFACE, Type.THERMAL_TRACE, Type.INK_FLUID, Type.GLASS_RAIN,
	Type.DATAMOSH, Type.DARKROOM,
]


class DefaultEffect extends VisualEffect:
	pass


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


static func new_effect_defaults_to_background_test() -> void:
	var effect := DefaultEffect.new()
	assert(not effect.is_overlay())
	effect.free()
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
		var overlay := id in OVERLAYS
		assert(effect.is_overlay() == overlay, name)
		var expected := VisualControl.OVERLAY_LAYER if overlay else VisualControl.BACKGROUND_LAYER
		assert(visuals.layer == expected, name)
		visuals.free()
	pass


func simulation_layers_are_set_on_tree_entry_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SimulateAgent.create_visual_viewport(tree.root, Vector2i(320, 180))
	var visuals := VisualControl.new()
	stage.add_child(visuals)
	var layers: Array[int] = []
	visuals.child_entered_tree.connect(func(_child: Node) -> void: layers.append(visuals.layer))
	SimulateAgent.prepare_effect(visuals, Type.RIPPLE_SURFACE)
	SimulateAgent.prepare_effect(visuals, Type.GAME_OF_LIFE)
	assert(layers == [VisualControl.OVERLAY_LAYER, VisualControl.BACKGROUND_LAYER])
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


func switching_from_go_board_to_jarvis_restores_overlay_test() -> void:
	var app := await mount_agent()
	var visuals: VisualControl = app.get_node("VisualControl")
	assert(RenderingServer.get_default_clear_color().is_equal_approx(Colors.app_background))
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, VisualControl.Type.GO_BOARD)
	visuals.on_agent_start(-1)
	var board := visuals.current_effect as GoBoard
	assert(board != null and board.visible)
	assert(visuals.layer == VisualControl.BACKGROUND_LAYER)
	assert(app.chat_area_panel.get_theme_stylebox("panel") is StyleBoxEmpty)
	assert(board.find_children("*", "BackBufferCopy", true, false).is_empty())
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
