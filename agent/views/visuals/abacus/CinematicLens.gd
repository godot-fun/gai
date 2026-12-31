extends TextureRect

## Only the artwork enters this viewport. The UI capture, input, root
## layout and final text protection all stay in window coordinates.
const Instrument := preload("res://agent/views/visuals/abacus/Instrument.gd")
const DialMotion := Instrument.DialMotion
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
	pane.fit(bounds)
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


## Turn from a three-quarter view of the bending rails to a head-on
## view of the dial. Mouse parallax returns as the frame straightens.
func direct(motion: DialMotion, cursor: Vector2) -> Vector2:
	var t := motion.cue
	var weight := motion.shot_weight * focus_pull(t, DialMotion.READY, -0.81, 2.72, 3.79)
	var sweep := smoothstep(-1.11, -0.07, t)
	var coast := smoothstep(0.09, 2.78, t)
	var x := motion.polarity * lerpf(-0.69, 0.61, sweep) * cos(PI * coast)
	var y := -0.39 + 0.88 * sweep - 0.78 * coast
	return cursor.lerp(Vector2(x, y), weight)


## Zero velocity and acceleration at both ends of each move.
static func focus_pull(t: float, start: float, hold: float, lift: float, finish: float) -> float:
	return DialMotion.ease_arc((t - start) / (hold - start)) * (1.0 - DialMotion.ease_arc((t - lift) / (finish - lift)))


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


## Deterministic damped recoil on the camera mount. Zero displacement
## on contact leaves one sharp, square-on exposure of all nine stops.
## The first peak spans both a 30 Hz and a 60 Hz shutter.
static func hammer(t: float) -> Vector3:
	if t <= 0.0 or t >= 0.18:
		return Vector3.ZERO
	var envelope := exp(-14.1 * t) * (1.0 - smoothstep(0.096, 0.18, t))
	return Vector3(0.042 * sin(73.6 * t), 0.088 * sin(46.7 * t), 0.057 * sin(88.0 * t)) * envelope


## Track the midpoint of the two clasp tips as the rails turn. Release
## the frame back to the axle before contact so the eclipse, radial cut
## and pressure front share an optical centre at every aspect ratio.
func frame(rig: Instrument, core: Vector2, unit: float) -> void:
	var motion := rig.motion
	var old := framing
	var t := motion.cue
	var origin := size * HALF + core * unit
	var span := minf(size.x, size.y) / unit
	var weight := motion.shot_weight
	var survey := weight * focus_pull(t, -1.193, -0.805, -0.661, -0.481)
	var seam := weight * focus_pull(t, -0.469, -0.284, -0.211, -0.052)
	var impact := weight * focus_pull(t, -0.258, -0.027, 0.035, 0.254)
	var wheel := weight * focus_pull(t, -1.216, -0.79, 2.87, 3.54)
	var kick := motion.release * (1.0 - smoothstep(0.17, 0.47, t))
	var punch := 0.33 * impact + 0.37 * motion.surge - 0.258 * motion.compression
	punch += 0.071 * motion.dolly + 0.19 * motion.jolt * motion.jolt + 0.132 * kick * kick
	var beat := 0.0 if motion.opening else motion.shot_age
	var close := weight * focus_pull(beat, DialMotion.MATE - 0.657, DialMotion.MATE + 0.037, DialMotion.SEAL + 0.019, DialMotion.SEAL + 0.341)
	var follow := weight * focus_pull(beat, DialMotion.MATE - 0.782, DialMotion.MATE - 0.202, DialMotion.SEAL + 0.081, DialMotion.SEAL + 0.334)
	zoom = 1.0 + (span / 10.70 - 1.0) * wheel + 0.55 * seam + 2.307 * survey * span / 10.9 + punch
	var iris := weight * focus_pull(beat, DialMotion.SEAL + 0.038, DialMotion.SEAL + 0.291, DialMotion.WIND_UP + 0.122, DialMotion.SETTLED)
	var slap := hammer(motion.lock_age) * motion.force
	var elapsed := maxf(beat - DialMotion.SEAL, 0.0)
	var click := weight * sin(67.0 * elapsed) * exp(-25.0 * elapsed) * close
	# Hold the focal length through the throw. A simultaneous zoom in
	# subtracts from the apparent travel of all nine rams.
	var cock := DialMotion.ease_arc((beat - DialMotion.SEAL - 0.283) / (DialMotion.TRIP - DialMotion.SEAL - 0.283))
	zoom += (4.73 * close + (1.427 - 0.18 * cock) * iris + 0.267 * click) * span / 10.9
	zoom *= 1.0 + 2.137 * slap.y + 0.197 * motion.burst
	var focus := origin
	if survey > 0.0:
		var drift := lerpf(-0.61, 0.65, smoothstep(-0.936, -0.555, t))
		var train := rig.machine.drive_points[4] + Vector3(drift * motion.polarity, -0.47, 0.0)
		focus = origin.lerp(rig.project(train), survey)
	if seam > 0.0 or follow > 0.0:
		var jaws := rig.machine.leaves
		var left := rig.project(jaws[0].origin)
		var right := rig.project(jaws[1].origin)
		var midpoint := 0.5 * (left + right)
		# In a portrait window the approaching locks can fill the width
		# before they meet. Ease into the limit to avoid a change of speed.
		if close > 0.0:
			var reach := 0.5 * left.distance_to(right) + 1.62 * rig.scale_unit
			var limit := size.x * 0.476 / reach
			var blend := maxf(0.0, 0.47 - absf(zoom - limit))
			zoom = minf(zoom, limit) - blend * blend / 1.88
		focus = focus.lerp(midpoint, lerpf(0.69 * seam, 1.0, follow))
	var pan := (focus / size - HALF) * zoom * maxf(wheel, survey)
	pan += Vector2(0.032 * motion.polarity, 0.019) * motion.jolt
	pan += Vector2(-0.009, 0.019) * click
	pan += Vector2(slap.x * motion.polarity, -slap.y) * minf(size.x, size.y) / size
	var lean := -0.067 * seam + 0.038 * (impact - motion.axial) - 0.063 * kick
	lean += 0.119 * survey - 0.038 * close + 0.014 * click
	lean += 0.062 * motion.surge - 0.029 * motion.compression * (1.0 - motion.axial) - 0.114 * motion.jolt
	lean = (lean + slap.z) * motion.polarity
	framing = compose(zoom, lean, pan)
	apply_view(stage, framing)
	var parallax := 0.56 - 0.21 * seam - 0.19 * motion.surge - 0.33 * survey - 0.36 * close
	apply_view(horizon, compose(1.0 + (zoom - 1.0) * parallax, lean * parallax, pan * parallax))
	glass.set_shader_parameter("focus", (framing * focus) / size)
	glass.set_shader_parameter("center", (framing * origin) / size)
	glass.set_shader_parameter("aperture", 0.62 * seam + 0.63 * close + 0.781 * survey + 0.35 * iris)
	glass.set_shader_parameter("impact", Vector3(impact, motion.flash, kick))
	glass.set_shader_parameter("pressure", Vector2(motion.compression, motion.surge))
	glass.set_shader_parameter("arrest_cue", motion.impact())
	var ring := 0.0
	if motion.lock_age >= 0.0 and motion.lock_age < 0.197 and motion.force > 0.0:
		var point := rig.project(rig.machine.bolt_points[4])
		ring = origin.distance_to(point) * zoom / minf(size.x, size.y)
	glass.set_shader_parameter("contact_radius", ring)
	glass.set_shader_parameter("wavefront", Vector4(motion.front, motion.force, motion.polarity, motion.dolly))
	glass.set_shader_parameter("aspect", size / minf(size.x, size.y))
	var inv := framing.affine_inverse()
	if close > 0.0 or survey > 0.0 or iris > 0.0:
		rig.detail(size, inv, unit)
	var hub := (framing * origin - size * HALF) / minf(size.x, size.y)
	pane.expose(motion, hub)
	glass.set_shader_parameter("broken", pane.weight)
	glass.set_shader_parameter("flight", motion.shot_age - DialMotion.WAVE_START)
	var dt := motion.age - last_time
	var shutter := 0.0
	if last_time >= 0.0 and dt > 0.00001 and dt < 0.085 and not motion.opening:
		shutter = minf(1.0, Breakaway.SHUTTER_SECONDS / dt)
		# Shorten only the contact exposure. Keep the teeth and the
		# transverse jets distinct even through the strongest jolt.
		shutter *= 1.0 - 0.73 * focus_pull(motion.lock_age, -0.011, 0.0, 0.094, 0.172)
	var to_previous := Transform2D.IDENTITY.scaled(Vector2.ONE / size) * old * inv * Transform2D.IDENTITY.scaled(size)
	glass.set_shader_parameter("previous", matrix(to_previous))
	glass.set_shader_parameter("shutter", shutter)
	last_time = motion.age
	pass
