extends Control

## Isolated animation player. Simulated calls go only to this preview's cat.
const Mood = Cat3D.Mood
const SIZES := [Vector2i(240, 200), Vector2i(400, 320), Vector2i(640, 510)]
const SPEEDS := [0.25, 0.5, 1.0, 2.0]
const TOOLS := ["Read", "Glob", "Grep", "Write", "Edit", "Bash", "WebSearch", "WebFetch", "ReadImage", "Audio"]
const RAPID := ["Read", "Glob", "Grep", "Edit", "Bash", "Read"]
const DURATIONS := [3, 2, 6, 9, 5, 2]
const Beat := Cat3D.Actor.Stories.Beat
const STORIES := {"Break": Beat.BREAK, "Note": Beat.NOTE, "Firefly": Beat.FIREFLY, "Butterfly": Beat.BUTTERFLY, "Fish": Beat.FISH}
const IDLE := {"Tail watch": 21.0, "Bell": 39.9, "Mouse play": 25.35, "Knead": 12.8, "Wash": 30.9, "Stretch": 48.8, "Yawn": 67.8, "Sleep": 176.0}
const ENDINGS := ["Quick", "Long", "Relief", "Proud"]
const STEP := 1.0 / 60.0
var view := SubViewport.new()
var output := TextureRect.new()
var backdrop := ColorRect.new()
var choice := OptionButton.new()
var speed := OptionButton.new()
var sizes := OptionButton.new()
var background := OptionButton.new()
var timeline := HSlider.new()
var status := Label.new()
var plot := Control.new()
var samples := PackedFloat32Array()
var metrics := Label.new()
var pose_ms := 0.0
var cpu_us := 0
var head_pixel_step := 0.0
var play := Button.new()
var cat: Cat3D
var frame := 0
var accumulated := 0.0
var scenario := ""


func _ready() -> void:
	var locale := LocaleData.parse_json_file(I18nHelper.LOCALE_PATHS[I18n.ZH].locale_path)
	TranslationServer.add_translation(I18n.create_translation(locale))
	TranslationServer.set_locale(locale.locale)
	var canvas := ColorRect.new()
	canvas.color = Color("181b23")
	add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = 780
	layout.add_theme_constant_override("separation", Margin.ma_4)
	center.add_child(layout)
	var heading := Label.new()
	heading.text = "CAT 3D    /    动画预览"
	heading.add_theme_font_override("font", Fonts.bold())
	heading.add_theme_font_size_override("font_size", 22)
	layout.add_child(heading)
	var controls := HFlowContainer.new()
	layout.add_child(controls)
	for item in Mood.keys() + TOOLS + STORIES.keys() + ["Overtime", "Interrupt"] + IDLE.keys() + ENDINGS + ["Workday", "Review", "Fast retry", "Parallel", "Stream", "Rapid", "Stress", "Retry", "Repeated failure", "Cover", "Wake", "Insight", "Long wait"]:
		choice.add_item(item)
	for value in SPEEDS:
		speed.add_item(str(value) + "x")
	for value in SIZES:
		sizes.add_item("%d x %d" % [value.x, value.y])
	for item in ["深色", "浅色", "棋盘格"]:
		background.add_item(item)
	speed.select(2)
	sizes.select(2)
	background.get_popup().add_theme_font_override("font", Fonts.medium())
	choice.select(1)
	for control in [choice, speed, sizes, background, play]:
		controls.add_child(control)
		control.add_theme_font_override("font", Fonts.medium())
	play.toggle_mode = true
	play.text = "暂停"
	play.toggled.connect(func(paused: bool) -> void: play.text = "播放" if paused else "暂停")
	add_button(controls, "重播", replay)
	add_button(controls, "逐帧", single_step)
	add_button(controls, "保存 PNG", save_frame)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.transparent_bg = true
	view.size = SIZES[sizes.selected]
	add_child(view)
	view.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.draw.connect(draw_grid)
	output.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	output.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	output.custom_minimum_size.y = 510
	output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	output.texture = view.get_texture()
	layout.add_child(output)
	layout.add_child(timeline)
	layout.add_child(status)
	metrics.add_theme_font_override("font", Fonts.medium())
	metrics.add_theme_font_size_override("font_size", 14)
	metrics.modulate = Color("a7cfe3")
	layout.add_child(metrics)
	plot.custom_minimum_size.y = 24
	plot.draw.connect(draw_motion)
	layout.add_child(plot)
	timeline.min_value = 1
	timeline.step = 1
	timeline.value_changed.connect(seek)
	choice.item_selected.connect(func(_index: int) -> void: restart())
	sizes.item_selected.connect(func(index: int) -> void:
		view.size = SIZES[index]
		restart())
	background.item_selected.connect(change_background)
	change_background(0)
	restart()
	if "--capture-cat" in OS.get_cmdline_user_args():
		capture_frames.call_deferred()
	elif "--check-cat" in OS.get_cmdline_user_args():
		check_frames.call_deferred()
	pass


func add_button(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.add_theme_font_override("font", Fonts.medium())
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
	pass


func change_background(index: int) -> void:
	backdrop.color = Color("131519") if index == 0 else Color("e7e7ed")
	backdrop.queue_redraw()
	pass


func draw_grid() -> void:
	if background.selected == 2:
		for y in range(0, view.size.y, 16):
			for x in range(0, view.size.x, 16):
				if (x + y) % 32 == 0:
					backdrop.draw_rect(Rect2(x, y, 16, 16), Color("bcbcc4"))
	pass


func replay() -> void:
	play.button_pressed = false
	restart()
	pass


func draw_motion() -> void:
	var points := PackedVector2Array()
	for i in samples.size():
		points.append(Vector2(plot.size.x * i / 119.0, 23 - minf(22, samples[i] * 3)))
	if points.size() > 1:
		plot.draw_polyline(points, metrics.modulate, 1.5, true)
	pass


func restart() -> void:
	samples.clear()
	plot.queue_redraw()
	if is_instance_valid(cat):
		cat.free()
	cat = Cat3D.new()
	view.add_child(cat)
	cat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cat.actor.random.seed = 42
	cat.actor.story.rng.seed = 42
	cat.actor.story.due = INF
	cat.set_visual_visible(true, false)
	cat.layout_stage()
	cat.set_process(false)
	scenario = choice.get_item_text(choice.selected)
	frame = 0
	accumulated = 0.0
	# Clamp the old playhead silently before lowering the range, or Range emits
	# value_changed and seeks into the newly selected shot during restart.
	timeline.set_value_no_signal(0)
	timeline.max_value = 1050 if scenario == "Workday" else (2400 if scenario in ["THINK", "Long wait"] else 360)
	pose_ms = 0.0
	head_pixel_step = 0.0
	if scenario in TOOLS or scenario == "Long wait":
		cat.on_tool_execution_start(1, "preview", "Read" if scenario == "Long wait" else scenario, {})
	elif STORIES.has(scenario) or scenario == "Interrupt":
		cat.actor.story.start(STORIES.get(scenario, Beat.FIREFLY))
	elif scenario == "Overtime":
		cat.task_started = -65.0
		cat.react(Mood.CELEBRATE)
	elif IDLE.has(scenario):
		cat.age = IDLE[scenario]
	elif scenario in ENDINGS:
		cat.task_started = -20.0 if scenario == "Long" else (-1.0 if scenario == "Quick" else -6.0)
		cat.failures = 1 if scenario == "Relief" else 0
		cat.successes = 5 if scenario == "Proud" else 1
		cat.react(Mood.CELEBRATE)
	elif scenario == "Cover":
		cat.actor.failure_streak = 2
		cat.react(Mood.STARTLED)
	elif scenario == "Wake":
		cat.age = 181.0
	elif scenario == "Insight":
		cat.react(Mood.THINK)
	elif Mood.has(scenario):
		cat.task_started = -6.0
		cat.react(Mood[scenario])
	advance_frame()
	pass


func _process(delta: float) -> void:
	var draws := cat.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
	var triangles := cat.stage.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	metrics.text = "目标 %d Hz    间隔 %.1f ms    头部 Δ %.2f px    CPU %d μs    绘制 %d    图元 %d    %d × %d" % [
		cat.target_rate, pose_ms, head_pixel_step, cpu_us, draws, triangles, cat.stage.size.x, cat.stage.size.y]
	if play.button_pressed:
		return
	accumulated += minf(delta, 0.12) * SPEEDS[speed.selected]
	while accumulated >= STEP:
		accumulated -= STEP
		if frame >= timeline.max_value:
			restart()
		else:
			advance_frame()
	pass


func single_step() -> void:
	play.button_pressed = true
	if frame >= timeline.max_value:
		restart()
	else:
		advance_frame()
	pass


func seek(value: float) -> void:
	play.button_pressed = true
	if value < frame:
		restart()
	while frame < int(value):
		advance_frame()
	pass


## One uninterrupted timeline exercises transitions the isolated poses cannot show.
func advance_workday() -> void:
	match frame:
		0: cat.on_agent_start(1)
		372: cat.on_tool_execution_start(1, "find", "Grep", {})
		567: cat.on_tool_execution_end(1, "find", "", AgentToolResult.ok(""))
		608: cat.on_tool_execution_start(1, "check", "Bash", {})
		650: cat.on_tool_execution_end(1, "check", "", AgentToolResult.error("preview"))
		675: cat.on_tool_execution_start(1, "retry", "Bash", {})
		739: cat.on_tool_execution_end(1, "retry", "", AgentToolResult.ok(""))
		930: cat.on_agent_end(1, "")
	if (frame >= 777 and frame < 902 and frame % 5 == 0) or (frame >= 812 and frame < 873 and frame % 3 == 0):
		cat.on_message_update(1, "preview", OpenAiClient.STREAM_KIND_CONTENT)
	pass


func advance_frame() -> void:
	if scenario == "Workday":
		advance_workday()
	elif scenario == "Interrupt" and frame == 137:
		cat.on_tool_execution_start(1, "new", "Edit", {})
	elif scenario == "Review":
		match frame:
			0: cat.on_tool_execution_start(1, "doc", "Read", {})
			132: cat.on_tool_execution_end(1, "doc", "", AgentToolResult.ok(""))
			140: cat.on_tool_execution_start(1, "patch", "Edit", {})
			252: cat.on_tool_execution_end(1, "patch", "", AgentToolResult.ok(""))
			291: cat.on_agent_end(1, "")
	elif scenario == "Fast retry":
		if frame in [0, 42]:
			cat.on_tool_execution_start(1, str(frame), "Bash", {})
		elif frame == 30:
			cat.on_tool_execution_end(1, "0", "", AgentToolResult.error("preview"))
		elif frame == 60:
			cat.on_tool_execution_end(1, "42", "", AgentToolResult.ok(""))
	elif scenario == "Parallel":
		if frame in [0, 12, 24]:
			cat.on_tool_execution_start(1, str(frame), RAPID[floori(frame / 12.0)], {})
		elif frame in [81, 120, 335]:
			cat.on_tool_execution_end(1, {81: "24", 120: "12", 335: "0"}[frame], "", AgentToolResult.ok(""))
	elif scenario == "Stream":
		if (frame < 90 and frame % 4 == 0) or (frame >= 150 and frame % 10 == 0):
			cat.on_message_update(1, "preview", OpenAiClient.STREAM_KIND_CONTENT)
	elif scenario == "Stress":
		var slot := floori(frame / 6.0)
		var call := str(slot)
		if frame % 6 == 0:
			cat.on_tool_execution_start(1, call, RAPID[slot % RAPID.size()], {})
		elif frame % 6 == 3:
			cat.on_tool_execution_end(1, call, "", AgentToolResult.ok(""))
	elif scenario == "Rapid":
		var start := 0
		for i in RAPID.size():
			if frame == start:
				cat.on_tool_execution_start(1, str(i), RAPID[i], {})
			start += DURATIONS[i] * 2
			if frame == start:
				cat.on_tool_execution_end(1, str(i), RAPID[i], AgentToolResult.ok(""))
	elif scenario in ["Retry", "Repeated failure"]:
		if frame in [0, 120]:
			cat.on_tool_execution_start(1, "tool", "Bash", {})
		elif frame in [36, 156]:
			var failed := frame == 36 or scenario == "Repeated failure"
			cat.on_tool_execution_end(1, "tool", "Bash", AgentToolResult.error("preview") if failed else AgentToolResult.ok(""))
	elif (scenario == "Wake" and frame == 60) or (scenario == "Insight" and frame == 200):
		cat.react(Mood.TYPE)
	var previous := cat.last_pose_time
	var before := cat.camera.unproject_position(cat.actor.head.global_position)
	var started := Time.get_ticks_usec()
	cat._process(STEP)
	if cat.last_pose_time > previous:
		cpu_us = Time.get_ticks_usec() - started
		pose_ms = (cat.last_pose_time - previous) * 1000.0
		var after := cat.camera.unproject_position(cat.actor.head.global_position)
		head_pixel_step = before.distance_to(after) / Cat3D.RENDER_SUPERSAMPLING
		samples.append(head_pixel_step)
		if samples.size() > 120:
			samples.remove_at(0)
		plot.queue_redraw()
	frame += 1
	timeline.set_value_no_signal(frame)
	status.text = "%s    %.2f s    #%d" % [scenario, frame * STEP, frame]
	pass


func save_frame() -> void:
	play.button_pressed = true
	await RenderingServer.frame_post_draw
	var folder := Workspace.get_workspace_data_dir("cat_preview")
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join("%s_%d_%d.png" % [scenario, frame, Time.get_ticks_usec()])
	var error := view.get_texture().get_image().save_png(path)
	status.text = path if error == OK else error_string(error)
	pass


## -- --capture-cat writes fixed-seed, fixed-frame references for side-by-side review.
func capture_frames() -> void:
	play.button_pressed = true
	var folder := Workspace.get_workspace_data_dir("cat_preview").path_join(str(Time.get_ticks_usec()))
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		gdf.shutdown(1)
		return
	var shots := {"Grep": 118, "Proud": 68, "THINK": 360, "Fast retry": 78, "Parallel": 60, "Bell": 66, "Tail watch": 62, "Cover": 28, "Sleep": 288, "Long wait": 340}
	for resolution in SIZES:
		view.size = resolution
		for index in choice.item_count:
			if not shots.has(choice.get_item_text(index)):
				continue
			choice.select(index)
			restart()
			seek(shots[scenario])
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var file := "%s_%d_%d.png" % [scenario, resolution.x, frame]
			if view.get_texture().get_image().save_png(folder.path_join(file)) != OK:
				gdf.shutdown(1)
				return
	print("CAT CAPTURE ", folder)
	gdf.shutdown()
	pass


## Run with a GPU and -- --check-cat. Texture readback stays out of normal playback.
func check_frames() -> void:
	play.button_pressed = true
	var errors := 0
	var count := 0
	var cases := {"Break": 300, "Note": 270, "Firefly": 282, "Butterfly": 282, "Fish": 270, "Interrupt": 240, "Overtime": 120, "Workday": 1050, "Review": 360, "Tail watch": 144, "Bell": 144, "Mouse play": 192, "Fast retry": 144, "Parallel": 360, "Stream": 240, "Stress": 300, "ReadImage": 60, "Audio": 60, "Insight": 240, "Retry": 240, "Rapid": 120, "Grep": 180, "Read": 300, "THINK": 390, "Cover": 60, "Proud": 120, "Wake": 120}
	for resolution in SIZES:
		view.size = resolution
		for i in choice.item_count:
			if not cases.has(choice.get_item_text(i)):
				continue
			choice.select(i)
			restart()
			for j in cases[scenario]:
				if j > 0:
					advance_frame()
				if frame != j + 1:
					print("CAT CHECK unexpected playhead ", scenario, " ", frame)
					errors += 1
					break
				if j > 0 and (not is_finite(head_pixel_step) or head_pixel_step > cat.screen.size.x * 0.035):
					print("CAT CHECK motion ", scenario, " ", frame, " ", head_pixel_step)
					errors += 1
				if scenario in ["Stress", "Rapid"] and not cat.active_tools.is_empty() and cat.bubble.mood == Mood.NOD:
					errors += 1
				if scenario == "Fast retry" and j in [36, 54, 78] and cat.bubble.mood != {36: Mood.STARTLED, 54: Mood.WAIT, 78: Mood.NOD}[j]:
					print("CAT CHECK retry ", frame, " ", cat.bubble.mood)
					errors += 1
				if j % 12 != 0:
					continue
				await RenderingServer.frame_post_draw
				var image := cat.stage.get_texture().get_image()
				var bounds := Rect2i(Vector2i.ZERO, image.get_size()).grow(-1)
				var area := image.get_used_rect()
				var clipped := not area.has_area() or not bounds.encloses(area)
				var occluded := false
				if cat.bubble.visible and not cat.bubble.sleeping:
					var panel := cat.bubble.panel_rect.grow(cat.screen.size.x * 0.024)
					for eye in cat.actor.eyes:
						var pixel := cat.camera.unproject_position(eye.global_position) / Cat3D.RENDER_SUPERSAMPLING
						occluded = occluded or panel.has_point(pixel)
				if clipped or occluded or not Rect2(Vector2.ZERO, cat.bubble.size).encloses(cat.bubble.panel_rect):
					print("CAT CHECK failed ", resolution, " ", scenario, " ", frame, " ", area, " ", cat.bubble.panel_rect)
					errors += 1
				count += 1
	print("CAT CHECK frames=", count, " errors=", errors)
	gdf.shutdown(1 if errors else 0)
	pass
