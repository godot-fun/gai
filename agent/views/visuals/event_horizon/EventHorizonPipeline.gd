class_name EventHorizonPipeline
extends Control

## Multi-pass render pipeline for EVENT HORIZON, ported from `gl/Renderer.ts` +
## `gl/Bake.ts`: a black-hole raymarch target, a parallel-universe target with 3D dust,
## a world composite, four debris targets, a ping-pong glow trail, a bloom down/up
## chain and the final grade that composites the LDR page pieces after tone mapping.

const EventHorizonInfall := preload("res://agent/views/visuals/event_horizon/EventHorizonInfall.gd")
const EventHorizonGlass := preload("res://agent/views/visuals/event_horizon/EventHorizonGlass.gd")
const EventHorizonLetters := preload("res://agent/views/visuals/event_horizon/EventHorizonLetters.gd")
const BLACKHOLE_SHADER := preload("res://agent/views/visuals/event_horizon/eh_blackhole.gdshader")
const UNIVERSE_SHADER := preload("res://agent/views/visuals/event_horizon/eh_universe.gdshader")
const WORLD_SHADER := preload("res://agent/views/visuals/event_horizon/eh_world.gdshader")
const NOISE_SHADER := preload("res://agent/views/visuals/event_horizon/eh_noise.gdshader")
const SKY_SHADER := preload("res://agent/views/visuals/event_horizon/eh_sky.gdshader")
const MAGNETIC_SHADER := preload("res://agent/views/visuals/event_horizon/eh_magnetic.gdshader")
const DUST_SHADER := preload("res://agent/views/visuals/event_horizon/eh_dust.gdshader")
const PREFILTER_SHADER := preload("res://agent/views/visuals/event_horizon/eh_prefilter.gdshader")
const DOWN_SHADER := preload("res://agent/views/visuals/event_horizon/eh_down.gdshader")
const UP_SHADER := preload("res://agent/views/visuals/event_horizon/eh_up.gdshader")
const TRAIL_SHADER := preload("res://agent/views/visuals/event_horizon/eh_trail.gdshader")
const FINAL_SHADER := preload("res://agent/views/visuals/event_horizon/eh_final.gdshader")

const FLUX_GROUPS := 12
const STRANDS_PER_GROUP := 27
const GRAIN_COUNT := 2100

var tier: EventHorizonQuality.TierSpec
var stage_size := Vector2(1280.0, 720.0)
var world_scale := 0.8
var world_size := Vector2i(1024, 576)
var bloom_levels := 5
var dust_count := 0

var bh_viewport: SubViewport
var uni_viewport: SubViewport
var world_viewport: SubViewport
var bh_rect: ColorRect
var uni_rect: ColorRect
var world_rect: ColorRect
var bh_material: ShaderMaterial
var uni_material: ShaderMaterial
var world_material: ShaderMaterial
var trail_a: SubViewport
var trail_b: SubViewport
var trail_a_rect: ColorRect
var trail_b_rect: ColorRect
var trail_a_material: ShaderMaterial
var trail_b_material: ShaderMaterial
var down_viewports: Array[SubViewport] = []
var down_rects: Array[ColorRect] = []
var down_materials: Array[ShaderMaterial] = []
var up_viewports: Array[SubViewport] = []
var up_rects: Array[ColorRect] = []
var up_materials: Array[ShaderMaterial] = []
var prefilter_viewport: SubViewport
var prefilter_rect: ColorRect
var prefilter_material: ShaderMaterial
var final_rect: ColorRect
var final_material: ShaderMaterial
var magnetic_material: ShaderMaterial
var infall: EventHorizonInfall
var glass := EventHorizonGlass.new()
var letters := EventHorizonLetters.new()
var flux_loops: MultiMeshInstance2D
var charged_grains: MultiMeshInstance2D
var dust_instance: MultiMeshInstance2D
var dust_layer: CanvasLayer

var noise_texture: ImageTexture
var sky_b_texture: ImageTexture

var debris: EventHorizonDebris
var use_trail_a := true
## The parallel-universe pass is a reserved epilogue and stays asleep during the main film.
var universe_active := false
var debris_active := false
## 0 while the observatory keeps the page visible, 1 once the film covers the screen.
var fullscreen_mix := 0.0
var trail_energy := 0
var black_texture: ImageTexture


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	visibility_changed.connect(on_visibility_changed)
	set_process_input(is_visible_in_tree())
	pass


## Input only releases the optical deformation. The overlay stays
## mouse-transparent and never consumes or redirects an event.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not event.relative.is_zero_approx():
			glass.relax()
	elif event is InputEventKey:
		glass.relax()
	elif event is InputEventMouseButton or event is InputEventGesture or event is InputEventScreenTouch or event is InputEventScreenDrag:
		glass.relax(true)
	pass


func update_glass(clock: float, dt: float, reduced_motion: bool, closing: bool) -> void:
	var enabled := not reduced_motion and is_visible_in_tree()
	if enabled and Input.get_mouse_button_mask() != 0:
		glass.relax(true)
	var state := glass.advance(clock, EventHorizonInfall.PERIOD[0], dt, enabled, closing)
	final_material.set_shader_parameter("u_glass", state)
	pass


## SubViewports draw independently of their parent. Stop the ray pass,
## magnetosphere and bloom when the overlay leaves the page. The temporary
## bake viewports have their own lifetime and can run while hidden.
func on_visibility_changed() -> void:
	set_process_input(is_visible_in_tree())
	if not is_visible_in_tree():
		glass.reset()
		letters.reset()
	if bh_viewport == null or not is_inside_tree():
		return
	var mode := SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	for viewport: SubViewport in [bh_viewport, world_viewport, prefilter_viewport] + down_viewports + up_viewports:
		viewport.render_target_update_mode = mode
	if mode == SubViewport.UPDATE_DISABLED:
		if infall != null:
			infall.visible = false
		set_debris_active(false)
	pass


func set_debris_active(active: bool) -> void:
	if debris_active == active or debris == null:
		return
	debris_active = active
	var mode := SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	for viewport: SubViewport in [trail_a, trail_b, debris.front_color, debris.back_color, debris.front_glow, debris.back_glow]:
		viewport.render_target_update_mode = mode
	if not active:
		trail_energy = 0
	pass


func configure(quality: EventHorizonQuality.TierSpec) -> void:
	tier = quality
	world_scale = quality.world_scale
	bloom_levels = quality.bloom_levels
	if bh_viewport != null:
		set_world_scale(world_scale)
	pass


func attach_debris(value: EventHorizonDebris) -> void:
	debris = value
	pass


func _make_viewport(node_name: String, resolution: Vector2i, transparent := true) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = node_name
	viewport.size = Vector2i(maxi(2, resolution.x), maxi(2, resolution.y))
	viewport.transparent_bg = transparent
	viewport.use_hdr_2d = true
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	add_child(viewport)
	return viewport


func _make_rect(viewport: SubViewport, node_name: String, base_material: ShaderMaterial) -> ColorRect:
	var rect := ColorRect.new()
	rect.name = node_name
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = base_material
	viewport.add_child(rect)
	return rect


func build() -> void:
	if bh_viewport != null:
		return
	world_size = _world_resolution()
	bh_viewport = _make_viewport("BlackHole", world_size)
	bh_material = ShaderMaterial.new()
	bh_material.shader = BLACKHOLE_SHADER
	bh_rect = _make_rect(bh_viewport, "BlackHoleRect", bh_material)

	uni_viewport = _make_viewport("Universe", world_size)
	uni_material = ShaderMaterial.new()
	uni_material.shader = UNIVERSE_SHADER
	uni_rect = _make_rect(uni_viewport, "UniverseRect", uni_material)
	uni_rect.visible = false
	uni_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_build_dust()

	world_viewport = _make_viewport("World", world_size)
	world_material = ShaderMaterial.new()
	world_material.shader = WORLD_SHADER
	world_rect = _make_rect(world_viewport, "WorldRect", world_material)
	magnetic_material = ShaderMaterial.new()
	magnetic_material.shader = MAGNETIC_SHADER
	magnetic_material.set_shader_parameter("bh_tex", bh_viewport.get_texture())
	flux_loops = magnetic_strips(FLUX_GROUPS * STRANDS_PER_GROUP, 88, false)
	charged_grains = magnetic_strips(GRAIN_COUNT, 1, true)
	infall = EventHorizonInfall.new()
	world_viewport.add_child(infall)
	infall.build(bh_viewport.get_texture())

	trail_a = _make_viewport("TrailA", Vector2i(stage_size))
	trail_b = _make_viewport("TrailB", Vector2i(stage_size))
	trail_a.render_target_update_mode = SubViewport.UPDATE_DISABLED
	trail_b.render_target_update_mode = SubViewport.UPDATE_DISABLED
	trail_a_material = ShaderMaterial.new()
	trail_a_material.shader = TRAIL_SHADER
	trail_b_material = ShaderMaterial.new()
	trail_b_material.shader = TRAIL_SHADER
	trail_a_rect = _make_rect(trail_a, "TrailARect", trail_a_material)
	trail_b_rect = _make_rect(trail_b, "TrailBRect", trail_b_material)

	prefilter_viewport = _make_viewport("Prefilter", Vector2i(maxi(2, world_size.x / 2), maxi(2, world_size.y / 2)))
	prefilter_material = ShaderMaterial.new()
	prefilter_material.shader = PREFILTER_SHADER
	prefilter_rect = _make_rect(prefilter_viewport, "PrefilterRect", prefilter_material)

	_build_bloom()

	black_texture = ImageTexture.create_from_image(Image.create(2, 2, false, Image.FORMAT_RGBA8))
	final_material = ShaderMaterial.new()
	final_material.shader = FINAL_SHADER
	final_rect = ColorRect.new()
	final_rect.name = "FinalGrade"
	final_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	final_rect.clip_contents = true
	final_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	final_rect.material = final_material
	add_child(final_rect)
	# Glass and loose letters follow the grade through bloom rebuilds and film captures.
	final_rect.add_child(glass.build(world_viewport.get_texture()))
	final_rect.add_child(letters.build(final_material))
	_apply_tier_uniforms()
	_bind_textures()
	pass


func _world_resolution() -> Vector2i:
	# A small window has spare pixels within the same 720p tier budget.
	# Resolve the limb there without supersampling. Adaptive reductions
	# taper the extra sampling to zero at the tier's minimum scale.
	var scale_factor := world_scale
	if tier != null and tier.world_scale > tier.min_world_scale:
		var fit := clampf(sqrt(1280.0 * 720.0 / stage_size.x / stage_size.y), 1.0, 1.5)
		var headroom := clampf(inverse_lerp(tier.min_world_scale, tier.world_scale, world_scale), 0.0, 1.0)
		scale_factor = lerpf(world_scale, minf(1.0, world_scale * fit), headroom)
	var width := maxf(2.0, stage_size.x * scale_factor)
	var height := maxf(2.0, stage_size.y * scale_factor)
	# The raymarch is the expensive pass; cap its long edge so High-DPI windows stay
	# cinematic instead of dropping to single-digit frame rates.
	var cap := 2160.0 if tier == EventHorizonQuality.tiers()["ultra"] else 1500.0
	var longest := maxf(width, height)
	if longest > cap:
		width *= cap / longest
		height *= cap / longest
	return Vector2i(maxi(2, int(width)), maxi(2, int(height)))


func _build_bloom() -> void:
	# Resolution changes happen live (adaptive scaler). Reuse the existing viewports and
	# materials in that case: recreating them would recompile every bloom shader and
	# stall the film for a large part of a second.
	if down_viewports.size() == bloom_levels and up_viewports.size() == maxi(0, bloom_levels - 1):
		_apply_bloom_sizes()
		return
	for viewport: SubViewport in down_viewports:
		if is_instance_valid(viewport):
			viewport.queue_free()
	for viewport: SubViewport in up_viewports:
		if is_instance_valid(viewport):
			viewport.queue_free()
	down_viewports.clear()
	down_rects.clear()
	down_materials.clear()
	up_viewports.clear()
	up_rects.clear()
	up_materials.clear()
	var width := maxi(2, world_size.x / 2)
	var height := maxi(2, world_size.y / 2)
	for level in range(bloom_levels):
		var viewport := _make_viewport("BloomDown%d" % level, Vector2i(width, height))
		var base_material := ShaderMaterial.new()
		base_material.shader = DOWN_SHADER
		var rect := _make_rect(viewport, "Rect", base_material)
		down_viewports.append(viewport)
		down_rects.append(rect)
		down_materials.append(base_material)
		width = maxi(2, width / 2)
		height = maxi(2, height / 2)
	for level in range(maxi(0, bloom_levels - 1)):
		var viewport := _make_viewport("BloomUp%d" % level, down_viewports[level].size)
		var base_material := ShaderMaterial.new()
		base_material.shader = UP_SHADER
		var rect := _make_rect(viewport, "Rect", base_material)
		up_viewports.append(viewport)
		up_rects.append(rect)
		up_materials.append(base_material)
	_apply_bloom_sizes()
	# Keep the final grade above the bloom aid nodes.
	if final_rect != null:
		move_child(final_rect, get_child_count() - 1)
	pass


func _apply_bloom_sizes() -> void:
	var width := maxi(2, world_size.x / 2)
	var height := maxi(2, world_size.y / 2)
	for level in range(down_viewports.size()):
		down_viewports[level].size = Vector2i(width, height)
		if level < up_viewports.size():
			up_viewports[level].size = Vector2i(width, height)
		width = maxi(2, width / 2)
		height = maxi(2, height / 2)
	pass


## One static strip per family. Only the time and camera uniforms change
## during playback. Strands in a bundle share an orbit and lift together.
func magnetic_strips(count: int, segments: int, grain: bool) -> MultiMeshInstance2D:
	var mesh := QuadMesh.new()
	mesh.subdivide_width = segments - 1
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = mesh
	batch.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = 7241
	for i in count:
		# The fourth channel selects a continuous loop, a particle carried
		# by a loop, or a free orbit. Keep all particles in the same draw.
		var carried := grain and i % 3 == 0
		var family := 0.5 if carried else float(grain)
		var group := (float(i % FLUX_GROUPS) + 0.5) / FLUX_GROUPS
		if grain:
			group = rng.randf()
			if carried:
				group = (floorf(group * FLUX_GROUPS) + 0.5) / FLUX_GROUPS
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
		batch.set_instance_custom_data(i, Color(group, rng.randf(), rng.randf(), family))
	var strips := MultiMeshInstance2D.new()
	strips.visible = false
	strips.multimesh = batch
	strips.material = magnetic_material
	world_viewport.add_child(strips)
	return strips


func update_magnetosphere(camera: EventHorizonCamera, center: Vector2, radius: float, clock: float, gain: float) -> void:
	flux_loops.visible = gain > 0.001 and is_visible_in_tree()
	charged_grains.visible = flux_loops.visible
	var infall_gain := smoothstep(0.15, 1.0, gain) if flux_loops.visible else 0.0
	infall.update_capture(clock, world_size, center, radius, infall_gain, camera)
	if not flux_loops.visible:
		return
	magnetic_material.set_shader_parameter("u_eye", camera.pos)
	magnetic_material.set_shader_parameter("u_right", camera.right)
	magnetic_material.set_shader_parameter("u_up", camera.up)
	magnetic_material.set_shader_parameter("u_fwd", camera.fwd)
	magnetic_material.set_shader_parameter("u_center", center * Vector2(world_size))
	magnetic_material.set_shader_parameter("u_size", Vector2(world_size))
	magnetic_material.set_shader_parameter("u_focus", 0.5 * world_size.y / camera.tan_y)
	magnetic_material.set_shader_parameter("u_shadow", maxf(1.0, radius * world_size.y))
	magnetic_material.set_shader_parameter("u_clock", clock)
	magnetic_material.set_shader_parameter("u_gain", gain)
	pass


func _build_dust() -> void:
	dust_layer = CanvasLayer.new()
	dust_layer.layer = 0
	uni_viewport.add_child(dust_layer)
	dust_instance = MultiMeshInstance2D.new()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_2D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	multimesh.mesh = quad
	dust_instance.multimesh = multimesh
	var base_material := ShaderMaterial.new()
	base_material.shader = DUST_SHADER
	dust_instance.material = base_material
	dust_layer.add_child(dust_instance)
	pass


func set_dust_count(target: int) -> void:
	if dust_instance == null:
		return
	var multimesh := dust_instance.multimesh
	multimesh.instance_count = 0
	multimesh.instance_count = maxi(1, target)
	dust_count = target
	var palette: Array[Color] = [
		Color(0.75, 0.82, 1.0),
		Color(0.55, 0.65, 1.0),
		Color(0.85, 0.55, 1.0),
		Color(1.0, 0.6, 0.85),
		Color(0.6, 0.95, 1.0),
	]
	var random_seed := 1337
	for index in range(multimesh.instance_count):
		random_seed = (random_seed * 16807) % 2147483647
		var rnd := float(random_seed) / 2147483647.0
		var z := 300.0 - pow(rnd, 0.9) * 700.0
		var spread := 30.0 + (300.0 - z) * 0.32
		random_seed = (random_seed * 16807) % 2147483647
		var angle := float(random_seed) / 2147483647.0 * TAU
		random_seed = (random_seed * 16807) % 2147483647
		var radius := pow(float(random_seed) / 2147483647.0, 0.6) * spread
		random_seed = (random_seed * 16807) % 2147483647
		var jitter := (float(random_seed) / 2147483647.0 - 0.5) * 30.0
		random_seed = (random_seed * 16807) % 2147483647
		var palette_index := int(float(random_seed) / 2147483647.0 * float(palette.size())) % palette.size()
		random_seed = (random_seed * 16807) % 2147483647
		var brightness := 0.08 + pow(float(random_seed) / 2147483647.0, 4.0) * 1.1
		var color := palette[palette_index]
		multimesh.set_instance_transform_2d(index, Transform2D.IDENTITY)
		multimesh.set_instance_custom_data(index, Color(cos(angle) * radius * 1.4, sin(angle) * radius * 0.8 + jitter, z, 0.6 + randf()))
		multimesh.set_instance_color(index, Color(color.r * brightness, color.g * brightness, color.b * brightness, 0.3))
	pass


func set_world_scale(value: float) -> void:
	world_scale = clampf(value, 0.25, 1.0)
	world_size = _world_resolution()
	if bh_viewport == null:
		return
	bh_viewport.size = world_size
	uni_viewport.size = world_size
	world_viewport.size = world_size
	prefilter_viewport.size = Vector2i(maxi(2, world_size.x / 2), maxi(2, world_size.y / 2))
	_build_bloom()
	_apply_tier_uniforms()
	_bind_textures()
	pass


func resize_stage(value: Vector2) -> void:
	stage_size = Vector2(maxf(value.x, 2.0), maxf(value.y, 2.0))
	size = stage_size
	if bh_viewport == null:
		return
	trail_a.size = Vector2i(int(stage_size.x), int(stage_size.y))
	trail_b.size = Vector2i(int(stage_size.x), int(stage_size.y))
	set_world_scale(world_scale)
	_bind_textures()
	pass


func _apply_tier_uniforms() -> void:
	if tier != null:
		bh_material.set_shader_parameter("u_steps", tier.steps)
		bh_material.set_shader_parameter("u_disk_layers", tier.disk_layers)
		# Reduce overlapping strips on fill-rate constrained devices.
		var fraction := clampf(tier.world_scale / 0.9, 0.4, 1.0)
		infall.set_quality(fraction)
		letters.set_quality(fraction)
		glass.chips.multimesh.visible_instance_count = int(EventHorizonGlass.PIECES * fraction)
		flux_loops.multimesh.visible_instance_count = int(STRANDS_PER_GROUP * fraction) * FLUX_GROUPS
		charged_grains.multimesh.visible_instance_count = int(GRAIN_COUNT * fraction)
		world_material.set_shader_parameter("u_res_y", float(world_size.y))
		prefilter_material.set_shader_parameter("u_threshold", 0.48)
	pass


func _bind_textures() -> void:
	if noise_texture != null:
		bh_material.set_shader_parameter("noise_tex", noise_texture)
		magnetic_material.set_shader_parameter("noise_tex", noise_texture)
		infall.set_noise(noise_texture)
		world_material.set_shader_parameter("noise_tex", noise_texture)
		final_material.set_shader_parameter("glass_noise", noise_texture)
		uni_material.set_shader_parameter("noise_tex", noise_texture)
	if sky_b_texture != null:
		bh_material.set_shader_parameter("film_tex", sky_b_texture)
		uni_material.set_shader_parameter("sky_tex", sky_b_texture)
	world_material.set_shader_parameter("bh_tex", bh_viewport.get_texture())
	world_material.set_shader_parameter("uni_tex", uni_viewport.get_texture())
	if debris != null:
		prefilter_material.set_shader_parameter("glow_front_tex", debris.front_glow.get_texture())
		final_material.set_shader_parameter("debris_back_tex", debris.back_color.get_texture())
		final_material.set_shader_parameter("debris_front_tex", debris.front_color.get_texture())
	final_material.set_shader_parameter("world_tex", world_viewport.get_texture())
	pass


## Bakes the tileable noise atlas and the universe sky once.
func bake_textures() -> void:
	if noise_texture != null:
		return
	noise_texture = await _bake(512, 512, NOISE_SHADER, {})
	# Reuse the universe atlas for escaping rays only after the film takes over.
	var sky_width := 1024 if tier == null else tier.sky_res
	var sky_height := 512 if tier == null else int(tier.sky_res * 0.5)
	sky_b_texture = await _bake(sky_width, sky_height, SKY_SHADER, {"u_variant": 1, "u_face_res": float(sky_width)})
	_bind_textures()
	pass


func _bake(width: int, height: int, shader: Shader, uniforms: Dictionary) -> ImageTexture:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(width, height)
	viewport.transparent_bg = false
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var base_material := ShaderMaterial.new()
	base_material.shader = shader
	for key: Variant in uniforms:
		base_material.set_shader_parameter(key, uniforms[key])
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.material = base_material
	viewport.add_child(rect)
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	if image == null:
		return null
	image.convert(Image.FORMAT_RGBA8)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


# ---------------------------------------------------------------- frame

func render_frame(effect_params: EventHorizonParams, bh_camera: EventHorizonCamera, uni_camera: EventHorizonCamera, bh_uv: Vector2, shadow_px: float, hot_pos: Vector3, time: float, disk_time: float, tunnel_travel: float, sky_angle: float, dt: float) -> void:
	var aspect := stage_size.x / maxf(stage_size.y, 1.0)
	var shadow_r := shadow_px / maxf(stage_size.y, 1.0)
	update_magnetosphere(bh_camera, bh_uv, shadow_r, disk_time, effect_params.observatory)
	if effect_params.bh > 0.002 and effect_params.tunnel < 1.0:
		_update_blackhole(effect_params, bh_camera, bh_uv, aspect, time, disk_time, hot_pos)
		set_universe_active(effect_params.uni > 0.002)
		if universe_active:
			_update_universe(effect_params, uni_camera, aspect, time, sky_angle)
	else:
		bh_rect.visible = false
		set_universe_active(false)
	world_material.set_shader_parameter("u_bh_mix", effect_params.bh if effect_params.bh > 0.002 else 0.0)
	world_material.set_shader_parameter("u_uni_mix", effect_params.uni if effect_params.uni > 0.002 else 0.0)
	world_material.set_shader_parameter("u_streak", effect_params.streak)
	var rush := bh_camera.rush * (0.52 + 0.77 * bh_camera.approach)
	world_material.set_shader_parameter("u_flight", Vector4(bh_camera.flight.x, rush, bh_camera.bank, 0.5 / bh_camera.tan_y))
	world_material.set_shader_parameter("u_tunnel", effect_params.tunnel)
	world_material.set_shader_parameter("u_travel", tunnel_travel)
	world_material.set_shader_parameter("u_hue", effect_params.hue)
	world_material.set_shader_parameter("u_collapse", effect_params.fade * effect_params.eruption_strength)
	world_material.set_shader_parameter("u_aperture", effect_params.aperture)
	world_material.set_shader_parameter("u_implode", effect_params.implode)
	world_material.set_shader_parameter("u_aspect", aspect)
	world_material.set_shader_parameter("u_bh_uv", bh_uv)
	world_material.set_shader_parameter("u_shadow_r", shadow_r)
	world_material.set_shader_parameter("u_encounter", effect_params.encounter)
	world_material.set_shader_parameter("u_res_y", float(world_size.y))

	if debris_active:
		_update_trail(effect_params, bh_uv, aspect, dt)

	var trail_texture: Texture2D = black_texture
	if trail_energy > 0:
		trail_texture = trail_b.get_texture() if use_trail_a else trail_a.get_texture()
	var glow_front: Texture2D = debris.front_glow.get_texture() if debris_active else black_texture
	if debris_active:
		final_material.set_shader_parameter("debris_back_tex", debris.back_color.get_texture())
		final_material.set_shader_parameter("debris_front_tex", debris.front_color.get_texture())
	prefilter_material.set_shader_parameter("world_tex", world_viewport.get_texture())
	prefilter_material.set_shader_parameter("trail_tex", trail_texture)
	prefilter_material.set_shader_parameter("glow_front_tex", glow_front)
	prefilter_material.set_shader_parameter("u_texel", Vector2(1.0 / float(world_size.x), 1.0 / float(world_size.y)))
	prefilter_material.set_shader_parameter("u_trail_gain", 1.0)
	prefilter_material.set_shader_parameter("u_bh_uv", bh_uv)
	prefilter_material.set_shader_parameter("u_aspect", aspect)
	prefilter_material.set_shader_parameter("u_lens", effect_params.lens)
	prefilter_material.set_shader_parameter("u_einstein", shadow_r * effect_params.einstein)
	prefilter_material.set_shader_parameter("u_shadow_r", shadow_r)
	prefilter_material.set_shader_parameter("u_mask_on", effect_params.lens_mask)

	bloom_levels = maxi(1, down_viewports.size())
	for level in range(bloom_levels):
		var base_material := down_materials[level]
		if level == 0:
			base_material.set_shader_parameter("src_tex", prefilter_viewport.get_texture())
			base_material.set_shader_parameter("u_texel", Vector2(1.0 / float(prefilter_viewport.size.x), 1.0 / float(prefilter_viewport.size.y)))
		else:
			base_material.set_shader_parameter("src_tex", down_viewports[level - 1].get_texture())
			base_material.set_shader_parameter("u_texel", Vector2(1.0 / float(down_viewports[level - 1].size.x), 1.0 / float(down_viewports[level - 1].size.y)))
	for level in range(up_viewports.size()):
		var base_material := up_materials[level]
		base_material.set_shader_parameter("src_tex", down_viewports[level].get_texture())
		base_material.set_shader_parameter("u_texel", Vector2(1.0 / float(down_viewports[level].size.x), 1.0 / float(down_viewports[level].size.y)))
		var low_texture: Texture2D
		if level + 1 < up_viewports.size():
			low_texture = up_viewports[level + 1].get_texture()
		else:
			low_texture = down_viewports[bloom_levels - 1].get_texture()
		base_material.set_shader_parameter("low_tex", low_texture)
		base_material.set_shader_parameter("u_weight", 0.9)
	var bloom_texture: Texture2D = up_viewports[0].get_texture() if not up_viewports.is_empty() else down_viewports[0].get_texture()

	final_material.set_shader_parameter("world_tex", world_viewport.get_texture())
	final_material.set_shader_parameter("bloom_tex", bloom_texture)
	final_material.set_shader_parameter("trail_tex", trail_texture)
	final_material.set_shader_parameter("glow_front_tex", glow_front)
	final_material.set_shader_parameter("u_res", stage_size)
	final_material.set_shader_parameter("u_idle", effect_params.observatory)
	final_material.set_shader_parameter("u_fullscreen", fullscreen_mix)
	final_material.set_shader_parameter("u_exposure", effect_params.exposure)
	final_material.set_shader_parameter("u_bloom_str", 0.135 * effect_params.bloom)
	final_material.set_shader_parameter("u_trail_gain", 1.0)
	final_material.set_shader_parameter("u_ca", effect_params.ca)
	final_material.set_shader_parameter("u_vignette", effect_params.vignette)
	final_material.set_shader_parameter("u_flash", effect_params.flash)
	final_material.set_shader_parameter("u_flash_col", Color(1.0 - effect_params.flash_cool * 0.18, 0.96 - effect_params.flash_cool * 0.04, 0.9 + effect_params.flash_cool * 0.1))
	final_material.set_shader_parameter("u_fade", effect_params.fade)
	final_material.set_shader_parameter("u_grain", effect_params.grain)
	final_material.set_shader_parameter("u_time", time)
	final_material.set_shader_parameter("u_debris_on", 1.0 if debris_active and debris.has_activity() else 0.0)
	final_material.set_shader_parameter("u_bh_uv", bh_uv)
	final_material.set_shader_parameter("u_aspect", aspect)
	final_material.set_shader_parameter("u_lens", effect_params.lens)
	final_material.set_shader_parameter("u_einstein", shadow_r * effect_params.einstein)
	final_material.set_shader_parameter("u_shadow_r", shadow_r)
	final_material.set_shader_parameter("u_mask_on", effect_params.lens_mask)
	glass.project(stage_size, bh_uv, shadow_r, effect_params.cover)
	var grip := smoothstep(0.0, 1.0, glass.grip) * (1.0 - smoothstep(0.0, EventHorizonGlass.UNLOAD_SECONDS, glass.release_time))
	letters.project(self, stage_size, bh_uv, shadow_r, glass.state, grip if not debris_active else 0.0, effect_params.cover, dt)
	pass


func set_universe_active(active: bool) -> void:
	if universe_active == active:
		return
	universe_active = active
	if uni_rect != null:
		uni_rect.visible = active
	if uni_viewport != null:
		uni_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	pass


func set_fullscreen(target: float, dt: float) -> void:
	var target_mix := clampf(target, 0.0, 1.0)
	fullscreen_mix += (target_mix - fullscreen_mix) * (1.0 - exp(-dt * 6.0))
	pass


func set_shake(shake_px: Vector2) -> void:
	if final_material != null:
		final_material.set_shader_parameter("u_shake", Vector2(shake_px.x / maxf(stage_size.x, 1.0), shake_px.y / maxf(stage_size.y, 1.0)))
	pass


func _update_blackhole(effect_params: EventHorizonParams, camera: EventHorizonCamera, bh_uv: Vector2, aspect: float, time: float, disk_time: float, hot_pos: Vector3) -> void:
	bh_rect.visible = true
	bh_material.set_shader_parameter("u_idle", effect_params.observatory)
	var capture_age := infall.capture_age()
	bh_material.set_shader_parameter("u_capture_age", capture_age)
	# The sky's slowest common angular frequency is 0.01 rad/s. Bound
	# its phase before conversion to the GPU's single-precision clock.
	var light_clock := Vector2(fposmod(disk_time, TAU * 100.0), effect_params.idle_rate) if infall.visible else Vector2.ZERO
	bh_material.set_shader_parameter("u_light_clock", light_clock)
	if infall.visible:
		bh_material.set_shader_parameter("u_light_flow", EventHorizonInfall.light_flow(disk_time, capture_age, effect_params.idle_rate))
	bh_material.set_shader_parameter("u_critical", camera.critical_impact())
	bh_material.set_shader_parameter("u_age", effect_params.eruption_age)
	bh_material.set_shader_parameter("u_strength", effect_params.eruption_strength)
	bh_material.set_shader_parameter("u_film", effect_params.sky_reveal * fullscreen_mix)
	bh_material.set_shader_parameter("u_res", Vector2(world_size))
	bh_material.set_shader_parameter("u_cam_pos", camera.pos)
	bh_material.set_shader_parameter("u_fwd", camera.fwd)
	bh_material.set_shader_parameter("u_right", camera.right)
	bh_material.set_shader_parameter("u_up", camera.up)
	bh_material.set_shader_parameter("u_tan_half", Vector2(camera.tan_x, camera.tan_y))
	bh_material.set_shader_parameter("u_shift", Vector2(camera.shift_x, camera.shift_y))
	bh_material.set_shader_parameter("u_aspect", aspect)
	bh_material.set_shader_parameter("u_bh_uv", bh_uv)
	bh_material.set_shader_parameter("u_time", time)
	bh_material.set_shader_parameter("u_disk_time", disk_time)
	bh_material.set_shader_parameter("u_disk_bright", effect_params.disk_bright)
	bh_material.set_shader_parameter("u_beaming", effect_params.beaming)
	bh_material.set_shader_parameter("u_haze", effect_params.haze)
	bh_material.set_shader_parameter("u_ring_boost", effect_params.ring_boost)
	bh_material.set_shader_parameter("u_escape", maxf(camera.distance() * 1.02, 32.0))
	bh_material.set_shader_parameter("u_hole_depth", camera.distance())
	bh_material.set_shader_parameter("u_ripple", effect_params.ripple)
	bh_material.set_shader_parameter("u_ripple_r", effect_params.ripple_r)
	bh_material.set_shader_parameter("u_waves", effect_params.waves)
	bh_material.set_shader_parameter("u_hot_pos", hot_pos)
	bh_material.set_shader_parameter("u_hot", effect_params.hot)
	bh_material.set_shader_parameter("u_burst", clampf(effect_params.kick * 2.5 + effect_params.consume * 0.7 + effect_params.waves * 0.25, 0.0, 1.6))
	pass


func _update_universe(effect_params: EventHorizonParams, camera: EventHorizonCamera, aspect: float, time: float, sky_angle: float) -> void:
	uni_rect.visible = true
	uni_material.set_shader_parameter("u_res", Vector2(world_size))
	uni_material.set_shader_parameter("u_cam_pos", camera.pos)
	uni_material.set_shader_parameter("u_fwd", camera.fwd)
	uni_material.set_shader_parameter("u_right", camera.right)
	uni_material.set_shader_parameter("u_up", camera.up)
	uni_material.set_shader_parameter("u_tan_half", Vector2(camera.tan_x, camera.tan_y))
	uni_material.set_shader_parameter("u_sky_angle", sky_angle)
	uni_material.set_shader_parameter("u_time", time)
	uni_material.set_shader_parameter("u_gain", effect_params.uni_gain)
	if dust_instance != null:
		var base_material := dust_instance.material as ShaderMaterial
		base_material.set_shader_parameter("u_cam_pos", camera.pos)
		base_material.set_shader_parameter("u_fwd", camera.fwd)
		base_material.set_shader_parameter("u_right", camera.right)
		base_material.set_shader_parameter("u_up", camera.up)
		base_material.set_shader_parameter("u_tan_half", Vector2(camera.tan_x, camera.tan_y))
		base_material.set_shader_parameter("u_size", Vector2(world_size))
		base_material.set_shader_parameter("u_time", time)
		base_material.set_shader_parameter("u_px_scale", world_size.y / (2.0 * maxf(camera.tan_y, 0.001)))
	pass


func _update_trail(effect_params: EventHorizonParams, bh_uv: Vector2, aspect: float, dt: float) -> void:
	var active := debris != null and debris.has_activity()
	if active:
		trail_energy = 150
	elif trail_energy > 0:
		trail_energy -= 1
	if trail_energy <= 0:
		return
	var decay := exp(-dt / 0.11)
	var spin := dt * 0.55 * (0.4 + effect_params.swirl)
	var inflow := dt * 0.22 * (0.3 + effect_params.gravity)
	trail_a_material.set_shader_parameter("prev_tex", trail_b.get_texture())
	trail_b_material.set_shader_parameter("prev_tex", trail_a.get_texture())
	trail_a_material.set_shader_parameter("glow_tex", debris.back_glow.get_texture() if debris != null else null)
	trail_b_material.set_shader_parameter("glow_tex", debris.back_glow.get_texture() if debris != null else null)
	for trail_material: ShaderMaterial in [trail_a_material, trail_b_material]:
		trail_material.set_shader_parameter("u_center", bh_uv)
		trail_material.set_shader_parameter("u_aspect", aspect)
		trail_material.set_shader_parameter("u_decay", decay)
		trail_material.set_shader_parameter("u_spin", spin)
		trail_material.set_shader_parameter("u_inflow", inflow)
	use_trail_a = not use_trail_a
	pass
