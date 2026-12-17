extends Node2D

## The local origin is the center of the globe. Its shaded surface and every
## route use the same perspective camera, in screen pixels per Earth radius.
const DeckStream := preload("DeckStream.gd")
const ALBEDO := preload("albedo.jpg")
const LAND := preload("land_distance.png")
const ELEVATION := preload("elevation.png")
const CLOUDS := preload("cloud_density.png")
const LIGHTS := preload("night_lights.png")
const FIELD := preload("field.gdshader")
const GLOBE := preload("globe.gdshader")
const ROUTES := preload("routes.gdshader")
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

var field := ColorRect.new()
var stream := DeckStream.new()
var globe := ColorRect.new()
var routes := MultiMeshInstance2D.new()
var dust := MultiMeshInstance2D.new()
var links := MultiMeshInstance2D.new()
var link_revision := -1
var panels := MultiMeshInstance2D.new()
var traces := PackedVector4Array()
var frame := QuadMesh.new()
var materials: Array[ShaderMaterial] = []
var camera_materials: Array[ShaderMaterial] = []
var wave_materials: Array[ShaderMaterial] = []
var returns := PackedVector4Array()
var palette := Color.TRANSPARENT
var paper := false
var focus := 0.0

## Optional screen-space framing for the standalone flyby. The live overlay
## leaves it empty and draws the instrument panel around the globe.
var orbit_frame := Rect2()


func _init() -> void:
	show_behind_parent = true
	returns.resize(CyberCommandDeck.MAX_PODS)
	traces.resize(CyberCommandDeck.MAX_PODS)
	add_layer(field, FIELD)
	add_layer(globe, GLOBE)
	globe.material.set_shader_parameter(&"surface_map", ALBEDO)
	globe.material.set_shader_parameter(&"terrain_height", ELEVATION)
	globe.material.set_shader_parameter(&"coast", LAND)
	globe.material.set_shader_parameter(&"cloud_density", CLOUDS)
	globe.material.set_shader_parameter(&"night_lights", LIGHTS)
	# Flow can curl onto the near hemisphere. Its shader clips the far side.
	add_child(stream)
	stream.material.set_shader_parameter(&"coast", LAND)
	materials.append(stream.material)
	add_routes()
	# The stream and suspended dust use the same immutable quad buffer. Only
	# the two vertex programs and their per-frame uniforms differ.
	dust.multimesh = stream.multimesh
	var dust_paint := ShaderMaterial.new()
	dust_paint.shader = DUST
	dust_paint.set_shader_parameter(&"particle_count", dust.multimesh.instance_count)
	materials.append(dust_paint)
	dust.material = dust_paint
	add_child(dust)
	add_instrument(links, LINK)
	add_instrument(panels, PANEL)
	camera_materials.assign([globe.material, dust.material, stream.material, routes.material, links.material, panels.material])
	wave_materials.assign([globe.material, dust.material])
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
	add_child(routes)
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
	links.multimesh.set_instance_color(slot, tint)
	links.multimesh.set_instance_custom_data(slot, motion)
	pass


## A filament fits only between the translated status and the timer. An
## empty range skips it for compact panels or long labels.
func set_trace(slot: int, left: float, right: float) -> void:
	var trace := traces[slot]
	trace.x = left
	trace.y = right
	traces[slot] = trace
	pass


func finish_panels() -> void:
	if panels.multimesh.visible_instance_count > 0:
		panels.material.set_shader_parameter(&"traces", traces)
	pass


func set_panel(pod: CyberCommandDeck.ToolPod, rect: Rect2, tint: Color, icon_center: float, progress: float) -> void:
	var live := pod.state <= CyberCommandDeck.PodState.EXECUTING
	var pulse := 0.0 if live else 1.0 - smoothstep(0.0, 0.58, pod.age)
	var clock := pod.age - CyberCommandDeck.CONNECT_SECONDS if pod.state == CyberCommandDeck.PodState.CONNECTING else pod.age
	var data := Color(clock, progress if live else -1.0 - progress, maxf(pulse, pod.echo * 0.61), icon_center)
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
	add_child(layer)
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


func reset() -> void:
	stream.reset()
	focus = 0.0
	pass


## With no panels attached the camera eases toward the globe. Keep the
## instrument sockets fixed as the focus distance changes.
func advance(deck: CyberCommandDeck, delta: float) -> void:
	var unobstructed := deck.pods.is_empty() and deck.scan_wave < 0.0
	focus = move_toward(focus, 1.0 if unobstructed else 0.0, delta * (0.61 if unobstructed else 1.55))
	stream.advance(deck, delta)
	pass


func project_instruments(deck: CyberCommandDeck) -> void:
	fit_links(deck.layout)
	var count := 0 if deck.docking >= 1.0 else deck.pods.size()
	links.multimesh.visible_instance_count = count
	panels.multimesh.visible_instance_count = count
	var panel_size := deck.layout.rects[0].size
	var mesh_size := panel_size + Vector2.ONE * (PANEL_MARGIN * 2.0)
	if frame.size != mesh_size:
		frame.size = mesh_size
		panels.material.set_shader_parameter(&"panel_size", panel_size)
	if deck.scan_wave >= 0.0:
		var result := CyberCommandDeck.display_color(deck.outcome)
		field.material.set_shader_parameter(&"outcome_color", Vector3(result.r, result.g, result.b))
	field.material.set_shader_parameter(&"release", smoothstep(0.22, 0.98, deck.scan_wave))
	pass


## The horizon, clouds, scene lights and trajectories all use this camera.
func project(deck: CyberCommandDeck) -> void:
	sync_palette()
	var flyby := orbit_frame.has_area()
	links.visible = not flyby
	panels.visible = not flyby
	var radius := orbit_frame.size.x * 0.5 if flyby else deck.layout.radius
	var reveal := 1.0 if flyby else minf(deck.elapsed / CyberCommandDeck.DEPLOY_SECONDS, 1.0)
	var closing := 0.0 if flyby else deck.collapse
	position = orbit_frame.get_center() if flyby else deck.layout.center
	if not flyby:
		project_instruments(deck)
	update_returns(deck)
	frame_layer(field, Vector2(6.86, 4.0), radius)
	field.material.set_shader_parameter(&"strength", smoothstep(0.0, 0.26, reveal) * (1.0 - 0.46 * closing))
	field.material.set_shader_parameter(&"closing", closing)
	var scale_factor := (0.72 + 0.28 * smoothstep(0.0, 0.84, reveal)) * (1.0 - 0.95 * closing)
	if not flyby:
		scale_factor *= 1.0 + 0.088 * smoothstep(0.0, 1.0, focus)
	var body := radius * scale_factor
	var scan_y := 1.72 - 3.44 * reveal
	field.material.set_shader_parameter(&"surface_scan", scan_y * scale_factor)
	field.material.set_shader_parameter(&"body_scale", scale_factor)
	globe.material.set_shader_parameter(&"surface_scan", scan_y)
	globe.material.set_shader_parameter(&"optical_center", (deck.size * 0.5 - position) / body)
	globe.material.set_shader_parameter(&"rows", clampf(floorf(radius * 0.91), 44.0, 320.0))
	frame_layer(globe, Vector2.ONE * 3.5, body)
	project_surface(deck, radius, scale_factor, reveal, closing, flyby)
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


## The source follows the projected solar azimuth. Measure the circular
## segment clear of the tangent, so glare grows with visible disc area.
func project_sun(light: Vector3, elapsed: float, flyby: bool) -> void:
	var rise := smoothstep(0.18, 2.66, elapsed) if flyby else smoothstep(0.67, 1.98, elapsed)
	var radius := 0.018
	var height := lerpf(-0.039, 0.025, rise) + 0.009 * sin(elapsed * 0.48)
	height -= 0.019 * smoothstep(2.5, 6.4, elapsed)
	var center := Vector2(light.x, -light.y).normalized() * (1.0 + height)
	var edge := clampf(height / radius, -1.0, 1.0)
	var visible_area := 0.5 + (asin(edge) + edge * sqrt(1.0 - edge * edge)) / PI
	var disc := Vector4(center.x, center.y, radius, visible_area)
	# The iris lags the first glint and then recovers. Sampling the clock
	# directly keeps pausing, replay and low frame rates deterministic.
	var close := smoothstep(1.22, 2.31, elapsed) if flyby else smoothstep(1.07, 1.78, elapsed)
	var recover := smoothstep(2.31, 5.3, elapsed) if flyby else smoothstep(1.78, 3.8, elapsed)
	var exposure := 1.13 - 0.36 * close + 0.23 * recover
	var daylight := smoothstep(0.96, 4.4, elapsed) if flyby else smoothstep(1.17, 3.24, elapsed)
	var metering := Vector2(exposure, daylight)
	globe.material.set_shader_parameter(&"solar_disc", disc)
	globe.material.set_shader_parameter(&"metering", metering)
	field.material.set_shader_parameter(&"solar_disc", disc)
	field.material.set_shader_parameter(&"metering", metering)
	dust.material.set_shader_parameter(&"metering", metering)
	pass


func project_surface(deck: CyberCommandDeck, radius: float, scale_factor: float, reveal: float, closing: float, flyby: bool) -> void:
	var push := smoothstep(0.0, 1.0, focus)
	var roll := -0.20 + 0.028 * sin(deck.flow * 0.21)
	var pitch := 0.32 + 0.046 * sin(deck.flow * 0.27 + 0.64)
	var orientation := Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.UP, deck.spin)
	var eye := 4.94 + 1.1 * (1.0 - reveal) - 0.79 * push - 0.11 * deck.analysis - 0.31 * sin(deck.flow * 0.32)
	var light_angle := 2.18 + 0.135 * sin(deck.flow * 0.19 + 0.42)
	var elevation := -0.014 + 0.14 * sin(deck.flow * 0.14)
	var paths := smoothstep(0.67, 1.0, reveal) * (1.0 - smoothstep(0.0, 0.46, closing))
	if flyby:
		stream.visible = false
		var distance := smoothstep(1.6, 9.8, deck.elapsed)
		eye = lerpf(3.46, 5.13, distance)
		elevation = lerpf(-0.34, 0.23, smoothstep(0.0, 7.3, deck.elapsed)) - 0.52 * (1.0 - smoothstep(0.16, 2.82, deck.elapsed))
		paths = 0.88 * smoothstep(2.7, 5.4, deck.elapsed)
	else:
		elevation -= 0.54 * (1.0 - smoothstep(0.48, 2.26, deck.elapsed))
		stream.project(deck, reveal, orientation, scale_factor)
	var light := Vector3(cos(light_angle), sin(light_angle), elevation).normalized()
	project_sun(light, deck.elapsed, flyby)
	globe.material.set_shader_parameter(&"orientation", orientation)
	globe.material.set_shader_parameter(&"phase_wave", deck.pulse)
	globe.material.set_shader_parameter(&"analysis", deck.analysis)
	globe.material.set_shader_parameter(&"sweep", deck.radar_angle)
	panels.material.set_shader_parameter(&"orbit_clock", deck.flow)
	links.material.set_shader_parameter(&"orbit_clock", deck.flow)
	for paint: ShaderMaterial in wave_materials:
		paint.set_shader_parameter(&"orbit_clock", deck.flow)
		paint.set_shader_parameter(&"reveal", reveal)
		paint.set_shader_parameter(&"closing", closing)
		paint.set_shader_parameter(&"flyby", flyby)
	dust.material.set_shader_parameter(&"whole_radius", radius)
	routes.material.set_shader_parameter(&"orientation", orientation)
	routes.material.set_shader_parameter(&"flow", deck.flow)
	routes.material.set_shader_parameter(&"visibility", paths)
	field.material.set_shader_parameter(&"flyby", flyby)
	field.material.set_shader_parameter(&"radius_px", radius * scale_factor)
	field.material.set_shader_parameter(&"elapsed", deck.elapsed)
	field.material.set_shader_parameter(&"energy", deck.activity)
	for paint: ShaderMaterial in camera_materials:
		paint.set_shader_parameter(&"eye", eye)
		paint.set_shader_parameter(&"key_light", light)
		paint.set_shader_parameter(&"radius_px", radius * scale_factor)
		paint.set_shader_parameter(&"elapsed", deck.elapsed)
		paint.set_shader_parameter(&"energy", deck.activity)
	pass
