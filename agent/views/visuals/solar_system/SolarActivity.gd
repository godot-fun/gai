extends RefCounted

## Local phenomena have no independent clocks or timers. They use the same
## pose, time and isolation as the camera, including a pause or early return.
const Director := preload("res://agent/views/visuals/solar_system/SolarDirector.gd")
const Event := Director.Route.Event
const Observation := preload("res://agent/views/visuals/solar_system/SolarObservation.gd")
const ERUPTION := preload("res://agent/views/visuals/solar_system/shaders/eruption.gdshader")
const GEYSER := preload("res://agent/views/visuals/solar_system/shaders/geyser.gdshader")
const CLOUD_SEA := preload("res://agent/views/visuals/solar_system/shaders/cloud_sea.gdshader")
const CLOUD_NOISE := preload("res://agent/views/visuals/solar_system/noises/clouds.tres")
const METEOR := preload("res://agent/views/visuals/solar_system/shaders/meteor.gdshader")
const AURORA := preload("res://agent/views/visuals/solar_system/shaders/aurora.gdshader")

var plumes: MultiMeshInstance3D
var cloud_sea: MeshInstance3D
var clouds := ShaderMaterial.new()
var vapor := ShaderMaterial.new()
var meteors: MultiMeshInstance3D
var fire := ShaderMaterial.new()
var spark := Vector4.ZERO
var desert: ShaderMaterial
var curtains: MeshInstance3D
var aurora := ShaderMaterial.new()
var arcade: MultiMeshInstance3D
var plasma := ShaderMaterial.new()
var photosphere: ShaderMaterial
var jovian: ShaderMaterial
var storm_active := false
var ignition := Vector4.ZERO


## Unit-radius geometry inherits the host's scale, spin, lighting and depth.
func ribbons(host: GeometryInstance3D, label: String, material: ShaderMaterial, segments: Vector2i, count: int) -> MultiMeshInstance3D:
	var strip := PlaneMesh.new()
	strip.subdivide_width = segments.x - 1
	strip.subdivide_depth = segments.y - 1
	strip.material = material
	var sheets := MultiMesh.new()
	sheets.mesh = strip
	sheets.transform_format = MultiMesh.TRANSFORM_3D
	sheets.use_custom_data = true
	sheets.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = sheets
	node.layers = host.layers
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3.ONE * -2.5, Vector3.ONE * 5.0)
	host.add_child(node)
	for i in count:
		sheets.set_instance_transform(i, Transform3D.IDENTITY)
	return node


func shell(host: MeshInstance3D, label: String, material: ShaderMaterial) -> MeshInstance3D:
	var volume := MeshInstance3D.new()
	volume.name = label
	volume.layers = host.layers
	volume.mesh = host.mesh
	volume.material_override = material
	volume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	volume.custom_aabb = AABB(Vector3.ONE * -1.2, Vector3.ONE * 2.4)
	volume.visible = false
	host.add_child(volume)
	return volume


func build(earth: MeshInstance3D, venus: MeshInstance3D, corona: MultiMeshInstance3D, sun: ShaderMaterial, jupiter: ShaderMaterial, field: Texture2D) -> void:
	jovian = jupiter
	clouds.shader = CLOUD_SEA
	clouds.set_shader_parameter("vapor", CLOUD_NOISE)
	clouds.render_priority = 3
	cloud_sea = shell(venus, "CloudSea", clouds)
	aurora.shader = AURORA
	aurora.set_shader_parameter("field", field)
	curtains = shell(earth, "PolarCurtains", aurora)
	photosphere = sun
	plasma.shader = ERUPTION
	plasma.set_shader_parameter("field", field)
	arcade = ribbons(corona, "SolarEruption", plasma, Vector2i(1, 112), 51)
	arcade.visible = false
	# Use short streaks for the ejecta. Only the loops need the full
	# subdivision budget. Both sets inherit the magnetic site's rotation.
	var rain := ribbons(arcade, "Ejecta", plasma, Vector2i(1, 5), 261)
	for i in arcade.multimesh.instance_count:
		arcade.multimesh.set_instance_custom_data(i, variation(i, 0.0 if i < 29 else 0.39))
	for i in rain.multimesh.instance_count:
		rain.multimesh.set_instance_custom_data(i, variation(i + arcade.multimesh.instance_count, 1.0))
	pass


func build_plumes(moon: MeshInstance3D, field: Texture2D) -> void:
	vapor.shader = GEYSER
	vapor.render_priority = 1
	vapor.set_shader_parameter("field", field)
	plumes = ribbons(moon, "SouthPole", vapor, Vector2i(1, 29), 16 * 5)
	plumes.visible = false
	var grains := ribbons(plumes, "IceCrystals", vapor, Vector2i(1, 2), 16 * 180)
	for i in plumes.multimesh.instance_count:
		plumes.multimesh.set_instance_custom_data(i, variation(i, 0.0))
	for i in grains.multimesh.instance_count:
		grains.multimesh.set_instance_custom_data(i, variation(i, 1.0))
	pass


func build_meteors(mars: MeshInstance3D, field: Texture2D) -> void:
	desert = mars.material_override as ShaderMaterial
	fire.shader = METEOR
	fire.set_shader_parameter("field", field)
	meteors = ribbons(mars, "Fireball", fire, Vector2i(1, 64), 1)
	meteors.visible = false
	var shards := ribbons(meteors, "Fragments", fire, Vector2i(1, 13), 153)
	var grazers := ribbons(meteors, "Grazers", fire, Vector2i(1, 24), 37)
	for i in shards.multimesh.instance_count:
		shards.multimesh.set_instance_custom_data(i, variation(i + 1, 0.27 if i < 11 else 0.54))
	for i in grazers.multimesh.instance_count:
		grazers.multimesh.set_instance_custom_data(i, variation(i + 10, 1.0))
	pass


func follow_fireball(director: Director, observation: Observation) -> void:
	var active := director.observing(Event.METEORS) and director.isolation > 0.0
	if active:
		var t := director.phase
		var view := director.route.views[Director.MARS]
		var light := smoothstep(0.19, 0.32, t) * (1.0 - smoothstep(0.685, 0.78, t)) * director.isolation
		var x := (t - 0.505) * 1.91
		var pulse := exp(-x * x * 640.0)
		meteors.basis = observation.spin.transposed() * observation.meteor_frame
		fire.set_shader_parameter("state", Vector4(x, light, pulse, view.roll))
		fire.set_shader_parameter("drift", view.side)
		var site := meteors.basis * Vector3(view.side * x, 1.062 - x * (0.155 + 0.25 * x), -0.21 * x)
		var flash := light * (0.42 + 1.62 * pulse) * (1.0 - smoothstep(0.04, 0.21, x))
		var streak := observation.spin * site
		spark = Vector4(streak.x, streak.y, streak.z, light * (0.13 + pulse * 0.79) * (1.0 - smoothstep(0.045, 0.147, x)))
		desert.set_shader_parameter("airburst", Vector4(site.x, site.y, site.z, flash))
	elif meteors.visible:
		spark = Vector4.ZERO
		desert.set_shader_parameter("airburst", Vector4.ZERO)
	meteors.visible = active
	pass


static func variation(index: int, kind: float) -> Color:
	return Color(kind, fposmod(index * 0.618034, 1.0), fposmod(index * 0.35793, 1.0), fposmod(index * 0.73205, 1.0))


func present(director: Director, observation: Observation) -> void:
	var t := director.phase
	follow_fireball(director, observation)
	cloud_sea.visible = director.observing(Event.CLOUDS) and director.isolation > 0.0 and t > 0.14 and t < 0.85
	if cloud_sea.visible:
		cloud_sea.basis = observation.spin.transposed() * observation.cloud_frame
		var density := smoothstep(0.14, 0.31, t) * (1.0 - smoothstep(0.73, 0.85, t))
		var style := director.route.views[Director.VENUS]
		clouds.set_shader_parameter("state", Vector4(t, director.elapsed, density * director.isolation, style.angle * 2.76))
		clouds.set_shader_parameter("side", style.side)
	plumes.visible = director.take == Director.Shot.PLUMES and director.isolation > 0.0
	if plumes.visible:
		var density := smoothstep(0.17, 0.34, t) * (1.0 - smoothstep(0.84, 1.0, t))
		var offset := director.route.views[Director.SATURN].angle
		vapor.set_shader_parameter("state", Vector3(director.elapsed, density * director.isolation, offset))
	var cyclone := director.observing(Event.STORM) and director.isolation > 0.0
	if cyclone:
		var current := smoothstep(0.09, 0.31, t) * (1.0 - smoothstep(0.73, 1.0, t))
		var rotation := director.route.views[Director.JUPITER].roll * 6.4
		jovian.set_shader_parameter("tempest", Vector4(t, director.elapsed, current * director.isolation, rotation))
	elif storm_active:
		jovian.set_shader_parameter("tempest", Vector4.ZERO)
	storm_active = cyclone
	var active := director.observing(Event.FLARE) and director.isolation > 0.0
	if active:
		var power := smoothstep(0.13, 0.34, t) * (1.0 - smoothstep(0.65, 0.91, t)) * director.isolation
		var burst := smoothstep(0.22, 0.36, t) * (1.0 - smoothstep(0.37, 0.59, t))
		var style := director.route.views[Director.SUN]
		var offset := style.bank * 2.0
		arcade.basis = observation.active_region
		plasma.set_shader_parameter("state", Vector4(t, director.elapsed, power, offset))
		plasma.set_shader_parameter("drift", style.side)
		var foot := arcade.basis * Vector3(-0.18 * style.side, 0.983, 0.035)
		photosphere.set_shader_parameter("ignition", Vector4(foot.x, foot.y, foot.z, power * (0.29 + burst)))
		var point := observation.spin * foot
		ignition = Vector4(point.x, point.y, point.z, power * burst)
	elif arcade.visible:
		photosphere.set_shader_parameter("ignition", Vector4.ZERO)
		ignition = Vector4.ZERO
	arcade.visible = active
	curtains.visible = director.observing(Event.AURORA) and director.isolation > 0.0
	if curtains.visible:
		var strength := smoothstep(0.06, 0.34, t) * (1.0 - smoothstep(0.59, 0.83, t))
		var phase := director.route.views[Director.EARTH].angle * 13.0
		aurora.set_shader_parameter("state", Vector3(director.elapsed, strength * director.isolation, phase))
	pass
