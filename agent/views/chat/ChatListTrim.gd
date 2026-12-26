class_name ChatListTrim
extends Object

## RAM cap for the chat list. Thinking and tool entries are the ones a turn may drop.

const TRIMMABLE_KINDS: Array[String] = [
	ChatEntry.KIND_THINKING, ChatEntry.KIND_TOOL, ChatEntry.KIND_BASH_TOOL, ChatEntry.KIND_WEB_TOOL,
	ChatEntry.KIND_EXPLORER_TOOL, ChatEntry.KIND_FILE_TOOL, ChatEntry.KIND_FILE_IMAGE_TOOL,
	ChatEntry.KIND_RESULT, ChatEntry.KIND_WEB_RESULT,
]

## 8 GiB → 64, 16 → 128, 32 → 256, 64 → 512. Unknown RAM uses the 16 GiB cap.
static var bubble_limit: int = 128


static func _static_init() -> void:
	var physical_bytes := OSUtils.get_physical_memory_bytes()
	if physical_bytes <= 0:
		return
	var physical_gb := int(round(float(physical_bytes) / float(FileUtils.BYTES_PER_GB)))
	bubble_limit = clampi(physical_gb * 8, 64, 512)
	pass
