class_name NatureVisuals

## Theme-aware selector for the nature visual collection.
## Dark themes use the night-oriented scenes; light themes use the bright scenes.

const DARK_TYPES: Array[VisualControl.Type] = [
	VisualControl.Type.AURORA_BOREAL,
	VisualControl.Type.BACKLANDS_MOONLIGHT,
	VisualControl.Type.MOONLIGHT_ON_WATER,
	VisualControl.Type.OPEN_OCEAN,
	VisualControl.Type.GOLDEN_DAWN,
	VisualControl.Type.CRIMSON_DUSK,
	VisualControl.Type.GOLDEN_TRUMPET_TREE,
	VisualControl.Type.STARRY_SWIRL,
]

const LIGHT_TYPES: Array[VisualControl.Type] = [
	VisualControl.Type.DRIFTING_CLOUDS,
	VisualControl.Type.OPEN_OCEAN,
	VisualControl.Type.SNOW_BUS,
	VisualControl.Type.URBAN_SUNSET,
]


static func types_for_theme() -> Array[VisualControl.Type]:
	return DARK_TYPES if ThemeColor.is_dark_theme() else LIGHT_TYPES


static func pick_type() -> VisualControl.Type:
	return types_for_theme().pick_random()


static func is_nature_type(visual_type: VisualControl.Type) -> bool:
	return visual_type in DARK_TYPES or visual_type in LIGHT_TYPES
