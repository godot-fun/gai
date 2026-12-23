class_name PixelWeather
extends Node2D

## Keep the emitter in art pixels. Scaling the weather node with the scenery
## preserves the apparent length, inclination and speed of rain on high DPI.
const MAX_RAIN_AMOUNT := 760
const FALL_SPEED := 194.0

var rain_particles := GPUParticles2D.new()
var rain_material := ParticleProcessMaterial.new()
var emission_area := Vector2.ZERO


func _init() -> void:
	rain_particles.name = "Rain"
	rain_particles.z_index = 10
	rain_particles.amount = MAX_RAIN_AMOUNT
	rain_particles.local_coords = true
	rain_particles.fixed_fps = 60
	rain_particles.use_fixed_seed = true
	rain_particles.seed = 21473
	rain_particles.emitting = false
	rain_particles.visible = false
	rain_particles.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rain_particles.texture = make_rain_texture()
	rain_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_material.direction = Vector3(-0.31, 1.0, 0.0).normalized()
	rain_material.spread = 3.0
	rain_material.gravity = Vector3.ZERO
	rain_material.initial_velocity_min = FALL_SPEED * 0.87
	rain_material.initial_velocity_max = FALL_SPEED * 1.17
	rain_material.scale_min = 0.44
	rain_material.scale_max = 0.92
	rain_material.set_particle_flag(ParticleProcessMaterial.PARTICLE_FLAG_ALIGN_Y_TO_VELOCITY, true)
	rain_particles.process_material = rain_material
	add_child(rain_particles)
	pass


func update_visual(view_size: Vector2, pixel: float, _elapsed: float, intensity: float) -> void:
	var active := intensity > 0.01
	if active != rain_particles.emitting:
		rain_particles.emitting = active
		rain_particles.visible = active
	if not active:
		return
	scale = Vector2.ONE * pixel
	var grid := view_size / pixel
	if emission_area != grid:
		emission_area = grid
		# Offset the source upwind to cover the right edge at the waterline.
		var span := grid.x + grid.y * 0.46
		rain_material.emission_box_extents = Vector3(span * 0.5, 4.0, 1.0)
		rain_particles.position = Vector2(span * 0.5, -4.0)
		rain_particles.lifetime = (grid.y + 12.0) / FALL_SPEED * 1.24
		rain_particles.preprocess = rain_particles.lifetime
		rain_particles.visibility_rect = Rect2(-span * 0.5, -8.0, span, grid.y + 28.0)
	var density := (0.14 + intensity) * (grid.x * grid.y / 129600.0)
	rain_particles.amount_ratio = clampf(density, 0.1, 1.0)
	var mist := Color("bfdbff") if ThemeColor.is_dark_theme() else Color("f3fcff")
	rain_particles.modulate = Color(mist, intensity * 0.65)
	pass


static func make_rain_texture() -> ImageTexture:
	var image := Image.create(1, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		image.set_pixel(0, y, Color(1.0, 1.0, 1.0, 1.0 - y * 0.105))
	return ImageTexture.create_from_image(image)
