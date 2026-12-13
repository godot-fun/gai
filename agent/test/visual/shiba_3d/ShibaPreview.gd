extends Control

## Drag or A/D to orbit, Space plays the cheek blush, R resets the view.
## Use 1–9 to play a motion, 0 to sit, or P to start/stop the full tour.
const Action := Shiba3D.Action
const KEYS := [
	Action.SIT, Action.WALK, Action.RUN, Action.JUMP, Action.ROLL,
	Action.DIG, Action.CHASE, Action.LIE, Action.SLEEP, Action.STAND,
]
const TOUR := [
	[Action.THINK, 1.5], [Action.WALK, 3.0], [Action.RUN, 4.6],
	[Action.JUMP, Shiba3D.Motion.JUMP_SECONDS], [Action.ROLL, Shiba3D.Motion.ROLL_SECONDS],
	[Action.DIG, 2.2], [Action.CHASE, Shiba3D.Motion.CHASE_SECONDS],
	[Action.LIE, 1.5], [Action.SLEEP, 3.6], [Action.STAND, 1.2],
	[Action.SPEAK, 1.6], [Action.NOD, 0.6], [Action.ALERT, 0.7], [Action.SAD, 1.35],
]
var dog := Shiba3D.new()
var index := -1
var remaining := 0.0


func _ready() -> void:
	set_process(false)
	var args := OS.get_cmdline_user_args()
	var capture := args.find("--capture-shiba")
	if capture >= 0:
		if capture + 1 >= args.size() or not args[capture + 1].is_absolute_path():
			push_error("Supply an absolute output directory after --capture-shiba")
			dog.free()
			gdf.shutdown(1)
			return
		set_process_input(false)
		var ok := await preload("ShibaCapture.gd").run(self, dog, args[capture + 1])
		gdf.shutdown(0 if ok else 1)
		return
	dog.preview = true
	add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await get_tree().process_frame
	dog.set_visual_visible(true, false)
	if "--demo-shiba" in args:
		next_clip()
	pass


func _process(delta: float) -> void:
	remaining -= delta
	if remaining <= 0.0:
		next_clip()
	pass


func next_clip() -> void:
	index += 1
	if index >= TOUR.size():
		select_motion(Action.SIT)
		return
	dog.motion.play(TOUR[index][0], true)
	remaining = TOUR[index][1]
	set_process(true)
	pass


func select_motion(next: Action) -> void:
	set_process(false)
	index = -1
	dog.motion.play(next, true)
	pass


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		dog.actor.rotation.y += event.relative.x*0.012
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_0 and event.keycode <= KEY_9:
			select_motion(KEYS[event.keycode - KEY_0])
		match event.keycode:
			KEY_P:
				if index >= 0:
					select_motion(Action.SIT)
				else:
					next_clip()
			KEY_SPACE:
				dog.play_expression()
			KEY_R:
				dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
			KEY_A, KEY_D:
				dog.actor.rotation.y += PI/4 if event.keycode == KEY_D else -PI/4
	pass
