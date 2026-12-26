class_name ServalLifeCoat
extends VisualEffect

## Gilded Silk / 流光织锦. Keep the existing visual ID for saved preferences.
## The cloth and its shadow share one mesh, including both sides of the seam.
## Only this light field blooms. The chat stays at native resolution.

const Motion := preload("LatticeMotion.gd")
const SILK := preload("LatticeSilk.gdshader")
const TRANSMISSION := preload("LatticeTransmission.gdshader")
const DEPTH := preload("LatticeDepth.gdshader")
const LATTICE := preload("Lattice.gdshader")
const WASH := preload("ServalLifeCoatWash.gdshader")
const COMPOSITE := preload("ServalLifeCoat.gdshader")

const DESKTOP_BUDGET := 3840.0 * 2160.0
const MOBILE_BUDGET := 1440.0 * 900.0
const MAX_FOLD_TILE := 1152.0
const FRINGE_ROWS := 22
const STAMENS := 63
const STAMEN_STEPS := 24
const STITCHES_PER_SOURCE := 640

var motion := Motion.new()
var folds: SubViewport
var depth := ShaderMaterial.new()
var nearest := ShaderMaterial.new()
var farthest := ShaderMaterial.new()
var depth_views: Array[ShaderMaterial] = [depth, nearest, farthest]
var underlay: SubViewport
var field: SubViewport
var glow: SubViewport
var bloom: SubViewport
var lattice := ShaderMaterial.new()
var composite := ShaderMaterial.new()
var silk := ShaderMaterial.new()
var inner_silk := ShaderMaterial.new()
var cloth_materials: Array[ShaderMaterial] = [silk, inner_silk]
var projection_materials: Array[ShaderMaterial] = [lattice, depth, nearest, farthest, silk, inner_silk]
var lit_materials: Array[ShaderMaterial] = [lattice, silk, inner_silk]
var particles: MultiMeshInstance3D
var panels := MultiMesh.new()
var fringe_start: int
var stamen_start: int
var surface: ColorRect


func _ready() -> void:
	super()
	# Nested viewports guarantee draw order from the folds to the two glow passes.
	bloom = make_target("Bloom")
	add_child(bloom)
	glow = make_target("Diffusion")
	bloom.add_child(glow)
	field = make_stage("Lattice")
	glow.add_child(field)
	underlay = make_stage("TransmittedSilk")
	field.add_child(underlay)
	folds = make_stage("Folds")
	underlay.add_child(folds)
	build_surface_mesh()
	build_lattice()
	var wind := make_wind_texture()
	for layer in projection_materials:
		layer.set_shader_parameter("wind_profile", wind)
		layer.set_shader_parameter("cycle_seconds", Motion.CYCLE)
	glow.add_child(make_glow(field))
	bloom.add_child(make_glow(glow))
	composite.shader = COMPOSITE
	composite.set_shader_parameter("light_field", field.get_texture())
	composite.set_shader_parameter("diffusion", glow.get_texture())
	composite.set_shader_parameter("bloom", bloom.get_texture())
	surface = make_surface(composite)
	add_child(surface)
	visibility_changed.connect(sync_render_targets)
	update_theme_presentation()
	sync_render_targets()
	pass


## The depth atlas, the fabric beneath the front fold and the visible
## sheet each have their own camera, with the same projection.
func make_stage(target_name: String) -> SubViewport:
	var stage := make_target(target_name)
	stage.disable_3d = false
	stage.own_world_3d = true
	var camera := Camera3D.new()
	camera.position.z = 2.25
	stage.add_child(camera)
	return stage


func build_surface_mesh() -> void:
	var sheet := PlaneMesh.new()
	sheet.orientation = PlaneMesh.FACE_Z
	var mobile := OS.has_feature("mobile")
	sheet.subdivide_width = 255 if mobile else 511
	sheet.subdivide_depth = 47 if mobile else 79
	# Duplicating the centre seam keeps the two halves independent when
	# they part. No stretched triangle can hide the fabric beneath the gap.
	panels.transform_format = MultiMesh.TRANSFORM_3D
	panels.mesh = sheet
	panels.instance_count = 6
	for panel in panels.instance_count:
		panels.set_instance_transform(panel, Transform3D.IDENTITY)
	# The three views occupy adjacent tiles in a single low resolution target.
	for index in depth_views.size():
		var view := depth_views[index]
		view.shader = DEPTH
		view.set_shader_parameter("view_index", index)
		var mesh := MultiMeshInstance3D.new()
		mesh.multimesh = panels
		mesh.material_override = view
		folds.add_child(mesh)
	# The front and all underlying folds share geometry and yarns.
	var grain := make_grain()
	for material_item in cloth_materials:
		var cloth := MultiMeshInstance3D.new()
		cloth.multimesh = panels
		material_item.shader = TRANSMISSION if material_item == inner_silk else SILK
		material_item.set_shader_parameter("folds", folds.get_texture())
		material_item.set_shader_parameter("grain_tile", grain)
		cloth.material_override = material_item
		var target := underlay if material_item == inner_silk else field
		target.add_child(cloth)
	silk.set_shader_parameter("transmitted", underlay.get_texture())
	pass


func build_lattice() -> void:
	var segments := 160 if OS.has_feature("mobile") else 280
	lattice.shader = LATTICE
	lattice.set_shader_parameter("fringe_segments", float(segments))
	lattice.set_shader_parameter("fringe_rows", float(FRINGE_ROWS))
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	lattice.set_shader_parameter("stitches_per_source", float(STITCHES_PER_SOURCE))
	# Keep optional decoration at the end so the open poses skip those vertices.
	fringe_start = STITCHES_PER_SOURCE * (1 + Motion.MAX_PULSES)
	lattice.set_shader_parameter("fringe_start", float(fringe_start))
	stamen_start = fringe_start + 2 * segments * FRINGE_ROWS
	lattice.set_shader_parameter("stamen_start", float(stamen_start))
	lattice.set_shader_parameter("stamen_steps", float(STAMEN_STEPS))
	batch.instance_count = stamen_start + STAMENS * STAMEN_STEPS
	# Vertices are generated from INSTANCE_ID in clip coordinates.
	batch.custom_aabb = AABB(-Vector3.ONE, Vector3.ONE * 2.0)
	particles = MultiMeshInstance3D.new()
	particles.multimesh = batch
	particles.material_override = lattice
	field.add_child(particles)
	pass


## Both wind responses use signed channels. Every stage samples this
## same map, including the two surfaces seen through one another.
static func make_wind_texture() -> ImageTexture:
	var data := Motion.wind.lift.to_byte_array()
	data.append_array(Motion.wind.wake.to_byte_array())
	var image := Image.create_from_data(Motion.wind.lift.size(), 2, false, Image.FORMAT_RGBAF, data)
	image.convert(Image.FORMAT_RGBAH)
	return ImageTexture.create_from_image(image)


## A small repeatable noise tile keeps the fibres stable across resizes.
static func make_grain() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18647
	var data := PackedByteArray()
	data.resize(128 * 128)
	for i in data.size():
		data[i] = rng.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(128, 128, false, Image.FORMAT_R8, data))


func make_target(target_name: String) -> SubViewport:
	var target := SubViewport.new()
	target.name = target_name
	target.disable_3d = true
	target.transparent_bg = true
	target.gui_disable_input = true
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return target


func make_glow(source: SubViewport) -> ColorRect:
	var wash := ShaderMaterial.new()
	wash.shader = WASH
	wash.set_shader_parameter("light_field", source.get_texture())
	return make_surface(wash)


func make_surface(shader_material: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.material = shader_material
	return rect


func on_resized() -> void:
	if field != null:
		sync_render_targets()
	pass


## VisualControl can keep a hidden effect until the next run. Release large
## render targets after the fade and rebuild only their sizes when shown.
func sync_render_targets() -> void:
	var live := is_visible_in_tree() and size.x >= 2.0 and size.y >= 2.0
	var mode := SubViewport.UPDATE_ALWAYS if live else SubViewport.UPDATE_DISABLED
	for target: SubViewport in [folds, underlay, field, glow, bloom]:
		target.render_target_update_mode = mode
		if not live:
			target.size = Vector2i(2, 2)
	if not live:
		return
	var pixels := size * get_global_transform_with_canvas().get_scale().abs()
	var budget := MOBILE_BUDGET if OS.has_feature("mobile") else DESKTOP_BUDGET
	var ratio := minf(1.0, sqrt(budget / maxf(1.0, pixels.x * pixels.y)))
	field.size = Vector2i((pixels * ratio).round()).maxi(2)
	var smooth_edges := not OS.has_feature("mobile") and field.size.x * field.size.y <= 2560 * 1440
	field.msaa_3d = Viewport.MSAA_2X if smooth_edges else Viewport.MSAA_DISABLED
	glow.size = Vector2i((Vector2(field.size) * 0.25).ceil()).maxi(2)
	bloom.size = Vector2i((Vector2(glow.size) * 0.25).ceil()).maxi(2)
	# Align the depth texels with the transmitted light. Keep narrow
	# glints on small windows, and bound the total width of the atlas.
	var scale_limit := 0.25 if OS.has_feature("mobile") else 0.5
	var tile_ratio := minf(scale_limit, MAX_FOLD_TILE / maxi(field.size.x, field.size.y))
	underlay.size = Vector2i((Vector2(field.size) * tile_ratio).ceil()).maxi(2)
	folds.size = Vector2i(underlay.size.x * depth_views.size(), underlay.size.y)
	for layer in projection_materials:
		layer.set_shader_parameter("resolution", Vector2(field.size))
	upload_motion()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_theme_color_changed() -> void:
	update_theme_presentation()
	pass


## The same target stores emitted light on dark and absorbed light on paper.
func update_theme_presentation() -> void:
	var dark := ThemeColor.is_dark_theme()
	var accent := ThemeColor.accent_theme_color()
	var middle := VisualColor.appearance_color(accent)
	var cool := VisualColor.appearance_color(accent, 0.166, 0.94, 1.04)
	var iris := VisualColor.appearance_color(accent, 0.271, 0.87, 1.06)
	var petal := Color("#ff4d86") if dark else Color("#c52659")
	var gold := Color("#ff952c") if dark else Color("#c76014")
	var glint := Color("#f6fffc") if dark else VisualColor.ink_color(accent, 0.075, 0.7, 0.44)
	for layer in lit_materials:
		layer.set_shader_parameter("base_tint", middle)
		layer.set_shader_parameter("cool_tint", cool)
		layer.set_shader_parameter("iris_tint", iris)
		layer.set_shader_parameter("petal_tint", petal)
		layer.set_shader_parameter("silk_tint", gold)
		layer.set_shader_parameter("glint_tint", glint)
		layer.set_shader_parameter("error_tint", VisualColor.appearance_color(Colors.error))
		layer.set_shader_parameter("night", dark)
	composite.set_shader_parameter("night", dark)
	composite.set_shader_parameter("paper", Colors.app_background)
	pass


func fade_in_seconds() -> float:
	return 0.48


func fade_out_seconds() -> float:
	return Motion.RELEASE_SECONDS


func on_agent_start(_session_id: int) -> void:
	motion = Motion.new()
	motion.sweep()
	upload_motion()
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	motion.finish(StringUtils.is_not_blank(error_message), is_user_stop(error_message))
	pass


func on_turn_start(_session_id: int) -> void:
	motion.sweep()
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	motion.feed(chunk.length(), stream_kind == OpenAiClient.STREAM_KIND_REASONING)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	motion.sweep()
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	motion.ripple(SimulationEffect.tool_anchor(tool_name), 0.72)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, tool_name: String, result: AgentToolResult) -> void:
	motion.ripple(SimulationEffect.tool_anchor(tool_name), -1.0 if result != null and result.is_error else 1.0)
	pass


func _process(delta: float) -> void:
	if is_visible_in_tree():
		advance_animation(delta, get_local_mouse_position())
	pass


func advance_animation(delta: float, local: Vector2) -> void:
	if size.x < 2.0 or size.y < 2.0:
		return
	var dt := minf(delta, 0.1)
	motion.follow_pointer(dt, local / size, not motion.finishing and Rect2(Vector2.ZERO, size).has_point(local))
	motion.advance(dt)
	upload_motion()
	pass


## The first pair is the main cloth. The second carries the loose ends.
## Only the knot and the growing petals need all three pairs at once.
func select_layers(forms: Vector4) -> void:
	var tails := forms.z > 0.0 or (forms.w > 0.0 and forms.x < 0.35)
	var panel_count := 2
	if tails:
		panel_count = 6 if forms.z > 0.0 and forms.w > 0.0 else 4
	if panels.visible_instance_count != panel_count:
		panels.visible_instance_count = panel_count
	var count := fringe_start
	if forms.w > 0.89:
		count = particles.multimesh.instance_count
	elif tails:
		count = stamen_start
	if particles.multimesh.visible_instance_count != count:
		particles.multimesh.visible_instance_count = count
	pass


func upload_motion() -> void:
	if field == null:
		return
	var forms := motion.shape_weights()
	select_layers(forms)
	var opening := motion.bloom_progress()
	var wind_shift := Motion.wind.travel_offset(motion.flow)
	var pointer := Vector4(motion.pointer.x, motion.pointer.y, motion.wake.x, motion.wake.y)
	for material_item in projection_materials:
		material_item.set_shader_parameter("flow", motion.flow)
		material_item.set_shader_parameter("wind_shift", wind_shift)
		material_item.set_shader_parameter("elapsed", motion.elapsed)
		material_item.set_shader_parameter("release", motion.release)
		material_item.set_shader_parameter("forms", forms)
		material_item.set_shader_parameter("opening", opening)
		material_item.set_shader_parameter("pointer", pointer)
		material_item.set_shader_parameter("pointer_strength", motion.pointer_opacity)
		material_item.set_shader_parameter("pulses", motion.pulses)
		material_item.set_shader_parameter("energy", motion.energy)
	for cloth in cloth_materials:
		cloth.set_shader_parameter("reasoning", motion.reasoning)
		cloth.set_shader_parameter("crest", motion.crest)
		cloth.set_shader_parameter("completed", motion.completed)
	pass
