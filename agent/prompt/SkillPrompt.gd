class_name SkillPrompt
extends RefCounted

## Skill index prompt — rendered from [SkillManager] every time it is rebuilt, so nothing beyond the
## skill folders themselves has to exist: a skill added, edited, shadowed, or a switched workspace shows
## up in the next session. The text is attached to a session as a system message and matched by its own
## text afterwards.
##
## Each skill is one Markdown link — `- [name](absolute SKILL.md path) — description` — so the model can
## open the right document even when a same-named project skill shadows a built-in one.

static var skill_context: String = ""


static func _static_init() -> void:
	reload_skill_context()
	pass


static func reload_skill_context() -> String:
	skill_context = build_skill_context()
	return skill_context


static func get_skill_context() -> String:
	return skill_context

static func has_skill_context() -> bool:
	return StringUtils.is_not_blank(skill_context)


## The live index for the current roots.
static func build_skill_context() -> String:
	return build_index(SkillManager.get_summaries(), SkillManager.resolve_roots())


## Renders the index from summaries and roots alone — no disk reads, so a test can feed its own rows.
## Empty when no root ships a skill, which keeps the skill context out of that session.
static func build_index(summaries: Array[SkillSummary], roots: Array[SkillManager.SkillRoot]) -> String:
	if summaries.is_empty():
		return StringUtils.EMPTY

	var builder := StringBuilder.new()
	builder.append_line("# Skills")
	builder.append_line()
	builder.append_line(
		"Skills come from the roots below. A project skill wins over a built-in skill with the same name, "
		+ "and built-in skills are always available. Follow a skill's link to read its `SKILL.md` before "
		+ "using it — it lists the flags and the exact command — and `CLI.md` beside it has copy-paste "
		+ "examples. Run the bundled script; never hand-write an equivalent command."
	)
	builder.append_line()
	builder.append_line("Roots:")
	for root: SkillManager.SkillRoot in roots:
		builder.append_line(StringUtils.format("- {}: {}", root.source, root.folder))
	builder.append_line()
	for summary: SkillSummary in summaries:
		var line := StringUtils.format("- [{}]({})", summary.name, link_target(summary))
		if StringUtils.is_not_blank(summary.description):
			line = StringUtils.format("{} — {}", line, summary.description)
		builder.append_line(line)
	return builder.build_string().strip_edges()


## Absolute `SKILL.md` path of a skill. Quoted when it holds blanks or brackets, which would otherwise
## end the Markdown link early — a workspace path may well contain a space.
static func link_target(summary: SkillSummary) -> String:
	var path := summary.folder.path_join(SkillManager.SKILL_FILE)
	if path.contains(" ") or path.contains("(") or path.contains(")") or path.contains("<") or path.contains(">"):
		return StringUtils.format("<{}>", path)
	return path
