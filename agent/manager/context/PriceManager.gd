class_name PriceManager
extends Object

## Estimates model usage cost and tracks each session's round and total usage through events.

## Approximate conversion only for providers with a single billing currency.
const CNY_PER_USD := 7.0

static func _static_init() -> void:
	AgentEvents.events.chat_entry_add.connect(on_chat_entry_add)
	AgentEvents.events.message_complete.connect(on_message_complete)
	AgentEvents.events.chat_entry_delete.connect(on_chat_entry_delete)
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Usage bookkeeping

## A user entry opens a round whose usage starts at zero.
static func on_chat_entry_add(session_id: int, entry: ChatEntry) -> void:
	if entry.kind != ChatEntry.KIND_USER:
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	session.round_usage = OpenAiUsage.new()
	pass


## Adds each main-agent request to the current round and the session total.
static func on_message_complete(session_id: int, usage: OpenAiUsage) -> void:
	if usage == null or not usage.has_data():
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	session.usage.copy_from(usage)
	session.round_usage.add(usage)
	session.total_usage.add(usage)
	pass


## Deleting from a user entry clears the session's usage totals.
static func on_chat_entry_delete(session_id: int, _entry_idx: int, delete_from_here: bool) -> void:
	if not delete_from_here:
		return
	var session := AgentSessionStore.load_session(session_id)
	if session == null:
		return
	session.usage = OpenAiUsage.new()
	session.round_usage = OpenAiUsage.new()
	session.total_usage = OpenAiUsage.new()
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Formatting

static func format_cost(model: String, usage: OpenAiUsage) -> String:
	var index := ModelSetting.find_profile_index(model)
	if index < 0:
		return ""
	var yuan := TranslationServer.get_locale().begins_with("zh")
	var cost := estimate(ModelSetting.config.profiles[index], usage, yuan, int(Time.get_unix_time_from_system()))
	if cost < 0.0:
		return ""
	return StringUtils.format("{}{}", "¥" if yuan else "$", "%.4f" % cost)


## Cost of every main-agent request in the current user round, at current rates.
static func format_round_cost(session: AgentSession) -> String:
	return format_cost(session.model, session.round_usage)


## Cost of every main-agent request the session accumulated.
static func format_total_cost(session: AgentSession) -> String:
	return format_cost(session.model, session.total_usage)


## Standard rates per million tokens. Missing cache data is estimated at the regular input rate.
static func estimate(profile: ModelSetting.ApiModelProfile, usage: OpenAiUsage, yuan: bool, now: int) -> float:
	if usage.prompt_tokens <= 0:
		return -1.0
	var model := profile.model.to_lower()
	var host := HttpUtils.get_host_from_url(profile.api_url)
	var cny := -1.0
	match host:
		"api.deepseek.com":
			return deepseek(model, usage, yuan, now)
		"api.openai.com":
			if model == "gpt-5":
				return gpt_5(usage) * (CNY_PER_USD if yuan else 1.0)
		"generativelanguage.googleapis.com":
			if model == "gemini-2.5-flash":
				return gemini_flash(usage) * (CNY_PER_USD if yuan else 1.0)
		"dashscope.aliyuncs.com":
			cny = qwen(model, usage)
		"api.moonshot.cn", "api.moonshot.ai", "api.kimi.com":
			cny = kimi(model, usage)
		"open.bigmodel.cn":
			cny = glm(model, usage)
		"api.z.ai":
			var usd := zai(model, usage)
			return usd * CNY_PER_USD if yuan and usd >= 0 else usd
		"api.minimaxi.com", "api.minimax.chat", "api.minimax.io":
			if model == "deepseek-flash" and host == "api.minimaxi.com":
				return deepseek(model, usage, yuan, now)
			cny = minimax(model, usage)
		"ark.cn-beijing.volces.com":
			cny = doubao(model, usage)
		"api.hunyuan.cloud.tencent.com", "api.hunyuan.tencent.com":
			match model:
				"hunyuan-turbos": cny = tokens(usage, 0.8, 0.8, 2.0)
				"hunyuan-t1": cny = tokens(usage, 1, 1, 4)
		"qianfan.baidubce.com":
			match model:
				"ernie-4.5-turbo-128k": cny = tokens(usage, 0.8, 0.8, 3.2)
				"ernie-4.5-turbo-vl": cny = tokens(usage, 3, 3, 9)
				"ernie-4.5-vl-28b-a3b": cny = tokens(usage, 1, 1, 10)
	return cny if yuan or cny < 0 else cny / CNY_PER_USD


static func tokens(usage: OpenAiUsage, cached: float, input_rate: float, output_rate: float) -> float:
	var hits := clampi(usage.prompt_cache_hit_tokens, 0, usage.prompt_tokens)
	var misses := usage.prompt_tokens - hits
	return (hits * cached + misses * input_rate + usage.completion_tokens * output_rate) / 1_000_000.0


# ----------------------------------------------------------------------------------------------------------------------
# DeepSeek — https://api-docs.deepseek.com/quick_start/pricing/

static func deepseek(model: String, usage: OpenAiUsage, yuan: bool, now: int) -> float:
	var cost: float
	match model:
		"deepseek-flash", "deepseek-v4-flash", "deepseek-v4-flash-vision-exp":
			cost = tokens(usage, 0.04, 2.0, 8.0) if yuan else tokens(usage, 0.006, 0.30, 1.20)
		"deepseek-v4-pro":
			cost = tokens(usage, 0.30, 9.0, 27.0) if yuan else tokens(usage, 0.044, 1.32, 3.96)
		_:
			return -1.0
	var time := Time.get_datetime_dict_from_unix_time(now + 8 * 3600)
	var weekday: bool = time.weekday != Time.WEEKDAY_SATURDAY and time.weekday != Time.WEEKDAY_SUNDAY
	var peak: bool = weekday and (time.hour in [9, 10, 11, 14, 15, 16, 17])
	return cost if peak else cost * 0.5


# ----------------------------------------------------------------------------------------------------------------------
# OpenAI — https://developers.openai.com/api/docs/models/gpt-5

static func gpt_5(usage: OpenAiUsage) -> float:
	return tokens(usage, 0.125, 1.25, 10.0)


# ----------------------------------------------------------------------------------------------------------------------
# Google — https://ai.google.dev/gemini-api/docs/pricing

static func gemini_flash(usage: OpenAiUsage) -> float:
	return tokens(usage, 0.03, 0.30, 2.50)


# ----------------------------------------------------------------------------------------------------------------------
# Qwen Plus — mainland China, non-thinking rates. https://help.aliyun.com/zh/model-studio/qwen-plus

static func qwen(model: String, usage: OpenAiUsage) -> float:
	if model == "qwen-max":
		return tokens(usage, 0.48, 2.4, 9.6)
	if model == "qwen3.8-flash":
		return tokens(usage, 0.1, 0.8, 2.7)
	if model == "qwen-flash":
		if usage.prompt_tokens <= 128 * 1024:
			return tokens(usage, 0.03, 0.15, 1.5)
		if usage.prompt_tokens <= 256 * 1024:
			return tokens(usage, 0.12, 0.6, 6)
		return tokens(usage, 0.24, 1.2, 12)
	if model != "qwen-plus":
		return -1.0
	if usage.prompt_tokens <= 128 * 1024:
		return tokens(usage, 0.16, 0.8, 2.0)
	if usage.prompt_tokens <= 256 * 1024:
		return tokens(usage, 0.48, 2.4, 20.0)
	return tokens(usage, 0.96, 4.8, 48.0)


# ----------------------------------------------------------------------------------------------------------------------
# Kimi — https://platform.kimi.com/docs/pricing/chat

static func kimi(model: String, usage: OpenAiUsage) -> float:
	match model:
		"kimi-k3.2-flash": return tokens(usage, 0.04, 2, 8)
		"kimi-k3.1-pro": return tokens(usage, 1.3, 13, 68)
		"kimi-k3.1-pro-highspeed": return tokens(usage, 1.3, 26, 136)
		"kimi-k3": return tokens(usage, 2, 20, 100)
		"kimi-k2.7-code": return tokens(usage, 1.3, 6.5, 27)
		"kimi-k2.7-code-highspeed": return tokens(usage, 2.6, 13, 54)
		"kimi-k2.6": return tokens(usage, 1.1, 6.5, 27)
		"kimi-k2.5": return tokens(usage, 0.7, 4, 21)
		"kimi-k2-0711-preview", "kimi-k2-0905-preview", "kimi-k2-thinking": return tokens(usage, 0.8, 4, 16)
		"moonshot-v1-8k", "moonshot-v1-8k-vision-preview": return tokens(usage, 2, 2, 10)
		"moonshot-v1-32k", "moonshot-v1-32k-vision-preview": return tokens(usage, 5, 5, 20)
		"moonshot-v1-128k", "moonshot-v1-128k-vision-preview": return tokens(usage, 10, 10, 30)
	return -1.0


# ----------------------------------------------------------------------------------------------------------------------
# Zhipu — https://docs.bigmodel.cn/cn/guide/start/pricing

static func glm(model: String, usage: OpenAiUsage) -> float:
	var short_input := usage.prompt_tokens < 32 * 1024
	match model:
		"glm-5.4", "glm-5.3", "glm-5.2": return tokens(usage, 2, 8, 28)
		"glm-5.3-flash": return tokens(usage, 0.23, 0.8, 2.8)
		"glm-5.3-flashx", "glm-5.3-flashx-legal": return tokens(usage, 0.57, 2, 7)
		"glm-5.1": return tokens(usage, 1.3, 6, 24) if short_input else tokens(usage, 2, 8, 28)
		"glm-5-turbo", "glm-5v-turbo": return tokens(usage, 1.2, 5, 22) if short_input else tokens(usage, 1.8, 7, 26)
		"glm-5": return tokens(usage, 1, 4, 18) if short_input else tokens(usage, 1.5, 6, 22)
		"glm-4.7":
			if not short_input:
				return tokens(usage, 0.8, 4, 16)
			return tokens(usage, 0.4, 2, 8) if usage.completion_tokens < 200 else tokens(usage, 0.6, 3, 14)
		"glm-4.5-air":
			return tokens(usage, 0.16, 0.8, 2 if usage.completion_tokens < 200 else 6) if short_input else tokens(usage, 0.24, 1.2, 8)
		"glm-4.7-flashx": return tokens(usage, 0.1, 0.5, 3)
		"glm-4.6v": return tokens(usage, 0.2, 1, 3) if short_input else tokens(usage, 0.4, 2, 6)
		"glm-4.6v-flashx": return tokens(usage, 0.03, 0.15, 1.5) if short_input else tokens(usage, 0.03, 0.3, 3)
		"glm-4.5v": return tokens(usage, 0.4, 2, 6) if short_input else tokens(usage, 0.8, 4, 12)
		"glm-4.7-flash", "glm-4.6v-flash", "glm-4-flash", "glm-4-flash-250414", "glm-z1-flash", "glm-4v-flash": return 0.0
		"glm-4-plus": return tokens(usage, 2.5, 5, 5)
		"glm-4-air", "glm-4-air-250414": return tokens(usage, 0.25, 0.5, 0.5)
		"glm-4-airx": return tokens(usage, 10, 10, 10)
		"glm-4-long": return tokens(usage, 0.5, 1, 1)
		"glm-4-assistant", "glm-z1-airx": return tokens(usage, 5, 5, 5)
		"glm-z1-air": return tokens(usage, 0.5, 0.5, 0.5)
		"glm-z1-flashx": return tokens(usage, 0.1, 0.1, 0.1)
		"glm-4-flashx-250414": return tokens(usage, 0.05, 0.1, 0.1)
		"glm-ocr": return tokens(usage, 0.2, 0.2, 0.2)
		"glm-4v-plus-0111": return tokens(usage, 4, 4, 4)
	return -1.0


# ----------------------------------------------------------------------------------------------------------------------
# Z.AI — https://docs.z.ai/guides/overview/pricing (USD)

static func zai(model: String, usage: OpenAiUsage) -> float:
	match model:
		"glm-5.4", "glm-5.3", "glm-5.2", "glm-5.1": return tokens(usage, 0.26, 1.4, 4.4)
		"glm-5.3-flash": return tokens(usage, 0.03, 0.15, 0.5)
		"glm-5.3-flashx", "glm-5.3-flashx-legal": return tokens(usage, 0.075, 0.37, 1.25)
		"glm-5": return tokens(usage, 0.2, 1, 3.2)
		"glm-4.7", "glm-4.6": return tokens(usage, 0.11, 0.6, 2.2)
	return -1.0


# ----------------------------------------------------------------------------------------------------------------------
# MiniMax — https://platform.minimaxi.com/docs/guides/pricing-paygo

static func minimax(model: String, usage: OpenAiUsage) -> float:
	match model:
		"minimax-m4", "minimax-internal-model": return tokens(usage, 0.3, 5, 20)
		"minimax-m4-highspeed": return tokens(usage, 0.6, 10, 40)
		"minimax-m3.1-flash": return tokens(usage, 0.1, 1, 4)
		"minimax-m3": return tokens(usage, 0.42, 2.1, 8.4) if usage.prompt_tokens <= 512 * 1024 else tokens(usage, 0.84, 4.2, 16.8)
		"minimax-m2.7-highspeed": return tokens(usage, 0.42, 4.2, 16.8)
		"minimax-m2.7": return tokens(usage, 0.42, 2.1, 8.4)
		"minimax-m2.5": return tokens(usage, 0.21, 2.1, 8.4)
	return -1.0


# ----------------------------------------------------------------------------------------------------------------------
# Doubao — https://docs.volcengine.com/docs/ark/model-pricing

static func doubao(model: String, usage: OpenAiUsage) -> float:
	var suffix := model.get_slice("-", model.count("-"))
	if suffix.length() == 6 and suffix.is_valid_int():
		model = model.trim_suffix("-" + suffix)
	var short_input := usage.prompt_tokens <= 32 * 1024
	var medium_input := usage.prompt_tokens <= 128 * 1024
	match model:
		"doubao-seed-evolving", "doubao-seed-2-1-pro", "doubao-seed-2.1-pro": return tokens(usage, 1.2, 6, 30)
		"doubao-seed-2-1-lite", "doubao-seed-2.1-lite": return tokens(usage, 0.16, 0.8, 2.7)
		"doubao-seed-2-1-turbo", "doubao-seed-2.1-turbo": return tokens(usage, 0.6, 3, 15)
		"doubao-seed-2-0-pro", "doubao-seed-2.0-pro":
			var scale := 1.0 if short_input else (1.5 if medium_input else 3.0)
			return tokens(usage, 0.64, 3.2, 16) * scale
		"doubao-seed-2-0-lite", "doubao-seed-2.0-lite":
			return tokens(usage, 0.12, 0.6, 3.6) * (1 if short_input else (2 if medium_input else 4))
		"doubao-seed-2-0-mini", "doubao-seed-2.0-mini":
			return tokens(usage, 0.04, 0.2, 2) * (1 if short_input else (2 if medium_input else 4))
		"doubao-seed-1-8", "doubao-seed-1.8":
			if short_input:
				return tokens(usage, 0.16, 0.8, 2 if usage.completion_tokens <= 200 else 8)
			return tokens(usage, 0.16, 1.2, 16) if medium_input else tokens(usage, 0.16, 2.4, 24)
	return -1.0
