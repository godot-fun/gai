extends Node2D

## One piece of glass per white key, with a black cap shared by the keys on either side.
## The keybed is drawn in a single pass. All the colours and their envelopes travel together.
const KEYBED := preload("keyboard.gdshader")
const FIRST_C := 2
const OCTAVE := 7
const RAKE := 0.012
const CAP_HEIGHT := 0.605
const CAP_WIDTH := 0.30
# White keys start on A0. The cap after B or E is absent (sentinel 1.0).
const BIAS := [0.055, 1.0, -0.055, 0.055, 1.0, -0.055, 0.0]
const STEPS := [0, 2, 3, 5, 7, 8, 10]

var bed := ColorRect.new()
var glass := ShaderMaterial.new()
var voices := PackedColorArray()
var black_voices := PackedColorArray()
var bounds := Vector2.ZERO
var octave_size := Typography.label_small
var dark := true
var accent := Color.TRANSPARENT
var gold := Color.WHITE


func _init() -> void:
	glass.shader = KEYBED
	glass.set_shader_parameter(&"rake", RAKE)
	glass.set_shader_parameter(&"bias", PackedFloat32Array(BIAS))
	glass.set_shader_parameter(&"cap_height", CAP_HEIGHT)
	glass.set_shader_parameter(&"cap_width", CAP_WIDTH)
	bed.material = glass
	bed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bed.show_behind_parent = true
	add_child(bed)
	pass


func place(extent: Vector2, count: int, layout_scale: float) -> void:
	bounds = extent
	octave_size = maxi(Typography.label_small, roundi(Typography.LABEL_SMALL * layout_scale))
	voices.resize(count)
	black_voices.resize(count)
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


func has_black(lane: int) -> bool:
	return lane >= 0 and lane < voices.size() - 1 and BIAS[lane % OCTAVE] < 1.0


func midi_note(lane: int, accidental: int) -> int:
	return 21 + 12 * (lane / OCTAVE) + STEPS[lane % OCTAVE] + accidental


func projected_x(lane_x: float, t: float) -> float:
	return bounds.x * (0.5 + (lane_x / voices.size() - 0.5) / (1.0 + RAKE * (1.0 - t)))


func black_tip(seam: int) -> Vector2:
	return Vector2(projected_x(seam + 1.0 + BIAS[seam % OCTAVE], CAP_HEIGHT), bounds.y * CAP_HEIGHT)


## Invert the same projection used by the shader. Return the base natural
## and its sharp, with priority given to the raised cap under the pointer.
func key_at(point: Vector2) -> Vector2i:
	var t := clampf(point.y / maxf(1.0, bounds.y), 0.0, 1.0)
	var u := 0.5 + (point.x / maxf(1.0, bounds.x) - 0.5) * (1.0 + RAKE * (1.0 - t))
	var lane := u * voices.size()
	var seam := floori(lane + 0.5) - 1
	# A projected tip is stored in a Vector2, which rounds to single precision.
	var over_cap := t < CAP_HEIGHT or is_equal_approx(t, CAP_HEIGHT)
	if over_cap and has_black(seam) and absf(lane - (seam + 1.0 + BIAS[seam % OCTAVE])) <= CAP_WIDTH:
		return Vector2i(seam, 1)
	return Vector2i(clampi(floori(lane), 0, voices.size() - 1), 0)


func illuminate(lane: int, ink: Color, power: float, seam: int = -1) -> void:
	if seam >= 0:
		if power > black_voices[seam].a:
			black_voices[seam] = Color(ink, power)
		return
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
	glass.set_shader_parameter(&"black_voices", black_voices)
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
		# Match the rake used by the keybed at the engraved octave.
		var center := Vector2(projected_x(lane + 0.5, 0.825), bounds.y * 0.825)
		if font_size >= 9 and bounds.y > 70.0:
			var text := "C%d" % (1 + (lane - FIRST_C) / OCTAVE)
			MusicNotationRenderer.draw_centered_text(self, (center + Vector2(0.0, font_size * 0.32)).round(), text, font, font_size, Color(ink, 0.74))
		elif width >= 6.0:
			draw_circle(center, 1.2, Color(ink, 0.60), true, -1.0, true)
	pass
