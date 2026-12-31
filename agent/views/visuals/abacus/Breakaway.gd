extends SubViewport

## An independent perspective camera looks through a real sheet at Z=0.
## It sees only the artwork. The text and pointer are restored downstream
## in the window's original coordinates.
const DialMotion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const Prisms := preload("res://agent/views/visuals/abacus/Prisms.gd")
const SURFACE := preload("res://agent/views/visuals/abacus/Glass.gdshader")
## Eye distance and maximum optical push, in short screen dimensions.
const OPTICS := Vector2(0.675, 0.044)
const SHUTTER_SECONDS := 1.0 / 125.0
const MOTION_MASK := 1
const NEAR_MASK := 2
const FAR_MASK := 4
const START := -0.814
const END := 3.21

class Layout extends RefCounted:
	var field: Vector2
	var plates: Array[ArrayMesh] = []

	func _init(aspect: Vector2) -> void:
		field = aspect
		pass

	## Only packed arrays cross the worker boundary. A resize or closing
	## the preview can drop this layout without touching any scene nodes.
	static func build(target: Layout, angle: float) -> void:
		var bounds := target.field
		for side: float in [1.0, -1.0]:
			var data: Array = await ExecutorHelper.async_execute_pooled(func() -> Array: return Prisms.new().build(bounds, angle, side))
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, Prisms.FORMAT)
			mesh.custom_aabb = AABB(Vector3(-16, -16, -10), Vector3(32, 32, 12))
			target.plates.append(mesh)
		pass


static var recent: Layout
var layout: Layout
var pending: Layout
var field := Vector2.ZERO
var bank := 0.0
var camera := Camera3D.new()
var foreground := SubViewport.new()
var velocity := SubViewport.new()
var cameras: Array[Camera3D] = []
var facets := MeshInstance3D.new()
var surface := ShaderMaterial.new()
var requested := false
var enabled := false
var weight := 0.0
var lead := 0


func setup(film: Texture2D) -> void:
	name = "Glass"
	own_world_3d = true
	size = Vector2i(2, 2)
	transparent_bg = true
	gui_disable_input = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	camera.position.z = OPTICS.x
	camera.near = 0.031
	camera.far = 14.0
	camera.cull_mask = FAR_MASK
	add_child(camera)
	cameras.append(camera)
	# All three passes share one mesh and optical centre. Only the fast
	# foreground enters the shutter, leaving the suspended pieces sharp.
	foreground.name = "Foreground"
	foreground.msaa_3d = msaa_3d
	velocity.name = "Shutter"
	for layer: SubViewport in [foreground, velocity]:
		layer.world_3d = find_world_3d()
		layer.size = size
		layer.transparent_bg = true
		layer.gui_disable_input = true
		layer.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(layer)
		var view := Camera3D.new()
		view.position = camera.position
		view.near = camera.near
		view.far = camera.far
		view.cull_mask = NEAR_MASK if layer == foreground else MOTION_MASK
		layer.add_child(view)
		cameras.append(view)
	surface.shader = SURFACE
	surface.set_shader_parameter("painting", film)
	surface.set_shader_parameter("optics", OPTICS)
	surface.set_shader_parameter("travel", DialMotion.TRANSIT - DialMotion.WAVE_START)
	facets.layers = FAR_MASK | NEAR_MASK | MOTION_MASK
	facets.material_override = surface
	facets.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(facets)
	pass


func fit(bounds: Vector2, angle: float) -> void:
	var aspect := bounds / minf(bounds.x, bounds.y)
	if field.is_equal_approx(aspect):
		return
	field = aspect
	bank = angle
	surface.set_shader_parameter("aspect", field)
	for view in cameras:
		view.fov = rad_to_deg(2.0 * atan(0.5 * field.y / OPTICS.x))
	if not requested:
		requested = true
		prepare.call_deferred()
	pass


## Coalesce successive live resize events. While a new aspect is being
## scored, keep the old cut stretched over the sensor to avoid a blank.
func prepare() -> void:
	if not is_inside_tree():
		requested = false
		return
	if pending == null:
		if recent == null or not recent.field.is_equal_approx(field):
			recent = Layout.new(field)
			Layout.build(recent, bank)
		pending = recent
	if pending.plates.size() < 2:
		# The connection dies with the viewport even if a worker outlives it.
		get_tree().process_frame.connect(prepare, CONNECT_ONE_SHOT)
		return
	layout = pending
	pending = null
	facets.mesh = layout.plates[lead]
	surface.set_shader_parameter("sheet", layout.field)
	if not cut_ready():
		prepare.call_deferred()
		return
	requested = false
	pass


func cut_ready() -> bool:
	return layout != null and layout.field.is_equal_approx(field)


func resolution(pixels: Vector2i, active: bool) -> void:
	enabled = active
	if enabled:
		size = pixels
		foreground.size = pixels
		velocity.size = (pixels / 2).max(Vector2i(2, 2))
	else:
		weight = 0.0
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		size = Vector2i(2, 2)
		foreground.size = size
		velocity.size = size
		foreground.render_target_update_mode = SubViewport.UPDATE_DISABLED
		velocity.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass


func prime() -> void:
	if enabled and layout != null:
		render_target_update_mode = SubViewport.UPDATE_ONCE
		foreground.render_target_update_mode = SubViewport.UPDATE_ONCE
		velocity.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


## The camera clock survives the interval where the sculptural clock
## almost stops. Rollback holds both clocks at the last presented frame.
func expose(motion: DialMotion, sensor: Basis, gate: Vector3, eyes: Vector4, heads: Vector4, center: Vector2) -> void:
	var t := motion.cue
	weight = motion.force * (1.0 - smoothstep(2.79, END, t)) if enabled and t > START else 0.0
	if weight <= 0.0 or layout == null:
		weight = 0.0
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		foreground.render_target_update_mode = SubViewport.UPDATE_DISABLED
		velocity.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	lead = 0 if motion.polarity > 0.0 else 1
	if facets.mesh != layout.plates[lead]:
		facets.mesh = layout.plates[lead]
	render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var pulse := motion.shot_age - DialMotion.WAVE_START
	velocity.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if pulse > 0.0 else SubViewport.UPDATE_DISABLED
	foreground.render_target_update_mode = velocity.render_target_update_mode
	var earlier := DialMotion.shot_time(motion.shot_age - SHUTTER_SECONDS)
	surface.set_shader_parameter("exposure", Vector2(t - earlier, SHUTTER_SECONDS))
	surface.set_shader_parameter("beat", Vector4(t, pulse, motion.polarity, motion.dolly))
	surface.set_shader_parameter("sensor", sensor)
	surface.set_shader_parameter("gate", gate)
	surface.set_shader_parameter("eyes", eyes)
	surface.set_shader_parameter("snouts", heads)
	surface.set_shader_parameter("hub", center)
	pass
