class_name Visuals

## Visual presentation selected for an agent run.
enum Type {
	# Keep NONE and RANDOM first. Random selection skips these two entries.
	NONE,
	RANDOM,
	# Follow the group and effect order in VisualEffectPreview.gd's EFFECT_GROUPS.
	# Core
	JARVIS,
	TRANSFORMER,
	# Tools
	REASONING_TREE,
	TOOL_CONSTELLATION,
	EARTH_DISPATCH,
	QUANTUM_CIRCUIT,
	CIRCUIT_BOARD,
	ORRERY,
	# Context
	CONTEXT_MEMORY_RIVER,
	MATRIX_RAIN,
	MATRIX_RAIN_3D,
	PIANO_RHYTHM,
	PROMPT_VORTEX,
	WARPED_TEXT_WALL,
	ASCII_CLOUD_BANNER,
	# Space
	NEURAL_AURORA,
	SEMANTIC_BLACK_HOLE,
	EVENT_HORIZON,
	STELLAR_FIELD,
	GALAXY,
	SOLAR_SYSTEM,
	SHELLS,
	PILLARS,
	# Geometry
	PARTICLE_ASSEMBLY_ART,
	BLACK_RUBIKS_CUBE,
	GEOMETRIC_GENESIS,
	CHROME_BLOB,
	LIQUID_FREQUENCY,
	# Styles
	INK_LANDSCAPE,
	HOLO_FOIL,
	SERVAL_LIFE_COAT,
	# Nature
	AURORA_FJORD,
	SAND_DUNES,
	DESERT_MIRAGE,
	FALLS_ABOVE_THE_CLOUDS,
	# Pixel
	PIXEL_CITY,
	VERTICAL_LINE_GLYPH_DITHER,
	# Physics
	TAI_CHI,
	SOAP_BUBBLES,
	LAVA_LAMP,
	MURMURATION,
	PERLIN_LANDSCAPE,
	# Instruments
	GO_BOARD,
	ABACUS,
	# Screen
	FILTER_CAROUSEL,
	ELECTRONIC_CONTOURS,
	READING_LOUPE,
	PHOSPHOR_SCOPE,
	EINK_REFRESH,
	IMPOSSIBLE_ROOM,
	PHASE_WEAVE,
	TOPOLOGICAL_FOLD,
	INTERFACE_DELAMINATION,
	ZERO_GRAVITY,
	RECURSIVE_REALITY_COLLAPSE,
	# Simulation
	RIPPLE_SURFACE,
	TURING_BLOOM,
	THERMAL_TRACE,
	INK_FLUID,
	GLASS_RAIN,
	CHLADNI_PLATE,
	DATAMOSH,
	DARKROOM,
	PHYSARUM_NETWORK,
	FALLING_SAND,
	GAME_OF_LIFE,
	DOOM_FIRE,
	CHROMA_FLUID_FIELD,
	# Energy
	WARP_SPEED,
	PIPES_3D,
	FRACTAL_ZOOM,
	TESLA_LIGHTNING,
	EMBER_SNAP,
	# Game
	RETRO_SHOOTER,
	CAT_3D,
	SHIBA_3D,
}


## Unknown saved IDs fall back to random. NONE explicitly disables effects.
static func resolve_type(id: int) -> Type:
	return id as Type if Type.values().has(id) else Type.RANDOM


static func label(visual_type: Type) -> String:
	var key: String = Type.find_key(resolve_type(visual_type))
	return I18n.t("agent.toolbar.visual_" + key.to_lower())


static func create(visual_type: Type) -> VisualEffect:
	visual_type = resolve_type(visual_type)
	if visual_type == Type.NONE:
		return null
	if visual_type == Type.RANDOM:
		visual_type = Type.values().slice(2).pick_random() as Type
		Log.info("Visuals: random effect:[{}]", Type.find_key(visual_type))
	match visual_type:
		Type.JARVIS:
			return JarvisControl.new()
		Type.TRANSFORMER:
			return TransformerController.new()
		Type.REASONING_TREE:
			return ReasoningTree.new()
		Type.TOOL_CONSTELLATION:
			return ToolConstellation.new()
		Type.EARTH_DISPATCH:
			return EarthDispatch.new()
		Type.QUANTUM_CIRCUIT:
			return QuantumCircuit.new()
		Type.CIRCUIT_BOARD:
			return CircuitBoard.new()
		Type.ORRERY:
			return Orrery.new()
		Type.CONTEXT_MEMORY_RIVER:
			return ContextMemoryRiver.new()
		Type.MATRIX_RAIN:
			return MatrixRain.new()
		Type.PIANO_RHYTHM:
			return PianoRhythm.new()
		Type.NEURAL_AURORA:
			return NeuralAurora.new()
		Type.SEMANTIC_BLACK_HOLE:
			return SemanticBlackHole.new()
		Type.SOLAR_SYSTEM:
			return SolarSystem.new()
		Type.GEOMETRIC_GENESIS:
			return GeometricGenesis.new()
		Type.INK_LANDSCAPE:
			return InkLandscape.new()
		Type.PIXEL_CITY:
			return PixelCity.new()
		Type.HOLO_FOIL:
			return HoloFoil.new()
		Type.AURORA_FJORD:
			return AuroraFjord.new()
		Type.TAI_CHI:
			return TaiChi.new()
		Type.SOAP_BUBBLES:
			return SoapBubbles.new()
		Type.LAVA_LAMP:
			return LavaLamp.new()
		Type.MURMURATION:
			return Murmuration.new()
		Type.GO_BOARD:
			return GoBoard.new()
		Type.ABACUS:
			return Abacus.new()
		Type.FILTER_CAROUSEL:
			return FilterCarousel.new()
		Type.ELECTRONIC_CONTOURS:
			return ElectronicContours.new()
		Type.READING_LOUPE:
			return ReadingLoupe.new()
		Type.PHOSPHOR_SCOPE:
			return PhosphorScope.new()
		Type.EINK_REFRESH:
			return EInkRefresh.new()
		Type.IMPOSSIBLE_ROOM:
			return ImpossibleRoom.new()
		Type.PHASE_WEAVE:
			return PhaseWeave.new()
		Type.TOPOLOGICAL_FOLD:
			return TopologicalFold.new()
		Type.INTERFACE_DELAMINATION:
			return InterfaceDelamination.new()
		Type.ZERO_GRAVITY:
			return ZeroGravity.new()
		Type.RECURSIVE_REALITY_COLLAPSE:
			return RecursiveRealityCollapse.new()
		Type.RIPPLE_SURFACE:
			return RippleSurface.new()
		Type.TURING_BLOOM:
			return TuringBloom.new()
		Type.THERMAL_TRACE:
			return ThermalTrace.new()
		Type.INK_FLUID:
			return InkFluid.new()
		Type.GLASS_RAIN:
			return GlassRain.new()
		Type.CHLADNI_PLATE:
			return ChladniPlate.new()
		Type.DATAMOSH:
			return Datamosh.new()
		Type.DARKROOM:
			return Darkroom.new()
		Type.PHYSARUM_NETWORK:
			return PhysarumNetwork.new()
		Type.FALLING_SAND:
			return FallingSand.new()
		Type.GAME_OF_LIFE:
			return GameOfLife.new()
		Type.DOOM_FIRE:
			return DoomFire.new()
		Type.WARP_SPEED:
			return WarpSpeed.new()
		Type.PIPES_3D:
			return Pipes3D.new()
		Type.FRACTAL_ZOOM:
			return FractalZoom.new()
		Type.TESLA_LIGHTNING:
			return TeslaLightning.new()
		Type.EMBER_SNAP:
			return EmberSnap.new()
		Type.PROMPT_VORTEX:
			return PromptVortex.new()
		Type.BLACK_RUBIKS_CUBE:
			return BlackRubiksCube.new()
		Type.VERTICAL_LINE_GLYPH_DITHER:
			return VerticalLineGlyphDither.new()
		Type.WARPED_TEXT_WALL:
			return WarpedTextWall.new()
		Type.ASCII_CLOUD_BANNER:
			return AsciiCloudBanner.new()
		Type.PARTICLE_ASSEMBLY_ART:
			return ParticleAssemblyArt.new()
		Type.CHROMA_FLUID_FIELD:
			return ChromaFluidField.new()
		Type.SERVAL_LIFE_COAT:
			return ServalLifeCoat.new()
		Type.CHROME_BLOB:
			return ChromeBlob.new()
		Type.LIQUID_FREQUENCY:
			return LiquidFrequency.new()
		Type.SAND_DUNES:
			return SandDunes.new()
		Type.DESERT_MIRAGE:
			return DesertMirage.new()
		Type.FALLS_ABOVE_THE_CLOUDS:
			return FallsAboveTheClouds.new()
		Type.PERLIN_LANDSCAPE:
			return PerlinLandscape.new()
		Type.RETRO_SHOOTER:
			return RetroShooter.new()
		Type.MATRIX_RAIN_3D:
			return MatrixRain3D.new()
		Type.SHELLS:
			return Shells.new()
		Type.PILLARS:
			return Pillars.new()
		Type.EVENT_HORIZON:
			return EventHorizon.new()
		Type.STELLAR_FIELD:
			return StellarField.new()
		Type.GALAXY:
			return Galaxy.new()
		Type.CAT_3D:
			return Cat3D.new()
		Type.SHIBA_3D:
			return Shiba3D.new()
	return null
