class_name SessionRowRunFx
extends Control

## A short traveling pulse marks a session that is running or compacting.
## Stop processing as soon as the row is idle or the sidebar leaves the tree.

const SPEED := 5.0
const BAR_COUNT := 5

var phase := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	visible = false
	visibility_changed.connect(update_processing)
	pass


func _ready() -> void:
	update_processing()
	pass


func update_processing() -> void:
	set_process(is_visible_in_tree())
	pass


func set_running(value: bool) -> void:
	if visible == value:
		return
	phase = 0.0
	visible = value
	pass


func _process(delta: float) -> void:
	phase = fposmod(phase + delta * SPEED, TAU)
	queue_redraw()
	pass


func _draw() -> void:
	var bar := SessionSidebarTheme.marker()
	var center := size * 0.5
	var spacing := float(Margin.ma_1)
	var stroke := maxf(ControlSize.border_sm, spacing * 0.5)
	for index in BAR_COUNT:
		var offset := index - BAR_COUNT / 2
		var pulse := 0.5 + 0.5 * cos(phase - offset * 1.25)
		var height := lerpf(Margin.ma_1, ControlSize.icon_sm, pulse) * (1.0 - absf(offset) * 0.12)
		var origin := center + Vector2(offset * spacing - stroke * 0.5, -height * 0.5)
		draw_style_box(bar, Rect2(origin, Vector2(stroke, height)))
	pass
