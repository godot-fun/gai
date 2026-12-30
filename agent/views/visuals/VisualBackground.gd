class_name VisualBackground
extends CanvasLayer

## Theme color beneath the visual effects and the UI.
var background: ColorRect


func _ready() -> void:
	name = "BaseLayer"
	layer = VisualLayer.BASE
	background = ColorRect.new()
	background.name = "Background"
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	AgentEvents.events.theme_changed.connect(apply_theme)
	apply_theme()
	pass


func apply_theme() -> void:
	background.color = Colors.app_background
	pass
