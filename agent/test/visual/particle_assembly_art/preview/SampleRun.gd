extends RefCounted

## Deterministic local demonstration of concurrency, withdrawal and repair.
## Drives only the gallery's own pattern. No tools are executed.
const Tapestry = preload("res://agent/views/visuals/particle_assembly_art/theatre/Tapestry.gd")
const TIMES := [0.0, 0.46, 0.78, 1.41, 1.97, 2.63, 3.58, 4.44, 4.68, 5.22, 5.76]
var record := Tapestry.new()
var event := 0


func seek(seconds: float) -> void:
	var t := maxf(0.0, seconds)
	if event == 0 or t < record.clock:
		record.reset()
		event = 0
	while event < TIMES.size() and TIMES[event] <= t:
		record.advance(TIMES[event] - record.clock)
		match event:
			0:
				record.stream(true)
			1:
				record.begin("read", 1, Tapestry.Dye.READ)
			2:
				record.begin("write", 2, Tapestry.Dye.WRITE)
			3:
				record.begin("search", 3, Tapestry.Dye.SEARCH)
			4:
				record.resolve("read", false)
			5:
				record.resolve("search", false)
			6:
				record.resolve("write", true)
			7:
				record.begin("retry", 2, Tapestry.Dye.WRITE)
			8:
				record.resolve("retry", false)
			9:
				record.stream(false)
			10:
				record.finish(true)
		event += 1
	record.advance(t - record.clock)
	pass
