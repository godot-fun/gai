class_name ChromeBlob
extends VisualEffect

## Liquid chrome above the chat. Each tool reshapes a single mesh, so the reflections
## run across the moving surface throughout the transition. Drag anywhere on the stage
## to orbit it. [ChatEntryCursor] feeds the live inscription one sentence at a time.
##
## Adapted from [url=https://github.com/statico/cool-web-fx]cool-web-fx[/url]'s Chrome Blob.
## The bundled warehouse panorama contributes soft reflections behind the studio lights.

const SURFACE_SHADER: Shader = preload("res://agent/views/visuals/chrome_blob/ChromeBlobSurface.gdshader")
const DIFFUSION_SHADER: Shader = preload("res://agent/views/visuals/chrome_blob/ChromeBlobDiffusion.gdshader")
const POST_SHADER: Shader = preload("res://agent/views/visuals/chrome_blob/ChromeBlobPost.gdshader")

## A 1.8-unit bounding sphere projects inside the 229-unit inscription from any angle.
const STAGE_FIT := 1.0
const STAGE_UNITS := 600.0
const BOUNDS_RADIUS := 1.8
const STAGE_MAX := 1080.0
## All geometry fits in the centre 75% of the stage. Only supersample
## this region. The dial and type stay at the native display resolution.
const SENSOR_FRACTION := 0.75
const SPHERE_RADIUS := 1.4
const SPHERE_SEGMENTS := 256
const SPHERE_RINGS := 160
const CAMERA_FOV := 46.0
const CAMERA_DISTANCE := 6.31

## Orbit angle, depth phase, angular speed and droplet radius. A few small
## companions follow each larger bead in the same current. The surface
## shader couples the first four (largest) droplets to the liquid.
const DROPLETS: Array[Vector4] = [
	Vector4(1.84, 0.13, 0.21, 0.126),
	Vector4(4.73, 6.20, 0.23, 0.092),
	Vector4(0.61, 2.72, 0.16, 0.071),
	Vector4(3.39, 1.64, 0.18, 0.052),
	Vector4(1.68, 0.34, 0.21, 0.041),
	Vector4(4.58, 6.42, 0.23, 0.035),
	Vector4(0.49, 2.91, 0.16, 0.024),
	Vector4(3.54, 1.25, 0.18, 0.021),
	Vector4(1.60, 0.02, 0.21, 0.017),
	Vector4(5.82, 3.88, 0.12, 0.017),
]

const INITIAL_YAW := 1.05
const SPIN_Y_PER_SECOND := 0.30
const ARRIVAL_SECONDS := 0.84
const RELEASE_SECONDS := 1.28
const RING_TURN_SECONDS := 60.0
## The cursor hands out one complete sentence at a time.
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

## A pin light for the bevels. Most of the specular response comes from the studio panels.
const DIRECTIONAL_ENERGY := 0.018
const AMBIENT_ENERGY := 0.08
const TONEMAP_EXPOSURE := 1.0
const ENV_INTENSITY := 1.05
const ENV_INTENSITY_DRIFT := 0.05
const RING_OPACITY := 0.78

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

## Keep drag displacement immediate. Only a moving release coasts to rest.
const DRAG_RADIANS_PER_PIXEL := TAU / 720.0
const PITCH_LIMIT := 1.35
const DRAG_RESPONSE := 24.0
const ORBIT_DAMPING := 7.8
const RELEASE_SPEED_LIMIT := 1.90
const CONTACT_STEPS := 96
const LIQUID_PHASE := 3.5
const FLOW_AXIS := Vector3(0.84, 0.24, 0.34)
const VOLUME_RADIUS := 1.35
const VOLUME_SAMPLES := 256
const VOLUME_INTERVAL := 0.25
## Typical speed of the moving silhouette in stage widths per second.
const EDGE_SPEED := 0.032
const RIPPLE_SECONDS := 1.18
const WAKE_SECONDS := 0.84
const RIPPLE_IDLE := Vector4(0.0, 0.0, 0.0, 1.0)


## A radial surface encloses a volume proportional to the spherical mean
## of radius cubed. Sample it along an equal-area spiral in material space.
class VolumeCurve:
	var directions := PackedVector3Array()
	var segment := -2
	var keys := Vector4.ZERO
	var sample_key := -2
	var count := 0
	var first := 0.0
	var second := 0.0
	var third := 0.0

	func _init() -> void:
		var golden_angle := PI * (3.0 - sqrt(5.0))
		for i in VOLUME_SAMPLES:
			var y := (2.0 * i + 1.0) / VOLUME_SAMPLES - 1.0
			var r := sqrt(1.0 - y * y)
			var azimuth := i * golden_angle
			directions.append(Vector3(r * cos(azimuth), y, r * sin(azimuth)))
		pass

	func accumulate(key: int, limit: int) -> void:
		if key != sample_key:
			sample_key = key
			count = 0
			first = 0.0
			second = 0.0
			third = 0.0
		var t := key * VOLUME_INTERVAL + LIQUID_PHASE
		while count < limit:
			var radius := ChromeBlob.wave_radius(directions[count], t)
			first += radius
			second += radius * radius
			third += radius * radius * radius
			count += 1
		pass

	## Solve for a single radial offset so crests borrow volume from hollows.
	func finish(key: int) -> float:
		accumulate(key, VOLUME_SAMPLES)
		var missing := VOLUME_SAMPLES * VOLUME_RADIUS * VOLUME_RADIUS * VOLUME_RADIUS - third
		var shift := missing / (3.0 * second)
		return missing / (3.0 * (second + first * shift) + VOLUME_SAMPLES * shift * shift)

	## Use four complete samples for a continuous radial speed. Spread the
	## fifth over the current interval, keeping the same sum at every FPS.
	func offset_at(seconds: float) -> float:
		var time := seconds / VOLUME_INTERVAL
		var index := floori(time)
		if index != segment:
			if index == segment + 1:
				keys = Vector4(keys.y, keys.z, keys.w, finish(index + 2))
			else:
				for i in 4:
					keys[i] = finish(index + i - 1)
			segment = index
		var fraction := time - index
		accumulate(index + 3, floori(fraction * VOLUME_SAMPLES))
		return cubic_interpolate(keys.y, keys.z, keys.x, keys.w, fraction)


## The dial is redrawn only when the viewport or palette changes. All its
## geometry shares the same 600-unit space as the inscription.
class RingsLayer extends Control:
	const DASH_RADIUS_OUTER := 209.0
	const DASH_RADIUS_INNER := 188.0
	const DASH_ON := 1.0
	const DASH_GAP := 3.0
	const MARK_SIZE := 40.0
	const TICKS := 144

	var ink := Color.WHITE
	var accent := Color.WHITE
	var mark: Texture2D
	var unit := 1.0
	var backing := GradientTexture2D.new()

	## Fade the chat most strongly under the fine lettering and minute marks.
	## Keep the full height of a rotated CJK glyph clear on a compact dial.
	func _init() -> void:
		var profile := Gradient.new()
		profile.offsets = PackedFloat32Array([0.0, 0.35, 0.54, 0.66, 0.842, 0.87, 0.91, 0.95, 0.978, 1.0])
		profile.colors = PackedColorArray([
			Color(1, 1, 1, 0.70), Color(1, 1, 1, 0.94), Color(1, 1, 1, 0.988), Color.WHITE, Color.WHITE,
			Color(1, 1, 1, 0.88), Color(1, 1, 1, 0.50), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.0),
		])
		backing.fill = GradientTexture2D.FILL_RADIAL
		backing.fill_from = Vector2(0.5, 0.5)
		backing.fill_to = Vector2(1.0, 0.5)
		backing.width = 256
		backing.height = 256
		backing.gradient = profile
		pass

	func build(stage_side: float, p_ink: Color, p_accent: Color, p_mark: Texture2D) -> void:
		size = Vector2.ONE * stage_side
		unit = stage_side / STAGE_UNITS
		ink = p_ink
		accent = p_accent
		mark = p_mark
		queue_redraw()
		pass

	func _draw() -> void:
		if unit <= 0.0:
			return
		var center := size * 0.5
		draw_texture_rect(backing, Rect2(Vector2.ZERO, size), false, Colors.app_background)
		var radius := DASH_RADIUS_OUTER * unit
		var width := maxf(0.65 * unit, 0.75)
		var ticks := PackedVector2Array()
		var divisions := PackedVector2Array()
		for index in TICKS:
			var radial := Vector2.from_angle(TAU * float(index) / TICKS)
			if index % (TICKS / 4) == 0:
				draw_star(center + radial * radius, 5.0 * unit)
			elif index % 6 == 0:
				divisions.append(center + radial * (radius - 7.0 * unit))
				divisions.append(center + radial * (radius + 1.0 * unit))
			elif unit > 0.65 or index % 2 == 0:
				ticks.append(center + radial * (radius - 3.0 * unit))
				ticks.append(center + radial * radius)
		draw_multiline(ticks, Color(ink, 0.34), width, true)
		draw_multiline(divisions, Color(ink, 0.62), width, true)
		for quarter in 4:
			var start := quarter * PI * 0.5
			draw_arc(center, radius + 4.0 * unit, start + 0.052, start + PI * 0.5 - 0.052, 112, Color(ink, 0.21), width, true)
			draw_arc(center, radius + 4.0 * unit, start + 0.12, start + 0.33, 20, Color(accent, 0.70), width, true)
		if unit > 0.86:
			var dashes := dash_segments(center, DASH_RADIUS_INNER * unit)
			draw_multiline(dashes, Color(ink, 0.18), width, true)
		if mark != null:
			var extent := Vector2.ONE * MARK_SIZE * unit
			draw_texture_rect(mark, Rect2(center - extent * 0.5, extent), false, ink)
		pass

	func draw_star(at: Vector2, radius: float) -> void:
		var points := PackedVector2Array()
		for index in 8:
			var ray := radius if index % 2 == 0 else radius * 0.30
			points.append(at + Vector2.from_angle(float(index) * PI * 0.25) * ray)
		draw_colored_polygon(points, ink.lerp(accent, 0.36))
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


## Type each glyph into a fixed slot. A narrow stage shows the latest half
## of the ring, preserving all the characters if the window grows again.
class TextRingLayer extends Control:
	const TEXT_RADIUS := 229.0
	const TEXT_SIZE := 11.5
	const OVERSAMPLE := 2.0
	const MIN_FONT_SIZE := 10.0
	## Two complete wordmarks before the first sentence arrives.
	const SLOT_COUNT := 96
	## Shown until the run has typed its own words onto the ring.
	const DEFAULT_TEXT := "GAI BY THE GODOT FUN COMPANY · CODE IS A BLOB · "

	var ink := Color.WHITE
	var head_ink := Color.WHITE
	var font: Font = Fonts.code()
	var unit := 1.0
	var font_size := 11
	var visible_slots := SLOT_COUNT
	var chars := PackedStringArray()
	var head := 0
	var lead := 0

	func build(stage_side: float, p_ink: Color, p_head_ink: Color) -> void:
		size = Vector2(stage_side, stage_side)
		pivot_offset = size * 0.5
		unit = stage_side / STAGE_UNITS
		# Leave a gap even for full-width CJK glyphs when the window is very narrow.
		var circumference := TAU * TEXT_RADIUS * unit
		visible_slots = SLOT_COUNT if circumference / SLOT_COUNT >= TEXT_SIZE else SLOT_COUNT / 2
		var letter_size := minf(maxf(TEXT_SIZE * unit, MIN_FONT_SIZE), 0.9 * circumference / visible_slots)
		font_size = maxi(1, roundi(letter_size * OVERSAMPLE))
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
		lead = 0
		queue_redraw()
		pass

	## Types one glyph into the slot under the head, then moves the head on by one slot.
	func write_char(glyph: String) -> void:
		if glyph.is_empty() or chars.size() != SLOT_COUNT:
			return
		lead = head
		chars[head] = glyph
		head = (head + 1) % SLOT_COUNT
		queue_redraw()
		pass

	func slot_angle(index: int) -> float:
		return PI + TAU * float(posmod(index, visible_slots)) / float(visible_slots)

	## The glyph under the head burns in the accent colour and the two behind it trail off, which
	## is what makes the typing head read as a snake moving around the ring.
	func slot_color(index: int) -> Color:
		var behind := posmod(lead - index, visible_slots)
		if behind == 0:
			return head_ink
		if behind <= 2:
			return ink.lerp(head_ink, 0.45 / float(behind))
		return ink

	func _draw() -> void:
		if chars.size() != SLOT_COUNT or unit < 0.29:
			return
		var center := size * 0.5
		var radius := TEXT_RADIUS * unit
		for index in SLOT_COUNT:
			if posmod(head - 1 - index, SLOT_COUNT) >= visible_slots:
				continue
			var glyph := chars[index]
			if glyph.strip_edges().is_empty():
				continue
			# Each glyph's baseline sits on the circle and its body points outward, like textPath.
			var angle := slot_angle(index)
			var point := center + Vector2.from_angle(angle) * radius
			var width := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_set_transform(point, angle + PI * 0.5, Vector2.ONE / OVERSAMPLE)
			draw_string(font, Vector2(-width * 0.5, 0.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, slot_color(index))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		pass


var stage: Control
var rings: RingsLayer
var text_ring: TextRingLayer
var container: TextureRect
var viewport: SubViewport
var highlights: SubViewport
var diffusion: SubViewport
var environment: Environment
var camera: Camera3D
var blob: MeshInstance3D
var droplets: MultiMeshInstance3D
var drop_positions := PackedVector4Array(DROPLETS)
var drop_axes := PackedVector2Array()
var post_material: ShaderMaterial
var surface_material: ShaderMaterial
var mark_texture: ImageTexture

var elapsed := 0.0
var ring_angle := 0.0
var cursor_angle := PI
var typing_light := 0.0
var grow := 0.01
var gathering := false
var volume_curve := VolumeCurve.new()
var liquid_state := Vector4.ZERO
var wake := Vector4.ZERO
var last_liquid := Vector4.ZERO
var last_wake := Vector4.ZERO
var last_ripple := RIPPLE_IDLE
var last_view := Basis.IDENTITY
var last_studio := Basis.IDENTITY
var spin := INITIAL_YAW
var page_yaw := 0.0
var block_yaw := 0.0
var dragging := false
var orbit_yaw := 0.0
var orbit_pitch := 0.0
var orbit_velocity := Vector2.ZERO
var drag_start := Vector2.ZERO
var drag_contact := Vector3.ZERO
var ripple := RIPPLE_IDLE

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
	reset_forms()
	update_exposure(0.0)
	pass


func _process(delta: float) -> void:
	if viewport == null:
		return
	var active := is_visible_in_tree()
	if not active:
		if viewport.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			stop_orbit()
			ripple = RIPPLE_IDLE
			# VisualControl may keep the hidden instance until the next run.
			for target: SubViewport in [viewport, highlights, diffusion]:
				target.render_target_update_mode = SubViewport.UPDATE_DISABLED
				target.size = Vector2i(2, 2)
		return
	if viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		for target: SubViewport in [viewport, highlights, diffusion]:
			target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		resize_sensor()
	advance(minf(delta, 0.1))
	pass


## Orbit without consuming mouse events from the chat underneath.
func _input(event: InputEvent) -> void:
	if not visible or stage == null or camera == null or gathering:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and stage.get_global_rect().has_point(event.position):
			dragging = true
			orbit_velocity = Vector2.ZERO
			drag_start = event.position
			drag_contact = liquid_stream(liquid_contact(drag_start))
		elif dragging:
			dragging = false
			# Tiny pointer adjustments should stay exactly where they end.
			var flick := smoothstep(0.35, 1.6, orbit_velocity.length())
			orbit_velocity = (orbit_velocity * flick).limit_length(RELEASE_SPEED_LIMIT)
	elif event is InputEventMouseMotion and dragging:
		if drag_contact != Vector3.ZERO and drag_start.distance_squared_to(event.position) >= 9.0:
			ripple = Vector4(drag_contact.x, drag_contact.y, drag_contact.z, 0.0)
			drag_contact = Vector3.ZERO
		var turn := Vector2(-event.relative.x, event.relative.y) * DRAG_RADIANS_PER_PIXEL
		orbit_velocity += turn * DRAG_RESPONSE
		orbit_by(turn)
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		stop_orbit()
	pass


func stop_orbit() -> void:
	dragging = false
	orbit_velocity = Vector2.ZERO
	drag_contact = Vector3.ZERO
	pass


## Intersect the press with the first visible fold, before orbiting the
## camera. Search only on press, never during a frame or pointer motion.
func liquid_contact(point: Vector2) -> Vector3:
	if blob == null or grow < 0.25 or form_weights[Form.BLOB] < 0.5 or ripple.w < 0.8:
		return Vector3.ZERO
	var rect := stage.get_global_rect()
	if not rect.has_point(point):
		return Vector3.ZERO
	var xy := (point - rect.get_center()) * (2.0 * tan(deg_to_rad(CAMERA_FOV * 0.5)) / rect.size.y)
	var ray := camera.basis * Vector3(xy.x, -xy.y, -1.0).normalized()
	var inverse := blob.basis.inverse()
	var nearest := inverse * (camera.position - ray * camera.position.dot(ray))
	var chord_squared := BOUNDS_RADIUS * BOUNDS_RADIUS - nearest.length_squared()
	if chord_squared <= 0.0:
		return Vector3.ZERO

	var half_chord := (inverse * ray).normalized() * sqrt(chord_squared)
	var body := blob.basis.orthonormalized()
	var front := nearest - half_chord
	var step := 2.0 * half_chord / CONTACT_STEPS
	for sample_index in CONTACT_STEPS:
		var back := front + step
		if back.length() <= contact_radius(back.normalized(), body):
			for iteration in 8:
				var mid := (front + back) * 0.5
				if mid.length() > contact_radius(mid.normalized(), body):
					front = mid
				else:
					back = mid
			return back.normalized()
		front = back
	return Vector3.ZERO


## The main mesh rises into a narrow neck below large drops. Match the
## ellipsoid's signed distance used to displace the surface in vertex().
func contact_radius(d: Vector3, body: Basis) -> float:
	var radius := liquid_radius(d)
	var point := body * (d * radius)
	for index in 4:
		var drop := drop_positions[index]
		var center := Vector3(drop.x, drop.y, drop.z)
		var offset := point - center
		if offset.length_squared() >= 3.5 * 3.5 * drop.w * drop.w:
			continue
		var axis := center.normalized()
		var axes := drop_axes[index]
		var axial := axis.dot(offset)
		var scaled := Vector2((offset - axis * axial).length(), axial) / axes
		var extent := scaled.length()
		var gap := maxf(extent - drop.w, 0.0) * extent / maxf((scaled / axes).length(), 0.00001)
		var reach := drop.w * (1.5 + 0.28 * (1.0 - minf(1.0, elapsed / RELEASE_SECONDS)))
		var weight := maxf(1.0 - gap / reach, 0.0)
		var fluid := 1.0 - form_weights[Form.PAGE] - form_weights[Form.GEM]
		radius += 0.32 * reach * weight * weight * fluid * fluid
	return radius


## Record a press on the moving skin. The ripple and the colours travel
## through the same current even if the camera turns before the drag starts.
func liquid_stream(d: Vector3) -> Vector3:
	var axis := FLOW_AXIS.normalized()
	var latitude := axis.dot(d)
	var turn := liquid_state.z * (latitude * latitude - 0.28) + liquid_state.w * latitude
	return d.rotated(axis, turn)


## Scalar version of the base skin, before the local contact displacements.
func liquid_radius(d: Vector3) -> float:
	var radius := wave_radius(liquid_stream(d), liquid_state.x) + liquid_state.y
	return lerpf(SPHERE_RADIUS, radius, smoothstep(0.5, 1.0, form_weights[Form.BLOB]))


static func wave_radius(d: Vector3, t: float) -> float:
	var xy := Vector2(d.x, d.y).rotated(1.12 * d.z + 0.47 * sin(0.41 * t + 1.0))
	var yz := Vector2(xy.y, d.z).rotated(0.77 * d.x - 0.45 * cos(0.42 * t))
	var xz := Vector2(xy.x, yz.y).rotated(0.54 * yz.x + 0.27 * sin(0.58 * t))
	var x := xz.x
	var y := yz.x
	var z := xz.y
	var wave := 0.251 * sin(3.85 * x + 0.9 * y + 0.68 * t) * cos(3.6 * y - 0.47 * t)
	wave += 0.166 * sin(-1.7 * x + 3.5 * y + 0.49 * t) * cos(1.6 * y + 4.1 * z - 0.61 * t)
	wave += 0.082 * sin(2.1 * x + 6.8 * y + 0.86 * t) * cos(5.2 * x + 3.5 * z + 0.52 * t)
	wave += 0.054 * sin(-2.75 * x + 6.3 * z + 0.57 * t) * cos(6.9 * x - 1.22 * y - 0.31 * t)
	return SPHERE_RADIUS - 0.066 + wave / sqrt(1.0 + 2.7 * wave * wave)


func update_liquid() -> void:
	var offset := volume_curve.offset_at(elapsed)
	# Rotating each latitude independently preserves its area, so the
	# volume samples above can stay in the unrotated material coordinates.
	var curl := (0.31 - 0.23 * cos(0.43 * elapsed)) * sin(0.85 * elapsed + 1.21)
	var drift := 0.13 * sin(0.65 * elapsed + 0.07)
	liquid_state = Vector4(elapsed + LIQUID_PHASE, offset, curl, drift)
	surface_material.set_shader_parameter("liquid_state", liquid_state)
	pass


func orbit_by(turn: Vector2) -> void:
	orbit_yaw += turn.x
	orbit_pitch = clampf(orbit_pitch + turn.y, -PITCH_LIMIT, PITCH_LIMIT)
	if absf(orbit_pitch) >= PITCH_LIMIT:
		orbit_velocity.y = 0.0
	update_camera()
	pass


## Integrate the exponential over the entire frame so a flick travels
## the same distance at different refresh rates. Holding still cancels it.
func advance_orbit(delta: float) -> void:
	if ripple.w < 1.0:
		ripple.w = minf(1.0, ripple.w + delta / RIPPLE_SECONDS)
	if orbit_velocity.is_zero_approx():
		return
	if dragging:
		orbit_velocity *= exp(-DRAG_RESPONSE * delta)
	else:
		var decay := exp(-ORBIT_DAMPING * delta)
		orbit_by(orbit_velocity * ((1.0 - decay) / ORBIT_DAMPING))
		orbit_velocity *= decay
	if orbit_velocity.length_squared() < 0.0001:
		orbit_velocity = Vector2.ZERO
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

	container = TextureRect.new()
	container.name = "ChromeBlobViewport"
	container.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_material = ShaderMaterial.new()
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
	highlights = build_diffusion_pass(viewport, true)
	diffusion = build_diffusion_pass(highlights, false)
	container.add_child(diffusion)
	container.texture = viewport.get_texture()
	post_material.set_shader_parameter("highlights", highlights.get_texture())
	post_material.set_shader_parameter("diffusion", diffusion.get_texture())
	pass


## A child viewport renders before its parent. This gives both blur sizes
## the current frame, even during fast orbits, without a CPU readback.
func build_diffusion_pass(source: SubViewport, extract: bool) -> SubViewport:
	var target := SubViewport.new()
	target.name = "Highlights" if extract else "Diffusion"
	target.disable_3d = true
	target.transparent_bg = true
	target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	target.add_child(source)
	var filter := ShaderMaterial.new()
	filter.shader = DIFFUSION_SHADER
	filter.set_shader_parameter("extract", extract)
	var quad := TextureRect.new()
	quad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	quad.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	quad.texture = source.get_texture()
	quad.material = filter
	target.add_child(quad)
	quad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return target


## One bilinear lookup resolves a 2 × 2 block of subpixels. Rounding the
## half-size first keeps the four taps aligned even on odd-sized stages.
func resize_sensor() -> void:
	if viewport == null or camera == null or viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		return
	var side := stage.size.x
	if side < 2.0:
		return
	var half_size := ceili(side * SENSOR_FRACTION / 3.0) * 3
	var fraction := float(half_size) / side
	viewport.size = Vector2i.ONE * half_size * 2
	highlights.size = Vector2i.ONE * maxi(half_size / 3, 2)
	diffusion.size = Vector2i.ONE * maxi(half_size / 9, 2)
	camera.fov = rad_to_deg(2.0 * atan(fraction * tan(deg_to_rad(CAMERA_FOV * 0.5))))
	post_material.set_shader_parameter("sensor_fraction", fraction)
	pass


func build_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.background_color = Color(0.0, 0.0, 0.0, 0.0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = AMBIENT_ENERGY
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
	sphere.rings = SPHERE_RINGS
	sphere.is_hemisphere = false

	surface_material = ShaderMaterial.new()
	surface_material.shader = SURFACE_SHADER
	surface_material.set_shader_parameter("blob_radius", SPHERE_RADIUS)
	surface_material.set_shader_parameter("flow_axis", FLOW_AXIS.normalized())
	surface_material.set_shader_parameter("rest_radius", VOLUME_RADIUS)

	blob = MeshInstance3D.new()
	blob.name = "ChromeBlob"
	blob.rotation_order = EULER_ORDER_ZXY
	blob.mesh = sphere
	blob.custom_aabb = AABB(Vector3.ONE * -BOUNDS_RADIUS, Vector3.ONE * BOUNDS_RADIUS * 2.0)
	blob.material_override = surface_material
	blob.scale = Vector3.ONE * grow
	viewport.add_child(blob)
	build_droplets()
	pass


## The whole cloud shares one draw call and the main surface's reflections.
## The shader moves the beads in 3D so the blob can occlude them as it turns.
func build_droplets() -> void:
	var bead := SphereMesh.new()
	bead.radial_segments = 48
	bead.rings = 24
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = bead
	batch.instance_count = DROPLETS.size()
	drop_axes.resize(DROPLETS.size())
	batch.custom_aabb = blob.custom_aabb
	for index in DROPLETS.size():
		var orbit := DROPLETS[index]
		batch.set_instance_transform(index, Transform3D.IDENTITY)
		batch.set_instance_custom_data(index, Color(orbit.x, orbit.y, orbit.z, orbit.w))
	droplets = MultiMeshInstance3D.new()
	droplets.name = "Droplets"
	droplets.multimesh = batch
	droplets.material_override = surface_material
	droplets.scale = Vector3.ONE * grow
	viewport.add_child(droplets)
	pass


func layout_stage() -> void:
	if stage == null:
		return
	var side := minf(minf(size.x, size.y) * STAGE_FIT, STAGE_MAX)
	stage.size = Vector2(side, side)
	stage.position = ((size - stage.size) * 0.5).floor()
	resize_sensor()
	apply_palette()
	cursor_angle = text_ring.slot_angle(text_ring.lead)
	pass


## Animate in seconds so tool transitions and the inscription track the same clock.
func advance(delta: float) -> void:
	elapsed += delta
	advance_orbit(delta)
	advance_form(delta)
	update_pose(delta)
	ring_angle = fposmod(ring_angle + TAU / RING_TURN_SECONDS * delta, TAU)
	text_ring.rotation = ring_angle
	var writing := ring_cursor < ring_queue.length()
	advance_ring(delta)
	var response := 9.0 if writing else 2.8
	typing_light = lerpf(typing_light, 1.0 if writing else 0.0, 1.0 - exp(-response * delta))
	var target := text_ring.slot_angle(text_ring.lead)
	cursor_angle = lerp_angle(cursor_angle, target, 1.0 - exp(-20.0 * delta))
	update_surface()
	update_exposure(delta)
	pass


## Turn the page face-on and the block corner-first. Weighting their poses
## with the same blend as the mesh keeps long-running tools recognisable.
func update_pose(delta: float) -> void:
	var arrival := minf(elapsed / ARRIVAL_SECONDS, 1.0)
	grow = 1.0 - 0.99 * pow(1.0 - arrival, 3.0) * (1.0 + 3.0 * arrival)
	blob.scale = Vector3.ONE * grow
	droplets.scale = Vector3.ONE * grow
	var page := form_weights[Form.PAGE]
	var block := form_weights[Form.BLOCK]
	var gem := form_weights[Form.GEM]
	var globe := form_weights[Form.GLOBE]
	var free_spin := 1.0 - page - block
	spin += SPIN_Y_PER_SECOND * free_spin * delta
	var yaw := spin * free_spin + (page_yaw + 0.44 * sin(0.71 * elapsed)) * page
	yaw += (block_yaw + 0.205 * sin(0.69 * elapsed)) * block
	var tilt := (0.31 + 0.24 * sin(0.45 * elapsed)) * (free_spin - gem)
	tilt += (0.18 + 0.12 * cos(0.52 * elapsed)) * page
	tilt += (0.535 + 0.121 * sin(0.56 * elapsed)) * block
	tilt += (0.23 + 0.12 * sin(0.63 * elapsed)) * gem
	var roll := 0.13 * sin(0.37 * elapsed) + 0.18 * page - 0.34 * globe
	blob.rotation = Vector3(tilt, yaw, roll)
	pass


## Collects the run's sentences and types them onto the ring one glyph at a time.
func advance_ring(delta: float) -> void:
	ring_poll_timer -= delta
	if ring_poll_timer <= 0.0:
		ring_poll_timer = maxf(ring_poll_timer + RING_POLL_SECONDS, 0.0)
		poll_ring_sentence()
	ring_type_timer -= delta
	if ring_type_timer > 0.0:
		return
	ring_type_timer = maxf(ring_type_timer + RING_TYPE_SECONDS, 0.0)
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
	if morph >= 1.0:
		form_hold += delta
	else:
		morph = minf(morph + delta / MORPH_SECONDS, 1.0)
		var eased := smoothstep(0.0, 1.0, morph)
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


## Share the exact 3D centres between the instanced drops and the curved
## mirror. Each group draws away from the body at a slightly different time.
func update_droplets(release: float) -> void:
	var body := blob.basis.orthonormalized()
	for index in DROPLETS.size():
		var seed := DROPLETS[index]
		var delay := 0.12 + 0.11 * sin(seed.y)
		var lift := smoothstep(delay, delay + 0.77, release)
		var phase := seed.y + 0.53 * elapsed
		var angle := seed.x + seed.z * elapsed + 0.08 * sin(phase) - 0.26 * (1.0 - lift)
		var distance := lerpf(0.68, 1.69 - seed.w + 0.058 * sin(phase * 1.7), lift)
		# The initial impulse carries each drop towards the plane of the dial.
		var since_release := elapsed - (delay + 0.72) * RELEASE_SECONDS
		var peak := since_release - 0.28
		var impulse := exp(-9.0 * peak * peak) if peak < 1.25 else 0.0
		angle -= 0.037 * impulse
		var depth := 0.26 + 0.39 * sin(phase) - 0.211 * impulse
		var point := Vector3(cos(angle), sin(angle), depth).normalized() * distance
		var age := maxf(since_release, 0.0)
		if index == 0:
			var source := body.transposed() * point.normalized()
			wake = Vector4(source.x, source.y, source.z, minf(age / WAKE_SECONDS, 1.0))
		# The recovering ellipsoid preserves volume as its long axis contracts.
		var recoil := 0.17 * exp(-4.1 * age) * sin(17.4 * age) if age < 3.0 else 0.0
		var axis := 1.0 + 0.065 * sin(phase * 1.36) + 1.5 * lift * (1.0 - lift) - recoil
		drop_axes[index] = Vector2(1.0 / sqrt(axis), axis)
		drop_positions[index] = Vector4(point.x, point.y, point.z, seed.w)
	surface_material.set_shader_parameter("drops", drop_positions)
	surface_material.set_shader_parameter("drop_axes", drop_axes)
	surface_material.set_shader_parameter("body_frame", body)
	surface_material.set_shader_parameter("wake", wake)
	pass


## The preceding pose determines the path of the reflections. A replay,
## camera cut or first frame starts with a closed shutter.
func update_exposure(delta: float) -> void:
	var body := blob.basis.orthonormalized()
	var local_view := body.transposed() * camera.basis
	var light_turn := 0.04 + 0.39 * sin(0.38 * elapsed + 0.48)
	var light_tilt := -0.06 + 0.38 * sin(0.32 * elapsed)
	var studio := Basis(Vector3.DOWN, light_tilt) * Basis(Vector3.BACK, light_turn)
	var shutter := 0.0
	if delta > 0.0 and delta < 0.08 and form_weights[Form.BLOB] > 0.75:
		# Expose for half a frame, up to 18 ms. Fade out across large jumps.
		var sweep := maxf(last_view.z.distance_squared_to(local_view.z), last_view.x.distance_squared_to(local_view.x))
		shutter = minf(0.5, 0.018 / delta) * smoothstep(ARRIVAL_SECONDS, ARRIVAL_SECONDS + 0.12, elapsed)
		shutter *= 1.0 - smoothstep(0.014, 0.072, sweep)
	surface_material.set_shader_parameter("studio_frame", studio)
	surface_material.set_shader_parameter("shutter", shutter)
	# The same exposure crosses fewer pixels on a smaller stage.
	var travel := EDGE_SPEED * stage.size.x * delta * shutter
	var edge_blend := minf(0.23, travel * travel) * smoothstep(0.75, 1.0, form_weights[Form.BLOB])
	post_material.set_shader_parameter("edge_blend", edge_blend)
	if shutter > 0.0:
		surface_material.set_shader_parameter("previous_liquid", last_liquid)
		surface_material.set_shader_parameter("previous_wake", last_wake)
		surface_material.set_shader_parameter("previous_ripple", last_ripple)
		surface_material.set_shader_parameter("previous_studio", last_studio)
		surface_material.set_shader_parameter("to_previous", last_view * local_view.transposed())
	last_liquid = liquid_state
	last_wake = wake
	last_ripple = ripple
	last_view = local_view
	last_studio = studio * body
	pass


func update_surface() -> void:
	update_liquid()
	var release := minf(elapsed / RELEASE_SECONDS, 1.0)
	if gathering:
		release *= 1.0 - morph
	update_droplets(release)
	surface_material.set_shader_parameter("separation", release)
	surface_material.set_shader_parameter("blob_time", elapsed)
	surface_material.set_shader_parameter("ripple", ripple)
	post_material.set_shader_parameter("growth", grow)
	var head := Vector2.from_angle(ring_angle + cursor_angle)
	var emitter := Vector3(head.x, head.y, typing_light)
	post_material.set_shader_parameter("dial_light", emitter)
	surface_material.set_shader_parameter("dial_light", emitter)
	surface_material.set_shader_parameter("roughness_value", 0.01 + 0.005 * sin(0.4 * elapsed))
	surface_material.set_shader_parameter("metalness", 0.98 + 0.02 * cos(0.3 * elapsed))
	surface_material.set_shader_parameter("reflection_gain", chrome_gain() * (ENV_INTENSITY + ENV_INTENSITY_DRIFT * sin(0.5 * elapsed)))
	surface_material.set_shader_parameter("specular_value", 0.95 + 0.05 * cos(0.2 * elapsed))
	pass


## A white-on-white chrome would lose its silhouette on a light interface, so the light theme
## reflects the studio at a lower gain and the metal reads as grey instead of paper white.
func chrome_gain() -> float:
	return 1.0 if ThemeColor.is_dark_theme() else 0.84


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
	return VisualColor.appearance_color(ThemeColor.accent_theme_color())


func apply_palette() -> void:
	if rings == null:
		return
	post_material.set_shader_parameter("ink_color", ring_head_ink())
	post_material.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	if surface_material != null:
		surface_material.set_shader_parameter("accent_color", ThemeColor.accent_theme_color())
		surface_material.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
		update_surface()
	rings.build(stage.size.x, ring_ink(), ring_head_ink(), mark_texture)
	text_ring.build(stage.size.x, ring_ink(), ring_head_ink())
	pass


func on_theme_changed() -> void:
	apply_palette()
	pass


func on_theme_color_changed() -> void:
	apply_palette()
	pass


func on_resized() -> void:
	layout_stage()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	gathering = false
	spin = INITIAL_YAW
	page_yaw = 0.0
	block_yaw = 0.0
	stop_orbit()
	ripple = RIPPLE_IDLE
	ring_angle = 0.0
	cursor_angle = PI
	typing_light = 0.0
	active_tools.clear()
	core_return_timer = -1.0
	ring_queue = ""
	ring_cursor = 0
	ring_poll_timer = 0.0
	ring_type_timer = 0.0
	text_ring.fill("")
	text_ring.rotation = 0.0
	reset_forms()
	update_pose(0.0)
	update_surface()
	update_exposure(0.0)
	pass


## Reabsorb the droplets while settling into the liquid form before the shared fade.
func on_agent_end(_session_id: int, _error_message: String) -> void:
	gathering = true
	stop_orbit()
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
	if form == Form.PAGE:
		page_yaw = snappedf(spin, PI)
	elif form == Form.BLOCK:
		block_yaw = snappedf(spin - PI * 0.25, PI * 0.5) + PI * 0.25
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
