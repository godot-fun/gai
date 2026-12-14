extends Node2D

## Draw the current flowers on the ground beside the dog.
const COLORS := [Color("fff3cf"), Color("ffab49"), Color("ef8190"), Color("9bbcff"), Color("cb91f5")]
const INK := Color("562d27")
const LEAF := Color("349973")
const LIME := Color("92d86c")
const LIGHT := Color("fffbe6")
const HONEY := Color("ffc849")
const MAX_FLOWERS := 5

var flowers := 0
var growing := false
var age := 0.0
var plot := Vector2.ZERO
var anchored_bounds := Vector2.ZERO
var anchor_x := 0.0
var unit := 0.0
var visible_count := 0
var alpha := 0.0


func show_flowers(count: int, bloom: bool = false) -> void:
	flowers = count
	growing = bloom
	age = 0.0
	anchored_bounds = Vector2.ZERO
	pass


## Allocate the gap on the roomier side, in the same ground plane as the
## paws. On a square preview reduce the flowers before sacrificing space.
func advance(delta: float, rect: Rect2, bounds: Vector2) -> void:
	age += delta
	var was_drawn := alpha > 0.0
	alpha = 0.0
	if flowers > 0 and rect.size.x > 0.0:
		alpha = smoothstep(0.02, 0.34, age)
		if not growing:
			alpha *= 1.0 - smoothstep(1.89, 2.84, age)
	if alpha <= 0.0:
		if was_drawn:
			queue_redraw()
		return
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
	visible_count = mini(mini(MAX_FLOWERS, flowers), maxi(1, floori(room/maxf(1.0, 1.96*unit))))
	if edge < 160.0:
		visible_count = mini(2,visible_count)
		unit = minf(room/(visible_count*1.8), maxf(7.5,unit))
	if unit < 4.0:
		alpha = 0.0
		queue_redraw()
		return
	var gap := 0.5*(visible_count-1)*1.89*unit
	var target := rect.position.y + edge*0.868
	plot = Vector2(rect.get_center().x + direction*(0.355*edge + unit+gap), target)
	anchor_x = rect.get_center().x
	anchored_bounds = bounds
	queue_redraw()
	pass


func _draw() -> void:
	if alpha <= 0.0:
		return
	for i in visible_count:
		var number := flowers-visible_count+i
		var grow := 1.0
		if growing and i == visible_count-1:
			grow = smoothstep(0.04, 0.91, age)
		var base := plot + Vector2.RIGHT*(i-(visible_count-1)*0.5)*unit*1.89
		bloom(base, number, grow)
	pass


func bloom(base: Vector2, number: int, grow: float) -> void:
	var height := (2.29 + 0.62*sin(number*2.4))*unit*grow
	var bend := 0.16*sin(age*2.58+1.7*number)
	var tip := base+Vector2(bend*unit*grow, -height)
	var width := maxf(1.0, unit*0.134)
	var stem := Color(LEAF, alpha)
	var leaf := Color(LIME, alpha)
	draw_set_transform(base,0.0,Vector2(1.0,0.24))
	draw_circle(Vector2(0,0.06*unit),unit*1.08,Color(INK,0.23*alpha),true,-1,true)
	draw_circle(Vector2.ZERO,unit*0.81,Color(LEAF,alpha*0.81),true,-1,true)
	draw_set_transform(Vector2.ZERO)
	for i in 5:
		var root := base+Vector2.RIGHT*unit*(i-2)*0.25
		var blade := Vector2(0.13*(i-2),-0.21-0.15*sin(i*4.1+number))*unit
		draw_colored_polygon(PackedVector2Array([root-Vector2.RIGHT*0.14*unit,root+blade,root+Vector2.RIGHT*0.14*unit]),leaf if i%2 == 0 else stem)
	if grow < 1.0:
		var seed := base + Vector2.UP*unit*2.2*(1.0-smoothstep(0.0,0.23,age))
		draw_circle(seed, unit*0.26, Color(HONEY, alpha*(1.0-grow)),true,-1,true)
	if grow <= 0.015:
		return
	draw_line(base, tip, Color(LIGHT,0.91*alpha), 2.18*width, true)
	draw_line(base, tip, stem, width, true)
	for side in [-1,1]:
		var a := base.lerp(tip,0.13+0.064*side)
		var b := a + Vector2(side*0.68,-0.47)*unit*grow
		var c := (b-a).orthogonal()*0.29
		draw_colored_polygon(PackedVector2Array([a,a.lerp(b,0.52)+c,b,a.lerp(b,0.52)-c]),stem)
		draw_colored_polygon(PackedVector2Array([a,a.lerp(b,0.52)+c,b]),leaf)
	var open := smoothstep(0.42,0.93,grow)
	if open < 0.01:
		return
	var radius := unit*open*(1.0 + 0.12*sin(PI*open))
	var hue := number % COLORS.size()
	var petals := 7 if hue == 1 else 5
	var phase := 0.58*open+0.21*bend
	for layer in 2:
		for i in petals:
			var p := tip + Vector2.from_angle(TAU*i/petals + phase)*radius*0.41
			var tint := Color(LIGHT if layer == 0 else COLORS[hue],alpha)
			draw_circle(p, radius*(0.39-0.082*layer),tint,true,-1,true)
	draw_circle(tip,radius*0.33,Color(INK,alpha),true,-1,true)
	draw_circle(tip,radius*0.246,Color(HONEY,alpha),true,-1,true)
	if unit > 12:
		draw_circle(tip-Vector2.ONE*radius*0.08,radius*0.089,Color(LIGHT,alpha),true,-1,true)
	pass
