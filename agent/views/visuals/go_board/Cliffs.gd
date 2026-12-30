extends SubViewport

## Reusable high-detail relief. The six independent terrain patches share a
## mesh. Rebuild the atlas only when crossing a resolution tier or reopening.
const RELIEF := preload("res://agent/views/visuals/go_board/Cliffs.gdshader")


func _ready() -> void:
	name = "Relief"
	own_world_3d = true
	transparent_bg = true
	size = Vector2i(2, 2)
	gui_disable_input = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 3.0
	camera.position = Vector3(0.0, 0.0, 4.0)
	add_child(camera)
	var grid := PlaneMesh.new()
	grid.subdivide_width = 768
	grid.subdivide_depth = 168
	var pine := MultiMesh.new()
	pine.mesh = QuadMesh.new()
	pine.transform_format = MultiMesh.TRANSFORM_3D
	pine.instance_count = 480
	for index in range(pine.instance_count):
		pine.set_instance_transform(index, Transform3D.IDENTITY)
	pine.custom_aabb = AABB(Vector3(-1.5, -1.5, 0.0), Vector3(3.0, 3.0, 1.0))
	for bank in range(2):
		for layer in range(3):
			var ridge := MeshInstance3D.new()
			var relief := ShaderMaterial.new()
			relief.shader = RELIEF
			relief.set_shader_parameter("bank", float(bank))
			relief.set_shader_parameter("layer", float(layer))
			ridge.mesh = grid
			ridge.material_override = relief
			ridge.custom_aabb = AABB(Vector3(-1.5, -1.5, 0.0), Vector3(3.0, 3.0, 1.0))
			ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(ridge)
			var forest := MultiMeshInstance3D.new()
			var leaves := relief.duplicate() as ShaderMaterial
			leaves.set_shader_parameter("forest", true)
			forest.multimesh = pine
			forest.material_override = leaves
			forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(forest)
	pass


func fit_height(height: float) -> void:
	var resolution := clampi(ceili(height / 480.0) * 1024, 2048, 4096) if height > 0.0 else 2
	if size.x == resolution:
		return
	size = Vector2i.ONE * resolution
	render_target_update_mode = SubViewport.UPDATE_ONCE if height > 0.0 else SubViewport.UPDATE_DISABLED
	pass
