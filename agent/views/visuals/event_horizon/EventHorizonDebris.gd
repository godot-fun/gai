class_name EventHorizonDebris
extends Control

## Page destruction, deliberately simple and robust:
##
##   HOME  — the page trembles and leans toward the hole. The real controls keep that
##           tremble in their layout, and the same tremble is mirrored by snapshot quads
##           drawn *in front of* the black hole, so text and icons stay readable on top of
##           the event horizon instead of vanishing behind it.
##   FLY   — the control is hidden and replaced by one snapshot quad that jumps inward
##           along a short unwinding spiral, keeping the page's original pixels.
##   BEAM  — at the edge of the shadow it bursts into additive light streaks that orbit
##           the black hole in the disk plane, spiral in and vanish at the horizon.
##
## Layer order: the star field is the bottom layer, the black hole and its light sit on
## top of it, and the page is the front layer — the observatory is the backdrop of the
## interface, never a lid over it.

const SHARD_COLOR_SHADER := preload("res://agent/views/visuals/event_horizon/eh_shard.gdshader")
const PARTICLE_SHADER := preload("res://agent/views/visuals/event_horizon/eh_beam.gdshader")
const CUSTOM_FLAGS := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)

## screens shorter than this are treated as fully absorbed
const ABSORB_RADIUS := 1.6

enum Kind { LABEL, BLOCK }
enum St { HOME, FLY, ABSORBED, GONE }


class ShardCanvas extends Node2D:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var texture: Texture2D

	func _draw() -> void:
		if points.is_empty():
			return
		var texture_rid := texture.get_rid() if texture != null else RID()
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), indices, points, colors, uvs, PackedInt32Array(), PackedFloat32Array(), texture_rid)
		pass


var camera: EventHorizonCamera
var params: EventHorizonParams
var exclude_root: Node

var snapshot_texture: ImageTexture
var snapshot_sample: Image
var snapshot_size := Vector2.ONE
var noise_texture: Texture2D

var bodies: Array[Dictionary] = []
var releasing := false
var finishing := false
var time := 0.0
var shatter_events := 0
var shards_alive := 0
var particles_alive := 0
var count := 0

var stage_size := Vector2(1280.0, 720.0)
var bh_pos := Vector2.ZERO
var shadow_px := 100.0

## One flying page quad per measured control.
var flies: Array[Dictionary] = []

# ---------------------------------------------------------------- beams (SoA)
var beam_cap := 3200
var beam_head := 0
var beam_high := 0
## 0 at the start of the film, 1 at the accretion climax: the golden ring thickens with it.
var ring_energy := 0.0
## 0 while sparks are still being emitted, 1 once the whole swarm is being swallowed.
var collapse := 0.0
var ambient_accum := 0.0
## Rays waiting for their moment so the ring fills in over time instead of popping in.
var pending_rays: Array[Dictionary] = []
var beam_on := PackedByteArray()
var beam_angle := PackedFloat32Array()
var beam_radius := PackedFloat32Array()
var beam_prev_angle := PackedFloat32Array()
var beam_prev_radius := PackedFloat32Array()
var beam_life := PackedFloat32Array()
var beam_max_life := PackedFloat32Array()
var beam_size := PackedFloat32Array()
var beam_rate := PackedFloat32Array()
var beam_tail := PackedFloat32Array()
var beam_color := PackedFloat32Array()
var beam_radial := PackedFloat32Array()
var beam_flare := PackedFloat32Array()
var beam_pos := PackedVector2Array()
var beam_vel := PackedVector2Array()
var flare_timer := 0.0

var front_color: SubViewport
var back_color: SubViewport
var front_glow: SubViewport
var back_glow: SubViewport
var front_color_node: ShardCanvas
var front_glow_node: ShardCanvas
var back_color_node: ShardCanvas
var back_glow_node: ShardCanvas
var particle_front_node: ShardCanvas
var particle_back_node: ShardCanvas
var shard_material: ShaderMaterial
var particle_material: ShaderMaterial

var piece_points := PackedVector2Array()
var piece_colors := PackedColorArray()
var piece_uvs := PackedVector2Array()
var piece_indices := PackedInt32Array()
var beam_points := PackedVector2Array()
var beam_colors := PackedColorArray()
var beam_uvs := PackedVector2Array()
var beam_indices := PackedInt32Array()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	front_color = _make_viewport("FrontColor")
	back_color = _make_viewport("BackColor")
	front_glow = _make_viewport("FrontGlow")
	back_glow = _make_viewport("BackGlow")
	front_color_node = _add_canvas(front_color, false)
	back_color_node = _add_canvas(back_color, false)
	front_glow_node = _add_canvas(front_glow, true)
	back_glow_node = _add_canvas(back_glow, true)
	particle_front_node = _add_particle_canvas(front_glow)
	particle_back_node = _add_particle_canvas(back_glow)
	pass


func _make_viewport(node_name: String) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.name = node_name
	viewport.transparent_bg = true
	viewport.use_hdr_2d = true
	viewport.disable_3d = true
	# The pipeline wakes all four page layers together at film start.
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	return viewport


func _add_canvas(viewport: SubViewport, additive: bool) -> ShardCanvas:
	var canvas := ShardCanvas.new()
	if not additive:
		if shard_material == null:
			shard_material = ShaderMaterial.new()
			shard_material.shader = SHARD_COLOR_SHADER
		canvas.material = shard_material
	viewport.add_child(canvas)
	return canvas


func _add_particle_canvas(viewport: SubViewport) -> ShardCanvas:
	var canvas := ShardCanvas.new()
	if particle_material == null:
		particle_material = ShaderMaterial.new()
		particle_material.shader = PARTICLE_SHADER
	canvas.material = particle_material
	viewport.add_child(canvas)
	return canvas


func configure(tier: EventHorizonQuality.TierSpec) -> void:
	beam_cap = maxi(1600, tier.particles * 2)
	_allocate_beams()
	pass


func _allocate_beams() -> void:
	beam_on.resize(beam_cap)
	beam_angle.resize(beam_cap)
	beam_radius.resize(beam_cap)
	beam_prev_angle.resize(beam_cap)
	beam_prev_radius.resize(beam_cap)
	beam_life.resize(beam_cap)
	beam_max_life.resize(beam_cap)
	beam_size.resize(beam_cap)
	beam_rate.resize(beam_cap)
	beam_tail.resize(beam_cap)
	beam_color.resize(beam_cap * 3)
	beam_radial.resize(beam_cap)
	beam_flare.resize(beam_cap)
	beam_pos.resize(beam_cap)
	beam_vel.resize(beam_cap)
	beam_on.fill(0)
	beam_head = 0
	beam_high = 0
	particles_alive = 0
	pass


func set_stage_size(value: Vector2) -> void:
	stage_size = Vector2(maxf(value.x, 2.0), maxf(value.y, 2.0))
	for viewport: SubViewport in [front_color, back_color, front_glow, back_glow]:
		if viewport != null:
			viewport.size = Vector2i(int(stage_size.x), int(stage_size.y))
	pass


func set_snapshot(image: Image) -> void:
	if image == null:
		snapshot_texture = null
		snapshot_sample = null
		return
	var texture_image := image.duplicate() as Image
	texture_image.convert(Image.FORMAT_RGBA8)
	texture_image.generate_mipmaps()
	snapshot_texture = ImageTexture.create_from_image(texture_image)
	snapshot_size = Vector2(texture_image.get_width(), texture_image.get_height())
	var small := texture_image.duplicate() as Image
	small.resize(maxi(1, int(snapshot_size.x * 0.5)), maxi(1, int(snapshot_size.y * 0.5)), Image.INTERPOLATE_BILINEAR)
	snapshot_sample = small
	pass


func set_noise_texture(texture: Texture2D) -> void:
	noise_texture = texture
	if shard_material != null:
		shard_material.set_shader_parameter("noise_tex", noise_texture)
	pass


func can_shatter() -> bool:
	return snapshot_texture != null


func has_activity() -> bool:
	# The final composite only samples the debris layers while this is true. Shaking
	# bodies are already drawn as snapshot quads, so the page has to stay composited
	# from the very first frame of the film.
	return not bodies.is_empty() or count > 0 or particles_alive > 0


# ---------------------------------------------------------------- measuring

## Collects every visible control under [param root] as a page body.
func measure(root: Node, excluded: Array[Node], bh: Vector2) -> int:
	var controls: Array[Control] = []
	_collect_controls(root, excluded, controls)
	var found: Array[Dictionary] = []
	var random_seed := 7
	for control: Control in controls:
		if not is_instance_valid(control) or control.is_queued_for_deletion():
			continue
		if control.get_parent() is SubViewport:
			continue
		var rect := control.get_global_rect()
		if rect.size.x < 10.0 or rect.size.y < 8.0:
			continue
		if not control.is_visible_in_tree():
			continue
		var area := rect.size.x * rect.size.y
		if area > stage_size.x * stage_size.y * 0.42:
			continue
		# Only leaf content is drawn. Containers reproduce the same pixels as their
		# children but at the container's rect, which shows the page twice at two scales.
		if not _is_leaf_content(control):
			continue
		random_seed = (random_seed * 16807) % 2147483647
		var rnd := float(random_seed) / 2147483647.0
		found.append({
			"node": control,
			"kind": Kind.LABEL if (control is Label or control is RichTextLabel) else Kind.BLOCK,
			"boost": 2.2 if (control is Button or control is LineEdit) else 1.0,
			"hx": rect.position.x,
			"hy": rect.position.y,
			"hw": rect.size.x,
			"hh": rect.size.y,
			"cx": rect.position.x + rect.size.x * 0.5,
			"cy": rect.position.y + rect.size.y * 0.5,
			"seed": rnd,
			"rank": 0.0,
			"state": St.HOME,
			"release_at": 0.0,
			"fly_time": 0.0,
			"fly_duration": 0.62,
			"spin": 0.0,
			"screen": Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.5),
			"prev_screen": Vector2.ZERO,
			"quad_rotation": 0.0,
			"quad_scale": 1.0,
			"scale": 1.0,
			"alpha": 1.0,
			"stretch": 1.0,
			"home_position": control.position,
			"home_rotation": control.rotation,
			"home_scale": control.scale,
			"home_pivot": control.pivot_offset,
			"home_visible": control.visible,
			"home_modulate": control.modulate,
		})
		if found.size() >= 500:
			break
	var order: Array[int] = []
	for index in range(found.size()):
		order.append(index)
	order.sort_custom(func(a: int, b: int) -> bool:
		return Vector2(found[a]["cx"], found[a]["cy"]).distance_to(bh) < Vector2(found[b]["cx"], found[b]["cy"]).distance_to(bh)
	)
	for rank in range(order.size()):
		found[order[rank]]["rank"] = float(rank) / float(maxi(order.size() - 1, 1))
	bodies = found
	return bodies.size()


func _is_leaf_content(control: Control) -> bool:
	return control is Label or control is RichTextLabel or control is Button or control is LineEdit or control is TextureRect


func _has_dominant_child(control: Control, rect: Rect2) -> bool:
	var own := maxf(rect.get_area(), 1.0)
	for child in control.get_children():
		if not (child is Control) or not (child as Control).is_visible_in_tree():
			continue
		if (child as Control).get_global_rect().get_area() >= own * 0.7:
			return true
	return false


func _collect_controls(node: Node, excluded: Array[Node], out: Array[Control]) -> void:
	if node == self or node == exclude_root or self.is_ancestor_of(node):
		return
	if exclude_root != null and is_instance_valid(exclude_root) and exclude_root.is_ancestor_of(node):
		return
	var skip_self := false
	for excluded_node: Node in excluded:
		if is_instance_valid(excluded_node) and node == excluded_node:
			skip_self = true
			break
	if not skip_self and node is Control:
		out.append(node)
	for child in node.get_children():
		_collect_controls(child, excluded, out)
	pass


# ---------------------------------------------------------------- lifecycle

## Prepares the film: measures (if needed) and keeps every control live for the shake.
func begin_destroy(root: Node, excluded: Array[Node], bh: Vector2) -> void:
	clear_all()
	if bodies.is_empty() and root != null:
		measure(root, excluded, bh)
	# The real controls stay visible and shake in place while the hole wakes up; each one
	# is hidden only at the instant gravity takes it (see `_start_fly`). The same tremble
	# is mirrored by snapshot quads in the front layer, so the page reads on top of the
	# black hole from the first frame of the film.
	for body: Dictionary in bodies:
		body["state"] = St.HOME
		body["screen"] = Vector2(body["cx"], body["cy"])
		body["quad_rotation"] = 0.0
		body["quad_scale"] = 1.0
	pass


## Staggers the handover: the closest element goes first, the far ones follow.
func begin_release() -> void:
	releasing = true
	var random_seed := 99
	for body: Dictionary in bodies:
		if body["state"] != St.HOME:
			continue
		random_seed = (random_seed * 16807) % 2147483647
		var rnd := float(random_seed) / 2147483647.0
		body["release_at"] = time + 0.75 + float(body["rank"]) * 4.2 + rnd * 0.3
		body["fly_duration"] = 0.55 + rnd * 0.4
		body["spin"] = randf_range(0.8, 1.9) * (1.0 if rnd > 0.5 else -1.0)
	pass


func force_finish() -> void:
	finishing = true
	for body: Dictionary in bodies:
		if body["state"] == St.HOME:
			body["release_at"] = minf(float(body["release_at"]), time + 0.05)
		elif body["state"] == St.FLY:
			body["fly_time"] = maxf(float(body["fly_time"]), float(body["fly_duration"]) * 0.55)
	pass


func drain(seconds: float) -> void:
	for index in range(beam_high):
		if beam_on[index] == 0:
			continue
		beam_max_life[index] = minf(beam_max_life[index], beam_life[index] + seconds * randf_range(0.6, 1.0))
	pass


func finalize() -> void:
	for body: Dictionary in bodies:
		if body["state"] == St.HOME or body["state"] == St.FLY:
			_hide_body(body)
			body["state"] = St.GONE
	flies.clear()
	count = 0
	shards_alive = 0
	if not beam_on.is_empty():
		beam_on.fill(0)
	beam_head = 0
	beam_high = 0
	particles_alive = 0
	pending_rays.clear()
	ring_energy = 0.0
	ambient_accum = 0.0
	_build_meshes()
	pass


func clear_all() -> void:
	for body: Dictionary in bodies:
		_restore_body(body)
	bodies.clear()
	flies.clear()
	releasing = false
	finishing = false
	count = 0
	shards_alive = 0
	if not beam_on.is_empty():
		beam_on.fill(0)
	beam_head = 0
	beam_high = 0
	particles_alive = 0
	pending_rays.clear()
	ring_energy = 0.0
	ambient_accum = 0.0
	_build_meshes()
	pass


func hide_all() -> void:
	for body: Dictionary in bodies:
		_hide_body(body)
	pass


func restore_all() -> void:
	for body: Dictionary in bodies:
		_restore_body(body)
	pass


func start_rebuild() -> void:
	clear_all()
	pass


func force_land_all() -> void:
	clear_all()
	pass


func rebuild_done() -> bool:
	return true


func _hide_body(body: Dictionary) -> void:
	var node: Variant = body["node"]
	if node is Control and is_instance_valid(node):
		(node as Control).visible = false
	pass


func _restore_body(body: Dictionary) -> void:
	var node: Variant = body["node"]
	if node is Control and is_instance_valid(node):
		var control := node as Control
		control.position = body["home_position"]
		control.rotation = body["home_rotation"]
		control.scale = body["home_scale"]
		control.pivot_offset = body["home_pivot"]
		control.modulate = body["home_modulate"]
		control.visible = body["home_visible"]
	pass


# ---------------------------------------------------------------- frame

func update(dt: float, effect_params: EventHorizonParams, effect_camera: EventHorizonCamera, bh: Vector2, shadow_radius: float) -> void:
	params = effect_params
	camera = effect_camera
	bh_pos = bh
	shadow_px = maxf(shadow_radius, 6.0)
	time += dt
	# 0 while the swarm is still being fed, 1 when it is time to fall in.
	collapse = clampf((params.consume - 0.45) / 0.55, 0.0, 1.0)
	# The golden ring is fed by everything that falls in: it starts with a few faint arcs
	# and thickens through the sequence instead of appearing all at once.
	var ring_target := clampf(0.06 + params.gravity * 0.16 + params.consume * 0.95, 0.0, 1.0)
	ring_energy += (ring_target - ring_energy) * (1.0 - exp(-dt / 1.1))
	# The swarm grows denser and denser through the accretion, then stops being fed the
	# moment the collapse begins so the whole field can fall in together.
	if collapse < 0.35 and params.bh > 0.5 and params.eruption_age < 0.0:
		ambient_accum += dt * (14.0 + 2600.0 * pow(ring_energy, 2.0)) * (1.0 - collapse * 2.8)
		while ambient_accum >= 1.0:
			ambient_accum -= 1.0
			_spawn_beam(
				randf() * TAU,
				shadow_px * (1.02 + pow(randf(), 1.25) * 7.0),
				_gold_color(),
				randf_range(0.35, 1.9),
				randf_range(1.2, 3.2)
			)
	for body: Dictionary in bodies:
		match body["state"]:
			St.HOME:
				_update_shake(body, dt)
				if releasing and time >= float(body["release_at"]):
					_start_fly(body)
			St.FLY:
				_update_fly(body, dt)
			_:
				pass
	_update_beams(dt)
	_build_meshes()
	pass


## Trembles in place and leans toward the hole, like something is tugging at it.
func _update_shake(body: Dictionary, dt: float) -> void:
	if params.pull <= 0.0005 and params.tremor <= 0.0005:
		return
	var seed_value: float = float(body["seed"]) * 50.0
	var center := Vector2(body["cx"], body["cy"])
	var delta := bh_pos - center
	var distance := maxf(delta.length(), 1.0)
	var unit := delta / distance
	var force := minf(1.4, 2.2 * shadow_px / (distance + shadow_px * 0.2))
	# The tremble starts as a slow, barely visible shiver and winds up: the phase rate
	# grows steeply with the tremor envelope, so an element visibly accelerates from a
	# faint sway into a violent shake before it is taken.
	var energy := clampf(params.tremor, 0.0, 1.0)
	var boost := minf(float(body["boost"]), 1.6)
	var phase := float(body.get("shake_phase", 0.0)) + dt * (0.6 + 7.5 * pow(energy, 2.2))
	body["shake_phase"] = phase
	var amp: float = pow(energy, 1.9) * (2.2 + 8.5 * force) * boost
	# A slow sway is the first thing you can see; the fast jitter only appears once the
	# hole has really started pulling.
	var sway := Vector2(
		sin(time * 1.6 + seed_value) * 0.7,
		cos(time * 1.3 + seed_value * 1.3) * 0.7
	) * (energy * force * 2.4 * boost)
	var jitter := Vector2(
		sin(phase * 1.7 + seed_value) * 0.7 + sin(phase * 3.1 + seed_value * 1.7) * 0.3,
		cos(phase * 1.9 + seed_value * 2.3) * 0.7 + sin(phase * 3.7 + seed_value * 0.9) * 0.3
	) * amp
	var offset := sway + jitter
	var tug: float = params.pull * force * shadow_px * (0.13 + 0.05 * sin(time * 6.5 + seed_value))
	var side := 1.0 if unit.x * 0.3 - unit.y >= 0.0 else -1.0
	body["screen"] = center + unit * tug + offset
	body["quad_rotation"] = (params.pull * force * 0.06 + pow(energy, 2.0) * 0.05) * sin(phase * 0.6 + seed_value) * side
	body["quad_scale"] = 1.0 + pow(energy, 2.0) * 0.035 * sin(phase * 0.9 + seed_value)
	# Shake the live control itself as well: the snapshot quad mirrors the same offset, so
	# the page trembles identically in front of the hole and under the transparent edge.
	var node: Variant = body["node"]
	if node is Control and is_instance_valid(node):
		var control := node as Control
		var home_position: Vector2 = body["home_position"]
		control.pivot_offset = control.size * 0.5
		control.position = home_position + (body["screen"] - center)
		control.rotation = float(body["quad_rotation"])
		var base_scale := maxf(float(body["quad_scale"]), 0.2)
		control.scale = Vector2(base_scale, 1.0 / sqrt(base_scale))
	pass


## Hides the live control and launches the snapshot quad towards the hole.
func _start_fly(body: Dictionary) -> void:
	body["state"] = St.FLY
	body["fly_time"] = 0.0
	# Continue from where the tremble left the piece instead of snapping back to its
	# layout position: the shake and the fall are one continuous motion.
	body["fly_start"] = body["screen"]
	body["prev_screen"] = body["screen"]
	body["scale"] = 1.0
	body["alpha"] = 1.0
	body["stretch"] = 1.0
	_hide_body(body)
	flies.append(body)
	count = flies.size()
	shards_alive = count
	pass


## Short spiral into the hole: accelerate, then hand over to light at the inner edge.
func _update_fly(body: Dictionary, dt: float) -> void:
	var duration := maxf(float(body["fly_duration"]), 0.2)
	body["fly_time"] = float(body["fly_time"]) + dt
	var u := clampf(float(body["fly_time"]) / duration, 0.0, 1.0)
	var start_screen: Vector2 = body["fly_start"] if body.has("fly_start") else Vector2(body["cx"], body["cy"])
	var start_delta := start_screen - bh_pos
	var start_radius := maxf(start_delta.length(), ABSORB_RADIUS + 1.0)
	var start_angle := atan2(start_delta.y, start_delta.x)
	# Accelerating approach: the last third covers most of the distance.
	var linear := u * u * (3.0 - 2.0 * u)
	var rush := pow(u, 2.4)
	var blend := clampf(linear * 0.35 + rush * 0.65, 0.0, 1.0)
	var angle := start_angle + float(body["spin"]) * blend
	var radius := start_radius * (1.0 - blend)
	var screen := bh_pos + Vector2(cos(angle), sin(angle)) * radius
	# Residual tremble while the piece is still being pulled loose, fading out with the rush.
	var shake_left := clampf(1.0 - blend * 2.0, 0.0, 1.0) * params.tremor
	var jitter := Vector2(
		sin(time * 47.0 + float(body["seed"]) * 61.0) + sin(time * 83.0 + float(body["seed"]) * 23.0) * 0.5,
		sin(time * 53.0 + float(body["seed"]) * 37.0) + sin(time * 71.0 + float(body["seed"]) * 13.0) * 0.5
	) * (shake_left * 3.0)
	var rim := maxf(shadow_px * 1.02, 6.0)
	radius = maxf(radius, rim)
	screen = bh_pos + Vector2(cos(angle), sin(angle)) * radius
	body["prev_screen"] = body["screen"]
	body["screen"] = screen + jitter
	# Tidal stretch: the near side is pulled harder than the far side, so the piece smears
	# along its fall instead of staying a recognisable icon chip.
	var tidal := clampf(1.0 - (radius - shadow_px) / (shadow_px * 2.2), 0.0, 1.0)
	body["stretch"] = (1.0 + clampf((screen - Vector2(body["prev_screen"])).length() / 60.0, 0.0, 2.2)) * (1.0 + 1.8 * tidal)
	body["alpha"] = 1.0
	# The piece is squeezed as it approaches the shadow: by the time it touches the rim
	# it has shrunk to nothing and hands the rest of its matter over to the orbiting light.
	var outside := maxf(radius - shadow_px, 0.0)
	var span := maxf(start_radius - shadow_px, 1.0)
	var shrink := clampf(outside / span, 0.0, 1.0) * (1.0 - clampf((u - 0.65) / 0.35, 0.0, 1.0) * 0.55)
	body["scale"] = pow(clampf(shrink, 0.0, 1.0), 0.85)
	# Matter is stripped off all the way in: the piece leaves a ribbon of golden light that
	# stays on its own orbit instead of a single burst at the end.
	var size_hint := clampf(sqrt(float(body["hw"]) * float(body["hh"])) / 42.0, 1.0, 3.6)
	# Only close to the hole does the piece shed light: rays released far out would read as
	# straight spokes flying at the shadow instead of arcs orbiting it.
	if radius <= shadow_px * 3.0:
		body["shed"] = float(body.get("shed", 0.0)) + dt * (14.0 + 40.0 * size_hint)
		while float(body["shed"]) >= 1.0:
			body["shed"] = float(body["shed"]) - 1.0
			_spawn_beam(
				angle + randf_range(-0.25, 0.25),
				minf(radius * randf_range(0.9, 1.15), shadow_px * 3.4),
				_gold_color(),
				size_hint * randf_range(0.6, 1.6),
				randf_range(1.8, 3.8)
			)
	if u >= 1.0 or radius <= rim + 0.5:
		_absorb(body)
	pass


## Turns the arriving piece into orbits of light around the hole.
func _absorb(body: Dictionary) -> void:
	body["state"] = St.ABSORBED
	shatter_events += 1
	var remaining: Array[Dictionary] = []
	for piece: Dictionary in flies:
		if piece != body:
			remaining.append(piece)
	flies = remaining
	count = flies.size()
	shards_alive = count
	var screen := Vector2(body["screen"])
	var delta := screen - bh_pos
	var base_angle := atan2(delta.y, delta.x)
	var size_hint := clampf(sqrt(float(body["hw"]) * float(body["hh"])) / 42.0, 1.0, 3.6)
	var amount := int(clampf(40.0 + size_hint * 34.0, 40.0, 96.0))
	# The arriving piece feeds the ring: rays are queued with staggered delays, so the
	# golden filaments keep swelling for a while after each piece is swallowed.
	var spread := lerpf(1.6, 0.35, ring_energy)
	for index in range(amount):
		pending_rays.append({
			"delay": pow(randf(), 0.8) * spread,
			"angle": base_angle + randf_range(-1.15, 1.15),
			"radius": shadow_px * (1.02 + pow(randf(), 1.6) * 2.6),
			"color": _gold_color(),
			"size": size_hint * randf_range(0.7, 2.8),
			"life": randf_range(2.2, 4.6),
		})
	pass


## Golden disk light, only a memory of the page colour it came from.
func _gold_color() -> Color:
	return Color(1.0, 0.5, 0.14).lerp(Color(1.0, 0.8, 0.42), randf_range(0.0, 0.75))


func _spawn_beam(angle: float, radius: float, color: Color, beam_scale: float, life: float) -> void:
	if beam_cap <= 0:
		return
	var index := beam_head
	beam_head = (beam_head + 1) % beam_cap
	if beam_on[index] == 0:
		particles_alive += 1
	beam_on[index] = 1
	beam_angle[index] = angle
	beam_radius[index] = radius
	beam_prev_angle[index] = angle
	beam_prev_radius[index] = radius
	var pos := bh_pos + Vector2(cos(angle), sin(angle)) * radius
	beam_pos[index] = pos
	# Fireworks, not orbits: most sparks are flung outwards with a strong random component,
	# so the field reads as a chaotic spray instead of a rotating ring of streaks.
	var radial := (pos - bh_pos).normalized()
	var tangent := Vector2(-radial.y, radial.x)
	var spin_sign := 1.0 if randf() < 0.62 else -1.0
	var burst := randf_range(120.0, 620.0)
	var sideways := randf_range(-0.9, 0.9)
	var direction := (tangent * spin_sign + radial * (0.35 + randf() * 0.9) + Vector2(sideways, sideways)).normalized()
	beam_vel[index] = direction * burst
	# A short random delay makes the rays appear gradually instead of popping in as a group.
	beam_life[index] = -randf_range(0.0, 0.5)
	beam_max_life[index] = life
	beam_size[index] = maxf(beam_scale, 0.35)
	# Every filament gets its own orbital rate and arc length so the ring reads as a crowd
	# of separate golden rays instead of a single rotating texture.
	beam_rate[index] = randf_range(0.72, 1.35)
	beam_tail[index] = randf_range(0.045, 0.12)
	# Most rays are thrown outwards before the disk's pull reels them back: that is what
	# gives the ring its eruption instead of a clean rotating hoop.
	beam_radial[index] = randf_range(-18.0, 130.0)
	beam_flare[index] = randf_range(0.0, TAU)
	var brightness := randf_range(0.65, 1.25)
	beam_color[index * 3] = color.r * brightness
	beam_color[index * 3 + 1] = color.g * brightness
	beam_color[index * 3 + 2] = color.b * brightness
	if index + 1 > beam_high:
		beam_high = index + 1
	pass


func _update_beams(dt: float) -> void:
	# Release queued rays as their delay expires: the ring grows denser frame by frame.
	if not pending_rays.is_empty():
		var still_waiting: Array[Dictionary] = []
		for ray: Dictionary in pending_rays:
			ray["delay"] = float(ray["delay"]) - dt
			if float(ray["delay"]) <= 0.0:
				_spawn_beam(float(ray["angle"]), float(ray["radius"]), ray["color"], float(ray["size"]), float(ray["life"]))
			else:
				still_waiting.append(ray)
		pending_rays = still_waiting
	if beam_high == 0:
		particles_alive = 0
		return
	var alive := 0
	# Every so often the disk spits out a wave of light from a few hot angles.
	flare_timer -= dt
	if flare_timer <= 0.0:
		flare_timer = randf_range(0.45, 1.25)
		var bursts := randi_range(1, 3)
		for burst_index in range(bursts):
			var burst_angle := randf() * TAU
			var burst_radius := shadow_px * randf_range(1.05, 1.6)
			var burst_count := randi_range(10, 28)
			for ray_index in range(burst_count):
				_spawn_beam(
					burst_angle + randf_range(-0.28, 0.28),
					burst_radius * randf_range(0.94, 1.16),
					_gold_color(),
					randf_range(0.7, 2.6),
					randf_range(1.4, 3.2)
				)
	for index in range(beam_high):
		if beam_on[index] == 0:
			continue
		var pos := beam_pos[index]
		var velocity := beam_vel[index]
		var to_hole := bh_pos - pos
		var distance := maxf(to_hole.length(), 1.0)
		var unit := to_hole / distance
		var tangent := Vector2(-unit.y, unit.x)
		# Gravity pulls every spark back towards the shadow, the disk's swirl drags it
		# sideways, and the drag term keeps the field from becoming pure rotation.
		# Once the collapse starts the inward pull is multiplied, so the whole swarm is
		# visibly reeled into the horizon instead of leaking away by lifetime.
		var pull := shadow_px * (2.2 + params.consume * 4.5) * (1.0 + 26.0 * collapse)
		velocity += unit * pull * dt
		velocity += tangent * shadow_px * (1.1 + params.swirl * 1.6) * beam_rate[index] * dt * (1.0 - collapse * 0.6)
		velocity *= 1.0 - clampf((0.55 + collapse * 2.2) * dt, 0.0, 0.75)
		if velocity.length() > 1400.0:
			velocity = velocity.normalized() * 1400.0
		# During the collapse the sparks are squeezed into a tightening vortex.
		if collapse > 0.001:
			velocity = velocity.lerp(unit * minf(velocity.dot(unit), 60.0), clampf(dt * 3.0 * collapse, 0.0, 0.9))
		pos += velocity * dt
		beam_pos[index] = pos
		beam_vel[index] = velocity
		beam_radial[index] = velocity.dot(unit)
		beam_prev_angle[index] = beam_angle[index]
		beam_prev_radius[index] = beam_radius[index]
		beam_angle[index] = fposmod(atan2(pos.y - bh_pos.y, pos.x - bh_pos.x), TAU)
		beam_radius[index] = distance
		beam_life[index] = beam_life[index] + dt
		# Sparks are swallowed at the singularity, not at the rim: they keep falling across
		# the shadow and only vanish at the very centre.
		if distance < shadow_px * 0.04 or beam_life[index] >= beam_max_life[index]:
			beam_on[index] = 0
			continue
		alive += 1
	particles_alive = alive
	if alive == 0:
		beam_head = 0
		beam_high = 0
	pass


func _sample_snapshot(x: float, y: float) -> Color:
	if snapshot_sample == null:
		return Color(1.0, 0.84, 0.62)
	var ix := clampi(int(x * 0.5), 0, snapshot_sample.get_width() - 1)
	var iy := clampi(int(y * 0.5), 0, snapshot_sample.get_height() - 1)
	return snapshot_sample.get_pixel(ix, iy)


# ---------------------------------------------------------------- geometry

func _build_meshes() -> void:
	_build_piece_geometry()
	_build_beam_geometry()
	# The page lives in front of the black hole, so page matter goes into the *front*
	# colour layer: the hole is the backdrop of the interface, never a lid over it.
	front_color_node.points = piece_points
	front_color_node.colors = piece_colors
	front_color_node.uvs = piece_uvs
	front_color_node.indices = piece_indices
	front_color_node.texture = snapshot_texture
	front_color_node.queue_redraw()
	_back_color_node_idle()
	particle_front_node.points = beam_points
	particle_front_node.colors = beam_colors
	particle_front_node.uvs = beam_uvs
	particle_front_node.indices = beam_indices
	particle_front_node.queue_redraw()
	pass


## The back layer is no longer fed by page matter; clear it once so a film that started
## before the layering change can never leave a ghost of the old order on screen.
func _back_color_node_idle() -> void:
	if back_color_node.points.is_empty():
		return
	back_color_node.points = PackedVector2Array()
	back_color_node.colors = PackedColorArray()
	back_color_node.uvs = PackedVector2Array()
	back_color_node.indices = PackedInt32Array()
	back_color_node.queue_redraw()
	pass


func _append_quad(points: PackedVector2Array, colors: PackedColorArray, uvs: PackedVector2Array, indices: PackedInt32Array, corners: PackedVector2Array, corner_uvs: PackedVector2Array, color: Color) -> void:
	var base := points.size()
	for corner_index in range(4):
		points.append(corners[corner_index])
		uvs.append(corner_uvs[corner_index])
		colors.append(color)
	indices.append(base)
	indices.append(base + 1)
	indices.append(base + 2)
	indices.append(base)
	indices.append(base + 2)
	indices.append(base + 3)
	pass


func _build_piece_geometry() -> void:
	piece_points = PackedVector2Array()
	piece_colors = PackedColorArray()
	piece_uvs = PackedVector2Array()
	piece_indices = PackedInt32Array()
	if bodies.is_empty() or snapshot_texture == null:
		return
	var quad_uvs := PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
	for body: Dictionary in bodies:
		var state := int(body["state"])
		# The page sits *in front of* the black hole: text and icons that are still waiting
		# to be taken are drawn as their own snapshot quads right on top of the shadow, so
		# the interface never disappears behind the hole while it trembles.
		if state != St.HOME and state != St.FLY:
			continue
		var screen: Vector2 = body["screen"]
		# Nothing of the page is ever drawn inside the shadow once it is falling: at the rim
		# the piece has already become orbiting light.
		if state == St.FLY and (screen - bh_pos).length() <= shadow_px * 1.005:
			continue
		var base_rotation := float(body.get("quad_rotation", 0.0))
		var base_scale := float(body.get("quad_scale", 1.0))
		var stretch := 1.0
		var release := 0.0
		if state == St.FLY:
			# The text was already visible. Keep its opacity and ease from
			# its last angle and scale into the direction of flight.
			release = smoothstep(0.0, 0.16, float(body["fly_time"]))
			var previous: Vector2 = body["prev_screen"]
			var motion := screen - previous
			if motion.length() > 0.01:
				base_rotation = lerp_angle(base_rotation, motion.angle(), release)
			stretch = lerpf(1.0, float(body["stretch"]), release)
			base_scale = lerpf(base_scale, float(body["scale"]), release)
		var half := Vector2(float(body["hw"]), float(body["hh"])) * 0.5 * base_scale
		var axes := _rotation_axes(base_rotation)
		var axis_x: Vector2 = axes[0] * half.x
		var along := axis_x * minf(stretch - 1.0, 1.6) * 0.5
		var axis_y: Vector2 = axes[1] * half.y
		var corners := PackedVector2Array([
			screen - axis_x - axis_y - along,
			screen + axis_x - axis_y + along,
			screen + axis_x + axis_y + along,
			screen - axis_x + axis_y - along,
		])
		var uvs := PackedVector2Array()
		var rect := Rect2(float(body["hx"]), float(body["hy"]), float(body["hw"]), float(body["hh"]))
		for corner: Vector2 in quad_uvs:
			uvs.append((rect.position + corner * rect.size) / snapshot_size)
		# COLOR = (alpha, heat, seed, burn): no heat tint, the page keeps its pixels.
		# Deep in the well the piece is eaten away by noise instead of popping out of
		# existence: what reaches the photon ring is a dissolving smear of page pixels.
		var alpha := float(body.get("alpha", 1.0))
		var burn := 0.0
		if state == St.FLY:
			burn = clampf(1.0 - ((screen - bh_pos).length() / shadow_px - 1.0) / 2.4, 0.0, 1.0)
			burn *= release
		var color := Color(alpha, 0.0, float(body["seed"]), burn * burn)
		_append_quad(piece_points, piece_colors, piece_uvs, piece_indices, corners, uvs, color)
	pass


func _rotation_axes(base_rotation: float) -> Array[Vector2]:
	var c := cos(base_rotation)
	var s := sin(base_rotation)
	return [Vector2(c, s), Vector2(-s, c)]


func _build_beam_geometry() -> void:
	beam_points = PackedVector2Array()
	beam_colors = PackedColorArray()
	beam_uvs = PackedVector2Array()
	beam_indices = PackedInt32Array()
	if beam_high == 0:
		return
	var pole := Vector2(camera.right.y, -camera.up.y).normalized()
	for index in range(beam_high):
		# A negative age is a launch delay. Submitting it as additive alpha
		# subtracts light and leaves black slashes across the brightest sparks.
		if beam_on[index] == 0 or beam_life[index] <= 0.0:
			continue
		var point := beam_pos[index]
		var velocity := beam_vel[index]
		var speed := velocity.length()
		var direction := velocity / speed if speed > 0.5 else Vector2(1.0, 0.0)
		# Length follows the spark's own speed (like the reference's particle streaks), so
		# fast embers are long and slow ones are short — never a uniform ring of arcs.
		var beam_scale := beam_size[index]
		var length := clampf(beam_scale * 2.0 + speed * 0.075, 3.0, 92.0)
		# Give fine spray a shorter shutter than the long incandescent fragments.
		var shutter := clampf(beam_tail[index] / 0.12, 0.0, 1.0)
		length *= 0.24 + 0.86 * shutter * shutter
		var tail := point - direction * length
		var normal := Vector2(-direction.y, direction.x)
		var width := 1.1 + beam_scale * 0.85
		var half_width := normal * (width * 0.5)
		var corners := PackedVector2Array([
			tail - half_width,
			point - half_width,
			point + half_width,
			tail + half_width,
		])
		var life_ratio := beam_life[index] / maxf(beam_max_life[index], 0.001)
		var fade := minf(1.0, beam_life[index] / 0.9) * (1.0 - clampf((life_ratio - 0.7) / 0.3, 0.0, 1.0))
		# Early rays are faint and sparse; the ring visibly thickens with the sequence.
		fade *= clampf(pow(ring_energy, 1.5) * 1.25, 0.02, 1.0)
		# Full brightness right up to the shadow, then a fade across the last stretch inside
		# it so the spark is seen entering the black disc.
		var radius_fade := clampf((point.distance_to(bh_pos) / shadow_px) / 0.14, 0.0, 1.0)
		var color := Color(
			beam_color[index * 3],
			beam_color[index * 3 + 1],
			beam_color[index * 3 + 2],
			fade * radius_fade * (0.55 + 0.45 * shutter)
		)
		# Ionized fragments turn blue where they cross the polar outflow.
		var alignment := absf(pole.dot((point - bh_pos).normalized()))
		var ionization := smoothstep(0.84, 0.99, alignment) * smoothstep(0.18, 0.74, ring_energy)
		color = color.lerp(Color(0.18, 0.66, 1.25, color.a), ionization)
		var streak_uvs := PackedVector2Array([Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)])
		_append_quad(beam_points, beam_colors, beam_uvs, beam_indices, corners, streak_uvs, color)
	pass


func render_frame(effect_params: EventHorizonParams, effect_camera: EventHorizonCamera, bh: Vector2, shadow_radius: float) -> void:
	params = effect_params
	camera = effect_camera
	bh_pos = bh
	shadow_px = maxf(shadow_radius, 6.0)
	if shard_material != null:
		shard_material.set_shader_parameter("noise_tex", noise_texture)
	pass
