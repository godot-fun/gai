extends Node2D

## Draw the current flowers on the ground beside the dog.
const COLORS := [Color("fff2bd"), Color("ffab49"), Color("ff879a"), Color("9cbfff"), Color("d5a0fa")]
const INK := Color("562d27")
const LEAF := Color("349973")
const LIME := Color("92d86c")
const LIGHT := Color("fffbe6")
const HONEY := Color("ffc849")
const MAX_FLOWERS := 5
const SPACING := 1.89
const HALF_WIDTH := 1.15 # Petals at full sway, including the white rim.
const RELEASE := preload("ShibaMotion.gd").SET_DOWN + 0.42
const FLIGHT := 0.37
const OPEN := 0.44

var flowers := 0
var growing := false
var age := 0.0
var plot := Vector2.ZERO
var anchored_bounds := Vector2.ZERO
var anchor_x := 0.0
var unit := 0.0
var visible_count := 0
var alpha := 0.0
var growth := 0.0
var flight := 0.0
var seal := Vector2.ZERO
var seed_layer := Node2D.new()


func _init() -> void:
	# Only the seed travels in front of the actor. The bed remains behind it.
	add_child(seed_layer)
	seed_layer.z_index = 2
	seed_layer.draw.connect(draw_seed)
	seed_layer.visible = false
	pass


func show_flowers(count: int, animate_bloom: bool = false) -> void:
	flowers = count
	growing = animate_bloom
	seed_layer.visible = false
	growth = 0.0
	flight = 0.0
	seal = Vector2.INF
	age = 0.0
	anchored_bounds = Vector2.ZERO
	pass


## Allocate the gap on the roomier side, in the same ground plane as the
## paws. On a square preview reduce the flowers before sacrificing space.
func advance(delta: float, rect: Rect2, bounds: Vector2, delivery_age: float = -1.0) -> void:
	age += delta
	var was_drawn := alpha > 0.0
	alpha = 0.0
	if flowers > 0 and rect.size.x > 0.0:
		alpha = smoothstep(0.02, 0.34, age)
		if not growing:
			alpha *= 1.0 - smoothstep(1.89, 2.84, age)
	if alpha <= 0.0:
		seed_layer.visible = false
		if was_drawn:
			queue_redraw()
		return
	if growing:
		# A queued run can finish in the middle of a jump. Sync to the
		# actual set-down rather than the time the agent reported success.
		var t := delivery_age - RELEASE if delivery_age >= 0.0 else age
		flight = clampf(t/FLIGHT, 0.0, 1.0)
		growth = smoothstep(FLIGHT, FLIGHT+OPEN, t)
		seed_layer.visible = t > 0.0 and t < FLIGHT
		if seed_layer.visible:
			seed_layer.queue_redraw()
	var edge := rect.size.x
	if bounds == anchored_bounds:
		if not growing:
			alpha *= 1.0 - smoothstep(0.02,0.22,absf(rect.get_center().x-anchor_x)/edge)
		if was_drawn or alpha > 0.0:
			queue_redraw()
		return
	var direction := -1.0 if rect.get_center().x >= bounds.x*0.5 else 1.0
	var room := rect.get_center().x if direction < 0.0 else bounds.x - rect.get_center().x
	room -= edge*0.355 + 3.0
	unit = minf(edge*0.065, room*0.46)
	visible_count = clampi(1 + floori((room/maxf(1.0,unit) - 2.0*HALF_WIDTH)/SPACING), 1, mini(MAX_FLOWERS, flowers))
	if edge < 160.0:
		visible_count = mini(2,visible_count)
		unit = maxf(7.5,unit)
	var span := (visible_count-1)*SPACING
	unit = minf(unit, room/(HALF_WIDTH*2.0 + span))
	if unit < 4.0:
		seed_layer.visible = false
		alpha = 0.0
		queue_redraw()
		return
	var target := rect.position.y + edge*0.868
	plot = Vector2(rect.get_center().x + direction*(0.355*edge + unit*(HALF_WIDTH + 0.5*span)), target)
	anchor_x = rect.get_center().x
	anchored_bounds = bounds
	queue_redraw()
	pass


func flower_base(i: int) -> Vector2:
	var inward := signf(anchor_x-plot.x)
	return plot + Vector2(inward*(i-(visible_count-1)*0.5)*SPACING, 0.073*sin(i*3.81))*unit


func draw_seed() -> void:
	var end := flower_base(visible_count-1)
	var from := seal if seal.is_finite() else end + Vector2(0.73*signf(anchor_x-plot.x),-2.82)*unit
	var height := minf(1.18*unit, 0.26*from.distance_to(end))
	for i in range(4,-1,-1):
		var u := flight - 0.052*i
		if u <= 0.0:
			continue
		# Slide clear of the lowered muzzle before the seed bounces.
		var sweep := u*(1.56-0.56*u)
		var pos := from.lerp(end, sweep) + Vector2.UP*6.75*u*u*(1.0-u)*height
		var radius := unit*(0.27 - 0.046*i)*smoothstep(0.0,0.13,u)
		if i == 0:
			seed_layer.draw_circle(pos, radius*1.19, LIGHT, true, -1, true)
			seed_layer.draw_circle(pos, radius*0.98, INK, true, -1, true)
		seed_layer.draw_circle(pos, radius*0.82, HONEY, true, -1, true)
		seed_layer.draw_circle(pos-Vector2.ONE*radius*0.21, radius*0.25, LIGHT, true, -1, true)
	pass


func _draw() -> void:
	if alpha <= 0.0:
		return
	for i in visible_count:
		var number := flowers-visible_count+i
		var delay := (visible_count-1-i)*0.044
		var grow := growth if growing and i == visible_count-1 else smoothstep(delay, 0.265+delay, age)
		if grow > 0.0:
			bloom(flower_base(i), number, grow)
	pass


func bloom(base: Vector2, number: int, grow: float) -> void:
	var height := (2.18 + 0.56*sin(number*2.4))*unit*grow
	var bend := 0.17*sin(age*2.58+1.7*number)
	var sway := (0.13*cos(1.78*number) + bend)*unit*grow
	var tip := base + Vector2(sway, -height)
	var width := maxf(1.0, unit*0.125)
	var stem := Color(LEAF, alpha)
	var rim := Color(LIGHT, alpha)
	draw_set_transform(base, 0.0, Vector2(1.0,0.25))
	draw_circle(Vector2.ZERO, unit*0.98, Color(INK,0.25*alpha), true,-1,true)
	draw_circle(Vector2.UP*unit*0.17, unit*0.79, Color(LEAF.darkened(0.32),alpha), true,-1,true)
	draw_circle(Vector2.UP*unit*0.34, unit*0.71, stem, true,-1,true)
	draw_set_transform(Vector2.ZERO)
	if height < width:
		return
	# A shallow S-curve flexes from the root. Both leaves grow out from
	# points on that same curve, even as the head of the flower sways.
	var stalk := PackedVector2Array()
	for i in 9:
		var u := i/8.0
		stalk.append(base.lerp(tip,u) + Vector2.RIGHT*sin(TAU*u)*sway*0.32)
	draw_polyline(stalk,rim,width*1.93,true)
	draw_polyline(stalk,stem,width,true)
	for side: int in [-1, 1]:
		var root := stalk[2+side]
		var reach := Vector2(0.67*side,-0.48+0.10*side)*unit*grow
		var mid := root + 0.52*reach
		var spread := reach.orthogonal()*side*0.32
		var leaf := PackedVector2Array([root, mid+spread, root+reach, mid-spread])
		draw_colored_polygon(leaf,stem)
		draw_colored_polygon(leaf.slice(0,3),Color(LIME,alpha))
		if unit > 11:
			leaf.append(root)
			draw_polyline(leaf,rim,width*0.39,true)
	var open := smoothstep(0.32,0.89,grow)
	# Keep a small bud at the end of the stem before it unfurls.
	var radius := unit*(0.18*grow + 0.82*open + 0.16*sin(PI*open))
	if radius < 0.5:
		return
	var paint: Color = COLORS[number % COLORS.size()]
	var petals := 7 if number % COLORS.size() == 1 else 5
	var phase := 0.58*open + 0.4*bend
	var light := Color(paint.lightened(0.22),alpha)
	var shadow := Color(paint.lerp(INK,0.28),alpha)
	for layer in (3 if unit > 10.0 else 2):
		for i in petals:
			var ray := Vector2.from_angle(TAU*i/petals + phase)
			var p := tip + ray*radius*0.42
			if layer == 0:
				draw_circle(p,radius*0.408,rim,true,-1,true)
			elif layer == 1:
				draw_circle(p,radius*0.341,shadow if unit > 10.0 else Color(paint,alpha),true,-1,true)
			else:
				var color := light.lerp(Color(paint,alpha),0.5+0.5*ray.y)
				draw_circle(p+Vector2.UP*0.021*radius,radius*0.29,color,true,-1,true)
	draw_circle(tip,radius*0.31,Color(INK,alpha),true,-1,true)
	draw_circle(tip,radius*0.242,Color(HONEY,alpha),true,-1,true)
	if unit > 10:
		draw_circle(tip-Vector2.ONE*radius*0.078,radius*0.086,rim,true,-1,true)
		for i in petals:
			var ray := Vector2.from_angle(TAU*i/petals+phase)
			draw_circle(tip+ray*radius*0.52,radius*0.061,Color(LIGHT,0.72*alpha),true,-1,true)
	pass
