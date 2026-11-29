extends RefCounted

## Derived views of a single summary — what a row shows, as opposed to how the index is scanned.


## Rows own the width: the popup ellipsizes what does not fit, so only the first sentence is taken here
## and a long sentence is handed over whole.
static func short_description_test() -> void:
	var single := SkillSummary.new("audio-trim", "Trims silence.")
	assert(single.short_description() == "Trims silence.")
	var multi := SkillSummary.new("storyboard", "Short. Second sentence with trigger words. Use when asked.")
	assert(multi.short_description() == "Short")
	var blank := SkillSummary.new("demo", "")
	assert(blank.short_description() == "")
	var long_sentence := "Trims leading and trailing silence from audio files using FFmpeg and keeps going far past any row width"
	var wide := SkillSummary.new("audio-trim", long_sentence)
	assert(wide.short_description() == long_sentence)
	assert(not wide.short_description().ends_with("…"))
	pass


## The view is derived on every call, so a description replaced later is picked up instead of going stale.
static func short_description_follows_a_replaced_description_test() -> void:
	var summary := SkillSummary.new("demo", "First version. Second sentence.")
	assert(summary.short_description() == "First version")
	summary.description = "Rewritten. Another sentence."
	assert(summary.short_description() == "Rewritten")
	pass
