class_name LiquidFrequency
extends VisualEffect

## LIQUID FREQUENCY, ported from the reference web piece (`audio-visual/liquid-frequency`).
##
## A raymarched SDF liquid-chrome sculpture: bass swells it, high frequencies make the surface
## shimmer and shake shards loose, beats send shockwaves across the metal, and a drop shatters it
## into thousands of fragments that gravity pulls back into a new shape.
##
## Deviations from the reference, all deliberate:
##
## | reference                                   | here                                                  |
## |---------------------------------------------|-------------------------------------------------------|
## | Web Audio FFT and a scripted 30 s demo score | [LiquidFrequencySignals] mapped from agent events     |
## | HUD, wordmark, intro, hotkeys, intro copy    | none — the effect is only the sculpture               |
## | 4 shapes chosen by the 1–4 keys              | the run's tools choose the shape                      |
## | GPGPU shard physics in float textures        | the same spring-damper on the CPU over packed arrays  |
## | fragment depth for sorting the metal         | project the actual ray hit into the depth buffer     |
## | HDR mipmap bloom                             | two reduced-resolution highlight passes              |
## | demo drop triggers the climax                | the end of a run, or a double click, triggers it      |
## | a full-bleed near-black backdrop             | a transparent overlay over the chat                   |
##
## The reference fills its frame with a near-black void. Here the sculpture viewport is transparent
## and the grading pass outputs the scene's own coverage as alpha, so the chat behind stays visible:
## only the body, the shards, the dust and a faint cool haze behind the sculpture draw anything. The
## metal also follows the interface theme — a light chat gets a dimmer studio, so the chrome keeps
## its silhouette instead of washing into the prose.
##
## Drag to orbit, use the wheel to zoom, click to pulse and double click to burst.
## In Mercury Ocean, move the pointer from the centre past the rim to draw out a bead.

const POST_SHADER: Shader = preload("res://agent/views/visuals/liquid_frequency/LiquidFrequencyPost.gdshader")

## A shape requested by a tool is only accepted once the previous morph has settled this long.
const MODE_SETTLE_SECONDS := 6.0
## Frame budget used by the adaptive render scale.
const FPS_WINDOW_SECONDS := 1.0
## Assumed panel refresh when the platform cannot report one.
const FALLBACK_REFRESH := 60.0
const SCALE_STEP := 0.85
const WARMUP_SECONDS := 1.5
## Frames the effect renders while hidden so every shader pipeline exists before the user sees it.
const PREWARM_FRAMES := 3
## Fraction of the display refresh rate that counts as "keeping up" for the adaptive render scale.
const FPS_LOW_RATIO := 0.85
const FPS_HIGH_RATIO := 0.98
## A light interface needs a dimmer studio, or the chrome's highlights merge into the chat behind it.
const LIGHT_CHROME_GAIN := 0.72
## Film grain over the prose reads as dirt on a light interface, so it is halved there.
const GRAIN := 0.007

var settings: LiquidFrequencyQuality.Settings
var engine := LiquidFrequencyEngine.new()
var camera_rig := LiquidFrequencyCamera.new()

var container: TextureRect
var highlights: SubViewport
var halo: SubViewport
var viewport: SubViewport
var post_material: ShaderMaterial
var world_environment: WorldEnvironment
var environment: Environment
var camera: Camera3D

var sculpture: LiquidSculpture
var shards: LiquidShards
var dust: LiquidDust
var shock_rings: LiquidShockRings
var orbit_rings: LiquidOrbitRings

var prewarming: bool = false
var render_scale: float = 1.0
var fps_frames: int = 0
var fps_time: float = 0.0
var fps_warmup: float = 0.0
var fps_good: int = 0
var fps: float = 0.0


func _ready() -> void:
	super._ready()
	settings = LiquidFrequencyQuality.detect()
	fps_warmup = WARMUP_SECONDS
	build_stage()
	build_viewport()
	build_environment()
	build_camera()
	build_layers()
	layout_stage()
	apply_palette()
	prewarm()
	pass


func _process(delta: float) -> void:
	if viewport == null or prewarming:
		return
	var active := is_visible_in_tree()
	var update_mode := SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if viewport.render_target_update_mode != update_mode:
		viewport.render_target_update_mode = update_mode
		if settings.bloom:
			highlights.render_target_update_mode = update_mode
			halo.render_target_update_mode = update_mode
	if not active:
		return
	advance(minf(delta, 0.1))
	track_frame_rate(delta)
	pass


## Compiles every pipeline once behind a hidden container: the raymarch, the shards, the dust, both
## ring families and the grading pass. Without this the first visible frame — and the first beat,
## when the shock rings draw for the first time — stalls for tens of milliseconds while Godot builds
## the pipelines, which reads as a stutter right when the effect appears.
func prewarm() -> void:
	if viewport == null or prewarming:
		return
	prewarming = true
	sculpture.advance(engine, camera, float(viewport.size.y))
	engine.apply_uniforms(shards.material)
	engine.apply_uniforms(dust.material)
	# Every ring draws with real uniforms so nothing touches an uninitialised uniform while the
	# pipelines are being built.
	for shock_material: ShaderMaterial in shock_rings.materials:
		engine.apply_uniforms(shock_material)
		shock_rings.apply_state(shock_material, 0.5, 1.0)
	for orbit_material: ShaderMaterial in orbit_rings.materials:
		engine.apply_uniforms(orbit_material)
		orbit_rings.apply_state(orbit_material)
	var container_was_visible := container.visible
	container.visible = false
	orbit_rings.visible = true
	for mesh_instance: MeshInstance3D in shock_rings.meshes:
		mesh_instance.visible = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for frame in PREWARM_FRAMES:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	for mesh_instance: MeshInstance3D in shock_rings.meshes:
		mesh_instance.visible = false
	orbit_rings.visible = false
	container.visible = container_was_visible
	prewarming = false
	pass


## One frame of the reference's animation loop, in seconds.
func advance(delta: float) -> void:
	engine.update(delta)
	camera_rig.update(camera, engine, delta, viewport.size, false, true)
	sculpture.advance(engine, camera, float(viewport.size.y), not camera_rig.dragging)
	shards.advance(delta, engine)
	dust.advance(engine)
	orbit_rings.advance(delta, engine)
	shock_rings.advance(delta, engine, camera)
	update_post()
	pass


## Everything the merged grading pass needs, including the sculpture's own screen position so the
## shockwave ring and the backdrop haze stay anchored to the body while the camera orbits.
func update_post() -> void:
	if post_material == null:
		return
	var c := engine.climax
	var view_size := Vector2(maxf(1.0, viewport.size.x), maxf(1.0, viewport.size.y))
	var center := camera.unproject_position(Vector3.ZERO) / view_size
	post_material.set_shader_parameter("u_center", center)
	post_material.set_shader_parameter("u_aspect", view_size.x / view_size.y)
	post_material.set_shader_parameter("u_time", engine.time)
	post_material.set_shader_parameter("u_grain", GRAIN * (1.0 if ThemeColor.is_dark_theme() else 0.55))
	post_material.set_shader_parameter("u_flash", c.flash * 0.47 + engine.kick * 0.045)
	post_material.set_shader_parameter("u_ca", 0.00055 + engine.kick * 0.0015 + engine.onset * 0.0008 + c.flash * 0.009 + c.charge * 0.0018)
	post_material.set_shader_parameter("u_shock", c.shock)
	post_material.set_shader_parameter("u_fade", minf(1.0, engine.reveal * 1.25))
	post_material.set_shader_parameter("u_energy", engine.energy)
	post_material.set_shader_parameter("u_reveal", engine.reveal)
	post_material.set_shader_parameter("u_accent", engine.accent)
	post_material.set_shader_parameter("u_bloom", bloom_intensity() * engine.chrome_gain)
	pass


## The reference's bloom intensity: raised by the kick, the burst, the charge and the singularity.
func bloom_intensity() -> float:
	if not settings.bloom:
		return 0.0
	var c := engine.climax
	return 0.7 + engine.kick * 0.3 + c.flash * 0.57 + c.charge * 0.22 + engine.mode_w[LiquidFrequencyEngine.MODE_SINGULARITY] * 0.25


## Adaptive render scale: the raymarch cost is linear in pixels, so dropping the viewport resolution
## when frames slip is the cheapest way to keep the overlay smooth over a busy chat.
func track_frame_rate(delta: float) -> void:
	fps_frames += 1
	fps_time += delta
	fps_warmup = maxf(fps_warmup - delta, 0.0)
	if fps_time < FPS_WINDOW_SECONDS:
		return
	fps = float(fps_frames) / fps_time
	fps_frames = 0
	fps_time = 0.0
	if fps_warmup > 0.0:
		return
	# Thresholds follow the panel: a 144 Hz display reports "slow" at a different frame rate than a
	# 60 Hz one, and the reference's fixed 47/58 fps pair only makes sense on 60 Hz.
	var refresh := DisplayServer.screen_get_refresh_rate()
	if refresh <= 1.0:
		refresh = FALLBACK_REFRESH
	if Engine.max_fps > 0:
		refresh = minf(refresh, Engine.max_fps)
	var next_scale := render_scale
	if fps < refresh * FPS_LOW_RATIO:
		next_scale = maxf(settings.scale_min, render_scale * SCALE_STEP)
		fps_good = 0
	elif fps > refresh * FPS_HIGH_RATIO:
		fps_good += 1
		if fps_good >= 3 and render_scale < settings.scale_max:
			next_scale = minf(settings.scale_max, render_scale / SCALE_STEP)
			fps_good = 0
	else:
		fps_good = 0
	if absf(next_scale - render_scale) > 0.01:
		render_scale = next_scale
		layout_stage()
	pass


func build_stage() -> void:
	container = TextureRect.new()
	container.name = "LiquidFrequencyViewport"
	container.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_material = ShaderMaterial.new()
	post_material.shader = POST_SHADER
	post_material.set_shader_parameter("u_smooth", settings.bloom)
	container.material = post_material
	add_child(container)
	pass


func build_viewport() -> void:
	viewport = SubViewport.new()
	viewport.name = "LiquidFrequencyScene"
	viewport.size = Vector2i(16, 16)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = settings.msaa
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	# Godot draws child viewports first. Nest the passes so the halo follows the
	# current frame even during a camera drag or a single-frame burst.
	if settings.bloom:
		highlights = build_light_pass(viewport, "Highlights", true)
		halo = build_light_pass(highlights, "Halo", false)
		container.add_child(halo)
		post_material.set_shader_parameter("u_halo", halo.get_texture())
		post_material.set_shader_parameter("u_highlights", highlights.get_texture())
	else:
		container.add_child(viewport)
	container.texture = viewport.get_texture()
	pass


func build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	# The grading pass tone maps the whole frame, so the viewport stays linear and untouched.
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = 1.0
	world_environment = WorldEnvironment.new()
	world_environment.name = "LiquidFrequencyEnvironment"
	world_environment.environment = environment
	viewport.add_child(world_environment)
	pass


## Only the 3D viewport owns a world. Both bloom stages are fullscreen canvas draws.
func build_light_pass(source: SubViewport, pass_name: String, extract: bool) -> SubViewport:
	var target := SubViewport.new()
	target.name = pass_name
	target.disable_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	target.add_child(source)
	var quad := TextureRect.new()
	quad.texture = source.get_texture()
	quad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	quad.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	quad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = preload("res://agent/views/visuals/liquid_frequency/LiquidBloom.gdshader")
	shader_material.set_shader_parameter("u_extract", extract)
	quad.material = shader_material
	target.add_child(quad)
	quad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return target


func build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "LiquidFrequencyCamera"
	viewport.add_child(camera)
	camera_rig.configure(camera)
	pass


func build_layers() -> void:
	sculpture = LiquidSculpture.new()
	sculpture.name = "LiquidSculpture"
	sculpture.build(settings)
	viewport.add_child(sculpture)

	shards = LiquidShards.new()
	shards.name = "LiquidShards"
	viewport.add_child(shards)
	shards.build(settings)

	dust = LiquidDust.new()
	dust.name = "LiquidDust"
	viewport.add_child(dust)
	dust.build(settings.dust)

	orbit_rings = LiquidOrbitRings.new()
	orbit_rings.name = "LiquidOrbitRings"
	viewport.add_child(orbit_rings)
	orbit_rings.build()

	shock_rings = LiquidShockRings.new()
	shock_rings.name = "LiquidShockRings"
	viewport.add_child(shock_rings)
	shock_rings.build()
	pass


## Only the render targets change resolution. Drag distances stay in display pixels.
func layout_stage() -> void:
	if container == null:
		return
	var full := size
	if full.x < 4.0 or full.y < 4.0:
		return
	var render_size := (full * render_scale).floor()
	viewport.size = Vector2i(render_size)
	if highlights != null:
		highlights.size = (viewport.size / 4).maxi(2)
		halo.size = (viewport.size / 8).maxi(2)
	container.position = Vector2.ZERO
	container.size = full
	pass


func on_resized() -> void:
	layout_stage()
	pass


## The overlay sits on top of the chat, so the metal follows the interface: on the light theme the
## studio reflects at a lower gain, which keeps the chrome's silhouette instead of letting its
## highlights wash into the prose.
func on_theme_changed() -> void:
	apply_palette()
	pass


func apply_palette() -> void:
	if engine == null:
		return
	engine.chrome_gain = 1.0 if ThemeColor.is_dark_theme() else LIGHT_CHROME_GAIN
	if post_material != null:
		post_material.set_shader_parameter("u_haze", 1.0 if ThemeColor.is_dark_theme() else 0.55)
	pass


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or container == null:
		return
	var rect := get_global_rect()
	var view_size := viewport.size
	if view_size.x < 4.0 or view_size.y < 4.0:
		return

	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var inside := rect.has_point(motion.position)
		update_pointer(motion.position, inside)
		if camera_rig.dragging and inside:
			camera_rig.drag_move(to_view(motion.position))
		return

	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not rect.has_point(button.position):
			if button.button_index == MOUSE_BUTTON_LEFT and not button.pressed:
				camera_rig.drag_end()
			return
		match button.button_index:
			MOUSE_BUTTON_LEFT:
				if button.pressed:
					if button.double_click:
						engine.trigger_climax("manual")
						return
					camera_rig.drag_start(to_view(button.position))
					camera_rig.last_input_at = engine.time
				elif camera_rig.dragging and camera_rig.is_tap(to_view(button.position)):
					camera_rig.drag_end()
					update_pointer(button.position, true)
					camera_rig.update_pointer_ray(camera, engine, float(view_size.x) / view_size.y)
					engine.pulse_at(1.0)
				else:
					camera_rig.drag_end()
			MOUSE_BUTTON_WHEEL_UP:
				camera_rig.zoom_by(-0.09)
				camera_rig.last_input_at = engine.time
			MOUSE_BUTTON_WHEEL_DOWN:
				camera_rig.zoom_by(0.09)
				camera_rig.last_input_at = engine.time
		pass


## Feeds the liquid's magnetic field. The reference keeps a 1.5 s tail after the last move so the
## bump relaxes instead of snapping away.
func update_pointer(pointer_position: Vector2, inside: bool) -> void:
	if not inside:
		engine.mouse.inside = false
		return
	var local := to_view(pointer_position)
	engine.mouse.x = (local.x / maxf(container.size.x, 1.0)) * 2.0 - 1.0
	engine.mouse.y = -((local.y / maxf(container.size.y, 1.0)) * 2.0 - 1.0)
	engine.mouse.inside = true
	engine.mouse.last_move = engine.time
	pass


## Translate canvas coordinates into the displayed image, independent of render scale.
func to_view(pointer_position: Vector2) -> Vector2:
	return container.get_global_transform_with_canvas().affine_inverse() * pointer_position


# ------------------------------------------------------------ agent events ----

## A run starts: the metal emerges from the dark in a shape picked for this run.
func on_agent_start(session_id: int) -> void:
	var mode_rng := RandomNumberGenerator.new()
	mode_rng.seed = session_id
	engine.signals.reset()
	engine.reveal = 0.0
	engine.set_mode(mode_rng.randi_range(0, LiquidFrequencyEngine.MODE_COUNT - 1))
	engine.mode_a = engine.mode
	engine.mode_b = engine.mode
	engine.mode_w = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	engine.mode_w[engine.mode] = 1.0
	camera_rig.azimuth = 0.7 + mode_rng.randf_range(-0.25, 0.25)
	if sculpture != null:
		sculpture.mercury.start_run()
	camera_rig.elevation = 0.14
	camera_rig.zoom_target = 1.0
	camera_rig.look_y = 0.0
	layout_stage()
	pass


## A run ends: that is this piece's drop. Burst, scatter, gather, reform — then the overlay fades.
func on_agent_end(_session_id: int, _error_message: String) -> void:
	engine.trigger_climax("run")
	var deadline := 20.0
	while is_inside_tree() and engine.climax.is_active() and deadline > 0.0:
		await get_tree().process_frame
		deadline -= get_process_delta_time()
	pass


func on_turn_start(_session_id: int) -> void:
	engine.signals.on_turn_start()
	pass


func on_turn_end(_session_id: int) -> void:
	engine.signals.on_turn_end()
	pass


func on_message_update(_session_id: int, chunk: String, _stream_kind: String) -> void:
	engine.signals.on_stream(chunk)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	engine.signals.on_message_complete()
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	engine.signals.on_tool_start()
	request_mode(mode_for_tool(tool_name))
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	engine.signals.on_tool_end()
	pass


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	engine.signals.on_entry()
	pass


## A tool only reshapes the sculpture once the previous morph has settled, so a burst of tool calls
## cannot make the metal flicker between shapes.
func request_mode(mode_index: int) -> void:
	if engine.mode_t < MODE_SETTLE_SECONDS:
		return
	engine.set_mode(mode_index)
	pass


## Tools mapped onto the four shapes, following the same categories [ToolHelper] already draws.
func mode_for_tool(tool_name: String) -> int:
	if ToolHelper.is_bash_tool(tool_name):
		return LiquidFrequencyEngine.MODE_MERCURY_OCEAN
	if ToolHelper.is_web_tool(tool_name):
		return LiquidFrequencyEngine.MODE_SINGULARITY
	if tool_name == WriteTool.NAME or tool_name == EditTool.NAME:
		return LiquidFrequencyEngine.MODE_SHATTERED_REALITY
	if tool_name == ReadTool.NAME or tool_name == ReadImageTool.NAME:
		return LiquidFrequencyEngine.MODE_CHROME_HEART
	if ToolHelper.is_explorer_tool(tool_name):
		return LiquidFrequencyEngine.MODE_CHROME_HEART
	if ToolHelper.is_file_tool(tool_name):
		return LiquidFrequencyEngine.MODE_SHATTERED_REALITY
	var normalized := tool_name.to_lower()
	if "grep" in normalized or "glob" in normalized or "list" in normalized or "search" in normalized:
		return LiquidFrequencyEngine.MODE_CHROME_HEART
	if "web" in normalized or "browser" in normalized or "fetch" in normalized or "http" in normalized:
		return LiquidFrequencyEngine.MODE_SINGULARITY
	if "bash" in normalized or "shell" in normalized or "exec" in normalized or "command" in normalized:
		return LiquidFrequencyEngine.MODE_MERCURY_OCEAN
	if "write" in normalized or "edit" in normalized or "patch" in normalized:
		return LiquidFrequencyEngine.MODE_SHATTERED_REALITY
	return LiquidFrequencyEngine.MODE_CHROME_HEART
