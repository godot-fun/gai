extends Node2D

## Small silhouettes on either side of the goban. All distances are relative
## to the available sky so the scene can be omitted on narrow windows.
const LEAF := preload("res://agent/views/visuals/go_board/Ginkgo.gdshader")
var wind := ShaderMaterial.new()
var size: Vector2
var room: float
var portrait: float
var clock: float
var gold: Color
var daylight: bool
var span_unit: float
var skiff := Vector3.ZERO


func _ready() -> void:
	var leaves := MultiMesh.new()
	leaves.mesh = QuadMesh.new()
	leaves.transform_format = MultiMesh.TRANSFORM_2D
	leaves.instance_count = 28
	for index in range(leaves.instance_count):
		leaves.set_instance_transform_2d(index, Transform2D.IDENTITY)
	var grove := MultiMeshInstance2D.new()
	grove.multimesh = leaves
	wind.shader = LEAF
	grove.material = wind
	add_child(grove)
	pass


func update_scene(view: Vector2, margin: float, vertical: float, phase: float, tint: Color, light: bool) -> void:
	size = view
	room = margin
	portrait = vertical
	clock = phase
	gold = tint
	daylight = light
	span_unit = minf(size.y, room * 2.3)
	var unit := span_unit * 0.00147
	var x := size.x - room * (0.41 + 0.045 * sin(clock * 0.13))
	var y := size.y * (0.786 + portrait * 0.063) + unit * sin(clock * 1.4)
	skiff = Vector3(x, y, unit) if room >= size.y * 0.11 else Vector3.ZERO
	wind.set_shader_parameter("view_size", size)
	wind.set_shader_parameter("phase", clock)
	wind.set_shader_parameter("daylight", daylight)
	queue_redraw()
	pass


func _draw() -> void:
	if room < size.y * 0.11 or span_unit <= 0.0:
		return
	draw_flight()
	draw_skiff()
	pass


## Stagger the wing beats and vary size across a loose V. Silhouettes darken
## as they cross the moon and disappear into the cloud behind the board.
func draw_flight() -> void:
	var moon := Vector2(room * 0.53, size.y * (0.317 - portrait * 0.179))
	var progress := fposmod(clock * 0.039 + 0.16, 1.0)
	var altitude := moon.y + size.y * (0.023 - 0.17 * progress) * (1.0 - 0.6 * portrait)
	for index in range(7):
		var rank := float((index + 1) >> 1)
		var row := rank if index % 2 == 0 else -rank
		var x := (progress * 1.85 - 0.34) * room - span_unit * rank * 0.055
		var y := altitude + span_unit * (row * 0.024 + 0.006 * sin(index + clock * 0.6))
		var center := Vector2(x, y)
		var fade := smoothstep(0.0, 0.1, x / room) * (1.0 - smoothstep(0.84, 1.04, x / room))
		if fade <= 0.0:
			continue
		var shade := 1.0 - smoothstep(0.078, 0.105, center.distance_to(moon) / span_unit)
		var color := Color(gold.lerp(Color("18272b"), shade), fade * 0.94)
		var span := span_unit * (0.019 - rank * 0.002)
		var flap := 0.63 * sin(clock * (3.2 + 0.12 * index) + index * 1.8)
		draw_set_transform(center, -0.12 + 0.07 * sin(clock + index), Vector2.ONE * span)
		var wing := PackedVector2Array([
			Vector2(-0.94, -0.18 - flap * 0.48), Vector2(-0.49, -0.23 - flap * 0.22),
			Vector2(-0.05, -0.04), Vector2(0.31, -0.39 - flap * 0.22),
			Vector2(0.85, -0.52 - flap * 0.43), Vector2(0.37, -0.24 - flap * 0.21),
			Vector2(0.13, 0.04), Vector2(-0.1, 0.12), Vector2(-0.54, -0.11 - flap * 0.22),
		])
		draw_colored_polygon(wing, color)
		wing.append(wing[0])
		draw_polyline(wing, Color(color, fade * 0.58), 0.055, true)
		draw_line(Vector2(-0.44, 0.14), Vector2(0.62, -0.07), color, 0.09, true)
	draw_set_transform(Vector2.ZERO)
	pass


## The lake shader reflects the hull and lantern using the same wind as the moon.
func draw_skiff() -> void:
	var unit := skiff.z
	var position_on_water := Vector2(skiff.x, skiff.y)
	var hull := Color("184346") if daylight else Color("070f15")
	var lamp := Color("db7627") if daylight else Color("ffb74f")
	draw_set_transform(position_on_water, 0.0, Vector2.ONE * unit)
	var stroke := sin(clock * 1.42)
	var blade := Vector2(48.0 + 7.0 * stroke, 3.0 + 3.0 * cos(clock * 1.42))
	for i in range(3):
		var t := fposmod(clock * 0.226 + float(i) / 3.0, 1.0)
		var wake := Vector2(53.0 + 13.0 * t, 4.0 + 8.0 * t)
		draw_line(wake - Vector2.RIGHT * (7.0 + 12.0 * t), wake + Vector2.RIGHT * t * 23.0, Color(gold, 0.31 * sin(t * PI)), 0.95, true)
	draw_set_transform(position_on_water, 0.021 * sin(clock * 0.93), Vector2.ONE * unit)
	var rail := PackedVector2Array([Vector2(-47, -12), Vector2(-32, -7), Vector2(-14, -5), Vector2(15, -5), Vector2(35, -7), Vector2(45, -11)])
	var body := rail.duplicate()
	body.append_array(PackedVector2Array([Vector2(32, -1), Vector2(-30, 0), Vector2(-40, -4)]))
	draw_colored_polygon(body, hull)
	draw_polyline(rail, Color(gold, 0.88), 1.3, true)
	draw_polyline(PackedVector2Array([Vector2(-37, -6), Vector2(-22, -3), Vector2(8, -2.4), Vector2(34, -4.5)]), Color(gold, 0.39), 0.55, true)
	var roof := PackedVector2Array([
		Vector2(-12, -5), Vector2(-11, -12), Vector2(-9, -16), Vector2(-5, -19), Vector2(-1, -20),
		Vector2(15, -19), Vector2(19, -18), Vector2(22, -15), Vector2(25, -5),
	])
	draw_colored_polygon(roof, hull)
	draw_polyline(roof, Color(gold, 0.76), 1.0, true)
	for i in range(4):
		var a := Vector2(-2.0 + 4.9 * i, -5.8)
		draw_arc(a, 8.9, PI * 1.04, TAU, 20, Color(gold, 0.53 if i == 0 else 0.26), 0.58, true)
	draw_line(Vector2(-6, -18), Vector2(18, -17), Color(gold, 0.39), 0.62, true)
	# The helmsman leans into the sweep of the oar.
	var neck := Vector2(31.0 + 1.9 * stroke, -24.0)
	var robe := PackedVector2Array([Vector2(25, -6), neck + Vector2(-3, 3), neck, neck + Vector2(3, 2), Vector2(37, -7)])
	draw_colored_polygon(robe, hull)
	draw_line(robe[0], robe[1], Color(gold, 0.61), 0.85, true)
	draw_circle(neck, 3.3, hull, true, -1.0, true)
	var hat := PackedVector2Array([neck + Vector2(-7, -1), neck + Vector2(-1, -6), neck + Vector2(7, -2)])
	draw_colored_polygon(hat, hull)
	draw_polyline(hat, Color(gold, 0.85), 1.05, true)
	draw_line(hat[0], hat[2], Color(gold, 0.42), 0.58, true)
	draw_line(neck + Vector2(-1, 5), Vector2(30, -7), Color(gold, 0.32), 0.69, true)
	var grip := neck + Vector2(6, 5)
	draw_line(neck + Vector2(0, 3), grip, hull, 3.4, true)
	draw_line(grip.lerp(blade, -0.22), blade, hull, 1.8, true)
	draw_line(grip, blade, Color(gold, 0.66), 0.6, true)
	draw_line(blade - Vector2(4, 0), blade + Vector2(7, 0), Color(gold, 0.46), 1.1, true)
	draw_line(Vector2(-21, -6), Vector2(-23, -30), hull, 1.8, true)
	draw_line(Vector2(-29, -28), Vector2(-20, -28), gold, 1.1, true)
	draw_line(Vector2(-27, -28), Vector2(-27, -23), gold, 0.9, true)
	var lantern := Vector2(-27, -20)
	for i in range(24, 0, -1):
		draw_circle(lantern, float(i), Color(lamp, 0.048 * (1.0 - float(i) / 24.0)), true, -1.0, true)
	draw_line(lantern + Vector2.DOWN * 3.0, lantern + Vector2(0.7 * stroke, 7.5), lamp, 0.56, true)
	draw_circle(lantern, 3.3, lamp, true, -1.0, true)
	draw_circle(lantern, 2.35, Color("fff3c5"), true, -1.0, true)
	for direction: float in [-1.0, 1.0]:
		var cap := lantern + Vector2.DOWN * direction * 2.98
		draw_line(cap - Vector2.RIGHT * 1.81, cap + Vector2.RIGHT * 1.81, hull, 0.89, true)
	draw_set_transform(Vector2.ZERO)
	pass
