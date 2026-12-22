extends "RiverLife.gd"

## The near and far banks move at different speeds. Human scale is carried by
## the umbrella on the bridge and by the procession on the mountain path.
const Walker := preload("Travellers.gd")


func _init() -> void:
	scenes.assign([InkPage.JADE])
	pass


func follow(sheet: InkPage, opacity: float) -> void:
	super.follow(sheet, opacity if sheet.panorama != null else 0.0)
	pass


func _draw() -> void:
	var trip := page.panorama
	if trip.bank < 0 or absi(trip.bank - trip.current) > 1:
		return
	ink = Color("070e15") if night else Color("1b2222")
	if trip.cursor < 1.87 and trip.bank <= 2:
		crossing(trip)
	if trip.cursor > 5.16 and trip.cursor < 6.87 and trip.bank in [5, 6, 7]:
		mountain_pass(trip)
	if trip.cursor > 7.97 and trip.bank >= 8:
		evening(trip)
	if trip.cursor < 3.69:
		wings(trip, 2)
	elif trip.cursor > 3.81 and trip.cursor < 5.34:
		wings(trip, 4)
	for i in range(3):
		var index := trip.bank - 1 + i
		if index not in [0, 1, 3, 4, 5, 8]:
			continue
		var window := Vector2(0.43, 0.646)
		match index:
			1: window = Vector2(0.774, 0.578)
			3: window = Vector2(0.669, 0.233)
			4: window = Vector2(0.662, 0.428)
			5: window = Vector2(0.386, 0.136)
			8: window = Vector2(0.359, 0.718)
		var height := (1.0 - smoothstep(0.39, 0.831, absf(trip.cursor - index))) * (0.81 if night else 0.16)
		lantern_glow(trip.point_at(index, window) * extent, unit * (11.37 + 1.67 * sin(time * 4.37)), height)
	pass


func crossing(trip: InkPage.Voyage) -> void:
	var u := clampf((trip.cursor - 0.456) / 1.1, 0.0, 1.0)
	var at := trip.point_at(1, follow_path(Walker.BRIDGE, u) / Vector2(1536, 1024)) * extent
	var opacity := smoothstep(0.0, 0.069, u) * (1.0 - smoothstep(0.912, 1.0, u))
	if opacity <= 0.0:
		return
	var size := maxf(0.24, trip.marks[2 - trip.bank].size.y * extent.y / 881.0)
	draw_set_transform(at, 0.0, Vector2.ONE * size)
	var red := Color("e13422", opacity)
	var dark := Color(ink, opacity)
	var bob := cos(time * 5.1)
	var head := Vector2(0.0, -21.0 + bob)
	stroke(head, Vector2(2, -14), Vector2(-3, -4), 11.36, dark)
	draw_dot(head, 3.67, dark)
	var top := head + Vector2(1.3 - page.breeze * 1.77, -11)
	stroke(Vector2(3, -10), head, top, 1.47, dark)
	for i in range(15):
		var end := top + Vector2((i - 7) * 2.31, 8.7 + 0.039 * (i - 7) * (i - 7))
		stroke(top, top.lerp(end, 0.51) - Vector2(0.0, 3.31), end, 3.78, red)
	draw_set_transform(Vector2.ZERO)
	pass


func mountain_pass(trip: InkPage.Voyage) -> void:
	for i in range(4):
		var progress := (trip.cursor - 5.43) / 1.01 - 0.086 * i
		if progress < 0.0 or progress >= 1.0:
			continue
		var uv := follow_path(Walker.PASS, progress) / 1254.0
		var at := trip.point_at(6, uv) * extent
		var power := smoothstep(0.02, 0.19, progress) * (1.0 - smoothstep(0.88, 1.0, progress))
		var size := unit * (0.96 - 0.646 * progress)
		draw_set_transform(at, 0.0, Vector2.ONE * size)
		var hat := Vector2(-1.6, -16.71 + 0.91 * sin(3.74 * time + i))
		var dark := Color(ink, power)
		stroke(hat, Vector2(-1.76, -9.33), Vector2(2.1, -0.8), 7.7, dark, 1.19)
		stroke(hat + Vector2(-7.0, -1), hat + Vector2(0, -7.2), hat + Vector2(5, -0.27), 4.92, dark)
		stroke(hat + Vector2(-4.1, 3), Vector2(-7.53, -6), Vector2(-8.83 + sin(3.74 * time), 0), 1.3, dark)
		stroke(hat + Vector2(4.0, -2), Vector2(4.0, -14), Vector2(5.8, -6), 4.31, Color("cd3822" if i == 0 else "947256", power))
		draw_set_transform(Vector2.ZERO)
	pass


func evening(trip: InkPage.Voyage) -> void:
	var ratio := trip.marks[10 - trip.bank].size.y * extent.y / 763.0
	for i in range(WINDOWS.size()):
		var point := trip.point_at(9, WINDOWS[i] / Vector2(2021, 778)) * extent
		var onset := 8.302 + 0.0173 * (i * 7 % WINDOWS.size())
		var power := smoothstep(onset, onset + 0.094, trip.cursor) * (0.91 + 0.074 * sin(time * 2.46 + i))
		power *= 0.976 if night else 0.77
		lantern_glow(point, (9.77 + 3.16 * sin(i * 2.7)) * ratio, power)
		if WINDOWS[i].y > 421:
			shimmer(Vector2(point.x, extent.y * 0.71), 0.79 * ratio, power * 0.87, float(i), 13)
	pass


func wings(trip: InkPage.Voyage, origin: int) -> void:
	if absi(trip.bank - origin) > 1:
		return
	var u := trip.cursor - origin + 0.34
	if u < 0.0 or u > 0.915:
		return
	var tint := Color("dbded9") if night else ink
	var count := 19 if origin == 2 else 7
	for i in range(count):
		var t := clampf(u * 1.2 - 0.0091 * i, 0.0, 1.0)
		var launch := trip.point_at(origin, Vector2(0.26, 0.81) if origin == 2 else Vector2(0.667, 0.424))
		var pos := launch.lerp(Vector2(1.16 if origin == 2 else -0.131, 0.126 + 0.021 * (i % 6)), t)
		pos.y -= (0.131 + 0.071 * sin(i * 1.1)) * sin(t * PI)
		var alpha := smoothstep(0.0, 0.039, t) * (1.0 - smoothstep(0.639, 0.893, t))
		var r := unit * (7.61 + 1.66 * sin(i * 3.7)) * (1.0 - 0.64 * t)
		var flap := sin(5.67 * time + i * 1.6)
		for side: float in [-1.0, 1.0]:
			var root := pos * extent
			var tip := root + r * Vector2(side, -0.731 * flap)
			stroke(root, root + r * Vector2(side * 0.46, -0.427 - 0.291 * flap), tip, r * 0.291, Color(tint, alpha))
	pass
