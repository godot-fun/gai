extends RefCounted

## A tier reveals complete layers, never a prefix of an individual glyph.
## Upgrade much more slowly than we downgrade to avoid a feedback loop.
enum Tier { AUTO = -1, ECO, STANDARD, HIGH, ULTRA }
const LAYERS := [1, 3, 6, 10]
const BLOOM_SCALE := [0.0, 0.0, 0.25, 0.375]
var requested := Tier.AUTO
var ceiling := Tier.ULTRA
var tier := Tier.HIGH
var slow_seconds := 0.0
var fast_seconds := 0.0
var cooldown := 1.5
var average := 1.0 / 60.0


func select(value: Tier) -> void:
	requested = value
	tier = value if value != Tier.AUTO else mini(Tier.HIGH, ceiling) as Tier
	reset_window()
	pass


## Frame timing can only reduce this upper bound. A manual tier wins.
func fit(extent: Vector2) -> bool:
	var area := extent.x * extent.y
	ceiling = Tier.ULTRA
	if area > 0.0 and (area < 94000.0 or minf(extent.x, extent.y) < 213.0):
		ceiling = Tier.ECO
	elif area > 0.0 and (area < 268000.0 or minf(extent.x, extent.y) < 359.0):
		ceiling = Tier.STANDARD
	elif area > 4400000.0:
		ceiling = Tier.HIGH
	if requested == Tier.AUTO and tier > ceiling:
		tier = ceiling
		reset_window()
		return true
	return false


func reset_window() -> void:
	fast_seconds = 0.0
	slow_seconds = 0.0
	cooldown = 1.5
	average = 1.0 / 60.0
	pass


func sample_frame(delta: float) -> bool:
	if requested != Tier.AUTO or delta <= 0.0 or delta > 0.25:
		return false
	average = lerpf(average, delta, 1.0 - exp(-delta * 4.0))
	if cooldown > 0.0:
		cooldown -= delta
		return false
	slow_seconds = slow_seconds + delta if average > 0.023 else 0.0
	fast_seconds = fast_seconds + delta if average < 0.0176 else 0.0
	if slow_seconds >= 0.84 and tier > Tier.ECO:
		tier = (tier - 1) as Tier
	elif fast_seconds >= 5.0 and tier < ceiling:
		tier = (tier + 1) as Tier
	else:
		return false
	reset_window()
	return true
