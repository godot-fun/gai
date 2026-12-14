extends RefCounted

const Action := Shiba3D.Action
const Motion := Shiba3D.Motion
const Director := Shiba3D.Director
const Fixtures := preload("ShibaInteractionTest.gd")


static func shiba_gaits_test() -> void:
	for action: int in [Action.WALK, Action.RUN]:
		var motion := Motion.new()
		motion.play(action)
		var period := Motion.WALK_PERIOD if action == Action.WALK else Motion.RUN_PERIOD
		motion.advance(period)
		var first := motion.frame.paws.duplicate()
		var planted := [false, false, false, false]
		var raised := [false, false, false, false]
		var suspended := 0
		for frame in 96:
			motion.advance(period/96.0)
			var contacts := 0
			for i in 4:
				var height := motion.frame.paws[i].y + motion.frame.lift
				assert(height >= -0.00001)
				if is_zero_approx(height):
					contacts += 1
					planted[i] = true
				if height > 0.12:
					raised[i] = true
			if contacts == 0:
				suspended += 1
			if action == Action.WALK:
				assert(contacts >= 2)
		assert(not planted.has(false) and not raised.has(false))
		assert((suspended > 0) == (action == Action.RUN))
		for i in 4:
			assert(motion.frame.paws[i].is_equal_approx(first[i]))
	pass


static func shiba_jump_and_roll_test() -> void:
	var motion := Motion.new()
	var actor := Shiba3D.Actor.new()
	motion.play(Action.JUMP)
	motion.advance(0.18)
	assert(motion.frame.body.y < -0.17)
	motion.advance(0.41)
	actor.pose(motion.age, 0.0, motion.frame)
	assert(motion.frame.lift > 0.55)
	for paw in actor.paws:
		assert((actor.rig.transform * paw.position).y > 0.75)
	motion.advance(0.35)
	assert(is_zero_approx(motion.frame.lift) and motion.frame.body.y < -0.15)
	motion.advance(0.25)
	assert(not motion.committed())
	motion.play(Action.ROLL)
	motion.advance(0.915)
	actor.pose(motion.age, 0.0, motion.frame)
	assert(actor.rig.basis.y.y < -0.99)
	assert((actor.rig.transform * actor.paws[0].position).y > 1.0)
	motion.advance(1.0)
	actor.pose(motion.age, 0.0, motion.frame)
	assert(actor.rig.basis.is_equal_approx(Basis.IDENTITY))
	assert(actor.scale == Vector3.ONE)
	assert(is_zero_approx(actor.rig.position.y))
	actor.free()
	pass


static func shiba_dig_and_chase_test() -> void:
	var motion := Motion.new()
	motion.play(Action.DIG)
	motion.advance(Motion.DIG_PERIOD*1.25)
	assert(motion.frame.paws[0].y > 0.21 and is_zero_approx(motion.frame.paws[1].y))
	motion.advance(Motion.DIG_PERIOD*0.5)
	assert(motion.frame.paws[1].y > 0.21 and is_zero_approx(motion.frame.paws[0].y))
	assert(motion.frame.paws[2] == Vector3.ZERO and motion.frame.paws[3] == Vector3.ZERO)
	motion.play(Action.CHASE)
	motion.advance(0.26)
	var rotation := 0.0
	var previous := motion.frame.yaw
	for i in 180:
		motion.advance(1.0/60)
		rotation += angle_difference(previous, motion.frame.yaw)
		previous = motion.frame.yaw
		if i == 75:
			assert(motion.frame.look.y > PI/2)
	assert(is_equal_approx(rotation, 2.0*TAU))
	assert(is_zero_approx(motion.frame.look.y))
	pass


## Reproduce the one-bone skinning outside the renderer. Mesh.get_faces()
## alone would always test the tightly curled rest pose.
static func tail_vertices(actor: Shiba3D.Actor) -> PackedVector3Array:
	var piece := actor.tail.get_child(0) as MeshInstance3D
	assert(piece.get_node(piece.skeleton) == actor.tail)
	var arrays := piece.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var previous := -1
	var deform := Transform3D.IDENTITY
	for i in points.size():
		var bind := bones[i*4]
		assert(weights[i*4] == 1.0)
		if bind != previous:
			# The detached test actor has no scene-tree skeleton update.
			var bone := piece.skin.get_bind_bone(bind)
			assert(actor.tail.get_bone_parent(bone) == -1)
			deform = actor.tail.get_bone_pose(bone)*piece.skin.get_bind_pose(bind)
			previous = bind
		points[i] = deform*points[i]
	return points


## Compare the actual end of the cap in tail space. Rotating the entire
## tail around the hip cannot satisfy these posture changes.
static func shiba_tail_posture_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	motion.advance(0.7)
	actor.pose(motion.age, 0.0, motion.frame)
	var curled := tail_vertices(actor)[-1]
	assert(curled.length() < 0.65)
	# The listening gesture has a separate clock from the seated posture.
	actor.idle.play(Shiba3D.Idle.Gesture.LISTEN)
	actor.idle.clock = 0.72
	actor.pose(motion.age, 0.0, motion.frame)
	assert(tail_vertices(actor)[-1].y > 0.80)
	actor.idle.clock += 1.9
	motion.advance(1.9)
	actor.pose(motion.age, 0.0, motion.frame)
	assert(tail_vertices(actor)[-1].x > curled.x + 0.35)
	for action in [Action.ALERT, Action.RUN, Action.SAD, Action.LIE, Action.SLEEP, Action.CHASE]:
		motion.play(action)
		motion.advance(1.1)
		actor.pose(motion.age, 0.0, motion.frame)
		var tip := tail_vertices(actor)[-1]
		match action:
			Action.ALERT:
				assert(tip.y > 0.8)
			Action.RUN:
				assert(tip.x > 0.75 and tip.y < 0.55)
			Action.SAD, Action.SLEEP:
				assert(tip.y < -0.20)
			Action.LIE:
				assert(tip.y > -0.20 and tip.y < 0.25)
			Action.CHASE:
				assert(tip.distance_to(curled) < 0.01)
	actor.free()
	pass


## Starting a new action midway through another gesture must use the
## displayed shape as its source, even if the new action also gets cut short.
static func shiba_tail_interruption_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	var time := 2.8
	motion.advance(time)
	actor.pose(time, 0.0, motion.frame)
	var tip := tail_vertices(actor)[-1]
	for action in [Action.SLEEP, Action.THINK, Action.ALERT, Action.RUN, Action.SAD, Action.SPEAK]:
		motion.play(action)
		for i in 24:
			var delta := 0.0 if i == 0 else 1.0/60
			time += delta
			motion.advance(delta)
			actor.pose(time, 0.0, motion.frame)
			var next := tail_vertices(actor)[-1]
			assert(next.distance_to(tip) < (0.0001 if i == 0 else 0.16))
			tip = next
	actor.free()
	pass


## The dock stays inside the torso while the whole tail clears both thighs.
## The thigh meshes are unit spheres before the leg solver stretches them.
static func shiba_tail_clearance_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	for action: int in [Action.SIT, Action.DIG, Action.WALK, Action.RUN, Action.ROLL, Action.CHASE, Action.LIE, Action.SLEEP, Action.SAD, Action.SIT]:
		motion.play(action)
		for i in 32:
			var delta := 1.0/30 if action != Action.ROLL else Motion.ROLL_SECONDS/32
			motion.advance(delta)
			actor.pose(motion.age, 0.0, motion.frame, delta)
			var dock := actor.chest.transform.affine_inverse()*actor.tail.position
			dock.x /= 1.0 - 0.17*dock.y
			assert(dock.length() < 0.99)
			var tail := actor.tail.transform
			var points := tail_vertices(actor)
			for point in actor.rig.transform*tail*points:
				assert(point.y >= 0.0)
			for j in [2, 3]:
				var local := actor.upper_legs[j].transform.affine_inverse()*tail
				for point in points:
					assert((local*point).length_squared() > 1.0)
	actor.free()
	pass


## Interrupt a tight turn as the listening tilt starts. Test the actual
## triangle edges as the cheek passes the returning curl.
static func shiba_chase_to_think_test() -> void:
	var actor := Shiba3D.Actor.new()
	var cheek := actor.muzzle.mesh.generate_triangle_mesh()
	var indices: PackedInt32Array = actor.meshes[Shiba3D.Actor.Part.TAIL].surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var motion := Motion.new()
	motion.play(Action.CHASE)
	motion.advance(1.32)
	motion.play(Action.THINK)
	for i in 32:
		motion.advance(1.0/60)
		actor.pose(6.68 + motion.age, 0.0, motion.frame)
		var face := actor.head.transform*actor.muzzle.transform
		var points := face.affine_inverse()*actor.tail.transform*tail_vertices(actor)
		for j in range(0, indices.size(), 3):
			for k in 3:
				assert(cheek.intersect_segment(points[indices[j+k]], points[indices[j+(k+1)%3]]).is_empty())
	actor.free()
	pass


## Interrupt both revolutions, including angles close to the +/-PI wrap.
static func shiba_chase_interruption_test() -> void:
	var actor := Shiba3D.Actor.new()
	for i in 16:
		var motion := Motion.new()
		motion.play(Action.CHASE)
		motion.advance(0.42 + i*0.15)
		actor.pose(motion.age, 0.0, motion.frame)
		var previous := (actor.rig.basis*actor.head.basis).get_rotation_quaternion()
		motion.play(Action.RUN)
		for j in 44:
			var heading := 1.15*sin(float(j)/11.0 + i)
			motion.advance(1.0/60, heading)
			actor.pose(motion.age, 0.0, motion.frame)
			var next := (actor.rig.basis*actor.head.basis).get_rotation_quaternion()
			assert(previous.angle_to(next) < 0.24)
			previous = next
	actor.free()
	pass


## Keep the route at zero for event tests that exercise actions in place.
static func start_stationary_dog() -> Shiba3D:
	Fixtures.reset_history()
	var dog := Fixtures.mount_dog()
	dog.size = Vector2(512, 512)
	dog.fit_patrol(true)
	dog.on_agent_start(1)
	return dog


static func shiba_stream_and_inactivity_test() -> void:
	var dog := start_stationary_dog()
	dog.on_turn_start(1)
	dog.on_message_update(1, "a", OpenAiClient.STREAM_KIND_REASONING)
	assert(dog.motion.action == Action.THINK)
	dog.on_message_update(1, "b", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(0.4)
	dog.on_message_update(1, "c", OpenAiClient.STREAM_KIND_CONTENT)
	assert(dog.motion.action == Action.SPEAK and dog.motion.age > 0.39)
	dog.advance_animation(Director.CHASE_AFTER)
	assert(dog.motion.action == Action.CHASE)
	dog.advance_animation(Motion.CHASE_SECONDS)
	assert(dog.motion.action == Action.SIT)
	dog.advance_animation(Director.LIE_AFTER - dog.director.quiet + 0.1)
	assert(dog.motion.action == Action.LIE)
	dog.advance_animation(Director.SLEEP_AFTER - dog.director.quiet + 0.1)
	dog.advance_animation(0.8)
	assert(dog.motion.action == Action.SLEEP and is_equal_approx(dog.motion.frame.shut, 1.0))
	assert(dog.motion.frame.tail_open > 0.99 and dog.motion.frame.tail_drop > 0.99)
	var chest_y := dog.motion.frame.body.y
	dog.advance_animation(1.0)
	assert(not is_equal_approx(chest_y, dog.motion.frame.body.y))
	dog.on_message_update(1, "d", OpenAiClient.STREAM_KIND_CONTENT)
	assert(dog.motion.action == Action.SPEAK)
	dog.advance_animation(0.5)
	assert(is_zero_approx(dog.motion.frame.shut) and is_zero_approx(dog.smug))
	assert(dog.motion.frame.tail_drop < 0.3)
	dog.free()
	pass


static func shiba_interleaved_jobs_test() -> void:
	var dog := start_stationary_dog()
	dog.on_tool_execution_start(1, "call", ReadTool.NAME, {})
	dog.on_tool_execution_start(2, "call", BashTool.NAME, {})
	dog.on_tool_execution_start(2, "call", EditTool.NAME, {})
	assert(dog.director.jobs.size() == 2 and dog.motion.action == Action.RUN)
	dog.on_message_update(1, "a", OpenAiClient.STREAM_KIND_CONTENT)
	dog.advance_animation(24.0)
	assert(dog.motion.action == Action.RUN)
	dog.on_tool_execution_end(2, "missing", BashTool.NAME, AgentToolResult.error("failed"))
	assert(dog.director.failures.is_empty())
	dog.on_session_detached(2)
	assert(dog.director.jobs.size() == 1 and dog.motion.action == Action.WALK)
	dog.on_tool_execution_end(1, "call", ReadTool.NAME, AgentToolResult.ok("ok"))
	assert(dog.motion.action == Action.NOD)
	dog.on_tool_execution_start(1, "b", WriteTool.NAME, {})
	assert(dog.motion.action == Action.DIG)
	dog.on_tool_execution_end(1, "b", WriteTool.NAME, AgentToolResult.ok("done"))
	dog.on_turn_end(1)
	dog.on_turn_start(1)
	dog.advance_animation(0.3)
	assert(dog.motion.action == Action.DIG)
	dog.advance_animation(0.4)
	assert(dog.motion.action == Action.NOD)
	dog.advance_animation(0.65)
	assert(dog.motion.action == Action.THINK)
	dog.free()
	pass


static func shiba_failure_and_retry_test() -> void:
	var dog := start_stationary_dog()
	dog.on_tool_execution_start(1, "a", EditTool.NAME, {})
	dog.on_tool_execution_end(1, "a", EditTool.NAME, AgentToolResult.error("failed"))
	dog.advance_animation(0.7)
	assert(dog.motion.action == Action.ALERT)
	dog.advance_animation(0.8)
	dog.on_tool_execution_start(2, "a", EditTool.NAME, {})
	dog.on_tool_execution_end(2, "a", EditTool.NAME, AgentToolResult.ok("ok"))
	dog.advance_animation(0.7)
	assert(dog.motion.action == Action.NOD)
	dog.on_tool_execution_start(1, "b", EditTool.NAME, {})
	dog.advance_animation(0.7)
	dog.on_tool_execution_end(1, "b", EditTool.NAME, AgentToolResult.ok("fixed"))
	assert(dog.motion.action == Action.JUMP and dog.director.failures.is_empty())
	dog.on_turn_start(1)
	dog.advance_animation(0.5)
	assert(dog.motion.action == Action.JUMP)
	dog.advance_animation(0.75)
	assert(dog.motion.action == Action.THINK)
	dog.on_agent_end(1, "")
	assert(dog.motion.action == Action.ROLL)
	dog.free()
	pass


static func shiba_terminal_actions_test() -> void:
	for message: String in ["", "  Stop... ", "network unavailable"]:
		var dog := start_stationary_dog()
		dog.on_message_complete(1, null)
		dog.on_agent_end(1, message)
		var expected := Action.JUMP if message.is_empty() else (Action.LIE if message.contains("Stop") else Action.SAD)
		assert(dog.motion.action == expected)
		dog.advance_animation(2.0)
		assert(dog.motion.action == expected and is_zero_approx(dog.smug))
		dog.on_agent_start(2)
		dog.on_turn_start(2)
		assert(dog.motion.action == Action.THINK and dog.director.running)
		dog.free()
	pass


## Cover both edges in order, including the return leg. A wider canvas
## should add walking time without speeding up the feet in the middle.
static func shiba_full_width_patrol_test() -> void:
	var dog := Shiba3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	for width: int in [361, 1920, 3440]:
		dog.size = Vector2(width, 328 if width == 361 else 1080)
		for action: Action in [Action.WALK, Action.RUN]:
			dog.set_visual_visible(true, false)
			dog.set_process(false)
			var left := Margin.ma_4
			var right := width - left - dog.screen.size.x
			var start := dog.screen.position
			assert(start.x == right and dog.travel == right - left)
			dog.motion.play(action, true)
			var arrived := false
			var previous := start.x
			var limit := dog.screen.size.x*(0.30 if action == Action.WALK else 0.57)/30.0
			for i in 42*30:
				dog.advance_patrol(1.0/30)
				var x := dog.screen.position.x
				assert(x >= left and x <= right and dog.screen.position.y == start.y)
				assert(absf(x - previous) <= limit + 1.0)
				assert(x >= previous if arrived else x <= previous)
				previous = x
				if x == left:
					arrived = true
				if arrived and x == right:
					break
			assert(arrived and dog.screen.position.x == right)
	dog.free()
	pass


## An idle stroll uses the same path as tools. Replies interrupt it
## immediately, and the next pause still has the original tail chase.
static func shiba_idle_stroll_test() -> void:
	var dog := Fixtures.create_dog()
	dog.advance_animation(Director.CHASE_AFTER)
	assert(dog.motion.action == Action.WALK and dog.director.focus == null)
	var first := dog.screen.position.x
	for i in 48:
		dog.advance_animation(1.0/60)
	assert(dog.screen.position.x < first and dog.director.calls == 0)
	dog.on_message_update(1, "hi", OpenAiClient.STREAM_KIND_CONTENT)
	assert(dog.motion.action == Action.SPEAK)
	dog.advance_animation(0.24)
	assert(dog.motion.frame.speech > 0.0 and is_zero_approx(dog.navigation.rate))
	var stop := dog.screen.position.x
	dog.advance_animation(Director.CHASE_AFTER)
	assert(dog.motion.action == Action.CHASE and dog.screen.position.x == stop)
	dog.free()
	pass


static func shiba_preview_patrol_test() -> void:
	var dog := Shiba3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	dog.preview = true
	dog.size = Vector2(1280, 720)
	dog.set_visual_visible(true, false)
	dog.set_process(false)
	var center := dog.screen.position.x
	var original := dog.screen.size
	var resolution := dog.stage.size
	assert(center*2.0 + dog.screen.size.x == dog.size.x)
	dog.motion.play(Action.RUN)
	var low := center
	var high := center
	for i in 240:
		dog.advance_patrol(1.0/60)
		low = minf(low, dog.screen.position.x)
		high = maxf(high, dog.screen.position.x)
	assert(low == Margin.ma_4 and high == dog.size.x - dog.screen.size.x - Margin.ma_4)
	for bounds: Vector2 in [Vector2(860, 720), Vector2(520, 720), Vector2(900, 460), Vector2(1720, 720)]:
		dog.size = bounds
		dog.advance_animation(1.0/60)
		assert(Rect2(Vector2.ZERO, bounds).grow(-Margin.ma_4).encloses(dog.screen.get_rect()))
		assert(dog.bubble.size == dog.screen.size and dog.stage.size == resolution)
	assert(dog.screen.size == original and dog.travel == dog.size.x - original.x - 2*Margin.ma_4)
	dog.free()
	pass


## Measure sole travel in the rendered floor plane, including the fractional
## camera offset. A stationary preview and a full patrol have different arcs.
static func shiba_support_points_test() -> void:
	var dog := Shiba3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	for width: int in [328, 544, 1600]:
		for action: int in [Action.WALK, Action.RUN]:
			for fps: int in [30, 60]:
				dog.size = Vector2(width, 328)
				dog.set_visual_visible(true, false)
				dog.set_process(false)
				assert((dog.travel > 0.0) == (width > 328))
				dog.motion.play(action, true)
				check_floor_travel(dog, fps)
	dog.free()
	pass


static func check_floor_travel(dog: Shiba3D, fps: int) -> void:
	var previous: Array[Vector3] = []
	var slide := 0.0
	var count := 0
	var pixels := dog.screen.size.x/dog.camera.size
	for frame in 5*fps:
		dog.advance_animation(1.0/fps)
		assert(dog.screen.position == dog.screen.position.round())
		assert(absf(dog.camera.h_offset)*pixels <= 0.501)
		var translation := dog.screen.position.x/pixels - dog.camera.h_offset
		for i in Motion.PAWS:
			var sole := dog.actor.paws[i].global_transform*Vector3.DOWN + Vector3.RIGHT*translation
			if frame == 0:
				previous.append(sole)
			if frame > fps*0.4 and sole.y < 0.001 and previous[i].y < 0.001:
				var change := sole - previous[i]
				slide += Vector2(change.x, change.z).length()
				count += 1
			for j in i:
				assert(previous[j].distance_to(sole) > 0.41)
			previous[i] = sole
	assert(count > fps*2)
	# Average drift per second of load, normalized to the width of the dog viewport.
	assert(slide*fps/count < 0.06*dog.camera.size)
	pass


static func shiba_jump_transfer_test() -> void:
	var motion := Motion.new()
	motion.play(Action.JUMP)
	motion.advance(0.25)
	assert(motion.frame.paws[0].y > 0.05 and is_zero_approx(motion.frame.paws[2].y))
	motion.advance(0.66)
	assert(is_zero_approx(motion.frame.lift))
	assert(is_zero_approx(motion.frame.paws[0].y) and motion.frame.paws[2].y > 0.05)
	motion.advance(0.1)
	for offset in motion.frame.paws:
		assert(offset.is_zero_approx())
	pass


## Test the actual support geometry through both side contacts, including
## the compressed ear tips and the instant the feet leave the ground.
static func shiba_rolling_support_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	motion.play(Action.ROLL)
	for i in 112:
		motion.advance(1.0/60)
		actor.pose(motion.age, 0.0, motion.frame)
		var root := actor.rig.transform
		var face := root*actor.head.transform
		var low := actor.bottom(Vector3.UP, face*actor.muzzle.transform, actor.muzzle.mesh)
		for ear in actor.ears:
			low = minf(low, actor.bottom(Vector3.UP, face*ear.transform, ear.mesh))
		for j in Motion.PAWS:
			var paw := actor.paws[j]
			var leg := actor.lower_legs[j]
			low = minf(low, actor.bottom(Vector3.UP, root*paw.transform, paw.mesh))
			low = minf(low, actor.bottom(Vector3.UP, root*leg.transform, leg.mesh))
		assert(absf(low) < 0.003)
	actor.free()
	pass


static func shiba_lie_support_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	motion.play(Action.STAND)
	motion.advance(0.7)
	for action: int in [Action.LIE, Action.SLEEP, Action.STAND]:
		motion.play(action)
		for i in 60:
			motion.advance(1.0/60)
			actor.pose(motion.age, 0.0, motion.frame)
			var support := 0
			for paw in actor.paws:
				if (paw.transform*Vector3.DOWN).y < 0.012:
					support += 1
			assert(support > 0)
			assert(actor.chest.position.y - actor.chest.scale.y > -0.001)
			for leg in actor.lower_legs:
				assert(actor.bottom(Vector3.UP, leg.transform, leg.mesh) > -0.003)
	actor.free()
	pass


static func shiba_tool_posture_test() -> void:
	var motion := Motion.new()
	motion.play(Action.WALK)
	motion.advance(0.8, 1.15)
	motion.play(Action.DIG)
	motion.advance(0.4)
	assert(motion.frame.yaw + Motion.VIEW_YAW > 0.9)
	for action: int in [Action.NOD, Action.ALERT]:
		motion.play(action)
		motion.advance(0.3)
		assert(is_equal_approx(motion.frame.stand, 1.0))
	motion.play(Action.SIT)
	motion.advance(0.6)
	assert(is_zero_approx(motion.frame.stand))
	motion.play(Action.NOD)
	motion.advance(0.3)
	assert(is_zero_approx(motion.frame.stand))
	pass


## The moving patrol target crosses the +/-PI branch during this interruption.
static func shiba_chase_to_patrol_test() -> void:
	var motion := Motion.new()
	motion.play(Action.CHASE)
	motion.advance(32.0/30)
	var previous := motion.frame.yaw
	motion.play(Action.RUN)
	var rate := 0.0
	var phase := 0.0
	for i in 14:
		var next := move_toward(rate, Motion.RUN_RATE, 9.0/30)
		phase += (rate + next)/60.0
		rate = next
		motion.advance(1.0/30, Motion.route_heading(phase))
		var step := angle_difference(previous, motion.frame.yaw)
		assert(step >= -0.001 and step <= Motion.MAX_TURN_SPEED/30.0 + 0.001)
		previous = motion.frame.yaw
	pass


## The rear pair must reach the ground before the forelegs release. At
## video frame rates a short gap between the two contacts can be missed.
static func shiba_rising_support_test() -> void:
	var actor := Shiba3D.Actor.new()
	for action: int in [Action.STAND, Action.JUMP]:
		var motion := Motion.new()
		motion.play(action)
		var hind_peak := 0.0
		for j in (67 if action == Action.JUMP else 90):
			motion.advance(1.0/240)
			actor.pose(motion.age, 0.0, motion.frame)
			var lowest := INF
			for i in Motion.PAWS:
				var foot := actor.rig.transform * actor.paws[i].transform * Vector3.DOWN
				lowest = minf(lowest, foot.y)
				if i >= 2:
					hind_peak = maxf(hind_peak, foot.y)
				elif motion.age < 0.19:
					var start := Motion.seated_paw(i)
					assert(Vector2(foot.x - start.x, foot.z - start.z).length() < 0.001)
			assert(absf(lowest) < 0.001)
		assert(hind_peak > 0.05)
	actor.free()
	pass


## The usual return to a seated pose after a tool is NOD -> THINK.
## Both front feet carry the weight while each hind paw takes one step.
static func shiba_sitting_support_test() -> void:
	var actor := Shiba3D.Actor.new()
	for action: Action in [Action.SIT, Action.THINK, Action.SPEAK, Action.SAD]:
		var motion := Motion.new()
		motion.play(Action.RUN)
		motion.advance(1.3, Motion.VIEW_YAW)
		motion.play(Action.NOD)
		motion.advance(0.6)
		motion.play(action)
		check_sitting_support(actor, motion)
	# A jump, roll and chase also finish in a planted stance.
	var durations := {Action.JUMP: Motion.JUMP_SECONDS, Action.ROLL: Motion.ROLL_SECONDS, Action.CHASE: Motion.CHASE_SECONDS}
	for action: Action in durations:
		var motion := Motion.new()
		motion.play(action)
		motion.advance(durations[action])
		motion.play(Action.SIT)
		check_sitting_support(actor, motion)
	actor.free()
	pass


static func check_sitting_support(actor: Shiba3D.Actor, motion: Motion) -> void:
	var lifted := [false, false]
	var steps := Vector2i.ZERO
	var last := Vector2(Motion.standing_paw(2).z, Motion.standing_paw(3).z)
	for j in 80:
		motion.advance(1.0/120)
		actor.pose(motion.age, 0.0, motion.frame)
		for i in 2:
			var paw := actor.paws[i]
			var leg := actor.lower_legs[i].transform
			assert((actor.rig.transform*paw.position).is_equal_approx(Motion.standing_paw(i)))
			# Wrist stays inside the pad and the shoulder never recedes
			# into the middle of the bib as the chest comes down.
			assert((paw.transform.affine_inverse()*leg*Vector3.DOWN).length() < 1.0)
			assert((leg*Vector3.UP).y > 0.85)
			var rear := actor.paws[i+2].position
			var up := rear.y > Motion.REAR_PAD + 0.001
			if up and not lifted[i]:
				steps[i] += 1
			if not up and not lifted[i]:
				assert(absf(rear.z-last[i]) < 0.001)
			assert(rear.z >= last[i]-0.0001)
			last[i] = rear.z
			lifted[i] = up
	assert(steps == Vector2i.ONE)
	for i in Motion.PAWS:
		assert(actor.paws[i].position.is_equal_approx(Motion.seated_paw(i)))
	pass


## Measure planted contact in the floor plane as the dog turns. Incoming
## speech must finish the same step, even if a rear paw has already landed.
static func shiba_sitting_turn_test() -> void:
	var actor := Shiba3D.Actor.new()
	for heading: float in [-Motion.SIDE_YAW, Motion.SIDE_YAW]:
		for cut in [0, 12, 29, 41]:
			var motion := Motion.new()
			motion.play(Action.WALK)
			motion.advance(1.4, heading)
			motion.play(Action.NOD)
			motion.advance(0.6)
			motion.play(Action.THINK)
			var previous: Array[Vector3] = []
			for j in 96:
				if j == cut and cut > 0:
					motion.play(Action.SPEAK)
				motion.advance(1.0/120)
				actor.pose(j/120.0, 0.0, motion.frame)
				var support := 0
				for i in Motion.PAWS:
					var pad := actor.rig.transform*actor.paws[i].position
					pad.y -= Motion.FRONT_PAD if i < 2 else Motion.REAR_PAD
					if j == 0:
						previous.append(pad)
					if pad.y < 0.001:
						support += 1
						if previous[i].y < 0.001:
							assert(pad.distance_to(previous[i]) < 0.002)
					for k in i:
						assert(pad.distance_to(previous[k]) > 0.41)
					previous[i] = pad
				assert(support >= 2)
			assert(is_zero_approx(motion.frame.stand))
	actor.free()
	pass


## Get up from a nap without visiting the fully extended standing stance.
static func shiba_sitting_from_sleep_test() -> void:
	var actor := Shiba3D.Actor.new()
	var motion := Motion.new()
	motion.play(Action.SLEEP)
	motion.advance(1.0)
	actor.pose(1.0, 0.0, motion.frame)
	motion.play(Action.THINK)
	for j in 52:
		var last := Vector2(actor.paws[2].position.z, actor.paws[3].position.z)
		motion.advance(1.0/120)
		actor.pose(motion.age, 0.0, motion.frame)
		var support := 0
		for i in Motion.PAWS:
			var paw := actor.paws[i]
			if (paw.transform*Vector3.DOWN).y < 0.001:
				support += 1
			if i >= 2:
				assert(paw.position.z >= last[i-2]-0.0001)
		assert(support >= 2)
	actor.free()
	pass


## Include the far side of the patrol. A paw held in world space must
## not cross its neighbour when the first step turns through a large yaw.
static func shiba_first_stride_test() -> void:
	var actor := Shiba3D.Actor.new()
	for action: int in [Action.WALK, Action.RUN]:
		for start in 12:
			var motion := Motion.new()
			motion.travel = 3.74*0.55
			motion.patrol = TAU*start/12.0
			motion.play(Action.STAND)
			motion.advance(0.6)
			motion.play(action)
			var rate := 0.0
			for j in 24:
				var target := Motion.RUN_RATE if action == Action.RUN else Motion.WALK_RATE
				var next := move_toward(rate, target, Motion.PATROL_ACCEL/60)
				motion.patrol += (next + rate)/120
				rate = next
				motion.advance(1.0/60, Motion.route_heading(motion.patrol))
				actor.pose(motion.age, 0.0, motion.frame)
				var distance := actor.paws[0].position.distance_to(actor.paws[1].position)
				assert(distance > 0.41)
	actor.free()
	pass


## Exercise actual tool completion on both the aerial and support beats
## of a gallop. Include the last fraction of canvas travel while braking.
static func shiba_tool_stop_test() -> void:
	var dog := Shiba3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(dog)
	dog.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	dog.size = Vector2(544, 328)
	for failed: bool in [false, true]:
		for steps: int in [40, 48, 54, 58]:
			dog.set_visual_visible(true, false)
			dog.set_process(false)
			dog.on_agent_start(1)
			dog.on_tool_execution_start(1, "job", BashTool.NAME, {})
			for i in steps:
				dog.advance_animation(1.0/60)
			var in_air := dog.motion.frame.lift > 0.0
			var result := AgentToolResult.error("failed") if failed else AgentToolResult.ok("done")
			dog.on_tool_execution_end(1, "job", BashTool.NAME, result)
			assert(dog.motion.action == (Action.ALERT if failed else Action.NOD))
			check_tool_landing(dog, in_air)
	dog.free()
	pass


static func check_tool_landing(dog: Shiba3D, in_air: bool) -> void:
	var previous: Array[Vector3] = []
	var slip := 0.0
	var contacts := 0
	var air := 0
	for j in 24:
		dog.advance_animation(1.0/60)
		var translation := dog.screen.position.x*dog.camera.size/dog.screen.size.x - dog.camera.h_offset
		var support := 0
		for i in Motion.PAWS:
			var foot := dog.actor.paws[i].global_transform*Vector3.DOWN + Vector3.RIGHT*translation
			if j == 0:
				previous.append(foot)
			if foot.y < 0.012:
				support += 1
				if j > 0 and previous[i].y < 0.012:
					var step := foot - previous[i]
					slip += Vector2(step.x, step.z).length()
					contacts += 1
			previous[i] = foot
		if support == 0:
			air += 1
	assert(air <= (5 if in_air else 0))
	assert(contacts > 12 and slip/contacts < 0.002)
	assert(is_zero_approx(dog.navigation.rate))
	pass
