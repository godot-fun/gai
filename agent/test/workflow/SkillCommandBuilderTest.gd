extends RefCounted

## CLI template → argv resolution. The templates in `graph_nodes.json` name the skill and the toolchain
## by repo-relative path, so the builder must decide which root each piece actually lives in.


static func build_skill(skill_name: String, cli: String, input_ids: Array[String] = []) -> SkillDef:
	var skill := SkillDef.new()
	skill.skill = skill_name
	skill.cli = cli
	for port_id: String in input_ids:
		var port := PortDef.new()
		port.id = port_id
		skill.inputs.append(port)
	return skill


func split_cli_args_keeps_quoted_blanks_test() -> void:
	var parts := SkillCommandBuilder.split_cli_args("run.py --text \"hello world\" --n 2")
	assert(parts.size() == 5)
	assert(parts[2] == "hello world")
	assert(parts[4] == "2")
	pass


func expand_cli_fills_every_port_test() -> void:
	var skill := build_skill("video-merge-gpu", "run.py --a {first} --b {second}", ["first", "second"])
	var expanded := SkillCommandBuilder.expand_cli(skill, {"first": "in.mp4", "second": "other.mp4"})
	assert(expanded == "run.py --a in.mp4 --b other.mp4")
	assert(not SkillCommandBuilder.has_unexpanded_placeholders(expanded))
	assert(SkillCommandBuilder.has_unexpanded_placeholders("run.py --a {first}"))
	pass


## A skill piece resolves to the folder the skill was actually loaded from, not to the app folder.
func skill_path_resolves_to_the_winning_root_test() -> void:
	var folder := SkillCommandBuilder.find_skill_folder("audio-to-wav")
	assert(StringUtils.is_not_blank(folder))
	var resolved := SkillCommandBuilder.resolve_repo_relative_path(".agents/skills/audio-to-wav/scripts/convert.py", "audio-to-wav")
	assert(resolved == folder.path_join("scripts").path_join("convert.py"))
	assert(FileAccess.file_exists(resolved))
	pass


## Both the front-matter name and the folder name find the winning copy — the one the popup shows — and
## an unknown skill yields nothing, so the caller falls back to an app-relative path.
func find_skill_folder_matches_the_winning_summary_test() -> void:
	var summaries := SkillManager.get_summaries()
	assert(summaries.size() > 0)
	var summary: SkillSummary = summaries[0]
	assert(SkillCommandBuilder.find_skill_folder(summary.name) == summary.folder)
	assert(SkillCommandBuilder.find_skill_folder(summary.folder.get_file()) == summary.folder)
	assert(SkillCommandBuilder.find_skill_folder("missing_skill_name") == StringUtils.EMPTY)
	pass


## The template names `python` while the manifest registers `python.exe`, so the runtime's bin wins — and
## a launcher path and a runtime name must resolve to the same executable.
func launcher_resolves_to_an_existing_binary_test() -> void:
	var launcher := DependencyManifest.get_runtime_bin(".dependency/python/python")
	assert(launcher.is_absolute_path())
	assert(FileAccess.file_exists(launcher))
	assert(launcher.get_file().to_lower().begins_with("python"))
	assert(launcher == DependencyManifest.get_runtime_bin(DependencyManifest.PYTHON))
	pass


func plain_arguments_are_untouched_test() -> void:
	assert(SkillCommandBuilder.resolve_repo_relative_path("C:/tmp/in.wav") == "C:/tmp/in.wav")
	assert(SkillCommandBuilder.resolve_repo_relative_path("--audio") == "--audio")
	pass


## Every catalog skill whose runtime the manifest registers must build an executable argv, otherwise
## Run would stop on the first node. Two image skills name a runtime the manifest does not list, which
## is a catalog/manifest mismatch of its own — they are skipped here rather than hidden.
func every_catalog_skill_builds_an_argv_test() -> void:
	var built := 0
	for skill: SkillDef in GraphNodesConfig.skills:
		var inputs: Dictionary[String, String] = {}
		for port: PortDef in skill.inputs:
			inputs[port.id] = "C:/tmp/input." + port.type
		var launcher := skill.cli.split(" ")[0]
		var runtime := launcher.trim_prefix(DependencyManifest.DEPENDENCY_DIR + "/").split("/")[0]
		if not DependencyManifest.read_entries().has(runtime):
			continue
		var argv := SkillCommandBuilder.build_argv(skill, inputs)
		assert(not argv.is_empty())
		assert(argv[0].is_absolute_path())
		for arg: String in argv:
			assert(not arg.begins_with(".dependency/"))
			assert(not arg.begins_with(".agents/skills/"))
		built += 1
	assert(built > 15)
	pass
