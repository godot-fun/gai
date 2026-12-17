class_name PianoNoteVisual
extends Node2D

## The head is the origin of the flight. The shader draws its entire wake in
## local space, so a resize, a pause or an early resolution never splits them.
const WAKE := preload("note_wake.gdshader")
const WAKE_RECT := Rect2(-78.0, -62.0, 156.0, 340.0)

static var enamel: ShaderMaterial

var notation: MusicNotationRenderer.Note
var note_color := Color.WHITE
var rest := false
var label := ""
var label_size := Typography.label_medium
var glyph_visible := true
var held := false
var age := 0.0
var wake := ColorRect.new()
var burst: PianoEnergyBurst
var paint := ShaderMaterial.new()


func _init() -> void:
	if enamel == null:
		enamel = ShaderMaterial.new()
		enamel.shader = preload("note_gem.gdshader")
		enamel.set_shader_parameter(&"tilt", MusicNotationRenderer.HEAD_TILT)
		enamel.set_shader_parameter(&"radius", Vector2(MusicNotationRenderer.HEAD_WIDTH, MusicNotationRenderer.SPACE) * 0.5)
	paint.shader = WAKE
	wake.name = "Wake"
	wake.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wake.material = paint
	wake.position = WAKE_RECT.position
	wake.size = WAKE_RECT.size
	wake.show_behind_parent = true
	add_child(wake)
	pass


func setup(color: Color, score: MusicNotationRenderer.Note, is_rest: bool, text: String, weight: float = 0.5, phase: float = 0.0) -> void:
	notation = score
	rest = is_rest
	label = text
	material = null if rest else enamel
	set_instance_shader_parameter(&"hollow", MusicNotationRenderer.is_hollow(notation.duration))
	paint.set_shader_parameter(&"weight", weight)
	paint.set_shader_parameter(&"seed", phase)
	set_color(color)
	pass


func set_color(color: Color) -> void:
	note_color = color
	if ThemeColor.is_dark_theme():
		note_color.v = 1.0
	wake.color = note_color
	set_instance_shader_parameter(&"pigment", Vector3(note_color.r, note_color.g, note_color.b))
	set_instance_shader_parameter(&"daylight", ThemeColor.is_light_theme())
	paint.set_shader_parameter(&"daylight", ThemeColor.is_light_theme())
	if burst != null:
		burst.set_color(note_color)
	queue_redraw()
	pass


func set_hit(phase: float, weight: float) -> void:
	glyph_visible = false
	material = null
	if burst != null:
		burst.queue_free()
	burst = PianoEnergyBurst.new()
	burst.setup(Vector2.ZERO, note_color, phase, weight)
	burst.z_index = 1
	add_child(burst)
	queue_redraw()
	pass


func sustain(active: bool) -> void:
	held = active
	paint.set_shader_parameter(&"pedal", active)
	queue_redraw()
	pass


func advance(delta: float, unit: float, release: float) -> void:
	age += delta
	scale = Vector2.ONE * unit * lerpf(0.68, 1.0, smoothstep(0.0, 0.22, age))
	modulate.a = smoothstep(0.0, 0.15, age)
	paint.set_shader_parameter(&"age", age)
	var trail := minf(release * 1.78, 1.0)
	wake.visible = held or trail < 1.0
	paint.set_shader_parameter(&"release", trail)
	if not label.is_empty():
		var font_size := maxi(Typography.label_medium, ceili(Typography.label_small / unit))
		if font_size != label_size:
			label_size = font_size
			queue_redraw()
	if burst != null:
		if release >= 1.0:
			burst.queue_free()
			burst = null
		else:
			burst.advance(release)
	pass


func _draw() -> void:
	var ink := note_color.lightened(0.55) if ThemeColor.is_dark_theme() else note_color.darkened(0.22)
	if not glyph_visible:
		if held:
			MusicNotationRenderer.draw_centered_text(self, Vector2(0.0, 26.0 + label_size * 0.30), label, Fonts.semibold(), label_size, ink)
		return
	if rest:
		MusicNotationRenderer.draw_rest(self, Vector2.ZERO, ink, notation.duration)
		return
	var origin := Vector2(0.0, notation.step * MusicNotationRenderer.STEP)
	MusicNotationRenderer.draw_note(self, origin, ink, notation)
	if not label.is_empty():
		var baseline := origin.y + MusicNotationRenderer.glyph_bottom(notation) + label_size + Margin.ma_2
		MusicNotationRenderer.draw_centered_text(self, Vector2(0.0, baseline), label, Fonts.semibold(), label_size, ink)
	pass
