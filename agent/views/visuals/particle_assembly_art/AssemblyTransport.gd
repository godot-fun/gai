extends RefCounted

## Pack normalized positions and weight in one float texture row.
## No scene objects or rendering resources are touched by worker jobs.
static func pack_points(points: Array, count: int) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(count * 4)
	for i in range(count):
		var sample_data: Dictionary = points[int(float(i) * points.size() / count)]
		var p: Vector3 = sample_data["point"]
		data[4 * i] = p.x
		data[4 * i + 1] = p.y
		data[4 * i + 2] = p.z
		data[4 * i + 3] = sample_data["weight"]
	return data


static func image(data: PackedFloat32Array, columns: int = 0) -> Image:
	var count := data.size() >> 2
	var width := columns if columns > 0 else count
	return Image.create_from_data(width, floori(float(count) / width), false, Image.FORMAT_RGBAF, data.to_byte_array())


static func identity(count: int) -> PackedInt32Array:
	var indices := PackedInt32Array()
	indices.resize(count)
	for index in range(count):
		indices[index] = index
	return indices


## Interleave 10 bits per axis. Depth gets less weight than projected XY.
static func spread_bits(value: int) -> int:
	var n := clampi(value, 0, 1023)
	n = (n | (n << 16)) & 0x030000ff
	n = (n | (n << 8)) & 0x0300f00f
	n = (n | (n << 4)) & 0x030c30c3
	return (n | (n << 2)) & 0x09249249


static func spatial_order(points: PackedVector3Array) -> PackedInt64Array:
	var keys := PackedInt64Array()
	keys.resize(points.size())
	for i in range(points.size()):
		var p := points[i]
		var x := spread_bits(int(512.0 + 365.0 * p.x))
		var y := spread_bits(int(512.0 + 365.0 * p.y))
		var z := spread_bits(int(512.0 + 365.0 * p.z))
		keys[i] = ((x | (y << 1) | (z << 2)) << 16) | i
	keys.sort()
	return keys


## Predict which sample will be passing through the middle of a moving
## strand. Matching leaves the canonical vertex order and topology intact.
static func project(data: PackedFloat32Array, basis: Basis, flow: float, period: int, drivers: int = 0) -> PackedVector3Array:
	# Extra optical samples ride with the driver at the same column.
	var points := PackedVector3Array()
	points.resize(drivers if drivers > 0 else data.size() >> 2)
	for i in range(points.size()):
		var sample_id := i
		if period > 0:
			var strand := floori(float(i) / period)
			var speed := 54.0 if period == points.size() else 8.0 + 1.5 * float(strand % 4)
			sample_id = strand * period + (i + int(flow * speed)) % period
		var offset := sample_id * 4
		var p := basis * Vector3(data[offset], data[offset + 1], data[offset + 2])
		p.z *= 0.34
		points[i] = p
	return points


## Match equal-mass blocks, then test exchanges at successively finer scales.
## The dot product is half the reduction of the squared transport cost.
static func match_points(a: PackedVector3Array, b: PackedVector3Array, previous: PackedInt32Array, ribbon: PackedInt32Array = PackedInt32Array()) -> PackedFloat32Array:
	var count := a.size()
	var src := spatial_order(a)
	var dst := spatial_order(b)
	var assigned := PackedInt32Array()
	var neighbor := PackedInt32Array()
	assigned.resize(count)
	neighbor.resize(count)
	var direct_cost := 0.0
	var sorted_cost := 0.0
	for k in range(count):
		var i := src[k] & 65535
		var j := dst[k] & 65535
		assigned[i] = j
		neighbor[j] = dst[(k + 1) % count] & 65535
		direct_cost += a[i].distance_squared_to(b[i])
		sorted_cost += a[i].distance_squared_to(b[j])
	if not ribbon.is_empty():
		return encode_route(ribbon, neighbor, previous)
	if direct_cost < sorted_cost:
		assigned = identity(count)
	for gap: int in [128, 32, 8, 2, 1]:
		for k in range(count - gap):
			var i := src[k] & 65535
			var j := src[k + gap] & 65535
			var u := assigned[i]
			var v := assigned[j]
			if (a[i] - a[j]).dot(b[v] - b[u]) > 0.0:
				assigned[i] = v
				assigned[j] = u
	return encode_route(assigned, neighbor, previous)


static func encode_route(assigned: PackedInt32Array, neighbor: PackedInt32Array, previous: PackedInt32Array) -> PackedFloat32Array:
	var count := assigned.size()
	var inverse := PackedInt32Array()
	inverse.resize(count)
	var result := PackedFloat32Array()
	result.resize(count * 4)
	for i in range(count):
		inverse[assigned[previous[i]]] = i
	for i in range(count):
		var target := assigned[previous[i]]
		result[4 * i] = previous[i]
		result[4 * i + 1] = target
		result[4 * i + 2] = inverse[neighbor[target]]
		result[4 * i + 3] = inverse[neighbor[neighbor[target]]]
	return result


## Unroll the moving strands into one ordered band. Each half of a DNA
## rung travels with its adjacent backbone. One strand runs in reverse so
## both ends join when the double helix folds back into a closed loop.
static func ribbon_order(count: int, period: int, flow: float) -> PackedInt64Array:
	var keys := PackedInt64Array()
	keys.resize(count)
	for i in range(count):
		var phase := 0.0
		if period > 0:
			var strand := floori(float(i) / period)
			var speed := 8.0 + 1.5 * float(strand % 4)
			phase = fposmod(float(i) + flow * speed, period) / period
		else:
			var along := floorf(float(i) / 6.0) / 359.0
			var reverse := i % 2 == 1
			if i >= 2160:
				along = (floorf(float(i - 2160) / 30.0) + 0.5) / 28.0
				reverse = (i - 2160) % 30 >= 15
			phase = 1.0 - 0.5 * along if reverse else 0.5 * along
		keys[i] = (int(phase * 1000000.0) << 16) | i
	keys.sort()
	return keys


## Search both orientations and the seam offset by coarse-to-fine sampling.
## Keeping the cyclic order avoids tearing filaments at a crossing.
static func match_ribbons(a: PackedVector3Array, b: PackedVector3Array, period_a: int, period_b: int, flow: float) -> PackedInt32Array:
	var count := a.size()
	var first := ribbon_order(count, period_a, flow)
	var second := ribbon_order(count, period_b, flow)
	var best := INF
	var offset := 0
	var direction := 1
	for stride: int in [75, 5, 1]:
		var span := count if stride == 75 else 15 * stride
		var center := offset
		for sign_dir: int in [-1, 1]:
			for shift in range(center - span, center + span, stride):
				var score := 0.0
				for j in range(0, count, 25):
					var i := first[j] & 65535
					var k := second[posmod(sign_dir * j + shift, count)] & 65535
					score += a[i].distance_squared_to(b[k])
					if score > best:
						break
				if score < best:
					best = score
					direction = sign_dir
					offset = shift
	var result := PackedInt32Array()
	result.resize(count)
	for j in range(count):
		result[first[j] & 65535] = second[posmod(direction * j + offset, count)] & 65535
	return result
