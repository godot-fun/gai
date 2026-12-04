class_name EventHorizonQuality
extends RefCounted

## Quality tiers and live resolution adaptation, ported from `systems/Quality.ts`.
## The tier controls raymarch steps, disk noise layers, world render scale, bloom
## levels, shard/particle caps and the baked sky resolution.

class TierSpec extends RefCounted:
	## resolution of the black hole / universe raymarch relative to the canvas
	var world_scale := 0.8
	var min_world_scale := 0.55
	var steps := 140
	var disk_layers := 3
	var sky_res := 1024
	var particles := 3600
	## target edge length of a torn page shard, in stage px
	var shard_cell := 80.0
	var shard_cap := 1400
	var bloom_levels := 5
	var dust := 7000
	var max_dpr := 2.0


static var _tiers: Dictionary[String, TierSpec] = {}


static func tiers() -> Dictionary[String, TierSpec]:
	if _tiers.is_empty():
		_tiers["low"] = _make(0.5, 0.38, 80, 2, 512, 500, 150.0, 260, 4, 3000, 1.0)
		_tiers["medium"] = _make(0.66, 0.45, 105, 2, 1024, 900, 120.0, 420, 4, 6000, 1.5)
		_tiers["high"] = _make(0.72, 0.48, 120, 3, 1024, 1500, 104.0, 620, 4, 8000, 2.0)
		_tiers["ultra"] = _make(0.9, 0.6, 170, 3, 2048, 2200, 88.0, 900, 5, 11000, 2.0)
	return _tiers


static func _make(world_scale: float, min_scale: float, steps: int, layers: int, sky_res: int, particles: int, shard_cell: float, shard_cap: int, bloom_levels: int, dust: int, max_dpr: float) -> TierSpec:
	var spec := TierSpec.new()
	spec.world_scale = world_scale
	spec.min_world_scale = min_scale
	spec.steps = steps
	spec.disk_layers = layers
	spec.sky_res = sky_res
	spec.particles = particles
	spec.shard_cell = shard_cell
	spec.shard_cap = shard_cap
	spec.bloom_levels = bloom_levels
	spec.dust = dust
	spec.max_dpr = max_dpr
	return spec


static func tier_order() -> Array[String]:
	return ["low", "medium", "high", "ultra"]


## Best guess from the adapter string; AUTO then adapts resolution live.
static func detect_tier() -> String:
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	if OS.has_feature("mobile"):
		return "medium"
	if adapter.contains("rtx") or adapter.contains("rx 6") or adapter.contains("rx 7") or adapter.contains("rx 9") or adapter.contains("arc"):
		return "high"
	if adapter.contains("gtx") or adapter.contains("radeon") or adapter.contains("apple m"):
		return "medium"
	return "high"


class AdaptiveScaler extends RefCounted:
	var spec: TierSpec
	var scale := 1.0
	var acc := 0.0
	var frames := 0
	var cooldown := 0.0
	var good_streak := 0

	func _init(tier_spec: TierSpec) -> void:
		spec = tier_spec
		scale = tier_spec.world_scale

	func reset(tier_spec: TierSpec) -> void:
		spec = tier_spec
		scale = tier_spec.world_scale
		acc = 0.0
		frames = 0
		cooldown = 1.5
		good_streak = 0
		pass

	## Returns true when the render scale changed.
	func sample(dt: float) -> bool:
		cooldown -= dt
		acc += dt
		frames += 1
		if acc < 1.2:
			return false
		var avg := acc / float(maxi(frames, 1))
		acc = 0.0
		frames = 0
		if cooldown > 0.0:
			return false
		if avg > 1.0 / 48.0 and scale > spec.min_world_scale + 1e-3:
			scale = maxf(spec.min_world_scale, scale - (0.12 if avg > 1.0 / 30.0 else 0.06))
			cooldown = 1.6
			good_streak = 0
			return true
		if avg < 1.0 / 58.0:
			good_streak += 1
			if good_streak >= 3 and scale < spec.world_scale - 1e-3:
				scale = minf(spec.world_scale, scale + 0.05)
				cooldown = 2.5
				good_streak = 0
				return true
		else:
			good_streak = 0
		return false
