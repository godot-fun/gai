class_name MarkdownHighlighter
extends SyntaxHighlighter

## Markdown and MDX [CodeEdit] highlighting ([member EXTENSIONS]) — chat composer and `.md` diff panes.
##
## Inline links: `[label](https://…)` / `mailto:` keep [CodeColors.link] on the `(destination)` span;
## `[label](local file)` uses [FileColors.color_for_path] from the path extension (same rules as rendered
## link chips in [MarkdownParser], which draw a [FileIcon] image or a category emoji instead). Label text `[…]` stays generic link color.
##
## Composer: line-leading `/skill` → [CodeColors.member]; `@path` → [FileColors] (same bounds as completion; skip `` ` ``).
##
## Region rules are scanned directly from the current line. This keeps the highlighter independent
## from an extra scratch [CodeEdit] and [CodeHighlighter] object for every Markdown editor.

const EXTENSIONS := ["md", "markdown", "mdown", "mkd", "mdx", "mdc", "mmd", "qmd", "rmd"]
const ALERT_KEYWORDS := [
	"TODO", "FIXME", "XXX", "HACK", "BUG", "REVIEW", "DEPRECATED",
	"NOTE", "INFO", "TIP", "IMPORTANT", "WARNING", "CAUTION", "DANGER", "ERROR", "SUCCESS", "QUESTION", "EXAMPLE", "ABSTRACT",
]

var composer_mode: bool = false

func _init(enable_composer_tokens: bool = false) -> void:
	composer_mode = enable_composer_tokens
	pass


func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var text_edit := get_text_edit()
	if text_edit == null:
		return {}
	if text_edit.text.is_empty():
		# [TextEdit] paints its placeholder through the attached highlighter: any color entry here
		# replaces [code]font_placeholder_color[/code] with [code]font_color[/code] and the hint
		# reads as typed input. An empty map leaves the placeholder color untouched.
		return {}
	var line_text := text_edit.get_line(line)
	var base_color := text_edit.get_theme_color("font_color")
	var highlighting := scan_regions(line_text, base_color)
	highlight_file_link_destinations(line_text, highlighting, base_color)
	if composer_mode:
		highlight_composer_tokens(line_text, highlighting)
	highlighting.sort()
	return highlighting

static func scan_regions(line: String, base_color: Color) -> Dictionary:
	var highlighting: Dictionary = {0: {"color": base_color}}
	var index := 0
	while index < line.length():
		var character := line[index]
		if character == "<":
			if line.substr(index, 4) == "<!--":
				index = add_region(highlighting, line, index, "<!--", "-->", CodeColors.comment, base_color)
			else:
				index = add_region(highlighting, line, index, "<", ">", CodeColors.link, base_color)
			continue
		if character == "`" or character == "~":
			var fence := line.substr(index, 3)
			if fence == "```" or fence == "~~~":
				index = add_region(highlighting, line, index, fence, fence, CodeColors.string, base_color)
				continue
		if character == '"' or character == "'":
			index = add_region(highlighting, line, index, character, character, CodeColors.string, base_color)
			continue
		if character == "`":
			index = add_region(highlighting, line, index, "`", "`", CodeColors.string, base_color)
			continue
		if character == "[":
			index = add_region(highlighting, line, index, "[", "]", Colors.info, base_color)
			continue
		if character == "*" and line.substr(index, 2) == "**":
			index = add_region(highlighting, line, index, "**", "**", CodeColors.keyword, base_color)
			continue
		if character == "~" and line.substr(index, 2) == "~~":
			index = add_region(highlighting, line, index, "~~", "~~", CodeColors.comment, base_color)
			continue
		if character == "#":
			highlighting[index] = {"color": CodeColors.declaration}
			break
		var alert_length := alert_keyword_length_at(line, index) if is_word_character(character) else 0
		if alert_length > 0:
			highlighting[index] = {"color": CodeColors.declaration}
			highlighting[index + alert_length] = {"color": base_color}
			index += alert_length
			continue
		index += 1
	return highlighting


static func add_region(highlighting: Dictionary, line: String, start: int, opener: String, closer: String,
		color: Color, base_color: Color) -> int:
	var close_start := line.find(closer, start + opener.length())
	var end := line.length() if close_start == -1 else close_start + closer.length()
	highlighting[start] = {"color": color}
	if end < line.length():
		highlighting[end] = {"color": base_color}
	return end


static func alert_keyword_length_at(line: String, start: int) -> int:
	for keyword: String in ALERT_KEYWORDS:
		if not line.substr(start, keyword.length()) == keyword:
			continue
		var before := line[start - 1] if start > 0 else ""
		var after_index := start + keyword.length()
		var after := line[after_index] if after_index < line.length() else ""
		if is_word_character(before) or is_word_character(after):
			continue
		return keyword.length()
	return 0


static func is_word_character(character: String) -> bool:
	return character == "_" or character.to_lower() != character.to_upper() or (character >= "0" and character <= "9")


static func color_at_column(region: Dictionary, column: int, base_color: Color) -> Color:
	var best_key := -1
	for key in region.keys():
		var index := int(key)
		if index <= column and index > best_key:
			best_key = index
	if best_key == -1:
		return base_color
	return region[best_key]["color"]


## HTTP(S) uses a theme-aware promoted [Colors.info], [code]null[/code] keeps [CodeColors.link] for mailto,
## and local destinations use [FileColors.color_for_path].
static func syntax_color_for_link_destination(raw_destination: String) -> Variant:
	var path := MarkdownParser.parse_link_destination(raw_destination)
	if HttpUtils.is_valid_http_url(path):
		return ThemeColor.promote(Colors.info, Weights.w_4)
	if path.to_lower().begins_with("mailto:"):
		return null
	return FileColors.color_for_path(path)


## Paints `(…)` after `](` for inline links only; skips destinations inside `` ` ``.
static func highlight_file_link_destinations(line: String, highlighting: Dictionary, base_color: Color) -> void:
	var inline_code := false
	var link_start := 0
	while link_start < line.length():
		if line[link_start] == "`":
			inline_code = not inline_code
			link_start += 1
			continue
		if inline_code or line[link_start] != "]" or link_start + 1 >= line.length() or line[link_start + 1] != "(":
			link_start += 1
			continue
		var paren := link_start + 1
		var dest_start := paren + 1
		var close := find_link_destination_close(line, dest_start)
		if close == -1:
			link_start = dest_start
			continue
		var raw_destination := line.substr(dest_start, close - dest_start)
		var destination_color: Variant = syntax_color_for_link_destination(raw_destination)
		if destination_color == null:
			destination_color = CodeColors.link
		highlighting[paren] = {"color": destination_color}
		if close + 1 < line.length():
			highlighting[close + 1] = {"color": base_color}
		link_start = close + 1
	pass


static func find_link_destination_close(line: String, dest_start: int) -> int:
	if dest_start >= line.length():
		return -1
	if line[dest_start] == "<":
		var gt := line.find(">", dest_start)
		if gt == -1:
			return -1
		return line.find(")", gt + 1)
	return line.find(")", dest_start)


static func highlight_composer_tokens(line: String, highlighting: Dictionary) -> void:
	var slash_start := line.length() - line.strip_edges(true, false).length()
	var slash_end := slash_start
	if slash_start < line.length() and line[slash_start] == "/":
		slash_end += 1
		while slash_end < line.length() and line[slash_end] != " " and line[slash_end] != "\t":
			slash_end += 1
	var inline_code := false
	for column in range(line.length()):
		var character := line[column]
		if character == "`":
			inline_code = not inline_code
			continue
		if inline_code:
			continue
		if column >= slash_start and column < slash_end:
			highlighting[column] = {"color": CodeColors.member}
		if character != "@" or ChatInputFileCompletion.mention_start(line.substr(0, column + 1)) != column:
			continue
		var mention_end := ChatInputCompletionProvider.token_end(line, column + 1)
		var mention_color := FileColors.color_for_path(line.substr(column + 1, mention_end - column - 1))
		var mention_inline_code := false
		for paint_at in range(column, mention_end):
			if line[paint_at] == "`":
				mention_inline_code = not mention_inline_code
			elif not mention_inline_code:
				highlighting[paint_at] = {"color": mention_color}
	pass
