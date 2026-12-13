class_name Cat3D
extends VisualEffect

## A small transparent, independently rendered stage on the right of the chat.
const STAGE := Vector2(360, 280)
const Actor := preload("res://agent/views/visuals/cat_3d/CatActor.gd")

const Mood := Actor.Mood

var mood := Mood.REST
var elapsed := 0.0
var age := 0.0
var active_tools: Dictionary[String, bool] = {}
var stream_mood := Mood.REST
var screen: TextureRect
var stage: SubViewport
var actor: Actor
var frame_time := 0.0


func _ready() -> void:
	super._ready()
	stage = SubViewport.new()
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	screen = TextureRect.new()
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture = stage.get_texture()
	add_child(screen)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 4.25
	stage.add_child(camera)
	camera.position = Vector3(0, 3.55, 10)
	camera.look_at(Vector3(0, 1.84, 0))
	actor = Actor.new()
	stage.add_child(actor)
	resized.connect(layout_stage)
	visibility_changed.connect(layout_stage)
	layout_stage()
	pass


func layout_stage() -> void:
	var inset := float(Margin.ma_4)
	var ratio := clampf(minf((size.x - inset * 2) / STAGE.x, (size.y - inset * 2) / STAGE.y), 0.0, 1.0)
	screen.size = STAGE * ratio
	screen.position = Vector2(size.x - screen.size.x - inset, (size.y - screen.size.y) * 0.5).round()
	screen.visible = ratio >= 0.4
	var active := is_visible_in_tree() and screen.visible
	set_process(active)
	if active:
		stage.size = Vector2i((screen.size * 2.0).round())
		frame_time = 1.0
	else:
		stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass


func react(next: Actor.Mood) -> void:
	mood = next
	age = 0.0
	pass


func on_agent_start(_session_id: int) -> void:
	active_tools.clear()
	stream_mood = Mood.THINK
	react(stream_mood)
	pass


func on_turn_start(_session_id: int) -> void:
	set_stream(Mood.THINK)
	pass


func on_turn_end(_session_id: int) -> void:
	set_stream(Mood.REST)
	pass


func on_message_update(_session_id: int, _chunk: String, stream_kind: String) -> void:
	set_stream(Mood.THINK if stream_kind == OpenAiClient.STREAM_KIND_REASONING else Mood.TYPE)
	pass


func set_stream(next: Actor.Mood) -> void:
	stream_mood = next
	if active_tools.is_empty() and mood in [Mood.REST, Mood.THINK, Mood.TYPE] and mood != next:
		react(next)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	active_tools[str(session_id) + "/" + tool_call_id] = true
	react(Mood.PRESS)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if active_tools.erase(str(session_id) + "/" + tool_call_id):
		react(Mood.STARTLED if result.is_error else Mood.NOD)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	active_tools.clear()
	var message := error_message.strip_edges().to_lower()
	react(Mood.CELEBRATE if message.is_empty() else (Mood.CANCEL if message.begins_with("stop") else Mood.SAD))
	if is_inside_tree():
		await get_tree().create_timer(2.0).timeout
	pass


func advance(delta: float) -> void:
	elapsed += delta
	age += delta
	if mood == Mood.PRESS and age >= 0.42:
		react(Mood.WAIT)
	elif mood in [Mood.NOD, Mood.STARTLED] and age >= 0.65:
		react(stream_mood if active_tools.is_empty() else Mood.WAIT)
	pass


func _process(delta: float) -> void:
	advance(delta)
	frame_time += delta
	var interval := 1.0 / (18.0 if mood in [Mood.REST, Mood.WAIT] else 30.0)
	if frame_time >= interval:
		actor.pose(mood, elapsed, age, frame_time)
		frame_time = fmod(frame_time, interval)
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass
