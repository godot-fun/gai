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


func user_and_agent_entries_stay_test() -> void:
	assert(not ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_USER))
	assert(not ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_AGENT))
	assert(ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_THINKING))
	assert(ChatListTrim.TRIMMABLE_KINDS.has(ChatEntry.KIND_TOOL))
	pass


## 8 GiB → 64, 16 → 128, 32 → 256, 64 → 512. Unknown RAM uses the 16 GiB cap.
func bubble_limit_for_physical(physical_bytes: int) -> int:
	if physical_bytes <= 0:
		return 128
	var physical_gb := int(round(float(physical_bytes) / float(FileUtils.BYTES_PER_GB)))
	return clampi(physical_gb * 8, 64, 512)
