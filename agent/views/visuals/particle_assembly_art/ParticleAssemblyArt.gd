class_name ParticleAssemblyArt
extends VisualEffect

## One cloud continuously morphs between semantic sculptures instead of looping
## through fixed cards; agent and tool events become its visual choreography.

const Constellation = preload("res://agent/views/visuals/particle_assembly_art/AssemblyConstellation.gd")
const Director = preload("res://agent/views/visuals/particle_assembly_art/AssemblyDirector.gd")
const Score = preload("res://agent/views/visuals/particle_assembly_art/theatre/Score.gd")
const Planet = preload("res://agent/views/visuals/particle_assembly_art/AssemblyPlanet.gd")
const Cosmos = preload("res://agent/views/visuals/particle_assembly_art/AssemblyCosmos.gd")
const Life = preload("res://agent/views/visuals/particle_assembly_art/AssemblyLife.gd")
const Illusion = preload("res://agent/views/visuals/particle_assembly_art/AssemblyProjection.gd")
const Viewfinder = preload("res://agent/views/visuals/particle_assembly_art/AssemblyViewfinder.gd")
const Transport = preload("res://agent/views/visuals/particle_assembly_art/AssemblyTransport.gd")
const Lens = preload("res://agent/views/visuals/particle_assembly_art/AssemblyLens.gd")
const Dynamics = preload("res://agent/views/visuals/particle_assembly_art/AssemblyDynamics.gd")
const Symbols = preload("res://agent/views/visuals/particle_assembly_art/AssemblySymbols.gd")
const Shapes = preload("res://agent/views/visuals/particle_assembly_art/AssemblySculptures.gd")
const Palette = preload("res://agent/views/visuals/particle_assembly_art/AssemblyPalette.gd")
const Quality = preload("res://agent/views/visuals/particle_assembly_art/AssemblyQuality.gd")
const Glow = preload("res://agent/views/visuals/particle_assembly_art/AssemblyGlow.gd")
const ORBIT_SHADER: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblyOrbit.gdshader")
const MAX_ORBITS := 6
const CACHE_CAPACITY := 12
const PHOENIX_AFTER := 45.0
const PHOENIX_HOLD := 3.12
const PARTICLE_COUNT := 3000
const STRAND_LENGTH := 250
const MORPH_SECONDS := 1.45
const PARTICLE_SHADER: Shader = preload("res://agent/views/visuals/particle_assembly_art/AssemblySpecks.gdshader")
const EXIT_TRANSITION_SECONDS := 0.52
const QUICK_QUESTION_SECONDS := 0.78
const FORM_SETTLE_SECONDS := 0.18
const TOOL_RETURN_DELAY := 0.58
const MAX_SHOCKWAVES := 3
const FIELD_SHADER: Shader = preload("res://agent/views/visuals/particle_assembly_art/ParticleAssemblyArt.gdshader")

## IDLE_FORMS cycles through the sculptures between agent events.
enum Form {
	DUST, CORE, DNA, NEURAL, SEARCH, DOCUMENT, TERMINAL, BRANCH, COMPLETE, ERROR,
	GEAR, RADAR, IMAGE, HOURGLASS, MEMORY, GLOBE, GAI, WORDMARK,
	GALAXY, MOBIUS, BRAIN, BUTTERFLY, LORENZ, BLACK_HOLE, TESSERACT, FLOWER,
	TREE, PHOENIX, BINARY, CITY, KLEIN, KOI, DUNES, CRYSTAL,
	QUESTION_KEY, EYE_SATURN, BOOK_CRANE, QUILL_NOTES, MOON_SAIL, MOUNTAIN_WATER, HEART_STAR_INFINITY,
}
enum Motion { STILL, KNOT, STRIP, GALAXY, BRAIN, WINGS, ATTRACTOR, LENS, HYPERCUBE, FLOWER, SEARCH, PAGE, TERMINAL, HOURGLASS, RADAR, BRANCH, MEMORY,
	TREE, PHOENIX, BINARY, CITY, KLEIN, KOI, DUNES, CRYSTAL, GLOBE, DNA, GEAR, IMAGE, ERROR, COMPLETE, NEURAL, PROJECTION,
}
enum Flight { GATHER, TWISTER, COLLAPSE, WARP, SCAN, WAVE, SPLIT, MERGE, SUPERNOVA, ASH, FRACTURE }
enum Finish { NONE, SUCCESS, FAILURE, CANCEL }

const IDLE_FORMS: Array[Form] = [
	Form.CORE, Form.MOBIUS, Form.DNA, Form.LORENZ, Form.GALAXY, Form.BLACK_HOLE,
	Form.BUTTERFLY, Form.FLOWER, Form.TESSERACT, Form.GLOBE, Form.GAI, Form.WORDMARK,
	Form.KOI, Form.DUNES, Form.TREE, Form.CRYSTAL,
	Form.CITY, Form.KLEIN, Form.BINARY,
	Form.EYE_SATURN, Form.BOOK_CRANE, Form.QUILL_NOTES, Form.MOON_SAIL, Form.MOUNTAIN_WATER, Form.HEART_STAR_INFINITY,
]
const PROJECTIONS := {
	Form.QUESTION_KEY: Illusion.Piece.ANSWER,
	Form.EYE_SATURN: Illusion.Piece.COSMOS,
	Form.BOOK_CRANE: Illusion.Piece.PAPER,
	Form.QUILL_NOTES: Illusion.Piece.SONG,
	Form.MOON_SAIL: Illusion.Piece.VOYAGE,
	Form.MOUNTAIN_WATER: Illusion.Piece.INK,
	Form.HEART_STAR_INFINITY: Illusion.Piece.WISH,
}
const CONTINUATIONS := {
	Form.CORE: [Form.MOBIUS, Form.KLEIN, Form.DNA],
	Form.MOBIUS: [Form.DNA, Form.KLEIN, Form.LORENZ],
	Form.DNA: [Form.BUTTERFLY, Form.LORENZ],
	Form.LORENZ: [Form.BUTTERFLY, Form.BINARY, Form.GALAXY],
	Form.BUTTERFLY: [Form.FLOWER, Form.TREE],
	Form.FLOWER: [Form.TREE, Form.KOI],
	Form.TREE: [Form.CITY, Form.DUNES],
	Form.KOI: [Form.FLOWER, Form.BINARY],
	Form.DUNES: [Form.CITY],
	Form.CITY: [Form.TESSERACT, Form.CRYSTAL, Form.GLOBE],
	Form.CRYSTAL: [Form.TESSERACT, Form.GAI],
	Form.TESSERACT: [Form.CRYSTAL, Form.CITY, Form.KLEIN],
	Form.GLOBE: [Form.GALAXY, Form.BINARY, Form.BLACK_HOLE],
	Form.GALAXY: [Form.BLACK_HOLE, Form.BINARY],
	Form.BINARY: [Form.GALAXY, Form.BLACK_HOLE],
	Form.BLACK_HOLE: [Form.GLOBE, Form.GALAXY],
	Form.EYE_SATURN: [Form.GALAXY, Form.GLOBE, Form.BINARY],
	Form.BOOK_CRANE: [Form.BUTTERFLY, Form.TREE],
	Form.QUILL_NOTES: [Form.DNA, Form.MOBIUS],
	Form.MOON_SAIL: [Form.DUNES, Form.KOI],
	Form.MOUNTAIN_WATER: [Form.DUNES, Form.TREE, Form.CITY],
	Form.HEART_STAR_INFINITY: [Form.MOBIUS, Form.KLEIN, Form.GALAXY],
}
const RARE := [Form.BINARY, Form.BLACK_HOLE, Form.KLEIN, Form.WORDMARK, Form.GAI]
const RIBBONS := [Form.CORE, Form.MOBIUS, Form.DNA]
const REASONING := [Form.BRAIN, Form.NEURAL, Form.BLACK_HOLE, Form.GALAXY, Form.EYE_SATURN, Form.BOOK_CRANE]
const MOTIONS := {
	Form.QUESTION_KEY: Motion.PROJECTION, Form.EYE_SATURN: Motion.PROJECTION, Form.BOOK_CRANE: Motion.PROJECTION,
	Form.QUILL_NOTES: Motion.PROJECTION, Form.MOON_SAIL: Motion.PROJECTION,
	Form.MOUNTAIN_WATER: Motion.PROJECTION, Form.HEART_STAR_INFINITY: Motion.PROJECTION,
	Form.TREE: Motion.TREE,
	Form.PHOENIX: Motion.PHOENIX,
	Form.BINARY: Motion.BINARY,
	Form.CITY: Motion.CITY,
	Form.KLEIN: Motion.KLEIN,
	Form.KOI: Motion.KOI,
	Form.DUNES: Motion.DUNES,
	Form.CRYSTAL: Motion.CRYSTAL,
	Form.GLOBE: Motion.GLOBE,
	Form.DNA: Motion.DNA,
	Form.GEAR: Motion.GEAR,
	Form.IMAGE: Motion.IMAGE,
	Form.ERROR: Motion.ERROR,
	Form.COMPLETE: Motion.COMPLETE,
	Form.NEURAL: Motion.NEURAL,
	Form.CORE: Motion.KNOT, Form.MOBIUS: Motion.STRIP, Form.GALAXY: Motion.GALAXY,
	Form.BRAIN: Motion.BRAIN, Form.BUTTERFLY: Motion.WINGS, Form.LORENZ: Motion.ATTRACTOR,
	Form.SEARCH: Motion.SEARCH, Form.DOCUMENT: Motion.PAGE, Form.TERMINAL: Motion.TERMINAL,
	Form.RADAR: Motion.RADAR, Form.BRANCH: Motion.BRANCH, Form.MEMORY: Motion.MEMORY,
	Form.HOURGLASS: Motion.HOURGLASS, Form.BLACK_HOLE: Motion.LENS, Form.TESSERACT: Motion.HYPERCUBE, Form.FLOWER: Motion.FLOWER,
}
const SPECTRA := {
	Form.QUESTION_KEY: Palette.Spectrum.ABYSS, Form.EYE_SATURN: Palette.Spectrum.GLACIER,
	Form.BOOK_CRANE: Palette.Spectrum.SUPERNOVA, Form.QUILL_NOTES: Palette.Spectrum.NEBULA,
	Form.MOON_SAIL: Palette.Spectrum.AURORA, Form.MOUNTAIN_WATER: Palette.Spectrum.QUANTUM,
	Form.HEART_STAR_INFINITY: Palette.Spectrum.SUPERNOVA,
	Form.TREE: Palette.Spectrum.QUANTUM,
	Form.PHOENIX: Palette.Spectrum.SOLAR,
	Form.BINARY: Palette.Spectrum.GLACIER,
	Form.CITY: Palette.Spectrum.AURORA,
	Form.KLEIN: Palette.Spectrum.MOONLIGHT,
	Form.KOI: Palette.Spectrum.SOLAR,
	Form.DUNES: Palette.Spectrum.SUPERNOVA,
	Form.CRYSTAL: Palette.Spectrum.GLACIER,
	Form.GALAXY: Palette.Spectrum.NEBULA, Form.GLOBE: Palette.Spectrum.ABYSS,
	Form.MOBIUS: Palette.Spectrum.GLACIER, Form.BRAIN: Palette.Spectrum.NEBULA,
	Form.BUTTERFLY: Palette.Spectrum.SUPERNOVA, Form.LORENZ: Palette.Spectrum.QUANTUM,
	Form.BLACK_HOLE: Palette.Spectrum.SOLAR, Form.TESSERACT: Palette.Spectrum.GLACIER,
	Form.FLOWER: Palette.Spectrum.SUPERNOVA, Form.MEMORY: Palette.Spectrum.MOONLIGHT,
	Form.NEURAL: Palette.Spectrum.QUANTUM, Form.GEAR: Palette.Spectrum.NEBULA,
	Form.SEARCH: Palette.Spectrum.GLACIER, Form.RADAR: Palette.Spectrum.ABYSS,
	Form.IMAGE: Palette.Spectrum.SUPERNOVA, Form.TERMINAL: Palette.Spectrum.QUANTUM,
	Form.DOCUMENT: Palette.Spectrum.MOONLIGHT, Form.BRANCH: Palette.Spectrum.QUANTUM,
	Form.HOURGLASS: Palette.Spectrum.SOLAR,
}

## Tooth centers of the brand badge in degrees: five cogs across the top, round silhouette below.
const GAI_TEETH_DEGREES: Array[float] = [8.0, 52.0, 90.0, 128.0, 172.0]

class Satellite extends RefCounted:
	var node: MultiMeshInstance2D
	var material: ShaderMaterial
	var form: Form
	var angle := 0.0
	var progress := 0.0
	var retiring := false
	var loaded := false
	var center := Vector2.ZERO
	var depth := 0.0
	var offset := 0.0
	var failed := false


var constellation := Constellation.new()
var director := Director.new()
var score := Score.new()
var view: Viewfinder
var previous_view: Viewfinder
var first_turn := true
var awaiting_answer := false
var answer_outro := 0.0
var finale := false
var dive := 0.0
var dive_focus := Vector3.ZERO
var pan := Vector2.ZERO
var rack_focus := 0.0
var lens: Lens
var dynamics: Dynamics
var positions: Dictionary[Form, PackedFloat32Array] = {}
var order := Transport.identity(PARTICLE_COUNT)
var order_texture: ImageTexture
var cache_order: Array[Form] = []
var revision := 0
var preparing := false
var quality := Quality.new()
var glow: Glow
var flow_time := 0.0
var background_delta := 0.0
var pointer := Vector2.ZERO
var pointer_speed := Vector2.ZERO
var pointer_strength := 0.0
var finish := Finish.NONE
var finish_age := 0.0
var finish_seconds := 2.6
var long_run := false
var flight := Flight.GATHER
var leaving_parallel := false
var stream_age := 0.0
var thinking := false
var parallel := 0.0
var return_energy := 0.0
var satellites: Dictionary[String, Satellite] = {}
var orbit_batch: MultiMesh
var cloud: MultiMeshInstance2D
var particle_material: ShaderMaterial
var targets_by_form: Dictionary[Form, ImageTexture] = {}
var forms: Dictionary[Form, Array] = {}
var source_form := Form.DUST
var target_form := Form.CORE
var morph := 0.0
var elapsed := 0.0
var activity := 0.35
var stream_energy := 0.0
var form_hold := 0.0
var shockwaves: Array[Dictionary] = []
var tool_count := 0
var failed_tool_count := 0
var ending := false
var ended_with_error := false
var field: ColorRect
var field_material: ShaderMaterial
var shader_flash := 0.0
var shader_flash_target := 0.0
var shader_palette_dirty := true
var pending_form := -1
var core_return_timer := -1.0
var active_tools: Dictionary[String, Form] = {}


func _ready() -> void:
	super()
	clip_contents = true
	if DisplayServer.get_name() != "headless":
		lens = Lens.new()
		lens.mount(self)
		lens.stage.draw.connect(on_stage_draw)
	setup_shader_field()
	build_particles()
	pass


func paint_stage() -> Control:
	return lens.stage if lens != null else self


func _input(event: InputEvent) -> void:
	if lens != null and is_visible_in_tree():
		lens.observe(event)
	if view != null and view.dragging:
		if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			view.drag_to(drag_coordinate((make_input_local(event) as InputEventMouseMotion).position))
		elif event is InputEventMouseButton or event is InputEventMouseMotion:
			view.release_drag()
	pass


## Observe free canvas drags without accepting the event or taking chat focus.
func _unhandled_input(event: InputEvent) -> void:
	if view == null or (awaiting_answer and target_form == Form.QUESTION_KEY) or ending or morph < 1.0 or not is_visible_in_tree():
		return
	if lens != null and lens.mode != Lens.Mode.IMMERSIVE:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var pos := (make_input_local(event) as InputEventMouseButton).position
		if framing().has_point(pos):
			view.begin_drag(drag_coordinate(pos))
	pass


func drag_coordinate(pos: Vector2) -> float:
	return pos.x / maxf(1.0, sculpture_scale() * 1.93)


func on_theme_changed() -> void:
	on_visual_theme_changed()
	pass


func on_theme_color_changed() -> void:
	on_visual_theme_changed()
	pass


func on_agent_start(session_id: int) -> void:
	director.reset(session_id)
	score.reset(session_id)
	if lens != null:
		lens.ledges.reset_motion()
		lens.cooldown = 0.0
	first_turn = true
	awaiting_answer = false
	answer_outro = 0.0
	dive = 0.0
	pan = Vector2.ZERO
	rack_focus = 0.0
	finale = false
	if dynamics != null:
		dynamics.reset = true
	elapsed = 0.0
	flow_time = 0.0
	finish = Finish.NONE
	long_run = false
	finish_age = 0.0
	stream_age = 0.0
	thinking = false
	parallel = 0.0
	leaving_parallel = false
	return_energy = 0.0
	clear_satellites()
	activity = 0.55
	stream_energy = 0.0
	tool_count = 0
	failed_tool_count = 0
	active_tools.clear()
	constellation.clear()
	pending_form = -1
	core_return_timer = -1.0
	ending = false
	ended_with_error = false
	shader_flash = 0.35
	shader_flash_target = 0.35
	shockwaves.clear()
	set_targets(Form.DUST, Form.WORDMARK)
	burst(0.25)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	var reveal := showing_question() and active_tools.is_empty() and (pending_form < 0 or pending_form == Form.QUESTION_KEY)
	reveal = reveal and (not awaiting_answer or (target_form == Form.QUESTION_KEY and morph >= 0.75))
	ending = true
	awaiting_answer = false
	answer_outro = 0.0
	finish_age = 0.0
	long_run = elapsed >= 12.0
	ended_with_error = StringUtils.is_not_blank(error_message) and not VisualEffect.is_user_stop(error_message)
	finish = Finish.FAILURE if ended_with_error else Finish.SUCCESS
	if VisualEffect.is_user_stop(error_message):
		finish = Finish.CANCEL
	score.end(finish == Finish.SUCCESS)
	active_tools.clear()
	constellation.clear()
	retire_satellites()
	core_return_timer = -1.0
	pending_form = -1
	finale = finish == Finish.SUCCESS and elapsed >= PHOENIX_AFTER
	finish_seconds = 1.48 if finish == Finish.CANCEL else 2.6
	if view != null:
		view.release_drag()
	if reveal and finish == Finish.SUCCESS and not finale:
		# Preserve even an answer that arrived during the opening wordmark.
		# The foreground task has already ended. A restart supersedes this shot.
		if target_form != Form.QUESTION_KEY:
			answer_outro = (1.0 - morph) * EXIT_TRANSITION_SECONDS
			request_form(Form.QUESTION_KEY, true)
		var arrived := target_form == Form.QUESTION_KEY
		answer_outro += QUICK_QUESTION_SECONDS * (1.0 - morph if arrived else 1.0)
		answer_outro += Viewfinder.reveal_seconds(view.time if arrived else 0.0)
	if answer_outro > 0.0:
		finish_seconds += answer_outro
	elif finale:
		finish_seconds += PHOENIX_HOLD
		request_form(Form.PHOENIX, true)
		burst(0.57)
	elif finish == Finish.CANCEL:
		request_form(Form.DUST, true)
	else:
		request_form(Form.ERROR if ended_with_error else Form.COMPLETE, true)
		burst(0.45 if long_run else 0.74)
	if is_inside_tree():
		await get_tree().create_timer(finish_seconds).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	score.stream(true)
	ending = false
	activity = 1.0
	thinking = true
	stream_age = 0.0
	if first_turn and active_tools.is_empty():
		awaiting_answer = true
		request_form(Form.QUESTION_KEY)
	elif active_tools.is_empty() and not showing_question():
		request_form(Form.NEURAL)
	first_turn = false
	burst(0.42)
	pass


func showing_question() -> bool:
	return target_form == Form.QUESTION_KEY or pending_form == Form.QUESTION_KEY


func on_chat_entry_add(_session_id: int, _entry: ChatEntry) -> void:
	if lens != null:
		lens.ledges.noticed = true
		lens.cooldown = 0.0
	pass


func on_turn_end(_session_id: int) -> void:
	thinking = false
	if not ending and active_tools.is_empty() and not showing_question():
		request_form(Form.CORE)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or ending:
		return
	activity = minf(1.0, activity + float(chunk.length()) / 260.0)
	stream_energy = minf(1.0, stream_energy + float(chunk.length()) / 180.0)
	thinking = stream_kind == OpenAiClient.STREAM_KIND_REASONING
	score.stream(thinking)
	stream_age = 0.0
	if active_tools.is_empty():
		if awaiting_answer and not thinking:
			awaiting_answer = false
			score.interrupt()
			request_form(Form.QUESTION_KEY)
		if showing_question() or (view != null and view.time < view.duration()):
			return
		if thinking and (target_form not in REASONING or core_return_timer >= 0.0):
			request_form(Form.BRAIN)
		elif not thinking and (target_form != Form.DNA or core_return_timer >= 0.0):
			request_form(Form.DNA)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	thinking = false
	if not ending and active_tools.is_empty() and not showing_question():
		request_form(Form.DNA)
		burst(0.3)
	pass


## A tool id is unique within its session. Keep coincident calls in
## separate orbits even when two sessions reuse the same call id.
func tool_key(session_id: int, call_id: String) -> String:
	return str(session_id) + "/" + call_id


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, args: Dictionary[String, Variant]) -> void:
	if ending:
		return
	awaiting_answer = false
	tool_count += 1
	activity = 1.0
	var form := form_for_tool(tool_name)
	var key := tool_key(session_id, tool_call_id)
	active_tools[key] = form
	score.start_tool(key, hash([session_id, tool_name]), tool_dye(tool_name, form))
	constellation.add(session_id, key, group_for(form), args)
	core_return_timer = -1.0
	if active_tools.size() > 1:
		sync_satellites()
		request_form(Form.CORE, true)
	else:
		request_form(form)
	burst(0.62)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var key := tool_key(session_id, tool_call_id)
	if not active_tools.erase(key):
		return
	score.end_tool(key, result.is_error)
	constellation.remove(key)
	if satellites.has(key):
		satellites[key].retiring = true
		satellites[key].failed = result.is_error
	if result.is_error:
		failed_tool_count += 1
		director.uncertain_time = 2.8
	if active_tools.is_empty():
		if result.is_error:
			request_form(Form.ERROR, true)
		core_return_timer = 0.9 if result.is_error else TOOL_RETURN_DELAY
	elif active_tools.size() == 1:
		request_form(active_tools.values()[0], true)
		retire_satellites()
	else:
		sync_satellites()
	burst(0.8 if result.is_error else 0.42)
	pass


func on_session_detached(session_id: int) -> void:
	var previous_count := active_tools.size()
	for key: String in active_tools.keys():
		if key.begins_with(str(session_id) + "/"):
			active_tools.erase(key)
			score.record.detach(key)
			constellation.remove(key)
			if satellites.has(key):
				satellites[key].retiring = true
	if active_tools.size() == previous_count:
		return
	if active_tools.size() < 2:
		retire_satellites()
		request_form(Form.CORE if active_tools.is_empty() else active_tools.values()[0], true)
	else:
		sync_satellites()
	pass


func color_satellite(satellite: Satellite) -> void:
	var spectrum: Palette.Spectrum = SPECTRA.get(satellite.form, Palette.Spectrum.AURORA)
	match group_for(satellite.form):
		Constellation.Group.NETWORK:
			spectrum = Palette.Spectrum.GLACIER
		Constellation.Group.CODE:
			spectrum = Palette.Spectrum.QUANTUM
		Constellation.Group.FILES:
			spectrum = Palette.Spectrum.SOLAR if satellite.form != Form.MEMORY else Palette.Spectrum.NEBULA
	var pigment := Palette.swatch(spectrum, 1, ThemeColor.accent_theme_color())
	satellite.material.set_shader_parameter("tint", pigment)
	satellite.material.set_shader_parameter("error_color", form_color(Form.ERROR))
	satellite.material.set_shader_parameter("dark", ThemeColor.is_dark_theme())
	pass


func clear_satellites() -> void:
	for satellite: Satellite in satellites.values():
		satellite.node.queue_free()
	satellites.clear()
	pass


func retire_satellites() -> void:
	leaving_parallel = not satellites.is_empty() and not ending
	for satellite: Satellite in satellites.values():
		satellite.retiring = true
	pass


func group_for(form: Form) -> Constellation.Group:
	match form:
		Form.SEARCH, Form.GLOBE:
			return Constellation.Group.NETWORK
		Form.IMAGE, Form.DOCUMENT, Form.RADAR, Form.MEMORY:
			return Constellation.Group.FILES
		Form.TERMINAL, Form.BRANCH, Form.HOURGLASS:
			return Constellation.Group.CODE
	return Constellation.Group.OTHER


func load_symbol(satellite: Satellite, form: Form) -> void:
	satellite.form = form
	satellite.loaded = false
	if dynamics != null and is_processing() and not positions.has(form):
		var packed: PackedFloat32Array = await ExecutorHelper.async_execute_pooled(pack_form.bind(form))
		if not is_instance_valid(satellite.node) or satellite.node.is_queued_for_deletion() or satellite.form != form:
			return
		cache_geometry(form, packed)
	satellite.material.set_shader_parameter("symbol", target_texture(form))
	satellite.material.set_shader_parameter("mode", MOTIONS.get(form, Motion.STILL))
	satellite.loaded = true
	color_satellite(satellite)
	pass


func sync_satellites() -> void:
	leaving_parallel = false
	constellation.allocate(MAX_ORBITS)
	if orbit_batch == null:
		orbit_batch = make_batch(1200)
	for key: String in satellites:
		if not constellation.slots.has(key):
			satellites[key].retiring = true
	for key in constellation.slots:
		if satellites.has(key):
			var existing := satellites[key]
			existing.retiring = false
			existing.failed = false
			if existing.form != active_tools[key]:
				load_symbol(existing, active_tools[key])
			continue
		if satellites.size() >= MAX_ORBITS:
			continue
		var satellite := Satellite.new()
		satellite.node = MultiMeshInstance2D.new()
		satellite.node.multimesh = orbit_batch
		satellite.material = ShaderMaterial.new()
		satellite.material.shader = ORBIT_SHADER
		satellite.material.set_shader_parameter("count", float(orbit_batch.instance_count))
		satellite.material.set_shader_parameter("point_count", float(PARTICLE_COUNT))
		satellite.node.material = satellite.material
		satellite.node.visible = false
		satellite.angle = TAU * constellation.slots.find(key) / constellation.slots.size()
		satellite.offset = TAU * float(key.hash() % 997) / 997.0
		paint_stage().add_child(satellite.node)
		satellites[key] = satellite
		load_symbol(satellite, active_tools[key])
	pass


## Bounded phase differences preserve orbital order. Set all positions
## before drawing the links, even when the destination is the last slot.
func update_satellites(delta: float) -> void:
	return_energy = move_toward(return_energy, 0.0, delta * 1.8)
	var split := active_tools.size() > 1
	parallel = lerpf(parallel, 1.0 if split else 0.0, 1.0 - exp(-delta * 5.8))
	if satellites.is_empty():
		return
	var refill := false
	var scale_factor := 1.0
	if lens != null:
		scale_factor -= maxf(lens.reading * 0.33, lens.editing * 0.58)
	for key: String in satellites.keys():
		var satellite := satellites[key]
		if satellite.retiring:
			satellite.progress = maxf(0.0, satellite.progress - delta * 1.65)
			if satellite.progress <= 0.0:
				satellite.node.queue_free()
				satellites.erase(key)
				return_energy = 1.0
				refill = true
				continue
		else:
			satellite.progress = minf(1.0, satellite.progress + delta * 1.8)
			var slot := constellation.slots.find(key)
			var destination := TAU * slot / maxi(1, constellation.slots.size())
			satellite.angle = lerp_angle(satellite.angle, destination, 1.0 - exp(-delta * 6.0))
		var phase := elapsed * 0.53 + satellite.offset
		var theta := satellite.angle + elapsed * 0.23 + 0.091 * sin(phase)
		var radius := 0.99 + 0.048 * cos(phase)
		satellite.depth = 0.61 * sin(theta) + 0.084 * cos(phase)
		var orbit := Vector2.from_angle(theta) * Vector2(radius, 0.786)
		orbit *= 1.0 + 0.068 * satellite.depth
		satellite.center = orbit
		satellite.node.visible = satellite.loaded and has_drawing_space()
		satellite.node.position = camera_center()
		satellite.node.z_index = -1 if satellite.depth < -0.2 else 1
		satellite.material.set_shader_parameter("orbit", orbit)
		satellite.material.set_shader_parameter("depth", satellite.depth)
		satellite.material.set_shader_parameter("population", float(constellation.loads.get(key, 1)))
		satellite.material.set_shader_parameter("clock", elapsed)
		satellite.material.set_shader_parameter("progress", smoothstep(0.0, 1.0, satellite.progress))
		satellite.material.set_shader_parameter("retiring", satellite.retiring)
		satellite.material.set_shader_parameter("failure", 1.0 if satellite.failed else 0.0)
		satellite.material.set_shader_parameter("scale_px", sculpture_scale() * scale_factor)
	for key: String in satellites:
		var satellite := satellites[key]
		var anchor := constellation.connected_to(key)
		var connected := not satellite.retiring and satellites.has(anchor) and not satellites[anchor].retiring
		var relationship := 0
		if connected:
			relationship = 2 if constellation.upstream.get(key, "") == anchor else 1
			var other := satellites[anchor]
			satellite.material.set_shader_parameter("anchor", other.center * smoothstep(0.0, 1.0, other.progress))
		satellite.material.set_shader_parameter("relationship", relationship)
	if refill and split:
		sync_satellites()
		burst(0.32)
	pass


func _process(delta: float) -> void:
	if not visible or (is_inside_tree() and not is_visible_in_tree()):
		return
	if is_inside_tree() and DisplayServer.get_name() != "headless" and get_window().mode == Window.MODE_MINIMIZED:
		return
	var focused := not is_inside_tree() or get_window().has_focus()
	if lens != null:
		lens.tick(self, delta)
	if quality.fit(framing().size) or (focused and quality.sample_frame(delta)):
		apply_quality()
	elapsed += delta
	stream_age += delta
	director.express(current_mood(), delta)
	score.advance(delta)
	flow_time += delta * (director.expression.x + 0.12 * activity + 0.64 * stream_energy)
	if ending:
		finish_age += delta
		if answer_outro > 0.0 and finish_age >= answer_outro and finish_age - delta < answer_outro:
			request_form(Form.COMPLETE, true)
			burst(0.53)
		if finale and finish_age >= PHOENIX_HOLD and finish_age - delta < PHOENIX_HOLD:
			request_form(Form.COMPLETE, true)
		if finish == Finish.SUCCESS and long_run and burst_age() >= 0.9 and burst_age() - delta < 0.9:
			burst(1.0)
	update_camera(delta)
	update_satellites(delta)
	update_pointer(delta, focused)
	if not preparing:
		form_hold += delta
		if view != null:
			if not focused or ending or (lens != null and lens.mode != Lens.Mode.IMMERSIVE):
				view.release_drag()
			if ending and answer_outro > 0.0 and target_form == Form.QUESTION_KEY:
				view.finish_reveal(answer_outro - finish_age)
			else:
				var dt := clampf(form_hold - MORPH_SECONDS, 0.0, delta)
				view.advance(dt, awaiting_answer and target_form == Form.QUESTION_KEY)
	activity = move_toward(activity, 0.2, delta * 0.24)
	stream_energy = move_toward(stream_energy, 0.0, delta * 0.5)
	shader_flash_target = move_toward(shader_flash_target, 0.0, delta * 1.15)
	shader_flash = lerpf(shader_flash, shader_flash_target, 1.0 - exp(-delta * 9.0))
	if core_return_timer >= 0.0:
		core_return_timer -= delta
		if core_return_timer < 0.0 and active_tools.is_empty() and not ending:
			request_form(Form.CORE)
	if morph < 1.0 and not preparing:
		# A short run can end during the opening reveal. Finish that path
		# early so the final symbol settles before the 2.6 s fade deadline.
		var duration := MORPH_SECONDS
		if ending and pending_form >= 0:
			duration = EXIT_TRANSITION_SECONDS
		elif ending and answer_outro > 0.0 and target_form == Form.QUESTION_KEY:
			duration = QUICK_QUESTION_SECONDS
		elif finish == Finish.CANCEL:
			duration = 0.86
		morph = minf(1.0, morph + delta / duration)
	try_start_pending_form()
	var played := view == null or (not view.dragging and view.time >= view.duration()) or (awaiting_answer and target_form == Form.QUESTION_KEY)
	var quiet := lens != null and lens.mode != Lens.Mode.IMMERSIVE
	if not ending and not preparing and not quiet and pending_form < 0 and morph >= 1.0 and view == null and form_hold >= MORPH_SECONDS + 0.46:
		score.offer(tool_count)
	if not ending and score.current == Score.REST and pending_form < 0 and form_hold > director.duration and morph >= 1.0 and active_tools.is_empty() and played:
		if target_form == Form.QUESTION_KEY and not awaiting_answer:
			if not quiet and tool_count == 0:
				score.segue(Score.Act.TIMEPIECE)
			request_form(Form.DNA)
		elif target_form == Form.BOOK_CRANE and not quiet and score.enabled and score.remaining.has(Score.Act.LIBRARY) and score.record.clock >= score.next_at:
			score.segue(Score.Act.LIBRARY)
			request_form(Form.BRAIN)
		elif thinking:
			var opening := target_form == Form.QUESTION_KEY and score.enabled and score.last_act == Score.REST
			var next := Form.BRAIN if opening or target_form == Form.NEURAL else director.reasoning(target_form, REASONING) as Form
			request_form(next)
		elif stream_age > 1.4 or target_form == Form.DNA:
			request_form(next_idle_form())
	for index in range(shockwaves.size() - 1, -1, -1):
		var wave: Dictionary = shockwaves[index]
		wave["age"] = float(wave["age"]) + delta
		if float(wave["age"]) >= MORPH_SECONDS:
			shockwaves.remove_at(index)
			paint_stage().queue_redraw()
	background_delta += delta
	if focused or background_delta >= 1.0 / 24.0 or ending:
		background_delta = 0.0
		update_shader_field()
	if not shockwaves.is_empty():
		paint_stage().queue_redraw()
	pass


func burst_age() -> float:
	return finish_age - PHOENIX_HOLD if finale else finish_age - answer_outro


func current_mood() -> Director.Mood:
	if finish == Finish.SUCCESS:
		return Director.Mood.SATISFIED
	if finish == Finish.FAILURE or director.uncertain_time > 0.0:
		return Director.Mood.UNCERTAIN
	if active_tools.size() > 1:
		return Director.Mood.BUSY
	if target_form in [Form.SEARCH, Form.RADAR, Form.NEURAL, Form.QUESTION_KEY] and not ending:
		return Director.Mood.CURIOUS
	if thinking or stream_energy > 0.15 or not active_tools.is_empty():
		return Director.Mood.FOCUSED
	return Director.Mood.CALM


func setup_shader_field() -> void:
	field = ColorRect.new()
	field.name = "ParticleEnergyField"
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field.show_behind_parent = true
	field.color = Color.WHITE
	field_material = ShaderMaterial.new()
	field_material.shader = FIELD_SHADER
	field_material.set_shader_parameter("viewport_size", size)
	field.material = field_material
	paint_stage().add_child(field)
	pass


func update_shader_field() -> void:
	if field_material == null or cloud == null:
		return
	field_material.set_shader_parameter("viewport_size", size)
	if preparing:
		return
	if shader_palette_dirty:
		field_material.set_shader_parameter("accent_color", VisualColor.appearance_color(ThemeColor.accent_theme_color()))
		field_material.set_shader_parameter("state_color", form_color(target_form))
		apply_palette(source_form, "source")
		apply_palette(target_form, "target")
		particle_material.set_shader_parameter("dark", ThemeColor.is_dark_theme())
		for satellite: Satellite in satellites.values():
			color_satellite(satellite)
		shader_palette_dirty = false
	var a: Color = particle_material.get_shader_parameter("source_mid")
	var b: Color = particle_material.get_shader_parameter("target_mid")
	var pigment := a.lerp(b, smoothstep(0.0, 1.0, morph))
	field_material.set_shader_parameter("spectrum", Vector3(pigment.r, pigment.g, pigment.b))
	field_material.set_shader_parameter("volume", quality.tier >= Quality.Tier.HIGH)
	field_material.set_shader_parameter("flow_time", flow_time)
	field_material.set_shader_parameter("activity", activity)
	field_material.set_shader_parameter("morph", morph)
	field_material.set_shader_parameter("event_flash", shader_flash)
	field_material.set_shader_parameter("origin", camera_center() + project_focus() * dive)
	field_material.set_shader_parameter("dive", dive)
	field_material.set_shader_parameter("clock", elapsed)
	field_material.set_shader_parameter("scale_px", sculpture_scale())
	var drawable := has_drawing_space()
	var handover := score.amount
	var quiet := maxf(lens.reading, lens.editing) if lens != null else 0.0
	if drawable:
		var bounds := framing()
		if score.enabled:
			score.record.sample()
		score.draw(bounds, quality.tier, ThemeColor.is_dark_theme(), quiet, parallel, stream_energy)
	else:
		score.reel.stage.clear()
	cloud.visible = drawable and handover < 0.999
	field.visible = ThemeColor.is_dark_theme() and drawable
	cloud.position = camera_center()
	particle_material.set_shader_parameter("handover", handover)
	particle_material.set_shader_parameter("handoff_point", score.cue - cloud.position)
	particle_material.set_shader_parameter("scale_px", sculpture_scale())
	particle_material.set_shader_parameter("clock", elapsed)
	particle_material.set_shader_parameter("morph", morph)
	particle_material.set_shader_parameter("energy", activity * 0.34 + stream_energy * 0.42 + director.expression.z * 0.24)
	particle_material.set_shader_parameter("warmth", director.expression.y)
	particle_material.set_shader_parameter("flash", shader_flash)
	particle_material.set_shader_parameter("source_rotation", form_rotation(source_form))
	particle_material.set_shader_parameter("target_rotation", form_rotation(target_form))
	particle_material.set_shader_parameter("source_view", previous_view.shader_view() if previous_view != null else Vector3.ZERO)
	particle_material.set_shader_parameter("target_view", view.shader_view() if view != null else Vector3.ZERO)
	var camera := camera_zoom()
	var release := 0.0
	var celebration := 0.0
	if ending:
		release = smoothstep(finish_seconds - 0.52, finish_seconds + 0.19, finish_age)
		if finish == Finish.SUCCESS and long_run:
			celebration = smoothstep(0.48, 0.89, burst_age()) * (1.0 - smoothstep(0.89, 1.52, burst_age()))
	var is_scanning := target_form in [Form.IMAGE, Form.DOCUMENT, Form.RADAR, Form.SEARCH]
	particle_material.set_shader_parameter("scan", morph if is_scanning else 0.0)
	particle_material.set_shader_parameter("flow_time", flow_time)
	particle_material.set_shader_parameter("lens_focus", rack_focus)
	particle_material.set_shader_parameter("dive", dive)
	particle_material.set_shader_parameter("dive_focus", dive_focus)
	particle_material.set_shader_parameter("pointer", Vector3(pointer.x, pointer.y, pointer_strength))
	particle_material.set_shader_parameter("pointer_velocity", pointer_speed)
	particle_material.set_shader_parameter("camera_scale", camera)
	particle_material.set_shader_parameter("link_energy", return_energy)
	particle_material.set_shader_parameter("release", release)
	particle_material.set_shader_parameter("celebration", celebration)
	particle_material.set_shader_parameter("stop_fade", smoothstep(0.06, 1.39, finish_age) if finish == Finish.CANCEL else 0.0)
	field_material.set_shader_parameter("celebration", celebration)
	var lens_weight := form_amount(Form.BLACK_HOLE) * (1.0 - handover)
	field_material.set_shader_parameter("lens", lens_weight)
	field_material.set_shader_parameter("planet", form_amount(Form.GLOBE) * (1.0 - handover))
	field_material.set_shader_parameter("nebula", form_amount(Form.GALAXY) * (1.0 - handover))
	field_material.set_shader_parameter("camera_scale", camera)
	if dynamics != null:
		var enabled := cloud.visible and is_visible_in_tree() and quality.tier != Quality.Tier.ECO
		var interval := 0.036 if target_form in [Form.GALAXY, Form.LORENZ, Form.BLACK_HOLE] else 0.022
		var strength := (0.54 + 0.33 * activity) * (1.0 - release) * (1.0 - dive)
		var locked := projection_amount()
		var arc := absf(sin(PI * view.phase)) if view != null else 0.0
		strength *= lerpf(1.0, 0.38 * arc, locked) * (1.0 - handover)
		dynamics.trail_material.set_shader_parameter("orthographic", locked)
		if finish == Finish.CANCEL:
			strength *= 1.0 - smoothstep(0.0, 1.3, finish_age)
		dynamics.tick(particle_material, cloud.position, enabled, quality.tier >= Quality.Tier.HIGH, interval, strength)
	if glow != null:
		var ratio: float = Quality.BLOOM_SCALE[quality.tier] if cloud.visible and field.visible and is_visible_in_tree() else 0.0
		glow.sync(size, cloud.position, ratio, 0.57 + shader_flash * 0.43 + celebration * 0.51)
	if lens != null:
		var shine := 1.0 - smoothstep(0.0, finish_seconds * 0.65, finish_age) if ending else 1.0
		var seal := 0.0
		if score.enabled and finish == Finish.SUCCESS and long_run and tool_count > 0:
			seal = smoothstep(0.14, 1.63, burst_age())
			shine = 1.0 - smoothstep(1.96, 2.56, burst_age())
		lens.ledges.draw(score.record, ThemeColor.is_dark_theme(), quiet, shine if score.enabled else 0.0, quality.tier, seal, handover)
		lens.sync(size, cloud.position, camera * sculpture_scale(), lens_weight, ThemeColor.is_dark_theme())
		lens.composite.visible = drawable
	pass


## Hold the neural hub under the optical axis as the camera moves from
## the full sculpture into its interior. A new event cuts the push short.
func update_camera(delta: float) -> void:
	if lens == null:
		return
	var immersive := lens.mode == Lens.Mode.IMMERSIVE and ThemeColor.is_dark_theme()
	var quiet := maxf(lens.reading, lens.editing)
	var desired := 0.0
	var brain := target_form == Form.BRAIN
	var idle := active_tools.is_empty() and pending_form < 0 and not ending and score.current == Score.REST
	if immersive and idle and (brain or target_form == Form.NEURAL) and framing().size.x > 520.0 and framing().size.y > 330.0:
		var enter := smoothstep(2.29, 4.17, form_hold)
		var exit := smoothstep(director.duration - 1.94, director.duration - 0.21, form_hold)
		desired = enter * (1.0 - exit) * (1.0 - quiet)
		dive_focus = form_rotation(target_form) * Vector3(0.062, -0.228, 0.064) if brain else Vector3.ZERO
	dive = move_toward(dive, desired, delta * (1.6 if immersive and idle else 2.9))
	var drift := Vector2.ZERO
	var focal_plane := 0.0
	if immersive and idle and view == null:
		var slide := sin(PI * clampf(form_hold / director.duration, 0.0, 1.0))
		var amplitude := 0.132 if target_form in [Form.DUNES, Form.CITY] else 0.056
		drift.x = director.direction * sin(elapsed * 0.61) * amplitude
		drift.y = 0.032 * cos(elapsed * 0.43)
		drift *= slide * (1.0 - dive) * (1.0 - quiet)
		focal_plane = 0.27 * sin(elapsed * 0.61) + 0.21 * sin(PI * morph)
	pan = pan.lerp(drift, 1.0 - exp(-delta * 3.5))
	rack_focus = lerpf(rack_focus, lerpf(focal_plane, dive_focus.z, dive), 1.0 - exp(-delta * 5.0))
	pass


func project_focus() -> Vector2:
	var point := Vector2(dive_focus.x, -dive_focus.y)
	return point * sculpture_scale() * camera_zoom() / maxf(0.6, 1.0 - dive_focus.z * 0.16)


func camera_center() -> Vector2:
	var area := framing()
	var center := area.get_center() + pan * sculpture_scale() - project_focus() * dive
	if lens != null:
		center.x += minf(area.size.x * 0.26, area.size.y * 0.28) * maxf(lens.reading * 0.68, lens.editing)
		center.y -= area.size.y * 0.16 * lens.editing
	return center


func projection_amount() -> float:
	return lerpf(float(previous_view != null), float(view != null), smoothstep(0.0, 1.0, morph))


func camera_zoom() -> float:
	var push := 0.035 * sin(elapsed * 0.68)
	var pull := 0.09 * sin(PI * morph)
	var quiet := maxf(lens.reading * 0.31, lens.editing * 0.63) if lens != null else 0.0
	var framing_zoom := lerpf(previous_view.zoom() if previous_view != null else 1.0,
			view.zoom() if view != null else 1.0, smoothstep(0.0, 1.0, morph))
	push *= 1.0 - 0.82 * projection_amount()
	return framing_zoom * (1.0 + push - pull + 3.25 * dive * dive) * (1.0 - parallel * 0.58) * (1.0 - quiet)


func form_amount(form: Form) -> float:
	return lerpf(1.0 if source_form == form else 0.0, 1.0 if target_form == form else 0.0, smoothstep(0.1, 0.91, morph))


## Read local coordinates without accepting input or changing chat focus.
func update_pointer(delta: float, focused: bool) -> void:
	if not is_inside_tree() or not has_drawing_space():
		return
	var local := get_local_mouse_position()
	var inside := focused and (lens == null or lens.mode == Lens.Mode.IMMERSIVE) and framing().has_point(local)
	var target := (local - camera_center()) * Vector2(1.0, -1.0) / (sculpture_scale() * camera_zoom())
	var response := 1.0 - exp(-delta * 9.0)
	if inside:
		var velocity := ((target - pointer) / maxf(0.001, delta)).limit_length(1.0)
		pointer_speed = pointer_speed.lerp(velocity, response)
		pointer = target
	else:
		pointer_speed = pointer_speed.lerp(Vector2.ZERO, response)
	pointer_strength = lerpf(pointer_strength, 1.0 if inside else 0.0, response)
	pass


func on_resized() -> void:
	if quality.fit(size):
		apply_quality()
	if lens != null:
		lens.invalidate()
	update_shader_field()
	paint_stage().queue_redraw()
	pass


func on_visual_theme_changed() -> void:
	shader_palette_dirty = true
	update_shader_field()
	paint_stage().queue_redraw()
	pass


func has_drawing_space() -> bool:
	var extent := framing().size
	return extent.x >= 160.0 and extent.y >= 120.0


## All layers share the area above the input, including the original
## sculptures and orbiting tools during the handover to a performance.
func framing() -> Rect2:
	if lens != null:
		if lens.ledges.input.has_area():
			return lens.ledges.safe
		if lens.frame.has_area():
			return lens.frame
	return Rect2(Vector2.ZERO, size)


func sculpture_scale() -> float:
	var extent := framing().size
	return minf(extent.x * 0.36, extent.y * 0.385)


## Keep the knot face-on enough to read its crossings. The globe and neural
## mesh have real depth and can turn all the way around their polar axes.
func form_rotation(form: Form) -> Basis:
	if form == target_form and view != null:
		return view.rotation()
	if form == source_form and previous_view != null:
		return previous_view.rotation()
	match form:
		Form.CORE:
			return Basis(Vector3.BACK, elapsed * 0.13) * Basis(Vector3.UP, sin(elapsed * 0.39) * 0.48)
		Form.DNA:
			return Basis(Vector3.BACK, 0.34 + sin(elapsed * 0.32) * 0.12) * Basis(Vector3.RIGHT, elapsed * 0.62)
		Form.MOBIUS:
			return Basis(Vector3.BACK, 0.38 + elapsed * 0.15) * Basis(Vector3.RIGHT, 0.72 + 0.35 * sin(elapsed * 0.42))
		Form.GALAXY:
			return Basis(Vector3.BACK, 0.47) * Basis(Vector3.RIGHT, 0.71 + 0.24 * sin(elapsed * 0.37))
		Form.BLACK_HOLE:
			return Basis(Vector3.BACK, 0.22 + 0.08 * sin(elapsed * 0.4))
		Form.BRAIN:
			return Basis(Vector3.UP, 0.13 * sin(elapsed * 0.53)) * Basis(Vector3.RIGHT, 0.22 * sin(elapsed * 0.29))
		Form.LORENZ, Form.BUTTERFLY, Form.FLOWER:
			return Basis(Vector3.UP, 0.36 * sin(elapsed * 0.53)) * Basis(Vector3.RIGHT, 0.18 * sin(elapsed * 0.29))
		Form.TESSERACT:
			return Basis(Vector3.UP, elapsed * 0.22) * Basis(Vector3.RIGHT, 0.28)
		Form.GLOBE:
			return Basis(Vector3.BACK, 0.24) * Basis(Vector3.RIGHT, 0.19) * Basis(Vector3.UP, 0.30 - elapsed * 0.28)
		Form.NEURAL:
			return Basis(Vector3.BACK, 0.36) * Basis(Vector3.RIGHT, 0.31) * Basis(Vector3.UP, elapsed * 0.24)
		Form.KOI:
			return Basis(Vector3.RIGHT, 0.24) * Basis(Vector3.BACK, -elapsed * 0.42)
		Form.BINARY:
			return Basis(Vector3.BACK, elapsed * 0.22 - 0.55) * Basis(Vector3.RIGHT, 0.57)
		Form.KLEIN:
			return Basis(Vector3.UP, sin(elapsed * 0.53) * 0.68) * Basis(Vector3.RIGHT, 0.18 + sin(elapsed * 0.4) * 0.14)
		Form.CITY:
			return Basis(Vector3.RIGHT, 0.36) * Basis(Vector3.UP, 0.43 + 0.24 * sin(elapsed * 0.35))
		Form.DUNES:
			return Basis(Vector3.RIGHT, 0.52 + 0.15 * sin(elapsed * 0.45))
		Form.CRYSTAL, Form.TREE:
			return Basis(Vector3.RIGHT, 0.12) * Basis(Vector3.UP, 0.39 * sin(elapsed * 0.63))
		Form.PHOENIX, Form.GEAR:
			return Basis(Vector3.UP, 0.19 * sin(elapsed * 0.72))
		Form.RADAR:
			return Basis(Vector3.RIGHT, 0.45 + 0.14 * sin(elapsed * 0.7))
		Form.TERMINAL:
			return Basis(Vector3.RIGHT, 0.22) * Basis(Vector3.UP, 0.47 + 0.23 * sin(elapsed * 0.69))
		Form.MEMORY:
			return Basis(Vector3.RIGHT, 0.41 + 0.08 * sin(elapsed * 0.83))
		Form.HOURGLASS:
			return Basis(Vector3.RIGHT, 0.17) * Basis(Vector3.UP, elapsed * 0.28)
		Form.DOCUMENT:
			return Basis(Vector3.UP, 0.26 + 0.13 * sin(elapsed * 0.77)) * Basis(Vector3.RIGHT, 0.092)
		Form.IMAGE:
			return Basis(Vector3.UP, 0.25 * sin(elapsed * 0.91)) * Basis(Vector3.RIGHT, 0.09 * cos(elapsed * 0.7))
	return Basis.IDENTITY


func _draw() -> void:
	if lens == null:
		on_stage_draw()
	pass


func on_stage_draw() -> void:
	if has_drawing_space():
		draw_shockwaves(camera_center(), sculpture_scale() * camera_zoom())
	pass


func change_form(form: Form, force: bool = false) -> void:
	if form == target_form and not force:
		return
	set_targets(target_form, form)
	pass


## Coalesces rapid event changes. Normal requests wait for the current morph to finish;
## priority requests replace the pending target but still preserve the active trajectory.
func request_form(form: Form, priority: bool = false) -> void:
	# A newer operation supersedes a scheduled return from an earlier tool.
	if form != Form.CORE:
		core_return_timer = -1.0
	if form == target_form and pending_form < 0:
		leaving_parallel = false
		return
	if priority or pending_form < 0 or form != Form.CORE:
		pending_form = form
	try_start_pending_form()
	pass


func next_idle_form() -> Form:
	return director.choose(target_form, IDLE_FORMS, CONTINUATIONS.get(target_form, []), RARE, PROJECTIONS) as Form


func try_start_pending_form() -> void:
	if pending_form < 0 or morph < 1.0:
		return
	if pending_form == target_form:
		leaving_parallel = false
		pending_form = -1
		return
	if not ending and form_hold < MORPH_SECONDS + FORM_SETTLE_SECONDS:
		return
	var next_form := pending_form as Form
	pending_form = -1
	change_form(next_form)
	pass


## Carry each particle’s previous assignment into the next flight.
func set_targets(from: Form, to: Form) -> void:
	# Retain the actual exit orientation, even when a tool interrupts a turn.
	previous_view = view if from == target_form else null
	view = Viewfinder.new(PROJECTIONS[to]) if PROJECTIONS.has(to) else null
	morph = 0.0
	form_hold = 0.0
	source_form = from
	target_form = to
	var pace := 1.18 if to in [Form.BRAIN, Form.GALAXY, Form.NEURAL] else 1.0
	if to in [Form.GAI, Form.WORDMARK]:
		pace = 0.73
	director.begin(to, pace)
	if view != null:
		director.duration = MORPH_SECONDS + view.duration()
	if to in [Form.BRAIN, Form.NEURAL]:
		director.duration = maxf(7.4, director.duration)
	flight = flight_for(from, to)
	leaving_parallel = false
	revision += 1
	var ticket := revision
	var middle := flow_time + MORPH_SECONDS * 0.5
	var a: PackedFloat32Array = positions.get(from, PackedFloat32Array())
	var b: PackedFloat32Array = positions.get(to, PackedFloat32Array())
	var job := compile_route.bind(from, to, a, b, form_rotation(from), form_rotation(to), middle, order.duplicate())
	var route: Array
	preparing = dynamics != null and is_processing() and is_inside_tree()
	if preparing:
		# VisualControl may replace the initial idle flight on the same frame.
		if not visible:
			await get_tree().process_frame
			if ticket != revision or not is_inside_tree() or is_queued_for_deletion():
				return
		route = await ExecutorHelper.async_execute_pooled(job)
		# A new run may supersede an in-flight match during the exit animation.
		if ticket != revision or not is_inside_tree() or is_queued_for_deletion():
			return
	else:
		route = job.call()
	preparing = false
	cache_geometry(from, route[0])
	cache_geometry(to, route[1])
	particle_material.set_shader_parameter("flight_id", flight)
	particle_material.set_shader_parameter("source_motion", MOTIONS.get(from, Motion.STILL))
	particle_material.set_shader_parameter("target_motion", MOTIONS.get(to, Motion.STILL))
	shader_palette_dirty = true
	particle_material.set_shader_parameter("source_points", targets_by_form[from])
	particle_material.set_shader_parameter("target_points", targets_by_form[to])
	bind_transport(route[2])
	update_shader_field()
	pass


## This task owns only local values and immutable packed arrays. Texture
## creation, cache eviction and shader updates stay on the main thread.
static func compile_route(from: Form, to: Form, a: PackedFloat32Array, b: PackedFloat32Array, start: Basis, end: Basis, middle: float, previous: PackedInt32Array) -> Array:
	if a.is_empty():
		a = pack_form(from)
	if b.is_empty():
		b = a if from == to else pack_form(to)
	var src := Transport.project(a, start, middle, path_period(from), PARTICLE_COUNT)
	var dst := Transport.project(b, end, middle, path_period(to), PARTICLE_COUNT)
	var ribbon := PackedInt32Array()
	if from != to and RIBBONS.has(from) and RIBBONS.has(to):
		ribbon = Transport.match_ribbons(src, dst, path_period(from), path_period(to), middle)
	return [a, b, Transport.match_points(src, dst, previous, ribbon)]


static func pack_form(form: Form) -> PackedFloat32Array:
	if PROJECTIONS.has(form):
		return Illusion.build(PROJECTIONS[form], PARTICLE_COUNT)
	return Transport.pack_points(build_form(form), PARTICLE_COUNT)


func flight_for(from: Form, to: Form) -> Flight:
	if to == Form.DUST:
		return Flight.ASH
	if to == Form.COMPLETE:
		return Flight.SUPERNOVA if long_run else Flight.GATHER
	if to == Form.ERROR:
		return Flight.FRACTURE
	if active_tools.size() > 1:
		return Flight.SPLIT
	if leaving_parallel:
		return Flight.MERGE
	if from == Form.DUST or to in [Form.GALAXY, Form.MOBIUS, Form.FLOWER, Form.KOI, Form.BINARY]:
		return Flight.TWISTER
	if to in [Form.BRAIN, Form.NEURAL, Form.BLACK_HOLE]:
		return Flight.COLLAPSE
	if to in [Form.GLOBE, Form.TESSERACT, Form.LORENZ, Form.PHOENIX, Form.KLEIN]:
		return Flight.WARP
	if to in [Form.IMAGE, Form.DOCUMENT, Form.SEARCH, Form.RADAR, Form.CITY, Form.CRYSTAL]:
		return Flight.SCAN
	if to in [Form.TERMINAL, Form.DNA, Form.GAI, Form.WORDMARK, Form.DUNES, Form.TREE]:
		return Flight.WAVE
	return Flight.GATHER


static func path_period(form: Form) -> int:
	match form:
		Form.CORE:
			return STRAND_LENGTH
		Form.MOBIUS:
			return 300
		Form.LORENZ:
			return PARTICLE_COUNT
	return 0


func bind_transport(routing: PackedFloat32Array) -> void:
	for i in range(PARTICLE_COUNT):
		order[i] = int(routing[4 * i + 1])
	var image := Transport.image(routing)
	if order_texture == null:
		order_texture = ImageTexture.create_from_image(image)
		particle_material.set_shader_parameter("correspondence", order_texture)
	else:
		order_texture.update(image)
	if dynamics != null:
		dynamics.bind_path(particle_material)
	pass


func target_texture(form: Form) -> ImageTexture:
	var data: PackedFloat32Array = positions.get(form, PackedFloat32Array())
	if data.is_empty():
		data = Transport.pack_points(forms[form], PARTICLE_COUNT) if forms.has(form) and not PROJECTIONS.has(form) else pack_form(form)
	cache_geometry(form, data)
	return targets_by_form[form]


## The source and target are pinned until the material has both endpoints.
func cache_geometry(form: Form, data: PackedFloat32Array) -> void:
	cache_order.erase(form)
	cache_order.append(form)
	if positions.has(form):
		return
	positions[form] = data
	targets_by_form[form] = ImageTexture.create_from_image(Transport.image(data, PARTICLE_COUNT))
	if cache_order.size() > CACHE_CAPACITY:
		for victim in cache_order:
			if victim != source_form and victim != target_form and not active_tools.values().has(victim):
				positions.erase(victim)
				targets_by_form.erase(victim)
				cache_order.erase(victim)
				break
	pass


## Built-in tool names decide the sculpture first. Substring matching alone misfiled tools
## (`memory_read` matched "read" and became DOCUMENT, `browser_open` matched "browser" and became a
## magnifier); only the git workflow stays keyword-based because it arrives through bash, and any
## remaining name — MCP servers, future registries — falls back to GEAR.
func tool_dye(tool_name: String, form: Form) -> Score.Tapestry.Dye:
	if tool_name in [WriteTool.NAME, EditTool.NAME, DeleteTool.NAME, MemoryToolRegistry.MemoryWriteTool.NAME]:
		return Score.Dye.WRITE
	if form in [Form.IMAGE, Form.DOCUMENT, Form.MEMORY]:
		return Score.Dye.READ
	if form in [Form.SEARCH, Form.RADAR]:
		return Score.Dye.SEARCH
	return Score.Dye.TOOL


func form_for_tool(tool_name: String) -> Form:
	match tool_name:
		ReadImageTool.NAME:
			return Form.IMAGE
		ReadTool.NAME, WriteTool.NAME, EditTool.NAME, DeleteTool.NAME:
			return Form.DOCUMENT
		GlobTool.NAME, GrepTool.NAME, ListDirTool.NAME:
			return Form.RADAR
		BashTool.NAME:
			return Form.TERMINAL
		BashProcessTool.NAME:
			return Form.HOURGLASS
		WebSearchTool.NAME, WebFetchTool.NAME, BrowserOpenTool.NAME, BrowserObserveTool.NAME, BrowserActTool.NAME:
			return Form.SEARCH
		MemoryToolRegistry.MemoryReadTool.NAME, MemoryToolRegistry.MemoryWriteTool.NAME:
			return Form.MEMORY
	var normalized := tool_name.to_lower()
	if "git" in normalized or "branch" in normalized or "commit" in normalized:
		return Form.BRANCH
	return Form.GEAR


## Geometry tests can enumerate every form. At runtime target_texture
## only builds requested shapes and retains just their packed GPU images.
func build_forms() -> void:
	for id: int in Form.values():
		forms[id] = build_form(id as Form)
	pass


static func build_form(form: Form) -> Array:
	if PROJECTIONS.has(form):
		var samples := pack_form(form)
		var points: Array = []
		for i in range(0, PARTICLE_COUNT * 4, 4):
			points.append(Symbols.point(Vector3(samples[i], samples[i + 1], samples[i + 2]), samples[i + 3]))
		return points
	match form:
		Form.DUST:
			return build_dust()
		Form.CORE:
			return build_core()
		Form.DNA:
			return build_helix()
		Form.NEURAL:
			return build_neural()
		Form.SEARCH:
			return Symbols.build_search()
		Form.DOCUMENT:
			return Symbols.build_document()
		Form.TERMINAL:
			return Symbols.build_terminal()
		Form.BRANCH:
			return Symbols.build_branch()
		Form.COMPLETE:
			return Symbols.build_complete()
		Form.ERROR:
			return Symbols.build_error()
		Form.GEAR:
			return Symbols.build_gear()
		Form.RADAR:
			return Symbols.build_radar()
		Form.IMAGE:
			return Symbols.build_image()
		Form.HOURGLASS:
			return Symbols.build_hourglass()
		Form.MEMORY:
			return Symbols.build_memory()
		Form.GLOBE:
			return build_globe()
		Form.GAI:
			return build_gai()
		Form.WORDMARK:
			return build_wordmark()
		Form.GALAXY:
			return Shapes.galaxy()
		Form.MOBIUS:
			return Shapes.mobius()
		Form.BRAIN:
			return Shapes.brain()
		Form.BUTTERFLY:
			return Shapes.butterfly()
		Form.LORENZ:
			return Shapes.lorenz()
		Form.BLACK_HOLE:
			return Shapes.black_hole()
		Form.TESSERACT:
			return Shapes.tesseract()
		Form.FLOWER:
			return Shapes.flower()
		Form.TREE:
			return Life.tree()
		Form.PHOENIX:
			return Life.phoenix()
		Form.BINARY:
			return Cosmos.binary()
		Form.CITY:
			return Cosmos.city()
		Form.KLEIN:
			return Cosmos.klein()
		Form.KOI:
			return Life.koi()
		Form.DUNES:
			return Cosmos.dunes()
		Form.CRYSTAL:
			return Cosmos.crystal()
	return []


## One instanced quad per particle. Its center and motion blur are computed
## in the vertex shader, so there is no per-frame upload of the cloud.
func make_batch(count: int) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.mesh = QuadMesh.new()
	batch.instance_count = count
	# All instances use identity transforms. Upload once in row-major order.
	var buffer := PackedFloat32Array()
	buffer.resize(count * 8)
	for index in range(count):
		buffer[index * 8] = 1.0
		buffer[index * 8 + 5] = 1.0
	batch.buffer = buffer
	return batch


func build_particles() -> void:
	cloud = MultiMeshInstance2D.new()
	cloud.multimesh = make_batch(PARTICLE_COUNT * Quality.LAYERS.back())
	particle_material = ShaderMaterial.new()
	particle_material.shader = PARTICLE_SHADER
	particle_material.set_shader_parameter("strand_length", STRAND_LENGTH)
	particle_material.set_shader_parameter("point_count", PARTICLE_COUNT)
	cloud.material = particle_material
	if field != null and DisplayServer.get_name() != "headless":
		dynamics = Dynamics.new()
		dynamics.mount(paint_stage(), PARTICLE_COUNT, make_batch((PARTICLE_COUNT >> 2) * Dynamics.SEGMENTS))
		glow = Glow.new()
		glow.mount(paint_stage(), particle_material, make_batch(PARTICLE_COUNT))
	paint_stage().add_child(cloud)
	if lens != null:
		score.reel.stage.mount(paint_stage(), make_batch(Score.Reel.Stage.COUNTS.back()), make_batch(4000))
		lens.ledges.mount(paint_stage(), make_batch(Lens.Ledges.COUNT))
	quality.fit(size)
	apply_quality()
	set_targets(Form.DUST, Form.CORE)
	pass


func set_quality(tier: Quality.Tier) -> void:
	quality.fit(size)
	quality.select(tier)
	apply_quality()
	update_shader_field()
	pass


func apply_quality() -> void:
	if cloud == null:
		return
	var layers: int = Quality.LAYERS[quality.tier]
	cloud.multimesh.visible_instance_count = layers * PARTICLE_COUNT
	particle_material.set_shader_parameter("layer_count", float(layers))
	pass


static func build_dust() -> Array:
	var points: Array = []
	var random := RandomNumberGenerator.new()
	random.seed = 0xD057A11
	for index in range(PARTICLE_COUNT):
		var radius := sqrt(random.randf())
		var angle := radius * 6.0 + float(index % 3) * TAU / 3.0 + random.randfn(0.0, 0.28)
		var pos := Vector3(1.28 * cos(angle), 0.88 * sin(angle), random.randf_range(-0.5, 0.5))
		points.append(Symbols.point(pos * radius, 0.58))
	return points


## A trefoil with twelve filaments winding around its centerline.
static func build_core() -> Array:
	var points: Array = []
	for strand in range(PARTICLE_COUNT / STRAND_LENGTH):
		for index in range(STRAND_LENGTH):
			var t := TAU * (float(index) + float(strand) * 0.381966) / float(STRAND_LENGTH)
			var path := Vector3(sin(t) + 2.0 * sin(2.0 * t), cos(t) - 2.0 * cos(2.0 * t), -1.48 * sin(3.0 * t))
			var normal := Vector3(sin(t) - 4.0 * sin(2.0 * t), cos(t) + 4.0 * cos(2.0 * t), 0.0).normalized()
			var twist := t * 5.0 + float(strand) * TAU / 12.0
			var offset := normal * cos(twist) + Vector3.BACK * sin(twist)
			points.append(Symbols.point(path * 0.314 + offset * 0.104, 1.28 if strand % 3 == 0 else 0.88))
	return points


static func build_helix() -> Array:
	var points: Array = []
	for index in range(360):
		var u := float(index) / 359.0
		for strand in range(6):
			var angle := u * TAU * 2.12 + float(strand % 2) * PI
			var radius := 0.277 + 0.033 * floorf(float(strand) * 0.5)
			points.append(Symbols.point(Vector3((u - 0.5) * 2.22, cos(angle) * radius, sin(angle) * radius), 1.16))
	for rung in range(28):
		var u := (float(rung) + 0.5) / 28.0
		var angle := u * TAU * 2.12
		var a := Vector3((u - 0.5) * 2.22, cos(angle) * 0.31, sin(angle) * 0.31)
		Symbols.append_line(points, a, Vector3(a.x, -a.y, -a.z), 30, 0.72)
	return points


## Connect neighbors on a Fibonacci sphere, with small luminous synapses.
static func build_neural() -> Array:
	var points: Array = []
	var nodes: Array[Vector3] = []
	for index in range(42):
		var y := 1.0 - (float(index) + 0.5) / 21.0
		var radius := sqrt(1.0 - y * y)
		var angle := float(index) * 2.399963
		var node := Vector3(radius * cos(angle), y, radius * sin(angle)) * (0.76 + 0.1 * sin(angle * 3.0))
		for other in nodes:
			if node.distance_to(other) < 0.52:
				Symbols.append_line(points, node, other, 22, 0.77)
		if index % 5 == 0:
			Symbols.append_line(points, Vector3.ZERO, node, 28, 0.69)
		nodes.append(node)
		Symbols.append_ellipse(points, node, 0.027, 0.027, 16, 1.52)
	for ring in range(3):
		Symbols.append_ellipse(points, Vector3.ZERO, 0.067 + 0.014 * ring, 0.067 + 0.014 * ring, 36, 1.32)
	return points


static func build_globe() -> Array:
	return Planet.globe()


## Brand mark: the gear badge with its teeth across the top, the pixel "AI" lettering, the pill
## separator, and the circuit traces. Letters carry the hot weight so the mark reads as a logo
## before the badge outline resolves.
static func build_gai() -> Array:
	var points: Array = []
	var contour_samples := 200
	for index in range(contour_samples):
		var angle := TAU * float(index) / float(contour_samples)
		var next_angle := TAU * float(index + 1) / float(contour_samples)
		var from := Vector3(cos(angle), sin(angle), 0.0) * gai_outline_radius(angle)
		var to := Vector3(cos(next_angle), sin(next_angle), 0.0) * gai_outline_radius(next_angle)
		Symbols.append_line(points, from, to, 7, 1.0)
	append_gai_letters(points)
	Symbols.append_line(points, Vector3(0.18, -0.13, 0.0), Vector3(0.18, 0.13, 0.0), 80, 0.95)
	Symbols.append_ellipse(points, Vector3(0.18, 0.13, 0.0), 0.035, 0.035, 26, 0.95)
	Symbols.append_ellipse(points, Vector3(0.18, -0.13, 0.0), 0.035, 0.035, 26, 0.95)
	var trace: Array[Vector3] = [Vector3(-0.72, -0.42, 0.0), Vector3(-0.38, -0.42, 0.0), Vector3(-0.28, -0.54, 0.0), Vector3(0.08, -0.54, 0.0), Vector3(0.18, -0.42, 0.0), Vector3(0.64, -0.42, 0.0)]
	for index in range(trace.size() - 1):
		Symbols.append_line(points, trace[index], trace[index + 1], 65, 0.9)
	# The two vents cut through the right edge, exactly like the logo's side traces.
	Symbols.append_line(points, Vector3(0.74, -0.06, 0.0), Vector3(0.98, -0.06, 0.0), 50, 0.9)
	Symbols.append_line(points, Vector3(0.74, -0.24, 0.0), Vector3(0.98, -0.24, 0.0), 50, 0.9)
	return points


## Three nested paths give the opening wordmark a fine engraved edge.
static func build_wordmark() -> Array:
	var points: Array = []
	for layer in range(-1, 2):
		var d := float(layer) * 0.027
		var weight := 1.32 if layer == 0 else 0.84
		var r := 0.39 + d
		Symbols.append_arc(points, Vector3(-0.74, 0.0, 0.0), r, r, PI * 0.20, TAU, 343, weight)
		Symbols.append_line(points, Vector3(-0.74 + r, 0.0, 0.0), Vector3(-0.70, 0.0, 0.0), 57, weight)
		var top := Vector3(0.17, 0.39 + d, 0.0)
		Symbols.append_line(points, Vector3(-0.19 - d, -0.39, 0.0), top, 142, weight)
		Symbols.append_line(points, top, Vector3(0.53 + d, -0.39, 0.0), 142, weight)
		Symbols.append_line(points, Vector3(-0.05, -0.10 + d, 0.0), Vector3(0.39, -0.10 + d, 0.0), 72, weight)
		Symbols.append_line(points, Vector3(0.92 + d, -0.39, 0.0), Vector3(0.92 + d, 0.39, 0.0), 118, weight)
		for y: float in [-0.39, 0.39]:
			Symbols.append_line(points, Vector3(0.683, y + d, 0.0), Vector3(1.157, y + d, 0.0), 63, weight)
	return points


## Badge silhouette: cog teeth over the upper half, plain round edge underneath. Teeth are flat
## plateaus with a short taper so the five bumps stay separate at particle resolution.
static func gai_outline_radius(angle: float) -> float:
	var radius := 0.86
	for tooth_degrees: float in GAI_TEETH_DEGREES:
		var delta := absf(wrapf(angle - deg_to_rad(tooth_degrees), -PI, PI))
		if delta > 0.34:
			continue
		if delta <= 0.19:
			radius = maxf(radius, 1.0)
		else:
			radius = maxf(radius, lerpf(1.0, 0.86, (delta - 0.19) / 0.15))
	return radius


## Pixel "AI" of the logo. Weight above 1.25 routes the cells through the hot color in
## the particle shader, so the lettering glows against the badge outline.
static func append_gai_letters(points: Array) -> void:
	var glyphs: Array[Dictionary] = [
		{"left": -0.62, "rows": ["01110", "10001", "11111", "10001", "10001"]},
		{"left": 0.26, "rows": ["111", "010", "010", "010", "111"]},
	]
	append_pixel_glyphs(points, glyphs, 0.13, 0.02)
	pass


## Fill each lit badge cell with a low-discrepancy point pattern.
static func append_pixel_glyphs(points: Array, glyphs: Array[Dictionary], cell: float, center_y: float) -> void:
	for glyph: Dictionary in glyphs:
		var rows: Array = glyph["rows"]
		var left: float = glyph["left"]
		var top := center_y + float(rows.size()) * cell * 0.5
		for row_index in range(rows.size()):
			var row: String = rows[row_index]
			for column in range(row.length()):
				if row[column] != "1":
					continue
				for i in range(48):
					var x := float(column) + (float(i) + 0.5) / 48.0
					var y := float(row_index) + fmod(float(i) * 0.618034, 1.0)
					points.append(Symbols.point(Vector3(left + x * cell, top - y * cell, 0.0), 1.45))
	pass


func apply_palette(form: Form, prefix: String) -> void:
	var accent := ThemeColor.accent_theme_color()
	var spectrum: Palette.Spectrum = SPECTRA.get(form, Palette.Spectrum.AURORA)
	var semantic := form in [Form.ERROR, Form.COMPLETE, Form.HOURGLASS]
	var state := form_color(form)
	var stops := ["_shadow", "_mid", "_highlight"]
	for index in range(stops.size()):
		var pigment := Palette.swatch(spectrum, index, accent)
		if semantic:
			pigment = VisualColor.shift_hsv(state, float(1 - index) * 0.034, 0.65 if index == 2 else 1.0)
		particle_material.set_shader_parameter(prefix + stops[index], pigment)
	pass


func form_color(form: Form) -> Color:
	if form == Form.ERROR:
		return VisualColor.appearance_color(Colors.error)
	if form == Form.COMPLETE:
		return VisualColor.appearance_color(Colors.success)
	if form == Form.HOURGLASS:
		return VisualColor.appearance_color(Colors.warning)
	if form == Form.MEMORY:
		return VisualColor.appearance_color(Colors.secondary_text)
	if form in [Form.GAI, Form.WORDMARK]:
		return VisualColor.appearance_color(ThemeColor.accent_theme_color())
	if form == Form.GEAR:
		return VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.16)
	if form in [Form.SEARCH, Form.TERMINAL, Form.RADAR]:
		return VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.09)
	return VisualColor.appearance_color(ThemeColor.accent_theme_color(), 0.04)


func burst(strength: float) -> void:
	if not shockwaves.is_empty() and float(shockwaves.back()["age"]) < 0.24:
		shockwaves.back()["strength"] = maxf(float(shockwaves.back()["strength"]), strength)
	else:
		if shockwaves.size() >= MAX_SHOCKWAVES:
			shockwaves.pop_front()
		shockwaves.append({"age": 0.0, "strength": strength})
	shader_flash_target = maxf(shader_flash_target, strength)
	pass


func draw_shockwaves(center: Vector2, base_scale: float) -> void:
	for wave: Dictionary in shockwaves:
		var progress := float(wave["age"]) / MORPH_SECONDS
		var strength := float(wave["strength"])
		var color := form_color(target_form)
		var radius := base_scale * (0.15 + 1.15 * (1.0 - pow(1.0 - progress, 2.0)))
		var alpha := (1.0 - progress) * strength * (0.032 if lens != null and lens.has_content else 0.16)
		for index in range(3):
			var angle := TAU * float(index) / 3.0 + progress * 0.65
			paint_stage().draw_arc(center, radius, angle, angle + 1.6, 64, VisualColor.stroke(color, alpha), 1.0, true)
	pass
