class_name Shiba3D
extends VisualEffect

const Actor := preload("ShibaActor.gd")
const Idle := Actor.Idle
const Accents := preload("ShibaAccents.gd")
const Letter := preload("ShibaLetter.gd")
const Bubble := preload("ShibaBubble.gd")
const Motion := preload("ShibaMotion.gd")
const Profile := Motion.Profile
const Member := Profile.Member
const Action := Motion.Action
const Director := preload("ShibaDirector.gd")
const Edge := preload("ShibaEdge.gd")
const Pair := preload("ShibaPair.gd")
const Desk := preload("ShibaDesk.gd")
const Hunt := preload("ShibaHunt.gd")
const Companion := preload("ShibaCompanion.gd")
const Mind := preload("ShibaMind.gd")
const Navigation := Director.Navigation
const Trip := Navigation.Trip
const World := preload("ShibaEnvironment.gd")
const Story := preload("ShibaStory.gd")
const Garden := preload("ShibaGarden.gd")
const DISPLAY_EDGE := 576
const MIN_EDGE := Edge.MIN_EDGE
const SUPERSAMPLING := 2
const EXPRESSION_SECONDS := 1.5
const HOVER_SECONDS := 0.38
const LOOK_AWAY_SECONDS := 2.4
const HEAD_RADIUS := Vector2(0.26, 0.21)
const SCROLL_BUTTONS := [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]

var director := Director.new()
var motion := director.motion
var mind := director.mind
var navigation := director.navigation
var edge_act := Edge.new()
var desk := Desk.new()
var hunt := Hunt.new()
var pair: Pair
var pair_after := INF
var patrol_rect := Rect2()
var companion := Companion.new()
var refresh_at := 0.0
var display_edge := 0
var layout_dirty := false
var travel := 0.0
var preview := false
var elapsed := 0.0
var smug := 0.0
var expression_until := 0.0
var face := Vector2(0.45, 0.42)
var hover := 0.0
var report_until := 0.0
var last_cursor := Vector2.INF
var cursor_idle := INF
var clear_until := 0.0
var nearby := false
var app_active := true
var dwell_area := Rect2()
var dwell_time := 0.0
var actor: Actor
var accents: Accents


@onready var environment := World.new()
@onready var story := Story.new()
@onready var garden := Garden.new()
@onready var letter := Letter.new()
@onready var bubble := Bubble.new()
@onready var camera := Camera3D.new()
@onready var stage := SubViewport.new()
@onready var screen := TextureRect.new()


func is_overlay() -> bool:
	return true


func _ready() -> void:
	super._ready()
	clip_contents = true
	add_child(stage)
	screen.z_index = 1
	add_child(screen)
	add_child(environment)
	add_child(story)
	add_child(garden)
	if not preview:
		# Choose only on creation. A queued turn can interrupt a farewell
		# and must keep the same character, proportions and route.
		motion.profile = Profile.new(Profile.for_visit(Mind.completed))
		if motion.profile.member == Member.PUPPY:
			motion.profile.choose_puppy_coat(Profile.Coat.RED)
		navigation.visits = Mind.completed
		navigation.previous = Mind.home
	actor = Actor.new(motion.profile)
	actor.mount(stage, camera, screen)
	accents = Accents.new(actor.rig)
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(bubble)
	actor.rig.add_child(letter)
	stage.add_child(accents)
	refresh_climate()
	set_process(false)
	pass


func on_theme_changed() -> void:
	refresh_climate()
	pass


func on_resized() -> void:
	on_canvas_resized()
	pass


func refresh_climate() -> void:
	var now := Time.get_datetime_dict_from_system()
	environment.climate(now.hour + now.minute/60.0, now.month)
	mind.night = environment.night
	actor.apply_light(environment.night, environment.warmth, ThemeColor.is_light_theme())
	if pair != null:
		pair.partner.actor.apply_light(environment.night, environment.warmth, ThemeColor.is_light_theme())
	refresh_at = elapsed + 60.0
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	# A queued run can interrupt the previous farewell while still on screen.
	var continuing := visible and director.running
	super.set_visual_visible(should_show, animated)
	if not continuing:
		environment.clear()
		actor.set_glow(Vector3.ZERO)
	if should_show:
		if not continuing and animated and director.running and not preview:
			edge_act.arrive(Mind.completed, Mind.home > 0.5)
			# Roll once on entry. Waiting for room or a quiet moment never rerolls.
			pair_after = elapsed + Pair.DELAY if navigation.rng.randf() < Pair.VISIT_CHANCE else INF
		elif not continuing:
			edge_act.start(Edge.Kind.NONE, false)
		size_stage(not continuing)
	elif animated:
		fade_tween.tween_callback(stop_visual)
	else:
		stop_visual()
	pass


func stop_visual() -> void:
	set_process(false)
	hunt.stop()
	desk.clear(true)
	pair_after = INF
	hide_pair()
	pass


## Spend the invitation once. A busy or crowded overlay can wait for
## an opening, but leaving or resizing must never summon a second guest.
func show_pair(game: Pair.Act) -> void:
	if pair != null or not Pair.can_visit(self, game):
		return
	pair_after = INF
	director.played_together = true
	pair = Pair.new()
	pair.game = game
	add_child(pair)
	pass


func hide_pair() -> void:
	if pair != null:
		pair.hide()
		pair.queue_free()
		pair = null
	pass


## A run can start before the parent has a usable rectangle. There is
## no process callback to recover from that first hidden frame.
func on_canvas_resized() -> void:
	if not visible:
		return
	if display_edge >= MIN_EDGE:
		layout_dirty = true
	elif minf(size.x, size.y) >= MIN_EDGE + 2*Margin.ma_4:
		size_stage(true)
	pass


func size_stage(reset: bool) -> void:
	display_edge = maxi(0, floori(minf(size.x, size.y)) - 2 * Margin.ma_4)
	if not preview and display_edge >= MIN_EDGE:
		display_edge = maxi(MIN_EDGE, roundi(mini(display_edge, DISPLAY_EDGE)*motion.profile.display_scale))
	fit_patrol(reset)
	stage.size = Vector2i.ONE * clampi(display_edge * SUPERSAMPLING, 2, 1536)
	set_process(screen.visible)
	pass


func _process(delta: float) -> void:
	if is_visible_in_tree():
		# Let selecting text, dragging a file and orbiting in the preview
		# pass without accidentally petting the dog.
		var available := app_active and Input.get_mouse_button_mask() == 0 and not get_viewport().gui_is_dragging()
		if not preview:
			desk.watch(self)
		if app_active and not preview and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or get_viewport().gui_is_dragging()):
			make_room(get_local_mouse_position(), 1.4, true)
		observe_pointer(screen.get_local_mouse_position() if available else Vector2.INF, delta)
		advance_animation(delta)
	pass


## Look at geometry only. Neither dragging nor typing is consumed by the overlay.
func _input(event: InputEvent) -> void:
	if preview or not is_processing() or not director.running:
		return
	if event is InputEventPanGesture or (event is InputEventMouseButton and event.pressed and event.button_index in SCROLL_BUTTONS):
		make_room(get_global_transform_with_canvas().affine_inverse()*event.position, 1.1)
	elif event is InputEventKey and event.pressed:
		var editor := get_viewport().gui_get_focus_owner()
		if editor is ChatInputEdit:
			desk.bind_field(editor)
		if editor is TextEdit or editor is LineEdit:
			var point := editor.size*0.5
			if editor is TextEdit:
				point = editor.get_caret_draw_pos()
			var caret := get_global_transform_with_canvas().affine_inverse()*(editor.get_global_transform_with_canvas()*point)
			if not editor is ChatInputEdit:
				make_room(caret, 2.4)
			elif screen.get_rect().has_point(caret) and desk.weight < 0.9:
				var fits := desk.can_perch(patrol_rect.size.x)
				if not fits:
					reserve_space(caret, 1.8)
				clear_until = maxf(clear_until, elapsed + (0.24 if fits else 0.74))
	pass


## The route can take time to clear, or be too short to move at all.
## Reveal text immediately under a selection, scroll gesture or caret.
func make_room(point: Vector2, seconds: float, dragging: bool = false) -> void:
	hunt.stop(0.64)
	# Passing drags reveal the text without changing the walking route.
	if not dragging and not get_viewport().gui_is_dragging():
		reserve_space(point, seconds)
	var local := point-screen.position
	var under_caption := bubble.visible and bubble.bounds.grow(Margin.ma_2).has_point(local)
	if pair != null and pair.partner.get_rect().has_point(point):
		pair.clear_until = elapsed + 0.5*seconds
	var overlap := under_caption or screen.get_rect().grow(-0.055*screen.size.x).has_point(point)
	var approaching := dragging and screen.get_rect().grow(0.055*screen.size.x).has_point(point)
	desk.yield_to(point, overlap or approaching, dragging)
	if overlap:
		clear_until = maxf(clear_until, elapsed + 0.5*seconds)
	pass


func update_opacity(delta: float) -> void:
	var clearing := elapsed < clear_until
	var clear_corner := desk.place == Desk.Place.CORNER and not screen.get_rect().has_point(desk.avoid) and desk.duck <= 0.0
	clearing = clearing and not clear_corner
	var fade_rate := 9.0 if clearing else (6.0 if clear_corner else 2.8)
	var alpha := move_toward(screen.modulate.a, 0.14 if clearing else 1.0, delta*fade_rate)
	if screen.modulate.a == alpha:
		return
	# The parent owns the run's entrance and exit fades.
	screen.modulate.a = alpha
	environment.modulate.a = alpha
	garden.modulate.a = alpha
	story.modulate.a = alpha
	pass


func reserve_space(point: Vector2, seconds: float) -> void:
	if travel <= 0.0 or absf(point.y - screen.get_rect().get_center().y) > 0.5*screen.size.y:
		return
	var center := (point.x - Margin.ma_4 - patrol_rect.size.x*0.5)/travel
	navigation.reserve(center, screen.size.x*0.42/travel, seconds)
	pass


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		app_active = what == NOTIFICATION_APPLICATION_FOCUS_IN
	if what in [NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		# A scripted preview supplies its own cursor. Only live mouse
		# sampling depends on which OS window currently has focus.
		if preview and not is_processing():
			return
		hunt.stop()
		if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
			desk.clear()
		navigation.avoid_left = 0.0
		last_cursor = Vector2.INF
		cursor_idle = INF
		nearby = false
		companion.clear_trace()
	pass


func reset_pointer(settle: bool = false) -> void:
	hunt.stop()
	hover = 0.0
	dwell_time = 0.0
	dwell_area = Rect2()
	report_until = 0.0
	last_cursor = Vector2.INF
	cursor_idle = INF
	nearby = false
	motion.interacting = false
	motion.attention = 0.0
	motion.eye_attention = 0.0
	motion.pointer = Vector2.ZERO
	motion.neck_pointer = Vector2.ZERO
	if settle:
		companion.warmth = 0.0
		companion.withdrawing = true
		companion.clear_trace()
	else:
		companion = Companion.new()
	pass


func accepts_pointer() -> bool:
	var rehearsing := preview and actor.idle.automatic and director.ending == Action.SIT
	return (director.running or rehearsing) and screen.visible and screen.size.x > 0.0


## Never replace a live job, its pending response or a greeting with
## a voluntary change of position.
func can_reposition() -> bool:
	return director.focus == null and director.jobs.is_empty() and director.stroke == null and director.response_left <= 0.0 \
		and edge_act.kind == Edge.Kind.NONE and motion.greeting_age >= Motion.GREETING_SECONDS \
		and companion.reply == Companion.Reply.NONE and not companion.withdrawing


## Sample the pointer without consuming the chat's mouse events. The
## gesture recognizer works in fractions of the displayed square.
func observe_pointer(point: Vector2, delta: float) -> void:
	if not accepts_pointer():
		return
	# Use canvas coordinates to tell real pointer motion from the dog
	# simply patrolling underneath an unattended cursor.
	var cursor := point + screen.position
	var shift := Vector2.ZERO
	if not cursor.is_finite() or not last_cursor.is_finite():
		last_cursor = cursor
		cursor_idle = INF
	elif cursor.distance_squared_to(last_cursor) >= 1.0:
		cursor_idle = 0.0
		shift = (cursor-last_cursor)/screen.size.x
		last_cursor = cursor
	cursor_idle += delta
	var uv := point/screen.size.x
	var offset := uv - face
	if desk.active():
		companion.clear_trace()
		follow_pointer(Vector2.INF, delta)
		return
	if edge_act.kind != Edge.Kind.NONE:
		var aim := offset.rotated(-edge_act.roll())/HEAD_RADIUS if cursor_idle < LOOK_AWAY_SECONDS else Vector2.INF
		edge_act.observe(aim, not shift.is_zero_approx(), delta, motion.profile)
		return
	offset /= HEAD_RADIUS
	var near := follow_pointer(offset, delta)
	hunt.observe(self, uv, shift, delta)
	if hunt.phase != Hunt.Phase.NONE:
		dwell_time = 0.0
		companion.clear_trace()
		return
	if not nearby and cursor_idle >= 0.64 and cursor_idle < LOOK_AWAY_SECONDS and navigation.avoid_left < 0.25:
		reserve_space(cursor, 1.8)
	if cursor_idle < LOOK_AWAY_SECONDS:
		if cursor_idle >= HOVER_SECONDS:
			companion.end_stroke()
		var previous := companion.reply
		companion.observe(delta, uv, shift, uv-face if near else Vector2.INF, actor, camera, motion)
		if companion.reply != previous and companion.reply in [Companion.Reply.NUZZLE, Companion.Reply.FIVE, Companion.Reply.BOOP]:
			mind.pet()
			if not preview:
				Mind.total_pats += 1
	else:
		companion.clear_trace()
	if director.running:
		update_progress_hover(near, offset, not shift.is_zero_approx(), delta)
	pass


func follow_pointer(offset: Vector2, delta: float) -> bool:
	# The projected head moves as the dog wakes. Retain an established
	# hover across that lift without enlarging the initial hit area.
	var radius := 1.2 if hover > 0.0 else 1.0
	# A still hand loses the dog's gaze, but it hasn't actually left.
	nearby = offset.length_squared() <= radius*radius
	var near := cursor_idle < LOOK_AWAY_SECONDS and nearby and motion.neutral.attentive == 0.0
	hover = hover + delta if near else 0.0
	# A passing pointer can catch the eyes before the head turns.
	var approaching := cursor_idle < 0.32 and motion.action in [Action.SIT, Action.THINK] and motion.neutral.attentive == 0.0
	var glance := 0.66*(1.0-smoothstep(1.0, 1.68, offset.length())) if approaching else 0.0
	motion.eye_attention = move_toward(motion.eye_attention, 1.0 if near else glance, 12.0*delta)
	var waking := motion.action == Action.SLEEP and motion.interacting
	var focus := 1.0 if waking else smoothstep(0.08, HOVER_SECONDS, hover)
	motion.attention = move_toward(motion.attention, focus, 4.0*delta)
	if near or glance > 0.0:
		motion.pointer = motion.pointer.lerp(offset.limit_length(), 1.0 - exp(-36.0*delta))
	motion.neck_pointer = motion.neck_pointer.lerp(motion.pointer, 1.0 - exp(-motion.profile.neck_rate*delta))
	return near


## A deliberate rub should not open the progress bubble halfway through.
## Measure the whole excursion relative to the head. A slow reversal
## passes through its starting point, even though the hand is moving.
func update_progress_hover(near: bool, offset: Vector2, moved: bool, delta: float) -> void:
	if companion.reply != Companion.Reply.NONE:
		report_until = 0.0
		dwell_time = HOVER_SECONDS if near else 0.0
		dwell_area = Rect2(offset, Vector2.ZERO) if near else Rect2()
		return
	if not near:
		dwell_time = 0.0
		return
	if dwell_time == 0.0:
		dwell_area = Rect2(offset, Vector2.ZERO)
	elif moved:
		dwell_area = dwell_area.expand(offset)
	if dwell_area.size.length() > 0.105:
		dwell_area = Rect2(offset, Vector2.ZERO)
		dwell_time = 0.0
	if dwell_time < HOVER_SECONDS:
		dwell_time += delta
		if dwell_time >= HOVER_SECONDS:
			report_until = elapsed + 1.5
	pass


func advance_animation(delta: float) -> void:
	elapsed += delta
	update_opacity(delta)
	companion.advance(delta, motion, nearby)
	var moving_desk := desk.advance(delta, self)
	hunt.advance(delta, self)
	var playing := hunt.phase != Hunt.Phase.NONE
	motion.interacting = desk.active() or playing or (companion.reply != Companion.Reply.NONE and not companion.withdrawing)
	if motion.interacting:
		expression_until = 0.0
	var target := 1.0 if elapsed < expression_until else 0.0
	smug = move_toward(smug, target, 3.5 * delta)
	director.advance(delta, advance_patrol(delta))
	if edge_act.advance(delta, director) or moving_desk:
		present_stage()
	if elapsed >= refresh_at:
		refresh_climate()
	if elapsed >= pair_after:
		show_pair(Pair.GAMES[Mind.completed % Pair.GAMES.size()])
	if pair != null and pair.advance(delta):
		hide_pair()
	var rect := screen.get_rect()
	var delivering := director.ending == Action.DELIVER
	var delivery_age := motion.age if motion.action == Action.DELIVER else 0.0
	garden.advance(delta, rect, size, delivery_age if delivering else -1.0)
	var idle := director.running and director.focus == null and edge_act.kind == Edge.Kind.NONE
	var together := desk.active() or playing or (pair != null and pair.occupied())
	environment.advance(delta, rect, size, motion, navigation, screen.visible and idle and not together and director.quiet > Director.IDLE_AFTER)
	var occupied := together or navigation.trip != Trip.NONE or environment.visitor != World.Visitor.NONE or edge_act.kind != Edge.Kind.NONE
	var hands_free := not occupied and not motion.interacting and motion.greeting_age >= Motion.GREETING_SECONDS and motion.action in [Action.SIT, Action.THINK]
	if not edge_act.airborne():
		bubble.prepare(director, elapsed, elapsed < report_until, hands_free)
		occupied = occupied or bubble.grip > 0.0
	actor.behavior.advance(delta, motion, actor.idle, mind, idle and not occupied and smug < 0.01)
	actor.idle.occupied = occupied or actor.behavior.act != actor.behavior.Act.NONE
	actor.idle.advance(delta, motion, smug)
	pose_actor(delta)
	pass


## Apply the pose once, then project the actual head and paw positions for the overlays.
func pose_actor(delta: float) -> void:
	var pose := companion.compose(motion)
	pose = navigation.compose(pose, motion)
	pose = environment.compose(pose)
	pose = story.compose(pose, director, garden)
	pose = actor.behavior.compose(pose, mind)
	pose = bubble.compose(pose)
	pose = edge_act.compose(pose, motion, camera)
	if pair != null:
		pose = pair.compose(pose)
	pose = hunt.compose(pose)
	pose = desk.compose(pose, motion)
	actor.pose(elapsed, smug, pose, delta)
	if pair != null:
		pair.present(delta)
	face = camera.unproject_position(actor.head.global_position)/Vector2(stage.size)
	if edge_act.airborne():
		return
	environment.present(actor, camera, motion, navigation.trip == Trip.EXPLORE or not environment.automatic)
	story.present(director, actor, camera, environment)
	actor.set_glow(environment.light)
	letter.present(motion, actor.head.transform)
	if garden.seed_layer.visible:
		garden.seal = environment.project(letter.global_transform*Letter.SEAL, camera)
	bubble.present(face, actor.ears, camera)
	accents.advance(motion, actor, camera, companion, hunt)
	pass


## Keep the 3D render target fixed for the run. The horizontal limits
## follow the available canvas, with room for the whole sticker at each end.
func fit_patrol(reset: bool) -> void:
	var available := (Vector2i(size) - Vector2i.ONE*(2*Margin.ma_4)).maxi(0)
	var edge := mini(display_edge, mini(available.x, available.y))
	screen.visible = edge >= MIN_EDGE
	travel = available.x - edge
	layout_dirty = false
	patrol_rect.size = Vector2.ONE*edge
	patrol_rect.position.y = roundf((size.y - edge)*0.5)
	var previous := motion.half_route()
	motion.travel = travel*camera.size/maxi(edge, 1)
	if reset:
		var start := 0.5 if preview else 1.0 - Mind.home
		motion.patrol = start*motion.half_route()
		motion.start_patrol = motion.patrol
	else:
		var ratio := motion.half_route()/previous
		motion.patrol *= ratio
		motion.start_patrol *= ratio
	if reset or travel <= 0.0:
		navigation.rate = 0.0
	place_on_route(motion.route(motion.patrol).x)
	present_stage()
	pass


## Keep the canvas rect integral. Restore the subpixel part in the
## orthographic projection before supersampling the surface.
func place_on_route(offset: float) -> void:
	var pixels := patrol_rect.size.x/camera.size
	var x := Margin.ma_4 + clampf(travel + offset*pixels, 0.0, travel)
	patrol_rect.position.x = roundf(x)
	camera.h_offset = (patrol_rect.position.x - x)/pixels if pixels > 0.0 else 0.0
	if edge_act.kind == Edge.Kind.NONE and edge_act.rest == 0.0 and desk.weight <= 0.0:
		screen.position = patrol_rect.position
	pass


## Keep the normal gait and supersampled target independent of temporary
## offsets. Overlay geometry and pointer hits use the actual visible square.
func present_stage() -> void:
	var rect := edge_act.place(patrol_rect, size)
	if desk.weight > 0.0:
		rect = desk.place_on(rect, size)
	screen.position = rect.position
	if screen.size != rect.size or bubble.canvas != size:
		screen.size = rect.size
		bubble.fit(rect.size, size)
	camera.rotation.z = edge_act.roll()
	actor.ground.visible = not edge_act.airborne() and not (desk.place == Desk.Place.RIM and desk.weight > 0.65)
	environment.visible = screen.visible and actor.ground.visible
	garden.visible = environment.visible
	story.visible = environment.visible
	accents.visible = environment.visible
	if edge_act.airborne():
		bubble.visible = false
		letter.visible = false
		accents.clear_props()
	pass


func advance_patrol(delta: float) -> float:
	if layout_dirty:
		fit_patrol(false)
	if not navigation.step(motion, delta):
		return -Motion.SIDE_YAW
	var point := motion.route(motion.patrol)
	place_on_route(point.x)
	if edge_act.rest > 0.0:
		present_stage()
	return point.y


## Let the reaction settle even if no subsequent turn arrives.
func play_expression() -> void:
	expression_until = elapsed + EXPRESSION_SECONDS
	pass


func on_agent_start(_session_id: int) -> void:
	expression_until = 0.0
	smug = 0.0
	reset_pointer()
	actor.behavior.play(actor.behavior.Act.NONE)
	director.start()
	if not preview:
		mind.greet(Time.get_ticks_msec()/1000.0)
		garden.show_flowers(Mind.completed)
	pass


func on_session_queue_changed(session_id: int) -> void:
	var session := AgentSessionStore.load_session(session_id)
	if session != null:
		director.queue_changed(session_id, session.pending_messages.size())
	pass


func on_turn_start(session_id: int) -> void:
	expression_until = 0.0
	if not director.pending.has(session_id) and RuntimeManager.is_running(session_id):
		on_session_queue_changed(session_id)
	director.turn_start()
	pass


func on_turn_end(_session_id: int) -> void:
	director.activity(Action.SIT)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	director.message(chunk, stream_kind == OpenAiClient.STREAM_KIND_REASONING)
	pass


func on_chat_entry_add(session_id: int, entry: ChatEntry) -> void:
	if director.running and entry.kind == ChatEntry.KIND_GIT_DIFF:
		# GitDiffManager emits one line per file. Keep just the count.
		director.diffs[session_id] = entry.body.split(FileUtils.NEWLINE_LF, false).size()
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	director.activity(Action.SIT)
	if director.jobs.is_empty() and director.response_left <= 0.0:
		play_expression()
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	expression_until = 0.0
	director.begin_tool(session_id, tool_call_id, tool_name)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	director.end_tool(session_id, tool_call_id, result.is_error)
	pass


func on_session_detached(session_id: int) -> void:
	director.detach(session_id)
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	var message := error_message.strip_edges().to_lower()
	# A final message can complete on the same frame as the celebration.
	expression_until = 0.0
	reset_pointer(true)
	if message.is_empty() and director.has_result(session_id):
		if not preview:
			Mind.complete(Navigation.position(motion))
		garden.show_flowers(garden.flowers + 1, true)
	var seconds := director.finish(message, session_id)
	if pair != null:
		pair.finish(seconds)
	if is_visible_in_tree() and is_processing():
		await get_tree().create_timer(seconds).timeout
	pass
