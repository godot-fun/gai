class_name GalaxyForms
extends Control

## Text-free form indicator: one mark per universe form, the current form's mark wider and
## brighter, blended by the same weights the swarm uses so the change reads as a slide instead
## of a switch. The original interface labels these forms; this port deliberately draws no text.
##
## Fourteen forms make a long row and a portrait window is narrow, so the row shrinks as a whole
## to fit instead of overflowing. The scale is computed from the widest possible state, so
## the marks never jitter while the weights move.

const TICK_WIDTH := 14.0
const TICK_ACTIVE_EXTRA := 12.0
const TICK_HEIGHT := 2.0
const TICK_GAP := 9.0
const BOTTOM_MARGIN := 12.0
## Fraction of the viewport width the row may occupy before it starts shrinking.
const MAX_ROW_FRACTION := 0.6
const TICK_COLOR := Color(1.0, 0.83, 0.56)

var weights := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var fade := 1.0
## The bright warm tick reads as light on a dark page; on a white one it washes out, so the marks
## switch to the same ink the swarm is drawn with.
var tick_color := TICK_COLOR


## Called by [Galaxy] on `AgentEvents.events.theme_changed`, and once at build time.
func apply_theme(dark: bool) -> void:
	tick_color = TICK_COLOR if dark else VisualColor.ink_color(TICK_COLOR)
	queue_redraw()
	pass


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
	var count := weights.size()
	if count == 0:
		return
	var widest := float(count) * (TICK_WIDTH + TICK_ACTIVE_EXTRA) + TICK_GAP * float(count - 1)
	var row_scale := minf(1.0, size.x * MAX_ROW_FRACTION / maxf(widest, 1.0))
	var base_width := TICK_WIDTH * row_scale
	var extra := TICK_ACTIVE_EXTRA * row_scale
	var gap := TICK_GAP * row_scale
	var height := maxf(TICK_HEIGHT * row_scale, 1.0)

	var total := gap * float(count - 1)
	for index in range(count):
		total += base_width + extra * clampf(weights[index], 0.0, 1.0)
	var x := (size.x - total) * 0.5
	var y := size.y - BOTTOM_MARGIN * row_scale - height
	for index in range(count):
		var weight := clampf(weights[index], 0.0, 1.0)
		var width := base_width + extra * weight
		var color := tick_color
		color.a = (0.14 + 0.66 * weight) * fade
		draw_rect(Rect2(x, y, width, height), color)
		x += width + gap
	pass
