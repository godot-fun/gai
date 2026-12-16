extends Node2D

## One piece of glass per white key, with a black cap shared by the keys on either side.
## The keybed is drawn in a single pass. All the colours and their envelopes travel together.
const KEYBED := preload("keyboard.gdshader")
const FIRST_C := 2
const OCTAVE := 7

var bed := ColorRect.new()
var glass := ShaderMaterial.new()
var voices := PackedColorArray()
var bounds := Vector2.ZERO
var octave_size := Typography.label_small
var dark := true
var accent := Color.TRANSPARENT
var gold := Color.WHITE


func _init() -> void:
	glass.shader = KEYBED
	bed.material = glass
	bed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.show_behind_parent = true
	add_child(bed)
	pass


func place(extent: Vector2, count: int, layout_scale: float) -> void:
	bounds = extent
	octave_size = maxi(Typography.label_small, roundi(Typography.LABEL_SMALL * layout_scale))
	voices.resize(count)
	var skirt := minf(bounds.y * 2.15, bounds.x * 0.21)
	bed.size = bounds + Vector2(0.0, skirt)
	glass.set_shader_parameter(&"keyboard", bounds)
	glass.set_shader_parameter(&"skirt", skirt)
	queue_redraw()
	pass


func sync_palette() -> void:
	dark = ThemeColor.is_dark_theme()
	accent = ThemeColor.accent_theme_color()
	gold = VisualColor.appearance_color(Color("ffce86"))
	glass.set_shader_parameter(&"accent", Vector3(accent.r, accent.g, accent.b))
	glass.set_shader_parameter(&"gold", Vector3(gold.r, gold.g, gold.b))
	glass.set_shader_parameter(&"daylight", not dark)
	queue_redraw()
	pass


func illuminate(lane: int, ink: Color, power: float) -> void:
	if power > voices[lane].a:
		voices[lane] = Color(ink, power)
	pass


func set_finale(color: Color) -> void:
	glass.set_shader_parameter(&"finale", Vector3(color.r, color.g, color.b))
	pass


func show_keys(clock: float, resolve: float, closing: bool) -> void:
	# A glissando opens out from the centre, then returns with the last chord.
	var sweep := (33.0 - 38.0 * resolve) if closing else minf(clock * 35.0, 36.0)
	glass.set_shader_parameter(&"voices", voices)
	glass.set_shader_parameter(&"clock", clock)
	glass.set_shader_parameter(&"sweep", sweep)
	glass.set_shader_parameter(&"resolve", resolve)
	pass


## A0, B0, C1 … C8. Only the seven-key groups have an engraved octave mark.
func _draw() -> void:
	if bounds.x <= 0.0:
		return
	var width := bounds.x / voices.size()
	var font := Fonts.medium()
	var font_size := mini(octave_size, floori(width * 0.57))
	var ink := Colors.DARK_TEXT if dark else Colors.LIGHT_TEXT
	for lane in range(FIRST_C, voices.size(), OCTAVE):
		var center := Vector2((float(lane) + 0.5) * width, bounds.y * 0.825)
		if font_size >= 9 and bounds.y > 70.0:
			var text := "C%d" % (1 + (lane - FIRST_C) / OCTAVE)
			MusicNotationRenderer.draw_centered_text(self, (center + Vector2(0.0, font_size * 0.32)).round(), text, font, font_size, Color(ink, 0.56))
		elif width >= 6.0:
			draw_circle(center, 1.2, Color(ink, 0.60), true, -1.0, true)
	pass
