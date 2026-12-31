extends TextureRect

## Only the artwork enters this viewport. The UI capture, input, root
## layout and final text protection all stay in window coordinates.
const DialMotion := preload("res://agent/views/visuals/abacus/DialMotion.gd")
const Guardians := preload("res://agent/views/visuals/abacus/Guardians.gd")
const Forepaw := preload("res://agent/views/visuals/abacus/Forepaw.gd")
const Breakaway := preload("res://agent/views/visuals/abacus/Breakaway.gd")
const GLASS := preload("res://agent/views/visuals/abacus/Lens.gdshader")
const HALF := Vector2(0.5, 0.5)

var film := SubViewport.new()
var pane := Breakaway.new()
var horizon := Control.new()
var stage := Control.new()
var glass := ShaderMaterial.new()
var framing := Transform2D.IDENTITY
var zoom := 1.0
var approach := 0.0
var duet := 0.0
var impact := 0.0
var pursuit := 0.0
var answer := 0.0
var skim := 0.0
var station := 0.0
var last_time := -1.0


func setup() -> void:
	name = "Lens"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	film.name = "Exposure"
	film.size = Vector2i(2, 2)
	film.transparent_bg = true
	film.disable_3d = true
	film.gui_disable_input = true
	film.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(film)
	horizon.name = "Horizon"
	stage.name = "Stage"
	for group: Control in [horizon, stage]:
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		film.add_child(group)
	texture = film.get_texture()
	add_child(pane)
	pane.setup(texture)
	glass.shader = GLASS
	glass.set_shader_parameter("optics", Breakaway.OPTICS)
	glass.set_shader_parameter("suspended", pane.get_texture())
	glass.set_shader_parameter("crystal", pane.foreground.get_texture())
	glass.set_shader_parameter("velocities", pane.velocity.get_texture())
	material = glass
	visibility_changed.connect(sync_resolution)
	sync_resolution()
	pass


func fit(bounds: Vector2) -> void:
	size = bounds
	stage.size = bounds
	horizon.size = bounds
	pane.fit(bounds, Guardians.angle_for(bounds))
	last_time = -1.0
	sync_resolution()
	pass


func sync_resolution() -> void:
	# Nested viewports have their own visibility roots. Propagate hide
	# explicitly so the MSAA stages also release their allocations.
	var active := is_visible_in_tree() and size.x >= 2.0 and size.y >= 2.0
	horizon.visible = active
	stage.visible = active
	if not active:
		last_time = -1.0
		film.size = Vector2i(2, 2)
		pane.resolution(film.size, false)
		glass.set_shader_parameter("broken", 0.0)
		return
	var pixels := (size * get_global_transform_with_canvas().get_scale().abs()).max(Vector2(2.0, 2.0))
	var target := (pixels * minf(1.375, 5120.0 / maxf(pixels.x, pixels.y))).ceil()
	film.size = Vector2i(target)
	film.canvas_transform = Transform2D.IDENTITY.scaled(target / size)
	pane.resolution(film.size, true)
	pass


## Follow the leading eye, rack back to the seam, drive through the
## closing stroke, then catch each dragon in its own close pass.
func direct(motion: DialMotion, cursor: Vector2) -> Vector2:
	var t := motion.cue
	var mix_in := smoothstep(DialMotion.READY, -0.984, t) * (1.0 - smoothstep(2.82, 3.82, t))
	var weight := motion.shot_weight
	approach = weight * focus_pull(t, DialMotion.READY, -0.944, -0.821, -0.538)
	duet = weight * focus_pull(t, -0.824, -0.534, -0.397, -0.18)
	impact = weight * focus_pull(t, -0.16, 0.014, 0.031, 0.224)
	pursuit = weight * focus_pull(t, 0.42, 0.96, 1.12, 1.78)
	answer = weight * focus_pull(t, 1.834, 2.33, 2.488, 2.96)
	var first := t < 1.99
	skim = focus_pull(t, 0.964, 1.174, 1.349, 1.784) if first else focus_pull(t, 2.41, 2.62, 2.727, 3.105)
	skim *= weight
	var travel := (t - (0.978 if first else 2.432)) * 23.18
	# Ease onto the first joint and coast to a stop along the taper.
	station = maxf(0.0, travel)
	if travel < 0.7:
		station = 0.7 * pow(clampf((travel + 0.7) / 1.4, 0.0, 1.0), 2.0)
	elif travel > 8.6:
		station = 10.0 - 1.4 * pow(clampf((11.4 - travel) / 2.8, 0.0, 1.0), 2.0)
	var aim := 2.0 * smoothstep(-1.6, 0.12, t) - 1.0
	var dive := smoothstep(0.07, 0.94, t)
	var orbit := smoothstep(0.92, 2.76, t)
	var x := motion.polarity * (0.64 * aim - 1.45 * dive + 1.26 * orbit)
	var y := -0.64 + 1.15 * smoothstep(-1.16, -0.23, t) - 1.16 * dive + 1.11 * orbit
	return cursor.lerp(Vector2(x, y), (0.92 + 0.08 * motion.compression) * mix_in * weight)


## Zero velocity and acceleration at both ends of each move.
static func focus_pull(t: float, start: float, hold: float, lift: float, finish: float) -> float:
	return DialMotion.ease_arc((t - start) / (hold - start)) * (1.0 - DialMotion.ease_arc((t - lift) / (finish - lift)))


## The camera tracks a projected joint, not a fixed side of the window.
## A soft limit leaves space ahead of the snout even as portrait layouts
## roll the whole fight through ninety degrees.
func follow(head: Vector2, reach: float) -> Vector2:
	var q := (head / size - HALF) * reach
	return HALF + 0.484 * Vector2(tanh(q.x), tanh(q.y))


## Bound the inverse projection of all four corners. Even a hard bank
## cannot expose an unpainted triangle during a live window resize.
func compose(magnification: float, bank: float, offset: Vector2) -> Transform2D:
	var half := size * 0.5
	var safe := (magnification - 1.0) * 0.87 * minf(size.x, size.y) / maxf(size.x, size.y)
	var turn := clampf(bank, -safe, safe)
	var reach := (half * absf(cos(turn)) + Vector2(half.y, half.x) * absf(sin(turn))) / magnification
	var focus := (half + size * offset / magnification).clamp(reach, size - reach)
	var view := Transform2D(turn, Vector2.ONE * magnification, 0.0, Vector2.ZERO)
	view.origin = half - view.basis_xform(focus)
	return view


func apply_view(layer: Control, view: Transform2D) -> void:
	layer.rotation = view.get_rotation()
	layer.scale = view.get_scale()
	layer.position = view.origin
	pass


static func matrix(view: Transform2D) -> Basis:
	return Basis(Vector3(view.x.x, view.x.y, 0.0), Vector3(view.y.x, view.y.y, 0.0), Vector3(view.origin.x, view.origin.y, 1.0))


func frame(motion: DialMotion, dragons: Guardians, unit: float, core: Vector2) -> void:
	var leader := 0 if motion.polarity > 0.0 else 1
	var a := dragons.pair[leader]
	var b := dragons.pair[1 - leader]
	var eye := size * 0.5 + a.eye * unit
	var other := size * 0.5 + b.eye * unit
	var origin := size * 0.5 + core * unit
	var old := framing
	# A near-square layout fits the diagonal orbit into a wider field
	# of view. Recover that space on the portrait of the leading skull.
	var span := minf(size.x, size.y) / unit
	var extra := clampf((span - 11.76) * 0.101 + 0.67 * (1.0 - dragons.zoom), 0.0, 1.0)
	var rush := (1.277 + 1.385 * extra) * approach
	var second := 0.284 * duet
	var punch := (0.363 + 0.16 * extra) * impact + (0.369 * motion.surge - 0.298 * motion.compression) * motion.shot_weight
	punch += (0.071 * motion.dolly + 0.201 * motion.jolt * motion.jolt) * motion.shot_weight
	var chase := 0.782 * pursuit + 0.41 * a.flight.breach
	var echo := 0.397 * answer + 0.774 * b.flight.breach
	var t := motion.cue
	var kick := motion.release * (1.0 - smoothstep(0.17, 0.47, t))
	var tandem := minf(a.flight.tandem, b.flight.tandem)
	zoom = 1.0 + (0.204 + 0.137 * extra) * tandem + rush + second + punch + chase + echo + 0.132 * kick * kick
	var pan := (follow(eye, 4.36 - 0.71 * extra) - HALF) * rush
	pan += (follow(eye, 4.03) - HALF) * chase + (follow(other, 3.97) - HALF) * echo
	pan += (follow(eye.lerp(other, 0.79), 3.1) - HALF) * second
	pan += 1.84 * punch * (origin / size - HALF)
	pan += Vector2(0.037 * motion.polarity, 0.023) * motion.jolt
	var lean := -0.058 * approach + 0.061 * duet + 0.038 * impact - 0.063 * kick
	lean += 0.062 * motion.surge - 0.029 * motion.compression - 0.114 * motion.jolt
	lean += 0.083 * pursuit * cos(t * 3.1 - 2.31) - 0.053 * answer
	lean += 0.092 * (a.flight.breach - b.flight.breach)
	lean *= motion.polarity
	# Let the head run past the camera. Follow successive spine stations
	# through the shoulder, the broad back and finally the tapering tail.
	var focus := origin.lerp(eye, approach + pursuit).lerp(other, answer + 0.68 * duet)
	var sweep := Vector3.ZERO
	var rack := Vector3.ZERO
	var first := t < 1.99
	if skim > 0.0:
		var rider := a if first else b
		var spine := Forepaw.joint(rider.frames, station)
		var body := size * 0.5 + Vector2(spine.origin.x, -spine.origin.y) * unit
		var bank := motion.polarity * (1.0 if first else -1.0)
		zoom = lerpf(zoom, (3.57 if first else 2.83) * span / 11.76, skim)
		lean = lerpf(lean, bank * (0.256 - 0.049 * station), skim)
		var bias := Vector2(0.047 * rider.hand, -0.057 * bank).rotated(-dragons.turn)
		pan = pan.lerp((body / size - HALF) * zoom + bias, skim)
		focus = focus.lerp(body, skim)
		var tangent := Vector2(spine.basis.x.x, -spine.basis.x.y).normalized()
		sweep = Vector3(tangent.x, tangent.y, skim)
		rack = Vector3(station, spine.origin.z + 0.296 * spine.basis.y.length(), skim)
	a.skin.set_shader_parameter("grazing", rack if first else Vector3.ZERO)
	b.skin.set_shader_parameter("grazing", Vector3.ZERO if first else rack)
	framing = compose(zoom, lean, pan)
	glass.set_shader_parameter("glide", sweep.rotated(Vector3.BACK, framing.get_rotation()))
	apply_view(stage, framing)
	var parallax := 1.0 - 0.55 * approach - 0.47 * duet - 0.44 * pursuit - 0.34 * answer
	parallax -= 0.21 * impact + 0.43 * motion.surge
	parallax = lerpf(parallax, 0.204, skim)
	apply_view(horizon, compose(1.0 + (zoom - 1.0) * parallax, lean * parallax, pan * parallax))
	var aperture := lerpf(approach + 0.67 * duet + 0.82 * pursuit + 0.56 * answer, 1.21, skim)
	glass.set_shader_parameter("focus", (framing * focus) / size)
	glass.set_shader_parameter("center", (framing * origin) / size)
	glass.set_shader_parameter("aperture", aperture)
	glass.set_shader_parameter("breach", maxf(a.flight.facing, b.flight.facing))
	glass.set_shader_parameter("impact", Vector3(impact, motion.flash, kick))
	glass.set_shader_parameter("pressure", Vector2(motion.compression, motion.surge))
	glass.set_shader_parameter("wavefront", Vector4(motion.front, motion.force, motion.polarity, motion.dolly))
	glass.set_shader_parameter("aspect", size / minf(size.x, size.y))
	var inv := framing.affine_inverse()
	var lookup := Transform2D.IDENTITY.scaled(Vector2.ONE / dragons.size)
	lookup *= Transform2D(0.0, -dragons.position) * inv * Transform2D.IDENTITY.scaled(size)
	glass.set_shader_parameter("to_dragon", matrix(lookup))
	dragons.focus_view(size, framing, unit)
	var paw := a.paw if a.paw.scratch >= b.paw.scratch else b.paw
	glass.set_shader_parameter("scrape", Vector4(paw.scratch, paw.phase, paw.hand, paw.contact))
	if paw.scratch > 0.0:
		glass.set_shader_parameter("grooves", paw.scratches)
	glass.set_shader_parameter("gate", dragons.gate)
	var span_pixels := minf(size.x, size.y)
	var sun := (framing * eye - size * HALF) / span_pixels
	var moon := (framing * other - size * HALF) / span_pixels
	var hub := (framing * origin - size * HALF) / span_pixels
	var bow := (framing * (size * HALF + a.snout * unit) - size * HALF) / span_pixels
	var reply := (framing * (size * HALF + b.snout * unit) - size * HALF) / span_pixels
	var heads := Vector4(bow.x, bow.y, reply.x, reply.y)
	pane.expose(motion, matrix(lookup), dragons.gate, Vector4(sun.x, sun.y, moon.x, moon.y), heads, hub)
	glass.set_shader_parameter("broken", pane.weight)
	glass.set_shader_parameter("flight", motion.shot_age - DialMotion.WAVE_START)
	var dt := motion.age - last_time
	var shutter := 0.0
	if last_time >= 0.0 and dt > 0.00001 and dt < 0.085 and not motion.opening:
		shutter = minf(1.0, Breakaway.SHUTTER_SECONDS / dt)
	var to_previous := Transform2D.IDENTITY.scaled(Vector2.ONE / size) * old * inv * Transform2D.IDENTITY.scaled(size)
	glass.set_shader_parameter("previous", matrix(to_previous))
	glass.set_shader_parameter("shutter", shutter)
	last_time = motion.age
	pass
