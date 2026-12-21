class_name SessionRowRunFx
extends ColorRect

## One mark stays in the same slot from the first current to the last drop.
## A new task or a click can interrupt the transition at any point.
signal cleared

enum State { IDLE, RUNNING, UNREAD }

const FLOW_SECONDS := 2.40
const EMPHASIS_SECONDS := 0.32
const OPEN_SECONDS := 0.40
const GATHER_SECONDS := 0.86
const CLEAR_SECONDS := 0.42

var state := State.IDLE
var phase := 0.0
var selected := false
var emphasis := 0.0
## X is the spread of the water (0 = bead, 1 = current), Y its presence.
var water := Vector2.ZERO
var start := Vector2.ZERO
var target := Vector2.ZERO
var progress := 1.0
var duration := OPEN_SECONDS


func _init(session_id: int) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	# Include the timestamp in short_uuid. Sessions created in different
	# seconds often have identical sequence bits.
	phase = fposmod(float(session_id) * 2.39996, TAU)
	visibility_changed.connect(update_processing)
	pass


func set_state(next: State) -> void:
	state = next
	start = water
	match state:
		State.RUNNING:
			if not visible:
				start = Vector2(1.0, 0.0)
			target = Vector2.ONE
			duration = OPEN_SECONDS
		State.UNREAD:
			target = Vector2(0.0, 1.0)
			duration = GATHER_SECONDS
		State.IDLE:
			target = Vector2(water.x, 0.0)
			duration = CLEAR_SECONDS

	# Restoring a list of unread sessions should not replay a burst of finishes.
	var restored := state == State.UNREAD and not visible
	if state != State.IDLE:
		show()
	progress = 1.0 if restored or start == target or not is_visible_in_tree() else 0.0
	water = target if progress == 1.0 else start
	if state == State.IDLE and progress == 1.0:
		hide()
	update_ink()
	update_processing()
	pass


func update_processing() -> void:
	set_process(is_visible_in_tree() and (state == State.RUNNING or progress < 1.0))
	pass


func _process(delta: float) -> void:
	if progress < 1.0:
		progress = minf(1.0, progress + delta / duration)
		water = start.lerp(target, smoothstep(0.0, 1.0, progress))
		if progress == 1.0:
			if state == State.IDLE:
				hide()
				cleared.emit()
				return
			update_processing()
	# Transfer emphasis between running rows without restarting either current.
	var focus := 1.0 if selected else 0.0
	if state == State.RUNNING and emphasis != focus:
		emphasis = move_toward(emphasis, focus, delta / EMPHASIS_SECONDS)
		set_instance_shader_parameter(&"emphasis", smoothstep(0.0, 1.0, emphasis))
	phase = fposmod(phase + delta * TAU / FLOW_SECONDS * water.x, TAU)
	update_ink()
	pass


func update_ink() -> void:
	var ripple := progress if state == State.IDLE else 0.0
	set_instance_shader_parameter(&"motion", Vector4(phase, water.x, water.y, ripple))
	pass
