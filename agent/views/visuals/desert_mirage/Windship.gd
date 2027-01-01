extends Node2D

## A backlit dhow carried by the hot air. The three sails share a subdivided
## mesh. The hull, lines, flags and lanterns are drawn at the same scale.
const SILK := preload("res://agent/views/visuals/desert_mirage/Silk.gdshader")
const SIZE := Vector2i(256, 224)
const ORIGIN := Vector2(128.0, 168.0)
const SCALE := 4
const INK := Color(0.038, 0.027, 0.081)
const WOOD := Color(0.19, 0.065, 0.081)
const EDGE := Color(0.89, 0.286, 0.043)
const LAMP := Color(1.0, 0.87, 0.42)
const SAFFRON := Color(0.97, 0.54, 0.086)
# Mast foot, length and rake in radians. Draw the mainsail last.
const RIG := [Vector4(-58, -18, 65, 0.23), Vector4(57, -28, 77, 0.215), Vector4(-5, -17, 117, 0.138)]

var sails: Array[ShaderMaterial] = []
var time := 0.0
var breeze := 0.0


func setup(parent: Node) -> ViewportTexture:
	var plate := SubViewport.new()
	plate.name = "Windship"
	plate.size = SIZE * SCALE
	plate.disable_3d = true
	plate.transparent_bg = true
	plate.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(plate)
	plate.add_child(self)
	position = ORIGIN * SCALE
	scale = Vector2.ONE * SCALE
	var cloth := PlaneMesh.new()
	cloth.orientation = PlaneMesh.FACE_Z
	cloth.size = Vector2.ONE
	cloth.subdivide_width = 31
	cloth.subdivide_depth = 55
	for i in RIG.size():
		var mast: Vector4 = RIG[i]
		var sail := MeshInstance2D.new()
		sail.mesh = cloth
		sail.position = Vector2(mast.x, mast.y)
		sail.rotation = mast.w
		sail.scale = Vector2(mast.z * 1.06, mast.z)
		var fabric := ShaderMaterial.new()
		fabric.shader = SILK
		fabric.set_shader_parameter("rig", float(RIG.size() - i - 1))
		sail.material = fabric
		add_child(sail)
		sails.append(fabric)
	return plate.get_texture()


func pose(seconds: float, travel: float, pressure: float) -> void:
	time = seconds
	breeze = travel
	for fabric in sails:
		fabric.set_shader_parameter("wind", Vector3(time, travel, pressure))
	queue_redraw()
	(get_parent() as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
	pass


func _draw() -> void:
	for i in RIG.size():
		var mast: Vector4 = RIG[i]
		var root := Vector2(mast.x, mast.y)
		var pole := Vector2.UP.rotated(mast.w)
		var tip := root + pole * mast.z
		draw_line(root - pole * 28.0, tip + pole * 11.5, INK, 2.0)
		draw_line(root - pole * 18.0 + Vector2.RIGHT, tip + pole * 11.0 + Vector2.RIGHT, EDGE, 0.72)
		draw_circle(tip + pole * 11.8, 1.9, SAFFRON)
		var lead := root + Vector2(-0.62 * 1.06 * mast.z, 0.0).rotated(mast.w)
		draw_line(lead, root + Vector2(-40.0, 16.0), INK, 1.3)
		var brace := Vector2(-119, -35) if i == 0 else Vector2(90, -22)
		rope(tip, brace, 4.0, 1.0)
		if i == 2:
			rope(tip, Vector2(-111,-25), 9.0, 0.91)
			rope(tip, Vector2(75,-16), 1.0, 0.83)
		pennant(tip + pole * 10.0, 0.59 if i != 2 else 1.0)
	hull()
	lantern(Vector2(-94, -10), 22.0)
	lantern(Vector2(-48, 6), 16.0)
	lantern(Vector2(8, 12), 25.0)
	lantern(Vector2(38, 9), 13.0)
	lantern(Vector2(81, -10), 26.0)
	pass


func pennant(start: Vector2, length_scale: float) -> void:
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in 33:
		var t := i / 32.0
		var lift := sin(t * 7.7 - time * 3.7 - breeze) + 0.41 * sin(t * 16.2 - time * 6.8 - breeze)
		var point := start + length_scale * Vector2(t * 64.0, 4.4 * t + lift * (6.7 * t + 1.2))
		upper.append(point)
		lower.append(point + Vector2(0.0, length_scale * (7.0 - 6.7 * t)))
	lower.reverse()
	draw_colored_polygon(upper + lower, Color(0.72, 0.066, 0.031))
	draw_polyline(upper, SAFFRON, 1.1)
	pass


func rope(a: Vector2, b: Vector2, slack: float, width: float) -> void:
	var path := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		path.append(a.lerp(b, t) + Vector2.DOWN * (4.0 * slack * t * (1.0 - t)))
	draw_polyline(path, INK, width)
	pass


func lantern(start: Vector2, drop: float) -> void:
	var sway := 0.128 * sin(time * 1.8 + start.x * 0.053) + 0.044 * sin(time * 3.45)
	var end := start + Vector2.DOWN.rotated(sway - 0.145) * drop
	draw_line(start, end, INK, 1.1)
	draw_line(end, end + Vector2(1.0, 8.0), EDGE, 1.2)
	draw_circle(end, 3.6, WOOD)
	draw_circle(end, 2.85, SAFFRON)
	draw_circle(end, 1.91, LAMP)
	pass


func hull() -> void:
	# Aft cabin, canopy, steps and railing.
	draw_rect(Rect2(43, -28, 38, 18), INK)
	draw_colored_polygon([Vector2(38,-28), Vector2(48,-35), Vector2(75,-37),
		Vector2(86,-30), Vector2(75,-28)], WOOD)
	draw_line(Vector2(39,-28), Vector2(84,-30), SAFFRON, 1.65)
	for i in 6:
		draw_rect(Rect2(46 + i * 6, -25, 3.5, 6), LAMP if i % 3 == 0 else EDGE)
	for i in 24:
		var x := -78.0 + 6.4 * i
		var y := -8.5 - 0.0013 * x * x
		draw_line(Vector2(x,y), Vector2(x,y+8.0), INK, 1.06)
		draw_line(Vector2(x,y), Vector2(x + 6.5,y - 0.016*x), INK, 1.24)
	var rim := PackedVector2Array([Vector2(-117,-33),Vector2(-93,-20),Vector2(-68,-10),
		Vector2(-34,-5),Vector2(10,-5),Vector2(54,-12),Vector2(83,-18),Vector2(99,-29)])
	var keel := PackedVector2Array([Vector2(89,-9),Vector2(64,5),Vector2(36,14),
		Vector2(-25,15),Vector2(-56,10),Vector2(-83,-1),Vector2(-100,-15)])
	draw_colored_polygon(rim + keel, INK)
	draw_polyline(rim, WOOD, 6.0)
	draw_polyline(rim, SAFFRON, 1.7)
	draw_polyline(keel, EDGE, 1.5)
	draw_polyline([Vector2(-92,-11),Vector2(-69,0),Vector2(-25,9),Vector2(30,8),Vector2(78,-8)], WOOD, 2.6)
	for i in 18:
		var x := -72.0 + 8.3 * i
		var y := 2.8 - 0.00151 * x * x
		draw_circle(Vector2(x,y), 1.75, LAMP if i % 4 == 0 else SAFFRON)
	draw_polyline([Vector2(-97,-15), Vector2(-119,-36), Vector2(-118,-42), Vector2(-112,-40)], INK, 3.1)
	draw_circle(Vector2(-113,-39), 1.7, LAMP)
	rope(Vector2(-65,7),Vector2(10,15),12.0,1.15)
	rope(Vector2(10,15),Vector2(65,6),10.0,1.15)
	pass
