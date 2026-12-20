extends Node2D

## The rain owns the clock. The flight continues through replies, while a small
## group of characters peels away to form the first answer.
const Lightning := preload("res://agent/views/visuals/matrix_rain/MatrixLightning.gd")
const Dragon := preload("res://agent/views/visuals/matrix_rain/MatrixDragon.gd")
const CloudDragon := preload("res://agent/views/visuals/matrix_rain/MatrixCloudDragon.gd")
const MIST_SHADER := preload("res://agent/views/visuals/matrix_rain/MatrixMist.gdshader")
const MIN_FLIGHT := 3.7
const SEAL_DURATION := 2.45
const THUNDER_INTERVAL := 9.0
static var vapor: ImageTexture

var rain_material: ShaderMaterial
var lightning: Lightning
var dragon: Dragon
var cloud_dragon: CloudDragon
var mist := MeshInstance2D.new()
var veil := ShaderMaterial.new()
var flight_clock := 0.0
var last_thunder := -THUNDER_INTERVAL
var gathering := 0.0
var departure := 0.0
var seal_time := -1.0
var seal_shown := false
var seal_pending := false


func _init(quad: Mesh, atlas: Texture2D, curtain: ShaderMaterial) -> void:
	name = "MatrixStorm"
	rain_material = curtain
	lightning = Lightning.new(quad, curtain)
	dragon = Dragon.new(quad, atlas)
	lightning.receivers.append(dragon.ink)
	if vapor == null:
		var noise := FastNoiseLite.new()
		noise.seed = 761
		noise.frequency = 0.024
		noise.fractal_octaves = 5
		vapor = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	cloud_dragon = CloudDragon.new(quad, dragon.multimesh, atlas, vapor, lightning)
	add_child(cloud_dragon)
	add_child(lightning)
	add_child(dragon)
	veil.shader = MIST_SHADER
	veil.set_shader_parameter("vapor", vapor)
	dragon.ink.set_shader_parameter("vapor", vapor)
	mist.name = "CloudVeil"
	mist.material = veil
	mist.mesh = quad
	mist.visible = false
	add_child(mist)
	sync_palette()
	pass


func sync_palette() -> void:
	lightning.surface.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	cloud_dragon.sky.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	veil.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	dragon.sync_palette()
	pass


func restart() -> void:
	lightning.clear()
	cloud_dragon.restart()
	dragon.flight.restart()
	flight_clock = 0.0
	last_thunder = -THUNDER_INTERVAL
	gathering = 0.0
	departure = 0.0
	seal_time = -1.0
	seal_shown = false
	seal_pending = false
	dragon.visible = false
	mist.visible = false
	pass


func begin_answer(size: Vector2) -> void:
	if not seal_shown and minf(size.x, size.y) >= Dragon.MIN_VIEW:
		seal_pending = true
	pass


func advance_flight(delta: float, size: Vector2, fall_boost: float, finishing: bool) -> void:
	if finishing:
		departure = move_toward(departure, 1.0, delta / 0.54)
	elif minf(size.x, size.y) >= Dragon.MIN_VIEW:
		flight_clock += delta * (1.0 + fall_boost * Dragon.Flight.REASONING_BOOST)
	gathering = minf(gathering, 1.0 - departure) if finishing else move_toward(gathering, 1.0, delta * 1.5)
	# The answer keeps its own timing, even when the dragon is still in hiding.
	if seal_pending and not finishing and flight_clock >= MIN_FLIGHT:
		seal_pending = false
		seal_shown = true
		seal_time = 0.0
	elif seal_time >= 0.0:
		seal_time += delta
		if seal_time >= SEAL_DURATION:
			seal_time = -1.0
	dragon.advance(size, flight_clock, gathering, seal_time, departure)
	pass


func advance(delta: float, elapsed: float, size: Vector2, fall_boost: float, finishing: bool) -> void:
	advance_flight(delta, size, fall_boost, finishing)
	var tip := dragon.flight.antler_tip / size.max(Vector2.ONE)
	var charged := fall_boost > 0.55 and elapsed - last_thunder >= THUNDER_INTERVAL
	if charged and dragon.can_strike and not finishing:
		last_thunder = elapsed
		lightning.strike(tip, elapsed, Lightning.THUNDER)
	var open_sky := not finishing and seal_time < 0.0 and gathering >= 0.85 and minf(size.x, size.y) >= Dragon.MIN_VIEW
	cloud_dragon.advance(size, flight_clock, elapsed, dragon.flight, open_sky)
	lightning.advance(elapsed, size, tip, not dragon.flight.path.is_glimpse() and dragon.flight.exposure(-89.0) > 0.5)
	dragon.ink.set_shader_parameter("thunder_age", elapsed - last_thunder)
	var focus := smoothstep(0.18, 0.88, seal_time) * (1.0 - smoothstep(1.75, SEAL_DURATION, seal_time))
	var amount := focus * gathering if dragon.visible else 0.0
	rain_material.set_shader_parameter("focus", Vector4(size.x * 0.5, size.y * 0.5, Dragon.design_scale(size) * 720.0, amount))
	rain_material.set_shader_parameter("wind", dragon.wind)
	rain_material.set_shader_parameter("pearl", dragon.pearl)
	mist.visible = gathering > 0.0 and minf(size.x, size.y) >= Dragon.MIN_VIEW
	if mist.visible:
		var weather := Vector4(size.x, size.y, flight_clock, 1.0 / dragon.flight.unit)
		mist.position = size * 0.5
		mist.scale = size
		veil.set_shader_parameter("weather", weather)
		veil.set_shader_parameter("glimpse", dragon.flight.detail)
		if dragon.flight.airborne and dragon.flight.path.is_glimpse():
			veil.set_shader_parameter("eddies", dragon.flight.glimpse.eddies)
			dragon.ink.set_shader_parameter("eddies", dragon.flight.glimpse.eddies)
		veil.set_shader_parameter("cloud_bank", dragon.flight.cloud_bank)
		veil.set_shader_parameter("strength", gathering * (1.0 - amount * 0.6))
		veil.set_shader_parameter("wind", dragon.wind)
		dragon.ink.set_shader_parameter("weather", weather)
		dragon.ink.set_shader_parameter("cloud_bank", dragon.flight.cloud_bank)
	pass
