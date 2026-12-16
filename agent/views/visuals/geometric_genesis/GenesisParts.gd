extends RefCounted

## Six RGBA32F texels per surface. The first four columns carry an affine
## frame, primitive, finish, tint and strike. The other two describe a
## local surface. A single upload drives the solid AND both particle layers.
const WIDTH := 6
const CAPACITY := 128
const X := Vector3.RIGHT
const Y := Vector3.DOWN
const Z := Vector3.BACK

enum Surface {
	GEM, BOX, SPHERE, TRIANGLE, LEAF, PETALS, ROD, RING,
	COIL, GEAR_RIM, BUTTERFLY, SURF, DISC, CHAMBER, FRAME, COLUMN,
	DOME, TENDRIL, FIN, CANOPY, JET, SADDLE, BOOK_LEAF,
	LATHE, CURTAIN, CARP, SHUTTER, STREAM, FLARE, VANE, STROKE,
}
enum Finish {
	CRYSTAL, ENAMEL, PETAL, BRASS, OPAL, WIRE, FAN, BLADE,
	GEAR, WING, WAVE, PLANET, ANNULUS, STRINGS, NACRE, FACET,
	PAPER, BASALT, BELL, SCALES, OPTIC, AURORAL, MOON, TRAIN,
	EMBER, DROP, MANTLE,
}

var data := PackedVector4Array()
var image := Image.create_empty(WIDTH, CAPACITY, false, Image.FORMAT_RGBAF)
var texture := ImageTexture.create_from_image(image)
var count := 0
var mounting := Transform3D.IDENTITY
var frame := Transform3D.IDENTITY
var motion := 0.0
var birth := 0.0
var leave := 0.0
var cut := 0.0
var model_seed := 0.0


func _init() -> void:
	data.resize(WIDTH * CAPACITY)
	pass


func begin(spec: Vector4, time: float, growth: float, release: float) -> void:
	count = 0
	frame = Transform3D.IDENTITY
	motion = time
	birth = clampf((growth - 0.266) / 0.464, 0.0, 1.0)
	leave = release
	cut = spec.z
	model_seed = spec.w
	mounting = Transform3D.IDENTITY
	if cut > 0.0:
		var yaw := 0.337 if cut == 1.0 else -0.38
		var angle := (model_seed - 0.5)*0.443
		mounting = xy(angle) * xz(yaw) * yz(0.274*model_seed-0.139)
		if cut == 2.0:
			mounting = mounting.scaled(Vector3(-1, 1, 1))
	pass


func upload() -> void:
	image.set_data(WIDTH, CAPACITY, false, Image.FORMAT_RGBAF, data.to_byte_array())
	texture.update(image)
	pass


func add(pose: Transform3D, surface: Surface, finish: Finish, tint: float, stroke_weight: float,
		shape: Vector4 = Vector4.ZERO, extra: Vector4 = Vector4.ZERO) -> void:
	var part := mounting * frame * pose
	var col := count * WIDTH
	var b := part.basis
	var pos := part.origin
	data[col] = Vector4(b.x.x, b.x.y, b.x.z, surface)
	data[col + 1] = Vector4(b.y.x, b.y.y, b.y.z, finish)
	data[col + 2] = Vector4(b.z.x, b.z.y, b.z.z, tint)
	data[col + 3] = Vector4(pos.x, pos.y, pos.z, stroke_weight)
	data[col + 4] = shape
	data[col + 5] = extra
	count += 1
	pass


## A short rebound with an exact unit scale at rest.
func stroke(start: float, end: float) -> float:
	var t := clampf((birth - start) / (end - start), 0.0, 1.0)
	var d := 10.0 * (t - 0.78)
	return smoothstep(0.0, 0.84, t) + 0.053 * exp(-0.693147 * d * d) * (1.0 - smoothstep(0.8, 1.0, t))


static func noise(n: float) -> float:
	return fposmod(52.982 * fposmod(n * 0.06711056 + 0.131, 1.0), 1.0)


static func size_factors(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(x, y, z)), Vector3.ZERO)


static func xy(angle: float) -> Transform3D:
	return Transform3D(Basis(Z, angle), Vector3.ZERO)


static func xz(angle: float) -> Transform3D:
	return Transform3D(Basis(Y, angle), Vector3.ZERO)


static func yz(angle: float) -> Transform3D:
	return Transform3D(Basis(X, angle), Vector3.ZERO)


static func at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func sphere(pos: Vector3, r: float, tint: float, light: float, finish: Finish = Finish.OPAL) -> void:
	var pose := size_factors(r, r, r).translated(pos)
	add(pose, Surface.SPHERE, finish, tint, light, Vector4(1.0, 1.0, 0.0, 0.0))
	pass


func triangle(a: Vector3, b: Vector3, c: Vector3, finish: Finish, tint: float, light: float) -> void:
	var pose := Transform3D(Basis(c - a, b - a, Vector3.ZERO), a)
	add(pose, Surface.TRIANGLE, finish, tint, light)
	pass


func rod(a: Vector3, b: Vector3, thickness: float, finish: Finish, tint: float, light: float) -> void:
	var axis := b - a
	var dir := axis.normalized()
	var right := dir.cross(Z if absf(dir.z) < 0.92 else X).normalized()
	var pose := Transform3D(Basis(right * thickness, dir.cross(right) * thickness, axis), a)
	add(pose, Surface.ROD, finish, tint, light)
	pass


## Long axis points from a to b. The two cuts are fractions of that axis.
func gem(a: Vector3, b: Vector3, width: float, finish: Finish, tint: float, light: float,
		sides: int = 6, top: float = 0.5, bottom: float = 0.5) -> void:
	var axis := b-a
	var pose := size_factors(width, 0.5*axis.length(), width)
	if axis.length_squared() > 1e-12:
		pose.basis = Basis(Quaternion(Vector3.UP, axis.normalized())) * pose.basis
	pose.origin = (a+b)*0.5
	add(pose, Surface.GEM, finish, tint, light, Vector4(sides, top, bottom, 0))
	pass


func hoop(pose: Transform3D, radius: float, thickness: float, finish: Finish, tint: float, light: float) -> void:
	add(pose, Surface.RING, finish, tint, light, Vector4(radius, thickness, 0, 0))
	pass


func column(pose: Transform3D, sides: int, finish: Finish, tint: float, light: float) -> void:
	add(pose, Surface.COLUMN, finish, tint, light, Vector4(sides, PI/sides, 0, 0))
	pass


func disc(pose: Transform3D, radius: float, width: float, finish: Finish, tint: float, light: float,
		amount: float = 1.0, angle: float = 0.0) -> void:
	add(pose, Surface.DISC, finish, tint, light, Vector4(radius, width, amount, angle))
	pass


func leaf(pose: Transform3D, width: float, length: float, hinge: float, twist: float,
		finish: Finish, tint: float, light: float) -> void:
	var dims := Vector4(width, length, hinge, 0)
	add(pose, Surface.PETALS, finish, tint, light, dims, Vector4(0, twist, 0, 0))
	pass


## A parabolic rail with a round cross section. Bend is the vector from
## the midpoint of the chord to the crest.
func arch(a: Vector3, b: Vector3, bend: Vector3, width: float, finish: Finish, tint: float, light: float) -> void:
	var normal := (b-a).cross(bend).normalized()
	var axis := Basis(b-a, bend, normal*width)
	var shape := Vector4(width/maxf(0.0001, bend.length()), 0, 0, 0)
	add(Transform3D(axis, a), Surface.JET, finish, tint, light, shape)
	pass
