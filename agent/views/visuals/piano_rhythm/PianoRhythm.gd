class_name PianoRhythm
extends VisualEffect

## An inverted piano roll above the conversation. One sentence becomes one
## flight, key strike and fading mark on the staff. All layers share this clock.
const Stage := preload("PianoStage.gd")
const Sea := preload("PianoSea.gd")
const Keyboard := preload("PianoKeyboard.gd")
const Staff := preload("PianoStaff.gd")
const Captions := preload("PianoCaptions.gd")
const FloatingLine := Captions.FloatingLine
const WHITE_KEY_COUNT := 52
const MIN_KEYBOARD_HEIGHT := 84.0
const MAX_KEYBOARD_HEIGHT := 190.0
const BOTTOM_SAFE_SPACE := 112.0
const MAX_NOTES := 28
const MAX_SUSTAIN := 6
const HIT_LINGER_SECONDS := PianoEnergyBurst.LIFETIME
const FLOAT_LINE_SPEED := Captions.SPEED
const FLOAT_LINE_LIFE := Captions.LIFE
const FLOAT_FONT_SIZE_MIN := 12
const FLOAT_FONT_SIZE_MAX := 30
const SENTENCE_WEIGHT_CHARS := 140.0
const NOTE_RISE_SECONDS_MAX := 1.9
const NOTE_RISE_SECONDS_MIN := 0.9
const SENTENCE_INTERVAL := 0.14
const CODA_SECONDS := 1.25
# Interleave the two hands, then transpose the phrase without changing its intervals.
const PHRASE := [24, 12, 33, 19, 40, 28, 15, 36, 8, 30, 45, 21, 38, 10, 26, 17]
const TRANSPOSE := [0, -3, 2, -1]

enum NoteState { RISING, HIT }
enum NoteKind { ANSWER, REASONING, TOOL_RUNNING, TOOL_SUCCESS, TOOL_FAILED }

signal coda_finished


class PianoNote:
	var lane := 0
	var seam := -1
	var y := 0.0
	var speed := 0.0
	var acceleration := 0.0
	var state := NoteState.RISING
	var kind := NoteKind.ANSWER
	var label := ""
	var linger := 0.0
	var notation: MusicNotationRenderer.Note
	var is_rest := false
	var sentence_text := ""
	var entry_kind := ""
	var weight := 0.35
	var phase := 0.0
	var visual: PianoNoteVisual
	var session_id := 0
	var tool_call_id := ""
	var sustained := false


var stage := Stage.new()
var sea := Sea.new(stage.paint)
var keyboard := Keyboard.new()
var staff := Staff.new()
var captions := Captions.new()
var note_layer := Node2D.new()
var notes: Array[PianoNote] = []
var floating_lines := captions.lines
var key_glows: Array[float] = []
var key_colors: Array[Color] = []
var layout_size := -Vector2.ONE
var layout_scale := 1.0
var in_app := false
var melody_step := 0
var elapsed := 0.0
var next_sentence := 0.0
var stream_energy := 0.0
var swell := 0.0
var ending := false
var coda_time := 0.0
var failed := false


func _init() -> void:
	stage.name = "PianoStage"
	sea.name = "Nocturne"
	keyboard.name = "Keyboard"
	staff.name = "Staff"
	captions.name = "Captions"
	note_layer.name = "NoteLayer"
	add_child(stage)
	stage.canvas.add_child(staff)
	stage.canvas.add_child(sea)
	stage.canvas.add_child(keyboard)
	stage.canvas.add_child(captions)
	stage.canvas.add_child(note_layer)
	key_glows.resize(WHITE_KEY_COUNT)
	key_glows.fill(0.0)
	key_colors.resize(WHITE_KEY_COUNT)
	key_colors.fill(ThemeColor.accent_theme_color())
	pass


func _ready() -> void:
	super._ready()
	in_app = get_parent() is VisualControl
	captions.modulate.a = 0.62 if in_app else 1.0
	ensure_layout()
	pass


func fade_in_seconds() -> float:
	return 0.38


func on_agent_start(_session_id: int) -> void:
	# A queued run can take over during the final chord or the host's fade.
	if ending:
		ending = false
		coda_finished.emit()
	ensure_layout()
	for note in notes:
		note.visual.queue_free()
	notes.clear()
	captions.reset()
	key_glows.fill(0.0)
	key_colors.fill(keyboard.accent)
	staff.reset()
	sea.reset()
	melody_step = 0
	elapsed = 0.0
	next_sentence = 0.0
	stream_energy = 0.0
	swell = 0.0
	coda_time = 0.0
	failed = false
	sync_finale()
	advance_animation(0.0)
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	# Short fragments animate the strings without duplicating the eventual sentence.
	stream_energy = minf(1.0, stream_energy + 0.045 * sqrt(float(chunk.length())))
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	var note := request_note(NoteKind.TOOL_RUNNING, ToolVisualDisplay.upper_name(tool_name).left(10))
	if note == null:
		return
	note.session_id = session_id
	note.tool_call_id = tool_call_id
	note.sustained = true
	# Reserve space for the transcript even when tools run concurrently for a long time.
	var holds := 0
	for index in range(notes.size() - 1, -1, -1):
		var pending := notes[index]
		if pending.sustained:
			holds += 1
			if holds > MAX_SUSTAIN:
				release_tool(pending)
	pass


## Short calls change the chord in flight. A long-running call keeps its key
## depressed until the result plays a second stroke at that same pitch.
func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var kind := NoteKind.TOOL_FAILED if result.is_error else NoteKind.TOOL_SUCCESS
	for note in notes:
		if not note.sustained or note.session_id != session_id or note.tool_call_id != tool_call_id:
			continue
		release_tool(note)
		note.kind = kind
		note.weight = weight_for_sentence("", kind)
		note.notation = build_notation(note)
		if note.state == NoteState.RISING:
			note.visual.setup(note_color_for_note(note), note.notation, false, note.label, note.weight, note.phase)
			note.speed = maxf(note.speed, (note.y - hit_y()) / 0.69)
		else:
			note.visual.set_color(note_color_for_note(note))
			strike(note)
		return
	request_note(kind)
	pass


func release_tool(note: PianoNote) -> void:
	note.sustained = false
	note.visual.sustain(false)
	pass


func on_session_detached(session_id: int) -> void:
	for note in notes:
		if note.sustained and note.session_id == session_id:
			release_tool(note)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if not visible or not is_inside_tree() or ending:
		return
	ending = true
	failed = not error_message.is_empty()
	sync_finale()
	for note in notes:
		if note.sustained:
			release_tool(note)
		if note.state == NoteState.RISING:
			var time := 0.19 + 0.34 * (note.y - hit_y()) / staff.span.y
			note.speed = maxf(note.speed, (note.y - hit_y()) / time)
	await coda_finished
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	if not ending and is_zero_approx(coda_time):
		read_transcript()
	advance_animation(delta)
	pass


func read_transcript() -> void:
	if elapsed < next_sentence or notes.size() >= MAX_NOTES:
		return
	var sentence := ChatEntryCursor.take_next_sentence()
	if sentence.is_empty() or sentence.entry == null:
		next_sentence = elapsed + 0.06
		return
	var kind := NoteKind.REASONING if sentence.entry.kind == ChatEntry.KIND_THINKING else NoteKind.ANSWER
	request_note(kind, "", sentence.text.strip_edges(), sentence.entry.kind)
	next_sentence = elapsed + SENTENCE_INTERVAL
	pass


## This is the only time step for the keyboard, score, flights and their wakes.
func advance_animation(delta: float) -> void:
	ensure_layout()
	elapsed += delta
	stream_energy = move_toward(stream_energy, 0.0, delta * 1.4)
	var pressure := clampf(stream_energy + float(notes.size()) / 9.0, 0.0, 1.0)
	swell = move_toward(swell, pressure, delta * 2.0)
	if ending or coda_time > 0.0:
		coda_time += delta
	var resolve := smoothstep(0.38, CODA_SECONDS, coda_time)
	staff.advance(delta, elapsed, swell, resolve)
	for lane in WHITE_KEY_COUNT:
		key_glows[lane] = move_toward(key_glows[lane], 0.0, delta / 0.82)
	captions.advance(delta)
	for index in range(notes.size() - 1, -1, -1):
		var note := notes[index]
		if note.state == NoteState.RISING:
			var start_y := note.y
			var start_speed := note.speed
			note.y -= delta * (note.speed + 0.5 * note.acceleration * delta)
			note.speed += note.acceleration * delta
			var surface := hit_y() + staff.span.y * Sea.SURFACE
			if start_y > surface and note.y <= surface and not note.is_rest:
				# Solve the same accelerated flight at the water, even
				# when a late frame spans both the surface and the key.
				var distance := start_y - surface
				var crossing_speed := sqrt(start_speed * start_speed + 2.0 * note.acceleration * distance)
				var when := elapsed - delta + 2.0 * distance / (start_speed + crossing_speed)
				sea.breach(flight_x(note, 1.0 - Sea.SURFACE) / staff.span.x, when, note.weight, note.phase)
			if note.y <= hit_y():
				strike(note)
		else:
			note.linger = maxf(0.0, note.linger - delta)
			if note.linger <= 0.0 and not note.sustained:
				note.visual.queue_free()
				notes.remove_at(index)
				continue
		place_note(note, delta)
	sea.advance(elapsed, staff.motion, swell, resolve, staff.strikes)
	update_keyboard(resolve)
	if ending and coda_time >= CODA_SECONDS:
		ending = false
		coda_finished.emit()
	pass


func key_tip(note: PianoNote) -> Vector2:
	if note.seam >= 0:
		return keyboard.black_tip(note.seam)
	return Vector2(key_center_for_lane(note.lane), hit_y())


func flight_x(note: PianoNote, t: float) -> float:
	var sway := 29.0 * staff.unit * sin(t * PI) * sin(note.phase * TAU + t * 3.64)
	return key_tip(note).x + sway


func place_note(note: PianoNote, delta: float) -> void:
	var height := staff.span.y
	var t := clampf(1.0 - (note.y - hit_y()) / height, 0.0, 1.0)
	var release := 1.0 - note.linger / HIT_LINGER_SECONDS if note.state == NoteState.HIT else 0.0
	var rise := (hit_y() - key_tip(note).y) * smoothstep(0.67, 1.0, t)
	note.visual.position = Vector2(flight_x(note, t), note.y - rise)
	if note.label.is_empty():
		note.visual.rotation = 0.144 * sin(t * PI) * cos(note.phase * TAU + t * 3.64)
	note.visual.advance(delta, staff.unit, release)
	pass


func strike(note: PianoNote) -> void:
	note.y = hit_y()
	note.state = NoteState.HIT
	note.linger = HIT_LINGER_SECONDS
	note.visual.set_hit(note.phase, note.weight)
	note.visual.sustain(note.sustained)
	var color := note_color_for_note(note)
	if note.seam < 0:
		key_glows[note.lane] = 1.0
		key_colors[note.lane] = note.visual.note_color
	if not note.is_rest:
		var pitch := keyboard.midi_note(note.lane, note.notation.accidental)
		staff.strike(key_tip(note).x / staff.span.x, note.weight, color, note.notation, pitch)
		spawn_floating_line_on_impact(note)
	pass


func spawn_floating_line_on_impact(note: PianoNote) -> void:
	if note.is_rest or note.sentence_text.is_empty() or hit_y() < 60.0:
		return
	var band := floating_font_band_for_note(note)
	var font_size := roundi(lerpf(band.x, band.y, 0.32) * layout_scale)
	font_size = mini(font_size, floori(hit_y() * 0.19))
	var origin := Vector2(key_tip(note).x, hit_y() - Margin.ma_1)
	spawn_floating_line(note.sentence_text, origin, note_color_for_note(note), font_size)
	pass


func spawn_floating_line(text: String, origin: Vector2, color: Color, font_size: int = Typography.label_small) -> void:
	ensure_layout()
	captions.add_line(text, origin, color, font_size)
	pass


func floating_font_band_for_note(note: PianoNote) -> Vector2i:
	var strength := note.weight
	var band_min := lerpf(FLOAT_FONT_SIZE_MIN, FLOAT_FONT_SIZE_MAX * 0.65, strength)
	var band_max := lerpf(FLOAT_FONT_SIZE_MIN + 3, FLOAT_FONT_SIZE_MAX, strength)
	return Vector2i(ceili(band_min), floori(band_max))


func weight_for_sentence(text: String, kind: NoteKind) -> float:
	var stripped := text.strip_edges()
	if not stripped.is_empty():
		# Give full-width CJK prose similar weight to Latin text of the same visual length.
		var sample := stripped.left(int(SENTENCE_WEIGHT_CHARS))
		var length := 0.5 * (sample.length() + sample.to_utf8_buffer().size())
		return clampf(length / SENTENCE_WEIGHT_CHARS, 0.06, 1.0)
	match kind:
		NoteKind.TOOL_SUCCESS:
			return 0.86
		NoteKind.TOOL_FAILED:
			return 0.34
		NoteKind.TOOL_RUNNING:
			return 0.52
		NoteKind.REASONING:
			return 0.38
	return 0.46


## Heavier sentences cross the reading area faster, but the distance never changes the rhythm:
## the rise keeps a fixed duration band so a tall window does not delay every impact.
func rise_seconds_for_weight(weight: float) -> float:
	return lerpf(NOTE_RISE_SECONDS_MAX, NOTE_RISE_SECONDS_MIN, clampf(weight, 0.0, 1.0))


func request_note(kind: NoteKind, label: String = "", text: String = "", entry_kind: String = "") -> PianoNote:
	if notes.size() >= MAX_NOTES:
		return null
	var lane: int = PHRASE[melody_step % PHRASE.size()] + TRANSPOSE[melody_step / PHRASE.size() % TRANSPOSE.size()]
	melody_step += 1
	return spawn_note(open_lane(lane, not label.is_empty()), kind, label, text, entry_kind)


## Keep neighbouring flights apart. Try the written pitch first, then the
## nearest free white keys. Relax the spacing only for a very dense phrase.
func open_lane(target: int, labelled: bool) -> int:
	var spacing := 4 if labelled else 3
	var margin := 5 if labelled else 3
	var best := target
	var largest_gap := -1
	for offset in WHITE_KEY_COUNT * 2:
		var step := (offset + 1) / 2
		var candidate := target + (step if offset % 2 == 0 else -step)
		if candidate < margin or candidate >= WHITE_KEY_COUNT - margin:
			continue
		var gap := WHITE_KEY_COUNT
		for note in notes:
			if note.state == NoteState.RISING or note.sustained:
				var clearance := absi(note.lane - candidate) - (1 if note.sustained else 0)
				gap = mini(gap, clearance)
		if gap >= spacing:
			return candidate
		if gap > largest_gap:
			best = candidate
			largest_gap = gap
	return best


func spawn_note(lane: int, kind: NoteKind, label: String = "", text: String = "", entry_kind: String = "") -> PianoNote:
	if notes.size() >= MAX_NOTES:
		return null
	ensure_layout()
	var note := PianoNote.new()
	note.lane = clampi(lane, 0, WHITE_KEY_COUNT - 1)
	note.y = hit_y() + staff.span.y
	note.kind = kind
	note.label = label
	note.sentence_text = text
	note.entry_kind = entry_kind
	note.weight = weight_for_sentence(text, kind)
	note.is_rest = text.is_empty() and kind == NoteKind.REASONING
	note.phase = fposmod(note.lane * 0.618 + melody_step * 0.237, 1.0)
	var duration := rise_seconds_for_weight(note.weight)
	# Integrate a constant acceleration over this distance in exactly duration seconds.
	note.speed = 0.65 * staff.span.y / duration
	note.acceleration = 0.70 * staff.span.y / (duration * duration)
	note.notation = build_notation(note)
	if note.notation.accidental != 0:
		note.seam = note.lane - 1 if note.notation.accidental < 0 else note.lane
	note.visual = PianoNoteVisual.new()
	note.visual.setup(note_color_for_note(note), note.notation, note.is_rest, note.label, note.weight, note.phase)
	note_layer.add_child(note.visual)
	place_note(note, 0.0)
	notes.append(note)
	return note


func build_notation(note: PianoNote) -> MusicNotationRenderer.Note:
	var notation := MusicNotationRenderer.Note.new()
	match note.kind:
		NoteKind.TOOL_RUNNING:
			notation.duration = MusicNotationRenderer.Duration.HALF
			notation.chord_steps = PackedInt32Array([-2, 2])
			notation.dynamic_mark = "mf"
			return notation
		NoteKind.TOOL_SUCCESS:
			notation.chord_steps = PackedInt32Array([2, 4])
			notation.dynamic_mark = "f"
			return notation
		NoteKind.TOOL_FAILED:
			notation.chord_steps = PackedInt32Array([-3])
			notation.dynamic_mark = "p"
			return notation
	notation.step = (note.lane + 2) % 7 - 3
	if note.is_rest:
		return notation
	if note.weight >= 0.72:
		notation.duration = MusicNotationRenderer.Duration.HALF
		notation.dotted = note.weight >= 0.88
	elif note.weight >= 0.42:
		notation.duration = MusicNotationRenderer.Duration.QUARTER
	elif note.weight >= 0.12:
		notation.duration = MusicNotationRenderer.Duration.EIGHTH
	else:
		notation.duration = MusicNotationRenderer.Duration.SIXTEENTH
		notation.staccato = true
	if note.weight < 0.12 and note.lane % 5 == 0 and keyboard.has_black(note.lane - 1):
		notation.accidental = -1
	elif note.weight > 0.78 and keyboard.has_black(note.lane):
		notation.accidental = 1
	return notation


func ensure_layout() -> void:
	# The keybed spans the toolbar. Keep its controls clear when UI scale changes.
	var header := float(AgentLayout.toolbar_height + Margin.ma_5) if in_app else 0.0
	if layout_size != size or not is_equal_approx(header, captions.top):
		project_layout(header)
	if keyboard.dark != ThemeColor.is_dark_theme() or keyboard.accent != ThemeColor.accent_theme_color():
		stage.glow.visible = ThemeColor.is_dark_theme()
		keyboard.sync_palette()
		staff.sync_palette(keyboard.accent, keyboard.gold)
		sea.sync_palette(keyboard.accent, keyboard.gold)
		sync_finale()
		for note in notes:
			note.visual.set_color(note_color_for_note(note))
			if note.state == NoteState.HIT and note.seam < 0:
				key_colors[note.lane] = note.visual.note_color
		captions.queue_redraw()
	pass


## Keep the same lanes and musical time on resize, including notes already
## in flight. Reproject the distance, velocity and acceleration together.
func project_layout(header: float) -> void:
	layout_size = size
	layout_scale = large_screen_scale()
	var former_hit := keyboard.bounds.y
	var former_height := maxf(staff.span.y, 1.0)
	keyboard.place(keyboard_rect().size, WHITE_KEY_COUNT, layout_scale)
	var bottom := size.y - minf(BOTTOM_SAFE_SPACE * layout_scale, size.y * 0.22)
	stage.frame(size, bottom, header)
	staff.place(Vector2(0.0, hit_y()), Vector2(maxf(1.0, size.x), maxf(1.0, bottom - hit_y())))
	sea.place(staff.position, staff.span, size.y, in_app)
	var ratio := staff.span.y / former_height
	for note in notes:
		note.y = hit_y() + (note.y - former_hit) * ratio
		note.speed *= ratio
		note.acceleration *= ratio
		place_note(note, 0.0)
	captions.place(keyboard.bounds, header, layout_scale)
	pass


## Preserve the shape of the keyboard above 1080p, without enlarging it
## merely because an ultrawide window has extra space on either side.
func large_screen_scale() -> float:
	return clampf(minf(size.x / 1920.0, size.y / 1080.0), 1.0, 1.75)


func keyboard_rect() -> Rect2:
	var height := clampf(size.y * 0.17, MIN_KEYBOARD_HEIGHT, MAX_KEYBOARD_HEIGHT * large_screen_scale())
	return Rect2(0.0, 0.0, size.x, minf(height, minf(size.y * 0.245, maxf(54.0, size.x * 0.122))))


func hit_y() -> float:
	return keyboard.bounds.y if layout_size == size else keyboard_rect().end.y


func key_center_for_lane(lane: int) -> float:
	return (clampi(lane, 0, WHITE_KEY_COUNT - 1) + 0.5) * size.x / WHITE_KEY_COUNT


func sync_finale() -> void:
	var ink := VisualColor.appearance_color(Colors.error) if failed else keyboard.gold
	sea.set_finale(ink)
	staff.set_finale(ink)
	keyboard.set_finale(ink)
	pass


func update_keyboard(resolve: float) -> void:
	keyboard.black_voices.fill(Color.TRANSPARENT)
	for lane in WHITE_KEY_COUNT:
		keyboard.voices[lane] = Color(key_colors[lane], key_glows[lane])
	for note in notes:
		if note.state == NoteState.RISING:
			var near := 1.0 - smoothstep(0.0, 0.48, (note.y - hit_y()) / note.speed)
			keyboard.illuminate(note.lane, note.visual.note_color, near * 0.40, note.seam)
		elif note.seam >= 0:
			keyboard.illuminate(note.lane, note.visual.note_color, note.linger / HIT_LINGER_SECONDS, note.seam)
		elif note.sustained:
			var pedal := 0.42 + 0.09 * sin(elapsed * 3.7 + note.phase * TAU)
			keyboard.illuminate(note.lane, note.visual.note_color, pedal)
	keyboard.show_keys(elapsed, resolve, coda_time > 0.0)
	pass


func note_color_for_note(note: PianoNote) -> Color:
	match note.kind:
		NoteKind.TOOL_SUCCESS:
			return VisualColor.appearance_color(Colors.success)
		NoteKind.TOOL_FAILED:
			return VisualColor.appearance_color(Colors.error)
	if not note.entry_kind.is_empty():
		return ChatEntryCursor.color_for_entry_kind(note.entry_kind)
	if note.kind == NoteKind.REASONING:
		return lane_color(note.lane, 0.035, 0.84)
	if note.kind == NoteKind.TOOL_RUNNING:
		return keyboard.gold
	return lane_color(note.lane, 0.0, 1.12)


func lane_color(lane: int, hue_nudge: float = 0.0, value_scale: float = 1.0) -> Color:
	var lane_ratio := float(lane) / float(WHITE_KEY_COUNT - 1)
	# Keep the whole piano inside the user's accent family: low notes are deeper and warmer,
	# high notes are brighter and cooler, but never travel far enough to become a rainbow.
	var accent := ThemeColor.accent_theme_color()
	var hue_offset := lerpf(-0.045, 0.055, lane_ratio) + hue_nudge
	var saturation_scale := lerpf(0.82, 1.14, lane_ratio)
	var base := VisualColor.appearance_color(accent, hue_offset, saturation_scale)
	base.v = clampf(base.v * lerpf(0.76, 1.16, lane_ratio) * value_scale, 0.0, 1.0)
	return base
