extends MeshInstance2D

## One sheet of backlit cloud behind the bolt. Only a selected strike needs a
## silhouette. Its offscreen pass combines overlapping glyphs before the mist
## attenuates them, so a dense mane cannot turn into a bright foreground head.
const Lightning := preload("res://agent/views/visuals/matrix_rain/MatrixLightning.gd")
const Flight := preload("res://agent/views/visuals/matrix_rain/MatrixDragonFlight.gd")
const SKY := preload("res://agent/views/visuals/matrix_rain/MatrixCloudFlash.gdshader")
const MASK := preload("res://agent/views/visuals/matrix_rain/MatrixCloudDragon.gdshader")
const FLASH_END := 0.85 * Lightning.LIFE
const CLEARANCE := FLASH_END * (1.0 + Flight.REASONING_BOOST) + 0.04
const MAX_WIDTH := 1440.0
const MAX_HEIGHT := 960.0

var rng := RandomNumberGenerator.new()
var lightning: Lightning
var sky := ShaderMaterial.new()
var mask := ShaderMaterial.new()
var canvas := SubViewport.new()
var silhouette := MultiMeshInstance2D.new()
var spine := PackedVector4Array()
var considered_gap := -1
var scheduled := INF
var next_flash := 0.0
var next_reveal := 0.0
var candidate := -1
var source := -1
var revealed := false

# The following camera and helix parameters are fixed for the entire bolt.
var facing := 1.0
var phase := 0.0
var slant := 0.0
var elevation := 0.0
var pitch := 0.0
var orbit := 0.0
var inclination := 0.0
var winding := 0.0
var bend := 0.0
var rising := false
var distance_scale := 1.0


func _init(quad: Mesh, glyphs: MultiMesh, atlas: Texture2D, vapor: Texture2D, bolts: Lightning) -> void:
	name = "CloudLightning"
	visible = false
	mesh = quad
	material = sky
	sky.shader = SKY
	sky.set_shader_parameter("vapor", vapor)
	canvas.name = "DragonSilhouette"
	canvas.transparent_bg = true
	canvas.disable_3d = true
	canvas.size = Vector2i(2, 2)
	canvas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(canvas)
	silhouette.multimesh = glyphs
	silhouette.material = mask
	mask.shader = MASK
	mask.set_shader_parameter("glyph_atlas", atlas)
	canvas.add_child(silhouette)
	sky.set_shader_parameter("shadow_map", canvas.get_texture())
	spine.resize(Flight.BODY_STEPS + 1)
	lightning = bolts
	lightning.struck.connect(on_strike)
	lightning.cleared.connect(clear)
	lightning.receivers.append(sky)
	rng.randomize()
	pass


func restart() -> void:
	clear()
	considered_gap = -1
	scheduled = INF
	next_flash = 0.0
	next_reveal = 0.0
	pass


func clear() -> void:
	visible = false
	candidate = -1
	source = -1
	revealed = false
	canvas.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pass


func on_strike(slot: int) -> void:
	# Do not attach an existing vision to a newer bolt if the ring wraps.
	if slot == source:
		clear()
	candidate = slot
	pass


## A gap can host one distant lightning fork, even during quiet rain. Its
## deadline leaves room for the full decay at the fastest flight clock.
func consider_gap(clock: float, elapsed: float, flight: Flight) -> void:
	if considered_gap != flight.pass_index:
		considered_gap = flight.pass_index
		scheduled = INF
		var last := flight.next_takeoff - CLEARANCE
		if elapsed >= next_flash and last > clock and rng.randf() < 0.78:
			scheduled = rng.randf_range(clock, last)
	if clock < scheduled:
		return
	scheduled = INF
	if not lightning.visible and clock <= flight.next_takeoff - CLEARANCE:
		var at := Vector2(rng.randf_range(0.16, 0.84), rng.randf_range(0.51, 0.85))
		lightning.strike(at, elapsed, Lightning.CLOUD)
	pass


func illuminate(slot: int, elapsed: float) -> void:
	var hit := lightning.impacts[slot]
	var distant := hit.w == Lightning.CLOUD
	if hit.w == Lightning.THUNDER or elapsed - hit.z >= FLASH_END:
		return
	revealed = elapsed >= next_reveal and rng.randf() < (0.67 if distant else 0.48)
	if not distant and not revealed:
		return
	source = slot
	visible = true
	scheduled = INF
	next_flash = elapsed + rng.randf_range(8.0, 13.0)
	if revealed:
		next_reveal = elapsed + rng.randf_range(14.0, 22.0)
		facing = 1.0 if hit.x < 0.5 else -1.0
		phase = rng.randf_range(0.02, 0.52)
		slant = rng.randf_range(-0.185, 0.185)
		elevation = rng.randf_range(0.235, 0.36)
		pitch = rng.randf_range(-0.25, 0.31)
		orbit = rng.randf_range(0.36, 0.63)
		inclination = rng.randf_range(0.193, 0.268)
		winding = TAU * rng.randf_range(1.40, 1.64)
		bend = rng.randf_range(0.0, TAU)
		rising = rng.randf() < 0.43
		distance_scale = rng.randf_range(0.85, 1.08)
	sky.set_shader_parameter("source_slot", slot)
	sky.set_shader_parameter("revealed", revealed)
	pass


## The long body loops around a steeply tilted axis. The second loop contracts.
## Perspective narrows the far coil while the head swings past the viewer.
func project_coils(view: Vector2, age: float) -> void:
	var fit := minf(1.0, minf(MAX_WIDTH / view.x, MAX_HEIGHT / view.y))
	var resolution := Vector2i((view * fit).round()).max(Vector2i(2, 2))
	if canvas.size != resolution:
		canvas.size = resolution
	var frame := Vector2(resolution)
	# A tall window reveals more sky. Keep the loop broad and place it
	# beside the luminous part of the channel instead of stretching its neck.
	var height := minf(frame.y, frame.x * 1.05)
	var altitude := clampf(lightning.impacts[source].y * 0.71, 0.26, 0.66)
	var zoom := distance_scale * minf(frame.x / 525.0, frame.y / 375.0)
	var spin := phase - age * orbit
	var radius := minf(frame.x * 0.64, frame.y * 1.40)
	for i in spine.size():
		var u := float(i) / Flight.BODY_STEPS
		var angle := spin + u * winding
		var z := cos(angle)
		var side := sin(angle)
		var perspective := 1.0 / (1.0 + 0.22 * (1.0 - z))
		var ripple := sin(2.0 * angle + bend - age * 1.25)
		var extent := 1.0 - 0.28 * u + ripple * 0.085
		var x := radius * side * perspective * extent
		var y := elevation + 0.53 * u + inclination * z + slant * side
		y += 0.047 * sin(2.0 * angle + phase * 5.0) + 0.073 * sin(3.0 * angle + bend) * smoothstep(0.0, 0.23, u)
		if rising:
			y = 1.0 - y
		var level := height * y + (frame.y - height) * altitude
		spine[i] = Vector4(frame.x * 0.5 + x * facing, level, zoom * perspective, 0.0)
	Flight.write_normals(spine, facing, 1)
	mask.set_shader_parameter("spine", spine)
	var tilt := (pitch + 0.20 * age) * facing
	var head := Vector2(spine[0].x, spine[0].y)
	var skull_scale := Vector2(spine[0].z, spine[0].w).length()
	var eye := head + Vector2(-41.0 * facing, -12.0).rotated(tilt) * skull_scale
	sky.set_shader_parameter("eye_uv", eye / frame)
	mask.set_shader_parameter("pose", Vector4(facing, tilt, age, spin))
	mask.set_shader_parameter("winding", winding)
	canvas.render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func advance(view: Vector2, clock: float, elapsed: float, flight: Flight, available: bool) -> void:
	if not available or flight.airborne:
		if visible or candidate >= 0:
			clear()
		return
	consider_gap(clock, elapsed, flight)
	if candidate >= 0:
		if not visible and flight.next_takeoff - clock >= CLEARANCE:
			illuminate(candidate, elapsed)
		candidate = -1
	if not visible:
		return
	var age := elapsed - lightning.impacts[source].z
	if age >= FLASH_END:
		clear()
		return
	position = view * 0.5
	scale = view
	if revealed:
		project_coils(view, age)
	pass
