extends RefCounted

## Pass --capture-shiba <dir> --motions to render motion samples through the
## production viewport, outline and shadow. Requires a real rendering device.
const Action := Shiba3D.Action
const Motion := Shiba3D.Motion
const SAMPLES := {
	Action.SIT: 2.0,
	Action.STAND: 1.4,
	Action.WALK: 1.24,
	Action.RUN: 0.92,
	Action.JUMP: Motion.CHEER_SECONDS,
	Action.ROLL: Motion.ROLL_SECONDS,
	Action.DIG: 1.04,
	Action.CHASE: Motion.CHASE_SECONDS,
	Action.WAIT: Motion.WAIT_SECONDS,
	Action.LIE: 1.4,
	Action.SLEEP: 2.4,
	Action.THINK: 2.2,
	Action.SPEAK: 1.65,
	Action.NOD: 0.6,
	Action.ALERT: 0.85,
	Action.SAD: 1.3,
	Action.DELIVER: Motion.DELIVERY_SECONDS,
}


static func start_sample(dog: Shiba3D, action: Action) -> void:
	dog.motion.play(Action.SIT, true)
	dog.advance_animation(0.8)
	if action == Action.JUMP:
		dog.motion.cheer()
	else:
		dog.motion.play(action, true)
	pass


static func run(viewport: SubViewport, dog: Shiba3D, folder: String) -> bool:
	var args := OS.get_cmdline_user_args()
	if "--motion-sweep" in args:
		var index := args.find("--motion-sweep") + 1
		var edge := int(args[index]) if index < args.size() else 160
		return await sweep(viewport, dog, folder, edge)
	dog.travel = 0.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var clipped := 0
	for action: int in SAMPLES:
		start_sample(dog, action)
		var label: String = Action.keys()[action].to_lower()
		var gap := Shiba3D.DISPLAY_EDGE
		for i in 8:
			dog.advance_animation(SAMPLES[action]/8.0)
			await RenderingServer.frame_post_draw
			var image := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
			var margin := clearance(image)
			gap = mini(gap, margin)
			if margin <= 0:
				clipped += 1
			if image.save_png(folder.path_join("%s_%02d.png" % [label, i])) != OK:
				return false
		print("SHIBA_ACTION %s min_gap=%d" % [label, gap])
	print("SHIBA_MOTION samples=%d clipped=%d" % [8*SAMPLES.size(), clipped])
	return clipped == 0


## Test the silhouette at the same instant from every side. Save the
## smallest border per action for visual inspection, including failures.
static func sweep(viewport: SubViewport, dog: Shiba3D, folder: String, edge: int) -> bool:
	dog.set_visual_visible(false, false)
	viewport.size = Vector2i.ONE*(edge + 2*Margin.ma_4)
	await RenderingServer.frame_post_draw
	dog.set_visual_visible(true, false)
	dog.set_process(false)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	const ANGLES := 20
	const PHASES := 16
	var total := 0
	for action: int in SAMPLES:
		start_sample(dog, action)
		var label: String = Action.keys()[action].to_lower()
		var gap := edge
		var clipped := 0
		var worst := Vector2i.ZERO
		for i in PHASES:
			dog.advance_animation(SAMPLES[action]/PHASES)
			for j in ANGLES:
				dog.actor.rotation.y = Motion.VIEW_YAW + TAU*j/ANGLES
				if action == Action.WAIT:
					# Project the breath from the new angle, holding the same pose.
					dog.accents.advance(dog.motion, dog.actor, dog.camera, dog.companion, dog.hunt)
				await RenderingServer.frame_post_draw
				var image := viewport.get_texture().get_image().get_region(Rect2i(dog.screen.get_rect()))
				var margin := clearance(image)
				if margin <= 0:
					clipped += 1
				if margin < gap:
					gap = margin
					worst = Vector2i(i, j)
					if image.save_png(folder.path_join(label + "_tight.png")) != OK:
						return false
		total += clipped
		print("SHIBA_ORBIT %s gap=%d worst=%s clipped=%d" % [label, gap, worst, clipped])
	print("SHIBA_SWEEP edge=%d samples=%d clipped=%d" % [edge, ANGLES*PHASES*SAMPLES.size(), total])
	return total == 0


static func clearance(image: Image) -> int:
	var rect := image.get_used_rect()
	if rect.size.y < image.get_height()*0.35 or rect.size.x < image.get_width()*0.35:
		return -1
	return mini(mini(rect.position.x, rect.position.y), image.get_width() - maxi(rect.end.x, rect.end.y))
