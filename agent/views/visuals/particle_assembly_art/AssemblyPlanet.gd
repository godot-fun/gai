extends RefCounted

## Stylized geographic outlines. All coordinates and routes are illustrative,
## with no network lookup or dependence on the user's location.
const SHORES := [
	[
		Vector2(-168, 66), Vector2(-157, 72), Vector2(-124, 70), Vector2(-100, 75), Vector2(-89, 71),
		Vector2(-93, 61), Vector2(-79, 55), Vector2(-67, 61), Vector2(-53, 51), Vector2(-65, 44),
		Vector2(-73, 43), Vector2(-81, 33), Vector2(-80, 25), Vector2(-86, 30), Vector2(-97, 27),
		Vector2(-95, 19), Vector2(-87, 21), Vector2(-82, 9), Vector2(-77, 9), Vector2(-83, 7),
		Vector2(-95, 15), Vector2(-106, 21), Vector2(-115, 31), Vector2(-124, 43), Vector2(-125, 52),
		Vector2(-140, 59), Vector2(-152, 61), Vector2(-162, 56), Vector2(-157, 63),
	],
	[
		Vector2(-74, 12), Vector2(-60, 8), Vector2(-48, 1), Vector2(-36, -6), Vector2(-41, -19),
		Vector2(-50, -27), Vector2(-58, -37), Vector2(-66, -55), Vector2(-73, -51), Vector2(-75, -34),
		Vector2(-70, -18), Vector2(-81, -6), Vector2(-78, 4),
	],
	[Vector2(-73, 78), Vector2(-45, 83), Vector2(-18, 77), Vector2(-23, 66), Vector2(-45, 60), Vector2(-58, 67)],
	[
		Vector2(-17, 15), Vector2(-7, 32), Vector2(12, 37), Vector2(20, 32), Vector2(32, 31),
		Vector2(37, 19), Vector2(44, 11), Vector2(51, 11), Vector2(42, -2), Vector2(39, -13),
		Vector2(33, -26), Vector2(26, -34), Vector2(18, -34), Vector2(11, -17), Vector2(11, 2),
		Vector2(2, 6), Vector2(-12, 6),
	],
	[
		Vector2(-10, 36), Vector2(-9, 43), Vector2(0, 44), Vector2(-5, 48), Vector2(8, 54),
		Vector2(19, 55), Vector2(7, 61), Vector2(21, 70), Vector2(33, 71), Vector2(37, 65),
		Vector2(48, 69), Vector2(66, 68), Vector2(88, 76), Vector2(103, 73), Vector2(111, 71),
		Vector2(130, 73), Vector2(147, 70), Vector2(174, 67), Vector2(179, 63), Vector2(164, 58),
		Vector2(158, 50), Vector2(155, 61), Vector2(139, 56), Vector2(135, 46), Vector2(126, 40),
		Vector2(128, 35), Vector2(121, 39), Vector2(123, 30), Vector2(117, 24), Vector2(108, 20),
		Vector2(104, 10), Vector2(98, 16), Vector2(100, 5), Vector2(104, 1), Vector2(96, 6),
		Vector2(92, 22), Vector2(87, 21), Vector2(77, 8), Vector2(68, 24), Vector2(57, 25),
		Vector2(52, 28), Vector2(56, 17), Vector2(45, 13), Vector2(36, 29), Vector2(26, 38),
		Vector2(35, 42), Vector2(23, 42), Vector2(20, 37), Vector2(12, 44), Vector2(15, 37),
		Vector2(7, 42), Vector2(-2, 38),
	],
	[
		Vector2(113, -22), Vector2(124, -15), Vector2(133, -13), Vector2(138, -17), Vector2(144, -10),
		Vector2(154, -27), Vector2(149, -37), Vector2(138, -35), Vector2(132, -31), Vector2(115, -34),
	],
	[Vector2(47, -13), Vector2(51, -15), Vector2(47, -26), Vector2(43, -22)],
	[Vector2(130, 31), Vector2(141, 42), Vector2(145, 44), Vector2(140, 36)],
	[Vector2(96, 6), Vector2(108, -6), Vector2(115, -8), Vector2(106, -8), Vector2(99, 0)],
	[Vector2(109, 0), Vector2(117, 7), Vector2(120, 1), Vector2(116, -4), Vector2(110, -3)],
	[Vector2(-8, 51), Vector2(-5, 58), Vector2(1, 53), Vector2(1, 50)],
	[Vector2(168, -34), Vector2(179, -38), Vector2(169, -47), Vector2(166, -45)],
]
const HUBS := [
	Vector2(116, 40), Vector2(139, 36), Vector2(103, 1), Vector2(78, 22), Vector2(37, 55),
	Vector2(2, 49), Vector2(31, 30), Vector2(18, -34), Vector2(-46, -23), Vector2(-74, 41),
	Vector2(-122, 38), Vector2(151, -34),
]
const ROUTES := [[0, 1], [1, 10], [0, 2], [2, 11], [3, 5], [4, 9], [5, 6], [6, 7], [7, 8], [8, 9], [10, 9], [2, 3]]


static func sphere(ll: Vector2) -> Vector3:
	var xy := ll * PI / 180.0
	return Vector3(sin(xy.x) * cos(xy.y), sin(xy.y), cos(xy.x) * cos(xy.y))


static func point(p: Vector3, weight: float) -> Dictionary:
	return {"point": p, "weight": weight}


static func globe() -> Array:
	var shorelines: Array[PackedVector2Array] = []
	for land: Array in SHORES:
		shorelines.append(PackedVector2Array(land))
	var land_points := PackedVector3Array()
	for i in range(7200):
		var lat := rad_to_deg(asin((i + 0.5) / 3600.0 - 1.0))
		var ll := Vector2(fposmod(i * 137.50776, 360.0) - 180.0, lat)
		for coast in shorelines:
			if Geometry2D.is_point_in_polygon(ll, coast):
				land_points.append(sphere(ll))
				break
	var points: Array = []
	for i in range(1540):
		var index := floori(i * land_points.size() / 1540.0)
		points.append(point(land_points[index] * 0.808, 1.28))
	for i in range(510):
		var ll := Vector2(fposmod(i * 137.50776, 360.0), rad_to_deg(asin((i + 0.5) / 255.0 - 1.0)))
		points.append(point(sphere(ll) * 0.796, 0.37))
	for i in range(240):
		var ll := Vector2(i * 6.0, 30.0 * (floori(i / 60.0) - 1.5))
		points.append(point(sphere(ll) * 0.814, 0.61))
	for cloud in range(8):
		for i in range(30):
			var t := float(i) / 29.0
			var ll := Vector2(47.0 * cloud + 66.0 * t, 38.0 * sin(3.9 * cloud) + 9.0 * sin(4.9 * t + cloud) + 1.8 * sin(i * 2.4))
			points.append(point(sphere(ll) * 0.853, 0.76))
	for i in range(110):
		var offset := Vector2.from_angle(i * 2.4) * (0.71 + fposmod(i * 1.7, 2.73))
		points.append(point(sphere(HUBS[i % HUBS.size()] + offset) * 0.819, 1.42))
	for route: Array in ROUTES:
		var a := sphere(HUBS[route[0]])
		var b := sphere(HUBS[route[1]])
		for i in range(30):
			var t := float(i) / 29.0
			var p := a.slerp(b, t) * (0.815 + 0.238 * sin(PI * t))
			points.append(point(p, 0.85))
	return points
