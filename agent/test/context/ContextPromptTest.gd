static func system_prompt_uses_workspace_system_md_test() -> void:
	var previous_context := SystemPrompt.system_context
	var body := "custom system prompt"
	SystemPrompt.system_context = body
	assert(SystemPrompt.has_system_context())
	assert(SystemPrompt.build_context() == body)
	SystemPrompt.system_context = previous_context
	pass


static func system_prompt_falls_back_to_generated_prompt_test() -> void:
	var previous_context := SystemPrompt.system_context
	SystemPrompt.system_context = ""
	assert(not SystemPrompt.has_system_context())
	var prompt := SystemPrompt.build_context()
	assert(prompt.begins_with("You are a coding agent in a Godot project workspace."))
	assert(prompt.contains("Workspace: " + Workspace.get_workspace_dir()))
	SystemPrompt.system_context = previous_context
	pass


## Every runtime is resolved the same way — manifest `bin` plus a probed `--version` — so godot needs no
## special case in the prompt, and the row names the file that exists rather than the one the manifest spelled.
static func system_prompt_lists_core_runtimes_test() -> void:
	var runtimes := SystemPrompt.build_runtime_context()
	assert(runtimes.begins_with("Runtimes (absolute paths, not on PATH):"))
	assert(SystemPrompt.CORE_RUNTIMES.has("godot"))
	assert(SystemPrompt.CORE_RUNTIMES[0] == "godot")
	for runtime: String in SystemPrompt.CORE_RUNTIMES:
		# Absolute, because the toolchain sits in the app dir and not in the workspace.
		var bin := DependencyManifest.get_runtime_bin(runtime)
		assert(bin.is_absolute_path())
		assert(FileAccess.file_exists(bin))
		var version := DependencyManifest.get_runtime_version(runtime)
		assert(StringUtils.is_not_blank(version))
		assert(not version.begins_with("v"))
		var row := "- %s (%s): %s" % [runtime, version, bin]
		assert(runtimes.contains(row))
		# The path is the last bare token, so anything copied from the row runs as-is.
		assert(row.ends_with(bin))
		# The bracketed version cannot be read as the executable name `python3.14`.
		assert(not runtimes.contains(runtime + version))
	# Skill-only runtimes stay out of the prompt.
	assert(not runtimes.contains("funasr"))
	assert(not runtimes.contains("qwen3-vl"))
	pass


## A version is the half of a dependency row that decides which language features the agent may use, so it
## is parsed out of the CLI banner instead of being left to the model to guess. Only major.minor survives:
## a patch level and a release stage like `rc3` change nothing the agent may write, and keeping them would
## only make the prompt move on every runtime reinstall.
static func dependency_version_parses_cli_banners_test() -> void:
	assert(DependencyManifest.parse_version("Python 3.14.7\n") == "3.14")
	assert(DependencyManifest.parse_version("v24.22.0\n") == "24.22")
	assert(DependencyManifest.parse_version("ffmpeg version 7.0.1 Copyright (c) 2000-2024 the FFmpeg developers") == "7.0")
	assert(DependencyManifest.parse_version("(v24.22.0)") == "24.22")
	assert(DependencyManifest.parse_version("3.14.0,") == "3.14")
	assert(DependencyManifest.parse_version("3.14") == "3.14")
	# `godot --version` is dot-separated and variable length; the status is not part of the answer.
	assert(DependencyManifest.parse_version("4.8.rc3.official.3977c58c2\r\n") == "4.8")
	assert(DependencyManifest.parse_version("4.8.stable.official.3977c58c2") == "4.8")
	assert(DependencyManifest.parse_version("4.0.1.stable.official.77dcf97d8") == "4.0")
	# No dotted number means no version rather than a year or a flag.
	assert(DependencyManifest.parse_version("Copyright (c) 2000-2024") == StringUtils.EMPTY)
	assert(DependencyManifest.parse_version("") == StringUtils.EMPTY)
	pass


## Godot's row comes from the manifest binary like python and node, so the version describes the executable on
## that same line — a rerun of the row must not spawn a second probe either.
static func system_prompt_godot_row_reuses_the_probed_version_test() -> void:
	var bin := DependencyManifest.get_runtime_bin("godot")
	assert(bin.is_absolute_path())
	var version := DependencyManifest.get_runtime_version("godot")
	assert(StringUtils.is_not_blank(version))
	# Cached, so the row and this check share one probe.
	assert(DependencyManifest.get_runtime_version("godot") == version)
	assert(DependencyManifest.version_cache.has("godot"))
	assert(SystemPrompt.build_runtime_context().contains(StringUtils.format("- {} ({}): {}", "godot", version, bin)))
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


## The skill index names every scan folder it merged, so the model can tell a workspace skill from a
## built-in one and read each skill at its own absolute path instead of the workspace copy.
static func skill_context_names_every_folder_test() -> void:
	var context := SkillPrompt.build_skill_context()
	assert(StringUtils.is_not_blank(context))
	assert(context.begins_with("# Skills"))
	var folders := SkillManager.find_skill_folders()
	var summaries := SkillManager.get_summaries()
	for source: String in folders:
		var has_skills := false
		for summary: SkillSummary in summaries:
			if summary.source == source:
				has_skills = true
				break
		if has_skills:
			assert(context.contains(folders[source]))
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

## The index is rendered from summaries alone: every skill is a Markdown link named after the skill and
## pointing at its absolute `SKILL.md`, so the model opens the copy that actually won.
static func skill_index_links_each_skill_to_its_skill_md_test() -> void:
	var index := SkillPrompt.build_index(SkillManager.get_summaries(), SkillManager.find_skill_folders())
	assert(index.begins_with("# Skills"))
	for summary: SkillSummary in SkillManager.get_summaries():
		var link := SkillPrompt.skill_link(summary)
		assert(index.contains(link))
		assert(link.contains(summary.name))
		assert(link.contains(summary.folder.path_join(SkillManager.SKILL_FILE)))
	pass


## The index is a routing table, not documentation: one row per skill, so the trigger list that follows
## the first sentence stays out of the prompt and stays in the `SKILL.md` the row links to.
static func skill_index_shows_only_the_first_sentence_test() -> void:
	var whole := "Reduces background noise in a single audio file. Use when the user wants hiss removal."
	var summary := SkillSummary.new("audio-denoise", whole, "C:/a/.agents/skills/audio-denoise", SkillSummary.SOURCE_WORKSPACE)
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = "C:/a/.agents/skills"
	var index := SkillPrompt.build_index([summary] as Array[SkillSummary], folders)
	# First sentence only, and the sentence stop itself stays out of the row.
	assert(index.contains("- [audio-denoise](<C:/a/.agents/skills/audio-denoise/SKILL.md>) — Reduces background noise in a single audio file"))
	assert(not index.contains("hiss removal"))
	pass


## A workspace path may contain a space, which would end a Markdown link early unless it is quoted.
static func skill_index_quotes_link_targets_with_blanks_test() -> void:
	var summary := SkillSummary.new("demo", "Demo skill.", "C:/My Repo/.agents/skills/demo", SkillSummary.SOURCE_WORKSPACE)
	assert(SkillPrompt.skill_link(summary) == "[demo](<C:/My Repo/.agents/skills/demo/SKILL.md>)")
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = "C:/My Repo/.agents/skills"
	var index := SkillPrompt.build_index([summary], folders)
	assert(index.contains("- [demo](<C:/My Repo/.agents/skills/demo/SKILL.md>) — Demo skill."))
	# The heading is the folder link itself, trailing separator included so it renders as a folder.
	assert(index.contains("## [Workspace Skills](<C:/My Repo/.agents/skills/>)"))
	pass


## Descriptions are prompt text, not table cells: the first sentence keeps its pipes and slashes verbatim.
static func skill_index_keeps_descriptions_verbatim_test() -> void:
	var description := "Muxes Audio/Chinese|English with Video/Chinese|English. Use when mixing is asked."
	var summary := SkillSummary.new("storyboard-av-mix", description, "C:/a/.agents/skills/storyboard-av-mix", SkillSummary.SOURCE_WORKSPACE)
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = "C:/a/.agents/skills"
	var index := SkillPrompt.build_index([summary], folders)
	var row := "- [storyboard-av-mix](<C:/a/.agents/skills/storyboard-av-mix/SKILL.md>) — Muxes Audio/Chinese|English with Video/Chinese|English"
	assert(index.contains(row))
	pass


## The two trees are separate sections in scan order, so a skill's origin never has to be guessed from
## its name: workspace first, built-in after, and a shadowed built-in skill appears only in the first.
static func skill_index_groups_workspace_then_builtin_test() -> void:
	var workspace_folder := "C:/workspace/.agents/skills"
	var builtin_folder := "C:/app/.agents/skills"
	var folders: Dictionary[String, String] = {}
	folders[SkillSummary.SOURCE_WORKSPACE] = workspace_folder
	folders[SkillSummary.SOURCE_BUILTIN] = builtin_folder
	var summaries: Array[SkillSummary] = [
		SkillSummary.new("alpha", "Workspace alpha.", workspace_folder.path_join("alpha"), SkillSummary.SOURCE_WORKSPACE),
		SkillSummary.new("zeta", "Built-in zeta.", builtin_folder.path_join("zeta"), SkillSummary.SOURCE_BUILTIN),
	]
	var index := SkillPrompt.build_index(summaries, folders)
	var workspace_heading := index.find(StringUtils.format("## [Workspace Skills](<{}>)", workspace_folder + "/"))
	var builtin_heading := index.find(StringUtils.format("## [Built-in Skills](<{}>)", builtin_folder + "/"))
	assert(workspace_heading >= 0 and builtin_heading >= 0)
	assert(workspace_heading < builtin_heading)
	# Each skill sits under its own heading.
	assert(index.find("[alpha]") > workspace_heading and index.find("[alpha]") < builtin_heading)
	assert(index.find("[zeta]") > builtin_heading)
	# A folder without skills adds no heading.
	var workspace_only: Dictionary[String, String] = {}
	workspace_only[SkillSummary.SOURCE_WORKSPACE] = workspace_folder
	var empty := SkillPrompt.build_index(summaries, workspace_only)
	assert(not empty.contains("Built-in Skills"))
	assert(empty.contains("[alpha]"))
	pass


## The live index uses the same grouping, whichever folders the workspace resolves to.
static func skill_index_lists_every_live_folder_test() -> void:
	var index := SkillPrompt.build_skill_context()
	assert(StringUtils.is_not_blank(index))
	var folders := SkillManager.find_skill_folders()
	var summaries := SkillManager.get_summaries()
	for source: String in folders:
		var folder: String = folders[source]
		var has_skills := false
		for summary: SkillSummary in summaries:
			if summary.source == source:
				has_skills = true
				break
		if not has_skills:
			continue
		assert(index.contains(folder))
		var label := "Built-in Skills" if source == SkillSummary.SOURCE_BUILTIN else "Workspace Skills"
		var folder_path := folder if folder.ends_with("/") else folder + "/"
		assert(index.contains(StringUtils.format("## [{}](<{}>)", label, folder_path)))
	pass


## No skills means no context message at all.
static func skill_index_is_empty_without_skills_test() -> void:
	var no_folders: Dictionary[String, String] = {}
	assert(SkillPrompt.build_index([] as Array[SkillSummary], no_folders) == StringUtils.EMPTY)
	pass



## The index is generated from the folder, so every file links its absolute path and its own description is
## the row: the memory files are the only list of what memory holds.
static func memory_index_lists_the_files_test() -> void:
	var summaries: Array[MemorySummary] = [
		MemorySummary.new("focus", "Records the current task.", "C:/app/.memory/focus.md"),
		MemorySummary.new("scratch", "", "C:/My App/.memory/scratch.md"),
	]
	var index := MemoryPrompt.build_index(summaries, "C:/app/.memory")
	assert(index.begins_with("# Memory"))
	assert(index.contains("C:/app/.memory"))
	assert(index.contains("- [focus](<C:/app/.memory/focus.md>) — Records the current task."))
	# The heading names the group the way the skill index names its trees, and links the folder itself, so a
	# click opens the folder the rows live in.
	assert(index.contains("## [Memory Files](<C:/app/.memory/>)"))
	# A file without a description still gets its row, and a path with a blank stays bracketed.
	assert(index.contains("- [scratch](<C:/My App/.memory/scratch.md>)"))
	assert(index.contains("3. Keep durable facts"))
	pass


## No memory file means no context message at all, so an empty folder never adds an empty index.
static func memory_index_is_empty_without_files_test() -> void:
	assert(MemoryPrompt.build_index([] as Array[MemorySummary], "C:/app/.memory") == StringUtils.EMPTY)
	pass


static func memory_context_names_current_workspace_test() -> void:
	assert(MemoryPrompt.build_memory_context().contains("Current workspace: " + Workspace.get_workspace_dir()))
	assert(MemoryPrompt.MEMORY_RULES.contains("3. Keep durable facts"))
	assert(not MemoryPrompt.MEMORY_RULES.contains("\n4. Keep durable facts"))
	pass


## The maintenance prompt carries the same index a session sees, so the agent that edits memory follows the
## same rules and names the same absolute folder.
static func memory_update_prompt_carries_the_index_test() -> void:
	var index := "- [focus](<C:/app/.memory/focus.md>) — Records the current task."
	var workspace := "C:/workspace"
	var prompt := MemoryPrompt.build_update_prompt(index, workspace)
	assert(prompt.count("Current workspace: " + workspace) == 1)
	assert(prompt.contains(index))
	assert(prompt.contains("Done"))
	pass


static func memory_tool_registry_exposes_only_memory_tools_test() -> void:
	assert(MemoryToolRegistry.tools.size() == 2)
	assert(MemoryToolRegistry.schemas.size() == 2)
	assert(MemoryToolRegistry.tools.has(MemoryToolRegistry.MemoryReadTool.NAME))
	assert(MemoryToolRegistry.tools.has(MemoryToolRegistry.MemoryWriteTool.NAME))
	assert(not MemoryToolRegistry.tools.has(BashTool.NAME))
	assert(not MemoryToolRegistry.tools.has(WriteTool.NAME))
	pass


static func memory_tool_registry_rejects_paths_and_unknown_files_test() -> void:
	assert(MemoryToolRegistry.resolve_file("../focus.md").is_empty())
	assert(MemoryToolRegistry.resolve_file("C:/tmp/focus.md").is_empty())
	assert(MemoryToolRegistry.resolve_file("unknown.md").is_empty())
	for summary: MemorySummary in MemoryManager.get_summaries():
		assert(MemoryToolRegistry.resolve_file(summary.path.get_file()) == summary.path)
	pass
