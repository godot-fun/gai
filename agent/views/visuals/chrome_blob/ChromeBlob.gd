class_name ChromeBlob
extends VisualEffect

## Chrome Blob (液态铬球): Godot translation of [url=https://github.com/statico/cool-web-fx]cool-web-fx[/url]'s
## port of the 3D "metaball" in code.storage's hero.
##
## The reference is one `SphereGeometry(1.4, 64, 64)`. Every frame it pushes each vertex out along
## its own direction from the centre by three octaves of a cheap trig noise,
## `n(x, y, z, t) = sin(2x + t)·cos(3y + .5t)·sin(1.5z + .8t)`:
## `0.30·n(.5p, .5t) + 0.15·n(1.2p, .8t) + 0.08·n(2p, 1.2t)`, then recomputes the normals. Here
## [code]ChromeBlobSurface.gdshader[/code] evaluates the same field per vertex and rebuilds the
## normal from two neighbouring surface samples — the GPU equivalent of `computeVertexNormals()`,
## and seam-free without deleting the uv attribute.
##
## The look is almost all material: a near-white metal at metalness .98 / roughness .01 with
## clearcoat, lit mostly by an environment map. Roughness, metalness, reflectivity and the
## environment intensity each drift on their own slow sine, so the chrome seems to breathe. The
## mesh turns +.005 rad on y and +.002 rad on x per frame and grows in from 10% scale. Nothing in
## here reacts to agent events: this effect is deliberately pure ambience, and a pulsing wobble
## reads as a heartbeat rather than as chrome.
##
## Behind it sits the source's SVG: two dashed rings, a solid dot with a "+" punched out, and a
## text ring turning once every 60 s.
##
## [code]agent/asset/hdri/empty_warehouse_01.exr[/code] is the same Poly Haven HDRI (CC0) the real
## hero reflects, downsampled to 768×384 and desaturated to 78% — a chrome blob is nothing but its
## environment, so this is what carries the look.
##
## Every tool call melts the blob into its own solid, the same way [ParticleAssemblyArt] assembles
## a different particle sculpture per tool: a card for reading, a block for writing, a gem for
## exploring, spikes for shells, a globe for the network. All six forms are mappings of the same
## sphere (see [code]ChromeBlobSurface.gdshader[/code]), so they blend into each other like liquid
## metal instead of swapping models, and the weights are eased over [constant MORPH_SECONDS] so a
## change reads as a morph rather than a pulse.
##
## The ring around the blob carries the run's own words, typed in like a ticker: [ChatEntryCursor]
## hands over one complete sentence at a time, and a head walks slot by slot around the circle
## writing them, with the glyph under the head lit in the accent colour. Nothing is ever replaced
## in one go, so the ring never flashes. Until the run types its first characters the wordmark from
## [constant TextRingLayer.DEFAULT_TEXT] stays up.
##
## Deviations from the reference: the ring text is live agent prose instead of a wordmark;
## `transmission` is dropped because the blob must stay opaque over the chat; the light theme
## reflects at a lower gain so the metal keeps its silhouette on white; and the Web Audio hum is
## not ported — dragging still orbits the camera, silently.

const SURFACE_SHADER: Shader = preload("res://agent/views/visuals/chrome_blob/ChromeBlobSurface.gdshader")
const POST_SHADER: Shader = preload("res://agent/views/visuals/chrome_blob/ChromeBlobPost.gdshader")

## The reference lays everything out on a 600 px square stage that scales down into a 620 px box.
const STAGE_SIZE := 600.0
const STAGE_FIT := 0.92
const STAGE_MIN := 360.0
const STAGE_MAX := 1000.0

## SphereGeometry(1.4, 64, 64): radius 1.4 with 64 radial segments and 64 rings.
const SPHERE_RADIUS := 1.4
const SPHERE_SEGMENTS := 64
const CAMERA_FOV := 75.0
## The reference sits at 3.0, where the blob already fills the frame; pulling back a little gives
## every form (the spikes are the widest) room inside the square viewport instead of clipping.
const CAMERA_DISTANCE := 3.45

## Per-frame in the reference, scaled to seconds (60 fps): .005 rad/s ÷ 60 and .002 rad/s ÷ 60.
const SPIN_Y_PER_SECOND := 0.30
const SPIN_X_PER_SECOND := 0.12
const GROW_RATE := 1.6
const RING_TURN_SECONDS := 60.0
## The ring carries the agent's own sentences rather than a wordmark: [ChatEntryCursor] hands out
## one complete sentence at a time, and a new lap is swapped in once enough of them collect.
const RING_POLL_SECONDS := 0.15
## One glyph per tick, like a typewriter head running around the circle.
const RING_TYPE_SECONDS := 0.09
## A backlog types a few glyphs per tick so the ring still keeps up with a fast stream.
const RING_TYPE_MAX_STEP := 4
const RING_TYPE_BACKLOG := 120
const RING_SEPARATOR := " · "

## The environment the reference reflects, downsampled and desaturated by the asset pipeline
## described in [code]agent/asset/hdri/README.md[/code].
const ENVIRONMENT_PANORAMA := "res://agent/asset/hdri/empty_warehouse_01.exr"

const DIRECTIONAL_ENERGY := 1.0
const AMBIENT_ENERGY := 0.2
const TONEMAP_EXPOSURE := 1.1
## The reference's envMapIntensity, which it drifts as 2 ± .5. Godot has no per-material environment
## intensity, so it scales the metal's tint instead: for a metal, albedo is the specular colour, so
## scaling it scales every reflection the environment contributes. 1.7 rather than 2 because the
## linear tone curve below does not dim the highlights the way Three.js' ACES curve does.
const ENV_INTENSITY := 1.7
## The reference drifts a full ±.5, which in a small overlay window reads as the whole blob
## brightening and dimming once every twelve seconds. Keep the breath, lose the pulse.
const ENV_INTENSITY_DRIFT := 0.18
const RING_OPACITY := 0.8

## Shapes the blob melts between, chosen per tool through [method form_for_tool]. The order is the
## order of `form_weights` in the surface shader.
enum Form { BLOB, PAGE, BLOCK, GEM, SPIKE, GLOBE }
const FORM_COUNT := 6
const FORM_NAMES: Array[String] = ["blob", "page", "block", "gem", "spike", "globe"]
const MORPH_SECONDS := 1.2
## A form rests this long before the next may start, so tool churn cannot make the blob flicker.
const FORM_SETTLE_SECONDS := 0.35
## After the last tool finishes the blob keeps its shape this long, then melts back to the blob.
const TOOL_RETURN_DELAY := 1.0
## With nothing running the blob slowly alternates between these two to stay alive.
const IDLE_SECONDS := 11.0
const IDLE_FORM := Form.GEM

## OrbitControls with pan and zoom disabled: one window height of dragging is a full turn.
const DRAG_RADIANS_PER_PIXEL := TAU / 720.0
const PITCH_LIMIT := 1.35



## The two dashed rings and the "+" dot, drawn in the same 600-unit space as the reference SVG.
class RingsLayer extends Control:
	const CHART_UNIT := 600.0
	const DASH_RADIUS_OUTER := 158.0
	const DASH_RADIUS_INNER := 95.0
	const DASH_ON := 2.0
	const DASH_GAP := 2.0
	const STROKE_WIDTH := 2.0
	const MARK_SIZE := 80.0
	var ink := Color.WHITE
	var mark: Texture2D
	var unit := 1.0
	var outer_dashes := PackedVector2Array()
	var inner_dashes := PackedVector2Array()

	func build(stage_side: float, p_ink: Color, p_mark: Texture2D) -> void:
		size = Vector2(stage_side, stage_side)
		unit = stage_side / CHART_UNIT
		ink = p_ink
		mark = p_mark
		var center := size * 0.5
		outer_dashes = dash_segments(center, DASH_RADIUS_OUTER * unit)
		inner_dashes = dash_segments(center, DASH_RADIUS_INNER * unit)
		queue_redraw()
		pass

	func _draw() -> void:
		var width := STROKE_WIDTH * unit
		draw_multiline(outer_dashes, ink, width, true)
		draw_multiline(inner_dashes, ink, width, true)
		if mark != null:
			var side := MARK_SIZE * unit
			draw_texture_rect(mark, Rect2(size * 0.5 - Vector2(side, side) * 0.5, Vector2(side, side)), false, ink)
		pass

	## One pair of points per dash, drawn as a single multiline so a whole ring is one draw call.
	static func dash_segments(center: Vector2, radius: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		var period := DASH_ON + DASH_GAP
		var count := maxi(int(round(TAU * radius / period)), 3)
		var step := TAU / float(count)
		var dash := step * (DASH_ON / period)
		for index in count:
			var from := step * float(index)
			points.append(center + Vector2.from_angle(from) * radius)
			points.append(center + Vector2.from_angle(from + dash) * radius)
		return points


## The source's SVG `textPath`, retooled as a typewriter. The circle is cut into
## [constant SLOT_COUNT] fixed slots, and [method write_char] types one glyph into the slot under
## the head and moves the head on, so a new sentence rolls in around the ring instead of the whole
## lap flashing at once. The slot arc equals the font size, so a CJK glyph fills its slot exactly
## and a Latin one keeps the reference's airy letterspacing.
class TextRingLayer extends Control:
	const CHART_UNIT := 600.0
	const TEXT_RADIUS := 210.0
	const TEXT_SIZE := 11.0
	## 108 slots put the arc at ~12 px: a CJK glyph (11 px) keeps a hair of air, and a Latin one
	## keeps the reference's letterspacing.
	const SLOT_COUNT := 108
	## Shown until the run has typed its own words onto the ring.
	const DEFAULT_TEXT := "GAI BY THE GODOT FUN COMPANY · CODE IS A BLOB · "

	var ink := Color.WHITE
	var head_ink := Color.WHITE
	var font: Font = Fonts.code()
	var unit := 1.0
	var font_size := 11
	var chars := PackedStringArray()
	var head := 0

	func build(stage_side: float, p_ink: Color, p_head_ink: Color) -> void:
		size = Vector2(stage_side, stage_side)
		pivot_offset = size * 0.5
		unit = stage_side / CHART_UNIT
		font_size = maxi(int(round(TEXT_SIZE * unit)), 8)
		ink = p_ink
		head_ink = p_head_ink
		if chars.size() != SLOT_COUNT:
			fill("")
		queue_redraw()
		pass

	## Fills every slot by repeating [param value] around the ring, and resets the head.
	func fill(value: String) -> void:
		var body := DEFAULT_TEXT if value.strip_edges().is_empty() else value
		chars = PackedStringArray()
		for index in SLOT_COUNT:
			chars.append(body[index % body.length()])
		head = 0
		queue_redraw()
		pass

	## Types one glyph into the slot under the head, then moves the head on by one slot.
	func write_char(glyph: String) -> void:
		if glyph.is_empty() or chars.size() != SLOT_COUNT:
			return
		chars[head] = glyph
		head = (head + 1) % SLOT_COUNT
		queue_redraw()
		pass

	func slot_angle(index: int) -> float:
		return PI + TAU * float(index) / float(SLOT_COUNT)


	## The glyph under the head burns in the accent colour and the two behind it trail off, which
	## is what makes the typing head read as a snake moving around the ring.
	func slot_color(index: int) -> Color:
		var behind := posmod(head - 1 - index, SLOT_COUNT)
		if behind == 0:
			return head_ink
		if behind <= 2:
			return ink.lerp(head_ink, 0.45 / float(behind))
		return ink


	func _draw() -> void:
		if chars.size() != SLOT_COUNT:
			return
		var center := size * 0.5
		var radius := TEXT_RADIUS * unit
		for index in SLOT_COUNT:
			var glyph := chars[index]
			if glyph.strip_edges().is_empty():
				continue
			# Each glyph's baseline sits on the circle and its body points outward, like textPath.
			var angle := slot_angle(index)
			var point := center + Vector2.from_angle(angle) * radius
			var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_set_transform(point, angle + PI * 0.5, Vector2.ONE)
			draw_string(font, Vector2(-width * 0.5, 0.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, slot_color(index))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		pass


var stage: Control
var rings: RingsLayer
var text_ring: TextRingLayer
var container: SubViewportContainer
var viewport: SubViewport
var environment: Environment
var camera: Camera3D
var blob: MeshInstance3D
var surface_material: ShaderMaterial
var mark_texture: ImageTexture

var elapsed := 0.0
var ring_angle := 0.0
var grow := 0.01
var dragging := false
var orbit_yaw := 0.0
var orbit_pitch := 0.0

## Blend weights of the current morph, plus the endpoints it eases between.
var form_weights := PackedFloat32Array()
var form_from := PackedFloat32Array()
var form_to := PackedFloat32Array()
var morph := 1.0
var form_hold := 0.0
var target_form: Form = Form.BLOB
var pending_form := -1
## Tool calls still running, oldest first, so the newest one owns the shape.
var active_tools: Dictionary[String, Form] = {}
var core_return_timer := -1.0

## Characters waiting to be typed onto the ring, and the cursor into them.
var ring_queue := ""
var ring_cursor := 0
var ring_poll_timer := 0.0
var ring_type_timer := 0.0

## Rasterising the mark and prefiltering the HDRI are one-off costs, but [VisualControl] builds a
## fresh effect for every run, so both are cached for the lifetime of the process.
static var mark_cache: ImageTexture
static var sky_cache: Sky

func _ready() -> void:
	super._ready()
	mark_texture = mark_texture_cached()
	build_stage()
	build_viewport()
	build_environment()
	build_camera()
	build_lights()
	build_blob()
	layout_stage()
	apply_palette()
	reset_forms()
	AgentEvents.events.theme_changed.connect(on_theme_changed)
	resized.connect(on_resized)
	pass


func _process(delta: float) -> void:
	if viewport == null:
		return
	var active := is_visible_in_tree()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	if not active:
		return
	advance(minf(delta, 0.1))
	pass


## Dragging orbits the blob like OrbitControls (no pan, no zoom). The overlay never captures
## input, so the chat underneath keeps working while the pointer spins the camera.
func _input(event: InputEvent) -> void:
	if not visible or stage == null or camera == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragging = stage.get_global_rect().has_point(event.position)
		else:
			dragging = false
	elif event is InputEventMouseMotion and dragging:
		orbit_yaw -= event.relative.x * DRAG_RADIANS_PER_PIXEL
		orbit_pitch = clampf(orbit_pitch + event.relative.y * DRAG_RADIANS_PER_PIXEL, -PITCH_LIMIT, PITCH_LIMIT)
		update_camera()
	pass


func build_stage() -> void:
	stage = Control.new()
	stage.name = "Stage"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(stage)

	rings = RingsLayer.new()
	rings.name = "Rings"
	rings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(rings)

	text_ring = TextRingLayer.new()
	text_ring.name = "TextRing"
	text_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(text_ring)

	container = SubViewportContainer.new()
	container.name = "ChromeBlobViewport"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var post_material := ShaderMaterial.new()
	post_material.shader = POST_SHADER
	container.material = post_material
	stage.add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


func build_viewport() -> void:
	viewport = SubViewport.new()
	viewport.name = "ChromeBlobScene"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	pass


func build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = AMBIENT_ENERGY
	# Three.js' filmic curve pushes the warm warehouse highlights into gold; linear keeps the
	# reflection's own colour, which is what makes the site's blob read as chrome instead of brass.
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.tonemap_exposure = TONEMAP_EXPOSURE
	# The HDRI is not a backdrop: it only feeds the metal's reflections. The sky stays in the
	# environment while BG_CLEAR_COLOR keeps the SubViewport alpha transparent. Sharing the Sky
	# resource lets the renderer keep its prefiltered radiance cubemap across effect instances.
	environment.sky = shared_sky()
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	pass


func build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = CAMERA_FOV
	camera.near = 0.1
	camera.far = 100.0
	viewport.add_child(camera)
	update_camera()
	pass


func build_lights() -> void:
	# Ambient .2 plus one directional .8 at (10, 10, 5); the environment map does the rest.
	var sun := DirectionalLight3D.new()
	sun.light_color = Color.WHITE
	sun.light_energy = DIRECTIONAL_ENERGY
	sun.shadow_enabled = false
	var at := Vector3(10.0, 10.0, 5.0)
	sun.transform = Transform3D(Basis.looking_at(-at.normalized(), Vector3.UP), at)
	viewport.add_child(sun)
	pass


func build_blob() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = SPHERE_RADIUS
	sphere.height = SPHERE_RADIUS * 2.0
	sphere.radial_segments = SPHERE_SEGMENTS
	sphere.rings = SPHERE_SEGMENTS
	sphere.is_hemisphere = false

	surface_material = ShaderMaterial.new()
	surface_material.shader = SURFACE_SHADER
	surface_material.set_shader_parameter("blob_radius", SPHERE_RADIUS)

	blob = MeshInstance3D.new()
	blob.name = "ChromeBlob"
	blob.mesh = sphere
	blob.material_override = surface_material
	blob.scale = Vector3.ONE * grow
	viewport.add_child(blob)
	pass


func layout_stage() -> void:
	if stage == null:
		return
	var side := clampf(minf(size.x, size.y) * STAGE_FIT, STAGE_MIN, STAGE_MAX)
	stage.size = Vector2(side, side)
	stage.position = ((size - stage.size) * 0.5).floor()
	rings.build(side, ring_ink(), mark_texture)
	text_ring.build(side, ring_ink(), ring_head_ink())
	pass


## One frame of the reference's animation loop, in seconds.
func advance(delta: float) -> void:
	elapsed += delta
	grow = minf(0.01 + GROW_RATE * elapsed, 1.0)
	blob.scale = Vector3.ONE * grow
	blob.rotation.y += SPIN_Y_PER_SECOND * delta
	blob.rotation.x += SPIN_X_PER_SECOND * delta
	ring_angle = fposmod(ring_angle + TAU / RING_TURN_SECONDS * delta, TAU)
	text_ring.rotation = ring_angle
	advance_form(delta)
	advance_ring(delta)
	update_surface()
	pass


## Collects the run's sentences and types them onto the ring one glyph at a time.
func advance_ring(delta: float) -> void:
	ring_poll_timer -= delta
	if ring_poll_timer <= 0.0:
		ring_poll_timer = RING_POLL_SECONDS
		poll_ring_sentence()
	ring_type_timer -= delta
	if ring_type_timer > 0.0:
		return
	ring_type_timer = RING_TYPE_SECONDS
	type_ring_step()
	pass


func poll_ring_sentence() -> void:
	var sentence := ChatEntryCursor.take_next_sentence()
	if sentence.is_empty() or not is_ring_worthy(sentence.text):
		return
	ring_queue += compact_ring_text(sentence.text) + RING_SEPARATOR
	compact_ring_queue()
	pass


## Moves the typing head: one glyph normally, a few when the queue has fallen behind.
func type_ring_step() -> void:
	if ring_cursor >= ring_queue.length() or text_ring == null:
		return
	var step := clampi(1 + (ring_queue.length() - ring_cursor) / RING_TYPE_BACKLOG, 1, RING_TYPE_MAX_STEP)
	for index in step:
		if ring_cursor >= ring_queue.length():
			break
		text_ring.write_char(ring_queue[ring_cursor])
		ring_cursor += 1
	compact_ring_queue()
	pass


## Drops the consumed prefix once it dominates the queue, so streaming does not grow the string.
func compact_ring_queue() -> void:
	if ring_cursor < 512 or ring_cursor * 2 < ring_queue.length():
		return
	ring_queue = ring_queue.substr(ring_cursor)
	ring_cursor = 0
	pass


## Tool transcripts (JSON, diffs, tables) belong on the chat, not on the ring: keep prose only.
static func is_ring_worthy(text: String) -> bool:
	var body := compact_ring_text(text)
	if body.length() < 8:
		return false
	var prose := 0
	for index in body.length():
		var code := body.unicode_at(index)
		var is_latin := code >= 0x30 and code <= 0x7A
		if is_latin or code >= 0x4E00:
			prose += 1
	return float(prose) / float(body.length()) >= 0.7


## One line, no markdown markers, so a sentence lays out around the circle readably.
static func compact_ring_text(text: String) -> String:
	var body := text.replace("\r", " ").replace("\n", " ").replace("\t", " ").strip_edges()
	for marker: String in ["**", "__", "`", "#", "|"]:
		body = body.replace(marker, "")
	while body.contains("  "):
		body = body.replace("  ", " ")
	return body


## Eases the shape weights, then decides whether a queued form may start.
func advance_form(delta: float) -> void:
	form_hold += delta
	if morph < 1.0:
		morph = minf(morph + delta / MORPH_SECONDS, 1.0)
		var eased := ease_in_out_cubic(morph)
		for index in FORM_COUNT:
			form_weights[index] = lerpf(form_from[index], form_to[index], eased)
		push_form_weights()
	if core_return_timer >= 0.0:
		core_return_timer -= delta
		if core_return_timer < 0.0 and active_tools.is_empty():
			request_form(Form.BLOB)
	try_start_pending_form()
	if active_tools.is_empty() and morph >= 1.0 and form_hold > IDLE_SECONDS:
		request_form(IDLE_FORM if target_form == Form.BLOB else Form.BLOB)
	pass


## The material drifts the reference applies every frame. The wobble itself is constant: an
## agent-activity pulse on the noise read as a heartbeat, and the reference never does that.
func update_surface() -> void:
	surface_material.set_shader_parameter("blob_time", elapsed)
	surface_material.set_shader_parameter("roughness_value", 0.01 + 0.005 * sin(0.4 * elapsed))
	surface_material.set_shader_parameter("metalness", 0.98 + 0.02 * cos(0.3 * elapsed))
	surface_material.set_shader_parameter("reflection_gain", chrome_gain() * (ENV_INTENSITY + ENV_INTENSITY_DRIFT * sin(0.5 * elapsed)))
	surface_material.set_shader_parameter("specular_value", 0.95 + 0.05 * cos(0.2 * elapsed))
	pass


## A white-on-white chrome would lose its silhouette on a light interface, so the light theme
## reflects the studio at a lower gain and the metal reads as grey instead of paper white.
func chrome_gain() -> float:
	return 1.0 if ThemeColor.is_dark_theme() else 0.72


func update_camera() -> void:
	if camera == null:
		return
	var direction := Vector3(
		sin(orbit_yaw) * cos(orbit_pitch),
		sin(orbit_pitch),
		cos(orbit_yaw) * cos(orbit_pitch))
	# A transform instead of look_at(), so the rig can be built before it enters the tree.
	camera.transform = Transform3D(Basis.looking_at(-direction, Vector3.UP), direction * CAMERA_DISTANCE)
	pass


func ring_ink() -> Color:
	return Color(ThemeColor.title_color, RING_OPACITY)


## The typing head, and the two glyphs trailing it, burn in the theme accent.
func ring_head_ink() -> Color:
	return ThemeColor.accent_theme_color()


func apply_palette() -> void:
	if rings == null:
		return
	rings.build(stage.size.x, ring_ink(), mark_texture)
	text_ring.build(stage.size.x, ring_ink(), ring_head_ink())
	pass


func on_theme_changed() -> void:
	apply_palette()
	pass


func on_resized() -> void:
	layout_stage()
	pass


func on_agent_start(_session_id: int) -> void:
	# The reference grows the blob in from scale .01 when its page loads; every run restarts that.
	elapsed = 0.0
	grow = 0.01
	ring_angle = 0.0
	if blob != null:
		blob.scale = Vector3.ONE * grow
	active_tools.clear()
	core_return_timer = -1.0
	ring_queue = ""
	ring_cursor = 0
	ring_poll_timer = 0.0
	ring_type_timer = 0.0
	text_ring.fill("")
	reset_forms()
	update_surface()
	pass


## Settles back into the plain blob so the overlay does not fade out mid-morph.
func on_agent_end(_session_id: int, _error_message: String) -> void:
	active_tools.clear()
	core_return_timer = -1.0
	pending_form = -1
	change_form(Form.BLOB)
	var deadline := MORPH_SECONDS + 0.2
	while morph < 1.0 and deadline > 0.0 and is_inside_tree():
		await get_tree().process_frame
		deadline -= get_process_delta_time()
	pass


# ------------------------------------------------------- tool-driven forms ----

## One tool, one solid. The mapping follows the categories [ToolHelper] already draws, then falls
## back to name matching so MCP tools land somewhere sensible instead of all looking alike.
static func form_for_tool(tool_name: String) -> Form:
	if ToolHelper.is_explorer_tool(tool_name):
		return Form.GEM
	if ToolHelper.is_web_tool(tool_name):
		return Form.GLOBE
	if ToolHelper.is_bash_tool(tool_name):
		return Form.SPIKE
	if tool_name == ReadTool.NAME or tool_name == ReadImageTool.NAME:
		return Form.PAGE
	if ToolHelper.is_file_tool(tool_name):
		return Form.BLOCK
	var normalized := tool_name.to_lower()
	if "grep" in normalized or "glob" in normalized or "list" in normalized or "search" in normalized:
		return Form.GEM
	if "web" in normalized or "browser" in normalized or "fetch" in normalized or "http" in normalized:
		return Form.GLOBE
	if "bash" in normalized or "shell" in normalized or "exec" in normalized or "command" in normalized or "terminal" in normalized:
		return Form.SPIKE
	if "read" in normalized or "cat" in normalized:
		return Form.PAGE
	if "write" in normalized or "edit" in normalized or "patch" in normalized or "delete" in normalized or "create" in normalized:
		return Form.BLOCK
	return Form.BLOB


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	active_tools[tool_call_id] = form_for_tool(tool_name)
	core_return_timer = -1.0
	request_form(active_tools[tool_call_id])
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, _agent_tool_result: AgentToolResult) -> void:
	active_tools.erase(tool_call_id)
	if active_tools.is_empty():
		core_return_timer = TOOL_RETURN_DELAY
	else:
		# The newest still-running tool owns the shape.
		request_form(active_tools.values().back())
	pass


# ------------------------------------------------------------- form morph ----

## Back to the quiet blob. Used on start, after the last tool, and between idle alternations.
func reset_forms() -> void:
	form_from = PackedFloat32Array()
	form_from.resize(FORM_COUNT)
	form_to = form_from.duplicate()
	form_weights = form_from.duplicate()
	form_to[Form.BLOB] = 1.0
	form_weights[Form.BLOB] = 1.0
	morph = 1.0
	form_hold = 0.0
	target_form = Form.BLOB
	pending_form = -1
	push_form_weights()
	pass


## Starts a morph from wherever the surface is right now, so an interrupted blend never pops.
func change_form(form: Form) -> void:
	form_from = form_weights.duplicate()
	form_to = form_from.duplicate()
	for index in FORM_COUNT:
		form_to[index] = 1.0 if index == form else 0.0
	target_form = form
	morph = 0.0
	form_hold = 0.0
	pass


## Coalesces requests: a new form only replaces a queued one, never the morph in flight.
func request_form(form: Form) -> void:
	if form == target_form and pending_form < 0:
		return
	pending_form = form
	try_start_pending_form()
	pass


func try_start_pending_form() -> void:
	if pending_form < 0 or morph < 1.0 or form_hold < FORM_SETTLE_SECONDS:
		return
	if pending_form == target_form:
		pending_form = -1
		return
	var next := pending_form as Form
	pending_form = -1
	change_form(next)
	pass


func push_form_weights() -> void:
	if surface_material != null:
		surface_material.set_shader_parameter("form_weights", form_weights)
	pass


static func ease_in_out_cubic(value: float) -> float:
	if value < 0.5:
		return 4.0 * value * value * value
	return 1.0 - pow(-2.0 * value + 2.0, 3.0) * 0.5


## The source's solid dot with a "+" cut out of it. Rasterised as coverage so the plus stays
## transparent and the mark reads over the chat instead of punching a black hole in it.
static func make_mark_texture() -> ImageTexture:
	const PIXELS := 160
	const UNITS := 80.0
	const DOT_RADIUS := 37.0
	const ARM := 10.0
	const ARM_HALF_THICKNESS := 1.0
	var pixels_per_unit := float(PIXELS) / UNITS
	var center := Vector2(PIXELS, PIXELS) * 0.5
	var vertical_bar := Vector2(ARM_HALF_THICKNESS, ARM)
	var horizontal_bar := Vector2(ARM, ARM_HALF_THICKNESS)
	# One flat buffer instead of Image.set_pixel() calls, and one quadrant mirrored into the other
	# three: the whole raster then costs a few milliseconds, which matters because it runs while a
	# run is starting. The shape is symmetric about both axes and the pixel grid is too.
	var pixels := PackedByteArray()
	pixels.resize(PIXELS * PIXELS * 4)
	var last := PIXELS - 1
	var half := PIXELS / 2
	for y in half:
		for x in half:
			var point := (Vector2(float(x) + 0.5, float(y) + 0.5) - center) / pixels_per_unit
			var dot_distance := point.length() - DOT_RADIUS
			var cross_distance := minf(box_distance(point, vertical_bar), box_distance(point, horizontal_bar))
			var coverage := clampf(0.5 - dot_distance * pixels_per_unit, 0.0, 1.0)
			var hole := clampf(cross_distance * pixels_per_unit + 0.5, 0.0, 1.0)
			var alpha := int(round(coverage * hole * 255.0))
			for corner in 4:
				var px := x if corner % 2 == 0 else last - x
				var py := y if corner < 2 else last - y
				var offset := (py * PIXELS + px) * 4
				pixels[offset] = 255
				pixels[offset + 1] = 255
				pixels[offset + 2] = 255
				pixels[offset + 3] = alpha
	var image := Image.create_from_data(PIXELS, PIXELS, false, Image.FORMAT_RGBA8, pixels)
	return ImageTexture.create_from_image(image)


static func mark_texture_cached() -> ImageTexture:
	if mark_cache == null:
		mark_cache = make_mark_texture()
	return mark_cache


static func shared_sky() -> Sky:
	if sky_cache == null:
		var sky_material := PanoramaSkyMaterial.new()
		sky_material.panorama = load(ENVIRONMENT_PANORAMA) as Texture2D
		sky_cache = Sky.new()
		sky_cache.radiance_size = Sky.RADIANCE_SIZE_512
		sky_cache.sky_material = sky_material
	return sky_cache


## Signed distance to an axis-aligned box centred on the origin.
static func box_distance(point: Vector2, half: Vector2) -> float:
	var outside := Vector2(maxf(absf(point.x) - half.x, 0.0), maxf(absf(point.y) - half.y, 0.0))
	var inside := maxf(absf(point.x) - half.x, absf(point.y) - half.y)
	return outside.length() + minf(inside, 0.0)
