class_name StyleBoxCacheTest
extends Object


func shared_style_is_reused_test() -> void:
	StyleBoxCache.clear()
	var first := StyleBoxCache.get_shared(&"test.style", build_test_style)
	var second := StyleBoxCache.get_shared(&"test.style", build_test_style)
	assert(first.get_instance_id() == second.get_instance_id())
	StyleBoxCache.clear()
	pass


func clear_forces_rebuild_test() -> void:
	StyleBoxCache.clear()
	var first := StyleBoxCache.get_shared(&"test.style", build_test_style)
	StyleBoxCache.clear()
	var second := StyleBoxCache.get_shared(&"test.style", build_test_style)
	assert(first.get_instance_id() != second.get_instance_id())
	StyleBoxCache.clear()
	pass


func supports_style_box_subclasses_test() -> void:
	StyleBoxCache.clear()
	var first := StyleBoxCache.get_shared(&"test.empty", build_empty_style)
	var second := StyleBoxCache.get_shared(&"test.empty", build_empty_style)
	assert(first is StyleBoxEmpty)
	assert(first.get_instance_id() == second.get_instance_id())
	StyleBoxCache.clear()
	pass


func ui_scale_change_clears_cache_test() -> void:
	var saved_scale := DisplayScale.get_ui_scale()
	var changed_scale := 1.05 if not is_equal_approx(saved_scale, 1.05) else 1.0
	StyleBoxCache.clear()
	var first := StyleBoxCache.get_shared(&"test.scale_style", build_test_style)
	DisplayScale.set_ui_scale(changed_scale)
	var second := StyleBoxCache.get_shared(&"test.scale_style", build_test_style)
	assert(first.get_instance_id() != second.get_instance_id())
	DisplayScale.set_ui_scale(saved_scale)
	StyleBoxCache.clear()
	pass


func theme_color_lifecycle_order_test() -> void:
	var original := ThemeColor.theme_color
	var alternate := Color("#ff5c8a") if original != Color("#ff5c8a") else Color("#35c2a0")
	var phases: Array[String] = []
	var on_changing := func() -> void: phases.append("changing")
	var on_ready := func() -> void: phases.append("ready")
	var on_changed := func() -> void: phases.append("changed")
	AgentEvents.events.theme_color_changing.connect(on_changing)
	AgentEvents.events.theme_color_change_ready.connect(on_ready)
	AgentEvents.events.theme_color_changed.connect(on_changed)
	ThemeColor.set_theme_color(alternate)
	AgentEvents.events.theme_color_changing.disconnect(on_changing)
	AgentEvents.events.theme_color_change_ready.disconnect(on_ready)
	AgentEvents.events.theme_color_changed.disconnect(on_changed)
	assert(phases == ["changing", "ready", "changed"])
	ThemeColor.set_theme_color(original)
	pass


static func build_test_style() -> StyleBoxFlat:
	return StyleBoxFlat.new()


static func build_empty_style() -> StyleBox:
	return StyleBoxEmpty.new()
