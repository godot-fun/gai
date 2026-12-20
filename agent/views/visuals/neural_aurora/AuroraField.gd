extends TextureRect

## Render at most two live scenes, then protect the text behind the final image.
## The second buffer exists only after the first spatial transition. It never
## updates while the main camera is travelling alone.
const DIRECTORY := "res://agent/views/visuals/neural_aurora/"
const Score := preload(DIRECTORY + "AuroraScore.gd")
const Stage := preload(DIRECTORY + "AuroraStage.gd")
const DISPLAY := preload(DIRECTORY + "AuroraOverlay.gdshader")
const MAX_PIXELS := 3840 * 2160
const MAX_EDGE := 8192
const PARKED_SIZE := Vector2i(2, 2)

var stage: Stage
var destination: Stage
var dual := false
var recalling := false
var windows: Array[ShaderMaterial] = []
var light := false
var foreground: Color
var positive: Color
var negative: Color
var overlay := ShaderMaterial.new()
var caption: SubViewport
var caption_anchor := Vector2.ZERO
var caption_tracks_core := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage = Stage.new()
	stage.size = PARKED_SIZE
	add_child(stage)
	windows.assign([stage.lens, stage.scenery.sky.material, stage.scenery.voyagers.material, stage.scenery.flock.material])
	caption = make_buffer()
	overlay.shader = DISPLAY
	overlay.set_shader_parameter("caption", caption.get_texture())
	material = overlay
	texture = stage.get_texture()
	resized.connect(update_rendering)
	visibility_changed.connect(update_rendering)
	update_rendering()
	pass


func make_buffer() -> SubViewport:
	var buffer := SubViewport.new()
	buffer.size = PARKED_SIZE
	buffer.disable_3d = true
	buffer.gui_disable_input = true
	buffer.transparent_bg = true
	buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(buffer)
	return buffer


## Rasterize only when the text or typography changes, even if the glow moves every frame.
func draw_caption(bounds: Vector2, center: Vector2, step_y: float) -> void:
	caption.size = Vector2i(bounds.ceil()).maxi(2)
	caption.render_target_update_mode = SubViewport.UPDATE_ONCE
	caption_anchor = center
	caption_tracks_core = step_y > 0.0
	overlay.set_shader_parameter("caption_center", center)
	overlay.set_shader_parameter("line_step", step_y)
	pass


func update_rendering() -> void:
	# VisualControl can keep the last hidden effect around until the next run.
	if not is_visible_in_tree() or size.x < 2.0 or size.y < 2.0:
		stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		stage.size = PARKED_SIZE
		if destination != null:
			destination.render_target_update_mode = SubViewport.UPDATE_DISABLED
			destination.size = PARKED_SIZE
		return
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	overlay.set_shader_parameter("canvas_size", size)
	var bounds := stage_size(size)
	stage.fit(bounds)
	if (dual or recalling) and destination != null:
		destination.fit(bounds)
		destination.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


## Keep a single scale on both axes, including very wide multi-monitor layouts.
static func stage_size(bounds: Vector2) -> Vector2i:
	var area := maxf(1.0, bounds.x * bounds.y)
	var longest := maxf(1.0, maxf(bounds.x, bounds.y))
	var factor := minf(1.0, minf(sqrt(MAX_PIXELS / area), MAX_EDGE / longest))
	return Vector2i((bounds * factor).floor()).maxi(2)


func sync_palette(accent: Color, success: Color, error: Color, light_theme: bool) -> void:
	foreground = accent
	positive = success
	negative = error
	light = light_theme
	stage.sync_palette(accent, success, error, light_theme)
	if destination != null:
		destination.sync_palette(accent, success, error, light_theme)
	pass


func prepare_destination() -> void:
	if destination == null:
		destination = Stage.new()
		destination.scenery.geometry = stage.scenery.geometry
		destination.size = PARKED_SIZE
		stage.add_child(destination)
		destination.sync_palette(foreground, positive, negative, light)
		for window: ShaderMaterial in windows:
			window.set_shader_parameter(&"beyond", destination.get_texture())
	destination.fit(stage.size)
	destination.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func set_score(score: Score, completion: float) -> void:
	dual = score.passage != Score.Passage.DUST and score.transition > 0.0
	var origin := stage.paint(score, completion, Stage.View.SOURCE if dual else Stage.View.SOLO)
	var phase := (score.elapsed - score.arrival) / score.shot.hold
	recalling = score.recollection != null and phase > 0.026 and phase < 0.979 and completion < 0.37
	for window: ShaderMaterial in windows:
		window.set_shader_parameter(&"echo_kind", score.echo if recalling else Score.Echo.NONE)
		if recalling:
			var blend := smoothstep(0.026, 0.34, phase) * (1.0 - smoothstep(0.771, 0.979, phase))
			window.set_shader_parameter(&"echo_weight", blend * (1.0 - smoothstep(0.0, 0.37, completion)))
	stage.lens.set_shader_parameter(&"portal", score.passage if dual else Score.Passage.DUST)
	if dual:
		prepare_destination()
		var other := destination.paint(score, completion, Stage.View.DESTINATION)
		origin = origin.lerp(other, smoothstep(0.18, 0.82, score.transition))
		var route := Vector4(score.transition, score.shot.seed_value, score.next_shot.seed_value, score.path_id)
		stage.lens.set_shader_parameter(&"route", route)
	elif recalling:
		prepare_destination()
		destination.paint(score, 0.0, Stage.View.MEMORY)
	if caption_tracks_core:
		overlay.set_shader_parameter(&"caption_center", caption_anchor + origin * minf(size.x, size.y))
	pass


func show_comet(amount: float) -> void:
	stage.show_comet(amount)
	if dual:
		destination.show_comet(amount)
	elif recalling:
		destination.show_comet(0.0)
	pass


func set_uniform(key: StringName, value: Variant) -> void:
	stage.set_uniform(key, value)
	if dual:
		destination.set_uniform(key, value)
	elif recalling:
		var shared := key == &"age" or key == &"flow_time" or key == &"energy" or key == &"detail"
		destination.set_uniform(key, value if shared else 0.0)
	pass
