extends SubViewport

## One self-contained light pass. A crossing can render two independently
## moving scenes, with the destination drawn before its parent samples it.
const DIRECTORY := "res://agent/views/visuals/neural_aurora/"
const Score := preload(DIRECTORY + "AuroraScore.gd")
const Scenery := preload(DIRECTORY + "AuroraScenery.gd")
const CURTAIN := preload(DIRECTORY + "AuroraCurtain.gdshader")
const FLOW := preload(DIRECTORY + "AuroraFlow.gdshader")
const GUESTS := preload(DIRECTORY + "AuroraVisitors.gdshader")
const OPTICS := preload(DIRECTORY + "NeuralAurora.gdshader")
const MOTE_COUNT := 24000
const SHEET_COUNT := 3
enum View { SOLO, SOURCE, DESTINATION, MEMORY }

var scenery := Scenery.new()
var sheets: MultiMeshInstance2D
var motes: MultiMeshInstance2D
var surfaces: MultiMeshInstance2D
var visitors: MultiMeshInstance2D
var guest := ShaderMaterial.new()
var skin := ShaderMaterial.new()
var silk := ShaderMaterial.new()
var dust := ShaderMaterial.new()
var lens := ShaderMaterial.new()
var curtain := ShaderMaterial.new()
var crossing: ColorRect
var show_origin := true
var whale_presence := 0.0
var passes: Array[ShaderMaterial] = [silk, dust, lens, skin, guest, curtain]


func _ready() -> void:
	disable_3d = true
	gui_disable_input = true
	transparent_bg = true
	render_target_update_mode = UPDATE_DISABLED
	silk.shader = FLOW
	skin.shader = FLOW
	skin.set_shader_parameter("surfaces", true)
	guest.shader = GUESTS
	dust.shader = FLOW
	dust.set_shader_parameter("particles", true)
	lens.shader = OPTICS
	scenery.build(self, lens)
	curtain.shader = CURTAIN
	crossing = ColorRect.new()
	crossing.material = curtain
	crossing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(crossing)
	crossing.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	crossing.hide()
	sheets = scenery.add_batch(self, Vector2i(511, 63), SHEET_COUNT + 1, silk)
	sheets.multimesh.visible_instance_count = SHEET_COUNT
	surfaces = scenery.add_batch(self, Vector2i(143, 39), Score.MAX_PATCHES * 2, skin)
	surfaces.multimesh.visible_instance_count = 0
	visitors = scenery.add_batch(self, Vector2i(95, 31), int(Score.VISITOR_PATCHES.max()), guest)
	visitors.multimesh.visible_instance_count = 0
	motes = scenery.add_batch(self, Vector2i.ZERO, MOTE_COUNT, dust, true)
	var composite := ColorRect.new()
	composite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite.material = lens
	add_child(composite)
	composite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func fit(bounds: Vector2i) -> void:
	if size == bounds:
		return
	size = bounds
	var pixels := Vector2(size)
	var span := minf(pixels.x, pixels.y)
	var extent := pixels / span
	scenery.resize(pixels)
	sheets.position = pixels * 0.5
	motes.position = sheets.position
	surfaces.position = sheets.position
	visitors.position = sheets.position
	guest.set_shader_parameter("span", span)
	skin.set_shader_parameter("span", span)
	silk.set_shader_parameter("span", span)
	dust.set_shader_parameter("span", span)
	set_uniform("extent", extent)
	pass


func sync_palette(accent: Color, success: Color, error: Color, light_theme: bool) -> void:
	set_uniform("accent_color", accent)
	set_uniform("success_color", success)
	set_uniform("error_color", error)
	lens.set_shader_parameter("light_theme", light_theme)
	pass


func show_comet(amount: float) -> void:
	var count := SHEET_COUNT if show_origin else 0
	if amount > 0.0:
		count += 1
	silk.set_shader_parameter("comet_only", not show_origin)
	if sheets.multimesh.visible_instance_count != count:
		sheets.multimesh.visible_instance_count = count
	pass


func paint(score: Score, completion: float, view: View) -> Vector2:
	var transition := score.transition if view == View.SOLO else 0.0
	var next := view == View.DESTINATION or transition > 0.5
	var plan := score.next_shot if next else score.shot
	var clock := score.incoming.y if next else score.current.y
	if view == View.MEMORY:
		plan = score.recollection
		var phase := (score.elapsed - score.arrival) / score.shot.hold
		clock = plan.arrival + plan.hold * lerpf(0.197, 0.873, phase)
	var progress := minf(transition, 1.0 - transition)
	scenery.perform(plan, clock, progress, completion)
	set_uniform(&"framing", scenery.framing)
	set_uniform(&"staging", scenery.plan.staging)
	set_uniform(&"scene_strength", scenery.reveal)
	var current := score.current if view == View.SOLO else Score.cue(plan.form, clock, plan.seed_value)
	var incoming := score.incoming if view == View.SOLO else current
	var gesture := score.gesture
	var seconds := 0.0 if view in [View.DESTINATION, View.MEMORY] else score.elapsed - score.arrival
	set_visitor(score.shot, seconds, score.transition, completion)
	# skin_visibility() fades both ends completely. Skip those batches, including
	# incoming geometry that has not yet begun to emerge from the dust.
	var reach := 0.74 if gesture == Score.Gesture.WHIRL else 0.5
	var show_current := transition < reach and completion < 0.55
	var show_next := transition > 1.0 - reach and completion < 0.55
	show_origin = (show_current and int(current.x) == Score.Form.AURORA) or (show_next and int(incoming.x) == Score.Form.AURORA)
	# Let the raised canopy and the diving bell meet in the middle. A direct
	# interpolation would clip the poles of the orbit between unlike heights.
	var origin := Score.anchor(current) * (1.0 - smoothstep(0.0, 0.472, transition))
	origin += Score.anchor(incoming) * smoothstep(0.528, 1.0, transition)
	# Reserve room for wing tips and fins in square and portrait windows.
	origin.x *= lerpf(0.26, 1.0, smoothstep(1.0, 1.51, float(size.x) / maxf(1.0, size.y)))
	if scenery.plan.form == Score.Form.HORIZON and scenery.plan.staging != 0:
		var side := 1.0 if scenery.plan.camera % 2 == 0 else -1.0
		var approach := float(scenery.plan.staging % 4) * 0.079 + 0.119
		origin.x += side * approach * lerpf(0.41, 1.0, scenery.room) * scenery.reveal * (1.0 - 0.82 * whale_presence)
	if int(current.x) == Score.Form.HORIZON and whale_presence > 0.0:
		# Sink the moon towards the far shore as the whale crests.
		var drift := 0.186 * smoothstep(0.2, 3.1, seconds)
		origin += Vector2(drift if current.z > 0.5 else -drift, 0.051) * whale_presence
	origin = origin * scenery.framing.z + Vector2(scenery.framing.x, scenery.framing.y)
	origin *= 1.0 - smoothstep(0.0, 0.52, completion)
	set_uniform(&"origin", origin)
	set_uniform(&"act", current)
	set_uniform(&"next_act", incoming)
	set_uniform(&"transition", transition)
	set_uniform(&"gesture", gesture)
	set_uniform(&"alternate", score.alternate)
	set_uniform(&"path_id", score.path_id)
	crossing.visible = transition > 0.001 and transition < 0.999 and completion < 0.5
	skin.set_shader_parameter("first_patch", 0 if show_current else int(current.w))
	var count := (int(current.w) if show_current else 0) + (int(incoming.w) if show_next else 0)
	if surfaces.multimesh.visible_instance_count != count:
		surfaces.multimesh.visible_instance_count = count
	return origin


## Visitors share the same light buffer, including its reflection in the sea.
## No extra draw is submitted between encounters.
func set_visitor(plan: Score.Shot, seconds: float, transition: float, completion: float) -> void:
	var kind := plan.visitor
	var amount := smoothstep(0.0, 1.14, seconds) * (1.0 - smoothstep(0.0, 0.36, transition))
	amount *= 1.0 - smoothstep(0.0, 0.39, completion)
	var whale := amount if kind == Score.Visitor.WHALE else 0.0
	if whale != whale_presence:
		whale_presence = whale
		set_uniform("whale_presence", whale)
	var count := plan.visitor_count() if amount > 0.0 else 0
	if count != visitors.multimesh.visible_instance_count:
		visitors.multimesh.visible_instance_count = count
	if count > 0:
		guest.set_shader_parameter("visitor", kind)
		guest.set_shader_parameter("whale_pair", plan.whale_pair())
		guest.set_shader_parameter("backdrop", plan.setting)
		guest.set_shader_parameter("visit_time", seconds)
		guest.set_shader_parameter("presence", amount)
	pass


func set_uniform(key: StringName, value: Variant) -> void:
	for shader: ShaderMaterial in passes:
		shader.set_shader_parameter(key, value)
	pass
