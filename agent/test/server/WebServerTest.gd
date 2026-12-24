static func restore_browser_window_without_server_test() -> void:
	# No browser process yet: there is no minimized window to restore, so the toggle keeps its normal path.
	assert(WebServer.server_pid == 0)
	assert(not WebServer.restore_browser_window())
	pass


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
