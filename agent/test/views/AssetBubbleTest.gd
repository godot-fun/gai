extends Object

## AssetBubble — the media a run added or removed, one clickable path per line.

const WIDTH := 440.0


func renders_one_clickable_line_per_asset_test() -> void:
	var host := add_host()
	await settled()
	var records := PackedStringArray(["image\tadded\tasset/hero.png", "3d\tremoved\tasset/robot.glb"])
	var entry := ChatEntry.new(ChatEntry.KIND_ASSET_DIFF, ChatEntry.TITLE_ASSET_DIFF, FileUtils.NEWLINE_LF.join(records))
	var bubble := AssetBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	assert(bubble.visible)
	# Paths come straight from the record, with a `+` or `-` mark instead of line counts.
	var text := bubble.markdown_label.get_parsed_text()
	assert(text.contains("asset/hero.png"))
	assert(text.contains("asset/robot.glb"))
	assert(text.contains("+"))
	assert(text.contains("-"))
	assert(not text.contains("image"))
	assert(not text.contains("added"))
	# Every path is a link, exactly like a file in the Git Diff bubble.
	assert(bubble.markdown_label.meta_clicked.get_connections().size() == 1)
	host.queue_free()
	pass


static func add_host() -> Control:
	var host := VBoxContainer.new()
	host.size = Vector2(WIDTH, 0.0)
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(host)
	return host


static func settled() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame
	pass
