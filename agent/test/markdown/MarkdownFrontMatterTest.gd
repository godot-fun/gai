extends RefCounted

## Markdown front matter — the `---` block that opens a document, which the skill index and the
## generated memory index read.


static func read_value_test() -> void:
	var text := "---\nname: audio-trim\ndescription: Trims silence.\n---\n\n# Audio Trim\n"
	assert(MarkdownFrontMatter.read_value(text, "name") == "audio-trim")
	assert(MarkdownFrontMatter.read_value(text, "description") == "Trims silence.")
	pass


## A folded description spans several lines on disk but is one row for an index.
static func read_value_joins_folded_lines_test() -> void:
	var text := "---\nname: storyboard\ndescription: >-\n  Turns materials into a storyboard\n  with bilingual narration.\n---\n"
	assert(MarkdownFrontMatter.read_value(text, "description") == "Turns materials into a storyboard with bilingual narration.")
	pass


## CRLF reads the same as LF, and a document that does not open with the delimiter has no block at all.
static func read_value_needs_the_opening_delimiter_test() -> void:
	var text := "# Audio Trim\n\nBody."
	assert(MarkdownFrontMatter.block_lines(text).is_empty())
	assert(StringUtils.is_blank(MarkdownFrontMatter.read_value(text, "name")))
	assert(StringUtils.is_blank(MarkdownFrontMatter.read_value("", "name")))
	var crlf := "---\r\nname: focus\r\n---\r\n\r\n# Focus\r\n"
	assert(MarkdownFrontMatter.read_value(crlf, "name") == "focus")
	pass
