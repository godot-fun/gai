class_name OrbVisualScale
extends RefCounted

## Coordinates are in shell radii. The model is framed on the shorter axis.
const CAMERA_DISTANCE := 4.4
const CAMERA_FOV := 36.0
const CORE_RADIUS := 0.345
const DIAL_RADIUS := 1.23
const COMPACT_SIDE := 610.0
const TOOL_ROTATION := Vector3(0.91, 0.0, 0.36)


static func projected_shell_radius(short_side: float) -> float:
	return short_side / (2.0 * CAMERA_DISTANCE * tan(deg_to_rad(CAMERA_FOV) * 0.5))


static func projected_dial_radius(short_side: float) -> float:
	return projected_shell_radius(short_side) * DIAL_RADIUS


## Smoothly suppress subpixel engraving, small satellites and fine wire.
static func detail(short_side: float) -> float:
	return smoothstep(165.0, 920.0, short_side)
