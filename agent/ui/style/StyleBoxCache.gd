class_name StyleBoxCache
extends Object

## Shared cache for immutable, theme-derived [StyleBoxFlat] resources.
##
## Values returned by [method get_shared] are shared by every caller and must not be modified
## directly. Callers that need to customize a box must duplicate it first. The cache listens to
## prepared events and clears itself before the corresponding changed notification is handled.

static var boxes: Dictionary[StringName, StyleBoxFlat] = {}


static func _static_init() -> void:
	gdf.events.theme_change_prepared.connect(clear)
	gdf.events.theme_color_change_prepared.connect(clear)
	gdf.events.ui_scale_change_prepared.connect(on_ui_scale_change_prepared)
	pass


## Returns a shared cached box, building it only on the first request for [param key].
## The returned resource is read-only by convention; duplicate it before changing properties.
static func get_shared(key: StringName, builder: Callable) -> StyleBoxFlat:
	var value := boxes.get(key) as StyleBoxFlat
	if value == null:
		value = builder.call() as StyleBoxFlat
		assert(value != null, "StyleBoxCache builder must return StyleBoxFlat: " + str(key))
		boxes[key] = value
	return value


static func on_ui_scale_change_prepared(_scale: float) -> void:
	clear()
	pass


## Drops every cached box. Existing controls retain their current resource until they re-apply theme.
static func clear() -> void:
	boxes.clear()
	pass
