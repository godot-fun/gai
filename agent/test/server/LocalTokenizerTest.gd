extends Node


func splits_cjk_latin_and_punctuation_test() -> void:
	var tokens := LocalTokenizer.tokenize("你好 transformer，ok!")
	var pieces: Array[String] = []
	for token in tokens:
		pieces.append(token.piece)
	# CJK per character, latin words stay whole (split on spaces only), punctuation alone.
	assert(pieces == ["你", "好", "▁transformer", "，", "ok", "!"])
	pass


func split_returns_plain_pieces_test() -> void:
	assert(LocalTokenizer.split("你好 transformer，ok!") == PackedStringArray(["你", "好", "transformer", "，", "ok", "!"]))
	assert(LocalTokenizer.split("don't stop-believing 2026") == PackedStringArray(["don't", "stop-believing", "2026"]))
	assert(LocalTokenizer.split(" a\n中", true) == PackedStringArray([" ", "a", "\n", "中"]))
	assert(LocalTokenizer.split("   ").is_empty())
	pass


func character_classification_test() -> void:
	assert(LocalTokenizer.is_cjk_ideograph("中".unicode_at(0)))
	assert(not LocalTokenizer.is_cjk_ideograph("A".unicode_at(0)))
	assert(LocalTokenizer.is_word_char("A".unicode_at(0)))
	assert(LocalTokenizer.is_word_char("-".unicode_at(0)))
	assert(not LocalTokenizer.is_word_char("，".unicode_at(0)))
	pass


func round_trips_text_test() -> void:
	var text := "Hello 世界! 我们来切分 tokens。"
	assert(LocalTokenizer.restore_text(LocalTokenizer.tokenize(text)) == text)
	pass


func ids_are_stable_per_piece_test() -> void:
	var tokens := LocalTokenizer.tokenize("ok,ok")
	assert(tokens.size() == 3)
	assert(tokens[0].piece == tokens[2].piece)
	assert(tokens[0].id == tokens[2].id)
	assert(tokens[0].id != LocalTokenizer.stable_token_id("other"))
	assert(tokens[0].id >= 0 and tokens[0].id < LocalTokenizer.VOCAB_SIZE)
	pass


func caps_long_input_test() -> void:
	var text := ""
	for index in LocalTokenizer.MAX_TOKENS * 4:
		text += "字"
	assert(LocalTokenizer.tokenize(text).size() == LocalTokenizer.MAX_TOKENS)
	assert(LocalTokenizer.tokenize("   \n\t ").size() == 1)
	assert(LocalTokenizer.tokenize("").is_empty())
	pass


func keeps_words_whole_test() -> void:
	var tokens := LocalTokenizer.tokenize("tokenization reproducibility internationalization")
	var pieces: Array[String] = []
	for token in tokens:
		pieces.append(token.piece)
	assert(pieces == ["tokenization", "▁reproducibility", "▁internationalization"])
	# Word-internal marks stay glued to the word instead of producing their own pieces.
	assert(LocalTokenizer.tokenize("don't stop-believing 2026").size() == 3)
	pass
