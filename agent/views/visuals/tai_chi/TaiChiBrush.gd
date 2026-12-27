extends RefCounted

## The four glyphs are small brush scores on a 100-unit square. Each stroke
## stores a cubic spine followed by the initial, loaded and departing widths.
const STROKES := [
	[
		[4, 55, 21, 62, 75, 34, 99, 46, 4, 7, 15],
	],
	[
		[6, 20, 25, 24, 70, 3, 94, 12, 2, 6, 9],
		[29, 33, 31, 39, 32, 59, 32, 69, 7, 5, 4],
		[29, 33, 40, 33, 60, 27, 71, 29, 2, 4, 9],
		[71, 29, 70, 42, 69, 58, 66, 68, 9, 6, 4],
		[33, 49, 44, 48, 54, 45, 66, 45, 2, 5, 3],
		[51, 31, 51, 43, 50, 53, 49, 65, 6, 5, 3],
		[31, 66, 41, 66, 59, 62, 67, 64, 4, 4, 5],
		[12, 37, 15, 43, 14, 71, 13, 85, 4, 6, 8],
		[12, 85, 33, 80, 69, 78, 84, 80, 7, 5, 6],
		[89, 29, 91, 38, 87, 71, 83, 90, 7, 8, 3],
	],
	[
		[17, 23, 33, 25, 66, 10, 88, 15, 3, 6, 8],
		[1, 56, 22, 59, 67, 32, 99, 42, 3, 8, 10],
		[37, 21, 41, 52, 34, 80, 3, 94, 6, 12, 0.3],
		[65, 15, 70, 32, 61, 80, 65, 101, 10, 8, 1.5],
	],
	[
		[21, 21, 35, 26, 63, 8, 83, 15, 3, 6, 9],
		[6, 50, 29, 53, 66, 30, 97, 42, 3, 6, 11],
		[54, 15, 55, 42, 39, 85, 1, 96, 8, 13, 0.3],
		[48, 43, 59, 56, 74, 80, 104, 83, 1, 9, 16],
	],
]


## The left radical is shared by both names on the divided horizon.
const MOUND := [
	[8, 20, 16, 21, 29, 13, 35, 14, 3, 6, 8],
	[35, 14, 34, 18, 27, 29, 21, 41, 10, 6, 4],
	[21, 41, 43, 53, 39, 78, 18, 65, 4, 9, 1],
	[12, 18, 16, 34, 12, 81, 14, 99, 9, 7, 3],
]
const YANG := MOUND + [
	[46, 20, 51, 38, 48, 67, 50, 87, 6, 7, 4],
	[45, 21, 55, 21, 76, 14, 87, 14, 2, 6, 10],
	[87, 14, 88, 34, 86, 70, 84, 85, 10, 8, 6],
	[50, 48, 61, 48, 73, 42, 80, 45, 2, 5, 6],
	[50, 79, 62, 80, 78, 75, 86, 76, 5, 5, 7],
]
const YIN := MOUND + [
	[49, 14, 56, 44, 51, 80, 31, 95, 6, 11, 0.4],
	[49, 14, 63, 12, 78, 9, 89, 10, 2, 5, 9],
	[89, 10, 90, 28, 91, 78, 87, 93, 10, 7, 10],
	[87, 93, 82, 92, 74, 83, 70, 80, 9, 5, 0.3],
	[52, 38, 59, 39, 73, 32, 79, 34, 2, 5, 6],
	[51, 63, 60, 65, 73, 57, 78, 59, 2, 5, 6],
]


## Two matching brush scores for the divination hub.
const QUESTION := [
	[ # 问
		[13, 7, 21, 9, 27, 13, 28, 20, 3, 9, 6],
		[11, 25, 15, 43, 13, 78, 10, 93, 5, 8, 3],
		[35, 16, 45, 18, 69, 8, 86, 13, 2, 6, 9],
		[86, 13, 83, 33, 90, 73, 85, 91, 9, 7, 10],
		[85, 91, 80, 90, 76, 84, 65, 80, 9, 6, 0.5],
		[32, 39, 37, 47, 35, 60, 37, 71, 5, 7, 4],
		[32, 39, 44, 38, 57, 32, 66, 36, 2, 5, 8],
		[66, 36, 66, 46, 63, 55, 61, 68, 8, 7, 4],
		[36, 67, 45, 67, 57, 62, 65, 64, 3, 6, 7],
	],
	[ # 卦
		[11, 23, 23, 26, 39, 15, 50, 19, 2, 5, 8],
		[29, 5, 35, 12, 30, 29, 30, 42, 8, 6, 5],
		[4, 46, 11, 49, 43, 34, 56, 40, 2, 6, 8],
		[10, 64, 18, 66, 37, 56, 50, 59, 2, 5, 7],
		[28, 47, 34, 53, 30, 74, 30, 81, 8, 6, 5],
		[4, 86, 16, 92, 40, 77, 59, 72, 5, 9, 1],
		[65, 6, 71, 13, 62, 70, 65, 97, 8, 8, 2],
		[66, 38, 75, 41, 88, 46, 95, 57, 1, 7, 10],
	],
]


## In trigram order: 乾、兑、离、震、巽、坎、艮、坤.
const ELEMENTS := [
	STROKES[3],
	[ # 泽
		[10, 13, 17, 16, 20, 17, 23, 25, 3, 8, 6],
		[4, 39, 9, 41, 15, 41, 19, 48, 2, 8, 7],
		[9, 77, 15, 89, 18, 64, 31, 41, 9, 7, 0.3],
		[33, 17, 47, 19, 67, 10, 81, 12, 2, 6, 9],
		[81, 12, 73, 28, 55, 44, 28, 52, 9, 7, 0.5],
		[39, 19, 54, 33, 72, 42, 96, 43, 2, 7, 9],
		[37, 58, 50, 60, 69, 51, 84, 54, 1, 6, 6],
		[27, 76, 46, 78, 72, 67, 94, 70, 1, 5, 8],
		[60, 44, 63, 54, 59, 82, 59, 97, 8, 8, 2],
	],
	[ # 火
		[19, 30, 21, 36, 29, 45, 26, 53, 2, 10, 6],
		[77, 23, 72, 36, 65, 43, 55, 49, 10, 8, 0.5],
		[49, 7, 54, 36, 44, 78, 5, 94, 8, 11, 0.5],
		[49, 40, 56, 58, 76, 83, 98, 86, 1, 8, 14],
	],
	[ # 雷
		[25, 10, 41, 13, 63, 4, 78, 8, 2, 5, 7],
		[13, 19, 13, 25, 14, 29, 9, 36, 2, 7, 6],
		[13, 24, 33, 22, 72, 17, 91, 20, 2, 5, 8],
		[91, 20, 90, 23, 86, 27, 82, 31, 8, 7, 0.3],
		[49, 11, 53, 17, 48, 39, 49, 50, 7, 6, 2],
		[21, 33, 28, 34, 32, 31, 40, 31, 2, 4, 5],
		[18, 45, 24, 46, 33, 42, 40, 42, 2, 4, 4],
		[58, 31, 66, 30, 71, 27, 77, 30, 2, 4, 5],
		[58, 42, 65, 40, 73, 40, 81, 43, 2, 5, 4],
		[22, 56, 25, 64, 25, 85, 25, 96, 6, 6, 4],
		[23, 57, 39, 56, 60, 51, 78, 53, 2, 4, 7],
		[78, 53, 78, 66, 75, 84, 72, 94, 8, 7, 4],
		[26, 74, 43, 73, 63, 68, 73, 70, 1, 4, 4],
		[48, 55, 51, 64, 49, 80, 48, 89, 7, 6, 3],
		[25, 91, 38, 90, 62, 86, 72, 89, 3, 5, 5],
	],
	[ # 风
		[23, 16, 25, 42, 27, 70, 4, 95, 6, 10, 0.4],
		[23, 17, 41, 16, 55, 10, 76, 12, 1, 5, 9],
		[76, 12, 70, 49, 74, 81, 94, 91, 8, 8, 10],
		[94, 91, 95, 88, 94, 78, 96, 70, 9, 5, 0.5],
		[61, 30, 59, 49, 45, 71, 20, 83, 9, 6, 0.5],
		[33, 35, 45, 43, 60, 61, 65, 73, 1, 6, 7],
	],
	[ # 水
		[8, 40, 18, 41, 29, 34, 37, 35, 2, 6, 9],
		[37, 35, 32, 52, 16, 73, 2, 81, 8, 7, 0.3],
		[48, 6, 52, 19, 50, 77, 49, 92, 8, 8, 8],
		[49, 92, 46, 89, 39, 83, 33, 79, 8, 7, 0.3],
		[81, 21, 78, 30, 63, 41, 56, 43, 10, 7, 0.4],
		[51, 32, 60, 52, 78, 74, 98, 77, 1, 7, 12],
	],
	[ # 山
		[48, 8, 53, 19, 47, 51, 48, 79, 10, 8, 5],
		[13, 40, 17, 48, 13, 67, 13, 86, 5, 9, 9],
		[13, 86, 34, 80, 65, 77, 84, 77, 7, 6, 4],
		[88, 33, 92, 41, 86, 72, 83, 89, 9, 9, 4],
	],
	[ # 地
		[4, 44, 13, 44, 26, 37, 36, 38, 1, 6, 7],
		[21, 15, 23, 26, 21, 49, 21, 68, 8, 8, 4],
		[5, 75, 15, 73, 28, 66, 39, 59, 9, 6, 0.4],
		[31, 55, 46, 48, 70, 33, 88, 27, 2, 6, 8],
		[88, 27, 87, 44, 83, 55, 78, 62, 9, 6, 6],
		[78, 62, 76, 61, 72, 56, 70, 54, 6, 5, 0.4],
		[62, 6, 66, 16, 61, 54, 62, 72, 8, 7, 1],
		[43, 25, 46, 35, 41, 60, 43, 79, 7, 6, 7],
		[43, 79, 43, 94, 80, 89, 95, 84, 6, 9, 9],
		[95, 84, 93, 81, 92, 72, 92, 66, 9, 4, 0.4],
	],
]


const BRISTLES := 19
const STEPS := 25
static var indices := stroke_indices()
## Only settled strokes are cached. Local geometry is shared by all sizes and
## themes. During a brush movement just the wet tip requires a new surface.
static var dry_strokes: Dictionary[Array, ArrayMesh] = {}
## Canvas draw commands hold resource IDs. Keep unfinished strokes alive
## until the next redraw replaces those commands, separately for each view.
var wet_strokes: Array[ArrayMesh] = []


func draw_glyph(canvas: Control, glyph: Array, origin: Vector2, side: float, progress: float, ink: Color) -> void:
	var scale := side * 0.01
	canvas.draw_set_transform(origin, 0.0, Vector2.ONE * scale)
	for index in glyph.size():
		var reveal := clampf(progress * glyph.size() - index, 0.0, 1.0)
		if reveal <= 0.0:
			break
		var stroke: Array = glyph[index]
		if reveal < 1.0:
			var hairs := trace_stroke(stroke, reveal)
			var surface := brush_surface(hairs, stroke[0])
			wet_strokes.append(surface)
			canvas.draw_mesh(surface, null, Transform2D.IDENTITY, ink)
			TaiChiGlowDrawing.draw_glint(canvas, hairs[9][-1], 1.65 / scale, ink.a * 0.92)
		else:
			if not dry_strokes.has(stroke):
				dry_strokes[stroke] = brush_surface(trace_stroke(stroke, 1.0), stroke[0])
			canvas.draw_mesh(dry_strokes[stroke], null, Transform2D.IDENTITY, ink)
	canvas.draw_set_transform(Vector2.ZERO)
	pass


## The tilted brush touches down on one edge, flattens, then fans out just
## before lifting. Pressure and stray hairs are sampled in stroke space.
static func trace_stroke(stroke: Array, reveal: float) -> Array[PackedVector2Array]:
	var a := Vector2(stroke[0], stroke[1])
	var b := Vector2(stroke[2], stroke[3])
	var c := Vector2(stroke[4], stroke[5])
	var d := Vector2(stroke[6], stroke[7])
	var hairs: Array[PackedVector2Array] = []
	for hair in BRISTLES:
		var lane := float(hair) / (BRISTLES - 1) - 0.5
		var seed := sin(hair * 8.3 + a.x * 4.1)
		var cut := 0.992 + seed * 0.012 - lane * lane * 0.12 + lane * 0.056
		var points := PackedVector2Array()
		for step in STEPS:
			var t := reveal * float(step) / (STEPS - 1) * cut
			var tangent := a.bezier_derivative(b, c, d, t).normalized()
			var width := lerpf(lerpf(stroke[8], stroke[9], t), lerpf(stroke[9], stroke[10], t), t)
			var pressure := 1.18 + 0.17 * cos(t * 6.5 + a.y * 0.02) + 0.052 * sin(t * 15.7)
			var tooth := 0.71 * sin(t * 49.0 + hair * 1.87) * absf(lane)
			var drag := width * (lane * 0.58 - 0.76 * lane * lane + seed * 0.05)
			var tip := a.bezier_interpolate(b, c, d, t) + tangent * drag
			points.append(tip + tangent.orthogonal() * (lane * width * pressure + tooth))
		hairs.append(points)
	return hairs


## Stroke topology stays fixed while the tip advances. Share the index data
## between wet meshes instead of rebuilding every bristle quad on each frame.
static func stroke_indices() -> PackedInt32Array:
	var result := PackedInt32Array()
	for j in range(1, BRISTLES):
		for i in range(1, STEPS):
			var k := j * STEPS + i
			result.append_array(PackedInt32Array([k - STEPS - 1, k - 1, k, k, k - STEPS, k - STEPS - 1]))
	return result


## Interpolated coverage across the brush footprint keeps its center wet and
## allows narrow, broken paper streaks to show through the outer bristles.
static func brush_surface(hairs: Array[PackedVector2Array], seed: float) -> ArrayMesh:
	var vertices := PackedVector2Array()
	var colors := PackedColorArray()
	vertices.resize(BRISTLES * STEPS)
	colors.resize(BRISTLES * STEPS)
	for j in BRISTLES:
		var edge := absf(float(j) / (BRISTLES - 1) * 2.0 - 1.0)
		var dry := smoothstep(0.3, 0.95, sin(j * 9.7 + seed * 2.1))
		for i in STEPS:
			var u := float(i) / (STEPS - 1)
			var fleck := 0.5 + 0.5 * sin(i * 1.54 + seed + j * 2.2)
			var lifted := dry * (0.35 + 0.65 * edge) * smoothstep(0.32, 0.94, u + fleck * 0.32)
			var alpha := (1.0 - lifted) * (1.0 - 0.94 * pow(edge, 10.0))
			if i == 0 or i == STEPS - 1:
				alpha *= 0.17
			var k := j * STEPS + i
			vertices[k] = hairs[j][i]
			colors[k] = Color(1.0, 1.0 - 0.075 * edge, 1.0 - 0.21 * edge, alpha)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
