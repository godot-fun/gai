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
