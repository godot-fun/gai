class_name SkillSummary
extends RefCounted

## One skill of `.agents/skills` as the index exposes it: the front-matter `name`, its whole
## `description`, and which tree it came from — the open workspace or the app's built-in set. A summary,
## not the skill itself — no `SKILL.md` body, no command line. Built by [SkillManager].

## A skill that ships with the running app; usable from every workspace.
const SOURCE_BUILTIN := "builtin"
## A skill of the open workspace; it wins over a same-named built-in one.
const SOURCE_WORKSPACE := "workspace"

var name: String = ""
## Whole front-matter description, trigger words included: the prompt index needs them to pick a skill,
## while a popup row shows only [method short_description].
var description: String = ""
## Folder holding this skill, so every consumer resolves paths against the root it actually came from.
var folder: String = ""
## One of [constant SOURCE_BUILTIN] / [constant SOURCE_WORKSPACE].
var source: String = SOURCE_WORKSPACE


func _init(
	skill_name: String = "",
	skill_description: String = "",
	skill_folder: String = "",
	skill_source: String = SOURCE_WORKSPACE,
) -> void:
	name = skill_name
	description = skill_description
	folder = skill_folder
	source = skill_source
	pass


## One-line view of [member description] for a popup row: the first sentence only, so the trigger words
## after it stay out of the row while the prompt index keeps them. Widths belong to the popup, which
## ellipsizes rows that do not fit, so nothing is cut by character count here — and nothing is cached,
## since [member description] stays writable.
func short_description() -> String:
	var sentence_end := description.find(". ")
	return description.substr(0, sentence_end) if sentence_end > 0 else description
