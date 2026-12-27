extends RefCounted

## The horizontal cut, the two celestial bodies and the compass share a
## short-side coordinate space. All trajectories can be evaluated at any time.
const Koi := preload("res://agent/views/visuals/tai_chi/TaiChiKoi.gd")
const Asterisms := preload("res://agent/views/visuals/tai_chi/TaiChiAsterisms.gd")
const SHADER := preload("res://agent/views/visuals/tai_chi/TaiChiGenesis.gdshader")
const ARRIVAL := 0.78
const STRIKE := 7.04
const BIRTH := 7.65
const STILL := BIRTH + TaiChiEvolutionFlow.SPIN_SECONDS
## The engraving reaches its final tick at 26.847 s.
const LOCK := 26.86
const END := 31.72

var layer: ColorRect
var material := ShaderMaterial.new()


func create(parent: Control) -> void:
	layer = ColorRect.new()
	layer.name = "Genesis"
	layer.z_index = -2
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.shader = SHADER
	material.set_shader_parameter("noise_tile", TaiChiElementBackground.grain_texture())
	var elements := PackedColorArray(TaiChiCarouselFlow.BACKGROUND_COLORS)
	var bearings := PackedColorArray()
	for index: int in TaiChiHexagramCatalog.COMPASS_ORDER:
		bearings.append(elements[index])
	material.set_shader_parameter("elements", elements)
	material.set_shader_parameter("bearings", bearings)
	material.set_shader_parameter("scroll_end", END)
	material.set_shader_parameter("drop_time", ARRIVAL)
	layer.material = material
	parent.add_child(layer)
	pass


## The sun dives into the lower, bright pearl. The moon crosses the
## opposite arc and eclipses the light at the center of the upper lobe.
static func luminary(view: Vector2, time: float, split: float, sun: bool) -> Vector2:
	var signum := -1.0 if sun else 1.0
	var side := minf(view.x, view.y)
	var center := view * 0.5
	var origin := center + Vector2.DOWN * minf(132.0, view.y * 0.17)
	var wide := smoothstep(0.75, 1.4, view.x / view.y)
	var x := minf(view.x * 0.38, 620.0) * lerpf(0.76, 0.61, wide)
	var gap := minf(105.0, view.y * 0.14) * 0.5
	var reach := gap + side * 0.105
	var path := smoothstep(0.0, 0.94, split)
	var start := origin.lerp(center, split) + signum * Vector2(x * path, reach * sqrt(path))
	var arc := smoothstep(4.47, 6.81, time)
	var target := center - Vector2.DOWN * (minf(42.0, view.y * 0.055) + signum * side * 0.1425)
	var tangent := Vector2(signum * side * 0.17, 0.0)
	return start.bezier_interpolate(start - Vector2.DOWN * signum * side * 0.17, target + tangent, target, arc)


static func drop_position(view: Vector2, time: float) -> Vector2:
	var u := clampf(time / ARRIVAL, 0.0, 1.0)
	var side := minf(view.x, view.y)
	var water := view.y * 0.5 + minf(132.0, view.y * 0.17)
	return Vector2(view.x * 0.5 + side * 0.205 * pow(1.0 - u, 2.8), lerpf(-0.042 * side, water, u * u))


## A single turn unspools the two pearls, then restores the original
## orientation before the two strokes are passed to their children.
static func jade_angle(time: float) -> float:
	return TaiChiEvolutionFlow.jade_angle(time - BIRTH)


func update(view: Vector2, time: float, horizon: float, origin: Vector2, radius: float, split: float,
		bend: float, wet: float, evolution: TaiChiEvolutionFlow, bagua: TaiChiBaguaFlow) -> void:
	if layer == null:
		return
	var side := minf(view.x, view.y)
	layer.visible = time > 0.0 and time < END and side >= 180.0
	if not layer.visible:
		return
	var center := view * 0.5
	var sun := (luminary(view, time, split, true) - center) / side
	var moon := (luminary(view, time, split, false) - center) / side
	if evolution.active and evolution.row_progress(1) < 1.0:
		sun = (evolution.sky_position(view, 0) - center) / side
		moon = (evolution.sky_position(view, 1) - center) / side
		material.set_shader_parameter("descent", Vector2(evolution.descent(0), evolution.descent(1)))
	else:
		material.set_shader_parameter("descent", Vector2.ONE)
	var water := minf(132.0, view.y * 0.17) / side
	var gap := minf(105.0, view.y * 0.14) * 0.5 / side
	var length := minf(view.x * 0.38, 620.0) / side
	var tilt := jade_angle(time)
	material.set_shader_parameter("view", view)
	material.set_shader_parameter("t", time)
	var dark := ThemeColor.is_dark_theme()
	material.set_shader_parameter("night", 1.0 if dark else 0.0)
	if time > 13.7 and time < 20.5:
		material.set_shader_parameter("auras", Asterisms.aura(view, evolution.elapsed))
	if time > 13.7 and time < 23.72:
		material.set_shader_parameter("heralds", PackedColorArray(Asterisms.TINTS if dark else Asterisms.INKS))
	if time > 10.43 and time < 23.21:
		# Rings stay where they were born, even after a slow frame or a seek.
		var wakes := PackedVector4Array()
		var beats := time * 1.86
		for wave in 3:
			var heads := Koi.swim(view, (floorf(beats) - wave) / 1.86, 0.0)
			wakes.append((heads - Vector4(center.x, center.y, center.x, center.y)) / side)
		material.set_shader_parameter("wakes", wakes)
		material.set_shader_parameter("wake_phase", fposmod(beats, 1.0))
	material.set_shader_parameter("jade", Vector4((origin.x - center.x) / side, (origin.y - center.y) / side, radius / side, tilt))
	material.set_shader_parameter("plunge", (drop_position(view, time) - center) / side)
	material.set_shader_parameter("lights", Vector4(sun.x, sun.y, moon.x, moon.y))
	var caption := TaiChiDualityFlow.title_offset(view, gap * 2.0 * side) / side
	material.set_shader_parameter("caption_y", caption)
	material.set_shader_parameter("strokes", Vector4(water, gap, length, split))
	material.set_shader_parameter("horizon", (horizon - 0.5) * view.y / side)
	material.set_shader_parameter("shaping", Vector4(bend, wet, bagua.taiji_progress(), bagua.frame_progress()))
	material.set_shader_parameter("impact", Vector2(time - STRIKE, time - LOCK))
	var arch := evolution.content_area(view).size.x * 0.5 / side
	var height := (origin.y - evolution.row_y(view, 3)) / side
	var verse := (origin.y - center.y + radius + maxf(17.0, view.y * 0.046)) / side
	material.set_shader_parameter("lettering", evolution.verse_opacity() * bagua.hierarchy_opacity())
	material.set_shader_parameter("tree", Vector3(arch, height, verse))
	material.set_shader_parameter("growth", Vector4(evolution.row_progress(0), evolution.row_progress(1),
		evolution.row_progress(2), evolution.row_progress(3)))
	pass


## Particles flare away from the jade rim. The retaining bands unthread
## in opposite directions, dimming over the departing caption.
static func draw_corona(canvas: Control, center: Vector2, radius: float, time: float) -> void:
	var age := time - STRIKE
	if age <= -1.63 or age >= 4.1:
		return
	var side := minf(canvas.size.x, canvas.size.y)
	var turn := jade_angle(time)
	var gold := TaiChiGlowDrawing.gold()
	var pale := TaiChiGlowDrawing.rice_paper()
	var alpha := smoothstep(-1.63, -0.46, age) * (1.0 - smoothstep(2.23, 4.09, age))
	var gap := lerpf(0.037, 0.014, smoothstep(1.32, 3.6, age))
	var range_r := radius + side * gap
	for tier in 2:
		var flip := -1.0 if tier == 0 else 1.0
		var head := turn * flip + age * 0.54 * flip + tier * PI
		var r := range_r + tier * side * 0.013
		var ink := gold if tier == 0 else pale
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for sample in 125:
			var u := sample / 124.0
			var angle := head - flip * u * TAU * 0.97
			var axis := Vector2.from_angle(angle)
			var pos := center + axis * r
			var density := 0.35 + 0.65 * (1.0 - u)
			var under_text := smoothstep(0.23, 0.35, (pos.y - center.y) / side)
			points.append(pos)
			colors.append(Color(ink, alpha * density * (1.0 - under_text * 0.90)))
			if sample % 3 == 0 and sample < 100:
				TaiChiGlowDrawing.draw_bead(canvas, pos, maxf(0.88, 0.00185 * side), Color(ink, alpha * density * (1.0 - under_text)))
		canvas.draw_polyline_colors(points, colors, 1.0, true)
		TaiChiGlowDrawing.draw_star(canvas, points[0], maxf(1.3, 0.0032 * side), alpha)
	if age < -0.66 or age >= 1.61:
		return
	var shock := smoothstep(-0.65, 0.0, age) * (1.0 - smoothstep(0.45, 1.57, age))
	for i in 136:
		var id := i * 3.88322
		var ray := Vector2.from_angle(id + 0.14 * sin(id * 8.29))
		var speed := 0.19 + 0.71 * pow(sin(21.4 * i), 2.0)
		var reach := side * (0.029 + 0.025 * sin(14.78 * i) + speed * maxf(0.0, age))
		var point := center + ray * (radius + reach)
		var glint := shock * (1.0 - 0.87 * smoothstep(0.19, 0.30, ray.y))
		var tint := gold.lerp(pale, 0.5 + 0.5 * sin(id * 9.15))
		var tail := side * speed * (0.001 + 0.044 * smoothstep(-0.14, 0.028, age))
		canvas.draw_line(point - ray * minf(reach, tail), point, Color(tint, glint * 0.79), maxf(0.95, 0.00145 * side), true)
		if i % 11 == 0:
			TaiChiGlowDrawing.draw_star(canvas, point, maxf(1.0, side * 0.0034), glint)
	pass
