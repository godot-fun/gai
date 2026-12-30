extends RefCounted


static func visual_type_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.PIANO_RHYTHM)
	assert(effect.get_script() == PianoRhythm)
	effect.free()
	pass


func impact_builds_harmonic_ribbons_test() -> void:
	var burst := PianoEnergyBurst.new()
	burst.setup(Vector2(200.0, 120.0), Color(0.12, 0.96, 0.78), 0.42, 0.85)
	assert(burst.ribbons.size() >= 2)
	assert(burst.particles.size() >= 10)
	assert(burst.ribbons[0].length > 0.0)
	burst.free()
	pass


func process_consumes_transcript_sentence_test() -> void:
	var session := AgentSessionStore.create_session()
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_USER, ChatEntry.TITLE_USER, ""))
	session.chat_entries.append(ChatEntry.new(ChatEntry.KIND_AGENT, ChatEntry.TITLE_AGENT, "A complete answer."))
	ChatEntryCursor.remove_session(session.id)
	RuntimeManager.get_or_create_runtime(session.id)
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.visible = true
	effect._process(0.0)
	assert(effect.notes.size() == 1)
	assert(effect.notes[0].sentence_text == "A complete answer.")
	assert(effect.notes[0].entry_kind == ChatEntry.KIND_AGENT)
	effect.free()
	RuntimeManager.remove_runtime(session.id)
	AgentSessionStore.sessions.remove(session.id)
	ChatEntryCursor.remove_session(session.id)
	pass


func tool_events_generate_one_note_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_tool_execution_start(1, "tool-piano", "read_file", {})
	assert(effect.notes.size() == 1)
	assert(effect.notes[0].kind == effect.NoteKind.TOOL_RUNNING)
	effect.free()
	pass


func white_key_lanes_are_one_to_one_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.ensure_layout()
	var key_width := effect.size.x / float(PianoRhythm.WHITE_KEY_COUNT)
	for lane in range(PianoRhythm.WHITE_KEY_COUNT):
		assert(is_equal_approx(effect.key_center_for_lane(lane), (float(lane) + 0.5) * key_width))
	effect.free()
	pass


func keyboard_covers_toolbar_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	assert(is_zero_approx(effect.keyboard_rect().position.y))
	effect.free()
	pass


func rising_note_hits_top_keyboard_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.spawn_note(2, effect.NoteKind.ANSWER)
	effect.notes[0].y = effect.hit_y() + 1.0
	effect.visible = true
	effect._process(0.1)
	assert(effect.notes[0].state == effect.NoteState.HIT)
	assert(effect.key_glows[2] > 0.0)
	effect.free()
	pass


func failed_tool_uses_error_note_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.on_tool_execution_end(1, "tool-piano", "read_file", AgentToolResult.error("no access"))
	assert(effect.notes.size() == 1)
	assert(effect.notes[0].kind == effect.NoteKind.TOOL_FAILED)
	assert(effect.note_color_for_note(effect.notes[0]) == VisualColor.appearance_color(Colors.error))
	effect.free()
	pass


func successful_tool_uses_success_color_test() -> void:
	var effect := PianoRhythm.new()
	var note := effect.PianoNote.new()
	note.kind = effect.NoteKind.TOOL_SUCCESS
	assert(effect.note_color_for_note(note) == VisualColor.appearance_color(Colors.success))
	effect.free()
	pass


func text_note_uses_source_entry_color_test() -> void:
	var effect := PianoRhythm.new()
	var note := effect.PianoNote.new()
	note.kind = effect.NoteKind.ANSWER
	note.entry_kind = ChatEntry.KIND_THINKING
	assert(effect.note_color_for_note(note) == ChatEntryCursor.color_for_entry_kind(note.entry_kind))
	note.entry_kind = ChatEntry.KIND_WEB_RESULT
	assert(effect.note_color_for_note(note) == ChatEntryCursor.color_for_entry_kind(note.entry_kind))
	effect.free()
	pass


func floating_line_rises_and_fades_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	var note := effect.PianoNote.new()
	note.lane = 2
	note.kind = effect.NoteKind.ANSWER
	note.sentence_text = "Floating melody text."
	note.weight = 0.5
	var origin := Vector2(effect.key_center_for_lane(note.lane), effect.hit_y())
	effect.spawn_floating_line("Floating melody text.", origin, effect.note_color_for_note(note))
	assert(effect.floating_lines.size() == 1)
	var start_y := effect.floating_lines[0].position.y
	effect._process(0.5)
	assert(effect.floating_lines[0].position.y < start_y)
	effect._process(effect.FLOAT_LINE_LIFE)
	assert(effect.floating_lines.is_empty())
	effect.free()
	pass


func floating_line_fades_before_leaving_the_top_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	effect.spawn_floating_line("Rising melody text.", Vector2(200.0, effect.hit_y()), Color.WHITE)
	var line: PianoRhythm.FloatingLine = effect.floating_lines[0]
	assert(line.life <= PianoRhythm.FLOAT_LINE_LIFE)
	# The line must reach zero alpha inside the overlay instead of being clipped by the top edge.
	assert(effect.hit_y() - line.life * PianoRhythm.FLOAT_LINE_SPEED >= 0.0)
	effect.free()
	pass


func sentence_weight_drives_speed_and_font_band_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	var short_text := "短。"
	var long_text := "A longer sentence gives the note more weight across speed, particles, and floating text."
	var short_weight := effect.weight_for_sentence(short_text, effect.NoteKind.ANSWER)
	var long_weight := effect.weight_for_sentence(long_text, effect.NoteKind.ANSWER)
	assert(long_weight > short_weight)
	assert(effect.rise_seconds_for_weight(long_weight) < effect.rise_seconds_for_weight(short_weight))
	var soft := effect.PianoNote.new()
	soft.weight = short_weight
	var hard := effect.PianoNote.new()
	hard.weight = long_weight
	var soft_band := effect.floating_font_band_for_note(soft)
	var hard_band := effect.floating_font_band_for_note(hard)
	assert(hard_band.x > soft_band.y)
	assert(hard_band.y - hard_band.x > soft_band.y - soft_band.x)
	effect.free()
	pass


func rest_note_impact_skips_floating_line_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	var note := effect.PianoNote.new()
	note.is_rest = true
	effect.spawn_floating_line_on_impact(note)
	assert(effect.floating_lines.is_empty())
	effect.free()
	pass


func full_note_capacity_keeps_visible_notes_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280.0, 720.0)
	for index in range(PianoRhythm.MAX_NOTES):
		effect.spawn_note(index % PianoRhythm.WHITE_KEY_COUNT, effect.NoteKind.ANSWER)
	var first_note := effect.notes[0]
	effect.spawn_note(0, effect.NoteKind.ANSWER)
	assert(effect.notes.size() == PianoRhythm.MAX_NOTES)
	assert(effect.notes[0] == first_note)
	effect.free()
	pass


func stem_direction_follows_pitch_test() -> void:
	assert(MusicNotationRenderer.stem_points_up(PackedInt32Array([-1])))
	assert(not MusicNotationRenderer.stem_points_up(PackedInt32Array([1])))
	assert(not MusicNotationRenderer.stem_points_up(PackedInt32Array([0])))
	# The head farthest from the middle line decides, so a low chord keeps the stem up.
	assert(MusicNotationRenderer.stem_points_up(PackedInt32Array([-4, 0, 3])))
	assert(not MusicNotationRenderer.stem_points_up(PackedInt32Array([0, 5])))
	pass


func chord_heads_merge_base_step_without_duplicates_test() -> void:
	var note := MusicNotationRenderer.Note.new()
	note.step = 0
	note.chord_steps = PackedInt32Array([0, 4])
	var steps := MusicNotationRenderer.chord_steps_for(note)
	assert(steps.size() == 2)
	assert(steps[0] == 0)
	assert(steps[1] == 4)
	var heads := MusicNotationRenderer.layout_heads(steps, Vector2.ZERO, MusicNotationRenderer.HEAD_WIDTH)
	assert(heads.size() == 2)
	assert(is_equal_approx(heads[0].y - heads[1].y, MusicNotationRenderer.STEP * 4.0))
	pass


func second_interval_splits_heads_horizontally_test() -> void:
	var steps := PackedInt32Array([0, 1])
	var heads := MusicNotationRenderer.layout_heads(steps, Vector2.ZERO, MusicNotationRenderer.HEAD_WIDTH)
	assert(is_equal_approx(heads[1].x, MusicNotationRenderer.HEAD_WIDTH * 0.62))
	pass


func glyph_bottom_clears_stems_and_dynamics_test() -> void:
	var down_stem := MusicNotationRenderer.Note.new()
	assert(MusicNotationRenderer.glyph_bottom(down_stem) >= MusicNotationRenderer.STEM_LENGTH)
	var low_chord := MusicNotationRenderer.Note.new()
	low_chord.chord_steps = PackedInt32Array([-3])
	var up_stem := MusicNotationRenderer.Note.new()
	up_stem.step = -1
	assert(MusicNotationRenderer.glyph_bottom(low_chord) > MusicNotationRenderer.glyph_bottom(up_stem))
	var with_dynamic := MusicNotationRenderer.Note.new()
	with_dynamic.step = -1
	with_dynamic.dynamic_mark = "p"
	assert(MusicNotationRenderer.glyph_bottom(with_dynamic) > MusicNotationRenderer.glyph_bottom(up_stem))
	pass


func resize_keeps_flight_time_and_impact_anchor_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	var note := effect.spawn_note(12, effect.NoteKind.ANSWER, "", "半途改变窗口大小。")
	var time := effect.rise_seconds_for_weight(note.weight)
	effect.advance_animation(time * 0.45)
	var height := (note.y - effect.hit_y()) / effect.staff.span.y
	effect.size = Vector2(720, 480)
	effect.advance_animation(0.0)
	assert(is_equal_approx(height, (note.y - effect.hit_y()) / effect.staff.span.y))
	effect.advance_animation(time * 0.54)
	assert(note.state == effect.NoteState.RISING)
	effect.advance_animation(time * 0.02)
	assert(note.state == effect.NoteState.HIT)
	effect.size = Vector2(2560, 1440)
	effect.advance_animation(0.0)
	assert(note.visual.position.is_equal_approx(Vector2(effect.key_center_for_lane(12), effect.hit_y())))
	assert(effect.staff.marks.size() == 1)
	effect.free()
	pass


func large_windows_scale_the_score_and_limit_the_surface_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1920, 1080)
	effect.ensure_layout()
	var height := effect.hit_y()
	var unit := effect.staff.unit
	effect.size = Vector2(3840, 1080)
	effect.ensure_layout()
	assert(is_equal_approx(effect.hit_y(), height))
	effect.size = Vector2(3840, 2160)
	effect.ensure_layout()
	assert(effect.hit_y() > height * 1.65)
	assert(effect.staff.unit > unit * 1.65)
	var pixels := effect.stage.surface.size
	assert(pixels == Vector2i(3200, 1800))
	var center := Vector2(effect.key_center_for_lane(8), effect.hit_y())
	assert((center * effect.stage.canvas.scale).is_equal_approx(center * Vector2(pixels) / effect.size))
	effect.free()
	pass


func dense_phrase_uses_distinct_lanes_and_bounded_history_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	var occupied := {}
	for i in PianoRhythm.MAX_NOTES:
		var note := effect.request_note(effect.NoteKind.ANSWER)
		assert(not occupied.has(note.lane))
		occupied[note.lane] = true
	effect.advance_animation(2.0)
	assert(effect.staff.marks.size() <= effect.staff.MARK_COUNT)
	assert(effect.staff.strikes.size() == effect.staff.STRIKE_COUNT)
	effect.advance_animation(effect.staff.MARK_LIFE + 0.1)
	assert(effect.notes.is_empty() and effect.staff.marks.is_empty())
	assert(effect.key_glows.max() == 0.0)
	effect.free()
	pass


func caption_bounds_and_collision_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(720, 480)
	var start := Vector2(0.0, effect.hit_y())
	effect.spawn_floating_line("一段很长的文字".repeat(500), start, Color.WHITE)
	effect.spawn_floating_line("Same space", start, Color.WHITE)
	effect.spawn_floating_line("The far side", Vector2(effect.size.x, start.y), Color.WHITE)
	assert(effect.floating_lines.size() == 2)
	assert(effect.floating_lines[0].text.ends_with("…"))
	for line in effect.floating_lines:
		assert(line.position.x - 0.5 * line.width >= 0.0)
		assert(line.position.x + 0.5 * line.width <= effect.size.x)
	effect.advance_animation(0.35)
	effect.spawn_floating_line("Clear now", start, Color.WHITE)
	assert(effect.floating_lines.size() == 3)
	effect.free()
	pass


func resize_reflows_caption_without_restarting_it_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1920, 1080)
	var start := Vector2(effect.size.x * 0.33, effect.hit_y())
	effect.spawn_floating_line("月光落在琴键上。".repeat(8), start, Color.WHITE)
	effect.advance_animation(0.54)
	var line := effect.floating_lines[0]
	var old_width := line.width
	var progress := line.age / line.life
	effect.size = Vector2(580, 480)
	effect.advance_animation(0.0)
	assert(effect.floating_lines.size() == 1)
	assert(line == effect.floating_lines[0] and line.width < old_width)
	assert(is_equal_approx(line.age / line.life, progress))
	assert(is_equal_approx(line.position.x, effect.size.x * 0.33))
	assert(line.position.y < effect.hit_y())
	effect.free()
	pass


func short_tool_changes_the_flying_chord_once_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	effect.on_tool_execution_start(4, "fast", "read_file", {})
	var note := effect.notes[0]
	effect.advance_animation(0.07)
	effect.on_tool_execution_end(4, "fast", "read_file", AgentToolResult.error("failed"))
	assert(effect.notes.size() == 1 and effect.notes[0] == note)
	assert(not note.sustained and note.kind == effect.NoteKind.TOOL_FAILED)
	effect.advance_animation(0.75)
	assert(note.state == effect.NoteState.HIT and effect.staff.marks.size() == 1)
	assert(not note.visual.held)
	effect.free()
	pass


func sustained_tools_are_scoped_by_session_and_call_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	effect.on_tool_execution_start(1, "shared", "read", {})
	effect.on_tool_execution_start(2, "shared", "read", {})
	var first := effect.notes[0]
	var second := effect.notes[1]
	effect.advance_animation(2.0)
	effect.advance_animation(8.0)
	assert(first.visual.held and second.visual.held)
	assert(first.visual.burst == null and second.visual.burst == null)
	assert(effect.keyboard.voices[second.lane].a > 0.0)
	effect.on_session_detached(1)
	effect.advance_animation(0.01)
	assert(effect.notes.size() == 1 and effect.notes[0] == second)
	effect.on_tool_execution_end(2, "shared", "read", AgentToolResult.ok("ok"))
	assert(not second.sustained and not second.visual.held)
	assert(second.kind == effect.NoteKind.TOOL_SUCCESS and second.visual.burst != null)
	assert(effect.key_glows[second.lane] == 1.0)
	effect.advance_animation(PianoRhythm.HIT_LINGER_SECONDS + 0.1)
	assert(effect.notes.is_empty())
	effect.free()
	pass


func overlapping_tools_leave_room_for_transcript_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	for i in PianoRhythm.MAX_SUSTAIN + 3:
		effect.on_tool_execution_start(5, str(i), "read", {})
	effect.advance_animation(2.0)
	effect.advance_animation(2.0)
	assert(effect.notes.size() == PianoRhythm.MAX_SUSTAIN)
	var note := effect.request_note(effect.NoteKind.ANSWER, "", "Room for one more.")
	assert(note != null)
	effect.free()
	pass


func streaming_fragments_only_drive_the_swell_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	effect.on_agent_start(10)
	effect.on_message_update(10, "A fragment in progress", OpenAiClient.STREAM_KIND_CONTENT)
	effect.advance_animation(0.05)
	assert(effect.notes.is_empty() and effect.swell > 0.0)
	effect.advance_animation(1.0)
	assert(is_zero_approx(effect.swell))
	effect.free()
	pass


func input_height_keeps_mask_and_notes_stable_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var viewport := SimulateAgent.create_visual_viewport(tree.root, Vector2i(1600, 960))
	var host := VisualControl.new()
	viewport.add_child(host)
	var effect := PianoRhythm.new()
	host.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_process(false)
	effect.on_agent_start(1)
	assert(effect.captions.top >= AgentLayout.toolbar_height)
	var lane := 16
	var note := effect.spawn_note(lane, effect.NoteKind.ANSWER)
	effect.advance_animation(0.35)
	var before := note.visual.position
	AgentEvents.events.chat_input_height_changed.emit(345.0)
	effect.advance_animation(0.0)
	assert(is_equal_approx(effect.stage.paint.get_shader_parameter(&"safe_edge"), (960.0 - effect.BOTTOM_SAFE_SPACE) / 960.0))
	assert(note.visual.position.is_equal_approx(before))
	AgentEvents.events.chat_input_height_changed.emit(0.0)
	assert(is_equal_approx(effect.stage.paint.get_shader_parameter(&"safe_edge"), (960.0 - effect.BOTTOM_SAFE_SPACE) / 960.0))
	var start := Vector2(effect.key_center_for_lane(lane), effect.hit_y())
	effect.spawn_floating_line("Over the keys.", start, Color.WHITE)
	assert(effect.floating_lines.size() == 1)
	var line := effect.floating_lines[0]
	assert(start.y - line.life * effect.captions.speed - line.font_size >= effect.captions.top)
	viewport.free()
	pass


## Exercise the same stop/restart ordering as a queued run in VisualControl.
func new_run_interrupts_the_coda_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var host := VisualControl.new()
	tree.root.add_child(host)
	var effect := PianoRhythm.new()
	host.current_effect = effect
	host.add_child(effect)
	effect.set_process(false)
	effect.set_visual_visible(true, false)
	effect.on_agent_start(17)
	assert(effect.stage.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(effect.stage.surface.gui_disable_input)
	effect.on_tool_execution_start(17, "first", "read", {})
	host.on_session_stop(17, "")
	effect.advance_animation(0.63)
	assert(effect.ending and effect.staff.marks.size() == 1)
	assert(effect.sea.visible and effect.sea.shoal.visible and effect.sea.in_app)
	host.on_agent_start(18)
	assert(effect.visible and not effect.ending and is_zero_approx(effect.coda_time))
	assert(effect.notes.is_empty() and effect.staff.marks.is_empty())
	effect.advance_animation(PianoRhythm.CODA_SECONDS)
	assert(effect.visible and not host.finishing and effect.fade_tween == null)
	effect.strike(effect.spawn_note(23, effect.NoteKind.ANSWER))
	assert(effect.staff.visible and effect.staff.marks.size() == 1)
	host.on_session_stop(18, "error")
	effect.advance_animation(PianoRhythm.CODA_SECONDS)
	assert(effect.failed and not effect.ending and effect.fade_tween != null)
	assert(not effect.staff.visible and effect.staff.marks.is_empty())
	assert(not effect.sea.visible and effect.stage.paint.get_shader_parameter(&"resolve") == 1.0)
	host.on_agent_start(19)
	assert(effect.staff.visible and not effect.failed and effect.visible)
	assert(effect.sea.visible and effect.sea.splash_cursor == 0)
	host.free()
	pass


func projected_keyboard_covers_all_88_pitches_test() -> void:
	var effect := PianoRhythm.new()
	var keys := effect.keyboard
	for extent: Vector2 in [Vector2(680, 480), Vector2(1920, 1080), Vector2(3440, 1440), Vector2(3840, 2160)]:
		effect.size = extent
		effect.ensure_layout()
		var expected := 21
		for lane in effect.WHITE_KEY_COUNT:
			assert(keys.midi_note(lane, 0) == expected)
			var white := Vector2(effect.key_center_for_lane(lane), effect.hit_y())
			assert(keys.key_at(white) == Vector2i(lane, 0))
			expected += 1
			if not keys.has_black(lane):
				continue
			assert(keys.midi_note(lane, 1) == expected)
			assert(keys.midi_note(lane + 1, -1) == expected)
			var tip := keys.black_tip(lane)
			assert(keys.key_at(tip) == Vector2i(lane, 1))
			assert(keys.key_at(tip - Vector2(0, 1)) == Vector2i(lane, 1))
			assert(keys.key_at(tip + Vector2(0, 1)).y == 0)
			expected += 1
		assert(expected == 109)
	effect.free()
	pass


func accidentals_strike_the_raised_key_and_lunar_pitch_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1920, 1080)
	# C sharp, B natural (no raised key to its right), and B flat.
	var sharp := effect.spawn_note(23, effect.NoteKind.ANSWER, "", "x".repeat(140))
	var natural := effect.spawn_note(29, effect.NoteKind.ANSWER, "", "x".repeat(140))
	var flat := effect.spawn_note(15, effect.NoteKind.ANSWER, "", "Hi.")
	assert(sharp.seam == 23 and sharp.notation.accidental == 1)
	assert(natural.seam == -1 and natural.notation.accidental == 0)
	assert(flat.seam == 14 and flat.notation.accidental == -1)
	effect.advance_animation(1.0)
	assert(sharp.visual.position.is_equal_approx(effect.keyboard.black_tip(23)))
	assert(is_equal_approx(natural.visual.position.y, effect.hit_y()))
	assert(effect.keyboard.black_voices[23].a > 0.0 and effect.key_glows[23] == 0.0)
	assert(effect.key_glows[29] > 0.0)
	assert(is_equal_approx(effect.staff.strikes[1].w, TAU / 12.0))
	var raised := effect.staff.marks[-1].notation
	assert(raised.accidental == 1 and raised.dotted)
	effect.size = Vector2(960, 610)
	effect.advance_animation(0.0)
	assert(sharp.visual.position.is_equal_approx(effect.keyboard.black_tip(23)))
	effect.advance_animation(0.94)
	assert(flat.visual.position.is_equal_approx(effect.keyboard.black_tip(14)))
	assert(effect.keyboard.black_voices[14].a > 0.0)
	var lowered := effect.staff.marks[-1].notation
	assert(lowered.accidental == -1 and lowered.staccato)
	effect.advance_animation(effect.HIT_LINGER_SECONDS)
	assert(effect.keyboard.black_voices[14].a == 0.0)
	effect.free()
	pass


func breach_time_is_independent_of_the_frame_step_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1600, 900)
	var note := effect.spawn_note(17, effect.NoteKind.ANSWER)
	var splash := 1.0 - effect.Sea.SURFACE
	var x := effect.flight_x(note, splash) / effect.size.x
	effect.advance_animation(0.6)
	assert(effect.sea.spray.visible and effect.sea.splash_cursor == 1)
	var event := effect.sea.splashes[0]
	assert(is_equal_approx(event.x, x) and event.y > 0.0 and event.y < 0.6)
	effect.on_agent_start(17)
	assert(not effect.sea.spray.visible and effect.sea.splashes[0] == Vector4.ZERO)
	effect.spawn_note(17, effect.NoteKind.ANSWER)
	for frame in 36:
		effect.advance_animation(1.0 / 60.0)
	assert(effect.sea.splash_cursor == 1)
	assert(effect.sea.splashes[0].is_equal_approx(event))
	effect.advance_animation(3.0)
	assert(not effect.sea.spray.visible)
	effect.free()
	pass


func no_spray_for_a_rest_and_bounded_splash_history_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1280, 720)
	effect.spawn_note(14, effect.NoteKind.REASONING)
	effect.advance_animation(1.0)
	assert(effect.sea.splash_until == 0.0 and not effect.sea.spray.visible)
	for i in 2 * effect.Sea.SPLASH_COUNT + 1:
		effect.spawn_note(i, effect.NoteKind.ANSWER)
	effect.advance_animation(0.60)
	assert(effect.sea.splash_cursor == 1)
	assert(effect.sea.splashes.size() == effect.Sea.SPLASH_COUNT)
	assert(effect.sea.spray.multimesh.instance_count == effect.Sea.SPLASH_COUNT * effect.Sea.DROPLETS)
	effect.free()
	pass


func whale_surface_is_bounded_and_resizes_with_the_score_test() -> void:
	var effect := PianoRhythm.new()
	var sea := effect.sea
	for extent: Vector2 in [Vector2(0, 0), Vector2(720, 1280), Vector2(1280, 720), Vector2(3840, 2160), Vector2(5120, 1440)]:
		effect.size = extent
		effect.advance_animation(0.5)
		assert(sea.ocean.size.x > 0 and sea.ocean.size.x <= sea.WHALE_LIMIT)
		assert(sea.ocean.own_world_3d and sea.ocean.gui_disable_input)
		assert(sea.mouse_filter == Control.MOUSE_FILTER_IGNORE)
		assert(sea.animal.multimesh.instance_count == sea.PARTS)
		assert(sea.center.is_finite() and sea.moon.is_finite())
		assert(sea.center.x + 0.54 * sea.current < sea.size.x)
		if extent.y >= 160:
			var waterline := (effect.hit_y() + effect.staff.span.y * sea.HORIZON) / extent.y
			assert(is_equal_approx(effect.stage.paint.get_shader_parameter(&"sea_level"), waterline))
	effect.free()
	pass


func sea_uses_the_same_clock_and_resets_between_runs_test() -> void:
	var effect := PianoRhythm.new()
	effect.size = Vector2(1600, 900)
	effect.on_agent_start(1)
	assert(effect.sea.shoal.visible and not effect.sea.spray.visible)
	effect.advance_animation(2.0)
	assert(not effect.sea.shoal.visible)
	var initial := effect.sea.center
	effect.advance_animation(0.0)
	assert(initial.is_equal_approx(effect.sea.center))
	effect.strike(effect.spawn_note(4, effect.NoteKind.ANSWER))
	effect.advance_animation(0.15)
	for paint in effect.sea.paints:
		assert(is_equal_approx(paint.get_shader_parameter(&"clock"), effect.elapsed))
		assert(paint.get_shader_parameter(&"strikes")[0].is_equal_approx(effect.staff.strikes[0]))
	effect.on_agent_start(2)
	effect.advance_animation(2.0)
	assert(initial.is_equal_approx(effect.sea.center))
	assert(effect.sea.skin.get_shader_parameter(&"strikes")[0] == Vector4.ZERO)
	assert(effect.sea.sky.get_shader_parameter(&"resolve") == 0.0)
	effect.free()
	pass
