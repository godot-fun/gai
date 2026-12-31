static func browser_window_startup_setting_test() -> void:
	var path := Workspace.get_shared_data_dir("tests/server/browser.env")
	var original := WebServer.browser_window_visible
	assert(FileUtils.write_string_to_file(path, "BROWSER_VISIBLE = \"TRUE\"\n") == OK)
	WebServer.load_server_config(path)
	assert(WebServer.browser_window_visible == OSUtils.is_windows())
	assert(not WebServer.browser_focus_pending)
	assert(FileUtils.write_string_to_file(path, "BROWSER_VISIBLE = false\n") == OK)
	WebServer.load_server_config(path)
	assert(not WebServer.browser_window_visible)
	WebServer.browser_window_visible = original
	DirAccess.remove_absolute(path)
	pass


static func browser_focus_before_startup_test() -> void:
	assert(WebServer.server_pid == 0)
	var original := WebServer.browser_window_visible
	WebServer.set_browser_window_visible(true)
	assert(WebServer.browser_window_visible and WebServer.browser_focus_pending)
	WebServer.set_browser_window_visible(false)
	assert(not WebServer.browser_window_visible and not WebServer.browser_focus_pending)

	# Reapplying visibility during a health check should never queue a new focus request.
	WebServer.set_browser_window_visible(true, false)
	assert(WebServer.browser_window_visible and not WebServer.browser_focus_pending)
	WebServer.set_browser_window_visible(original, false)
	pass


## A stopped run issues no browser request and never waits for the server to answer or start.
func cancelled_browser_request_returns_immediately_test() -> void:
	var scope := CancelScope.new()
	scope.cancel()
	var stop_watch := StopWatch.new()
	assert(await WebServer.async_browser_execute(1, [{"action": "open", "url": "https://example.com/"}], "", scope) == null)
	assert(stop_watch.cost_seconds() < 0.5)
	pass
