extends Node2D

## All ink is drawn into a transparent sheet before compositing over the chat.
## Only the moving compass and nib redraw each frame. The wings are retained.
const Curves := preload("GenesisCurves.gd")
const Silk := preload("GenesisSilk.gd")
const Archive := preload("GenesisArchive.gd")
const RIBBON := preload("Filigree.gdshader")
const ORBIT := preload("Orbit.gdshader")
const TRACERS := preload("Tracers.gdshader")
const COMPASS := preload("Compass.gdshader")
const BLOOM := preload("Bloom.gdshader")
const COMPOSITE := preload("Composite.gdshader")
const STRANDS := 28
const SEGMENTS := 864
const K := GeometricGenesis.GeometryKind
# The continuous jade and gold of the instruments tie together changing inks.
const DYES: Array[Color] = [
	Color("1cffe9"), Color("afa0ff"), Color("ff417d"), Color("2bc7ff"),
	Color("c750ff"), Color("ffbe4a"), Color("57ff9e"),
]
const SHADOWS: Array[Color] = [
	Color("783aff"), Color("3b1bcc"), Color("8f12be"), Color("0b45cf"),
	Color("3723d4"), Color("c81753"), Color("053199"),
]
const GLAZES: Array[Color] = [
	Color("134fff"), Color("158cf8"), Color("ff6d53"), Color("1b7aff"),
	Color("dc347e"), Color("ff6726"), Color("0de784"),
]

var effect: GeometricGenesis
var stage := SubViewport.new()
var sheet := TextureRect.new()
var archive := Archive.new()
var silk := Silk.new()
var echoes: Dictionary[Vector3i, Array] = {}
var compass := ColorRect.new()
var orbit_back := ColorRect.new()
var orbit_front := ColorRect.new()
var bloom := ColorRect.new()
var ribbon: MultiMeshInstance2D
var transfer: MultiMeshInstance2D
var dust: MultiMeshInstance2D
var live_dust: ShaderMaterial
var old_dust: ShaderMaterial
var paints: Array[ShaderMaterial] = []
var center := Vector2.ZERO
var radius := 0.0
var px := 1.0
var trace_from := Vector2.ZERO
var trace_to := Vector2.ZERO
var wave_radius := 0.0
var lens := 0.0
var finish_color: Color
var blue: Color
var jade: Color
var gold: Color
var ice: Color
var glow := GradientTexture2D.new()


func setup(owner_effect: GeometricGenesis) -> void:
	effect = owner_effect
	stage.transparent_bg = true
	stage.disable_3d = true
	stage.handle_input_locally = false
	stage.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	effect.add_child(stage)
	archive.setup(effect, stage)
	silk.setup(stage, paint(Silk.SILK), paint(Silk.SILK))
	stage.add_child(self)

	compass.material = paint(COMPASS)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	compass.show_behind_parent = true
	add_child(compass)
	for arc: ColorRect in [orbit_back, orbit_front]:
		arc.material = paint(ORBIT)
		arc.show_behind_parent = true
		arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(orbit_front.material as ShaderMaterial).set_shader_parameter("foreground", true)
	add_child(orbit_back)
	add_child(archive)
	var strip := strip_mesh()
	ribbon = instances(strip, STRANDS, RIBBON)
	transfer = instances(strip, STRANDS, RIBBON)
	add_child(silk)
	add_child(orbit_front)
	dust = instances(QuadMesh.new(), 2200, TRACERS)
	live_dust = dust.material as ShaderMaterial
	old_dust = paint(TRACERS)

	bloom.material = ShaderMaterial.new()
	(bloom.material as ShaderMaterial).shader = BLOOM
	bloom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bloom)

	sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sheet.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sheet.texture = stage.get_texture()
	sheet.material = ShaderMaterial.new()
	(sheet.material as ShaderMaterial).shader = COMPOSITE
	effect.add_child(sheet)
	glow.width = 128
	glow.height = 128
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2.ONE * 0.5
	glow.fill_to = Vector2(1.0, 0.5)
	glow.gradient = Gradient.new()
	glow.gradient.offsets = PackedFloat32Array([0.0, 0.14, 0.38, 0.72, 1.0])
	glow.gradient.colors = PackedColorArray([
		Color.WHITE, Color(Color.WHITE, 0.76), Color(Color.WHITE, 0.32),
		Color(Color.WHITE, 0.05), Color(Color.WHITE, 0.0),
	])
	sync_palette()
	reset()
	pass


func reset() -> void:
	sheet.visible = false
	silk.reset()
	ribbon.visible = false
	dust.visible = false
	transfer.visible = false
	refresh_ink()
	archive.release()
	pass


func release_surfaces() -> void:
	sheet.visible = false
	stage.size = Vector2i(2, 2)
	silk.reset()
	archive.release()
	pass


func paint(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	paints.append(mat)
	return mat


func instances(mesh: Mesh, count: int, shader: Shader) -> MultiMeshInstance2D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = mesh
	batch.instance_count = count
	for i in count:
		batch.set_instance_transform_2d(i, Transform2D.IDENTITY)
	var layer := MultiMeshInstance2D.new()
	layer.show_behind_parent = true
	layer.multimesh = batch
	layer.material = paint(shader)
	if shader == RIBBON:
		(layer.material as ShaderMaterial).set_shader_parameter("strands", float(count))
	add_child(layer)
	return layer


## One parametric strip, instanced once for every pen width offset. The vertex
## shader evaluates the rotating wheels and expands the strip in screen space.
static func strip_mesh() -> ArrayMesh:
	var coords := PackedVector2Array()
	var indices := PackedInt32Array()
	for step in SEGMENTS + 1:
		var t := float(step) / SEGMENTS
		coords.append(Vector2(t, -1.0))
		coords.append(Vector2(t, 1.0))
		if step > 0:
			var i := step * 2
			indices.append_array(PackedInt32Array([i - 2, i - 1, i, i, i - 1, i + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = coords
	arrays[Mesh.ARRAY_TEX_UV] = coords
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func fit_board() -> void:
	var bounds := effect.board_size
	center = bounds * 0.5
	radius = effect.compass_radius
	# Below the usual window size, broad haloes and overlapping points can
	# wash out the entire dial. Scale the pen and its reflections together.
	var stroke_scale := lerpf(0.18, 1.0, smoothstep(0.0, 164.0, radius))
	px = clampf(radius / 350.0, 0.78, 1.72) * stroke_scale
	# Bound the offscreen target on high-DPI desktops, with a little extra
	# sampling on small windows where many lines meet in the same pixel.
	var sampling := 2.0 if radius < 224.0 else 1.0
	sampling = minf(sampling, minf(4096.0 / maxf(bounds.x, bounds.y), sqrt(3840.0 * 2160.0 / bounds.x / bounds.y)))
	stage.size = Vector2i((bounds * sampling).round()).maxi(2)
	stage.canvas_transform = Transform2D.IDENTITY.scaled(Vector2(stage.size) / bounds)
	sheet.size = bounds
	sheet.visible = true
	compass.size = bounds
	bloom.size = bounds
	silk.fit(radius)
	for arc: ColorRect in [orbit_back, orbit_front]:
		arc.size = Vector2(2.56, 2.06) * radius
		arc.position = center - arc.size * 0.5
	ribbon.position = center
	dust.position = center
	for mat in paints:
		mat.set_shader_parameter("radius", radius)
		mat.set_shader_parameter("stroke_scale", stroke_scale)
	(compass.material as ShaderMaterial).set_shader_parameter("span", bounds)
	trace_from = Vector2.ONE * radius * 1.048
	if bounds.y > bounds.x:
		trace_from.y = effect.caption_area.end.y - center.y + 6.0 * px
	trace_to = trace_from
	reserve_wings()
	archive.fit()
	pass


func sync_palette() -> void:
	var night := ThemeColor.is_dark_theme()
	bloom.visible = night
	silk.sync_palette(night)
	var accent := ThemeColor.accent_theme_color()
	jade = VisualColor.appearance_color(accent).lerp(Color("24ffee") if night else Color("006887"), 0.52)
	blue = VisualColor.appearance_color(Color("65abff"))
	gold = VisualColor.appearance_color(Color("ffcc7e"), 0.0, 1.0, 1.40)
	ice = Color("d6fbff") if night else Color("10385a")
	for mat in paints:
		mat.set_shader_parameter("night", night)
		mat.set_shader_parameter("accent", jade)
		mat.set_shader_parameter("metal", gold)
	(sheet.material as ShaderMaterial).set_shader_parameter("night", night)
	refresh_ink()
	if sheet.visible:
		archive.refresh(true)
	pass


func dye_for(seal: GeometricGenesis.GeometrySeal) -> Color:
	var palette := (seal.turn - 1) % DYES.size()
	var dye := VisualColor.appearance_color(DYES[palette], 0.0, 1.0, 1.4)
	return dye.lerp(jade, 0.32 if palette == 0 else 0.07)


func set_ink(mat: ShaderMaterial, seal: GeometricGenesis.GeometrySeal) -> void:
	var palette := (seal.turn - 1) % DYES.size()
	mat.set_shader_parameter("form", seal.form)
	mat.set_shader_parameter("lobes", Curves.LOBES[int(seal.form.z)])
	mat.set_shader_parameter("dye", dye_for(seal))
	mat.set_shader_parameter("shadow", VisualColor.appearance_color(SHADOWS[palette]))
	mat.set_shader_parameter("glaze", VisualColor.appearance_color(GLAZES[palette]))
	pass


func refresh_ink() -> void:
	var next := effect.focus
	if next == null:
		# The coordinate plane can open before the first turn arrives.
		next = GeometricGenesis.make_seal(1, 0)
	var last := effect.outgoing if effect.outgoing != null else next
	set_ink(silk.current, next)
	set_ink(live_dust, next)
	set_ink(ribbon.material as ShaderMaterial, next)
	set_ink(silk.previous, last)
	set_ink(old_dust, last)
	set_ink(transfer.material as ShaderMaterial, last)
	for layer: ColorRect in [compass, orbit_back, orbit_front]:
		var mat := layer.material as ShaderMaterial
		set_ink(mat, next)
		mat.set_shader_parameter("last_dye", silk.previous.get_shader_parameter("dye"))
		if layer == compass:
			mat.set_shader_parameter("last_shadow", silk.previous.get_shader_parameter("shadow"))
			mat.set_shader_parameter("last_form", last.form)
	pass


func change_form() -> void:
	reserve_wings()
	refresh_ink()
	archive.refresh()
	pass


## Shorten each projected wave as proofs occupy its ruler. Compute the two
## end stops once per turn, then ease the trace out of the path of the stamp.
func reserve_wings() -> void:
	if effect.board_size == Vector2.ZERO:
		return
	trace_from = trace_to
	var portrait := effect.board_size.y > effect.board_size.x
	for seal in effect.seals:
		if not effect.in_history(seal):
			continue
		var slot := seal.index
		var point := effect.positions[slot] - center
		var along := point.y if portrait else point.x
		var across := point.x if portrait else point.y
		if absf(across) > effect.radii[slot]:
			continue
		var side := 1 if along > 0.0 else 0
		var stop := absf(along) + effect.radii[slot] * 1.32
		if portrait and effect.formula_layout[slot].has_area():
			stop += effect.formula_layout[slot].size.y
		trace_to[side] = maxf(trace_to[side], stop)
	pass


func advance() -> void:
	var focus := effect.focus
	var growth := focus.growth if focus != null else 0.0
	# Multiple sessions may emit turns before the compass opens.
	var developed := smoothstep(0.54, 0.98, effect.coordinate_reveal)
	archive.modulate = Color(developed, developed, developed, developed)
	ribbon.visible = growth > 0.0
	transfer.visible = effect.outgoing != null
	dust.visible = growth > 0.0 or transfer.visible or effect.coordinate_reveal < 1.0
	live_dust.set_shader_parameter("reveal", effect.coordinate_reveal)
	old_dust.set_shader_parameter("reveal", effect.coordinate_reveal)
	lens = smoothstep(0.0, 1.0, effect.inspection)
	finish_color = Colors.error if effect.ended_with_error else gold
	# Hit the rim at the same moment in wide and portrait windows.
	var reach := minf(center.length() * 1.06, 3.75 * radius)
	var elapsed := effect.completion
	wave_radius = radius * smoothstep(0.12, 0.475, elapsed)
	wave_radius += (reach - radius) * smoothstep(0.39, 1.0, elapsed)
	var energy := Vector4(growth, effect.response.x, effect.response.y, effect.response.z)
	for mat in paints:
		mat.set_shader_parameter("seconds", effect.elapsed)
		mat.set_shader_parameter("motion", effect.motion)
		mat.set_shader_parameter("activity", energy)
		mat.set_shader_parameter("tilt", effect.tilt)
		mat.set_shader_parameter("inspection", lens)
		mat.set_shader_parameter("finish", effect.completion)
		mat.set_shader_parameter("wave_radius", wave_radius)
		mat.set_shader_parameter("finish_color", finish_color)
	var dial := compass.material as ShaderMaterial
	dial.set_shader_parameter("reveal", effect.coordinate_reveal)
	dial.set_shader_parameter("failed", effect.ended_with_error)
	(ribbon.material as ShaderMaterial).set_shader_parameter("failed", effect.ended_with_error)
	for arc: ColorRect in [orbit_back, orbit_front]:
		(arc.material as ShaderMaterial).set_shader_parameter("reveal", effect.coordinate_reveal)
	dial.set_shader_parameter("detail", focus.complexity * 0.25 if focus != null else 0.0)
	dial.set_shader_parameter("stops", trace_from.lerp(trace_to, smoothstep(0.16, 0.66, growth)))
	var old_radius := radius
	if transfer.visible:
		if growth > 0.54:
			archive.queue_redraw()
		var slot := effect.outgoing.index
		var arrival := smoothstep(0.10, GeometricGenesis.LANDING, growth)
		transfer.position = transfer_point(slot, arrival)
		var previous := transfer.material as ShaderMaterial
		energy.x = effect.outgoing.growth
		previous.set_shader_parameter("activity", energy)
		silk.previous.set_shader_parameter("activity", energy)
		old_radius = lerpf(radius, effect.radii[slot], smoothstep(0.0, 0.57, growth))
		previous.set_shader_parameter("radius", old_radius)
		previous.set_shader_parameter("release", smoothstep(0.03, 0.49, growth))
		previous.set_shader_parameter("opacity", 1.0 - smoothstep(0.18, GeometricGenesis.LANDING, growth))
	if transfer.visible and growth < Silk.HANDOFF:
		dust.material = old_dust
		dust.position = transfer.position
		old_dust.set_shader_parameter("radius", old_radius)
		old_dust.set_shader_parameter("activity", energy)
		var remaining := 1.0 - smoothstep(0.0, Silk.HANDOFF, growth)
		old_dust.set_shader_parameter("opacity", remaining)
		illuminate_hand(silk.previous, effect.outgoing, remaining)
	else:
		dust.material = live_dust
		dust.position = center
		live_dust.set_shader_parameter("opacity", smoothstep(Silk.HANDOFF, 0.55, growth) if transfer.visible else 1.0)
	if focus != null:
		illuminate_hand(silk.current, focus, 1.0)
	silk.advance(center, radius, growth, lens, effect.completion, transfer, old_radius)
	queue_redraw()
	pass


## The most recent moving pen lights the silk directly under its hand.
func illuminate_hand(painting: ShaderMaterial, seal: GeometricGenesis.GeometrySeal, opacity: float) -> void:
	for i in range(seal.motifs.size() - 1, -1, -1):
		var motif := seal.motifs[i]
		if motif.intensity() <= 0.0:
			continue
		var progress := motif.extension(seal.growth)
		var ray := Vector2.from_angle(motif.angle_at(progress))
		var beam := Vector4(ray.x, ray.y, lerpf(0.175, 1.048, progress), motif.intensity() * opacity)
		painting.set_shader_parameter("hand", beam)
		painting.set_shader_parameter("lamp", tool_color(motif.state))
		return
	painting.set_shader_parameter("hand", Vector4.ZERO)
	pass


func transfer_point(slot: int, t: float) -> Vector2:
	var to := effect.positions[slot] - center
	return center + to * t + to.normalized().orthogonal() * radius * 0.38 * sin(PI * t)


func impression(canvas: Node2D, seal: GeometricGenesis.GeometrySeal, pos: Vector2) -> void:
	var slot := seal.index
	var r := effect.radii[slot]
	if r < maxf(9.0, 8.5 * px):
		var dot_color := jade
		for motif in seal.motifs:
			if motif.state == GeometricGenesis.ToolState.FAILED:
				dot_color = Colors.error
		canvas.draw_arc(pos, r, 0.0, TAU, 24, Color(blue, 0.64), px, true)
		diamond(canvas, pos, r * 0.54, Color(dot_color, 0.76))
		return
	var large := r > 25.0
	var alpha := 0.42 + 0.43 * smoothstep(0.028, 0.13, r / radius)
	var angle := seal.form.w
	var dye := dye_for(seal)
	var tint := dye.lerp(ice, 0.28)
	halo(canvas, pos, r * 1.56, Color(dye, alpha * 0.16))
	# Echo the same pair of wheels in miniature, behind the compass proof.
	if large:
		var id := Vector3i(int(seal.form.x), int(seal.form.y), int(seal.form.z))
		if not echoes.has(id):
			echoes[id] = Curves.winding_paths(seal.form)
		canvas.draw_set_transform(pos, angle, Vector2.ONE*r)
		var strand := 0
		for points: PackedVector2Array in echoes[id]:
			var silk := dye.lerp(blue, float(strand)/5.0)
			var weight := 0.21 if strand == 0 or strand == 4 else 0.125
			canvas.draw_polyline(points, Color(silk, alpha * weight), 0.83*px/r, true)
			strand += 1
		canvas.draw_set_transform(Vector2.ZERO)
		var rim := r*1.09
		for i in 24:
			var ray := Vector2.from_angle(TAU*i/24.0 + angle)
			var bright := i % 6 == 0
			var ink := Color(gold if bright else tint, alpha * (0.78 if bright else 0.41))
			canvas.draw_line(pos + ray * (rim - (4.3 if bright else 2.1)*px), pos + ray*rim, ink, px*0.84, true)
	canvas.draw_arc(pos, r * 1.16, 0.0, TAU, 80, Color(dye, alpha * 0.58), 0.86 * px, true)
	for i in 2:
		var start := angle + PI * i
		canvas.draw_arc(pos, r * 1.09, start, start + 0.89, 16, Color(gold, alpha * 0.76), 1.0 * px, true)
		diamond(canvas, pos + Vector2.from_angle(start)*r*1.09, 1.9 * px, Color(gold, alpha * 0.80))
	draw_proof(canvas, seal, pos, r * (0.75 if large else 0.88), alpha)
	for motif in seal.motifs:
		var mark := pos + Vector2.from_angle(motif.bearing) * r * 1.16
		var failed := motif.state == GeometricGenesis.ToolState.FAILED
		var pin_color := tool_color(motif.state)
		var size := minf((3.8 if failed else 2.8) * px, 0.21 * r)
		halo(canvas, mark, size * 3.2, Color(pin_color, 0.42))
		diamond(canvas, mark, size, Color(pin_color, 0.91), motif.state != GeometricGenesis.ToolState.SUCCESS)
	var rect := effect.formula_layout[slot]
	var font_size := mini(Typography.label_small, floori(rect.size.y / 1.54))
	if font_size < mini(Typography.LABEL_SMALL, Typography.label_small):
		return
	var formula := GeometricGenesis.geometry_formula(seal.geometry_kind, seal.sides)
	var font := Fonts.code()
	if font.get_string_size(formula, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= rect.size.x:
		var base := pos - effect.positions[slot] + rect.position + Vector2.DOWN * (rect.size.y*0.5 + font_size * 0.33)
		canvas.draw_string(font, base.round(), formula, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x,
			font_size, Color(ice, 0.76 * alpha))
	pass


func draw_proof(canvas: Node2D, seal: GeometricGenesis.GeometrySeal, pos: Vector2, r: float, alpha: float) -> void:
	if r < 1.0 or alpha <= 0.0:
		return
	var points := PackedVector2Array()
	var weight := (1.14 if r > 32.0 else 1.02) * px / r
	var hue := dye_for(seal).lerp(jade, 0.34)
	canvas.draw_set_transform(pos, 0.0, Vector2.ONE * r)
	for i in seal.paths.size():
		var color := hue.lerp(ice, 0.55) if i == 0 else hue.lerp(blue, 0.43 * float(i) / seal.paths.size())
		var strength := 0.19 if seal.geometry_kind == K.WEAVE and i > 0 else 1.0
		canvas.draw_polyline(seal.paths[i], Color(color, alpha * strength), weight, true)
	canvas.draw_set_transform(Vector2.ZERO)
	if seal.geometry_kind == K.ELLIPSE:
		var foci := Vector2.RIGHT * r * sqrt(1.0 - 0.61*0.61)
		points = PackedVector2Array([pos + foci, pos - foci])
		canvas.draw_dashed_line(points[0], points[1], Color(blue, 0.67*alpha), px, px*3.5)
	elif seal.geometry_kind == K.PARABOLA:
		var focal_length := 0.74*0.74*r / (4.0*1.26)
		points.append(pos - Vector2.DOWN * (0.62*r - focal_length))
		var directrix := pos - Vector2.DOWN * (0.62*r + focal_length)
		var delta := Vector2.RIGHT * 0.61*r
		canvas.draw_dashed_line(directrix - delta, directrix + delta, Color(blue, 0.67*alpha), px, px*3.5)
	elif seal.geometry_kind <= K.WEAVE:
		points = VisualEffect.polygon_points(pos, r, seal.sides, -PI*0.5)
	else:
		points.append(pos + seal.paths[0][-1] * r)
	for point in points:
		canvas.draw_circle(point, 1.66*px, Color(gold, alpha), true, -1, true)
	if canvas == self and r > 15.0:
		trace_proof(seal, pos, r, alpha)
	pass


## Trace the same construction in the live aperture and the enlarged proof.
## Open curves reverse at the endpoints without adding a closing chord.
func trace_proof(seal: GeometricGenesis.GeometrySeal, pos: Vector2, r: float, alpha: float) -> void:
	var kind := seal.geometry_kind
	var lap := effect.motion * 0.23
	if kind == K.LISSAJOUS or kind == K.ROSE:
		lap *= 0.48
	var index := 0
	if kind in [K.ROSETTE, K.STAR, K.NESTED]:
		lap *= 1.55
		index = floori(lap) % seal.paths.size()
		alpha *= smoothstep(0.0, 0.10, absf(lap - roundf(lap)))
	var path := seal.paths[index]
	var open := kind == K.PARABOLA or kind == K.SPIRAL
	var tail := PackedVector2Array()
	var shades := PackedColorArray()
	for i in 17:
		var f := float(i) / 16.0
		var time := lap - (1.0 - f)*clampf(11.0 / path.size(), 0.021, 0.093)
		var fraction := pingpong(time, 1.0) if open else fposmod(time, 1.0)
		var step := fraction * (path.size() - 1)
		var segment := mini(floori(step), path.size() - 2)
		var point := path[segment].lerp(path[segment + 1], step-segment)
		tail.append(pos + r*point)
		shades.append(Color(gold.lerp(ice, f*f), alpha*f))
	draw_polyline_colors(tail, shades, 1.6*px, true)
	var tip := tail[-1]
	halo(self, tip, 10.8*px, Color(gold, alpha*0.52))
	draw_circle(tip, 1.76*px, Color(ice, alpha), true, -1, true)
	pass


func _draw() -> void:
	if radius <= 0.0:
		return
	var focus := effect.focus
	draw_axes()
	if focus != null:
		draw_dividers(focus, 1.0)
		var growth := smoothstep(0.20, 0.67, focus.growth)
		var live := growth * (1.0 - smoothstep(0.0, 0.52, lens))
		var seal := smoothstep(0.41, 0.86, effect.completion)
		draw_proof(self, focus, center, radius * (0.123 + 0.145 * seal), live)
		draw_caption(focus, live)
		if lens > 0.0 and effect.inspected != null:
			draw_inspection(effect.inspected)
		for motif in focus.motifs:
			if focus.growth > 0.02:
				draw_tool(motif, focus.growth)
	if effect.outgoing != null:
		var last := effect.outgoing
		var remaining := 1.0 - smoothstep(0.0, Silk.HANDOFF, focus.growth)
		if remaining > 0.0:
			draw_dividers(last, remaining)
			var alpha := remaining * smoothstep(0.20, 0.67, last.growth) * (1.0 - lens)
			draw_proof(self, last, center, radius * 0.123, alpha)
			draw_caption(last, alpha)
			for motif in last.motifs:
				draw_tool(motif, last.growth, remaining)
		draw_transfer(last.index, smoothstep(0.10, GeometricGenesis.LANDING, focus.growth))
	if effect.completing:
		draw_finish()
	pass


func draw_inspection(seal: GeometricGenesis.GeometrySeal) -> void:
	var pos := effect.positions[seal.index]
	var r := effect.radii[seal.index]
	var ray := (pos - center).normalized()
	var pin := center + ray * radius * 1.048
	var source := pos - ray * 1.19 * r
	draw_arc(pos, r * 1.19, 0.0, TAU, 96, Color(gold, lens), px, true)
	halo(self, pos, 1.42 * r, Color(gold, 0.22 * lens))
	draw_line(source, pin, Color(gold, 0.42 * lens), px, true)
	star_at(source.lerp(pin, lens), 6.0 * px, Color(gold, lens))
	var amount := smoothstep(0.30, 1.0, lens)
	draw_proof(self, seal, center, radius * (0.123 + 0.145 * lens), amount)
	draw_caption(seal, amount)
	pass


func draw_transfer(slot: int, arrival: float) -> void:
	var light := sin(PI * arrival)
	if light <= 0.01:
		return
	var tail := PackedVector2Array()
	var shades := PackedColorArray()
	for i in 28:
		var t := float(i) / 27.0
		tail.append(transfer_point(slot, arrival * (0.48 + 0.52*t)))
		shades.append(Color(gold, light*t*t))
	draw_polyline_colors(tail, shades, 1.44 * px, true)
	star_at(tail[-1], 10.0 * px, Color(gold, light))
	var r := effect.radii[slot]
	var point := effect.positions[slot]
	var pulse := smoothstep(0.70, 0.91, arrival) * (1.0 - smoothstep(0.91, 1.0, arrival))
	if pulse > 0.0:
		halo(self, point, 1.8*r, Color(gold, 0.34*pulse))
		draw_arc(point, r * (0.65 + 0.6*arrival), 0.0, TAU, 72, Color(gold, pulse), px, true)
	pass


## The compass, threads, sparks and archived impressions share one moving wave front.
func draw_finish() -> void:
	var light := smoothstep(0.0, 0.10, effect.completion) * (1.0 - smoothstep(0.14, 0.42, effect.completion))
	if light > 0.0:
		halo(self, center, radius * 0.35, Color(finish_color, 0.31 * light))
		star_at(center, 13.0 * px, Color(ice, light))
	for seal in effect.seals:
		if not effect.in_history(seal) or seal == effect.outgoing:
			continue
		var point := effect.positions[seal.index]
		var r := effect.radii[seal.index]
		var distance := wave_radius - point.distance_to(center)
		var pulse := 1.0 - smoothstep(0.0, radius * 0.43, absf(distance))
		if pulse < 0.01:
			continue
		var color := Color(finish_color, pulse)
		halo(self, point, 1.85*r, Color(color, 0.36*pulse))
		draw_arc(point, r*1.16, 0.0, TAU, 64, color, px*1.23, true)
		star_at(point + (point - center).normalized() * 1.16*r, 5.2 * px, color)
	pass


func draw_caption(seal: GeometricGenesis.GeometrySeal, amount: float) -> void:
	var formula := GeometricGenesis.geometry_formula(seal.geometry_kind, seal.sides)
	var font_size := mini(Typography.title_small, floori(0.125 * radius))
	if font_size < Typography.LABEL_SMALL:
		return
	var width := Fonts.code().get_string_size(formula, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if width > radius * 1.55 or amount < 0.01:
		return
	var pos := effect.caption_area.get_center()
	var baseline := (pos + Vector2(-width * 0.5, font_size * 0.35)).round()
	draw_string(Fonts.code(), baseline, formula, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(ice, amount))
	for side: float in [-1.0, 1.0]:
		var from := pos + Vector2.RIGHT * side * (width*0.5 + 17.0*px)
		var to := from + Vector2.RIGHT * side * radius * 0.18 * amount
		diamond(self, from, 2.8*px, Color(gold, amount))
		draw_line(from, to, Color(gold, 0.49 * amount), 0.8*px, true)
	pass


func halo(canvas: Node2D, pos: Vector2, r: float, color: Color) -> void:
	canvas.draw_texture_rect(glow, Rect2(pos - Vector2.ONE*r, Vector2.ONE*r*2.0), false, color)
	pass


func diamond(canvas: Node2D, pos: Vector2, r: float, color: Color, hollow: bool = false) -> void:
	var right := Vector2.RIGHT * r
	var down := Vector2.DOWN * r
	var points := PackedVector2Array([pos - down, pos + right, pos + down, pos - right, pos - down])
	if not hollow:
		canvas.draw_colored_polygon(points.slice(0, 4), color)
	else:
		canvas.draw_polyline(points, color, px, true)
	pass


func star_at(pos: Vector2, r: float, color: Color) -> void:
	halo(self, pos, 4.0*r, Color(color, 0.34*color.a))
	var horizontal := Vector2.RIGHT * r * 1.58
	var vertical := Vector2.UP * r
	draw_line(pos - horizontal, pos + horizontal, Color(color, color.a*0.76), px*0.87, true)
	draw_line(pos - vertical, pos + vertical, color, px*0.87, true)
	diamond(self, pos, r*0.42, color)
	pass


func tool_color(state: GeometricGenesis.ToolState) -> Color:
	match state:
		GeometricGenesis.ToolState.FAILED:
			return Colors.error
		GeometricGenesis.ToolState.RUNNING:
			return gold
		GeometricGenesis.ToolState.STOPPED:
			return Color(ice, 0.52)
	return jade


## Each call winds a separate pen out to the dial. A successful pen locks
## a diamond in place. A failed one splits the line into two red strokes.
func draw_tool(motif: GeometricGenesis.ToolMotif, growth: float, opacity: float = 1.0) -> void:
	var running := motif.state == GeometricGenesis.ToolState.RUNNING
	var failed := motif.state == GeometricGenesis.ToolState.FAILED
	opacity *= smoothstep(0.0, 0.08, growth) * smoothstep(0.0, 0.09, motif.age)
	var strength := motif.intensity() * opacity
	var color := tool_color(motif.state)
	color.a *= opacity
	var progress := motif.extension(growth)
	var angle := motif.angle_at(progress)
	var radial := Vector2.from_angle(angle)
	var from := radius * (0.175 + lens * 0.18)
	var length := lerpf(from, radius * 1.048, progress)
	var point := center + radial * length
	if running or strength > 0.0:
		var fulcrum := center + radial * from
		draw_line(fulcrum, point, Color(color, 0.49 * strength), px, true)
		if running:
			var spin := fposmod(1.16*motif.age, 1.0)
			var trace := fulcrum.lerp(point, spin)
			var light := sin(PI*spin)*strength
			halo(self, trace, 18.0*px, Color(color, light*0.41))
			draw_line(fulcrum.lerp(point, maxf(spin - 0.09, 0.0)), trace, Color(ice, light), 1.4*px, true)
			diamond(self, trace, 3.1*px, Color(ice, light))
			diamond(self, fulcrum, 4.0*px, Color(color, 0.94*strength), true)
		var arc := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 52:
			var t := float(i) / 51.0
			var a := angle - (1.0 - t) * (0.86 if running else 1.6 * strength)
			arc.append(center + Vector2.from_angle(a) * length)
			colors.append(Color(color, strength * t * t))
		draw_polyline_colors(arc, colors, px * 1.9, true)
		halo(self, point, 43.0*px, Color(color, 0.54*strength))
		if running:
			star_at(point, 9.8*px, Color(ice, 0.86 * opacity))
			draw_arc(point, px*(8.5 + 2.0*strength), angle + 1.0, angle + TAU - 1.0, 32, Color(color, 0.69 * opacity), px, true)
		elif motif.state != GeometricGenesis.ToolState.STOPPED:
			var spread := (1.0 - strength) * 42.0 * px
			for i in 9:
				var v := Vector2.from_angle(angle + float(i) * GeometricGenesis.GOLDEN_ANGLE)
				var fleck := point + v * spread * (0.5 + float(i % 3) * 0.33)
				draw_line(fleck, fleck + v * (1.0 + 5.0*strength) * px, Color(color, strength), 1.2*px, true)
	var edge := (5.2 + 2.0*strength) * px
	if failed:
		for arm: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0)]:
			draw_line(point - arm*edge, point + arm*edge, color, 1.7*px, true)
	elif motif.state == GeometricGenesis.ToolState.STOPPED:
		diamond(self, point, edge, color, true)
	else:
		diamond(self, point, edge + 2.5*px, Color(color, 0.73 * opacity), true)
		diamond(self, point, edge * 0.66, Color(ice, opacity) if running else color)
	pass


func draw_axes() -> void:
	var amount := smoothstep(0.64, 1.0, effect.coordinate_reveal)
	if amount == 0.0 or radius < 139.0:
		return
	for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]:
		var reach := center.x if axis == Vector2.RIGHT else center.y
		var axis_px := minf(px, reach * 0.0018)
		var tip := center + axis * (reach - 14.0 * axis_px)
		for side: float in [-1.0, 1.0]:
			var end: Vector2 = tip + (-axis*10.0 + axis.orthogonal()*4.5*side) * axis_px
			draw_line(tip, end, Color(gold, 0.61*amount), px, true)
		var pin := tip - axis * axis_px * 21.0
		draw_line(pin, tip, Color(gold, 0.66*amount), 0.9*px, true)
		diamond(self, pin, 3.0*px, Color(gold, 0.64*amount))
		var horizontal := axis == Vector2.RIGHT
		var label := "X" if horizontal else "Y"
		var font_size := mini(Typography.label_small, roundi(Typography.LABEL_MEDIUM * px))
		var offset := Vector2(-16.0, -11.0) * px if horizontal else Vector2(-17.0 * px, Fonts.code().get_ascent(font_size))
		draw_string(Fonts.code(), (tip + offset).round(), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size, Color(ice, 0.73 * amount))
	pass


func draw_dividers(seal: GeometricGenesis.GeometrySeal, opacity: float) -> void:
	var amount := opacity * smoothstep(0.12, 0.81, seal.growth)
	if amount <= 0.0:
		return
	var rotation_offset := seal.form.w + effect.motion * 0.092 + effect.completion * 0.4
	var inc := TAU / seal.sides
	for i in seal.sides:
		var angle := rotation_offset + inc * i
		var ray := Vector2.from_angle(angle)
		var vertex := center + ray * radius * 0.935
		var next := center + Vector2.from_angle(angle + inc) * radius * 0.935
		var outer := center + ray * radius*1.046
		draw_line(vertex, next, Color(jade, 0.22*amount), px*0.76, true)
		draw_line(center + ray * radius * (0.196 + 0.18*lens + 0.17*smoothstep(0.41, 0.86, effect.completion)), outer, Color(blue, 0.16*amount), px*0.8, true)
		diamond(self, vertex, 4.2*px, Color(gold, 0.96*amount), true)
		var breath := (0.5 + 0.5*sin(2.4*effect.motion + i*inc))
		star_at(outer, (3.5 + 4.5*breath)*px, Color(gold, amount * (0.58 + 0.42*breath)))
		draw_arc(outer, 6.0*px, 0.0, TAU, 18, Color(gold, 0.5*amount), px, true)
	pass
