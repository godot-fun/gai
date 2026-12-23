class_name PixelBuilding
extends "PixelCanvas.gd"

## The regular window grid, structural bands and rooftop all use the very same
## stepped silhouette. Geometry remains cached between profile and light changes.
var world_index := -2147483648
var block_x := 0.0
var pixel := 4.0
var building_width := 48.0
var building_height := 180.0
var elapsed := 0.0
var daylight := 0.0
var city_energy := 0.0
var body_opacity := 0.2
var distant := false
var profile: PixelBuildingProfile
var foreground: PixelCityLayer
var breathing := false
var lighting_tick := 0


func configure(new_profile: PixelBuildingProfile, new_pixel: float, width: float, height: float, day: float, energy: float, opacity: float) -> void:
	var rebuild := new_profile != profile or new_pixel != pixel or width != building_width or height != building_height
	rebuild = rebuild or daylight != day or energy != city_energy or body_opacity != opacity
	profile = new_profile
	world_index = profile.world_index
	pixel = new_pixel
	building_width = width
	building_height = height
	daylight = day
	city_energy = energy
	body_opacity = opacity
	distant = profile.distant
	if rebuild:
		queue_redraw()
	pass


func track_camera(scroll: float, clock: float) -> void:
	position.x = block_x - scroll
	elapsed = clock
	if breathing:
		var tick := floori(elapsed * 5.0 + world_index * 0.381)
		if tick != lighting_tick:
			queue_redraw()
			lighting_tick = tick
	pass


func building_body_color() -> Color:
	var shade := Color("0e102b") if distant else Color("131932")
	var sunlit := Color("30628c") if distant else Color("34597b")
	if profile != null and not distant:
		match profile.tint_variant:
			1:
				shade = Color("202450")
				sunlit = Color("497b97")
			2:
				shade = Color("292043")
				sunlit = Color("6b7990")
			3:
				shade = Color("13264a")
				sunlit = Color("2f7293")
	return Color(shade.lerp(sunlit, daylight), body_opacity)


func facade_edge_color(body: Color) -> Color:
	if ThemeColor.is_dark_theme():
		return Color(body, 0.0)
	return Color(body.lightened(0.72), body.a * 0.12)


func body_rects() -> Array[Rect2]:
	var result: Array[Rect2] = []
	var shape := profile.shape if profile != null else PixelBuildingProfile.Shape.SLAB
	if distant:
		result.append(Rect2(0.0, -building_height, building_width, building_height))
		return result
	var alignment := float((profile.setback_variant if profile != null else 1) - 1)
	match shape:
		PixelBuildingProfile.Shape.STEPPED:
			var upper_width := building_width * 0.68
			var upper_x := (building_width - upper_width) * (0.5 + alignment * 0.34)
			result.append(pixel_rect(0.0, -building_height * 0.72, building_width, building_height * 0.72))
			result.append(pixel_rect(upper_x, -building_height, upper_width, building_height * 0.28))
		PixelBuildingProfile.Shape.TWIN:
			var left_height := 0.84 + alignment * 0.05
			var right_height := 1.0 - alignment * 0.05
			result.append(pixel_rect(0.0, -building_height * 0.34, building_width, building_height * 0.34))
			result.append(pixel_rect(0.0, -building_height * left_height, building_width * 0.43, building_height * (left_height - 0.34)))
			result.append(pixel_rect(building_width * 0.57, -building_height * right_height, building_width * 0.43, building_height * (right_height - 0.34)))
		PixelBuildingProfile.Shape.CROWN:
			result.append(pixel_rect(0.0, -building_height * 0.92, building_width, building_height * 0.92))
			result.append(pixel_rect(building_width * 0.12, -building_height, building_width * 0.76, building_height * 0.08))
		PixelBuildingProfile.Shape.TOWER:
			var tower_width := 0.54 + float(profile.setback_variant) * 0.07
			result.append(pixel_rect(0.0, -building_height * 0.68, building_width, building_height * 0.68))
			result.append(pixel_rect(building_width * (1.0 - tower_width) * 0.5, -building_height, building_width * tower_width, building_height * 0.32))
		PixelBuildingProfile.Shape.TERRACED:
			var direction := -1.0 if profile.setback_variant == 0 else 1.0 if profile.setback_variant == 2 else 0.0
			result.append(pixel_rect(0.0, -building_height * 0.48, building_width, building_height * 0.48))
			result.append(pixel_rect(building_width * (0.10 + direction * 0.06), -building_height * 0.76, building_width * 0.80, building_height * 0.28))
			result.append(pixel_rect(building_width * (0.22 + direction * 0.10), -building_height, building_width * 0.56, building_height * 0.24))
		PixelBuildingProfile.Shape.NOTCHED:
			var notch_width := building_width * (0.18 + float(profile.setback_variant) * 0.05)
			result.append(pixel_rect(0.0, -building_height * 0.78, building_width, building_height * 0.78))
			result.append(pixel_rect(0.0, -building_height, (building_width - notch_width) * 0.5, building_height * 0.22))
			result.append(pixel_rect((building_width + notch_width) * 0.5, -building_height, (building_width - notch_width) * 0.5, building_height * 0.22))
		_:
			result.append(pixel_rect(0.0, -building_height, building_width, building_height))
	return result


## Query the exposed facade for sight lines and layout checks. The scene is
## composited once, so normal drawing can use native painter's order.
func visible_body_rects() -> Array[Rect2]:
	var result := body_rects()
	if not distant or foreground == null:
		return result
	for layer_occluder: Rect2 in foreground.body_occlusion_rectangles():
		# Reserve a fraction of a texel for the two float32 local/world transforms.
		var local_occluder := Rect2(layer_occluder.position - position, layer_occluder.size).grow(pixel / 1024.0)
		var remaining: Array[Rect2] = []
		for body_rect: Rect2 in result:
			remaining.append_array(subtract_rect(body_rect, local_occluder))
		result = remaining
		if result.is_empty():
			break
	return result


static func subtract_rect(source: Rect2, cut: Rect2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if not source.intersects(cut):
		result.append(source)
		return result
	var overlap := source.intersection(cut)
	if overlap.size.x <= 0.0 or overlap.size.y <= 0.0:
		result.append(source)
		return result
	append_rect_if_visible(result, Rect2(source.position, Vector2(source.size.x, overlap.position.y - source.position.y)))
	append_rect_if_visible(result, Rect2(Vector2(source.position.x, overlap.end.y), Vector2(source.size.x, source.end.y - overlap.end.y)))
	append_rect_if_visible(result, Rect2(Vector2(source.position.x, overlap.position.y), Vector2(overlap.position.x - source.position.x, overlap.size.y)))
	append_rect_if_visible(result, Rect2(Vector2(overlap.end.x, overlap.position.y), Vector2(source.end.x - overlap.end.x, overlap.size.y)))
	return result


static func append_rect_if_visible(rectangles: Array[Rect2], rectangle: Rect2) -> void:
	# Rounded intersection endpoints can leave zero-area slivers in float32.
	if rectangle.size.x >= 0.001 and rectangle.size.y >= 0.001:
		rectangles.append(rectangle)
	pass


func pixel_rect(x: float, y: float, width: float, height: float) -> Rect2:
	var left := snappedf(x, pixel)
	var top := snappedf(y, pixel)
	var right := snappedf(x + width, pixel)
	var bottom := snappedf(y + height, pixel)
	return Rect2(left, top, maxf(pixel, right - left), maxf(pixel, bottom - top))


func _draw() -> void:
	if profile == null:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * pixel)
	var color := building_body_color()
	var w := roundi(building_width / pixel)
	var h := roundi(building_height / pixel)
	if distant:
		box(0, -h, w, h, color)
		if profile.roof != PixelBuildingProfile.Roof.NONE:
			box(w / 3, -h - 2, maxi(1, w / 2), 2, color)
		if world_index % 4 == 0:
			box(w / 2, -h - 6, 1, 4, color)
		return
	breathing = false
	var bodies := body_rects()
	for body in bodies:
		var rect := Rect2i((body.position / pixel).round(), (body.size / pixel).round())
		draw_floor_group(rect, color)
	var roof := bodies[-1]
	draw_roof(roundi(roof.position.x / pixel), roundi(roof.position.y / pixel), roundi(roof.size.x / pixel), color)
	if h > 48 and w > 11 and posmod(world_index, 4) == 2:
		draw_sign(w - 4, -roundi(h * 0.43))
	pass


func draw_floor_group(rect: Rect2i, color: Color) -> void:
	var x := rect.position.x
	var y := rect.position.y
	var w := rect.size.x
	var h := rect.size.y
	var night := daylight < 0.5
	var side := maxi(1, roundi(w * (0.21 + 0.04 * profile.width_steps)))
	var east := profile.shadow_side == PixelBuildingProfile.ShadowSide.RIGHT
	var side_x := x + w - side if east else x
	var lit := color.lerp(Color("835094"), 0.28) if night else color.lerp(Color("ffe9bc"), 0.68)
	var glass := color.lerp(Color("4478b2"), 0.27) if night else color.lerp(Color("9ce4ff"), 0.49)
	var trim := color.lerp(Color("020920"), 0.49) if night else color.lerp(Color("194870"), 0.41)
	box(x, y, w, h, color)
	box(side_x, y, side, h, lit)
	box(x, y, w, 1, facade_edge_color(color))
	box(side_x, y, side, 1, lit.lightened(0.13))
	if profile.facade == PixelBuildingProfile.Facade.NARROW_COLUMNS:
		for column in range(x + 1, x + w - 1, 3):
			box(column, y + 2, 1, h - 2, glass)
	elif profile.facade == PixelBuildingProfile.Facade.WIDE_BANDS:
		for row in range(y + 2, y + h - 1, 4):
			box(x, row, w, 2, Color(trim, 0.65))
	elif profile.facade == PixelBuildingProfile.Facade.OFFSET_GRID and h > 9:
		box(x + 1, y + 1, w - 2, 2, glass)
		box(x + w - 2, y + 2, 1, h - 2, trim)
	var pitch := 3 if profile.facade == PixelBuildingProfile.Facade.GRID else 4
	var spacing := 4 if profile.facade == PixelBuildingProfile.Facade.WIDE_BANDS else 3
	var window_w := spacing - (1 if profile.facade != PixelBuildingProfile.Facade.NARROW_COLUMNS else 2)
	var window_h := 2 if profile.facade == PixelBuildingProfile.Facade.NARROW_COLUMNS else 1
	for row in range(y + 2, y + h - window_h, pitch):
		var floor_id := absi(row / pitch)
		if floor_id % profile.dark_floor_period() == profile.dark_floor_phase():
			box(x, row - 1, w, 1, Color(trim, 0.62))
			continue
		var offset := 1 if profile.facade == PixelBuildingProfile.Facade.OFFSET_GRID and floor_id % 2 else 0
		var strip := PixelCity.stable_random(world_index, row) > 0.87
		for col in range(x + 1 + offset, x + w - window_w, spacing):
			var key := world_index * 17027 + row * 47 + col
			var level := PixelCity.stable_random(key, 71)
			var side_pane := col >= side_x and col < side_x + side
			if not night:
				var pane := Color("fcf0cb") if side_pane else glass
				# Sunlit streaks travel diagonally across a curtain wall.
				var band := posmod(row - 2 * col + world_index * 13, 53)
				if band < 9 and not side_pane:
					pane = pane.lerp(Color("ffe8b3"), 0.78 if band < 3 else 0.32)
				elif level < 0.3:
					pane = trim
				box(col, row, window_w, window_h, Color(pane, 0.58 + 0.25 * level))
			elif strip or level < 0.24 + 0.19 * city_energy:
				var lamp := window_color(key, strip)
				var pulse := window_light_pulse(key)
				breathing = breathing or pulse < 1.0
				var intensity := 0.37 + 0.63 * PixelCity.stable_random(key, 23)
				box(col, row, window_w, window_h, Color(lamp, pulse * intensity))
			elif level < 0.69:
				box(col, row, window_w, window_h, glass)
	pass


func window_color(key: int, strip: bool) -> Color:
	var warmth := PixelCity.stable_random(key, 89)
	if profile.tint_variant == 3 or strip:
		return Color("61cbf5") if warmth < 0.72 else Color("b4e4ff")
	if warmth < 0.20:
		return Color("76c3fc")
	if warmth < 0.38:
		return Color("fa939b")
	return Color("ffd786") if warmth < 0.84 else Color("fff1c3")


func draw_roof(x: int, y: int, w: int, color: Color) -> void:
	var mid := x + w / 2
	var led := Color("ff6169") if daylight < 0.5 else Color("db6654")
	match profile.roof:
		PixelBuildingProfile.Roof.CAP:
			box(mid - w / 4, y - 2, maxi(1, w / 2), 2, color)
			box(mid - w / 4, y - 2, w / 2, 1, color.lightened(0.15))
		PixelBuildingProfile.Roof.ANTENNA:
			box(mid - 1, y - 3, 3, 3, color)
			box(mid, y - 9, 1, 6, color)
			dot(mid, y - 9, led)
			if daylight < 0.5:
				halo(mid, y - 9, 5.0, Color(led, 0.6))
		PixelBuildingProfile.Roof.WATER_TANK:
			box(mid - 2, y - 5, 5, 3, color)
			box(mid - 1, y - 6, 3, 1, color)
			box(mid - 1, y - 2, 1, 2, color)
			box(mid + 1, y - 2, 1, 2, color)
		PixelBuildingProfile.Roof.TWIN_MAST:
			box(mid - 2, y - 5, 1, 5, color)
			box(mid + 1, y - 7, 1, 7, color)
			box(mid - 2, y - 4, 4, 1, color)
			dot(mid + 1, y - 7, led)
	pass


## Small luminous pictograms stay legible at the scale of a single window.
func draw_sign(x: int, y: int) -> void:
	var symbol := posmod(floori(float(world_index) / 4.0), 4)
	var tint: Color = [Color("62eeff"), Color("ff628e"), Color("ffb55b"), Color("b898ff")][symbol]
	var panel := Color("1b244b")
	if daylight > 0.5:
		panel = panel.lerp(tint, 0.52)
		tint = Color("fffbdb")
	box(x - 3, y, 7, 14, panel)
	box(x - 3, y, 7, 1, tint)
	box(x - 3, y + 13, 7, 1, tint)
	match symbol:
		0:
			for i in 2:
				var mid := y + i * 5 + 4
				for row in range(-2, 3):
					var edge := 2 - absi(row)
					dot(x - edge, mid + row, tint)
					dot(x + edge, mid + row, tint)
		1:
			dot(x - 1, y + 4, tint)
			dot(x + 1, y + 4, tint)
			box(x - 2, y + 5, 5, 2, tint)
			box(x - 1, y + 7, 3, 1, tint)
			dot(x, y + 8, tint)
			box(x - 1, y + 10, 3, 1, tint)
		2:
			for i in 2:
				var col := x - 1 + i * 2
				box(col, y + 3, 1, 2, tint)
				dot(col - 1, y + 5, tint)
			box(x - 2, y + 7, 5, 2, tint)
			box(x - 1, y + 9, 3, 1, tint)
		_:
			for i in 3:
				segment(x - 2, y + 2 + 3 * i, x, y + 4 + 3 * i, tint)
				segment(x, y + 4 + 3 * i, x + 2, y + 2 + 3 * i, tint)
	if daylight < 0.5:
		halo(x, y + 7, 9.0, Color(tint, 0.49), 1.60)
	pass


func emits_window_light() -> bool:
	return not distant


## Only a small deterministic subset breathes.
func window_light_pulse(key: int) -> float:
	if PixelCity.stable_random(key, 97) > 0.07:
		return 1.0
	var duration := lerpf(3.8, 6.4, PixelCity.stable_random(key, 101))
	var phase := elapsed * TAU / duration + PixelCity.stable_random(key, 103) * TAU
	return 0.89 + 0.11 * sin(phase)
