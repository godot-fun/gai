class_name gdf
extends Node

static var gdf_node: Node
static var gdf_layer: CanvasLayer


func _ready() -> void:
	if gdf_node == null:
		gdf_node = self
		gdf_node.get_tree().auto_accept_quit = false
		init_layer()
		init_async_timer()
		Audio.init()
		Audios.init()
		AudioRecorder.init()
		LoggerHelper.init()
		ExecutorHelper.init()
		get_window().window_input.connect(on_window_input)
		events.application_start.emit()
	pass

func _process(_delta: float) -> void:
	for component in IComponent.components:
		component.update()
	pass

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		shutdown()
	pass


## Broadcast the root window's ui_cancel action; interested UI components own the response.
func on_window_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		events.ui_cancel.emit()
	pass


## Whether the framework root node is available in the active scene tree.
static func is_ready() -> bool:
	return gdf_node != null and gdf_node.is_inside_tree()


####################################################################################################
# Layer
func init_layer() -> void:
	gdf_layer = CanvasLayer.new()
	gdf_layer.name = "gdf_layer"
	gdf_layer.layer = 10240
	gdf_node.add_child(gdf_layer)
	pass

####################################################################################################
# Scheduler & TimeUtils
func init_async_timer() -> void:
	var timer := Timer.new()
	timer.name = "async_timer"
	timer.autostart = true
	timer.wait_time = 1.0
	timer.timeout.connect(async_timer_one_second)
	timer.process_thread_group = Node.PROCESS_THREAD_GROUP_SUB_THREAD
	add_child(timer)
	timer.start()
	pass

func async_timer_one_second() -> void:
	TimeUtils.current_time_millis()
	pass


####################################################################################################
# Callable
static func callable_deferred(callable: Callable) -> void:
	gdf_node.call_deferred("call_deferred_callable", callable)
	pass

func call_deferred_callable(callable: Callable) -> void:
	callable.call()
	pass


####################################################################################################
static func shutdown(exit_code: int = 0) -> void:
	events.application_end.emit()
	AudioRecorder.stop()
	HttpHelper.stop_all()
	ExecutorHelper.shutdown()
	events.application_exit.emit()
	gdf_node.get_tree().quit(exit_code)
	pass


####################################################################################################
# internal event bus
static var events := Events.new()


class Events:
	## Emitted after the framework finishes application initialization.
	signal application_start
	## Emitted first when application shutdown begins, including window-close requests.
	signal application_end
	## Emitted after [signal application_end] and shutdown work complete, immediately before the application exits.
	signal application_exit

	## Emitted when a framework/engine error is logged; tests use it to fail fast.
	signal log_error
	## Emitted by a finished integration test scene so IntegrationTest can run the next one.
	signal test_passed

	## Global state-change lifecycle:
	## - changing: the state is about to mutate; readers still observe the old state.
	## - change_ready: shared state, derived values and internal caches are ready.
	## - changed: external consumers may refresh their presentation.
	## Theme UI. Prepared is emitted after the derived palette and internal caches are ready.
	signal theme_changing
	signal theme_change_ready
	signal theme_changed

	signal theme_color_changing
	## Prepared is emitted after accent-derived colors and internal caches are ready.
	signal theme_color_change_ready
	signal theme_color_changed

	## User interface scale preset changed (see [method DisplayScale.set_ui_scale]). Prepared is emitted
	## after shared typography, spacing, control-size tokens and caches are ready.
	signal ui_scale_changing(scale: float)
	signal ui_scale_change_ready(scale: float)
	signal ui_scale_changed(scale: float)

	## I18n locale. Prepared is emitted after the translation server and persisted locale are updated.
	signal locale_changing(locale: String)
	signal locale_change_ready(locale: String)
	signal locale_changed
	## Workspace switched (see [method Workspace.set_workspace_dir]); ready is emitted after internal
	## workspace-dependent indexes are rebuilt, so the changed event can be used by UI listeners.
	signal workspace_changing(path: String)
	signal workspace_change_ready(path: String)
	signal workspace_changed(path: String)
	## Emitted whenever the root window or a focused CommonWindow receives the ui_cancel action.
	signal ui_cancel
	pass
####################################################################################################
