class_name CompactionButtonLayout
extends RefCounted

## Move the context ring between the send rim and the action row on the composer's tween.
var button: CompactionButton
var inner: Control
var actions_bar: HBoxContainer
var offsets := Rect2()
var start_offsets := Rect2()
var target_offsets := Rect2()


func _init(ring: CompactionButton) -> void:
	button = ring
	pass


func setup(input_inner: Control, bar: HBoxContainer) -> void:
	inner = input_inner
	actions_bar = bar
	button.name = "CompactionRing"
	inner.add_child(button)
	seat(false)
	button.setup()
	pass


func pin_to_inner() -> void:
	button.layout_mode = 1
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.grow_vertical = Control.GROW_DIRECTION_BOTH
	button.custom_minimum_size = Vector2.ZERO
	button.size_flags_horizontal = Control.SIZE_FILL
	button.size_flags_vertical = Control.SIZE_FILL
	pass


## Offsets of the context ring relative to the composer's inner bottom-right anchor.
## Collapsed: concentric with the send button, its inner edge flush on the button's rim so the ring
## still fits inside the round bubble. Expanded: the destination slot left of the model controls,
## used only while the expand tween is carrying the ring there.
func get_offsets(is_expanded: bool) -> Rect2:
	if is_expanded:
		var ring_size: float = float(ControlSize.sm)
		var bottom: float = Margin.ma_1 + (ControlSize.md - ControlSize.sm) * 0.5
		var from_right := float(Margin.ma_1)
		var gap := actions_bar.get_theme_constant("separation")
		for action: Control in actions_bar.get_children():
			if action != button:
				from_right += action.get_combined_minimum_size().x + gap
		return Rect2(-from_right - ring_size, -bottom - ring_size, ring_size, ring_size)
	# Ring inner edge sits flush on the painted disc of the send button, not on its control rect.
	# The big collapsed ring draws with [constant ControlSize.border_lg], hence the half-stroke here.
	var disc_radius: float = float(ControlSize.md) * SendButtonEffect.DISC_RADIUS
	var ring_size: float = (disc_radius + float(ControlSize.border_lg) * 0.5) * 2.0 + float(Margin.ma_1) * 2.0
	var center_inset: float = Margin.ma_1 + ControlSize.md * 0.5
	var right: float = ring_size * 0.5 - center_inset
	return Rect2(right - ring_size, right - ring_size, ring_size, ring_size)


func apply_offsets(rect: Rect2) -> void:
	offsets = rect
	button.offset_left = offsets.position.x
	button.offset_top = offsets.position.y
	button.offset_right = offsets.end.x
	button.offset_bottom = offsets.end.y
	pass


## Expanded settled: the ring sits in the actions row. Otherwise it rides the inner bottom-right anchor.
func seat(in_bar: bool) -> void:
	if in_bar:
		if button.get_parent() != actions_bar:
			button.reparent(actions_bar)
		actions_bar.move_child(button, 0)
		button.custom_minimum_size = Vector2(ControlSize.sm, ControlSize.sm)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return
	if button.get_parent() != inner:
		button.reparent(inner)
	inner.move_child(button, actions_bar.get_index())
	pin_to_inner()
	pass


## Keep both endpoints in inner bottom-right anchor space.
func begin_transition(expanding: bool) -> void:
	# Capture the current row position before hiding the selectors or reversing a fold.
	if button.get_parent() == actions_bar and inner.is_inside_tree():
		var rect := button.get_global_rect()
		offsets = Rect2(rect.position - inner.get_global_rect().end, rect.size)
	elif not offsets.has_area():
		offsets = get_offsets(not expanding)
	seat(false)
	apply_offsets(offsets)
	start_offsets = offsets
	target_offsets = get_offsets(expanding)
	button.set_passive(true)
	pass


func layout(expanded: bool) -> void:
	seat(expanded)
	if not expanded:
		apply_offsets(get_offsets(false))
	button.self_modulate.a = 1.0
	button.set_passive(not expanded)
	pass


func apply_transition(value: float) -> void:
	apply_offsets(Rect2(
		start_offsets.position.lerp(target_offsets.position, value),
		start_offsets.size.lerp(target_offsets.size, value)
	))
	# Fade through the overlap, then reveal the usage ring on the rim.
	# Use the actual distance so reversing a fold cannot flash the ring.
	var distance := offsets.get_center().distance_to(get_offsets(false).get_center())
	var seated := 1.0 - smoothstep(0.0, Margin.ma_2, distance)
	var separate := smoothstep(ControlSize.md, ControlSize.xl * 1.5, distance)
	button.self_modulate.a = maxf(seated, separate)
	pass
