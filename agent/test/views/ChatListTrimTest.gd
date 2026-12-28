extends Object

## RAM-based visible-bubble cap.


func bubble_limit_follows_marketed_ram_test() -> void:
	assert(bubble_limit_for_physical(0) == 128)
	assert(bubble_limit_for_physical(8 * FileUtils.BYTES_PER_GB) == 64)
	assert(bubble_limit_for_physical(int(15.8 * FileUtils.BYTES_PER_GB)) == 128)
	assert(bubble_limit_for_physical(32 * FileUtils.BYTES_PER_GB) == 256)
	assert(bubble_limit_for_physical(64 * FileUtils.BYTES_PER_GB) == 512)
	assert(bubble_limit_for_physical(96 * FileUtils.BYTES_PER_GB) == 512)
	assert(ChatListTrim.bubble_limit == bubble_limit_for_physical(OSUtils.get_physical_memory_bytes()))
	pass


func important_entries_stay_test() -> void:
	for kind: String in [ChatEntry.KIND_USER, ChatEntry.KIND_AGENT, ChatEntry.KIND_GIT_DIFF]:
		assert(ChatListTrim.should_keep(kind), kind)
	pass


func other_entries_are_trimmable_by_default_test() -> void:
	for kind: String in [
		ChatEntry.KIND_ERROR, ChatEntry.KIND_ASSET_DIFF, ChatEntry.KIND_SYSTEM, ChatEntry.KIND_SKILL,
		ChatEntry.KIND_MEMORY, ChatEntry.KIND_AGENT_PROMPT, ChatEntry.KIND_COMPACTION,
		ChatEntry.KIND_THINKING, ChatEntry.KIND_TOOL, ChatEntry.KIND_COMPUTER_RESULT, "future_tool",
	]:
		assert(not ChatListTrim.should_keep(kind), kind)
	pass


## 8 GiB → 64, 16 → 128, 32 → 256, 64 → 512. Unknown RAM uses the 16 GiB cap.
func bubble_limit_for_physical(physical_bytes: int) -> int:
	if physical_bytes <= 0:
		return 128
	var physical_gb := int(round(float(physical_bytes) / float(FileUtils.BYTES_PER_GB)))
	return clampi(physical_gb * 8, 64, 512)
