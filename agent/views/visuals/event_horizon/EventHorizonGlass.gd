extends RefCounted

## The live display bends with the primary orbit. Its four shader channels
## are bow, fracture progress, orbital phase and a stable seed for this pass.
const GLINTS := preload("res://agent/views/visuals/event_horizon/eh_glints.gdshader")
const PIECES := 528
const UNLOAD_SECONDS := 0.62
const UNBEND_SECONDS := 0.12
const SETTLE_SECONDS := 1.35
const RETURN_SECONDS := 0.8

var state := Vector4.ZERO
var interaction_delay := 0.0
var grip := 1.0
var release_time := 0.0
var release_from := Vector4.ZERO

var chips: MultiMeshInstance2D
var prism := ShaderMaterial.new()


## The two broad faces of each sliver are parallel. Draw the one facing
## the eye and its three thin side walls. UV.x selects the corner and
## depth, UV.y the face. The shader folds each instance independently.
static func splinter_mesh() -> ArrayMesh:
	var uv := PackedVector2Array([Vector2(1, 0), Vector2(2, 0), Vector2(3, 0)])
	for i in 3:
		var a := i + 1
		var b := (i + 1) % 3 + 1
		for index: int in [a, b, -a, b, -b, -a]:
			uv.append(Vector2(index, a))
	var vertices := PackedVector3Array()
	for code in uv:
		var direction := Vector2.from_angle(absf(code.x) * TAU / 3.0)
		vertices.append(Vector3(direction.x, direction.y, 0.04 * signf(code.x)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func build(world: Texture2D) -> MultiMeshInstance2D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = splinter_mesh()
	batch.instance_count = PIECES
	var rng := RandomNumberGenerator.new()
	rng.seed = 61647
	for i in PIECES:
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
		batch.set_instance_custom_data(i, Color(i, rng.randf(), rng.randf(), rng.randf()))
	prism.shader = GLINTS
	prism.set_shader_parameter("world_tex", world)
	chips = MultiMeshInstance2D.new()
	chips.name = "GlassChips"
	chips.multimesh = batch
	chips.material = prism
	chips.visible = false
	return chips


func project(size: Vector2, center: Vector2, shadow: float, cover: float) -> void:
	chips.visible = state.y > 0.001 and cover > 0.0
	if chips.visible:
		prism.set_shader_parameter("u_glass", state)
		prism.set_shader_parameter("u_size", size)
		prism.set_shader_parameter("u_center", center)
		prism.set_shader_parameter("u_shadow", shadow)
		prism.set_shader_parameter("u_cover", cover)
	pass


static func strain(clock: float, period: float) -> Vector4:
	var orbit := clock / period
	var phase := fposmod(orbit, 1.0)
	# The corners take the load first. Cracks outlive the closest approach,
	# but close before the sheet flattens and a new pattern takes over.
	var bow := smoothstep(0.12, 0.575, phase) * (1.0 - smoothstep(0.666, 0.95, phase))
	if bow <= 0.0:
		return Vector4.ZERO
	var fracture := smoothstep(0.35, 0.622, phase) * (1.0 - smoothstep(0.688, 0.875, phase))
	var seed := fposmod(floorf(orbit) * 0.38196601, 1.0)
	# Vary the stress with the closest approach on this orbit. A grazing
	# pass leaves shorter faults and more of the perimeter attached.
	var depth := smoothstep(-1.0, 0.57, cos(seed * TAU + 0.9))
	return Vector4(bow * lerpf(0.78, 1.0, depth), fracture * lerpf(0.735, 1.0, depth), phase, seed)


## Leave hit testing to the GUI. While someone interacts, the displayed
## pixels return to their actual coordinates. No pointer position is kept.
func relax(immediate := false) -> void:
	interaction_delay = SETTLE_SECONDS
	if immediate:
		grip = 0.0
	pass


func reset() -> void:
	state = Vector4.ZERO
	interaction_delay = 0.0
	grip = 1.0
	if chips != null:
		chips.visible = false
	release_time = 0.0
	release_from = Vector4.ZERO
	pass


func advance(clock: float, period: float, dt: float, enabled: bool, closing: bool) -> Vector4:
	if not enabled:
		reset()
		return state
	if closing:
		# A direct replay can start in the middle of a fracture. Unwind
		# the last visible shape before the film tears off page elements.
		if release_time == 0.0:
			release_from = state
		# Interaction can still arrive during the film's short pre-roll.
		if is_zero_approx(grip):
			release_time = UNLOAD_SECONDS
		var duration := UNBEND_SECONDS if interaction_delay > 0.0 else UNLOAD_SECONDS
		release_time = minf(UNLOAD_SECONDS, release_time + dt * UNLOAD_SECONDS / duration)
		var weight := 1.0 - smoothstep(0.0, UNLOAD_SECONDS, release_time)
		state = attenuate(release_from, weight)
		return state
	release_time = 0.0
	if interaction_delay > 0.0:
		interaction_delay = maxf(0.0, interaction_delay - dt)
		grip = move_toward(grip, 0.0, dt / UNBEND_SECONDS)
	else:
		grip = move_toward(grip, 1.0, dt / RETURN_SECONDS)
	state = attenuate(strain(clock, period), smoothstep(0.0, 1.0, grip))
	return state


static func attenuate(value: Vector4, gain: float) -> Vector4:
	if gain <= 0.0 or value.x == 0.0:
		return Vector4.ZERO
	return Vector4(value.x * gain, value.y * gain, value.z, value.w)
