class_name OrbGrowth
extends RefCounted

## Two levels of icosphere subdivision give 162 shell sites and 42 interior sites.
## Further sites bud inside shell faces as the reply arrives.
const SHELL_SITES := 162
const INNER_SITES := 42
const NEURON_MIN := SHELL_SITES + INNER_SITES
const NEURON_MAX := 512
const BUD_COUNT := NEURON_MAX - NEURON_MIN
const CHARS_FOR_FULL := 7000.0


static func level(char_count: int) -> float:
	return clampf(float(char_count) / CHARS_FOR_FULL, 0.0, 1.0)
