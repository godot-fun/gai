extends Object

## Regression guard for plain-text chat-bubble previews.

const PREVIEW_LINES := 3

const LINE := "The default parameter values of glob.bind(a, b, true, 0.0, false, 64) pass every argument explicitly, so the merge path stays explicit and should be fine."


func preview_text_keeps_the_tail_test() -> void:
	var body := "first\nsecond\nthird\nfourth"
	assert(BubblePreview.preview_text(body, PREVIEW_LINES) == "second\nthird\nfourth")
	assert(BubblePreview.preview_text(body, 2) == "third\nfourth")
	pass


func preview_text_drops_trailing_blank_lines_test() -> void:
	assert(BubblePreview.preview_text("first\nsecond\n\n", PREVIEW_LINES) == "first\nsecond")
	assert(BubblePreview.hidden_line_count("first\nsecond\n\n", 1) == 1)
	pass


func short_preview_is_visible_test() -> void:
	var host := add_host()
	await settled()
	var body_label := BubbleContainer.create_plain_text_label(StringUtils.EMPTY)
	var view_button := Button.new()
	var line_label := Label.new()
	host.add_child(body_label)
	await settled()

	BubblePreview.apply(body_label, view_button, line_label, "Short thought", PREVIEW_LINES)
	await settled()
	assert(body_label.visible)
	assert(body_label.text == "Short thought")
	assert(body_label.size.y > 0.0)
	host.queue_free()
	pass


## Streams a reply into a real bubble: every refresh has to keep the window on the tail.
func streaming_preview_tracks_the_tail_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "%s\n%s\n%s" % [LINE, LINE, LINE])
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	for i in 6:
		entry.body += "\n" + LINE
		bubble.refresh(entry)
		await settled()
		assert(bubble.body_label.visible)
		assert(bubble.body_label.size.y > 0.0)
	host.queue_free()
	pass


## Bubble kinds are built by the factory before they enter the tree; the plain Label still
## needs to get a natural layout after it is attached.
func loaded_entry_sizes_its_window_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "%s\n%s\n%s\n%s\n%s" % [LINE, LINE, LINE, LINE, LINE])
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	assert(bubble.body_label.visible)
	assert(bubble.body_label.size.y > 0.0)
	host.queue_free()
	pass


## A bubble can be created before the first reasoning chunk arrives; the later refresh must
## make the plain Label visible instead of leaving the header-only card in place.
func empty_bubble_accepts_streamed_text_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, StringUtils.EMPTY)
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	entry.body = LINE
	bubble.refresh(entry)
	await settled()
	assert(bubble.body_label.visible)
	assert(bubble.body_label.text == LINE)
	assert(bubble.body_label.get_line_count() > 0)
	host.queue_free()
	pass


## Re-wrapping at another width keeps the label's own scroll following on the tail.
func narrower_column_keeps_the_tail_test() -> void:
	var host := add_host()
	await settled()
	var body_label := BubbleContainer.create_plain_text_label("%s\n%s\n%s" % [LINE, LINE, LINE])
	host.add_child(body_label)
	await settled()
	BubblePreview.apply(body_label, Button.new(), Label.new(), "%s\n%s\n%s" % [LINE, LINE, LINE], PREVIEW_LINES)
	await settled()
	var wide_line_count := body_label.get_line_count()

	host.size.x = 180.0
	await settled()
	BubblePreview.apply(body_label, Button.new(), Label.new(), "%s\n%s\n%s" % [LINE, LINE, LINE], PREVIEW_LINES)
	await settled()
	assert(body_label.get_line_count() > wide_line_count)
	assert(body_label.visible)
	assert(body_label.size.y > 0.0)
	host.queue_free()
	pass


static func add_host() -> Control:
	var host := VBoxContainer.new()
	host.size = Vector2(260.0, 0.0)
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(host)
	return host


static func settled() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame
	pass
