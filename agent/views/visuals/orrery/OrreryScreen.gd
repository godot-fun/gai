class_name OrreryScreen
extends Control

## One ring tile of the [Orrery] monitor, painted flat inside the deck's [SubViewport].
## [OrreryStage] wraps copies of this texture around the ring with x pointing outward, so the
## layout is a tall column (`TILE_ASPECT`) read top to bottom: session title, run stats, then the
## eight run panels (feed, solver, workspace, field, matrix, buffer, dispatch, heat index).
## Every mark is driven by run state; empty panels stay empty rather than showing filler.

const STAT_KEYS: Array[String] = [
	"agent.visuals.stats.tokens", "agent.visuals.stats.turns", "agent.visuals.stats.tools",
	"agent.visuals.stats.active", "agent.visuals.stats.errors",
]
## Relative contrast for reasoning, answers and tools, in the same order as PANEL_TITLES.
## The histories stay close to neutral so individual lanes can take the lead.
const PANEL_CONTRAST: Array[Vector3] = [
	Vector3(0.95, 1.30, 0.90), # Feed
	Vector3(1.32, 0.76, 0.52), # Solver
	Vector3(0.54, 0.54, 1.26), # Workspace
	Vector3(1.18, 1.22, 0.56), # Field
	Vector3(0.52, 0.52, 0.94), # Matrix
	Vector3.ONE, # Buffer
	Vector3(0.54, 0.54, 1.32), # Dispatch
	Vector3(0.70, 0.98, 0.50), # Heat index
]
const COMPLETED_DIM := 0.48

var orrery: Orrery
var contrast := 1.0
var line_width := 1.0


## Change the ink only. The tile background, overlay opacity and end fade stay independent.
func tint(color: Color, alpha: float) -> Color:
	return Color(color, minf(1.0, alpha * contrast))


func ink(alpha: float) -> Color:
	return tint(orrery.palette_ink, alpha)


func tag_tint(tag: int, alpha: float) -> Color:
	if tag == Orrery.Tag.FAIL:
		return Color(orrery.palette_error, minf(1.0, alpha * maxf(contrast, 0.9)))
	return tint(orrery.tag_color(tag), alpha)


## The unused share of the crossfade keeps the original contrast at rest.
func panel_gain(index: int) -> float:
	return 1.0 + (PANEL_CONTRAST[index] - Vector3.ONE).dot(orrery.panel_focus)


## A finished tool yields to its still-running peers over a few telemetry samples.
func track_gain(track: Orrery.ToolTrack) -> float:
	if track.is_running():
		return 1.0 + 0.15 * orrery.panel_focus.z
	if track.state == Orrery.Tag.FAIL:
		return 1.0
	return 1.0 - COMPLETED_DIM * orrery.panel_focus.z * smoothstep(0.0, 0.4, orrery.clock - track.finished)


## The matrix groups calls by name. A completed sibling must not dim a parallel call.
func tool_gain(tool_name: String) -> float:
	var gain := 1.0 - COMPLETED_DIM * orrery.panel_focus.z
	for track: Orrery.ToolTrack in orrery.tracks:
		if track.name == tool_name:
			gain = maxf(gain, track_gain(track))
	return gain


func _draw() -> void:
	if orrery == null or size.x < 16.0 or size.y < 16.0:
		return
	var base := 0.76 if ThemeColor.is_dark_theme() else 0.93
	contrast = base
	line_width = clampf(size.x / 240.0, 1.25, 2.0)
	var area := Rect2(Vector2.ZERO, size)
	var ts := clampi(int(size.x * 0.038), 9, 22)
	draw_rect(area, Color(orrery.palette_screen, 0.96))
	var inner := area.grow_individual(-size.x * 0.07, -ts * 0.8, -size.x * 0.07, -ts * 0.8)
	draw_title(section(inner, 0.0, 0.03), ts)
	draw_stats(section(inner, 0.035, 0.1), ts)
	var spans: Array[Vector2] = [
		Vector2(0.105, 0.25), Vector2(0.255, 0.345), Vector2(0.35, 0.45), Vector2(0.455, 0.545),
		Vector2(0.55, 0.65), Vector2(0.655, 0.75), Vector2(0.755, 0.865), Vector2(0.87, 1.0),
	]
	for index in range(spans.size()):
		var gain := panel_gain(index)
		contrast = base * gain
		var rect := section(inner, spans[index].x, spans[index].y)
		heading(rect, I18n.t(Orrery.PANEL_TITLES[index]), ts, maxf(0.0, gain - 1.0))
		var content := body(rect, ts)
		match index:
			0:
				draw_feed(content, ts)
			1:
				draw_solver(content, ts)
			2:
				draw_workspace(content, ts)
			3:
				draw_field(content, ts)
			4:
				draw_matrix(content, ts)
			5:
				draw_buffer(content, ts)
			6:
				draw_dispatch(content, ts)
			7:
				draw_heat_index(content)
	contrast = base
	pass


func section(inner: Rect2, from: float, to: float) -> Rect2:
	return Rect2(Vector2(inner.position.x, inner.position.y + inner.size.y * from), Vector2(inner.size.x, inner.size.y * (to - from)))


func label(at: Vector2, text: String, ts: int, alpha: float = 0.55) -> void:
	Orrery.mono(self, at, text, ts, ink(alpha))
	pass


func heading(rect: Rect2, text: String, ts: int, emphasis: float) -> void:
	var accent := orrery.palette_hot.lerp(orrery.palette_violet, orrery.panel_focus.x)
	var color := orrery.palette_ink.lerp(accent, emphasis)
	Orrery.mono(self, rect.position + Vector2(0.0, ts), text, ts - 1, tint(color, 0.85 + emphasis * 0.4))
	var rule := orrery.palette_ink.lerp(accent, emphasis * 2.0)
	draw_line(rect.position + Vector2(0.0, ts * 1.35), Vector2(rect.end.x, rect.position.y + ts * 1.35), tint(rule, 0.15 + emphasis * 0.6), line_width, true)
	pass


func body(rect: Rect2, ts: int) -> Rect2:
	return rect.grow_individual(0.0, -ts * 1.8, 0.0, 0.0)


func row_height(ts: int) -> float:
	return ts * 1.35


static func text_width(text: String, ts: int) -> float:
	return Orrery.mono_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ts).x


## The fallback font's CJK glyphs are wider than the terminal's Latin cells.
static func fit_text(text: String, width: float, ts: int) -> String:
	if width <= 0.0 or text.is_empty():
		return ""
	# Even the smallest terminal cell spans several pixels. Bound shaping
	# by the column width before measuring a potentially long diagnostic.
	var high := mini(text.length(), ceili(width))
	if high == text.length() and text_width(text, ts) <= width:
		return text
	if text_width("…", ts) > width:
		return ""
	var low := 0
	while low < high:
		var mid := (low + high + 1) / 2
		if text_width(text.left(mid) + "…", ts) <= width:
			low = mid
		else:
			high = mid - 1
	return text.left(low) + "…"


func draw_title(rect: Rect2, ts: int) -> void:
	var title := I18n.t("agent.toolbar.visual_orrery").to_upper() + " / " + StringUtils.format(I18n.t("agent.visuals.session"), orrery.session_id)
	var meta := I18n.t(orrery.phase_key()) + " · " + Orrery.format_clock(orrery.clock)
	meta = fit_text(meta, rect.size.x * 0.56, ts - 1)
	var available := rect.size.x - text_width(meta, ts - 1) - ts
	label(rect.position + Vector2(0.0, ts), fit_text(title, available, ts), ts, 0.9)
	Orrery.mono_right(self, rect.position + Vector2(rect.size.x, ts), meta, ts - 1, ink(0.5 + 0.24 * orrery.panel_focus.dot(Vector3.ONE)))
	draw_line(Vector2(rect.position.x, rect.end.y), Vector2(rect.end.x, rect.end.y), ink(0.3), line_width, true)
	pass


func draw_stats(rect: Rect2, ts: int) -> void:
	var running := orrery.running_tools()
	var values: Array[String] = [Orrery.compact_count(orrery.token_count()), str(orrery.turn_count), str(orrery.tool_total), str(running), str(orrery.tool_failed)]
	var focus := orrery.panel_focus
	var activity := focus.dot(Vector3.ONE)
	var levels: Array[float] = [focus.x + focus.y, 0.0, focus.z * 0.6, focus.z, activity if orrery.tool_failed > 0 else 0.0]
	var column := rect.size.x / float(STAT_KEYS.size())
	for index in range(STAT_KEYS.size()):
		var x := rect.position.x + column * index
		if index > 0:
			draw_line(Vector2(x - ts * 0.3, rect.position.y + ts * 0.3), Vector2(x - ts * 0.3, rect.end.y - ts * 0.3), ink(0.12), line_width, true)
		var color := orrery.palette_ink
		if index == 3 and running > 0:
			color = orrery.palette_hot
		elif index == 4 and orrery.tool_failed > 0:
			color = orrery.palette_error
		var gain := 1.0 - 0.35 * activity + 0.52 * levels[index]
		var caption := fit_text(I18n.t(STAT_KEYS[index]), column - ts * 0.6, ts - 2)
		label(Vector2(x, rect.position.y + ts * 1.2), caption, ts - 2, 0.45 * gain + 0.15 * levels[index])
		var value_size := ts + 4
		while value_size > ts - 2 and text_width(values[index], value_size) > column - ts * 0.6:
			value_size -= 1
		var value := fit_text(values[index], column - ts * 0.6, value_size)
		Orrery.mono(self, Vector2(x, rect.position.y + ts * 2.9), value, value_size, tint(color, 0.95 * gain))
	pass


func draw_feed(area: Rect2, ts: int) -> void:
	var rows := maxi(int(area.size.y / row_height(ts)), 1)
	var start := maxi(orrery.feed.size() - rows, 0)
	var text_offset := ts * 6.6
	var available := area.size.x - text_offset
	var focus := orrery.panel_focus
	for index in range(start, orrery.feed.size()):
		var entry := orrery.feed[index]
		var y := area.position.y + ts + row_height(ts) * (index - start)
		var newest := index == orrery.feed.size() - 1
		label(Vector2(area.position.x, y), "%02d" % (entry.serial % 100), ts - 1, 0.3)
		var tag := fit_text(Orrery.tag_text(entry.tag), text_offset - ts * 1.8, ts - 1)
		# Until the first answer snippet is flushed, the last line can still be a tool result.
		var history := focus.dot(Vector3.ONE)
		if entry.tag == Orrery.Tag.FAIL:
			history = 0.0
		elif newest:
			if entry.tool != null:
				history -= focus.z
			elif entry.tag == Orrery.Tag.THINK:
				history -= focus.x
			elif entry.tag == Orrery.Tag.WRITE:
				history -= focus.y
		Orrery.mono(self, Vector2(area.position.x + ts * 1.5, y), tag, ts - 1, tag_tint(entry.tag, 0.92 - 0.42 * history))
		var alpha := 0.85 - 0.4 * history if newest else 0.5 - 0.12 * history
		if newest and entry.tag == Orrery.Tag.WRITE:
			alpha += 0.12 * focus.y
		label(Vector2(area.position.x + text_offset, y), fit_text(entry.display_text(), available, ts - 1), ts - 1, alpha)
	pass


## Stream dots (x = arrival order, y = chunk length) over the think / write share of characters.
func draw_solver(area: Rect2, ts: int) -> void:
	var field := Rect2(area.position, Vector2(area.size.x, area.size.y - ts * 1.8))
	for dot: Vector4 in orrery.dots:
		var at := field.position + Vector2(dot.x, clampf(dot.y, 0.0, 1.0)) * field.size
		var color := orrery.palette_violet if dot.w > 0.5 else orrery.palette_ink
		draw_rect(Rect2(at, Vector2.ONE * maxf(3.0, 2.0 * line_width)), tint(color, 0.2 + 0.7 * dot.z))
	var bar := Rect2(Vector2(area.position.x, area.end.y - ts * 1.2), Vector2(area.size.x * 0.6, ts * 1.1))
	var total := maxf(float(orrery.reasoning_chars + orrery.content_chars), 1.0)
	draw_rect(bar, ink(0.12))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * orrery.reasoning_chars / total, bar.size.y)), tint(orrery.palette_violet, 0.55))
	var legend := Orrery.tag_text(Orrery.Tag.THINK) + " / " + Orrery.tag_text(Orrery.Tag.WRITE)
	label(bar.position + Vector2(ts * 0.4, ts * 0.85), legend, ts - 2, 0.85)
	Orrery.mono_right(self, Vector2(area.end.x, area.end.y - ts * 0.3), "N=%d" % orrery.dots.size(), ts - 1, ink(0.55))
	pass


func draw_workspace(area: Rect2, ts: int) -> void:
	var rows := maxi(int(area.size.y / row_height(ts)), 1)
	var available := area.size.x - ts * 1.4
	var row := 0
	for index in range(orrery.tracks.size() - 1, -1, -1):
		if row >= rows:
			break
		var track := orrery.tracks[index]
		var y := area.position.y + ts + row_height(ts) * row
		var marker := ">"
		match track.state:
			Orrery.Tag.OK:
				marker = "+"
			Orrery.Tag.FAIL:
				marker = "x"
			Orrery.Tag.STOPPED:
				marker = "■"
		var gain := track_gain(track)
		Orrery.mono(self, Vector2(area.position.x, y), marker, ts - 1, tag_tint(track.state, 0.9 * gain))
		var text := Orrery.display_name(track.name) + "  " + track.detail
		label(Vector2(area.position.x + ts * 1.2, y), fit_text(text, available, ts - 1), ts - 1, (0.85 if track.is_running() else 0.5) * gain)
		row += 1
	pass


## Think / write energy levels, then the chunk-length histogram.
func draw_field(area: Rect2, ts: int) -> void:
	var energies: Array[float] = [orrery.motion.x, orrery.motion.y]
	var names: Array[String] = [Orrery.tag_text(Orrery.Tag.THINK), Orrery.tag_text(Orrery.Tag.WRITE)]
	for index in range(2):
		var y := area.position.y + row_height(ts) * (index + 0.5)
		var focus := orrery.panel_focus[index]
		label(Vector2(area.position.x, y + ts * 0.35), names[index], ts - 2, 0.5 + 0.38 * focus)
		var bar := Rect2(Vector2(area.position.x + ts * 4.3, y - ts * 0.25), Vector2(area.size.x - ts * 7.5, ts * 0.5))
		draw_rect(bar, ink(0.1))
		var signal_color := orrery.palette_violet if index == 0 else orrery.palette_hot
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(energies[index], 0.0, 1.0), bar.size.y)), tint(signal_color, 0.85))
		Orrery.mono_right(self, Vector2(area.end.x, y + ts * 0.35), "%.2f" % energies[index], ts - 2, ink(0.6 + 0.32 * focus))
	var top := area.position.y + row_height(ts) * 2.2
	var chart := Rect2(Vector2(area.position.x, top), Vector2(area.size.x, area.end.y - top))
	var peak := 1.0
	for value: float in orrery.histogram:
		peak = maxf(peak, value)
	var bin_width := chart.size.x / float(Orrery.HISTOGRAM_BINS)
	for bin in range(Orrery.HISTOGRAM_BINS):
		var height := chart.size.y * orrery.histogram[bin] / peak
		if height > 0.0:
			var left := roundf(chart.position.x + bin * bin_width)
			var right := roundf(chart.position.x + (bin + 1) * bin_width)
			var top_y := roundf(chart.end.y - maxf(height, line_width))
			draw_rect(Rect2(left, top_y, maxf(1.0, right - left - line_width), roundf(chart.end.y) - top_y), ink(0.55))
	draw_line(Vector2(chart.position.x, chart.end.y), chart.end, ink(0.25), line_width, true)
	pass


func draw_matrix(area: Rect2, ts: int) -> void:
	var columns: Array[float] = [0.0, 0.42, 0.62, 0.8]
	var headers: Array[String] = [ToolVisualDisplay.generic_name(), I18n.t("agent.visuals.stats.calls"),
		I18n.t("agent.visuals.stats.errors"), I18n.t("agent.visuals.stats.load")]
	for index in range(headers.size()):
		var next := columns[index + 1] if index + 1 < columns.size() else 1.0
		var caption := fit_text(headers[index], area.size.x * (next - columns[index] - 0.01), ts - 2)
		label(Vector2(area.position.x + area.size.x * columns[index], area.position.y + ts), caption, ts - 2, 0.55)
	var names := orrery.ranked_tools()
	if names.is_empty():
		return
	var rows := maxi(int(area.size.y / row_height(ts)) - 1, 1)
	var busiest := float(orrery.tool_stats[names[0]].x)
	var available := area.size.x * (columns[1] - 0.02)
	for row in range(mini(rows, names.size())):
		var stat := orrery.tool_stats[names[row]]
		var gain := tool_gain(names[row])
		var y := area.position.y + ts + row_height(ts) * (row + 1)
		label(Vector2(area.position.x, y), fit_text(Orrery.display_name(names[row]), available, ts - 1), ts - 1, 0.8 * gain)
		label(Vector2(area.position.x + area.size.x * columns[1], y), "%02d" % stat.x, ts - 1, 0.7 * gain)
		var errors := tag_tint(Orrery.Tag.FAIL, 0.85) if stat.y > 0 else ink(0.7 * gain)
		Orrery.mono(self, Vector2(area.position.x + area.size.x * columns[2], y), "%02d" % stat.y, ts - 1, errors)
		var chip := Rect2(Vector2(area.position.x + area.size.x * columns[3], y - ts * 0.75), Vector2(area.size.x * 0.2 * stat.x / busiest, ts * 0.9))
		draw_rect(chip, tint(orrery.palette_hot if stat.y > 0 else orrery.palette_ink, 0.6 * gain))
	pass


## Sampled think / write / tool energy histories, one lane each.
func draw_buffer(area: Rect2, ts: int) -> void:
	var buffers: Array[PackedFloat32Array] = [orrery.reasoning_history, orrery.content_history, orrery.tool_history]
	var names: Array[String] = [Orrery.tag_text(Orrery.Tag.THINK), Orrery.tag_text(Orrery.Tag.WRITE), ToolVisualDisplay.generic_name()]
	var colors: Array[Color] = [orrery.palette_violet, orrery.palette_ink, orrery.palette_hot]
	var lane := area.size.y / 3.0
	var left := area.position.x + ts * 4.3
	var width := area.end.x - left
	for lane_index in range(3):
		var floor_y := area.position.y + lane * (lane_index + 1) - lane * 0.12
		var focus := orrery.panel_focus[lane_index]
		var rest := orrery.panel_focus.dot(Vector3.ONE) - focus
		label(Vector2(area.position.x, floor_y), names[lane_index], ts - 2, 0.45 + 0.44 * focus - 0.15 * rest)
		draw_line(Vector2(left, floor_y), Vector2(area.end.x, floor_y), ink(0.1), line_width, true)
		var buffer := buffers[lane_index]
		if buffer.size() < 2:
			continue
		var points := PackedVector2Array()
		for index in range(buffer.size()):
			points.append(Vector2(left + width * index / float(buffer.size() - 1), floor_y - minf(buffer[index] * 1.6, 1.0) * lane * 0.75))
		draw_polyline(points, tint(colors[lane_index], 0.8 + 0.34 * focus - 0.43 * rest), line_width + 0.3, true)
	pass


## Recent tool calls with elapsed time; bar length is relative to the longest call shown.
func draw_dispatch(area: Rect2, ts: int) -> void:
	var rows := mini(maxi(int(area.size.y / row_height(ts)), 1), orrery.tracks.size())
	var longest := 0.001
	var statuses := PackedStringArray()
	var status_width := 0.0
	for row in range(rows):
		var track := orrery.tracks[orrery.tracks.size() - 1 - row]
		var seconds := track.seconds(orrery.clock)
		longest = maxf(longest, seconds)
		var status := "%.1fs" % seconds
		if track.is_running():
			status = I18n.t(ToolVisualDisplay.RUNNING) + " " + status
		statuses.append(status)
		status_width = maxf(status_width, text_width(status, ts - 2))
	var bar_left := area.position.x + area.size.x * 0.34
	var bar_width := clampf(area.end.x - bar_left - status_width - ts * 0.5, 0.0, area.size.x * 0.42)
	for row in range(rows):
		var track := orrery.tracks[orrery.tracks.size() - 1 - row]
		var y := area.position.y + ts + row_height(ts) * row
		var gain := track_gain(track)
		label(Vector2(area.position.x, y), fit_text(Orrery.display_name(track.name), area.size.x * 0.32, ts - 1), ts - 1, 0.8 * gain)
		var bar := Rect2(Vector2(bar_left, y - ts * 0.65), Vector2(bar_width, ts * 0.65))
		draw_rect(bar, ink(0.08))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * track.seconds(orrery.clock) / longest, bar.size.y)), tag_tint(track.state, 0.7 * gain))
		var status := 0.6 + 0.18 * orrery.panel_focus.z if track.is_running() else 0.6
		Orrery.mono_right(self, Vector2(area.end.x, y), statuses[row], ts - 2, ink(status * gain))
	pass


func draw_heat_index(area: Rect2) -> void:
	var columns := Orrery.HEAT_COLUMNS
	var rows := Orrery.HEAT_ROWS
	var cell := Vector2(area.size.x / float(columns), area.size.y / float(rows))
	for row in range(rows):
		for column in range(columns):
			var value := orrery.heat[row * columns + column]
			var color := orrery.palette_ink if value > 0.85 else orrery.palette_hot
			var origin := area.position + Vector2(column * cell.x, row * cell.y)
			var extent := ((origin + cell).round() - origin.round() - Vector2.ONE * roundf(line_width)).maxf(1.0)
			draw_rect(Rect2(origin.round(), extent), tint(color, 0.05 + 0.8 * value))
	pass
