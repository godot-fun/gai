extends SubViewport

## Track the visible surfaces in this viewport. A reduced distance field selects
## the nearest region, then the surface shader draws its exact rounded outline.

const DISTANCE_SHADER := preload("ContourField.gdshader")
const CHARGE_SHADER := preload("ContourCharge.gdshader")
const MAX_CELLS := 1024 * 640
# Matches the uniform array sizes in the two shaders that read the layout.
const MAX_REGIONS := 32
const FLASH_SECONDS := 0.56

var source: Viewport
var overlay: CanvasLayer
var effect: Control
var display: ShaderMaterial
var capture := SubViewport.new()
var layout_material := ShaderMaterial.new()
var charge_material := ShaderMaterial.new()
var priming := true
var decay_remainder := 0.0
var bounds := PackedVector4Array()
var curves := PackedVector4Array()
var clips := PackedVector4Array()
var region_count := 0
var layout_changed := true
var frame: Rect2
var pitch := 1.0


func _init() -> void:
	name = "ContourField"
	render_target_clear_mode = CLEAR_MODE_NEVER
	transparent_bg = true
	capture.name = "Regions"
	for target: SubViewport in [self, capture]:
		target.disable_3d = true
		target.gui_disable_input = true
		target.render_target_update_mode = UPDATE_DISABLED
		target.size = Vector2i(2, 2)
	add_child(capture)
	pass


func setup(owner_effect: Control, surface: ShaderMaterial) -> void:
	effect = owner_effect
	source = effect.get_viewport()
	overlay = effect.get_canvas_layer_node()
	display = surface
	layout_material.shader = DISTANCE_SHADER
	add_pass(capture, layout_material)
	charge_material.shader = CHARGE_SHADER
	charge_material.set_shader_parameter("distances", capture.get_texture())
	add_pass(self, charge_material)
	bounds.resize(MAX_REGIONS)
	curves.resize(MAX_REGIONS)
	clips.resize(MAX_REGIONS)
	pass


static func add_pass(parent: Node, paint: ShaderMaterial) -> void:
	var surface := ColorRect.new()
	surface.material = paint
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func fit(rect: Rect2, scale_factor: float) -> void:
	frame = rect
	pitch = scale_factor
	var scale := minf(0.5 / pitch, sqrt(MAX_CELLS / maxf(rect.get_area(), 1.0)))
	size = Vector2i(rect.size * scale).max(Vector2i(2, 2))
	capture.size = size
	layout_material.set_shader_parameter("extent", frame.size / pitch)
	layout_changed = true
	priming = true
	pass


func shrink() -> void:
	size = Vector2i(2, 2)
	capture.size = size
	pass


func set_running(running: bool) -> void:
	render_target_update_mode = UPDATE_ALWAYS if running else UPDATE_DISABLED
	if running:
		if not RenderingServer.frame_pre_draw.is_connected(refresh_regions):
			RenderingServer.frame_pre_draw.connect(refresh_regions)
		return
	if RenderingServer.frame_pre_draw.is_connected(refresh_regions):
		RenderingServer.frame_pre_draw.disconnect(refresh_regions)
	capture.render_target_update_mode = UPDATE_DISABLED
	priming = true
	pass


## Read the final layout after scrolling and reflow. A stationary screen keeps
## the same distance field while the current moves independently in the shader.
func refresh_regions() -> void:
	var previous_count := region_count
	region_count = 0
	collect(source, frame)
	if not layout_changed and previous_count == region_count:
		return
	for paint: ShaderMaterial in [layout_material, display]:
		paint.set_shader_parameter("region_count", region_count)
		paint.set_shader_parameter("bounds", bounds)
		paint.set_shader_parameter("curves", curves)
	layout_material.set_shader_parameter("clips", clips)
	capture.render_target_update_mode = UPDATE_ONCE
	layout_changed = false
	pass


static func screen_rect(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)


## Stop at text, messages and button groups. Neither glyphs nor a message's
## nested widgets should generate another ring inside its reading area.
func collect(parent: Node, clip: Rect2) -> void:
	for node in parent.get_children():
		if region_count >= MAX_REGIONS:
			return
		if node == effect or node is Viewport:
			continue
		if node is CanvasLayer and (not node.visible or overlay == null or node.layer >= overlay.layer):
			continue
		if node is CanvasItem and not node.is_visible_in_tree():
			continue
		if node is Label or node is RichTextLabel or node is TextEdit or node is LineEdit:
			continue
		var child_clip := clip
		if node is Control:
			var control := node as Control
			if control.clip_contents:
				child_clip = clip.intersection(screen_rect(control))
				if not child_clip.has_area():
					continue
			if control is FlowContainer:
				add_button_group(control, clip)
				continue
			if control is Panel or control is PanelContainer or control is ColorRect or control is ScrollContainer or control is Button:
				add_surface(control, clip)
			if control is BaseButton or control is BubbleContainer:
				continue
		if node.get_child_count() > 0:
			collect(node, child_clip)
	pass


func add_surface(control: Control, clip: Rect2) -> void:
	var rect := screen_rect(control)
	if not rect.intersects(clip) or rect.size.x < ControlSize.md or rect.size.y < ControlSize.border_xxl:
		return
	if control is Panel or control is PanelContainer:
		var style := control.get_theme_stylebox("panel") as StyleBoxFlat
		if style != null and style.bg_color.a > 0.04:
			var major := rect.size.x > frame.size.x * 0.4 or rect.size.y > frame.size.y * 0.4
			add_region(rect, clip, style.corner_radius_top_left, 1.0 if major else 0.7, control.get_index())
	elif control is ColorRect and control.color.a > 0.1:
		add_region(rect, clip, 0.0, 1.0, control.get_index())
	elif control is Button and rect.size.x >= 3.0 * ControlSize.xl and rect.size.y >= ControlSize.xl:
		var pad := ControlSize.border_sm
		add_region(rect.grow(pad), clip, ControlSize.radius_xl + pad, 0.8, control.get_index())
	elif control is ScrollContainer and frame.grow(-Margin.ma_2).encloses(rect):
		add_region(rect.grow(Margin.ma_1), clip, ControlSize.radius_lg, 0.8, control.get_index())
	pass


func add_button_group(flow: FlowContainer, clip: Rect2) -> void:
	if not screen_rect(flow).intersects(clip):
		return
	var group := Rect2()
	var count := 0
	for child in flow.get_children():
		if child is BaseButton and child.is_visible_in_tree():
			var rect := screen_rect(child)
			group = group.merge(rect) if count > 0 else rect
			count += 1
	if count >= 2 and group.size.x >= 3.0 * ControlSize.xxl:
		add_region(group.grow(Margin.ma_1), clip, ControlSize.radius_lg, 0.61, flow.get_parent().get_index())
	pass


func add_region(rect: Rect2, clip: Rect2, radius: float, weight: float, order: int) -> void:
	if rect.encloses(frame.grow(-2.0 * pitch)):
		return
	var center := (rect.get_center() - frame.position) / pitch
	var half_size := rect.size * (0.5 / pitch)
	var r := clampf(radius / pitch, 0.1, minf(half_size.x, half_size.y))
	# Keep phase tied to sibling order, independent of scroll offset or text length.
	var phase := fposmod((order + 1) * 0.381966, 1.0)
	var pulses := 2.0 if rect.size.x >= frame.size.x * 0.5 or rect.size.y >= frame.size.y * 0.6 else 1.0
	var box := Vector4(center.x, center.y, half_size.x - r, half_size.y - r)
	var curve := Vector4(r, phase, weight, pulses)
	var start := (clip.position - frame.position) / pitch
	var end := (clip.end - frame.position) / pitch
	var scissor := Vector4(start.x, start.y, end.x, end.y)
	if bounds[region_count] != box or curves[region_count] != curve or clips[region_count] != scissor:
		bounds[region_count] = box
		curves[region_count] = curve
		clips[region_count] = scissor
		layout_changed = true
	region_count += 1
	pass


func advance(delta: float) -> void:
	if priming:
		priming = false
		decay_remainder = 0.0
		charge_material.set_shader_parameter("decay", -1.0)
		return
	# Carry partial steps across frames so an 8-bit channel ages at the same
	# rate on high refresh displays, even when a step rounds down to zero.
	decay_remainder += 255.0 * delta / FLASH_SECONDS
	var steps := floorf(decay_remainder)
	decay_remainder -= steps
	charge_material.set_shader_parameter("decay", steps / 255.0)
	pass
