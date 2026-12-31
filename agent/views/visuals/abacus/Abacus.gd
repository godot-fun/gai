class_name Abacus
extends VisualEffect

## 天工算仪 — a nine-rod suanpan suspended in a moving star chart.
## Count and tool snapshots are discrete. Each bead has its own travel and
## momentum, independent of the camera, the viewport and the arrival of chunks.
const Instrument := preload("res://agent/views/visuals/abacus/Instrument.gd")
const Carving := preload("res://agent/views/visuals/abacus/Carving.gd")
const CinematicLens := preload("res://agent/views/visuals/abacus/CinematicLens.gd")
const Guardians := preload("res://agent/views/visuals/abacus/Guardians.gd")
const Conjunction := preload("res://agent/views/visuals/abacus/Conjunction.gd")
const Clouds := preload("res://agent/views/visuals/abacus/Clouds.gd")
const Valley := preload("res://agent/views/visuals/abacus/Valley.gd")
const ShaderWarmup := preload("res://agent/views/visuals/abacus/ShaderWarmup.gd")
const Register := preload("res://agent/views/visuals/abacus/Register.gd")
const Calendar := preload("res://agent/views/visuals/abacus/Calendar.gd")
const CHARM := preload("res://agent/views/visuals/abacus/Charm.gdshader")
const CHARM_EXTENT := Vector2(2.0, 3.52)
const BREATH := preload("res://agent/views/visuals/abacus/Breath.gdshader")
const SKY := preload("res://agent/views/visuals/abacus/Sky.gdshader")
const PROTECT := preload("res://agent/views/visuals/abacus/Protect.gdshader")
const RODS := 9
const UPPER_BEADS := 2
const LOWER_BEADS := 5
const CAPACITY := 999_999_999
const UNIT_COST := 0.12
const CONTENT_GAIN := 2.6
const REASONING_GAIN := 2.0
const CARRY_SECONDS := 0.34
const CARRY_DELAY := 0.072
const CLACK_SECONDS := 0.5
const MAX_CLACKS := 24
const END_SECONDS := Instrument.EXIT_DURATION


class Rod extends RefCounted:
	var slides := PackedFloat32Array()
	var speeds := PackedFloat32Array()
	var upper_pos := 0.0
	var lower_pos := 0.0
	var target_upper := 0
	var target_lower := 0
	var delay := 0.0
	var flash := 0.0
	var shake := 0.0

	func _init() -> void:
		slides.resize(Instrument.ROWS)
		speeds.resize(Instrument.ROWS)
		pass

	## Exact underdamped response between impacts. A stop absorbs the
	## remaining velocity, so reversing a stream cannot push a bead past it.
	func advance(delta: float) -> int:
		flash = maxf(0.0, flash - delta * 2.5)
		shake = maxf(0.0, shake - delta * 1.55)
		var dt := maxf(0.0, delta - delay)
		delay = maxf(0.0, delay - delta)
		if dt == 0.0:
			return -1
		var impact := -1
		var decay := exp(-16.0 * dt)
		var cosine := cos(20.0 * dt)
		var sine := sin(20.0 * dt)
		upper_pos = 0.0
		lower_pos = 0.0
		for row in range(Instrument.ROWS):
			var upper := row < UPPER_BEADS
			var index := row if upper else row - UPPER_BEADS
			var target := float(index < (target_upper if upper else target_lower))
			var offset := slides[row] - target
			if offset != 0.0 or speeds[row] != 0.0:
				var velocity := speeds[row]
				var travel := decay * (offset * cosine + (velocity + 16.0 * offset) * sine / 20.0)
				speeds[row] = decay * (velocity * cosine - (16.0 * velocity + 656.0 * offset) * sine / 20.0)
				var next := target + travel
				if next <= 0.0 or next >= 1.0:
					next = clampf(next, 0.0, 1.0)
					speeds[row] = 0.0
					if next == target:
						impact = row
				# Travel must decrease away from the beam, even mid-reversal.
				if index > 0 and next > slides[row - 1]:
					next = slides[row - 1]
					speeds[row] = speeds[row - 1]
				slides[row] = next
			if upper:
				upper_pos += slides[row]
			else:
				lower_pos += slides[row]
		return impact


class Tool extends RefCounted:
	var session: int
	var snapshot: int
	var rod: int


class Pulse extends RefCounted:
	var column: int
	var row: int
	var age: float
	var stop_y: float

	func _init(rod_index: int, bead_index: int, wait: float = 0.0) -> void:
		column = rod_index
		row = bead_index
		age = -wait
		pass


var motion := Instrument.DialMotion.new()
var rods: Array[Rod] = []
var tools: Dictionary[String, Tool] = {}
var carries: Array[Pulse] = []
var clacks: Array[Pulse] = []
var value := 0
var preview_value := 0
var content_charge := 0.0
var reasoning_charge := 0.0
var active_rod := -1
var lead_rod := 0
var fault_rod := -1
var last_preview := -1
var last_committed := -1
var clearing := false
var clock := 0.0
var event_time := 0.0
var end_age := 0.0
var energy := 0.0
var thinking := 0.0
var resonance := 0.0
## Normalized age and strength of the pulse around the dial.
var chime := Vector2(1.0, 0.0)
var chime_rod := 0
var winding := 0.0
var dial_angle := 0.0
var unit := 1.0
var gold: Color
var accent: Color
var lens: CinematicLens
var inlays: Node2D
var guardians: Guardians
var conjunction: Conjunction
var warmup: ShaderWarmup
var register: Register
var valley: Valley
var calendar: Calendar
var clouds: Array[Clouds] = []
var instrument: Instrument
var charm: ColorRect
var charm_material := ShaderMaterial.new()
var swing := 0.0
var glow := GradientTexture2D.new()
static var grain: ImageTexture
var sky := ShaderMaterial.new()
var current := ShaderMaterial.new()
var protect := ShaderMaterial.new()


func _ready() -> void:
	super._ready()
	clip_contents = true
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	capture.show_behind_parent = true
	add_child(capture)
	lens = CinematicLens.new()
	add_child(lens)
	lens.setup()
	lens.glass.set_shader_parameter("vapour", landscape_grain())
	add_pass(lens.horizon, "StarChart", sky, SKY)
	sky.set_shader_parameter("paper_grain", landscape_grain())
	valley = Valley.new()
	valley.show_behind_parent = true
	lens.horizon.add_child(valley)
	valley.setup()
	for side: float in [-1.0, 1.0]:
		var cloud := Clouds.new()
		cloud.side = side
		cloud.show_behind_parent = true
		lens.horizon.add_child(cloud)
		clouds.append(cloud)
	calendar = Calendar.new()
	calendar.show_behind_parent = true
	lens.horizon.add_child(calendar)
	conjunction = Conjunction.new()
	lens.stage.add_child(conjunction)
	guardians = Guardians.new()
	guardians.show_behind_parent = true
	lens.stage.add_child(guardians)
	guardians.setup(motion)
	lens.glass.set_shader_parameter("silhouettes", guardians.depth_map.get_texture())
	lens.pane.surface.set_shader_parameter("silhouettes", guardians.depth_map.get_texture())
	instrument = Instrument.new()
	instrument.show_behind_parent = true
	lens.stage.add_child(instrument)
	instrument.setup(RODS, motion)
	# Both the engravings and the register sit on the moving mechanism.
	# A near claw passes above them and the far tail passes behind.
	inlays = Node2D.new()
	inlays.name = "Inlays"
	inlays.show_behind_parent = true
	inlays.draw.connect(draw_inlays)
	lens.stage.add_child(inlays)
	register = Register.new()
	register.show_behind_parent = true
	lens.stage.add_child(register)
	lens.stage.add_child(guardians.foreground)
	add_pass(lens.stage, "DragonBreath", current, BREATH)
	lens.stage.add_child(conjunction.front)
	conjunction.setup(landscape_grain(), guardians)
	charm = ColorRect.new()
	charm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	charm.show_behind_parent = true
	charm_material.shader = CHARM
	charm_material.set_shader_parameter("extent", CHARM_EXTENT)
	charm.material = charm_material
	lens.stage.add_child(charm)
	glow.fill = GradientTexture2D.FILL_RADIAL
	glow.fill_from = Vector2(0.5, 0.5)
	glow.fill_to = Vector2(1.0, 0.5)
	glow.gradient = Gradient.new()
	glow.gradient.colors = PackedColorArray([Color.WHITE, Color(Color.WHITE, 0.4), Color(Color.WHITE, 0.08), Color(Color.WHITE, 0.0)])
	glow.gradient.offsets = PackedFloat32Array([0.0, 0.16, 0.5, 1.0])
	add_pass(self, "ProtectText", protect, PROTECT, false)
	sync_palette()
	on_resized()
	pass


func add_pass(parent: Control, label: String, shader_material: ShaderMaterial, shader: Shader, behind: bool = true) -> void:
	var layer := ColorRect.new()
	layer.name = label
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader_material.shader = shader
	layer.material = shader_material
	layer.show_behind_parent = behind
	parent.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pass


## A repeatable tile of independent samples for the ink wash. Kept off the
## global random stream and shared across sessions and window sizes.
static func landscape_grain() -> ImageTexture:
	if grain == null:
		var random := RandomNumberGenerator.new()
		random.seed = 1768
		var bytes := PackedByteArray()
		bytes.resize(256 * 256)
		for i in range(0, bytes.size(), 4):
			bytes.encode_u32(i, random.randi())
		grain = ImageTexture.create_from_image(Image.create_from_data(256, 256, false, Image.FORMAT_R8, bytes))
	return grain


func on_theme_changed() -> void:
	sync_palette()
	pass


func on_theme_color_changed() -> void:
	sync_palette()
	pass


func sync_palette() -> void:
	var light := ThemeColor.is_light_theme()
	gold = Color("935523") if light else Color("ffdb91")
	accent = VisualColor.appearance_color(ThemeColor.accent_theme_color())
	if instrument != null:
		instrument.palette(light, VisualColor.neon_color(ThemeColor.accent_theme_color()))
		sky.set_shader_parameter("daylight", light)
		lens.pane.surface.set_shader_parameter("daylight", light)
		current.set_shader_parameter("daylight", light)
		sky.set_shader_parameter("tint", accent)
		protect.set_shader_parameter("paper", Colors.app_background)
	pass


func on_resized() -> void:
	if instrument == null or size.x <= 0.0 or size.y <= 0.0:
		return
	lens.fit(size)
	unit = Guardians.pitch_for(size)
	guardians.fit(size, unit)
	instrument.fit(unit)
	sky.set_shader_parameter("field", size / unit)
	current.set_shader_parameter("field", size / unit)
	update_view(0.0)
	pass


func models_ready() -> bool:
	return lens.pane.cut_ready() and guardians.sculpture.get_surface_count() > 0 and instrument.brass_frame.get_surface_count() > 0 \
			and instrument.pond.sculpture.get_surface_count() > 0 and valley.banks[1].get_surface_count() > 0


## Keep the live stream connected during the first draw. The clock and
## fade start together, after the graphics driver has seen the materials.
func set_visual_visible(should_show: bool, animated: bool) -> void:
	if warmup != null:
		finish_warmup()
	super.set_visual_visible(should_show, animated)
	if not (should_show and animated) or ShaderWarmup.completed or DisplayServer.get_name() == "headless":
		return
	warmup = ShaderWarmup.new([guardians.camera, instrument.camera])
	fade_tween.pause()
	modulate.a = 0.01
	RenderingServer.frame_post_draw.connect(on_warm_frame)
	pass


func on_warm_frame() -> void:
	if not is_inside_tree():
		finish_warmup()
		return
	if warmup.advance(models_ready()):
		finish_warmup()
		return
	# Exercise the short-lived passes without firing any synthetic events.
	conjunction.prime(unit)
	lens.pane.prime()
	instrument.petals.visible = true
	instrument.crown.visible = true
	instrument.place_ghost(0, 0, 0, true)
	instrument.ghosts.visible_instance_count = 1
	guardians.pair[0].trail.visible = true
	charm.modulate.a = 1.0
	valley.modulate.a = 1.0
	valley.shells.visible = true
	valley.sparks.set_shader_parameter("unit", unit)
	valley.sparks.set_shader_parameter("field", size / unit)
	pass


func finish_warmup() -> void:
	RenderingServer.frame_post_draw.disconnect(on_warm_frame)
	warmup.restore()
	warmup = null
	last_preview = -1
	modulate.a = 0.0
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.play()
	if is_inside_tree():
		update_view(0.0)
	pass


func on_agent_start(_session_id: int) -> void:
	motion.start()
	tools.clear()
	carries.clear()
	clacks.clear()
	value = 0
	preview_value = 0
	content_charge = 0.0
	reasoning_charge = 0.0
	active_rod = -1
	lead_rod = 0
	fault_rod = -1
	clearing = false
	clock = 0.0
	event_time = 0.0
	end_age = 0.0
	energy = 0.0
	thinking = 0.0
	resonance = 0.0
	chime = Vector2(1.0, 0.0)
	chime_rod = 0
	winding = 0.0
	dial_angle = 0.0
	rods.clear()
	for _index in range(RODS):
		rods.append(Rod.new())
	sync_palette()
	if instrument != null:
		lens.last_time = -1.0
		instrument.aim = Vector2.ZERO
		guardians.reset()
		valley.clear()
		update_view(0.0)
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	if warmup != null:
		finish_warmup()
	clearing = true
	motion.muted = true
	chime.y = 0.0
	tools.clear()
	carries.clear()
	clacks.clear()
	preview_value = 0
	active_rod = -1
	set_value(0)
	fault_rod = -1
	var failed := StringUtils.is_not_blank(error_message) and not is_user_stop(error_message)
	for index in range(RODS):
		rods[index].delay = 0.046 * index
		rods[index].shake = 1.0 if failed else 0.0
	if is_inside_tree():
		await get_tree().create_timer(END_SECONDS).timeout
	pass


func on_turn_start(_session_id: int) -> void:
	if not clearing:
		set_value(maxi(value, preview_value))
		preview_value = value
	pass


func on_turn_end(_session_id: int) -> void:
	content_charge = 0.0
	reasoning_charge = 0.0
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or clearing:
		return
	var impulse := stream_energy_for_length(chunk.length())
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		thinking = combine_energy(thinking, 0.22 + impulse * 8.0)
		reasoning_charge += impulse * REASONING_GAIN
		var last_tens := preview_value / 10
		preview_value = mini(CAPACITY, maxi(preview_value, value) + int(reasoning_charge / UNIT_COST))
		reasoning_charge = fmod(reasoning_charge, UNIT_COST)
		# Long stretches of reasoning can turn the dial before there is a
		# committed answer. Crossing a decade never commits the preview.
		if preview_value / 10 > last_tens and preview_value > value:
			motion.summon()
		return
	energy = combine_energy(energy, 0.24 + impulse * 9.0)
	content_charge += impulse * CONTENT_GAIN
	set_value(value + int(content_charge / UNIT_COST))
	content_charge = fmod(content_charge, UNIT_COST)
	preview_value = maxi(preview_value, value)
	pass


func on_tool_execution_start(session_id: int, tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if clearing:
		return
	var tool := Tool.new()
	tool.session = session_id
	tool.snapshot = value
	tool.rod = carry_rod(value)
	tools[str(session_id) + "/" + tool_call_id] = tool
	active_rod = tool.rod
	motion.summon()
	pass


func on_tool_execution_end(session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var key := str(session_id) + "/" + tool_call_id
	if not tools.has(key):
		return
	var tool := tools[key]
	tools.erase(key)
	refresh_tool()
	if result.is_error:
		set_value(tool.snapshot)
		preview_value = value
		motion.muted = true
		fault_rod = tool.rod
		lead_rod = tool.rod
		resonance = 0.0
		chime.y = 0.0
		if valley != null:
			valley.cancel_salvo()
		carries.clear()
		clacks.clear()
		for rod: Rod in rods:
			rod.shake = 1.0
		return
	set_value(maxi(value + 1, preview_value))
	preview_value = value
	ring(tool.rod, 1.0)
	pass


func on_session_detached(session_id: int) -> void:
	for key: String in tools.keys():
		if tools[key].session == session_id:
			tools.erase(key)
	refresh_tool()
	pass


func refresh_tool() -> void:
	active_rod = -1
	for tool: Tool in tools.values():
		active_rod = tool.rod
	pass


## A full revolution marks a tool result or a chain of carries. Let one
## ring finish before launching another of the same strength during a burst.
func ring(column: int, strength: float) -> void:
	resonance = 1.0
	if chime.x > 0.86 or strength > chime.y:
		chime = Vector2(0.0, strength)
		chime_rod = column
	pass


## A carry is an upward decimal boundary crossing. Clearing the frame or
## rolling a failed tool back through 9 must never launch a forward pulse.
func set_value(new_value: int) -> void:
	var clamped := clampi(new_value, 0, CAPACITY)
	if clamped == value:
		return
	var before := digits_of(value, RODS)
	var after := digits_of(clamped, RODS)
	var carried := 0
	for index in range(RODS):
		var wait := CARRY_DELAY * carried
		var rod := rods[index]
		if before[index] != after[index]:
			lead_rod = index
			var targets := bead_targets(after[index])
			rod.target_upper = targets.x
			rod.target_lower = targets.y
			rod.flash = 1.0
			rod.delay = wait
		if clamped > value and before[index] > after[index] and index + 1 < RODS:
			carries.append(Pulse.new(index, -1, wait))
			if carries.size() > RODS:
				carries.pop_front()
			carried += 1
	if carried >= 2:
		motion.summon()
		if valley != null:
			valley.celebrate(event_time, carried)
	if carried > 0:
		ring(lead_rod, 1.0 if carried >= 2 else 0.42)
	if not clearing:
		# Advance the escapement one division per unit. Coalesce large jumps
		# so committing a long reasoning preview never whips the dial around.
		winding = clampf(winding + float(clamped - value) * TAU / 300.0, -0.44, 0.44)
	value = clamped
	pass


static func digits_of(count: int, rod_count: int) -> PackedInt32Array:
	var result := PackedInt32Array()
	result.resize(rod_count)
	var remaining := maxi(count, 0)
	for index in range(rod_count):
		result[index] = remaining % 10
		remaining /= 10
	return result


static func carry_rod(count: int, rod_count: int = RODS) -> int:
	var digits := digits_of(count, rod_count)
	for index in range(rod_count):
		if digits[index] != 9:
			return index
	return maxi(rod_count - 1, 0)


static func bead_targets(digit: int) -> Vector2i:
	var clamped := clampi(digit, 0, 9)
	return Vector2i(clamped / 5, clamped % 5)


static func rod_value(upper: int, lower: int) -> int:
	return upper * 5 + lower


## Map visual time only. The stream, bead springs, error feedback and
## completion timer run on the incoming clock, including during a close-up.
func step_abacus(delta: float) -> void:
	event_time += delta
	if clearing:
		# Carry the shutter into the cut for a few frames. Integrate the
		# deceleration so a stop mid-turn also works on a slow display.
		var elapsed := end_age
		end_age += delta
		var a := maxf(0.0, 1.0 - elapsed / 0.42)
		var b := maxf(0.0, 1.0 - end_age / 0.42)
		clock += delta
		motion.advance(0.14 * (a * a * a - b * b * b), delta)
	else:
		clock += motion.advance(delta)
		if active_rod >= 0 and motion.opening:
			motion.summon()
	energy = maxf(0.0, energy - delta * 1.34)
	thinking = maxf(0.0, thinking - delta * 0.86)
	resonance = maxf(0.0, resonance - delta * 1.18)
	chime.x = minf(1.0, chime.x + delta * 0.89)
	if guardians != null:
		var target := active_rod if active_rod >= 0 else lead_rod
		if active_rod < 0 and thinking > energy and preview_value > value:
			target = carry_rod(value)
		guardians.advance(delta, energy, thinking, active_rod >= 0, 4.0 - target)
	var turn := winding * (1.0 - exp(-delta * 7.4))
	winding -= turn
	dial_angle = fposmod(dial_angle + turn, TAU)
	age_pulses(carries, CARRY_SECONDS, delta)
	age_pulses(clacks, CLACK_SECONDS, delta)
	for index in range(rods.size()):
		var impact := rods[index].advance(delta)
		if impact >= 0 and not clearing:
			if clacks.size() >= MAX_CLACKS:
				clacks.pop_front()
			var clack := Pulse.new(index, impact)
			clack.stop_y = Instrument.bead_y(impact, rods[index].slides[impact])
			clacks.append(clack)
	pass


func age_pulses(pulses: Array[Pulse], lifetime: float, delta: float) -> void:
	for index in range(pulses.size() - 1, -1, -1):
		pulses[index].age += delta
		if pulses[index].age >= lifetime:
			pulses.remove_at(index)
	pass


func _process(delta: float) -> void:
	if warmup != null or not is_visible_in_tree() or size.x <= 0.0 or size.y <= 0.0:
		return
	step_abacus(minf(delta, 0.1))
	update_view(delta)
	pass


func update_view(delta: float) -> void:
	if rods.is_empty() or size.x <= 0.0 or size.y <= 0.0:
		return
	var cursor := (get_local_mouse_position() / size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	instrument.aim = instrument.aim.lerp(cursor, 1.0 - exp(-delta * 3.4))
	var gaze := lens.direct(motion, instrument.aim)
	var ending := smoothstep(0.32, END_SECONDS, end_age)
	var pulse := Vector3(4 - active_rod, 0.0 if active_rod < 0 else 0.65 + 0.35 * sin(clock * 9.0), 0.0)
	for carry: Pulse in carries:
		if carry.age >= 0.0:
			var t := carry.age / CARRY_SECONDS
			pulse = Vector3(4 - carry.column - smoothstep(0.0, 0.7, t), 1.0 - t, 1.0 - t)
	var recoil_time := 1.0 - rods[0].shake
	var recoil := Vector2(sin(recoil_time * 27.0), 0.38 * sin(recoil_time * 36.0)) * rods[0].shake * 0.044 * unit
	instrument.pose(size * 0.5 + recoil, unit, clock, gaze, ending, pulse)
	instrument.seat_pond(clock, end_age, unit, resonance)
	var lock := smoothstep(0.62, 0.90, motion.fold) * smoothstep(1.04, 1.35, clock)
	# Give the two crossing pearls an open hub until the counter settles.
	if not motion.opening:
		lock *= smoothstep(0.14, 0.41, motion.contact)
	register.align(instrument.project(instrument.pond.position), unit, value, preview_value, lock)
	calendar.align(size * 0.5, unit, clock, ending, gold, dial_angle)
	valley.align(size, unit, clock, event_time, gaze, ending, resonance, ThemeColor.is_light_theme())
	for cloud: Clouds in clouds:
		cloud.align(size, unit, clock, instrument.aim, gold, ending)
	var anchor := instrument.on_frame(Vector3(-Carving.POST, Carving.BEAM, 0.37))
	swing = 0.099 * sin(clock * 1.93) + 0.051 * sin(clock * 3.2) + resonance * sin(PI * (1.0 - resonance)) * 0.12
	charm.position = anchor - Vector2(1.83, 0.17) * instrument.scale_unit
	charm.size = CHARM_EXTENT * instrument.scale_unit
	charm.modulate.a = smoothstep(0.82, 1.0, instrument.assembly) * (1.0 - smoothstep(0.02, 0.26, motion.fold))
	charm_material.set_shader_parameter("swing", swing)
	charm_material.set_shader_parameter("phase", clock)
	sky.set_shader_parameter("phase", clock)
	sky.set_shader_parameter("gaze", gaze)
	sky.set_shader_parameter("winding", dial_angle)
	var activity := Vector4(energy, thinking, resonance, guardians.tension)
	if instrument.pond.visible:
		for dragon in guardians.pair:
			var lips := instrument.pond.mouth(clock, dragon.hand)
			dragon.mouth = (instrument.project(lips) - size * 0.5) / unit
	var center := conjunction.locate(instrument, unit)
	guardians.frame(clock, gaze, resonance, ending, rods[0].shake, ThemeColor.is_light_theme(), center)
	lens.frame(motion, guardians, unit, center)
	conjunction.frame(instrument, guardians, unit, ThemeColor.is_light_theme())
	update_currents(ending)
	sky.set_shader_parameter("shock", conjunction.shock)
	sky.set_shader_parameter("activity", activity)
	sky.set_shader_parameter("chime", chime)
	sky.set_shader_parameter("ending", ending)
	for index in range(RODS):
		var rod := rods[index]
		var echo := resonance * exp(-absf(8.0 * (1.0 - resonance) - index) * 1.6)
		var shake := rod.shake
		if fault_rod >= 0:
			shake *= 0.076 + 0.924 * exp(-absf(fault_rod - index) * 1.77)
		for row in range(Instrument.ROWS):
			instrument.place(index, row, rod.slides[row], maxf(echo, rod.flash), shake, clock, end_age)
	instrument.commit_layout()
	sync_preview()
	inlays.queue_redraw()
	pass


func update_currents(ending: float) -> void:
	var sun := guardians.pair[0]
	var moon := guardians.pair[1]
	var hit := instrument.on_frame(Vector3(guardians.beam_x, Carving.BEAM, 0.35))
	var struck := instrument.on_frame(Vector3(4 - chime_rod, Carving.BEAM, 0.35))
	current.set_shader_parameter("impulse", Vector4((struck.x - size.x * 0.5) / unit, (struck.y - size.y * 0.5) / unit, chime.x, chime.y))
	current.set_shader_parameter("sun", sun.source)
	current.set_shader_parameter("moon", moon.source)
	current.set_shader_parameter("strike", (hit - size * 0.5) / unit)
	current.set_shader_parameter("phase", clock)
	current.set_shader_parameter("charge", Vector4(sun.focus, moon.focus, resonance, guardians.tension))
	current.set_shader_parameter("failure", rods[0].shake)
	var quiet := motion.force * smoothstep(-1.17, -0.65, motion.light_time) * (1.0 - smoothstep(0.24, 0.69, motion.light_time))
	current.set_shader_parameter("exposure", smoothstep(0.66, 1.0, instrument.assembly) * (1.0 - ending) * (1.0 - quiet))
	pass


func draw_inlay_text(pos: Vector2, text: String, font: Font, font_size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	inlays.draw_string(font, pos - Vector2(width * 0.5, 0.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	pass


func draw_inlays() -> void:
	if instrument == null or rods.is_empty():
		return
	if instrument.assembly > 0.98:
		draw_reflections()
		draw_preview_label()
		draw_pulses()
	draw_constellation()
	# Even at the peak of a carry the inlaid number must stay legible.
	draw_marks()
	pass


func draw_marks() -> void:
	var center_seal := charm.position + (Vector2(1.17, 0.265) + Vector2(0.0, 0.54).rotated(swing)) * instrument.scale_unit
	inlays.draw_set_transform(center_seal, swing, Vector2.ONE * instrument.scale_unit / 128.0)
	draw_inlay_text(Vector2(0, 13), "算", Fonts.semibold(), 38, Color(Color("ffe2a2"), charm.modulate.a))
	var count := str(value)
	var font := Fonts.medium()
	for index in range(RODS):
		var center := instrument.on_frame(Vector3(4 - index, Carving.BEAM, 0.25))
		var position_3d := instrument.spindles[index] * Vector3(0.0, Carving.BEAM, 0.25)
		var right := instrument.project(position_3d + instrument.spindles[index].basis.x) - center
		var down := instrument.project(position_3d - instrument.spindles[index].basis.y) - center
		var steady := smoothstep(0.10, 0.35, motion.fold)
		var scale_factor := instrument.scale_unit * 1.08
		right = right.lerp(Vector2.RIGHT * scale_factor, steady)
		down = down.lerp(Vector2.DOWN * scale_factor, steady)
		inlays.draw_set_transform_matrix(Transform2D(right / 128.0, down / 128.0, center))
		var ink := Color("ffdf98") if index < count.length() else Color("947147")
		ink.a = smoothstep(0.76, 0.95, instrument.assembly - absf(index - 4.0) * 0.01)
		var digit := count.substr(count.length() - index - 1, 1) if index < count.length() else "·"
		var origin := Vector2(-32, 13)
		if index < count.length():
			inlays.draw_string_outline(font, origin, digit, HORIZONTAL_ALIGNMENT_CENTER, 64.0, 34, 6, Color(0.014, 0.034, 0.051, ink.a * 0.91))
		inlays.draw_string(font, origin, digit, HORIZONTAL_ALIGNMENT_CENTER, 64.0, 34, ink)
	inlays.draw_set_transform(Vector2.ZERO)
	pass


## Flashes slide over the raised corners, keyed to the same light as the rails.
func draw_reflections() -> void:
	if motion.fold > 0.0:
		return
	var sweep := fposmod(clock * 2.34, 18.0) - 9.0
	for side: float in [-1.0, 1.0]:
		var x := sweep - side * Carving.RAIL * 0.47
		if absf(x) > Carving.POST + 0.7:
			continue
		var point := instrument.on_frame(Vector3(clampf(x, -Carving.POST, Carving.POST), side * Carving.RAIL, 0.30))
		var shimmer := 1.0 - smoothstep(0.0, 0.7, absf(absf(x) - Carving.POST))
		var strength := 0.25 + 0.6 * shimmer + 0.15 * sin(clock * 8.0)
		strength *= 1.0 - smoothstep(Carving.POST, Carving.POST + 0.7, absf(x))
		draw_star(point, unit * (0.09 + shimmer * 0.18), Color(Color("fff4c8"), strength))
	pass


func draw_glow(point: Vector2, radius: float, color: Color) -> void:
	inlays.draw_texture_rect(glow, Rect2(point - Vector2.ONE * radius, Vector2.ONE * 2.0 * radius), false, color)
	pass


func draw_star(point: Vector2, radius: float, color: Color) -> void:
	draw_glow(point, 3.5 * radius, color)
	inlays.draw_line(point - Vector2.RIGHT * radius, point + Vector2.RIGHT * radius, color, 1.0, true)
	inlays.draw_line(point - Vector2.DOWN * radius, point + Vector2.DOWN * radius, color, 1.0, true)
	inlays.draw_circle(point, radius * 0.25, color, true, -1.0, true)
	pass


## Reuse the jade mesh and send only changed stops to the preview batch.
func sync_preview() -> void:
	var future := preview_value if instrument.assembly > 0.98 and not clearing else 0
	if not instrument.moving and last_preview == future and last_committed == value:
		return
	last_preview = future
	last_committed = value
	var count := 0
	if future > value:
		var digits := digits_of(future, RODS)
		for index in range(RODS):
			var targets := bead_targets(digits[index])
			var rod := rods[index]
			for row in range(Instrument.ROWS):
				var upper := row < UPPER_BEADS
				var order := row if upper else row - UPPER_BEADS
				var engaged := order < (rod.target_upper if upper else rod.target_lower)
				var target := order < (targets.x if upper else targets.y)
				if engaged != target:
					instrument.place_ghost(count, index, row, target)
					count += 1
	instrument.ghosts.visible_instance_count = count
	pass


func draw_preview_label() -> void:
	if preview_value <= value or clearing:
		return
	if unit > 33.0 and motion.fold < 0.2:
		var label := StringUtils.format(I18n.t("agent.visuals.abacus_preview"), preview_value - value)
		var font_size := clampi(roundi(unit * 0.2), Typography.label_small, Typography.title_medium)
		var baseline := size * 0.5 + Vector2(0.0, unit * 3.58 + font_size * 0.34)
		draw_inlay_text(baseline, label, Fonts.medium(), font_size, Color(gold, 0.92 * (1.0 - smoothstep(0.0, 0.2, motion.fold))))
	pass


func draw_pulses() -> void:
	for clack: Pulse in clacks:
		var t := clack.age / CLACK_SECONDS
		var origin := instrument.on_frame(Vector3(4 - clack.column, clack.stop_y, 0.29))
		var strength := (1.0 - t) * (1.0 - t)
		var color := Color(gold, strength)
		draw_glow(origin, unit * (0.79 + t), color)
		for spark in range(12):
			var angle := float(spark) * 2.40 + clack.row
			var speed := 0.54 + 0.44 * sin(angle * 5.0)
			var ray := Vector2.from_angle(angle) * unit * speed
			var offset := ray * (1.0 - strength) + Vector2.DOWN * 0.38 * unit * t * t
			inlays.draw_line(origin + offset, origin + offset + ray * 0.095 * strength, color, 1.25, true)
	for carry: Pulse in carries:
		if carry.age < 0.0:
			continue
		var t := carry.age / CARRY_SECONDS
		for knot in range(13):
			var u := clampf(t * 1.65 - knot * 0.036, 0.0, 1.0)
			var point := instrument.on_frame(Vector3(4 - carry.column - u, Carving.BEAM + 0.27 * sin(PI * u), 0.34))
			var intensity := (1.0 - float(knot) / 13.0) * (1.0 - smoothstep(0.68, 1.0, t))
			draw_glow(point, unit * 0.22, Color(gold, intensity))
			if knot == 0:
				draw_star(point, unit * 0.24, Color(Color("fff7d6"), intensity))
	if active_rod >= 0:
		draw_tool()
	pass


func draw_tool() -> void:
	var x := float(4 - active_rod)
	for side: float in [-1.0, 1.0]:
		var last := Vector2.ZERO
		for index in range(26):
			var t := float(index) / 25.0
			var angle := 4.6 * clock - 2.4 * t
			var p := Vector3(x + 0.46 * cos(angle) * side, Carving.BEAM + 0.76 * sin(angle * 0.5) * side, 0.47 * sin(angle) * side)
			var point := instrument.on_frame(p)
			var visibility := smoothstep(-0.25, 0.11, p.z)
			if index == 0:
				draw_star(point, unit * 0.15, Color(gold, visibility))
			else:
				inlays.draw_line(last, point, Color(gold, (1.0 - t) * visibility), maxf(1.0, 0.024 * unit), true)
			last = point
	pass


## Glints follow the same three-dimensional path as the spinning jade.
func draw_constellation() -> void:
	if not clearing and clock > 1.4:
		return
	for index in range(instrument.flights.size()):
		var flight := instrument.flights[index]
		if flight <= 0.0:
			continue
		var fade := minf(1.0, flight * 3.0) * (1.0 - smoothstep(1.53, END_SECONDS, end_age))
		var point := instrument.heads[index]
		var color := gold if index % Instrument.ROWS < UPPER_BEADS else accent.lerp(gold, 0.32)
		draw_glow(point, unit * 0.43, Color(color, fade * 0.57))
		if index % 4 == 0:
			draw_star(point, unit * 0.13, Color(gold, fade))
	pass
