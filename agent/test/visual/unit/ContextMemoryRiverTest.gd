extends RefCounted


static func context_usage_test() -> void:
	# The river reads the session's ratio, so it uses the profile's context window rather than a
	# gauge constant of its own.
	var session := AgentSessionStore.create_session()
	session.usage.prompt_tokens = ModelSetting.get_context_window(session.model) / 2
	var effect := ContextMemoryRiver.new()
	effect.on_message_complete(session.id, OpenAiUsage.new())
	assert(is_equal_approx(effect.usage_ratio, 0.5))
	AgentSessionStore.sessions.remove(session.id)
	effect.free()
	pass


static func message_complete_drains_burst_agent_sentences_test() -> void:
	var session := AgentSessionStore.create_session()
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, "Prompt."))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "First answer. Second answer. Third answer."))
	ChatEntryCursor.remove_session(session.id)
	var effect := ContextMemoryRiver.new()
	for index in range(ContextMemoryRiver.MAX_ITEMS):
		effect.add_item(ContextMemoryRiver.StreamType.THINKING, "Busy")
	var usage := OpenAiUsage.new()
	effect.on_message_complete(session.id, usage)
	var cursor := ChatEntryCursor.get_or_create_cursor(session.id)
	assert(cursor.chat_entry_index == session.chat_entries.size() - 1)
	assert(cursor.entry_char_index == session.chat_entries[-1].body.length())
	AgentSessionStore.sessions.remove(session.id)
	ChatEntryCursor.remove_session(session.id)
	effect.free()
	pass


static func delivered_item_expires_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000.0, 600.0)
	effect.add_item(ContextMemoryRiver.StreamType.USER, "USER")
	effect.visible = true
	effect._process(10.0)
	assert(effect.items.is_empty())
	effect.free()
	pass


static func saturated_stream_preserves_in_flight_items_test() -> void:
	var effect := ContextMemoryRiver.new()
	for index in range(ContextMemoryRiver.MAX_ITEMS):
		effect.add_item(ContextMemoryRiver.StreamType.USER, "USER")
	var oldest := effect.items[0]
	effect.add_item(ContextMemoryRiver.StreamType.USER, "NEW")
	assert(effect.items.size() == ContextMemoryRiver.MAX_ITEMS)
	assert(effect.items[0] == oldest)
	effect.free()
	pass


static func absorption_ripple_spread_follows_label_width_test() -> void:
	assert(is_equal_approx(ContextMemoryRiver.absorption_ripple_spread(0.0), ContextMemoryRiver.ABSORPTION_RIPPLE_SPREAD_MIN))
	assert(ContextMemoryRiver.absorption_ripple_spread(80.0) > ContextMemoryRiver.absorption_ripple_spread(20.0))
	assert(is_equal_approx(ContextMemoryRiver.absorption_ripple_spread(400.0), ContextMemoryRiver.ABSORPTION_RIPPLE_SPREAD_MAX))
	pass


static func arrival_immediately_spawns_one_output_mote_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.add_item(ContextMemoryRiver.StreamType.TOOL, "READ")
	var item: ContextMemoryRiver.StreamItem = effect.items.pop_front()
	effect.add_absorption_effect(item)
	assert(effect.output_motes.size() == 1)
	assert(is_equal_approx(effect.output_motes[0].trail_length, ContextMemoryRiver.OUTPUT_TRAIL_MIN_LENGTH))
	effect.free()
	pass


static func text_fades_only_after_lens_center_test() -> void:
	assert(is_equal_approx(ContextMemoryRiver.center_fade_alpha(499.0, 500.0), 1.0))
	assert(is_equal_approx(ContextMemoryRiver.center_fade_alpha(500.0, 500.0), 1.0))
	assert(ContextMemoryRiver.center_fade_alpha(527.0, 500.0) < 1.0)
	assert(is_zero_approx(ContextMemoryRiver.center_fade_alpha(554.0, 500.0)))
	pass


static func output_starts_at_ring_right_edge_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000.0, 600.0)
	var center := effect.size * 0.5
	var start := effect.output_spiral_position(0.0, 0.0, center)
	assert(is_equal_approx(start.x, center.x + ContextMemoryRiver.CONTEXT_RING_RADIUS))
	assert(is_equal_approx(start.y, center.y))
	effect.free()
	pass


static func aperture_matches_output_across_window_sizes_test() -> void:
	var effect := ContextMemoryRiver.new()
	var previous_radius := 0.0
	for viewport: Vector2 in [Vector2(400, 260), Vector2(1000, 600), Vector2(1280, 720), Vector2(1920, 1080)]:
		effect.size = viewport
		var center := viewport * 0.5
		var radius := effect.lens_radius()
		assert(radius > previous_radius)
		assert(radius * 2.4 < center.y)
		var start := effect.output_spiral_position(0.0, PI, center)
		assert(is_equal_approx(start.x - center.x, radius))
		assert(is_equal_approx(start.y, center.y))
		assert(is_equal_approx(start.x + effect.output_channel_length(center), viewport.x + ContextMemoryRiver.OUTPUT_OVERSCAN))
		previous_radius = radius
	effect.size = Vector2(3840, 2160)
	assert(is_equal_approx(effect.lens_radius(), previous_radius))
	effect.free()
	pass


static func intake_light_tracks_arrival_and_decays_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000, 600)
	effect.visible = true
	effect.add_item(ContextMemoryRiver.StreamType.FILE, "READ")
	var item := effect.items[0]
	item.speed = 1.0
	var peak := 0.0
	for frame in 240:
		effect._process(1.0 / 60.0)
		if item.absorption_triggered:
			break
		assert(effect.output_motes.is_empty())
		peak = maxf(peak, effect.intake_charge)
	assert(item.absorption_triggered and peak > 0.95)
	assert(effect.output_motes.size() == 1)
	assert(effect.intake_charge > 0.0)
	effect._process(0.35)
	assert(is_zero_approx(effect.intake_charge))
	effect.free()
	pass


static func output_trail_length_follows_input_width_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000.0, 600.0)
	effect.spawn_output_mote(40.0, 0.84)
	effect.spawn_output_mote(180.0, 1.16)
	assert(is_equal_approx(effect.output_motes[0].trail_length, ContextMemoryRiver.OUTPUT_TRAIL_MIN_LENGTH))
	assert(is_equal_approx(effect.output_motes[1].trail_length, 180.0))
	assert(is_equal_approx(effect.output_motes[0].speed, 0.84))
	assert(is_equal_approx(effect.output_motes[1].speed, 1.16))
	effect.spawn_output_mote(1000.0)
	# A wide phrase keeps its trace only as long as the visible output channel allows.
	var channel_length: float = effect.output_channel_length(effect.size * 0.5)
	assert(is_equal_approx(effect.output_motes[2].trail_length, channel_length))
	assert(effect.output_motes[2].trail_length < 1000.0)
	effect.free()
	pass


static func long_text_crosses_center_before_expiring_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000.0, 600.0)
	effect.visible = true
	effect.add_item(ContextMemoryRiver.StreamType.USER, "This deliberately long sentence must keep moving until every glyph crosses the center.")
	var item: ContextMemoryRiver.StreamItem = effect.items[0]
	for _frame in range(400):
		if item.absorption_triggered:
			break
		# Ambient decorative motes ripple on their own when they cross the center, and their
		# speeds are random. Drop them each frame so the count below can only come from this phrase.
		effect.decorative_motes.clear()
		effect._process(0.05)
	assert(item.absorption_triggered)
	assert(effect.items.has(item))
	assert(item_position_x(item, effect) >= effect.size.x * 0.5)
	assert(effect.absorption_effects.size() == 1)
	for _frame in range(400):
		if not effect.items.has(item):
			break
		effect._process(0.05)
	assert(not effect.items.has(item))
	assert(item.absorption_triggered)
	effect.free()
	pass


## The straight pass spends much less progress per screen pixel than the approach, so a
## step estimated on the approach side used to fling wide phrases across the lens and make
## the visible text collapse in a single frame.
static func long_text_keeps_constant_speed_through_lens_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000.0, 600.0)
	effect.visible = true
	effect.add_item(ContextMemoryRiver.StreamType.USER, "This deliberately long sentence keeps every glyph evenly spaced while it slides through the lens and dissolves past the center.")
	var item: ContextMemoryRiver.StreamItem = effect.items[0]
	var center := effect.size * 0.5
	var delta := 1.0 / 60.0
	var frame_budget := delta * ContextMemoryRiver.INPUT_TRAVEL_SPEED * item.speed * 1.05
	var previous := effect.item_position(item.progress, item, center)
	var max_move := 0.0
	for _frame in range(2000):
		effect._process(delta)
		if not effect.items.has(item):
			break
		var position := effect.item_position(item.progress, item, center)
		max_move = maxf(max_move, previous.distance_to(position))
		previous = position
	assert(item.absorption_triggered)
	assert(max_move <= frame_budget)
	effect.free()
	pass


static func item_position_x(item: ContextMemoryRiver.StreamItem, effect: ContextMemoryRiver) -> float:
	return effect.item_position(item.progress, item, effect.size * 0.5).x


static func overlapping_labels_follow_the_same_fixed_path_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1000, 600)
	effect.visible = true
	for i in 2:
		effect.add_item(ContextMemoryRiver.StreamType.TOOL, "READ")
		var item := effect.items[i]
		item.source_y_ratio = 0.3
		item.curve_direction = 1.0
		item.speed = 1.0
	# Coincident phrases must retain both their timing and their individual traces.
	for frame in 90:
		effect._process(1.0 / 60.0)
		assert(effect.items.size() == 2)
		assert(is_equal_approx(effect.items[0].progress, effect.items[1].progress))
		assert(effect.items[0].path_history == effect.items[1].path_history)
	assert(effect.items[0].path_history.size() > 2)
	effect.free()
	pass


static func spiral_scales_with_window_and_stays_in_bounds_test() -> void:
	var effect := ContextMemoryRiver.new()
	var previous_span := 0.0
	for viewport: Vector2 in [Vector2(320, 220), Vector2(1100, 600), Vector2(1920, 1080)]:
		effect.size = viewport
		var center := viewport * 0.5
		var span := 0.0
		for sample in 101:
			var progress := float(sample) / 100.0
			var point := effect.output_spiral_position(progress, 0.0, center)
			assert(point.y > 0.0 and point.y < viewport.y)
			span = maxf(span, absf(point.y - center.y))
		assert(span > previous_span)
		previous_span = span
	effect.free()
	pass


static func output_wake_advances_and_clears_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1100, 600)
	var center := effect.size * 0.5
	effect.spawn_decorative_mote()
	effect.add_absorption_effect(effect.decorative_motes[0], false)
	effect.update_output_wake(center)
	assert(effect.output_wake.is_empty())
	effect.spawn_output_mote()
	effect.output_motes[0].progress = 0.2
	effect.update_output_wake(center)
	assert(effect.output_wake.size() == ContextMemoryRiver.OUTPUT_WAKE_SAMPLES)
	assert(effect.output_wake[0] > 0.0)
	var midpoint := ContextMemoryRiver.OUTPUT_WAKE_SAMPLES / 2
	assert(is_zero_approx(effect.output_wake[midpoint]))
	effect.output_motes[0].progress = 0.6
	effect.update_output_wake(center)
	assert(effect.output_wake[midpoint] > 0.9)
	assert(effect.output_wake[0] < effect.output_wake[midpoint])
	effect.is_ending = true
	effect.update_output_motes(ContextMemoryRiver.END_OUTPUT_SECONDS)
	effect.update_output_wake(center)
	assert(effect.output_wake.is_empty())
	assert(is_zero_approx(effect.output_density))
	effect.free()
	pass


static func simultaneous_outputs_share_light_without_stacking_test() -> void:
	var effect := ContextMemoryRiver.new()
	effect.size = Vector2(1100, 600)
	var center := effect.size * 0.5
	effect.spawn_output_mote()
	effect.output_motes[0].progress = 0.5
	effect.update_output_wake(center)
	var single := effect.output_wake.duplicate()
	var density := effect.output_density
	for i in ContextMemoryRiver.MAX_ITEMS - 1:
		effect.spawn_output_mote()
		effect.output_motes[-1].progress = 0.5
	effect.update_output_wake(center)
	assert(effect.output_wake == single)
	assert(effect.output_density > density)
	effect.free()
	pass
