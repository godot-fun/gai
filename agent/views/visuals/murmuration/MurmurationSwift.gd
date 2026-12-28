extends TextureRect

## A small transparent 3D stage follows the closest bird. The camera and
## individual feather geometry stay at full resolution through a bank.
const Sculpt := preload("res://agent/views/visuals/murmuration/MurmurationSwiftMesh.gd")
const WINGS := preload("res://agent/views/visuals/murmuration/MurmurationSwift.gdshader")
const SHADOW := preload("res://agent/views/visuals/murmuration/MurmurationShadow.gdshader")
const LENS := preload("res://agent/views/visuals/murmuration/MurmurationLens.gdshader")

const CAMERA_Z := 5.8
const FOV := 24.6
const WRIST := Vector3(0.11, 0.44, 0.031)
const SHOULDER := Vector2(0.067, 0.014)

var stroke := Vector4.ZERO
var left := Vector4.ZERO
var right := Vector4.ZERO
var stage := SubViewport.new()
var model := MeshInstance3D.new()
var wings := ShaderMaterial.new()
var lens := ShaderMaterial.new()
var sunlight := SubViewport.new()
var occluder := MeshInstance3D.new()
var shadow := ShaderMaterial.new()
var key := Vector3(0.31, 0.60, 0.736).normalized()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	stage.size = Vector2i(2, 2)
	stage.transparent_bg = true
	stage.own_world_3d = true
	stage.msaa_3d = Viewport.MSAA_4X
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(stage)
	var camera := Camera3D.new()
	camera.position = Vector3(0.0, 0.0, CAMERA_Z)
	camera.fov = FOV
	stage.add_child(camera)
	wings.shader = WINGS
	model.mesh = Sculpt.new().build()
	model.material_override = wings
	stage.add_child(model)
	sunlight.name = "Sunlight"
	sunlight.size = Vector2i(2, 2)
	sunlight.transparent_bg = true
	sunlight.own_world_3d = true
	sunlight.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	stage.add_child(sunlight)
	var projector := Camera3D.new()
	projector.position = camera.position
	projector.set_orthogonal(2.64, 1.0, 10.0)
	sunlight.add_child(projector)
	shadow.shader = SHADOW
	occluder.mesh = model.mesh
	occluder.material_override = shadow
	sunlight.add_child(occluder)
	wings.set_shader_parameter("sun_map", sunlight.get_texture())
	texture = stage.get_texture()
	lens.shader = LENS
	material = lens
	pass


## Waiting for the texture's first draw leaves the previous pass on screen
## for one frame. Wake the two cameras together, even on a paused single step.
func _ready() -> void:
	visibility_changed.connect(on_visibility_changed)
	on_visibility_changed()
	pass


func on_visibility_changed() -> void:
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	pass


func pose(phase: float, power: float, steer: float, seconds: float, bank: float, pitch: float) -> void:
	stroke = Vector4(phase, power, steer, seconds)
	left = joint(-1.0, stroke)
	right = joint(1.0, stroke)
	for surface: ShaderMaterial in [wings, shadow]:
		surface.set_shader_parameter("stroke", stroke)
		surface.set_shader_parameter("left_wing", left)
		surface.set_shader_parameter("right_wing", right)
	model.basis = Basis(Vector3.UP, -pitch) * Basis(Vector3.RIGHT, bank)
	occluder.basis = Basis.looking_at(-key).transposed() * model.basis
	wings.set_shader_parameter("from_sun", occluder.basis)
	wings.set_shader_parameter("light_dir", key)
	pass


## The same joint angles drive the vertex skin and the two wingtip vortices.
static func joint(side: float, cycle: Vector4) -> Vector4:
	var phase := cycle.x + 0.064 * side * cycle.z
	var power := cycle.y
	var flap := sin(phase + 0.141 * cos(phase))
	var lift := 0.117 + 0.10 * cycle.z * side + power * (0.85 * flap + 0.069)
	var curl := -0.127 + power * (0.60 * sin(phase - 1.33) - 0.21 * flap)
	var fold := 0.049 + power * (0.32 * smoothstep(-0.31, 0.97, cos(phase)) - 0.059 * flap)
	var twist := -0.05 - 0.28 * power * cos(phase - 0.41)
	return Vector4(lift, curl, fold, twist)


static func primary_tip(side: float, cycle: Vector4, angles: Vector4, serial: int) -> Vector3:
	var phase := cycle.x + 0.064 * side * cycle.z
	var tip: Vector2 = Sculpt.PRIMARIES[serial]
	var layer := 0.013 * (1.0 - float(serial) / (Sculpt.PRIMARIES.size() - 1))
	var z := 0.019 + 0.033 * sin(tip.y * PI) - 0.030 * tip.y + layer - 0.022
	z += cycle.y * (0.01 * sin(1.31 * serial + 2.0 * phase) - 0.056 * cos(phase - 0.67))
	var p := Vector3(tip.x, tip.y, z) - WRIST
	var hand := smoothstep(0.32, 0.59, tip.y)
	p = p.rotated(Vector3.BACK, hand * angles.z).rotated(Vector3.UP, angles.w).rotated(Vector3.RIGHT, hand * angles.y) + WRIST
	var yz := SHOULDER + (Vector2(p.y, p.z) - SHOULDER).rotated(angles.x)
	return Vector3(p.x, yz.x * side, yz.y)


func wingtip(side: float) -> Vector2:
	var p := model.basis * primary_tip(side, stroke, left if side < 0.0 else right, 0)
	var projected := Vector2(p.x, -p.y) / (2.0 * (CAMERA_Z - p.z) * tan(deg_to_rad(FOV) * 0.5))
	return get_transform() * (size * (Vector2(0.5, 0.5) + projected))

