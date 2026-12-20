extends RefCounted

## The core wakes once per run. A pilot travels out to the input, then the
## first real packet takes over. No timers or changes to stream delivery.
const LAUNCH := 0.47
const FLIGHT := 0.56
const LANE_DELAY := 0.041
const REFLECTION := LAUNCH + FLIGHT
const JOIN := 2.03
const DURATION := JOIN + 0.15
const GATE_SECONDS := 0.215
const COLUMN_DELAY := 0.045

# Standalone rendering and previews start in the settled state until agent_start.
var seconds := DURATION
var handoff := 1.0
var caption := 1.0
var dial := 1.0
var field := 1.0
var meter := 1.0
var instruments := 1.0


func sample(time: float, finishing: float = 0.0) -> void:
	seconds = clampf(time, 0.0, DURATION)
	# Short jobs can end during ignition. Let the final sweep take over in
	# place without replaying the missing stages or waiting for the opening.
	handoff = smoothstep(0.0, 0.27, finishing)
	caption = reveal(0.41, 0.64)
	dial = reveal(0.52, 1.04)
	field = reveal(0.57, 1.68)
	meter = reveal(0.75, 1.14)
	instruments = reveal(0.65, 1.02)
	pass


func reveal(start: float, end: float) -> float:
	return lerpf(smoothstep(start, end, seconds), 1.0, handoff)


## The first turn may arrive long after agent_start. Give late arrivals a
## shorter trip starting at the iris. A reused row keeps its lit conductors.
func lane_start(lane: int) -> float:
	if handoff >= 1.0 or (seconds >= DURATION and lane > 0):
		return DURATION
	return minf(LAUNCH, seconds - lane * LANE_DELAY)


## Signed time since the pilot left the core, in units of one trip.
static func pilot(time: float) -> float:
	return (time - LAUNCH) / FLIGHT


## Ease the optical leading edge out of the socket and meet the normal
## packet with matching velocity before its first possible impact.
static func packet_gain(time: float) -> float:
	return smoothstep(REFLECTION, JOIN, time)


func socket_gain(time: float) -> float:
	return lerpf(smoothstep(REFLECTION - 0.072, REFLECTION + 0.075, time), 1.0, handoff)


## Match the projection used by QuantumWire before revealing a branch.
func link_gain(time: float, distance: float) -> float:
	var trip := pilot(time)
	if trip >= 1.2:
		return 1.0
	var reach := smoothstep(0.0, 1.0, trip) + maxf(0.0, trip - 1.0)
	return lerpf(smoothstep(distance, distance + 0.16, reach), 1.0, handoff)


## A gate needs both data and light. Late arrivals can finish developing
## after the first packet has already passed their column.
func gate_progress(passage: float, age: float) -> float:
	return lerpf(clampf(minf(age / GATE_SECONDS, passage), 0.0, 1.0), 1.0, handoff)
