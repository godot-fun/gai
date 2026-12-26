static func browser_focus_before_startup_test() -> void:
	assert(WebServer.server_pid == 0)
	WebServer.set_browser_window_visible(true)
	assert(WebServer.browser_window_visible and WebServer.browser_focus_pending)
	WebServer.set_browser_window_visible(false)
	assert(not WebServer.browser_window_visible and not WebServer.browser_focus_pending)

	# Reapplying visibility during a health check should never queue a new focus request.
	WebServer.set_browser_window_visible(true, false)
	assert(WebServer.browser_window_visible and not WebServer.browser_focus_pending)
	WebServer.set_browser_window_visible(false)
	pass
