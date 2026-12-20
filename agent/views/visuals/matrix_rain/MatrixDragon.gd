extends MultiMeshInstance2D

## The body travels in depth. Its glyphs and the cloud outlines share one mesh
## across all runs. Only the projected joints and the weather change per frame.
const Glyphs := preload("res://agent/views/visuals/matrix_rain/MatrixDragonGlyphs.gd")
const Flight := preload("res://agent/views/visuals/matrix_rain/MatrixDragonFlight.gd")
const DRAGON_SHADER := preload("res://agent/views/visuals/matrix_rain/MatrixDragon.gdshader")
const MIN_VIEW := 280.0
static var shared_mesh: MultiMesh

var ink := ShaderMaterial.new()
var flight := Flight.new()
var wind := Vector4.ZERO
var pearl := Vector4.ZERO
var can_strike := false


func _init(quad: Mesh, atlas: Texture2D) -> void:
	name = "RainDragon"
	visible = false
	if shared_mesh == null:
		shared_mesh = Glyphs.new().build(quad)
	multimesh = shared_mesh
	material = ink
	ink.shader = DRAGON_SHADER
	ink.set_shader_parameter("glyph_atlas", atlas)
	pass


func sync_palette() -> void:
	ink.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
	pass


static func design_scale(view: Vector2) -> float:
	return minf(view.x / 1280.0, view.y / 720.0)


func advance(view: Vector2, clock: float, presence: float, seal_time: float, departure: float) -> void:
	wind = Vector4.ZERO
	pearl = Vector4.ZERO
	can_strike = false
	visible = presence > 0.001 and minf(view.x, view.y) >= MIN_VIEW
	if not visible:
		return
	flight.advance(view, clock, departure)
	visible = flight.airborne or seal_time >= 0.0
	if not visible:
		return
	if flight.airborne:
		var head := flight.head
		var bone := flight.spine[0]
		var scale := Vector2(bone.z, bone.w).length()
		var edge := minf(minf(head.x, view.x - head.x), minf(head.y, view.y - head.y)) / scale
		var reach := smoothstep(-150.0, 55.0, edge) * presence * flight.exposure()
		if reach > 0.0:
			wind = Vector4(head.x, head.y, 169.0 * scale, reach)
		if not flight.path.is_glimpse():
			var shine := presence * flight.exposure(flight.immersion.w)
			if shine > 0.0:
				pearl = Vector4(flight.pearl.x, flight.pearl.y, 70.0 * scale, shine)
			var area := Rect2(Vector2.ZERO, view).grow(-28.0 * scale)
			var clear := flight.exposure(-89.0) > 0.95 and flight.exposure(150.0) > 0.95
			can_strike = clear and area.has_point(flight.antler_tip) and edge > 75.0 and seal_time < 0.0
		ink.set_shader_parameter("spine", flight.spine)
		ink.set_shader_parameter("pearl", flight.pearl)
	ink.set_shader_parameter("wind", wind)
	ink.set_shader_parameter("glimpse", flight.detail)
	ink.set_shader_parameter("immersion", flight.immersion)
	ink.set_shader_parameter("heading", Vector4(flight.facing, flight.tilt, float(flight.airborne), flight.cloud_presence))
	ink.set_shader_parameter("presence", presence)
	ink.set_shader_parameter("stage", Vector4(view.x, view.y, design_scale(view), seal_time))
	pass
