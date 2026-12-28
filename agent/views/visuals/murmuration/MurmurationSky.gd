extends TextureRect

## The flock alone gets an oversampled, transparent render target. Spread light
## from its actual density there, before compositing it over the application.
const Flight := preload("res://agent/views/visuals/murmuration/MurmurationFlight.gd")
const Wake := preload("res://agent/views/visuals/murmuration/MurmurationWake.gd")
const VOLUME := preload("res://agent/views/visuals/murmuration/MurmurationVolume.gdshader")
const SCATTER := preload("res://agent/views/visuals/murmuration/MurmurationScatter.gdshader")
const COMPOSITE := preload("res://agent/views/visuals/murmuration/MurmurationComposite.gdshader")
const PIXEL_BUDGET := 7680.0 * 4320.0

var view := SubViewport.new()
var sun := SubViewport.new()
var caster := ShaderMaterial.new()
var exposure := ColorRect.new()
var wake := Wake.new()
var draft := Wake.new(wake.mesh)
var light := ShaderMaterial.new()
var output := ShaderMaterial.new()
var pixel_ratio := 1.0


func setup(flock: MultiMeshInstance2D) -> void:
	name = "Sky"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	view.name = "FlightVolume"
	view.disable_3d = true
	view.transparent_bg = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(view)
	# A separate view of the same instances from the direction of the sun.
	# It stores thickness at three depths rather than a second colour pass.
	sun.name = "OpticalDepth"
	sun.disable_3d = true
	sun.transparent_bg = true
	sun.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	view.add_child(sun)
	caster.shader = VOLUME
	var silhouettes := MultiMeshInstance2D.new()
	silhouettes.multimesh = flock.multimesh
	silhouettes.material = caster
	sun.add_child(silhouettes)
	(flock.material as ShaderMaterial).set_shader_parameter("volume", sun.get_texture())
	view.add_child(flock)
	view.add_child(wake)
	view.add_child(draft)
	light.shader = SCATTER
	exposure.name = "ScatteredLight"
	exposure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	exposure.material = light
	view.add_child(exposure)
	output.shader = COMPOSITE
	material = output
	texture = view.get_texture()
	pass


func _ready() -> void:
	visibility_changed.connect(on_visibility_changed)
	on_visibility_changed()
	pass


func on_visibility_changed() -> void:
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED
	pass


func layout(extent: Vector2, unit: float, top: float) -> void:
	var ratio := minf(2.0, sqrt(PIXEL_BUDGET / (extent.x * extent.y)))
	ratio = minf(ratio, 8192.0 / maxf(extent.x, extent.y))
	var pixels := Vector2i((extent * ratio).ceil()).maxi(2)
	pixel_ratio = float(pixels.y) / extent.y
	var plane := minf(620.0 / unit, 1760.0 / maxf(extent.x, extent.y))
	sun.size = Vector2i((extent * plane).ceil()).maxi(2)
	sun.global_canvas_transform = Transform2D.IDENTITY.scaled(Vector2(sun.size) / extent)
	view.size = pixels
	view.global_canvas_transform = Transform2D.IDENTITY.scaled(Vector2(pixels) / extent)
	exposure.size = extent
	wake.layout(extent, unit, pixel_ratio)
	draft.layout(extent, unit, pixel_ratio)
	draft.reset()
	size = extent
	light.set_shader_parameter("lens_scale", minf(pixels.x, pixels.y) / 1080.0)
	output.set_shader_parameter("footprint", Vector2(pixels) / extent)
	output.set_shader_parameter("margin", Vector2(top, top + 0.021 * unit) / extent.y)
	pass


func expose(flight: Flight, glide: float, finish: float) -> void:
	var orbit := smoothstep(0.34, 0.98, flight.gathering)
	var breast := flight.shoulder + flight.forward * 0.08
	var strength := smoothstep(0.22, 0.98, glide) * 0.68 + 1.17 * orbit
	var focus := 1.17 * orbit / maxf(0.0001, strength)
	var source := Vector2(breast.x, breast.y).lerp(flight.anchor, focus) / size
	var other := (flight.anchor + flight.split) / size
	var companion := orbit * flight.separation
	var dance := smoothstep(0.46, 0.97, flight.duet.weight)
	if dance > 0.0:
		var a := flight.duet.frames[0].origin
		var b := flight.duet.frames[1].origin
		source = source.lerp(Vector2(a.x, a.y) / size, dance / (strength + dance))
		other = other.lerp(Vector2(b.x, b.y) / size, dance / (companion + dance))
		strength += dance * 0.92
		companion += dance * 0.92
	if finish > 0.0:
		var takeoff := smoothstep(0.15, 0.57, finish)
		source = source.lerp(flight.duet.ascent / size, takeoff)
		dance *= 1.0 - takeoff
		companion *= 1.0 - takeoff
		strength = lerpf(strength, 1.46 * (1.0 - smoothstep(0.93, 1.31, finish)), takeoff)
		glide = lerpf(glide, 1.0, takeoff)
	light.set_shader_parameter("glide", glide + 0.93 * dance)
	light.set_shader_parameter("paired", dance)
	light.set_shader_parameter("lights", Vector4(source.x, source.y, other.x, other.y))
	light.set_shader_parameter("radiance", Vector2(strength, companion))
	pass
