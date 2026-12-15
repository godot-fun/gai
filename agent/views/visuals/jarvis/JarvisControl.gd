class_name JarvisControl
extends VisualEffect

## Event-driven Jarvis orb overlay — shows while the active session agent runs.

const REVEAL_DURATION_S := 0.94
const HIDE_DURATION_S := 0.68

var viewport_container: SubViewportContainer
var sub_viewport: SubViewport
var camera: Camera3D
var jarvis_orb: JarvisOrb
var orb_tween: Tween
var active_tools: Dictionary[int, Dictionary] = {}
var phase_after_tools := OrbPhase.Phase.AWAKE
@onready var bloom := JarvisBloom.new()


func _ready() -> void:
	super._ready()
	build_scene()
	visibility_changed.connect(sync_visibility)
	sync_visibility()
	pass


## Stop the offscreen filters and pointer tracking when a parent hides the
## overlay too. Only an actual close should discard an in-progress run.
func sync_visibility() -> void:
	var active := is_visible_in_tree()
	jarvis_orb.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	bloom.set_active(active)
	set_process(active)
	set_process_input(active)
	pass


## Follow the pointer without taking mouse focus or consuming clicks from the chat.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_visible_in_tree():
		var radius := OrbVisualScale.projected_shell_radius(minf(size.x, size.y))
		if radius > 0.0:
			var offset := get_local_mouse_position() - size * 0.5
			jarvis_orb.point_at(Vector2(offset.x, -offset.y) / radius)
	pass


func _process(_delta: float) -> void:
	bloom.sync_appearance()
	if RuntimeManager.runtimes.is_empty() or jarvis_orb.deployment < 0.85:
		return
	if not jarvis_orb.char_overlay.can_accept_display_load():
		return
	var sentence := ChatEntryCursor.take_next_sentence()
	if not sentence.is_empty():
		jarvis_orb.char_overlay.enqueue_sentence(sentence.text)
	pass


func build_scene() -> void:
	viewport_container = SubViewportContainer.new()
	viewport_container.name = "Viewport"
	viewport_container.stretch = true
	viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The 3D viewport already premultiplies transparent fragments. Multiplying
	# their coverage a second time loses fine filaments and darkens light UI.
	var composite := ShaderMaterial.new()
	composite.shader = preload("jarvis_composite.gdshader")
	viewport_container.material = composite
	add_child(viewport_container)
	viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	sub_viewport = SubViewport.new()
	sub_viewport.transparent_bg = true
	sub_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	sub_viewport.own_world_3d = true
	sub_viewport.msaa_3d = Viewport.MSAA_4X
	viewport_container.add_child(sub_viewport)

	camera = Camera3D.new()
	camera.position.z = OrbVisualScale.CAMERA_DISTANCE
	camera.fov = OrbVisualScale.CAMERA_FOV
	camera.near = 0.1
	camera.far = 12.0
	sub_viewport.add_child(camera)
	sub_viewport.size_changed.connect(sync_camera)
	sync_camera()

	jarvis_orb = JarvisOrb.new()
	sub_viewport.add_child(jarvis_orb)
	add_child(bloom)
	bloom.build(sub_viewport, composite)
	pass


func sync_camera() -> void:
	camera.keep_aspect = Camera3D.KEEP_WIDTH if sub_viewport.size.x < sub_viewport.size.y else Camera3D.KEEP_HEIGHT
	pass


func on_agent_start(_session_id: int) -> void:
	show_activity(OrbPhase.Phase.AWAKE)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	for session_id: int in active_tools.keys():
		on_session_detached(session_id)
	var is_stop: bool = error_message == "Stop." or error_message == "Stop..."
	var end_phase: OrbPhase.Phase = OrbPhase.Phase.SUCCESS
	if StringUtils.is_not_blank(error_message) and not is_stop:
		end_phase = OrbPhase.Phase.ERROR
	jarvis_orb.set_phase(end_phase, is_stop)
	if is_inside_tree():
		var hold_seconds := 1.1 if end_phase == OrbPhase.Phase.ERROR else 0.75
		await get_tree().create_timer(hold_seconds).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	show_activity(OrbPhase.Phase.AWAKE)
	pass


func on_turn_end(_session_id: int) -> void:
	show_activity(OrbPhase.Phase.TURN_COOLDOWN)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	jarvis_orb.receive_chunk(chunk)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		show_activity(OrbPhase.Phase.REASONING)
	else:
		show_activity(OrbPhase.Phase.GENERATING)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	jarvis_orb.pulse()
	pass


func show_activity(phase: OrbPhase.Phase) -> void:
	if active_tools.is_empty():
		jarvis_orb.set_phase(phase)
	else:
		phase_after_tools = phase
	pass


## A single instrument serves all runs. Calls in different sessions can have
## the same id, and a stream can resume before the final call returns.
func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if active_tools.is_empty():
		phase_after_tools = OrbPhase.Phase.AWAKE
	var calls := active_tools.get_or_add(session_id, {}) as Dictionary
	if not calls.has(tool_call_id):
		calls[tool_call_id] = jarvis_orb.neuron_net.open_route(tool_name)
		jarvis_orb.set_phase(OrbPhase.Phase.TOOL_EXEC)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	if not active_tools.has(session_id) or not active_tools[session_id].has(tool_call_id):
		return
	var calls := active_tools[session_id]
	jarvis_orb.neuron_net.close_route(calls[tool_call_id])
	calls.erase(tool_call_id)
	if calls.is_empty():
		on_session_detached(session_id)
	pass


func on_session_detached(session_id: int) -> void:
	if not active_tools.has(session_id):
		return
	for route: int in active_tools[session_id].values():
		jarvis_orb.neuron_net.close_route(route)
	active_tools.erase(session_id)
	if active_tools.is_empty():
		jarvis_orb.set_phase(phase_after_tools)
	pass


## Open the model from its center. The three-dimensional geometry stays opaque
## even when a new run interrupts the closing animation.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	if orb_tween != null and orb_tween.is_valid():
		orb_tween.kill()
	if should_show:
		visible = true
	elif not visible:
		return

	var target := 1.0 if should_show else 0.0
	if not animated:
		jarvis_orb.set_deployment(target)
		if not should_show:
			finalize_orb_hidden()
		return

	var duration := REVEAL_DURATION_S if should_show else HIDE_DURATION_S
	orb_tween = create_tween()
	orb_tween.tween_method(jarvis_orb.set_deployment, jarvis_orb.deployment, target, duration)
	if not should_show:
		orb_tween.tween_callback(finalize_orb_hidden)
	pass


func finalize_orb_hidden() -> void:
	visible = false
	active_tools.clear()
	jarvis_orb.reset_growth()
	pass
