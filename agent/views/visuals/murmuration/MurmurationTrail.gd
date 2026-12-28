extends RefCounted

## A fixed-rate history for irregular display frames. The head follows the
## current observation. Older points are interpolated at exact time intervals.
var points := PackedVector4Array()
var strengths := PackedFloat32Array()
var interval: float
var last_time := -1.0
var fraction := 0.0
var active := false


func _init(count: int, spacing: float) -> void:
	points.resize(count + 1)
	strengths.resize(count + 1)
	interval = spacing
	pass


func reset() -> void:
	last_time = -1.0
	fraction = 0.0
	active = false
	strengths.fill(0.0)
	pass


func record(time: float, point: Vector4, strength: float) -> void:
	var elapsed := time - last_time
	if last_time < 0.0 or elapsed < 0.0 or elapsed > (points.size() - 1) * interval:
		points.fill(point)
		strengths.fill(0.0)
		fraction = 0.0
	elif elapsed > 0.0:
		fraction += elapsed
		while fraction >= interval:
			fraction -= interval
			for j in range(points.size() - 1, 1, -1):
				points[j] = points[j - 1]
				strengths[j] = strengths[j - 1]
			var weight := 1.0 - fraction / elapsed
			points[1] = points[0].lerp(point, weight)
			strengths[1] = lerpf(strengths[0], strength, weight)
	points[0] = point
	strengths[0] = strength
	last_time = time
	active = false
	for value in strengths:
		if value > 0.002:
			active = true
			break
	pass


func sample(index: int) -> Vector4:
	return points[index + 1].lerp(points[index], fraction / interval)


func pressure(index: int) -> float:
	return lerpf(strengths[index + 1], strengths[index], fraction / interval)
