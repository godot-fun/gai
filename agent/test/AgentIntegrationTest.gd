extends IntegrationTest

var integration_test_dir: String = ""


func _ready() -> void:
	Workspace.data_dir = "integration_test"
	integration_test_dir = Workspace.get_workspace_data_dir()
	Setting.file_path = Workspace.get_cloud_data_dir("setting.config")
	super._ready()
	pass


func _exit_tree() -> void:
	FileUtils.delete_file_or_directory(integration_test_dir)
	pass
