extends RefCounted

## Delayed response of soft tissue to vertical travel, head roll and yaw.
## Integrate the damped oscillator analytically so a slow frame cannot add energy.
const Motion := preload("ShibaMotion.gd")
const DECAY := 14.0
const RATE := 17.0

var last := Vector3.INF
var lag := Vector3.ZERO
var velocity := Vector3.ZERO
var squash := 0.0
var pads := Vector4.ZERO


func advance(p: Motion.Pose, delta: float) -> void:
	if delta <= 0.0:
		return
	var aim := Vector3(p.head.y + p.lift, p.look.z, p.yaw + p.look.y)
	if not last.is_finite() or delta > 0.20 or absf(sin(0.5*p.roll)) > 0.01:
		last = aim
		lag = Vector3.ZERO
		velocity = Vector3.ZERO
		squash = 0.0
		pads = Vector4.ZERO
		return
	var offset := lag + last - aim
	offset.z = lag.z + angle_difference(aim.z, last.z)
	offset = offset.clamp(Vector3(-0.16, -0.25, -0.42), Vector3(0.16, 0.25, 0.42))
	last = aim
	var a := cos(RATE*delta)
	var b := sin(RATE*delta)/RATE
	var damping := exp(-DECAY*delta)
	lag = damping*(offset*a + (velocity + DECAY*offset)*b)
	velocity = damping*(velocity*a - (DECAY*velocity + (RATE*RATE+DECAY*DECAY)*offset)*b)
	squash = clampf(lag.x*0.25 + 0.022*p.compression, -0.035, 0.052)
	# Load only the pads in contact. Release them as soon as the toes lift.
	for i in Motion.PAWS:
		var pad_load := clampf(p.compression*0.72 + p.stride*(0.33 + 2.1*lag.x), 0.0, 1.0)
		var contact := 1.0 - smoothstep(0.0, 0.045, p.lift + p.paws[i].y)
		pads[i] = lerpf(pads[i], pad_load, 1.0 - exp(-34.0*delta))*contact*(1.0-p.down)*p.stand
	pass


## Compress about the sole, preserving the floor point and the wrist overlap.
func press_pad(paw: MeshInstance3D, i: int, p: Motion.Pose) -> void:
	var pad_load := pads[i]*(1.0-p.wave)*(1.0-p.offer[i % 2])
	var size := Vector3(0.203, Motion.FRONT_PAD, 0.247) if i < 2 else Vector3(0.189, Motion.REAR_PAD, 0.23)
	# Clasping a ledge compresses the pad about its centre. Only the
	# normal stance needs a vertical correction about the planted sole.
	var planted := 0.095*pad_load
	var press := planted + (0.12*p.paw_load[i] if i < 2 else 0.0)
	paw.scale = size*Vector3(1.0 + 0.58*press, 1.0 - press, 1.0 + 0.45*press)
	paw.position.y -= size.y*planted
	pass
