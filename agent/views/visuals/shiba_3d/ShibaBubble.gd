extends Control

## A single speech sticker travels with the dog. Keep type at canvas
## resolution and leave the 3D silhouette and its ink pass untouched.
const Director := preload("ShibaDirector.gd")
const Motion := Director.Motion
const Action := Director.Action
const Work := Director.Work
const SHARED_LABELS := {
	"queued": "agent.visuals.queued_count", "progress": "agent.visuals.run_progress",
	"parallel": ToolVisualDisplay.PARALLEL_TOOLS, "files": "agent.visuals.files_changed",
}
const TOOLS := {
	Work.READ: "read", Work.PHOTO: "photo", Work.SEARCH: "search", Work.WEB: "web",
	Work.WRITE: "write", Work.ERASE: "erase", Work.COMMAND: "command", Work.TOOL: "tool",
}
const INK := Color("542c26")
const PAPER := Color("fff9eb")
const WHITE := Color("fffef8")
const CORAL := Color("e95943")
const BLUE := Color("337bb7")
const MINT := Color("118565")
const GOLD := Color("ffb731")
const STATUS_HEIGHT := ControlSize.XL
const COMPACT_EDGE := 152.0

var cue := ""
var tool_id := ""
var detail := ""
var clock := 0.0
var since := 0.0
var panel := StyleBoxFlat.new()
var bounds := Rect2()
var anchor := Vector2(0.45, 0.42)
var counts := Vector2i.ZERO
var below := false
var speech := 0.0
var title := ""
var timer := ""
var pixels := 0
var timer_width := 0.0
var side := -1.0
var lean := 0.0
var tail := Vector2.ZERO
var accent := CORAL
var locale := ""
var canvas := Vector2.ZERO
var holding := false
var hold := 0.0
var grip := 0.0
var span := 0.0
var lifted_at := 0.0
var frame := Motion.Pose.new()
var carry := Motion.Pose.new()
var entered := false
var follow := 0.0
var dirty := false


func fit(square: Vector2, area: Vector2) -> void:
	size = square
	canvas = area
	locale = ""
	pass


## Measure once before posing. The width of the actual localized label
## sets the distance between the wrists. Work and long labels stay overhead.
func prepare(d: Director, time: float, report: bool, can_hold: bool) -> void:
	var old_tool := tool_id
	var old_detail := detail
	var old_counts := counts
	var was_below := below
	var next := describe(d, report)
	counts = Vector2i(d.turns, d.calls)
	speech = d.motion.frame.speech
	var dt := maxf(time-clock, 0.0)
	follow = 1.0-exp(-7.0*dt)
	clock = time
	# A new turn often produces another tool almost immediately. Keep
	# the result legible through the short gap without delaying the tool.
	if next == "think" and cue in ["ok", "oops", "fixed"] and d.motion.age < 0.36:
		next = cue
	else:
		# A jumping dog needs the space above its ears. A roll needs
		# clearance along the floor, even when another run starts mid-roll.
		below = d.motion.action == Action.JUMP
	var changed := next != cue
	entered = cue.is_empty()
	if changed:
		since = time
		cue = next
	visible = not cue.is_empty() and size.x > 0.0
	var measure := changed or was_below != below or old_detail != detail or (cue == "progress" and counts != old_counts)
	measure = measure or old_tool != tool_id or locale != TranslationServer.get_locale()
	if visible and measure:
		locale = TranslationServer.get_locale()
		measure_caption()
	var was_held := holding
	holding = can_hold and visible and cue in ["progress", "wait"] and not title.is_empty()
	holding = holding and bounds.size.x < size.x*0.52 and bounds.size.y < size.y*0.126
	if holding and not was_held:
		lifted_at = time
	if holding:
		var width := clampf(bounds.size.x*1.70/size.x, 0.36, 0.73)
		span = lerpf(span, width, 1.0-exp(-18.0*dt)) if grip > 0.0 else width
	hold = move_toward(hold, 1.0 if holding else 0.0, dt*(3.2 if holding else 4.9))
	grip = smoothstep(0.0, 1.0, hold)
	dirty = measure or was_held != holding
	pass


## Hold the sign at chest height. The ears lag the weight and rebound
## as the paws arrive. Keep the line of text level even while tilting.
func compose(base: Motion.Pose) -> Motion.Pose:
	if grip <= 0.0:
		return base
	var t := clock-lifted_at
	var squeeze := exp(-84.0*pow(t-0.24, 2.0))
	var rebound := sin(24.0*(t-0.25))*exp(-6.0*maxf(0.0, t-0.25))*smoothstep(0.17, 0.29, t)
	carry.yaw = -Motion.VIEW_YAW
	carry.head = Vector3(0.0, 0.14-0.10*squeeze+0.043*rebound, 0.01)
	carry.look = Vector3(0.08*rebound-0.042, -0.23, 0.12*sin(3.1*t))
	carry.glance = base.glance - Vector2(0, 0.088*squeeze)
	carry.ears = 0.22*squeeze + 0.18*rebound - (0.36*sin(PI*grip) if not holding else 0.0)
	carry.ear_bias = 0.12*sin(5.0*t)
	carry.compression = 0.68*squeeze
	carry.body.y = -0.045*squeeze
	carry.wag = 0.79
	carry.emote(Motion.Emotion.CURIOUS)
	carry.emote(Motion.Emotion.HAPPY, smoothstep(0.22, 0.61, t)*0.77)
	for i in 2:
		var wrist := Vector3((-span if i == 0 else span), 0.50 - 0.045*squeeze, 1.07)
		carry.paws[i] = wrist - Motion.seated_paw(i)
		carry.toes[i] = -0.99 + 0.14*rebound
		carry.paw_load[i] = 0.6*squeeze
	frame.mix_from(base, carry, grip)
	return frame


func present(face: Vector2, ears: Array[MeshInstance3D], camera: Camera3D) -> void:
	if not visible:
		return
	var screen := get_parent_control()
	var previous := bounds
	var old_tail := tail
	# Follow the high ear, even during a tilt. A change of tool shouldn't
	# flip the balloon from one side to the other in the middle of a walk.
	# A deep bow exposes the tail behind the ears. Leave it a clear lane.
	var top := minf(0.21, face.y-0.23)
	for ear in ears:
		top = minf(top, camera.unproject_position(ear.global_transform*Vector3.UP).y/camera.get_viewport().size.y)
	var aim := Vector2(0.5 + 0.80*(face.x-0.5), top - 0.24*maxf(0.0, top-0.095))
	if entered:
		side = -1.0 if screen.get_rect().get_center().x >= canvas.x*0.5 else 1.0
		anchor = aim
	anchor = anchor.lerp(aim, follow)
	anchor.y = minf(anchor.y, top + 0.012)
	if holding:
		var bottom := size.y*(0.835-0.086*grip+0.013*carry.compression)
		bounds.position = Vector2((size.x-bounds.size.x)*0.5, bottom-bounds.size.y).round()
		tail = Vector2.ZERO
	else:
		place(screen.position, 1.0 if entered else follow)
	if dirty or previous != bounds or old_tail != tail or clock-since < 0.4 or cue in ["think", "wait", "reply", "search", "retry", "write", "command", "read"]:
		queue_redraw()
	pass


## Keep a retry distinct from a normal tool and a normal tool success
## distinct from the end of the whole run. Never display arguments or output.
func describe(d: Director, report: bool) -> String:
	tool_id = ""
	detail = ""
	if d.ending != Action.SIT:
		match d.ending:
			Action.SAD: return "error"
			Action.LIE: return "stop"
			Action.DELIVER:
				if d.delivered_files > 0:
					detail = str(d.delivered_files)
				return "deliver"
		return "done"
	if not d.running:
		return ""
	var action := d.motion.action
	if action == Action.ALERT:
		return "oops"
	if action == Action.JUMP and d.response == Action.JUMP and d.response_left > 0.0:
		return "fixed"
	if d.time < d.notice_until and d.noticed_count > 0:
		detail = str(d.noticed_count)
		return "queued"
	if report and size.x >= COMPACT_EDGE and (d.focus == null or not d.focus.retry):
		return "progress"
	if d.focus != null:
		if d.focus.retry:
			return "retry"
		if d.jobs.size() > 1:
			detail = str(d.jobs.size())
			return "parallel"
		var seconds := floori(d.time - d.focus.started)
		if seconds >= 5:
			detail = "%02d:%02d" % [floori(seconds/60.0), seconds % 60]
		tool_id = d.focus.name
		return TOOLS[d.focus.work]
	if action == Action.NOD:
		return "ok"
	if action == Action.SPEAK:
		return "reply"
	if d.time < d.hello_until:
		return "hello"
	if action == Action.THINK:
		return "think"
	if action == Action.WAIT or (action == Action.SIT and d.stream != Action.SIT and d.quiet < Director.CHASE_AFTER):
		return "" if d.motion.interacting else "wait"
	return ""


func caption() -> String:
	if cue == "ok":
		return I18n.t(ToolVisualDisplay.COMPLETE)
	if cue == "oops":
		return I18n.t(ToolVisualDisplay.FAILED)
	var tool := ToolVisualDisplay.localized_name(tool_id)
	if not tool.is_empty():
		return tool
	var label := "files" if cue == "deliver" and not detail.is_empty() else cue
	var key: String = SHARED_LABELS.get(label, "agent.visuals.shiba." + label)
	var translated := I18n.t(key)
	if translated == key:
		return ""
	if label in ["queued", "parallel", "files"]:
		return translated % int(detail)
	if cue == "progress":
		return translated % [counts.x, counts.y]
	return translated


## Shape the text only when the caption, language or available width changes.
## A clock has its own tabular run so ticking seconds never shift the title.
func measure_caption() -> void:
	var scale_factor := size.x/576.0
	var compact := size.x < COMPACT_EDGE
	title = "" if compact else caption()
	timer = detail if not title.is_empty() and detail.contains(":") else ""
	var margin := 0.5*(canvas.y-size.y)
	var minimum := clampf(0.106*size.x + 0.32*(margin-Margin.ma_4), 1.5*Typography.LABEL_MEDIUM, ControlSize.SM)
	var height := roundf(maxf(minimum, (ControlSize.LG if below else STATUS_HEIGHT)*scale_factor))
	if title.is_empty():
		height = roundf(clampf(size.x*0.16, ControlSize.XS, ControlSize.LG))
	var preferred := maxi(Typography.LABEL_MEDIUM, roundi(Typography.TITLE_LARGE*scale_factor))
	pixels = preferred
	var limit := minf(canvas.x-2.0*Margin.ma_3, 0.63*size.x + minf(0.19*size.x, 0.35*(canvas.x-size.x)))
	var width := height
	while not title.is_empty():
		timer_width = 0.0 if timer.is_empty() else Fonts.code().get_string_size(timer, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + 0.46*height
		width = height*1.38 + Fonts.bold().get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x + timer_width
		if width <= limit:
			break
		if pixels > Typography.LABEL_SMALL:
			pixels -= 1
		elif not timer.is_empty():
			timer = ""
			pixels = preferred
		else:
			title = ""
			width = height
	bounds.size = Vector2(ceilf(width), height)
	match cue:
		"done", "ok", "fixed", "reply", "deliver", "progress":
			accent = MINT
		"read", "photo", "web", "search", "think", "command", "tool", "parallel", "wait":
			accent = BLUE
		"retry", "write":
			accent = GOLD
		_:
			accent = CORAL
	pass


## Keep the headline steady in a tall canvas. In a shallow one favour
## the open shoulder and shorten the pointer before touching an ear.
func place(origin: Vector2, lean_weight: float) -> void:
	var edge := size.x
	var h := bounds.size.y
	var inset := maxf(3.0, ceilf(h*0.15))
	var low := Vector2.ONE*inset - origin
	# The drop shadow extends one more pixel below the ink than above it.
	var high := canvas - origin - bounds.size - Vector2(inset, inset+1.0)
	var age := clock - since
	var lift := h*0.13*exp(-12.0*age)*cos(16.0*age)
	var reach := h*0.18 if not title.is_empty() else 0.0
	var clearance := maxf(0.039*edge, 10.0)
	var room := origin.y + anchor.y*edge - inset - clearance
	lean = lerpf(lean, 1.0-smoothstep(0.76*h, 1.94*h, room-reach), lean_weight)
	var shoulder := maxf(edge*0.255, 1.77*h) + 0.20*bounds.size.x
	var x := anchor.x*edge + side*lean*shoulder
	var y := anchor.y*edge - h - reach - clearance - lift
	if below:
		x = edge*(0.5 + 0.40*side) if edge < COMPACT_EDGE else edge*0.5
		y = edge*0.952 + lift
	bounds.position = Vector2(x-bounds.size.x*0.5, y).clamp(low, high.max(low)).round()
	tail = Vector2.ZERO
	var depth := reach*smoothstep(0.96*h, 1.32*h, room)
	if not below and depth > 0.5:
		var aim := lerpf(bounds.get_center().x, anchor.x*edge, 0.18)
		tail.x = roundf(clampf(aim, bounds.position.x+0.59*h, bounds.end.x-0.59*h))
		tail.y = depth
	pass


func capsule(rect: Rect2, tint: Color) -> void:
	panel.bg_color = tint
	panel.set_corner_radius_all(roundi(rect.size.y*0.5))
	draw_style_box(panel, rect)
	pass


func _draw() -> void:
	if cue.is_empty():
		return
	var h := bounds.size.y
	var line := maxf(1.0, h*0.051)
	var tilt := clampf((anchor.x*size.x-bounds.get_center().x)*0.10, -0.17*h, 0.17*h)
	var paper := PAPER.lerp(accent, 0.034)
	var shade := bounds.grow(line*1.45)
	shade.position.y += 1.45*line
	capsule(shade, Color(INK, 0.18))
	for layer in 3:
		var color := WHITE if layer == 0 else (INK if layer == 1 else paper)
		var expand := line*(1.0-layer)
		capsule(bounds.grow(expand), color)
		if tail.y > 0.0:
			var at := Vector2(tail.x, bounds.end.y)
			var lip := h*0.172 + expand*1.26
			var point := at + Vector2(tilt*tail.y/(h*0.18), tail.y+expand*1.42)
			var flap := PackedVector2Array([at+Vector2(-lip,-h*0.12), at+Vector2(lip,-h*0.12), point])
			draw_colored_polygon(flap, color)
			draw_polyline(flap, color, 1.15, true)
	var center := bounds.position + Vector2(0.5 if title.is_empty() else 0.54, 0.5)*h
	draw_circle(center, h*0.377, paper.lerp(accent, 0.17), true, -1, true)
	if not title.is_empty():
		var baseline := bounds.position + Vector2(h, h*0.5 + pixels*0.355)
		draw_string(Fonts.bold(), baseline.round(), title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, INK)
		if not timer.is_empty():
			var chip := Rect2(bounds.end.x-timer_width-0.14*h, center.y-0.326*h, timer_width, 0.652*h)
			capsule(chip, paper.lerp(accent, 0.15))
			var offset := chip.position + Vector2(0.0, chip.size.y*0.5 + pixels*0.35)
			draw_string(Fonts.code(), offset.round(), timer, HORIZONTAL_ALIGNMENT_CENTER, chip.size.x, pixels, INK)
	var age := clock-since
	var pop := 1.0 - 0.30*exp(-11.0*age)*cos(23.0*age)
	var turn := -2.8*age if cue == "retry" else 0.24*sin(19.0*age)*exp(-8.0*age)
	if cue == "write":
		turn = 0.17*sin(9.0*age)
	draw_set_transform(center, turn, Vector2.ONE*pop*h/56.0)
	draw_icon()
	pass


func stroke(a: Vector2, b: Vector2, color: Color, weight: float = 3.6) -> void:
	draw_line(a, b, color, weight, true)
	draw_circle(a, weight*0.5, color, true, -1, true)
	draw_circle(b, weight*0.5, color, true, -1, true)
	pass


func draw_icon() -> void:
	var beat := sin(5.5*clock)
	match cue:
		"hello":
			draw_circle(Vector2(0, 6), 8.5, CORAL, true, -1, true)
			for i in 3:
				draw_circle(Vector2((i-1)*10, -6 if i != 1 else -11), 4.1, CORAL, true, -1, true)
		"progress":
			for i in 3:
				stroke(Vector2(9*(i-1), 10), Vector2(9*(i-1), 3-7*i), MINT, 6)
		"queued", "deliver":
			draw_rect(Rect2(-15, -10, 30, 21), accent)
			stroke(Vector2(-12, -7), Vector2(0, 2), WHITE, 3)
			stroke(Vector2(12, -7), Vector2(0, 2), WHITE, 3)
			if cue == "queued":
				draw_circle(Vector2(11, -10), 6, WHITE, true, -1, true)
				draw_circle(Vector2(11, -10), 4, GOLD, true, -1, true)
		"think":
			for i in 3:
				var rise := sin(6.0*clock - 1.3*i)
				draw_circle(Vector2((i-1)*11, 4*rise), 4.3, BLUE, true, -1, true)
		"wait":
			for dir: int in [-1, 1]:
				var base := Vector2(10, 13*dir)
				var corner := Vector2(-10, 13*dir)
				stroke(corner, base, BLUE, 4.6)
				stroke(corner, Vector2.ZERO, BLUE)
				stroke(base, Vector2.ZERO, BLUE)
			draw_circle(Vector2(0, 8*beat), 3.8, GOLD, true, -1, true)
		"reply":
			for i in 5:
				var h := 1.3 + (3.0-absf(2-i))*speech*(3.6+1.0*sin(12.0*clock-i))
				stroke(Vector2(6*(i-2), -h), Vector2(6*(i-2), h), MINT)
		"search":
			var origin := Vector2(-3.5+beat, -3.5)
			stroke(origin, origin+Vector2(16, 16), INK, 6)
			draw_circle(origin, 11.0, BLUE, true, -1, true)
			draw_circle(origin, 6.8, WHITE, true, -1, true)
		"read", "photo":
			draw_rect(Rect2(-11, -14, 22, 28), BLUE)
			if cue == "photo":
				draw_circle(Vector2(3, -6), 4, GOLD, true, -1, true)
				draw_colored_polygon(PackedVector2Array([Vector2(-9, 10), Vector2(-2, -1), Vector2(9, 10)]), WHITE)
			else:
				for i in 3:
					var shade := GOLD if floori(clock*3.0)%3 == i else WHITE
					stroke(Vector2(-6, 7*(i-1)), Vector2(6 if i < 2 else 0, 7*(i-1)), shade, 2.8)
		"web":
			draw_circle(Vector2.ZERO, 14, BLUE, false, 3, true)
			stroke(Vector2(-13, 0), Vector2(13, 0), BLUE, 2.8)
			var meridian := PackedVector2Array()
			for i in 25:
				meridian.append(Vector2.from_angle(TAU*i/24.0)*Vector2(6, 14))
			draw_polyline(meridian, BLUE, 2.5, true)
		"write":
			stroke(Vector2(-8, 8), Vector2(10, -10), INK, 11.0)
			stroke(Vector2(-8, 8), Vector2(10, -10), GOLD, 6.5)
			stroke(Vector2(-9, 9), Vector2(-13, 13), INK, 4.0)
		"erase":
			draw_rect(Rect2(-10, -5, 20, 19), CORAL)
			stroke(Vector2(-12, -9), Vector2(12, -9), CORAL)
			stroke(Vector2(-4, -13), Vector2(4, -13), CORAL)
			for x in [-4, 4]:
				stroke(Vector2(x, -1), Vector2(x, 9), WHITE, 2.6)
		"parallel":
			for dir: int in [-1, 1]:
				var color := BLUE if dir < 0 else MINT
				stroke(Vector2(-11, 7*dir), Vector2(11, 7*dir), color, 4.6)
				draw_circle(Vector2(8*dir, 7*dir), 6, color, true, -1, true)
		"tool":
			stroke(Vector2(-10, 10), Vector2(4, -4), BLUE, 8.0)
			draw_circle(Vector2(-10, 10), 1.8, WHITE, true, -1, true)
			draw_arc(Vector2(6, -6), 7, -0.04, 1.51*PI, 18, BLUE, 5.0, true)
		"command":
			draw_rect(Rect2(-16, -12, 32, 24), Color("295274"))
			stroke(Vector2(-10, -5), Vector2(-5, 0), WHITE, 2.8)
			stroke(Vector2(-10, 5), Vector2(-5, 0), WHITE, 2.8)
			stroke(Vector2(0, 5), Vector2(9, 5), Color(GOLD, 0.61 + 0.39*beat), 2.8)
		"retry":
			draw_arc(Vector2.ZERO, 11.5, 0.24, 4.9, 30, BLUE, 4, true)
			stroke(Vector2(-3, -16), Vector2(4, -11), BLUE)
			stroke(Vector2(-2, -5), Vector2(4, -11), BLUE)
		"oops", "error", "stop":
			draw_circle(Vector2.ZERO, 15, CORAL if cue != "stop" else INK, true, -1, true)
			if cue == "stop":
				draw_rect(Rect2(-6, -6, 12, 12), WHITE)
			else:
				stroke(Vector2(0, -8), Vector2(0, 1), WHITE, 4.5)
				draw_circle(Vector2(0, 7), 2.3, WHITE, true, -1, true)
		_:
			draw_circle(Vector2.ZERO, 15, MINT, true, -1, true)
			var t := clock - since
			var joint := Vector2(-2, 6)
			stroke(Vector2(-8, 0), Vector2(-8, 0).lerp(joint, smoothstep(0.0,0.10,t)), WHITE, 4)
			if t > 0.10:
				stroke(joint, joint.lerp(Vector2(8, -6), smoothstep(0.10,0.24,t)), WHITE, 4)
	pass
