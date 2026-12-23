class_name ContextImageManager
extends Object

const IMAGE_LIMIT := 36
const KEEP_RECENT_IMAGES := 4
const ESTIMATED_TOKENS_PER_IMAGE := 1_000


static func _static_init() -> void:
	AgentEvents.events.turn_start.connect(on_turn_start)
	pass


## Trim the live model history before the next request. Chat entries retain the preview paths.
static func on_turn_start(session_id: int) -> void:
	var session := AgentSessionStore.sessions.get_value(session_id) as AgentSession
	if session != null:
		limit_images(session.messages)
	pass


static func limit_images(messages: Array[ChatMessage]) -> void:
	var image_count := 0
	for message: ChatMessage in messages:
		if message is UserChatMessage:
			for part: ChatUserPart in (message as UserChatMessage).parts:
				if part is UserImageUrlPart:
					image_count += 1
	if image_count <= IMAGE_LIMIT:
		return

	# Keep captions and message positions intact, even when a batch crosses the limit by several images.
	for message: ChatMessage in messages:
		if not message is UserChatMessage:
			continue
		var parts := (message as UserChatMessage).parts
		var index := 0
		while index < parts.size():
			if not parts[index] is UserImageUrlPart:
				index += 1
				continue
			parts.remove_at(index)
			if parts.is_empty():
				parts.append(ChatUserPart.text_part("Image omitted from the current context."))
			image_count -= 1
			if image_count == KEEP_RECENT_IMAGES:
				return
	pass
