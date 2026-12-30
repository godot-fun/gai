class_name LavaLamp
extends VisualEffect

## Two opposing currents of molten wax. The large lobes draw material from the
## edges of the canvas, leaving room in the middle for chat and tool activity.
const LAVA_SHADER: Shader = preload("res://agent/views/visuals/lava_lamp/LavaLamp.gdshader")
## Position, radius, initial temperature. Keep the two principal currents out of phase.
const START_LAYOUT := [
	Vector4(0.274, 0.67, 0.196, 0.98), Vector4(0.735, 0.36, 0.207, 0.06),
	Vector4(0.068, 0.24, 0.114, 0.28), Vector4(0.938, 0.78, 0.095, 0.86),
	Vector4(0.388, 0.14, 0.046, 0.19), Vector4(0.61, 0.785, 0.040, 0.84),
	Vector4(0.498, 0.415, 0.014, 0.69), Vector4(0.348, 0.86, 0.029, 0.98),
	Vector4(0.82, 0.62, 0.016, 0.32),
]
const START_BLOBS := 9
const MAX_BLOBS := 16
const TOOL_LIFETIME := 4.0
const FRAGMENT_LIFETIME := 3.4
const BASE_RADIUS := 0.075
const TOOL_RADIUS := 0.06
const DROPLET_RADIUS := 0.032
const RUN_HEAT := 0.55
const REASONING_HEAT := 0.75
const MAX_HEAT_BOOST := 0.9
const HEAT_BOOST_GAIN := 9.0
const HEAT_BOOST_DECAY_PER_SECOND := 0.3
## Accelerations in viewport heights per second squared.
const BUOYANCY := 0.27
const DRAG_PER_SECOND := 1.4
const WANDER := 0.069
const REPULSION := 0.22
const PULSE_DECAY_PER_SECOND := 1.6
const GLOW_DECAY_PER_SECOND := 0.7
const ERROR_DECAY_PER_SECOND := 0.25
const END_SETTLE_MSEC := 1600
const END_DECAY_PER_SECOND := 1000.0 / END_SETTLE_MSEC
const PRESENCE_PER_SECOND := 3.0
## Matches the shader's uniform arrays. Each primary current includes a trailing lobe.
const MAX_LOBES := 32


class Blob extends RefCounted:
	var key: String = ""
	## Position in pixels.
	var position: Vector2
	var velocity: Vector2 = Vector2.ZERO
	## Radius in viewport-height units.
	var radius: float
	var temperature: float = 0.5
	var hue_tag: float = 0.5
	var wander_seed: float = 0.0
	var pulse: float = 0.0
	var glow: float = 0.0
	var error: float = 0.0
	var size_factor: float = 1.0
	var from_tool: bool = false
	var life_left := 0.0
	var home_x: float
	var wake := Vector2.ZERO


## Packs the simulation into one draw call. Six reservoir lobes, up to sixteen
## centers and one wake for each large ambient drop fit in the shader arrays.
class WaxSurface extends ColorRect:
	var lava_material := ShaderMaterial.new()
	var lobe_count := 0
	var shapes := PackedVector4Array()
	var effects := PackedVector4Array()

	func _init() -> void:
		name = "LavaSurface"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shapes.resize(MAX_LOBES)
		effects.resize(MAX_LOBES)
		lava_material.shader = LAVA_SHADER
		material = lava_material
		update_theme_presentation()
		pass

	func update_theme_presentation() -> void:
		lava_material.set_shader_parameter("background_color", Colors.app_background)
		lava_material.set_shader_parameter("accent_color", VisualColor.neon_color(ThemeColor.accent_theme_color()))
		lava_material.set_shader_parameter("error_color", Colors.error)
		lava_material.set_shader_parameter("light_mode", ThemeColor.is_light_theme())
		pass

	func add_lobe(center: Vector2, radius: float, stretch: float, state: Vector4) -> void:
		shapes[lobe_count] = Vector4(center.x, center.y, maxf(0.0001, radius), stretch)
		effects[lobe_count] = state
		lobe_count += 1
		pass

	## Two asymmetric pools outside the canvas feed the hot and cold currents.
	func add_reservoirs(aspect: float, unit: float, lamp_time: float) -> void:
		var hot := Vector4(0.5, 1.0, 0.0, 0.0)
		var cold := Vector4(0.5, 0.0, 0.0, 0.0)
		var wave := sin(lamp_time * 0.44)
		add_lobe(Vector2(aspect * 0.055, 1.07), unit * 0.32, 0.86, hot)
		add_lobe(Vector2(aspect * (0.213 + 0.038 * wave), 0.92 + 0.07 * wave), unit * 0.14, 1.1, hot)
		add_lobe(Vector2(aspect * 0.925, -0.09), unit * 0.335, 0.84, cold)
		add_lobe(Vector2(aspect * (0.791 + 0.043 * wave), 0.065 + 0.045 * wave), unit * 0.158, 1.1, cold)
		add_lobe(Vector2(aspect * 0.07, -0.10), unit * 0.21, 0.81, cold)
		add_lobe(Vector2(aspect * 0.948, 1.105), unit * 0.25, 0.72, hot)
		pass

	func render(blobs: Array[Blob], viewport: Vector2, lamp_time: float, presence: float, scale_factor: float) -> void:
		visible = presence > 0.001 and not blobs.is_empty()
		if not visible:
			return
		lobe_count = 0
		add_reservoirs(viewport.aspect(), scale_factor * presence, lamp_time)
		var wake_budget := MAX_LOBES - lobe_count - blobs.size()
		for blob: Blob in blobs:
			var radius := blob.radius * scale_factor * (1.0 + blob.pulse * 0.22) * blob.size_factor
			var phase := lamp_time * (0.4 + blob.hue_tag * 0.32) + blob.wander_seed
			var center := blob.position / viewport.y
			var tint := -1.0 - blob.hue_tag if blob.from_tool else blob.hue_tag
			var state := Vector4(tint, blob.temperature, blob.error, blob.glow)
			add_lobe(center, radius, 1.0 + 0.09 * sin(phase), state)
			if not blob.from_tool and blob.radius > 0.04 and wake_budget > 0:
				wake_budget -= 1
				var trail := (blob.wake - blob.position) / viewport.y
				var bend := Vector2(0.62 * sin(phase), 0.28 * cos(phase)) * radius
				var offset := trail.limit_length(radius * 1.5) * (1.85 + 0.34 * cos(phase)) + bend
				add_lobe(center + offset, radius * (0.48 + 0.13 * sin(phase)), 1.09, state)
		lava_material.set_shader_parameter("blob_count", lobe_count)
		lava_material.set_shader_parameter("blobs", shapes)
		lava_material.set_shader_parameter("blob_fx", effects)
		lava_material.set_shader_parameter("aspect", viewport.x / viewport.y)
		lava_material.set_shader_parameter("lamp_time", lamp_time)
		lava_material.set_shader_parameter("presence", presence)
		pass


var surface: WaxSurface
var blobs: Array[Blob] = []
## Convection resumes when a burst of concurrent tool calls releases its slots.
var displaced: Array[Blob] = []
var running: bool = false
var reasoning: bool = false
var heat_boost: float = 0.0
var presence: float = 0.0
var lamp_time: float = 0.0
var last_size := Vector2.ZERO
var rng := RandomNumberGenerator.new()


func is_overlay() -> bool:
	return false


func _ready() -> void:
	super._ready()
	surface = WaxSurface.new()
	add_child(surface)
	apply_shader_state()
	pass


func fade_out_seconds() -> float:
	return 0.5


func on_agent_start(_session_id: int) -> void:
	running = true
	reasoning = false
	heat_boost = 0.0
	presence = 0.0
	blobs.clear()
	displaced.clear()
	lamp_time = 0.0
	last_size = viewport_size()
	for seed_blob: Vector4 in START_LAYOUT:
		var jitter := Vector2(rng.randf_range(-0.015, 0.015), rng.randf_range(-0.03, 0.03))
		var pos := Vector2(seed_blob.x, seed_blob.y) + jitter
		var blob := add_blob("", pos * last_size, seed_blob.z, rng.randf())
		blob.temperature = seed_blob.w
		blob.velocity.y = (0.5 - blob.temperature) * last_size.y * 0.17
	pass


func on_agent_end(_session_id: int, error_message: String) -> void:
	running = false
	displaced.clear()
	heat_boost = 0.0
	if StringUtils.is_not_blank(error_message):
		for blob: Blob in blobs:
			blob.error = 1.0
	if not is_inside_tree():
		return
	var start_msec := Time.get_ticks_msec()
	while not running and Time.get_ticks_msec() - start_msec < END_SETTLE_MSEC and not blobs.is_empty():
		await get_tree().process_frame
	pass


func on_turn_start(_session_id: int) -> void:
	reasoning = false
	heat_boost = minf(heat_boost + 0.3, MAX_HEAT_BOOST)
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty():
		return
	reasoning = stream_kind == OpenAiClient.STREAM_KIND_REASONING
	if not reasoning:
		heat_boost = minf(heat_boost + stream_energy_for_length(chunk.length()) * HEAT_BOOST_GAIN, MAX_HEAT_BOOST)
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if find_blob(tool_call_id) != null:
		return
	if blobs.size() >= MAX_BLOBS and not recycle_drop():
		blobs.remove_at(0)
	var anchor := tool_anchor(tool_name) * viewport_size()
	var blob := add_blob(tool_call_id, anchor, TOOL_RADIUS, hue_tag_for(tool_name))
	blob.size_factor = 0.18
	blob.temperature = 0.6
	blob.pulse = 1.0
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var blob := find_blob(tool_call_id)
	if blob == null:
		return
	blob.life_left = TOOL_LIFETIME
	if not result.is_error:
		blob.key = ""
		blob.temperature = 1.0
		blob.velocity.y = -viewport_size().y * 0.22
		blob.pulse = 1.0
		blob.glow = 1.0
		return
	blob.error = 1.0
	blob.radius *= 0.6
	# Reserve both slots before spawning so the second droplet cannot evict the first.
	while blobs.size() > MAX_BLOBS - 2:
		if not recycle_drop():
			break
	blob.key = ""
	for index in range(mini(2, MAX_BLOBS - blobs.size())):
		var droplet := add_blob("", blob.position, DROPLET_RADIUS, blob.hue_tag)
		droplet.error = 1.0
		droplet.from_tool = true
		droplet.life_left = FRAGMENT_LIFETIME
		droplet.velocity = Vector2.from_angle(rng.randf_range(0.0, 1.0) + index * PI) * viewport_size().y * 0.32
	blob.velocity += Vector2(rng.randf_range(-1.0, 1.0), -1.0) * viewport_size().y * 0.18
	pass


func add_blob(key: String, pos: Vector2, radius: float, hue_tag: float) -> Blob:
	var blob := Blob.new()
	blob.key = key
	blob.from_tool = not key.is_empty()
	blob.position = pos
	blob.home_x = pos.x / viewport_size().x
	blob.wake = pos
	blob.radius = radius
	blob.hue_tag = hue_tag
	blob.wander_seed = rng.randf() * TAU
	blobs.append(blob)
	return blob


func find_blob(key: String) -> Blob:
	for blob: Blob in blobs:
		if blob.key == key:
			return blob
	return null


## Recycle completed tool drops before disturbing the convection currents.
func recycle_drop() -> bool:
	var evict_index := -1
	for index in range(blobs.size()):
		if not blobs[index].key.is_empty():
			continue
		if blobs[index].from_tool:
			evict_index = index
			break
		if evict_index < 0 or blobs[index].radius < blobs[evict_index].radius:
			evict_index = index
	if evict_index < 0:
		return false
	if not blobs[evict_index].from_tool:
		displaced.append(blobs[evict_index])
	blobs.remove_at(evict_index)
	return true


func heater_power() -> float:
	if not running:
		return 0.0
	return (REASONING_HEAT if reasoning else RUN_HEAT) + heat_boost


func viewport_size() -> Vector2:
	return size if size.x > 1.0 and size.y > 1.0 else Vector2(1280.0, 720.0)


func _process(delta: float) -> void:
	if not visible:
		return
	step_lamp(minf(delta, 1.0 / 20.0))
	apply_shader_state()
	pass


func on_resized() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	if last_size != Vector2.ZERO:
		for blob: Blob in blobs + displaced:
			blob.position *= size / last_size
			blob.wake *= size / last_size
			blob.velocity *= size / last_size
	last_size = size
	pass


## Keep the projected wax area proportional to the available canvas on narrow windows.
static func wax_scale(viewport: Vector2) -> float:
	return minf(1.1, pow(viewport.aspect() / 1.78, 0.68))


func step_lamp(delta: float) -> void:
	heat_boost = move_toward(heat_boost, 0.0, HEAT_BOOST_DECAY_PER_SECOND * delta)
	presence = move_toward(presence, 1.0 if running else 0.0, delta * (PRESENCE_PER_SECOND if running else END_DECAY_PER_SECOND))
	var viewport := viewport_size()
	var power := heater_power()
	lamp_time += delta * (0.72 + power * 0.45)
	var scale_px := viewport.y * wax_scale(viewport)
	separate_blobs(scale_px, delta)
	for blob: Blob in blobs:
		advect(blob, viewport, scale_px, power, delta)
		update_drop(blob, delta)
	for index in range(blobs.size() - 1, -1, -1):
		if blobs[index].size_factor <= 0.0:
			blobs.remove_at(index)
	while running and not displaced.is_empty() and blobs.size() < MAX_BLOBS:
		var returning: Blob = displaced.pop_back()
		returning.size_factor = 0.0
		blobs.push_front(returning)
	pass


## Convection and horizontal return flow, in viewport-relative units.
func advect(blob: Blob, viewport: Vector2, scale_px: float, power: float, delta: float) -> void:
	var radius_px := blob.radius * scale_px * blob.size_factor
	var height := clampf((viewport.y - blob.position.y) / viewport.y, 0.0, 1.0)
	# Retain heat during transit. Small drops exchange heat faster than the large masses.
	var exchange := clampf(BASE_RADIUS / blob.radius, 0.78, 1.4)
	var heating := power * (1.0 - smoothstep(0.08, 0.26, height))
	var cooling := 0.013 + 0.55 * smoothstep(0.72, 0.94, height)
	blob.temperature = clampf(blob.temperature + (heating - cooling) * exchange * delta, 0.0, 1.0)
	var lift := (0.5 - blob.temperature) * (0.72 + power * 0.32 + blob.hue_tag * 0.24) if running else 1.8
	blob.velocity.y += lift * BUOYANCY * viewport.y * delta
	var current := sin(lamp_time * (0.39 + blob.hue_tag * 0.19) + blob.wander_seed + height * 3.5)
	var restoring := blob.home_x * viewport.x - blob.position.x
	blob.velocity.x += (current * WANDER * scale_px + restoring * 0.85) * delta
	blob.velocity *= exp(-DRAG_PER_SECOND * delta)
	blob.position += blob.velocity * delta
	# A viscous wake follows the actual path and retains its direction at a turn.
	blob.wake = blob.wake.lerp(blob.position, 1.0 - exp(-delta * 0.63))
	blob.position.x = clampf(blob.position.x, radius_px * 0.6, viewport.x - radius_px * 0.6)
	if blob.position.y < radius_px * 0.15:
		blob.position.y = radius_px * 0.15
		blob.velocity.y = absf(blob.velocity.y) * 0.3
	if running and blob.position.y > viewport.y + radius_px * 0.25:
		blob.position.y = viewport.y + radius_px * 0.25
		blob.velocity.y = -absf(blob.velocity.y) * 0.3
	pass


func update_drop(blob: Blob, delta: float) -> void:
	blob.pulse = move_toward(blob.pulse, 0.0, PULSE_DECAY_PER_SECOND * delta)
	blob.glow = move_toward(blob.glow, 0.0, GLOW_DECAY_PER_SECOND * delta)
	if not running:
		blob.size_factor = move_toward(blob.size_factor, 0.0, END_DECAY_PER_SECOND * delta)
		return
	blob.error = move_toward(blob.error, 0.0, ERROR_DECAY_PER_SECOND * delta)
	blob.size_factor = move_toward(blob.size_factor, 1.0, 4.0 * delta)
	if blob.from_tool and blob.key.is_empty():
		blob.life_left = maxf(0.0, blob.life_left - delta)
		blob.size_factor = minf(blob.size_factor, smoothstep(0.0, 1.4, blob.life_left))
	pass


## Overlap enough to fuse, then push apart with equal impulses before integrating positions.
func separate_blobs(scale_px: float, delta: float) -> void:
	for index in range(blobs.size()):
		var blob := blobs[index]
		for next in range(index + 1, blobs.size()):
			var other := blobs[next]
			var gap := blob.position - other.position
			var reach := (blob.radius * blob.size_factor + other.radius * other.size_factor) * scale_px * 0.82
			var distance := gap.length()
			if distance > 0.001 and distance < reach:
				var impulse := gap / distance * REPULSION * scale_px * (1.0 - distance / reach) * delta
				blob.velocity += impulse
				other.velocity -= impulse
	pass


func apply_shader_state() -> void:
	if surface != null:
		var viewport := viewport_size()
		surface.render(blobs, viewport, lamp_time, presence, wax_scale(viewport))
	pass


func on_theme_changed() -> void:
	surface.update_theme_presentation()
	pass


func on_theme_color_changed() -> void:
	surface.update_theme_presentation()
	pass


## Stable hue offset for a tool's wax.
static func hue_tag_for(tool_name: String) -> float:
	return float(absi(tool_name.hash()) % 1000) / 1000.0
