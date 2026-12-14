extends RefCounted

## A temporary perch in overlay coordinates. Never change the patrol
## width or move the input panel. Only its visible rim and caret matter.
const Motion := preload("ShibaMotion.gd")
const Action := Motion.Action
const Idle := preload("ShibaIdle.gd")
enum Place { NONE, RIM, CORNER }
const RIM := 0.777
const LEAVE_AFTER := 3.2

var place := Place.NONE
var weight := 0.0
var returning := false
var target := Rect2()
var side := 0.0
var edit_age := INF
var ledge := Rect2()
var caret := Vector2.ZERO
var gaze := Vector2.ZERO
var neck := Vector2.ZERO
var editor: ChatInputEdit
var panel: PanelContainer
var quiet := INF
var hits := 0
var retreat := 0.0
var duck := 0.0
var duck_left := 0.0
var avoid := Vector2.ZERO
var frame := Motion.Pose.new()
var resting := Motion.Pose.new()
var dash := Motion.Pose.new()


func bind_field(field: ChatInputEdit) -> void:
	if is_instance_valid(editor) and editor == field:
		return
	if is_instance_valid(editor):
		editor.text_changed.disconnect(typed)
	editor = field
	panel = null
	edit_age = INF
	ledge = Rect2()
	if editor != null:
		editor.text_changed.connect(typed)
		var parent := editor.get_parent_control()
		while parent != null and not parent is PanelContainer:
			parent = parent.get_parent_control()
		panel = parent as PanelContainer
	pass


func typed() -> void:
	edit_age = 0.0
	pass


## CodeEdit lives below the chat CanvasLayer. Convert both points into
## the effect's coordinates, including any UI scale or translated parent.
func watch(dog: Shiba3D) -> void:
	var field := dog.get_viewport().gui_get_focus_owner() as ChatInputEdit if dog.app_active and dog.director.running else null
	if field != editor or (field == null and ledge.has_area()):
		bind_field(field)
	if not is_instance_valid(editor) or not is_instance_valid(panel) or not editor.editable or not editor.is_visible_in_tree():
		ledge = Rect2()
		return
	if edit_age >= LEAVE_AFTER and retreat <= 0.0:
		return
	var inverse := dog.get_global_transform_with_canvas().affine_inverse()
	ledge = (inverse*panel.get_global_transform_with_canvas()*Rect2(Vector2.ZERO, panel.size)).intersection(Rect2(Vector2.ZERO, dog.size))
	caret = inverse*editor.get_global_transform_with_canvas()*editor.get_caret_draw_pos()
	# Leave queued messages above the composer readable.
	var queue := panel.get_node_or_null("../PendingMessages") as Control
	if queue != null and queue.is_visible_in_tree():
		var occupied := inverse*queue.get_global_transform_with_canvas()*Rect2(Vector2.ZERO, queue.size)
		ledge.size.x = clampf(occupied.position.x - ledge.position.x - Margin.ma_2, 0.0, ledge.size.x)
	pass


## One pass ducks under the hand. Repeated input earns a longer stay
## in a clear corner, even after the overlay has moved out of the way.
func yield_to(point: Vector2, overlap: bool, dragging: bool) -> void:
	if overlap and place == Place.RIM:
		edit_age = INF
	# A drag is sampled every frame. Count wheel/key events, never frames.
	if dragging:
		if overlap:
			duck_left = 0.11
		return
	if not overlap and retreat <= 0.0:
		return
	if quiet > 0.82:
		hits = 0
	if overlap:
		hits += 1
		avoid = point
	quiet = 0.0
	if hits >= 3 or retreat > 0.0:
		retreat = 2.3
	pass


func clear(immediate: bool = false) -> void:
	bind_field(null)
	edit_age = INF
	quiet = INF
	duck = 0.0
	duck_left = 0.0
	retreat = 0.0
	hits = 0
	if immediate:
		weight = 0.0
		place = Place.NONE
	pass


func active() -> bool:
	return weight > 0.0 or duck > 0.0


func can_perch(edge: float) -> bool:
	return ledge.has_area() and perch_width(edge) >= 100.0


func perch_width(edge: float) -> float:
	# Leave room for the paws on either side of the caret.
	return floorf(minf(edge*0.49, minf(ledge.size.x*0.45, (ledge.position.y-Margin.ma_4)/RIM)))


func advance(delta: float, dog: Shiba3D) -> bool:
	edit_age += delta
	quiet += delta
	retreat = maxf(0.0, retreat-delta)
	duck = move_toward(duck, 1.0 if duck_left > 0.0 else 0.0, delta*(8.0 if duck_left > 0.0 else 5.0))
	duck_left = maxf(0.0, duck_left-delta)
	var m := dog.motion
	var idle := dog.director.running and dog.screen.visible and dog.can_reposition()
	var walking := dog.navigation.trip in [dog.Trip.YIELD, dog.Trip.REST, dog.Trip.EXPLORE]
	idle = idle and (walking or m.action in [Action.SIT, Action.THINK, Action.WAIT, Action.SPEAK, Action.LIE, Action.SLEEP])
	var wanted := Place.NONE
	if idle:
		if retreat > 0.0:
			wanted = Place.CORNER
		elif edit_age < LEAVE_AFTER and can_perch(dog.patrol_rect.size.x):
			wanted = Place.RIM
	var before := weight
	if weight == 0.0:
		place = wanted
		side = 0.0
	returning = place != wanted
	if place != Place.NONE and not returning:
		if place == Place.RIM:
			fit_ledge(dog.patrol_rect.size.x, delta)
		else:
			fit_corner(dog.size, dog.patrol_rect.size.x, delta)
		weight = move_toward(weight, 1.0, delta*1.78)
	else:
		weight = move_toward(weight, 0.0, delta*(1.99 if idle else 4.8))
		if weight == 0.0:
			place = Place.NONE
	return before > 0.0 or weight > 0.0


func fit_ledge(edge: float, delta: float) -> void:
	var width := perch_width(edge)
	if side == 0.0:
		side = 1.0 if caret.x < ledge.get_center().x else -1.0
	var center := ledge.get_center().x + side*(ledge.size.x-width)*0.5
	if absf(center-caret.x) < width*0.38:
		side = -side
		center = ledge.get_center().x + side*(ledge.size.x-width)*0.5
	var pos := Vector2(center - width*0.5, ledge.position.y - width*RIM)
	if weight > 0.0:
		pos.x = clampf(lerpf(target.position.x, pos.x, 1.0-exp(-10.0*delta)), ledge.position.x, ledge.end.x-width)
		# Lift the hanging paws clear of the text when swapping sides.
		var gap := absf(caret.x-pos.x-width*0.5)
		pos.y -= width*0.098*(1.0-smoothstep(width*0.26, width*0.39, gap))
	target = Rect2(pos, Vector2.ONE*width)
	var aim := Vector2((caret.x-ledge.get_center().x)*2.0/ledge.size.x, (caret.y-ledge.position.y)/maxf(ledge.size.y, 1.0))
	aim.x = clampf(0.62*aim.x-0.38*side, -1.0, 1.0)
	aim.y = clampf(aim.y, 0.0, 1.0)
	gaze = gaze.lerp(aim, 1.0-exp(-26.0*delta))
	neck = neck.lerp(gaze, 1.0-exp(-7.8*delta))
	pass


func fit_corner(area: Vector2, edge: float, delta: float) -> void:
	var width := roundf(maxf(80.0, edge*0.40))
	if side == 0.0 or target.has_point(avoid):
		side = -1.0 if avoid.x > area.x*0.5 else 1.0
	var x := float(Margin.ma_4) if side < 0.0 else area.x-width-Margin.ma_4
	if weight > 0.0:
		x = lerpf(target.position.x, x, 1.0-exp(-9.0*delta))
	var y := area.y - width - Margin.ma_4
	if ledge.has_area() and ledge.end.x > x and ledge.position.x < x+width:
		y = minf(y, ledge.position.y-width)
	target = Rect2(Vector2(x, maxf(y, Margin.ma_4)), Vector2.ONE*width)
	pass


func place_on(route: Rect2, area: Vector2) -> Rect2:
	var t := smoothstep(0.0, 1.0, weight)
	var width := roundf(lerpf(route.size.x, target.size.x, t))
	var pos := route.position.lerp(target.position, t)
	pos.y -= minf(0.092*route.size.y, pos.y)*sin(PI*t)
	return Rect2(pos.clamp(Vector2.ZERO, (area-Vector2.ONE*width).maxf(0.0)).round(), Vector2.ONE*width)


func compose(base: Motion.Pose, m: Motion) -> Motion.Pose:
	if not active():
		return base
	var t := smoothstep(0.0, 1.0, weight)
	if place == Place.RIM:
		on_ledge(m)
		frame.mix_from(base, resting, t)
		frame.speech = base.speech
	else:
		corner_step(base)
		var peek := Idle.pulse(retreat, 0.06, 0.29, 0.51, 0.71)*t
		frame.glance.x -= 0.083*side*t
		frame.head.x -= 0.14*side*peek
		frame.look.z += 0.28*side*peek
		frame.ear_bias -= 0.19*side*peek
		frame.emote(Motion.Emotion.CURIOUS, peek*(1.0-base.asleep))
	if m.action in [Action.SIT, Action.THINK, Action.LIE, Action.STAND, Action.WAIT]:
		var bend := smoothstep(0.0, 1.0, duck)
		frame.head.y -= 0.26*bend
		frame.look.x += 0.29*bend
		frame.ears += 0.55*bend
		frame.shut = maxf(frame.shut, 0.85*bend)
		frame.compression += 0.49*bend
	return frame


## The retreat is a short bound in canvas space. Give each diagonal
## pair a separate contact and keep the sleeping pose on a quiet slide.
func corner_step(base: Motion.Pose) -> void:
	var progress := 1.0-weight if returning else weight
	var run := Idle.pulse(progress, 0.0, 0.26, 0.72, 1.0)*(1.0-base.down)
	var stride := TAU*1.62*progress
	var heading := side*(-1.0 if returning else 1.0)
	dash.stand = 1.0
	dash.stride = 1.0
	dash.yaw = heading*Motion.SIDE_YAW-Motion.VIEW_YAW
	dash.lift = 0.085*pow(sin(stride), 2.0)
	dash.tilt.x = 0.13*sin(stride)
	dash.look = Vector3(0.06*cos(stride), -0.23-heading*0.15, 0.0)
	dash.head.y = -0.11+0.053*cos(stride*2.0)
	dash.tail_open = 0.79
	dash.ears = 0.31-0.17*cos(stride)
	dash.emote(Motion.Emotion.CURIOUS)
	for i in Motion.PAWS:
		var step := stride if i in [0, 3] else stride+PI
		dash.paws[i] = Vector3(0.0, 0.22*maxf(0.0, sin(step)), -0.28*cos(step))
	frame.mix_from(base, dash, run)
	frame.speech = base.speech
	pass


func on_ledge(m: Motion) -> void:
	var pause := smoothstep(0.26, 0.92, edit_age)
	resting.stand = 1.0
	resting.down = 1.0
	resting.stride = 1.0
	resting.yaw = -Motion.VIEW_YAW
	resting.body.y = 0.36
	resting.head = Vector3(neck.x*0.078, 0.067+0.21*pause, 0.04)
	resting.look = Vector3(0.23+0.10*neck.y-0.39*pause, -0.23+0.22*neck.x, -side*0.18*pause)
	resting.glance = Vector2(0.093*gaze.x, -0.066-0.022*gaze.y).lerp(Vector2.ZERO, pause)
	resting.ears = 0.24 - 0.33*pause
	resting.ear_bias = 0.12*neck.x + 0.11*side*pause
	resting.wag = 0.41 + 0.48*pause
	resting.tail_open = 0.38
	resting.tail.y = 0.42
	resting.tail.z = -0.34*side
	resting.emote(Motion.Emotion.CURIOUS)
	resting.emote(Motion.Emotion.HAPPY, 0.68*pause)
	for i in 2:
		var sign_x := -1.0 if i == 0 else 1.0
		resting.paws[i] = Vector3(0.235*sign_x, 0.32, 0.165)
		resting.paws[i+2].y = 0.38
		resting.toes[i] = -0.65 + 0.09*sin(3.6*m.age+i)
		resting.paw_load[i] = 0.56
	pass
