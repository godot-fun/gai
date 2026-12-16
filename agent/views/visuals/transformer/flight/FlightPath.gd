extends RefCounted

## Time along a single camera rail. Travel uses a separate clock from the
## surrounding matter so the world keeps moving while the model is silent.
const WAIT := 18.3
const MAX_HOLD := 5.8
const TAKEOFF := 0.45
const HOME := 24.85
const END := 25.6
const GATES := 6
const CHAPTERS := [2.85, 6.45, 10.36, 14.44, 17.98, 19.92]
# Story time, distance down -Z and instantaneous velocity at each key.
const DOLLY := [
	Vector3(0, -8, 0), Vector3(1.05, -7.85, 0.32), Vector3(2.6, 0, 8.8),
	Vector3(4.9, 23.0, 11.8), Vector3(8.4, 70.0, 14.5),
	Vector3(12.15, 118, 13.2), Vector3(14, 144, 16.2),
	Vector3(16.3, 188, 21.0), Vector3(WAIT, 209, 0),
	Vector3(19.48, 210.6, 2.6), Vector3(20.45, 217.6, 13.7),
	Vector3(21.93, 255, 29.6), Vector3(23.69, 287.6, 6.4), Vector3(END, 292, 0)
]

var time := 0.0
var motion := 0.0
var wait_time := 0.0
var rate := 1.0
var film := false
var winding_down := false
var source := ""
var result := ""
var distance := -8.0
var bank := 0.0
var fov := 48.0
var velocity := 0.0
var pose := Transform3D.IDENTITY
var wander := Vector2.ZERO
var offset := Vector2.ZERO


## Pick one visible lexical unit. Ignore punctuation around a phrase like
## “海上生明月，” without changing what gets written to the transcript.
static func subject(pieces: Array[String], reverse: bool) -> String:
	if pieces.is_empty():
		return ""
	for i in pieces.size():
		var unit := pieces[pieces.size() - 1 - i if reverse else i]
		var cp := unit.unicode_at(0)
		if LocalTokenizer.is_cjk_ideograph(cp) or LocalTokenizer.is_word_char(cp):
			if unit not in ["-", "_", "'"]:
				return unit
	return pieces[-1 if reverse else 0]


static func pick(text: String, reverse: bool) -> String:
	var parts: Array[String] = []
	parts.assign(LocalTokenizer.split(text))
	return subject(parts, reverse).left(24)


func receive(chunk: String) -> void:
	if not result.is_empty() or time > WAIT:
		return
	var piece := pick(chunk.left(96), false)
	# A Markdown delimiter may arrive alone, before any visible letter.
	if piece not in ["*", "#", "_", "-", "~", "`", "[", ">"]:
		result = piece
	pass


## Let input and the page breathe during driver setup, even on a cold cache.
func frame_delta(delta: float) -> float:
	# Reserve 33 draws for the perspective groups and the chat materials.
	var interval := 1.0 / 75.0 if time < TAKEOFF else 0.15
	return minf(delta, interval / rate)


func advance(delta: float) -> void:
	# A preview follows the full dolly. In chat a reply shortens the path's
	# duration, never the sequence of spaces or the flight back to the text.
	var target := 1.0 if film else 1.74
	if not film and not result.is_empty():
		target = 2.23 + 1.1 * (1.0 - smoothstep(8.3, 18.1, time))
	if winding_down and not film:
		# Ease off as the vanes approach. Even a reply delivered in a
		# single frame should leave room for the six gates to open.
		target = lerpf(4.77, 3.19, smoothstep(10.3, 14.8, time))
	rate = lerpf(rate, target, 1.0 - exp(-delta * 4.4))
	var step := delta * rate
	var before := time
	# If a long tool-only turn produces no visible word, return with light
	# alone. A later public delta can then form on the live chat canvas.
	var holding := result.is_empty() and not winding_down and (film or wait_time < MAX_HOLD)
	var stop := WAIT if holding else END
	time = minf(stop, time + step)
	var idle := delta * maxf(0.0, 1.0 - (time - before) / maxf(0.000001, step))
	if time == WAIT:
		wait_time += idle
	motion += time - before + idle * 0.78
	pass


func chapter() -> int:
	if time < 4.85:
		return 0
	if time < 8.42:
		return 1
	if time < 12.05:
		return 2
	if time < 16.28:
		return 3
	return 4 if time <= WAIT else 5


## Continuous position and speed at every splice, including a zero-velocity
## hold in front of the readout. Return distance and its analytic derivative.
static func travel(at: float) -> Vector2:
	var a: Vector3 = DOLLY[0]
	for i in range(1, DOLLY.size()):
		var b: Vector3 = DOLLY[i]
		if at <= b.x:
			var dt := b.x - a.x
			var u := clampf((at - a.x) / dt, 0.0, 1.0)
			var diff := b.y - a.y
			var k2 := 3.0 * diff - (2.0 * a.z + b.z) * dt
			var k3 := -2.0 * diff + (a.z + b.z) * dt
			return Vector2(a.y + u * (a.z * dt + u * (k2 + k3 * u)), a.z + u * (2.0 * k2 + 3.0 * k3 * u) / dt)
		a = b
	return Vector2(a.y, 0.0)


## Identical centreline to rail() in Space.gdshaderinc. The final approach
## straightens out to frame the solar disc and pass through its centre.
static func rail(s: float) -> Vector3:
	var x := 5.2 * sin(s * 0.057) + 1.45 * cos(0.127 * s + 0.23)
	var y := 3.8 * cos(s * 0.064 + 1.5) + 1.15 * sin(0.116 * s - 2.2)
	var gain := 1.0 - smoothstep(167.0, 212.0, s)
	return Vector3(x * gain, y * gain, -s)


func steer(pointer: Vector2) -> void:
	var t := time
	var sample := travel(t)
	distance = sample.x
	velocity = sample.y
	var moving := smoothstep(0.54, 3.45, t) * (1.0 - smoothstep(21.75, 24.44, t))
	var drift := smoothstep(15.9, 18.3, t) * (1.0 - smoothstep(19.03, 21.2, t))
	var sway := Vector2(sin(motion * 0.59), cos(motion * 0.76))
	wander = moving * (Vector2(pointer.x, -pointer.y) * 0.81 + drift * sway * 1.54)
	var s := distance
	var camera := rail(s) + Vector3(wander.x, wander.y, 0)
	var lead := 7.5 + 0.2 * velocity + drift * 9.0
	var target := rail(s + lead)
	offset = Vector2(sin(t * 1.17 + 1.25) * 0.068, cos(t * 1.31 - 0.8) * 0.043) * moving
	target += Vector3(offset.x, offset.y, 0) * lead
	bank = 0.15 * sin(2.2 * t) + 0.34 * sin(t * 0.91 + 1.41) - 0.11 * pointer.x
	bank += 0.61 * sin((t - 12.1) * 1.14) * smoothstep(11.3, 13.6, t) * (1.0 - smoothstep(15.38, 17.8, t))
	bank *= moving * (1.0 - 0.66 * drift)
	var orientation := Basis.looking_at(target - camera, Vector3.UP).rotated((target - camera).normalized(), bank)
	pose = Transform3D(orientation, camera)
	fov = 49.0 + moving * (12.0 + minf(25.0, velocity * 0.96) + 4.9 * sin(t * 1.65) - 10.0 * drift)
	pass
