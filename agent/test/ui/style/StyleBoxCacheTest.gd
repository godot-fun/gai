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


static func build_test_style() -> StyleBoxFlat:
	return StyleBoxFlat.new()
