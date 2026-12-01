class_name VerticalDitherSdf
extends RefCounted

## CPU bake of the two textures the vertical-bar dither needs. Ported from the standalone
## CodeRabbit recreation (statico/cool-web-fx, Unlicense), which rebuilds both assets locally:
##
## - [method encode_mask] turns a flat silhouette into a normalized signed distance field with a
##   Felzenszwalb exact Euclidean distance transform. The source site ships a pre-baked MSDF of its
##   own artwork; baking from the mask keeps this effect art-free.
## - [method glyph_atlas] regenerates the 360x40 "vertical_lines" sprite strip their CDN serves:
##   nine 40 px cells, each a centred bar whose width is `index * 4` px.
##
## Both are pure functions over [Image]/[PackedByteArray], so they can be baked and tested without
## a renderer.

const ATLAS_CELL := 40
const ATLAS_STEPS := 9
const ATLAS_BAR_STEP := 4
## Large finite stand-in for infinity: the 1D transform subtracts distances, and a real INF would
## turn that subtraction into NaN.
const INF := 1e20


## Normalized signed distance field of [param mask]: 0.5 is the silhouette edge, below is inside.
## [param spread] is the pixel range that maps onto the field's 0..1 range, exactly like the
## source's `SDF_SPREAD`.
##
## Both loops run over raw bytes: [method Image.get_pixel] and [method Image.set_pixel] cost about a
## microsecond each, which turned a 256² bake into a 200 ms frame hitch when the effect first
## appeared.
static func encode_mask(mask: Image, spread: float) -> Image:
	var side := mask.get_width()
	var source := mask
	if source.get_format() != Image.FORMAT_RGBA8:
		source = mask.duplicate() as Image
		source.convert(Image.FORMAT_RGBA8)
	var pixels := source.get_data()
	var inside := PackedByteArray()
	var outside := PackedByteArray()
	inside.resize(side * side)
	outside.resize(side * side)
	for index in range(side * side):
		var is_inside := pixels[index * 4] > 127
		inside[index] = 1 if is_inside else 0
		outside[index] = 0 if is_inside else 1
	# 0 on the silhouette and > 0 outside it, and the other way round.
	var distance_from_shape := distance_field(inside, side)
	var distance_from_background := distance_field(outside, side)
	var data := PackedByteArray()
	data.resize(side * side)
	for index in range(side * side):
		var signed := distance_from_shape[index] - distance_from_background[index]
		var normalized := clampf(0.5 - signed / (2.0 * maxf(spread, 0.0001)), 0.0, 1.0)
		data[index] = roundi(normalized * 255.0)
	return Image.create_from_data(side, side, false, Image.FORMAT_R8, data)


## Euclidean distance (in pixels) from every texel to the nearest texel where [param mask] is 1.
static func distance_field(mask: PackedByteArray, side: int) -> PackedFloat64Array:
	var field := PackedFloat64Array()
	field.resize(side * side)
	for index in range(side * side):
		field[index] = 0.0 if mask[index] == 1 else INF
	var line := PackedFloat64Array()
	line.resize(side)
	for x in range(side):
		for y in range(side):
			line[y] = field[y * side + x]
		var transformed := transform_1d(line)
		for y in range(side):
			field[y * side + x] = transformed[y]
	for y in range(side):
		for x in range(side):
			line[x] = field[y * side + x]
		var transformed := transform_1d(line)
		for x in range(side):
			field[y * side + x] = sqrt(maxf(transformed[x], 0.0))
	return field


## Felzenszwalb 1D squared-distance transform of a row of function values.
static func transform_1d(values: PackedFloat64Array) -> PackedFloat64Array:
	var count := values.size()
	var result := PackedFloat64Array()
	result.resize(count)
	if count == 0:
		return result
	var parabola := PackedInt32Array()
	parabola.resize(count)
	var boundary := PackedFloat64Array()
	boundary.resize(count + 1)
	var k := 0
	parabola[0] = 0
	boundary[0] = -INF
	boundary[1] = INF
	# The parabola intersection is inlined: this loop runs side² times per axis, and a helper call
	# per step tripled the bake time.
	for q in range(1, count):
		var lifted := values[q] + float(q * q)
		var start := parabola[k]
		var s := (lifted - (values[start] + float(start * start))) / float(2 * q - 2 * start)
		while s <= boundary[k] and k > 0:
			k -= 1
			start = parabola[k]
			s = (lifted - (values[start] + float(start * start))) / float(2 * q - 2 * start)
		k += 1
		parabola[k] = q
		boundary[k] = s
		boundary[k + 1] = INF
	k = 0
	for q in range(count):
		while boundary[k + 1] < float(q):
			k += 1
		var delta := float(q - parabola[k])
		result[q] = delta * delta + values[parabola[k]]
	return result


## The source's regenerated sprite strip: nine cells, bar width grows 4 px per step.
static func glyph_atlas() -> Image:
	var image := Image.create(ATLAS_CELL * ATLAS_STEPS, ATLAS_CELL, false, Image.FORMAT_R8)
	for step in range(ATLAS_STEPS):
		var bar_width := step * ATLAS_BAR_STEP
		if bar_width <= 0:
			continue
		var left := step * ATLAS_CELL + (ATLAS_CELL - bar_width) / 2
		for x in range(left, left + bar_width):
			for y in range(ATLAS_CELL):
				image.set_pixel(x, y, Color.WHITE)
	return image
