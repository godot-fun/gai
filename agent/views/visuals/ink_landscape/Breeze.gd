extends RefCounted

## The same front passes over the hills, sail and near bank at different times.
## Speed is integrated by the scroll. A faster stream never resets the phase.
static func at(clock: float, uv: Vector2) -> float:
	var phase := clock + uv.x * 3.6 - uv.y * 2.5
	var gust := smoothstep(0.08, 0.95, sin(phase * 0.72) + 0.24 * sin(phase * 1.61))
	var flutter := sin(phase * 2.73 + uv.y * 4.0) * 0.069 + sin(phase * 4.21) * 0.038
	return 0.13 + 0.78 * gust + flutter


## A shower gathers, breaks and clears. The time of day is local to the
## painting so the desktop theme is always respected.
static func weather(t: float, offset: float) -> Vector3:
	var cycle := t + offset
	var rain := smoothstep(0.02, 5.8, cycle) * (1.0 - smoothstep(10.0, 21.0, cycle))
	rain += 0.72 * smoothstep(28.0, 36.0, cycle)
	var dawn := 1.0 - smoothstep(0.0, 12.0, cycle)
	var evening := smoothstep(16.0, 31.0, cycle)
	return Vector3(dawn, evening, rain)
