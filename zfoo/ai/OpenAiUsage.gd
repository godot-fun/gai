class_name OpenAiUsage
extends RefCounted

## Token counts from an OpenAI-compatible `usage` response block.

var prompt_tokens: int = 0
var completion_tokens: int = 0
var total_tokens: int = 0
var prompt_tokens_details: Dictionary = {}
## DeepSeek reports both counts. Zero is a valid count, -1 means unreported.
var prompt_cache_hit_tokens: int = -1
var prompt_cache_miss_tokens: int = -1


func has_cache_usage() -> bool:
	return prompt_tokens > 0 and prompt_cache_hit_tokens >= 0 and prompt_cache_miss_tokens >= 0


func get_cache_hit_rate() -> float:
	# Aggregates may include requests that reported no cache breakdown.
	var known := prompt_cache_hit_tokens + prompt_cache_miss_tokens
	return float(prompt_cache_hit_tokens) / known if has_cache_usage() and known > 0 else -1.0


func add(other: OpenAiUsage) -> void:
	prompt_tokens += other.prompt_tokens
	completion_tokens += other.completion_tokens
	total_tokens += other.total_tokens if other.total_tokens > 0 else other.prompt_tokens + other.completion_tokens
	if other.has_cache_usage():
		prompt_cache_hit_tokens = maxi(0, prompt_cache_hit_tokens) + other.prompt_cache_hit_tokens
		prompt_cache_miss_tokens = maxi(0, prompt_cache_miss_tokens) + other.prompt_cache_miss_tokens
	pass


func has_data() -> bool:
	return prompt_tokens > 0 or completion_tokens > 0 or total_tokens > 0


func copy_from(other: OpenAiUsage) -> void:
	prompt_tokens = other.prompt_tokens
	completion_tokens = other.completion_tokens
	total_tokens = other.total_tokens
	prompt_tokens_details = other.prompt_tokens_details.duplicate()
	prompt_cache_hit_tokens = other.prompt_cache_hit_tokens
	prompt_cache_miss_tokens = other.prompt_cache_miss_tokens
	pass
