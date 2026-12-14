extends Control

## A single speech sticker travels with the dog. Keep type at canvas
## resolution and leave the 3D silhouette and its ink pass untouched.
const Director := preload("ShibaDirector.gd")
const Action := Director.Action
const Work := Director.Work
const TOOLS := {
	Work.READ: "read", Work.PHOTO: "photo", Work.SEARCH: "search", Work.WEB: "web",
	Work.WRITE: "write", Work.ERASE: "erase", Work.COMMAND: "command", Work.TOOL: "tool",
}
const INK := Color("51251d")
const PAPER := Color("fff6dd")
const WHITE := Color("fffdf4")
const CORAL := Color("ed6048")
const BLUE := Color("3885bf")
const MINT := Color("128567")
const GOLD := Color("ffb731")

var cue := ""
var detail := ""
var clock := 0.0
var since := 0.0
var panel := StyleBoxFlat.new()
var bounds := Rect2()
var anchor := Vector2(0.45, 0.42)
var counts := Vector2i.ZERO
var below := false
var speech := 0.0


func present(d: Director, time: float, face: Vector2, report: bool) -> void:
	var next := describe(d, report)
	counts = Vector2i(d.turns, d.calls)
	speech = d.motion.frame.speech
	anchor = anchor.lerp(face, 1.0 - exp(-9.0*(time-clock)))
	# A new turn often produces another tool almost immediately. Keep
	# the result legible through the short gap without delaying the tool.
	if next == "think" and cue in ["ok", "oops", "fixed"] and d.motion.age < 0.27:
		next = cue
	else:
		# A jumping dog needs the space above its ears. A roll needs
		# clearance along the floor, even when another run starts mid-roll.
		below = d.motion.action == Action.JUMP
	if next != cue:
		since = time
		cue = next
	visible = not cue.is_empty()
	clock = time
	if visible:
		queue_redraw()
	pass


## Keep a retry distinct from a normal tool and a normal tool success
## distinct from the end of the whole run. Never display arguments or output.
func describe(d: Director, report: bool) -> String:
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
	if report and size.x >= 224.0 and (d.focus == null or not d.focus.retry):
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
		return TOOLS[d.focus.work]
	if action == Action.NOD:
		return "ok"
	if action == Action.SPEAK:
		return "reply"
	if d.time < Director.GREETING_SECONDS:
		return "hello"
	if action == Action.THINK:
		return "think"
	if action == Action.WAIT or (action == Action.SIT and d.stream != Action.SIT and d.quiet < Director.CHASE_AFTER):
		return "wait"
	return ""


func caption() -> String:
	var label := "files" if cue == "deliver" and not detail.is_empty() else cue
	var key := "agent.visuals.shiba." + label
	var title := I18n.t(key)
	if title == key:
		return ""
	if label in ["queued", "parallel", "files"]:
		return title % int(detail)
	if cue == "progress":
		return title % [counts.x, counts.y]
	if not detail.is_empty():
		return title + "  " + detail
	return title


func _draw() -> void:
	if cue.is_empty():
		return
	var edge := size.x
	var compact := edge < 224.0
	var unit := maxf(0.19, edge/576.0)
	var title := "" if compact else caption()
	var font := Fonts.bold()
	var pixels := maxi(Typography.LABEL_SMALL, roundi(Typography.TITLE_LARGE*unit))
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels).x
	var height := (72.0 if compact else float(ControlSize.XL))*unit
	# The wider progress readout spans both ears when the dog looks up.
	# Keep the same font and give it a shallower, tailless outline.
	if cue == "progress":
		height = maxf(ControlSize.MD*unit, pixels + 13.0*unit)
	var span := height + (width + 18.0*unit if not title.is_empty() else 0.0)
	var slide := 4.0*exp(-13.0*(clock-since))*cos(17.0*(clock-since))
	var line := maxf(1.0, ControlSize.BORDER_LG*unit)
	var room := get_parent_control().position - Vector2.ONE*(line+maxf(2.0, 6.0*unit))
	var x := maxf(-room.x, edge*(0.14 + 0.78*(anchor.x-0.45)) - span*0.5)
	var y := maxf(-room.y, edge*(-0.04 + clampf(anchor.y-0.43, 0.0, 0.16)*0.22) - unit*slide)
	if compact:
		x = maxf(-room.x, minf(x, edge*0.025))
		y = maxf(-room.y, -height*0.78)
	elif below:
		x = edge*0.5 - span*0.5
		y = minf(edge*0.916 + unit*slide, edge + room.y - height)
	bounds = Rect2(Vector2(x, y).round(), Vector2(span, height).round())
	var tip := bounds.position + Vector2(span*0.58, height)
	for i in 3:
		var color := WHITE if i == 0 else (INK if i == 1 else PAPER)
		var offset := (1.0-i)*line
		var rect := bounds.grow(offset)
		panel.bg_color = color
		panel.set_corner_radius_all(roundi(rect.size.y*0.50))
		panel.anti_aliasing = true
		draw_style_box(panel, rect)
		if not compact and not below and cue != "progress":
			var tail := PackedVector2Array([
				tip + Vector2(-12*unit-1.3*offset, -8*unit),
				tip + Vector2(8*unit+offset, -8*unit),
				tip + Vector2(12*unit+offset, 11*unit+1.45*offset)
			])
			draw_colored_polygon(tail, color)
			draw_polyline(tail, color, 1.5, true)
	if not title.is_empty():
		var baseline := bounds.position + Vector2(height, height*0.5 + pixels*0.355)
		draw_string(font, baseline.round(), title, HORIZONTAL_ALIGNMENT_LEFT, -1, pixels, INK)
	var center := bounds.position + Vector2(height*0.5 + (3.0*unit if not title.is_empty() else 0.0), height*0.5)
	draw_set_transform(center, 0.0, Vector2.ONE*height/52.0)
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
		"hello", "progress":
			draw_circle(Vector2(0, 6), 8.5, CORAL, true, -1, true)
			for i in 3:
				draw_circle(Vector2((i-1)*10, -6 if i != 1 else -11), 4.1, CORAL, true, -1, true)
		"queued", "deliver":
			draw_rect(Rect2(-15, -10, 30, 21), CORAL)
			stroke(Vector2(-12, -7), Vector2(0, 2), WHITE, 3)
			stroke(Vector2(12, -7), Vector2(0, 2), WHITE, 3)
		"think", "wait":
			for i in 3:
				var rise := sin(6.0*clock - 1.3*i)
				draw_circle(Vector2((i-1)*11, 4*rise), 4.3, BLUE, true, -1, true)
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
					stroke(Vector2(-6, 7*(i-1)), Vector2(6 if i < 2 else 0, 7*(i-1)), WHITE, 2.8)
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
		"command", "tool", "parallel":
			draw_rect(Rect2(-16, -12, 32, 24), Color("295274"))
			stroke(Vector2(-10, -5), Vector2(-5, 0), WHITE, 2.8)
			stroke(Vector2(-10, 5), Vector2(-5, 0), WHITE, 2.8)
			stroke(Vector2(0, 5), Vector2(9, 5), GOLD, 2.8)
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
			stroke(Vector2(-8, 0), Vector2(-2, 6), WHITE, 4)
			stroke(Vector2(-2, 6), Vector2(8, -6), WHITE, 4)
	pass
