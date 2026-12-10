extends Object

## AssetBubble — assets the run added or removed, grouped by kind.

const WIDTH := 440.0


func renders_groups_in_report_order_test() -> void:
	var host := add_host()
	await settled()
	var records := PackedStringArray([
		"image\tadded\tasset/hero.png",
		"image\tremoved\tasset/player_old.png",
		"3d\tadded\tasset/robot.glb",
	])
	var entry := ChatEntry.new(ChatEntry.KIND_ASSET_DIFF, ChatEntry.TITLE_ASSET_DIFF, FileUtils.NEWLINE_LF.join(records))
	var bubble := AssetBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	assert(bubble.visible)
	var text := bubble.markdown_label.get_parsed_text()
	assert(text.contains("asset/hero.png"))
	assert(text.contains("asset/player_old.png"))
	assert(text.contains("asset/robot.glb"))
	assert(text.contains(I18n.t("asset.category_image")))
	assert(text.contains(I18n.t("asset.category_3d")))
	assert(text.contains("+ "))
	assert(text.contains("- "))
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
