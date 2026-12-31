extends RefCounted


static func config_deserialization_test() -> void:
	var stored := ModelSetting.ApiConfig.new()
	stored.profiles.append(ModelSetting.ApiModelProfile.new("model-a", "https://a.example.com/chat", "token-a"))
	stored.profiles.append(ModelSetting.ApiModelProfile.new("model-b", "https://b.example.com/chat", "token-b"))
	stored.active_model = "model-b"
	stored.reasoning_effort = "max"
	var loaded: ModelSetting.ApiConfig = JsonUtils.json_to_object(JsonUtils.object_to_json(stored), ModelSetting.ApiConfig)
	assert(loaded != null)
	assert(loaded.profiles.size() == 2)
	assert(loaded.active_model == "model-b")
	assert(loaded.reasoning_effort == "max")
	assert(loaded.profiles[1].api_token == "token-b")
	pass


static func default_config_has_default_model_test() -> void:
	var created := ModelSetting.create_default_config()
	assert(not created.profiles.is_empty())
	assert(created.profiles[0].model == ModelSetting.DEFAULT_MODEL)
	assert(created.profiles[0].api_url == ModelSetting.DEFAULT_API_URL)
	assert(created.active_model == ModelSetting.DEFAULT_MODEL)
	assert(created.reasoning_effort == ModelSetting.DEFAULT_REASONING_EFFORT)
	pass


static func default_config_imports_environment_profiles_test() -> void:
	var previous_token := OS.get_environment("DASHSCOPE_API_KEY")
	OS.set_environment("DASHSCOPE_API_KEY", "dashscope-test-token")
	var created := ModelSetting.create_default_config()
	if previous_token.is_empty():
		OS.unset_environment("DASHSCOPE_API_KEY")
	else:
		OS.set_environment("DASHSCOPE_API_KEY", previous_token)
	var qwen_profile: ModelSetting.ApiModelProfile = null
	for profile in created.profiles:
		if profile.model == "qwen-plus":
			qwen_profile = profile
			break
	assert(qwen_profile != null)
	assert(qwen_profile.api_token == "dashscope-test-token")
	pass


static func should_use_proxy_test() -> void:
	var direct_hosts := [
		"api.deepseek.com", "API.DEEPSEEK.COM", "deepseek.com", "regional.api.deepseek.com",
		"dashscope.aliyuncs.com", "dashscope-intl.aliyuncs.com",
		"qianwenaiapi.com", "cn-beijing.maas.qianwenaiapi.com",
		"api.moonshot.cn", "api.kimi.com", "open.bigmodel.cn", "api.minimaxi.com",
		"ark.cn-beijing.volces.com", "doubao.com",
		"api.hunyuan.cloud.tencent.com", "tokenhub.tencentmaas.com",
		"qianfan.baidubce.com", "api.siliconflow.cn",
	]
	for host in direct_hosts:
		var url := "https://%s/v1/chat/completions" % host
		assert(not ModelSetting.should_use_proxy(url, true), host)
		assert(ModelSetting.should_use_proxy(url, false), host)
	assert(ModelSetting.should_use_proxy("https://other.aliyuncs.com/v1/chat/completions", true))
	assert(ModelSetting.should_use_proxy("https://other.cn-beijing.volces.com/v1/chat/completions", true))
	assert(ModelSetting.should_use_proxy("https://openrouter.ai/v1/doubao?model=hunyuan", true))
	assert(ModelSetting.should_use_proxy("https://openrouter.ai/deepseek?model=dashscope", true))
	pass


static func move_profile_test() -> void:
	var profiles: Array[ModelSetting.ApiModelProfile] = []
	profiles.append(ModelSetting.ApiModelProfile.new("a", "https://a.example.com/chat", "token"))
	profiles.append(ModelSetting.ApiModelProfile.new("b", "https://b.example.com/chat", "token"))
	profiles.append(ModelSetting.ApiModelProfile.new("c", "https://c.example.com/chat", "token"))
	assert(ModelSetting.move_profile(profiles, "b", 1))
	assert(profiles[0].model == "a")
	assert(profiles[1].model == "c")
	assert(profiles[2].model == "b")
	assert(ModelSetting.move_profile(profiles, "c", -1))
	assert(profiles[0].model == "c")
	assert(profiles[1].model == "a")
	assert(profiles[2].model == "b")
	assert(not ModelSetting.move_profile(profiles, "c", -1))
	assert(not ModelSetting.move_profile(profiles, "b", 1))
	assert(not ModelSetting.move_profile(profiles, "missing", 1))
	pass


static func profile_context_window_round_trip_test() -> void:
	var stored := ModelSetting.ApiModelProfile.new("model-a", "https://a.example.com/chat", "token-a", 128_000)
	var loaded: ModelSetting.ApiModelProfile = JsonUtils.json_to_object(JsonUtils.object_to_json(stored), ModelSetting.ApiModelProfile)
	assert(loaded != null)
	assert(loaded.context_window == 128_000)
	assert(ModelSetting.profile_context_window(loaded) == 128_000)
	# A profile without its own window falls back to the default.
	var no_window := ModelSetting.ApiModelProfile.new("model-b", "https://b.example.com/chat", "token-b")
	assert(ModelSetting.profile_context_window(no_window) == ModelSetting.DEFAULT_CONTEXT_WINDOW)
	pass


static func api_reasoning_effort_maps_goal_to_high_test() -> void:
	assert(ModelSetting.get_api_reasoning_effort(ModelSetting.REASONING_EFFORT_GOAL) == ModelSetting.REASONING_EFFORT_HIGH)
	assert(ModelSetting.get_api_reasoning_effort(ModelSetting.REASONING_EFFORT_LOW) == ModelSetting.REASONING_EFFORT_LOW)
	assert(ModelSetting.get_api_reasoning_effort(ModelSetting.REASONING_EFFORT_HIGH) == ModelSetting.REASONING_EFFORT_HIGH)
	assert(ModelSetting.get_api_reasoning_effort(ModelSetting.REASONING_EFFORT_MAX) == ModelSetting.REASONING_EFFORT_MAX)
	pass


static func update_model_test() -> void:
	var original := ModelSetting.config
	var stored := ModelSetting.ApiConfig.new()
	stored.profiles.append(ModelSetting.ApiModelProfile.new("model-a", "https://a.example.com/chat", "token-a", 128_000))
	stored.profiles.append(ModelSetting.ApiModelProfile.new("model-b", "https://b.example.com/chat", "token-b", 256_000))
	stored.active_model = "model-a"
	ModelSetting.config = stored
	var updated_fields := ModelSetting.update_model("model-a", "model-a", "https://a2.example.com/chat", "token-a2", 64_000)
	var updated_url := stored.profiles[0].api_url
	var updated_token := stored.profiles[0].api_token
	var updated_window := stored.profiles[0].context_window
	var active_after_fields := stored.active_model
	var renamed := ModelSetting.update_model("model-a", "model-c", "https://c.example.com/chat", "token-c", 32_000)
	var renamed_model := stored.profiles[0].model
	var active_after_rename := stored.active_model
	var kept_other := stored.profiles[1].model
	var duplicate_rejected := not ModelSetting.update_model("model-c", "model-b", "https://c.example.com/chat", "token-c", 32_000)
	var model_after_duplicate := stored.profiles[0].model
	var missing_rejected := not ModelSetting.update_model("missing", "model-d", "https://d.example.com/chat", "token-d")
	var invalid_rejected := not ModelSetting.update_model("model-c", "model-c", "not-a-url", "token-c")
	var url_after_invalid := stored.profiles[0].api_url
	ModelSetting.config = original
	ModelSetting.save_config()
	assert(updated_fields)
	assert(updated_url == "https://a2.example.com/chat")
	assert(updated_token == "token-a2")
	assert(updated_window == 64_000)
	assert(active_after_fields == "model-a")
	assert(renamed)
	assert(renamed_model == "model-c")
	assert(active_after_rename == "model-c")
	assert(kept_other == "model-b")
	assert(duplicate_rejected)
	assert(model_after_duplicate == "model-c")
	assert(missing_rejected)
	assert(invalid_rejected)
	assert(url_after_invalid == "https://c.example.com/chat")
	pass


static func context_window_text_test() -> void:
	assert(ModelSetting.context_window_text(32_000) == "32K")
	assert(ModelSetting.context_window_text(256_000) == "256K")
	assert(ModelSetting.context_window_text(1_000_000) == "1M")
	# A window outside the shared thousands keeps its raw token count.
	assert(ModelSetting.context_window_text(1_048_576) == "1048576")
	pass
