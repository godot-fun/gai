extends RefCounted

## Draw driver particles alone to a depth-weighted radiance map. Three
## reductions and a tent upsample give a soft knee at very different scales.
const COMPOSITE: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblyGlow.gdshader")
const REDUCE: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblyReduce.gdshader")
var viewport := SubViewport.new()
var strokes := MultiMeshInstance2D.new()
var composite := ColorRect.new()
var material := ShaderMaterial.new()
var source: ShaderMaterial
var proxy := ShaderMaterial.new()
var levels: Array[SubViewport] = []
var filters: Array[ShaderMaterial] = []
var feedback := 2
var last_frame := -1
var last_time := -1.0
var reset := true


func mount(parent: Control, particles: ShaderMaterial, batch: MultiMesh) -> void:
	viewport.name = "ParticleRadiance"
	viewport.disable_3d = true
	viewport.transparent_bg = true
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.add_child(strokes)
	parent.add_child(viewport)
	strokes.multimesh = batch
	source = particles
	proxy.shader = particles.shader
	proxy.set_shader_parameter("depth_pass", true)
	strokes.material = proxy
	for index in range(4):
		var level := SubViewport.new()
		level.disable_3d = true
		level.render_target_update_mode = SubViewport.UPDATE_DISABLED
		parent.add_child(level)
		var canvas := ColorRect.new()
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		level.add_child(canvas)
		var filter := ShaderMaterial.new()
		filter.shader = REDUCE
		filter.set_shader_parameter("source", viewport.get_texture() if index == 0 else levels[mini(index - 1, 1)].get_texture())
		canvas.material = filter
		filters.append(filter)
		levels.append(level)
	composite.name = "ScatteredLight"
	composite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.shader = COMPOSITE
	material.set_shader_parameter("radiance", viewport.get_texture())
	material.set_shader_parameter("middle", levels[0].get_texture())
	material.set_shader_parameter("wide", levels[1].get_texture())
	composite.material = material
	parent.add_child(composite)
	pass


func sync(rect: Vector2, origin: Vector2, ratio: float, intensity: float) -> void:
	composite.visible = ratio > 0.0
	source.set_shader_parameter("depth_active", composite.visible)
	if not composite.visible:
		reset = true
		return
	var extent := Vector2i((rect * ratio).ceil()).maxi(2)
	if viewport.size != extent:
		reset = true
		viewport.size = extent
		for i in range(levels.size()):
			var input := extent if i == 0 else levels[mini(i - 1, 1)].size
			levels[i].size = Vector2i(Vector2(input) * 0.5).maxi(2)
			filters[i].set_shader_parameter("texel", Vector2.ONE / Vector2(input))
	strokes.position = origin * Vector2(extent) / rect
	strokes.scale = Vector2(extent) / rect
	source.set_shader_parameter("depth_map", viewport.get_texture())
	source.set_shader_parameter("map_rect", Vector4(origin.x, origin.y, rect.x, rect.y))
	for param: StringName in [&"clock", &"flow_time", &"source_points", &"target_points", &"correspondence",
			&"source_motion", &"target_motion", &"source_rotation", &"target_rotation", &"morph", &"flight_id",
			&"source_view", &"target_view", &"handover", &"handoff_point",
			&"point_count", &"strand_length", &"simulated", &"dynamics", &"camera_scale", &"scale_px", &"dark",
			&"source_mid", &"target_mid", &"source_shadow", &"target_shadow", &"source_highlight", &"target_highlight",
			&"energy", &"flash", &"lens_focus", &"release", &"stop_fade", &"celebration", &"pointer", &"pointer_velocity",
			&"dive", &"dive_focus", &"warmth", &"link_energy", &"scan", &"layer_count"]:
		proxy.set_shader_parameter(param, source.get_shader_parameter(param))
	var frame := Engine.get_process_frames()
	if last_frame != frame:
		last_frame = frame
		var now: float = source.get_shader_parameter("clock")
		var dt := now - last_time
		last_time = now
		feedback = 5 - feedback
		# A second sync before presentation must not redraw the read buffer
		# with an unbound history texture (white on both GL and Vulkan).
		levels[5 - feedback].render_target_update_mode = SubViewport.UPDATE_DISABLED
		filters[5 - feedback].set_shader_parameter("history", null)
		filters[feedback].set_shader_parameter("history", levels[5 - feedback].get_texture())
		filters[feedback].set_shader_parameter("decay", 0.0 if reset or dt <= 0.0 or dt > 0.18 else exp(-dt * 7.5))
		reset = false
	material.set_shader_parameter("atmosphere", levels[feedback].get_texture())
	material.set_shader_parameter("intensity", intensity)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	for i: int in [0, 1, feedback]:
		levels[i].render_target_update_mode = SubViewport.UPDATE_ONCE
	pass
