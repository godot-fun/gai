class_name OrbVisualScale
extends RefCounted

## Local space uses a unit neural shell. Frame the outer dial against the shorter viewport axis.
const CAMERA_DISTANCE := 4.4
const CAMERA_FOV := 36.0
const CORE_RADIUS := 0.207
const INNER_RADIUS := 0.426
const SHELL_RADIUS := 1.0
const DIAL_RADIUS := 1.215
const TOOL_ROTATION := Vector3(1.02, 0.0, 0.31)


static func tool_axis() -> Vector3:
	return Basis.from_euler(TOOL_ROTATION, EULER_ORDER_ZXY).z


static func projected_shell_radius(short_side: float) -> float:
	return short_side * SHELL_RADIUS / (2.0 * CAMERA_DISTANCE * tan(deg_to_rad(CAMERA_FOV) * 0.5))


static func projected_dial_radius(short_side: float) -> float:
	return projected_shell_radius(short_side) * DIAL_RADIUS / SHELL_RADIUS
