extends RefCounted

## Presets are read-only blend targets. Each pose keeps its own continuous
## values so a new action can interrupt a half-finished expression.
enum Emotion { NEUTRAL, CURIOUS, THINKING, FOCUSED, HAPPY, EXCITED, WINK, SMUG, CONFUSED, SURPRISED, SAD, SLEEPY }


class Face:
	## Pairs follow model X, from the viewer's left to right in the front view.
	var eye_open := Vector2.ONE
	var eye_size := 1.0
	var eye_curve := 1.0
	var sparkle := 0.15
	var stars := 0.0
	var brow_height := Vector2.ZERO
	var brow_slope := Vector2(0.06, 0.06)
	var mouth_width := 1.0
	var mouth_tilt := 0.0
	var smile := 1.0
	var jaw := 0.0
	var blush := 0.0
	var smug := 0.0

	func mix_from(a: Face, b: Face, weight: float) -> void:
		eye_open = a.eye_open.lerp(b.eye_open, weight)
		eye_size = lerpf(a.eye_size, b.eye_size, weight)
		eye_curve = lerpf(a.eye_curve, b.eye_curve, weight)
		sparkle = lerpf(a.sparkle, b.sparkle, weight)
		stars = lerpf(a.stars, b.stars, weight)
		brow_height = a.brow_height.lerp(b.brow_height, weight)
		brow_slope = a.brow_slope.lerp(b.brow_slope, weight)
		mouth_width = lerpf(a.mouth_width, b.mouth_width, weight)
		mouth_tilt = lerpf(a.mouth_tilt, b.mouth_tilt, weight)
		smile = lerpf(a.smile, b.smile, weight)
		jaw = lerpf(a.jaw, b.jaw, weight)
		blush = lerpf(a.blush, b.blush, weight)
		smug = lerpf(a.smug, b.smug, weight)
		pass

	func apply(coat: ShaderMaterial) -> void:
		coat.set_shader_parameter("eye_open", eye_open)
		coat.set_shader_parameter("eye_size", eye_size)
		coat.set_shader_parameter("eye_curve", eye_curve)
		coat.set_shader_parameter("sparkle", sparkle)
		coat.set_shader_parameter("stars", stars)
		coat.set_shader_parameter("brow_height", brow_height)
		coat.set_shader_parameter("brow_slope", brow_slope)
		coat.set_shader_parameter("mouth_width", mouth_width)
		coat.set_shader_parameter("mouth_tilt", mouth_tilt)
		coat.set_shader_parameter("smile", smile)
		coat.set_shader_parameter("jaw", jaw)
		coat.set_shader_parameter("blush", blush)
		coat.set_shader_parameter("smug", smug)
		pass


static var presets: Dictionary[Emotion, Face] = create_presets()


static func create_presets() -> Dictionary[Emotion, Face]:
	var faces: Dictionary[Emotion, Face] = {}
	for emotion: Emotion in Emotion.values():
		var f := Face.new()
		faces[emotion] = f
		match emotion:
			Emotion.CURIOUS:
				f.eye_size = 1.15
				f.sparkle = 0.83
				f.brow_height = Vector2(0.056, 0.134)
				f.brow_slope = Vector2(0.19, -0.29)
				f.mouth_width = 0.78
				f.smile = 0.68
			Emotion.THINKING:
				f.eye_open = Vector2(0.11, 0.94)
				f.eye_curve = 0.48
				f.brow_height = Vector2(-0.068, 0.087)
				f.brow_slope = Vector2(0.51, -0.36)
				f.mouth_width = 0.66
				f.mouth_tilt = 0.046
				f.smile = 0.32
			Emotion.FOCUSED:
				f.eye_open = Vector2.ONE * 0.63
				f.eye_curve = -0.12
				f.sparkle = 0.0
				f.brow_height = Vector2.ONE * -0.076
				f.brow_slope = Vector2.ONE * 0.62
				f.mouth_width = 0.84
				f.smile = -0.17
			Emotion.HAPPY:
				f.eye_open = Vector2.ZERO
				f.eye_curve = 1.34
				f.brow_height = Vector2.ONE * 0.04
				f.mouth_width = 1.22
				f.smile = 1.48
				f.jaw = 0.92
				f.blush = 0.66
			Emotion.EXCITED:
				f.eye_size = 1.22
				f.sparkle = 1.0
				f.stars = 1.0
				f.brow_height = Vector2.ONE * 0.08
				f.mouth_width = 1.19
				f.smile = 1.32
				f.jaw = 1.0
				f.blush = 0.48
			Emotion.WINK:
				f.eye_open = Vector2(1.0, 0.0)
				f.eye_size = 1.09
				f.eye_curve = 1.25
				f.sparkle = 0.75
				f.brow_height = Vector2(0.068, -0.022)
				f.brow_slope = Vector2(-0.24, 0.35)
				f.smile = 1.4
				f.blush = 0.62
			Emotion.SMUG:
				f.brow_height = Vector2(-0.067, 0.067)
				f.brow_slope = Vector2(0.42, -0.3)
				f.sparkle = 0.0
				f.blush = 1.0
				f.smug = 1.0
			Emotion.CONFUSED:
				f.eye_open = Vector2(1.0, 0.54)
				f.eye_curve = -0.34
				f.brow_height = Vector2(0.1, -0.042)
				f.brow_slope = Vector2(-0.52, 0.37)
				f.mouth_width = 0.71
				f.mouth_tilt = -0.042
				f.smile = -0.55
			Emotion.SURPRISED:
				f.eye_size = 1.23
				f.brow_height = Vector2.ONE * 0.116
				f.brow_slope = Vector2.ONE * -0.22
				f.mouth_width = 0.46
				f.smile = 0.0
				f.jaw = 0.94
			Emotion.SAD:
				f.eye_size = 1.2
				f.eye_curve = -0.82
				f.sparkle = 1.0
				f.brow_height = Vector2.ONE * 0.108
				f.brow_slope = Vector2.ONE * -0.74
				f.mouth_width = 0.81
				f.smile = -1.0
				f.blush = 0.24
			Emotion.SLEEPY:
				f.eye_open = Vector2.ONE * 0.12
				f.eye_curve = -0.9
				f.sparkle = 0.0
				f.brow_height = Vector2.ONE * -0.047
				f.brow_slope = Vector2.ONE * -0.28
				f.mouth_width = 0.77
				f.smile = 0.54
	return faces
