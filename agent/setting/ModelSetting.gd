class_name ModelSetting
extends RefCounted

## Encrypted OpenAI-compatible model profiles — the configured models, the active one, and the
## reasoning effort. Each profile owns its endpoint and credential, so this is also the only place
## credentials are stored (encrypted, in the synced cloud folder).

const DEFAULT_API_URL := "https://api.deepseek.com/chat/completions"
const DEFAULT_MODEL := "deepseek-flash"
const CHINA_DIRECT_HOST_KEYWORDS := [
	"deepseek", "dashscope", "qianwenaiapi",
	"moonshot", "kimi", "bigmodel", "minimax",
	"doubao", "ark.cn-", "hunyuan", "tencentmaas", "qianfan", "siliconflow",
]
## Context window assumed when a profile does not configure one.
const DEFAULT_CONTEXT_WINDOW := 512_000
const REASONING_EFFORT_LOW := "low"
const REASONING_EFFORT_HIGH := "high"
const REASONING_EFFORT_MAX := "max"
## Persistent mode (see [GoalManager]). The API does not know it and gets "high" instead. The run ends when the model calls update_goal.
const REASONING_EFFORT_GOAL := "goal"
const DEFAULT_REASONING_EFFORT := REASONING_EFFORT_LOW
const REASONING_EFFORTS: Array[String] = [REASONING_EFFORT_LOW, REASONING_EFFORT_HIGH, REASONING_EFFORT_MAX, REASONING_EFFORT_GOAL]
## File name inside the synced cloud folder, so models and credentials follow the user.
const CONFIG_FILE_PATH := "model.dat"

static var config: ApiConfig = load_config()

# ----------------------------------------------------------------------------------------------------------------------
# Data models

class ApiConfig:
	extends RefCounted

	var profiles: Array[ApiModelProfile] = []
	var active_model: String = ""
	var reasoning_effort: String = DEFAULT_REASONING_EFFORT
	pass

class ApiModelProfile:
	extends RefCounted

	var model: String = ""
	var api_url: String = ""
	var api_token: String = ""
	## Context window in tokens; 0 means the profile did not configure one ([constant ModelSetting.DEFAULT_CONTEXT_WINDOW]).
	var context_window: int = 0


	func _init(p_model: String = "", p_api_url: String = "", p_api_token: String = "", p_context_window: int = 0) -> void:
		model = p_model.strip_edges()
		api_url = p_api_url.strip_edges()
		api_token = p_api_token.strip_edges()
		context_window = maxi(0, p_context_window)
		pass


	func is_valid() -> bool:
		return not model.is_empty() and HttpUtils.is_valid_http_url(api_url)

# ----------------------------------------------------------------------------------------------------------------------
# Model queries

static func get_models() -> Array[String]:
	var result: Array[String] = []
	for profile in config.profiles:
		result.append(profile.model)
	return result


static func get_profiles() -> Array[ApiModelProfile]:
	var result: Array[ApiModelProfile] = []
	result.assign(config.profiles)
	return result


static func get_profile(model: String) -> ApiModelProfile:
	var index := find_profile_index(model)
	return config.profiles[index] if index >= 0 else null


static func get_active_profile() -> ApiModelProfile:
	var index := find_profile_index(config.active_model)
	return config.profiles[index]


## Context window of [param model] in tokens; a profile that leaves it as 0 falls back to
## [constant DEFAULT_CONTEXT_WINDOW]. Unknown models resolve against the active profile.
static func get_context_window(model: String = StringUtils.EMPTY) -> int:
	var index := find_profile_index(model)
	var profile: ApiModelProfile = config.profiles[index] if index >= 0 else get_active_profile()
	return profile_context_window(profile)


## Context window of one profile; 0 on the profile means the default.
static func profile_context_window(profile: ApiModelProfile) -> int:
	if profile == null or profile.context_window <= 0:
		return DEFAULT_CONTEXT_WINDOW
	return profile.context_window


## Context windows offered when a model is added; a profile already saved with any other value keeps it.
const CONTEXT_WINDOW_OPTIONS: Array[int] = [32_000, 64_000, 128_000, 200_000, 256_000, 512_000, 1_000_000]


## Short label of a context window in tokens: 256000 reads as "256K" and 1000000 as "1M".
static func context_window_text(tokens: int) -> String:
	if tokens >= 1_000_000 and tokens % 1_000_000 == 0:
		return "%dM" % (tokens / 1_000_000)
	if tokens >= 1_000 and tokens % 1_000 == 0:
		return "%dK" % (tokens / 1_000)
	return str(tokens)


static func get_reasoning_effort() -> String:
	return config.reasoning_effort


## Effort sent to the API. Persistent mode is stored as "goal" and runs as "high".
static func get_api_reasoning_effort(reasoning_effort: String) -> String:
	return REASONING_EFFORT_HIGH if reasoning_effort == REASONING_EFFORT_GOAL else reasoning_effort


# ----------------------------------------------------------------------------------------------------------------------
# Model mutations

## Adds one complete model profile without changing the default model.
static func add_model(model: String, api_url: String, api_token: String, context_window: int = 0) -> bool:
	var profile := ApiModelProfile.new(model, api_url, api_token, context_window)
	if not profile.is_valid() or find_profile_index(profile.model) >= 0:
		return false
	config.profiles.append(profile)
	save_config()
	return true


## Updates the profile currently named [param original_model]. Renaming the default model keeps it default.
## Returns false when the original is missing, the new values are invalid, or the new model ID already
## belongs to another profile.
static func update_model(original_model: String, model: String, api_url: String, api_token: String, context_window: int = 0) -> bool:
	var index := find_profile_index(original_model)
	if index < 0:
		return false
	var profile := ApiModelProfile.new(model, api_url, api_token, context_window)
	if not profile.is_valid():
		return false
	var duplicate := find_profile_index(profile.model)
	if duplicate >= 0 and duplicate != index:
		return false
	config.profiles[index] = profile
	if config.active_model == original_model.strip_edges():
		config.active_model = profile.model
	save_config()
	return true


static func remove_model(model: String) -> bool:
	if config.profiles.size() <= 1:
		return false
	var index := find_profile_index(model)
	if index < 0:
		return false
	config.profiles.remove_at(index)
	if config.active_model == model:
		config.active_model = config.profiles[min(index, config.profiles.size() - 1)].model
	save_config()
	return true


## Moves [param model] up or down by [param offset] positions (-1 up, +1 down).
static func move_model(model: String, offset: int) -> bool:
	if not move_profile(config.profiles, model, offset):
		return false
	save_config()
	return true


## Reorders [param profiles] in place, returning false when the move is impossible.
static func move_profile(profiles: Array[ApiModelProfile], model: String, offset: int) -> bool:
	var index := find_profile_index_in(profiles, model)
	if index < 0:
		return false
	var target := index + offset
	if target < 0 or target >= profiles.size():
		return false
	var profile := profiles[index]
	profiles.remove_at(index)
	profiles.insert(target, profile)
	return true


static func set_active_model(model: String) -> bool:
	if find_profile_index(model) < 0 or config.active_model == model:
		return false
	config.active_model = model
	save_config()
	return true


static func set_reasoning_effort(reasoning_effort: String) -> bool:
	if config.reasoning_effort == reasoning_effort:
		return false
	config.reasoning_effort = reasoning_effort
	save_config()
	return true


# ----------------------------------------------------------------------------------------------------------------------
# Client

static func get_client(model: String = StringUtils.EMPTY) -> OpenAiClient:
	var index := find_profile_index(model)
	var profile := config.profiles[index] if index >= 0 else get_active_profile()
	var proxy_address := NetworkSetting.get_proxy_address() if should_use_proxy(profile.api_url) else StringUtils.EMPTY
	return OpenAiClient.new(profile.api_token, profile.api_url, profile.model, proxy_address)


## True allows the configured proxy. An empty proxy address still means a direct connection.
static func should_use_proxy(api_url: String, in_china: bool = OSUtils.is_china()) -> bool:
	if not in_china:
		return true
	var host := HttpUtils.get_host_from_url(api_url)
	for keyword in CHINA_DIRECT_HOST_KEYWORDS:
		if host.contains(keyword):
			return false
	return true


# ----------------------------------------------------------------------------------------------------------------------
# Internal lookup

static func find_profile_index(model: String) -> int:
	return find_profile_index_in(config.profiles, model)


static func find_profile_index_in(profiles: Array[ApiModelProfile], model: String) -> int:
	var normalized := model.strip_edges()
	for index in range(profiles.size()):
		if profiles[index].model == normalized:
			return index
	return -1


# ----------------------------------------------------------------------------------------------------------------------
# Encrypted storage

static func load_config() -> ApiConfig:
	var path := Workspace.get_cloud_data_dir(CONFIG_FILE_PATH)
	if not FileAccess.file_exists(path):
		return create_default_config()
	var file := FileAccess.open_encrypted_with_pass(path, FileAccess.READ, "gai_godot_zfoo")
	if file == null:
		Log.error("load encrypted API config failed path:[{}] error:[{}]", path, FileAccess.get_open_error())
		return create_default_config()
	var json_text := file.get_as_text()
	file.close()
	var loaded: ApiConfig = JsonUtils.json_to_object(json_text, ApiConfig)
	if loaded == null:
		Log.error("load encrypted API config failed path:[{}] invalid JSON structure", path)
		return create_default_config()
	return loaded


static func save_config() -> void:
	var path := Workspace.get_cloud_data_dir(CONFIG_FILE_PATH)
	var file := FileAccess.open_encrypted_with_pass(path, FileAccess.WRITE, "gai_godot_zfoo")
	if file == null:
		Log.error("save encrypted API config failed path:[{}] error:[{}]", path, FileAccess.get_open_error())
		return
	file.store_string(JsonUtils.object_to_json(config))
	file.close()
	AgentEvents.events.model_settings_changed.emit()
	pass



# ----------------------------------------------------------------------------------------------------------------------
# Default config

## Builds the first-run config and imports credentials from common OpenAI-compatible providers.
static func create_default_config() -> ApiConfig:
	var result := ApiConfig.new()
	result.profiles.append(ApiModelProfile.new(DEFAULT_MODEL, DEFAULT_API_URL, OS.get_environment("DEEPSEEK_API_KEY")))
	append_environment_profile(result, "gpt-5", "https://api.openai.com/v1/chat/completions", "OPENAI_API_KEY")
	append_environment_profile(result, "gemini-2.5-flash", "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions", "GEMINI_API_KEY")
	append_environment_profile(result, "openrouter/auto", "https://openrouter.ai/api/v1/chat/completions", "OPENROUTER_API_KEY")
	append_environment_profile(result, "qwen-plus", "https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions", "DASHSCOPE_API_KEY")
	result.active_model = DEFAULT_MODEL
	return result


static func append_environment_profile(result: ApiConfig, model: String, api_url: String, environment_name: String) -> void:
	var api_token := OS.get_environment(environment_name).strip_edges()
	if not api_token.is_empty():
		result.profiles.append(ApiModelProfile.new(model, api_url, api_token))
	pass
