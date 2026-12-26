extends Object

## RAM-based visible-bubble cap.


func bubble_limit_follows_marketed_ram_test() -> void:
	assert(ChatListTrim.bubble_limit_for_physical(0) == 128)
	assert(ChatListTrim.bubble_limit_for_physical(8 * FileUtils.BYTES_PER_GB) == 64)
	assert(ChatListTrim.bubble_limit_for_physical(int(15.8 * FileUtils.BYTES_PER_GB)) == 128)
	assert(ChatListTrim.bubble_limit_for_physical(32 * FileUtils.BYTES_PER_GB) == 256)
	assert(ChatListTrim.bubble_limit_for_physical(64 * FileUtils.BYTES_PER_GB) == 512)
	assert(ChatListTrim.bubble_limit_for_physical(96 * FileUtils.BYTES_PER_GB) == 512)
	pass


func user_and_agent_entries_stay_test() -> void:
	assert(not ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_USER))
	assert(not ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_AGENT))
	assert(ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_THINKING))
	assert(ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_TOOL))
	pass
