class_name TaiChi
extends VisualEffect

## A falling star opens the scroll. The same landscape returns after the final seal.
## Each lifecycle concern lives in its own flow so later sequences stay isolated.

## Enables the complete eight-trigram showcase for visual previews and tests.
## Production keeps the ordinary short completion wait.
static var complete_animation_on_agent_end: bool = false

const Asterisms := preload("res://agent/views/visuals/tai_chi/TaiChiAsterisms.gd")
const Genesis := preload("res://agent/views/visuals/tai_chi/TaiChiGenesis.gd")
const Koi := preload("res://agent/views/visuals/tai_chi/TaiChiKoi.gd")
const Air := preload("res://agent/views/visuals/tai_chi/TaiChiAir.gd")
const COMPLETION_SECONDS := 1.25
const READING_SECONDS := 4.0
const READING_FADE_SECONDS := 0.16
const READING_RETURN_SECONDS := 0.85
const FILL_SHADER_PATH := "res://agent/views/visuals/tai_chi/TaiChiFill.gdshader"
const FILL_ALPHA := 0.86
const FILL_EXTENT := 1.16

const STAGE_SECONDS := [
	TaiChiOpeningFlow.REVEAL_SECONDS, TaiChiDualityFlow.TRANSITION_SECONDS,
	TaiChiFormationFlow.TRANSITION_SECONDS, TaiChiEvolutionFlow.TRANSITION_SECONDS,
	TaiChiBaguaFlow.TRANSITION_SECONDS, TaiChiCarouselFlow.TOTAL_SECONDS,
	TaiChiHexagramFlow.TRANSITION_SECONDS, TaiChiDivinationFlow.TOTAL_SECONDS,
]

var asterisms := Asterisms.new()
var genesis := Genesis.new()
var tai_chi_opening_flow := TaiChiOpeningFlow.new()
var tai_chi_duality_flow := TaiChiDualityFlow.new()
var tai_chi_formation_flow := TaiChiFormationFlow.new()
var tai_chi_evolution_flow := TaiChiEvolutionFlow.new()
var tai_chi_bagua_flow := TaiChiBaguaFlow.new()
var tai_chi_carousel_flow := TaiChiCarouselFlow.new()
var tai_chi_hexagram_flow := TaiChiHexagramFlow.new()
var tai_chi_divination_flow := TaiChiDivinationFlow.new()
var tai_chi_element_background := TaiChiElementBackground.new()
var stages := [
	tai_chi_opening_flow, tai_chi_duality_flow, tai_chi_formation_flow, tai_chi_evolution_flow,
	tai_chi_bagua_flow, tai_chi_carousel_flow, tai_chi_hexagram_flow, tai_chi_divination_flow,
]
var stage_index := 0
var scroll_time := 0.0
var foreground: Control
var fill_layer: ColorRect
var fill_material: ShaderMaterial
var chat_overlay := false
var reading_left := 0.0
var reading_blend := 0.0


func _ready() -> void:
	super._ready()
	chat_overlay = get_parent() is VisualControl and not complete_animation_on_agent_end
	set_process_input(chat_overlay)
	prepare_label_fonts()
	tai_chi_element_background.create(self)
	genesis.create(self)
	update_backing()
	create_fill_layer()
	foreground = Control.new()
	foreground.name = "Ink"
	foreground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foreground.draw.connect(draw_foreground)
	add_child(foreground)
	update_layers()
	pass


## Use the hand-drawn opening to load the two faces in reveal order.
## The shared wrappers retain the files even if this overlay is dismissed.
static func prepare_label_fonts() -> void:
	if Fonts.light_font == null:
		var light := await ResourceHelper.async_load(Fonts.LIGHT_PATH)
		if light != null:
			Fonts.light()
	if Fonts.medium_font == null:
		var medium := await ResourceHelper.async_load(Fonts.MEDIUM_PATH)
		if medium != null:
			Fonts.medium()
	pass


func fade_in_seconds() -> float:
	return 0.18


func fade_out_seconds() -> float:
	return 0.55


func on_agent_start(_session_id: int) -> void:
	# A queued run can reuse this instance during the preceding fade.
	if tai_chi_divination_flow.animation_finished():
		for stage in stages:
			stage.reset()
		stage_index = 0
		scroll_time = 0.0
	update_layers()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if complete_animation_on_agent_end and StringUtils.is_blank(error_message):
		while is_inside_tree() and (not tai_chi_divination_flow.active or not tai_chi_divination_flow.animation_finished()):
			await get_tree().process_frame
		return
	if is_inside_tree():
		await get_tree().create_timer(COMPLETION_SECONDS).timeout
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	if reading_left > 0.0 or reading_blend > 0.0:
		update_reading(delta)
	if advance_timeline(delta):
		update_layers()
	pass


## Let the chat surface through during scrolling, selection and typing.
## Passive pointer movement leaves the animation alone. Never consume input.
func _input(event: InputEvent) -> void:
	if not visible or not chat_overlay:
		return
	if event is InputEventMouseMotion:
		if event.button_mask != 0:
			reading_left = READING_SECONDS
	elif event is InputEventPanGesture or event is InputEventScreenDrag:
		reading_left = READING_SECONDS
	elif (event is InputEventMouseButton or event is InputEventKey or event is InputEventScreenTouch) and event.is_pressed():
		reading_left = READING_SECONDS
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chat_overlay and stream_kind == OpenAiClient.STREAM_KIND_CONTENT and not chunk.is_empty():
		reading_left = READING_SECONDS
	pass


## Apply the blend to the individual layers. VisualEffect owns the parent
## fade, including when a new session interrupts a pending exit.
func update_reading(delta: float) -> void:
	var held := minf(reading_left, delta)
	reading_left -= held
	var next := minf(1.0, reading_blend + held / READING_FADE_SECONDS)
	next = maxf(0.0, next - (delta - held) / READING_RETURN_SECONDS)
	if next == reading_blend:
		return
	reading_blend = next
	var amount := smoothstep(0.0, 1.0, reading_blend)
	genesis.layer.self_modulate.a = lerpf(1.0, 0.047, amount)
	foreground.self_modulate.a = lerpf(1.0, 0.034, amount)
	fill_layer.self_modulate.a = lerpf(1.0, 0.068, amount)
	tai_chi_element_background.material.set_shader_parameter("reading", amount)
	pass


## Pass only unused time to the next stage. A slow frame must not advance
## several consecutive animations by the same delta.
func advance_timeline(delta: float) -> bool:
	var changed := false
	while stage_index < stages.size():
		var stage: Variant = stages[stage_index]
		var remaining: float = STAGE_SECONDS[stage_index] - stage.elapsed
		var step := minf(delta, remaining)
		scroll_time += step
		changed = stage.advance(step) or changed
		if delta < remaining:
			break
		delta -= remaining
		stage_index += 1
		if stage_index == stages.size():
			break
		if stages[stage_index] == tai_chi_hexagram_flow:
			tai_chi_hexagram_flow.begin(tai_chi_carousel_flow.ring_rotation())
		else:
			stages[stage_index].begin()
		changed = true
	return changed


func on_resized() -> void:
	update_layers()
	pass


func on_theme_changed() -> void:
	update_backing()
	update_layers()
	pass


func on_theme_color_changed() -> void:
	update_backing()
	update_layers()
	pass


func update_backing() -> void:
	if chat_overlay:
		tai_chi_element_background.material.set_shader_parameter("paper", Color(Colors.app_background, 0.975))
	pass


## Keep all pens, headings and engraved marks in the same coordinate system
## above 1080p. CanvasItem transforms draw directly to the native framebuffer.
static func art_scale(view: Vector2) -> float:
	return maxf(1.0, minf(view.x, view.y) / 1080.0)


## Ease the lake and the returning boat to rest before the result hold.
## A resize or theme change during the hold must redraw the very same frame.
func painting_time() -> float:
	const SETTLE_SECONDS := 1.5
	var until_hold := TaiChiDivinationFlow.TOTAL_SECONDS - TaiChiDivinationFlow.RESULT_HOLD_SECONDS - tai_chi_divination_flow.elapsed
	var settle := clampf(SETTLE_SECONDS - until_hold, 0.0, SETTLE_SECONDS)
	return scroll_time - 0.5 * settle * settle / SETTLE_SECONDS + minf(0.0, until_hold)


## Frame the whole instrument in the sky, draw back during the last breath,
## then follow the shock front forward. The dial never crosses the short edge.
## Both the canvas and the shader use this lens, so a star stays on its slot.
func compass_scale(side: float) -> float:
	if not tai_chi_hexagram_flow.active:
		return 1.0
	var time := tai_chi_hexagram_flow.elapsed
	var divination := tai_chi_divination_flow
	var hit := divination.time_from_landing()
	var pull := 0.104 * smoothstep(0.0, 2.73, time) - 0.078 * smoothstep(2.73, TaiChiHexagramFlow.TRANSITION_SECONDS, time)
	pull += 0.071 * smoothstep(0.0, 1.82, divination.elapsed)
	pull -= 0.108 * smoothstep(3.26, 5.42, divination.elapsed)
	pull += 0.161 * smoothstep(-2.03, -0.04, hit)
	pull -= 0.188 * smoothstep(0.0, 0.36, hit)
	pull += 0.038 * smoothstep(0.36, 1.14, hit)
	return 1.0 - pull * smoothstep(391.0, 782.0, side)


func update_layers() -> void:
	var unit := art_scale(size)
	var area := size / unit
	var lens := compass_scale(minf(area.x, area.y))
	if foreground != null:
		foreground.size = area
		foreground.scale = Vector2.ONE * (unit * lens)
		foreground.position = size * (0.5 - 0.5 * lens)
		foreground.queue_redraw()
	tai_chi_element_background.update(area, painting_time(), lens, tai_chi_bagua_flow, tai_chi_carousel_flow,
		tai_chi_hexagram_flow, tai_chi_divination_flow)
	var disc := update_fill_layer()
	genesis.update(area, scroll_time, tai_chi_element_background.horizon, Vector2(disc.x, disc.y), disc.z, tai_chi_duality_flow.progress(),
		tai_chi_formation_flow.outer_progress(), tai_chi_formation_flow.fill_progress(), tai_chi_evolution_flow, tai_chi_bagua_flow)
	pass


## Resolve the geometry once for the jade disc and its surrounding light.
func update_fill_layer() -> Vector3:
	var unit := art_scale(size)
	var area := size / unit
	var origin := tai_chi_formation_flow.symbol_center(area)
	var radius := tai_chi_formation_flow.symbol_radius(area)
	if tai_chi_bagua_flow.active:
		radius = tai_chi_bagua_flow.taiji_radius(area, tai_chi_evolution_flow)
		origin = tai_chi_bagua_flow.taiji_center(area, tai_chi_evolution_flow)
	elif tai_chi_evolution_flow.active:
		radius = tai_chi_evolution_flow.symbol_radius(area)
		origin = tai_chi_evolution_flow.symbol_center(area)
	position_fill(origin * unit, radius * unit)
	return Vector3(origin.x, origin.y, radius)


func create_fill_layer() -> void:
	fill_layer = ColorRect.new()
	fill_layer.name = "FillLayer"
	fill_layer.visible = false
	fill_layer.z_index = -1
	fill_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill_layer.color = Color.WHITE
	fill_material = ShaderMaterial.new()
	fill_material.shader = load(FILL_SHADER_PATH) as Shader
	fill_material.set_shader_parameter("extent", FILL_EXTENT)
	fill_layer.material = fill_material
	add_child(fill_layer)
	pass


func position_fill(symbol_center: Vector2, disc_radius: float) -> void:
	if fill_layer == null or fill_material == null:
		return
	var reveal := tai_chi_formation_flow.fill_progress() if tai_chi_formation_flow.active else 0.0
	var taiji_alpha := tai_chi_carousel_flow.taiji_opacity() if tai_chi_carousel_flow.active else 1.0
	fill_layer.visible = reveal * taiji_alpha > 0.0 and minf(size.x, size.y) >= 180.0
	if fill_layer.visible:
		fill_material.set_shader_parameter("opacity", smoothstep(0.0, 0.45, reveal) * FILL_ALPHA * taiji_alpha)
		fill_material.set_shader_parameter("wetting", reveal)
		fill_material.set_shader_parameter("accent", ThemeColor.accent_theme_color())
		var time := tai_chi_formation_flow.elapsed + tai_chi_evolution_flow.elapsed + tai_chi_bagua_flow.elapsed + tai_chi_carousel_flow.elapsed
		fill_material.set_shader_parameter("elapsed", time)
		var radius := disc_radius * FILL_EXTENT
		fill_layer.position = symbol_center - Vector2(radius, radius)
		fill_layer.size = Vector2.ONE * radius * 2.0
		fill_layer.pivot_offset = fill_layer.size * 0.5
		var spin := Genesis.jade_angle(scroll_time) if scroll_time < Genesis.STILL else 0.0
		fill_material.set_shader_parameter("birth_rotation", spin)
		fill_layer.rotation = tai_chi_carousel_flow.taiji_rotation() if tai_chi_carousel_flow.active else 0.0
		fill_material.set_shader_parameter("lamp_dir", Vector2.from_angle(-2.22 - fill_layer.rotation - spin))
	pass


func draw_foreground() -> void:
	var area := foreground.size
	if area.x < 180.0 or area.y < 180.0:
		return
	var center := area * 0.5
	var sky_time := tai_chi_carousel_flow.elapsed - TaiChiCarouselFlow.TOTAL_SECONDS + tai_chi_hexagram_flow.elapsed
	Air.draw(foreground, painting_time(), tai_chi_element_background.horizon, tai_chi_bagua_flow.taiji_progress(),
		tai_chi_hexagram_flow.split_progress(), tai_chi_divination_flow.flight_progress(), tai_chi_carousel_flow, sky_time)
	tai_chi_carousel_flow.passage.draw_bloom(foreground, sky_time, tai_chi_hexagram_flow.split_progress())
	TaiChiOpeningFlow.draw_flock(foreground, scroll_time)
	if not tai_chi_bagua_flow.active:
		Genesis.draw_corona(foreground, tai_chi_evolution_flow.symbol_center(area), tai_chi_evolution_flow.symbol_radius(area), scroll_time)
	if tai_chi_evolution_flow.active and not tai_chi_bagua_flow.active:
		asterisms.draw(foreground, tai_chi_evolution_flow)
	if tai_chi_evolution_flow.active and not tai_chi_hexagram_flow.active:
		var gather := tai_chi_bagua_flow.taiji_progress()
		var opacity := smoothstep(0.79, 1.0, tai_chi_evolution_flow.shrink_progress()) * tai_chi_carousel_flow.taiji_opacity()
		Koi.draw_pair(foreground, scroll_time, gather, opacity)
	if not tai_chi_duality_flow.active:
		tai_chi_opening_flow.draw(foreground, center, area.x)
	elif tai_chi_divination_flow.active:
		tai_chi_divination_flow.draw(foreground)
	elif tai_chi_hexagram_flow.active:
		tai_chi_hexagram_flow.draw(foreground, tai_chi_bagua_flow)
	elif tai_chi_carousel_flow.active:
		tai_chi_carousel_flow.draw(foreground, tai_chi_bagua_flow)
	elif tai_chi_bagua_flow.active:
		tai_chi_evolution_flow.draw(foreground, tai_chi_bagua_flow.hierarchy_opacity(), false)
		tai_chi_bagua_flow.draw(foreground, tai_chi_evolution_flow)
	elif tai_chi_evolution_flow.active:
		tai_chi_evolution_flow.draw(foreground)
	elif tai_chi_formation_flow.active:
		var previous := tai_chi_formation_flow.previous_state_opacity()
		if previous > 0.0:
			var gap := minf(105.0, area.y * 0.14)
			tai_chi_duality_flow.draw_labels(foreground, center, minf(area.x * 0.38, 620.0), center.y - gap * 0.5, center.y + gap * 0.5, 1.0, previous)
			tai_chi_duality_flow.draw_bottom_title(foreground, center, gap, 1.0, previous)
		tai_chi_formation_flow.draw(foreground, center, area.x)
	else:
		var opening_line_y := center.y + minf(132.0, area.y * 0.17)
		tai_chi_opening_flow.draw_title(foreground, Vector2(center.x, opening_line_y - minf(170.0, area.y * 0.22)), tai_chi_duality_flow.title_opacity())
		tai_chi_duality_flow.draw(foreground, center, area.x)
	pass
