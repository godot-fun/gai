extends SubViewport

## A private orthographic stage for the animal. A single instanced grid
## resolves the body, paired flukes, pectorals and dorsal fin in depth.
const WHALE_SHADER: Shader = preload("res://agent/views/visuals/sand_dunes/SandWhale.gdshader")
const STARFALL_SHADER: Shader = preload("res://agent/views/visuals/sand_dunes/Starfall.gdshader")
const PART_COUNT := 6
const RAIN_COUNT := 3264
const GRAIN_COUNT := 16384

var stars: SubViewport
var grains := MultiMesh.new()
var dust := ShaderMaterial.new()
var surface := ShaderMaterial.new()


func _ready() -> void:
	name = "SandWhale"
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	size = Vector2i(1792, 896)
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var lens := Camera3D.new()
	lens.position.z = 3.0
	lens.set_orthogonal(1.5, 0.1, 7.0)
	add_child(lens)
	var grid := PlaneMesh.new()
	grid.subdivide_width = 143
	grid.subdivide_depth = 55
	var parts := MultiMesh.new()
	parts.transform_format = MultiMesh.TRANSFORM_3D
	parts.mesh = grid
	parts.instance_count = PART_COUNT
	for i in range(PART_COUNT):
		parts.set_instance_transform(i, Transform3D.IDENTITY)
	var animal := MultiMeshInstance3D.new()
	animal.multimesh = parts
	animal.custom_aabb = AABB(Vector3(-1.5, -1.0, -1.0), Vector3(3.0, 2.0, 2.0))
	animal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.shader = WHALE_SHADER
	animal.material_override = surface
	add_child(animal)
	pass


## The stars use one instanced draw. Their trajectory is evaluated from
## birth time, so jumping to any frame reconstructs the same visible grains.
func setup_starfall(terrain: Texture2D) -> void:
	stars = SubViewport.new()
	stars.name = "Starfall"
	stars.disable_3d = true
	stars.transparent_bg = true
	stars.size = Vector2i(1920, 675)
	stars.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stars)
	grains.transform_format = MultiMesh.TRANSFORM_2D
	grains.mesh = QuadMesh.new()
	grains.instance_count = GRAIN_COUNT
	for i in range(grains.instance_count):
		grains.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var scatter := MultiMeshInstance2D.new()
	scatter.multimesh = grains
	dust.shader = STARFALL_SHADER
	dust.set_shader_parameter("rain_count", float(RAIN_COUNT))
	dust.set_shader_parameter("terrain", terrain)
	dust.set_shader_parameter("atlas", Vector2(stars.size))
	scatter.material = dust
	stars.add_child(scatter)
	pass


func pose(phase: float, elapsed: float, pointer: Vector2, aspect: float) -> void:
	if phase > -3.0 and phase < 22.0:
		surface.set_shader_parameter("phase", phase)
		render_target_update_mode = SubViewport.UPDATE_ONCE
	elif render_target_update_mode != SubViewport.UPDATE_DISABLED:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
	if phase > -2.0 and phase < 25.0:
		var count := GRAIN_COUNT if phase > 12.8 else RAIN_COUNT
		if grains.visible_instance_count != count:
			grains.visible_instance_count = count
		dust.set_shader_parameter("phase", phase)
		dust.set_shader_parameter("elapsed", elapsed)
		dust.set_shader_parameter("pointer", pointer)
		dust.set_shader_parameter("aspect", aspect)
		stars.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif stars.render_target_update_mode != SubViewport.UPDATE_DISABLED:
		stars.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass

