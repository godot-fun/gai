extends RefCounted

## Look only at visible control bounds, clipping and selection state. Never
## inspect message contents, typed keys, the clipboard or the screen buffer.
const MAX_CONTROLS := 620
const CHECK_INTERVAL := 0.24

var quiet := 0.0
var hold := 0.0
var dwell := 0.0
var cooldown := 0.0
var selected := false
var bias := Vector2.ZERO
var target_bias := Vector2.ZERO
var editor := Vector4.ZERO
var coverage := Vector4.ZERO
var visits := 0


func observe(event: InputEvent, view: Viewport) -> void:
	if event is InputEventKey and event.pressed:
		var focus := view.gui_get_focus_owner()
		if (focus is LineEdit or focus is TextEdit) and focus.editable:
			hold = 1.85
	elif event is InputEventPanGesture or (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]):
		hold = 1.65
		cooldown = 0.0
	elif event is InputEventMouseMotion and event.relative.length_squared() > 3.0:
		dwell = 0.0
	pass


func tick(host: Control, dt: float) -> void:
	var view := host.get_viewport()
	var hovered := view.gui_get_hovered_control()
	var text := hovered is TextEdit or hovered is RichTextLabel or hovered is LineEdit
	dwell = dwell + dt if text else 0.0
	hold = maxf(0.0, hold - dt)
	cooldown -= dt
	if cooldown <= 0.0:
		refresh(host)
		cooldown = CHECK_INTERVAL
	var focus := view.gui_get_focus_owner()
	var typing := focus is LineEdit or focus is TextEdit
	var soften := selected or hold > 0.0 or dwell > 0.86
	quiet = lerpf(quiet, 1.0 if soften else 0.0, 1.0 - exp(-dt * (10.0 if soften else 1.9)))
	bias = bias.lerp(target_bias, 1.0 - exp(-dt * 0.94))
	editor = Vector4.ZERO
	if typing and (hold > 0.0 or focus.has_selection()):
		var local := host.get_global_transform_with_canvas().affine_inverse() * focus.get_global_transform_with_canvas()
		var bounds := local * Rect2(Vector2.ZERO, focus.size)
		editor = Vector4(bounds.position.x, bounds.position.y, bounds.end.x, bounds.end.y)
	pass


func refresh(host: Control) -> void:
	var view := host.get_viewport()
	var screen := Rect2(Vector2.ZERO, host.size)
	var inverse := host.get_global_transform_with_canvas().affine_inverse()
	visits = 0
	selected = false
	coverage = Vector4.ZERO
	for child in view.get_children():
		inspect_control(child, host, screen, inverse)
	# Compare the densities around the aperture. Ignore the outer chrome
	# and editable input, so the panel stays put when the composer grows.
	var difference := Vector2(coverage.x - coverage.y, coverage.z - coverage.w)
	target_bias = (difference * 0.085).limit_length(0.084)
	pass


func inspect_control(node: Node, host: Control, clip: Rect2, inverse: Transform2D) -> void:
	if node == host or node is Viewport or node is CanvasLayer or visits >= MAX_CONTROLS:
		return
	if node is CanvasItem and not node.is_visible_in_tree():
		return
	visits += 1
	if node is Control:
		var rect: Rect2 = inverse * node.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, node.size)
		if node.clip_contents:
			clip = clip.intersection(rect)
			if not clip.has_area():
				return
		if node is Container and rect.has_area() and not rect.intersects(clip):
			return
		if rect.intersects(clip):
			var weight := 0.0
			if node is TextEdit or node is LineEdit:
				selected = selected or node.has_selection()
				if not node.editable:
					weight = 1.65 if node is CodeEdit else 1.0
			elif node is RichTextLabel:
				selected = selected or (node.selection_enabled and node.is_finished() and node.get_selection_from() >= 0)
				weight = 1.65 if node is MarkdownRichTextLabel and not node.code_blocks.is_empty() else 1.0
			elif node is Label:
				weight = 0.48
			if weight > 0.0:
				add_ink(rect.intersection(clip), host.size, weight)
	for child in node.get_children():
		if visits >= MAX_CONTROLS:
			break
		inspect_control(child, host, clip, inverse)
	pass


func add_ink(rect: Rect2, size: Vector2, weight: float) -> void:
	var relative := Rect2(rect.position / size, rect.size / size)
	var left := relative.intersection(Rect2(0.24, 0.16, 0.34, 0.72)).get_area()
	var right := relative.intersection(Rect2(0.58, 0.16, 0.34, 0.72)).get_area()
	var top := relative.intersection(Rect2(0.24, 0.16, 0.68, 0.36)).get_area()
	var bottom := relative.intersection(Rect2(0.24, 0.52, 0.68, 0.36)).get_area()
	coverage += Vector4(left, right, top, bottom) * (weight / 0.245)
	pass
