class_name OrbGrowth
extends RefCounted

## The 12 ganglia carry seven mobile branch points each. Small synapses bud
## between these anchors as text arrives, leaving the physical graph intact.
const HUBS := 12
const BRANCHES := 7
const ANCHORS := HUBS * (BRANCHES + 1)
const NEURON_MIN := ANCHORS + 9 * HUBS
const NEURON_MAX := 512
const BUD_COUNT := NEURON_MAX - NEURON_MIN
const CHARS_FOR_FULL := 7000.0


static func level(char_count: int) -> float:
	return clampf(float(char_count) / CHARS_FOR_FULL, 0.0, 1.0)


static func branch(hub: int, slot: int) -> int:
	return HUBS + slot * HUBS + hub
