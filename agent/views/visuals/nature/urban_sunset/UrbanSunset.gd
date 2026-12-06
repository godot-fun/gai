class_name UrbanSunset
extends VisualEffect

## A Godot interpretation of amycardoso's MIT-licensed p5 sketch "Urban Sunset":
## https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/urban-sunset
##
## One canvas shader paints the sky exactly as the source's WebGL shader does: the autumn-leaf to
## dim-grey ramp, the warm light pooled on the top edge, the sun bloom, three wispy cloud bands,
## the extra peach texture, the vignette and the gamma lift. The skyline is CPU drawn above it -
## coffee-bean buildings with their lit windows, the power poles with their insulators, the
## sagging wires and the ground - so windows can flicker, wires can sway in the agent's wind and
## the whole city can regenerate per run, like the source's "R".
##
## Source coordinates are kept everywhere: the sketch composes on a 400x600 portrait canvas, so
## [method unit_scale] maps its 600px height onto the overlay and the city simply keeps growing
## sideways on a wide window.
##
## Sky and skyline paint into one offscreen buffer inside [member composite_viewport] and the
## finished picture is laid over the chat once, at [constant OVERLAY_OPACITY]. Cutting the sky and
## the coffee-bean buildings out of a single alpha is what keeps that dark bottom band from turning
## into a solid block over the transcript behind it.

const SKY_SHADER: Shader = preload("res://agent/views/visuals/nature/urban_sunset/UrbanSunsetSky.gdshader")
const SOURCE_WIDTH := 400.0
const SOURCE_HEIGHT := 600.0
## A very narrow window still shows this much city, so the skyline never thins out to one block.
const MIN_FRAME_WIDTH := SOURCE_WIDTH * 0.5
## The skyline stands on 0.88 of the source canvas; poles are planted 20px below that line.
const SKYLINE_Y := 0.88
const POLE_FOOT_OFFSET := 20.0
## The source's building generator.
const BUILDING_MIN_WIDTH := 35.0
const BUILDING_WIDTH_SPREAD := 60.0
const BUILDING_MIN_HEIGHT := 50.0
const BUILDING_HEIGHT_SPREAD := 130.0
const ANTENNA_CHANCE := 0.3
const ANTENNA_MIN_HEIGHT := 10.0
const ANTENNA_HEIGHT_SPREAD := 20.0
const WINDOW_MARGIN := 8.0
const WINDOW_SPACING := Vector2(12.0, 14.0)
const WINDOW_SIZE := Vector2(6.0, 8.0)
## Share of grid cells that carry a window at all, and of those that are lit.
const WINDOW_PRESENCE := 0.7
const WINDOW_LIT_CHANCE := 0.3
## One pole every 120 source px from x=60, matching the source's 0.15 / 0.45 / 0.75 spread.
const POLE_SPACING := 120.0
const POLE_FIRST_X := 60.0
const POLE_MIN_HEIGHT := 180.0
const POLE_HEIGHT_SPREAD := 40.0
const CROSSBAR_MIN_WIDTH := 40.0
const CROSSBAR_WIDTH_SPREAD := 20.0
## Distance from the pole top down to its crossbar, in the source's generateCityscape().
const CROSSBAR_FROM_TOP := 30.0
const INSULATOR_POSITIONS: Array[float] = [-0.4, -0.2, 0.0, 0.2, 0.4]
const WIRE_ATTACH_OFFSETS: Array[float] = [0.0, 15.0, 30.0]
const WIRE_LEAD_LENGTH := 50.0
const WIRE_LEAD_SAG := 10.0
const WIRE_SEGMENTS := 14
## The whole scene is composited into one buffer and drawn once at this alpha, so the dark
## skyline band never becomes fully opaque over the transcript behind it.
const OVERLAY_OPACITY := 0.88
## The composited buffer itself is opaque; the display rect applies [constant OVERLAY_OPACITY].
const BUFFER_OPACITY := 1.0
const COFFEE_BEAN := Color(50.0 / 255.0, 33.0 / 255.0, 33.0 / 255.0)
const WINDOW_COLOR := Color(238.0 / 255.0, 110.0 / 255.0, 18.0 / 255.0, 180.0 / 255.0)
const ENERGY_DECAY := 0.70
const REASONING_DECAY := 0.48
const PULSE_DECAY := 0.90
const ENERGY_RISE_SPEED := 4.2
const ENERGY_FALL_SPEED := 1.9
const PULSE_RISE_SPEED := 6.0
const PULSE_FALL_SPEED := 2.8


## One coffee-bean tower, placed by its left edge and made taller than the skyline so the ground
## fill can cover its foot.
class Building extends RefCounted:
	var x := 0.0
	var width := 0.0
	var height := 0.0
	## 0 disables the roof antenna, exactly like the source's hasAntenna roll.
	var antenna_height := 0.0
	var windows: Array[LitWindow] = []


## One window cell in building-local source pixels; only lit ones are painted.
class LitWindow extends RefCounted:
	var offset := Vector2.ZERO
	var size := Vector2.ZERO
	var lit := false
	## Flicker timing, so a whole facade never breathes in step.
	var phase := 0.0
	var rate := 1.0


## A power pole: a post, a crossbar and five insulators.
class PowerPole extends RefCounted:
	var x := 0.0
	var ground_y := 0.0
	var height := 0.0
	var crossbar_width := 0.0
	## Distance from the pole top down to its crossbar.
	var crossbar_y := 0.0


## One catenary between two attaches, drawn as a sampled quadratic curve.
class Wire extends RefCounted:
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var sag := 0.0
	var phase := 0.0


## The skyline above the shader: buildings, windows, poles, wires and the ground.
class SkylineLayer extends Control:
	var host: UrbanSunset

	func _draw() -> void:
		if host != null:
			host.draw_scene(self)
		pass


var composite_viewport: SubViewport
var display: TextureRect
var canvas: ColorRect
var shader_material: ShaderMaterial
var layer: SkylineLayer
var rng := RandomNumberGenerator.new()
var cloud_seed := 0.0
## Layout seed; regenerating the city picks a new one, resizing keeps it so the skyline holds still.
var city_seed := 0
var elapsed := 0.0
var cloud_time := 0.0
var buildings: Array[Building] = []
var power_poles: Array[PowerPole] = []
var wires: Array[Wire] = []
var response_energy := 0.0
var reasoning_energy := 0.0
var tool_pulse := 0.0
var success_pulse := 0.0
var failure_pulse := 0.0
var target_response_energy := 0.0
var target_reasoning_energy := 0.0
var target_tool_pulse := 0.0
var target_success_pulse := 0.0
var target_failure_pulse := 0.0


func _ready() -> void:
	super._ready()
	# Sky and skyline composite into one opaque buffer, so the shapes never blend against the chat
	# one by one; the display rect then lays the finished picture down at a single alpha.
	composite_viewport = SubViewport.new()
	composite_viewport.name = "UrbanSunsetComposite"
	composite_viewport.disable_3d = true
	composite_viewport.transparent_bg = false
	composite_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(composite_viewport)

	canvas = ColorRect.new()
	canvas.name = "UrbanSunsetCanvas"
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shader_material = ShaderMaterial.new()
	shader_material.shader = SKY_SHADER
	canvas.material = shader_material
	composite_viewport.add_child(canvas)

	layer = SkylineLayer.new()
	layer.name = "UrbanSunsetSkyline"
	layer.host = self
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	composite_viewport.add_child(layer)

	display = TextureRect.new()
	display.name = "UrbanSunsetDisplay"
	display.texture = composite_viewport.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.stretch_mode = TextureRect.STRETCH_SCALE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	display.modulate = Color(1.0, 1.0, 1.0, OVERLAY_OPACITY)
	display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	display.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(display)

	resized.connect(on_resized)
	reseed_scene()
	layout_scene()
	pass


func _process(delta: float) -> void:
	if not visible or shader_material == null:
		return
	var frame_delta := minf(delta, 0.1)
	elapsed += frame_delta
	# Streaming and tool work push the clouds along; an idle run drifts at the source's pace.
	cloud_time += frame_delta * (1.0 + response_energy * 1.6 + reasoning_energy * 0.9 + tool_pulse * 0.8)
	decay_targets(frame_delta)
	response_energy = smooth_energy(response_energy, target_response_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED)
	reasoning_energy = smooth_energy(reasoning_energy, target_reasoning_energy, frame_delta, ENERGY_RISE_SPEED, ENERGY_FALL_SPEED * 0.8)
	tool_pulse = smooth_energy(tool_pulse, target_tool_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	success_pulse = smooth_energy(success_pulse, target_success_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	failure_pulse = smooth_energy(failure_pulse, target_failure_pulse, frame_delta, PULSE_RISE_SPEED, PULSE_FALL_SPEED)
	update_dynamic_uniforms()
	if layer != null:
		layer.queue_redraw()
	pass


func on_agent_start(_session_id: int) -> void:
	elapsed = 0.0
	cloud_time = 0.0
	response_energy = 0.0
	reasoning_energy = 0.0
	tool_pulse = 0.0
	success_pulse = 0.0
	failure_pulse = 0.0
	reset_targets()
	reseed_scene()
	layout_scene()
	pass


func on_turn_start(_session_id: int) -> void:
	target_reasoning_energy = maxf(target_reasoning_energy, 0.30)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	var impulse := clampf(float(chunk.length()) / 90.0, 0.05, 0.30)
	if stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		target_reasoning_energy = minf(target_reasoning_energy + impulse, 1.0)
	else:
		target_response_energy = minf(target_response_energy + impulse, 1.0)
	pass


func on_message_complete(_session_id: int, _usage: OpenAiUsage) -> void:
	target_success_pulse = maxf(target_success_pulse, 0.42)
	pass


func on_tool_execution_start(_session_id: int, _tool_call_id: String, _tool_name: String, _args: Dictionary[String, Variant]) -> void:
	target_tool_pulse = 1.0
	pass


func on_tool_execution_end(_session_id: int, _tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	if result.is_error:
		target_failure_pulse = 1.0
	else:
		target_success_pulse = 1.0
	pass


## A new city and a re-seeded cloud field, standing in for the source's "R" key.
func reseed_scene() -> void:
	rng.randomize()
	cloud_seed = rng.randf_range(0.0, 100.0)
	city_seed = rng.randi()
	build_city()
	pass


func on_resized() -> void:
	layout_scene()
	pass


## Every child lives inside the composite viewport, so it needs an explicit size per resize;
## the same seed then rebuilds the same towers and simply extends the row to the new width.
func layout_scene() -> void:
	if composite_viewport == null:
		return
	var view := size.max(Vector2.ONE)
	var viewport_size := Vector2i(maxi(roundi(view.x), 1), maxi(roundi(view.y), 1))
	if composite_viewport.size != viewport_size:
		composite_viewport.size = viewport_size
	for child: Control in [canvas, layer]:
		child.position = Vector2.ZERO
		child.size = Vector2(viewport_size)
	build_city()
	if layer != null:
		layer.queue_redraw()
	update_static_uniforms()
	update_dynamic_uniforms()
	pass


func set_visual_visible(should_show: bool, animated: bool) -> void:
	super.set_visual_visible(should_show, animated)
	if composite_viewport != null:
		composite_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if should_show else SubViewport.UPDATE_DISABLED
	pass


## Screen pixels per source pixel: the city keeps the source's 400x600 proportions.
func unit_scale() -> float:
	return maxf(size.y, 1.0) / SOURCE_HEIGHT


## Visible width in source pixels, widened to [constant MIN_FRAME_WIDTH] on a narrow window.
func frame_source_width() -> float:
	return maxf(size.x / unit_scale(), MIN_FRAME_WIDTH)


func build_city() -> void:
	var city_rng := RandomNumberGenerator.new()
	city_rng.seed = city_seed
	buildings.clear()
	power_poles.clear()
	wires.clear()
	var frame_width := frame_source_width()
	var x := -60.0
	while x < frame_width + 60.0:
		var building := create_building(x, city_rng)
		buildings.append(building)
		x += building.width - 2.0 + city_rng.randf_range(0.0, 5.0)
	build_power_line(frame_width, city_rng)
	pass


func create_building(x: float, city_rng: RandomNumberGenerator) -> Building:
	var building := Building.new()
	building.x = x
	building.width = BUILDING_MIN_WIDTH + city_rng.randf_range(0.0, BUILDING_WIDTH_SPREAD)
	building.height = BUILDING_MIN_HEIGHT + city_rng.randf_range(0.0, BUILDING_HEIGHT_SPREAD)
	if city_rng.randf() < ANTENNA_CHANCE:
		building.antenna_height = ANTENNA_MIN_HEIGHT + city_rng.randf_range(0.0, ANTENNA_HEIGHT_SPREAD)
	create_windows(building, city_rng)
	return building


func create_windows(building: Building, city_rng: RandomNumberGenerator) -> void:
	var columns := int(floor((building.width - WINDOW_MARGIN * 2.0) / WINDOW_SPACING.x))
	var rows := int(floor((building.height - WINDOW_MARGIN * 2.0) / WINDOW_SPACING.y))
	for row in range(rows):
		for column in range(columns):
			if city_rng.randf() > WINDOW_PRESENCE:
				continue
			var spec := LitWindow.new()
			spec.offset = Vector2(WINDOW_MARGIN + float(column) * WINDOW_SPACING.x, WINDOW_MARGIN + float(row) * WINDOW_SPACING.y)
			spec.size = WINDOW_SIZE
			spec.lit = city_rng.randf() > 1.0 - WINDOW_LIT_CHANCE
			spec.phase = city_rng.randf_range(0.0, TAU)
			spec.rate = city_rng.randf_range(0.6, 2.2)
			building.windows.append(spec)
	pass


func build_power_line(frame_width: float, city_rng: RandomNumberGenerator) -> void:
	var pole_x := POLE_FIRST_X
	while pole_x < frame_width:
		var pole := PowerPole.new()
		pole.x = pole_x
		pole.ground_y = SKYLINE_Y * SOURCE_HEIGHT + POLE_FOOT_OFFSET
		pole.height = POLE_MIN_HEIGHT + city_rng.randf_range(0.0, POLE_HEIGHT_SPREAD)
		pole.crossbar_width = CROSSBAR_MIN_WIDTH + city_rng.randf_range(0.0, CROSSBAR_WIDTH_SPREAD)
		pole.crossbar_y = pole.height - CROSSBAR_FROM_TOP
		power_poles.append(pole)
		pole_x += POLE_SPACING
	for index in range(power_poles.size() - 1):
		connect_poles(power_poles[index], power_poles[index + 1], city_rng)
	lead_in_wires(frame_width, city_rng)
	pass


## Three parallel wires between two poles, each with its own sag and sway phase.
func connect_poles(first: PowerPole, second: PowerPole, city_rng: RandomNumberGenerator) -> void:
	for offset: float in WIRE_ATTACH_OFFSETS:
		var wire := Wire.new()
		wire.from = Vector2(first.x, first.ground_y - first.crossbar_y + offset)
		wire.to = Vector2(second.x, second.ground_y - second.crossbar_y + offset)
		wire.sag = 15.0 + city_rng.randf_range(0.0, 10.0)
		wire.phase = city_rng.randf_range(0.0, TAU)
		wires.append(wire)
	pass


## The source also runs the lines off both frame edges, into the dark.
func lead_in_wires(frame_width: float, city_rng: RandomNumberGenerator) -> void:
	if power_poles.is_empty():
		return
	var first := power_poles[0]
	var last := power_poles[power_poles.size() - 1]
	for offset: float in WIRE_ATTACH_OFFSETS:
		var leading := Wire.new()
		leading.from = Vector2(-WIRE_LEAD_LENGTH, first.ground_y - first.crossbar_y + offset + POLE_FOOT_OFFSET)
		leading.to = Vector2(first.x, first.ground_y - first.crossbar_y + offset)
		leading.sag = WIRE_LEAD_SAG
		leading.phase = city_rng.randf_range(0.0, TAU)
		wires.append(leading)
		var trailing := Wire.new()
		trailing.from = Vector2(last.x, last.ground_y - last.crossbar_y + offset)
		trailing.to = Vector2(frame_width + WIRE_LEAD_LENGTH, last.ground_y - last.crossbar_y + offset + POLE_FOOT_OFFSET)
		trailing.sag = WIRE_LEAD_SAG
		trailing.phase = city_rng.randf_range(0.0, TAU)
		wires.append(trailing)
	pass


func update_static_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("render_size", size.max(Vector2.ONE))
	shader_material.set_shader_parameter("cloud_seed", cloud_seed)
	shader_material.set_shader_parameter("overlay_opacity", BUFFER_OPACITY)
	pass


func update_dynamic_uniforms() -> void:
	if shader_material == null:
		return
	shader_material.set_shader_parameter("elapsed", elapsed)
	shader_material.set_shader_parameter("cloud_time", cloud_time)
	shader_material.set_shader_parameter("response_energy", response_energy)
	shader_material.set_shader_parameter("reasoning_energy", reasoning_energy)
	shader_material.set_shader_parameter("tool_pulse", tool_pulse)
	shader_material.set_shader_parameter("success_pulse", success_pulse)
	shader_material.set_shader_parameter("failure_pulse", failure_pulse)
	pass


func decay_targets(delta: float) -> void:
	target_response_energy = move_toward(target_response_energy, 0.0, delta * ENERGY_DECAY)
	target_reasoning_energy = move_toward(target_reasoning_energy, 0.0, delta * REASONING_DECAY)
	target_tool_pulse = move_toward(target_tool_pulse, 0.0, delta * PULSE_DECAY)
	target_success_pulse = move_toward(target_success_pulse, 0.0, delta * PULSE_DECAY)
	target_failure_pulse = move_toward(target_failure_pulse, 0.0, delta * PULSE_DECAY)
	pass


func reset_targets() -> void:
	target_response_energy = 0.0
	target_reasoning_energy = 0.0
	target_tool_pulse = 0.0
	target_success_pulse = 0.0
	target_failure_pulse = 0.0
	pass


static func smooth_energy(current: float, target: float, delta: float, rise_speed: float, fall_speed: float) -> float:
	var speed := rise_speed if target > current else fall_speed
	return lerpf(current, target, 1.0 - exp(-speed * delta))


## Wind in the wires: reasoning bends them, streaming barely moves them.
func wire_sway(wire: Wire) -> float:
	return (0.6 + reasoning_energy * 1.6) * sin(elapsed * 0.9 + wire.phase)


## Lit windows breathe; a finished reply or a good tool result lights the city up.
func window_alpha(spec: LitWindow) -> float:
	var flicker := 0.72 + 0.28 * sin(elapsed * spec.rate + spec.phase)
	var lift := 1.0 + success_pulse * 0.55 - failure_pulse * 0.30
	return clampf(WINDOW_COLOR.a * flicker * lift, 0.0, 1.0)


## Source draw order: buildings, poles, wires, then the ground fill over their feet.
func draw_scene(target: CanvasItem) -> void:
	draw_buildings(target)
	draw_power_poles(target)
	draw_wires(target)
	draw_ground(target)
	pass


func draw_buildings(target: CanvasItem) -> void:
	var unit := unit_scale()
	var base := SKYLINE_Y * SOURCE_HEIGHT
	for building: Building in buildings:
		var roof := base - building.height
		# The source runs every tower 50px past the base; the ground fill hides the extra foot.
		target.draw_rect(Rect2(building.x * unit, roof * unit, building.width * unit, (building.height + 50.0) * unit), COFFEE_BEAN)
		if building.antenna_height > 0.0:
			target.draw_rect(Rect2(
				(building.x + building.width * 0.5 - 1.0) * unit,
				(roof - building.antenna_height) * unit,
				2.0 * unit,
				building.antenna_height * unit), COFFEE_BEAN)
		for spec: LitWindow in building.windows:
			if not spec.lit:
				continue
			target.draw_rect(Rect2(
				(building.x + spec.offset.x) * unit,
				(roof + spec.offset.y) * unit,
				spec.size.x * unit,
				spec.size.y * unit), Color(WINDOW_COLOR, window_alpha(spec)))
	pass


func draw_power_poles(target: CanvasItem) -> void:
	var unit := unit_scale()
	for pole: PowerPole in power_poles:
		target.draw_rect(Rect2(
			(pole.x - 3.0) * unit,
			(pole.ground_y - pole.height) * unit,
			6.0 * unit,
			(pole.height + 30.0) * unit), COFFEE_BEAN)
		target.draw_rect(Rect2(
			(pole.x - pole.crossbar_width * 0.5) * unit,
			(pole.ground_y - pole.crossbar_y - 3.0) * unit,
			pole.crossbar_width * unit,
			6.0 * unit), COFFEE_BEAN)
		for insulator_position: float in INSULATOR_POSITIONS:
			target.draw_rect(Rect2(
				(pole.x + insulator_position * pole.crossbar_width - 2.0) * unit,
				(pole.ground_y - pole.crossbar_y - 8.0) * unit,
				4.0 * unit,
				12.0 * unit), COFFEE_BEAN)
	pass


func draw_wires(target: CanvasItem) -> void:
	var unit := unit_scale()
	var wire_width := maxf(1.0, 1.5 * unit)
	for wire: Wire in wires:
		# Quadratic control point below both ends, exactly like the source's quadraticVertex().
		var control := Vector2((wire.from.x + wire.to.x) * 0.5, maxf(wire.from.y, wire.to.y) + wire.sag + wire_sway(wire))
		var points := PackedVector2Array()
		for index in range(WIRE_SEGMENTS + 1):
			var t := float(index) / float(WIRE_SEGMENTS)
			var along := wire.from.lerp(control, t)
			points.append(along.lerp(control.lerp(wire.to, t), t) * unit)
		target.draw_polyline(points, COFFEE_BEAN, wire_width, true)
	pass


func draw_ground(target: CanvasItem) -> void:
	var base := SKYLINE_Y * SOURCE_HEIGHT * unit_scale()
	target.draw_rect(Rect2(0.0, base, size.x, maxf(size.y - base, 0.0)), COFFEE_BEAN)
	pass
