class_name ChatListTrim
extends Object

## RAM cap for the on-screen chat list. Thinking and tool bubbles are the ones a turn may drop.

const TRIMMABLE_KINDS: Array[String] = [
	ChatEntry.KIND_THINKING, ChatEntry.KIND_TOOL, ChatEntry.KIND_BASH_TOOL, ChatEntry.KIND_WEB_TOOL,
	ChatEntry.KIND_EXPLORER_TOOL, ChatEntry.KIND_FILE_TOOL, ChatEntry.KIND_FILE_IMAGE_TOOL,
	ChatEntry.KIND_RESULT, ChatEntry.KIND_WEB_RESULT,
]


static func bubble_limit() -> int:
	return bubble_limit_for_physical(OSUtils.get_physical_memory_bytes())


## 8 GiB → 64, 16 → 128, 32 → 256, 64 → 512. Unknown RAM uses the 16 GiB cap.
static func bubble_limit_for_physical(physical_bytes: int) -> int:
	if physical_bytes <= 0:
		return 128
	return clampi(int(round(float(physical_bytes) / float(FileUtils.BYTES_PER_GB))) * 8, 64, 512)
