static func deepseek_request_cost_test() -> void:
	var peak := Time.get_unix_time_from_datetime_string("2026-12-23T02:00:00")
	var profile := ModelSetting.ApiModelProfile.new()
	profile.api_url = ModelSetting.DEFAULT_API_URL
	profile.model = "deepseek-flash"
	var usage := OpenAiUsage.new()
	usage.prompt_tokens = 10000
	usage.completion_tokens = 500

	usage.prompt_cache_hit_tokens = 9000
	usage.prompt_cache_miss_tokens = 1000
	assert(is_equal_approx(PriceManager.estimate(profile, usage, true, peak), 0.00636))
	assert(is_equal_approx(PriceManager.estimate(profile, usage, false, peak), 0.000954))
	assert(is_equal_approx(PriceManager.estimate(profile, usage, true, peak + 3 * 3600), 0.00318))
	profile.model = "deepseek-v4-pro"
	assert(is_equal_approx(PriceManager.estimate(profile, usage, true, peak), 0.0252))
	profile.api_url = "https://example.com/chat/completions"
	assert(PriceManager.estimate(profile, usage, true, peak) < 0)
	pass


static func provider_prices_test() -> void:
	var usage := OpenAiUsage.new()
	usage.prompt_tokens = 10000
	var profile := ModelSetting.ApiModelProfile.new("gpt-5", "https://api.openai.com/v1/chat/completions")
	assert(is_equal_approx(PriceManager.estimate(profile, usage, false, 0), 0.0125))
	assert(is_equal_approx(PriceManager.estimate(profile, usage, true, 0), 0.0875))
	profile = ModelSetting.ApiModelProfile.new("gemini-2.5-flash", "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions")
	assert(is_equal_approx(PriceManager.estimate(profile, usage, false, 0), 0.003))
	profile = ModelSetting.ApiModelProfile.new("qwen-plus", "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions")
	assert(is_equal_approx(PriceManager.estimate(profile, usage, true, 0), 0.008))
	pass


static func null_message_usage_test() -> void:
	PriceManager.on_message_complete(0, null)
	pass


static func domestic_prices_test() -> void:
	var usage := OpenAiUsage.new()
	usage.prompt_tokens = 10000
	usage.prompt_cache_hit_tokens = 8000
	usage.completion_tokens = 1000
	var cases := [
		["api.moonshot.cn", "kimi-k2.6", 0.0488],
		["api.moonshot.cn", "kimi-k3", 0.156],
		["open.bigmodel.cn", "GLM-5", 0.034],
		["open.bigmodel.cn", "glm-4.7-flash", 0.0],
		["api.z.ai", "glm-5", 0.0476],
		["api.minimaxi.com", "MiniMax-M4", 0.0324],
		["ark.cn-beijing.volces.com", "doubao-seed-1-8-251228", 0.01088],
		["dashscope.aliyuncs.com", "qwen-max", 0.01824],
		["dashscope.aliyuncs.com", "qwen3.8-flash", 0.0051],
		["api.hunyuan.cloud.tencent.com", "hunyuan-turbos", 0.01],
		["qianfan.baidubce.com", "ernie-4.5-turbo-128k", 0.0112],
	]
	for item: Array in cases:
		var profile := ModelSetting.ApiModelProfile.new(item[1], "https://%s/v1/chat/completions" % item[0])
		assert(is_equal_approx(PriceManager.estimate(profile, usage, true, 0), item[2]), item[1])
		assert(is_equal_approx(PriceManager.estimate(profile, usage, false, 0), item[2] / PriceManager.CNY_PER_USD), item[1])
	var glm := ModelSetting.ApiModelProfile.new("glm-5", "https://open.bigmodel.cn/api/paas/v4/chat/completions")
	usage.prompt_tokens = 32768
	assert(is_equal_approx(PriceManager.estimate(glm, usage, true, 0), 0.182608))
	pass
