class_name FlowField
extends Control

## Flow Field (流场): a faithful port of aljazfrancic's MIT-licensed sketch —
## https://github.com/aljazfrancic/generative-art-gallery/blob/main/src/algorithms/flow-field.js
##
## Particles ride a Perlin noise angle field sampled once per 20px cell, so paths kink at every
## cell corner. Every frame each particle strokes its 2px step at 60/255 alpha into a framebuffer
## that fades a few percent, and dies after 80-400 frames; the accumulated strokes are the long
## hair-thin currents of the original.
##
## Godot keeps that framebuffer in a [SubViewport] with [constant SubViewport.CLEAR_MODE_NEVER]:
## the pixels survive between frames, a [ColorRect] fades them by painting the background over
## itself in the same stepped amount the source uses (a per-frame 8/255 fade stalls in 8-bit
## precision and leaves ghosts), and [FlowFieldTrails] adds the current frame's segments on top.
## The display shader maps the accumulated brightness onto the UI accent, so the layer follows the
## theme instead of baking the sketch's own purple/red.

const DISPLAY_SHADER: Shader = preload("res://agent/views/visuals/tesla_lightning/FlowFieldDisplay.gdshader")
const CLEAR_SHADER: Shader = preload("res://agent/views/visuals/tesla_lightning/FlowFieldClear.gdshader")

## Source defaults: 2000 particles on a 20px grid, 2px steps, 12 colour batches at 60/255, trail
## fade 8/255 per frame, noise evolution 0.002, lifetimes 80 + randi(320) frames at 60fps. The cap
## is lower than the sketch's 5000 because every particle costs GDScript time here, and the density
## is what the eye reads, not the count.
const MAX_PARTICLES := 3200
const BASE_PARTICLES := 2000
const MIN_PARTICLES := 800
const BASE_AREA := 1280.0 * 720.0
const CELL_PX := 20.0
const BATCHES := 12
## The source's `noiseScale * 100` for its 0.006 default.
const NOISE_STEP := 0.6
const STEP_PX := 2.0
const STROKE_ALPHA := 60.0 / 255.0
const TRAIL_FADE := 6.0 / 255.0
const NOISE_EVOLUTION := 0.002
const LIFE_MIN := 80
const LIFE_SPREAD := 320
const SOURCE_FPS := 60.0
## The source re-samples the whole cell grid every frame; the z offset barely moves in three
## frames, so refreshing that often keeps one CPU-heavy loop off every frame.
const FIELD_REFRESH_FRAMES := 3

var viewport: SubViewport
var clear_rect: ColorRect
var fade_rect: ColorRect
var trails: FlowFieldTrails
var display: TextureRect
var display_material: ShaderMaterial
var noise := FastNoiseLite.new()
var rng := RandomNumberGenerator.new()
## Particle state in flat arrays, like the source's typed arrays.
var positions := PackedVector2Array()
var ages := PackedFloat32Array()
var lives := PackedInt32Array()
## Contiguous frame-time accumulators, so the sketch keeps its 60fps behaviour at any refresh rate.
var field_cos := PackedFloat32Array()
var field_sin := PackedFloat32Array()
var field_batches: Array[PackedVector2Array] = []
var field_colors: Array[Color] = []
var columns: int = 1
var rows: int = 1
var z_offset: float = 0.0
var frame_index: int = 0
var field_tick: int = 0
var fade_every: int = 1
var fade_multiplier: float = 0.9
var particle_count: int = 0
var response_energy: float = 0.0
var reasoning_energy: float = 0.0
var tool_pulse: float = 0.0
var success_pulse: float = 0.0
var failure_pulse: float = 0.0
var active: bool = true
## Frames left to paint the buffer blank after [method reset].
var clear_frames: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 1.0
	noise.fractal_octaves = 1
	build_canvas()
	fade_every = clampi(ceili(log(1.0 - 0.08) / log(1.0 - TRAIL_FADE)), 1, 4)
	fade_multiplier = 1.0 - pow(1.0 - TRAIL_FADE, float(fade_every))
	resized.connect(on_resized)
	reset()
	pass


func build_canvas() -> void:
	viewport = SubViewport.new()
	viewport.name = "TrailBuffer"
	viewport.size = buffer_size()
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	clear_rect = ColorRect.new()
	clear_rect.name = "TrailClear"
	clear_rect.size = Vector2(viewport.size)
	clear_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clear_rect.visible = clear_frames > 0
	var clear_material := ShaderMaterial.new()
	clear_material.shader = CLEAR_SHADER
	clear_rect.material = clear_material
	viewport.add_child(clear_rect)
	fade_rect = ColorRect.new()
	fade_rect.name = "TrailFade"
	fade_rect.size = Vector2(viewport.size)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.add_child(fade_rect)
	trails = FlowFieldTrails.new()
	trails.name = "TrailStrokes"
	trails.material = additive_material()
	viewport.add_child(trails)
	for index in range(BATCHES):
		field_batches.append(PackedVector2Array())
		field_colors.append(batch_swatch(index))
	trails.batches = field_batches
	trails.batch_colors = field_colors
	display_material = ShaderMaterial.new()
	display_material.shader = DISPLAY_SHADER
	display = TextureRect.new()
	display.name = "TrailDisplay"
	display.texture = viewport.get_texture()
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.material = display_material
	add_child(display)
	pass


static func additive_material() -> CanvasItemMaterial:
	var base_material := CanvasItemMaterial.new()
	base_material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return base_material


func buffer_size() -> Vector2i:
	return Vector2i(maxi(int(size.x), 1), maxi(int(size.y), 1))


## Clears the trail buffer back to empty and re-seeds every particle with its own age, so births
## and deaths start staggered the way the source's initial `randomAge` spawn does.
func reset() -> void:
	if viewport == null:
		return
	particle_count = preferred_particle_count()
	positions.resize(particle_count)
	ages.resize(particle_count)
	lives.resize(particle_count)
	for index in range(particle_count):
		spawn(index, true)
	for batch_index in range(field_batches.size()):
		field_batches[batch_index] = PackedVector2Array()
	z_offset = rng.randf() * 1000.0
	frame_index = 0
	field_tick = 0
	update_field()
	clear_frames = 1
	pass


func preferred_particle_count() -> int:
	var buffer := Vector2(buffer_size())
	var area := buffer.x * buffer.y
	return clampi(roundi(BASE_PARTICLES * area / BASE_AREA), MIN_PARTICLES, MAX_PARTICLES)


## Places one particle anywhere in the frame with a fresh lifetime and, on the initial spawn, a
## random head start. A respawn never strokes, so a death does not drag a streak across the view.
func spawn(index: int, random_age: bool) -> void:
	var buffer := Vector2(buffer_size())
	positions[index] = Vector2(rng.randf() * buffer.x, rng.randf() * buffer.y)
	lives[index] = LIFE_MIN + rng.randi_range(0, LIFE_SPREAD)
	ages[index] = rng.randf() * float(lives[index]) if random_age else 0.0
	pass


func on_resized() -> void:
	if viewport == null:
		return
	var padded := buffer_size()
	viewport.size = padded
	clear_rect.size = Vector2(padded)
	fade_rect.size = Vector2(padded)
	reset()
	pass


## Suspends the trail buffer while the effect is hidden: an always-updating SubViewport would keep
## fading and compositing every frame behind an invisible overlay.
func set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if value else SubViewport.UPDATE_DISABLED
	pass


## One stroke colour per batch. The buffer only carries the batch's place between the sketch's two
## author colours (red weight) so the display can paint it with the live theme palette; additive
## blending multiplies the stroke colour by its alpha, so the weights stay unit scale.
static func batch_swatch(index: int) -> Color:
	var weight := (float(index) + 0.5) / float(BATCHES)
	return Color(weight, 1.0 - weight, 0.0, STROKE_ALPHA)


## Applies the theme palette. Strokes are tinted at display time, so only the two ends of the
## sketch's colour ramp and the overall alpha have to change.
func apply_palette(current: Color, drift: Color, density: float) -> void:
	if display_material == null:
		return
	display_material.set_shader_parameter("current_color", Vector3(current.r, current.g, current.b))
	display_material.set_shader_parameter("drift_color", Vector3(drift.r, drift.g, drift.b))
	display_material.set_shader_parameter("density", density)
	pass


func apply_theme_colors(error_color: Color, success_color: Color) -> void:
	if display_material == null:
		return
	display_material.set_shader_parameter("error_color", Vector3(error_color.r, error_color.g, error_color.b))
	display_material.set_shader_parameter("success_color", Vector3(success_color.r, success_color.g, success_color.b))
	pass


func step(delta: float) -> void:
	if viewport == null:
		return
	# The source is a 60fps sketch; scale its per-frame numbers so the currents keep the same speed
	# on any refresh rate.
	var frames := clampf(delta * SOURCE_FPS, 0.0, 3.0)
	if frames <= 0.0:
		return
	# The buffer must keep CLEAR_MODE_NEVER for its whole life (toggling the mode stops it from
	# accumulating), so a reset paints over it once instead of asking the viewport to clear.
	clear_rect.visible = clear_frames > 0
	clear_frames = maxi(clear_frames - 1, 0)
	var speed := STEP_PX * (1.0 + response_energy * 0.45 + tool_pulse * 0.35) * frames
	if field_tick % FIELD_REFRESH_FRAMES == 0:
		update_field()
		z_offset += NOISE_EVOLUTION * (1.0 + response_energy * 0.8 + tool_pulse * 0.6) * FIELD_REFRESH_FRAMES
	field_tick += 1
	frame_index += 1
	var fading := frame_index % fade_every == 0
	fade_rect.visible = fading
	if fading:
		# Painting the buffer's background over itself is exactly the source's `fillRect(bg, a)`
		# fade; a multiply blend does not survive the viewport's premultiplied alpha.
		fade_rect.color = Color(0.0, 0.0, 0.0, fade_multiplier)
	move_particles(speed, frames)
	update_display_uniforms()
	trails.queue_redraw()
	pass


## Rebuilds the per-cell direction table exactly like the source's draw loop: one noise sample per
## 20px cell, scaled into 0..4pi so neighbouring currents curl back on themselves.
func update_field() -> void:
	var new_columns := int(ceil(float(viewport.size.x) / CELL_PX)) + 1
	var new_rows := int(ceil(float(viewport.size.y) / CELL_PX)) + 1
	if new_columns != columns or new_rows != rows:
		columns = new_columns
		rows = new_rows
		field_cos.resize(columns * rows)
		field_sin.resize(columns * rows)
	for row in range(rows):
		var noise_y := float(row) * NOISE_STEP
		var row_offset := row * columns
		for column in range(columns):
			var noise_value := noise.get_noise_3d(float(column) * NOISE_STEP, noise_y, z_offset) * 0.5 + 0.5
			var angle := noise_value * PI * 4.0
			field_cos[row_offset + column] = cos(angle)
			field_sin[row_offset + column] = sin(angle)
	pass


func move_particles(speed: float, frames: float) -> void:
	var limit := Vector2(viewport.size)
	var per_batch := ceili(float(particle_count) / float(BATCHES))
	for batch_index in range(BATCHES):
		var start := mini(batch_index * per_batch, particle_count)
		var end := mini(start + per_batch, particle_count)
		var points := PackedVector2Array()
		points.resize((end - start) * 2)
		var written := 0
		for index in range(start, end):
			var point := positions[index]
			var cell := int(point.y / CELL_PX) * columns + int(point.x / CELL_PX)
			var next_x := point.x + field_cos[cell] * speed
			var next_y := point.y + field_sin[cell] * speed
			var age := ages[index] + frames
			ages[index] = age
			if next_x < 0.0 or next_y < 0.0 or next_x >= limit.x or next_y >= limit.y or age > float(lives[index]):
				spawn(index, false)
				continue
			points[written] = point
			points[written + 1] = Vector2(next_x, next_y)
			written += 2
			positions[index] = Vector2(next_x, next_y)
		if written < points.size():
			points.resize(written)
		field_batches[batch_index] = points
	pass


## Reasoning slows the currents and holds trails longer; tools push them faster.
func update_display_uniforms() -> void:
	if display_material == null:
		return
	display_material.set_shader_parameter("speed_heat", clampf(response_energy + tool_pulse * 0.5, 0.0, 1.0))
	display_material.set_shader_parameter("success_pulse", success_pulse)
	display_material.set_shader_parameter("failure_pulse", failure_pulse)
	display_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	pass
