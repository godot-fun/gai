extends RefCounted

const AGENT := preload("res://agent/Agent.tscn")
const PREVIEW := preload("res://agent/test/visual/VisualEffectPreview.gd")
const Type := Visuals.Type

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


static func visual_labels_follow_locale_test() -> void:
	var original := TranslationServer.get_locale()
	var failures: Array[String] = []
	for language: String in [I18n.ZH, I18n.EN]:
		var data := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[language].locale_path)
		var translation := I18n.create_translation(data)
		TranslationServer.add_translation(translation)
		TranslationServer.set_locale(data.locale)
		for name: String in Type:
			var key := "agent.toolbar.visual_" + name.to_lower()
			var expected: String = data.data.get(key, "")
			if expected.is_empty() or Visuals.label(Type[name]) != expected:
				failures.append(language + " " + key)
		var unknown := -1
		if Visuals.label(unknown as Visuals.Type) != Visuals.label(Type.RANDOM):
			failures.append(language + " unknown type")
		TranslationServer.remove_translation(translation)
	TranslationServer.set_locale(original)
	assert(failures.is_empty(), str(failures))
	pass


static func visual_type_order_matches_preview_groups_test() -> void:
	var ordered: Array[int] = [Type.NONE, Type.RANDOM]
	for effects: Array in PREVIEW.EFFECT_GROUPS.values():
		assert(not effects.is_empty())
		ordered.append_array(effects)
	assert(ordered == Type.values())
	pass


static func factory_creates_every_selection_except_none_test() -> void:
	assert(Visuals.create(Type.NONE) == null)
	for id: int in Type.values():
		if id == Type.NONE:
			continue
		var effect := Visuals.create(id as Visuals.Type)
		assert(effect != null and effect.get_parent() == null, str(Type.find_key(id)))
		effect.free()
	pass


static func factory_falls_back_for_unknown_settings_test() -> void:
	for id: int in [-1, Type.values().max() + 1]:
		var effect := Visuals.create(id as Visuals.Type)
		assert(effect != null and effect.get_parent() == null)
		effect.free()
	pass


static func every_effect_mounts_above_ui_test() -> void:
	for id: int in Type.values():
		if id == Type.NONE or id == Type.RANDOM:
			continue
		var visuals := VisualLayer.new()
		var initial_layer := visuals.layer
		assert(initial_layer > 0)
		var effect := SimulateAgent.prepare_effect(visuals, id as Visuals.Type)
		var name := str(Type.find_key(id))
		assert(effect != null and effect.get_parent() == visuals, name)
		assert(visuals.layer == initial_layer, name)
		visuals.free()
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


func toolbar_checks_only_the_effective_selection_test() -> void:
	var app := await mount_agent()
	var button := app.agent_toolbar.visuals_button
	var original := Setting.configFile
	Setting.configFile = ConfigFile.new()
	var checked: Array[int] = []
	for id: int in [-1, Type.values().max() + 1, Type.NONE, Type.GO_BOARD]:
		Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, id)
		button.refresh_menu()
		for index in button.popup.item_count:
			if button.popup.is_item_checked(index):
				checked.append(button.popup.get_item_id(index))
	Setting.configFile = original
	app.get_viewport().free()
	assert(checked == [Type.RANDOM, Type.RANDOM, Type.NONE, Type.GO_BOARD])
	pass


func switching_from_go_board_to_jarvis_keeps_overlay_test() -> void:
	var app := await mount_agent()
	var visuals: VisualLayer = app.get_node("VisualLayer")
	assert(RenderingServer.get_default_clear_color().is_equal_approx(Colors.app_background))
	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.GO_BOARD)
	visuals.on_agent_start(-1)
	var board := visuals.current_effect as GoBoard
	assert(board != null and board.visible)
	assert(visuals.layer > 0)
	assert(app.chat_area_panel.get_theme_stylebox("panel") is StyleBoxEmpty)
	assert(board.find_children("*", "BackBufferCopy", true, false).size() == 1)
	assert(board.get_global_rect() == app.get_global_rect())
	var chat_rect := app.chat_area_panel.get_global_rect()
	app.body_split.split_offset = roundi(app.agent_session_sidebar.size.x) + 80
	await app.get_tree().process_frame
	await app.get_tree().process_frame
	assert(app.chat_area_panel.get_global_rect() != chat_rect)
	assert(board.get_global_rect() == app.get_global_rect())

	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.JARVIS)
	visuals.on_session_stop(-1, "Stop.")
	board.fade_tween.custom_step(board.fade_out_seconds() + 0.1)
	visuals.on_agent_start(-2)
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, previous)
	assert(visuals.current_effect is JarvisControl)
	assert(RenderingServer.get_default_clear_color().is_equal_approx(Colors.app_background))
	assert(visuals.current_effect.get_canvas_layer_node() == visuals)
	assert(visuals.layer > 0)
	assert(visuals.current_effect.get_rect() == Rect2(Vector2.ZERO, app.size))
	app.get_viewport().free()
	pass


func run_effect_hides_decorations_until_last_session_stops_test() -> void:
	var app := await mount_agent()
	var toolbar := app.agent_toolbar
	var sidebar := app.agent_session_sidebar
	var visuals: VisualLayer = app.get_node("VisualLayer")

	var previous := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.NONE)
	AgentEvents.events.agent_start.emit(-1)
	assert(visuals.current_effect == null and toolbar.sky.visible and sidebar.landscape.visible)
	AgentEvents.events.session_stop.emit(-1, "")
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.PIXEL_CITY)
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
