extends RefCounted

const AGENT := preload("res://agent/Agent.tscn")


## Mount the real UI without starting services or opening saved sessions.
class TestAgent extends Agent:
	func _ready() -> void:
		agent_session_sidebar.setup()
		agent_chat_input.setup(input_bar, input_wrap, input_inner, input_field, send_button)
		pass

	func _exit_tree() -> void:
		pass


func run_effect_hides_decorations_until_last_session_stops_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var stage := SubViewport.new()
	stage.size = Vector2i(1280, 720)
	tree.root.add_child(stage)
	var app: Agent = AGENT.instantiate()
	app.set_script(TestAgent)
	stage.add_child(app)
	var toolbar := app.agent_toolbar
	var sidebar := app.agent_session_sidebar
	var visuals: VisualControl = app.get_node("VisualOverlay/VisualControl")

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
	stage.free()
	pass
