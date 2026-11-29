class_name SkillCommandBuilder
extends Object

## Turns a `graph_nodes.json` CLI template into an executable argv. Repo-relative pieces resolve
## against the root they belong to — `.agents/skills/<name>` against the folder the skill was actually
## loaded from (the project copy when it shadows a built-in one), `.dependency/` always against the app
## home, which is the only place a toolchain lives, so a skill from any root runs on the app's runtimes.
## The manifest check therefore only ever describes the app's toolchain, never a workspace's.


static func build_argv(skill: SkillDef, resolved_inputs: Dictionary[String, String]) -> PackedStringArray:
	var argv := PackedStringArray()
	if skill.cli.is_empty():
		return argv

	var expanded := expand_cli(skill, resolved_inputs)
	if has_unexpanded_placeholders(expanded):
		Log.error(
			"cli has unexpanded placeholders skill:[{}] cli:[{}] inputs:[{}]",
			skill.catalog_id(),
			expanded,
			resolved_inputs,
		)
		return argv

	var parts := split_cli_args(expanded)
	if parts.is_empty():
		Log.error("cli expanded to empty argv for skill:[{}]", skill.catalog_id())
		return argv

	# The first piece is the executable: a runtime name or a `.dependency/…` path the manifest turns into
	# one. Everything after it is a path.
	var launcher := DependencyManifest.get_runtime_bin(parts[0])
	if launcher.is_empty():
		Log.error("runtime not installed for skill:[{}] launcher:[{}]", skill.catalog_id(), parts[0])
		return argv

	argv.append(launcher)
	for index in range(1, parts.size()):
		argv.append(resolve_repo_relative_path(parts[index], skill.catalog_id()))
	return argv


## Absolute path for a repo-relative CLI piece; anything else is handed back untouched. A `.dependency/…`
## piece (a model folder, a config file) hangs off the app dir, the only place a toolchain lives.
static func resolve_repo_relative_path(part: String, skill_name: String = "") -> String:
	var normalized := part.replace("\\", "/")
	if normalized.begins_with(SkillManager.SKILL_DIR + "/"):
		return resolve_skill_path(normalized, skill_name)
	if normalized.begins_with(DependencyManifest.DEPENDENCY_DIR + "/"):
		return FileUtils.normalize_path(Workspace.get_app_dir().path_join(normalized))
	return part


## `.agents/skills/<name>/...` → the absolute path under the root that skill was loaded from. Falls
## back to the app folder when no root ships the skill, so the error names a real path.
static func resolve_skill_path(normalized: String, skill_name: String = "") -> String:
	var rest := normalized.trim_prefix(SkillManager.SKILL_DIR + "/")
	var segment := rest.split("/")[0]
	var skill := segment if StringUtils.is_blank(skill_name) else skill_name
	var folder := find_skill_folder(skill)
	if folder.is_empty():
		folder = find_skill_folder(segment)
	if folder.is_empty():
		folder = Workspace.get_app_dir().path_join(SkillManager.SKILL_DIR).path_join(segment)
	if segment == rest:
		return FileUtils.normalize_path(folder)
	return FileUtils.normalize_path(folder.path_join(rest.substr(segment.length() + 1)))


## Folder a skill was actually loaded from — the workspace copy when it shadows a built-in one, so the
## code that runs is the code the index advertises. Empty when no folder ships the skill, so the caller
## can fall back to an app-relative path.
static func find_skill_folder(skill_name: String) -> String:
	for summary: SkillSummary in SkillManager.get_summaries():
		if summary.name == skill_name or summary.folder.get_file() == skill_name:
			return summary.folder
	return StringUtils.EMPTY


static func expand_cli(
	skill: SkillDef,
	resolved_inputs: Dictionary[String, String],
) -> String:
	var result := skill.cli
	for port in skill.inputs:
		result = result.replace(placeholder_for(port.id), resolved_inputs.get(port.id, ""))
	return result.strip_edges()


static func placeholder_for(port_id: String) -> String:
	return "{" + port_id + "}"


static func has_unexpanded_placeholders(text: String) -> bool:
	var start := text.find("{")
	while start >= 0:
		var end := text.find("}", start + 1)
		if end < 0:
			return false
		var token := text.substr(start, end - start + 1)
		if token.length() > 2:
			return true
		start = text.find("{", end + 1)
	return false


static func split_cli_args(line: String) -> PackedStringArray:
	var args := PackedStringArray()
	var current := ""
	var in_quote := false
	var quote_char := '"'

	for i in line.length():
		var c: String = line[i]
		if in_quote:
			if c == quote_char:
				in_quote = false
			else:
				current += c
		elif c == '"' or c == "'":
			in_quote = true
			quote_char = c
		elif c == " " or c == "\t":
			if not current.is_empty():
				args.append(current)
				current = ""
		else:
			current += c

	if not current.is_empty():
		args.append(current)

	return args
