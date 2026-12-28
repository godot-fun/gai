class_name WebServer
extends Object

## Manages the local TypeScript web server and wraps all of its HTTP endpoints.

const NPM_CLI_REL_PATH := "node_modules/npm/bin/npm-cli.js"
const WEB_ENV_PATH := "web/.env"
## The server gives up on its own 60s budget, so wait a little longer: its 504 message is more
## useful to the model than a client-side timeout that says nothing about the page.
const REQUEST_TIMEOUT_MILLIS: int = 65 * TimeUtils.MILLIS_PER_SECOND

static var process_id: int = 0
## Node PID reported by /healthy. The npm launcher has a different PID.
static var server_pid: int = 0
static var internal_window_control: bool = false
## Whether the real browser window stays on screen: the toolbar toggle, hidden by default.
static var browser_window_visible: bool = false
## The toolbar is usable before the first health response supplies the browser's server PID.
static var browser_focus_pending: bool = false
static var server_host: String = "127.0.0.1"
static var server_port: int = 33713


class HealthyResponse extends RefCounted:
	var status: String
	var browser: String
	var uptimeSeconds: int
	var pid: int
	var internalWindowControl: bool
	pass


class FetchResponse extends RefCounted:
	var url: String
	var finalUrl: String
	var title: String
	var description: String
	var author: String
	var published: String
	var site: String
	var domain: String
	var language: String
	var favicon: String
	var image: String
	var content: String
	var contentType: String
	var wordCount: int
	var screenshotPath: String
	var screenshotError: String
	pass


class SearchResponse extends RefCounted:
	var query: String
	var results: Array[SearchResult] = []
	var screenshotPath: String
	var screenshotError: String
	pass


class StopResponse extends RefCounted:
	var status: String
	pass


## Prewarm the browser service on desktop release builds and development launches through agent.ps1.
static func _static_init() -> void:
	load_server_config()
	gdf.events.application_end.connect(stop_process)
	AgentEvents.events.proxy_address_changed.connect(on_proxy_address_changed)
	AgentEvents.events.agent_end.connect(on_agent_end)
	pass


## Starts the server only when it is not already healthy. async_ensure_server_running owns that
## health check and reuses a running instance, so a plain launch never pays for the heavy stop/start cycle.
static func async_start() -> int:
	if OSUtils.is_headless() || (not OSUtils.is_release() and not OSUtils.get_cmdline_arg_value("--log-file").contains("gai.log")):
		Log.info("web server unconfigured")
		return ERR_UNCONFIGURED
	var error := await async_ensure_server_running()
	if error != OK:
		Log.error("web server start failed error:[{}]", error)
		return error
	AgentEvents.events.web_server_started.emit()
	return OK


## Camoufox reads only the presence of this per-server flag. Older servers use NativeOS.
## Only an explicit show should transfer focus. Health checks just synchronize visibility.
static func set_browser_window_visible(visible: bool, activate: bool = true) -> void:
	var focus := visible and activate
	if server_pid <= 0:
		browser_focus_pending = focus
	elif internal_window_control:
		var path := Workspace.get_app_dir().path_join("web/.cache/browser-%d.visible" % server_pid)
		var error := OK
		if visible:
			error = FileUtils.write_string_to_file(path, "")
		elif FileAccess.file_exists(path):
			error = DirAccess.remove_absolute(path)
		if error != OK:
			Log.error("browser visibility update failed path:[{}] error:[{}]", path, error)
			return
	else:
		NativeOS.set_browser_window_visible(server_pid, visible, activate)
	browser_window_visible = visible
	if focus and server_pid > 0 and internal_window_control:
		async_focus_browser_window(server_pid)
	pass


## Camoufox checks the flag every 80 ms. Let it finish restoring the window before
## handing over focus, and stop if the user hides it or switches to another app.
static func async_focus_browser_window(pid: int) -> void:
	var deadline := Time.get_ticks_msec() + TimeUtils.MILLIS_PER_SECOND
	while Time.get_ticks_msec() < deadline:
		if server_pid != pid or not internal_window_control or not browser_window_visible or not ScreenUtils.window_is_focused():
			return
		if NativeOS.focus_browser_window(pid):
			return
		await ThreadUtils.async_sleep(40)
	pass


## Heavy stop/start cycle. Reserve it for changes the running process cannot pick up (proxy address,
## browser mode) and for explicit user restarts.
static func async_restart() -> int:
	await async_stop()
	if await NetUtils.telnet(server_host, server_port):
		Log.error("web server restart aborted because the old process is still listening url:[{}]", server_url())
		return FAILED
	return await async_start()


static func on_proxy_address_changed() -> void:
	await async_restart()
	pass


## Releases the browser page as soon as an agent run completes, fails, or is cancelled.
static func on_agent_end(session_id: int, _error_message: String) -> void:
	await async_browser_close(session_id)
	pass


## Immediately stops the owned child process. Prefer async_stop() when awaiting is possible.
static func stop_process() -> void:
	var pid := process_id
	process_id = 0
	server_pid = 0
	internal_window_control = false
	browser_focus_pending = false
	if pid > 0:
		OSUtils.kill_process(pid, 0)
		Log.info("web server stopped pid:[{}]", pid)
	pass

## Starts npm from the bundled Node.js dependency and waits until Camoufox is ready.
## Concurrent callers share the same startup instead of spawning duplicate processes.
## A cancelled caller stops waiting at once (ERR_SKIP); the shared server keeps starting in the background.
static func async_ensure_server_running(cancel_scope: CancelScope = CancelScope.new()) -> int:
	if await async_health(cancel_scope):
		return OK
	if cancel_scope.cancelled:
		return ERR_SKIP
	if is_running():
		return await async_wait_for_startup(process_id, cancel_scope)
	process_id = 0
	var node := FileUtils.globalize_writable_path(DependencyManifest.get_runtime_bin("node"))
	var web_path := FileUtils.globalize_writable_path(WEB_ENV_PATH.get_base_dir())
	var npm_cli := node.get_base_dir().path_join(NPM_CLI_REL_PATH)
	if not FileAccess.file_exists(npm_cli):
		Log.error("web server npm CLI dependency is missing:[{}]", npm_cli)
		return ERR_FILE_NOT_FOUND
	if not DirAccess.dir_exists_absolute(web_path):
		Log.error("web server project is missing:[{}]", web_path)
		return ERR_FILE_NOT_FOUND

	var args := PackedStringArray([npm_cli, "--prefix", web_path, "start"])
	var proxy_address := NetworkSetting.get_proxy_address()
	if StringUtils.is_not_blank(proxy_address):
		args.append("--")
		args.append("--proxy-address={}".format([proxy_address], "{}"))
	var argv := PackedStringArray([node])
	argv.append_array(args)
	process_id = OSUtils.execute_background(argv)
	if process_id <= 0:
		Log.error("failed to start web server node:[{}]", node)
		process_id = 0
		return ERR_CANT_FORK
	return await async_wait_for_startup(process_id, cancel_scope)


static func async_wait_for_startup(pid: int, cancel_scope: CancelScope = CancelScope.new()) -> int:
	var deadline := Time.get_ticks_msec() + TimeUtils.MILLIS_PER_SECOND_30
	while Time.get_ticks_msec() < deadline:
		await ThreadUtils.async_sleep(TimeUtils.MILLIS_PER_SECOND)
		if cancel_scope.cancelled:
			return ERR_SKIP
		if process_id != pid:
			return await async_ensure_server_running(cancel_scope)
		if not is_running():
			Log.error("web server exited during startup")
			process_id = 0
			return FAILED
		if await async_health(cancel_scope):
			Log.info("web server started pid:[{}] url:[{}]", pid, server_url())
			return OK
	Log.error("web server startup timed out")
	if process_id == pid:
		stop_process()
	return ERR_TIMEOUT


static func is_running() -> bool:
	return process_id > 0 and OS.is_process_running(process_id)


static func server_url() -> String:
	return "http://{}:{}".format([server_host, server_port], "{}")


## Reads HOST and PORT using the same .env file consumed by the Node.js server.
static func load_server_config() -> void:
	var absolute_path := FileUtils.globalize_writable_path(WEB_ENV_PATH)
	if not FileAccess.file_exists(absolute_path):
		Log.error("web server environment file is missing:[{}]", absolute_path)
		return
	for raw_line in FileUtils.read_file_to_lines(absolute_path, true):
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var separator := line.find("=")
		if separator <= 0:
			continue
		var key := line.substr(0, separator).strip_edges()
		var value := line.substr(separator + 1).strip_edges()
		if value.length() >= 2 and ((value.begins_with('"') and value.ends_with('"')) or (value.begins_with("'") and value.ends_with("'"))):
			value = value.substr(1, value.length() - 2)
		if key == "HOST":
			server_host = value
		elif key == "PORT":
			server_port = int(value)
	pass


# ----------------------------------------------------------------------------------------------------------------------
# Web server APIs
# ----------------------------------------------------------------------------------------------------------------------
## Probes the HTTP endpoint only: a healthy server started by an earlier run is just as usable as one
## owned by this process, and ownership is what the stop path needs, not the request path.
static func async_health(cancel_scope: CancelScope = CancelScope.new()) -> bool:
	var response := await HttpHelper.async_get(server_url() + "/healthy", TimeUtils.MILLIS_PER_SECOND_5, StringUtils.EMPTY, PackedStringArray(), cancel_scope)
	if not response.is_ok():
		return false
	var result: HealthyResponse = JsonUtils.json_to_object(response.get_body_string(), HealthyResponse)
	if result == null or result.status != "ok":
		return false
	if server_pid != result.pid or internal_window_control != result.internalWindowControl:
		if server_pid > 0 and not internal_window_control and result.internalWindowControl:
			NativeOS.set_browser_window_visible(server_pid, true, false)
		server_pid = result.pid
		internal_window_control = result.internalWindowControl
		var activate := browser_focus_pending and ScreenUtils.window_is_focused()
		browser_focus_pending = false
		set_browser_window_visible(browser_window_visible, activate)
	return true


## POST /fetch. Returns the page metadata and its extracted Markdown content.
static func async_fetch(url: String, screenshot_path: String, cancel_scope: CancelScope) -> FetchResponse:
	if StringUtils.is_blank(url):
		Log.error("web fetch url is empty")
		return null
	if cancel_scope.cancelled:
		return null
	if await async_ensure_server_running(cancel_scope) != OK:
		return null
	if cancel_scope.cancelled:
		return null
	var payload := {"url": url}
	if StringUtils.is_not_blank(screenshot_path):
		payload["screenshotPath"] = screenshot_path
	var response := await HttpHelper.async_post(server_url() + "/fetch", JsonUtils.object_to_json(payload), PackedStringArray(), REQUEST_TIMEOUT_MILLIS, StringUtils.EMPTY, Callable(), cancel_scope)
	if not response.is_ok():
		# A cancelled request is the user stopping the run, not a server failure.
		if cancel_scope.cancelled:
			Log.info("web server request cancelled path:[/fetch]")
		else:
			Log.error("web server request failed path:[/fetch] code:[{}] error:[{}]", response.code, response.get_error_string())
		return null
	var result: FetchResponse = JsonUtils.json_to_object(response.get_body_string(), FetchResponse)
	if result == null:
		Log.error("web server returned invalid JSON path:[/fetch]")
	return result


## POST /browser/open. Navigates the shared browser; observation is a separate request.
static func async_browser_open(session_id: int, url: String, cancel_scope: CancelScope) -> BrowserResult:
	return await async_browser_request("/browser/open", {"sessionId": session_id, "url": url}, cancel_scope)


## POST /browser/observe. Reads exactly one representation of the current page.
static func async_browser_observe(session_id: int, mode: String, screenshot_path: String, cancel_scope: CancelScope) -> BrowserResult:
	var payload := {"sessionId": session_id, "mode": mode}
	if StringUtils.is_not_blank(screenshot_path):
		payload["screenshotPath"] = screenshot_path
	return await async_browser_request("/browser/observe", payload, cancel_scope)


## POST /browser/action. Forward the model JSON so the server validates the entire batch before execution.
static func async_browser_action(session_id: int, steps: Variant, screenshot_path: String, cancel_scope: CancelScope) -> BrowserResult:
	return await async_browser_request("/browser/action", {"sessionId": session_id, "steps": steps, "screenshotPath": screenshot_path}, cancel_scope)


## Closes one agent session's browser page without stopping the shared browser process.
static func async_browser_close(session_id: int, cancel_scope: CancelScope = CancelScope.new()) -> bool:
	if cancel_scope.cancelled:
		return true
	if not await async_health(cancel_scope):
		return true
	var response := await HttpHelper.async_post(server_url() + "/browser/close", JsonUtils.object_to_json({"sessionId": session_id}), PackedStringArray(), REQUEST_TIMEOUT_MILLIS, StringUtils.EMPTY, Callable(), cancel_scope)
	if not response.is_ok():
		# A cancelled request is the user stopping the run, not a server failure.
		if cancel_scope.cancelled:
			Log.info("web server request cancelled path:[/browser/close]")
		else:
			Log.error("web server browser session close failed session_id:[{}] code:[{}] error:[{}]", session_id, response.code, response.get_error_string())
		return false
	return true


static func async_browser_request(path: String, payload: Dictionary, cancel_scope: CancelScope) -> BrowserResult:
	# A stopped run issues nothing more: no request after the cancel, and no waiting for a server
	# that is still starting.
	if cancel_scope.cancelled:
		return null
	if await async_ensure_server_running(cancel_scope) != OK:
		return null
	if cancel_scope.cancelled:
		return null
	var response := await HttpHelper.async_post(server_url() + path, JsonUtils.object_to_json(payload), PackedStringArray(), REQUEST_TIMEOUT_MILLIS, StringUtils.EMPTY, Callable(), cancel_scope)
	if response.code == HTTPClient.RESPONSE_BAD_REQUEST and not cancel_scope.cancelled:
		return BrowserResult.request_error(response)
	if not response.is_ok():
		# A cancelled request is the user stopping the run, not a server failure.
		if cancel_scope.cancelled:
			Log.info("web server request cancelled path:[{}]", path)
		else:
			Log.error("web server request failed path:[{}] code:[{}] error:[{}]", path, response.code, response.get_error_string())
		return null
	var result: BrowserResult = JsonUtils.json_to_object(response.get_body_string(), BrowserResult)
	if result == null:
		Log.error("web server returned invalid JSON path:[{}]", path)
	return result


## POST /search. Returns up to count results (Google with a configured proxy, otherwise Bing).
static func async_search(query: String, count: int, screenshot_path: String, cancel_scope: CancelScope) -> SearchResponse:
	if StringUtils.is_blank(query):
		Log.error("web search query is empty")
		return null
	if count < 1 or count > 100:
		Log.error("web search count must be between 1 and 100 count:[{}]", count)
		return null
	if cancel_scope.cancelled:
		return null
	if await async_ensure_server_running(cancel_scope) != OK:
		return null
	if cancel_scope.cancelled:
		return null
	var payload := {"query": query, "count": count}
	if StringUtils.is_not_blank(screenshot_path):
		payload["screenshotPath"] = screenshot_path
	var response := await HttpHelper.async_post(server_url() + "/search", JsonUtils.object_to_json(payload), PackedStringArray(), REQUEST_TIMEOUT_MILLIS, StringUtils.EMPTY, Callable(), cancel_scope)
	if not response.is_ok():
		# A cancelled request is the user stopping the run, not a server failure.
		if cancel_scope.cancelled:
			Log.info("web server request cancelled path:[/search]")
		else:
			Log.error("web server request failed path:[/search] code:[{}] error:[{}]", response.code, response.get_error_string())
		return null
	var result: SearchResponse = JsonUtils.json_to_object(response.get_body_string(), SearchResponse)
	if result == null:
		Log.error("web server returned invalid JSON path:[/search]")
	return result


## POST /stop. Requests a graceful shutdown and releases the recorded process ID.
static func async_stop() -> StopResponse:
	if not await NetUtils.telnet(server_host, server_port):
		stop_process()
		return null
	var response := await HttpHelper.async_post(server_url() + "/stop", JsonUtils.object_to_json({}), PackedStringArray(), REQUEST_TIMEOUT_MILLIS)
	var result: StopResponse = JsonUtils.json_to_object(response.get_body_string(), StopResponse) if response.is_ok() else null
	if not response.is_ok():
		Log.error("web server stop failed code:[{}] error:[{}]", response.code, response.get_error_string())
	elif result == null or result.status != "stopping":
		Log.error("web server returned invalid response path:[/stop] body:[{}]", response.get_body_string())
		result = null
	stop_process()
	var deadline := Time.get_ticks_msec() + 5 * TimeUtils.MILLIS_PER_SECOND
	while Time.get_ticks_msec() < deadline and await NetUtils.telnet(server_host, server_port):
		await ThreadUtils.async_sleep(100)
	if await NetUtils.telnet(server_host, server_port):
		Log.error("web server shutdown timed out")
	return result
