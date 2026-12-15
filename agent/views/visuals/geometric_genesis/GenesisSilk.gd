extends Sprite2D

## A single orthographic stage for both sides of the handoff. Each instance
## is a separate parametric surface. Only the visible patch count changes
## when the components of the next sculpture take over the depth buffer.
const Studio := preload("GenesisStudio.gd")
const SILK := preload("Silk.gdshader")
const OCCLUSION := preload("Occlusion.gdshader")
const VEIL := preload("Veil.gdshader")
const MAX_SAMPLES := 2304
const FIELD := 2.16
const HANDOFF := 0.267

var settled_field := FIELD
var parts := Studio.new()
var world := SubViewport.new()
var loom := MultiMeshInstance3D.new()
var camera := Camera3D.new()
var veil := ShaderMaterial.new()
var occlusion := ShaderMaterial.new()
var current: ShaderMaterial
var previous: ShaderMaterial


func setup(stage: SubViewport, active: ShaderMaterial, departing: ShaderMaterial) -> void:
	current = active
	previous = departing
	current.set_shader_parameter("poses", parts.texture)
	previous.set_shader_parameter("poses", parts.texture)
	world.own_world_3d = true
	world.transparent_bg = true
	world.gui_disable_input = true
	world.handle_input_locally = false
	world.size = Vector2i(2, 2)
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	stage.add_child(world)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.position.z = 4.0
	camera.size = FIELD
	camera.near = 2.6
	camera.far = 5.4
	world.add_child(camera)
	var grid := PlaneMesh.new()
	grid.subdivide_width = 71
	grid.subdivide_depth = 23
	var patches := MultiMesh.new()
	patches.transform_format = MultiMesh.TRANSFORM_3D
	patches.mesh = grid
	patches.instance_count = Studio.CAPACITY
	for i in patches.instance_count:
		patches.set_instance_transform(i, Transform3D.IDENTITY)
	loom.multimesh = patches
	loom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	loom.custom_aabb = AABB(-Vector3.ONE * 1.2, Vector3.ONE * 2.4)
	world.add_child(loom)

	# Shade occluded folds and joints inside the resolved silhouette.
	occlusion.shader = OCCLUSION
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var shade := MeshInstance3D.new()
	shade.mesh = quad
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.material_override = occlusion
	shade.custom_aabb = loom.custom_aabb
	world.add_child(shade)
	veil.shader = VEIL
	material = veil
	texture = world.get_texture()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	show_behind_parent = true
	pass


func sync_palette(night: bool) -> void:
	veil.set_shader_parameter("night", night)
	occlusion.set_shader_parameter("strength", 1.0 if night else 0.62)
	pass


func reset() -> void:
	visible = false
	world.render_target_update_mode = SubViewport.UPDATE_DISABLED
	world.size = Vector2i(2, 2)
	pass


## Align four texture samples with each screen pixel. Fractional downscales
## make fine parallel threads shimmer, especially on slow camera moves.
func fit(radius: float) -> void:
	var span := ceili(radius * FIELD * 0.5) * 2
	var samples := 2 if span * 2 <= MAX_SAMPLES else 1
	world.msaa_3d = Viewport.MSAA_2X if samples == 2 else Viewport.MSAA_4X
	world.size = Vector2i.ONE * mini(span * samples, MAX_SAMPLES)
	settled_field = float(span) / radius
	camera.size = settled_field
	veil.set_shader_parameter("field", camera.size)
	veil.set_shader_parameter("radius", radius)
	pass


func advance(center: Vector2, radius: float, growth: float, lens: float, finish: float,
		flight: MultiMeshInstance2D, old_radius: float, motion: float) -> void:
	var departing := flight.visible and growth < HANDOFF
	var show_silk := departing or (growth >= HANDOFF and finish < 0.61)
	if visible != show_silk:
		visible = show_silk
		world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	if not visible:
		return
	var ink := previous if departing else current
	if loom.material_override != ink:
		loom.material_override = ink
	var shape: Vector4 = ink.get_shader_parameter("sculpture")
	if loom.multimesh.visible_instance_count != int(shape.y):
		loom.multimesh.visible_instance_count = int(shape.y)
	var collapse := smoothstep(0.01, HANDOFF, growth) if departing else 0.0
	parts.compose(shape, motion, 1.0 if departing else growth, collapse)
	parts.upload()
	var opening := smoothstep(HANDOFF, 0.404, growth)
	var fade := 1.0 if departing else opening
	# Leave room for parts which fly outside the compass during a cut.
	# Compensate the projection on the sprite so the image never zooms.
	var margin := 1.04 * collapse if departing else 0.192 * (1.0 - smoothstep(0.391, 0.658, growth))
	var field := settled_field * (1.0 + margin)
	if camera.size != field:
		camera.size = field
		veil.set_shader_parameter("field", field)
	position = flight.position if departing else center
	scale = Vector2.ONE * camera.size * (old_radius if departing else radius) / world.size.x
	ink.set_shader_parameter("release", collapse)
	veil.set_shader_parameter("sculpture", shape)
	veil.set_shader_parameter("release", collapse)
	veil.set_shader_parameter("aperture", maxf(lens, smoothstep(0.24, 0.58, finish)))
	veil.set_shader_parameter("opacity", fade * (1.0 - smoothstep(0.37, 0.61, finish)))
	pass
