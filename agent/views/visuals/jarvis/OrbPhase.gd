class_name OrbPhase
extends RefCounted

## Driven only by the event bridge. Extended thinking and waiting are visual
## envelopes within a phase, never inferred progress or additional agent events.
enum Phase { IDLE, AWAKE, REASONING, GENERATING, TOOL_EXEC, TURN_COOLDOWN, SUCCESS, ERROR, STOPPED }


static func is_terminal(phase: Phase) -> bool:
	return phase == Phase.SUCCESS or phase == Phase.ERROR or phase == Phase.STOPPED


static func form(phase: Phase) -> Vector3:
	match phase:
		Phase.REASONING:
			return Vector3.RIGHT
		Phase.GENERATING:
			return Vector3.UP
		Phase.TOOL_EXEC:
			return Vector3.BACK
		_:
			return Vector3.ZERO


static func intensity(phase: Phase) -> float:
	match phase:
		Phase.REASONING:
			return 1.0
		Phase.GENERATING:
			return 0.76
		Phase.TOOL_EXEC:
			return 0.86
		Phase.AWAKE:
			return 0.38
		Phase.SUCCESS, Phase.ERROR:
			return 0.24
		_:
			return 0.12


static func color_for(phase: Phase) -> Color:
	match phase:
		Phase.REASONING:
			return Color("3e9bff")
		Phase.GENERATING:
			return Color("00effa")
		Phase.SUCCESS:
			return Color("48ffcb")
		Phase.ERROR:
			return Color("ff643e")
		Phase.STOPPED:
			return Color("89b4db")
		_:
			return Color("14d5ff")
