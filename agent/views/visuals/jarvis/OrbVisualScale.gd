class_name OrbVisualScale
extends RefCounted

## Local space uses a unit neural shell. Frame the outer dial against the shorter viewport axis.
const CAMERA_DISTANCE := 4.4
const CAMERA_FOV := 36.0
const CORE_RADIUS := 0.155
const INNER_RADIUS := 0.365
const SHELL_RADIUS := 1.0
const DIAL_RADIUS := 1.215


static func projected_dial_radius(short_side: float) -> float:
	return short_side * DIAL_RADIUS / (2.0 * CAMERA_DISTANCE * tan(deg_to_rad(CAMERA_FOV) * 0.5))
