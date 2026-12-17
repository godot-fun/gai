class_name ContextInjectionManager
extends Object

## Owns the optional system contexts attached to a session.


## Initializes contexts in a stable order before the new-session notification is emitted:
## system, agent prompt, skill index, then memory.
static func initialize(session: AgentSession) -> void:
	append_system_prompt(session)
	append_agent_prompt(session)
	append_skill(session)
	append_memory(session)
	pass


static func has_context_kind(session: AgentSession, kind: String) -> bool:
	if session == null:
		return false
	for entry: ChatEntry in session.chat_entries:
		if entry.kind == kind:
			return true
	return false


## Seeds the system prompt (messages[0]) plus its matching System bubble.
static func append_system_prompt(session: AgentSession) -> void:
	if not AgentSetting.get_system_prompt_in_prompt_enabled() or has_context_kind(session, ChatEntry.KIND_SYSTEM):
		return
	var prompt := SystemPrompt.get_system_context()
	session.messages.append(ChatMessage.system(prompt))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_SYSTEM, ChatEntry.TITLE_SYSTEM, prompt)
	pass


static func append_memory(session: AgentSession) -> void:
	if not AgentSetting.get_memory_in_prompt_enabled() or has_context_kind(session, ChatEntry.KIND_MEMORY):
		return
	var context := MemoryPrompt.get_memory_context()
	if StringUtils.is_blank(context):
		return
	session.messages.append(ChatMessage.system(context))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_MEMORY, ChatEntry.TITLE_MEMORY, context)
	pass


static func append_skill(session: AgentSession) -> void:
	if not AgentSetting.get_skill_in_prompt_enabled() or has_context_kind(session, ChatEntry.KIND_SKILL):
		return
	var context := SkillPrompt.get_skill_context()
	if StringUtils.is_blank(context):
		return
	session.messages.append(ChatMessage.system(context))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_SKILL, ChatEntry.TITLE_SKILL, context)
	pass


static func append_agent_prompt(session: AgentSession) -> void:
	if not AgentSetting.get_agent_prompt_in_prompt_enabled() or has_context_kind(session, ChatEntry.KIND_AGENT_PROMPT):
		return
	var context := AgentPrompt.get_agent_context()
	if StringUtils.is_blank(context):
		return
	session.messages.append(ChatMessage.system(context))
	AgentSessionManager.add_chat_entry(session, ChatEntry.KIND_AGENT_PROMPT, ChatEntry.TITLE_AGENT_PROMPT, context)
	pass


## Refreshes the memory snapshot after compaction and before observers rebuild the transcript.
static func refresh_memory_after_compaction(session: AgentSession) -> void:
	if session == null:
		return
	var context := MemoryPrompt.get_memory_context()
	if StringUtils.is_blank(context):
		return
	var found := false
	for entry: ChatEntry in session.chat_entries:
		if entry.kind != ChatEntry.KIND_MEMORY:
			continue
		found = true
		var previous_context := entry.body
		for message: ChatMessage in session.messages:
			if message is SystemChatMessage and (message as SystemChatMessage).text == previous_context:
				(message as SystemChatMessage).text = context
				break
		entry.body = context
	if not found and AgentSetting.get_memory_in_prompt_enabled():
		session.messages.append(ChatMessage.system(context))
		session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_MEMORY, ChatEntry.TITLE_MEMORY, context))
	pass
