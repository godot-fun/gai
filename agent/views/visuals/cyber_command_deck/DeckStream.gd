extends MultiMeshInstance2D

## Stream activity travels through two circulating particle streams. A
## bounded history stores only arrival time, intensity and direction.
const STREAM := preload("stream.gdshader")
const INTERVAL := 0.16
const CAPACITY := 8
const LIFETIME := INTERVAL * CAPACITY
const SHUTTER_SECONDS := 0.012
const COLUMNS := 168
const ROWS := 18

# All instances use the same immutable buffer. Offsets and hues are local
# to each ShaderMaterial and calculated from INSTANCE_ID.
static var points: MultiMesh
var samples := PackedVector4Array()
var head := 0
var dirty := false
var intensity := 0.0
var last_chunk := -LIFETIME * 2.0
var travel := 0.0
var velocity := 0.0


func _init() -> void:
	if points == null:
		points = MultiMesh.new()
		points.transform_format = MultiMesh.TRANSFORM_2D
		points.mesh = QuadMesh.new()
		points.instance_count = ROWS * COLUMNS * 2
		for i in points.instance_count:
			points.set_instance_transform_2d(i, Transform2D.IDENTITY)
	multimesh = points
	var paint := ShaderMaterial.new()
	paint.shader = STREAM
	paint.set_shader_parameter(&"rows", ROWS)
	paint.set_shader_parameter(&"columns", COLUMNS)
	paint.set_shader_parameter(&"lifetime", LIFETIME)
	var intervals := Vector2(CyberCommandDeck.DEPLOY_SECONDS, CyberCommandDeck.END_SECONDS)
	paint.set_shader_parameter(&"shutter", Vector2.ONE * SHUTTER_SECONDS / intervals)
	material = paint
	samples.resize(CAPACITY)
	reset()
	pass


func reset() -> void:
	samples.fill(Vector4.ZERO)
	head = CAPACITY - 1
	last_chunk = -LIFETIME * 2.0
	travel = 0.0
	velocity = 0.0
	intensity = 0.0
	dirty = true
	visible = false
	pass


func push(now: float, length: int, reasoning: bool) -> void:
	if length <= 0:
		return
	var direction := -1.0 if reasoning else 1.0
	var sample := samples[head]
	if now - sample.x >= INTERVAL or sample.z != direction:
		head = (head + 1) % CAPACITY
		sample = Vector4(now, 0.0, direction, 0.0)
	sample.y = minf(1.0, sample.y + 0.19 + sqrt(float(length)) * 0.075)
	samples[head] = sample
	last_chunk = now
	dirty = true
	pass


func advance(deck: CyberCommandDeck, delta: float) -> void:
	var weight := 1.0 - smoothstep(0.44, LIFETIME + 0.32, deck.elapsed - last_chunk)
	if not deck.pods.is_empty():
		weight *= 0.14 if deck.active_pod_count() > 0 else lerpf(0.41, 1.0, deck.docking)
	if deck.phase == CyberCommandDeck.DeckPhase.ENDING:
		weight = 0.0
	intensity = move_toward(intensity, weight, delta * 2.2)
	if intensity > 0.0:
		# Keep the particle phase continuous when the stream reverses.
		velocity = (1.0 - 2.0 * deck.analysis) * (0.86 + 0.52 * deck.activity)
		travel += delta * velocity
	pass


func project(deck: CyberCommandDeck, reveal: float, basis: Basis, body_scale: float) -> void:
	visible = reveal < 1.0 or deck.scan_wave >= 0.0 or intensity > 0.001
	if not visible:
		return
	if dirty:
		material.set_shader_parameter(&"samples", samples)
		dirty = false
	material.set_shader_parameter(&"intensity", intensity)
	material.set_shader_parameter(&"travel", travel)
	material.set_shader_parameter(&"velocity", velocity)
	var vertical := deck.size.y > deck.size.x * 1.18
	var span := (deck.size.y if vertical else deck.size.x) * 0.49 / (deck.layout.radius * maxf(1.0, body_scale))
	material.set_shader_parameter(&"vertical", vertical)
	material.set_shader_parameter(&"span", clampf(span, 2.17, 5.2 if vertical else 3.64))
	material.set_shader_parameter(&"whole_radius", deck.layout.radius)
	material.set_shader_parameter(&"orientation", basis)
	material.set_shader_parameter(&"reveal", reveal)
	material.set_shader_parameter(&"finale", deck.scan_wave)
	if deck.scan_wave >= 0.0:
		var result := CyberCommandDeck.display_color(deck.outcome)
		material.set_shader_parameter(&"outcome_color", Vector3(result.r, result.g, result.b))
	pass
