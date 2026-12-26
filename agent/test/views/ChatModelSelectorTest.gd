extends RefCounted

## A wider persistent-mode label must reflow the actions row, so the context ring and model
## control move left with it.


func effort_label_reflows_the_actions_row_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var parent := Control.new()
	parent.size = Vector2(800, 80)
	tree.root.add_child(parent)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	bar.alignment = BoxContainer.ALIGNMENT_END
	bar.add_theme_constant_override("separation", Margin.ma_2)
	parent.add_child(bar)
	var ring := Control.new()
	ring.custom_minimum_size = Vector2(ControlSize.sm, ControlSize.sm)
	ring.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(ring)
	var selector := ChatModelSelector.new()
	selector.setup(bar)
	var send := Button.new()
	send.custom_minimum_size = Vector2(ControlSize.md, ControlSize.md)
	send.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(send)
	selector.model_button.text = "deepseek-flash  ▾"
	selector.reasoning_effort_button.text = "中  ▾"
	selector.layout(true)
	await tree.process_frame
	await tree.process_frame
	var short_ring_x := ring.global_position.x
	var short_model_x := selector.model_button.global_position.x
	selector.reasoning_effort_button.text = "持续 ∞  ▾"
	await tree.process_frame
	await tree.process_frame
	assert(ring.global_position.x < short_ring_x)
	assert(selector.model_button.global_position.x < short_model_x)
	parent.free()
	pass
