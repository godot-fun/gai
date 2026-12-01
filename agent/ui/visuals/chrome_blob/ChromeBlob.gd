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
## Deviations from the reference: the ring text names this app; `transmission` is dropped because
## the blob must stay opaque over the chat; the light theme reflects at a lower gain so the metal
## keeps its silhouette on white; and the Web Audio hum is not ported — dragging still orbits the
## camera, silently.

const SURFACE_SHADER: Shader = preload("res://agent/ui/visuals/chrome_blob/ChromeBlobSurface.gdshader")
const POST_SHADER: Shader = preload("res://agent/ui/visuals/chrome_blob/ChromeBlobPost.gdshader")

## The reference lays everything out on a 600 px square stage that scales down into a 620 px box.
const STAGE_SIZE := 600.0
const STAGE_FIT := 0.86
const STAGE_MIN := 360.0
const STAGE_MAX := 820.0

## SphereGeometry(1.4, 64, 64): radius 1.4 with 64 radial segments and 64 rings.
const SPHERE_RADIUS := 1.4
const SPHERE_SEGMENTS := 64
const CAMERA_FOV := 75.0
const CAMERA_DISTANCE := 3.0

## Per-frame in the reference, scaled to seconds (60 fps): .005 rad/s ÷ 60 and .002 rad/s ÷ 60.
const SPIN_Y_PER_SECOND := 0.30
const SPIN_X_PER_SECOND := 0.12
const GROW_RATE := 1.6
const RING_TURN_SECONDS := 60.0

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


## The source's SVG `textPath`: uppercase mono at r = 210, letterspaced 3 px, one turn per minute.
## The layer only rotates, so its glyphs are laid out once and the canvas transform is animated.
class TextRingLayer extends Control:
	const CHART_UNIT := 600.0
	const TEXT_RADIUS := 210.0
	const TEXT_SIZE := 11.0
	const LETTER_SPACING := 3.0
	const RING_TEXT := "GAI BY THE GODOT FUN COMPANY · CODE IS A BLOB · "

	var ink := Color.WHITE
	var font: Font = Fonts.code()
	var unit := 1.0
	var font_size := 11
	var glyphs := PackedStringArray()
	var angles := PackedFloat32Array()

	func build(stage_side: float, p_ink: Color) -> void:
		size = Vector2(stage_side, stage_side)
		pivot_offset = size * 0.5
		unit = stage_side / CHART_UNIT
		font_size = maxi(int(round(TEXT_SIZE * unit)), 8)
		ink = p_ink
		build_glyphs()
		queue_redraw()
		pass

	## Walks the circle once, repeating RING_TEXT until the circumference is filled.
	func build_glyphs() -> void:
		glyphs = PackedStringArray()
		angles = PackedFloat32Array()
		var radius := TEXT_RADIUS * unit
		var circumference := TAU * radius
		var spacing := LETTER_SPACING * unit
		var travelled := 0.0
		while travelled < circumference:
			var glyph := RING_TEXT[glyphs.size() % RING_TEXT.length()]
			var advance := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x + spacing
			if advance <= 0.0:
				advance = spacing
			glyphs.append(glyph)
			angles.append(travelled / radius)
			travelled += advance
		pass

	func _draw() -> void:
		var center := size * 0.5
		var radius := TEXT_RADIUS * unit
		for index in glyphs.size():
			var glyph := glyphs[index]
			# The path starts at the left of the circle and runs clockwise; each glyph's baseline
			# sits on the circle and its body points outward, exactly like textPath.
			var angle := PI + angles[index]
			var point := center + Vector2.from_angle(angle) * radius
			var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_set_transform(point, angle + PI * 0.5, Vector2.ONE)
			draw_string(font, Vector2(-width * 0.5, 0.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)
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
	gdf.events.theme_changed.connect(on_theme_changed)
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
	text_ring.build(side, ring_ink())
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
	update_surface()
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


func apply_palette() -> void:
	if rings == null:
		return
	rings.build(stage.size.x, ring_ink(), mark_texture)
	text_ring.build(stage.size.x, ring_ink())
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
	update_surface()
	pass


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
