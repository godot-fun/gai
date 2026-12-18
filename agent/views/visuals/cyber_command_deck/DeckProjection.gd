extends Node2D

## The local origin is the center of the globe. Its shaded surface and every
## route use the same perspective camera, in screen pixels per Earth radius.
const DeckCamera := preload("DeckCamera.gd")
const DeckStream := preload("DeckStream.gd")
const ALBEDO := preload("albedo.jpg")
const LAND := preload("land_distance.png")
const ELEVATION := preload("elevation.png")
const CLOUDS := preload("cloud_density.png")
const LIGHTS := preload("night_lights.png")
const FIELD := preload("field.gdshader")
const GLOBE := preload("globe.gdshader")
const ROUTES := preload("routes.gdshader")
const FORMATION := preload("formation.gdshader")
const DUST := preload("dust.gdshader")
const LINK := preload("link.gdshader")
const PANEL := preload("module.gdshader")
const PANEL_MARGIN := 24.0
const SEGMENTS := 128
## Illustrative paths only. Pairs of longitude and latitude in degrees.
const PATHS: Array[Vector4] = [
	Vector4(2.4, 48.9, 116.4, 39.9), Vector4(116.4, 39.9, 103.8, 1.3),
	Vector4(103.8, 1.3, 151.2, -33.9), Vector4(139.7, 35.7, 77.2, 28.6),
	Vector4(77.2, 28.6, 36.8, -1.3), Vector4(36.8, -1.3, 18.4, -33.9),
	Vector4(31.2, 30.0, 3.4, 6.5), Vector4(3.4, 6.5, 2.4, 48.9),
	Vector4(2.4, 48.9, 37.6, 55.8), Vector4(37.6, 55.8, 55.3, 25.2),
	Vector4(55.3, 25.2, 103.8, 1.3), Vector4(121.5, 31.2, 139.7, 35.7),
	Vector4(151.2, -33.9, 121.5, 31.2), Vector4(139.7, 35.7, -122.4, 37.8),
	Vector4(-122.4, 37.8, -157.9, 21.3), Vector4(-157.9, 21.3, 174.8, -36.9),
	Vector4(174.8, -36.9, -70.7, -33.4), Vector4(-70.7, -33.4, -46.6, -23.5),
	Vector4(-46.6, -23.5, -74.0, 40.7), Vector4(-74.0, 40.7, -122.4, 37.8),
	Vector4(-99.1, 19.4, -74.0, 4.7), Vector4(-74.0, 40.7, -0.1, 51.5),
	Vector4(-46.6, -23.5, 3.4, 6.5), Vector4(-122.4, 37.8, -99.1, 19.4),
]

var camera := DeckCamera.new()
var previous_camera: DeckCamera
var world := Node2D.new()
var field := ColorRect.new()
var stream := DeckStream.new()
var globe := ColorRect.new()
var formation := MultiMeshInstance2D.new()
var routes := MultiMeshInstance2D.new()
var dust := MultiMeshInstance2D.new()
var links := MultiMeshInstance2D.new()
var link_revision := -1
var panels := MultiMeshInstance2D.new()
var badges := MultiMeshInstance2D.new()
var badge_count := 0
var traces := PackedVector4Array()
var indicators := PackedVector4Array()
var frame := QuadMesh.new()
var materials: Array[ShaderMaterial] = []
var camera_materials: Array[ShaderMaterial] = []
var wave_materials: Array[ShaderMaterial] = []
var result_materials: Array[ShaderMaterial] = []
var returns := PackedVector4Array()
var palette := Color.TRANSPARENT
var paper := false

## Optional screen-space framing for the standalone flyby. The live overlay
## leaves it empty and draws the instrument panel around the globe.
var orbit_frame := Rect2()


func _init() -> void:
	show_behind_parent = true
	returns.resize(CyberCommandDeck.MAX_PODS)
	traces.resize(CyberCommandDeck.MAX_PODS)
	indicators.resize(CyberCommandDeck.MAX_PODS)
	add_child(world)
	add_layer(field, FIELD)
	add_layer(globe, GLOBE)
	globe.material.set_shader_parameter(&"surface_map", ALBEDO)
	globe.material.set_shader_parameter(&"terrain_height", ELEVATION)
	globe.material.set_shader_parameter(&"coast", LAND)
	globe.material.set_shader_parameter(&"cloud_density", CLOUDS)
	globe.material.set_shader_parameter(&"night_lights", LIGHTS)
	# Flow can curl onto the near hemisphere. Its shader clips the far side.
	world.add_child(stream)
	materials.append(stream.material)
	add_routes()
	add_particles(dust, DUST)
	add_particles(formation, FORMATION)
	formation.material.set_shader_parameter(&"coast", LAND)
	var intervals := Vector2(CyberCommandDeck.DEPLOY_SECONDS, CyberCommandDeck.END_SECONDS)
	formation.material.set_shader_parameter(&"shutter", Vector2.ONE * 0.012 / intervals)
	add_instrument(links, LINK)
	add_instrument(panels, PANEL)
	add_instrument(badges, PANEL)
	camera_materials.assign([globe.material, dust.material, formation.material, stream.material, routes.material, links.material, panels.material])
	wave_materials.assign([globe.material, dust.material])
	result_materials.assign([field.material, globe.material, formation.material])
	pass


## The stream, suspended dust and transition grains share a single
## immutable quad buffer. Hidden batches cost no draw calls.
func add_particles(layer: MultiMeshInstance2D, shader: Shader) -> void:
	layer.multimesh = stream.multimesh
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.set_shader_parameter(&"particle_count", layer.multimesh.instance_count)
	materials.append(paint)
	layer.material = paint
	world.add_child(layer)
	pass


## A flight ribbon, arrival, courier and short launch flash per path. Only uniforms change after setup.
func add_routes() -> void:
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for part in 4:
		var segments := SEGMENTS if part == 0 else 1
		for step in segments + 1:
			var pos := float(part * 2) + float(step) / segments
			var i := uv.size()
			uv.append(Vector2(pos, 0.0))
			uv.append(Vector2(pos, 1.0))
			if step != segments:
				indices.append_array(PackedInt32Array([i, i + 1, i + 2, i + 2, i + 1, i + 3]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = uv
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = PATHS.size()
	for i in PATHS.size():
		var ll := PATHS[i] * (PI / 180.0)
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
		batch.set_instance_custom_data(i, Color(ll.x, ll.y, ll.z, ll.w))
	routes.multimesh = batch
	var paint := ShaderMaterial.new()
	paint.shader = ROUTES
	materials.append(paint)
	routes.material = paint
	world.add_child(routes)
	pass


## Panel glass and links each take a single draw. Text and icons stay
## in screen pixels in the parent so resizing never stretches glyphs.
func add_instrument(layer: MultiMeshInstance2D, shader: Shader) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.use_colors = true
	batch.mesh = frame
	batch.instance_count = CyberCommandDeck.MAX_PODS
	batch.visible_instance_count = 0
	layer.multimesh = batch
	if layer == badges:
		layer.material = panels.material
	else:
		var paint := ShaderMaterial.new()
		paint.shader = shader
		materials.append(paint)
		layer.material = paint
	add_child(layer)
	pass


## A path has three legs. Cache both elbows and the two anchors in
## projection space until the viewport or the UI scale changes.
func fit_links(layout: CyberCommandDeck.Layout) -> void:
	if layout.revision == link_revision:
		return
	link_revision = layout.revision
	var starts := PackedVector4Array()
	var ends := PackedVector4Array()
	for slot in CyberCommandDeck.MAX_PODS:
		var path := layout.paths[slot]
		var a := path[0] - layout.center
		var b := path[1] - layout.center
		var c := path[2] - layout.center
		var d := path[3] - layout.center
		starts.append(Vector4(a.x, a.y, b.x, b.y))
		ends.append(Vector4(c.x, c.y, d.x, d.y))
		links.multimesh.set_instance_transform_2d(slot, Transform2D.IDENTITY)
	links.material.set_shader_parameter(&"starts", starts)
	links.material.set_shader_parameter(&"ends", ends)
	links.material.set_shader_parameter(&"socket_radius", layout.radius)
	panels.material.set_shader_parameter(&"ends", ends)
	panels.material.set_shader_parameter(&"contacts", layout.contacts)
	pass


func set_link(pod: CyberCommandDeck.ToolPod, tint: Color, motion: Color) -> void:
	var slot := pod.slot
	traces[slot] = Vector4(0.0, 0.0, pod.execution_span, motion.r)
	indicators[slot] = Vector4.ZERO
	links.multimesh.set_instance_color(slot, tint)
	links.multimesh.set_instance_custom_data(slot, motion)
	pass


## The trace occupies the space between the slot number and the timer.
## Keeping the interval in pixels prevents drawing through either label.
func set_trace(slot: int, left: float, right: float, note: bool) -> void:
	var trace := traces[slot]
	trace.x = left
	trace.y = right
	if note:
		trace.w = -1.0
	traces[slot] = trace
	pass


## Lift the same instrument out of the plate in a second, compact batch.
## A negative radius selects the free disc in the shared material.
func add_badge(pod: CyberCommandDeck.ToolPod, point: Vector2, r: float, tint: Color, flare: float) -> void:
	badges.multimesh.set_instance_transform_2d(badge_count, Transform2D(0.0, point - position))
	badges.multimesh.set_instance_color(badge_count, tint)
	badges.multimesh.set_instance_custom_data(badge_count, Color(pod.execution_span, pod.slot, flare, -r))
	badge_count += 1
	pass


func finish_panels() -> void:
	badges.multimesh.visible_instance_count = badge_count
	if panels.multimesh.visible_instance_count > 0:
		panels.material.set_shader_parameter(&"traces", traces)
		panels.material.set_shader_parameter(&"indicators", indicators)
	pass


func set_panel(pod: CyberCommandDeck.ToolPod, rect: Rect2, tint: Color, inset: float, progress: float) -> void:
	var live := pod.state <= CyberCommandDeck.PodState.EXECUTING
	var pulse := 0.0 if live else 1.0 - smoothstep(0.0, 0.58, pod.age)
	var clock := pod.age - CyberCommandDeck.CONNECT_SECONDS if pod.state == CyberCommandDeck.PodState.CONNECTING else pod.age
	var data := Color(clock, progress if live else -1.0 - progress, maxf(pulse, pod.echo * 0.61), inset)
	panels.multimesh.set_instance_transform_2d(pod.slot, Transform2D(0.0, rect.get_center() - position))
	panels.multimesh.set_instance_color(pod.slot, tint)
	panels.multimesh.set_instance_custom_data(pod.slot, data)
	pass


func add_layer(layer: ColorRect, shader: Shader) -> void:
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := ShaderMaterial.new()
	paint.shader = shader
	layer.material = paint
	materials.append(paint)
	world.add_child(layer)
	pass


func sync_palette() -> void:
	var accent := ThemeColor.accent_theme_color()
	var light := ThemeColor.is_light_theme()
	if palette == accent and paper == light:
		return
	palette = accent
	paper = light
	# Bend the highlights toward cyan and the shadows toward blue. Neutral
	# accents keep a silver-blue sheen instead of inheriting HSV's zero hue.
	var sat := smoothstep(0.0, 0.4, accent.s)
	var hue := lerp_angle(0.53 * TAU, accent.h * TAU, sat) / TAU
	var bright_shift := clampf(wrapf(0.51 - hue, -0.5, 0.5), -0.065, 0.038)
	var deep_shift := clampf(wrapf(0.61 - hue, -0.5, 0.5), -0.12, 0.138)
	var beam := Color.from_hsv(fposmod(hue + bright_shift, 1.0), 0.20 + 0.70 * sat, 1.0)
	var cold := Color.from_hsv(fposmod(hue + deep_shift, 1.0), 0.51 + 0.43 * sat, 1.0)
	var signal_color := Colors.DARK_WARNING
	if absf(wrapf(hue - signal_color.h, -0.5, 0.5)) < 0.16:
		signal_color = Color.from_hsv(0.52, 0.77, 1.0)
	var base := CyberCommandDeck.palette_fill
	links.material.set_shader_parameter(&"glass", Vector3(base.r, base.g, base.b))
	panels.material.set_shader_parameter(&"glass", Vector3(base.r, base.g, base.b))
	var ok := Colors.success
	var error := Colors.error
	for paint: ShaderMaterial in wave_materials:
		paint.set_shader_parameter(&"success_color", Vector3(ok.r, ok.g, ok.b))
		paint.set_shader_parameter(&"failure_color", Vector3(error.r, error.g, error.b))
	for paint: ShaderMaterial in materials:
		paint.set_shader_parameter(&"beam", Vector3(beam.r, beam.g, beam.b))
		paint.set_shader_parameter(&"cold", Vector3(cold.r, cold.g, cold.b))
		paint.set_shader_parameter(&"signal_color", Vector3(signal_color.r, signal_color.g, signal_color.b))
		paint.set_shader_parameter(&"light_theme", light)
	pass


## Echoes originate at the matching socket when a tool result reaches the globe.
## Keep slot identities stable when results arrive or time out together.
func update_returns(deck: CyberCommandDeck) -> void:
	var limit := 0
	returns.fill(Vector4.ZERO)
	for pod: CyberCommandDeck.ToolPod in deck.pods:
		if pod.state != CyberCommandDeck.PodState.COMPLETE and pod.state != CyberCommandDeck.PodState.FAILED:
			continue
		var progress := (pod.age - CyberCommandDeck.RETURN_SECONDS) / CyberCommandDeck.ECHO_SECONDS
		if progress < 0.0 or progress >= 1.0:
			continue
		var origin := Vector2.from_angle(deck.layout.bearings[pod.slot])
		returns[pod.slot] = Vector4(origin.x, origin.y, progress, 1.0 if pod.state == CyberCommandDeck.PodState.COMPLETE else -1.0)
		limit = maxi(limit, pod.slot + 1)
	for paint: ShaderMaterial in wave_materials:
		paint.set_shader_parameter(&"wave_limit", limit)
		if limit > 0:
			paint.set_shader_parameter(&"wavefronts", returns)
	pass


func reset(take_over: bool = false) -> void:
	previous_camera = camera if take_over and not orbit_frame.has_area() and camera.clock > 0.0 else null
	camera = DeckCamera.new()
	# During an early handoff continue the daylight and weather. After the
	# Earth has become a result, the next shot starts at night again.
	if previous_camera != null and previous_camera.closing < 0.68:
		camera.time_offset = previous_camera.clock
	stream.reset()
	pass


## With no panels attached the camera eases toward the globe. Keep the
## instrument sockets fixed as the focus distance changes.
func advance(deck: CyberCommandDeck, delta: float) -> void:
	camera.advance(deck, delta)
	stream.advance(deck, delta)
	pass


func project_instruments(deck: CyberCommandDeck) -> void:
	badge_count = 0
	fit_links(deck.layout)
	var count := 0 if deck.docking >= 1.0 or deck.scan_wave >= 0.33 else deck.pods.size()
	links.multimesh.visible_instance_count = count
	panels.multimesh.visible_instance_count = count
	var panel_size := deck.layout.rects[0].size
	var mesh_size := panel_size + Vector2.ONE * (PANEL_MARGIN * 2.0)
	if frame.size != mesh_size:
		frame.size = mesh_size
		panels.material.set_shader_parameter(&"panel_size", panel_size)
	if deck.scan_wave >= 0.0:
		var result := CyberCommandDeck.display_color(deck.outcome)
		var hue := Vector3(result.r, result.g, result.b)
		var mark := 0
		if deck.outcome != CyberCommandDeck.PodState.STOPPED:
			mark = 1 if deck.outcome == CyberCommandDeck.PodState.COMPLETE else -1
		for paint: ShaderMaterial in result_materials:
			paint.set_shader_parameter(&"outcome_color", hue)
			paint.set_shader_parameter(&"mark", mark)
	# Preserve only the coasting light and dust when a run interrupts a seal.
	# Both effects continue in the original orbit plane, without its label.
	var afterglow := Vector2.ZERO
	if previous_camera != null and previous_camera.finale > 0.48 and deck.scan_wave < 0.0:
		var phase := previous_camera.finale + 0.25 * previous_camera.departure
		var opacity := (1.0 - previous_camera.departure) * (1.0 - smoothstep(0.0, 0.39, deck.elapsed))
		afterglow = Vector2(phase + deck.elapsed / CyberCommandDeck.END_SECONDS, opacity)
	formation.material.set_shader_parameter(&"afterglow", afterglow)
	field.material.set_shader_parameter(&"afterglow", afterglow)
	field.material.set_shader_parameter(&"finale", deck.scan_wave)
	field.material.set_shader_parameter(&"departure", camera.departure)
	globe.material.set_shader_parameter(&"departure", camera.departure)
	formation.material.set_shader_parameter(&"departure", camera.departure)
	pass


## Use the last drawn pose, never the previous task's caption or mark.
## Blend the optical parameters as well as the apparent size of the disc.
func continue_shot(elapsed: float) -> void:
	var t := DeckCamera.smoother_step(minf(1.0, elapsed / 0.69))
	camera.scale_factor = lerpf(previous_camera.scale_factor, camera.scale_factor, t)
	camera.offset = previous_camera.offset.lerp(camera.offset, t)
	camera.eye = lerpf(previous_camera.eye, camera.eye, t)
	camera.orientation = previous_camera.orientation.slerp(camera.orientation, t)
	if camera.time_offset > 0.0:
		camera.closing = lerpf(previous_camera.closing, camera.closing, t)
		camera.paths = lerpf(previous_camera.paths, camera.paths, t)
		camera.light = previous_camera.light.slerp(camera.light, t)
		camera.metering = previous_camera.metering.lerp(camera.metering, t)
		var a := previous_camera.solar_disc
		var b := camera.solar_disc
		camera.place_sun(lerpf(Vector2(a.x, a.y).length(), Vector2(b.x, b.y).length(), t) - 1.0)
		camera.orbit_view = previous_camera.orbit_view.lerp(camera.orbit_view, t)
	pass


## The horizon, clouds, scene lights and trajectories all use this camera.
func project(deck: CyberCommandDeck) -> void:
	sync_palette()
	var flyby := orbit_frame.has_area()
	links.visible = not flyby
	panels.visible = not flyby
	badges.visible = not flyby
	var radius := orbit_frame.size.x * 0.5 if flyby else deck.layout.radius
	if deck.elapsed >= DeckCamera.APPROACH_SECONDS or flyby:
		previous_camera = null
	camera.frame(deck, flyby, previous_camera != null)
	if previous_camera != null:
		continue_shot(deck.elapsed)
	position = orbit_frame.get_center() if flyby else deck.layout.center
	world.position = camera.offset
	if not flyby:
		project_instruments(deck)
		links.material.set_shader_parameter(&"world_offset", camera.offset)
		panels.material.set_shader_parameter(&"world_offset", camera.offset)
		stream.project(deck, camera.reveal, camera.scale_factor)
	else:
		stream.visible = false
	formation.visible = not flyby and (camera.reveal < 1.0 or deck.scan_wave >= 0.0)
	if formation.visible:
		formation.material.set_shader_parameter(&"orientation", camera.orientation)
		formation.material.set_shader_parameter(&"orbit_view", camera.orbit_view)
		formation.material.set_shader_parameter(&"orbit_clock", deck.flow)
		formation.material.set_shader_parameter(&"reveal", camera.reveal)
		formation.material.set_shader_parameter(&"finale", deck.scan_wave)
		formation.material.set_shader_parameter(&"whole_radius", radius)
	update_returns(deck)
	var body := radius * camera.scale_factor
	frame_layer(field, Vector2(6.86, 4.0), radius)
	field.material.set_shader_parameter(&"body_scale", camera.scale_factor)
	field.material.set_shader_parameter(&"reveal", camera.reveal)
	field.material.set_shader_parameter(&"closing", camera.closing)
	globe.material.set_shader_parameter(&"optical_center", (deck.size * 0.5 - position - world.position) / body)
	globe.material.set_shader_parameter(&"finale", deck.scan_wave)
	globe.material.set_shader_parameter(&"rows", clampf(floorf(radius * 0.91), 44.0, 320.0))
	frame_layer(globe, Vector2.ONE * 3.5, body)
	project_surface(deck, radius, body, flyby)
	pass


## Godot snaps Control origins to pixels. Use an even-sized canvas with
## an integral local origin, then recover the exact subpixel radius in
## the shader. This keeps the surface and projected arcs locked in motion.
func frame_layer(layer: ColorRect, span: Vector2, radius: float) -> void:
	var half_size := (span * radius * 0.5).ceil()
	layer.size = half_size * 2.0
	layer.position = -half_size
	layer.material.set_shader_parameter(&"view_span", layer.size / radius)
	pass


## A single camera sample keeps the lens, orbiting sources and reflections
## in phase, including on paused frames redrawn at a new window size.
func project_surface(deck: CyberCommandDeck, radius: float, body: float, flyby: bool) -> void:
	globe.material.set_shader_parameter(&"solar_disc", camera.solar_disc)
	globe.material.set_shader_parameter(&"metering", camera.metering)
	field.material.set_shader_parameter(&"solar_disc", camera.solar_disc)
	field.material.set_shader_parameter(&"metering", camera.metering)
	dust.material.set_shader_parameter(&"metering", camera.metering)
	globe.material.set_shader_parameter(&"orientation", camera.orientation)
	globe.material.set_shader_parameter(&"phase_wave", deck.pulse)
	globe.material.set_shader_parameter(&"analysis", deck.analysis)
	globe.material.set_shader_parameter(&"sweep", deck.radar_angle)
	panels.material.set_shader_parameter(&"orbit_view", camera.orbit_view)
	links.material.set_shader_parameter(&"orbit_view", camera.orbit_view)
	panels.material.set_shader_parameter(&"orbit_clock", deck.flow)
	links.material.set_shader_parameter(&"orbit_clock", deck.flow)
	for paint: ShaderMaterial in wave_materials:
		paint.set_shader_parameter(&"orbit_view", camera.orbit_view)
		paint.set_shader_parameter(&"orbit_clock", deck.flow)
		paint.set_shader_parameter(&"reveal", camera.reveal)
		paint.set_shader_parameter(&"closing", camera.closing)
		paint.set_shader_parameter(&"flyby", flyby)
	dust.material.set_shader_parameter(&"whole_radius", radius)
	routes.material.set_shader_parameter(&"orientation", camera.orientation)
	routes.material.set_shader_parameter(&"flow", deck.flow)
	routes.material.set_shader_parameter(&"visibility", camera.paths)
	field.material.set_shader_parameter(&"flyby", flyby)
	field.material.set_shader_parameter(&"radius_px", body)
	field.material.set_shader_parameter(&"elapsed", camera.clock)
	field.material.set_shader_parameter(&"energy", deck.activity)
	for paint: ShaderMaterial in camera_materials:
		paint.set_shader_parameter(&"eye", camera.eye)
		paint.set_shader_parameter(&"key_light", camera.light)
		paint.set_shader_parameter(&"radius_px", body)
		paint.set_shader_parameter(&"elapsed", deck.elapsed if paint == stream.material else camera.clock)
		paint.set_shader_parameter(&"energy", deck.activity)
	pass
