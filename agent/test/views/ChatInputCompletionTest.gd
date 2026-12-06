extends RefCounted

## Popup flow on a real [ChatInputEdit]: the engine only keeps its completion state on a live node, so
## these tests drive [method ChatInputCompletion.async_refresh] and [method ChatInputCompletion.confirm]
## the way the field's virtuals do on a keystroke and on Enter.


## A file row replaces the whole `@token` with the shared Markdown link and closes the list.
func file_row_accept_links_the_file_test() -> void:
	var workspace := make_scratch_workspace("accept")
	var prior_workspace := swap_workspace(workspace)
	var field := make_field("@not")
	var completion: ChatInputCompletion = field.completion
	await completion.async_refresh()
	# `notes.md` at the workspace top is offered before `docs/notes.md`, the shallower path winning.
	assert(completion.options.size() == 2)
	assert(completion.options[0].insert_text
		== MarkdownHelper.format_path_as_markdown(workspace.path_join("notes.md")) + " ")
	assert(completion.is_popup_open())
	field.set_code_completion_selected_index(0)
	await completion.confirm()
	assert(field.text == MarkdownHelper.format_path_as_markdown(workspace.path_join("notes.md")) + " ")
	assert(not completion.is_popup_open())
	field.free()
	swap_workspace(prior_workspace)
	pass


## A folder row stays open: `@docs/` is left under the caret so the next level lists right away — led by
## the folder itself, whose row leaves the same Markdown link a file row leaves.
func folder_row_accept_keeps_drilling_test() -> void:
	var workspace := make_scratch_workspace("drill")
	var prior_workspace := swap_workspace(workspace)
	var field := make_field("@do")
	var completion: ChatInputCompletion = field.completion
	await completion.async_refresh()
	assert(completion.options[0].insert_text == "@docs/")
	field.set_code_completion_selected_index(0)
	await completion.confirm()
	assert(field.text == "@docs/")
	assert(completion.is_popup_open())
	assert(completion.options.size() == 2)
	assert(completion.options[0].insert_text
		== MarkdownHelper.format_path_as_markdown(workspace.path_join("docs/")) + " ")
	assert(completion.options[1].insert_text == MarkdownHelper.format_path_as_markdown(
		workspace.path_join("docs/notes.md")) + " ")
	field.set_code_completion_selected_index(0)
	await completion.confirm()
	assert(field.text == MarkdownHelper.format_path_as_markdown(workspace.path_join("docs/")) + " ")
	assert(not completion.is_popup_open())
	field.free()
	swap_workspace(prior_workspace)
	pass


## The same accept path serves `/skill`: the whole command is replaced, not just the typed tail, and
## the trailing blank keeps the list closed.
func skill_row_accept_replaces_the_command_test() -> void:
	var field := make_field("/aud")
	var completion: ChatInputCompletion = field.completion
	completion.options = [ChatInputCompletionProvider.CompletionRow.new("/audio-trim", "/audio-trim ")]
	completion.options[0].font_color = Color.WHITE
	field.update_code_completion_options(true)
	assert(completion.is_popup_open())
	field.set_code_completion_selected_index(0)
	await completion.confirm()
	assert(field.text == "/audio-trim ")
	assert(not completion.is_popup_open())
	field.free()
	pass


## A caret parked in the middle of the mention still leaves one clean reference behind.
func accept_replaces_the_typed_tail_test() -> void:
	var workspace := make_scratch_workspace("tail")
	var prior_workspace := swap_workspace(workspace)
	var field := make_field("@do cs", 3)
	var completion: ChatInputCompletion = field.completion
	await completion.async_refresh()
	assert(completion.options[0].insert_text == "@docs/")
	field.set_code_completion_selected_index(0)
	await completion.confirm()
	assert(field.text == "@docs/ cs")
	field.free()
	swap_workspace(prior_workspace)
	pass


func only_one_provider_claims_the_caret_test() -> void:
	var workspace := make_scratch_workspace("providers")
	var prior_workspace := swap_workspace(workspace)
	var field := make_field("/agent")
	var completion: ChatInputCompletion = field.completion
	assert(completion.active_provider() == completion.skill_completion)
	field.text = "@age"
	field.set_caret_column(4)
	assert(completion.active_provider() == completion.file_completion)
	field.text = "hello"
	field.set_caret_column(5)
	assert(completion.active_provider() == null)
	await completion.async_refresh()
	assert(not completion.is_popup_open())
	assert(completion.options.is_empty())
	field.free()
	swap_workspace(prior_workspace)
	pass


func swap_workspace(workspace: String) -> String:
	var prior_workspace := Workspace.get_workspace_dir()
	Workspace.set_workspace_dir(workspace)
	return prior_workspace


func make_field(text: String, caret_column: int = -1) -> ChatInputEdit:
	var field := ChatInputEdit.new()
	var completion := ChatInputCompletion.new()
	completion.setup(field)
	field.text = text
	field.set_caret_line(0, false)
	field.set_caret_column(text.length() if caret_column < 0 else caret_column, false)
	return field


func make_scratch_workspace(name: String) -> String:
	var workspace := FileUtils.normalize_path("user://chat_input_completion/" + name)
	# The folder is reused across runs, so start from empty: a leftover file would fail the expectation.
	FileUtils.delete_file_or_directory(workspace)
	DirAccess.make_dir_recursive_absolute(workspace.path_join("docs"))
	var file := FileAccess.open(workspace.path_join("notes.md"), FileAccess.WRITE)
	file.store_string("x")
	file.close()
	file = FileAccess.open(workspace.path_join("docs/notes.md"), FileAccess.WRITE)
	file.store_string("x")
	file.close()
	return workspace
