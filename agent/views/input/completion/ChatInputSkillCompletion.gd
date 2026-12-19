class_name ChatInputSkillCompletion
extends ChatInputCompletionProvider

## `/skill` rows for the composer list. [ChatInputCompletion] owns the popup; this class decides when
## the caret commands a slash command and which skills the row list offers. Skill parsing itself lives
## in [SkillManager].

const DISPLAY_SEPARATOR := "  ·  "
const COMMAND := "/"


## True while the caret sits in a `/` command token, e.g. `/audio-tr|` or `看下/audio-tr|`.
## A blank after the command means the argument phase started, so the list stays closed.
func is_active() -> bool:
	return command_start(caret_prefix()) >= 0


## The command token under the caret, e.g. `/audio-tr`, or an empty string when there is none. The
## token ends at the first blank, which is what keeps the list closed on `/audio-trim ` — the shape
## an accepted row leaves behind, so the next Enter cannot insert the same skill twice.
func current_token() -> String:
	var prefix := caret_prefix()
	var start: int = command_start(prefix)
	return StringUtils.EMPTY if start < 0 else prefix.substr(start)


func build_options() -> Array[ChatInputCompletionProvider.CompletionRow]:
	var options: Array[ChatInputCompletionProvider.CompletionRow] = []
	var summaries: Array[SkillSummary] = matching_summaries(SkillManager.get_summaries(), current_token().to_lower())
	for summary: SkillSummary in summaries:
		options.append(ChatInputCompletionProvider.CompletionRow.new(build_display_text(summary), StringUtils.format("{}{} ", COMMAND, summary.name.to_lower())))
	return options


## The accepted row replaces the whole command token and leaves `/name ` behind, which is what keeps
## the list closed afterwards.
func token_span() -> Vector2i:
	return trigger_span(COMMAND)


## Column where the `/` of the command under the caret sits, or -1 when the caret is not in one; the
## token rules live in [method ChatInputCompletionProvider.trigger_start].
static func command_start(prefix: String) -> int:
	return trigger_start(prefix, COMMAND)


## Skill names that start with [param token]; names that merely contain it are the fallback, so
## `/trim` still finds `audio-trim`. Prefix-first is a popup preference, not a skill fact, which is
## why it lives here instead of in [SkillManager].
static func matching_summaries(summaries: Array[SkillSummary], token: String) -> Array[SkillSummary]:
	var prefix_matches: Array[SkillSummary] = []
	var loose_matches: Array[SkillSummary] = []
	var needle := token.trim_prefix(COMMAND)
	for summary: SkillSummary in summaries:
		var name := summary.name.to_lower()
		if name.begins_with(needle):
			prefix_matches.append(summary)
		elif name.contains(needle):
			loose_matches.append(summary)
	return prefix_matches if not prefix_matches.is_empty() else loose_matches


## One row: `/name` plus [method SkillSummary.short_description] — the same first sentence the prompt
## index shows, trimmed by the summary itself; the popup owns row width and ellipsizes what does not fit.
static func build_display_text(summary: SkillSummary) -> String:
	var description := summary.short_description()
	if description.is_empty():
		return StringUtils.format("{}{}", COMMAND, summary.name)
	return StringUtils.format("{}{}{}{}", COMMAND, summary.name, DISPLAY_SEPARATOR, description)
