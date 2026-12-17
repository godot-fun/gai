class_name SkillPrompt
extends RefCounted

## Skill index prompt — rendered from [SkillManager] every time it is rebuilt, so nothing beyond the
## skill folders themselves has to exist: a skill added, edited, shadowed, or a switched workspace shows
## up in the next session. The text is attached to a session as a system message and matched by its own
## text afterwards.
##
## The index is grouped by where a skill comes from — the open workspace first, the app's built-in skills
## after it — and each skill is one Markdown link, `- [name](absolute SKILL.md path) — first sentence`, so
## the model can open the right document even when a same-named workspace skill shadows a built-in one.

## Render sections in scan order, omitting the context when there are no skills.
static func get_skill_context(
		summaries: Array[SkillSummary] = SkillManager.get_summaries(),
		folders: Dictionary[String, String] = SkillManager.find_skill_folders()
) -> String:
	if summaries.is_empty():
		return StringUtils.EMPTY

	var builder := StringBuilder.new()
	builder.append_line("# Skills")
	builder.append_line()
	builder.append_line(
		"Skills come from two trees: the ones this workspace ships, listed first, and the app's built-in "
		+ "skills. A workspace skill wins over a built-in skill with the same name. Follow a skill's link to "
		+ "read its `SKILL.md` before using it — it lists the flags and the exact command — and `CLI.md` "
		+ "beside it has copy-paste examples. Run the bundled script; never hand-write an equivalent command."
	)
	for source: String in folders:
		append_section(builder, summaries, source, folders[source])
	return builder.build_string().strip_edges()


## One scan folder's skills under its own heading; a folder without skills adds nothing. The heading is a
## folder link — `## [Built-in Skills](<…/.agents/skills/>)` — so the model can open the folder it did not
## pick, and the renderer shows it as the folder it is (trailing separator in the destination).
static func append_section(builder: StringBuilder, summaries: Array[SkillSummary], source: String, folder: String) -> void:
	var rows := skills_of_source(summaries, source)
	if rows.is_empty():
		return
	var label := "Built-in Skills" if source == SkillSummary.SOURCE_BUILTIN else "Workspace Skills"
	var folder_path := folder if folder.ends_with("/") else folder + "/"
	builder.append_line()
	builder.append_line(StringUtils.format("## [{}](<{}>)", label, folder_path))
	builder.append_line()
	for summary: SkillSummary in rows:
		var line := StringUtils.format("- {}", skill_link(summary))
		var description := summary.short_description()
		if StringUtils.is_not_blank(description):
			line = StringUtils.format("{} — {}", line, description)
		builder.append_line(line)
	pass


static func skills_of_source(summaries: Array[SkillSummary], source: String) -> Array[SkillSummary]:
	var rows: Array[SkillSummary] = []
	for summary: SkillSummary in summaries:
		if summary.source == source:
			rows.append(summary)
	return rows


## Markdown link to the `SKILL.md` a summary came from: the skill name is the text — that is what the
## model matches on — and the absolute path of the copy that won is the destination. Bracketed like every
## other local link, so a workspace path with blanks or parentheses cannot end it early.
static func skill_link(summary: SkillSummary) -> String:
	return StringUtils.format("[{}](<{}>)", summary.name, summary.folder.path_join(SkillManager.SKILL_FILE))
