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
	var body := BubbleContainer.create_plain_text_edit(StringUtils.EMPTY)
	var view_button := Button.new()
	var line_label := Label.new()
	host.add_child(body)
	host.add_child(view_button)
	host.add_child(line_label)
	await settled()

	BubblePreview.apply(body, view_button, line_label, "Short thought", PREVIEW_LINES)
	await settled()
	assert(body.visible)
	assert(body.text == "Short thought")
	assert(body.size.y > 0.0)
	body.select_all()
	assert(body.get_selected_text() == "Short thought")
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
		assert(bubble.body.visible)
		assert(bubble.body.size.y > 0.0)
	host.queue_free()
	pass


## The preview window is capped, never re-opened: a streaming body may only grow the bubble and a
## body longer than the window stays pinned to exactly PREVIEW_LINES wrapped rows.
func streaming_preview_height_only_grows_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, LINE)
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	var previous_height := 0.0
	for i in 8:
		entry.body += "\n" + LINE
		bubble.refresh(entry)
		await settled()
		assert(bubble.body.size.y >= previous_height)
		previous_height = bubble.body.size.y

	assert(is_equal_approx(bubble.body.size.y, float(PREVIEW_LINES) * float(bubble.body.get_line_height())))
	host.queue_free()
	pass


## A short thought has to keep its own height instead of reserving blank preview rows.
func short_preview_has_no_blank_rows_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "ok")
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	assert(is_equal_approx(bubble.body.size.y, float(bubble.body.get_line_height())))
	host.queue_free()
	pass


## The window follows the tail by itself, so the mouse wheel has to keep scrolling the chat list, and
## the pinned height comes from the maximum size rather than a hand-computed row count.
func preview_window_leaves_scrolling_to_chat_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "%s\n%s\n%s" % [LINE, LINE, LINE])
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	assert(bubble.body.scroll_fit_content_height)
	assert(bubble.body.mouse_force_pass_scroll_events)
	assert(is_equal_approx(bubble.body.custom_maximum_size.y,
		float(PREVIEW_LINES) * BubblePreview.row_height(bubble.body)))
	host.queue_free()
	pass


## The window pins itself to the tail, so its own scrollbar must stay hidden instead of blinking in
## and out every time the streaming tail grows past the cap.
func preview_window_hides_its_scrollbar_test() -> void:
	var host := add_host()
	await settled()
	var entry := ChatEntry.new(ChatEntry.KIND_THINKING, ChatEntry.TITLE_THINKING, "%s\n%s\n%s" % [LINE, LINE, LINE])
	var bubble := ThinkingBubble.new()
	bubble.apply(1, entry)
	host.add_child(bubble)
	await settled()

	var bar := bubble.body.get_v_scroll_bar()
	assert(bar.has_theme_stylebox_override(&"grabber"))
	assert(bar.size.x == 0.0)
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

	assert(bubble.body.visible)
	assert(bubble.body.size.y > 0.0)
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
	assert(bubble.body.visible)
	assert(bubble.body.text == LINE)
	assert(bubble.body.get_line_count() > 0)
	host.queue_free()
	pass


## Re-wrapping at another width keeps the label's own scroll following on the tail.
func narrower_column_keeps_the_tail_test() -> void:
	var host := add_host()
	await settled()
	var body := BubbleContainer.create_plain_text_edit("%s\n%s\n%s" % [LINE, LINE, LINE])
	var view_button := Button.new()
	var line_label := Label.new()
	host.add_child(body)
	host.add_child(view_button)
	host.add_child(line_label)
	await settled()
	BubblePreview.apply(body, view_button, line_label, "%s\n%s\n%s" % [LINE, LINE, LINE], PREVIEW_LINES)
	await settled()
	var wide_line_count := body.get_line_count()

	host.size.x = 180.0
	await settled()
	BubblePreview.apply(body, view_button, line_label, "%s\n%s\n%s" % [LINE, LINE, LINE], PREVIEW_LINES)
	await settled()
	assert(body.get_line_count() >= wide_line_count)
	assert(body.visible)
	assert(body.size.y > 0.0)
	host.queue_free()
	pass


func switching_bubble_selection_test() -> void:
	var host := add_host()
	var header := BubbleContainer.create_plain_text_line_edit("Tool")
	var body := BubbleContainer.create_plain_text_edit("Thinking")
	var reply := MarkdownHelper.create_rich_text_label(Color.WHITE, "Agent", true)
	host.add_child(header)
	host.add_child(body)
	host.add_child(reply)
	await settled()

	header.grab_focus()
	header.select_all()
	assert(header.has_selection())
	body.grab_focus()
	body.select_all()
	assert(not header.has_selection())
	assert(body.has_selection())
	reply.grab_focus()
	reply.select_all()
	assert(not body.has_selection())
	assert(reply.get_selected_text() == "Agent")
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
