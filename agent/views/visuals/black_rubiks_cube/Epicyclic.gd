extends RefCounted

## Fixed internal ring, an annular input around the iris and five pinions
## on one carrier. The input and each planet share the same pitch module.
const Cut := preload("res://agent/views/visuals/black_rubiks_cube/Machining.gd")
const SUN := 60
const PLANET := 15
const ANNULUS := SUN + 2 * PLANET
const COUNT := 5
const MODULE := 0.0061
const AXLE := (SUN + PLANET) * MODULE * 0.5
const BASE := 0.025
const FACE := 0.037
const BEVEL := 0.00091
const FIXED := Vector2.ZERO
const INPUT := Vector2.RIGHT
const YOKE := Vector2(0.0, 1.0)

var cut := Cut.new()
var pivots := PackedVector2Array()


## Willis relation for a fixed ring. Feed absolute angles to the shader
## so even a paused preview or a backwards step keeps all contacts in phase.
static func angles(input: float) -> Vector3:
	var carrier := input * SUN / (SUN + ANNULUS)
	return Vector3(input, carrier, carrier * (1.0 - float(ANNULUS) / PLANET))


## Encode each rigid group once. Unit tags identify the annular gears,
## shorter vectors are the planet centres in the carrier's rest frame.
func tag(group: Vector2) -> void:
	var start := pivots.size()
	pivots.resize(cut.vertices.size())
	for i: int in range(start, pivots.size()):
		pivots[i] = group
	pass


## Only the front shoulder and the tooth flanks show above the black bed.
## Cut the back of a pinion's bore too, as its wheel has open spokes.
func gear(count: int, bore: float, finish: Color) -> void:
	var outline := Cut.gear_outline(count, MODULE, count == ANNULUS)
	var top := PackedVector2Array()
	var land := PackedVector2Array()
	for i: int in outline.size():
		var p := Cut.inset_at(outline, i, BEVEL)
		top.append(p)
		land.append(p.normalized() * bore)
	cut.band(Vector3.ZERO, outline, BASE, outline, FACE - BEVEL, finish.darkened(0.19))
	cut.band(Vector3.ZERO, outline, FACE - BEVEL, top, FACE, finish.lightened(0.24))
	cut.band(Vector3.ZERO, top, FACE, land, FACE, finish)
	if count == PLANET:
		cut.band(Vector3.ZERO, land, FACE, land, BASE, finish.darkened(0.31), true)
	pass


func pinion(index: int) -> void:
	var angle := TAU * index / COUNT
	var basis := Basis(Vector3.BACK, angle)
	var pivot := Transform3D(basis, basis.x * AXLE)
	cut.frame = pivot
	gear(PLANET, 0.0311, Cut.BRASS)
	cut.ring(Vector3(0, 0, 0.031), 0.016, 0.0075, 0.014, Cut.BRASS, 24, 0.0014)
	for i: int in 5:
		cut.frame = pivot.rotated_local(Vector3.BACK, TAU * i / 5.0)
		cut.block(Vector3(0.023, 0, 0.030), Vector3(0.02, 0.0074, 0.0095), Cut.BRASS, 0.0018)
	tag(Vector2(pivot.origin.x, pivot.origin.y))
	pass


## Bevelled fork bridging the rotating hoop to a blued pivot cap. All
## five bridges ride above the tooth faces, leaving the spokes exposed.
func bridge(index: int) -> void:
	cut.frame = Transform3D(Basis(Vector3.BACK, index * TAU / COUNT), Vector3.ZERO)
	var seat := Vector3(AXLE, 0.0, 0.0)
	for side: int in [-1, 1]:
		var a := Vector2(AXLE - 0.009, side * 0.003)
		var b := Vector2.from_angle(0.172 * side) * 0.198
		var mid := (a + b) * 0.5
		cut.block(Vector3(mid.x, mid.y, 0.0434), Vector3(a.distance_to(b) + 0.002, 0.0136, 0.0072), Cut.GUNMETAL, 0.003, (b - a).angle())
		cut.block(Vector3(mid.x, mid.y, 0.047), Vector3(a.distance_to(b) - 0.009, 0.0051, 0.0017), Cut.IRON, 0.002, (b - a).angle())
	cut.ring(seat + Vector3.BACK * 0.035, 0.0071, 0.002, 0.022, Cut.STEEL, 16, 0.001)
	cut.ring(seat + Vector3.BACK * 0.043, 0.0195, 0.008, 0.009, Cut.STEEL, 28, 0.0022)
	cut.ring(seat + Vector3.BACK * 0.0478, 0.0144, 0.007, 0.0032, Cut.BRONZE, 24, 0.0011)
	cut.screw(seat + Vector3.BACK * 0.0484, 0.0096)
	cut.frame = cut.frame.rotated_local(Vector3.BACK, PI / COUNT)
	cut.ring(Vector3(0.1965, 0, 0.045), 0.0095, 0.003, 0.006, Cut.BRONZE, 16, 0.001)
	cut.screw(Vector3(0.1965, 0, 0.0481), 0.0067)
	tag(YOKE)
	pass


func cut_wheels() -> void:
	gear(ANNULUS, 0.285, Cut.STEEL)
	tag(FIXED)
	gear(SUN, 0.171, Cut.BRASS)
	tag(INPUT)
	cut.ring(Vector3(0, 0, 0.043), 0.201, 0.192, 0.007, Cut.GUNMETAL, 144, 0.0014)
	tag(YOKE)
	for i: int in COUNT:
		pinion(i)
		bridge(i)
	pass


func build() -> ArrayMesh:
	if pivots.is_empty():
		cut_wheels()
	var arrays := cut.surface_arrays()
	arrays[Mesh.ARRAY_TEX_UV2] = pivots
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
