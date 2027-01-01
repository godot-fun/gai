extends Node

## Paint only the substrates of the visible controls. The real viewport supplies
## the ink, including selection, caret, custom icons and streamed rich text.
## No nodes or materials on the application's canvas are changed.
const BUTTON_BOXES := [&"normal", &"pressed", &"hover", &"disabled", &"hover_pressed"]


## Native style boxes and ColorRect shaders can draw into these two offscreen
## canvases without instantiating duplicate controls or running their scripts.
class Surface extends SubViewport:
	var items: Array[RID] = []
	var used := 0
	var last_clip := Rect2()
	var parent := RID()

	func _init() -> void:
		disable_3d = true
		gui_disable_input = true
		transparent_bg = true
		render_target_update_mode = UPDATE_DISABLED
		size = Vector2i(2, 2)
		pass

	func begin() -> void:
		used = 0
		last_clip = Rect2()
		parent = find_world_2d().canvas
		render_target_update_mode = UPDATE_ONCE
		pass

	func next_item(holder: RID) -> RID:
		if used == items.size():
			items.append(RenderingServer.canvas_item_create())
		var item := items[used]
		RenderingServer.canvas_item_clear(item)
		RenderingServer.canvas_item_set_parent(item, holder)
		RenderingServer.canvas_item_set_draw_index(item, used)
		RenderingServer.canvas_item_set_clip(item, false)
		RenderingServer.canvas_item_set_custom_rect(item, false, Rect2())
		RenderingServer.canvas_item_set_material(item, RID())
		RenderingServer.canvas_item_set_modulate(item, Color.WHITE)
		RenderingServer.canvas_item_set_transform(item, Transform2D.IDENTITY)
		used += 1
		return item

	func paint(clip: Rect2, transform: Transform2D, color: Color, paint_material: Material) -> RID:
		if clip != last_clip:
			last_clip = clip
			parent = next_item(find_world_2d().canvas)
			RenderingServer.canvas_item_set_custom_rect(parent, true, clip)
			RenderingServer.canvas_item_set_clip(parent, true)
		var item := next_item(parent)
		RenderingServer.canvas_item_set_transform(item, transform)
		RenderingServer.canvas_item_set_modulate(item, color)
		if paint_material != null:
			RenderingServer.canvas_item_set_material(item, paint_material.get_rid())
			render_target_update_mode = UPDATE_ALWAYS
		return item

	func finish(extent: Vector2i) -> void:
		while items.size() > used:
			RenderingServer.free_rid(items.pop_back())
		size = extent if used > 0 else Vector2i(2, 2)
		pass

	func _exit_tree() -> void:
		for item: RID in items:
			RenderingServer.free_rid(item)
		items.clear()
		pass


var backdrop := Surface.new()
var panels := Surface.new()
var roles := Surface.new()
var ink_areas: Array[Rect2] = []
var icon_areas: Array[Rect2] = []
var active := false
var dirty := true
var frame := Rect2()
var inverse := Transform2D.IDENTITY
var stencil := RID()
var compositor: ShaderMaterial
var visual_layer := 1


func _ready() -> void:
	add_child(backdrop)
	add_child(panels)
	add_child(roles)
	RenderingServer.frame_pre_draw.connect(refresh)
	get_tree().tree_changed.connect(invalidate)
	pass


func bind(shader: ShaderMaterial) -> void:
	compositor = shader
	shader.set_shader_parameter("background_layer", backdrop.get_texture())
	shader.set_shader_parameter("panel_layer", panels.get_texture())
	shader.set_shader_parameter("ownership", roles.get_texture())
	pass


func set_active(enabled: bool) -> void:
	if active == enabled:
		return
	active = enabled
	dirty = true
	if not active:
		for surface: Surface in [backdrop, panels, roles]:
			surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass


func invalidate() -> void:
	dirty = true
	pass


func release_buffers() -> void:
	# VisualLayer keeps the last hidden effect alive between sessions.
	for surface: Surface in [backdrop, panels, roles]:
		surface.used = 0
		surface.finish(Vector2i(2, 2))
	pass


## Resolve changes after container layout, before drawing this frame. A moving
## camera uses the cached layout. GPU materials keep their own animation clocks.
func refresh() -> void:
	if not active:
		return
	var host := get_parent() as Control
	var bounds := Rect2(Vector2.ZERO, host.size)
	if not dirty and frame == bounds:
		return
	dirty = false
	frame = bounds
	inverse = host.get_global_transform_with_canvas().affine_inverse()
	var layer := host.get_canvas_layer_node()
	visual_layer = layer.layer if layer != null else 1
	ink_areas.clear()
	icon_areas.clear()
	backdrop.begin()
	panels.begin()
	roles.begin()
	stencil = roles.next_item(roles.find_world_2d().canvas)
	for child: Node in get_viewport().get_children():
		collect(child, frame, Color.WHITE)
	var extent := Vector2i(frame.size.round()).max(Vector2i(2, 2))
	backdrop.finish(extent)
	panels.finish(extent)
	roles.finish(extent)
	compositor.set_shader_parameter("has_icons", not icon_areas.is_empty())
	compositor.set_shader_parameter("has_text", not ink_areas.is_empty())
	pass


func collect(node: Node, clip: Rect2, modulation: Color) -> void:
	if node is Viewport or node is VisualLayer or node == get_parent():
		return
	if node is CanvasLayer:
		if not node.visibility_changed.is_connected(invalidate):
			node.visibility_changed.connect(invalidate)
		if not node.visible or node.layer >= visual_layer:
			return
	if node is CanvasItem:
		if not node.visibility_changed.is_connected(invalidate):
			node.visibility_changed.connect(invalidate)
			node.item_rect_changed.connect(invalidate)
			node.draw.connect(invalidate)
		if not node.visible or (node.visibility_layer & get_viewport().canvas_cull_mask) == 0:
			return
		modulation *= node.modulate
	if node is Control:
		var control := node as Control
		var transform := inverse * control.get_global_transform_with_canvas()
		var rect := transform * Rect2(Vector2.ZERO, control.size)
		var visible_rect := clip.intersection(rect)
		if visible_rect.has_area():
			paint_control(control, transform, clip, visible_rect, modulation * control.self_modulate)
		if control.clip_contents:
			clip = visible_rect
			if not clip.has_area():
				return
		elif not visible_rect.has_area() and (control is BubbleContainer or control is SessionRow):
			return
	for child: Node in node.get_children():
		collect(child, clip, modulation)
	pass


func paint_control(control: Control, transform: Transform2D, clip: Rect2, area: Rect2, modulation: Color) -> void:
	var local := Rect2(Vector2.ZERO, control.size)
	var full := area.encloses(frame)
	if control is TextureRect and full and control.texture != null:
		var item := backdrop.paint(clip, transform, modulation, control.material)
		paint_background(item, control)
		return
	if control is TextureRect or control is TextureButton or control is SendButtonEffect or control is CompactionButton or control is SessionRowRunFx:
		add_ink(area, true)
		return
	# The active row's shader is drawn on a separate quad over its empty
	# style box. Include it in the surface before extracting the title.
	if control is SessionRow and control.selected and control.material != null:
		var item := panels.paint(clip, transform, modulation, control.material)
		RenderingServer.canvas_item_add_rect(item, local, Color.WHITE)
		return
	if control is ColorRect:
		var layer := backdrop if full else panels
		var item := layer.paint(clip, transform, modulation, control.material)
		RenderingServer.canvas_item_add_rect(item, local, control.color)
		return
	var box: StyleBox
	if control is Panel or control is PanelContainer or control is ScrollContainer:
		box = control.get_theme_stylebox(&"panel")
	elif control is Button:
		if not control.flat or control.get_draw_mode() != BaseButton.DRAW_NORMAL:
			box = control.get_theme_stylebox(BUTTON_BOXES[control.get_draw_mode()])
		if control.text.is_empty():
			if control.icon != null or control.get_script() != null:
				add_ink(area, true)
		else:
			add_ink(area, false)
			var icon_rect := button_icon_rect(control)
			if icon_rect.has_area():
				add_ink((transform * icon_rect).intersection(area), true)
	elif control is Label or control is RichTextLabel:
		box = control.get_theme_stylebox(&"normal")
		add_ink(area, false)
	elif control is TextEdit or control is LineEdit:
		box = control.get_theme_stylebox(&"normal" if control.editable else &"read_only")
		add_ink(area, false)
	if box != null and not box is StyleBoxEmpty:
		var item := panels.paint(clip, transform, modulation, control.material)
		box.draw(item, local)
		if control.has_focus() and control.has_theme_stylebox(&"focus"):
			control.get_theme_stylebox(&"focus").draw(item, local)
	pass


## Keep wallpaper pixels aligned with TextureRect when the aspect ratio
## changes. The clip above trims KEEP_ASPECT_COVERED to the visible area.
static func paint_background(item: RID, control: TextureRect) -> void:
	var texture := control.texture
	var extent := texture.get_size().max(Vector2.ONE)
	var ratio := control.size / extent
	var dest := Rect2(Vector2.ZERO, control.size)
	match control.stretch_mode:
		TextureRect.STRETCH_KEEP, TextureRect.STRETCH_KEEP_CENTERED:
			dest.size = extent
		TextureRect.STRETCH_KEEP_ASPECT, TextureRect.STRETCH_KEEP_ASPECT_CENTERED:
			dest.size = (extent * minf(ratio.x, ratio.y)).floor()
		TextureRect.STRETCH_KEEP_ASPECT_COVERED:
			dest.size = extent * maxf(ratio.x, ratio.y)
	if control.stretch_mode in [TextureRect.STRETCH_KEEP_CENTERED, TextureRect.STRETCH_KEEP_ASPECT_CENTERED, TextureRect.STRETCH_KEEP_ASPECT_COVERED]:
		dest.position = (control.size - dest.size) * 0.5
	if control.flip_h:
		dest.size.x = -dest.size.x
	if control.flip_v:
		dest.size.y = -dest.size.y
	texture.draw_rect(item, dest, control.stretch_mode == TextureRect.STRETCH_TILE)
	pass


## Separate a compound button's icon slot from its text, including the
## toolbar's hand-drawn status dots and the sidebar's custom plus sign.
static func button_icon_rect(button: Button) -> Rect2:
	var box := button.get_theme_stylebox(&"normal")
	var width := 0.0
	var alignment := button.icon_alignment
	if button is NewSessionButton or button is PromptToggle:
		width = box.get_margin(SIDE_LEFT)
	elif button is MenuButton and button.text.ends_with("  ▾"):
		var font := button.get_theme_font(&"font")
		var font_size := button.get_theme_font_size(&"font_size")
		var arrow := font.get_string_size(" ▾", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		alignment = HORIZONTAL_ALIGNMENT_RIGHT
		width = arrow.x + box.get_margin(SIDE_RIGHT)
	elif button.icon != null:
		var icon_width := float(button.icon.get_width())
		var limit := button.get_theme_constant(&"icon_max_width")
		if limit > 0:
			icon_width = minf(icon_width, limit)
		width = icon_width
		if alignment != HORIZONTAL_ALIGNMENT_CENTER:
			width += box.get_margin(SIDE_RIGHT if alignment == HORIZONTAL_ALIGNMENT_RIGHT else SIDE_LEFT)
	var x := 0.0
	if alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x = (button.size.x - width) * 0.5
	elif (alignment == HORIZONTAL_ALIGNMENT_RIGHT) != button.is_layout_rtl():
		x = button.size.x - width
	return Rect2(x, 0.0, width, button.size.y)


func add_ink(area: Rect2, icon: bool) -> void:
	if not area.has_area():
		return
	if icon:
		icon_areas.append(area)
	else:
		ink_areas.append(area)
	RenderingServer.canvas_item_add_rect(stencil, area, Color.GREEN if icon else Color.RED)
	pass


static func contains(areas: Array[Rect2], point: Vector2) -> bool:
	for area: Rect2 in areas:
		if area.has_point(point):
			return true
	return false
