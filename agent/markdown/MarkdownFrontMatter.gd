class_name MarkdownFrontMatter
extends RefCounted

## Reader for the front matter that opens a Markdown document — the `---` block — which is the only part a
## generated index reads.
##
## [SkillManager] and [MemoryManager] both build their index rows from it, so a document declares what it
## is once, in its own front matter, instead of in a hand-written catalog that has to be kept in sync. It
## lives here beside the other Markdown readers rather than with the callers: the format is Markdown's,
## and the two indexes are only its first users.

const DELIMITER := "---"
## YAML marks that make a value continue on the following indented lines.
const BLOCK_SCALAR_MARKS: Array[String] = [">", ">-", ">+", "|", "|-", "|+"]


## The lines between the first two `---` of [param text] — the only part an index reads. Empty when the
## text does not open with the delimiter, so a plain document behaves like one without front matter.
static func block_lines(text: String) -> PackedStringArray:
	var block := PackedStringArray()
	var document := FileUtils.normalize_line_endings_to_lf(text).split(FileUtils.NEWLINE_LF)
	if document.is_empty() or document[0].strip_edges() != DELIMITER:
		return block
	for index in range(1, document.size()):
		# The first line is the opening delimiter, so anything later that matches it closes the block.
		if document[index].strip_edges() == DELIMITER:
			break
		block.append(document[index])
	return block


## The value [param text] declares for [param key], or empty when it declares none. A folded (`>-`) or
## literal (`|`) value is joined onto one line, because every caller wants a single row.
static func read_value(text: String, key: String) -> String:
	var block := block_lines(text)
	for index in block.size():
		var separator := block[index].find(":")
		if separator <= 0 or block[index].substr(0, separator).strip_edges() != key:
			continue
		var value := block[index].substr(separator + 1).strip_edges()
		if not BLOCK_SCALAR_MARKS.has(value):
			return value
		var continuation: Array[String] = []
		var next := index + 1
		# An indented line continues the block — indented blank lines inside it included — and the first
		# line that is neither blank nor indented (the closing delimiter or the next key) ends it.
		while next < block.size() and (
			block[next].is_empty()
			or block[next].begins_with(" ")
			or block[next].begins_with("\t")
		):
			continuation.append(block[next].strip_edges())
			next += 1
		return " ".join(PackedStringArray(continuation)).strip_edges()
	return StringUtils.EMPTY
