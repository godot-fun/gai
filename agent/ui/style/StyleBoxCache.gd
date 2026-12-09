class_name StyleBoxCache
extends Object

## Shared cache for immutable, theme-derived [StyleBox] resources.
##
## Values returned by [method get_shared] are shared by every caller and must not be modified
## directly. Callers that need to customize a box must duplicate it first. The cache listens to
## ready events and clears itself before the corresponding changed notification is handled.

static var boxes: Dictionary[StringName, StyleBox] = {}
static var empty: StyleBoxEmpty = StyleBoxEmpty.new()


static func _static_init() -> void:
	AgentEvents.events.theme_change_ready.connect(clear)
	AgentEvents.events.theme_color_change_ready.connect(clear)
	AgentEvents.events.ui_scale_change_ready.connect(on_ui_scale_change_ready)
	pass


## Returns a shared cached box, building it only on the first request for [param key].
## The returned resource is read-only by convention; duplicate it before changing properties.
static func get_shared(key: StringName, builder: Callable) -> StyleBox:
	var value := boxes.get(key) as StyleBox
	if value == null:
		value = builder.call() as StyleBox
		assert(value != null, "StyleBoxCache builder must return StyleBox: " + str(key))
		boxes[key] = value
	return value


static func on_ui_scale_change_ready(_scale: float) -> void:
	clear()
	pass


## Drops every cached box. Existing controls retain their current resource until they re-apply theme.
static func clear() -> void:
	boxes.clear()
	pass
