## Exercise the cold path before the other tests populate the shared stock.
static func first_build_matches_sequential_cuts_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var train := BlackRubiksCube.Epicyclic.new().build().surface_get_arrays(0)
	assert(train == BlackRubiksCube.reduction_mesh.surface_get_arrays(0))
	for id: StringName in Parts.cache:
		var stock := Parts.Cut.new()
		Parts.cut_part(id, stock)
		assert(Parts.cache[id].surface_get_arrays(0) == stock.mesh(null).surface_get_arrays(0))
	if DisplayServer.get_name() != "headless":
		for i: int in 3:
			var texture := BlackRubiksCube.finish_textures[4 + i]
			check_texture(texture, BlackRubiksCube.make_finish_image(i))
		check_texture(BlackRubiksCube.flow_texture, BlackRubiksCube.ObsidianPlate.flow_image())
	effect.free()
	pass


static func check_texture(texture: ImageTexture, expected: Image) -> void:
	var actual := texture.get_image()
	if actual.get_format() != expected.get_format():
		actual.convert(expected.get_format())
	assert(actual.get_size() == expected.get_size())
	assert(actual.get_data() == expected.get_data())
	pass


static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.BLACK_RUBIKS_CUBE)
	assert(effect is BlackRubiksCube)
	effect.free()
	pass


static func finish_weights_match_reference_test() -> void:
	var layout := BlackRubiksCube.make_finish_layout()
	assert(layout.size() == 27)
	for family: int in 7:
		assert(layout.count(family) == [6, 5, 5, 3, 3, 3, 2][family])
	assert(layout == BlackRubiksCube.make_finish_layout())
	pass


func every_cubie_has_a_unique_material_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	assert(effect.finishes.size() == 27)
	var material_ids: Dictionary[int, bool] = {}
	var parameter_signatures: Dictionary[String, bool] = {}
	for material: StandardMaterial3D in effect.finishes:
		material_ids[material.get_instance_id()] = true
		var signature := "%.4f|%.4f|%.4f" % [material.albedo_color.r, material.roughness, material.metallic]
		parameter_signatures[signature] = true
		assert(material.albedo_color.r >= 0.070 and material.albedo_color.r <= 0.110)
	assert(material_ids.size() == 27)
	assert(parameter_signatures.size() >= 20)
	effect.free()
	pass


func sessions_share_maps_without_sharing_animation_test() -> void:
	var a := BlackRubiksCube.new()
	var b := BlackRubiksCube.new()
	a.build_effect()
	b.build_effect()
	var textures: Dictionary[int, bool] = {}
	for i: int in a.finishes.size():
		var texture := a.finishes[i].roughness_texture
		if texture != null:
			assert(texture == b.finishes[i].roughness_texture)
			textures[texture.get_instance_id()] = true
		assert(a.finishes[i] != b.finishes[i])
	assert(textures.size() == 3)
	a.begin_layer_turn()
	a.advance(0.4, Vector2.ZERO)
	b.advance(0.0, Vector2.ZERO)
	for key: Vector2i in a.plate_materials:
		assert(a.plate_materials[key] != b.plate_materials[key])
		var open: Vector4 = a.plate_materials[key].get_shader_parameter("joint")
		assert(open.x > 0.0)
	assert(a.turn_active and not b.turn_active)
	assert(a.iris_material != b.iris_material and a.dial_material != b.dial_material)
	assert(a.reduction != b.reduction)
	assert(a.machined != b.machined and a.ball_metal != b.ball_metal)
	assert(a.optics.glass != b.optics.glass and a.optics.mask != b.optics.mask)
	assert(a.locks.bolts != b.locks.bolts and a.locks.bolts.mesh == b.locks.bolts.mesh)
	assert(a.gearbox.socket.material_override == a.machined and b.gearbox.socket.material_override == b.machined)
	assert(a.machined.get_shader_parameter("light_shift") != b.machined.get_shader_parameter("light_shift"))
	assert(a.gearbox.journals[0].multimesh == b.gearbox.journals[0].multimesh)
	assert(a.gearbox.end_plates.multimesh != b.gearbox.end_plates.multimesh)
	assert(a.gearbox.screws[0].mesh == b.gearbox.screws[0].mesh)
	assert(a.cubies[0].mesh == b.cubies[0].mesh)
	assert(a.cages[0].multimesh == b.cages[0].multimesh)
	assert(a.cages[0].material_override != b.cages[0].material_override)
	assert(a.aperture > b.aperture)
	assert(a.shadows.visible and not b.shadows.visible)
	a.free()
	b.free()
	pass


static func layer_rotation_preserves_grid_test() -> void:
	var original := Vector3i(1, 1, -1)
	for axis: Vector3i in [Vector3i.RIGHT, Vector3i.UP, Vector3i(0, 0, 1)]:
		var coordinate := original
		for step: int in 4:
			coordinate = BlackRubiksCube.rotate_coordinate(coordinate, axis, 1)
		assert(coordinate == original)
		var forward := BlackRubiksCube.rotate_coordinate(original, axis, 1)
		var backward := BlackRubiksCube.rotate_coordinate(original, axis, -1)
		assert(BlackRubiksCube.rotate_coordinate(forward, axis, -1) == original)
		assert(BlackRubiksCube.rotate_coordinate(backward, axis, 1) == original)
	pass


static func pointer_look_leans_the_cube_test() -> void:
	var base := BlackRubiksCube.BASE_ROTATION
	var right := BlackRubiksCube.pointer_target_rotation(Vector2(0.5, 0.0), 0.0)
	var left := BlackRubiksCube.pointer_target_rotation(Vector2(-0.5, 0.0), 0.0)
	var up := BlackRubiksCube.pointer_target_rotation(Vector2(0.0, -0.5), 0.0)
	var down := BlackRubiksCube.pointer_target_rotation(Vector2(0.0, 0.5), 0.0)
	assert(left.y > right.y)
	assert(absf(left.y - base.y) <= BlackRubiksCube.POINTER_YAW_RANGE + 0.06)
	assert(absf(right.y - base.y) <= BlackRubiksCube.POINTER_YAW_RANGE + 0.06)
	assert(up.x > down.x)
	assert(absf(up.x - base.x) <= BlackRubiksCube.POINTER_PITCH_RANGE + 0.05)
	assert(absf(down.x - base.x) <= BlackRubiksCube.POINTER_PITCH_RANGE + 0.05)
	assert(is_equal_approx(left.z, base.z))
	assert(is_equal_approx(up.z, base.z))
	pass


static func rounded_mesh_has_all_six_faces_test() -> void:
	var mesh := BlackRubiksCube.make_rounded_box_mesh(0.96, 0.045, 3)
	assert(mesh.get_surface_count() == 1)
	var arrays := mesh.surface_get_arrays(0)
	var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	var uvs := arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	var side_vertices := 3 * 2 + 2
	assert(vertices.size() == 6 * side_vertices * side_vertices)
	assert(uvs.size() == vertices.size())
	var uv_min := Vector2.ONE
	var uv_max := Vector2.ZERO
	for uv: Vector2 in uvs:
		uv_min = uv_min.min(uv)
		uv_max = uv_max.max(uv)
	assert(uv_min.is_equal_approx(Vector2.ZERO))
	assert(uv_max.is_equal_approx(Vector2.ONE))
	assert(indices.size() == 6 * (side_vertices - 1) * (side_vertices - 1) * 6)
	check_face_winding(vertices, normals, indices)
	pass


static func polished_profile_and_lens_opening_test() -> void:
	var plate := BlackRubiksCube.ObsidianPlate.build()
	var bezel := BlackRubiksCube.ObsidianPlate.build_bezel()
	assert(plate.get_aabb().end.z < bezel.get_aabb().end.z)
	for mesh: ArrayMesh in [plate, bezel]:
		var arrays := mesh.surface_get_arrays(0)
		var vertices := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var normals := arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var indices := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		var nearest := INF
		for i: int in vertices.size():
			var v := vertices[i]
			nearest = minf(nearest, Vector2(v.x, v.y).length())
			assert(normals[i].is_normalized())
		assert(is_equal_approx(nearest, 0.136) if mesh == bezel else is_zero_approx(nearest))
		check_face_winding(vertices, normals, indices)
	pass


static func iris_covers_every_tangent_test() -> void:
	const Plate := BlackRubiksCube.ObsidianPlate
	var iris := Plate.build_iris().surface_get_arrays(0)
	var pins := iris[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	assert(pins.size() == Plate.LEAVES * Plate.LEAF_VERTICES)
	check_face_winding(iris[Mesh.ARRAY_VERTEX], iris[Mesh.ARRAY_NORMAL], iris[Mesh.ARRAY_INDEX])
	for i: int in Plate.LEAVES:
		var start := i * Plate.LEAF_VERTICES
		var next := (i + 1) % Plate.LEAVES * Plate.LEAF_VERTICES
		assert(pins[start + 1].is_equal_approx(pins[next]))
		assert(pins[start + 3].is_equal_approx(pins[next + 2]))
		assert(pins[start + 4].is_equal_approx(pins[start]))
	for i: int in range(101):
		var radius := lerpf(Plate.MIN_APERTURE, Plate.MAX_APERTURE, i * 0.01)
		var corner := Plate.iris_corner(radius)
		var pivot := Vector2.RIGHT * Plate.PIN_RADIUS
		var adjacent := corner.rotated(TAU / Plate.LEAVES)
		assert(is_equal_approx(absf(corner.cross(pivot)) / corner.distance_to(pivot), radius))
		assert(is_equal_approx((corner + adjacent).length() * 0.5, radius))
	pass


static func epicyclic_contact_and_pivots_test() -> void:
	const Train := BlackRubiksCube.Epicyclic
	var arrays := Train.new().build().surface_get_arrays(0)
	check_face_winding(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_NORMAL], arrays[Mesh.ARRAY_INDEX])
	var pivots := arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array
	assert(pivots.size() == arrays[Mesh.ARRAY_VERTEX].size())
	var axes: Dictionary[Vector2, bool] = {}
	for pivot: Vector2 in pivots:
		if pivot.length() > 0.01 and pivot.length() < 0.5:
			assert(absf(pivot.length() - Train.AXLE) < 0.0002)
			axes[pivot] = true
	assert(axes.size() == Train.COUNT)
	assert(pivots.has(Train.YOKE) and pivots.has(Train.INPUT) and pivots.has(Train.FIXED))
	assert(is_equal_approx(Train.AXLE, (Train.ANNULUS - Train.PLANET) * Train.MODULE * 0.5))
	# In the shader a unit tag selects an angular component by dot product.
	# Both the cap and the moving pinion centre must orbit the same point.
	for i: int in range(721):
		var input := TAU * (float(i) / 72.0 - 5.0)
		var angles := Train.angles(input)
		var pair := Vector2(angles.x, angles.y)
		assert(is_equal_approx(pair.dot(Train.INPUT), input))
		for j: int in Train.COUNT:
			var start := TAU * j / Train.COUNT
			var orbit := start + angles.y
			var cap := start + pair.dot(Train.YOKE)
			assert(absf(orbit - cap) < 0.00001)
			var inner := (orbit - input) * Train.SUN + (orbit + PI - start - angles.z) * Train.PLANET
			var outer := orbit * Train.ANNULUS - (orbit - start - angles.z) * Train.PLANET
			assert(absf(wrapf(inner - PI, -PI, PI)) < 0.00015)
			assert(absf(wrapf(outer, -PI, PI)) < 0.00015)
	pass


func aperture_follows_drive_and_tool_test() -> void:
	const Plate := BlackRubiksCube.ObsidianPlate
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	assert(is_equal_approx(effect.aperture, Plate.MIN_APERTURE))
	effect.set_assembly(4.0)
	var running := effect.aperture
	assert(running > Plate.MIN_APERTURE)
	effect.on_tool_execution_start(1, "test", "test", {})
	effect.advance(0.5 / effect.PULSE_RATE, Vector2.ZERO)
	assert(effect.aperture > running and effect.aperture <= Plate.MAX_APERTURE)
	var corner: Vector2 = effect.iris_material.get_shader_parameter("corner")
	assert(corner.is_equal_approx(Plate.iris_corner(effect.aperture)))
	effect.advance(0.6, Vector2.ZERO)
	effect.set_assembly(effect.ASSEMBLY_DURATION)
	assert(is_equal_approx(effect.aperture, Plate.MIN_APERTURE))
	effect.free()
	pass


static func check_face_winding(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array) -> void:
	# Godot's clockwise front-face convention means the mathematical cross product points
	# opposite the authored outward vertex normal. A positive dot exposes the cubie interior.
	for triangle: int in range(0, indices.size(), 3):
		var a := indices[triangle]
		var b := indices[triangle + 1]
		var c := indices[triangle + 2]
		var geometric_normal := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
		var authored_normal := normals[a] + normals[b] + normals[c]
		assert(geometric_normal.dot(authored_normal) < 0.0)
	pass


func transparent_background_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	assert(effect.viewport.transparent_bg)
	assert(effect.environment.background_mode == Environment.BG_CLEAR_COLOR)
	assert(effect.environment.tonemap_mode == Environment.TONE_MAPPER_ACES)
	assert(effect.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	assert(effect.environment.sky != null)
	assert(effect.environment.ssao_enabled)
	assert(effect.get_child_count() == 1)
	assert(effect.get_child(0) is SubViewportContainer)
	assert(effect.container.material is ShaderMaterial)
	var post_material := effect.container.material as ShaderMaterial
	assert(post_material.shader.code.contains("texture(TEXTURE"))
	assert(not post_material.shader.code.contains("texture(screen_texture"))
	assert(not post_material.shader.code.contains("chromatic_shift"))
	var directional_light_count := 0
	for child: Node in effect.viewport.get_children():
		if child is DirectionalLight3D:
			directional_light_count += 1
	assert(directional_light_count == 3)
	effect.free()
	pass


func mechanical_layers_reseat_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var hubs := 0
	for cubie: MeshInstance3D in effect.cubies:
		for plate: MeshInstance3D in cubie.get_children():
			var material := plate.material_override as ShaderMaterial
			if material.get_shader_parameter("hub"):
				hubs += 1
				assert(plate.get_child_count() == 1)
				var bezel := plate.get_child(0) as MeshInstance3D
				var iris := bezel.get_child(0) as MeshInstance3D
				assert(bezel.mesh == BlackRubiksCube.bezel_mesh and bezel.material_override == effect.dial_material)
				assert(iris.mesh == BlackRubiksCube.iris_mesh and iris.material_override == effect.iris_material)
			else:
				assert(plate.get_child_count() == 0)
	assert(hubs == 6)
	var paired_moves := 0
	var moves: Dictionary[Vector3i, bool] = {}
	for step: int in 36:
		effect.begin_layer_turn()
		assert(effect.turning_cubies.size() == 9)
		effect.step_layer_turn(BlackRubiksCube.TURN_DURATION * 0.5)
		var open_joints := 0
		for rotor: MeshInstance3D in effect.rotors:
			if rotor.visible:
				open_joints += 1
				var axis := Vector3(effect.turn_axis)
				assert(rotor.basis.y.normalized().is_equal_approx(axis))
				var pivot := rotor.get_parent() as Node3D
				assert(absf((pivot.position + rotor.position).dot(axis)) > 0.5)
				var pinion := pivot.rotation.dot(axis)
				assert(rotor.get_child_count() == 3)
				var cage := rotor.get_child(2) as MultiMeshInstance3D
				assert(cage.multimesh.instance_count == 36)
				var carrier := cage.get_child(0) as MultiMeshInstance3D
				assert(carrier.multimesh.instance_count == cage.multimesh.instance_count)
				assert(carrier.transform == Transform3D.IDENTITY)
				assert(is_equal_approx((rotor.basis * cage.basis).y.length(), 1.0))
				assert(is_equal_approx(cage.rotation.y, -0.5 * pinion))
				for i: int in 2:
					var deck := rotor.get_child(i) as MeshInstance3D
					var material := deck.material_override as ShaderMaterial
					var outer := signf(deck.position.y) == signf((pivot.position + rotor.position).dot(axis))
					var moving := outer == (effect.turn_layer != 0)
					assert(material.get_shader_parameter("upper") == (deck.position.y > 0.0))
					var gap := effect.clearance + effect.CUBIE_GAP - effect.CUBIE_SIZE
					assert(rotor.scale.is_equal_approx(Vector3.ONE))
					assert(is_equal_approx(material.get_shader_parameter("gap"), gap))
					assert(is_equal_approx(absf(deck.position.y), gap * effect.THRUST_FACE))
					assert(is_equal_approx(material.get_shader_parameter("relative_angle"), -pinion if moving else pinion))
					assert(is_equal_approx(deck.rotation.y, 0.0 if moving else -pinion))
		var paired := not effect.counter_cubies.is_empty()
		if paired:
			paired_moves += 1
			assert(effect.counter_cubies.size() == 9)
			assert(effect.counter_pivot.position == -effect.turn_pivot.position)
			assert(effect.counter_pivot.basis.is_equal_approx(effect.turn_pivot.basis.inverse()))
		assert(open_joints == (2 if effect.turn_layer == 0 or paired else 1))
		var move := Vector3i(effect.turn_axis.max_axis_index(), effect.turn_layer, effect.turn_direction)
		moves[move] = true
		effect.step_layer_turn(BlackRubiksCube.TURN_DURATION * 0.5)
		assert(not effect.turn_active)
		assert(effect.turn_pivot.transform == Transform3D.IDENTITY)
		assert(effect.counter_pivot.transform == Transform3D.IDENTITY)
		assert(not effect.rotors[0].visible and not effect.rotors[1].visible)
		var occupied: Dictionary[Vector3i, bool] = {}
		var plates := 0
		for cubie: MeshInstance3D in effect.cubies:
			var coordinate := effect.cubie_coordinates[cubie.get_instance_id()]
			assert(cubie.get_parent() == effect.cube)
			assert(cubie.position == Vector3(coordinate) * BlackRubiksCube.CUBIE_GAP)
			assert(cubie.basis.determinant() == 1.0)
			occupied[coordinate] = true
			for plate: MeshInstance3D in cubie.get_children():
				var normal := cubie.basis * plate.basis.z.normalized()
				assert(is_equal_approx(normal.dot(Vector3(coordinate)), 1.0))
				plates += 1
		assert(occupied.size() == 27 and plates == 54)
	assert(moves.size() == 18)
	assert(paired_moves > 0)
	effect.free()
	pass


func bearing_opens_before_twist_and_darkens_on_lock_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	effect.begin_layer_turn()
	effect.advance(0.06, Vector2.ZERO)
	assert(effect.turn_pivot.position.y > 0.0 and effect.turn_pivot.basis.is_equal_approx(Basis.IDENTITY))
	for frame: int in 12:
		effect.advance(0.05, Vector2.ZERO)
	var rotation := effect.turn_pivot.rotation.y
	assert(rotation > 0.0 and rotation < PI * 0.5)
	for surface: ShaderMaterial in effect.plate_materials.values():
		var joint: Vector4 = surface.get_shader_parameter("joint")
		assert(is_equal_approx(joint.x, effect.turn_pivot.position.y))
		assert(joint.z == 1.0 and joint.w == 0.0)
	assert(is_equal_approx(effect.dial_material.get_shader_parameter("shaft_angle"), effect.drift_time * 0.45 + rotation))
	effect.on_agent_end(1, "")
	for frame: int in 15:
		effect.advance(0.05, Vector2.ZERO)
	assert(not effect.turn_active)
	for surface: ShaderMaterial in effect.plate_materials.values():
		var joint: Vector4 = surface.get_shader_parameter("joint")
		assert(is_zero_approx(joint.x))
	effect.free()
	pass


func close_up_stays_inside_frame_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var slope := tan(deg_to_rad(effect.camera.fov * 0.5))
	# Include the tall centre bezels as well as all corners of both moving layers.
	var bounds := AABB(-Vector3.ONE * 0.53, Vector3.ONE * 1.06)
	for frame: int in 480:
		var look := Vector2(0.5 if frame % 120 < 60 else -0.5, 0.5 if frame % 240 < 120 else -0.5)
		effect.advance(1.0 / 15.0, look)
		if frame % 3 != 0:
			continue
		for piece: MeshInstance3D in effect.cubies:
			var pose := piece.transform
			if piece.get_parent() != effect.cube:
				pose = (piece.get_parent() as Node3D).transform * pose
			pose = effect.camera.transform.affine_inverse() * effect.cube.transform * pose
			for corner: int in 8:
				var point := pose * bounds.get_endpoint(corner)
				assert(maxf(absf(point.x), absf(point.y)) < -point.z * slope)
	effect.free()
	pass


func viewport_fits_short_edge_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.size = Vector2(320, 800)
	effect.build_effect()
	assert(effect.display_size() == Vector2(320, 320))
	assert(effect.container.size == Vector2(640, 640))
	assert(effect.container.scale == Vector2(0.5, 0.5))
	assert(effect.container.position == Vector2(0, 240))
	assert(effect.viewport.msaa_3d == Viewport.MSAA_4X)
	assert(is_equal_approx(effect.viewport.scaling_3d_scale, 2.0))
	effect.size = Vector2(801, 480)
	effect.on_resized()
	assert(effect.display_size() == Vector2(480, 480))
	assert(effect.container.size == Vector2(960, 960))
	assert(is_equal_approx(effect.viewport.scaling_3d_scale, 1.5))
	effect.size = Vector2(1600, 600)
	effect.on_resized()
	assert(effect.container.size == Vector2(600, 600))
	assert(effect.container.scale == Vector2.ONE)
	assert(effect.container.position == Vector2(500, 0))
	assert(effect.viewport.msaa_3d == Viewport.MSAA_4X)
	effect.size = Vector2(1600, 1600)
	effect.on_resized()
	assert(is_equal_approx(effect.viewport.scaling_3d_scale, 1.0))
	effect.free()
	pass


func deployment_retracts_without_changing_permutation_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for move: int in 18:
		effect.begin_layer_turn()
		effect.step_layer_turn(BlackRubiksCube.TURN_DURATION)
		if move % 3 != 2:
			continue
		var saved: Dictionary[int, Transform3D] = {}
		var layout := effect.cubie_coordinates.duplicate()
		for piece: MeshInstance3D in effect.cubies:
			saved[piece.get_instance_id()] = piece.transform
		for phase: float in [0.35, 1.57, 2.40, 3.99, 4.0, 5.3, 6.9]:
			effect.set_assembly(phase)
			assert(effect.gearbox.visible and not effect.center_piece.visible)
			assert(layout[effect.gearbox.spindle.get_instance_id()] == Vector3i(0, 0, 1))
			assert(effect.studio_lights[0].shadow_enabled)
			effect.on_agent_end(1, "")
			for frame: int in 20:
				effect.advance(1.0 / 30.0, Vector2.ZERO)
			assert(not effect.gearbox.visible and effect.center_piece.visible)
			assert(not effect.studio_lights[0].shadow_enabled)
			assert(effect.cube.scale.is_equal_approx(Vector3.ONE))
			assert(effect.cubie_coordinates == layout)
			for piece: MeshInstance3D in effect.cubies:
				assert(piece.transform == saved[piece.get_instance_id()])
			effect.finishing = false
	effect.free()
	pass


func motion_is_frame_rate_independent_test() -> void:
	# Compare quarter-second hitches with 24, 60 and 144 Hz, across all
	# mechanical boundaries, using identical piecewise-constant pointer input.
	const RATES := [4, 24, 60, 144]
	var runs: Array[BlackRubiksCube] = []
	for rate: int in RATES:
		var effect := BlackRubiksCube.new()
		effect.build_effect()
		effect.on_agent_start(1)
		runs.append(effect)
	var base := runs[0]
	for tick: int in 88:
		var look := Vector2(0.38 * sin(tick * 0.27), 0.32 * cos(tick * 0.41))
		for i: int in runs.size():
			var run := runs[i]
			var hz: int = RATES[i]
			if tick % 7 == 2:
				run.on_tool_execution_start(1, "test", "test", {})
			for frame: int in (hz >> 2):
				run.advance(1.0 / hz, look)
			assert(base.turn_index == run.turn_index and base.turn_active == run.turn_active)
			assert(absf(base.assembly_time - run.assembly_time) < 0.00001)
			assert(absf(base.turn_elapsed - run.turn_elapsed) < 0.00001)
			assert(absf(base.clutch_angle - run.clutch_angle) < 0.00001)
			assert(base.cube.transform.is_equal_approx(run.cube.transform))
			assert(base.turn_pivot.transform.is_equal_approx(run.turn_pivot.transform))
			assert(is_equal_approx(base.optics.zoom, run.optics.zoom))
			assert(base.optics.aim.distance_to(run.optics.aim) < 0.00001)
			assert(is_equal_approx(base.optics.focus_distance, run.optics.focus_distance))
			assert(absf(base.locks.stroke - run.locks.stroke) < 0.00001)
			assert(base.gearbox.socket.transform.is_equal_approx(run.gearbox.socket.transform))
	for run: BlackRubiksCube in runs:
		run.free()
	pass


func sustained_motion_and_interrupt_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	effect.on_agent_start(1)
	var reveals := 0
	var deployed := false
	for frame: int in 2100:
		effect.advance(1.0 / 30.0, Vector2(0.5, -0.5))
		if effect.gearbox.visible and not deployed:
			reveals += 1
		deployed = effect.gearbox.visible
		assert(not (effect.turn_active and deployed))
		if frame % 61 == 0:
			# A new tool can coincide with the clutch pulse when an assembly closes.
			var expected := 0.0 if effect.pulse_elapsed >= 1.0 else effect.pulse_elapsed
			effect.on_tool_execution_start(1, "test", "test", {})
			assert(is_equal_approx(effect.pulse_elapsed, expected))
	assert(reveals >= 3 and effect.turn_index >= 18)
	effect.on_agent_end(1, "Stop.")
	for frame: int in 20:
		effect.advance(1.0 / 30.0, Vector2.ZERO)
	assert(not effect.turn_active and not effect.gearbox.visible)
	assert(effect.counter_cubies.is_empty() and effect.turning_cubies.is_empty())
	effect.free()
	pass


func preview_shots_and_zoom_test() -> void:
	const Preview := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.gd")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var panel := Control.new()
	panel.size = Vector2(840, 480)
	tree.root.add_child(panel)
	var scene := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn").instantiate() as Preview
	panel.add_child(scene)
	assert(scene.effect.is_processing())
	var viewport := scene.effect.viewport
	scene.show_shot(Preview.Shot.BEARING)
	assert(not scene.effect.is_processing() and scene.effect.counter_cubies.size() == 9)
	scene.show_shot(Preview.Shot.DRIVE)
	assert(scene.effect.gearbox.visible and is_equal_approx(scene.effect.gearbox.engaged, 1.0))
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_UP
	scroll.pressed = true
	scroll.position = panel.size * 0.5 + Vector2(120, -60)
	scene._unhandled_input(scroll)
	assert(is_equal_approx(scene.zoom, 1.25))
	assert(scene.focus.is_equal_approx(Vector2(0.05, 0.025)))
	assert(scene.effect.camera.projection == Camera3D.PROJECTION_FRUSTUM)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(500, 500)
	scene._unhandled_input(drag)
	assert(scene.focus.is_equal_approx(Vector2(-0.1, 0.1)))
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_SPACE
	scene._unhandled_input(key)
	assert(scene.effect.is_processing())
	scene.show_shot(Preview.Shot.PLAY)
	assert(scene.get_child_count() == 1)
	assert(scene.effect.viewport == viewport and not scene.effect.gearbox.visible)
	assert(scene.effect.cubie_coordinates == scene.home)
	for piece: MeshInstance3D in scene.effect.cubies:
		assert(piece.basis == Basis.IDENTITY)
		assert(piece.position == Vector3(scene.home[piece.get_instance_id()]))
	assert(scene.focus.is_zero_approx() and scene.zoom == 1.0)
	assert(scene.effect.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	panel.free()
	pass


func inspection_crank_reverses_and_holds_test() -> void:
	const Preview := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.gd")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var scene := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn").instantiate() as Preview
	tree.root.add_child(scene)
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_5
	scene._unhandled_input(key)
	var e := scene.effect
	assert(scene.mode == Preview.Shot.INSPECT and not e.is_processing() and not scene.is_processing())
	var initial := e.assembly_time
	var drive := e.gearbox.socket.transform
	var lens := e.cube.basis
	key.keycode = KEY_SPACE
	scene._unhandled_input(key)
	assert(scene.is_processing())
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(-0.125 * e.display_size().x, 0.0)
	scene._unhandled_input(drag)
	assert(not scene.is_processing())
	assert(is_equal_approx(e.assembly_time, initial - 1.0))
	assert(e.gearbox.jaws[0].position.x > 0.0 and is_zero_approx(e.gearbox.angle))
	drag.relative *= -1
	scene._unhandled_input(drag)
	assert(is_equal_approx(e.assembly_time, initial) and e.gearbox.socket.transform.is_equal_approx(drive))
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	scene._unhandled_input(drag)
	assert(not e.cube.basis.is_equal_approx(lens))
	assert(e.gearbox.socket.transform.is_equal_approx(drive))
	scene.zoom = 2.0
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.shift_pressed = true
	scene._unhandled_input(drag)
	assert(scene.focus.x < 0.0 and is_equal_approx(e.assembly_time, initial))
	scene.seek_drive(-0.001)
	assert(not e.gearbox.visible and e.assembly_time > 7.9)
	key.keycode = KEY_RIGHT
	scene._unhandled_input(key)
	assert(e.assembly_time < 0.01 and not e.gearbox.visible)
	scene.show_shot(Preview.Shot.TOUR)
	scene.seek_tour(8.7)
	scene.show_shot(Preview.Shot.INSPECT)
	assert(not scene.tour.lens.visible and is_equal_approx(scene.zoom, 1.0))
	assert(e.gearbox.socket.transform.is_equal_approx(drive) and e.cube.basis.is_equal_approx(lens))
	scene.show_shot(Preview.Shot.PLAY)
	assert(e.is_processing() and not scene.is_processing() and not e.gearbox.visible)
	scene.free()
	pass


func inspection_tracks_a_physical_pin_test() -> void:
	const Preview := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.gd")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var panel := Control.new()
	panel.position = Vector2(33, 50)
	panel.size = Vector2(610, 360)
	panel.scale = Vector2.ONE * 0.84
	tree.root.add_child(panel)
	var scene := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn").instantiate() as Preview
	panel.add_child(scene)
	scene.show_shot(Preview.Shot.INSPECT)
	var e := scene.effect
	var pin := e.gearbox.journals[0]
	var point := e.camera.unproject_position(pin.global_position) / Vector2(e.viewport.size)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.double_click = true
	click.position = scene.get_global_transform_with_canvas() * (e.container.position + point * e.display_size())
	scene._unhandled_input(click)
	assert(scene.tracked == pin)
	scene.dolly.custom_step(1.0)
	assert(is_equal_approx(scene.zoom, 3.25))
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_UP
	scroll.pressed = true
	scene._unhandled_input(scroll)
	assert(is_equal_approx(scene.zoom, 3.25 * 1.25))
	for t: float in [4.2, 2.1, 5.13, 4.7]:
		scene.seek_drive(t)
		var projection := e.camera.unproject_position(pin.global_position) / Vector2(e.viewport.size)
		assert(projection.distance_to(Vector2(0.5, 0.5)) < 0.0001)
	scene.seek_drive(0.0)
	assert(scene.tracked == pin and is_equal_approx(scene.zoom, 1.0))
	scene.seek_drive(2.9)
	assert(scene.tracked == pin and is_equal_approx(scene.zoom, 3.25 * 1.25))
	scene._unhandled_input(click)
	scene.dolly.custom_step(1.0)
	assert(scene.tracked == null and scene.focus.is_zero_approx() and is_equal_approx(scene.zoom, 1.0))
	scene._unhandled_input(click)
	scene.show_shot(Preview.Shot.PLAY)
	assert(scene.tracked == null and scene.dolly == null)
	panel.free()
	pass


static func tour_holds_velocity_through_cuts_test() -> void:
	const Tour := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubeTour.gd")
	const STEP := 0.001
	for track: Array in [Tour.TURN, Tour.STROKE]:
		var previous := 0.0
		for i: int in range(1, track.size()):
			var begin: Vector2 = track[i - 1]
			var end: Vector2 = track[i]
			for j: int in range(1, 121):
				var position := Tour.sample_time(track, lerpf(begin.x, end.x, j / 120.0))
				assert(position > previous and position <= end.y)
				previous = position
			assert(is_equal_approx(previous, end.y))
			if i < track.size() - 1:
				var incoming := (end.y - Tour.sample_time(track, end.x - STEP)) / STEP
				var outgoing := (Tour.sample_time(track, end.x + STEP) - end.y) / STEP
				assert(absf(outgoing - incoming) < 0.002)
	pass


func preview_tour_pause_seek_and_restore_test() -> void:
	const Preview := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.gd")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var panel := Control.new()
	panel.size = Vector2(960, 540)
	tree.root.add_child(panel)
	var scene := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn").instantiate() as Preview
	panel.add_child(scene)
	var e := scene.effect
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_4
	scene._unhandled_input(key)
	assert(scene.is_processing() and not e.is_processing())
	assert(e.container.size == panel.size and scene.material == scene.tour.backdrop)
	var start := e.cube.transform
	var span := scene.tour.span
	var lens := scene.tour.lens
	key.keycode = KEY_SPACE
	scene._unhandled_input(key)
	assert(not scene.is_processing())
	scene.seek_tour(7.0)
	assert(lens.visible and e.turn_active and e.aperture > e.ObsidianPlate.MIN_APERTURE)
	key.keycode = KEY_RIGHT
	scene._unhandled_input(key)
	assert(is_equal_approx(scene.tour.seconds, 7.0 + 1.0 / 60.0))
	scene.seek_tour(21.0)
	assert(lens.visible and e.gearbox.visible and e.gearbox.engaged == 1.0)
	var pose := e.cube.transform
	var drive := e.gearbox.socket.transform
	var camera := e.camera.transform
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := e.viewport.get_texture().get_image()
		assert(image.get_size() == Vector2i(panel.size))
		assert(image.get_pixel(480, 270).a > 0.95)
	scene.seek_tour(10.6)
	assert(e.turn_active and not e.gearbox.visible and e.rotors[1].visible)
	scene.seek_tour(21.0)
	assert(e.cube.transform.is_equal_approx(pose))
	assert(e.gearbox.socket.transform.is_equal_approx(drive))
	assert(e.camera.transform.is_equal_approx(camera))
	scene.seek_tour(34.1)
	assert(e.turn_active and e.rotors[1].visible and not e.gearbox.visible)
	scene.seek_tour(scene.Tour.DURATION - 0.00001)
	assert(start.is_equal_approx(e.cube.transform))
	assert(is_equal_approx(scene.tour.span, span) and is_zero_approx(e.clearance))
	assert(e.turn_pivot.transform.is_equal_approx(Transform3D.IDENTITY))
	scene.seek_tour(scene.Tour.DURATION)
	assert(scene.tour.seconds == 0.0 and e.cubie_coordinates == scene.home)
	panel.size = Vector2(400, 680)
	assert(e.display_size() == Vector2(400, 400))
	scene.show_shot(Preview.Shot.TOUR)
	scene.seek_tour(17.8)
	assert(lens == scene.tour.lens)
	scene.show_shot(Preview.Shot.PLAY)
	assert(not lens.visible and scene.material == null)
	assert(not scene.is_processing() and e.is_processing())
	assert(is_zero_approx(e.camera.position.x) and is_zero_approx(e.camera.position.y))
	assert(e.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	assert(e.display_size() == Vector2(400, 400) and e.container.position == Vector2(0, 140))
	assert(not e.shadows.visible and e.cubie_coordinates == scene.home)
	panel.free()
	pass


func visible_overlay_lifecycle_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var parent := Control.new()
	parent.size = Vector2(540, 360)
	tree.root.add_child(parent)
	var effect := VisualControl.create_effect(VisualControl.Type.BLACK_RUBIKS_CUBE) as BlackRubiksCube
	parent.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	assert(effect.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	assert(effect.environment.sky.sky_material == null)
	assert(effect.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(not effect.gearbox.visible)
	effect.set_assembly(2.3)
	assert(effect.gearbox.visible)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(effect.environment.sky.sky_material is ShaderMaterial)
		await RenderingServer.frame_post_draw
		var image := effect.viewport.get_texture().get_image()
		assert(effect.display_size() == Vector2(360, 360))
		assert(image.get_size() == Vector2i(720, 720))
		assert(image.get_pixel(0, 0).a == 0.0)
		assert(image.get_pixel(360, 360).a > 0.95)
	effect.on_agent_end(1, "")
	effect.advance(0.08, Vector2.ZERO)
	var current := effect.assembly_time
	effect.on_agent_start(2)
	assert(not effect.finishing and effect.assembly_time == current)
	effect.set_visual_visible(false, false)
	assert(effect.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	parent.free()
	pass


func moving_parts_preserve_overlay_alpha_test() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var tree := Engine.get_main_loop() as SceneTree
	var parent := Control.new()
	parent.size = Vector2(640, 512)
	tree.root.add_child(parent)
	var effect := BlackRubiksCube.new()
	parent.add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	# Exercise the actual GPU passes for an open joint, both counter-rotating
	# shoulders and the open gear train. No UI background belongs to this target.
	for pose: int in 3:
		if pose < 2:
			effect.begin_layer_turn()
			effect.step_layer_turn(BlackRubiksCube.TURN_DURATION * 0.5)
		else:
			effect.set_assembly(BlackRubiksCube.ASSEMBLY_DURATION * 0.5)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := effect.viewport.get_texture().get_image()
		assert(image.get_size() == Vector2i(512, 512))
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(511, 0), Vector2i(0, 511), Vector2i(511, 511)]:
			assert(image.get_pixelv(corner).a == 0.0)
		assert(image.get_pixel(256, 256).a > 0.95)
		if pose < 2:
			effect.step_layer_turn(BlackRubiksCube.TURN_DURATION * 0.5)
	parent.free()
	pass


func bearing_window_clearance_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var cage := effect.cages[0]
	var carrier := cage.get_child(0) as MultiMeshInstance3D
	var data := carrier.multimesh.mesh.surface_get_arrays(0)
	var nearest := INF
	var local := Vector3.BACK * Parts.RACE
	for v: Vector3 in data[Mesh.ARRAY_VERTEX]:
		nearest = minf(nearest, local.distance_to(v))
	assert(nearest > Parts.BALL_RADIUS and nearest < Parts.BALL_RADIUS + 0.006)
	for i: int in Parts.BALLS:
		var ball := BlackRubiksCube.bearing_transform(i, Parts.RACE)
		var window := BlackRubiksCube.bearing_transform(i, 0.0)
		assert(ball.origin.is_equal_approx(window * local))
		var next := BlackRubiksCube.bearing_transform(i + 1, Parts.RACE)
		assert(next.origin.distance_to(ball.origin) > 2.0 * Parts.BALL_RADIUS)
		# The headless renderer returns identity for every MultiMesh readback.
		if DisplayServer.get_name() != "headless":
			assert(cage.multimesh.get_instance_transform(i).is_equal_approx(ball))
			assert(carrier.multimesh.get_instance_transform(i).is_equal_approx(window))
	effect.free()
	pass


func thrust_races_follow_independent_decks_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for move: int in 3:
		effect.begin_layer_turn()
		effect.pose_layer_turn(effect.TURN_DURATION * 0.5)
		for i: int in 2:
			var rotor := effect.rotors[i]
			if not rotor.visible:
				continue
			var cage := effect.cages[i]
			var chrome := cage.material_override as ShaderMaterial
			var top_angle: float = chrome.get_shader_parameter("top_angle")
			for j: int in 2:
				var deck := rotor.get_child(j) as MeshInstance3D
				var track := deck.get_child(0) as MeshInstance3D
				assert(track.visible)
				var face := rotor.basis * (deck.transform * (track.transform * (Vector3.BACK * Parts.TRACK_DEPTH)))
				assert(is_equal_approx(face.length(), Parts.CAGE_HALF_WIDTH))
				var travel := deck.rotation.y - cage.rotation.y
				assert(is_equal_approx(travel, top_angle * (j * 2 - 1)))
		effect.step_layer_turn(effect.TURN_DURATION)
	effect.free()
	pass


static func machined_surface_winding_test() -> void:
	var box := BlackRubiksCube.Gearbox.new()
	box.Parts.new().mesh(&"Retainer")
	for part: ArrayMesh in box.Parts.cache.values():
		var data := part.surface_get_arrays(0)
		var vertices := data[Mesh.ARRAY_VERTEX] as PackedVector3Array
		var normals := data[Mesh.ARRAY_NORMAL] as PackedVector3Array
		var indices := data[Mesh.ARRAY_INDEX] as PackedInt32Array
		assert(vertices.size() > 0 and vertices.size() == normals.size())
		check_face_winding(vertices, normals, indices)
	box.free()
	pass


static func guide_threads_and_wall_clearance_test() -> void:
	const Box := BlackRubiksCube.Gearbox
	const Parts := Box.Parts
	var box := Box.new()
	var sockets := box.end_plates.multimesh
	assert(sockets.instance_count == box.slides.size() * 2)
	var casting := sockets.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var nut := box.bushings[0].mesh.get_aabb()
	# In the wall frame X points back down the cubie, Y spans both rods.
	# The casting must clear the whole slide nut as it retracts into the block.
	for point: Vector3 in casting:
		var in_slot := absf(point.y) < maxf(nut.end.y, -nut.position.y)
		if in_slot:
			assert(point.x < 0.44 - nut.end.z)
	for i: int in range(65):
		box.pitch = Vector2.ONE + Box.SPAN * Vector2(i / 64.0, 1.0 - i / 64.0)
		box.extend_guides()
		for j: int in box.slides.size():
			var shaft := box.screws[j].transform
			var slide := box.slides[j].transform
			assert(shaft.basis.y.is_equal_approx(slide.basis.x.normalized()))
			for side: int in 2:
				var k := j * 2 + side
				var block := box.bushings[k].transform
				var offset := shaft.affine_inverse() * (block * Vector3(0, 0, 0.275))
				assert(absf(offset.x) + absf(offset.z) < 0.00001)
				var travel := absf(offset.y) - 0.239
				var phase := -TAU * travel / Parts.SCREW_PITCH
				var lead := slide.basis.orthonormalized() * Basis(Vector3.BACK, -PI * 0.5)
				# Convert angular error back into linear travel. With a
				# short pitch one float ULP in the slide can span many in angle.
				var phase_error := shaft.basis.x.angle_to((lead * Basis(Vector3.UP, phase)).x)
				assert(phase_error * Parts.SCREW_PITCH / TAU < 0.000001)
				if DisplayServer.get_name() != "headless":
					var wall := sockets.get_instance_transform(k)
					assert(wall.basis.z.is_equal_approx(block.basis.x * -1.0))
					assert(is_equal_approx(wall.origin.z, 1.0))
					var seat := absf((wall.origin - slide.origin).dot(wall.basis.z))
					assert(seat > sockets.mesh.get_aabb().end.z)
	box.free()
	pass


func scroll_captures_jaws_before_drive_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	var slot := Parts.scroll_profile(true, 0.006)
	for frame: int in range(65):
		var time := lerpf(1.66, 1.845, frame / 64.0)
		effect.set_assembly(time)
		for jaw: MeshInstance3D in box.jaws:
			var pin := jaw.transform * Vector3(Parts.FOLLOWER, 0, 0.35)
			var in_slot := jaw.basis.inverse() * (box.scroll.transform.affine_inverse() * pin)
			# Probe the full pin, including the curved ends of each pocket.
			for i: int in 24:
				var bound := Vector2(in_slot.x, in_slot.y) + Vector2.from_angle(i * TAU / 24) * Parts.PIN_RADIUS
				assert(Geometry2D.is_point_in_polygon(bound, slot))
			assert(is_zero_approx(box.angle))
		var closing := box.scroll.rotation.z
		effect.set_assembly(box.DURATION - time)
		assert(is_equal_approx(closing, box.scroll.rotation.z))
	assert(box.jaws[0].position.is_zero_approx())
	effect.free()
	pass


func crankshaft_and_guide_constraints_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	assert(box.rods.size() == 4 and box.pistons.size() == 4 and box.springs.size() == 4)
	assert(box.slides.size() == 8)
	var previous := 0.0
	for frame: int in range(481):
		effect.set_assembly(frame / 60.0)
		if not box.visible:
			continue
		assert(box.sleeve.position == box.spindle.position)
		assert(box.sleeve.basis.is_equal_approx(box.socket.basis))
		assert(box.angle >= previous)
		if box.engaged < 1.0:
			assert(is_zero_approx(box.angle) or is_equal_approx(box.angle, TAU * 2.0))
		if box.angle > 0.0 and box.angle < TAU * 2.0:
			for jaw: MeshInstance3D in box.jaws:
				assert(jaw.position.is_zero_approx())
			assert(is_equal_approx(box.spindle.position.z, 0.51))
		previous = box.angle
		var pitch := box.pitch
		assert(pitch.x >= pitch.y)
		assert(box.stage.transform == Transform3D.IDENTITY)
		if frame == 45:
			assert(pitch.x - pitch.y > 0.3)
		if box.engaged > 0.0:
			assert(pitch.is_equal_approx(Vector2.ONE * box.Parts.EXTENT))
		for i: int in box.slides.size():
			var slide := box.slides[i]
			assert(slide.scale.is_equal_approx(Vector3.ONE))
			var reach := (pitch[(i >> 1) % 2] - 0.94) * 0.5
			for j: int in 2:
				var sign_x := j * 2 - 1
				var shift := maxf(reach - box.Parts.SHOE_HALF, 0.0)
				assert(box.Parts.RAIL_HALF + box.Parts.SHOE_HALF - shift > 0.05)
				var shoe := slide.transform.translated_local(Vector3.RIGHT * (sign_x * shift))
				if DisplayServer.get_name() != "headless":
					assert(box.shoes.get_instance_transform(i * 2 + j).is_equal_approx(shoe))
				var tip := shoe * Vector3(sign_x * box.Parts.SHOE_HALF, 0.0, 0.0)
				var nearest := Vector2(tip.x, tip.y)
				var end := (nearest / pitch).round() * pitch
				assert(is_equal_approx(nearest.distance_to(end), 0.47 - maxf(0.0, box.Parts.SHOE_HALF - reach)))
		for i: int in 2:
			var cam := box.idlers[i].transform * Vector3(box.Parts.CAM, 0.0, box.Parts.PIN_HEIGHT)
			var crosshead := box.plungers[i].position
			assert(cam.is_equal_approx(box.pump_arms[i].position))
			assert(is_zero_approx(crosshead.x))
			assert(crosshead.is_equal_approx(box.pump_arms[i].transform * (Vector3.UP * box.Parts.LINK)))
			assert(absf(crosshead.y) + box.Parts.EYE_RADIUS < box.pump_face)
			assert(absf(crosshead.y) + box.Parts.PLUNGER_END > box.pump_face)
		for i: int in 4:
			var crank := box.cranks[i >> 1]
			var pin := crank.transform * Vector3(box.Parts.THROW, 0, box.Parts.PIN_HEIGHT)
			var wrist := box.pistons[i].position
			assert(pin.is_equal_approx(box.rods[i].position))
			var knee := box.toggles[i].position
			assert(knee.is_equal_approx(box.rods[i].transform * (Vector3.UP * box.Parts.LINK_HALF)))
			assert(wrist.is_equal_approx(box.toggles[i].transform * (Vector3.UP * box.Parts.LINK_HALF)))
			assert(is_equal_approx(absf(wrist.x), box.guide_x))
			assert(is_equal_approx(wrist.distance_to(pin), box.Parts.ROD_LENGTH * cos(box.fold)))
			if box.engaged == 1.0:
				assert(is_zero_approx(box.fold) and is_equal_approx(wrist.x, crank.position.x))
				assert(box.cylinder_seat == box.Parts.SEAT and box.pump_face == box.Parts.PUMP_FACE)
			assert(absf(wrist.y) + box.Parts.PISTON_END > box.cylinder_seat)
			if DisplayServer.get_name() != "headless":
				var ram := box.thimbles.get_instance_transform(i)
				assert(ram.basis.is_equal_approx(box.pistons[i].basis))
				assert(absf((ram * (Vector3.UP * box.Parts.RAM_SLEEVE)).y) > box.cylinder_seat)
				assert(wrist.distance_to(ram.origin) < box.Parts.RAM_STEM - 0.10)
			assert(box.springs[i].scale.y > box.Parts.COILS * box.Parts.WIRE_RADIUS * 2.0)
			var seat := box.springs[i].transform * Vector3.UP
			assert(is_equal_approx(absf(seat.y), box.cylinder_seat))
	assert(is_equal_approx(previous, TAU * 2.0))
	effect.free()
	pass


static func journal_rolls_without_slipping_test() -> void:
	const Box := BlackRubiksCube.Gearbox
	const Parts := Box.Parts
	var box := Box.new()
	var previous: Array[Vector3] = []
	for frame: int in range(481):
		box.drive(Box.phase(frame / 60.0))
		for i: int in 2:
			var journal := box.journals[i]
			var rod := box.rods[2 * i + 1]
			assert(journal.multimesh.instance_count == Parts.JOURNAL_BALLS)
			assert(is_equal_approx(journal.position.x, rod.position.x))
			assert(is_equal_approx(journal.position.y, rod.position.y))
			var angles := Vector3(box.cranks[i].rotation.z, rod.rotation.z, journal.rotation.z)
			if frame == 0:
				previous.append(angles)
				continue
			# The races must cover equal and opposite arcs relative to the cage.
			var last := previous[i]
			var inner := angle_difference(last.x, angles.x) * Parts.JOURNAL_INNER
			var outer := angle_difference(last.y, angles.y) * Parts.JOURNAL_OUTER
			var cage := angle_difference(last.z, angles.z) * Parts.JOURNAL_PITCH
			assert(absf(inner + outer - 2.0 * cage) < 0.000001)
			previous[i] = angles
	box.free()
	pass


func clutch_speed_and_reaction_test() -> void:
	const Box := BlackRubiksCube.Gearbox
	const STEP := 0.001
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	var cruise := TAU * 2.0 / (Box.RUN_TIME * (1.0 - Box.RAMP))
	for i: int in range(161):
		var t := Box.DURATION * i / 160.0
		effect.set_assembly(t)
		var velocity := (Box.phase(t + STEP) - Box.phase(t - STEP)) / (2.0 * STEP)
		assert(absf(velocity / cruise - box.speed_ratio) < 0.00001)
		assert(absf(box.reaction) <= 1.0)
		if box.speed_ratio > 0.0 and box.speed_ratio < 1.0:
			assert(signf(box.reaction) == signf(t - Box.DURATION * 0.5))
		else:
			assert(is_zero_approx(box.reaction))
		assert(is_equal_approx(effect.dial_material.get_shader_parameter("drive"), box.speed_ratio))
	effect.free()
	pass


static func tooth_shoulders_keep_their_width_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	for count: int in [Parts.DRIVE, Parts.CRANK, Parts.IDLER, Parts.TRACK_TEETH]:
		var pitch := Parts.TRACK_MODULE if count == Parts.TRACK_TEETH else Parts.MODULE
		var bevel := Parts.TRACK_CHAMFER if count == Parts.TRACK_TEETH else Parts.TOOTH_CHAMFER
		var outline := Parts.Cut.gear_outline(count, pitch)
		var last := Parts.Cut.inset_at(outline, outline.size() - 1, bevel)
		for i: int in outline.size():
			var shoulder := Parts.Cut.inset_at(outline, i, bevel)
			var offset := outline[i] - shoulder
			# The mitre must stay the same perpendicular distance from
			# both flanks without turning a tooth tip inside out.
			for j: int in [i - 1, (i + 1) % outline.size()]:
				var flank := outline[i].direction_to(outline[j])
				assert(is_equal_approx(absf(offset.cross(flank)), bevel))
			assert(last.angle_to(shoulder) > 0.0)
			last = shoulder
	pass


static func teeth_meet_a_gap_test() -> void:
	const Box := BlackRubiksCube.Gearbox
	const Parts := Box.Parts
	for side: int in 4:
		var line := side * PI * 0.5
		var vertical := side % 2 == 1
		var count := Parts.IDLER if vertical else Parts.CRANK
		var distance := Parts.AUX_AXIS if vertical else Parts.AXLE
		assert(is_equal_approx(distance, (Parts.DRIVE + count) * Parts.MODULE * 0.5))
		for step: int in range(721):
			var input := Box.phase(Box.DURATION * step / 720.0)
			var driven := Box.driven_angle(input, count, PI * 0.5 if vertical else 0.0)
			var phase := (line - input) * Parts.DRIVE + (line + PI - driven) * count
			assert(absf(wrapf(phase - PI, -PI, PI)) < 0.00001)
	pass


func parallel_tool_calls_engage_one_clutch_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	effect.set_assembly(2.4)
	effect.on_tool_execution_start(1, "a", "read", {})
	effect.advance(0.1, Vector2.ZERO)
	var phase := effect.pulse_elapsed
	effect.on_tool_execution_start(2, "b", "read", {})
	assert(effect.pulse_elapsed == phase)
	for frame: int in 30:
		effect.advance(1.0 / 30.0, Vector2.ZERO)
	assert(effect.pulse_elapsed == 1.0 and effect.assembly_time > 3.5)
	assert(effect.clutch_angle > 0.0)
	effect.on_tool_execution_start(3, "c", "read", {})
	assert(effect.pulse_elapsed == 0.0)
	effect.free()
	pass


func sliding_bolts_pair_after_scrambling_test() -> void:
	const Locks := BlackRubiksCube.FaceLocks
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var locks := effect.locks
	assert(locks.centers.size() == 24 and locks.edges.size() == 24)
	var tip := Locks.bolt_mesh.get_aabb().position.x
	assert(tip + Locks.TRAVEL > -effect.CUBIE_SIZE * 0.5)
	assert(1.0 + tip < Locks.keeper_mesh.get_aabb().end.x)
	for move: int in 36:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.turn_cooldown = 0.265
		effect.update_surfaces()
		assert(locks.stroke == 0.0)
		for center: Locks.Mount in locks.centers:
			var axis := center.pose(effect.cube).translated_local(Vector3.RIGHT)
			var matches := 0
			for edge: Locks.Mount in locks.edges:
				if axis.is_equal_approx(edge.pose(effect.cube)):
					matches += 1
			assert(matches == 1)
		effect.step_layer_turn(0.264)
		effect.update_surfaces()
		assert(locks.stroke > 0.99 and not effect.turn_active)
		effect.begin_layer_turn()
		effect.pose_layer_turn(effect.TURN_DURATION * 0.46)
		effect.update_surfaces()
		assert(locks.stroke == 1.0 and effect.clearance > 0.25)
		if DisplayServer.get_name() != "headless":
			for i: int in locks.edges.size():
				var guide := locks.edges[i].pose(effect.cube)
				var bolt := guide.translated_local(Vector3.RIGHT * Locks.TRAVEL)
				assert(locks.bolts.get_instance_transform(i).is_equal_approx(bolt))
		effect.step_layer_turn(effect.TURN_DURATION)
	effect.free()
	pass


func live_gate_and_focus_follow_the_drive_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var lens := effect.optics
	for cycle: int in 6:
		effect.turn_index = cycle * 6 + 1
		effect.update_pointer_rotation(1.0, Vector2(-0.5, -0.5))
		var previous := Vector2.ZERO
		var last_step := Vector2.ZERO
		var follow_knee := cycle % 3 == 1
		for frame: int in 481:
			effect.set_assembly(frame / 60.0)
			effect.update_optics()
			lens.frame(effect, 1.0 / 60.0)
			assert(lens.aim.distance_to(previous) < 0.0006)
			var shift := lens.aim - previous
			if follow_knee and frame < 100:
				# Measure acceleration as a fraction of the image width.
				var span := 2.0 * effect.camera.near * tan(deg_to_rad(effect.camera.fov * 0.5)) / lens.zoom
				assert(shift.distance_to(last_step) < 0.003 * span)
			last_step = shift
			previous = lens.aim
			assert(lens.lens.visible and lens.focus_distance > effect.camera.near)
			# The first return follows the bolt, the second follows a folding
			# guide and the third retains the wide view for the entire stroke.
			if frame < (23 if follow_knee else 100) or (frame > 380 and cycle % 3 == 2):
				assert(effect.camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
				assert(lens.aim == Vector2.ZERO and not lens.gate.visible)
			if follow_knee and frame == 80:
				var box := effect.gearbox
				assert(box.guard_opening > 0.5 and box.guard_opening < 1.0)
				assert(box.fold > 0.0 and box.engaged == 0.0)
				assert(lens.zoom > 2.6 and lens.gate.visible)
				# The hinge stays in the shot on either bank while bent.
				var knee := effect.cube.transform * box.toggles[2 * (cycle % 2) + 1].position
				var projected := Vector2(knee.x, knee.y) * effect.camera.near / (effect.camera.position.z - knee.z)
				var radius := effect.camera.near * tan(deg_to_rad(effect.camera.fov * 0.5)) / lens.zoom
				assert(lens.aim.distance_to(projected) < radius * 0.69)
			if frame == 416 and cycle % 3 == 1:
				var stay := effect.gearbox.brace_center - Vector3.UP * 0.287
				var point := effect.cube.transform * stay
				assert(is_equal_approx(lens.zoom, 3.71) and lens.gate.visible)
				assert(is_equal_approx(lens.focus_distance, effect.camera.position.z - point.z))
				assert(lens.aim.is_equal_approx(Vector2(point.x, point.y) * effect.camera.near / lens.focus_distance))
			if frame == 480:
				if cycle % 3 == 0:
					assert(is_equal_approx(lens.zoom, 2.93))
				else:
					assert(lens.aim == Vector2.ZERO and not lens.gate.visible)
			if frame == 240:
				assert(lens.zoom > 3.0 and lens.gate.visible)
				assert(effect.camera.projection == Camera3D.PROJECTION_FRUSTUM)
				var point := effect.cube.transform * effect.gearbox.stage.transform * lens.drive_subject(effect)
				assert(is_equal_approx(lens.focus_distance, effect.camera.position.z - point.z))
				var offset := Vector2(point.x, point.y) * effect.camera.near / lens.focus_distance
				assert(effect.camera.frustum_offset.is_equal_approx(offset))
	effect.free()
	pass


func live_detail_turns_keep_the_mechanism_visible_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for move: int in 36:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.begin_layer_turn()
		effect.pose_layer_turn(effect.TURN_DURATION * 0.5)
		for look: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, 0.5)]:
			effect.update_pointer_rotation(2.0, look)
			effect.advance(0.0, look)
			var lens := effect.optics
			if effect.turn_index % 12 == 3:
				assert(lens.zoom > 4.0 and effect.cube.basis.z.z > 0.70)
				assert(effect.turn_axis.z == 1)
			elif effect.turn_index % 12 == 8:
				assert(lens.zoom > 4.0 and effect.rotors[0].visible)
				assert(effect.turn_axis.x == 1 and absf(effect.cube.basis.x.z) < 0.12)
			else:
				assert(lens.zoom == 1.0 and not lens.gate.visible)
			assert(lens.glass.get_shader_parameter("exposure") == 0.0)
		effect.step_layer_turn(effect.TURN_DURATION)
	effect.free()
	pass


func interrupted_drive_brakes_before_opening_jaws_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for phase: float in [1.72, 2.12, 3.0, 3.97, 4.38, 5.1, 6.52]:
		effect.on_agent_start(1)
		effect.set_assembly(phase)
		effect.advance(0.0, Vector2.ZERO)
		var stop := roundf(effect.gearbox.angle / TAU) * TAU
		var zoom := effect.optics.zoom
		effect.on_agent_end(1, "")
		for frame: int in 82:
			if frame == 14:
				effect.on_agent_start(2)
			effect.advance(1.0 / 120.0, Vector2.ZERO)
			var box := effect.gearbox
			if box.visible and box.engaged < 1.0:
				assert(is_equal_approx(box.angle, stop))
			assert(effect.optics.zoom <= zoom + 0.00001)
			zoom = effect.optics.zoom
		assert(effect.park_time < 0.0 and not effect.finishing)
		assert(not effect.gearbox.visible and effect.assembly_time == effect.ASSEMBLY_DURATION)
		assert(zoom == 1.0 and effect.cube.scale.is_equal_approx(Vector3.ONE))
	effect.free()
	pass


func live_macro_alpha_and_manual_handoff_test() -> void:
	const Preview := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.gd")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var panel := Control.new()
	panel.size = Vector2(780, 540)
	tree.root.add_child(panel)
	var scene := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn").instantiate() as Preview
	panel.add_child(scene)
	var effect := scene.effect
	effect.set_process(false)
	effect.on_agent_start(1)
	effect.advance(6.42, Vector2.ZERO)
	var camera := effect.camera
	var lens := effect.optics
	assert(lens.automatic and lens.lens.visible and lens.gate.visible)
	if DisplayServer.get_name() != "headless":
		for batch: MultiMesh in lens.lock_batches:
			assert(batch.visible_instance_count >= 0 and batch.visible_instance_count < batch.instance_count)
	assert(lens.gate.mouse_filter == Control.MOUSE_FILTER_IGNORE)
	assert(lens.glass.get_shader_parameter("exposure") == 0.0)
	if DisplayServer.get_name() != "headless":
		for side: int in [540, 350, 602]:
			panel.size = Vector2(780, side)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var raw := effect.viewport.get_texture().get_image()
			var end := raw.get_width() - 1
			assert(raw.get_pixel(end >> 1, end >> 1).a >= 0.95)
			for i: int in range(0, end, 13):
				assert(raw.get_pixel(i, 0).a == 0.0 and raw.get_pixel(i, end).a == 0.0)
				assert(raw.get_pixel(0, i).a == 0.0 and raw.get_pixel(end, i).a == 0.0)
	var before := camera.size
	var offset := camera.frustum_offset
	var scroll := InputEventMouseButton.new()
	scroll.button_index = MOUSE_BUTTON_WHEEL_UP
	scroll.pressed = true
	scroll.position = panel.size * 0.5
	scene._unhandled_input(scroll)
	assert(not lens.automatic and not lens.lens.visible and not lens.gate.visible)
	if DisplayServer.get_name() != "headless":
		for batch: MultiMesh in lens.lock_batches:
			assert(batch.visible_instance_count == -1)
	assert(is_equal_approx(camera.size, before / 1.25))
	assert(camera.frustum_offset.is_equal_approx(offset))
	effect.advance(0.125, Vector2.ZERO)
	assert(camera.frustum_offset.is_equal_approx(offset))
	scene.show_shot(Preview.Shot.TOUR)
	assert(not lens.lens.visible and not lens.gate.visible)
	scene.show_shot(Preview.Shot.PLAY)
	assert(lens.automatic and lens.lens.visible and not lens.gate.visible)
	assert(camera.projection == Camera3D.PROJECTION_PERSPECTIVE)
	assert(effect.locks.stroke == 0.0 and effect.is_processing())
	for turn: int in effect.LOCK_TURN:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.begin_layer_turn()
		effect.step_layer_turn(effect.TURN_DURATION)
	effect.turn_cooldown = 0.5 * effect.TURN_PAUSE
	effect.advance(0.0, Vector2.ZERO)
	before = camera.size
	scene._unhandled_input(scroll)
	assert(is_equal_approx(camera.size, before / 1.25))
	assert(not lens.automatic and scene.zoom < Preview.MAX_ZOOM)
	panel.free()
	pass


func lock_stroke_and_camera_release_test() -> void:
	const Locks := BlackRubiksCube.FaceLocks
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for turn: int in effect.LOCK_TURN:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.begin_layer_turn()
		effect.step_layer_turn(effect.TURN_DURATION)
	assert(effect.inspecting_lock())
	var locks := effect.locks
	var previous := Vector2.ZERO
	for i: int in 121:
		effect.turn_cooldown = effect.TURN_PAUSE * (1.0 - float(i) / 120.0)
		effect.advance(0.0, Vector2.ZERO)
		assert(effect.optics.aim.distance_to(previous) < 0.0007)
		previous = effect.optics.aim
		if i == 60:
			assert(locks.stroke == 0.0 and effect.optics.zoom > 6.0)
			assert(effect.shadows.visible)
		if i == 0 or i == 119:
			assert(locks.stroke == 1.0)
		if DisplayServer.get_name() == "headless":
			continue
		for j: int in Locks.COUNT:
			var guide := locks.edges[j].pose(effect.cube)
			var bolt := locks.bolts.get_instance_transform(j)
			var spring := locks.springs.get_instance_transform(j)
			var shoulder := bolt * Vector3(Locks.SHOULDER, 0.0, Locks.PIN_HEIGHT)
			var stop := guide * Vector3(Locks.STOP, 0.0, Locks.PIN_HEIGHT)
			assert(spring.origin.distance_to(shoulder) < 0.00001)
			assert((spring * Vector3.UP).distance_to(stop) < 0.00001)
			assert(spring.basis.y.length() > 2.0 * Locks.WIRE * Locks.WINDS)
	effect.free()
	pass


func stop_at_lock_returns_to_rest_test() -> void:
	for phase: float in [0.035, 0.22, 0.48, 0.643, 0.85]:
		var effect := BlackRubiksCube.new()
		effect.build_effect()
		effect.turn_index = effect.LOCK_TURN
		effect.turn_cooldown = effect.TURN_PAUSE * (1.0 - phase)
		effect.advance(0.0, Vector2.ZERO)
		effect.on_agent_end(12, "")
		for frame: int in 43:
			var zoom := effect.optics.zoom
			var pose := effect.cube.rotation
			effect.advance(1.0 / 60.0, Vector2.ZERO)
			assert(effect.optics.zoom <= zoom + 0.00001)
			assert(effect.cube.rotation.distance_to(pose) < 0.054)
		assert(effect.locks.stroke == 0.0)
		assert(effect.seating_card() == Vector4.ZERO)
		assert(effect.optics.zoom == 1.0 and not effect.optics.gate.visible)
		effect.free()
	pass


func index_dogs_disengage_before_rotation_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	assert(Parts.DOG_WIDTH < Parts.DOG_PITCH)
	for move: int in 9:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.begin_layer_turn()
		var overshoot := 0.0
		var engaged := false
		for tick: int in range(1, 100):
			var t := tick * 0.01
			effect.pose_layer_turn(t * effect.TURN_DURATION)
			var angle := absf(effect.turn_pivot.rotation.dot(Vector3(effect.turn_axis)))
			overshoot = maxf(angle - PI * 0.5, overshoot)
			for rotor: MeshInstance3D in effect.rotors:
				if not rotor.visible:
					continue
				var height := effect.clearance + effect.CUBIE_GAP - effect.CUBIE_SIZE
				var gap := 2.0 * height * effect.THRUST_FACE
				var reach := 0.0
				for i: int in 2:
					var deck := rotor.get_child(i) as MeshInstance3D
					var dogs := deck.get_child(2) as MeshInstance3D
					var live := rotor.basis * deck.basis * dogs.basis
					assert(is_equal_approx(live.z.length(), 1.0))
					var depth := dogs.mesh.get_aabb().end.z - absf(dogs.position.y)
					assert(depth <= gap - Parts.DOG_STOP + 0.000001)
					reach += depth
				if reach > gap:
					assert(is_zero_approx(angle) or is_equal_approx(angle, PI * 0.5))
					engaged = engaged or t > 0.9
				if t >= effect.SPIN_START and t <= effect.INDEXED:
					assert(gap > reach)
		assert(engaged and overshoot > 0.01 and overshoot < 0.013)
		effect.step_layer_turn(effect.TURN_DURATION)
	effect.free()
	pass


func bayonet_key_waits_for_the_rack_test() -> void:
	const Locks := BlackRubiksCube.FaceLocks
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var locks := effect.locks
	effect.turn_index = effect.LOCK_TURN
	assert(is_equal_approx(Locks.PINION_TEETH * Locks.RACK_PITCH, TAU * Locks.PITCH_RADIUS))
	var engaged := 0
	var released := 0
	var travel := 0
	for f: int in 241:
		effect.turn_cooldown = effect.TURN_PAUSE * (1.0 - float(f) / 240.0)
		effect.update_surfaces()
		var pose: Vector4 = effect.plate_materials.values()[0].get_shader_parameter("lock_pose")
		assert(pose.is_equal_approx(Vector4(locks.withdrawal.x, locks.withdrawal.y, locks.release_key, locks.key_turn)))
		assert(locks.key_turn >= locks.release_key)
		if locks.release_key < 1.0:
			assert(locks.withdrawal == Vector2.ZERO)
			engaged += 1
		if locks.withdrawal == Vector2.ONE * Locks.TRAVEL:
			released += 1
		if locks.withdrawal.x != locks.withdrawal.y:
			travel += 1
		if DisplayServer.get_name() == "headless":
			continue
		for i: int in Locks.COUNT:
			var local := locks.edges[i].pose(effect.cube).affine_inverse()
			var wheel := local * locks.pinions.get_instance_transform(i)
			var bolt := local * locks.bolts.get_instance_transform(i)
			assert(wheel.origin.is_equal_approx(Locks.AXLE))
			var turn := bolt.origin.x / Locks.PITCH_RADIUS
			assert(wheel.basis.is_equal_approx(Basis(Vector3.BACK, turn)))
			var key := locks.centers[i].pose(effect.cube).affine_inverse() * locks.keys.get_instance_transform(i)
			assert(is_equal_approx(key.origin.x, Locks.KEY_X))
			assert(key.basis.is_equal_approx(Basis(Vector3.BACK, -PI * 0.5 * locks.key_turn)))
			if not locks.withdrawal.is_zero_approx():
				var tip := key.origin.z + locks.keys.mesh.get_aabb().position.z
				assert(tip > 0.040)
	assert(engaged > 0 and released > 0 and travel > 0)
	effect.free()
	pass


func folding_guides_and_barrels_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	assert(box.stays.instance_count == 24 and box.hinges.instance_count == 44)
	assert(box.tubes.instance_count == 16 and box.collars.instance_count == 32)
	for frame: int in range(1, 120):
		var phase := frame / 60.0
		effect.set_assembly(phase)
		var reach := box.extension
		var pitch := box.pitch
		assert(reach >= 0.0 and reach <= Parts.TUBE_THROW)
		if frame == 12:
			assert(reach > 0.01 and pitch == Vector2.ONE)
		if frame == 22:
			assert(pitch.x > 1.0 and pitch.y == 1.0)
		effect.set_assembly(box.DURATION - phase)
		assert(is_equal_approx(reach, box.extension) and pitch.is_equal_approx(box.pitch))
		if not box.visible:
			continue
		var span := box.stay_step
		assert(is_equal_approx(span.length(), Parts.STAY_LENGTH))
		for piece: MeshInstance3D in effect.cubies:
			var coord := effect.cubie_coordinates[piece.get_instance_id()]
			if coord.x != 0 or coord.y != 0:
				assert(is_equal_approx(piece.position.z, coord.z * (1.0 + reach)))
		if DisplayServer.get_name() == "headless":
			continue
		# The open shutters hinge on the floor of the same cover. Before
		# they can lift, the spindle ribs already have to fit in the gap.
		for j: int in box.covers.multimesh.instance_count:
			var panel := box.covers.multimesh.get_instance_transform(j)
			var gap := pitch[(j >> 1) % 2] - Parts.CUBIE_SIZE
			assert(box.covers.multimesh.mesh.get_aabb().end.z + 0.0225 < gap)
			for k: int in Parts.VANES:
				var blade := box.vanes.get_instance_transform(j * Parts.VANES + k)
				var pivot := Parts.VANE_AXIS + Vector3.UP * (k * Parts.VANE_PITCH)
				assert(blade.origin.is_equal_approx(panel * pivot))
				assert(blade.basis.x.is_equal_approx(panel.basis.x))
				var envelope := panel.inverse() * blade * box.vanes.mesh.get_aabb()
				assert(envelope.end.z + 0.0225 < gap)
				if frame == 12:
					assert(blade.basis.is_equal_approx(panel.basis))
				if frame == 94:
					assert(acos(blade.basis.y.dot(panel.basis.y)) > 1.0)
		for i: int in box.tubes.instance_count:
			var tube := box.tubes.get_instance_transform(i)
			var inner := box.collars.get_instance_transform(i * 2)
			var outer := box.collars.get_instance_transform(i * 2 + 1)
			assert(inner.basis.z.is_equal_approx(-outer.basis.z))
			assert((tube.origin - (inner.origin + outer.origin) * 0.5).length() < 0.00001)
			assert(inner.origin.distance_to(outer.origin) > Parts.COLLAR_DEPTH * 2.0)
		for bank: int in 4:
			var guide := box.hinges.get_instance_transform(bank * box.HINGES)
			for j: int in Parts.STAY_BAYS:
				var pin := bank * box.HINGES + j * 3
				var cross := box.hinges.get_instance_transform(pin + 2)
				for k: int in 2:
					var bar := box.stays.get_instance_transform(2 * (bank * Parts.STAY_BAYS + j) + k)
					assert(is_equal_approx(bar.basis.determinant(), 1.0))
					var raised := guide.basis.z * (k * 2 - 1) * Parts.STAY_OFFSET
					assert(bar.origin.is_equal_approx(cross.origin + raised))
					for endpoint: int in 2:
						var axle := box.hinges.get_instance_transform(pin + endpoint * 3 + (endpoint + k) % 2)
						var tip := bar * Vector3((endpoint - 0.5) * Parts.STAY_LENGTH, 0, 0)
						assert(tip.is_equal_approx(axle.origin + raised))
	effect.free()
	pass


func hidden_cube_waits_for_first_visible_frame_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var effect := VisualControl.create_effect(VisualControl.Type.BLACK_RUBIKS_CUBE) as BlackRubiksCube
	tree.root.add_child(effect)
	var home := effect.cubie_coordinates.duplicate()
	# A run may be cancelled before the first draw. The queued reflection
	# setup must leave the hidden viewport and the mechanism at rest.
	effect.on_agent_start(1)
	effect.set_visual_visible(true, false)
	effect.set_visual_visible(false, false)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	await tree.process_frame
	assert(effect.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(effect.environment.sky.sky_material == null)
	assert(effect.turn_index == 0 and effect.drift_time == 0.0 and not effect.gearbox.visible)
	assert(effect.cubie_coordinates == home)
	effect.on_agent_start(2)
	effect.set_visual_visible(true, false)
	assert(effect.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	assert(effect.locks.stroke == 0.0 and effect.center_piece.visible)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		assert(effect.environment.sky.sky_material != null)
	effect.free()
	pass


func visible_exit_waits_for_the_last_pin_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var panel := Control.new()
	panel.size = Vector2(384, 384)
	tree.root.add_child(panel)
	for cycle: int in 3:
		var effect := BlackRubiksCube.new()
		panel.add_child(effect)
		effect.on_agent_start(1)
		effect.set_visual_visible(true, false)
		effect.set_process(false)
		effect.advance(1.09 if cycle == 0 else 5.41, Vector2.ZERO)
		assert(effect.turn_active if cycle == 0 else effect.gearbox.visible)
		effect.on_agent_end(1, "")
		effect.set_visual_visible(false, true)
		assert(effect.fade_after_lock)
		for frame: int in 180:
			if cycle == 2 and frame == 72:
				var time := effect.assembly_time
				effect.on_agent_start(2)
				effect.set_visual_visible(true, false)
				assert(effect.assembly_time == time and not effect.fade_after_lock)
			effect._process(1.0 / 120.0)
			if effect.fade_tween != null:
				assert(cycle != 2 and frame > 80)
				assert(not effect.turn_active and not effect.gearbox.visible)
				assert(effect.park_time < 0.0 and effect.locks.release_key == 0.0)
				assert(effect.locks.withdrawal == Vector2.ZERO and effect.locks.stroke == 0.0)
				assert(effect.seating_card() == Vector4.ZERO)
				break
			assert(effect.visible and effect.modulate.a == 1.0)
		assert((effect.fade_tween == null) == (cycle == 2))
		effect.free()
	panel.free()
	pass


func guard_sections_register_on_both_strokes_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	var previous := Vector2.ZERO
	for frame: int in range(10, 181, 2):
		var t := frame * 0.01
		effect.set_assembly(t)
		var draw := box.shield_travel
		assert(draw.x >= previous.x - 0.000001 and draw.y >= previous.y - 0.000001)
		if t < 0.92:
			assert(draw == Vector2.ZERO)
		if t > 0.94 and t < 1.45:
			assert(draw.y > draw.x)
		if box.engaged > 0.8:
			assert(draw.x + Parts.THROAT > box.pitch.x - 0.5 * Parts.CUBIE_SIZE)
		effect.set_assembly(box.DURATION - t)
		assert(draw.distance_to(box.shield_travel) < 0.00001)
		previous = draw
		if DisplayServer.get_name() == "headless":
			continue
		assert(box.shields.mesh.get_aabb().size.z < Parts.SHIM)
		if box.shields.visible_instance_count == 0:
			assert(draw.x + Parts.THROAT > box.pitch.x - 0.5 * Parts.CUBIE_SIZE)
			continue
		for side: int in 4:
			var seal := box.seals.get_instance_transform(side)
			var corner := box.corners.get_instance_transform(side)
			var apron := box.aprons.get_instance_transform(side)
			assert(seal.basis.is_equal_approx(apron.basis))
			var center := seal * (Vector3.RIGHT * (Parts.THROAT + Parts.SHIELD * 0.5))
			assert(center.is_equal_approx(apron.origin))
			assert(absf(absf(corner.origin.x) - draw.x) < 0.00001)
			if draw == Vector2.ZERO:
				assert(seal.is_equal_approx(corner))
			for row: int in 3:
				var front := box.shields.get_instance_transform(12 * row + side)
				for column: int in range(1, 3):
					var plate := box.shields.get_instance_transform(12 * row + column * 4 + side)
					assert(is_equal_approx(plate.basis.determinant(), 1.0))
					assert(is_equal_approx(front.origin.z - plate.origin.z, Parts.SHIM))
					assert(absf(plate.origin.x - front.origin.x) < Parts.SHIELD)
					front = plate
	effect.free()
	pass


func slow_motion_replays_live_drive_in_both_directions_test() -> void:
	const Preview := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.gd")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	var panel := Control.new()
	panel.size = Vector2(820, 580)
	tree.root.add_child(panel)
	var scene := preload("res://agent/test/visual/black_rubiks_cube/BlackRubiksCubePreview.tscn").instantiate() as Preview
	panel.add_child(scene)
	var slow := scene.effect
	var live := BlackRubiksCube.new()
	panel.add_child(live)
	live.on_agent_start(1)
	live.set_visual_visible(true, false)
	live.set_process(false)
	var key := InputEventKey.new()
	key.pressed = true
	for cue: float in Preview.CUES:
		key.keycode = KEY_6
		scene._unhandled_input(key)
		assert(scene.mode == Preview.Shot.MOTION and scene.is_processing() and not slow.is_processing())
		assert(is_equal_approx(slow.drift_time, cue))
		scene._process(0.025)
		key.keycode = KEY_RIGHT
		scene._unhandled_input(key)
		assert(not scene.is_processing() and is_equal_approx(slow.drift_time, cue + 1.0 / 60.0))
		key.keycode = KEY_LEFT
		scene._unhandled_input(key)
		scene._unhandled_input(key)
		assert(is_equal_approx(slow.drift_time, cue))
		while live.drift_time + 0.0000001 < cue:
			live.advance(minf(1.0 / 24.0, cue - live.drift_time), Vector2.ZERO)
		assert(slow.cubie_coordinates.size() == live.cubie_coordinates.size())
		assert(slow.turn_index == live.turn_index and slow.turn_active == live.turn_active)
		assert(slow.optics.aim.distance_to(live.optics.aim) < 0.00001 and is_equal_approx(slow.optics.zoom, live.optics.zoom))
		assert(slow.cube.transform.is_equal_approx(live.cube.transform))
		assert(slow.turn_pivot.transform.is_equal_approx(live.turn_pivot.transform))
		assert(slow.gearbox.stay_step.is_equal_approx(live.gearbox.stay_step) or not live.gearbox.visible)
		assert(slow.locks.withdrawal.is_equal_approx(live.locks.withdrawal))
		for i: int in slow.cubies.size():
			assert(slow.cubies[i].transform.is_equal_approx(live.cubies[i].transform))
		assert(slow.optics.glass.get_shader_parameter("exposure") == 0.0)
	scene.next_cue()
	assert(is_equal_approx(slow.drift_time, Preview.CUES[0]))
	key.keycode = KEY_R
	scene._unhandled_input(key)
	assert(slow.turn_index == 0 and slow.is_processing() and not scene.is_processing())
	assert(slow.cubie_coordinates == scene.home and not slow.gearbox.visible)
	panel.free()
	pass


func live_bearing_handoff_keeps_focus_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for i: int in effect.LiveOptics.BEARING_TURN:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.begin_layer_turn()
		if i < effect.LiveOptics.BEARING_TURN - 1:
			effect.step_layer_turn(effect.TURN_DURATION)
	effect.pose_layer_turn(effect.TURN_DURATION * 0.92)
	effect.advance(0.0, Vector2.ZERO)
	var caught := false
	var rebound := 0.0
	for frame: int in 153:
		var previous := effect.optics.aim
		var lift := effect.clearance
		var zoom := effect.optics.zoom
		effect.advance(1.0 / 120.0, Vector2.ZERO)
		assert(previous.distance_to(effect.optics.aim) < 0.00035)
		assert(absf(log(zoom / effect.optics.zoom)) < 0.031)
		if effect.turn_active:
			rebound = maxf(rebound, effect.clearance - lift)
			assert(is_equal_approx(absf(effect.turn_pivot.rotation.x), PI * 0.5))
		elif not caught:
			caught = true
			assert(effect.clearance == 0.0 and is_equal_approx(effect.optics.zoom, zoom))
		if caught and not effect.optics.gate.visible:
			break
	assert(caught and rebound > 0.0 and rebound < 0.002)
	assert(not effect.optics.gate.visible)
	effect.free()
	pass


func bearing_stop_releases_the_mount_before_seating_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	const LOOK := Vector2(-0.5, 0.0)
	for takeover: bool in [false, true]:
		effect.on_agent_start(1)
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.turn_index = effect.LiveOptics.BEARING_TURN - 1
		effect.begin_layer_turn()
		effect.pose_layer_turn(0.74889)
		effect.update_pointer_rotation(2.0, LOOK)
		effect.advance(0.0, LOOK)
		assert(effect.optics.zoom > 4.0)
		effect.on_agent_end(1, "Stop.")
		for frame: int in 96:
			if takeover and frame == 27:
				effect.on_agent_start(2)
			var before := effect.cube.quaternion
			effect.advance(1.0 / 120.0, LOOK)
			assert(before.angle_to(effect.cube.quaternion) < 0.035)
		assert(not effect.turn_active and effect.clearance == 0.0)
		assert(not effect.optics.gate.visible and effect.park_time < 0.0)
	effect.free()
	pass


## Inspect both possible crank phases after a stop. The 36:24 ratio
## puts the pin on the opposite side after an odd number of revolutions.
func folding_train_returns_to_its_pocket_test() -> void:
	const Parts := BlackRubiksCube.Gearbox.Parts
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	var parked: Array[Transform3D] = []
	for revolution: int in 2:
		for frame: int in range(228, 8, -1):
			effect.set_assembly(frame / 120.0, revolution * TAU)
			assert(effect.cube.scale.is_equal_approx(Vector3.ONE))
			assert(box.bridge.position == box.socket.position)
			for i: int in 2:
				var wheel := box.cranks[i]
				var gap := absf(wheel.position.x) - Parts.AXLE
				if box.index_return > 0.0 and box.index_return < 1.0:
					assert(gap > 2.0 * Parts.MODULE)
				if gap < -0.00001:
					assert(box.socket.position.z - wheel.position.z > 0.70)
				if absf(box.idlers[i].position.y) < Parts.AUX_AXIS - 0.00001:
					assert(box.socket.position.z - box.idlers[i].position.z > 1.0)
			for i: int in 4:
				var pin := box.rods[i].position
				var knee := box.toggles[i].position
				var wrist := box.pistons[i].position
				assert(is_equal_approx(pin.distance_to(knee), Parts.LINK_HALF))
				assert(is_equal_approx(knee.distance_to(wrist), Parts.LINK_HALF))
				assert(box.springs[i].scale.y > Parts.COILS * Parts.WIRE_RADIUS * 2.0)
		assert(box.fold > 1.0)
		for part: MeshInstance3D in box.cranks + box.idlers + box.pistons + box.toggles + box.rods:
			assert(part.scale.is_equal_approx(Vector3.ONE))
			for vertex: Vector3 in part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var p := (part.transform * vertex).abs()
				assert(p[p.max_axis_index()] < 1.0 + 0.5 * Parts.CUBIE_SIZE)
			if revolution == 0:
				parked.append(part.transform)
			else:
				assert(part.transform.is_equal_approx(parked.pop_front()))
	effect.free()
	pass


func rigid_mounts_follow_direct_seeks_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	var reference: Array[Transform3D] = []
	for time: float in [3.0, 0.2, 1.715, 3.0, 7.78, 8.0, 3.0]:
		effect.set_assembly(time)
		if time != 3.0:
			continue
		assert(is_zero_approx(box.fold))
		assert(box.cranks[1].position.is_equal_approx(Vector3.RIGHT * box.Parts.AXLE))
		assert(box.idlers[1].position.is_equal_approx(Vector3.UP * box.Parts.AUX_AXIS))
		var index := 0
		var capture := reference.is_empty()
		for group: MultiMesh in [box.backplate, box.knuckles, box.thimbles, box.ferrules, box.heads, box.ports, box.saddles, box.tie_sleeves]:
			for i: int in group.instance_count:
				var pose := group.get_instance_transform(i)
				assert(is_equal_approx(pose.basis.determinant(), 1.0))
				if capture:
					reference.append(pose)
				else:
					assert(reference[index].is_equal_approx(pose))
				index += 1
	effect.free()
	pass


static func mount_follows_the_acceleration_ramps_test() -> void:
	const Spring := BlackRubiksCube.Inertia
	# Check the analytic solution against the driven oscillator itself,
	# including the free response after the motor stops accelerating.
	const H := 0.0001
	for tick: int in range(1, 100):
		var t := tick / 40.0
		var x := Spring.ramp(t)
		var before := Spring.ramp(t - H)
		var after := Spring.ramp(t + H)
		var velocity := (after - before) / (2.0 * H)
		var acceleration := (after - 2.0 * x + before) / (H * H)
		var force := (acceleration + 2.0 * Spring.DECAY * velocity) / Spring.STIFFNESS + x
		assert(absf(force - maxf(0.0, 4.0 * t * (1.0 - t))) < 0.0001)
	assert(BlackRubiksCube.mount_roll(0.33) > 0.04)
	assert(BlackRubiksCube.mount_roll(0.69) < -0.04)
	assert(BlackRubiksCube.mount_roll(0.0) == 0.0 and BlackRubiksCube.mount_roll(1.0) == 0.0)
	assert(BlackRubiksCube.turn_angle(0.78) < 0.5 * PI)
	assert(is_equal_approx(BlackRubiksCube.turn_angle(BlackRubiksCube.INDEXED), 0.5 * PI))
	pass


func opposed_layers_cancel_mount_reaction_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for i: int in 2:
		effect.set_assembly(effect.ASSEMBLY_DURATION)
		effect.begin_layer_turn()
		effect.pose_layer_turn(effect.TURN_DURATION * 0.36)
		effect.advance(0.0, Vector2.ZERO)
		if i == 0:
			assert(effect.cube.position.length() > 0.06)
			assert(effect.cube.position.normalized().is_equal_approx(-effect.cube.basis.y))
		else:
			assert(effect.cube.position.is_zero_approx())
			assert(effect.cube.rotation.is_equal_approx(effect.BASE_ROTATION))
		effect.step_layer_turn(effect.TURN_DURATION)
	effect.free()
	pass


static func bolt_rebound_precedes_shear_pin_test() -> void:
	const Locks := BlackRubiksCube.FaceLocks
	for bank: int in 2:
		var hits := 0
		var previous := Locks.TRAVEL
		var kick := 0.0
		for frame: int in 601:
			var position := 1.0 - frame / 600.0
			var distance := Locks.rack_travel(position, bank, true)
			if previous > 0.0 and distance == 0.0:
				hits += 1
			kick = maxf(kick, distance - previous)
			assert(distance >= 0.0 and distance <= Locks.TRAVEL)
			if position <= Locks.KEY_CLEAR:
				assert(distance == 0.0)
			previous = distance
		assert(kick > 0.0 and hits > 0)
	pass


func silvered_plate_reprojects_the_moving_train_test() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var effect := BlackRubiksCube.new()
	tree.root.add_child(effect)
	effect.set_visual_visible(true, false)
	effect.set_process(false)
	var box := effect.gearbox
	var mirror := box.reflection
	var eye := box.reflected_eye
	assert(mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(mirror.find_world_3d() == effect.viewport.find_world_3d())
	assert(eye.cull_mask & box.cranks[0].layers)
	assert((eye.cull_mask & (box.get_node("Backplate") as MultiMeshInstance3D).layers) == 0)
	assert((eye.cull_mask & effect.optics.lens.layers) == 0)
	for t: float in [box.PLATE_SEATED, box.DURATION - box.PLATE_SEATED + 0.001]:
		effect.set_assembly(t)
		assert(box.visible and box.reflectivity == 0.0)
		assert(mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	var initial := PackedByteArray()
	for time: float in [2.71, 2.87]:
		effect.set_assembly(time)
		effect.cube.rotation = Vector3(0.235, 0.406, -0.09)
		effect.update_surfaces()
		assert(mirror.render_target_update_mode == SubViewport.UPDATE_WHEN_PARENT_VISIBLE)
		if DisplayServer.get_name() != "headless":
			for i: int in box.backplate.instance_count:
				var plane := box.backplate.get_instance_transform(i).origin.z + 0.0285
				assert(is_equal_approx(plane, box.GLASS_Z))
		var real := effect.cube.to_local(effect.camera.global_position)
		var virtual := effect.cube.to_local(eye.global_position)
		assert(is_equal_approx(real.z + virtual.z, 2.0 * box.GLASS_Z))
		assert(Vector2(real.x, real.y).is_equal_approx(Vector2(virtual.x, virtual.y)))
		if DisplayServer.get_name() == "headless":
			continue
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		# A point on the physical mirror must sample the same texel from
		# every angle, including shifts of the preview's off-axis lens.
		var projection := eye.get_camera_projection()
		for point: Vector2 in [Vector2.ZERO, Vector2(0.7, -0.98), Vector2(-2.51, 1.95)]:
			var local := eye.to_local(effect.cube.to_global(Vector3(point.x, point.y, box.GLASS_Z)))
			var clip := projection * Vector4(local.x, local.y, local.z, 1.0)
			var uv := Vector2(clip.x, -clip.y) * 0.5 / clip.w + Vector2.ONE * 0.5
			assert(uv.distance_to(Vector2.ONE * 0.5 - point / box.MIRROR_SPAN) < 0.00001)
		var image := mirror.get_texture().get_image()
		assert(image.get_used_rect().get_area() > mirror.size.x * mirror.size.y / 2)
		if initial.is_empty():
			initial = image.get_data()
		else:
			assert(image.get_data() != initial)
	effect.set_visual_visible(false, false)
	effect.set_assembly(3.0)
	assert(mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.set_visual_visible(true, false)
	assert(mirror.render_target_update_mode == SubViewport.UPDATE_WHEN_PARENT_VISIBLE)
	effect.set_assembly(box.DURATION)
	assert(mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	effect.free()
	pass


static func carriage_brakes_within_the_clutch_limit_test() -> void:
	const Spring := BlackRubiksCube.Inertia
	const LIMIT := BlackRubiksCube.Gearbox.ENGAGED
	const DURATION := BlackRubiksCube.PARK_TIME
	const H := 0.00001
	for reach: float in [0.01, 0.52, 1.17, LIMIT - 0.001, LIMIT]:
		for feed: float in [-1.79, 0.0, 0.69, 1.66]:
			var previous := Spring.retract(0.0, DURATION, reach, feed, LIMIT)
			assert(is_equal_approx(previous, reach))
			if reach < LIMIT or feed <= 0.0:
				var next := Spring.retract(H, DURATION, reach, feed, LIMIT)
				assert(absf((next - previous) / H - feed) < 0.001)
			var closing := false
			for tick: int in range(1, 641):
				var slide := Spring.retract(tick * 0.001, DURATION, reach, feed, LIMIT)
				assert(slide >= 0.0 and slide <= LIMIT + 0.000001)
				if closing:
					assert(slide <= previous)
				closing = closing or slide < previous
				previous = slide
			assert(previous == 0.0)
	pass


func interrupted_carriage_retains_its_direction_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for phase: float in [0.68, 7.32]:
		effect.on_agent_start(1)
		effect.set_assembly(phase)
		effect.pulse_elapsed = 0.5
		var pitch := effect.gearbox.pitch.x
		effect.on_agent_end(1, "")
		var speed := effect.carriage_rate() * 1.54
		effect.advance(0.0001, Vector2.ZERO)
		assert(absf((effect.assembly_time - phase) / 0.0001 - speed) < 0.01)
		effect.advance(0.031, Vector2.ZERO)
		assert((effect.gearbox.pitch.x - pitch) * (4.0 - phase) > 0.0)
		effect.advance(effect.PARK_TIME, Vector2.ZERO)
		assert(not effect.gearbox.visible and effect.gearbox.pitch == Vector2.ONE)
		assert(effect.assembly_time == effect.ASSEMBLY_DURATION)
	effect.free()
	pass


func shutter_tracks_folding_knees_and_ways_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	var box := effect.gearbox
	var lens := effect.optics
	var glass := lens.glass
	for direction: float in [1.0, -1.0]:
		effect.set_assembly(4.0)
		lens.update_lens(effect, 0.0)
		assert(not glass.get_shader_parameter("folding"))
		var start := 1.275 if direction > 0.0 else 6.725
		effect.set_assembly(start)
		lens.update_lens(effect, 1.0 / 60.0)
		assert(not glass.get_shader_parameter("folding"))
		var knee := box.toggles[0].position - box.cranks[0].position
		var rail := box.ways[0].position
		effect.set_assembly(start + 0.012)
		lens.update_lens(effect, 1.0 / 60.0)
		assert(glass.get_shader_parameter("folding"))
		var shift: Vector4 = glass.get_shader_parameter("knee_step")
		var way: Vector4 = glass.get_shader_parameter("way")
		var diff := box.toggles[0].position - box.cranks[0].position - knee
		assert(Vector2(shift.x, shift.y).is_equal_approx(Vector2(diff.x, diff.y)))
		assert(is_equal_approx(way.z, rail.y - box.ways[0].position.y))
		assert(is_equal_approx(way.w, box.ways[0].position.z - rail.z))
		assert(way.z * direction > 0.0 and way.w * direction > 0.0)
	effect.set_assembly(box.DURATION)
	lens.update_lens(effect, 1.0 / 60.0)
	assert(not glass.get_shader_parameter("folding"))
	effect.free()
	pass


func seating_light_crosses_the_locked_hub_test() -> void:
	var effect := BlackRubiksCube.new()
	effect.build_effect()
	for index: int in [1, effect.LOCK_TURN]:
		effect.turn_index = index
		var peak := 0.0
		for i: int in 61:
			effect.turn_cooldown = effect.TURN_PAUSE * (1.0 - i / 60.0)
			effect.update_surfaces()
			var card := effect.seating_card()
			if card.w == 0.0:
				continue
			assert(effect.locks.stroke == 0.0 and effect.locks.withdrawal == Vector2.ZERO)
			assert(effect.locks.key_turn == 0.0 and effect.locks.release_key == 0.0)
			for surface: ShaderMaterial in [effect.machined, effect.iris_material, effect.dial_material, effect.reduction]:
				assert(card == surface.get_shader_parameter("seating_card"))
			for surface: ShaderMaterial in effect.plate_materials.values():
				assert(card == surface.get_shader_parameter("seating_card"))
			var seat := effect.cube.transform * Vector3(lerpf(-0.91, 0.91, effect.locks.seating), 0.0, 1.492)
			var ray := effect.camera.position.direction_to(seat).bounce(effect.cube.basis.z)
			assert(ray.dot(seat.direction_to(Vector3(card.x, card.y, card.z))) > 0.99999)
			peak = maxf(peak, card.w)
		assert(peak > 0.999)
	effect.free()
	pass
