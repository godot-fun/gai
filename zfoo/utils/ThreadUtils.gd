class_name ThreadUtils
extends Object

# will block current thread
static func sleep(millis: int) -> void:
	OS.delay_msec(millis)
	pass

static func async_sleep(millis: int) -> void:
	var deadline := Time.get_ticks_msec() + maxi(millis, 0)
	while true:
		await Engine.get_main_loop().process_frame
		if Time.get_ticks_msec() >= deadline:
			break
	pass

## Sleeps on the main loop like [method async_sleep], returning early once [param cancel_scope] cancels.
static func async_sleep_cancel(millis: int, cancel_scope: CancelScope) -> void:
	var deadline := Time.get_ticks_msec() + maxi(millis, 0)
	while not cancel_scope.cancelled and Time.get_ticks_msec() < deadline:
		await Engine.get_main_loop().process_frame
	pass
