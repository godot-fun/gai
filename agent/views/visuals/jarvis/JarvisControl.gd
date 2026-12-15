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


func _ready() -> void:
	super._ready()
	build_scene()
	jarvis_orb.process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)
	pass


func _process(_delta: float) -> void:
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
	pass


func sync_camera() -> void:
	camera.keep_aspect = Camera3D.KEEP_WIDTH if sub_viewport.size.x < sub_viewport.size.y else Camera3D.KEEP_HEIGHT
	pass


func on_agent_start(_session_id: int) -> void:
	jarvis_orb.set_phase(OrbPhase.Phase.AWAKE)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var is_stop: bool = error_message == "Stop." or error_message == "Stop..."
	var end_phase: OrbPhase.Phase = OrbPhase.Phase.SUCCESS
	if StringUtils.is_not_blank(error_message) and not is_stop:
		end_phase = OrbPhase.Phase.ERROR
	jarvis_orb.set_phase(end_phase)
	if is_inside_tree():
		var hold_seconds := 1.1 if end_phase == OrbPhase.Phase.ERROR else 0.75
		await get_tree().create_timer(hold_seconds).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	jarvis_orb.set_phase(OrbPhase.Phase.AWAKE)
	pass


func on_turn_end(_session_id: int) -> void:
	jarvis_orb.set_phase(OrbPhase.Phase.TURN_COOLDOWN)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	jarvis_orb.receive_chunk(chunk)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		jarvis_orb.set_phase(OrbPhase.Phase.REASONING)
	elif jarvis_orb.phase != OrbPhase.Phase.TOOL_EXEC:
		jarvis_orb.set_phase(OrbPhase.Phase.GENERATING)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	jarvis_orb.pulse()
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	jarvis_orb.set_phase(OrbPhase.Phase.TOOL_EXEC)
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	if jarvis_orb.phase == OrbPhase.Phase.TOOL_EXEC:
		jarvis_orb.set_phase(OrbPhase.Phase.AWAKE)
	pass


## Open the model from its center. The three-dimensional geometry stays opaque
## even when a new run interrupts the closing animation.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	if orb_tween != null and orb_tween.is_valid():
		orb_tween.kill()
	if should_show:
		jarvis_orb.process_mode = Node.PROCESS_MODE_INHERIT
		set_process(true)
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
	jarvis_orb.reset_growth()
	jarvis_orb.process_mode = Node.PROCESS_MODE_DISABLED
	set_process(false)
	pass
