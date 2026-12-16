extends TextureRect

## The volume integrates light on a smaller target. The display pass restores
## thin filaments and pinpoints at the final pixel density.
const MAX_PIXELS := 470000.0
static var noise_volume: ImageTexture

var volume := SubViewport.new()
var raymarch := ShaderMaterial.new()
var detail := ShaderMaterial.new()
var cloud := ColorRect.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	volume.transparent_bg = true
	volume.gui_disable_input = true
	volume.disable_3d = true
	volume.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(volume)
	if noise_volume == null:
		noise_volume = pack_slices()
	raymarch.shader = preload("NebulaVolume.gdshader")
	raymarch.set_shader_parameter("grain", noise_volume)
	cloud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cloud.material = raymarch
	volume.add_child(cloud)
	detail.shader = preload("TidalNebula.gdshader")
	detail.set_shader_parameter("grain", noise_volume)
	material = detail
	texture = volume.get_texture()
	pass


## Adjacent noise slices occupy the red and green channels. Bilinear filtering
## then needs a single texture read and a Z interpolation per 3D sample.
static func pack_slices() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 57039
	var data := PackedByteArray()
	data.resize(128 * 128 * 2)
	for i in 128 * 128:
		data[2*i] = rng.randi() & 255
	for y in 128:
		for x in 128:
			data[2*(y*128+x)+1] = data[2*(((y+17)%128)*128+(x+37)%128)]
	var noise := Image.create_from_data(128, 128, false, Image.FORMAT_RG8, data)
	noise.generate_mipmaps()
	return ImageTexture.create_from_image(noise)


func set_rendering(active: bool) -> void:
	visible = active
	volume.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	pass


func sync_camera(bounds: Vector2, center: Vector2, lens: Vector2, pan: Vector2, orientation: Basis, distance: float) -> void:
	size = bounds
	var resolution := Vector2i((bounds * minf(0.52, sqrt(MAX_PIXELS / (bounds.x * bounds.y)))).round())
	if volume.size != resolution:
		volume.size = resolution
		cloud.size = Vector2(resolution)
	raymarch.set_shader_parameter("field_center", center / bounds)
	raymarch.set_shader_parameter("axes", lens / bounds)
	raymarch.set_shader_parameter("pan", pan / lens)
	raymarch.set_shader_parameter("view_to_world", orientation.transposed())
	raymarch.set_shader_parameter("inverse_distance", 1.0 / distance)
	detail.set_shader_parameter("source", center / bounds)
	detail.set_shader_parameter("scale_xy", bounds / (lens * Vector2(1.22, 1.106)))
	detail.set_shader_parameter("drift", pan / bounds * 0.032 + Vector2(orientation.x.z, orientation.y.z) * 0.012)
	pass


func sync_light(clock: float, opening: float, eclipse: float, light: Vector4, azure: Color, ice: Color, gold: Color) -> void:
	var daylight := not ThemeColor.is_dark_theme()
	raymarch.set_shader_parameter("clock", clock)
	raymarch.set_shader_parameter("daylight", daylight)
	raymarch.set_shader_parameter("opening", opening)
	raymarch.set_shader_parameter("eclipse", eclipse)
	raymarch.set_shader_parameter("comet", Vector3(light.x, light.y, light.z))
	raymarch.set_shader_parameter("luminosity", light.w)
	raymarch.set_shader_parameter("azure", azure)
	raymarch.set_shader_parameter("cyan", ice)
	raymarch.set_shader_parameter("amber", gold)
	detail.set_shader_parameter("clock", clock)
	detail.set_shader_parameter("spread", opening)
	detail.set_shader_parameter("eclipse", eclipse)
	detail.set_shader_parameter("daylight", daylight)
	detail.set_shader_parameter("azure", azure)
	detail.set_shader_parameter("ice", ice)
	detail.set_shader_parameter("ember", gold)
	pass
