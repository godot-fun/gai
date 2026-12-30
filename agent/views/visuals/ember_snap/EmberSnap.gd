class_name EmberSnap
extends VisualEffect

## Ember Snap burns a hole through the screen wherever a tool works: a white-hot rim over dark
## chat (a deep accent edge on light chat), licking flame tongues, glowing char cracks, rising
## sparks and heat haze. The palette is derived from the theme accent, so the burn always
## belongs to the active theme color.
## Tool zones stay hot while work is active, bloom on success, and keep smoldering red embers
## after failure until the turn or run settles.

const EMBER_SNAP_SHADER: Shader = preload("res://agent/views/visuals/ember_snap/EmberSnap.gdshader")
const MAX_ZONES := 6
const ZONE_RADIUS := 0.11
const ZONE_JITTER := 0.035
const ACTIVE_PROGRESS := 0.72
const DISSOLVE_SPEED := 1.05
const REFORM_SPEED := 1.15
const MIN_TOOL_DISPLAY_SECONDS := 0.75
const RED_DECAY_PER_SECOND := 0.28
const ACTIVITY_GAIN := 5.5
const ACTIVITY_DECAY_PER_SECOND := 0.45
## Ambient embers drift over the whole screen for the entire run, so the effect never blinks
## out between tools; streamed answer text briefly thickens the drift.
const AMBIENT_EMBERS := 0.09
const AMBIENT_BOOST := 0.3
const AMBIENT_RAMP_PER_SECOND := 0.35
const END_PROGRESS_MAX := 0.95
const END_SNAP_SECONDS := 1.65
const ERROR_END_PROGRESS := 1.15
const END_HOLD_MSEC := 180
## How long a finished zone stays alive after reforming so its closing bloom can play.
const COMPLETE_LINGER_SECONDS := 1.15
## Ember hue follows the theme accent. On dark chat the core burns toward near-white; on a
## light page a lighter line would vanish, so the core stays the deepest saturated accent and
## the char cools to a desaturated one.
const EMBER_HUE_OFFSET := 0.02
const EMBER_CORE_MIX_DARK := 0.7
const LIGHT_CORE_VALUE := 0.52
const LIGHT_CORE_SAT_MUL := 1.15


class Zone extends RefCounted:
	var key: String = ""
	## Center in screen UV.
	var center: Vector2 = Vector2(0.5, 0.5)
	## Reach in viewport-height units.
	var radius: float = ZONE_RADIUS
	var noise_seed: float = 0.0
	var progress: float = 0.0
	var target: float = ACTIVE_PROGRESS
	var display_seconds: float = 0.0
	var active: bool = true
	var completed: bool = false
	var failed: bool = false
	var red: float = 0.0
	## Seconds since the tool ignited this zone; drives the flash and shock ring.
	var ignite_seconds: float = 0.0
	## Seconds since the tool finished, or -1 while it still runs; drives the closing bloom.
	var complete_seconds: float = -1.0


var surface_rect: ColorRect
var snap_material: ShaderMaterial
var zones: Array[Zone] = []
## Sessions currently running; the ambient ember drift stays alive while any of them lasts.
var run_sessions: Dictionary[int, bool] = {}
var activity_energy: float = 0.0
## Ember drift density handed to the shader: a steady floor plus a boost from streaming text.
var ambient_embers: float = 0.0
var end_progress: float = 0.0
var end_target: float = 0.0
var end_red: float = 0.0
var shader_time: float = 0.0


func is_overlay() -> bool:
	return true


func _ready() -> void:
	super._ready()
	surface_rect = ColorRect.new()
	surface_rect.name = "EmberSnapSurface"
	surface_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	snap_material = ShaderMaterial.new()
	snap_material.shader = EMBER_SNAP_SHADER
	surface_rect.material = snap_material
	add_child(surface_rect)
	update_theme_presentation()
	apply_shader_state()
	pass


func on_theme_changed() -> void:
	update_theme_presentation()
	pass


func on_theme_color_changed() -> void:
	update_theme_presentation()
	pass


func fade_in_seconds() -> float:
	return 0.12


func fade_out_seconds() -> float:
	return 0.6


func on_agent_start(session_id: int) -> void:
	run_sessions[session_id] = true
	zones.clear()
	activity_energy = 0.0
	end_progress = 0.0
	end_target = 0.0
	end_red = 0.0
	apply_shader_state()
	pass


func on_agent_end(session_id: int, error_message: String) -> void:
	run_sessions.erase(session_id)
	for zone: Zone in zones:
		zone.target = 0.0
		zone.active = false
	end_target = ERROR_END_PROGRESS if StringUtils.is_not_blank(error_message) else END_PROGRESS_MAX
	end_red = 1.0 if StringUtils.is_not_blank(error_message) else 0.0
	if not is_inside_tree():
		return
	var limit_msec := int(END_SNAP_SECONDS * 1000.0) + 350
	var start_msec := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start_msec < limit_msec and end_progress < end_target:
		await get_tree().process_frame
	await get_tree().create_timer(END_HOLD_MSEC / 1000.0).timeout
	pass


func on_turn_end(_session_id: int) -> void:
	for zone: Zone in zones:
		zone.target = 0.0
		zone.active = false
	pass


func on_message_update(_session_id: int, chunk: String, stream_kind: String) -> void:
	if chunk.is_empty() or stream_kind == OpenAiClient.STREAM_KIND_REASONING:
		return
	activity_energy = minf(activity_energy + stream_energy_for_length(chunk.length()) * ACTIVITY_GAIN, 1.0)
	pass


func on_tool_execution_start(_session_id: int, tool_call_id: String, tool_name: String, _args: Dictionary[String, Variant]) -> void:
	if find_zone(tool_call_id) != null:
		return
	make_room_for_zone()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(tool_call_id)
	var zone := Zone.new()
	zone.key = tool_call_id
	zone.center = tool_anchor(tool_name) + Vector2(rng.randf_range(-ZONE_JITTER, ZONE_JITTER), rng.randf_range(-ZONE_JITTER, ZONE_JITTER))
	zone.radius = ZONE_RADIUS * rng.randf_range(0.82, 1.18)
	zone.noise_seed = rng.randf()
	zones.append(zone)
	pass


func on_tool_execution_end(_session_id: int, tool_call_id: String, _tool_name: String, result: AgentToolResult) -> void:
	var zone := find_zone(tool_call_id)
	if zone == null:
		return
	zone.active = false
	zone.completed = true
	zone.failed = result.is_error
	zone.complete_seconds = 0.0
	if result.is_error:
		zone.target = 1.0
		zone.red = 1.0
	elif zone.display_seconds >= MIN_TOOL_DISPLAY_SECONDS:
		zone.target = 0.0
	pass


func find_zone(key: String) -> Zone:
	for zone: Zone in zones:
		if zone.key == key:
			return zone
	return null


## Removes a zone that is already reforming before evicting active work.
func make_room_for_zone() -> void:
	if zones.size() < MAX_ZONES:
		return
	var evict_index := -1
	for index in range(zones.size()):
		var zone := zones[index]
		if zone.target <= 0.0 and (evict_index < 0 or zone.progress < zones[evict_index].progress):
			evict_index = index
	zones.remove_at(evict_index if evict_index >= 0 else 0)
	pass


func _process(delta: float) -> void:
	if not visible:
		return
	step_ember_snap(minf(delta, 1.0 / 20.0))
	apply_shader_state()
	pass


func step_ember_snap(delta: float) -> void:
	shader_time += delta
	activity_energy = move_toward(activity_energy, 0.0, ACTIVITY_DECAY_PER_SECOND * delta)
	var ambient_target := maxf(AMBIENT_EMBERS, activity_energy * AMBIENT_BOOST) if is_active() else 0.0
	ambient_embers = move_toward(ambient_embers, ambient_target, AMBIENT_RAMP_PER_SECOND * delta)
	for index in range(zones.size() - 1, -1, -1):
		var zone := zones[index]
		zone.display_seconds += delta
		zone.ignite_seconds += delta
		if zone.complete_seconds >= 0.0:
			zone.complete_seconds += delta
		if zone.completed and not zone.failed and zone.display_seconds >= MIN_TOOL_DISPLAY_SECONDS:
			zone.target = 0.0
		var rate := DISSOLVE_SPEED if zone.target > zone.progress else REFORM_SPEED
		zone.progress = move_toward(zone.progress, zone.target, rate * delta)
		if zone.target <= 0.0:
			zone.red = move_toward(zone.red, 0.0, RED_DECAY_PER_SECOND * delta)
		var cooled := zone.complete_seconds < 0.0 or zone.complete_seconds >= COMPLETE_LINGER_SECONDS
		if zone.target <= 0.0 and zone.progress <= 0.0 and (cooled or zone.failed):
			zones.remove_at(index)
	end_progress = move_toward(end_progress, end_target, END_PROGRESS_MAX / END_SNAP_SECONDS * delta)
	pass


## The ambient drift lives for as long as a run does: [VisualControl] keeps this effect on
## screen while any run lasts and fades it out only once the last one settles, so visibility is
## the authoritative signal — concurrent sessions would otherwise end the drift early.
func is_active() -> bool:
	return visible or not run_sessions.is_empty()


func has_work() -> bool:
	return is_active() or not zones.is_empty() or end_progress > 0.0 or ambient_embers > 0.001


func apply_shader_state() -> void:
	if snap_material == null:
		return
	surface_rect.visible = has_work()
	if not surface_rect.visible:
		return
	var shape_data := PackedVector4Array()
	var effect_data := PackedVector4Array()
	var stage_data := PackedVector4Array()
	shape_data.resize(MAX_ZONES)
	effect_data.resize(MAX_ZONES)
	stage_data.resize(MAX_ZONES)
	for index in range(mini(zones.size(), MAX_ZONES)):
		var zone := zones[index]
		shape_data[index] = Vector4(zone.center.x, zone.center.y, zone.radius, zone.progress)
		effect_data[index] = Vector4(zone.red, zone.noise_seed, 1.0 if zone.active else 0.0, 1.0 if zone.failed else 0.0)
		stage_data[index] = Vector4(zone.ignite_seconds, zone.complete_seconds, 0.0 if zone.failed else 1.0, 0.0)
	snap_material.set_shader_parameter("zone_count", mini(zones.size(), MAX_ZONES))
	snap_material.set_shader_parameter("zones", shape_data)
	snap_material.set_shader_parameter("zone_fx", effect_data)
	snap_material.set_shader_parameter("zone_fx2", stage_data)
	snap_material.set_shader_parameter("end_progress", end_progress)
	snap_material.set_shader_parameter("end_red", end_red)
	snap_material.set_shader_parameter("ambient_embers", ambient_embers)
	snap_material.set_shader_parameter("time", shader_time)
	pass


func update_theme_presentation() -> void:
	if snap_material == null:
		return
	var dark := ThemeColor.is_dark_theme()
	var accent := ThemeColor.accent_theme_color()
	var ember := VisualColor.appearance_color(accent, EMBER_HUE_OFFSET, 1.0, 1.08)
	var ember_core := ember.lerp(Color.WHITE, EMBER_CORE_MIX_DARK)
	if not dark:
		var core_hue := fposmod(accent.h + EMBER_HUE_OFFSET, 1.0)
		ember_core = Color.from_hsv(core_hue, clampf(maxf(accent.s, 0.55) * LIGHT_CORE_SAT_MUL, 0.0, 1.0), LIGHT_CORE_VALUE)
	var ash := VisualColor.appearance_color(accent, 0.0, 0.35, 0.55).lerp(Colors.secondary_text, 0.5 if dark else 0.25)
	var scorch := Color.from_hsv(fposmod(accent.h - EMBER_HUE_OFFSET, 1.0), clampf(accent.s * 0.5, 0.0, 1.0), 0.08 if dark else 0.2)
	snap_material.set_shader_parameter("bg_color", Colors.app_background)
	snap_material.set_shader_parameter("light_mode", 0.0 if dark else 1.0)
	snap_material.set_shader_parameter("ash_color", ash)
	snap_material.set_shader_parameter("scorch_color", scorch)
	snap_material.set_shader_parameter("ember_color", ember)
	snap_material.set_shader_parameter("ember_core", ember_core)
	snap_material.set_shader_parameter("error_color", Colors.error)
	pass
