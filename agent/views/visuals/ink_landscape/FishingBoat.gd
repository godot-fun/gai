extends "Brush.gd"

## Render one live impression of the vessel on transparent paper. The river
## samples it twice, once directly and once along a displaced reflection ray.
const InkPage := preload("InkPage.gd")
const Vessel := preload("Vessel.gd")
const STUDIO := Vector2i(192, 120)
const KEEL := Vector2(96, 106)
const OVERSAMPLE := 3

var time := 0.0
var season := InkPage.SUMMER
var studio: SubViewport
var vessel: Vessel
var owner_page: InkPage
var waterline := Vector4.ZERO


func _ready() -> void:
	super._ready()
	studio = SubViewport.new()
	studio.disable_3d = true
	studio.transparent_bg = true
	studio.size = STUDIO * OVERSAMPLE
	studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
	studio.gui_disable_input = true
	add_child(studio)
	vessel = Vessel.new()
	vessel.position = KEEL * OVERSAMPLE
	vessel.scale = Vector2.ONE * OVERSAMPLE
	studio.add_child(vessel)
	pass


func drift(extent: Vector2, seconds: float, opacity: float, page: InkPage) -> void:
	time = seconds - page.stillness
	season = page.season
	var unit := minf(extent.x / 1076.0, extent.y / 738.0)
	var travel := clampf(page.time_of_day() / InkPage.SECONDS, 0.0, 1.0)
	var x := 0.529 + 0.034 * sin(time * 0.093)
	var y := 0.802
	match season:
		InkPage.SPRING:
			x = 0.594 - 0.203 * travel + 0.0018 * sin(time * 1.46)
			y = 0.806 + 0.032 * travel
			unit *= 0.94 + 0.09 * travel
		InkPage.AUTUMN:
			var keel := InkPage.ferry_course(travel)
			x = keel.x
			y = keel.y
			unit *= 1.16 - 0.29 * travel
		InkPage.WINTER:
			x = 0.465 + 0.011 * sin(time * 0.14)
			y = 0.818
			unit *= 1.04
		InkPage.MOON_RIVER:
			x = 0.784 - 0.42 * travel
			y = 0.754 + 0.046 * travel
			unit *= 1.17 + 0.14 * travel
		InkPage.JADE:
			if page.panorama != null:
				x = 0.69 - 0.323 * travel + 0.067 * sin(3.97 * page.panorama.cursor)
				y = 0.832 + 0.032 * cos(3.61 * page.panorama.cursor)
				unit *= 1.03 + 0.069 * sin(0.089 * page.age)
			else:
				x = 0.798 - 0.467 * travel
				y = 0.826 + 0.038 * travel
				unit *= 0.81 + 0.11 * travel
	scale = Vector2.ONE * maxf(unit, 0.25)
	position = Vector2(extent.x * x, extent.y * y + 1.1 * unit * sin(time * 1.72))
	self_modulate.a = opacity
	visible = page.has_vessel() and opacity > 0.002 and extent.x >= 200.0 and extent.y >= 150.0
	if owner_page != page:
		if is_instance_valid(owner_page):
			owner_page.wash.set_shader_parameter("ship_strength", 0.0)
			owner_page.wash.set_shader_parameter("ship", null)
		owner_page = page
		if page.has_vessel():
			page.wash.set_shader_parameter("ship", studio.get_texture())
	if not visible:
		studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
		page.wash.set_shader_parameter("ship_strength", 0.0)
		return
	studio.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	var center := position / extent
	var pitch := scale / extent
	waterline = Vector4(center.x, center.y, pitch.x, pitch.y)
	page.wash.set_shader_parameter("ship_at", waterline)
	page.wash.set_shader_parameter("ship_strength", opacity)
	vessel.time = time
	vessel.season = season
	vessel.gust = page.gust(center - Vector2(0.0, 0.064))
	vessel.quiet = page.quiet
	vessel.bite = (page.time_of_day() - 16.31) * page.day_length / InkPage.SECONDS
	vessel.queue_redraw()
	pass
