static func visual_type_is_registered_test() -> void:
	var effect := VisualControl.create_effect(VisualControl.Type.CHROME_BLOB)
	assert(effect is ChromeBlob)
	effect.free()
	pass


## The source's plus is punched out of the dot, so the mark has to be transparent where it crosses.
func mark_texture_carves_the_plus_test() -> void:
	var texture := ChromeBlob.make_mark_texture()
	var image := texture.get_image()
	var size := image.get_width()
	var center := Vector2(size, size) * 0.5
	# 2 px per stage unit at 160 px / 80 units.
	assert(image.get_pixelv(Vector2i(center)).a < 0.02)
	assert(image.get_pixelv(Vector2i(center + Vector2(0.0, 14.0))).a < 0.02)
	assert(image.get_pixelv(Vector2i(center + Vector2(14.0, 0.0))).a < 0.02)
	assert(image.get_pixelv(Vector2i(center + Vector2(0.0, 30.0))).a > 0.98)
	assert(image.get_pixelv(Vector2i(center + Vector2(0.0, 60.0))).a > 0.98)
	# 60 px is 30 stage units: past the 37-unit dot, so the corner stays empty.
	assert(image.get_pixelv(Vector2i(center + Vector2(60.0, 60.0))).a < 0.02)
	pass


static func box_distance_matches_the_rim_test() -> void:
	assert(is_equal_approx(ChromeBlob.box_distance(Vector2.ZERO, Vector2(1.0, 10.0)), -1.0))
	assert(is_equal_approx(ChromeBlob.box_distance(Vector2(0.0, 12.0), Vector2(1.0, 10.0)), 2.0))
	assert(is_equal_approx(ChromeBlob.box_distance(Vector2(3.0, 3.0), Vector2.ONE), sqrt(8.0)))
	pass


## Both dashed rings come out of one multiline: even point pairs, every point on its radius.
static func dashed_rings_cover_the_circle_test() -> void:
	var center := Vector2(300.0, 300.0)
	var radius := ChromeBlob.RingsLayer.DASH_RADIUS_OUTER
	var segments := ChromeBlob.RingsLayer.dash_segments(center, radius)
	assert(segments.size() % 2 == 0)
	var count := segments.size() / 2
	assert(count == int(round(TAU * radius / (ChromeBlob.RingsLayer.DASH_ON + ChromeBlob.RingsLayer.DASH_GAP))))
	var step := TAU / float(count)
	var dash := step * (ChromeBlob.RingsLayer.DASH_ON / (ChromeBlob.RingsLayer.DASH_ON + ChromeBlob.RingsLayer.DASH_GAP))
	for index in count:
		var from := segments[index * 2]
		var to := segments[index * 2 + 1]
		assert(from.is_equal_approx(center + Vector2.from_angle(step * float(index)) * radius))
		assert(to.is_equal_approx(center + Vector2.from_angle(step * float(index) + dash) * radius))
	pass


## The text ring repeats its phrase until the whole circumference is covered.
func text_ring_fills_the_circle_test() -> void:
	var layer := ChromeBlob.TextRingLayer.new()
	layer.build(600.0, Color.WHITE)
	assert(layer.glyphs.size() > 100)
	assert(layer.angles.size() == layer.glyphs.size())
	var circumference := TAU * ChromeBlob.TextRingLayer.TEXT_RADIUS
	var step := chrome_ring_advance(layer)
	assert(step > 0.0)
	assert(float(layer.glyphs.size()) * step >= circumference)
	assert(float(layer.glyphs.size() - 1) * step < circumference)
	var first := layer.glyphs[0]
	# The phrase restarts once the first pass has gone all the way round.
	assert(layer.glyphs[ChromeBlob.TextRingLayer.RING_TEXT.length()] == first)
	layer.free()
	pass


static func chrome_ring_advance(layer: ChromeBlob.TextRingLayer) -> float:
	if layer.glyphs.size() < 2:
		return 0.0
	return (layer.angles[1] - layer.angles[0]) * ChromeBlob.TextRingLayer.TEXT_RADIUS
	pass


func stage_is_square_and_centred_test() -> void:
	var effect := ChromeBlob.new()
	effect.size = Vector2(1200.0, 700.0)
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.layout_stage()
	assert(is_equal_approx(effect.stage.size.x, effect.stage.size.y))
	assert(is_equal_approx(effect.stage.size.x, 700.0 * ChromeBlob.STAGE_FIT))
	assert(effect.stage.position.is_equal_approx(((effect.size - effect.stage.size) * 0.5).floor()))
	assert(effect.rings.size == effect.stage.size)
	assert(effect.text_ring.size == effect.stage.size)
	assert(effect.container.get_parent() == effect.stage)
	assert(is_equal_approx(effect.container.anchor_right, 1.0))
	assert(is_equal_approx(effect.container.anchor_bottom, 1.0))
	assert(effect.rings.get_index() < effect.container.get_index())
	assert(effect.text_ring.get_index() < effect.container.get_index())
	effect.free()
	pass


func scene_matches_the_reference_rig_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.layout_stage()
	assert(effect.viewport.transparent_bg)
	assert(effect.viewport.msaa_3d == Viewport.MSAA_4X)
	assert(effect.environment.background_mode == Environment.BG_CLEAR_COLOR)
	assert(effect.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	assert(effect.environment.tonemap_mode == Environment.TONE_MAPPER_LINEAR)
	assert(effect.environment.sky != null)
	assert(effect.environment.sky.radiance_size == Sky.RADIANCE_SIZE_512)
	var sky_material := effect.environment.sky.sky_material as PanoramaSkyMaterial
	assert(sky_material != null)
	assert(sky_material.panorama.resource_path == ChromeBlob.ENVIRONMENT_PANORAMA)
	assert(is_equal_approx(effect.camera.fov, 75.0))
	assert(effect.camera.position.is_equal_approx(Vector3(0.0, 0.0, 3.0)))
	assert(effect.container.get_child_count() == 1)
	assert(effect.container.get_child(0) == effect.viewport)
	assert(effect.container.material is ShaderMaterial)
	assert(effect.blob.get_parent() == effect.viewport)
	assert(effect.blob.material_override == effect.surface_material)
	assert(effect.surface_material.shader.code.contains("blob_surface"))
	var sphere := effect.blob.mesh as SphereMesh
	assert(is_equal_approx(sphere.radius, ChromeBlob.SPHERE_RADIUS))
	assert(is_equal_approx(sphere.height, ChromeBlob.SPHERE_RADIUS * 2.0))
	assert(sphere.radial_segments == ChromeBlob.SPHERE_SEGMENTS)
	assert(sphere.rings == ChromeBlob.SPHERE_SEGMENTS)
	var directional_lights := 0
	for child: Node in effect.viewport.get_children():
		if child is DirectionalLight3D:
			directional_lights += 1
	assert(directional_lights == 1)
	effect.free()
	pass


## Roughness, metalness, reflectivity and the reflection gain each drift on their own sine.
func material_drift_breathes_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.on_agent_start(1)
	effect.update_surface()
	var roughness_at_zero: float = effect.surface_material.get_shader_parameter("roughness_value")
	assert(is_equal_approx(roughness_at_zero, 0.01))
	assert(is_equal_approx(effect.surface_material.get_shader_parameter("metalness"), 1.0))
	effect.elapsed = 2.0
	effect.update_surface()
	assert(effect.surface_material.get_shader_parameter("roughness_value") != roughness_at_zero)
	assert(effect.surface_material.get_shader_parameter("reflection_gain") != 1.0)
	effect.free()
	pass


## The blob grows in from scale .01 at 1.6/s, spins .005 rad on y per 1/60 s, and its ring turns
## once a minute.
func animation_matches_the_reference_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.on_agent_start(1)
	assert(is_equal_approx(effect.blob.scale.x, 0.01))
	effect.advance(0.25)
	assert(is_equal_approx(effect.blob.scale.x, 0.01 + 1.6 * 0.25))
	effect.advance(1.0)
	assert(is_equal_approx(effect.blob.scale.x, 1.0))
	var spin_y := effect.blob.rotation.y
	var spin_x := effect.blob.rotation.x
	effect.advance(1.0)
	assert(is_equal_approx(effect.blob.rotation.y - spin_y, 0.30))
	assert(is_equal_approx(effect.blob.rotation.x - spin_x, 0.12))
	assert(is_equal_approx(effect.text_ring.rotation, TAU / 60.0 * 2.25))
	effect.free()
	pass


## Agent activity must not touch the shape: a wobble pulse on tool calls reads as a heartbeat.
func tool_calls_do_not_pulse_the_blob_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_environment()
	effect.build_camera()
	effect.build_lights()
	effect.build_blob()
	effect.elapsed = 1.25
	effect.update_surface()
	var before := snapshot_surface(effect)
	effect.on_tool_execution_start(1, "call", "read_file", {})
	effect.on_message_update(1, "a streamed answer", "content")
	effect.update_surface()
	assert(snapshot_surface(effect) == before)
	assert(not effect.surface_material.shader.code.contains("swell"))
	effect.free()
	pass


static func snapshot_surface(effect: ChromeBlob) -> Array:
	var parameters: Array = []
	for name: String in ["blob_time", "roughness_value", "metalness", "reflection_gain", "specular_value"]:
		parameters.append(effect.surface_material.get_shader_parameter(name))
	return parameters


## A chrome blob is nothing but its environment, so the shipped HDRI has to reach the shader as
## float data rather than a clipped 8-bit PNG.
func environment_panorama_is_hdr_test() -> void:
	var texture := load(ChromeBlob.ENVIRONMENT_PANORAMA) as Texture2D
	assert(texture != null)
	var image := texture.get_image()
	assert(image.get_size() == Vector2i(768, 384))
	assert(image.get_format() in [Image.FORMAT_RGBF, Image.FORMAT_RGBAF, Image.FORMAT_RGBH, Image.FORMAT_RGBAH])
	# The warehouse floor fills the lower half and is lit far brighter than the ceiling void.
	var floor := image.get_pixel(384, 300).v
	var ceiling := image.get_pixel(384, 6).v
	assert(floor > ceiling * 2.0)
	pass


## The camera orbits like OrbitControls: drag spins the rig round the origin, pitch stays clamped.
func orbit_drag_spins_the_camera_test() -> void:
	var effect := ChromeBlob.new()
	effect.build_stage()
	effect.build_viewport()
	effect.build_camera()
	effect.layout_stage()
	effect.dragging = true
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = effect.stage.get_global_rect().get_center()
	effect._input(press)
	assert(effect.dragging)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(360.0, 0.0)
	effect._input(motion)
	assert(is_equal_approx(effect.camera.position.length(), ChromeBlob.CAMERA_DISTANCE))
	assert(is_equal_approx(effect.orbit_yaw, -TAU * 0.5))
	motion.relative = Vector2(0.0, 100000.0)
	effect._input(motion)
	assert(is_equal_approx(effect.orbit_pitch, ChromeBlob.PITCH_LIMIT))
	assert(effect.camera.position.y > 0.0)
	# A press outside the stage never starts a drag, so the chat keeps its pointer.
	effect.dragging = false
	press.position = effect.stage.get_global_rect().end + Vector2(20.0, 20.0)
	effect._input(press)
	assert(effect.dragging == false)
	effect.free()
	pass
