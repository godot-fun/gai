class_name SkillSummary
extends RefCounted

## One skill of `.agents/skills` as the index exposes it: the front-matter `name`, its whole
## `description`, and the root it was loaded from. A summary, not the skill itself — no `SKILL.md`
## body, no command line. Built by [SkillManager].

## A skill that ships with the running app; usable from every workspace.
const SOURCE_BUILTIN := "builtin"
## A skill of the open project; it wins over a same-named built-in one.
const SOURCE_PROJECT := "project"

var name: String = ""
## Whole front-matter description, trigger words included: the prompt index needs them to pick a skill,
## while a popup row takes only its first sentence ([method SkillManager.first_sentence]).
var description: String = ""
## Folder holding this skill, so every consumer resolves paths against the root it actually came from.
var folder: String = ""
## One of [constant SOURCE_BUILTIN] / [constant SOURCE_PROJECT].
var source: String = SOURCE_PROJECT


func _init(
	skill_name: String = "",
	skill_description: String = "",
	skill_folder: String = "",
	skill_source: String = SOURCE_PROJECT,
) -> void:
	name = skill_name
	description = skill_description
	folder = skill_folder
	source = skill_source
	pass
