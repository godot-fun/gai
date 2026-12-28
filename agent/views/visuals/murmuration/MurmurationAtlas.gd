extends SubViewport

## All individually steered birds share one orthographic stage. A cell is a
## live 3D render, not a frame of a baked animation. Projection into the chat
## happens later, so each silhouette receives the same text protection.
const Swift := preload("res://agent/views/visuals/murmuration/MurmurationSwift.gd")
const COMPANION := preload("res://agent/views/visuals/murmuration/MurmurationCompanion.gdshader")
const COLUMNS := 16
const CELL := 2.68

var paint := ShaderMaterial.new()
var batch := MultiMesh.new()
var poses := PackedVector4Array()
var records: Image
var joints: ImageTexture
var grid := Vector2i.ZERO


func setup(count: int, mesh: ArrayMesh) -> void:
	name = "WingAtlas"
	own_world_3d = true
	transparent_bg = true
	size = Vector2i(2, 2)
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	grid = Vector2i(COLUMNS, ceili(float(count) / COLUMNS))
	var camera := Camera3D.new()
	camera.position.z = Swift.CAMERA_Z
	camera.set_orthogonal(CELL * grid.y, 1.0, 10.0)
	add_child(camera)
	poses.resize(count * 4)
	records = Image.create_empty(4, count, false, Image.FORMAT_RGBAF)
	joints = ImageTexture.create_from_image(records)
	paint.shader = COMPANION
	paint.set_shader_parameter("joints", joints)
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	batch.visible_instance_count = 0
	for i in count:
		var tile := Vector3(i % COLUMNS + 0.5 - 0.5 * grid.x, 0.5 * grid.y - floorf(float(i) / COLUMNS) - 0.5, 0.0)
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, tile * CELL))
	var birds := MultiMeshInstance3D.new()
	birds.multimesh = batch
	birds.material_override = paint
	add_child(birds)
	pass


func _ready() -> void:
	(get_parent() as CanvasItem).visibility_changed.connect(on_visibility_changed)
	on_visibility_changed()
	pass


func on_visibility_changed() -> void:
	var visible := (get_parent() as CanvasItem).is_visible_in_tree()
	render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE if visible else SubViewport.UPDATE_DISABLED
	pass


func layout(unit: float) -> void:
	size = grid * clampi(ceili(unit * 0.088 / 32.0), 2, 6) * 32
	pass


func place(i: int, time: float, tag: float, depth: float, heading: float, bank: float, speed: float) -> void:
	var phase := TAU * fposmod(0.618034 * i + tag * 5.7, 1.0)
	var glide := smoothstep(0.64, 0.95, cos(time * 2.08 + phase + tag * 3.9))
	var beat := time * (15.7 + 5.9 * phase / TAU) + phase
	var power := (0.59 + 0.20 * minf(1.0, speed)) * (1.0 - 0.94 * glide)
	var cycle := Vector4(beat, power, bank, time)
	poses[i * 4] = cycle
	poses[i * 4 + 1] = Swift.joint(-1.0, cycle)
	poses[i * 4 + 2] = Swift.joint(1.0, cycle)
	poses[i * 4 + 3] = Vector4(tag, depth, heading, bank)
	pass


func upload(count: int) -> void:
	records.set_data(4, batch.instance_count, false, Image.FORMAT_RGBAF, poses.to_byte_array())
	joints.update(records)
	batch.visible_instance_count = count
	pass
