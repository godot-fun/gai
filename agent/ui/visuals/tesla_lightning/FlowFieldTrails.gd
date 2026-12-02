class_name FlowFieldTrails
extends Node2D

## Strokes one frame of flow-field particle paths into the persistent trail buffer. [FlowField]
## refills the batch arrays every frame; drawing them here keeps the additive writes in a single
## canvas item, so a few thousand paths cost a dozen submissions instead of thousands.

## One flat run of segment pairs per colour batch, exactly like the source sketch.
var batches: Array[PackedVector2Array] = []
var batch_colors: Array[Color] = []


func _draw() -> void:
	for index in range(batches.size()):
		if batches[index].size() < 2:
			continue
		draw_multiline(batches[index], batch_colors[index], 1.0, false)
	pass
