extends RefCounted

## Construct a visual hull on a worker. The front and second drawings share
## one axis. Sampling their intersection makes every point valid in both
## views, including the fine gaps between two adjacent strokes.
const Ink = preload("res://agent/views/visuals/particle_assembly_art/AssemblyStencils.gd")
enum Piece { ANSWER, COSMOS, PAPER, SONG, VOYAGE, INK, WISH }
const DRAWINGS := [
	[Ink.QUESTION, Ink.KEY], [Ink.EYE, Ink.SATURN], [Ink.BOOK, Ink.CRANE],
	[Ink.QUILL, Ink.NOTES], [Ink.CRESCENT, Ink.SAIL], [Ink.MOUNTAIN, Ink.WATER],
	[Ink.HEART, Ink.STAR, Ink.INFINITY_LOOP],
]
const HALF_SIZE := [
	Vector3(0.65, 1.025, 0.541), Vector3(1.145, 0.79, 1.135), Vector3(1.075, 0.907, 0.887),
	Vector3(0.92, 1.025, 1.117), Vector3(0.98, 0.972, 0.918), Vector3(1.01, 0.946, 1.02),
	Vector3(0.915, 0.856, 0.919),
]
const VERTICAL := [Piece.COSMOS, Piece.SONG, Piece.INK, Piece.WISH]
const ROWS := 4
const RESOLUTION := 384
const GRID := 80
const SVG := """<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
<g stroke="white" fill="none" stroke-width="0" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>"""


static func stencil(path: String, extent: int) -> PackedByteArray:
	var image := Image.new()
	var error := image.load_svg_from_string(SVG % path)
	if error != OK:
		push_error("Unable to rasterize projection paths")
		return PackedByteArray()
	image = image.get_region(image.get_used_rect())
	image.resize(extent, extent, Image.INTERPOLATE_BILINEAR)
	var pixels := image.get_data()
	var mask := PackedByteArray()
	mask.resize(extent * extent)
	for i in range(mask.size()):
		if pixels[4 * i + 3] >= 102:
			mask[i] = 2 if pixels[4 * i + 1] < 128 else 1
	return mask


## Each 8-bit channel of W carries a ray's exposure and one accent bit.
## These integers are exact in the RGBAF texture, even with three views.
static func channel(exposure: float, accent: bool) -> int:
	return clampi(roundi(64.0 * exposure), 13, 127) + (128 if accent else 0)


static func build(piece: Piece, count: int, rows: int = ROWS) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xB1037 + int(piece) * 431
	var points := PackedFloat32Array()
	points.resize(4 * count * rows)
	var size: Vector3 = HALF_SIZE[piece]
	var paths: Array = DRAWINGS[piece]
	if paths.size() == 3:
		sample_volume(points, count, rows, size, paths, rng)
		return points
	var vertical := piece in VERTICAL
	var a := slices(stencil(paths[0], RESOLUTION), vertical)
	var b := slices(stencil(paths[1], RESOLUTION), vertical)
	var total := Vector3.ZERO
	var cumulative := PackedFloat32Array()
	for i in range(RESOLUTION):
		var na := float(a[i].size())
		var nb := float(b[i].size())
		if na * nb > 0.0:
			total += Vector3(na, nb, 0.60 * sqrt(na * nb) + 0.20 * (na + nb))
		cumulative.append(total.z)
	var index := 0
	var n := count * rows
	for column in range(RESOLUTION):
		var front := a[column]
		var side := b[column]
		if front.is_empty() or side.is_empty():
			continue
		var mass := cumulative[column] - (cumulative[column - 1] if column > 0 else 0.0)
		var ea := float(front.size()) * total.z / (mass * total.x)
		var eb := float(side.size()) * total.z / (mass * total.y)
		var end := roundi(n * cumulative[column] / total.z)
		# Latin hypercube sampling per layer. Neither a small viewport nor the
		# extra rows can pick only one phase of a repeating hatch pattern.
		for layer in range(rows):
			var start := index + posmod(layer - index, rows)
			if start >= end:
				continue
			var bins := ceili(float(end - start) / rows)
			var order := PackedInt32Array()
			order.resize(bins)
			for j in range(bins):
				var other := rng.randi_range(0, j)
				order[j] = order[other]
				order[other] = j
			for j in range(bins):
				var u := front[mini(front.size() - 1, int((j + rng.randf()) * front.size() / bins))]
				var v := side[mini(side.size() - 1, int((order[j] + rng.randf()) * side.size() / bins))]
				var x := (column + rng.randf()) * 2.0 / RESOLUTION - 1.0
				var y := 1.0 - (absi(u) - rng.randf()) * 2.0 / RESOLUTION
				var z := 1.0 - (absi(v) - rng.randf()) * 2.0 / RESOLUTION
				var pos := Vector3(-y, -x, -z) if vertical else Vector3(x, y, z)
				var accent := u < 0 if piece == Piece.ANSWER else v < 0
				var exposure := channel(ea, u < 0) + (channel(eb, accent) << 8)
				store_sample(points, start + j * rows, count, rows, pos * size, exposure)
		index = end
	return points


## Entries are one-based so the sign can carry the accent flag at row zero.
static func slices(mask: PackedByteArray, vertical: bool) -> Array[PackedInt32Array]:
	var result: Array[PackedInt32Array] = []
	for i in range(RESOLUTION):
		var line := PackedInt32Array()
		for j in range(RESOLUTION):
			var value := mask[i * RESOLUTION + j if vertical else j * RESOLUTION + i]
			if value != 0:
				line.append(j + 1 if value == 1 else -j - 1)
		result.append(line)
	return result


static func store_sample(points: PackedFloat32Array, i: int, count: int, rows: int, pos: Vector3, exposure: int) -> void:
	var base := 4 * ((i % rows) * count + floori(float(i) / rows))
	points[base] = pos.x
	points[base + 1] = pos.y
	points[base + 2] = pos.z
	points[base + 3] = exposure
	pass


## The third drawing constrains depth as well as width. First enumerate the
## intersection of all three silhouettes. Thin rays need more samples per
## voxel than deep ones. Balance the three projections, then normalize each
## ray's remaining brightness difference without moving any particles.
static func sample_volume(points: PackedFloat32Array, count: int, rows: int, size: Vector3, paths: Array, rng: RandomNumberGenerator) -> void:
	var a := stencil(paths[0], GRID)
	var b := stencil(paths[1], GRID)
	var c := stencil(paths[2], GRID)
	var voxels: Array[Vector3i] = []
	var lengths := PackedVector3Array()
	lengths.resize(GRID * GRID)
	for y in range(GRID):
		for x in range(GRID):
			var u := y * GRID + x
			if not a[u]:
				continue
			for z in range(GRID):
				# Positive Z points right in the star and up in the loop.
				var v := y * GRID + (GRID - 1 - z)
				var w := z * GRID + x
				if b[v] and c[w]:
					voxels.append(Vector3i(u, v, w))
					lengths[u].x += 1.0
					lengths[v].y += 1.0
					lengths[w].z += 1.0
	var flux := PackedVector3Array()
	flux.resize(GRID * GRID)
	var cumulative := PackedFloat32Array()
	var mass := 0.0
	for ray in voxels:
		var share := 1.0 / lengths[ray.x].x + 1.0 / lengths[ray.y].y + 1.0 / lengths[ray.z].z
		flux[ray.x].x += share
		flux[ray.y].y += share
		flux[ray.z].z += share
		mass += share
		cumulative.append(mass)
	var k := 0
	for i in range(count * rows):
		var target := (i + rng.randf()) * mass / (count * rows)
		while k + 1 < voxels.size() and cumulative[k] < target:
			k += 1
		var ray := voxels[k]
		var exposure := channel(3.0 / flux[ray.x].x, a[ray.x] == 2)
		exposure += channel(3.0 / flux[ray.y].y, b[ray.y] == 2) << 8
		exposure += channel(3.0 / flux[ray.z].z, c[ray.z] == 2) << 16
		var offsets := Vector3(rng.randf(), rng.randf(), rng.randf())
		var pos := Vector3(ray.x % GRID, floori(float(ray.x) / GRID), floori(float(ray.z) / GRID))
		pos = ((pos + offsets) * (2.0 / GRID) - Vector3.ONE) * Vector3(1.0, -1.0, -1.0)
		store_sample(points, i, count, rows, pos * size, exposure)
	pass
