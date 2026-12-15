class_name OrbPhase
extends RefCounted

## Agent events drive the palette and signal speed independently of the frame rate.
enum Phase { IDLE, AWAKE, REASONING, GENERATING, TOOL_EXEC, TURN_COOLDOWN, SUCCESS, ERROR }


static func is_terminal(phase: Phase) -> bool:
	return phase == Phase.SUCCESS or phase == Phase.ERROR


static func intensity(phase: Phase) -> float:
	match phase:
		Phase.REASONING:
			return 1.0
		Phase.GENERATING:
			return 0.64
		Phase.TOOL_EXEC:
			return 0.86
		Phase.ERROR, Phase.SUCCESS:
			return 0.36
		_:
			return 0.16


static func color_for(phase: Phase) -> Color:
	var base := ThemeColor.accent_theme_color()
	var offset := 0.025
	match phase:
		Phase.REASONING:
			offset = 0.075
		Phase.GENERATING:
			offset = 0.0
		Phase.TOOL_EXEC:
			offset = -0.34
		Phase.SUCCESS:
			base = Colors.success
			offset = 0.0
		Phase.ERROR:
			base = Colors.error
			offset = 0.0
	# Preserve a chromatic edge even with a very pale or dark user accent.
	base.s = clampf(base.s, 0.58, 1.0)
	base.v = 1.0
	return VisualColor.appearance_color(base, offset)
