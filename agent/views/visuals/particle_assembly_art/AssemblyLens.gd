extends RefCounted

## The isolated viewport lets us mask all particle layers together. Read UI
## geometry on the main thread only. Never read message strings or selection text.
const SHADER: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblyLens.gdshader")
const Ledges = preload("theatre/Ledges.gd")
enum Mode { IMMERSIVE, READING, EDITING }
const GRID := Vector2i(256, 144)
var ledges := Ledges.new()
var viewport := SubViewport.new()
var stage := Control.new()
var composite := ColorRect.new()
var material := ShaderMaterial.new()
var regions := Image.create_empty(GRID.x, GRID.y, false, Image.FORMAT_R8)
var texture := ImageTexture.create_from_image(regions)
var cooldown := 0.0
var mode := Mode.IMMERSIVE
var reading := 0.0
var editing := 0.0
var scroll_time := 0.0
var typing_time := 0.0
var has_content := false
var selected := false
var last_scroll := 0
var frame := Rect2()
var chat_area: Control
var input_bar: Control
var scroll: ScrollContainer


func mount(parent: Control) -> void:
	viewport.name = "AssemblyLight"
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.gui_disable_input = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(viewport)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(stage)
	composite.name = "ReadingProtection"
	composite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	composite.material = material
	material.shader = SHADER
	material.set_shader_parameter("light_map", viewport.get_texture())
	material.set_shader_parameter("regions", texture)
	parent.add_child(composite)
	var scene := parent.get_tree().current_scene
	if scene != null:
		chat_area = scene.get_node_or_null("Root/Body/ChatArea") as Control
		if chat_area != null:
			input_bar = chat_area.get_node_or_null("InputBar") as Control
			scroll = chat_area.get_node_or_null("ChatScroll") as ScrollContainer
	pass


func invalidate() -> void:
	frame = Rect2()
	ledges.input = Rect2()
	ledges.safe = Rect2()
	cooldown = 0.0
	pass


func observe(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			scroll_time = 2.2
	elif event is InputEventPanGesture:
		scroll_time = 2.2
	elif event is InputEventKey and event.pressed:
		typing_time = 2.0
	pass


func tick(parent: Control, delta: float) -> void:
	if not parent.is_inside_tree() or parent.size.x < 1.0 or parent.size.y < 1.0:
		return
	if is_instance_valid(scroll) and scroll.scroll_vertical != last_scroll:
		last_scroll = scroll.scroll_vertical
		if scroll.get_v_scroll_bar().get_combined_minimum_size().y + last_scroll < scroll.get_v_scroll_bar().max_value - scroll.size.y:
			scroll_time = 2.0
		cooldown = minf(cooldown, 0.033)
	scroll_time = maxf(0.0, scroll_time - delta)
	typing_time = maxf(0.0, typing_time - delta)
	cooldown -= delta
	if cooldown <= 0.0:
		refresh(parent)
		cooldown = 0.12
	var focus := parent.get_viewport().gui_get_focus_owner()
	var typing := (focus is TextEdit or focus is LineEdit) and typing_time > 0.0
	mode = Mode.IMMERSIVE
	if typing or selected:
		mode = Mode.EDITING
	elif scroll_time > 0.0:
		mode = Mode.READING
	var blend := 1.0 - exp(-delta * 6.0)
	reading = lerpf(reading, 1.0 if scroll_time > 0.0 or selected else 0.0, blend)
	editing = lerpf(editing, 1.0 if typing or selected else 0.0, blend)
	ledges.tick(delta, maxf(reading, editing))
	pass


func refresh(parent: Control) -> void:
	regions.fill(Color.BLACK)
	selected = false
	has_content = false
	var root := parent.get_tree().current_scene
	var inverse := parent.get_global_transform_with_canvas().affine_inverse()
	var clip := Rect2(Vector2.ZERO, parent.size)
	frame = Rect2()
	if is_instance_valid(chat_area) and chat_area.is_visible_in_tree():
		root = chat_area
		frame = clip.intersection(inverse * chat_area.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, chat_area.size))
		clip = frame
	ledges.begin_layout(clip)
	if root != null:
		mark(root, parent, clip, inverse)
	ledges.end_layout()

	if has_content:
		texture.update(regions)
	material.set_shader_parameter("guard", has_content)
	pass


func mark(node: Node, parent: Control, clip: Rect2, inverse: Transform2D) -> void:
	if node == parent or node is Viewport or node is CanvasLayer:
		return
	if node is CanvasItem and not node.is_visible_in_tree():
		return
	if node is Control:
		var rect: Rect2 = inverse * node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)
		if node.clip_contents:
			clip = clip.intersection(rect)
			if not clip.has_area():
				return
		if node is Container and rect.has_area() and not rect.intersects(clip):
			return
		if rect.intersects(clip):
			observe_surface(node, rect)
		var mask := 0.0
		if node == input_bar:
			mask = 1.0
		elif node is TextEdit or node is LineEdit:
			var highlighted: bool = node.has_selection()
			if rect.intersects(clip) and highlighted:
				selected = true
			mask = 1.0 if node.editable or highlighted else 0.59
		elif node is TextureRect or node is VideoStreamPlayer:
			mask = 0.94
		elif node is RichTextLabel:
			var selection: bool = node.selection_enabled and node.get_selection_from() >= 0
			mask = 1.0 if selection else 0.27
			if rect.intersects(clip) and selection:
				selected = true
		elif node is Label or node is BaseButton:
			mask = 0.55
		if mask > 0.0 and rect.intersects(clip):
			has_content = true
			var box := rect.grow(3.0).intersection(clip)
			var scale := Vector2(GRID) / parent.size
			var start := Vector2i((box.position * scale).floor())
			var end := Vector2i((box.end * scale).ceil())
			regions.fill_rect(Rect2i(start, end - start), Color(mask, 0.0, 0.0))
		if mask >= 0.94:
			return
	for child in node.get_children():
		mark(child, parent, clip, inverse)
	pass


## Markdown uses a single RichTextLabel. Its code block count indicates
## which card edge to use. Never inspect code strings, arguments or glyphs.
func observe_surface(node: Control, rect: Rect2) -> void:
	if node == input_bar:
		ledges.input = rect
	elif node is BubbleContainer or node is CodeEdit:
		var style := node.get_theme_stylebox("panel") as StyleBoxFlat if node is BubbleContainer else null
		var radius := float(style.corner_radius_top_right) if style != null else float(ControlSize.radius_lg)
		var code := node is BashToolBubble or node is GitDiffBubble or node is CodeEdit
		ledges.add_card(node.get_instance_id(), rect, radius, code)
	elif node is MarkdownRichTextLabel and not ledges.cards.is_empty() and not node.code_blocks.is_empty():
		var card := ledges.cards.back() as Ledges.Card
		if card.box.intersects(rect):
			card.code = true
	pass


func sync(rect: Vector2, origin: Vector2, scale_px: float, lens: float, dark: bool) -> void:
	# Bound fill cost on ultra-wide and high DPI monitors. UI masks and the
	# screen contrast pass still use native, unscaled pixel coordinates.
	var density := minf(1.0, sqrt(3686400.0 / maxf(1.0, rect.x * rect.y)))
	var extent := Vector2i((rect * density).ceil()).maxi(2)
	if viewport.size != extent or stage.size != rect:
		viewport.size = extent
		stage.size = rect
		viewport.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(extent) / rect.maxf(1.0))
		cooldown = 0.0
	composite.visible = rect.x >= 160.0 and rect.y >= 120.0
	if not composite.visible:
		return
	material.set_shader_parameter("dark", dark)
	material.set_shader_parameter("view_size", rect)
	material.set_shader_parameter("zoom", scale_px)
	material.set_shader_parameter("center", origin / rect)
	var bounds := frame if frame.has_area() else Rect2(Vector2.ZERO, rect)
	material.set_shader_parameter("bounds", Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y))
	material.set_shader_parameter("lens", lens)
	material.set_shader_parameter("reading", reading)
	material.set_shader_parameter("editing", editing)
	material.set_shader_parameter("brightness", 1.08)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass
