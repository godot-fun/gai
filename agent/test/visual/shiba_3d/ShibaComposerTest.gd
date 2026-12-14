extends Node

## Real CodeEdit signals and canvas transforms. Exercise a scaled chat
## layer and a separate overlay without opening a session or sending text.
var view := SubViewport.new()
var bar := Control.new()
var panel := PanelContainer.new()
var field := ChatInputEdit.new()
var pending := Control.new()
var dog := Shiba3D.new()


func _ready() -> void:
	view.size = Vector2i(1152, 738)
	add_child(view)
	view.add_child(bar)
	bar.position = Vector2(94, 488)
	bar.scale = Vector2(0.85, 0.85)
	bar.add_child(panel)
	panel.position = Vector2(20, 54)
	panel.size = Vector2(1070, 161)
	var inner := Control.new()
	panel.add_child(inner)
	inner.add_child(field)
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field.offset_left = Margin.ma_4
	field.offset_top = Margin.ma_4
	pending.name = "PendingMessages"
	pending.position = Vector2(638, -16)
	pending.size = Vector2(440, 70)
	pending.hide()
	bar.add_child(pending)
	var overlay := CanvasLayer.new()
	overlay.offset = Vector2(13, 10)
	view.add_child(overlay)
	overlay.add_child(dog)
	dog.set_anchors_preset(Control.PRESET_TOP_LEFT)
	dog.position = Vector2(21, 14)
	dog.size = Vector2(1100, 700)
	dog.set_visual_visible(true, false)
	dog.on_agent_start(-34101)
	dog.on_turn_start(-34101)
	dog.set_process(false)
	dog._process(2.36)
	field.grab_focus()
	await get_tree().process_frame
	dog._process(0.03)
	var ok := await composer_scenario()
	view.queue_free()
	if not ok:
		return
	Log.info("Shiba composer interaction passed")
	gdf.events.test_passed.emit()
	pass


func step(frames: int) -> void:
	for i in frames:
		dog._process(1.0/60.0)
	pass


func composer_scenario() -> bool:
	var desk := dog.desk
	if desk.editor != field or desk.place != Shiba3D.Desk.Place.NONE:
		Log.error("Focus alone should bind the composer without moving Shiba")
		return false
	field.insert_text_at_caret("Hello")
	await get_tree().process_frame
	step(42)
	var canvas_origin := dog.get_global_transform_with_canvas().origin
	var rim := panel.get_global_transform_with_canvas().origin - canvas_origin
	if desk.weight != 1.0 or desk.ledge.position.distance_to(rim) > 0.1 or not field.has_focus():
		Log.error("Shiba failed to perch on the scaled composer")
		return false
	var old_caret := desk.caret
	field.insert_text_at_caret("\nA second line")
	panel.position.y -= 57.0
	panel.size.y += 57.0
	bar.scale = Vector2(0.92, 0.92)
	pending.show()
	await get_tree().process_frame
	step(42)
	var right := pending.get_global_transform_with_canvas().origin.x - canvas_origin.x
	rim = panel.get_global_transform_with_canvas().origin - canvas_origin
	var paws := dog.screen.position.y + dog.screen.size.y*desk.RIM
	if absf(paws-rim.y) > 1.0 or dog.screen.get_rect().end.x > right:
		Log.error("Shiba should follow the new rim and leave pending messages clear")
		return false
	if desk.caret.is_equal_approx(old_caret) or field.get_caret_line() != 1:
		Log.error("A wrapped or multiline composer should move the gaze")
		return false
	field.release_focus()
	step(37)
	if desk.active() or desk.editor != null or field.text != "Hello\nA second line":
		Log.error("Focus release should detach Shiba and preserve editor contents")
		return false
	field.grab_focus()
	step(1)
	field.insert_text_at_caret("!")
	await get_tree().process_frame
	step(36)
	if desk.weight != 1.0:
		Log.error("Typing after a focus change should bring Shiba back")
		return false
	dog.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	step(36)
	if desk.active() or desk.editor != null or field.text_changed.is_connected(desk.typed):
		Log.error("The inactive overlay retained its editor listener")
		return false
	return true
