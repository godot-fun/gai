extends Node2D

## The principal staff, counter-melody and dust share a travelling wave. Only
## recent strikes deform the music. Older notes linger briefly on the staff.
const STRIKE_COUNT := 8
const MARK_LIFE := 2.65
const DRIFT := 0.048
const MARK_COUNT := 16
const GRAINS := 1100

class Mark extends Node2D:
	var time := 0.0
	var origin := 0.0
	var release := -1.0
	var source: Color
	var color: Color
	var notation: MusicNotationRenderer.Note

	func retint(gold: Color) -> void:
		var tint := source.lerp(gold, 0.27)
		if ThemeColor.is_dark_theme():
			tint.v = maxf(0.78, tint.v)
			tint = tint.lightened(0.26)
		else:
			tint.v = minf(tint.v, VisualColor.LIGHT_INK_VALUE_MAX)
		color = Color(tint, 0.74)
		queue_redraw()
		pass

	func _draw() -> void:
		MusicNotationRenderer.draw_note(self, Vector2.ZERO, color, notation)
		pass


var ribbon := MeshInstance2D.new()
var dust := MultiMeshInstance2D.new()
var silk := ShaderMaterial.new()
var grains := ShaderMaterial.new()
var ink := ShaderMaterial.new()
var paints: Array[ShaderMaterial] = [silk, grains, ink]
var span := Vector2.ZERO
var unit := 1.0
var clock := 0.0
var motion := 0.0
var gold := Color.WHITE
var marks: Array[Mark] = []
var strikes := PackedVector4Array()
var cursor := 0


func _init() -> void:
	silk.shader = preload("staff.gdshader")
	grains.shader = preload("staff_dust.gdshader")
	ink.shader = preload("staff_ink.gdshader")
	material = ink
	ink.set_shader_parameter(&"lifetime", MARK_LIFE)
	ink.set_shader_parameter(&"drift", DRIFT)
	var strip := QuadMesh.new()
	strip.subdivide_width = 256
	ribbon.mesh = strip
	ribbon.material = silk
	ribbon.show_behind_parent = true
	add_child(ribbon)
	dust.multimesh = build_dust()
	dust.material = grains
	dust.show_behind_parent = true
	add_child(dust)
	reset()
	pass


func build_dust() -> MultiMesh:
	var particles := MultiMesh.new()
	particles.transform_format = MultiMesh.TRANSFORM_2D
	particles.use_custom_data = true
	particles.mesh = QuadMesh.new()
	particles.instance_count = GRAINS
	var rng := RandomNumberGenerator.new()
	rng.seed = 14781
	for i in GRAINS:
		particles.set_instance_transform_2d(i, Transform2D.IDENTITY)
		particles.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	return particles


func reset() -> void:
	visible = true
	clear_marks()
	motion = 0.0
	clock = 0.0
	cursor = 0
	strikes.resize(STRIKE_COUNT)
	strikes.fill(Vector4.ZERO)
	for paint in paints:
		paint.set_shader_parameter(&"strikes", strikes)
	queue_redraw()
	pass


func clear_marks() -> void:
	for mark in marks:
		mark.queue_free()
	marks.clear()
	pass


func place(origin: Vector2, extent: Vector2) -> void:
	position = origin
	span = extent
	unit = clampf(minf(span.x / 1280.0, span.y / 490.0), 0.56, 2.65)
	dust.multimesh.visible_instance_count = clampi(roundi(0.86 * span.x), 180, GRAINS)
	for paint in paints:
		paint.set_shader_parameter(&"span", span)
		paint.set_shader_parameter(&"unit", unit)
	queue_redraw()
	pass


func sync_palette(accent: Color, golden: Color) -> void:
	gold = golden
	for mark in marks:
		mark.retint(gold)
	var tone := VisualColor.appearance_color(accent, 0.038, 0.82)
	var violet := VisualColor.appearance_color(accent, 0.22, 0.50)
	if ThemeColor.is_dark_theme():
		tone.v = 1.0
		violet.v = 1.0
	for paint in paints:
		paint.set_shader_parameter(&"daylight", ThemeColor.is_light_theme())
		paint.set_shader_parameter(&"accent", Vector3(tone.r, tone.g, tone.b))
		paint.set_shader_parameter(&"violet", Vector3(violet.r, violet.g, violet.b))
		paint.set_shader_parameter(&"gold", Vector3(gold.r, gold.g, gold.b))
	queue_redraw()
	pass


func set_finale(color: Color) -> void:
	for paint in paints:
		paint.set_shader_parameter(&"finale", Vector3(color.r, color.g, color.b))
	pass


func strike(u: float, weight: float, color: Color, notation: MusicNotationRenderer.Note, pitch: int) -> void:
	if not visible:
		return
	strikes[cursor] = Vector4(u, clock, 0.48 + 0.52 * weight, TAU * (pitch % 12) / 12.0)
	cursor = (cursor + 1) % STRIKE_COUNT
	for paint in paints:
		paint.set_shader_parameter(&"strikes", strikes)
	# A new stroke takes over its patch of the staff before glyphs collide.
	for older in marks:
		var x := older.origin + DRIFT * (clock - older.time)
		if older.release < 0.0 and absf(x - u) * span.x < unit * 36.0:
			older.release = clock
			older.set_instance_shader_parameter(&"release", clock)
	if marks.size() >= MARK_COUNT:
		marks.pop_front().queue_free()
	var mark := Mark.new()
	mark.origin = u
	mark.time = clock
	mark.material = ink
	mark.source = color
	mark.retint(gold)
	mark.set_instance_shader_parameter(&"placement", Vector3(u, notation.step, clock))
	mark.notation = MusicNotationRenderer.Note.new()
	mark.notation.step = notation.step
	mark.notation.duration = notation.duration
	mark.notation.chord_steps = notation.chord_steps
	mark.notation.accidental = notation.accidental
	mark.notation.dotted = notation.dotted
	mark.notation.staccato = notation.staccato
	add_child(mark)
	marks.append(mark)
	pass


func advance(delta: float, now: float, swell: float, resolve: float) -> void:
	# VisualControl can retain the hidden effect between runs. Once the
	# staff has folded away, release the ink and stop submitting its draws.
	if resolve >= 1.0:
		if visible:
			visible = false
			clear_marks()
		return
	clock = now
	motion += delta * (0.78 + 0.43 * swell)
	for paint in paints:
		paint.set_shader_parameter(&"clock", clock)
		paint.set_shader_parameter(&"motion", motion)
		paint.set_shader_parameter(&"swell", swell)
		paint.set_shader_parameter(&"resolve", resolve)
	for index in range(marks.size() - 1, -1, -1):
		var mark := marks[index]
		if clock - mark.time >= MARK_LIFE or (mark.release >= 0.0 and clock - mark.release >= 0.20):
			mark.queue_free()
			marks.remove_at(index)
	pass


func _draw() -> void:
	if span.x <= 0.0 or span.y < 105.0:
		return
	MusicNotationRenderer.draw_treble_clef(self, Vector2.ZERO, gold)
	pass
