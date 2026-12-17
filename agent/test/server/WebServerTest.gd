static func restore_browser_window_without_server_test() -> void:
	# No browser process yet: there is no minimized window to restore, so the toggle keeps its normal path.
	assert(WebServer.server_pid == 0)
	assert(not WebServer.restore_browser_window())
	pass
