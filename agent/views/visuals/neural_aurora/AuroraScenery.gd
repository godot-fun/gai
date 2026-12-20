extends RefCounted

## Stage a single moving world behind the original light sculptures. Both
## horizons reach zero before their uniforms trade places at mid-crossing.
const DIR := "res://agent/views/visuals/neural_aurora/"
const Score := preload(DIR + "AuroraScore.gd")
const HEAVENS := preload(DIR + "AuroraHeavens.gdshader")
const OBSERVATORY := preload(DIR + "AuroraObservatory.gdshader")
const FRACTAL := preload(DIR + "AuroraFractal.gdshader")
const FLOCK := preload(DIR + "AuroraMurmuration.gdshader")
const MOTHS := 32768
const LIFE := preload(DIR + "AuroraLife.gdshader")
const LIVING_COUNTS := {
	Score.Form.NAUTILUS: 93,
	Score.Form.LILIUM: 154,
	Score.Form.MANTA: 75,
	Score.Form.STAG: 112,
	Score.Form.PEACOCK: 138,
}
const EVENTS := preload(DIR + "AuroraWeather.gdshader")
# Fireworks, meteors, petals, rain and lightning, snow, fireflies, birds, springs.
const EVENT_COUNTS := [4320, 54, 187, 2072, 347, 521, 77, 2550]
const GARDEN := preload(DIR + "AuroraGarden.gdshader")
const RELICS := preload(DIR + "AuroraRelics.gdshader")
const VOYAGERS := preload(DIR + "AuroraVoyagers.gdshader")
const TOWNS := preload(DIR + "AuroraTowns.gdshader")
const RIDGES := preload(DIR + "AuroraRidges.gdshader")

## Shadow, atmosphere, daystar and a second illuminant. These are emission
## spectra for the effect's private light buffer, independent of UI colours.
const PALETTES := [
	[Color("20276e"), Color("29b3ed"), Color("ffb85e"), Color("fb466f")],
	[Color("272055"), Color("7463d6"), Color("ff8f47"), Color("ff3b63")],
	[Color("073164"), Color("10bdaa"), Color("ffbf62"), Color("6b8fff")],
	[Color("33226e"), Color("bc5bdc"), Color("ffad71"), Color("36d9ff")],
	[Color("132a5b"), Color("4a8eec"), Color("ffc285"), Color("ec5081")],
	[Color("063663"), Color("23cfdf"), Color("ff9983"), Color("9456ff")],
	[Color("311859"), Color("db3c93"), Color("ffaa2e"), Color("6aabff")],
	[Color("263565"), Color("78c8ff"), Color("fff6d1"), Color("ef9161")],
	[Color("3b1a56"), Color("bc527e"), Color("ffca52"), Color("ef4435")],
	[Color("0b4049"), Color("49ce87"), Color("ffd574"), Color("fb667d")],
	[Color("252275"), Color("7050ff"), Color("23ffda"), Color("fc388f")],
	[Color("24276a"), Color("2288e5"), Color("ff9f3d"), Color("fc4365")],
]

## Each field has one set of tessellations. A stage can share the two large
## constant-size swarms, but must own any batch whose visible count changes.
class Geometry:
	var quads: Dictionary[Vector2i, QuadMesh] = {}
	var swarms: Dictionary[int, MultiMesh] = {}

	func batch(grid: Vector2i, count: int, fixed_swarm: bool) -> MultiMesh:
		if fixed_swarm and swarms.has(count):
			return swarms[count]
		if not quads.has(grid):
			var mesh := QuadMesh.new()
			mesh.subdivide_width = grid.x
			mesh.subdivide_depth = grid.y
			quads[grid] = mesh
		var result := MultiMesh.new()
		result.transform_format = MultiMesh.TRANSFORM_2D
		result.mesh = quads[grid]
		result.instance_count = count
		# One identity transform per instance, two rows of four floats each.
		var transforms := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0])
		while transforms.size() < count * 8:
			transforms.append_array(transforms.duplicate())
		transforms.resize(count * 8)
		result.buffer = transforms
		if fixed_swarm:
			swarms[count] = result
		return result


var geometry := Geometry.new()
var layers: Array[CanvasItem] = []
var materials: Array[ShaderMaterial] = []
var performing: Array[ShaderMaterial] = []
var plan: Score.Shot
var framing := Vector3(0.0, 0.0, 1.0)
var room := 1.0
var reveal := 0.0
var portrait := 0.0
var aspect := Vector2.ONE
var optics: ShaderMaterial
var partner: MultiMeshInstance2D
var sky: ColorRect
var ridges: MultiMeshInstance2D
var towns: MultiMeshInstance2D
var voyagers: MultiMeshInstance2D
var relics: MultiMeshInstance2D
var garden: MultiMeshInstance2D
var events: MultiMeshInstance2D
var life: MultiMeshInstance2D
var observatory: ColorRect
var crystal: ColorRect
var flock: MultiMeshInstance2D


func build(stage: SubViewport, lens: ShaderMaterial) -> void:
	optics = lens
	materials.append(lens)
	sky = add_plane(stage, HEAVENS)
	ridges = add_surface(stage, RIDGES, 6, 1535, 1)
	garden = add_surface(stage, GARDEN, 219, 1, 10)
	relics = add_surface(stage, RELICS, 38)
	towns = add_surface(stage, TOWNS, 79)
	voyagers = add_surface(stage, VOYAGERS, 144)
	observatory = add_plane(stage, OBSERVATORY)
	crystal = add_plane(stage, FRACTAL)
	flock = add_batch(stage, Vector2i.ZERO, MOTHS, make_material(FLOCK), true)
	layers.append(flock)
	partner = add_surface(stage, LIFE, int(LIVING_COUNTS.values().max()), 79, 15)
	life = add_surface(stage, LIFE, int(LIVING_COUNTS.values().max()), 127, 23)
	events = add_surface(stage, EVENTS, int(EVENT_COUNTS.max()))
	pass


func add_plane(stage: SubViewport, shader: Shader) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = make_material(shader)
	stage.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layers.append(rect)
	return rect


## All vertex positions come from INSTANCE_ID and UV. The transforms stay immutable.
func add_batch(stage: SubViewport, grid: Vector2i, count: int, shader: ShaderMaterial, fixed_swarm: bool = false) -> MultiMeshInstance2D:
	var node := MultiMeshInstance2D.new()
	node.multimesh = geometry.batch(grid, count, fixed_swarm)
	node.material = shader
	stage.add_child(node)
	return node


func add_surface(stage: SubViewport, shader: Shader, count: int, columns: int = 0, rows: int = 0) -> MultiMeshInstance2D:
	var layer := add_batch(stage, Vector2i(columns, rows), count, make_material(shader))
	layers.append(layer)
	return layer


func make_material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	materials.append(material)
	return material


func resize(pixels: Vector2) -> void:
	var span := minf(pixels.x, pixels.y)
	aspect = pixels / span
	portrait = smoothstep(1.03, 1.49, pixels.y / pixels.x)
	room = smoothstep(0.81, 1.67, pixels.x / pixels.y)
	for layer: CanvasItem in layers:
		if layer is MultiMeshInstance2D:
			layer.position = pixels * 0.5
	for material: ShaderMaterial in materials:
		material.set_shader_parameter(&"extent", pixels / span)
		material.set_shader_parameter(&"span", span)
	pass


func cast_shot(scene: Score.Shot) -> void:
	plan = scene
	garden.visible = plan.setting in [Score.Form.GROVE, Score.Form.REEF]
	ridges.visible = (plan.setting >= Score.Form.PAGODA and plan.setting <= Score.Form.TRAIN and not garden.visible and plan.setting != Score.Form.ISLES) or plan.setting == Score.Form.STAG
	towns.visible = plan.setting in [Score.Form.PAGODA, Score.Form.CITY, Score.Form.BEACON, Score.Form.ISLES, Score.Form.ARCADES, Score.Form.TRAIN, Score.Form.GALLEON, Score.Form.AIRSHIP]
	var rail := plan.form == Score.Form.TRAIN and plan.setting != plan.form
	towns.visible = towns.visible or rail
	towns.multimesh.visible_instance_count = 79 if rail else 78
	relics.visible = plan.setting in [Score.Form.DUNES, Score.Form.TUNDRA]
	relics.multimesh.visible_instance_count = 19 if plan.setting == Score.Form.DUNES else 38
	voyagers.visible = plan.setting in [Score.Form.TRAIN, Score.Form.AIRSHIP, Score.Form.GALLEON, Score.Form.BEACON]
	voyagers.visible = voyagers.visible or (plan.setting in [Score.Form.ISLES, Score.Form.PAGODA] and plan.variant % 2 == 0)
	voyagers.visible = (plan.form >= Score.Form.AIRSHIP and plan.form <= Score.Form.TRAIN) or (voyagers.visible and plan.form == plan.setting)
	voyagers.multimesh.visible_instance_count = 144 if plan.form == Score.Form.TRAIN else 6
	observatory.visible = plan.form >= Score.Form.CLOCK and plan.form <= Score.Form.BINARY
	crystal.visible = plan.form == Score.Form.FRACTAL
	flock.visible = plan.form == Score.Form.MURMURATION
	life.visible = LIVING_COUNTS.has(plan.form)
	life.multimesh.visible_instance_count = int(LIVING_COUNTS.get(plan.form, 0))
	partner.visible = life.visible and plan.setting == plan.form and plan.staging in [2, 5, 7]
	partner.multimesh.visible_instance_count = life.multimesh.visible_instance_count
	events.multimesh.visible_instance_count = EVENT_COUNTS[plan.weather]
	events.material.set_shader_parameter(&"hold_seconds", plan.hold)
	var palette: Array = PALETTES[plan.palette]
	performing.assign([optics])
	for layer: CanvasItem in layers:
		if layer.visible:
			performing.append(layer.material)
	for material: ShaderMaterial in performing:
		var foreground := material == life.material or material == observatory.material or material == partner.material or material == voyagers.material
		material.set_shader_parameter(&"staging", plan.staging)
		material.set_shader_parameter(&"subject", plan.form if foreground else plan.setting)
		material.set_shader_parameter(&"shared_stage", plan.form != plan.setting)
		material.set_shader_parameter(&"firmament", plan.sky)
		material.set_shader_parameter(&"topography", plan.terrain)
		material.set_shader_parameter(&"weather", plan.weather)
		material.set_shader_parameter(&"camera", plan.camera)
		material.set_shader_parameter(&"variant_id", plan.variant)
		material.set_shader_parameter(&"nightside", palette[0])
		material.set_shader_parameter(&"air", palette[1])
		material.set_shader_parameter(&"daystar", palette[2])
		material.set_shader_parameter(&"jewel", palette[3])
	if partner.visible:
		partner.material.set_shader_parameter(&"camera", plan.camera ^ 1)
		partner.material.set_shader_parameter(&"variant_id", (plan.variant + 2) % 6)
		# The supporting dancer changes choreography on the next tour.
		@warning_ignore("integer_division")
		var tour := plan.visit / Score.STAGINGS
		partner.material.set_shader_parameter(&"staging", (plan.staging + 3 + 2 * tour) % Score.STAGINGS)
	pass


func perform(scene: Score.Shot, clock: float, progress: float, completion: float) -> void:
	reveal = (1.0 - smoothstep(0.018, 0.476, progress)) * (1.0 - smoothstep(0.0, 0.46, completion))
	if scene != plan:
		cast_shot(scene)
	var phase := (clock - plan.arrival) / maxf(0.1, plan.hold)
	var motion := Vector4(clock, phase, plan.seed_value, reveal)
	framing = compose_view(motion)
	events.material.set_shader_parameter(&"framing", framing)
	if life.visible:
		life.material.set_shader_parameter(&"framing", framing)
	if observatory.visible:
		observatory.material.set_shader_parameter(&"framing", framing)
	for material: ShaderMaterial in performing:
		if material != partner.material:
			material.set_shader_parameter(&"voyage", motion)
	pass


## Both figures use the same stage but their skeletons, movement, colours
## and viewing angles are evaluated independently. Feet stay on the water.
func duet(motion: Vector4, side: float) -> Vector3:
	var deer := plan.form == Score.Form.STAG
	var fan := plan.form == Score.Form.PEACOCK
	var arc := sin(PI * motion.y)
	var breadth := lerpf(0.254, 0.482, room)
	var distance := breadth * (0.9 - 0.187 * arc if not fan else 0.91 + 0.061 * arc)
	var scale := lerpf(0.501, 0.704, room)
	if not deer:
		scale += 0.241 * portrait
	var far := scale * (0.52 if plan.staging == 5 else 0.78)
	var near := scale * (1.08 if plan.staging == 5 else 0.88)
	var offset := 0.085 * sin(2.99 * motion.y - 0.51)
	var y := 0.079 + offset
	var high := -0.095 - offset
	if fan or deer:
		var base := 0.0 if deer else 0.219
		y = (1.0 - near) * base
		high = (1.0 - far) * base
		if deer:
			distance += 0.073 * room
	if plan.form == Score.Form.MANTA:
		y -= 0.128
	if fan:
		distance = minf(distance, 0.486 * aspect.x - 0.466 * near + 0.107 * portrait)
		near = minf(near, aspect.x * 0.479 - 0.20 * distance + 0.246 * portrait)
	if not deer:
		y += 0.254 * portrait
		high -= 0.283 * portrait
		distance *= 1.0 - 0.49 * portrait
	var half_height := 0.456 * aspect.y
	y = minf(y, half_height - 0.531 * near)
	high = maxf(high, -half_height + 0.489 * far)
	var pairing := Vector3(-side * distance, high, far)
	partner.material.set_shader_parameter(&"framing", pairing)
	if not deer:
		motion.x += 1.21
		motion.y -= 0.18
		motion.z = fposmod(motion.z + 0.371, 1.0)
	motion.w *= smoothstep(-0.16, 0.19, motion.y) * 0.93
	partner.material.set_shader_parameter(&"voyage", motion)
	return Vector3(side * distance * (0.78 if plan.staging == 5 else 1.0), y, near)


func compose_view(motion: Vector4) -> Vector3:
	var full := Vector3(0.0, 0.0, 1.0)
	var side := 1.0 if plan.camera % 2 == 0 else -1.0
	var drift := clampf(motion.y - 0.5, -0.61, 0.61)
	var pan := 0.114 * sin(1.61 * drift - 0.23)
	if plan.form >= Score.Form.AIRSHIP:
		return full
	if plan.form != plan.setting:
		var x := 0.031 + pan
		var y := -0.153 + 0.021 * cos(1.11 * motion.x)
		var scale := 0.61 + drift * (0.126 if plan.camera < 3 else -0.099)
		# Move through the set. Near and far passes no longer frame a returning
		# character at the same height every time it visits a particular world.
		if plan.staging in [2, 4, 6]:
			x -= 0.348 + drift * 0.43
			y += 0.072 + drift * 0.119
			scale += 0.076 * room
		elif plan.staging == 3:
			x += 0.068 + 0.31 * drift
			y += 0.057
			scale -= 0.083
		elif plan.staging == 7:
			x -= 0.201 + 0.518 * drift
			y += 0.098 + 0.061 * sin(motion.x)
			scale += 0.154 * room - 0.162 * drift
		if plan.setting in [Score.Form.PAGODA, Score.Form.ISLES, Score.Form.BEACON]:
			x += 0.187
		if plan.setting in [Score.Form.REEF, Score.Form.GROVE]:
			scale += 0.127
			y += 0.064
		return full.lerp(Vector3(x * side * room, y, scale), reveal)
	if partner.visible:
		# The same framing moves the travelling particles and caption. Center
		# them before the two actors hand the camera to the incoming scene.
		return full.lerp(duet(motion, side), reveal)
	if plan.form >= Score.Form.PAGODA or plan.form in [Score.Form.HORIZON, Score.Form.STAG, Score.Form.RIFT] or plan.visit == 0:
		return full
	var scale := 0.86
	var x := 0.0
	var y := 0.031 * cos(2.2 * drift + plan.seed_value * TAU)
	match plan.staging:
		0:
			x = 0.247 - 0.632 * drift
			scale = 0.703 + 0.117 * cos(drift * 4.76)
		1, 5:
			x = 0.226 + 1.41 * pan
			scale = 0.773 + 0.244 * drift
		2, 6:
			x = pan * 2.15
			scale = 0.816 - 0.171 * drift
		3:
			x = 0.059 - 0.161 * drift
			scale = 0.921 + 0.236 * drift
		4, 7:
			x = -0.267 + 0.063 * cos(motion.x)
			scale = 0.74 - 0.118 * drift
	y += 0.57 * x * portrait
	if plan.form == Score.Form.MANTA:
		# The fin projection already narrows with the window. Follow it in
		# portrait so an early, distant pass still spans the shaft of light.
		scale = lerpf(scale, 0.957, 0.91 * portrait)
	return full.lerp(Vector3(x * side * room, y, scale), reveal)
