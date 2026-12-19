class_name ChatInputCompletionProvider
extends RefCounted

## One trigger of the composer completion list — `/skill` today, `@file` — and the shared contract
## [ChatInputCompletion] needs from it.
##
## A provider owns three facts and nothing else: whether the caret sits in its token, which
## [CompletionRow]s the list may show for that token, and which columns of the caret line an accepted
## row replaces. [ChatInputCompletion] maps those rows for [CodeEdit] and performs the replacement.
## The token rules themselves — where a trigger opens a token and where a token ends — are shared here,
## because `@path` and `/skill` are scanned the same way and only differ in their trigger character.

## Characters that end a trigger token. ASCII `:` stays out so a `@C:/...` drive letter survives;
## whitespace is handled by code point and every bracket, quote and CJK punctuation closes the token.
## U+3000 is the ideographic blank a Chinese IME inserts where a Latin blank would be.
const TOKEN_BREAKS := ",;!?()[]{}<>\"'，。；：！？、（）【】「」《》“”‘’　"

var input_field: CodeEdit


## One completion list row: popup label, insert payload, and the [CodeEdit] option fields.
class CompletionRow extends RefCounted:
	var display_text: String = ""
	var insert_text: String = ""
	var kind: int = CodeEdit.KIND_PLAIN_TEXT
	var font_color: Color = Colors.primary_text

	func _init(row_display_text: String = "", row_insert_text: String = "") -> void:
		display_text = row_display_text
		insert_text = row_insert_text
		pass


## Column where [param trigger] of the token under the caret sits in [param prefix], or -1 when the
## caret is not in one. The token must be one unbroken run for the caret (`@agent/views`,
## `/audio-trim`), and its trigger either opens that run or follows a CJK character — Chinese is
## typed without a blank before a reference, so `请看@agent/` and `看下/audio` still count. An ASCII
## word keeps its trigger for itself, so `mail@example.com` and `agent/views` stay text.
static func trigger_start(prefix: String, trigger: String) -> int:
	var start: int = prefix.length()
	while start > 0 and not is_token_break(prefix.unicode_at(start - 1)):
		start -= 1
	var token := prefix.substr(start)
	var trigger_at := token.rfind(trigger)
	if trigger_at < 0:
		return -1
	if trigger_at > 0 and token.unicode_at(trigger_at - 1) < 128:
		return -1
	return start + trigger_at


## Column after the last character of the token under the caret, so a caret parked in the middle of
## `@agent|/ui` or `/git|more` still leaves a single clean token behind.
static func token_end(line: String, caret_column: int) -> int:
	var end: int = caret_column
	while end < line.length() and not is_token_break(line.unicode_at(end)):
		end += 1
	return end


static func is_token_break(code: int) -> bool:
	if code <= 32:
		return true
	return TOKEN_BREAKS.contains(String.chr(code))


## Caret line text up to the caret.
func caret_prefix() -> String:
	return input_field.get_line(input_field.get_caret_line()).substr(0, input_field.get_caret_column())


## Caret-line column span of the token [param trigger] opened: `x` is the trigger column, `y` the
## column after the token's last character. `Vector2i(-1, -1)` when the caret is not in one.
func trigger_span(trigger: String) -> Vector2i:
	var line: String = input_field.get_line(input_field.get_caret_line())
	var caret_column: int = input_field.get_caret_column()
	var start: int = trigger_start(line.substr(0, caret_column), trigger)
	if start < 0:
		return Vector2i(-1, -1)
	return Vector2i(start, token_end(line, caret_column))


## True while the caret sits inside this provider's token, i.e. while the list may show at all.
func is_active() -> bool:
	return false


## Rows for the current token in display order.
func build_options() -> Array[CompletionRow]:
	return []


## Caret-line column span the accepted row replaces: `x` is the first token column, `y` the column
## right after its last character. `Vector2i(-1, -1)` means the token is gone.
func token_span() -> Vector2i:
	return Vector2i(-1, -1)
