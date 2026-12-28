class_name ChatListTrim
extends Object

## 8 GiB → 64, 16 → 128, 32 → 256, 64 → 512. Unknown RAM uses the 16 GiB cap.
static var bubble_limit: int = 128


static func _static_init() -> void:
	var physical_bytes := OSUtils.get_physical_memory_bytes()
	if physical_bytes <= 0:
		return
	var physical_gb := int(round(float(physical_bytes) / float(FileUtils.BYTES_PER_GB)))
	bubble_limit = clampi(physical_gb * 8, 64, 512)
	pass


static func should_keep(kind: String) -> bool:
	return kind in [ChatEntry.KIND_USER, ChatEntry.KIND_AGENT, ChatEntry.KIND_GIT_DIFF]
