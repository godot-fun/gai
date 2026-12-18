extends RefCounted

## One optical axis at a time. The camera tilts away from the common axis
## between readings, then lands exactly on the next orthographic projection.
const Illusion = preload("res://agent/views/visuals/particle_assembly_art/AssemblyProjection.gd")
const TURN := 2.38
const PAUSE := 1.34
const FIRST := 1.08
const REVEAL_END := FIRST + TURN + 0.98
const EXIT_SPEED := 1.62
const BANK := [-0.88, 0.63, 0.81, -0.56, -0.69, 0.48, 0.56]
var piece: Illusion.Piece
var last := 1.0
var phase := 0.0
var time := 0.0
var dragging := false
var grab_x := 0.0
var grab_phase := 0.0
var resume := 0.0


func _init(subject: Illusion.Piece) -> void:
	piece = subject
	last = 2.0 if piece == Illusion.Piece.WISH else 1.0
	pass


func duration() -> float:
	return FIRST + last * (TURN + PAUSE)


func advance(delta: float, waiting: bool) -> void:
	if dragging:
		return
	if resume > 0.0:
		resume = maxf(0.0, resume - delta)
		return
	time += delta
	if waiting:
		time = minf(time, FIRST)
	var step := clampf(time - FIRST, 0.0, last * (TURN + PAUSE))
	var station := floorf(step / (TURN + PAUSE))
	var u := clampf((step - station * (TURN + PAUSE)) / TURN, 0.0, 1.0)
	phase = minf(last, station + u * u * (3.0 - 2.0 * u))
	pass


## Retain the current angle if the answer stream ends mid-turn, or give
## the question a brief readable hold when the answer arrived immediately.
static func reveal_seconds(played: float) -> float:
	return maxf(0.0, (REVEAL_END - maxf(played, FIRST - 0.72)) / EXIT_SPEED)


func finish_reveal(remaining: float) -> void:
	resume = 0.0
	time = maxf(time, REVEAL_END - maxf(0.0, remaining) * EXIT_SPEED)
	advance(0.0, false)
	pass


func begin_drag(x: float) -> void:
	dragging = true
	grab_x = x
	grab_phase = phase
	pass


func drag_to(x: float) -> void:
	var raw := clampf(grab_phase + x - grab_x, 0.0, last)
	var nearest := roundf(raw)
	phase = lerpf(nearest, raw, smoothstep(0.035, 0.13, absf(nearest - raw)))
	pass


func release_drag() -> void:
	if not dragging:
		return
	dragging = false
	# Invert smoothstep to resume from the inspected angle without a cut.
	var stop := minf(last - 1.0, floorf(phase))
	var u := 0.5 - sin(asin(clampf(1.0 - 2.0 * (phase - stop), -1.0, 1.0)) / 3.0)
	time = FIRST + stop * (TURN + PAUSE) + u * TURN
	resume = 0.68
	pass


func rotation() -> Basis:
	var vertical := piece in Illusion.VERTICAL
	var axis := Vector3.UP if vertical else Vector3.LEFT
	var quarter := Basis(axis, PI * 0.5)
	if phase > 1.0:
		var final := Basis(Vector3.BACK, deg_to_rad(-37.0)) * Basis(Vector3.LEFT, PI * 0.5)
		return quarter.slerp(final, phase - 1.0)
	var arc := sin(PI * phase)
	var tilt := Basis(Vector3.RIGHT if vertical else Vector3.UP, BANK[piece] * arc)
	var roll := Basis(Vector3.BACK, -0.17 * BANK[piece] * arc)
	return roll * tilt * Basis(axis, phase * PI * 0.5)


func zoom() -> float:
	var side := smoothstep(0.0, 1.0, minf(phase, 1.0))
	var gain := 1.0
	if piece == Illusion.Piece.ANSWER:
		gain += 0.69 * side - 0.091 * sin(PI * phase)
	elif piece == Illusion.Piece.WISH:
		gain = 1.05 + 0.056 * smoothstep(1.0, 2.0, phase)
	return gain * (1.0 - 0.205 * absf(sin(phase * PI)))


## The third channel is local time at this viewing angle. Light can trace
## the newly revealed silhouette without changing the point coordinates.
func shader_view() -> Vector3:
	var station := roundf(phase)
	var dwell := time / FIRST
	if station > 0.0:
		dwell = (time - FIRST - station * (TURN + PAUSE) + PAUSE) / PAUSE
	return Vector3(float(piece), phase, clampf(dwell, 0.0, 1.0))
