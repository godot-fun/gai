class_name VisualControl
extends Control

## Single global event bridge for the visual overlay. All active sessions feed one shared
## effect, so their animation events may interleave. The overlay begins with the first
## active run and finishes only after the last run stops; it is not a per-session view.
##
## Lay out effects once when shown. Keep that layout for the run, even if the window
## changes size or a parent is hidden and shown. Override VisualEffect.on_resized only for
## size-dependent updates that preserve the running animation.

## Visual presentation selected for an agent run.
enum Type {
	NONE,
	RANDOM,
	## Nature bundle: chooses a nature scene that matches the current UI theme.
	NATURE,
	# Same order as the groups in VisualEffectPreview.gd.
	JARVIS,
	TRANSFORMER,
	REASONING_TREE,
	TOOL_CONSTELLATION,
	CYBER_COMMAND_DECK,
	QUANTUM_CIRCUIT,
	CIRCUIT_BOARD,
	ORRERY,
	CONTEXT_MEMORY_RIVER,
	MATRIX_RAIN,
	PIANO_RHYTHM,
	NEURAL_AURORA,
	SEMANTIC_BLACK_HOLE,
	SOLAR_SYSTEM,
	GEOMETRIC_GENESIS,
	INK_LANDSCAPE,
	PIXEL_CITY,
	KINTSUGI,
	HOLO_FOIL,
	STAINED_GLASS,
	TAI_CHI,
	FERROFLUID,
	SOAP_BUBBLES,
	LAVA_LAMP,
	MURMURATION,
	GO_BOARD,
	ABACUS,
	FILTER_CAROUSEL,
	ELECTRONIC_CONTOURS,
	READING_LOUPE,
	PHOSPHOR_SCOPE,
	HEAT_MIRAGE,
	EINK_REFRESH,
	IMPOSSIBLE_ROOM,
	PHASE_WEAVE,
	TOPOLOGICAL_FOLD,
	INTERFACE_DELAMINATION,
	ZERO_GRAVITY,
	RECURSIVE_REALITY_COLLAPSE,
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
	WARP_SPEED,
	PIPES_3D,
	FRACTAL_ZOOM,
	TESLA_LIGHTNING,
	EMBER_SNAP,
	PROMPT_VORTEX,
	BLACK_RUBIKS_CUBE,
	VERTICAL_LINE_GLYPH_DITHER,
	WARPED_TEXT_WALL,
	ASCII_CLOUD_BANNER,
	PARTICLE_ASSEMBLY_ART,
	CHROMA_FLUID_FIELD,
	SERVAL_LIFE_COAT,
	CHROME_BLOB,
	LIQUID_FREQUENCY,
	SAND_DUNES,
	NOISE_TERRAIN,
	PERLIN_LANDSCAPE,
	RETRO_SHOOTER,
	MATRIX_RAIN_3D,
	SHELLS,
	PILLARS,
	BACKLANDS_MOONLIGHT,
	MOONLIGHT_ON_WATER,
	GOLDEN_TRUMPET_TREE,
	CRIMSON_DUSK,
	SNOW_BUS,
	URBAN_SUNSET,
	GOLDEN_DAWN,
	AURORA_BOREAL,
	DRIFTING_CLOUDS,
	OPEN_OCEAN,
	STARRY_SWIRL,
	EVENT_HORIZON,
	STELLAR_FIELD,
	GALAXY,
	CAT_3D,
	SHIBA_3D,
}


var current_effect: VisualEffect
var run_id := 0
var finishing := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	AgentEvents.events.agent_start.connect(on_agent_start)
	AgentEvents.events.session_stop.connect(on_session_stop)
	AgentEvents.events.session_queue_changed.connect(on_session_queue_changed)
	AgentEvents.events.turn_start.connect(on_turn_start)
	AgentEvents.events.turn_end.connect(on_turn_end)
	AgentEvents.events.message_update.connect(on_message_update)
	AgentEvents.events.message_complete.connect(on_message_complete)
	AgentEvents.events.tool_execution_start.connect(on_tool_execution_start)
	AgentEvents.events.tool_execution_end.connect(on_tool_execution_end)
	AgentEvents.events.chat_entry_add.connect(on_chat_entry_add)
	pass


static func create_effect(visual_type: Type) -> VisualEffect:
	if visual_type == Type.NATURE:
		visual_type = NatureVisuals.pick_type()
		Log.info("VisualControl: nature effect:[{}] theme:[{}]", Type.keys()[visual_type], "dark" if ThemeColor.is_dark_theme() else "light")
	if visual_type == Type.RANDOM:
		var visual_types: Array[int] = []
		for visual_name: String in Type:
			var candidate: int = Type[visual_name]
			if candidate != Type.NONE and candidate != Type.RANDOM and candidate != Type.NATURE:
				visual_types.append(candidate)
		visual_type = visual_types.pick_random() as Type
		Log.info("VisualControl: random effect:[{}]", Type.keys()[visual_type])
	match visual_type:
		Type.JARVIS:
			return JarvisControl.new()
		Type.TRANSFORMER:
			return TransformerController.new()
		Type.REASONING_TREE:
			return ReasoningTree.new()
		Type.TOOL_CONSTELLATION:
			return ToolConstellation.new()
		Type.CYBER_COMMAND_DECK:
			return CyberCommandDeck.new()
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
		Type.KINTSUGI:
			return Kintsugi.new()
		Type.HOLO_FOIL:
			return HoloFoil.new()
		Type.STAINED_GLASS:
			return StainedGlass.new()
		Type.TAI_CHI:
			return TaiChi.new()
		Type.FERROFLUID:
			return Ferrofluid.new()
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
		Type.HEAT_MIRAGE:
			return HeatMirage.new()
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
		Type.NOISE_TERRAIN:
			return NoiseTerrain.new()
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
		Type.BACKLANDS_MOONLIGHT:
			return BacklandsMoonlight.new()
		Type.MOONLIGHT_ON_WATER:
			return MoonlightOnWater.new()
		Type.GOLDEN_TRUMPET_TREE:
			return GoldenTrumpetTree.new()
		Type.CRIMSON_DUSK:
			return CrimsonDusk.new()
		Type.SNOW_BUS:
			return SnowBus.new()
		Type.URBAN_SUNSET:
			return UrbanSunset.new()
		Type.GOLDEN_DAWN:
			return GoldenDawn.new()
		Type.AURORA_BOREAL:
			return AuroraBoreal.new()
		Type.DRIFTING_CLOUDS:
			return DriftingClouds.new()
		Type.OPEN_OCEAN:
			return OpenOcean.new()
		Type.STARRY_SWIRL:
			return StarrySwirl.new()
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


func on_agent_start(session_id: int) -> void:
	ChatEntryCursor.remove_session(session_id)
	var effect := prepare_effect()
	# A visible effect already represents another active run. Its later events are still
	# forwarded below, but it is deliberately not reset for each concurrent session.
	if effect == null or (effect.visible and not finishing):
		return
	# A queued run may start during the last run's completion animation or fade.
	run_id += 1
	finishing = false
	effect.on_agent_start(session_id)
	effect.set_visual_visible(true, not effect.visible)
	pass


func prepare_effect() -> VisualEffect:
	if current_effect != null:
		if current_effect.visible:
			return current_effect
		current_effect.queue_free()
		current_effect = null
	var visual_type := AgentSetting.get_visual_type() as Type
	var effect := create_effect(visual_type)
	if effect == null and visual_type != Type.NONE:
		effect = create_effect(Type.RANDOM)
	if effect == null:
		return null
	current_effect = effect
	add_child(effect)
	effect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return current_effect


func on_session_stop(session_id: int, error_message: String) -> void:
	ChatEntryCursor.remove_session(session_id)
	# Keep the global overlay alive while any other session is still running.
	var effect := current_effect
	if not RuntimeManager.runtimes.is_empty():
		if is_instance_valid(effect):
			effect.on_session_detached(session_id)
		return
	var completed_run := run_id
	finishing = true
	if is_instance_valid(effect):
		# The override is a coroutine that plays the completion film and hides the overlay
		# itself, so fading out here without waiting cuts the film off on its first frame.
		@warning_ignore("redundant_await")
		await effect.on_agent_end(session_id, error_message)
	if completed_run != run_id or not RuntimeManager.runtimes.is_empty():
		return
	if is_instance_valid(effect):
		effect.set_visual_visible(false, true)
	pass


func on_session_queue_changed(session_id: int) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_session_queue_changed(session_id)
	pass


func on_turn_start(session_id: int) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_turn_start(session_id)
	pass


func on_turn_end(session_id: int, _turn: int) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_turn_end(session_id)
	pass


func on_message_update(session_id: int, chunk: String, stream_kind: String) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_message_update(session_id, chunk, stream_kind)
	pass


func on_message_complete(session_id: int, usage: OpenAiUsage) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_message_complete(session_id, usage)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, args: Dictionary[String, Variant]) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_tool_execution_start(session_id, tool_call_id, tool_name, args)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, tool_name: String, agent_tool_result: AgentToolResult) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_tool_execution_end(session_id, tool_call_id, tool_name, agent_tool_result)
	pass


func on_chat_entry_add(session_id: int, entry: ChatEntry) -> void:
	var effect := get_running_effect(session_id)
	if effect != null:
		effect.on_chat_entry_add(session_id, entry)
	pass


func get_running_effect(session_id: int) -> VisualEffect:
	if not RuntimeManager.is_running(session_id):
		return null
	var effect := current_effect
	return effect if effect != null and effect.visible else null
