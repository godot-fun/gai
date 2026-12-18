extends RefCounted

## In a wide gap a miniature of the main performer crosses the actual
## span between two cards. Travel is measured in strides, so a planted
## foot stays on the same part of the wire until the dancer springs off.
const Stage = preload("Stage.gd")
const Performer = Stage.Performer
const STRIDE := 512.0
const RUN := 4.95
var body := Performer.new()
var actor: MultiMeshInstance2D
var silk: ShaderMaterial
var index := -1
var start := Vector2.ZERO
var end := Vector2.ZERO
var scale := 0.0
var foot := Vector2.ZERO
var contact := Vector4.ZERO


func mount(parent: Control, mesh: MultiMesh) -> void:
	actor = MultiMeshInstance2D.new()
	actor.name = "Crossing"
	actor.multimesh = mesh
	actor.visible = false
	silk = ShaderMaterial.new()
	silk.shader = Stage.SILK
	silk.set_shader_parameter("act", Performer.Move.WIRE)
	silk.set_shader_parameter("crossing", true)
	silk.set_shader_parameter("gather", 1.0)
	actor.material = silk
	parent.add_child(actor)
	pass


func reset() -> void:
	index = -1
	scale = 0.0
	if actor != null:
		actor.visible = false
	pass


func consider(pair: int, a: Rect2, b: Rect2, safe: Rect2) -> void:
	var bottom := b.position.y - 7.0
	var top := a.end.y + 2.0
	var gap := bottom - top
	if gap < 78.0 or top < safe.position.y or bottom > safe.end.y:
		return
	var right := minf(minf(a.end.x, b.end.x), safe.end.x) - 28.0
	var left := maxf(maxf(a.position.x, b.position.x), safe.position.x) + 28.0
	var unit := minf(0.24, minf(gap / 630.0, (right - left) / 2030.0))
	if unit < 0.12 or unit < scale:
		return
	index = pair
	scale = unit
	start = Vector2(right - 1440.0 * scale, top)
	end = Vector2(right, bottom)
	pass


## Keep the cubic in sync with bridge() in Margins.gdshader.
func step(seconds: float, amount: float) -> void:
	var local := Performer.CYCLE * (0.82 + 1.92 * seconds / RUN)
	body.dance(local)
	var flight := maxf(0.0, (body.phase - Performer.CONTACT) / (1.0 - Performer.CONTACT))
	var stride := floorf(local / Performer.CYCLE) - 1.0 + flight
	var u := 0.31 + stride * STRIDE * scale / (end.x - start.x)
	foot = start.lerp(end, u)
	foot.y = lerpf(start.y, end.y, 1.0 - pow(1.0 - u, 3))
	var bow := (body.anchor.y - Performer.WIRE_Y) * scale * amount
	foot.y += bow
	contact = Vector4(u, bow, body.weight * amount, amount)
	pass


func draw(margin: ShaderMaterial, clock: float, strength: float, dark: bool) -> void:
	actor.visible = false
	margin.set_shader_parameter("crossing_index", index)
	if index < 0:
		return
	margin.set_shader_parameter("span_ends", Performer.pair(start, end))
	var age := fposmod(clock - 2.71, 27.0)
	var visibility := strength * smoothstep(0.0, 0.52, age) * (1.0 - smoothstep(RUN - 0.51, RUN, age))
	if visibility < 0.005:
		margin.set_shader_parameter("contact", Vector4.ZERO)
		return
	step(age, visibility)
	margin.set_shader_parameter("contact", contact)
	var flight := maxf(0.0, (body.phase - Performer.CONTACT) / (1.0 - Performer.CONTACT))
	actor.position = foot - (body.anchor + Vector2(STRIDE * flight, 0.0) - Stage.CENTER) * scale
	actor.visible = true
	silk.set_shader_parameter("seconds", age)
	silk.set_shader_parameter("pose", body.joints())
	silk.set_shader_parameter("dark", dark)
	silk.set_shader_parameter("unit", scale)
	silk.set_shader_parameter("intensity", visibility)
	silk.set_shader_parameter("exposure", 2.47 * sqrt(6000.0 / actor.multimesh.visible_instance_count))
	pass
