extends RefCounted

const Emotion := Shiba3D.Motion.Emotion
const Idle := Shiba3D.Idle
const Gesture := Idle.Gesture

## GPU-only regression capture. The outer viewport includes the same TextureRect and
## supersampling pass used in the chat overlay, irrespective of desktop DPI and window size.
const SHOTS := {
	"smug": Vector3(-0.59, 0.42, 1.0),
	"neutral": Vector3(-0.59, 0.42, 0.0),
	"front": Vector3(-0.23, 0.42, 0.0),
	"side": Vector3(-PI/2, 0.42, 1.0),
	"back": Vector3(PI, 0.42, 0.0),
	"other": Vector3(0.82, 1.16, 1.0),
	"blink": Vector3(-0.59, 2.60, 0.0),
	"half": Vector3(-0.59, 1.20, 0.5),
	"turn": Vector3(-2.36, 1.15, 0.0),
	"rest": Vector3(-0.59, 4.80, 0.0),
	"listen": Vector3(-0.59, 6.90, 0.0),
	"grin": Vector3(-0.59, 8.75, 1.0),
}


static func run(parent: Node, dog: Shiba3D, folder: String) -> bool:
	var viewport := SubViewport.new()
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size = Vector2i(1024, Shiba3D.DISPLAY_EDGE + 2 * Margin.ma_4)
	parent.add_child(viewport)
	var args := OS.get_cmdline_user_args()
	dog.preview = "--life" in args or "--edges" in args or "--pair" in args or "--interface" in args or "--shiba-member" in args
	viewport.add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dog.set_visual_visible(true, false)
	dog.set_process(false)
	dog.actor.idle.reset(421)
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Cannot create Shiba capture directory")
		return false
	if "--interface" in args:
		return await capture_interface(viewport, dog, folder)
	if "--pair" in args:
		return await capture_pair(viewport, dog, folder)
	if "--edges" in args:
		return await capture_edges(viewport, dog, folder)
	if "--motions" in args:
		return await preload("ShibaMotionCapture.gd").run(viewport, dog, folder)
	if "--expressions" in args:
		return await capture_expressions(viewport, dog, folder)
	if "--idle" in args:
		return await capture_idle(viewport, dog, folder)
	if "--companion" in args:
		return await capture_companion(viewport, dog, folder)
	if "--life" in args:
		return await capture_life(viewport, dog, folder)
	for key: String in SHOTS:
		var pose: Vector3 = SHOTS[key]
		var idle := dog.actor.idle
		idle.reset(421)
		match key:
			"blink":
				idle.blink_at = -0.08
			"rest":
				idle.play(Gesture.PANT)
				idle.clock = 0.59
			"listen":
				idle.play(Gesture.LISTEN)
				idle.clock = 0.78
		dog.actor.rotation.y = pose.x
		dog.actor.pose(pose.y, pose.z)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame := viewport.get_texture().get_image()
		var shot := frame.get_region(Rect2i(dog.screen.get_rect()))
		if shot.is_empty() or shot.get_used_rect().size.y < shot.get_height()/2:
			push_error("Empty Shiba capture " + key)
			return false
		if shot.save_png(folder.path_join(key + ".png")) != OK:
			push_error("Cannot save Shiba capture " + key)
			return false
	print("SHIBA_CAPTURE_OK ", SHOTS.size())
	if "--sweep-shiba" in args:
		if not await shadow_passes(viewport, dog):
			return false
		return await sweep(viewport, dog, folder)
	return true


static func capture_interface(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	const Tour := preload("ShibaInterfaceTour.gd")
	var tour := Tour.new()
	var seen := {}
	await RenderingServer.frame_post_draw
	for tick in roundi(30*Tour.DURATION):
		tour.advance(dog, 1.0/30.0)
		if dog.desk.weight > 0.95:
			seen[Shiba3D.Desk.Place.keys()[dog.desk.place]] = true
		if dog.bubble.grip > 0.95:
			seen["HOLD"] = true
		if dog.companion.reply == Shiba3D.Companion.Reply.NUZZLE:
			seen["STROKE"] = true
		if dog.hunt.phase != Shiba3D.Hunt.Phase.NONE:
			seen[Shiba3D.Hunt.Phase.keys()[dog.hunt.phase]] = true
		if tick % 9 != 0:
			continue
		await RenderingServer.frame_post_draw
		var shot := viewport.get_texture().get_image()
		var name := "interface_%03d.png" % tick
		if not shot.get_used_rect().has_area() or shot.save_png(folder.path_join(name)) != OK:
			push_error("Invalid Shiba capture " + name)
			return false
	tour.stop(dog)
	print("SHIBA_INTERFACE seen=", seen.keys())
	return seen.has_all(["RIM", "HOLD", "STROKE", "LOST", "CORNER", "STALK", "POUNCE"])


static func capture_pair(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	const Tour := preload("ShibaPairTour.gd")
	var count := 0
	for game: Tour.Act in Tour.Pair.GAMES:
		var tour := Tour.new()
		tour.start(dog, game)
		var visit := dog.pair
		if visit == null:
			return false
		var seen: Array[int] = []
		await RenderingServer.frame_post_draw
		for tick in 360:
			var done := tour.advance(dog, 1.0/30.0)
			var phase := "solo"
			if dog.pair != null:
				if dog.pair != visit or dog.screen.get_rect().intersects(visit.partner.get_rect()):
					push_error("Shiba pair overlapped or restarted at tick %d" % tick)
					return false
				if seen.is_empty() or seen.back() != visit.act:
					seen.append(visit.act)
				phase = Tour.Act.keys()[visit.act].to_lower()
			if done:
				break
			if tick % 6 != 0:
				continue
			await RenderingServer.frame_post_draw
			var shot := viewport.get_texture().get_image()
			var name := "pair_%d_%03d_%s.png" % [game, tick, phase]
			var area := shot.get_used_rect()
			if not area.has_area() or area.position.y == 0 or area.end.y == viewport.size.y:
				push_error("Unexpected silhouette in %s at %s" % [name, area])
				return false
			if shot.save_png(folder.path_join(name)) != OK:
				return false
			count += 1
		if dog.pair != null or seen != [Tour.Act.ARRIVE, game, Tour.Act.LEAVE]:
			push_error("Unexpected Shiba visit sequence %s" % [seen])
			return false
		tour.stop(dog)
	print("SHIBA_VISITS poses=", count, " visits=", Tour.Pair.GAMES.size())
	return true


## Contact intentionally crosses one boundary. A clipped tail elsewhere,
## a stray shadow or a detached pair of paws should fail the capture.
static func capture_edges(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	const Tour := preload("ShibaEdgeTour.gd")
	const FRAMES := {
		10: "side_ear", 19: "side_eye", 32: "side_grip", 61: "side_return", 74: "side_leap",
		122: "top_paws", 142: "top_watch", 151: "top_slip", 164: "top_recover",
		224: "climb_paws", 238: "climb_eyes", 249: "climb_pull", 258: "climb_brace",
		278: "landing", 288: "shake", 350: "corner", 402: "sleep", 437: "peek", 486: "work",
	}
	var tour := Tour.new()
	await RenderingServer.frame_post_draw
	for tick in roundi(30*Tour.DURATION):
		tour.advance(dog, 1.0/30)
		if not FRAMES.has(tick):
			continue
		await RenderingServer.frame_post_draw
		var shot := viewport.get_texture().get_image()
		var area := shot.get_used_rect()
		var name := "edge_%03d_%s.png" % [tick, FRAMES[tick]]
		var borders := [area.position.x == 0, area.position.y == 0, area.end.x == viewport.size.x, area.end.y == viewport.size.y]
		var expected := [false, tick >= 122 and tick <= 164, tick <= 61, tick >= 224 and tick <= 258]
		if tick == 74:
			# During takeoff the rump may still be behind the right edge.
			expected[2] = borders[2]
		if not area.has_area() or borders != expected:
			push_error("Unexpected silhouette in %s at %s" % [name, area])
			return false
		if shot.save_png(folder.path_join(name)) != OK:
			return false
	tour.stop(dog)
	print("SHIBA_EDGES_OK ", FRAMES.size())
	return true


## Capture the same hands-free rehearsal as C in the Shiba preview.
## Check both halves of the high five and the return after a quiet pause.
static func capture_companion(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	const Tour := preload("ShibaCompanionTour.gd")
	const Reply := Shiba3D.Companion.Reply
	var guide := Tour.new()
	dog.preview = true
	dog.screen.add_child(guide)
	var seen: Array[int] = []
	var paws: Array[int] = []
	var previous := Reply.NONE
	var count := 0
	while guide.time < Tour.DURATION:
		guide.advance(dog, 1.0/30)
		var reply := dog.companion.reply
		if reply != previous and reply != Reply.NONE:
			seen.append(reply)
			if reply == Reply.FIVE:
				paws.append(dog.companion.paw)
			print("SHIBA_CONTACT frame=%d reply=%s" % [count, Reply.keys()[reply]])
		previous = reply
		await RenderingServer.frame_post_draw
		if count in [65, 162, 235, 249, 335, 350, 475]:
			var shot := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
			if shot.get_used_rect().size.y < shot.get_height()/2 or shot.save_png(folder.path_join("contact_%03d.png" % count)) != OK:
				return false
		count += 1
	print("SHIBA_COMPANION frames=", count, " responses=", seen)
	return paws == [0, 1] and seen == [Reply.NUZZLE, Reply.BOOP, Reply.OFFER, Reply.FIVE, Reply.OFFER, Reply.FIVE, Reply.WELCOME]


## Preserve the whole transparent overlay so footprints, visitors and the
## garden remain visible outside the actor's own supersampled viewport.
static func capture_life(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	const Tour := preload("ShibaLifeTour.gd")
	const FRAMES := {
		14: "welcome", 165: "leaf", 242: "inspect", 335: "run",
		464: "shake", 521: "sneeze", 586: "scratch", 666: "bow",
		731: "refuse", 798: "cuddle", 885: "rest", 948: "peek",
		1035: "dream", 1185: "butterfly", 1296: "ball", 1430: "fireflies",
		1592: "search", 1698: "read", 1729: "photo", 1760: "write",
		1797: "oops", 1828: "retry", 1946: "carry", 1964: "set_down",
		1975: "offer", 1982: "bud", 1999: "garden",
	}
	var tour := Tour.new()
	# Allocate the nested 3D texture before the first composited snapshot.
	await RenderingServer.frame_post_draw
	for frame in roundi(30*Tour.DURATION):
		tour.advance(dog, 1.0/30)
		if not FRAMES.has(frame):
			continue
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		var area := image.get_used_rect()
		var name := "life_%04d_%s.png" % [frame, FRAMES[frame]]
		var center := image.get_region(Rect2i(dog.screen.get_rect().grow(-dog.display_edge*0.25)))
		if center.get_used_rect().size.y < dog.display_edge/6 or not Rect2i(Vector2i.ZERO, image.get_size()).grow(-1).encloses(area):
			push_error("Empty or clipped Shiba capture " + name)
			return false
		if image.save_png(folder.path_join(name)) != OK:
			push_error("Cannot save Shiba capture " + name)
			return false
	print("SHIBA_LIFE_OK ", FRAMES.size())
	return true


## Inspect the final composited shadow in isolation. Keep the paw's screen X
## fixed and sample the strongest contact along that column as the dog lifts.
static func shadow_passes(viewport: SubViewport, dog: Shiba3D) -> bool:
	var pose := Shiba3D.Motion.Pose.new()
	pose.stand = 1.0
	dog.actor.rotation.y = -0.78
	dog.actor.rig.visible = false
	var peaks := Vector3.ZERO
	for i in 3:
		pose.paws[0].y = 0.32 if i == 1 else 0.0
		pose.lift = Shiba3D.Motion.JUMP_HEIGHT if i == 2 else 0.0
		dog.actor.pose(0.0, 0.0, pose)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var shot := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
		var paw := dog.camera.unproject_position(dog.actor.paws[0].global_position)
		var x := floori(paw.x*shot.get_width()/dog.stage.size.x)
		for y in shot.get_height():
			peaks[i] = maxf(peaks[i], shot.get_pixel(x, y).a)
	dog.actor.rig.visible = true
	print("SHIBA_SHADOW planted,raised,jump=", peaks)
	if peaks.x >= 0.68 or peaks.x < peaks.y + 0.2 or peaks.y < peaks.z + 0.04 or peaks.z <= 0.0:
		push_error("Missing foot contact, opaque sticker on shadow or missing airborne penumbra")
		return false
	return true


## --capture-shiba <dir> --idle. Replay identical gestures from two
## angles, including the instant the tongue travels across the nose.
static func capture_idle(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	var idle := dog.actor.idle
	idle.automatic = false
	idle.blink_at = INF
	idle.flick_at = INF
	var count := 0
	for gesture: Gesture in Gesture.values():
		if gesture == Gesture.NONE:
			continue
		var prone := gesture in [Gesture.STRETCH, Gesture.YAWN]
		dog.motion.play(Shiba3D.Action.LIE if prone else Shiba3D.Action.SIT, true)
		dog.motion.advance(1.0)
		idle.play(gesture)
		for i in 12:
			idle.clock = idle.started + Idle.DURATION[gesture]*(i+1)/13.0
			var name: String = Gesture.keys()[gesture].to_lower()
			for view: int in 2:
				dog.actor.rotation.y = Shiba3D.Motion.VIEW_YAW if view == 0 else -PI/2 - 0.23
				dog.actor.pose(idle.clock, 0.0, dog.motion.frame)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var shot := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
				var path := folder.path_join("%s_%d_%d.png" % [name, view, i])
				if preload("ShibaMotionCapture.gd").clearance(shot) <= 0 or shot.save_png(path) != OK:
					push_error("Invalid idle capture " + path)
					return false
				count += 1
	print("SHIBA_IDLE samples=", count)
	return true


## --capture-shiba <dir> --expressions. Hold the body, lighting and gaze
## fixed so two identical renders indicate a lost expression, even at 80px.
static func capture_expressions(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	const COLUMNS := 4
	var pose := Shiba3D.Motion.Pose.new()
	pose.attentive = 1.0
	for edge: int in [Shiba3D.DISPLAY_EDGE, 160, 80]:
		dog.set_visual_visible(false, false)
		viewport.size = Vector2i.ONE * (edge + 2 * Margin.ma_4)
		await RenderingServer.frame_post_draw
		dog.set_visual_visible(true, false)
		dog.set_process(false)
		var rows := ceili(float(Emotion.size())/COLUMNS)
		var sheet := Image.create_empty(edge*COLUMNS, edge*rows, false, Image.FORMAT_RGBA8)
		var seen: Dictionary[int, String] = {}
		var cell := Vector2i.ZERO
		for emotion: Emotion in Emotion.values():
			pose.emote(emotion)
			dog.actor.pose(0.42, 0.0, pose)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var shot := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
			var label: String = Emotion.keys()[emotion].to_lower()
			var signature := hash(shot.get_data())
			if shot.get_used_rect().size.y < edge/2 or seen.has(signature):
				push_error("Empty or duplicate expression %s at %dpx (previous: %s)" % [label, edge, seen.get(signature, "")])
				return false
			seen[signature] = label
			if edge == Shiba3D.DISPLAY_EDGE and shot.save_png(folder.path_join("face_" + label + ".png")) != OK:
				return false
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, shot.get_size()), cell*edge)
			cell.x += 1
			if cell.x == COLUMNS:
				cell = Vector2i(0, cell.y + 1)
		if sheet.save_png(folder.path_join("expressions_%d.png" % edge)) != OK:
			return false
		print("SHIBA_EXPRESSIONS size=%d unique=%d" % [edge, seen.size()])
	return true


## Sample the full orbit at different points in the idle animation. Save the tightest
## frame per display size to make clipping failures reproducible.
static func sweep(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	var ok := true
	for edge: int in [Shiba3D.DISPLAY_EDGE, 448, 288, 160, 96, 80]:
		dog.set_visual_visible(false, false)
		viewport.size = Vector2i.ONE * (edge + 2 * Margin.ma_4)
		await RenderingServer.frame_post_draw
		dog.set_visual_visible(true, false)
		dog.set_process(false)
		# Let UPDATE_WHEN_VISIBLE allocate the resized texture before sampling frame zero.
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if dog.screen.size != Vector2.ONE * edge:
			push_error("Unexpected capture dimensions")
			return false
		var clearance := edge
		var worst := -1
		var clipped := 0
		dog.actor.idle.reset(421)
		var motion := Shiba3D.Motion.new()
		for i in 144:
			var t := i / 12.0
			var delta := 1.0/12 if i > 0 else 0.0
			var smug := 1.0 if i < 48 else 0.0
			motion.advance(delta)
			dog.actor.idle.advance(delta, motion, smug)
			dog.actor.rotation.y = TAU * (i % 48) / 48.0
			dog.actor.pose(t, smug, motion.frame)
			await RenderingServer.frame_post_draw
			var frame := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
			var rect := frame.get_used_rect()
			var gap := mini(mini(rect.position.x, rect.position.y), edge - maxi(rect.end.x, rect.end.y))
			if gap <= 0 or rect.size.y < edge / 2:
				clipped += 1
				ok = false
			if gap < clearance:
				clearance = gap
				worst = i
				if frame.save_png(folder.path_join("tightest_%d.png" % edge)) != OK:
					return false
			if i == 43:
				if frame.save_png(folder.path_join("small_%d.png" % edge)) != OK:
					return false
		print("SHIBA_SWEEP size=%d min_gap=%d frame=%d clipped=%d/144" % [edge, clearance, worst, clipped])
	return ok
