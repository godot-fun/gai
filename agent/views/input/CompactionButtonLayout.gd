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
	attach_to_inner()
	button.setup()
	pass


func attach_to_inner() -> void:
	if button.get_parent() == inner:
		return
	if button.get_parent() == null:
		inner.add_child(button)
	else:
		button.reparent(inner)
	# Both add_child and reparent append the ring. Move it before the bar only on arrival.
	inner.move_child(button, actions_bar.get_index())
	button.layout_mode = 1
	button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.grow_vertical = Control.GROW_DIRECTION_BOTH
	button.custom_minimum_size = Vector2.ZERO
	button.size_flags_horizontal = Control.SIZE_FILL
	button.size_flags_vertical = Control.SIZE_FILL
	pass


func attach_to_actions_bar() -> void:
	if button.get_parent() != actions_bar:
		button.reparent(actions_bar)
		actions_bar.move_child(button, 0)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = ControlSize.square(ControlSize.sm)
	pass


## Measure the destination even while the model controls are hidden at the start of expansion.
func expanded_offsets() -> Rect2:
	var bottom := Margin.ma_1 + (ControlSize.md - ControlSize.sm) * 0.5
	var from_right := float(Margin.ma_1)
	var gap := actions_bar.get_theme_constant("separation")
	for action: Control in actions_bar.get_children():
		if action != button:
			from_right += action.get_combined_minimum_size().x + gap
	var size := ControlSize.square(ControlSize.sm)
	return Rect2(Vector2(-from_right, -bottom) - size, size)


func collapsed_center() -> Vector2:
	return -Vector2.ONE * (Margin.ma_1 + ControlSize.md * 0.5)


## The ring's inner edge touches the painted send disc.
func collapsed_offsets() -> Rect2:
	var diameter := ControlSize.md * SendButtonEffect.DISC_RADIUS * 2.0
	diameter += ControlSize.border_lg + Margin.ma_1 * 2.0
	var size := Vector2.ONE * diameter
	return Rect2(collapsed_center() - size * 0.5, size)


func apply_offsets(rect: Rect2) -> void:
	offsets = rect
	button.offset_left = offsets.position.x
	button.offset_top = offsets.position.y
	button.offset_right = offsets.end.x
	button.offset_bottom = offsets.end.y
	pass


## Keep both endpoints in inner bottom-right anchor space.
func begin_transition(expanding: bool) -> void:
	# Capture the current row position before hiding the selectors or reversing a fold.
	if button.get_parent() == actions_bar and inner.is_inside_tree():
		var rect := button.get_global_rect()
		offsets = Rect2(rect.position - inner.get_global_rect().end, rect.size)
	elif not offsets.has_area():
		offsets = collapsed_offsets() if expanding else expanded_offsets()
	attach_to_inner()
	apply_offsets(offsets)
	start_offsets = offsets
	target_offsets = expanded_offsets() if expanding else collapsed_offsets()
	button.set_passive(true)
	pass


func layout(expanded: bool) -> void:
	if expanded:
		attach_to_actions_bar()
	else:
		attach_to_inner()
		apply_offsets(collapsed_offsets())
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
	var distance := offsets.get_center().distance_to(collapsed_center())
	var seated := 1.0 - smoothstep(0.0, Margin.ma_2, distance)
	var separate := smoothstep(ControlSize.md, ControlSize.xl * 1.5, distance)
	button.self_modulate.a = maxf(seated, separate)
	pass
