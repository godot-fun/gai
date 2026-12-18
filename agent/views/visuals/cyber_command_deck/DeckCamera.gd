extends RefCounted

const APPROACH_SECONDS := 1.98

## The lens moves independently of the eight instrument sockets. Scale is
## the apparent radius in layout units, offset is the film shift in pixels.
var offset := Vector2.ZERO
var scale_factor := 1.0
var eye := 5.0
var orientation := Basis.IDENTITY
var orbit_view := Vector4.ZERO
var light := Vector3.ZERO
var solar_disc := Vector4.ZERO
var metering := Vector2.ONE
var reveal := 0.0
var closing := 0.0
var departure := 0.0
var finale := -1.0
var paths := 0.0
var approach := 0.0
var handoff := 0.0
var focus := 0.0
var focus_speed := 0.0
var clock := 0.0
var time_offset := 0.0


## Reserve the center for tools as soon as a socket opens. An early return
## can shorten the initial pullback without skipping any part of its arc.
func advance(deck: CyberCommandDeck, delta: float) -> void:
	if approach < 1.0:
		var extra := 0.0
		if deck.scan_wave >= 0.0 or not deck.pods.is_empty():
			var previous := handoff
			handoff += delta
			extra = 2.31 * (ramp_distance(handoff) - ramp_distance(previous))
		approach = minf(1.0, approach + (delta + extra) / APPROACH_SECONDS)
	if deck.scan_wave < 0.0:
		var target := 1.0 if deck.pods.is_empty() else 0.59 * smoothstep(0.62, 1.0, deck.docking)
		track_focus(target, delta)
	pass


## Integral of a smoothstep acceleration. A tool may arrive in the middle
## of a camera move, so preserve its current speed as well as its position.
static func ramp_distance(time: float) -> float:
	const RAMP := 0.176
	var t := minf(1.0, time / RAMP)
	return RAMP * t * t * t * (1.0 - 0.5 * t) + maxf(0.0, time - RAMP)


## Exact critically damped response. Reversing from a reply into a new
## tool keeps the velocity continuous even at low or irregular frame rates.
func track_focus(target: float, delta: float) -> void:
	var rate := 4.8 if target > focus else 8.2
	var decay := exp(-rate * delta)
	var error := focus - target
	var slope := focus_speed + rate * error
	focus = target + (error + slope * delta) * decay
	focus_speed = (focus_speed - rate * slope * delta) * decay
	if absf(focus - target) < 0.00184 and absf(focus_speed) < 0.014:
		focus = target
		focus_speed = 0.0
	pass


## Quintic easing also brings acceleration to rest at the end of a move.
static func smoother_step(t: float) -> float:
	return t * t * t * (10.0 + t * (6.0 * t - 15.0))


func frame(deck: CyberCommandDeck, flyby: bool, joining: bool) -> void:
	clock = deck.elapsed + time_offset
	var t := clock
	var flow := deck.flow
	finale = deck.scan_wave
	var opening := 1.0 - smoother_step(approach)
	if joining:
		opening *= 0.28
	var retreat := smoothstep(0.09, 0.81, finale)
	var lift := smoothstep(0.0, 0.21, finale) * (1.0 - retreat)
	var push_in := focus * (1.0 - retreat)
	var bank := 0.075 * sin(flow * 0.34 - 0.54) - 0.22 * opening + 0.12 * retreat
	var pitch := 0.098 * sin(flow * 0.42 + 0.54) + 0.13 * opening - 0.093 * retreat
	var pan := 0.118 * sin(flow * 0.33 - 0.18) - 0.27 * opening + 0.16 * retreat
	eye = 5.02 - 0.76 * push_in - 0.34 * sin(flow * 0.34) - 0.12 * deck.analysis
	eye += 1.19 * retreat - 0.25 * lift
	eye = lerpf(eye, 3.16, opening)
	closing = deck.collapse
	departure = clampf(1.0 - deck.modulate.a, 0.0, 1.0) if finale >= 1.0 else 0.0
	reveal = minf(t / CyberCommandDeck.DEPLOY_SECONDS, 1.0)
	paths = smoothstep(0.64, 1.0, reveal) * (1.0 - smoothstep(0.04, 0.36, finale))
	var elevation := -0.014 + 0.14 * sin(flow * 0.14)
	var light_angle := 2.18 + 0.135 * sin(flow * 0.19 + 0.42)
	if flyby:
		offset = Vector2.ZERO
		scale_factor = 1.0
		reveal = 1.0
		var pull := smoothstep(1.3, 9.5, t)
		bank = -0.29 + 0.37 * pull + 0.11 * sin(t * 0.46) + 0.11 * retreat
		pitch = -0.08 + 0.25 * sin(t * 0.32) - 0.16 * retreat
		pan = -0.14 + 0.26 * smoothstep(0.0, 5.1, t) - 0.14 * pull + 0.17 * retreat
		eye = lerpf(3.06, 5.17, pull) + 1.06 * retreat
		elevation = lerpf(-0.34, 0.23, smoothstep(0.0, 7.3, t)) - 0.52 * (1.0 - smoothstep(0.16, 2.82, t))
		paths = 0.88 * smoothstep(2.7, 5.4, t) * (1.0 - retreat)
	else:
		var scale := 1.0 + (0.131 + 0.039 * sin(flow * 0.53 - 0.49)) * push_in
		scale = lerpf(scale, 1.61 if deck.layout.stacked else 1.79, opening) + 0.056 * lift
		scale_factor = lerpf(scale, maxf(0.386, 13.0 / deck.layout.radius), closing)
		scale_factor *= 1.0 - 0.92 * smoother_step(smoothstep(0.02, 0.83, departure))
		var arc := Vector2(0.37 - 0.77 * approach, 0.29 - 0.32 * approach)
		offset = arc * opening * deck.layout.radius * (0.49 if deck.layout.stacked else 1.0)
		# A small lateral drift is reserved for the unobstructed view.
		# The dial is exactly centered when the tools have taken focus.
		var drift := Vector2(0.077 * sin(flow * 0.43), 0.045 * cos(flow * 0.61))
		offset += drift * smoothstep(0.23, 1.0, push_in) * deck.layout.radius * (1.0 - opening) * (1.0 - smoothstep(0.0, 0.38, finale))
		elevation -= 0.93 * (1.0 - smoothstep(0.24, 2.33, t))
	var roll := -0.20 + bank
	orientation = Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, 0.32 + pitch) * Basis(Vector3.UP, deck.spin + pan)
	orbit_view = Vector4(-bank, pitch * 0.48, pan, 0.0 if flyby else smoothstep(0.07, 0.64, finale))
	light_angle += bank - 0.19 * opening + 0.24 * retreat
	elevation -= (1.77 if flyby else 0.67) * smoothstep(0.03, 0.69, finale)
	light = Vector3(cos(light_angle), sin(light_angle), elevation).normalized()
	project_sun(flyby)
	pass


## Measure the circular segment clear of the tangent. The iris lags
## sunrise, then opens again as the returning limb eclipses the source.
func project_sun(flyby: bool) -> void:
	var rise := smoothstep(0.18, 2.66, clock) if flyby else smoothstep(0.48, 1.94, clock)
	var height := lerpf(-0.039, 0.025, rise) + 0.009 * sin(clock * 0.48)
	height -= 0.019 * smoothstep(2.5, 6.4, clock)
	height -= 0.046 * smoothstep(0.09, 0.54, finale)
	place_sun(height)
	var iris := smoothstep(1.22, 2.31, clock) if flyby else smoothstep(1.07, 1.78, clock)
	var recover := smoothstep(2.31, 5.3, clock) if flyby else smoothstep(1.78, 3.8, clock)
	var exposure := 1.13 - 0.36 * iris + 0.23 * recover
	var daylight := smoothstep(0.96, 4.4, clock) if flyby else smoothstep(1.17, 3.24, clock)
	if flyby:
		exposure *= 1.0 - 0.48 * smoothstep(0.52, 1.0, finale)
	metering = Vector2(exposure, daylight * (1.0 - smoothstep(0.01, 0.48, finale)))
	pass


func place_sun(height: float) -> void:
	var radius := 0.018
	var center := Vector2(light.x, -light.y).normalized() * (1.0 + height)
	var edge := clampf(height / radius, -1.0, 1.0)
	var visible_area := 0.5 + (asin(edge) + edge * sqrt(1.0 - edge * edge)) / PI
	solar_disc = Vector4(center.x, center.y, radius, visible_area)
	pass
