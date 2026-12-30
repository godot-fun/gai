extends RefCounted


static func visual_type_defaults_and_fallback_test() -> void:
	var original := Setting.configFile
	Setting.configFile = ConfigFile.new()
	var initial := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, -1)
	var fallback := AgentSetting.get_visual_type()
	Setting.set_int(AgentSetting.VISUAL_TYPE_KEY, Visuals.Type.NONE)
	var disabled := AgentSetting.get_visual_type()
	Setting.configFile = original
	assert(initial == Visuals.Type.RANDOM and fallback == Visuals.Type.RANDOM)
	assert(disabled == Visuals.Type.NONE)
	pass


static func computer_tool_enabled_by_default_test() -> void:
	var original := Setting.configFile
	Setting.configFile = ConfigFile.new()
	var enabled_by_default := AgentSetting.get_computer_tool_enabled()
	Setting.set_bool(AgentSetting.COMPUTER_TOOL_ENABLED_KEY, false)
	var enabled_after_disabling := AgentSetting.get_computer_tool_enabled()
	Setting.configFile = original
	assert(enabled_by_default)
	assert(not enabled_after_disabling)
	pass


static func setting_button_roles_test() -> void:
	var action := Button.new()
	ButtonStyle.apply_action_button(action)
	var action_normal := action.get_theme_stylebox("normal") as StyleBoxFlat
	assert(action_normal.bg_color == Colors.blue_grey_surface)
	assert(action_normal.border_width_left == 0)
	assert(action_normal.corner_radius_top_left == ControlSize.radius_lg)
	action.free()
	pass


static func editor_discovery_cache_test() -> void:
	EditorDiscovery.invalidate_cache()
	var first_result: Variant = await ExecutorHelper.async_execute_pooled(EditorDiscovery.discover)
	var second_result: Variant = await ExecutorHelper.async_execute_pooled(EditorDiscovery.discover)
	var first := first_result as Array[EditorApplication]
	var second := second_result as Array[EditorApplication]
	assert(not first.is_empty())
	assert(first.size() == second.size())
	assert(first[0] == second[0])
	assert(first[0].id == EditorDiscovery.BUILTIN_ID)
	pass


static func editor_discovery_find_editor_test() -> void:
	var vscode := EditorApplication.new("vscode", "Visual Studio Code", "code.exe", "")
	var zed := EditorApplication.new("zed", "Zed", "zed.exe", "")
	assert(EditorDiscovery.find_editor([vscode, zed], "zed") == zed)
	assert(EditorDiscovery.find_editor([vscode, zed], "missing") == null)
	pass


static func editor_discovery_system_entries_test() -> void:
	EditorDiscovery.invalidate_cache()
	var discovered: Variant = await ExecutorHelper.async_execute_pooled(EditorDiscovery.discover)
	var editors := discovered as Array[EditorApplication]
	assert(EditorDiscovery.find_editor(editors, EditorDiscovery.FILE_EXPLORER_ID) != null)
	# Git Bash rides along with the detected Git install, so it only appears when Git is installed.
	var git_bash := EditorDiscovery.find_editor(editors, EditorDiscovery.GIT_BASH_ID)
	if OSUtils.is_windows() and FileAccess.file_exists(GitHelper.find_windows_git_bash()):
		assert(git_bash != null)
		assert(FileAccess.file_exists(git_bash.executable))
	# Missing paths report failure instead of launching anything.
	assert(not EditorDiscovery.open_in_file_explorer("res://editor-discovery-missing-path"))
	assert(not EditorDiscovery.open_in_git_bash("res://editor-discovery-missing-path"))
	pass


static func notification_sound_volume_round_trip_test() -> void:
	var original := AgentSetting.get_notification_sound_volume()
	AgentSetting.set_notification_sound_volume(35)
	assert(AgentSetting.get_notification_sound_volume() == 35)
	assert(is_equal_approx(AgentSetting.get_notification_sound_volume_linear(), 0.35))
	AgentSetting.set_notification_sound_volume(AgentSetting.MAX_SOUND_VOLUME + 20)
	assert(AgentSetting.get_notification_sound_volume() == AgentSetting.MAX_SOUND_VOLUME)
	AgentSetting.set_notification_sound_volume(original)
	pass
