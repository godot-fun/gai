extends RefCounted

## Ping-pong RGBA8 textures store positions, velocities and twelve past
## positions per driver. Only the write viewport draws on a given frame.
const STATE: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblyState.gdshader")
const RIBBON: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblyTrails.gdshader")
const SEGMENTS := 12
const PATH_PARAMS := [&"source_points", &"target_points", &"source_motion", &"target_motion", &"correspondence", &"flight_id", &"strand_length", &"point_count"]
const LIVE_PARAMS := [&"clock", &"flow_time", &"morph", &"energy", &"link_energy", &"source_rotation", &"target_rotation"]
var buffers: Array[SubViewport] = []
var passes: Array[ShaderMaterial] = []
var ribbons := MultiMeshInstance2D.new()
var trail_material := ShaderMaterial.new()
var write := 0
var reset := true
var last_frame := -1
var sample_time := 0.0
var last_time := 0.0


func mount(parent: Control, count: int, batch: MultiMesh) -> void:
	for index in range(2):
		var viewport := SubViewport.new()
		viewport.name = "FlowBuffer%d" % index
		viewport.disable_3d = true
		viewport.transparent_bg = true
		viewport.size = Vector2i(count, SEGMENTS * 2 + 4)
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var canvas := ColorRect.new()
		canvas.size = viewport.size
		var mat := ShaderMaterial.new()
		mat.shader = STATE
		mat.set_shader_parameter("segments", SEGMENTS)
		canvas.material = mat
		viewport.add_child(canvas)
		parent.add_child(viewport)
		buffers.append(viewport)
		passes.append(mat)
	ribbons.name = "LightTrails"
	ribbons.multimesh = batch
	trail_material.shader = RIBBON
	trail_material.set_shader_parameter("segments", SEGMENTS)
	ribbons.material = trail_material
	ribbons.visible = false
	parent.add_child(ribbons)
	pass


func bind_path(particles: ShaderMaterial) -> void:
	for mat in passes:
		for param: StringName in PATH_PARAMS:
			mat.set_shader_parameter(param, particles.get_shader_parameter(param))
	pass


func tick(particles: ShaderMaterial, center: Vector2, enabled: bool, trails: bool, interval: float, strength: float) -> void:
	ribbons.visible = enabled and trails and strength > 0.001
	particles.set_shader_parameter("simulated", enabled)
	if not enabled:
		reset = true
		return
	var now: float = particles.get_shader_parameter("clock")
	var frame := Engine.get_process_frames()
	if last_frame != frame:
		var delta := now - last_time
		reset = reset or delta > 0.18 or delta < 0.0
		sample_time += maxf(0.0, delta)
		last_time = now
		last_frame = frame
		write = 1 - write
		buffers[1 - write].render_target_update_mode = SubViewport.UPDATE_DISABLED
		passes[1 - write].set_shader_parameter("previous_state", null)
		var mat := passes[write]
		mat.set_shader_parameter("previous_state", buffers[1 - write].get_texture())
		mat.set_shader_parameter("dt", clampf(delta, 0.0, 0.066))
		mat.set_shader_parameter("record", sample_time >= interval)
		mat.set_shader_parameter("reset", reset)
		sample_time = fmod(sample_time, interval)
		reset = false
	for param: StringName in LIVE_PARAMS:
		passes[write].set_shader_parameter(param, particles.get_shader_parameter(param))
	passes[write].set_shader_parameter("cursor", particles.get_shader_parameter("pointer"))
	passes[write].set_shader_parameter("impulse", particles.get_shader_parameter("pointer_velocity"))
	buffers[write].render_target_update_mode = SubViewport.UPDATE_ONCE
	var latest := buffers[write].get_texture()
	particles.set_shader_parameter("dynamics", latest)
	ribbons.position = center
	var zoom: float = particles.get_shader_parameter("camera_scale")
	var scale_px: float = particles.get_shader_parameter("scale_px")
	trail_material.set_shader_parameter("scale_px", scale_px * zoom)
	trail_material.set_shader_parameter("history", latest)
	trail_material.set_shader_parameter("strength", strength)
	trail_material.set_shader_parameter("tint", particles.get_shader_parameter("target_mid"))
	trail_material.set_shader_parameter("edge", particles.get_shader_parameter("target_shadow"))
	trail_material.set_shader_parameter("dark", particles.get_shader_parameter("dark"))
	pass
