extends RefCounted

## One camera tracks the same cue between neighbouring particle fields.
## Timings are in seconds and can be sought without stepping through earlier frames.
const Stage = preload("Stage.gd")
const Performer = preload("Performer.gd")
const Tapestry = preload("Tapestry.gd")
enum Act {
	THREAD, ARROW_INK, TIMEPIECE,
	DANCE, BLADE, ARCHER, SPACEWALK, PUPPET,
	DROPS, PIGMENT, BALLOON, POWDER, SYRUP,
	BROCADE, LOCK, GLASS, CLAY, CARVE, PRINT, WATCH,
	BINDING, LANTERN, LIBRARY,
}
const LENGTHS := [
	16.75, 6.68, 12.36,
	5.2, 4.72, 4.67, 5.08, 4.92,
	6.84, 5.16, 4.95, 4.56, 4.74,
	6.75, 6.39, 5.33, 5.53, 5.69, 5.36, 6.08,
	7.28, 10.5, 26.67,
]
const OVERTURE := 4.12
const LAST_PICK := 2.15
const TO_IRIS := Vector2(1200.0, -174.0)
const WIND := 1.83
const DROP := 2.36
const SPLASH := 4.5
const CATCH := 6.76
const THROW := 7.87
const LOOM := 8.95
const TAUT := 14.2
const PASSAGE := Vector2(1200.0, 0.0)
const FALL := Vector2(0.0, 655.0)
const FLIGHT := Vector2(1200.0, -352.0)
const RELEASE := 2.28
var stage := Stage.new()
var track := Vector2.ZERO
var arrow_tip := Vector2.ZERO
var offset_ink := Vector2.ZERO
var strike_time := 0.0


func _init() -> void:
	stage.body.pose(Performer.Move.BOW, RELEASE)
	arrow_tip = stage.body.anchor + Vector2(213.0, 0.0)
	offset_ink = Vector2(530.0, arrow_tip.y - 311.0)
	strike_time = RELEASE + (447.0 + offset_ink.x - arrow_tip.x) / 693.0
	pass


## Slow a local action at its impact, then release it without changing the
## toolbar, message clock or the animation of the surrounding dust.
static func slow_time(time: float, hit: float, span: float, factor: float) -> float:
	var age := clampf(time - hit, 0.0, span)
	return time - (1.0 - factor) * age


static func duration(act: Act) -> float:
	return LENGTHS[act]


func draw(act: Act, time: float, record: Tapestry) -> void:
	var t := clampf(time, 0.0, duration(act))
	track = Stage.CENTER
	match act:
		Act.LIBRARY:
			if t < OVERTURE:
				binding(t)
			elif t < OVERTURE + TAUT:
				thread(t - OVERTURE, record)
			else:
				unwind(t - OVERTURE - TAUT, record)
		Act.LANTERN:
			if t < LAST_PICK:
				track = shuttle_point(TAUT - LOOM - LAST_PICK + t)
				stage.weave(record, TAUT - LOOM - LAST_PICK + t)
			else:
				unwind(t - LAST_PICK, record)
		Act.BINDING:
			binding(t)
		Act.THREAD:
			thread(t, record)
		Act.ARROW_INK:
			arrow(t)
		Act.TIMEPIECE:
			timepiece(t)
		Act.DANCE, Act.BLADE, Act.ARCHER, Act.SPACEWALK, Act.PUPPET:
			stage.perform((act - Act.DANCE) as Performer.Move, t)
			track = stage.body.anchor
			if act == Act.BLADE:
				var cut := stage.body.trail[0]
				track = Vector2(cut.z, cut.w)
		Act.DROPS:
			stage.impact(t)
		Act.PIGMENT:
			stage.matter(Stage.MaterialStudy.INK, slow_time(t, 1.15, 2.16, 0.46))
		Act.BALLOON:
			stage.matter(Stage.MaterialStudy.BALLOON, slow_time(t, 1.11, 1.72, 0.47))
		Act.POWDER:
			stage.matter(Stage.MaterialStudy.POWDER, slow_time(t, 1.31, 1.27, 0.69))
		Act.SYRUP:
			stage.matter(Stage.MaterialStudy.SYRUP, slow_time(t, 2.69, 0.97, 0.54))
		Act.BROCADE:
			stage.weave(record, t)
			track = shuttle_point(t)
		Act.LOCK, Act.WATCH:
			stage.mechanism(act == Act.WATCH, t)
		Act.GLASS, Act.CLAY:
			stage.fire(act == Act.CLAY, t)
		Act.CARVE, Act.PRINT:
			stage.engrave(act == Act.PRINT, t)
	pass


## Same evaluation as the outside edge of the water sheet (u=1).
static func rim(d: float, angle: float) -> Vector2:
	var wave := sin(7.0 * angle + 1.6 * d) + 0.61 * sin(15.0 * angle - 0.8 * d)
	var bump := pow(0.5 + 0.5 * cos(23.0 * angle + 1.29 * sin(7.0 * angle) + 0.9 * d), 5.0)
	var r := (24.0 + 367.0 * (1.0 - exp(-2.42 * d))) * (1.0 + 0.027 * wave + 0.045 * bump)
	var p := Vector2.from_angle(angle) * r
	var y := 519.0 - (249.0 + 90.0 * d - 78.0 * d * d) + p.y * 0.245 - 0.111 * p.x + 27.0 * sin(3.5)
	return Vector2(600.0 + p.x, y + wave * 19.0 - 46.0 - 25.0 * bump)


static func shuttle_point(time: float) -> Vector2:
	var head := Stage.shuttle(time)
	return Vector2(head.x, head.y)


func carry(kind: int, a: Vector2, b: Vector2, progress: float, radius: float, alpha: float) -> void:
	track = a.lerp(b, progress)
	match kind:
		1:
			track.y = lerpf(a.y, b.y, smoothstep(0.0, 1.0, progress)) - 71.0 * sin(progress * PI) + 16.0 * sin(progress * TAU)
		2:
			track.y = lerpf(a.y, b.y, smoothstep(0.0, 1.0, progress)) + 4.0 * sin(PI * progress)
		3:
			track.y -= sin(PI * progress) * 117.0
		4:
			track.y = lerpf(a.y, b.y, smoothstep(0.0, 1.0, progress)) - 79.0 * pow(sin(PI * progress), 2)
	var material := stage.place(Stage.THREAD, kind, progress, Vector2.ZERO, alpha)
	material.set_shader_parameter("ends", Performer.pair(a, b))
	material.set_shader_parameter("lead", track)
	material.set_shader_parameter("bead_radius", radius)
	material.set_shader_parameter("progress", progress)
	pass


func binding(t: float) -> void:
	if t < OVERTURE:
		stage.place(Stage.FOLIO, 0, t, Vector2.ZERO, 1.0 - smoothstep(3.42, OVERTURE, t))
	if t > 3.11:
		stage.perform(Performer.Move.WIRE, t - OVERTURE - 2.0, Vector2.ZERO, smoothstep(3.11, OVERTURE, t))
		track = stage.body.anchor
	pass


func thread(t: float, record: Tapestry) -> void:
	if t < DROP:
		stage.perform(Performer.Move.WIRE, t - 2.0)
		track = stage.body.anchor
		if t > 2.03:
			var appear := smoothstep(2.03, DROP, t)
			carry(0, track, track, 0.0, 10.0 * appear, appear)
	elif t < SPLASH:
		var v := (t - DROP) / (SPLASH - DROP)
		var pan := FALL * smoothstep(0.015, 0.784, v)
		if v < 0.85:
			stage.perform(Performer.Move.WIRE, t - 2.0, -pan, 1.0 - smoothstep(0.62, 0.85, v))
		stage.impact(t - 3.2, FALL - pan, smoothstep(0.05, 0.52, v), true)
		stage.body.dance(DROP - 2.0)
		var start := stage.body.anchor
		var x := 600.0 + (start.x - 600.0) * pow(1.0 - v, 1.53)
		var y := lerpf(start.y, 482.0 + FALL.y, v * v)
		var bead := Vector2(x, y) - pan
		carry(0, bead, bead, v, 10.0 + 30.0 * smoothstep(0.013, 0.67, v), 1.0)
	elif t < THROW:
		stage.impact(t - 3.2)
		# Continue tracking the impact crater and rising central jet before
		# the next bead appears at the edge of the water sheet.
		var depth := lerpf(482.0, 519.0, smoothstep(SPLASH, SPLASH + 0.17, t))
		var rise := 249.0 * smoothstep(5.42, CATCH, t)
		track = Vector2(600.0, depth - rise)
		if t > CATCH:
			track = track.lerp(rim(t - CATCH, 1.61), smoothstep(CATCH, 7.22, t))
		if t > 7.22:
			var v := smoothstep(7.22, THROW, t)
			var p := rim(t - CATCH, lerpf(1.61, 0.51, v))
			carry(0, p, p, 0.0, 12.0 * v, v)
	elif t < LOOM:
		var v := (t - THROW) / (LOOM - THROW)
		var pan := PASSAGE * smoothstep(0.0, 1.0, v)
		if v < 0.93:
			stage.impact(t - 3.2, -pan, 1.0 - smoothstep(0.66, 0.93, v))
		stage.weave(record, 0.0, PASSAGE - pan, smoothstep(0.04, 0.48, v), smoothstep(0.8, 0.998, v))
		carry(1, rim(THROW - CATCH, 0.51) - pan, PASSAGE + shuttle_point(0.0) - pan, smoothstep(0.0, 0.97, v), 12.0, 1.0 - smoothstep(0.82, 1.0, v))
	elif t < TAUT:
		stage.weave(record, t - LOOM)
		track = shuttle_point(t - LOOM)
	else:
		var v := (t - TAUT) / (duration(Act.THREAD) - TAUT)
		var pan := FLIGHT * smoothstep(0.0, 1.0, v)
		var fade := 1.0 - smoothstep(0.51, 0.82, v)
		if v < 0.82:
			stage.weave(record, TAUT - LOOM, -pan, fade)
		var spark := smoothstep(0.26, 0.63, v) if v > 0.26 else -1.0
		stage.perform(Performer.Move.WIRE, 0.65 + t - TAUT, FLIGHT - pan, smoothstep(0.0, 0.31, v), false, spark)
		if v < 0.82:
			var anchor := stage.body.anchor
			var sag := (anchor.y - Performer.WIRE_Y) * maxf(0.0, 1.0 - anchor.x / 764.0)
			var first := FLIGHT + Vector2(0.0, Performer.WIRE_Y + sag) - pan
			carry(2, shuttle_point(TAUT - LOOM) - pan, first, smoothstep(0.0, 0.26, v), 3.0, fade)
		if v >= 0.26:
			var toe := stage.body.anchor
			var x := toe.x * spark
			var weight := (toe.y - Performer.WIRE_Y) * maxf(0.0, 1.0 - (toe.x - x) / 764.0)
			track = FLIGHT + Vector2(x, Performer.WIRE_Y + weight) - pan
	pass


## Draw out the final weft. It becomes the first turn on the cylindrical
## drum at the point where the tangent is horizontal, then drives the iris.
func unwind(t: float, record: Tapestry) -> void:
	var pan := TO_IRIS * smoothstep(0.0, WIND, t)
	var from := shuttle_point(TAUT - LOOM) - pan
	var to := TO_IRIS + Vector2(600.0, 542.0) - pan
	if t < 1.21:
		stage.weave(record, TAUT - LOOM, -pan, 1.0 - smoothstep(0.79, 1.21, t))
	if t > 0.19:
		stage.place(Stage.IRIS, 0, t, TO_IRIS - pan, smoothstep(0.19, 0.75, t))
	if t < WIND + 0.61:
		carry(4, from, to, smoothstep(0.0, WIND, t), 7.0, 1.0 - smoothstep(WIND, WIND + 0.61, t))
	if t >= WIND:
		var turn := smoothstep(WIND, 4.62, t)
		var position := Stage.CENTER + Vector2.from_angle(PI * 0.5 - TAU * 3.75 * turn) * (192.0 - 30.0 * turn)
		track = position.lerp(Stage.CENTER, smoothstep(4.62, 5.34, t))
	pass


func arrow(t: float) -> void:
	var pan := offset_ink * smoothstep(2.16, 3.62, t)
	var local := slow_time(t, strike_time, 2.16, 0.46)
	if t < 3.71:
		stage.perform(Performer.Move.BOW, t, -pan, 1.0 - smoothstep(2.76, 3.71, t), true)
		track = stage.body.anchor + Vector2(213.0, 0.0) - pan
	if t >= RELEASE:
		var age := local - RELEASE
		track = arrow_tip + Vector2(693.0 * age, 35.0 * age * age - 16.0 * age) - pan
	if t > 1.31:
		var point := track + pan - offset_ink if t >= RELEASE else Vector2.ZERO
		stage.matter(Stage.MaterialStudy.INK, 1.2 + local - strike_time, offset_ink - pan, smoothstep(1.31, 2.24, t), true, point)
	pass


## The bow of the key lifts out and becomes the brass hub of the escapement.
func timepiece(t: float) -> void:
	if t < 6.18:
		stage.mechanism(false, t, true, 1.0 - smoothstep(5.82, 6.18, t))
	else:
		stage.mechanism(true, t - 6.18, true, smoothstep(6.18, 6.69, t))
	if t >= 5.51 and t < 7.22:
		var v := smoothstep(5.51, 7.22, t)
		var gain := 1.0 - smoothstep(6.81, 7.22, t)
		carry(3, Vector2(296.0, 500.0), Vector2(574.0, 379.0), v, lerpf(69.0, 18.0, v), gain)
	pass
