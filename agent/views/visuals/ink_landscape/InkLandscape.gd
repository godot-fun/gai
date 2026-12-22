class_name InkLandscape
extends VisualEffect

## A handscroll on the desktop. The three ink plates share a single pass with
## the water and sky. Figures are drawn separately with the same text mask.
const FishingBoat := preload("FishingBoat.gd")
const Detail := preload("Detail.gd")
const Travellers := preload("Travellers.gd")
const Caravan := preload("Caravan.gd")
const Foliage := preload("Foliage.gd")
const Pond := preload("Pond.gd")
const BirdLife := preload("BirdLife.gd")
const Hearth := preload("Hearth.gd")
const Flights := preload("Flights.gd")
const RiverLife := preload("RiverLife.gd")
const Kun := preload("Kun.gd")
const WhiteDeer := preload("WhiteDeer.gd")
const Phenology := preload("Phenology.gd")
const Riverside := preload("Riverside.gd")
const SeasonAir := preload("SeasonAir.gd")
const InkPage := preload("InkPage.gd")
const BRUSH := preload("Brush.gdshader")
const PASSAGE_SECONDS := 3.4
const MAX_BIRDS := 7
const BIRD_ENTRY_SPEED := 0.135
const BIRD_DEPARTURE_SPEED := 0.18
const OPEN_SECONDS := 3.8
const CLOSE_SECONDS := 4.6
const RIPPLE_SECONDS := 3.2

enum BirdPhase { ENTERING, ACTIVE, FINISHING, DEPARTING }
enum BirdResult { ACTIVE, SUCCESS, ERROR }


class BirdState extends RefCounted:
	var id: String
	var session_id: int
	var phase: BirdPhase = BirdPhase.ENTERING
	var result: BirdResult = BirdResult.ACTIVE
	var growth: float = 0.0
	var wing: float
	var flap_rate: float
	var entry: float = 0.0
	var orbit := 0.0
	var departure: float = 0.0
	var finish_phase: float = -1.0
	var serial: int
	var bird_seed: float
	var target: Vector2
	var spawn: Vector2
	var control: Vector2
	var entry_points: PackedVector2Array
	var entry_lengths: PackedFloat32Array
	var entry_length: float
	var departure_tangent: Vector2


static var next_season := InkPage.SPRING

var scroll := InkPage.new()
var departing: InkPage
var wash: ShaderMaterial:
	get:
		return scroll.wash

var start_season := -1
var day_length := 0.0
var almanac := InkPage.Almanac.new()
var auto_turn := true
var echo_route := false
var forced_vision := InkPage.Vision.NONE
var allow_visions := true
var long_scroll := false
var voyage_at := 0
var last_vision := -180.0
var leaf_count := 0
var vision_seed := fposmod(Time.get_unix_time_from_system() * 0.0173, 1.0)
var passage_seconds := PASSAGE_SECONDS
var requested_season := -1
var loading_page := false
var passage := 1.0
var boat: FishingBoat
var air: SeasonAir
var details: Array[Detail] = []
var brush := ShaderMaterial.new()
var birds: Array[BirdState] = []
var bird_serial := 0
var elapsed := 0.0
var spread := 0.0
var wind := 0.0
var variant := 0.0
var current := 0.0
var reasoning_ink := 0.0
var reply_ink := 0.0
var turn_serial := 0
var drop := Vector3(0, 0, 1)
var fresh := Vector3.ZERO
var wet := Vector3.ZERO
var exit_alpha := 1.0
var completing := false
var signed_scroll := false
var run_serial := 0


func _init() -> void:
	add_child(scroll)
	pass


func _ready() -> void:
	super._ready()
	clip_contents = true
	brush.shader = BRUSH
	material = brush
	scroll.visible = false
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boat = FishingBoat.new()
	add_child(boat)
	details.assign([
		BirdLife.new(), Pond.new(), Foliage.new(), Caravan.new(), Hearth.new(), Flights.new(),
		RiverLife.new(), Kun.new(), WhiteDeer.new(), Phenology.new(), Riverside.new(), Travellers.new(),
	])
	for detail: Detail in details:
		add_child(detail)
	air = SeasonAir.new()
	add_child(air)
	on_theme_changed()
	on_resized()
	if start_season < 0:
		start_season = next_season
		next_season = (next_season + 1) % InkPage.PLATES.size()
	open_season(start_season)
	pass


## Load one set at a time. If the preview changes its selection while the
## loader is busy, only the last choice reaches the screen.
func open_season(index: int, panorama: bool = false) -> void:
	if index < 0 or index >= InkPage.PLATES.size():
		return
	requested_season = index
	if loading_page or departing != null or (scroll.visible and scroll.season == index and not panorama):
		return
	loading_page = true
	var voyage := index == InkPage.JADE and (long_scroll or panorama)
	var vision := InkPage.Vision.NONE if voyage else choose_vision(index)
	var plates := await InkPage.load_plates(index, vision, almanac.term, voyage)
	loading_page = false
	if not is_inside_tree():
		return
	if requested_season != index:
		open_season(requested_season)
		return
	if plates.is_empty() or (completing and scroll.visible):
		requested_season = scroll.season
		return
	if scroll.visible:
		departing = scroll
		departing.wash.set_shader_parameter("outgoing", true)
		departing.wash.set_shader_parameter("passage", 0.0)
		scroll = InkPage.new()
		add_child(scroll)
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		passage = 0.0
		wash.set_shader_parameter("impression", 0.0)
	if vision != InkPage.Vision.NONE:
		last_vision = elapsed
	leaf_count += 1
	scroll.vision = vision
	scroll.almanac = almanac
	scroll.variant = variant
	scroll.day_length = InkPage.duration(index) if day_length <= 0.0 else day_length
	if voyage:
		voyage_at = leaf_count
		scroll.panorama = InkPage.Voyage.new()
		scroll.day_length = InkPage.Voyage.DURATION
	scroll.paint(index, plates)
	if departing != null:
		var seam := scroll.choose_seam(departing.season)
		var mode := InkPage.passage_for(departing.season, index)
		scroll.set_seam(seam, mode)
		departing.set_seam(seam, mode)
		passage_seconds = 6.8 if mode == InkPage.Passage.MIRROR else PASSAGE_SECONDS
		if mode == InkPage.Passage.MIRROR:
			departing.wash.set_shader_parameter("next_range", plates[0])
			departing.wash.set_shader_parameter("next_tree", plates[2])
			departing.wash.set_shader_parameter("next_shore", plates[1])
	paint_frame(scroll)
	align_sunset()
	set_landscape_alpha(exit_alpha)
	pass


## A rare sight occupies one interval of a suitable leaf. Long runs keep a
## quiet interval even when two consecutive subjects could carry a vision.
func choose_vision(index: int) -> InkPage.Vision:
	if forced_vision != InkPage.Vision.NONE:
		return forced_vision
	if not allow_visions or elapsed - last_vision < 178.0:
		return InkPage.Vision.NONE
	var dice := fposmod(vision_seed + 11.41 * variant + 0.381966 * leaf_count + index * 0.217, 1.0)
	if dice < 0.25 and index == InkPage.ISLE:
		return InkPage.Vision.KUN if dice < 0.139 else InkPage.Vision.DRAGON
	if dice < 0.19 and index in [InkPage.PLUM, InkPage.WINTER]:
		return InkPage.Vision.DEER
	if dice < 0.21 and ThemeColor.is_dark_theme() and index in [InkPage.JADE, InkPage.DESERT, InkPage.MOON_RIVER, InkPage.HARBOR]:
		return InkPage.Vision.STARS
	return InkPage.Vision.NONE


func next_painting(index: int) -> int:
	var route := InkPage.RHYME if echo_route else InkPage.PILGRIM
	return route[(route.find(index) + 1) % route.size()]


func advance_scroll(delta: float) -> void:
	scroll.age += delta
	if departing != null:
		departing.age += delta
		passage = minf(1.0, passage + delta / passage_seconds)
		if passage >= 1.0:
			if scroll.transition == InkPage.Passage.SUNSET:
				scroll.wash.set_shader_parameter("sun_radius", scroll.sun_radius)
			departing.queue_free()
			departing = null
			if requested_season != scroll.season and not completing:
				open_season(requested_season)
		else:
			paint_frame(departing)
	elif auto_turn and scroll.age >= scroll.day_length and not completing and not loading_page and is_inside_tree():
		if scroll.season == InkPage.JADE and scroll.panorama == null and day_length <= 0.0 and leaf_count - voyage_at >= InkPage.PLATES.size():
			open_season(InkPage.JADE, true)
		else:
			if scroll.season == InkPage.JADE:
				echo_route = not echo_route
			open_season(next_painting(scroll.season))
	paint_frame(scroll)
	align_sunset()
	pass


## The autumn painting is mirrored. Share one disc in screen coordinates
## between it and the desert, including while paused or changing palettes.
func align_sunset() -> void:
	if departing != null and scroll.transition == InkPage.Passage.SUNSET:
		var old_sun := Vector2(1.0 - departing.sun.x, departing.sun.y)
		var joint := old_sun.lerp(scroll.sun, smoothstep(0.0, 1.0, passage))
		var radius := lerpf(departing.sun_radius, scroll.sun_radius, passage)
		departing.wash.set_shader_parameter("sun", Vector2(1.0 - joint.x, joint.y))
		departing.wash.set_shader_parameter("sun_radius", radius)
		scroll.wash.set_shader_parameter("sun", joint)
		scroll.wash.set_shader_parameter("sun_radius", radius)
	pass


func paint_frame(page: InkPage) -> void:
	page.wash.set_shader_parameter("spread", spread)
	page.read_air(wind)
	page.wash.set_shader_parameter("current", current - page.stillness)
	page.wash.set_shader_parameter("wet", wet)
	page.wash.set_shader_parameter("front", Vector3.ONE - fresh)
	page.wash.set_shader_parameter("drop", drop)
	page.wash.set_shader_parameter("passage", passage)
	pass


func on_theme_changed() -> void:
	brush.set_shader_parameter("night", ThemeColor.is_dark_theme())
	brush.set_shader_parameter("paper_colour", Colors.app_background)
	scroll.palette()
	if departing != null:
		departing.palette()
		align_sunset()
	update_figures()
	queue_redraw()
	pass


func on_resized() -> void:
	scroll.fit(size)
	# A paused painting has no next process tick to realign the moon's
	# reflection or a moving bank after a window resize.
	if scroll.visible:
		paint_frame(scroll)
	if departing != null:
		departing.fit(size)
		paint_frame(departing)
		align_sunset()
	update_figures()
	queue_redraw()
	pass


func fade_in_seconds() -> float:
	return 0.42


func fade_out_seconds() -> float:
	return 0.15


func on_agent_start(session_id: int) -> void:
	run_serial += 1
	if run_serial == 1:
		variant = float(posmod((posmod(session_id, 997) - 1) * 617, 997)) / 997.0
		scroll.variant = variant
	completing = false
	signed_scroll = false
	set_impression(0.0)
	reasoning_ink = 0.35
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	completing = true
	signed_scroll = StringUtils.is_blank(error_message)
	var result := BirdResult.SUCCESS if signed_scroll else BirdResult.ERROR
	for bird: BirdState in birds:
		request_bird_departure(bird, result)
	if is_inside_tree():
		var dissolve := create_tween()
		dissolve.tween_method(finish_scroll.bind(run_serial, exit_alpha), 0.0, 1.0, CLOSE_SECONDS)
		await dissolve.finished
	pass


## A queued run may reuse the same visible control during the dissolve.
func finish_scroll(progress: float, serial: int, start_alpha: float = 1.0) -> void:
	if serial != run_serial:
		return
	if signed_scroll:
		var press := smoothstep(0.05, 0.19, progress) * smoothstep(1.28, 2.25, spread)
		set_impression(press)
	var opacity := lerpf(start_alpha, 1.0, smoothstep(0.0, 0.21, progress))
	set_landscape_alpha(opacity * (1.0 - smoothstep(0.28, 1.0, progress)))
	pass


func set_impression(value: float) -> void:
	wash.set_shader_parameter("impression", value)
	if departing != null:
		departing.wash.set_shader_parameter("impression", value)
	pass


func set_landscape_alpha(value: float) -> void:
	exit_alpha = clampf(value, 0.0, 1.0)
	wash.set_shader_parameter("drying", 1.0 - exit_alpha)
	scroll.self_modulate.a = exit_alpha
	if departing != null:
		departing.self_modulate.a = exit_alpha
		departing.wash.set_shader_parameter("drying", 1.0 - exit_alpha)
	self_modulate.a = exit_alpha
	if boat != null:
		boat.self_modulate.a = boat_opacity()
	for detail: Detail in details:
		detail.self_modulate.a = boat_opacity()
	if air != null:
		air.self_modulate.a = smoothstep(1.05, 2.32, spread) * exit_alpha
	pass


func on_turn_start(_session_id: int) -> void:
	# Deepen one wash at a time instead of stacking more and more ridges.
	fresh[turn_serial % 3] = 1.0
	turn_serial += 1
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var ink := float(chunk.length()) / 80.0
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		reasoning_ink = minf(1.0, reasoning_ink + ink)
	elif stream_kind == OpenAiClient.STREAM_KIND_CONTENT:
		reply_ink = minf(1.0, reply_ink + ink)
	pass


## A reply leaves one finite disturbance. On land the same pulse reaches
## the lantern, the bell tower, the distant gate or the sand below the wall.
func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	var x := fposmod(turn_serial * 0.618034, 1.0)
	drop = Vector3(lerpf(0.35, 0.70, x), 0.864 + 0.039 * sin(turn_serial * 1.73), 0.0)
	pass


func _process(delta: float) -> void:
	# Loading time must never consume the opening brush strokes.
	if not visible or not scroll.visible:
		return
	elapsed += delta
	spread = minf(OPEN_SECONDS, spread + delta * (1.0 + 0.32 * reasoning_ink))
	wind += delta * (1.0 + reasoning_ink * 1.3)
	current += delta * (1.0 + reply_ink * 0.68)
	reasoning_ink = move_toward(reasoning_ink, 0.0, delta * 0.46)
	reply_ink = move_toward(reply_ink, 0.0, delta * 0.55)
	wet = wet.lerp(fresh, 1.0 - exp(-delta * 3.4))
	fresh *= exp(-delta * 0.52)
	if not completing and exit_alpha < 1.0:
		set_landscape_alpha(move_toward(exit_alpha, 1.0, delta * 1.3))
	if drop.z < 1.0:
		drop.z = minf(1.0, drop.z + delta / RIPPLE_SECONDS)
	advance_scroll(delta)
	update_figures()
	advance_birds(delta)
	queue_redraw()
	pass


func boat_opacity() -> float:
	var reveal := smoothstep(0.0, 0.145, absf(scroll.passage_front(passage) - 0.5))
	return smoothstep(1.42, 2.38, spread) * exit_alpha * reveal


func update_figures() -> void:
	if boat != null:
		var page := departing if departing != null and scroll.passage_front(passage) < 0.5 else scroll
		boat.drift(size, current, boat_opacity(), page)
		for detail: Detail in details:
			detail.follow(page, boat_opacity())
	if air != null:
		air.advance(scroll, departing, passage, smoothstep(1.05, 2.32, spread) * exit_alpha)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	bird_serial += 1
	var active := 0
	var oldest: BirdState
	var retiring: BirdState
	for existing: BirdState in birds:
		if existing.result == BirdResult.ACTIVE:
			active += 1
			if oldest == null:
				oldest = existing
		elif retiring == null or existing.departure > retiring.departure:
			retiring = existing
	if active >= MAX_BIRDS:
		request_bird_departure(oldest, BirdResult.SUCCESS)
	# Keep a second flock for unfinished flights. Only recycle completed
	# tools, even when a long-running tool outlives many short ones.
	if birds.size() >= MAX_BIRDS * 2:
		birds.erase(retiring)
	var bird := BirdState.new()
	bird.id = tool_call_id
	bird.session_id = session_id
	bird.wing = float(bird_serial - 1) * 0.83
	bird.flap_rate = lerpf(0.82, 1.16, float(absi((tool_name + tool_call_id).hash()) % 1000) / 1000.0)
	bird.serial = bird_serial
	bird.bird_seed = float(absi(tool_name.hash()) % 1000) / 1000.0
	initialize_bird_path(bird)
	birds.append(bird)
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var bird := find_active_bird(tool_call_id, session_id)
	if bird != null:
		request_bird_departure(bird, BirdResult.ERROR if result.is_error else BirdResult.SUCCESS)
	pass


func on_session_detached(session_id: int) -> void:
	for bird: BirdState in birds:
		if bird.session_id == session_id:
			request_bird_departure(bird, BirdResult.SUCCESS)
	pass


func find_active_bird(tool_call_id: String, session_id: int = -1) -> BirdState:
	for bird: BirdState in birds:
		if bird.id == tool_call_id and bird.result == BirdResult.ACTIVE and (session_id == -1 or bird.session_id == session_id):
			return bird
	return null


func request_bird_departure(bird: BirdState, result: BirdResult) -> void:
	if bird.result != BirdResult.ACTIVE:
		return
	bird.result = result
	if bird.phase == BirdPhase.ACTIVE:
		bird.phase = BirdPhase.FINISHING
	pass


func initialize_bird_path(bird: BirdState) -> void:
	bird.target = bird_exit_position(bird.serial, bird.bird_seed)
	bird.spawn = bird_spawn_position(bird.target.x, bird.serial)
	bird.control = bird_entry_control(bird.spawn, bird.target, bird.serial, bird.bird_seed)
	bird.entry_points = bird_entry_path(bird.spawn, bird.control, bird.target)
	bird.entry_lengths = bird_path_lengths(bird.entry_points)
	bird.entry_length = bird.entry_lengths[-1]
	bird.departure_tangent = (bird.target - bird.control).normalized()
	pass


func advance_birds(delta: float) -> void:
	for index in range(birds.size() - 1, -1, -1):
		var bird := birds[index]
		bird.growth = move_toward(bird.growth, 1.0, delta * 3.4)
		var phase := bird.phase
		var flap_rate := bird.flap_rate
		if phase == BirdPhase.ACTIVE or phase == BirdPhase.FINISHING:
			bird.orbit += delta * 0.66 * flap_rate
		if phase == BirdPhase.ENTERING:
			bird.wing += delta * 7.0 * flap_rate
			var flight_speed := bird_flight_speed(bird.wing)
			bird.entry = minf(1.0, bird.entry + delta * BIRD_ENTRY_SPEED * flight_speed)
			if bird.entry >= 1.0:
				bird.phase = BirdPhase.ACTIVE if bird.result == BirdResult.ACTIVE else BirdPhase.FINISHING
		elif phase == BirdPhase.ACTIVE:
			bird.wing += delta * 7.0 * flap_rate
		elif phase == BirdPhase.FINISHING:
			var finish_phase := bird.finish_phase
			if finish_phase < 0.0:
				finish_phase = next_glide_phase(bird.wing)
				bird.finish_phase = finish_phase
			bird.wing = minf(finish_phase, bird.wing + delta * 7.0 * flap_rate)
			if is_equal_approx(bird.wing, finish_phase):
				bird.phase = BirdPhase.DEPARTING
		elif phase == BirdPhase.DEPARTING:
			bird.departure = minf(1.0, bird.departure + delta * BIRD_DEPARTURE_SPEED)
			if bird.departure >= 1.0:
				birds.remove_at(index)
	pass


func _draw() -> void:
	if size.x < 120.0 or size.y < 96.0:
		return
	var unit := clampf(minf(size.x / 1280.0, size.y / 780.0), 0.5, 3.4)
	var ink := Color("d1dbd6") if ThemeColor.is_dark_theme() else Color("1a2322")
	if departing != null:
		draw_wild_geese(departing, unit, ink)
	draw_wild_geese(scroll, unit, ink)
	for bird: BirdState in birds:
		draw_tool_bird(bird, unit, ink)
	draw_set_transform(Vector2.ZERO)
	pass


## The summer geese fly high. Autumn's longer skein sinks into the mist
## beneath the inscription. The winter page stays empty above the fisherman.
func draw_wild_geese(page: InkPage, unit: float, ink: Color) -> void:
	if page.season != InkPage.SUMMER and page.season != InkPage.AUTUMN:
		return
	const FORMATION := [
		Vector2.ZERO, Vector2(31, -12), Vector2(53, -21), Vector2(21, 20),
		Vector2(40, 35), Vector2(69, 46), Vector2(77, -29),
	]
	var autumn := page.season == InkPage.AUTUMN
	var time := page.age
	var x := 0.686 - time * 0.020 if autumn else 0.54 - time * 0.019
	var y := 0.206 + 0.060 * sin(x * 3.6 - 0.33)
	if autumn:
		y = 0.205 + (1.0 - smoothstep(0.396, 0.685, x)) * 0.208 + 0.016 * sin(time * 0.4)
	var fade := 1.0 - smoothstep(0.09, 0.46, passage) if page == departing else smoothstep(0.55, 0.88, passage)
	var alpha := fade * smoothstep(0.84, 1.91, spread) * smoothstep(0.115 if autumn else 0.035, 0.26, x)
	if alpha < 0.005:
		return
	for index in range(7 if autumn else 5):
		var offset: Vector2 = FORMATION[index]
		var phase := time * (4.8 + index * 0.09) + float(index) * 1.73
		var lift := sin(phase)
		offset += Vector2(sin(phase * 0.16) * 3.5, -lift * 1.45)
		var half_span := (11.0 - index * 0.83) * unit
		var center := Vector2(x, y) * size + offset * unit
		var hue := bird_ink(page, center, ink)
		draw_goose(center, half_span, lift, sin(phase * 0.21) * 0.22, Color(hue, alpha * (0.88 - 0.065 * index)))
	pass


## The first pass follows the cached entry curve. A long tool call adds
## a banking turn tangent to its end, then the glide leaves that same arc.
static func bird_flight_position(bird: BirdState) -> Vector2:
	if bird.phase == BirdPhase.ENTERING:
		return bird_path_position(bird.entry_points, bird.entry_lengths, bird.entry_length, bird.entry)
	var forward := bird.departure_tangent
	var across := forward.orthogonal() * 0.41
	var arc := forward * sin(bird.orbit) + across * (1.0 - cos(bird.orbit))
	var tangent := forward * cos(bird.orbit) + across * sin(bird.orbit)
	var glide := bird_departure_offset(tangent, bird.departure, bird.result == BirdResult.ERROR)
	return bird.target + arc * 0.095 + glide

func draw_tool_bird(bird: BirdState, unit: float, ink: Color) -> void:
	var uv := bird_flight_position(bird)
	var falls := bird.result == BirdResult.ERROR
	var perspective := bird_perspective(uv.y, bird_flies_down(bird.serial))
	var weight := (0.84 + bird.bird_seed * 0.45) * perspective.x * ease(bird.growth, -1.2) * unit
	var span := 15.0 * weight * bird_departure_scale(bird.departure)
	var alpha := (1.0 - smoothstep(0.42, 1.0, bird.departure)) * perspective.y
	if span < 0.6 or alpha < 0.01:
		return
	var center := uv * size + bird_body_flap_offset(bird.wing, weight * 0.65)
	var bank := 0.14 * sin(elapsed * 1.2 + bird.serial) + 0.28 * sin(bird.orbit)
	var facing := -signf(bird.departure_tangent.x) * cos(bird.orbit)
	var page := departing if departing != null and passage < 0.5 else scroll
	var hue := bird_ink(page, center, ink)
	draw_goose(center, span, sin(bird.wing), bank + (0.4 * bird.departure if falls else 0.0), Color(hue, alpha * (0.65 if falls else 0.86)), facing)
	pass


## A bird passing over the moon briefly becomes a black silhouette.
func bird_ink(page: InkPage, center: Vector2, ink: Color) -> Color:
	if not ThemeColor.is_dark_theme():
		return ink
	var moon := page.sun
	if page.season == InkPage.AUTUMN:
		moon.x = 1.0 - moon.x
	var radius := page.sun_radius * size.y
	var fraction := center.distance_to(moon * size) / radius
	var light := smoothstep(0.03, 0.28, absf(passage - 0.5))
	return ink.lerp(Color("0f1621"), light * (1.0 - smoothstep(0.85, 1.17, fraction)))


## Each stroke has a heavy shoulder and a taper towards the primary feathers.
func draw_goose(center: Vector2, span: float, flap: float, bank: float, ink: Color, facing: float = 1.0) -> void:
	draw_set_transform(center, bank)
	var width := maxf(0.6, span * 0.086)
	var reach := span * bird_wing_span_scale(minf(0.0, flap))
	for side: float in [-1.0, 1.0]:
		var lift := span * (flap * 0.74 + 0.24)
		var wing := bird_wing_curve(Vector2.ZERO, reach * (0.94 + 0.065 * side * facing), lift, side, 0.91 + 0.09 * side * facing)
		draw_polyline(wing, Color(ink, ink.a * 0.81), width * 0.7, true)
		if span >= 4.0:
			var stroke := wing.duplicate()
			for i in range(wing.size() - 2, -1, -1):
				var u := float(i) / float(wing.size() - 1)
				var pressure := (0.76 + 0.80 * sin(u * PI)) * (1.0 - u)
				stroke.append(wing[i] + Vector2(0, width * pressure * 1.42))
			draw_colored_polygon(stroke, ink)
	var head := Vector2(-span * 0.255 * facing, -span * 0.042)
	draw_line(head, Vector2.ZERO, ink, width * 0.88, true)
	draw_circle(Vector2(0, 0.52 * width), width * 1.04, ink, true, -1.0, true)
	draw_line(Vector2.ZERO, Vector2(span * 0.14 * facing, 1.65 * width), ink, width, true)
	pass


static func bird_position(serial: int, bird_seed: float) -> Vector2:
	# Coprime low-discrepancy sequences keep repeated tool types spread across the sky.
	var x := fmod(float(serial) * 0.61803398875 + bird_seed * 0.07, 1.0)
	var y := fmod(float(serial) * 0.41421356237 + bird_seed * 0.05, 1.0)
	return Vector2(lerpf(0.28, 0.73, x), lerpf(0.19, 0.52, y))


static func bird_exit_position(serial: int, bird_seed: float) -> Vector2:
	var target := bird_position(serial, bird_seed)
	if bird_flies_down(serial):
		# Birds entering from above may descend, but remain in the high, distant
		# sky band instead of growing into foreground silhouettes.
		target.y = lerpf(0.16, 0.33, inverse_lerp(0.19, 0.52, target.y))
	return target


static func bird_flies_down(serial: int) -> bool:
	return serial % 2 == 1


static func bird_spawn_position(target_x: float, serial: int = 0) -> Vector2:
	var spawn_y := -0.08 if serial % 2 == 1 else 1.08
	var direction := -1.0 if serial % 2 == 1 else 1.0
	var spawn_x := clampf(target_x - direction * 0.245, 0.04, 0.96)
	return Vector2(spawn_x, spawn_y)


static func bird_entry_control(spawn: Vector2, target: Vector2, _serial: int, bird_seed: float) -> Vector2:
	var horizontal_progress := lerpf(0.42, 0.62, bird_seed)
	return Vector2(lerpf(spawn.x, target.x, horizontal_progress), lerpf(spawn.y, target.y, 0.48))


static func bird_entry_position(spawn: Vector2, control: Vector2, target: Vector2, progress: float) -> Vector2:
	# Convert linear progress to an approximate arc-length parameter so the curved
	# flight remains steady instead of accelerating around the bend.
	var points := bird_entry_path(spawn, control, target)
	var lengths := bird_path_lengths(points)
	return bird_path_position(points, lengths, lengths[-1], progress)


static func bird_entry_path(spawn: Vector2, control: Vector2, target: Vector2) -> PackedVector2Array:
	const SAMPLES := 24
	var points := PackedVector2Array([spawn])
	for index in range(1, SAMPLES + 1):
		var time := float(index) / float(SAMPLES)
		points.append(quadratic_bezier(spawn, control, target, time))
	return points


static func bird_path_lengths(points: PackedVector2Array) -> PackedFloat32Array:
	var lengths := PackedFloat32Array([0.0])
	for index in range(1, points.size()):
		lengths.append(lengths[-1] + points[index - 1].distance_to(points[index]))
	return lengths


static func bird_path_position(points: PackedVector2Array, lengths: PackedFloat32Array, total_length: float, progress: float) -> Vector2:
	if points.is_empty() or lengths.size() != points.size():
		return Vector2.ZERO
	var wanted := total_length * clampf(progress, 0.0, 1.0)
	for index in range(1, lengths.size()):
		if lengths[index] < wanted:
			continue
		var segment_length := lengths[index] - lengths[index - 1]
		var amount := 0.0 if segment_length <= 0.0001 else (wanted - lengths[index - 1]) / segment_length
		return points[index - 1].lerp(points[index], amount)
	return points[-1]


static func bird_flight_speed(wing_phase: float) -> float:
	# wing_lift follows sin(phase), so its downward velocity follows -cos(phase).
	# This makes the power stroke accelerate the bird and the recovery stroke
	# slow it down, independent of the wing's current high/low pose.
	# 0.50 produces a visible 50%-150% range around BIRD_ENTRY_SPEED. Keep the
	# result positive or a large frame could make the bird travel backwards.
	return 1.0 - cos(wing_phase) * 0.50


static func next_glide_phase(wing_phase: float) -> float:
	# Finish the current flap cycle, then stop where sin(phase) produces the
	# established shallow gliding lift (3 / 11 of the full stroke).
	var glide_phase := asin(3.0 / 11.0)
	var cycles := ceilf((wing_phase - glide_phase) / TAU)
	return glide_phase + maxf(cycles, 0.0) * TAU


static func bird_departure_scale(flight: float) -> float:
	# Preserve the readable silhouette at first, then recede continuously until
	# it is effectively a point before _process removes the completed bird.
	return 1.0 - smoothstep(0.08, 1.0, clampf(flight, 0.0, 1.0))


static func bird_departure_offset(tangent: Vector2, flight: float, falls: bool) -> Vector2:
	# Continue along the entry curve's end tangent so switching to DEPARTING never
	# introduces a sharp turn. Error birds sag progressively; the quadratic term
	# has zero initial velocity and therefore preserves that tangent at handoff.
	var progress := clampf(flight, 0.0, 1.0)
	var offset := tangent.normalized() * 0.09 * progress
	if falls:
		offset.y += 0.10 * progress * progress
	return offset


static func bird_wing_span_scale(wing_phase: float) -> float:
	# A downstroke turns the wing partly out of the screen plane and folds its
	# joints, shortening the visible projection to 78% at the lowest pose.
	var downstroke := smoothstep(0.0, 1.0, clampf(-wing_phase, 0.0, 1.0))
	return lerpf(1.0, 0.78, downstroke)


static func bird_body_flap_offset(wing_phase: float, base_scale: float) -> Vector2:
	# Vertical lift sells the wing stroke without ever reversing horizontal travel.
	return Vector2(0.0, -sin(wing_phase) * 3.8 * base_scale)


static func bird_perspective(vertical_ratio: float, distant_only: bool = false) -> Vector2:
	# Birds near the bottom read as closer; those approaching the upper edge shrink
	# and fade into atmospheric perspective. Do not clamp at y=0: the off-screen
	# target must reach almost zero size/alpha instead of disappearing at medium size.
	# Returns (scale, alpha multiplier).
	var scale_depth := smoothstep(-0.10, 0.58, vertical_ratio)
	var alpha_depth := smoothstep(-0.08, 0.26, vertical_ratio)
	var perspective := Vector2(lerpf(0.04, 1.18, scale_depth), alpha_depth)
	if distant_only:
		perspective *= Vector2(0.84, 0.86)
	return perspective


static func quadratic_bezier(start: Vector2, control: Vector2, end: Vector2, time: float) -> Vector2:
	var inverse := 1.0 - time
	return inverse * inverse * start + 2.0 * inverse * time * control + time * time * end


static func bird_wing_curve(center: Vector2, span: float, wing_lift: float, direction: float, lift_bias: float) -> PackedVector2Array:
	const SAMPLES := 12
	var control_1: Vector2
	var control_2: Vector2
	var wing_tip: Vector2
	if wing_lift >= 0.0:
		# Upstroke: lift the middle of the wing while the tip trails behind.
		control_1 = center + Vector2(direction * span * 0.24, -wing_lift * 0.82 * lift_bias)
		control_2 = center + Vector2(direction * span * 0.68, -wing_lift * 1.12 * lift_bias)
		wing_tip = center + Vector2(direction * span, -wing_lift * 0.40 * lift_bias)
	else:
		# Downstroke: the shoulder lifts slightly before the elbow turns and the
		# primary feathers descend. This curved articulation avoids both a bowl and
		# the rigid straight V produced by nearly collinear control points.
		control_1 = center + Vector2(direction * span * 0.28, wing_lift * 0.08 * lift_bias)
		control_2 = center + Vector2(direction * span * 0.70, -wing_lift * 0.22 * lift_bias)
		wing_tip = center + Vector2(direction * span, -wing_lift * 0.94 * lift_bias)
	var points := PackedVector2Array()
	for index in range(SAMPLES + 1):
		var time := float(index) / float(SAMPLES)
		points.append(center.bezier_interpolate(control_1, control_2, wing_tip, time))
	return points
