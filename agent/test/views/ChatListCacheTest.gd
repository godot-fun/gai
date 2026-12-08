extends Object

## Regression guard for duplicate streaming bubbles: a list that is still filling must report the
## bubbles it already has, otherwise streaming appends a second one for the same entry.

## The newest entry is on screen long before the fill loop reaches the older ones.
func partial_build_resolves_its_bubbles_by_entry_test() -> void:
	var cache := ChatListCache.new()
	var container := MarginContainer.new()
	var entries := build_entries(3)
	cache.show(7, container)
	var newest_bubble := cache.append_entry(7, entries[2])
	assert(newest_bubble != null)
	assert(cache.get_list(7).get_child_count() == 1)
	assert(cache.get_bubble(7, entries[2]) == newest_bubble)
	assert(cache.get_bubble(7, entries[0]) == null)
	container.free()
	pass


## Removed bubbles are no longer found, so a later refresh cannot hit a freed one.
func remove_entries_forgets_removed_bubbles_test() -> void:
	var cache := ChatListCache.new()
	var container := MarginContainer.new()
	var entries := build_entries(3)
	cache.show(7, container)
	for entry: ChatEntry in entries:
		cache.append_entry(7, entry)
	cache.remove_entries(7, 1, false)
	assert(cache.get_list(7).get_child_count() == 2)
	assert(cache.get_bubble(7, entries[0]) != null)
	assert(cache.get_bubble(7, entries[1]) == null)
	assert(cache.get_bubble(7, entries[2]) != null)
	container.free()
	pass


## The bubble points at its entry, never back, so freeing the list releases the entries.
func freeing_the_list_releases_its_entries_test() -> void:
	var cache := ChatListCache.new()
	var container := MarginContainer.new()
	var entries := build_entries(2)
	cache.show(7, container)
	fill_list(cache, entries)
	var entry_ref: WeakRef = weakref(entries[1])
	entries.clear()
	container.free()
	assert(entry_ref.get_ref() == null)
	pass


## A bubble the fill loop inserted at the top is not "already there" — only the streamed tail counts.
func fill_check_reads_only_the_streamed_tail_test() -> void:
	var view := AgentChatView.new()
	var cache := ChatListCache.new()
	var container := MarginContainer.new()
	var entries := build_entries(3)
	cache.show(7, container)
	var chat_list := cache.get_list(7)
	var built := cache.append_entry(7, entries[0])
	chat_list.move_child(built, 0)
	cache.append_entry(7, entries[2])
	assert(view.has_streamed_bubble(chat_list, entries[2], 1))
	assert(not view.has_streamed_bubble(chat_list, entries[1], 1))
	container.free()
	pass


## Separate on purpose: a `for` loop variable keeps its last reference until the function returns,
## which would hold the entry alive and hide a real leak.
func fill_list(cache: ChatListCache, entries: Array[ChatEntry]) -> void:
	for entry: ChatEntry in entries:
		cache.append_entry(7, entry)
	pass


func build_entries(count: int) -> Array[ChatEntry]:
	var entries: Array[ChatEntry] = []
	for index in range(count):
		entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "reply %d" % index))
	return entries
