class_name MarkdownParser
extends Object

## Markdown → RichTextLabel BBCode.
##
## Syntax map
## ----------
## `#`–`###### Title`     → scaled, bold headings
## ` ```lang / ~~~ ` fence → language and copy action above a `[code]…[/code]` block
## `` `code` ``           → `[bgcolor=…][code]code[/code][/bgcolor]` (inline chip)
## `---` `***` `___`      → full-width `[hr]` line
## `> quote`              → inset text with a continuous left rule
## `> [!NOTE]` alerts     → colored GitHub-style note/warning/tip/important/caution block
## `-` `*` `+` item       → `• item`  (`- [ ]` / `- [x]` → ☐ / 🗹)
## `1. item` / `1) item`  → `1. item`
## `**bold**` / `__bold__` → `[b]bold[/b]`
## `*italic*` / `_italic_` → `[i]italic[/i]`
## `***both***`           → `[b][i]both[/i][/b]`
## `~~strike~~`           → `[s]strike[/s]`
## `<u>text</u>`          → `[u]text[/u]` (inline HTML, not CommonMark)
## `[label](url)`         → `[url href="url" tooltip="url"][color=…]label[/color][/url]` (label in the
##                          link color, hover shows the destination)
## `![alt](url)`          → `[img]url[/img]`
## GFM `\| col \|` table  → `[table=N][cell bg=…]…[/cell][/table]` (bold header, horizontal rules)
## leftover `[` / `]`     → `[lb]` / `[rb]` (incl. literal `[b]`, `[url=…]`)
##
## No color lives here: every fill, border and mark uses a semantic role from [Colors], whose
## active palette follows the current theme.
##
## Block pass then inline pass. Block order is load-bearing: fences first so
## inner `---` / `#` stay literal; HR before lists so `---` is not `- --`.
##
## Inline replacements are stashed via [method protect] as U+E000/index/U+E001
## tokens so later regexes cannot rematch already-built tags
## (`[code]**x**[/code]` must not become bold). Whatever is left outside a token is
## bracket-escaped before restore, so a literal `[b]` in the source stays text
## instead of becoming a live tag. Restore runs high index → low because an outer
## token's body holds the inner tokens it was built from.

# ---------------------------------------------------------------------------
# Constants and patterns
# ---------------------------------------------------------------------------

# Private-use tokens; must not appear in source markdown.
# ESCAPE_SENTINEL: `[lb]` itself contains `]`, so `[`/`]` cannot be replaced in place.
const PROTECT_START := "\uE000"
const PROTECT_END := "\uE001"
const ESCAPE_SENTINEL := "\uE002"
const NBSP := "\u00A0"
## The invisible separator keeps the last word of a narrow cell from wrapping for a space.
const CELL_SEPARATOR := "\u2063"
## Link markers before link labels in RichText BBCode (see [method get_link_prefix]). A file link draws its
## [FileIcon] glyph when the icon set has one and only falls back to the emoji below when it does not, so an
## unusual extension still reads as audio / image / document instead of a blank page. Folder, web, and
## mailto links use their own markers.
const FOLDER_PREFIX := "📁 "
const FILE_PREFIX := "📄 "
const IMAGE_PREFIX := "📷 "
const VIDEO_PREFIX := "🎬 "
const AUDIO_PREFIX := "🎵 "
const WEB_PREFIX := "↗ "
const EMAIL_PREFIX := "✉ "
const CONFIG_PREFIX := "⚙ "
const TEXT_DOCUMENT_PREFIX := "📝 "
## Emoji marker per [FileColors.Category]: a folder always shows its own, and a file shows the one its
## category implies when the icon set has no glyph for it.
const CATEGORY_PREFIXES := {
	FileColors.Category.FOLDER: FOLDER_PREFIX,
	FileColors.Category.AUDIO: AUDIO_PREFIX,
	FileColors.Category.IMAGE: IMAGE_PREFIX,
	FileColors.Category.VIDEO: VIDEO_PREFIX,
	FileColors.Category.CONFIG: CONFIG_PREFIX,
	FileColors.Category.TEXT: TEXT_DOCUMENT_PREFIX,
}
const COPY_CODE_PREFIX := "copy-code://"
static var highlighted_fences := LruCacheString.new(16)
# Reserve room for the highlight outside the glyphs, even in unspaced CJK text.
const INLINE_CODE_MARGIN := "\u2009\u2009"
## Let a wrapped member access break after the dot, before splitting an identifier.
const MEMBER_DOT := ".\u200B"
const WORD_JOINER := "\u2060"
const SHORT_CODE_LENGTH := 16
# Bare Python special names seen in prose. A method call or qualified attribute
# is unambiguous even when it isn't in this list.
const PYTHON_SPECIAL_NAMES := [
	"__init__", "__new__", "__del__", "__name__", "__main__", "__file__", "__all__", "__future__",
	"__class__", "__dict__", "__doc__", "__module__", "__slots__", "__version__", "__package__", "__annotations__",
	"__call__", "__str__", "__repr__", "__len__", "__iter__", "__next__", "__enter__", "__exit__",
	"__getitem__", "__setitem__", "__getattr__", "__setattr__", "__eq__", "__hash__", "__bool__",
]
# Dest allows one `(...)` nest (Wikipedia). Title is optional `"..."` / `'...'`.
const LINK_DEST := r"((?:<[^>]+>|[^()\s]+|\([^)]*\))+)"
const LINK_TITLE := r"""(?:\s+(?:"[^"]*"|'[^']*'))?"""

# Headings, fences and quotes allow up to three leading spaces. Keep the source
# line intact for lists and ordinary text, where indentation is significant.
static var re_heading := compile_regex(r"^ {0,3}(#{1,6})[ \t](.*)$")
static var re_fence := compile_regex(r"^ {0,3}(`{3,}|~{3,})(.*)$")
static var re_quote := compile_regex(r"^ {0,3}> ?(.*)$")

# Flanking: marker must touch the word (`*em*`), so `3 * 4 * 5` stays plain.
static var re_inline_code: RegEx = compile_regex(r"(?<!`)(`+)(?!`)([^\n]+?)(?<!`)\1(?!`)")
static var re_cjk := compile_regex(r"[\p{Han}\p{Hiragana}\p{Katakana}\p{Hangul}]")
static var re_short_label := compile_regex(r"^\p{Han}{2,8}$")
static var re_chinese_ending := compile_regex(r"(\p{Han})(\p{Han}[。！？，、；…]?[」』】）》”]?)$")
# Match images and links together so video links and ordinary images keep source order.
static var re_link: RegEx = compile_regex(r"!?\[([^\[\]]*)\]\(" + LINK_DEST + LINK_TITLE + r"\)")
static var re_dunder: RegEx = compile_regex("(?<![A-Za-z0-9])__[A-Za-z_][A-Za-z0-9_]*__(?![A-Za-z0-9])") # keep __init__
static var re_bold_italic: RegEx = compile_regex(r"(?<!\*)\*\*\*(?!\*|\s)([^\n]+?)(?<!\s)\*\*\*(?!\*)") # ***both***
static var re_bold: RegEx = compile_regex(r"(?<!\*)\*\*(?!\*|\s)([^\n]+?)(?<!\s)\*\*(?!\*)") # **bold**
static var re_bold_underscore: RegEx = compile_regex(r"(?<![A-Za-z0-9])__(?![\s_])([^_\n]+)(?<![\s_])__(?![A-Za-z0-9])") # __bold__
static var re_strike: RegEx = compile_regex(r"~~(?!\s)([^~\n]+)(?<!\s)~~") # ~~strike~~
static var re_italic: RegEx = compile_regex(r"(?<!\*)\*(?!\*|\s)([^\n]+?)(?<!\s|\*)\*(?!\*)") # *italic*
static var re_italic_underscore: RegEx = compile_regex(r"(?<![A-Za-z0-9])_(?![\s_])([^_\n]+)(?<![\s_])_(?![A-Za-z0-9])") # _italic_
static var re_html_underline: RegEx = compile_regex(r"(?i)<u>([^<\n]+)</u>") # <u>html underline</u>
static var re_table_separator_cell: RegEx = compile_regex(r"^\s*:?-+:?\s*$") # --- / :---:
static var re_cell_tag := compile_regex(r"""\[img[^\]]*\].*?\[/img\]|\[(?!lb\]|rb\])(?:[^\]"]|"[^"]*")*\]""")
static var re_list_prefix: RegEx = compile_regex(r"^([ \t]*)(?:[-*+]|([0-9]+)[.)])[ \t]") # indent, optional number

enum InlineReplacement {
	INLINE_CODE, HEADING_CODE, TABLE_CODE,
	LINK, DUNDER_LITERAL,
	HTML_UNDERLINE, BOLD_ITALIC, BOLD, STRIKE, ITALIC,
}

const INLINE_FORMATS := {
	InlineReplacement.HTML_UNDERLINE: "[u]%s[/u]",
	InlineReplacement.BOLD_ITALIC: "[b][i]%s[/i][/b]",
	InlineReplacement.BOLD: "[b]%s[/b]",
	InlineReplacement.STRIKE: "[s]%s[/s]",
	InlineReplacement.ITALIC: "[i]%s[/i]",
}


static func compile_regex(pattern: String) -> RegEx:
	var regex := RegEx.new()
	var err := regex.compile(pattern)
	if err != OK:
		Log.error("MarkdownParser regex compile failed pattern:[{}] err:[{}]", pattern, err)
	return regex


# ---------------------------------------------------------------------------
# Parser entry point
# ---------------------------------------------------------------------------

## Parses Markdown into RichTextLabel BBCode plus ordered image metadata.
## Colors come from [Colors], so [member MarkdownParseResult.bbcode] follows the current theme.
static func to_bbcode(markdown: String) -> MarkdownParseResult:
	var result := MarkdownParseResult.new()
	if StringUtils.is_blank(markdown):
		return result

	var lines := FileUtils.normalize_line_endings_to_lf(markdown).split(FileUtils.NEWLINE_LF)
	var out: PackedStringArray = []
	var heading_sizes := heading_font_sizes()
	var last_heading := -2
	var paragraph := 0
	var i := 0
	while i < lines.size():
		var line: String = lines[i]
		var heading := re_heading.search(line)
		var title_text := strip_closing_atx_hashes(heading.get_string(2).strip_edges()) if heading != null else ""
		# Size only the newline of a blank source line. Selection keeps both line breaks,
		# and a fence consumes all its own lines before we get here again.
		if i > 0:
			paragraph += 1
			if StringUtils.is_blank(lines[i - 1]):
				var gap := MarkdownStyle.blank_line_size(not title_text.is_empty(), last_heading == i - 2)
				out.append("[font_size=%d]\n[/font_size]" % gap)
			else:
				out.append(FileUtils.NEWLINE_LF)

		# ```lang / ~~~  …  ``` / ~~~  →  [code]…[/code]
		# Unclosed fence swallows the rest of the document (same as CommonMark).
		var opening := re_fence.search(line)
		if opening != null:
			var above := block_gap(lines, i - 1)
			var fence := opening.get_string(1)
			var language := opening.get_string(2).strip_edges().get_slice(" ", 0)
			i += 1
			var first_line := i
			while i < lines.size() and not is_closing_fence(lines[i], fence):
				i += 1
			var code := FileUtils.NEWLINE_LF.join(lines.slice(first_line, i))
			# A streaming response repeatedly replaces the open fence. Color it once it closes.
			var closed := i < lines.size()
			var body := format_fenced_code(code, language) if closed else wrap_code(code)
			result.backgrounds[paragraph] = MarkdownStyle.code_header()
			var title := format_code_header(language, result)
			out.append(result.space_block(title, paragraph, above, 0))
			out.append(FileUtils.NEWLINE_LF)
			paragraph += 1
			result.backgrounds[paragraph] = MarkdownStyle.code_panel()
			out.append(result.space_block(format_code_body(body), paragraph, 0, block_gap(lines, i + 1)))
			result.code_blocks.append(code)
			if closed:
				i += 1
			continue

		# --- / *** / ___  →  [hr width=100% …]
		if is_horizontal_rule_line(line):
			out.append(format_horizontal_rule_line())
			i += 1
			continue

		if not title_text.is_empty():
			last_heading = i
			var size := heading_sizes[heading.get_string(1).length() - 1]
			var title := inline_to_bbcode(title_text, result, InlineReplacement.HEADING_CODE)
			var formatted := "[font_size=%d][b]%s[/b][/font_size]" % [size, title]
			var above := block_gap(lines, i - 1, Margin.ma_4)
			out.append(result.space_block(formatted, paragraph, above, block_gap(lines, i + 1)))
			i += 1
			continue

		# Consecutive quote lines share one background and rule.
		var quote_line := re_quote.search(line)
		if quote_line != null:
			var above := block_gap(lines, i - 1)
			var quote_lines: PackedStringArray = []
			while quote_line != null:
				quote_lines.append(quote_line.get_string(1))
				i += 1
				quote_line = re_quote.search(lines[i]) if i < lines.size() else null
			var quote := format_blockquote_bbcode(quote_lines, result, paragraph)
			out.append(result.space_block(quote, paragraph, above, block_gap(lines, i)))
			continue

		# | h1 | h2 | + |---|  →  [table=2][cell][b]h1[/b][/cell]…[/table]
		var table := parse_table_block(lines, i, result)
		if table.has("next"):
			result.backgrounds[paragraph] = MarkdownStyle.table_panel()
			out.append(result.space_block(table["bbcode"], paragraph, block_gap(lines, i - 1), block_gap(lines, table["next"])))
			i = table["next"]
			continue

		# - item / 1. item / - [ ] task  →  • / 1. / ☐ 🗹
		var list_line := format_list_line(line, result)
		if StringUtils.is_not_empty(list_line):
			out.append(list_line)
			i += 1
			continue

		if StringUtils.is_not_blank(line):
			out.append(inline_to_bbcode(line, result))
		i += 1

	result.bbcode = StringUtils.EMPTY.join(out)
	return result


# ---------------------------------------------------------------------------
# Shared block helpers
# ---------------------------------------------------------------------------

## Compact replies often omit the blank lines around a block.
static func block_gap(lines: PackedStringArray, neighbor: int, gap: int = Margin.ma_1) -> int:
	return gap if neighbor >= 0 and neighbor < lines.size() and StringUtils.is_not_blank(lines[neighbor]) else 0


# ---------------------------------------------------------------------------
# Headings
# ---------------------------------------------------------------------------

## Interpolate the intermediate steps from the live type scale.
static func heading_font_sizes() -> PackedInt32Array:
	var large := Typography.title_large
	var medium := Typography.title_medium
	var small := Typography.title_small
	var sizes := PackedInt32Array([(Typography.headline_medium + Typography.headline_small) / 2,
			(2 * large + medium) / 3, (large + 2 * medium) / 3, medium, (medium + small) / 2, small])
	# At 75% and 90% two adjacent sizes may round to the same pixel.
	for level in range(sizes.size() - 2, -1, -1):
		sizes[level] = maxi(sizes[level], sizes[level + 1] + 1)
	return sizes


## `# Title ##` → `Title`. Closing `#` run is stripped only when a space precedes it.
static func strip_closing_atx_hashes(content: String) -> String:
	var title := content.rstrip("#")
	return title.strip_edges() if title.ends_with(" ") or title.ends_with("\t") else content


# ---------------------------------------------------------------------------
# Fenced code blocks
# ---------------------------------------------------------------------------

## A closer repeats the opening marker (or more of it) without a language or other text.
static func is_closing_fence(line: String, fence: String) -> bool:
	var closing := re_fence.search(line)
	return closing != null and closing.get_string(1).begins_with(fence) and closing.get_string(2).strip_edges().is_empty()


## Put the language and copy links above the already escaped and formatted code.
static func format_code_header(language: String, result: MarkdownParseResult) -> String:
	var key := COPY_CODE_PREFIX + str(result.code_blocks.size())
	var title_color := MarkdownStyle.code_title_color()
	var copy_link := StringUtils.format(
			"[url href=\"{}\" tooltip=\"{}\" underline=never]", key, to_bbcode_option(I18n.t("common.copy_code"))
	)
	var icon_path := FileIcon.language_icon_path(language)
	var icon := "</> " if icon_path.is_empty() else format_link_icon(icon_path) + " "
	var caption := escape_bbcode_literals(MarkdownStyle.language_label(language))
	var copy_icon := result.add_icon(Icons.MDI_CONTENT_COPY, title_color, key)
	var top := Margin.ma_1 + ControlSize.border_sm
	return ("[table=2][cell shrink=false expand=1 padding=%d,%d,%d,%d]%s" +
			"[font_size=%d][color=%s][b]%s%s[/b][/color][/font_size][/url][/cell]" +
			"[cell shrink=false padding=0,%d,%d,0]%s%s[/url][/cell][/table]") % [
		Margin.ma_4, top, Margin.ma_2, ControlSize.border_sm, copy_link, Typography.label_large, to_bbcode_color(title_color), icon, caption,
		Margin.ma_1, Margin.ma_2, copy_link, copy_icon,
	]


static func format_code_body(body: String) -> String:
	return "[table=1][cell shrink=false expand=1 padding=%d,%d,%d,%d][font_size=%d]%s[/font_size][/cell][/table]" % [
		Margin.ma_4, Margin.ma_2, Margin.ma_4, Margin.ma_3, Typography.body_medium, body,
	]


## Read the editor's color spans before expanding tabs or escaping brackets. The source kept
## for the copy action never contains display spacing, color tags or the language label.
static func format_fenced_code(code: String, language: String) -> String:
	if language.is_empty() or code.is_empty():
		return wrap_code(code)
	# Later deltas reparse the whole reply. Reuse completed fences for this theme.
	var cache_key := "%d:%d:%s\n%s" % [ThemeColor.current_theme, Typography.body_medium, language.to_lower(), code]
	var cached: String = highlighted_fences.get_value(cache_key, "")
	if not cached.is_empty():
		return cached
	var highlighter := CommonHighlighter.create(language)
	if highlighter is CodeHighlighter and highlighter.keyword_colors.is_empty() and highlighter.color_regions.is_empty():
		return wrap_code(code)
	# SyntaxHighlighter needs a TextEdit for line access. It does not need a scene or a window.
	var edit := TextEdit.new()
	edit.syntax_highlighter = highlighter
	edit.text = code
	var base := edit.get_theme_color("font_color")
	var lines := code.split(FileUtils.NEWLINE_LF)
	for index in lines.size():
		lines[index] = highlight_code_line(lines[index], highlighter.get_line_syntax_highlighting(index), base)
	edit.free()
	return highlighted_fences.get_or_put(cache_key, "[code]%s[/code]" % FileUtils.NEWLINE_LF.join(lines))


static func highlight_code_line(line: String, spans: Dictionary, base: Color) -> String:
	var starts := spans.keys()
	starts.sort()
	var chunks: PackedStringArray = []
	var cursor := 0
	var color := base
	starts.append(line.length())
	for start: int in starts:
		if start > cursor:
			var text := escape_code(line.substr(cursor, start - cursor))
			if color == CodeColors.symbol:
				text = text.replace(".", MEMBER_DOT)
			elif color != base:
				var ink := MarkdownStyle.syntax_color(color)
				text = "[color=%s]%s[/color]" % [to_bbcode_color(ink), text]
			chunks.append(text)
		if start < line.length():
			color = spans[start]["color"]
		cursor = start
	return keep_code_indent(StringUtils.EMPTY.join(chunks))


## Inline code uses the same monospace wrapper with a compact themed background.
static func add_code_background(code: String, context: InlineReplacement = InlineReplacement.INLINE_CODE) -> String:
	# CJK breaks between any two characters. Keep short snippets together like English
	# identifiers. Longer snippets and table cells still wrap freely in narrow panes.
	if context == InlineReplacement.INLINE_CODE and code.length() <= SHORT_CODE_LENGTH and re_cjk.search(code) != null:
		code = WORD_JOINER.join(code.split(""))
	elif code.length() > SHORT_CODE_LENGTH:
		code = code.replace(".", MEMBER_DOT)
	var body := "[code]%s[/code]" % escape_code(code)
	if context == InlineReplacement.INLINE_CODE:
		body = "[font_size=%d]%s[/font_size]" % [Typography.body_medium, body]
	return "%s[bgcolor=%s][color=%s]%s[/color][/bgcolor]%s" % [
		INLINE_CODE_MARGIN, to_bbcode_color(MarkdownStyle.inline_code_surface()), to_bbcode_color(MarkdownStyle.inline_code_color()), body, INLINE_CODE_MARGIN,
	]


static func wrap_code(code: String) -> String:
	var escaped := escape_code(code)
	if escaped.begins_with(" ") or escaped.contains("\n "):
		var lines := escaped.split(FileUtils.NEWLINE_LF)
		for index in lines.size():
			lines[index] = keep_code_indent(lines[index])
		escaped = FileUtils.NEWLINE_LF.join(lines)
	return "[code]%s[/code]" % escaped


## Keep real spaces for selection. A wide pane uses their natural width. In a narrow
## pane the gutter yields to 48 columns of code, without adding height when spaces wrap.
static func keep_code_indent(line: String) -> String:
	var content := line.lstrip(" ")
	var indent := line.length() - content.length()
	if indent == 0 or content.is_empty():
		return line
	var height := ceili(Fonts.code().get_height(Typography.body_medium))
	var gutter := "[font top_spacing=-%d bottom_spacing=-%d]%s[/font]" % [height, height, NBSP.repeat(indent)]
	return "[table=2][cell shrink=true expand=%d]%s[/cell][cell shrink=false expand=48]%s[/cell][/table]" % [indent, gutter, content]


## Expand tabs for consistent indentation. Keep ordinary spaces as wrap opportunities.
static func escape_code(code: String) -> String:
	return escape_bbcode_literals(code.replace("\t", "    "))


# ---------------------------------------------------------------------------
# Horizontal rules
# ---------------------------------------------------------------------------

## Thematic break: `---`, `***`, `___`, or `- - -`. Mixed `-_*-` is not an HR.
static func is_horizontal_rule_line(line: String) -> bool:
	var trimmed := line.strip_edges()
	if trimmed.length() < 3 or trimmed[0] not in ["-", "*", "_"]:
		return false
	var marks := trimmed.replace(" ", "")
	return marks.length() >= 3 and marks == marks[0].repeat(marks.length())


## `---` → full-width rule in the table grid color, so rules and table lines match.
static func format_horizontal_rule_line() -> String:
	return StringUtils.format("[hr width=100% height={} color={}]", ControlSize.border_xs,
		to_bbcode_color(Colors.outline_variant))


# ---------------------------------------------------------------------------
# Blockquotes and GitHub-style alerts
# ---------------------------------------------------------------------------

## Keep the marker separate so a wrapped body keeps its left edge.
static func format_blockquote_bbcode(lines: PackedStringArray, result: MarkdownParseResult, paragraph: int) -> String:
	var alert := parse_admonition(lines[0])
	var title := ""
	if not alert.is_empty():
		lines.remove_at(0)
		result.backgrounds[paragraph] = StyleBoxHelper.create_style_box_flat(MarkdownStyle.alert_surface(alert.surface), ControlSize.radius_md)
		var ink: Color = alert.color.lerp(Colors.primary_text, Weights.w_4)
		title = "%s [color=%s][b]%s[/b][/color]" % [result.add_icon(alert.icon, ink), to_bbcode_color(ink), alert.title]
	var first_image := result.images.size()
	var chunks: PackedStringArray = []
	for line in lines:
		chunks.append(inline_to_bbcode(line, result))
	var body := FileUtils.NEWLINE_LF.join(chunks)
	if alert.is_empty():
		result.backgrounds[paragraph] = MarkdownStyle.quote_panel()
		result.inset_images(first_image, Margin.ma_4 + Margin.ma_3)
		return "[table=1][cell shrink=false expand=1 padding=%d,%d,%d,%d][color=%s]%s[/color][/cell][/table]" % [
			Margin.ma_4, Margin.ma_2, Margin.ma_3, Margin.ma_2, to_bbcode_color(MarkdownStyle.quote_color()), body,
		]

	result.inset_images(first_image, 2 * Margin.ma_3)
	if lines.size() != 1 or result.images.size() > first_image:
		var content := title if body.is_empty() else title + FileUtils.NEWLINE_LF + body
		return "[table=1][cell shrink=false expand=1 padding=%s]%s[/cell][/table]" % [cell_padding(Margin.ma_3, Margin.ma_2), content]
	return ("[table=2][cell padding=%d,%d,0,%d]%s [/cell]" +
			"[cell shrink=false expand=1 padding=%s]%s[/cell][/table]") % [
		Margin.ma_3, Margin.ma_2, Margin.ma_2, title, cell_padding(Margin.ma_2, Margin.ma_2), body,
	]


## Resolve each GitHub-style alert against the active theme.
static func parse_admonition(line: String) -> Dictionary:
	match line.strip_edges().to_upper():
		"[!NOTE]": return {"title": I18n.t("markdown.note"), "icon": Icons.MDI_INFO, "color": Colors.info, "surface": Colors.info_surface}
		"[!WARNING]": return {"title": I18n.t("markdown.warning"), "icon": Icons.MDI_WARNING, "color": Colors.warning, "surface": Colors.warning_surface}
		"[!TIP]": return {"title": I18n.t("markdown.tip"), "icon": Icons.MDI_CHECK_CIRCLE, "color": Colors.success, "surface": Colors.success_surface}
		"[!IMPORTANT]": return {"title": I18n.t("markdown.important"), "icon": Icons.MDI_STAR, "color": Colors.purple, "surface": Colors.purple_surface}
		"[!CAUTION]": return {"title": I18n.t("markdown.caution"), "icon": Icons.MDI_ERROR, "color": Colors.error, "surface": Colors.error_surface}
		_: return {}


# ---------------------------------------------------------------------------
# Tables
# ---------------------------------------------------------------------------

static func cell_padding(horizontal: int, vertical: int) -> String:
	return "%d,%d,%d,%d" % [horizontal, vertical, horizontal, vertical]


## GFM table: header row + `\| --- \|` separator + body rows. Needs the separator line.
static func parse_table_block(lines: PackedStringArray, start: int, result: MarkdownParseResult) -> Dictionary:
	if start + 1 >= lines.size():
		return {}
	var header := parse_table_cells(lines[start])
	if header.is_empty():
		return {}
	var alignment := parse_table_cells(lines[start + 1])
	if alignment.is_empty():
		return {}
	for column in alignment.size():
		var marker := alignment[column]
		if re_table_separator_cell.search(marker) == null:
			return {}
		alignment[column] = ""
		if marker.ends_with(":"):
			alignment[column] = "center" if marker.begins_with(":") else "right"

	# Match the header by dropping extra cells or filling missing ones with empty strings.
	alignment.resize(header.size())
	var rows: Array[PackedStringArray] = [header]
	var index := start + 2
	while index < lines.size():
		var row := parse_table_cells(lines[index])
		if row.is_empty():
			break
		row.resize(header.size())
		rows.append(row)
		index += 1
	return {"bbcode": format_table_bbcode(rows, alignment, result), "next": index}


static func parse_table_cells(line: String) -> PackedStringArray:
	if not line.contains("|"):
		return PackedStringArray()
	var cells := line.strip_edges().trim_prefix("|").trim_suffix("|").split("|")
	for column in cells.size():
		cells[column] = cells[column].strip_edges()
	return cells


## Ignore markup and icon paths, keeping escaped brackets and literals inside code.
static func visible_text(content: String) -> String:
	if not content.contains("["):
		return content
	return re_cell_tag.sub(content, "", true).replace("[lb]", "[").replace("[rb]", "]")


## Give a long identifier more room than a sentence with many wrap points.
## Link destinations and BBCode don't contribute to the width.
static func table_cell_width(content: String, font_size: int, is_header: bool) -> float:
	var font := Fonts.bold() if is_header else Fonts.regular()
	if content.contains("[code]"):
		font = Fonts.code()
	var width := 0.0
	for word in visible_text(content).split(" ", false):
		width = maxf(width, font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	return width


## Measure and format once in source order so image metadata follows the cells. Native
## expand ratios then adapt to a splitter drag without reparsing or clearing a selection.
static func format_table_bbcode(rows: Array[PackedStringArray], alignment: PackedStringArray, result: MarkdownParseResult) -> String:
	var columns := alignment.size()
	var dense := columns >= 4
	var font_size := Typography.body_medium if dense else (Typography.body_medium + Typography.body_large) / 2
	var horizontal := Margin.ma_1 + ControlSize.border_sm if dense else Margin.ma_3
	var line := to_bbcode_color(Colors.surface.lerp(Colors.outline_variant, Weights.w_7))
	# Cell borders would also draw vertical rules. An empty row gives just a horizontal hairline.
	var separator_row := ("[cell bg=%s padding=0,%d,0,0][/cell]" % [line, ControlSize.border_xs]).repeat(columns)
	var first_image := result.images.size()
	var image_columns := PackedInt32Array()
	var weights := PackedInt32Array()
	weights.resize(columns)
	for row_index in rows.size():
		var row := rows[row_index]
		for column in columns:
			row[column] = inline_to_bbcode(row[column], result, InlineReplacement.TABLE_CODE)
			while first_image + image_columns.size() < result.images.size():
				image_columns.append(column)
			# Include padding in the width. A long path can take at most twice the share of a short ID.
			var width := table_cell_width(row[column], font_size, row_index == 0)
			weights[column] = maxi(weights[column], clampi(ceili(width) + 2 * horizontal, 4 * font_size, 8 * font_size))

	if not image_columns.is_empty():
		var total := 0
		for weight in weights:
			total += weight
		result.inset_images(first_image, horizontal * 2)
		for index in image_columns.size():
			result.images[first_image + index].width_share = float(weights[image_columns[index]]) / total

	var chunks: PackedStringArray = ["[table=%d]" % columns]
	for row_index in rows.size():
		var is_header := row_index == 0
		var background := to_bbcode_color(MarkdownStyle.table_background(row_index))
		var padding := cell_padding(horizontal, Margin.ma_2)
		for column in columns:
			var expand := ""
			var content := rows[row_index][column]
			# Images already contribute a space to the selection.
			var separator := "" if content.ends_with("[/img]") or (row_index == rows.size() - 1 and column == columns - 1) else CELL_SEPARATOR
			if is_header:
				expand = " expand=%d shrink=false" % weights[column]
				content = "[b]%s[/b]" % content
			# RichTextLabel concatenates selected cells without a separator.
			content = "[font_size=%d]%s%s[/font_size]" % [font_size, content, separator]
			var align := alignment[column]
			if not align.is_empty():
				content = "[%s]%s[/%s]" % [align, content, align]
			chunks.append("[cell bg=%s padding=%s%s]%s[/cell]" % [
				background, padding, expand, content,
			])
		chunks.append(separator_row)
	chunks.append("[/table]")
	return "".join(chunks)


# ---------------------------------------------------------------------------
# Lists and tasks
# ---------------------------------------------------------------------------

## A separate marker column gives wrapped items a hanging indent. Keep the marker as text
## so a selection includes task state and the author's original number, even in partial replies.
static func format_list_line(line: String, result: MarkdownParseResult) -> String:
	var prefix := re_list_prefix.search(line)
	if prefix == null:
		return StringUtils.EMPTY
	var indent := prefix.get_string(1).replace("\t", "    ").length()
	var number := prefix.get_string(2)
	var item := line.substr(prefix.get_end()).strip_edges()
	var marker := "◦" if indent > 0 else "•"
	var color := MarkdownStyle.marker_color()
	var size := Typography.body_large
	if not number.is_empty():
		marker = number + "."
	elif item.left(4).to_lower() in ["[ ] ", "[x] "]:
		var done := item[1] != " "
		marker = "🗹" if done else "☐"
		color = Colors.success if done else Colors.secondary_text
		size += ControlSize.border_sm
		item = item.substr(4)
	# Right-align one- and two-digit markers in the same gutter. Keep checkboxes and
	# bullets centred so switching list types leaves the text at the same x coordinate.
	var width := ceili(Fonts.regular().get_string_size(marker + " ", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var extra := maxi(0, Margin.ma_7 - width)
	var left := extra / 2 if number.is_empty() else maxi(0, extra - Margin.ma_1)
	var offset := mini(indent, 12) * Margin.ma_2
	var first_image := result.images.size()
	var body := inline_to_bbcode(item, result)
	result.inset_images(first_image, offset + width + extra)
	return ("[table=2][cell shrink=false padding=%d,0,%d,0][font_size=%d][color=%s]%s [/color][/font_size][/cell]" +
			"[cell shrink=false expand=1]%s[/cell][/table]") % [
		offset + left, extra - left, size, to_bbcode_color(color), marker, body,
	]


# ---------------------------------------------------------------------------
# Inline parsing
# ---------------------------------------------------------------------------

## Inline Markdown → BBCode. Protect → escape leftover brackets → restore.
static func inline_to_bbcode(text: String, result: MarkdownParseResult = null, code_mode: InlineReplacement = InlineReplacement.INLINE_CODE) -> String:
	if StringUtils.is_empty(text):
		return StringUtils.EMPTY
	if result == null:
		result = MarkdownParseResult.new()
	var parts: Array[String] = []
	# Code spans are literal, even inside links or emphasis. Protect them once, before
	# recursing, and let those in headings inherit the surrounding title size.
	var protected := regex_sub(text, re_inline_code, code_mode, parts, result)
	var body := inline_body(protected, parts, result, true)
	# Keep the last two Chinese characters together, leaving markup and link destinations untouched.
	if code_mode != InlineReplacement.TABLE_CODE and body.length() > 8:
		body = re_chinese_ending.sub(body, "$1" + WORD_JOINER + "$2")
	var rendered := restore_protected(body, parts)
	if code_mode == InlineReplacement.TABLE_CODE:
		# Cell padding gives the outer edges room. Keep the space around punctuation between spans.
		return rendered.trim_prefix(INLINE_CODE_MARGIN).trim_suffix(INLINE_CODE_MARGIN)
	return rendered


## Recurse into emphasis and link labels, escaping literal brackets at each level.
## Only the protected tags survive, so `**a[0]b**` keeps its brackets as text.
static func inline_body(text: String, parts: Array[String], result: MarkdownParseResult, whole_line: bool = false) -> String:
	# Short Chinese links and emphasis read as a phrase. Avoid stranding a single
	# bold, struck or underlined character across a line break.
	if not whole_line and re_short_label.search(text) != null:
		return WORD_JOINER.join(text.split(""))

	# Protect code and links before emphasis, then match the longest markers first.
	var s := regex_sub(text, re_html_underline, InlineReplacement.HTML_UNDERLINE, parts, result)
	s = regex_sub(s, re_link, InlineReplacement.LINK, parts, result)
	# A linked image such as [![alt](image.png)](page) now has a protected inner label.
	if s.contains("]("):
		s = regex_sub(s, re_link, InlineReplacement.LINK, parts, result)
	s = regex_sub(s, re_dunder, InlineReplacement.DUNDER_LITERAL, parts, result)
	s = regex_sub(s, re_bold_italic, InlineReplacement.BOLD_ITALIC, parts, result)
	s = regex_sub(s, re_bold, InlineReplacement.BOLD, parts, result)
	s = regex_sub(s, re_bold_underscore, InlineReplacement.BOLD, parts, result)
	s = regex_sub(s, re_strike, InlineReplacement.STRIKE, parts, result)
	s = regex_sub(s, re_italic, InlineReplacement.ITALIC, parts, result)
	s = regex_sub(s, re_italic_underscore, InlineReplacement.ITALIC, parts, result)
	return escape_bbcode_literals(s)


static func replace_inline_match(match: RegExMatch, replacement: InlineReplacement, parts: Array[String], result: MarkdownParseResult) -> String:
	match replacement:
		InlineReplacement.INLINE_CODE, InlineReplacement.HEADING_CODE, InlineReplacement.TABLE_CODE:
			var code := match.get_string(2)
			if code.begins_with(" ") and code.ends_with(" ") and StringUtils.is_not_blank(code):
				code = code.substr(1, code.length() - 2)
			return protect(parts, add_code_background(code, replacement))
		InlineReplacement.LINK:
			return protect(parts, format_inline_link(match, match.get_string(0).begins_with("!"), parts, result))
		InlineReplacement.DUNDER_LITERAL:
			var word := match.get_string(0)
			var qualified := match.get_start() > 0 and match.subject[match.get_start() - 1] == "."
			var call := match.get_end() < match.subject.length() and match.subject[match.get_end()] == "("
			# Ordinary words such as `__strong__` must reach the Markdown emphasis pass.
			return protect(parts, word) if qualified or call or word in PYTHON_SPECIAL_NAMES else word
		_:
			var body := inline_body(match.get_string(1), parts, result)
			return protect(parts, INLINE_FORMATS[replacement] % body)


## Local videos share image layout and click targets. Unsupported videos stay file links.
static func format_inline_link(match: RegExMatch, is_image: bool, parts: Array[String], result: MarkdownParseResult) -> String:
	var label := match.get_string(1)
	var url := parse_link_destination(match.get_string(2))
	if url.begins_with(COPY_CODE_PREFIX):
		return escape_bbcode_literals(label)
	var inline_media := is_image
	# Use the image slot only for local cover candidates. Remote URLs and
	# Theora clips keep the link text even with image-style markup.
	if VideoHelper.is_video_path(url):
		var local := not url.contains("://") or url.begins_with("file://") or url.begins_with("res://")
		inline_media = local and VideoHelper.can_extract_first_frame(MarkdownHelper.without_link_anchor(url))
	if inline_media:
		if label.contains(PROTECT_START):
			label = strip_layout_spacing(visible_text(restore_protected(label, parts)))
		result.images.append(MarkdownParseResult.InlineImage.new(url, label))
		return "[img]%s[/img]" % escape_bbcode_literals(url)

	if is_image and StringUtils.is_blank(label):
		label = url.get_file()
	var prefix := get_link_prefix(url, is_image or match.subject.strip_edges() == match.get_string(0))
	var body := prefix + inline_body(label, parts, result)
	var destination := to_bbcode_option(url)
	return '[url href="%s" tooltip="%s" underline=hover][color=%s]%s[/color][/url]' % [
		destination, destination, to_bbcode_color(Colors.info), body,
	]


# ---------------------------------------------------------------------------
# Link and file markers
# ---------------------------------------------------------------------------
## Marker before a link label: a file link shows the same [FileIcon] glyph as the editor row that opens it,
## and text markers cover other file types, folders, web and mailto links. The composer
## [MarkdownHighlighter] paints `(file)` only, since a CodeEdit can draw text but not images.
static func get_link_prefix(path: String, standalone: bool = true) -> String:
	if not standalone:
		return StringUtils.EMPTY
	if HttpUtils.is_valid_http_url(path):
		return format_link_prefix(WEB_PREFIX, Colors.info)
	if path.to_lower().begins_with("mailto:"):
		return format_link_prefix(EMAIL_PREFIX, Colors.info)
	if not (path.is_absolute_path() or path.begins_with("res://") or path.begins_with("user://")):
		return StringUtils.EMPTY
	var category := FileColors.category_for_path(path)
	# A folder never takes an icon, and a file only when the set knows its type.
	if category != FileColors.Category.FOLDER:
		var stem := FileIcon.icon_stem(path)
		if stem != FileIcon.GENERIC_STEM:
			return format_link_icon(Icons.icon(stem))
	# Everything else keeps the emoji marker and the color of its category.
	var marker: String = CATEGORY_PREFIXES.get(category, FILE_PREFIX)
	return format_link_prefix(marker, FileColors.color_for_category(category))


## `[img]` sits on the baseline and keeps its own fill, so the icon prefix carries no `[color]`; the body
## size keeps the glyph level with the label's capitals, and the trailing space separates it from the text.
static func format_link_icon(icon_path: String) -> String:
	var size := Typography.body_large
	return StringUtils.format("[img={}x{}]{}[/img] ", size, size, icon_path)


## A text marker in its category color.
static func format_link_prefix(prefix: String, color: Color) -> String:
	return StringUtils.format("[color={}]{}[/color]", to_bbcode_color(color), prefix)


## Link/image dest: `[t](<url>)` unwraps; `[t](url "title")` / `[t](url 'title')` drops title.
## Shared with [MarkdownHighlighter.syntax_color_for_link_destination] when coloring `(destination)`.
static func parse_link_destination(raw: String) -> String:
	var dest := raw.strip_edges()
	if dest.begins_with("<"):
		var end := dest.find(">")
		if end != -1:
			return dest.substr(1, end - 1).strip_edges()
	var title_dq := dest.find(" \"")
	var title_sq := dest.find(" '")
	var cut := dest.length()
	if title_dq != -1:
		cut = title_dq
	if title_sq != -1 and title_sq < cut:
		cut = title_sq
	return dest.substr(0, cut).strip_edges()


# ---------------------------------------------------------------------------
# Protected replacement and BBCode utilities
# ---------------------------------------------------------------------------

## Remove presentation-only wrap hints and spacing from selected text and image tooltips.
static func strip_layout_spacing(text: String) -> String:
	return text.replace(NBSP, " ").replace(CELL_SEPARATOR, " ").replace(INLINE_CODE_MARGIN, "").replace(MEMBER_DOT, ".").replace(WORD_JOINER, "")


## Stash finished BBCode and leave a token that no inline regex will match.
static func protect(parts: Array[String], bbcode: String) -> String:
	var index := parts.size()
	parts.append(bbcode)
	return "%s%d%s" % [PROTECT_START, index, PROTECT_END]


## An outer span can contain earlier tokens. Restore it before expanding its children.
static func restore_protected(text: String, parts: Array[String]) -> String:
	for index in range(parts.size() - 1, -1, -1):
		text = text.replace("%s%d%s" % [PROTECT_START, index, PROTECT_END], parts[index])
	return text


static func regex_sub(text: String, regex: RegEx, replacement: InlineReplacement, parts: Array[String], result: MarkdownParseResult) -> String:
	if StringUtils.is_empty(text):
		return text
	var matches := regex.search_all(text)
	if matches.is_empty():
		return text
	var chunks: PackedStringArray = []
	var pos := 0
	for m in matches:
		chunks.append(text.substr(pos, m.get_start() - pos))
		chunks.append(replace_inline_match(m, replacement, parts, result))
		pos = m.get_end()
	chunks.append(text.substr(pos))
	return "".join(chunks)


## `#rrggbbaa` for a `[color]` / `[bgcolor]` / `[cell border]` argument. BBCode only takes
## strings, and the palette is read at conversion time, so the tags carry the value instead
## of a cached hex.
static func to_bbcode_color(color: Color) -> String:
	return "#" + color.to_html(true)


## `[` → `[lb]`, `]` → `[rb]`. Must go through [constant ESCAPE_SENTINEL]:
## `[hello]` → `[lb]hello]` → `[lb[rb]hello[rb]` if `]` is replaced second.
static func escape_bbcode_literals(text: String) -> String:
	if StringUtils.is_empty(text):
		return StringUtils.EMPTY
	return text.replace("[", ESCAPE_SENTINEL).replace("]", "[rb]").replace(ESCAPE_SENTINEL, "[lb]")


## A value for a quoted BBCode option (`[url href="…" tooltip="…"]`). Inside the quotes RichTextLabel
## keeps `[`, `]`, and spaces literal — only a `"` of its own would close the value early — so a path
## is passed through as written instead of BBCode-escaped, and the engine hands the meta back intact.
static func to_bbcode_option(text: String) -> String:
	return text.replace("\"", "'")
