extends RefCounted

## Parametric compass constructions for the central aperture and retained proofs.
const K := GeometricGenesis.GeometryKind
# The same angular harmonics drive the live mesh and the archived medallion.
# Entry 1 uses the two-wheel construction directly.
const LOBES: Array[Vector3] = [
	Vector3(-0.38, 0.165, 0.57), Vector3.ZERO, Vector3(-0.746, 0.0, 0.0),
	Vector3(0.54, -0.092, -0.34), Vector3(-0.72, 0.113, -0.51), Vector3(-0.57, 0.062, 0.0),
]


## Unit-radius ruler and compass paths are reused for the aperture, the flight
## to a wing and the final impression. Closed curves share their first and last vertex.
static func construction_paths(kind: int, sides: int) -> Array[PackedVector2Array]:
	var paths: Array[PackedVector2Array] = []
	var angle := TAU / float(sides)
	var vertices := VisualEffect.polygon_points(Vector2.ZERO, 1.0, sides, -PI * 0.5)
	vertices.append(vertices[0])
	match kind:
		K.STAR:
			# A step of two closes one circuit for odd n, two for even n.
			var count := 1 if sides % 2 == 1 else 2
			for start in count:
				var loop := PackedVector2Array()
				for i in sides / count + 1:
					loop.append(vertices[(start + i*2) % sides])
				paths.append(loop)
		K.ROSETTE:
			for i in sides:
				var circle := VisualEffect.polygon_points(vertices[i] * 0.5, 0.5, 40, 0.0)
				circle.append(circle[0])
				paths.append(circle)
		K.RADIAL:
			paths.append(vertices)
			for i in sides:
				paths.append(PackedVector2Array([Vector2.ZERO, vertices[i]]))
		K.NESTED:
			for layer in 4:
				var ring := VisualEffect.polygon_points(Vector2.ZERO, pow(0.71, layer), sides, -PI*0.5 + angle * 0.5 * layer)
				ring.append(ring[0])
				paths.append(ring)
		K.WEAVE:
			# The envelope of chords from φ to −(n−1)φ is an n-cusped hypocycloid.
			var envelope := PackedVector2Array()
			var steps := sides * 30
			for i in steps + 1:
				var phi := TAU * i / steps
				var a := Vector2.UP.rotated(phi)
				var b := Vector2.UP.rotated((1 - sides) * phi)
				envelope.append(a.lerp(b, 1.0 / sides))
				if i % 3 == 0 and i % 30 != 0:
					paths.append(PackedVector2Array([a, b]))
			paths.push_front(envelope)
		_:
			var curve := PackedVector2Array()
			var steps := sides * 64 if kind == K.LISSAJOUS or kind == K.ROSE else 240
			for i in steps + 1:
				var u := float(i) / steps
				var t := u * TAU
				match kind:
					K.ELLIPSE:
						curve.append(Vector2(cos(t), sin(t) * 0.61))
					K.PARABOLA:
						var x := 2.0 * u - 1.0
						curve.append(Vector2(x * 0.74, 1.26 * x * x - 0.62))
					K.ROSE:
						t *= 0.5 if sides % 2 == 1 else 1.0
						curve.append(Vector2.from_angle(t) * cos(float(sides) * t))
					K.LISSAJOUS:
						curve.append(Vector2(sin((sides - 1) * t), sin(sides * t)) * 0.73)
					K.SPIRAL:
						curve.append(Vector2.from_angle(t * 3.5) * u)
			paths.append(curve)
	return paths


static func winding_paths(form: Vector4) -> Array[PackedVector2Array]:
	var result: Array[PackedVector2Array] = []
	var lobes := LOBES[int(form.z)]
	var steps := 36 * int(form.x - form.y)
	for strand in 5:
		var points := PackedVector2Array()
		var lane := float(strand-2) * 0.5
		for step in steps + 1:
			var t := TAU * step / steps
			var a := t * form.x
			var k := t * (form.x - form.y)
			if form.z == 1.0:
				points.append(Vector2.from_angle(a + lane*0.12)*0.72 + Vector2.from_angle(t*form.y - lane*0.18)*0.355)
			else:
				a += lobes.x*sin(k) + lobes.y*sin(2.0*k + lobes.z)
				var r := 0.745 + 0.255*cos(k + 0.19*lane) + 0.076*lane
				points.append(Vector2.from_angle(a + lane*0.091)*r)
		result.append(points)
	return result
