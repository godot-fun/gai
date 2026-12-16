extends Node2D

## K in the preview. A schematic composer and an illustrated pointer
## feed the real gestures without taking focus or sending input to the OS.
const SESSION := -34103
const SAMPLE := "小柴，今天也来陪我写代码吧。先把这个小动画做完！"
const HOLD := 5.0
const STROKE := 7.54
const LOST := 10.34
const MOVE := 12.34
const HUNT := 16.06
const DURATION := 19.61
var time := 0.0
var cursor := preload("ShibaCompanionTour.gd").new()
var panel := StyleBoxFlat.new()
var rim := Rect2()
var caret := Vector2.ZERO
var origin := Vector2.ZERO
var count := 0
var pixels := Typography.TITLE_LARGE


func _init() -> void:
	cursor.z_index = 4
	add_child(cursor)
	pass


func start(dog: Shiba3D) -> void:
	dog.add_child(self)
	panel.bg_color = Colors.DARK_CONTROL_SURFACE.lerp(Shiba3D.Bubble.BLUE, 0.23)
	panel.border_color = Colors.DARK_SECONDARY_TEXT
	panel.set_border_width_all(ControlSize.BORDER_SM)
	panel.set_corner_radius_all(ControlSize.RADIUS_XXL)
	dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW
	dog.actor.idle.reset(421)
	dog.actor.behavior.automatic = false
	dog.environment.automatic = false
	dog.environment.clear()
	dog.on_agent_start(SESSION)
	dog.on_turn_start(SESSION)
	dog.director.activity(Shiba3D.Action.SIT)
	dog.navigation.rate = 0.0
	dog.display_edge = mini(dog.display_edge, maxi(Shiba3D.MIN_EDGE, floori(dog.size.x*0.55)))
	dog.fit_patrol(true)
	dog.motion.patrol = 0.0
	dog.place_on_route(0.0)
	dog.advance_animation(2.20)
	pass


func advance(dog: Shiba3D, delta: float) -> void:
	if time == 0.0:
		start(dog)
	var previous := time
	time += delta
	dog.director.quiet = minf(dog.director.quiet, 2.35)
	var width := dog.screen.size.x
	var point := Vector2.INF
	if time < HOLD:
		type_sample(dog)
	elif previous < HOLD:
		rim = Rect2()
		dog.desk.ledge = Rect2()
		queue_redraw()
	if time >= HOLD and time < STROKE-0.45:
		var approach := 0.26*(1.0-smoothstep(HOLD, HOLD+0.31, time))
		point = dog.screen.position + width*(dog.face-Vector2(approach, 0.088))
	elif time >= STROKE and time < LOST-1.12:
		var hand := Vector2(0.613-0.076*cos(7.9*(time-STROKE)), 0.504)
		point = dog.screen.position + width*hand
	elif time >= LOST and time < MOVE-0.38:
		var t := time-LOST
		var sweep := 0.42+0.27*minf(t, 0.55)+0.31*smoothstep(0.55, 0.61, t)
		point = dog.screen.get_rect().get_center() + width*Vector2(-sweep, 0.21)
	elif time >= MOVE and time < HUNT:
		var t := time-MOVE
		if previous < MOVE:
			origin = dog.screen.get_rect().get_center()
		if t < 1.64:
			point = origin+dog.patrol_rect.size.x*Vector2(lerpf(-0.62, -0.04, smoothstep(0.0, 0.54, t)), 0.035*cos(9*t))
			if t < 0.53:
				dog.make_room(point, 1.4, true)
			for cue: float in [0.61, 0.76, 0.91]:
				if t >= cue and previous-MOVE < cue:
					dog.make_room(point, 1.1)
	elif time >= HUNT:
		if previous < HUNT:
			origin = dog.screen.get_rect().get_center()
		var t := time-HUNT
		var sweep := 0.42+0.33*minf(1.29, t)+0.13*smoothstep(1.34, 1.68, t)
		point = origin + width*Vector2(-sweep, 0.31-0.28*smoothstep(1.34, 1.65, t))
	cursor.visible = point.is_finite()
	if cursor.visible:
		cursor.scale = Vector2.ONE*maxf(0.36, dog.patrol_rect.size.x/Shiba3D.DISPLAY_EDGE)
		cursor.position = point.round()
	var dragging := time >= MOVE and time < HUNT
	dog.observe_pointer(point-dog.screen.position if not dragging else Vector2.INF, delta)
	dog.advance_animation(delta)
	pass


func type_sample(dog: Shiba3D) -> void:
	rim = Rect2(dog.size*Vector2(0.08, 0.755), dog.size*Vector2(0.84, 0.17))
	var length := clampf(time-0.26, 0.0, 1.60) + clampf(time-2.97, 0.0, 1.23)
	var next := mini(SAMPLE.length(), floori(length*9.5))
	if next != count:
		count = next
		dog.desk.typed()
	pixels = clampi(floori(rim.size.x*0.69/SAMPLE.length()), Typography.LABEL_SMALL, Typography.TITLE_LARGE)
	var text_width := Fonts.regular().get_string_size(SAMPLE.left(count), HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	caret = rim.position + rim.size*Vector2(0.055, 0.5) + Vector2.RIGHT*(text_width+Margin.ma_1)
	dog.desk.caret = caret
	dog.desk.ledge = rim if time < HOLD-0.52 else Rect2()
	queue_redraw()
	pass


func _draw() -> void:
	if not rim.has_area():
		return
	draw_style_box(panel, rim)
	var line := Vector2(rim.position.x+rim.size.x*0.055, caret.y+0.36*pixels)
	draw_string(Fonts.regular(), line, SAMPLE.left(count), HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, Colors.DARK_TEXT)
	var beam := Vector2.DOWN*minf(rim.size.y*0.26, pixels*0.68)
	draw_line(caret-beam, caret+beam, Shiba3D.Bubble.GOLD, ControlSize.BORDER_MD, true)
	pass


func stop(dog: Shiba3D) -> void:
	dog.director.stop()
	dog.desk.clear(true)
	dog.reset_pointer()
	dog.clear_until = 0.0
	dog.actor.behavior.automatic = true
	dog.environment.automatic = true
	dog.size_stage(true)
	queue_free()
	pass
