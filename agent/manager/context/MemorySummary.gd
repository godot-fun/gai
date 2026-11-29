class_name MemorySummary
extends RefCounted

## One file of the app's `.memory/` as the generated index shows it: the front-matter `name` and
## `description`, plus the absolute path its row links. A summary, not the content — the file itself carries
## what it holds and how to edit it. Built by [MemoryManager], the counterpart of [SkillSummary].

var name: String = ""
## Whole front-matter `description`: what the file holds, when to read it, and how to edit it. It is the
## index row, so it stays a couple of sentences.
var description: String = ""
## Absolute file path — what the row links, since memory lives outside the workspace.
var path: String = ""


func _init(summary_name: String = "", summary_description: String = "", summary_path: String = "") -> void:
	name = summary_name
	description = summary_description
	path = summary_path
	pass
