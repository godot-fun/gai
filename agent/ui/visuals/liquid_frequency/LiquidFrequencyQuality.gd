class_name LiquidFrequencyQuality
extends RefCounted

## Quality tiers ported from the reference's `quality.ts`. The reference picks by hardware
## concurrency (web) and lets `?q=` override; here the core count and the OS decide, and a fixed
## tier can be forced from the effect for tests and screenshots.

enum Tier { LOW, MEDIUM, HIGH }

## Everything one tier changes. `shard_side` is the side of the square shard grid, so the shard
## count is `shard_side * shard_side`.
class Settings extends RefCounted:
	var name: String = "high"
	## Upper and lower bound for the adaptive render scale.
	var scale_max: float = 1.0
	var scale_min: float = 0.6
	## Raymarch steps for the liquid sculpture.
	var steps: int = 96
	## Second-bounce self reflections on the chrome (roughly doubles the fragment cost).
	var bounce: bool = true
	var shard_side: int = 64
	var dust: int = 9000
	var bloom: bool = true

	func _init(p_name: String = "high", p_scale_max: float = 1.0, p_scale_min: float = 0.6, p_steps: int = 96,
			p_bounce: bool = true, p_shard_side: int = 64, p_dust: int = 9000) -> void:
		name = p_name
		scale_max = p_scale_max
		scale_min = p_scale_min
		steps = p_steps
		bounce = p_bounce
		shard_side = p_shard_side
		dust = p_dust
		pass


static func detect() -> Settings:
	var cores := OS.get_processor_count()
	if OS.has_feature("mobile") or cores < 6:
		return low()
	if cores >= 8:
		return high()
	return medium()
	pass


static func high() -> Settings:
	return Settings.new("high", 1.0, 0.65, 96, true, 38, 9000)
	pass


static func medium() -> Settings:
	return Settings.new("medium", 1.0, 0.6, 76, false, 28, 6000)
	pass


static func low() -> Settings:
	return Settings.new("low", 1.0, 0.5, 56, false, 18, 3500)
	pass


static func for_tier(tier: Tier) -> Settings:
	match tier:
		Tier.HIGH:
			return high()
		Tier.MEDIUM:
			return medium()
		_:
			return low()
	return high()
	pass
