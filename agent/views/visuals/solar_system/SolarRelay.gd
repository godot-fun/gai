extends MeshInstance3D

## One small deep-space craft. Bake all the fixed hardware into one indexed
## mesh and share it between views. UV2 identifies the surface finish.
const Director := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const Flight := preload("res://agent/views/visuals/solar_system/SolarFlight.gd")
const Observation := preload("res://agent/views/visuals/solar_system/SolarObservation.gd")
const MATERIAL := preload("res://agent/views/visuals/solar_system/shaders/relay.gdshader")

enum Finish { DISH, GOLD, METAL, CARBON, LENS, PLATE, LAMP }
const BEACON := Vector3(0.0, 0.0, 1.083)
const MAST_START := Vector3(0.0, -2.79, -0.72)
const MAST_END := Vector3(0.0, -4.97, -0.72)
static var hardware: ArrayMesh

var tool: SurfaceTool
var metal := ShaderMaterial.new()
var ephemeris := PackedVector2Array()


func build(mask: int, field: Texture2D) -> void:
	if hardware == null:
		tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		reflector()
		service_module()
		instruments()
		tool.index()
		hardware = tool.commit()
		tool = null
	mesh = hardware
	ephemeris.resize(Director.SUN)
	metal.shader = MATERIAL
	metal.set_shader_parameter("field", field)
	material_override = metal
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = mask
	visible = false
	pass


func present(director: Director, flight: Flight) -> void:
	var id := Director.NEPTUNE
	var local := director.subject == id and director.route.has_event(Director.Route.Event.RELAY)
	visible = local and director.isolation > 0.0 and director.take in [Director.Shot.SKIM, Director.Shot.ASSIST, Director.Shot.TRANSFER]
	if not visible:
		return
	var centers := flight.centers
	var view := director.route.views[id]
	var t := director.phase
	if director.take != Director.Shot.SKIM:
		var coast := director.elapsed
		if director.take == Director.Shot.TRANSFER and director.launch == Director.Shot.ASSIST:
			coast += Director.ASSIST_SECONDS
		t = 1.0 + coast / director.timing.z
		flight.observation.relay_orbit(centers[id], flight.poles[id], flight.radii[id], view, t)
	transform = flight.observation.spacecraft
	# Preserve the actual longitudes, with equal spacing between the
	# engraved orbits so the smallest planets remain legible.
	for i in ephemeris.size():
		var point := centers[i]
		ephemeris[i] = Vector2(point.x, -point.z).normalized() * (0.178 + 0.096 * i)
	metal.set_shader_parameter("ephemeris", ephemeris)
	metal.set_shader_parameter("glance", (t - 0.565) * view.side * 29.0)
	metal.set_shader_parameter("planet", centers[id])
	metal.set_shader_parameter("signal_power", signal_power(t))
	pass


## The thin sensor mast extends past the main cluster. Use a separate
## capsule for it so a side-on pass can still come close to the dish.
func nearest_on_mast(eye: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(eye, transform * MAST_START, transform * MAST_END)


static func signal_power(t: float) -> float:
	return exp(-((t - 0.353) * 53.0) ** 2) + exp(-((t - 0.426) * 81.0) ** 2)


func vertex(p: Vector3, n: Vector3, finish: Finish, uv: Vector2 = Vector2.ZERO) -> void:
	tool.set_normal(n)
	tool.set_uv(uv)
	tool.set_uv2(Vector2(float(finish), 0.0))
	tool.add_vertex(p)
	pass


func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, finish: Finish) -> void:
	var n := (b - a).cross(d - a).normalized()
	vertex(a, n, finish, Vector2.ZERO)
	vertex(b, n, finish, Vector2.RIGHT)
	vertex(c, n, finish, Vector2.ONE)
	vertex(c, n, finish, Vector2.ONE)
	vertex(d, n, finish, Vector2.DOWN)
	vertex(a, n, finish, Vector2.ZERO)
	pass


func block(center: Vector3, size: Vector3, finish: Finish, axis: Basis = Basis.IDENTITY) -> void:
	var half := axis * Basis.from_scale(size * 0.5)
	for i in 3:
		var p := half[i]
		var a := half[(i + 1) % 3]
		var b := half[(i + 2) % 3]
		panel(center + p - a - b, center + p + a - b, center + p + a + b, center + p - a + b, finish)
		panel(center - p + a - b, center - p - a - b, center - p - a + b, center - p + a + b, finish)
	pass


func cylinder(a: Vector3, b: Vector3, radius: float, finish: Finish, sides: int = 8) -> void:
	var axis := a.direction_to(b)
	var up := Vector3.RIGHT if absf(axis.y) > 0.96 else Vector3.UP
	var rim := up.cross(axis).normalized() * radius
	var last := rim
	for i in sides:
		var angle := TAU * (i + 1) / sides
		var next := rim.rotated(axis, angle)
		panel(a + last, a + next, b + next, b + last, Finish.METAL if finish == Finish.PLATE else finish)
		if sides >= 8:
			var start := Vector2(cos(angle - TAU / sides), sin(angle - TAU / sides))
			var end := Vector2(cos(angle), sin(angle))
			vertex(a, -axis, finish)
			vertex(a + next, -axis, finish, end)
			vertex(a + last, -axis, finish, start)
			vertex(b, axis, finish)
			vertex(b + last, axis, finish, start)
			vertex(b + next, axis, finish, end)
		last = next
	pass


func drum(z1: float, z2: float, radius: float, finish: Finish, sides: int = 16) -> void:
	cylinder(Vector3.BACK * z1, Vector3.BACK * z2, radius, finish, sides)
	pass


func dish_vertex(r: float, theta: float) -> void:
	var radial := Vector3(cos(theta), sin(theta), 0.0) * r
	var n := (Vector3.BACK - 0.62 * radial).normalized()
	vertex(radial + Vector3.BACK * (0.045 + 0.31 * r * r), n, Finish.DISH, Vector2(radial.x, radial.y))
	pass


## Paraboloid z = r² / (4f) with a three-legged feed at the focus.
func reflector() -> void:
	for i in 72:
		var a := TAU * i / 72.0
		var b := TAU * (i + 1) / 72.0
		for j in 10:
			var inner := 0.08 + j * 0.092
			var outer := inner + 0.092
			dish_vertex(inner, a)
			dish_vertex(outer, a)
			dish_vertex(inner, b)
			dish_vertex(inner, b)
			dish_vertex(outer, a)
			dish_vertex(outer, b)
		var rim := Vector3.BACK * 0.348
		var edge := Vector3(cos(a), sin(a), 0.0)
		cylinder(rim + edge, rim + Vector3(cos(b), sin(b), 0.0), 0.018, Finish.METAL, 6)
		if i % 4 == 0:
			var knee := edge * 0.70 + Vector3.BACK * 0.155
			cylinder(edge * 0.22 + Vector3.FORWARD * 0.095, knee, 0.013, Finish.CARBON, 5)
			cylinder(knee, edge * 0.997 + Vector3.BACK * 0.333, 0.012, Finish.METAL, 5)
		if i % 24 == 0:
			var root := edge * 0.77 + Vector3.BACK * 0.226
			cylinder(root, Vector3.BACK * 0.90, 0.016, Finish.METAL, 6)
			cylinder(root, root + Vector3.BACK * 0.038, 0.047, Finish.CARBON)
	drum(-0.17, 0.083, 0.156, Finish.CARBON)
	drum(0.083, 0.151, 0.102, Finish.GOLD)
	drum(0.79, 0.86, 0.122, Finish.CARBON)
	drum(0.86, 0.97, 0.091, Finish.GOLD)
	drum(0.97, 1.012, 0.078, Finish.METAL)
	drum(1.012, 1.056, 0.042, Finish.CARBON)
	drum(1.056, BEACON.z, 0.039, Finish.LAMP)
	pass


func service_module() -> void:
	drum(-1.07, -0.28, 0.572, Finish.GOLD, 10)
	drum(-1.134, -1.063, 0.59, Finish.CARBON, 10)
	drum(-1.228, -1.134, 0.46, Finish.METAL, 10)
	drum(-1.34, -1.228, 0.32, Finish.GOLD, 10)
	drum(-1.38, -1.34, 0.27, Finish.CARBON)
	drum(-0.47, -0.42, 0.602, Finish.METAL, 10)
	drum(-0.328, -0.243, 0.60, Finish.CARBON, 10)
	drum(-0.243, -0.12, 0.315, Finish.GOLD)
	for i in 10:
		var axes := Basis(Vector3.BACK, TAU * (i + 0.5) / 10.0)
		var radial := axes.x
		var p := radial * 0.56 + Vector3.FORWARD * 0.766
		cylinder(radial * 0.53 + Vector3.FORWARD * 0.26, radial * 0.81 + Vector3.BACK * 0.234, 0.023, Finish.METAL, 6)
		if i in [2, 7]:
			continue
		block(p, Vector3(0.082, 0.317, 0.52), Finish.CARBON, axes)
		if i in Observation.CHART_FACES:
			chart_mount(Observation.chart_site(i), axes)
		elif i % 2 == 0:
			block(p + 0.066 * radial, Vector3(0.1, 0.29, 0.474), Finish.GOLD, axes)
			for side: float in [-1.0, 1.0]:
				var plate := p + 0.114 * radial + axes.z * 0.18 * side
				block(plate, Vector3(0.022, 0.30, 0.027), Finish.CARBON, axes)
				block(plate + radial * 0.011, Vector3(0.012, 0.297, 0.018), Finish.METAL, axes)
				for j in 3:
					var bolt := plate + radial * 0.015 + axes.y * (j - 1) * 0.126
					cylinder(bolt, bolt + radial * 0.008, 0.008, Finish.CARBON)
		else:
			for j in 11:
				var rib := p + 0.062 * radial + axes.z * (j - 5.0) * 0.043
				block(rib, Vector3(0.059, 0.298, 0.017), Finish.METAL, axes)
	pass


## Stepped bezel, retaining screws and insulated cable loops on either
## side of the star chart. These become visible on the closest pass.
func chart_mount(site: Vector3, axes: Basis) -> void:
	var n := axes.x
	cylinder(site - 0.105 * n, site - 0.036 * n, 0.239, Finish.CARBON, 48)
	cylinder(site - 0.042 * n, site - 0.016 * n, 0.247, Finish.METAL, 64)
	cylinder(site - 0.016 * n, site - 0.007 * n, 0.239, Finish.CARBON, 64)
	cylinder(site - 0.007 * n, site, Observation.CHART_RADIUS, Finish.PLATE, 64)
	for i in 12:
		var p := site + 0.229 * axes.y.rotated(n, TAU * i / 12.0)
		cylinder(p - n * 0.008, p - n * 0.001, 0.0063, Finish.METAL)
	for side: float in [-1.0, 1.0]:
		var start := site - n * 0.139 + axes.z * (side * 0.206)
		var end := site - n * 0.138 + axes.z * (side * 0.371)
		block(end, Vector3(0.062, 0.281, 0.045), Finish.CARBON, axes)
		for j in 3:
			var wire := axes.y * (j - 1) * 0.034
			var previous := start + wire
			for k in 8:
				var t := (k + 1) / 8.0
				var next := start.lerp(end, t) + wire + n * sin(t * PI) * (0.063 + 0.006 * j)
				cylinder(previous, next, 0.012, Finish.GOLD if j == 1 else Finish.METAL, 6)
				previous = next
	pass


func boom(side: float, span: float) -> void:
	var origin := Vector3(0.0, 0.47 * side, -0.72)
	var end := Vector3.UP * (span * side)
	var step := (end - origin.y * Vector3.UP) / 9.0
	for i in 3:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 3.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 3.0)
		var start := origin + a * 0.179
		var finish := Vector3(0.0, end.y, origin.z) + a * 0.087
		cylinder(start, finish, 0.018, Finish.METAL, 6)
		for j in 9:
			var width := lerpf(0.179, 0.087, j / 9.0)
			var p := origin + step * j
			cylinder(p + a * width, p + step + b * (width - 0.0102), 0.009, Finish.METAL, 5)
			cylinder(p + a * width, p + b * width, 0.012, Finish.CARBON, 5)
	cylinder(origin, origin + step * 9, 0.032, Finish.GOLD)
	pass


func instruments() -> void:
	boom(1.0, 2.28)
	boom(-1.0, 1.90)
	# Paired imaging optics and a slim sensor mast at the opposite end.
	var head := Vector3(0.0, 2.38, -0.72)
	block(head, Vector3(0.392, 0.32, 0.64), Finish.GOLD)
	for side: float in [-1.0, 1.0]:
		var lens := head + Vector3.BACK * side * 0.154
		var size := 0.115 if side < 0.0 else 0.086
		cylinder(lens, lens + Vector3.RIGHT * 0.315, size, Finish.METAL, 16)
		cylinder(lens + Vector3.RIGHT * 0.31, lens + Vector3.RIGHT * 0.45, size * 1.11, Finish.CARBON, 16)
		cylinder(lens + Vector3.RIGHT * 0.45, lens + Vector3.RIGHT * 0.46, size * 0.77, Finish.LENS, 16)
		var mount := Vector3(0.0, 0.45 * side, -1.05)
		cylinder(mount, mount + Vector3(0.0, 1.35 * side, -1.46), 0.011, Finish.METAL, 5)
	var core := Vector3(0.0, -1.90, -0.72)
	cylinder(core, core + Vector3.DOWN * 0.89, 0.135, Finish.CARBON, 16)
	for i in 11:
		var p := core + Vector3.DOWN * i * 0.083
		cylinder(p, p + Vector3.DOWN * 0.028, 0.193, Finish.METAL, 16)
	for i in 3:
		var p := core + Vector3.DOWN * i * 0.409
		cylinder(p, p + Vector3.DOWN * 0.058, 0.197, Finish.GOLD, 16)
	cylinder(MAST_START, MAST_END, 0.011, Finish.METAL, 6)
	pass
