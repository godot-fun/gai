extends RefCounted

## Geometry only. No Control or chat entry is retained between layout scans.
## A small number of persistent grains roll on the actual rounded boundaries.
const Tapestry = preload("Tapestry.gd")
const Crossing = preload("Crossing.gd")
const MARGIN_SHADER: Shader = preload("Margins.gdshader")
const MAX_CARDS := 8
const GRAINS := 64
const COUNT := 6000
const GRAVITY := 267.0
const SKIN := 3.3

class Card extends RefCounted:
	var id := 0
	var box := Rect2()
	var radius := 0.0
	var code := false
	var impulse := 0.0
	var age := 0.0

class Bead extends RefCounted:
	var position := Vector2.ZERO
	var velocity := Vector2.ZERO
	var life := 0.0
	var supported := 0
	var flash := 0.0
	var sign_x := 1.0

var crossing := Crossing.new()
var cards: Array[Card] = []
var previous: Dictionary[int, Card] = {}
var grains: Array[Bead] = []
var view := Rect2()
var safe := Rect2()
var input := Rect2()
var boxes := PackedVector4Array()
var traits := PackedVector4Array()
var particles := PackedVector4Array()
var sparks: MultiMeshInstance2D
var material: ShaderMaterial
var rng := RandomNumberGenerator.new()
var next := 0
var spawn_time := 0.0
var noticed := false


func _init() -> void:
	rng.seed = 492931
	boxes.resize(MAX_CARDS)
	traits.resize(MAX_CARDS)
	particles.resize(GRAINS)
	for i in range(GRAINS):
		grains.append(Bead.new())
	pass


func mount(parent: Control, mesh: MultiMesh) -> void:
	sparks = MultiMeshInstance2D.new()
	sparks.name = "LivingMargins"
	sparks.multimesh = mesh
	material = ShaderMaterial.new()
	material.shader = MARGIN_SHADER
	material.set_shader_parameter("unit", 1.0)
	material.set_shader_parameter("gather", 1.0)
	sparks.material = material
	sparks.visible = false
	parent.add_child(sparks)
	crossing.mount(parent, mesh)
	pass


func reset_motion() -> void:
	crossing.reset()
	for bead in grains:
		bead.life = 0.0
		bead.supported = 0
	next = 0
	spawn_time = 0.0
	noticed = false
	pass


func begin_layout(bounds: Rect2) -> void:
	view = bounds
	previous.clear()
	for card in cards:
		previous[card.id] = card
	cards.clear()
	input = Rect2()
	pass


func add_card(id: int, box: Rect2, radius: float, code: bool) -> void:
	if box.size.x < 48.0 or box.size.y < 25.0 or not view.intersects(box):
		return
	var card := Card.new()
	card.id = id
	card.box = box
	card.code = code
	card.radius = clampf(radius, 0.0, 0.5 * minf(box.size.x, box.size.y))
	if previous.has(id):
		var old := previous[id]
		var change := box.position - old.box.position
		card.age = old.age
		card.impulse = clampf(old.impulse - 0.051 * change.y + 0.039 * (old.box.size.x - box.size.x), -1.0, 1.0)
		for bead in grains:
			if bead.supported == id:
				var relative := (bead.position.x - old.box.position.x) / old.box.size.x
				bead.position.x = box.position.x + relative * box.size.x
				bead.position.y += change.y
				if change.y < -8.0:
					bead.velocity.y = -minf(131.0, 3.1 * absf(change.y))
					bead.supported = 0
	else:
		card.impulse = 1.0 if noticed else 0.0
	if cards.size() >= MAX_CARDS:
		cards.pop_front()
	cards.append(card)
	pass


func end_layout() -> void:
	safe = view
	if input.has_area() and view.intersects(input):
		safe.end.y = clampf(input.position.y, view.position.y, view.end.y)
	for index in range(cards.size() - 1, -1, -1):
		if not safe.intersects(cards[index].box):
			cards.remove_at(index)
	if cards.is_empty():
		reset_motion()
		return
	crossing.reset()
	for i in range(cards.size() - 1):
		crossing.consider(i, cards[i].box, cards[i + 1].box, safe)
	if noticed:
		var last := cards.back() as Card
		last.impulse = 1.0
		for i in range(9):
			emit(last, true)
	noticed = false
	previous.clear()
	pass


func emit(card: Card, impulse: bool) -> void:
	var bead := grains[next]
	next = (next + 1) % GRAINS
	bead.sign_x = 1.0 if rng.randf() > 0.46 else -1.0
	var rect := card.box
	var side := rect.end.x if bead.sign_x > 0.0 else rect.position.x
	var reach := minf(170.0, rect.size.x * 0.44)
	var x := side - bead.sign_x * rng.randf_range(8.0, reach)
	var y := rect.position.y - SKIN - (1.0 if impulse else rng.randf_range(21.0, 101.0))
	if not impulse and rng.randf() < 0.23:
		y = minf(y, safe.position.y)
	bead.position = Vector2(x, y)
	bead.velocity = Vector2(bead.sign_x * rng.randf_range(10.0, 53.0), -rng.randf_range(31.0, 133.0) if impulse else 0.0)
	bead.life = 4.1
	bead.flash = 1.0 if impulse else 0.0
	bead.supported = 0
	pass


static func surface(card: Card, x: float) -> float:
	var r := card.radius
	var depth := minf(x - card.box.position.x, card.box.end.x - x)
	var distance := maxf(0.0, r - depth)
	return card.box.position.y + r - sqrt(maxf(0.0, r * r - distance * distance)) - SKIN


func integrate(bead: Bead, dt: float, editing: float) -> void:
	var old := bead.position
	var support := bead.supported
	bead.supported = 0
	bead.life -= dt
	bead.flash = maxf(0.0, bead.flash - dt * 2.3)
	bead.velocity.y += GRAVITY * dt
	if editing > 0.01:
		var side := signf(bead.position.x - safe.get_center().x)
		bead.velocity.x += side * editing * dt * 211.0
	bead.position += bead.velocity * dt
	for card in cards:
		var x := bead.position.x
		if x < card.box.position.x or x > card.box.end.x:
			continue
		var y := surface(card, x)
		if support != card.id and (old.y > y + 0.5 or bead.position.y < y):
			continue
		if bead.velocity.y < 0.0:
			continue
		bead.position.y = y
		if bead.velocity.y > 47.0:
			bead.flash = 1.0
			bead.velocity.y *= -0.31
		else:
			bead.velocity.y = 0.0
			bead.supported = card.id
			var slope := clampf(y - card.box.position.y + SKIN, 0.0, card.radius)
			bead.velocity.x += bead.sign_x * dt * (17.0 + 11.0 * slope)
		break
	if bead.position.y >= safe.end.y - 6.0:
		bead.position.y = safe.end.y - 6.0
		bead.velocity.y = -absf(bead.velocity.y) * 0.37
		bead.velocity.x += bead.sign_x * dt * 128.0
	if bead.position.x < safe.position.x or bead.position.x > safe.end.x:
		bead.life = 0.0
	pass


func tick(delta: float, quiet: float) -> void:
	if cards.is_empty():
		return
	var dt := minf(delta, 0.1)
	spawn_time -= dt
	if spawn_time <= 0.0 and quiet < 0.55:
		emit(cards[rng.randi_range(0, cards.size() - 1)], false)
		spawn_time = 0.17
	for card in cards:
		card.impulse *= exp(-dt * 4.3)
		card.age += dt
	# Substep to avoid tunnelling across a thin ledge on a slow frame.
	var step_count := clampi(ceili(dt * 90.0), 1, 9)
	for bead in grains:
		if bead.life > 0.0:
			for substep in range(step_count):
				integrate(bead, dt / step_count, quiet)
	pass


func draw(record: Tapestry, dark: bool, quiet: float, alpha: float, tier: int, seal: float, main_act: float) -> void:
	if sparks == null:
		return
	var occupied := not cards.is_empty() or input.has_area()
	sparks.visible = (occupied or seal > 0.0) and safe.size.x >= 160.0 and safe.size.y >= 92.0 and alpha > 0.005
	if not sparks.visible:
		crossing.actor.visible = false
		return
	for i in range(cards.size()):
		var card := cards[i]
		var r := card.box
		boxes[i] = Vector4(r.position.x, r.position.y, r.end.x, r.end.y)
		traits[i] = Vector4(card.radius, 1.0 if card.code else 0.0, card.impulse, minf(1.0, card.age * 3.3))
	for i in range(GRAINS):
		var bead := grains[i]
		particles[i] = Vector4(bead.position.x, bead.position.y, bead.flash, clampf(bead.life * 2.0, 0.0, 1.0))
	sparks.multimesh.visible_instance_count = 2000 if tier == 0 else (4000 if tier == 1 else COUNT)
	material.set_shader_parameter("bounds", Vector4(safe.position.x, safe.position.y, safe.end.x, safe.end.y))
	material.set_shader_parameter("boxes", boxes)
	material.set_shader_parameter("traits", traits)
	material.set_shader_parameter("card_count", cards.size())
	material.set_shader_parameter("beads", particles)
	material.set_shader_parameter("seconds", record.clock)
	material.set_shader_parameter("dark", dark)
	material.set_shader_parameter("quiet", quiet)
	material.set_shader_parameter("seal", seal)
	material.set_shader_parameter("intensity", alpha)
	material.set_shader_parameter("exposure", sqrt(float(COUNT) / sparks.multimesh.visible_instance_count))
	var light := 0.0 if record.finished else alpha * (1.0 - quiet) * (1.0 - main_act)
	crossing.draw(material, record.clock, light, dark)
	record.bind_to(material)
	pass
