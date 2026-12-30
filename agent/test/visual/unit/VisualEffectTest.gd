extends RefCounted


static func combine_energy_clamps_inputs_and_saturates_test() -> void:
	assert(is_equal_approx(VisualEffect.combine_energy(0.6, 0.5), 0.8))
	assert(is_equal_approx(VisualEffect.combine_energy(-1.0, 0.4), 0.4))
	assert(is_equal_approx(VisualEffect.combine_energy(0.4, -1.0), 0.4))
	assert(VisualEffect.combine_energy(2.0, 0.5) == 1.0)
	assert(VisualEffect.combine_energy(0.5, 2.0) == 1.0)
	pass


static func stream_energy_scales_between_default_limits_test() -> void:
	assert(is_equal_approx(VisualEffect.stream_energy_for_length(1), 0.004))
	assert(is_equal_approx(VisualEffect.stream_energy_for_length(10), 0.018))
	assert(is_equal_approx(VisualEffect.stream_energy_for_length(1000), 0.045))
	pass


static func tool_anchor_is_stable_and_inside_body_test() -> void:
	for tool: String in ["grep", "shell", "read", "write"]:
		var anchor := VisualEffect.tool_anchor(tool)
		assert(anchor == VisualEffect.tool_anchor(tool))
		assert(anchor.x >= 0.18 and anchor.x <= 0.82)
		assert(anchor.y >= 0.26 and anchor.y <= 0.76)
	pass
