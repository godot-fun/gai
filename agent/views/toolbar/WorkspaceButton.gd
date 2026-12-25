class_name WorkspaceButton
extends Button

## Show the workspace path and open the workspace picker.


func setup() -> void:
	text = Workspace.get_workspace_dir()
	gdf.events.workspace_changed.connect(on_workspace_changed)
	AgentToolbarButton.bind_theme(apply_theme)
	pass


func apply_theme() -> void:
	AgentToolbarButton.style_tool(self, text + "\n" + I18n.t("agent.workspace.choose"))
	pass


func _pressed() -> void:
	if RuntimeManager.has_running_sessions() or CompactionManager.has_compacting_sessions():
		Alert.alert(I18n.t("agent.workspace.running"), Colors.error)
		return
	WorkspaceWindow.show_workspace()
	pass


func on_workspace_changed(new_path: String) -> void:
	text = new_path
	apply_theme()
	pass
