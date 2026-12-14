extends Node2D

## Replay pointer positions through the normal gesture recognizer. The
## illustrated cursor stays inside the preview and never moves the OS mouse.
const Companion := Shiba3D.Companion
const DURATION := 17.4
const HOME := Vector2(0.88, 0.81)
const FOREHEAD := Vector2(0.32, 0.33)
const LEFT := Vector2(0.085, 0.57)
const INK := Color("352334")
var time := 0.0


func advance(dog: Shiba3D, delta: float) -> void:
	time += delta
	position = (target(dog)*dog.screen.size).round()
	scale = Vector2.ONE*maxf(0.34, dog.screen.size.x/576.0)
	dog.observe_pointer(position, delta)
	dog.advance_animation(delta)
	pass


func target(dog: Shiba3D) -> Vector2:
	var nose := Companion.project(dog.actor.nose, dog.camera)
	if time < 1.0:
		return Vector2(0.07, 0.15).lerp(FOREHEAD, smoothstep(0.26, 1.0, time))
	if time < 3.0:
		var phase := TAU*(time-1.0)
		return FOREHEAD + Vector2(0.133*(1.0-cos(phase)), -0.029*sin(phase*2.0))
	if time < 4.24:
		return FOREHEAD.lerp(LEFT, smoothstep(3.0, 3.55, time))
	if time < 5.06:
		return LEFT.lerp(nose, smoothstep(4.24, 4.78, time))
	if time < 6.38:
		return nose.lerp(LEFT, smoothstep(5.06, 5.38, time))
	if time < 9.72:
		return follow_paw(dog, 0, time-6.38, LEFT, HOME)
	if time < 13.06:
		return follow_paw(dog, 1, time-9.72, HOME, HOME)
	var cheek := Vector2(0.62, 0.51)
	if time < 16.60:
		return HOME.lerp(cheek, smoothstep(15.05, 15.64, time))
	return cheek.lerp(HOME, smoothstep(16.60, DURATION, time))


func follow_paw(dog: Shiba3D, index: int, t: float, start: Vector2, exit: Vector2) -> Vector2:
	var floor_point := dog.actor.rig.global_transform*Shiba3D.Motion.seated_paw(index)
	var rest := dog.camera.unproject_position(floor_point)/Vector2(dog.stage.size)
	var pad := Companion.project(dog.actor.paws[index], dog.camera)
	var aim := start.lerp(rest, smoothstep(0.0, 0.61, t))
	aim = aim.lerp(pad, smoothstep(1.39, 1.81, t))
	return aim.lerp(exit, smoothstep(1.87, 2.44, t))


func _draw() -> void:
	var arrow := PackedVector2Array([Vector2.ZERO, Vector2(4, 31), Vector2(11, 23), Vector2(18, 36),
		Vector2(25, 32), Vector2(18, 20), Vector2(29, 19), Vector2.ZERO])
	draw_colored_polygon(arrow, Color("fffbef"))
	draw_polyline(arrow, INK, 3.6, true)
	for p in arrow:
		draw_circle(p, 1.8, INK, true, -1, true)
	pass
