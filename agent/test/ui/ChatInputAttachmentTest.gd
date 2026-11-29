extends RefCounted

## Attachment rows share the composer's Markdown shapes: a folder keeps the folder link the `@` list
## produces, everything else stays the file link, and Explorer's `.uid` / `.import` sidecars are skipped.
## The folder-or-file decision itself lives in [method MarkdownHelper.format_path_as_markdown] and is
## tested with the other formatters in MarkdownParserTest.


func join_markdown_for_attachments_test() -> void:
	var workspace := make_attachment_workspace()
	var attachment := ChatInputAttachment.new()
	var field := TextEdit.new()
	attachment.input_field = field
	var folder := workspace.path_join("docs")
	var file := workspace.path_join("docs/notes.md")
	assert(attachment.join_markdown_for_attachments(PackedStringArray([folder]))
		== MarkdownHelper.format_path_as_markdown(folder) + "    ")
	# The `.uid` sidecar Explorer lists next to the file is dropped, and existing composer text keeps a
	# separator on both sides.
	var files := PackedStringArray([folder, file, file + ".uid"])
	assert(attachment.join_markdown_for_attachments(files) == (
		MarkdownHelper.format_path_as_markdown(folder) + "    "
		+ "    " + MarkdownHelper.format_path_as_markdown(file) + "    "))
	field.text = "hi"
	assert(attachment.join_markdown_for_attachments(PackedStringArray([file])).begins_with("    "))
	field.free()
	pass


## A drop is accepted anywhere in the window: `files_dropped` is already the window-level signal, so
## the attachment checks no hit area. The composer expands first and the deferred insert then puts
## the folder link at the caret.
func dropped_folder_lands_in_composer_test() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var bar := Control.new()
	tree.root.add_child(bar)
	var field := TextEdit.new()
	bar.add_child(field)
	var attachment := ChatInputAttachment.new()
	attachment.input_bar = bar
	attachment.input_field = field
	var prepared: Array[bool] = [false]
	attachment.prepare_drop = func() -> void: prepared[0] = true
	attachment.focus_input = func() -> void: pass
	attachment.restore_caret = func() -> void: pass
	var folder := make_attachment_workspace().path_join("docs")
	attachment.on_files_dropped(PackedStringArray([folder]))
	assert(prepared[0])
	assert(attachment.is_drop_focus_guarded())
	# The insert is deferred so the expand tween starts before the text lands.
	await tree.process_frame
	await tree.process_frame
	assert(field.text == MarkdownHelper.format_path_as_markdown(folder) + "    ")
	# Drain the drop guard and focus retry timers before tearing the fake composer down.
	await tree.create_timer(0.5).timeout
	bar.queue_free()
	pass


func make_attachment_workspace() -> String:
	var workspace := FileUtils.normalize_path("user://chat_input_attachment_test")
	DirAccess.make_dir_recursive_absolute(workspace.path_join("docs"))
	FileUtils.write_string_to_file(workspace.path_join("docs/notes.md"), "x")
	return workspace
