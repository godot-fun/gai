class_name LocalTokenizer
extends Object

## Offline, dependency-free stand-in for the llama-server `/tokenize` endpoint.
## Used by visual effects that must never wait for a cold model start (or for a machine
## without the gguf dependencies). Splits on visible word boundaries only: CJK per
## character, latin/digit runs kept as whole words, punctuation alone.

## Qwen vocabulary size; IDs stay inside it so downstream id-based colors and
## embedding positions look the same as real model tokens.
const VOCAB_SIZE: int = 151936
const MAX_TOKENS: int = 128
## SentencePiece word-boundary marker after whitespace; [method TransformerTokenNode.display_piece] renders it as a space.
const SPACE_MARKER: String = "▁"
const NEWLINE: String = "\n"


## Splits text into lexical pieces: CJK ideographs per character, latin/digit
## word runs kept whole, punctuation per character, and optional whitespace.
## Whitespace is returned one codepoint at a time when included.
static func split(text: String, include_whitespace: bool = false) -> PackedStringArray:
	var pieces := PackedStringArray()
	var index := 0
	while index < text.length():
		var codepoint := text.unicode_at(index)
		var character := text.substr(index, 1)
		if character.strip_edges().is_empty():
			if include_whitespace:
				pieces.append(character)
			index += 1
			continue
		if is_cjk_ideograph(codepoint):
			pieces.append(character)
			index += 1
			continue
		if is_word_char(codepoint):
			var end := index + 1
			while end < text.length() and is_word_char(text.unicode_at(end)):
				end += 1
			pieces.append(text.substr(index, end - index))
			index = end
			continue
		pieces.append(character)
		index += 1
	return pieces


## Splits text into pieces with deterministic IDs. Consecutive whitespace collapses into one marker.
static func tokenize(text: String) -> Array[LlamaHelper.Token]:
	var tokens: Array[LlamaHelper.Token] = []
	var source := text.replace("\r\n", NEWLINE).replace("\r", NEWLINE)
	var pending_space := false
	for piece in split(source, true):
		if tokens.size() >= MAX_TOKENS:
			break
		if piece == NEWLINE:
			append_token(tokens, NEWLINE)
			pending_space = false
			continue
		if piece.strip_edges().is_empty():
			pending_space = true
			continue
		append_token(tokens, (SPACE_MARKER if pending_space else "") + piece)
		pending_space = false
	return tokens


## Rebuilds the source text from pieces; the inverse of [method tokenize] for single-space input.
static func restore_text(tokens: Array[LlamaHelper.Token]) -> String:
	var builder := StringBuilder.new()
	for token in tokens:
		builder.append(token.piece.replace(SPACE_MARKER, " "))
	return builder.build_string()


## FNV-1a over the UTF-8 bytes so a piece keeps one ID across runs, effects, and OS builds.
static func stable_token_id(piece: String) -> int:
	var value := 2166136261
	for byte in piece.to_utf8_buffer():
		value = (value ^ byte) * 16777619 & 0xFFFFFFFF
	return int(value % VOCAB_SIZE)


static func is_cjk_ideograph(codepoint: int) -> bool:
	return (codepoint >= 0x3400 and codepoint <= 0x4DBF) \
		or (codepoint >= 0x4E00 and codepoint <= 0x9FFF) \
		or (codepoint >= 0xF900 and codepoint <= 0xFAFF) \
		or (codepoint >= 0x20000 and codepoint <= 0x2EBEF) \
		or (codepoint >= 0x30000 and codepoint <= 0x323AF)


static func is_word_char(codepoint: int) -> bool:
	if codepoint >= 48 and codepoint <= 57:
		return true
	if codepoint >= 65 and codepoint <= 90:
		return true
	if codepoint >= 97 and codepoint <= 122:
		return true
	# Keep common word-internal marks and accented latin glued to their run.
	return codepoint == 39 or codepoint == 45 or codepoint == 95 or (codepoint >= 0xC0 and codepoint <= 0x24F)


static func append_token(tokens: Array[LlamaHelper.Token], piece: String) -> void:
	tokens.append(LlamaHelper.Token.new(stable_token_id(piece), piece))
	pass
