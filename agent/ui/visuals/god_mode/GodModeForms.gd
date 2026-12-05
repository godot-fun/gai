class_name GodModeForms
extends Control

## Text-free five-form indicator: one mark per universe form, the current form's mark wider and
## brighter, blended by the same weights the swarm uses so the change reads as a slide instead
## of a switch. The original interface labels these forms; this port deliberately draws no text.

const TICK_WIDTH := 14.0
const TICK_ACTIVE_EXTRA := 12.0
const TICK_HEIGHT := 2.0
const TICK_GAP := 9.0
const BOTTOM_MARGIN := 12.0
const TICK_COLOR := Color(1.0, 0.83, 0.56)

var weights := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0])
var fade := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func show_weights(form_weights: PackedFloat32Array, alpha: float) -> void:
	weights = form_weights
	fade = alpha
	queue_redraw()
	pass


func _draw() -> void:
	var total := 0.0
	for index in range(weights.size()):
		total += TICK_WIDTH + TICK_ACTIVE_EXTRA * clampf(weights[index], 0.0, 1.0)
	total += TICK_GAP * float(weights.size() - 1)
	var x := (size.x - total) * 0.5
	var y := size.y - BOTTOM_MARGIN - TICK_HEIGHT
	for index in range(weights.size()):
		var weight := clampf(weights[index], 0.0, 1.0)
		var width := TICK_WIDTH + TICK_ACTIVE_EXTRA * weight
		var color := TICK_COLOR
		color.a = (0.14 + 0.66 * weight) * fade
		draw_rect(Rect2(x, y, width, TICK_HEIGHT), color)
		x += width + TICK_GAP
	pass
