static func system_prompt_uses_workspace_system_md_test() -> void:
	var previous_context := SystemPrompt.system_context
	var body := "custom system prompt"
	SystemPrompt.system_context = body
	assert(SystemPrompt.has_system_context())
	assert(SystemPrompt.build() == body)
	SystemPrompt.system_context = previous_context
	pass


static func system_prompt_falls_back_to_generated_prompt_test() -> void:
	var previous_context := SystemPrompt.system_context
	SystemPrompt.system_context = ""
	assert(not SystemPrompt.has_system_context())
	var prompt := SystemPrompt.build()
	assert(prompt.begins_with("You are a coding agent in a Godot project workspace."))
	assert(prompt.contains("Project root: " + Workspace.get_root()))
	SystemPrompt.system_context = previous_context
	pass


static func system_prompt_lists_core_dependencies_test() -> void:
	var dependencies := SystemPrompt.build_dependency_context()
	assert(dependencies.begins_with("Dependencies:"))
	assert(dependencies.contains("- python: "))
	for runtime: String in SystemPrompt.CORE_DEPENDENCIES:
		var entry := DependencyManifest.find_entry(runtime)
		if entry == null or not entry.populated or StringUtils.is_blank(entry.bin):
			continue
		# Absolute, because the toolchain sits in the app home and not in the workspace.
		var bin := DependencyManifest.get_runtime_bin(runtime)
		assert(bin.is_absolute_path())
		assert(dependencies.contains("- %s: %s" % [runtime, bin]))
	# Skill-only dependencies stay out of the prompt.
	assert(not dependencies.contains("funasr"))
	assert(not dependencies.contains("qwen3-vl"))
	pass


static func system_prompt_toggle_controls_system_message_test() -> void:
	var previous_enabled := AgentSetting.get_system_prompt_in_prompt_enabled()

	var enabled_session := AgentSessionStore.create_session()
	ContextInjectionManager.initialize(enabled_session.id)
	assert(ContextInjectionManager.has_context_kind(enabled_session, ChatEntry.KIND_SYSTEM))
	assert(enabled_session.messages[0] is SystemChatMessage)

	AgentSetting.set_system_prompt_in_prompt_enabled(false)
	var disabled_session := AgentSessionStore.create_session()
	ContextInjectionManager.initialize(disabled_session.id)
	assert(not ContextInjectionManager.has_context_kind(disabled_session, ChatEntry.KIND_SYSTEM))

	AgentSetting.set_system_prompt_in_prompt_enabled(previous_enabled)
	pass


## The skill index names every root it merged, so the model can tell a project skill from a built-in one
## and read each skill at its own absolute path instead of the workspace copy.
static func skill_context_names_every_root_test() -> void:
	var context := SkillPrompt.build_skill_context()
	assert(StringUtils.is_not_blank(context))
	assert(context.begins_with("# Skills"))
	for root: SkillManager.SkillRoot in SkillManager.resolve_roots():
		assert(context.contains(root.folder))
	assert(context.contains("SKILL.md"))
	pass


static func context_messages_follow_system_agent_skill_memory_order_test() -> void:
	var session := AgentSessionStore.create_session()
	var previous_agent_context := AgentPrompt.agent_context
	var previous_skill_context := SkillPrompt.skill_context
	var previous_memory_context := MemoryPrompt.memory_context
	AgentPrompt.agent_context = "agents context"
	SkillPrompt.skill_context = "skills context"
	MemoryPrompt.memory_context = "memory context"
	ContextInjectionManager.append_system_prompt(session.id)
	ContextInjectionManager.append_agent_prompt(session.id)
	ContextInjectionManager.append_skill(session.id)
	ContextInjectionManager.append_memory(session.id)
	assert(session.messages.size() == 4)
	assert(session.messages[0] is SystemChatMessage)
	# Each context entry resolves to the message it injected, in the same order.
	for entry_idx in range(4):
		assert(AgentSessionManager.message_index_for_chat_entry(session, entry_idx) == entry_idx)
	AgentPrompt.agent_context = previous_agent_context
	SkillPrompt.skill_context = previous_skill_context
	MemoryPrompt.memory_context = previous_memory_context
	pass

## The index is rendered from summaries alone: every skill is a Markdown link to its absolute
## `SKILL.md`, so the model opens the copy that actually won (project before built-in).
static func skill_index_links_each_skill_to_its_skill_md_test() -> void:
	var index := SkillPrompt.build_index(SkillManager.get_summaries(), SkillManager.resolve_roots())
	assert(index.begins_with("# Skills"))
	for summary: SkillSummary in SkillManager.get_summaries():
		var link := StringUtils.format("[{}]({})", summary.name, SkillPrompt.link_target(summary))
		assert(index.contains(link))
		assert(SkillPrompt.link_target(summary).contains(SkillManager.SKILL_FILE))
	# Every shipped description is kept whole, so its trigger words reach the model.
	assert(index.contains("Use when"))
	pass


## A workspace path may contain a space, which would end a Markdown link early unless it is quoted.
static func skill_index_quotes_link_targets_with_blanks_test() -> void:
	var summary := SkillSummary.new("demo", "Demo skill.", "C:/My Repo/.agents/skills/demo", SkillSummary.SOURCE_PROJECT)
	var target := SkillPrompt.link_target(summary)
	assert(target == "<C:/My Repo/.agents/skills/demo/SKILL.md>")
	var index := SkillPrompt.build_index([summary], [SkillManager.skill_root("C:/My Repo/.agents/skills")])
	assert(index.contains("- [demo](<C:/My Repo/.agents/skills/demo/SKILL.md>) — Demo skill."))
	pass


## Descriptions are prompt text, not table cells: pipes, brackets, and trigger lists stay verbatim.
static func skill_index_keeps_descriptions_verbatim_test() -> void:
	var description := "Muxes Audio/Chinese|English with Video/Chinese|English. Use when [mixing] is asked."
	var summary := SkillSummary.new("storyboard-av-mix", description, "C:/a/.agents/skills/storyboard-av-mix", SkillSummary.SOURCE_PROJECT)
	var index := SkillPrompt.build_index([summary], [SkillManager.skill_root("C:/a/.agents/skills")])
	assert(index.contains(description))
	pass


## Roots are listed so the model can tell a project skill from a built-in one.
static func skill_index_lists_every_root_test() -> void:
	var index := SkillPrompt.build_skill_context()
	assert(StringUtils.is_not_blank(index))
	assert(index.contains("Roots:"))
	for root: SkillManager.SkillRoot in SkillManager.resolve_roots():
		assert(index.contains(StringUtils.format("- {}: {}", root.source, root.folder)))
	pass


## No skills means no context message at all.
static func skill_index_is_empty_without_skills_test() -> void:
	assert(SkillPrompt.build_index([] as Array[SkillSummary], [] as Array[SkillManager.SkillRoot]) == StringUtils.EMPTY)
	pass
