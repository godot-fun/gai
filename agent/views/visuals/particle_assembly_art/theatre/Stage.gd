extends RefCounted

## A single identity mesh, instanced at different densities. Camera hand-offs
## reuse it across both sides of a cut. Hidden acts issue no drawing commands.
const Performer = preload("Performer.gd")
const SILK: Shader = preload("Silk.gdshader")
const COUNTS := [12000, 24000, 40000, 60000]
const WATER: Shader = preload("Water.gdshader")
const MATTER: Shader = preload("Matter.gdshader")
enum MaterialStudy { INK, BALLOON, POWDER, SYRUP}
const Tapestry = preload("Tapestry.gd")
const BROCADE: Shader = preload("Brocade.gdshader")
const MECHANISM: Shader = preload("Mechanism.gdshader")
const KILN: Shader = preload("Kiln.gdshader")
const PRESS: Shader = preload("Press.gdshader")
const THREAD: Shader = preload("Thread.gdshader")
const FOLIO: Shader = preload("Folio.gdshader")
const IRIS: Shader = preload("Iris.gdshader")
const CENTER := Vector2(600.0, 350.0)
const SHADERS := [SILK, THREAD, WATER, BROCADE, MATTER, MECHANISM, KILN, PRESS, FOLIO, IRIS]
static var prepared := 0
var body := Performer.new()
var canvas: Control
var mesh: MultiMesh
var filament: MultiMesh
var players: Dictionary[Shader, MultiMeshInstance2D] = {}
var center := Vector2.ZERO
var unit := 1.0
var dark := true
var strength := 1.0
var gather := 1.0
var attractor := CENTER
var pulse := 0.0
var tier := 2


func mount(parent: Control, batch: MultiMesh, carrier: MultiMesh = null) -> void:
	canvas = parent
	mesh = batch
	filament = carrier
	if parent.is_inside_tree():
		prepare_materials()
	pass


## Only the first instance pays for pipeline creation. On OpenGL the driver
## defers linking until a real draw. Use a single invisible quad on a separate
## four-pixel viewport and alternate setup and draw frames. No new particles
## are added to the chat and an interrupted load resumes at the next shader.
func prepare_materials() -> void:
	if prepared >= SHADERS.size():
		return
	var gl := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var buffer: SubViewport
	var sample: MultiMeshInstance2D
	if gl:
		buffer = SubViewport.new()
		buffer.size = Vector2i(4, 4)
		buffer.disable_3d = true
		buffer.transparent_bg = true
		buffer.gui_disable_input = true
		buffer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		canvas.add_child(buffer)
		sample = MultiMeshInstance2D.new()
		sample.position = Vector2(2, 2)
		sample.multimesh = MultiMesh.new()
		sample.multimesh.transform_format = MultiMesh.TRANSFORM_2D
		sample.multimesh.mesh = mesh.mesh
		sample.multimesh.instance_count = 1
		sample.multimesh.set_instance_transform_2d(0, Transform2D.IDENTITY)
		buffer.add_child(sample)
	while prepared < SHADERS.size():
		await RenderingServer.frame_post_draw
		if not is_instance_valid(canvas) or not canvas.is_inside_tree() or prepared >= SHADERS.size():
			break
		var index := prepared
		var shader: Shader = SHADERS[index]
		shader.get_rid()
		if gl:
			var material := ShaderMaterial.new()
			material.shader = shader
			material.set_shader_parameter("unit", 1.0)
			material.set_shader_parameter("gather", 1.0)
			material.set_shader_parameter("intensity", 0.0)
			sample.material = material
			await RenderingServer.frame_post_draw
			if not is_instance_valid(buffer) or not buffer.is_inside_tree():
				break
			buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
		prepared = maxi(prepared, index + 1)
	if is_instance_valid(buffer):
		buffer.queue_free()
	pass


func clear() -> void:
	for player: MultiMeshInstance2D in players.values():
		player.visible = false
	pass


func frame(bounds: Rect2, quality: int, night: bool, amount: float, focus: float, energy: float) -> void:
	clear()
	center = bounds.get_center()
	unit = maxf(0.01, minf(bounds.size.x / 1140.0, bounds.size.y / 700.0))
	dark = night
	strength = amount
	gather = focus
	tier = quality
	pulse = energy
	if mesh != null and mesh.visible_instance_count != COUNTS[tier]:
		mesh.visible_instance_count = COUNTS[tier]
		if filament != null:
			filament.visible_instance_count = (tier + 1) * 1000
	pass


func place(shader: Shader, act: int, time: float, offset: Vector2, alpha: float) -> ShaderMaterial:
	if not players.has(shader):
		var node := MultiMeshInstance2D.new()
		node.name = shader.resource_path.get_file().get_basename()
		node.multimesh = filament if shader == THREAD and filament != null else mesh
		var mat := ShaderMaterial.new()
		mat.shader = shader
		node.material = mat
		canvas.add_child(node)
		players[shader] = node
	var player := players[shader]
	player.position = center
	player.visible = strength * alpha > 0.001
	var material := player.material as ShaderMaterial
	material.set_shader_parameter("seconds", time)
	material.set_shader_parameter("act", act)
	material.set_shader_parameter("dark", dark)
	material.set_shader_parameter("unit", unit)
	material.set_shader_parameter("intensity", alpha * strength)
	material.set_shader_parameter("exposure", pow(40000.0 / COUNTS[tier], 0.77) * pow(unit, 0.44))
	material.set_shader_parameter("drift", offset)
	material.set_shader_parameter("attractor", attractor - offset)
	material.set_shader_parameter("gather", gather)
	material.set_shader_parameter("pulse", pulse)
	material.set_shader_parameter("scattering", 0.0061 if tier >= 2 else 0.0)
	return material


func perform(move: Performer.Move, time: float, offset: Vector2 = Vector2.ZERO, alpha: float = 1.0, linked: bool = false, glint: float = -1.0) -> void:
	body.pose(move, time)
	var phase := time
	if move == Performer.Move.WIRE:
		phase = Performer.CYCLE * body.phase
	var material := place(SILK, move, phase, offset, alpha)
	material.set_shader_parameter("loom_glint", glint)
	material.set_shader_parameter("pose", body.joints())
	material.set_shader_parameter("linked", linked)
	if move == Performer.Move.SWORD:
		material.set_shader_parameter("arc", body.trail)
	pass


func impact(time: float, offset: Vector2 = Vector2.ZERO, alpha: float = 1.0, follow: bool = false) -> void:
	var material := place(WATER, 0, time, offset, alpha)
	material.set_shader_parameter("following", follow)
	pass


func matter(kind: MaterialStudy, time: float, offset: Vector2 = Vector2.ZERO, alpha: float = 1.0, linked: bool = false, arrow: Vector2 = Vector2.ZERO) -> void:
	var material := place(MATTER, kind, time, offset, alpha)
	material.set_shader_parameter("arrow", arrow)
	material.set_shader_parameter("linked", linked)
	pass


## Shared contact coordinate for the inbound bead and the outbound strand.
static func shuttle(time: float) -> Vector4:
	var progress := time / 0.75
	var part := fposmod(progress, 1.0)
	var dir := 1.0 if floori(progress) % 2 == 0 else -1.0
	var u := smoothstep(0.035, 0.93, part)
	if dir < 0.0:
		u = 1.0 - u
	var x := 641.0 + 798.0 * (u - 0.5)
	var y := 254.0 - 149.0 * (u - 0.5) + 9.0 * sin(15.6 * u + TAU * time / 10.5)
	y += -33.0 + (1.0 - smoothstep(0.0, 0.21, part) + smoothstep(0.7, 1.0, part)) * 16.0 - 8.0 * sin(PI * u)
	return Vector4(x, y, u, dir)


func weave(logbook: Tapestry, time: float, offset: Vector2 = Vector2.ZERO, alpha: float = 1.0, arrive: float = 1.0) -> void:
	var material := place(BROCADE, 0, time, offset, alpha)
	material.set_shader_parameter("needle", shuttle(time))
	material.set_shader_parameter("arrive", arrive)
	material.set_shader_parameter("tension", 1.0 if logbook.last_stream == Tapestry.Dye.THINK else 0.0)
	logbook.bind_to(material)
	pass


func mechanism(watch: bool, time: float, linked: bool = false, alpha: float = 1.0) -> void:
	var material := place(MECHANISM, 1 if watch else 0, time, Vector2.ZERO, alpha)
	material.set_shader_parameter("linked", linked)
	pass


func fire(pottery: bool, time: float) -> void:
	place(KILN, 1 if pottery else 0, time, Vector2.ZERO, 1.0)
	pass


func engrave(type: bool, time: float) -> void:
	place(PRESS, 1 if type else 0, time, Vector2.ZERO, 1.0)
	pass
