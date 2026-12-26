class_name AgentSession
extends RefCounted

## Single conversation session — LLM history and UI chat entries.

var id: int = -1
## Model selected for this conversation. New sessions copy the current default model.
var model: String
## Reasoning effort selected for this conversation (one of [constant ModelSetting.REASONING_EFFORTS]).
var reasoning_effort: String = ModelSetting.DEFAULT_REASONING_EFFORT
## Persistent-mode goal state (see [GoalManager]).
var goal: AgentGoal = AgentGoal.new()
var messages: Array[ChatMessage] = []
var chat_entries: Array[ChatEntry] = []
## Per-session composer text, restored when the user switches back to this chat.
var draft_text: String = ""
## User messages waiting for their turn. Only the active item enters model history.
var pending_messages: Array[String] = []
## Latest LLM request usage; prompt_tokens is the current context length.
var usage: OpenAiUsage = OpenAiUsage.new()
## Every main agent request of the current user round; reset when the next round starts.
var round_usage: OpenAiUsage = OpenAiUsage.new()
## Main agent requests with reported usage, preserved across context compactions.
var total_usage: OpenAiUsage = OpenAiUsage.new()


func _init(_id: int = -1) -> void:
	id = _id
	pass


## Persistent mode is stored as the goal reasoning effort.
func is_goal_mode() -> bool:
	return reasoning_effort == ModelSetting.REASONING_EFFORT_GOAL


# ---------------------------------------------------------------------------
# Deep clone
# ---------------------------------------------------------------------------

## Creates a structurally independent snapshot without JSON/reflection overhead.
## Strings are immutable copy-on-write values, so assigning them is both safe and cheap.
func deep_clone() -> AgentSession:
	var cloned := AgentSession.new(id)
	cloned.model = model
	cloned.reasoning_effort = reasoning_effort
	cloned.goal = goal.deep_clone()
	cloned.messages.resize(messages.size())
	for index in messages.size():
		if messages[index] == null:
			continue
		cloned.messages[index] = messages[index].deep_clone()
	cloned.chat_entries.resize(chat_entries.size())
	for index in chat_entries.size():
		if chat_entries[index] == null:
			continue
		cloned.chat_entries[index] = chat_entries[index].deep_clone()
	cloned.draft_text = draft_text
	cloned.pending_messages.assign(pending_messages)
	cloned.usage.copy_from(usage)
	cloned.round_usage.copy_from(round_usage)
	cloned.total_usage.copy_from(total_usage)
	return cloned


# ---------------------------------------------------------------------------
# Context usage
# ---------------------------------------------------------------------------

## Share of the model's context window used by the last request, clamped to 0–1; 0 while the model
## window is unknown. Everything that measures context pressure reads this — automatic compaction for
## its threshold and the composer ring / [ContextMemoryRiver] for display — so they never disagree.
## Numerator: [method get_prompt_tokens]; denominator: the profile's own context window.
func get_usage_ratio() -> float:
	var context_window := ModelSetting.get_context_window(model)
	if context_window <= 0:
		return 0.0
	return clampf(float(get_prompt_tokens()) / float(context_window), 0.0, 1.0)


## Prompt tokens of the last request. The usage the model reported wins; a provider that reports none
## (or only the response's token total) falls back to [method estimate_prompt_tokens].
func get_prompt_tokens() -> int:
	if usage.prompt_tokens > 0:
		return usage.prompt_tokens
	var reported_prompt := usage.total_tokens - usage.completion_tokens
	if reported_prompt > 0:
		return reported_prompt
	return estimate_prompt_tokens()


## Rough token estimate of [member messages] at four characters per token; 0 without messages.
func estimate_prompt_tokens() -> int:
	var token_count := 0
	for message: ChatMessage in messages:
		token_count += estimate_message_tokens(message)
	return token_count


## Estimate one token per four text characters, rounded up, plus 1,000 tokens per image.
static func estimate_message_tokens(message: ChatMessage) -> int:
	var character_count := 0
	var image_tokens := 0
	if message is SystemChatMessage:
		character_count += (message as SystemChatMessage).text.length()
	elif message is UserChatMessage:
		for part: ChatUserPart in (message as UserChatMessage).parts:
			if part is UserTextPart:
				character_count += (part as UserTextPart).text.length()
			elif part is UserImageUrlPart:
				image_tokens += ContextImageManager.ESTIMATED_TOKENS_PER_IMAGE
	elif message is AssistantChatMessage:
		var assistant := message as AssistantChatMessage
		character_count += assistant.text.length() + assistant.reasoning_content.length()
		for tool_call: ToolCall in assistant.tool_calls:
			if tool_call != null:
				character_count += tool_call.function.name.length() + tool_call.function.arguments.length()
	elif message is ToolResultChatMessage:
		var tool_message := message as ToolResultChatMessage
		character_count += tool_message.text.length() + tool_message.tool_call_id.length()
	return (character_count + 3) / 4 + image_tokens
