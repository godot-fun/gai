extends RefCounted

## The projected normal of the metal barrel. Velocities are measured in lens
## radii per second so a short throw looks the same on a laptop or a 4K panel.

const CAMERA_DISTANCE := 24.0
const MAX_SINE := 0.12
const ENTRY_TILT := Vector2(-0.094, 0.073)
const DECAY := 20.0
const FREQUENCY := 17.0
const LIFT_DECAY := 11.0
const LIFT_FREQUENCY := 16.0

var tilt := ENTRY_TILT
var velocity := Vector2.ZERO
var previous := Vector2.INF
var still_seconds := 0.0
var motion := 0.0
var suspension := 0.0
var vertical_speed := 0.0
var dial_turn := 0.0
var dock_zoom := 0.0


func set_focus(engagement: float, zoom: float, maximum: float) -> void:
	if engagement < 0.78:
		dock_zoom = 0.0
		dial_turn = -1.34 * (1.0 - smoothstep(0.18, 0.78, engagement))
		return
	if dock_zoom == 0.0:
		dock_zoom = zoom
	var travel := clampf((zoom - dock_zoom) / maxf(0.1, maximum - dock_zoom), 0.0, 1.0)
	dial_turn = travel * PI * 0.5 * smoothstep(0.84, 1.0, engagement)
	pass


func step(center: Vector2, radius: float, engagement: float, delta: float) -> void:
	var travel := Vector2.ZERO if not previous.is_finite() else center - previous
	previous = center
	if delta <= 0.0:
		return
	var speed := travel / (maxf(1.0, radius) * delta)
	var drive := speed * 0.052 + ENTRY_TILT * (1.0 - smoothstep(0.17, 0.61, engagement))
	var goal := drive.limit_length(MAX_SINE)
	# Exact underdamped step. A throw ends with one small return through level.
	var offset := tilt - goal
	var slope := velocity + offset * DECAY
	var decay := exp(-DECAY * delta)
	var cosine := cos(FREQUENCY * delta)
	var sine := sin(FREQUENCY * delta) / FREQUENCY
	var displacement := (offset * cosine + slope * sine) * decay
	velocity = (slope * cosine - offset * (FREQUENCY * FREQUENCY * sine)) * decay - DECAY * displacement
	tilt = (goal + displacement).limit_length(MAX_SINE)
	motion = lerpf(motion, minf(speed.length() * 0.45, 1.0), 1.0 - exp(-delta * 16.0))
	step_suspension(smoothstep(0.20, 2.40, speed.length()), delta)
	still_seconds = 0.0 if speed.length_squared() > 0.0025 else still_seconds + delta
	pass


## A separate, slower spring for height. It can dip just below its rest
## height on landing without disturbing the optical axis or the zoom.
func step_suspension(goal: float, delta: float) -> void:
	var offset := suspension - goal
	var slope := vertical_speed + LIFT_DECAY * offset
	var decay := exp(-LIFT_DECAY * delta)
	var cosine := cos(LIFT_FREQUENCY * delta)
	var sine := sin(LIFT_FREQUENCY * delta) / LIFT_FREQUENCY
	var displacement := (offset * cosine + slope * sine) * decay
	vertical_speed = (slope * cosine - offset * (LIFT_FREQUENCY * LIFT_FREQUENCY * sine)) * decay - LIFT_DECAY * displacement
	suspension = clampf(goal + displacement, -0.16, 1.16)
	pass


## Match the shader's pinhole projection so the engraved number stays on
## the front face while the barrel leans.
func project(point: Vector2) -> Vector2:
	var nz := sqrt(1.0 - tilt.length_squared())
	var depth := point.dot(tilt)
	var plane := point - tilt * (depth / (1.0 + nz))
	return plane / (1.0 + depth / CAMERA_DISTANCE)
